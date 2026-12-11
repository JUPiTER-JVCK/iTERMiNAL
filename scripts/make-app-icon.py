#!/usr/bin/env python3
"""Renders the app icon's PNGs from its two SVG sources.

    python3 scripts/make-app-icon.py

Reads, as the sources:

  Resources/AppIcon/AppIcon-dark.svg, AppIcon-light.svg

and writes:

  Resources/Assets.xcassets/AppIcon.appiconset/            the bundle icon (dark)
  Resources/Assets.xcassets/DockIconLight.imageset/        the Dock's icon while the app is light

The icon (18-B, "Three Panes") is a terminal screen split into three panes,
like a tmux layout: a tall pane on the left and two stacked on the right, on a
graphite (dark) or silver (light) tile. Output lines sit in the top panes and
only the bottom-right pane is live, with a phosphor-green cursor. Both icons
share one flat, inked look: a bold outline round the screen, solid divider and
output lines, and three flat tones with the live pane the lightest. The ink is
black in both: on charcoal greys in the dark icon, on silver greys in the light
one. No layer is pure black, which clips on XDR screens (the dark icon's ink is
#101113). The SVGs are 1024x1024 masters on Apple's macOS icon grid (824pt
body, 100pt margin, shadow built in) with no text, so rendering needs no font.

Rendering needs Node with `playwright` (Chromium).
"""

import json
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent

# Every file the AppIcon set's Contents.json names: (file name, pixels).
APPICON = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]


def render(jobs):
    """jobs: [(svg_path, [(png_path, pixels), ...])]. One Chromium for all."""
    script = """
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const jobs = JSON.parse(process.argv[2]);
  const browser = await chromium.launch();
  for (const [svgPath, outs] of jobs) {
    const svg = fs.readFileSync(svgPath, 'utf8');
    for (const [png, px] of outs) {
      const page = await browser.newPage({ viewport: { width: px, height: px } });
      await page.setContent(
        '<style>html,body{margin:0;background:transparent}svg{display:block;width:' + px + 'px;height:' + px + 'px}</style>' + svg);
      await page.screenshot({ path: png, omitBackground: true });
      await page.close();
    }
  }
  await browser.close();
})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", delete=False) as f:
        f.write(script)
    subprocess.run(["node", f.name, json.dumps(jobs)], check=True)


def main():
    sources = ROOT / "Resources" / "AppIcon"
    catalog = ROOT / "Resources" / "Assets.xcassets"
    appicon = catalog / "AppIcon.appiconset"

    jobs = [
        (str(sources / "AppIcon-dark.svg"), [(str(appicon / name), px) for name, px in APPICON]),
    ]
    # The Dock's own picture (see DockIcon.swift): the light icon while the app
    # is light. 512pt at 1x and 2x.
    for name, svg in [
        ("DockIconLight", "AppIcon-light.svg"),
    ]:
        d = catalog / f"{name}.imageset"
        d.mkdir(exist_ok=True)
        (d / "Contents.json").write_text(json.dumps({
            "images": [
                {"filename": f"{name}_512.png", "idiom": "universal", "scale": "1x"},
                {"filename": f"{name}_1024.png", "idiom": "universal", "scale": "2x"},
            ],
            "info": {"author": "xcode", "version": 1},
        }, indent=2) + "\n")
        jobs.append((str(sources / svg), [
            (str(d / f"{name}_512.png"), 512),
            (str(d / f"{name}_1024.png"), 1024),
        ]))
    render(jobs)


if __name__ == "__main__":
    main()
