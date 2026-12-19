#!/usr/bin/env python3
"""Writes Sources/Kit/Tokens.swift from tokens.json, the one source of the design tokens.

    Packages/Kit/tools/generate-tokens.py           # rewrite Tokens.swift
    Packages/Kit/tools/generate-tokens.py --stdout  # print it (KitTests compares this with the committed file)

Fails on any key or value it does not know, so a token added to the JSON is never silently dropped.
"""

import json
import re
import sys
from pathlib import Path

KIT = Path(__file__).resolve().parent.parent
SOURCE = KIT / "tokens.json"
OUTPUT = KIT / "Sources" / "Kit" / "Tokens.swift"

ROLES = ["bg", "surface", "surface2", "text", "muted", "line", "outline", "accent", "onAccent", "danger",
         "dangerContainer"]
TAIL = ["spoke", "clear", "clearInk", "scrim", "wedgeInk"]
HABIT = ["", "Ink", "Rim", "Glow"]
PALETTE_KEYS = ROLES + [f"data{i}{s}" for s in HABIT for i in range(1, 6)] + TAIL
TRAIN_HUES = ["dusk", "tide", "leaf", "sun", "flare"]
TRAIN_KEYS = [h + s for h in TRAIN_HUES for s in ("", "Ink", "Wash")] + ["onFill"]
TEXT_STYLES = {"largeTitle", "title", "title2", "title3", "headline", "subheadline", "body", "callout", "footnote",
               "caption", "caption2"}
HAPTICS = {
    "impactLight": ".impact(weight: .light)",
    "impactMedium": ".impact(weight: .medium)",
    "impactHeavy": ".impact(weight: .heavy)",
    "selection": ".selection",
    "success": ".success",
    "warning": ".warning",
    "error": ".error",
}
THEME_KEYS = {"name", "square", "face", "palettes", "train", "ansi", "ink"}
FACES = {"redHat": False, "terminal": True}


def fail(message):
    raise SystemExit(f"generate-tokens: {message}")


def rgba(value, where):
    if not isinstance(value, str) or not re.fullmatch(r"#[0-9A-F]{6}([0-9A-F]{2})?", value):
        fail(f"{where}: not an upper-case #RRGGBB or #RRGGBBAA colour: {value!r}")
    digits = value[1:] + ("" if len(value) == 9 else "FF")
    return f"RGBA(0x{digits})"


def ident(name):
    if not re.fullmatch(r"[a-z][A-Za-z0-9]*", name):
        fail(f"not a Swift identifier: {name!r}")
    return name


def number(value, where):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        fail(f"{where}: not a number: {value!r}")
    return repr(value) if isinstance(value, float) else str(value)


def exact_keys(block, keys, where):
    extra, missing = set(block) - set(keys), set(keys) - set(block)
    if extra or missing:
        fail(f"{where}: unknown {sorted(extra)}, missing {sorted(missing)}")


def palette(block, where):
    exact_keys(block, PALETTE_KEYS, where)
    c = {k: rgba(block[k], f"{where}.{k}") for k in PALETTE_KEYS}
    lines = [f"        {k}: {c[k]}," for k in ROLES]
    for s in HABIT:
        lines.append(f"        data{s}: [{', '.join(c[f'data{i}{s}'] for i in range(1, 6))}],")
    lines += [f"        {k}: {c[k]}," for k in TAIL]
    lines[-1] = lines[-1].rstrip(",") + ")"
    return "Palette(\n" + "\n".join(lines)


def train(block, where):
    exact_keys(block, TRAIN_KEYS, where)
    c = {k: rgba(block[k], f"{where}.{k}") for k in TRAIN_KEYS}
    lines = [f"        {h}: TrainHue(fill: {c[h]}, ink: {c[h + 'Ink']}, wash: {c[h + 'Wash']})," for h in TRAIN_HUES]
    lines.append(f"        onFill: {c['onFill']})")
    return "TrainPalette(\n" + "\n".join(lines)


def type_style(name, s, families, where):
    allowed = {"family", "weight", "size", "line", "tracking", "relativeTo", "grows", "use"}
    if set(s) - allowed:
        fail(f"{where}: unknown {sorted(set(s) - allowed)}")
    if s["family"] not in families:
        fail(f"{where}: unknown family {s['family']!r}")
    if s["relativeTo"] not in TEXT_STYLES:
        fail(f"{where}: unknown text style {s['relativeTo']!r}")
    return (f"    /// {s['use']}\n"
            f"    public static let {ident(name)} = TypeStyle(\n"
            f"        face: .{s['family']}, weight: {number(s['weight'], where)}, size: {number(s['size'], where)}, "
            f"line: {number(s['line'], where)},\n"
            f"        tracking: {number(s.get('tracking', 0), where)}, relativeTo: .{s['relativeTo']}, "
            f"grows: {'true' if s['grows'] else 'false'})")


def constants(name, block, kind, where, doc=None):
    out = [f"/// {doc}" if doc else None, f"public enum {name} {{"]
    for k, v in block.items():
        if kind == "CGFloat":
            out.append(f"    public static let {ident(k)}: CGFloat = {number(v, f'{where}.{k}')}")
        elif kind == "Int":
            if not isinstance(v, int) or isinstance(v, bool):
                fail(f"{where}.{k}: not whole milliseconds: {v!r}")
            out.append(f"    public static let {ident(k)} = {v}")
        elif kind == "RGBA":
            out.append(f"    public static let {ident(k)} = {rgba(v, f'{where}.{k}')}")
    if kind == "RGBA":
        named = ", ".join(f'("{k}", {k})' for k in block)
        out.append(f"    public static let all: [(name: String, color: RGBA)] = [{named}]")
    out.append("}")
    return "\n".join(line for line in out if line is not None)


def generate(tokens):
    known = {"about", "principle", "habitColourRule", "beadTreatment", "themes", "train", "type", "space", "radius",
             "size", "motion"}
    if set(tokens) - known:
        fail(f"unknown top-level keys {sorted(set(tokens) - known)}")
    out = [
        "// Generated by Packages/Kit/tools/generate-tokens.py from Packages/Kit/tokens.json. Do not edit: change the",
        "// JSON and run the script. KitTests fails while this file differs from what the script writes.",
        "",
        "import CoreGraphics",
        "import SwiftUI",
        "",
    ]

    themes = tokens["themes"]
    if list(themes) != ["paper", "terminal", "neon"]:
        fail(f"themes must be paper, terminal and neon in that order: {list(themes)}")
    for tid, t in themes.items():
        where = f"themes.{tid}"
        if set(t) - THEME_KEYS:
            fail(f"{where}: unknown {sorted(set(t) - THEME_KEYS)}")
        if t["face"] not in FACES:
            fail(f"{where}.face: unknown {t['face']!r}")
        if not t["palettes"] or set(t["palettes"]) - {"light", "dark"}:
            fail(f"{where}.palettes: light and/or dark only")
        if set(t["train"]) != set(t["palettes"]):
            fail(f"{where}.train: one per brightness the theme offers")
        pals, trains = [], []
        for b, p in t["palettes"].items():
            name = tid + b.capitalize()
            pals.append(f".{b}: .{name}")
            out += ["extension Palette {", f"    public static let {name} = {palette(p, f'{where}.palettes.{b}')}", "}", ""]
        for b, p in t["train"].items():
            if "sameAs" in p:
                other = themes.get(p["sameAs"], {}).get("train", {}).get(b)
                if other is None or "sameAs" in other or len(p) != 1:
                    fail(f"{where}.train.{b}: sameAs must name a theme with its own {b} Train palette")
                trains.append(f".{b}: .{p['sameAs']}{b.capitalize()}")
                continue
            name = tid + b.capitalize()
            trains.append(f".{b}: .{name}")
            out += ["extension TrainPalette {", f"    public static let {name} = {train(p, f'{where}.train.{b}')}", "}", ""]
        out += [
            "extension Theme {",
            f"    public static let {ident(tid)} = Theme(",
            f"        id: \"{tid}\", name: \"{t['name']}\",",
            f"        palettes: [{', '.join(pals)}],",
            f"        train: [{', '.join(trains)}],",
            f"        square: {'true' if t['square'] else 'false'}, terminalFace: {'true' if FACES[t['face']] else 'false'})",
            "}",
            "",
        ]
        if "ansi" in t:
            names = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]
            order = names + ["bright" + n[0].upper() + n[1:] for n in names]
            exact_keys(t["ansi"], order, f"{where}.ansi")
            out.append(constants("TermAnsi", {k: t["ansi"][k] for k in order}, "RGBA", f"{where}.ansi",
                                 "Terminal's sixteen ANSI colours, in SGR order (30-37, then 90-97)."))
            out.append("")
        if "ink" in t:
            name = {"terminal": "TermInk", "neon": "NeonInk"}.get(tid) or fail(f"{where}.ink: no type for {tid}")
            out.append(constants(name, t["ink"], "RGBA", f"{where}.ink",
                                 "The colours the theme's art paints with that no palette role names."))
            out.append("")

    bead = tokens["beadTreatment"]
    out += [
        "public enum BeadTreatment {",
        f"    public static let rimWidth: CGFloat = {number(bead['light']['rimWidth'], 'beadTreatment')}",
        f"    public static let rimAlpha = {number(bead['light']['rimAlpha'], 'beadTreatment')}",
        f"    public static let glowBlur: CGFloat = {number(bead['dark']['glowBlur'], 'beadTreatment')}",
        f"    public static let glowAlpha = {number(bead['dark']['glowAlpha'], 'beadTreatment')}",
        "}",
        "",
    ]

    ty = tokens["type"]
    faces = ty["faces"]
    term = faces["terminal"]
    out += [
        "public enum Faces {",
        f"    public static let display = \"{faces['display']}\"",
        f"    public static let text = \"{faces['text']}\"",
        f"    public static let mono = \"{faces['mono']}\"",
        f"    public static let terminalPrivate = \"{term['private']}\"",
        f"    public static let terminalFallback = \"{term['fallback']}\"",
        f"    public static let terminalPrivateCell: CGFloat = {number(term['privateCell'], 'faces')}",
        f"    public static let terminalFallbackCell: CGFloat = {number(term['fallbackCell'], 'faces')}",
        f"    public static let terminalHeaviest = {number(term['heaviest'], 'faces')}",
        "}",
        "",
        "public enum TypeScale {",
    ]
    families = {"display", "text", "mono"}
    out += [type_style(k, s, families, f"type.scale.{k}") for k, s in ty["scale"].items()]
    out += ["}", "", "public enum TrainType {"]
    out += [type_style(k, s, families, f"type.train.{k}") for k, s in ty["train"].items()]
    out += ["}", ""]

    out.append(constants("Space", tokens["space"], "CGFloat", "space"))
    out.append("")
    out.append(constants("Radius", tokens["radius"], "CGFloat", "radius",
                         "Corner radii; draw them through Theme.corner, which is 0 in a square theme."))
    out.append("")
    size = dict(tokens["size"])
    dial = size.pop("dial")
    tracks = dial.pop("stackTracks")
    out.append(constants("Sizes", size, "CGFloat", "size"))
    out.append("")
    dial_lines = constants("DialGeometry", dial, "CGFloat", "size.dial",
                           "The Day Dial in its own units; the face is drawn at `diameter` and scaled.").splitlines()
    dial_lines.insert(-1, f"    public static let stackTracks: [CGFloat] = [{', '.join(number(v, 'stackTracks') for v in tracks)}]")
    out += dial_lines + [""]

    motion = tokens["motion"]
    out.append(constants("Durations", motion["duration"], "Int", "motion.duration", "Milliseconds."))
    out.append("")
    out.append(constants("TrainDurations", motion["trainDuration"], "Int", "motion.trainDuration", "Milliseconds."))
    out.append("")
    out.append("public enum Curves {")
    for k, v in motion["curves"].items():
        if set(v) == {"cubic"} and len(v["cubic"]) == 4:
            args = ", ".join(number(float(x), f"motion.curves.{k}") for x in v["cubic"])
            out.append(f"    public static let {ident(k)} = MotionCurve.cubic({args})")
        elif set(v) == {"spring"} and set(v["spring"]) == {"mass", "stiffness", "damping"}:
            s = v["spring"]
            out.append(f"    public static let {ident(k)} = MotionCurve.spring(mass: {number(s['mass'], k)}, "
                       f"stiffness: {number(s['stiffness'], k)}, damping: {number(s['damping'], k)})")
        else:
            fail(f"motion.curves.{k}: not a cubic or a spring: {v!r}")
    out += ["}", ""]
    out.append("public enum Haptic: String, Sendable, CaseIterable {")
    haptics = {}
    for k, v in motion["haptics"].items():
        h = {"feedback": v, "count": 1, "gapMs": 0} if isinstance(v, str) else v
        if set(h) != {"feedback", "count", "gapMs"} or h["feedback"] not in HAPTICS or h["count"] not in (1, 2):
            fail(f"motion.haptics.{k}: not a feedback name or a one- or two-pulse {{feedback, count, gapMs}}: {v!r}")
        haptics[k] = h
        out.append(f"    case {ident(k)}")
    out += ["", "    public var feedback: SensoryFeedback {", "        switch self {"]
    for k, h in haptics.items():
        out.append(f"        case .{k}: {HAPTICS[h['feedback']]}")
    out += ["        }", "    }", "", "    /// Pulses played for the moment: 1 or 2.", "    public var count: Int {",
            "        switch self {"]
    for k, h in haptics.items():
        out.append(f"        case .{k}: {h['count']}")
    out += ["        }", "    }", "", "    /// Milliseconds between the two pulses.", "    public var gap: Int {",
            "        switch self {"]
    for k, h in haptics.items():
        out.append(f"        case .{k}: {h['gapMs']}")
    out += ["        }", "    }", "}", ""]
    return "\n".join(out)


def main():
    text = generate(json.loads(SOURCE.read_text()))
    if sys.argv[1:] == ["--stdout"]:
        sys.stdout.write(text)
    elif sys.argv[1:]:
        fail("usage: generate-tokens.py [--stdout]")
    else:
        OUTPUT.write_text(text)


if __name__ == "__main__":
    main()
