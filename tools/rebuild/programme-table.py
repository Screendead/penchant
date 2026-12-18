# Converts the exercise table of the frozen app's lib/train/programme.dart (from its `_towelRow` constant to
# "Expanding the table") into the Swift of Packages/Engine/Sources/Engine/Training/Programme.swift. Usage:
#   git show <frozen commit>:lib/train/programme.dart > programme.dart && python3 programme-table.py programme.dart

import re,sys
src=open(sys.argv[1]).read()
sec=src[src.index("const _Variant _towelRow"):src.index("// ---------------------------------------------------------------------------\n// Expanding")]

def strlit(s):
    # dart single-quoted literal body -> swift
    s=s.replace("\\'","'")
    s=s.replace('"','\\"')
    return '"'+s+'"'

def split_top(body):
    parts=[];d=0;cur="";i=0;inq=False
    while i<len(body):
        c=body[i]
        if inq:
            cur+=c
            if c=="\\": cur+=body[i+1]; i+=1
            elif c=="'": inq=False
        elif c=="'": inq=True; cur+=c
        elif c in "([{": d+=1; cur+=c
        elif c in ")]}": d-=1; cur+=c
        elif c=="," and d==0: parts.append(cur.strip()); cur=""
        else: cur+=c
        i+=1
    if cur.strip(): parts.append(cur.strip())
    return parts

def matching(s,i):
    d=0;inq=False
    while True:
        c=s[i]
        if inq:
            if c=="\\": i+=1
            elif c=="'": inq=False
        elif c=="'": inq=True
        elif c in "([{": d+=1
        elif c in ")]}":
            d-=1
            if d==0: return i
        i+=1

def val(v):
    v=v.strip()
    # adjacent string literals
    if v.startswith("'"):
        lits=re.findall(r"'((?:[^'\\]|\\.)*)'",v)
        return " + ".join(strlit(l) for l in lits) if len(lits)>1 else strlit(lits[0])
    if v.startswith("<String>["):
        inner=v[v.index("[")+1:v.rindex("]")]
        return "[\n"+"".join("            "+val(x)+",\n" for x in split_top(inner))+"        ]"
    if v.startswith("<Equipment>{"):
        inner=v[v.index("{")+1:v.rindex("}")]
        return "["+", ".join("."+x.strip().split(".")[1] for x in split_top(inner))+"]"
    if v.startswith("<_Variant>["):
        inner=v[v.index("[")+1:v.rindex("]")]
        return "[\n"+"".join("        "+conv(x)+",\n" for x in split_top(inner))+"    ]"
    if v.startswith("<_Exercise>["):
        inner=v[v.index("[")+1:v.rindex("]")]
        return "[\n"+"".join("    "+conv(x)+",\n" for x in split_top(inner))+"]"
    m=re.match(r"(LoadKind|_Group|_Strength)\.(\w+)$",v)
    if m: return "."+m.group(2)
    if v in("true","false") or re.match(r"^\d+$",v): return v
    if re.match(r"^_\w+$",v): return v[1:]
    raise Exception("val? "+v[:80])

VORDER=["id","load","needs","perSide","cue","figure","howTo"]
EORDER=["compound","perSide","setSeconds"]
def conv(x):
    x=x.strip()
    if re.match(r"^_\w+$",x): return x[1:]
    for name,order,swift in (("_Variant",VORDER,"V"),("_Exercise",EORDER,"E")):
        if x.startswith(name+"("):
            body=x[len(name)+1:matching(x,len(name))]
            parts=split_top(body)
            pos=[p for p in parts if not re.match(r"^\w+:\s",p)]
            named={p.split(":",1)[0]:p.split(":",1)[1] for p in parts if re.match(r"^\w+:\s",p)}
            for k in named: assert k in order,k
            args=[val(p) for p in pos]+[f"{k}: {val(named[k])}" for k in order if k in named]
            return f"{swift}("+", ".join(args)+")"
    raise Exception("conv? "+x[:80])

out=[]
for m in re.finditer(r"const (_Variant|_Exercise) (_\w+) = ",sec):
    start=m.end(); end=matching(sec,sec.index("(",start))
    out.append(f"private let {m.group(2)[1:]} = "+conv(sec[start:end+1]))
mi=sec.index("const Map<_Strength, List<_Exercise>> _exercises")
body=sec[sec.index("{",sec.index("=",mi))+1:]
body=body[:body.rindex("}")]
entries=split_top(body)
out.append("private let exercises: [(StrengthTemplate, [Exercise])] = [")
for e in entries:
    k,v=e.split(":",1)
    out.append(f"    ({val(k)}, "+val(v)+"),")
out.append("]")
print("\n".join(out))
