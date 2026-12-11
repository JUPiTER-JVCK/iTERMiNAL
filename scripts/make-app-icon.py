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

The dark icon's 16, 32 and 64 px sizes are re-inked rather than shrunk (see
SMALL_SIZES): at those sizes the master's ink is a fraction of a pixel wide and
smudges. Every PNG is tagged as sRGB. The largest size is 1024 px, the biggest
slot an app icon set has (512pt at 2x); no Mac screen asks for more.

Rendering needs Node with `playwright` (Chromium).
"""

import json
import pathlib
import struct
import subprocess
import tempfile
import zlib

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


# The 1024 master's ink is a fraction of a pixel wide at the smallest sizes, so
# it smudges. For those sizes the dark master is re-inked: the outline and
# dividers are widened to about one device pixel, the output lines (too thin to
# read) are widened or dropped, and the cursor is enlarged. Sizes are in device
# pixels, not master units; units per pixel = 1024 / (8.24 * px).
#   line_px  outline and divider width
#   bars     output-line height in pixels, "drop" to leave them out, None to keep
#   cursor   cursor (width, height) in master units, None to keep
SMALL_SIZES = {
    16: {"line_px": 0.8, "bars": "drop", "cursor": (14, 8)},
    32: {"line_px": 0.9, "bars": 1.0, "cursor": (11, 6)},
    64: {"line_px": 0.7, "bars": None, "cursor": None},
}


def swap(text, old, new, count=1):
    """str.replace that fails loudly if the master no longer has `old`."""
    if text.count(old) != count:
        raise SystemExit(f"make-app-icon: expected {count}x {old!r} in the master, "
                         f"found {text.count(old)}x; update SMALL_SIZES to match")
    return text.replace(old, new)


def reink(svg, px):
    """The dark master re-inked for a small size (see SMALL_SIZES)."""
    t = SMALL_SIZES[px]
    unit = 1024 / (8.24 * px)               # master units per device pixel
    line = round(t["line_px"] * unit, 2)
    svg = swap(svg, 'stroke-width="0.7"', f'stroke-width="{line}"', count=2)  # outline, dividers
    svg = swap(svg, "M50.3 50 L85.7 50", "M50 50 L85.7 50")  # wide strokes overlap at the centre
    bar = '<rect x="{x}" y="{y}" width="{w}" height="3" rx="0.8" fill="#101113" fill-opacity="0.82"></rect>'
    for x, y, w in ((22, 24, 20), (22, 31, 14), (58, 24, 18)):
        old = bar.format(x=x, y=y, w=w)
        if t["bars"] == "drop":
            svg = swap(svg, old, "")
        elif t["bars"] is not None:
            h = round(t["bars"] * unit, 2)
            svg = swap(svg, old, bar.format(x=x, y=round(y + (3 - h) / 2, 2), w=w).replace(
                'height="3" rx="0.8"', f'height="{h}" rx="{min(0.8, h / 2)}"'))
    if t["cursor"]:
        w, h = t["cursor"]
        svg = swap(svg, '<rect x="58" y="72" width="10" height="4" rx="1.2"',
                   f'<rect x="{63 - w / 2}" y="{74 - h / 2}" width="{w}" height="{h}" rx="{min(1.2, h / 2)}"')
    return svg


def tag_srgb(path):
    """Marks a PNG as sRGB (sRGB, gAMA and cHRM chunks) so the colours are not
    left to a guess. Headless Chromium renders in sRGB but writes no profile."""
    data = pathlib.Path(path).read_bytes()
    sig, pos, chunks = data[:8], 8, []
    while pos < len(data):
        n = struct.unpack(">I", data[pos:pos + 4])[0]
        chunks.append((data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]))
        pos += 12 + n

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    colour = [
        chunk(b"sRGB", b"\x00"),                                 # perceptual
        chunk(b"gAMA", struct.pack(">I", 45455)),
        chunk(b"cHRM", struct.pack(">8I", 31270, 32900, 64000, 33000, 30000, 60000, 15000, 6000)),
    ]
    out = [sig]
    for kind, body in chunks:
        if kind in (b"sRGB", b"gAMA", b"cHRM", b"iCCP"):
            continue
        out.append(chunk(kind, body))
        if kind == b"IHDR":
            out.extend(colour)
    pathlib.Path(path).write_bytes(b"".join(out))


def main():
    sources = ROOT / "Resources" / "AppIcon"
    catalog = ROOT / "Resources" / "Assets.xcassets"
    appicon = catalog / "AppIcon.appiconset"
    scratch = pathlib.Path(tempfile.mkdtemp(prefix="app-icon-"))

    dark = (sources / "AppIcon-dark.svg").read_text()
    jobs = []
    plain = []
    for name, px in APPICON:
        if px in SMALL_SIZES:
            svg = scratch / f"AppIcon-dark-{px}.svg"
            svg.write_text(reink(dark, px))
            jobs.append((str(svg), [(str(appicon / name), px)]))
        else:
            plain.append((str(appicon / name), px))
    jobs.append((str(sources / "AppIcon-dark.svg"), plain))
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
    for _, outs in jobs:
        for png, _ in outs:
            tag_srgb(png)


if __name__ == "__main__":
    main()
