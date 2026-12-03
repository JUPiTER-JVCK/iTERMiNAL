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
cur = block(f"{SRC}/Cheatsheet/CheatsheetCuratedData.swift", r'static let text = #"""\n', '\n    """#')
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

# Drafts: the 13 Essentials that have no flag table yet. Written for this mock from the
# BSD/macOS manual pages' option lists, kept to flags that are certain; to be checked the
# way the design doc checks CommandSpecs (against Apple's pages) before they ship.
DRAFT = """
cmd chmod
opt | -R | Change folders and everything in them
opt | -v | Print each file as it is changed
opt | -h | Change a link itself, not what it points to
cmd chown
opt | -R | Change folders and everything in them
opt | -v | Print each file as it is changed
opt | -h | Change a link itself, not what it points to
cmd kill
opt | -s <signal> | Send this signal by name
opt | -l | List the signal names
opt | -9 | Stop at once (KILL); the program gets no chance to clean up
opt | -15 | Ask politely to stop (TERM), the default
opt | -1 | Hang up (HUP); many programs reload their settings
opt | -2 | Interrupt (INT), as Control-C does
opt | -3 | Quit (QUIT) and dump a core file
opt | -KILL | Stop at once; the program gets no chance to clean up
opt | -TERM | Ask politely to stop, the default
opt | -HUP | Hang up; many programs reload their settings
opt | -INT | Interrupt, as Control-C does
opt | -STOP | Pause the process
opt | -CONT | Resume a paused process
cmd ps
opt | -A | Show every process
opt | -a | Show processes from all users
opt | -x | Include processes with no terminal
opt | -u | Show user, CPU and memory columns
opt | -e | Show each process's environment as well
opt | -r | Sort by CPU use
opt | -m | Sort by memory use
opt | -p <pid> | Only this process
opt | -o <columns> | Choose the columns to show
opt | -w | Use a wider line
cmd lsof
opt | -i <address> | Network connections, for example :8080
opt | -t | Print only process IDs
opt | -p <pid> | Files opened by this process
opt | -u <user> | Files opened by this user
opt | -P | Show port numbers, not names
opt | -n | Do not look up host names
opt | -c <name> | Processes whose command starts with this
cmd mdfind
opt | -name <name> | Match file names only
opt | -onlyin <folder> | Search only inside this folder
opt | -count | Print how many matched, not the matches
opt | -0 | Separate results with NUL (for xargs -0)
cmd pbcopy
opt | -pboard <name> | Use this pasteboard instead of the general one
cmd ping
opt | -c <count> | Stop after this many replies
opt | -i <seconds> | Wait this long between packets
opt | -t <seconds> | Give up after this long
opt | -q | Print only the summary
opt | -n | Show addresses, not names
cmd rsync
opt | -a, --archive | Keep permissions, dates and links; copy folders
opt | -v, --verbose | Show each file as it is copied
opt | -z, --compress | Compress data on the way
opt | -n, --dry-run | Show what would be copied
opt | -h, --human-readable | Show sizes people can read
opt | -P | Show progress and keep partly copied files
opt | --progress | Show progress for each file
opt | --delete | Delete files at the destination that are not in the source
opt | --exclude=<pattern> | Leave out files that match
opt | -e <command> | Use this remote shell, for example ssh
cmd tmux
sub new, new-session | Start a new session
sub attach, attach-session, a | Reattach to a session
sub ls, list-sessions | List sessions
sub kill-session | End a session
sub kill-server | End every session and the server
sub split-window | Split the pane
sopt new, new-session | -s <name> | Name the session
sopt new, new-session | -d | Start it detached, without attaching
sopt attach, attach-session, a | -t <name> | Session to attach to
sopt attach, attach-session, a | -d | Detach other clients first
sopt kill-session | -t <name> | Session to end
sopt split-window | -h | Split side by side
sopt split-window | -v | Split top and bottom
cmd xargs
opt | -n <count> | Use at most this many arguments per command
opt | -I <name> | Replace this name in the command with each input line
opt | -0 | Input items are separated by NUL, not whitespace
opt | -P <jobs> | Run this many commands at once
opt | -p | Ask before running each command
opt | -t | Print each command before running it
cmd zip
opt | -r | Include folders and everything in them
opt | -e | Encrypt with a password
opt | -q | Run quietly
opt | -j | Store file names without their folders
opt | -x <pattern> | Leave out files that match
opt | -9 | Compress as much as possible
cmd awk
opt | -F <separator> | Split each line on this separator
opt | -f <file> | Read the program from a file
opt | -v <name=value> | Set a variable before the program runs
"""
# Extras: not on an Essentials page, but common beside them in a pipeline.
EXTRA = """
cmd uniq
opt | -c | Put the number of repeats in front of each line
opt | -d | Show only lines that are repeated
opt | -u | Show only lines that are not repeated
cmd cut
opt | -d <char> | Fields are separated by this character
opt | -f <list> | Keep these fields, for example 1,3 or 2-4
opt | -c <list> | Keep these character positions
cmd echo
opt | -n | Do not print the final newline
"""
for name, sp in parse_specs(DRAFT, "draft").items():
    if name in specs:  # now in CommandSpecs.swift itself
        continue
    specs[name] = sp
for name, sp in parse_specs(EXTRA, "extra").items():
    assert name not in specs, name
    specs[name] = sp

out = {"programs": programs, "specs": specs}
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "data.json"), "w"), separators=(",", ":"), ensure_ascii=False)
print(len(programs), "programs,", sum(len(p["examples"]) for p in programs), "recipes,", len(specs), "specs")
ess = {p["name"] for p in programs}
print("essentials without a flag table:", sorted(ess - set(specs)))
print("spec-only tools:", len(set(specs) - ess))
import os; print(os.path.getsize(os.path.join(os.path.dirname(os.path.abspath(__file__)), "data.json")), "bytes")
