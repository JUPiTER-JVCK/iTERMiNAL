import json, re, sys
import os
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "Sources", "iTERMiNAL")

def block(path, start_re, end_re):
    txt = open(path).read()
    m = re.search(start_re, txt)
    s = m.end()
    e = txt.index(end_re, s)
    return txt[s:e]

# ---- curated recipes
cur = block(f"{SRC}/CommandCenter/CommandCenterCuratedData.swift", r'static let text = #"""\n', '\n    """#')
programs = []
p = None; section = None; pending = None
for raw in cur.split("\n"):
    line = raw.strip()
    if not line or line.startswith("#"): continue
    key, _, rest = line.partition(" ")
    if key == "prog":
        name, _, summary = rest.partition(" | ")
        p = {"name": name.strip(), "summary": summary.strip(), "syntax": [], "tags": [], "examples": []}
        programs.append(p); section = None; pending = None
    elif key == "use": p["syntax"].append(rest)
    elif key == "tags": p["tags"] = rest.split()
    elif key == "sec": section = rest.strip()
    elif key == "?":
        pending = {"d": rest.strip(), "c": "", "i": "", "s": section}
        p["examples"].append(pending)
    elif key == "$": pending["c"] = rest.strip()
    elif key == "~": pending["i"] = rest.strip()
    else: print("unknown directive", line, file=sys.stderr)

# ---- flag specs
def entry(names_part, detail, tag=None):
    names = []; takes = False
    for piece in names_part.split(", "):
        name = piece
        if " <" in piece:
            name = piece.split(" <")[0]; takes = True
        elif "=<" in piece:
            name = piece.split("=<")[0] + "="
        names.append(name)
    e = {"n": names, "x": names_part, "d": detail.strip(), "v": takes}
    if tag: e["t"] = tag
    return e

def parse_specs(text, tag=None):
    specs = {}; cur_spec = None
    for raw in text.split("\n"):
        line = raw.strip()
        if not line or line.startswith("#"): continue
        parts = line.split(" | ")
        head = parts[0].split(" ", 1)
        d = head[0]; arg = head[1] if len(head) > 1 else ""
        if d == "cmd":
            cur_spec = {"options": [], "subcommands": [], "sopt": {}}
            if tag: cur_spec["t"] = tag
            specs[arg] = cur_spec
        elif d == "opt":
            cur_spec["options"].append(entry(parts[1], parts[2], tag))
        elif d == "sub":
            cur_spec["subcommands"].append(entry(arg, parts[1], tag))
        elif d == "sopt":
            e = entry(parts[1], parts[2], tag)
            for w in arg.split(", "):
                sub = next(s for s in cur_spec["subcommands"] if w in s["n"])
                cur_spec["sopt"].setdefault(sub["n"][0], []).append(e)
    return specs

spec = block(f"{SRC}/Input/CommandSpecs.swift", r'private static let text = """\n', '\n    """')
specs = parse_specs(spec)

out = {"programs": programs, "specs": specs}
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "data.json"), "w"), separators=(",", ":"), ensure_ascii=False)
print(len(programs), "programs,", sum(len(p["examples"]) for p in programs), "recipes,", len(specs), "specs")
ess = {p["name"] for p in programs}
print("essentials without a flag table:", sorted(ess - set(specs)))
print("spec-only tools:", len(set(specs) - ess))
import os; print(os.path.getsize(os.path.join(os.path.dirname(os.path.abspath(__file__)), "data.json")), "bytes")
