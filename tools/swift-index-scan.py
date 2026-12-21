#!/usr/bin/env python3
"""Fail when the Swift app makes a Firestore query that needs a composite index the given index file lacks.

    tools/swift-index-scan.py <firestore.indexes.json> [--list]

The emulators never enforce composite indexes, so a query whose index production lacks passes every other check and
returns nothing on the phone. CI runs this against master's firestore.indexes.json, which is what deploys.

The index model is master's test/firestore_index_coverage.dart, after
https://firebase.google.com/docs/firestore/query-data/index-overview and
https://firebase.google.com/docs/firestore/query-data/indexing: automatic single-field indexes serve a query on one
field, merged single-field indexes serve equality-only queries, and anything else needs a composite index whose fields
are the equality fields (any order), then the sort orders, then range fields not already sorted on. Every index ends
with an implicit __name__ in the direction of its last sorted field, and every query with an implicit __name__ sort in
the direction of its last order. Where Firestore might combine several composites this asks for one, so it can demand
an index Firestore would not, never the reverse.

Every whereField, order(by:), whereFilter, collectionGroup and limit(toLast:) in the scanned Swift must land in a query
this script read, or it fails: a form it cannot read is an error, never a skip.
"""

import json
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

EXCLUDED = re.compile(r"(^|/)(Tests|tests|UITests|tools|docs|Renders)/")

EQUALITY = {"isEqualTo", "in"}
CONTAINS = {"arrayContains", "arrayContainsAny"}
INEQUALITY = {"isNotEqualTo", "isLessThan", "isLessThanOrEqualTo", "isGreaterThan", "isGreaterThanOrEqualTo", "notIn"}
QUERY_TYPES = {"Query", "CollectionReference"}
QUERY_MEMBERS = {"whereField", "order", "limit", "start", "end"}
KEYWORDS = {"let", "var", "if", "guard", "else", "return", "try", "await", "func", "for", "in", "while", "switch",
            "case", "default", "static", "private", "public", "nonisolated", "async", "throws", "true", "false", "nil"}


@dataclass
class Tok:
    kind: str  # id, str, num, p
    text: str
    line: int
    value: str | None = None  # a string literal's value; None when interpolated


def tokenize(src: str) -> list[Tok]:
    toks: list[Tok] = []
    i, line, n = 0, 1, len(src)
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            i += 1
        elif c.isspace():
            i += 1
        elif src.startswith("//", i):
            while i < n and src[i] != "\n":
                i += 1
        elif src.startswith("/*", i):
            depth = 0
            while i < n:
                if src.startswith("/*", i):
                    depth += 1
                    i += 2
                elif src.startswith("*/", i):
                    depth -= 1
                    i += 2
                    if depth == 0:
                        break
                else:
                    line += src[i] == "\n"
                    i += 1
        elif c == '"' or (c == "#" and re.match(r'#+"', src[i:])):
            hashes = len(re.match(r"#*", src[i:]).group())
            i += hashes
            triple = src.startswith('"""', i)
            quote = '"""' if triple else '"'
            close = quote + "#" * hashes
            start_line = line
            i += len(quote)
            buf, interpolated = [], False
            while i < n and not src.startswith(close, i):
                if src[i] == "\\" and src.startswith("#" * hashes, i + 1):
                    j = i + 1 + hashes
                    if j < n and src[j] == "(":
                        interpolated = True
                        depth = 0
                        while j < n:
                            depth += src[j] == "("
                            depth -= src[j] == ")"
                            j += 1
                            if depth == 0:
                                break
                        i = j
                        continue
                    buf.append(src[j] if j < n else "")
                    i = j + 1
                    continue
                line += src[i] == "\n"
                buf.append(src[i])
                i += 1
            i += len(close)
            toks.append(Tok("str", src[i:i], start_line, None if interpolated else "".join(buf)))
        elif c.isalpha() or c == "_" or c == "$" or c == "`":
            m = re.match(r"`?[A-Za-z_$][A-Za-z0-9_]*`?", src[i:])
            toks.append(Tok("id", m.group().strip("`"), line))
            i += len(m.group())
        elif c.isdigit():
            m = re.match(r"[0-9][0-9_.xXa-fA-FeE]*", src[i:])
            toks.append(Tok("num", m.group(), line))
            i += len(m.group())
        else:
            for op in ("->", "==", "!=", "<=", ">=", "&&", "||", "??", "..<", "...", "?.", "!."):
                if src.startswith(op, i):
                    if op in ("?.", "!."):
                        toks.append(Tok("p", ".", line))  # optional chaining continues the chain
                    else:
                        toks.append(Tok("p", op, line))
                    i += len(op)
                    break
            else:
                toks.append(Tok("p", c, line))
                i += 1
    return toks + [Tok("eof", "\0", line) for _ in range(8)]


def text(toks: list[Tok]) -> str:
    return " ".join(t.text if t.kind != "str" else json.dumps(t.value) for t in toks)


# ---------------------------------------------------------------- index model (port of firestore_index_coverage.dart)


@dataclass
class Shape:
    collection: str | None
    collection_expr: str
    filters: list = field(default_factory=list)  # (field, kind)
    orders: list = field(default_factory=list)  # (field, descending)
    conds: list = field(default_factory=list)  # token lists of the ifs a clause sat under
    built_at: str = ""

    def extended(self) -> "Shape":
        return Shape(self.collection, self.collection_expr, list(self.filters), list(self.orders), list(self.conds),
                     self.built_at)

    def describe(self) -> str:
        parts = [f"{f} {k}" for f, k in self.filters] + [f"order {f}{' desc' if d else ''}" for f, d in self.orders]
        return f"{self.collection or '<' + self.collection_expr + '>'} ({', '.join(parts)})"


@dataclass
class Need:
    equality: set
    contains: set
    orders: list

    def describe(self) -> str:
        return ", ".join([f"{f} (any order)" for f in sorted(self.equality)] +
                         [f"{f} CONTAINS" for f in sorted(self.contains)] +
                         [f"{f} {'DESCENDING' if d else 'ASCENDING'}" for f, d in self.orders])

    def index_json(self, collection: str) -> str:
        fields = [{"fieldPath": f, "order": "ASCENDING"} for f in sorted(self.equality)]
        fields += [{"fieldPath": f, "arrayConfig": "CONTAINS"} for f in sorted(self.contains)]
        fields += [{"fieldPath": f, "order": "DESCENDING" if d else "ASCENDING"} for f, d in self.orders]
        return json.dumps({"collectionGroup": collection, "queryScope": "COLLECTION", "fields": fields})


def drop_implicit_tail(orders: list) -> None:
    while orders and orders[-1][0] == "__name__":
        implicit_desc = len(orders) > 1 and orders[-2][1]
        if orders[-1][1] != implicit_desc:
            return
        orders.pop()


def composite_need(s: Shape) -> Need | None:
    equality = {f for f, k in s.filters if k == "equality"}
    contains = {f for f, k in s.filters if k == "contains"}
    ordered = {f for f, _ in s.orders}
    unsorted = sorted({f for f, k in s.filters if k == "inequality" and f != "__name__" and f not in ordered})
    last_desc = bool(s.orders) and s.orders[-1][1]
    orders = list(s.orders) + [(f, last_desc) for f in unsorted]
    drop_implicit_tail(orders)
    if not contains:
        single = not orders or (not equality and len(orders) == 1)
    else:
        single = not equality and not orders and len(contains) == 1
    return None if single else Need(equality, contains, orders)


def serves(index: dict, collection: str, need: Need) -> bool:
    if index.get("collectionGroup") != collection or index.get("queryScope", "COLLECTION") != "COLLECTION":
        return False
    fields = list(index["fields"])
    while fields and fields[-1]["fieldPath"] == "__name__":
        implicit = "ASCENDING"
        for f in fields[:-1]:
            implicit = f.get("order", implicit)
        if fields[-1].get("order") != implicit:
            break
        fields.pop()
    prefix = len(need.equality) + len(need.contains)
    if len(fields) != prefix + len(need.orders):
        return False
    seen_eq = {f["fieldPath"] for f in fields[:prefix] if f.get("arrayConfig") != "CONTAINS" and "order" in f}
    seen_contains = {f["fieldPath"] for f in fields[:prefix] if f.get("arrayConfig") == "CONTAINS"}
    if seen_eq != need.equality or seen_contains != need.contains:
        return False
    for f, (name, desc) in zip(fields[prefix:], need.orders):
        if f["fieldPath"] != name or f.get("order") != ("DESCENDING" if desc else "ASCENDING"):
            return False
    return True


# ---------------------------------------------------------------- the Swift scan


def split_args(toks: list[Tok]) -> list[tuple[str | None, list[Tok]]]:
    args, cur, depth = [], [], 0
    for t in toks:
        if t.text in "([{" and t.kind == "p":
            depth += 1
        elif t.text in ")]}" and t.kind == "p":
            depth -= 1
        if t.kind == "p" and t.text == "," and depth == 0:
            args.append(cur)
            cur = []
        else:
            cur.append(t)
    if cur:
        args.append(cur)
    out = []
    for a in args:
        if len(a) >= 2 and a[0].kind == "id" and a[1].text == ":":
            out.append((a[0].text, a[2:]))
        else:
            out.append((None, a))
    return out


@dataclass
class Frame:
    kind: str  # func, if, other
    cond: list | None = None
    func: str | None = None
    helper: bool = False
    open_index: int = 0
    vars: dict = field(default_factory=dict)  # name -> list[Shape]
    bindings: dict = field(default_factory=dict)  # name -> tokens after '='


class Scan:
    def __init__(self, files: list[Path], root: Path):
        self.root = root
        self.sources = {f: tokenize(f.read_text()) for f in files}
        self.enums: dict[str, dict[str, str]] = {}
        self.switch_maps: dict[str, list[tuple[str, dict[str, str | None]]]] = {}
        self.helpers: dict[str, dict[Path, Shape | None]] = {}  # name -> file -> shape, None if not one chain
        self.helper_props: set[str] = set()
        self.defined: dict[str, dict[Path, int]] = {}  # every func and query-typed property name -> file -> count
        self.errors: list[str] = []
        self.queries: list[tuple[str, Shape]] = []
        self.clauses: dict[tuple[Path, int], str] = {}
        self.consumed: set[tuple[Path, int]] = set()
        for f, toks in self.sources.items():
            self.read_enums(toks)
            self.read_switch_maps(toks)

    def loc(self, f: Path, line: int) -> str:
        return f"{f.relative_to(self.root)}:{line}"

    # Raw values of every `enum X: String` in the scanned sources.
    def read_enums(self, toks: list[Tok]) -> None:
        for i, t in enumerate(toks):
            if not (t.text == "enum" and i + 3 < len(toks) and toks[i + 2].text == ":" and toks[i + 3].text == "String"):
                continue
            name = toks[i + 1].text
            j = i
            while toks[j].text != "{":
                j += 1
            depth, cases, k = 0, {}, j
            while k < len(toks):
                if toks[k].text == "{":
                    depth += 1
                elif toks[k].text == "}":
                    depth -= 1
                    if depth == 0:
                        break
                elif depth == 1 and toks[k].text == "case":
                    k += 1
                    while k < len(toks) and toks[k].kind == "id":
                        case = toks[k].text
                        raw = case
                        if toks[k + 1].text == "=" and toks[k + 2].kind == "str":
                            raw = toks[k + 2].value
                            k += 2
                        cases[case] = raw
                        if toks[k + 1].text != ",":
                            break
                        k += 2
                k += 1
            self.enums[name] = cases

    # `func name(...) -> Enum? { switch x { case .a, .b: .c ... } }`: function name -> (return enum, case map).
    def read_switch_maps(self, toks: list[Tok]) -> None:
        for i, t in enumerate(toks):
            if t.text != "func" or toks[i + 1].kind != "id":
                continue
            j = i
            while toks[j].kind != "eof" and toks[j].text not in ("{", "->"):
                j += 1
            if toks[j].text != "->" or toks[j + 1].kind != "id":
                continue
            ret = toks[j + 1].text
            k = j
            while k < len(toks) - 1 and toks[k].text not in ("{", "}", "func", "var", "let"):
                k += 1
            if toks[k].text != "{" or toks[k + 1].text != "switch":
                continue
            depth, mapping, m = 0, {}, k
            while m < len(toks):
                if toks[m].text == "{":
                    depth += 1
                elif toks[m].text == "}":
                    depth -= 1
                    if depth == 0:
                        break
                elif depth == 2 and toks[m].text == "case":
                    keys, m = [], m + 1
                    while toks[m].text == "." and toks[m + 1].kind == "id":
                        keys.append(toks[m + 1].text)
                        m += 2
                        if toks[m].text == ",":
                            m += 1
                    if toks[m].text != ":":
                        mapping = None
                        break
                    m += 1
                    if toks[m].text == "." and toks[m + 1].kind == "id":
                        target = toks[m + 1].text
                    elif toks[m].text == "nil":
                        target = None
                    else:
                        mapping = None
                        break
                    for key in keys:
                        mapping[key] = target
                    continue
                m += 1
            if mapping:
                self.switch_maps.setdefault(toks[i + 1].text, []).append((ret.rstrip("?"), mapping))

    def enum_raw(self, enum: str, case: str) -> str | None:
        return self.enums.get(enum, {}).get(case)

    def resolve_collection(self, arg: list[Tok]) -> str | None:
        if len(arg) == 1 and arg[0].kind == "str":
            return arg[0].value
        t = [x.text for x in arg]
        if len(t) == 5 and t[1] == "." and t[3] == "." and t[4] == "rawValue":
            return self.enum_raw(t[0], t[2])
        return None

    # Reads `[StoreCollection.a, .b].contains(v)` into raw values; None if the tokens are anything else.
    def contains_list(self, toks: list[Tok], var: str) -> set | None:
        t = [x.text for x in toks]
        if not t or t[0] != "[" or "]" not in t:
            return None
        close = t.index("]")
        if t[close + 1:] != [".", "contains", "(", var, ")"]:
            return None
        items, enum = split_args(toks[1:close]), None
        out = set()
        for _, item in items:
            it = [x.text for x in item]
            if len(it) == 3 and it[1] == ".":
                enum = it[0]
                case = it[2]
            elif len(it) == 2 and it[0] == "." and enum:
                case = it[1]
            else:
                return None
            raw = self.enum_raw(enum, case)
            if raw is None:
                return None
            out.add(raw)
        return out

    def lookup(self, frames: list[Frame], attr: str, name: str):
        for fr in reversed(frames):
            d = getattr(fr, attr)
            if name in d:
                return fr, d[name]
        return None, None

    # A variable collection resolved through the ifs its composite clauses sat under.
    def resolve_by_guard(self, s: Shape, frames: list[Frame]) -> tuple[set | None, str]:
        expr = s.collection_expr.split()
        var = expr[0] if len(expr) in (1, 3) and (len(expr) == 1 or expr[1:] == [".", "rawValue"]) else None
        if var is None:
            return None, f"collection expression {s.collection_expr!r} is not a variable this check can follow"
        result, reasons = None, []
        for cond in s.conds:
            ct = [x.text for x in cond]
            found = None
            if len(ct) == 1:
                _, bound = self.lookup(frames, "bindings", ct[0])
                found = self.contains_list(bound, var) if bound else None
            elif len(ct) >= 4 and ct[1] == "==":
                subject, cases, k = ct[0], [], 1
                ok = True
                while k < len(ct):
                    if ct[k:k + 2] == ["==", "."] and k + 2 < len(ct):
                        cases.append(ct[k + 2])
                        k += 3
                        if k < len(ct):
                            if ct[k:k + 2] != ["||", subject]:
                                ok = False
                                break
                            k += 2
                    else:
                        ok = False
                        break
                _, bound = self.lookup(frames, "bindings", var)
                bt = [x.text for x in bound] if bound else []
                if ok and len(bt) >= 4 and bt[-3:] == ["(", subject, ")"]:
                    fn = bt[-4]
                    maps = self.switch_maps.get(fn, [])
                    if len(maps) == 1:
                        ret, mapping = maps[0]
                        raws = set()
                        for case in cases:
                            target = mapping.get(case)
                            raw = self.enum_raw(ret, target) if target else None
                            if raw is None:
                                raws = None
                                break
                            raws.add(raw)
                        found = raws
                    else:
                        reasons.append(f"{fn} has {len(maps)} readable switch maps")
            if found:
                result = found if result is None else result & found
            else:
                reasons.append(f"cannot read condition {text(cond)!r}")
        if result:
            return result, ""
        return None, "; ".join(reasons) or "no enclosing condition names the collection"

    def check(self, s: Shape, where: str, frames: list[Frame]) -> None:
        self.queries.append((where, s, list(frames)))

    def parse_chain(self, toks: list[Tok], i: int) -> tuple[list, int]:
        segs = [("head", toks[i].text, i)]
        j = i + 1
        while j < len(toks):
            t = toks[j]
            if t.text == "(" and t.kind == "p" and toks[j - 1].line == t.line and segs[-1][0] != "call":
                depth, k = 0, j
                while k < len(toks):
                    depth += toks[k].text == "(" and toks[k].kind == "p"
                    depth -= toks[k].text == ")" and toks[k].kind == "p"
                    if depth == 0:
                        break
                    k += 1
                segs.append(("call", toks[j + 1:k], j))
                j = k + 1
            elif t.text == "." and j + 1 < len(toks) and toks[j + 1].kind == "id":
                segs.append(("member", toks[j + 1].text, j + 1))
                j += 2
            elif t.text in ("?", "!") and j + 1 < len(toks) and toks[j + 1].text == ".":
                j += 1
            else:
                break
        return segs, j

    def read_where(self, f: Path, args, line: int) -> list | None:
        if not args:
            return None
        label, first = args[0]
        if label is not None:
            self.errors.append(f"{self.loc(f, line)}: whereField with a labelled field this check cannot read")
            return None
        if len(first) == 1 and first[0].kind == "str" and first[0].value is not None:
            name = first[0].value
        elif [x.text for x in first] == ["FieldPath", ".", "documentID", "(", ")"]:
            name = "__name__"
        else:
            self.errors.append(f"{self.loc(f, line)}: whereField on a field this check cannot read: {text(first)}")
            return None
        out = []
        for lab, _ in args[1:]:
            kind = ("equality" if lab in EQUALITY else "contains" if lab in CONTAINS
                    else "inequality" if lab in INEQUALITY else None)
            if kind is None:
                self.errors.append(f"{self.loc(f, line)}: whereField argument this check cannot read: {lab}")
                return None
            out.append((name, kind))
        if not out:
            self.errors.append(f"{self.loc(f, line)}: whereField with no filter it can read")
            return None
        return out

    def read_order(self, f: Path, args, line: int):
        label, first = args[0]
        if len(first) == 1 and first[0].kind == "str" and first[0].value is not None:
            name = first[0].value
        elif [x.text for x in first] == ["FieldPath", ".", "documentID", "(", ")"]:
            name = "__name__"
        else:
            self.errors.append(f"{self.loc(f, line)}: order(by:) on a field this check cannot read: {text(first)}")
            return None
        desc = False
        for lab, val in args[1:]:
            if lab == "descending":
                v = [x.text for x in val]
                if v not in (["true"], ["false"]):
                    self.errors.append(f"{self.loc(f, line)}: order(by:) direction this check cannot read: {text(val)}")
                    return None
                desc = v == ["true"]
            else:
                self.errors.append(f"{self.loc(f, line)}: order(by:) argument this check cannot read: {lab}")
                return None
        return (name, desc)

    def walk(self, f: Path, final: bool) -> None:
        toks = self.sources[f]
        frames = [Frame("other")]
        pending = None  # (kind, start index, paren depth, extra)
        paren = 0
        for i, t in enumerate(toks):
            if t.kind == "p" and t.text in "([":
                paren += 1
            elif t.kind == "p" and t.text in ")]":
                paren -= 1
            if t.kind == "id" and t.text == "func" and toks[i + 1].kind == "id":
                pending = ("func", i, paren, toks[i + 1].text)
                if not final:
                    per = self.defined.setdefault(toks[i + 1].text, {})
                    per[f] = per.get(f, 0) + 1
            elif t.kind == "id" and t.text == "if" and pending is None:
                pending = ("if", i, paren, None)
            elif t.kind == "id" and t.text in ("guard", "for", "while", "switch") and pending is None:
                pending = ("other", i, paren, None)
            elif t.text == "{" and t.kind == "p":
                if pending and pending[2] == paren:
                    kind, start, _, name = pending
                    if kind == "func":
                        sig = [x.text for x in toks[start:i]]
                        helper = len(sig) >= 2 and sig[-2] == "->" and sig[-1] in QUERY_TYPES
                        frames.append(Frame("func", func=name, helper=helper, open_index=i))
                    elif kind == "if":
                        frames.append(Frame("if", cond=toks[start + 1:i], open_index=i))
                    else:
                        frames.append(Frame("other", open_index=i))
                    pending = None
                elif pending is None and toks[i - 4].text == "var" and toks[i - 2].text == ":" and toks[i - 1].text in QUERY_TYPES:
                    self.helper_props.add(toks[i - 3].text)
                    if not final:
                        per = self.defined.setdefault(toks[i - 3].text, {})
                        per[f] = per.get(f, 0) + 1
                    frames.append(Frame("func", func=toks[i - 3].text, helper=True, open_index=i))
                else:
                    frames.append(Frame("other", cond=[Tok("id", "else", t.line)] if toks[i - 1].text == "else" else None,
                                        open_index=i))
                    if toks[i - 1].text == "else":
                        frames[-1].kind = "if"
                continue
            elif t.text == "}" and t.kind == "p":
                if len(frames) > 1:
                    frames.pop()
                continue

            if t.kind == "id" and toks[i - 1].text in ("let", "var") and i + 1 < len(toks):
                k = i + 1
                if toks[k].text == ":":
                    k += 2
                    while toks[k].text in ("?", "!"):
                        k += 1
                if toks[k].text == "=":
                    end, depth = k + 1, 0
                    while end < len(toks):
                        x = toks[end]
                        if x.kind == "p" and x.text in "([{":
                            depth += 1
                        elif x.kind == "p" and x.text in ")]}":
                            if depth == 0:
                                break
                            depth -= 1
                        elif depth == 0 and (x.text == "else" or (x.line != toks[end - 1].line and x.text != ".")):
                            break
                        end += 1
                    frames[-1].bindings[t.text] = toks[k + 1:end]

            if t.kind == "id" and t.text in ("whereField", "whereFilter", "collectionGroup") and toks[i + 1].text == "(":
                self.clauses[(f, i)] = f"{t.text}"
            if t.kind == "id" and t.text == "order" and toks[i + 1].text == "(" and toks[i + 2].text == "by":
                self.clauses[(f, i)] = "order(by:)"
            if t.kind == "id" and t.text == "limit" and toks[i + 1].text == "(" and toks[i + 2].text == "toLast":
                self.clauses[(f, i)] = "limit(toLast:)"

            if t.kind != "id" or toks[i - 1].text == "." or t.text in KEYWORDS:
                continue
            self.read_chain(f, toks, i, frames, final)

    def read_chain(self, f: Path, toks: list[Tok], i: int, frames: list[Frame], final: bool) -> None:
        segs, end = self.parse_chain(toks, i)
        head = toks[i].text
        var_frame, variants = self.lookup(frames, "vars", head)
        shapes, pos = None, 1
        if variants is not None:
            shapes = [s.extended() for s in variants]
        elif head in self.helpers and (head in self.helper_props or (len(segs) > 1 and segs[1][0] == "call")):
            pos = 1 if head in self.helper_props else 2
            # The helper's own body is checked where it is written; only clauses added here make a new shape.
            if not any(s[0] == "member" and s[1] in ("whereField", "order") for s in segs[pos:]):
                return
            # A call resolves to the one definition in its own file, else to the only definition anywhere.
            defs = self.defined.get(head, {})
            here = defs.get(f, 0)
            total = sum(defs.values())
            home = f if here else next(iter(defs), None)
            helper = self.helpers[head].get(home) if home else None
            if helper is None or here > 1 or (not here and total != 1):
                why = ("it is not one chain returning a query" if (here <= 1 and (here or total == 1))
                       else f"{total} definitions share the name")
                self.errors.append(f"{self.loc(f, toks[i].line)}: clauses added to {head}, a query helper this check "
                                   f"cannot read ({why})")
                return
            shapes = [helper.extended()]
        query_value, added = True, False
        k = pos
        while k < len(segs):
            kind, name, idx = segs[k]
            nxt = segs[k + 1] if k + 1 < len(segs) else None
            if kind != "member":
                k += 1
                continue
            args = split_args(nxt[1]) if nxt and nxt[0] == "call" else None
            line = toks[idx].line
            if name == "collection" and args is not None and len(args) == 1:
                coll = args[0][1]
                shapes = [Shape(self.resolve_collection(coll), text(coll), built_at=self.loc(f, line))]
                query_value = True
                k += 2
                continue
            if name == "document":
                shapes, query_value = None, False
                k += 2
                continue
            if shapes is None:
                query_value = False
                k += 1
                continue
            if name in ("collectionGroup", "whereFilter"):
                self.errors.append(f"{self.loc(f, line)}: {name}, which this check does not model")
                self.consumed.add((f, idx))
                k += 2
                continue
            if name == "whereField" and args is not None:
                self.consumed.add((f, idx))
                filters = self.read_where(f, args, line)
                if filters:
                    for s in shapes:
                        s.filters += filters
                added = True
                k += 2
                continue
            if name == "order" and args and args[0][0] == "by":
                self.consumed.add((f, idx))
                order = self.read_order(f, args, line)
                if order:
                    for s in shapes:
                        s.orders.append(order)
                added = True
                k += 2
                continue
            if name == "limit" and args and args[0][0] == "toLast":
                self.consumed.add((f, idx))
                self.errors.append(f"{self.loc(f, line)}: limit(toLast:), whose reversed sorts this check does not "
                                   "model")
                k += 2
                continue
            if name in ("limit", "start", "end") and args is not None:
                k += 2
                continue
            query_value = False  # getDocuments, addSnapshotListener, ...: the query is used here
            break
        if shapes is None:
            return
        if variants is not None and not added and len(segs) == 1 and not self.is_use(toks, i, end):
            return

        # What the chain is assigned to, if anything.
        p = i - 1
        while p >= 0 and toks[p].text in ("try", "await"):
            p -= 1
        target, declared = None, False
        if p >= 0 and toks[p].text == "=":
            q = p - 1
            while toks[q].text in ("?", "!"):
                q -= 1
            if toks[q].kind == "id" and toks[q - 1].text == ":":
                q -= 2
            if toks[q].kind == "id":
                target = toks[q].text
                declared = toks[q - 1].text in ("let", "var")
        if target and query_value:
            if declared:
                frames[-1].vars[target] = shapes
            else:
                tf, old = self.lookup(frames, "vars", target)
                if tf is None:
                    self.errors.append(f"{self.loc(f, toks[i].line)}: query assigned to {target}, which this check "
                                       "does not track")
                    return
                conditional = frames.index(tf) < len(frames) - 1
                if conditional:
                    inner = frames[frames.index(tf) + 1:]
                    conds = [fr.cond for fr in inner if fr.kind == "if" and fr.cond]
                    if any(fr.kind == "if" and fr.cond and fr.cond[0].text == "else" for fr in inner):
                        conds = [c for c in conds if c[0].text != "else"]
                    for s in shapes:
                        s.conds = s.conds + conds
                    tf.vars[target] = old + shapes
                else:
                    tf.vars[target] = shapes
            return
        fr = next((x for x in reversed(frames) if x.kind == "func"), None)
        if fr and fr.helper and not final and f not in self.helpers.get(fr.func, {}):
            body_start = fr.open_index + 1
            if toks[body_start].text == "return":
                body_start += 1
            closes = toks[end].text == "}" if end < len(toks) else False
            self.helpers.setdefault(fr.func, {})[f] = shapes[0] if (i == body_start and closes and len(shapes) == 1) else None
        if final:
            for s in shapes:
                self.check(s, self.loc(f, toks[i].line), frames)

    @staticmethod
    def is_use(toks, i, end) -> bool:
        return toks[end].text != "=" if end < len(toks) else True

    def run(self) -> None:
        for f in self.sources:
            self.walk(f, final=False)
        self.errors.clear()
        self.clauses.clear()
        self.consumed.clear()
        for f in self.sources:
            self.walk(f, final=True)
        for (f, idx), name in sorted(self.clauses.items(), key=lambda x: (str(x[0][0]), x[0][1])):
            if (f, idx) not in self.consumed:
                self.errors.append(f"{self.loc(f, self.sources[f][idx].line)}: {name} is not in a query this check "
                                   "can follow from .collection(...), a tracked variable or a one-chain helper")


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    listing = "--list" in sys.argv
    if len(args) != 1:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    indexes = json.loads(Path(args[0]).read_text())["indexes"]
    root = Path(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip())
    files = [root / p for p in subprocess.check_output(["git", "ls-files", "*.swift"], cwd=root, text=True).split()
             if not EXCLUDED.search(p)]
    scan = Scan(sorted(files), root)
    scan.run()

    problems = list(scan.errors)
    composite = 0
    def key_of(where: str, s: Shape) -> tuple:
        if s.collection is None:
            return (s.built_at or where, s.describe(), where, tuple(text(c) for c in s.conds))
        return (s.built_at or where, s.describe())

    uses: dict[tuple, list[str]] = {}
    for where, s, frames in scan.queries:
        uses.setdefault(key_of(where, s), []).append(where)
    seen = set()
    for where, s, frames in scan.queries:
        key = key_of(where, s)
        if key in seen:
            continue
        seen.add(key)
        where = ", ".join(dict.fromkeys(uses[key]))
        need = composite_need(s)
        built = f" (built at {s.built_at})" if s.built_at and s.built_at not in where.split(", ") else ""
        if need is None:
            if listing and (s.filters or s.orders):
                print(f"{where}: {s.describe()}{built}: single-field indexes serve it")
            continue
        collections = [s.collection] if s.collection else None
        if collections is None:
            found, why = scan.resolve_by_guard(s, frames)
            if found is None:
                problems.append(f"{where}: {s.describe()}{built} needs a composite index ({need.describe()}), but its "
                                f"collection is a variable this check cannot resolve: {why}")
                continue
            collections = sorted(found)
        composite += len(collections)
        for c in collections:
            ok = any(serves(ix, c, need) for ix in indexes)
            if listing:
                print(f"{where}: {s.describe()}{built} on {c}: needs {need.describe()}: {'indexed' if ok else 'MISSING'}")
            if not ok:
                problems.append(f"{where}: {s.describe()}{built} on {c} needs a composite index the index file lacks:\n"
                                f"    {need.index_json(c)}")
    if composite == 0 and not problems:
        problems.append("no query needing a composite index was found; the scan has stopped seeing the queries")
    for p in problems:
        print(f"error: {p}")
    if problems:
        return 1
    print(f"Every Swift Firestore query is served: {composite} queries needing a composite index (one per shape and collection) checked against {args[0]}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
