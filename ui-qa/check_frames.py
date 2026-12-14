#!/usr/bin/env python3
"""Checks the control frames a capture wrote (item 33).

    ui-qa/check_frames.py <png-dir> [--minimum 20]

Fails when a control outside a scroll view crosses the pane's edge, when two
controls' frames overlap, or when a button has no name. Controls smaller than
the minimum are listed but do not fail: native checkboxes are 16 pt.
"""
import argparse, collections, pathlib, re, sys

CONTROLS = {"AXButton", "AXMenuButton", "AXPopUpButton", "AXRadioButton", "AXCheckBox", "AXTextField", "AXSwitch"}

def read(path):
    for line in path.read_text().splitlines():
        parts = line.split("\t")
        if len(parts) != 4 or parts[0] not in CONTROLS:
            continue
        x, y, w, h = map(float, re.match(r"(-?[\d.]+),(-?[\d.]+) ([\d.]+)x([\d.]+)", parts[2]).groups())
        flags = set(parts[3].split(",")) - {""}
        yield parts[0], parts[1], (x, y, x + w, y + h), flags

def overlap(a, b):
    return min(a[2], b[2]) - max(a[0], b[0]), min(a[3], b[3]) - max(a[1], b[1])

def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("folder")
    ask.add_argument("--minimum", type=float, default=20)
    want = ask.parse_args()
    files = sorted(pathlib.Path(want.folder).glob("*.frames.txt"))
    problems, small, seen = collections.defaultdict(list), collections.defaultdict(set), 0
    for path in files:
        scene = path.name.removesuffix(".frames.txt")
        # A row scrolled out of sight has a frame but nothing to press.
        controls = [c for c in read(path) if "CLIPPED" not in c[3]]
        seen += len(controls)
        for role, name, box, flags in controls:
            if "OUT" in flags and "SCROLL" not in flags:
                problems[scene].append(f"outside the pane: {role} {name!r} {box}")
            if name == "(unnamed)":
                problems[scene].append(f"unnamed: {role} {box}")
            w, h = box[2] - box[0], box[3] - box[1]
            if min(w, h) < want.minimum:
                small[f"{role} {name!r} {w:.0f}x{h:.0f}"].add(scene.rsplit("-", 2)[0])
        for i, one in enumerate(controls):
            for two in controls[i + 1:]:
                if ("SCROLL" in one[3]) != ("SCROLL" in two[3]):
                    continue
                wide, tall = overlap(one[2], two[2])
                if wide > 1 and tall > 1:
                    problems[scene].append(f"overlap {wide:.0f}x{tall:.0f}: {one[1]!r} and {two[1]!r}")
    for scene, lines in problems.items():
        print(scene)
        for line in lines:
            print("   ", line)
    if small:
        print(f"under {want.minimum:g} pt:")
        for what, where in sorted(small.items()):
            print(f"    {what} in {', '.join(sorted(where))}")
    print(f"{len(files)} captures, {seen} controls, {sum(map(len, problems.values()))} problems")
    return 1 if problems or not seen else 0

sys.exit(main())
