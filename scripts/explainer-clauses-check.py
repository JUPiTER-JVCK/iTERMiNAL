#!/usr/bin/env python3
"""Keeps the explainer's hand-written sentences from growing.

`CommandExplainer.phrase` builds a command's sentence. A tool whose table has a
`does` line gets it from the table (`tableSentence`); the tools listed in
`LENSES` below still have a clause written in code, in the `switch cmd` at the
top of `phrase`, because what they say depends on how flags combine or on what
a value means (`tail -n +5`, `ls -t -r`, `grep -c`), which a template cannot.

The list is closed. A new command goes in the table (`cmd`, `does`, `says:`),
not in that switch, so a command added tomorrow is described by the same data
the builder, the validator and the Command Center read. If a tool truly needs a
clause in code, add it to `LENSES` here with the reason, in the same change:
that is the review point.

    python3 scripts/explainer-clauses-check.py

It also fails when `LENSES` names a tool the switch no longer has, so the list
shrinks as clauses move into the table.

Standard library only, so CI runs it on the macOS runner as it is.
"""
import re
import sys
from pathlib import Path

SOURCE = Path("Sources/iTERMiNAL/Input/CommandExplainer.swift")

# Tool -> why its sentence is still written in code.
LENSES = {
    "ls": "wording depends on how -l -h -t -S -r -a -A -R -F combine",
    "cat": "joins the files it was given, with a variant for no file",
    "head": "a count read from -n, with and without a file",
    "tail": "a signed count: -n +5 means 'from line 5', -n 5 'the last 5'",
    "wc": "which of -l -w -c -m are present picks the nouns",
    "sort": "-k is read as a field; -n -h -f -r -u pick the clause",
    "uniq": "one flag among -c -d -u picks the whole sentence",
    "cut": "one of -f -c picks the sentence; -d is read with it",
    "grep": "-c -l -o -v pick the verb; -e and -f move the pattern",
    "find": "-type and -name are read into the phrase; -delete adds one",
    "echo": "quotes everything it was given",
    "sed": "the script is read: s/a/b/g and N,Mp are told apart",
    "awk": "the program is read for {print $n}",
    "chmod": "the mode is read through a lens (see ChmodLens)",
    "rm": "-r -f -i combine into one clause",
    "mkdir": "-p and the list of folders join into one clause",
    "cp": "the last argument is the destination only with two or more",
    "mv": "the last argument is the destination only with two or more",
    "pbcopy": "a fixed sentence for any use",
    "git": "reset and commit are read through lenses",
}


def phrase_cases(text):
    start = text.find("private static func phrase(")
    if start < 0:
        sys.exit(f"{SOURCE}: cannot find `phrase`, so the switch cannot be read")
    end = text.find("if let special { return special }", start)
    if end < 0:
        sys.exit(f"{SOURCE}: cannot find the end of the switch in `phrase`")
    body = text[start:end]
    names = []
    for line in re.findall(r'^        case ((?:"[^"]+"(?:, )?)+):', body, re.M):
        names += re.findall(r'"([^"]+)"', line)
    if not names:
        sys.exit(f"{SOURCE}: found no `case` in `phrase`; the check would pass on nothing")
    return names


def main():
    if not SOURCE.exists():
        sys.exit(f"cannot read {SOURCE}: run this from the repository root")
    found = phrase_cases(SOURCE.read_text(encoding="utf-8"))
    problems = []
    for name in sorted(set(found) - set(LENSES)):
        problems.append(
            f"`{name}` has a hand-written sentence clause in CommandExplainer.phrase. "
            f"Describe it in CommandSpecs.swift (`does`, `says:`) instead, or add it to LENSES "
            f"in this script with the reason.")
    for name in sorted(set(LENSES) - set(found)):
        problems.append(f"`{name}` is in LENSES but `phrase` no longer has a clause for it: remove it from the list.")
    dupes = sorted({n for n in found if found.count(n) > 1})
    for name in dupes:
        problems.append(f"`{name}` has more than one clause in `phrase`.")
    if problems:
        print("\n".join(problems))
        sys.exit(1)
    print(f"ok: {len(found)} hand-written clauses, all listed")


main()
