#!/usr/bin/env python3
"""Renders the app icon from its two SVG sources.

    python3 scripts/make-app-icon.py

Reads, as the sources:

  Resources/AppIcon/AppIcon-dark.svg, AppIcon-light.svg

and writes:

  Resources/AppIcon.icon/                              the app's icon (Icon Composer)
  Resources/Assets.xcassets/DockIconLight.imageset/    the Dock's icon on macOS before 26,
  Resources/Assets.xcassets/DockIconDark.imageset/     while the app is light / dark

The icon (18-B, "Three Panes") is a terminal screen split into three panes,
like a tmux layout: a tall pane on the left and two stacked on the right, on a
graphite (dark) or silver (light) tile. Output lines sit in the top panes and
only the bottom-right pane is live, with a phosphor-green cursor. Both icons
share one flat, inked look: a bold outline round the screen, solid divider and
output lines, and three flat tones with the live pane the lightest. The ink is
black in both: on charcoal greys in the dark icon, on silver greys in the light
one. No layer is pure black, which clips on XDR screens (the dark icon's ink is
#101113). The SVGs are 1024x1024 masters on Apple's classic macOS icon grid
(824pt body, 100pt margin, shadow built in) with no text, so rendering needs no
font.

The app's icon is an Icon Composer file, AppIcon.icon, which Xcode 26 compiles
into the app. It holds one full-bleed layer per appearance (the masters with the
margin, the outer shadow and the rounded corners taken off: macOS cuts the
corners and adds its own edge and shadow), so from macOS 26 the Dock, Finder,
Launchpad and the app switcher each show the light or the dark icon to match
the Mac's appearance. Before macOS 26 an app has one icon in the bundle (the
light one, made from the same layers) and the Dock is given the DockIcon* sets
instead while the app runs (see DockIcon.swift), which are the classic masters
as they are.

Every PNG is tagged as sRGB. Rendering needs Node with `playwright` (Chromium).
"""

import json
import pathlib
import struct
import subprocess
import tempfile
import zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent

# AppIcon.icon/icon.json: one group, one layer, whose picture is the light one
# and, under the dark appearance, the dark one. The system's own glass,
# highlight and translucency are off so that the flat artwork stays as drawn.
ICON_JSON = {
    "groups": [
        {
            "layers": [
                {
                    "glass": False,
                    "image-name-specializations": [
                        {"value": "light.png"},
                        {"appearance": "dark", "value": "dark.png"},
                    ],
                    "name": "Terminal",
                }
            ],
            "shadow": {"kind": "neutral", "opacity": 0.5},
            "specular": False,
            "translucency": {"enabled": False, "value": 0.5},
        }
    ],
    "supported-platforms": {"squares": ["macOS"]},
}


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


def swap(text, old, new):
    """str.replace that fails loudly if the master no longer has `old`."""
    if text.count(old) != 1:
        raise SystemExit(f"make-app-icon: expected one {old!r} in the master, "
                         f"found {text.count(old)}; update fullbleed() to match")
    return text.replace(old, new)


def fullbleed(svg):
    """A master as an Icon Composer layer: the tile fills the whole 1024 square.

    The classic master has a 100pt margin round an 824pt tile with rounded
    corners, a rim light and a soft shadow outside it. macOS 26 supplies the
    corners, the edge and the shadow itself, so those come off and the same
    drawing is scaled up from 824 to 1024 (8.24 to 10.24).
    """
    svg = swap(svg, '<defs><filter id="ish" x="-20%" y="-20%" width="140%" height="140%">'
                    '<feGaussianBlur stdDeviation="14"></feGaussianBlur></filter></defs>', "")
    svg = swap(svg, '<rect x="100" y="110" width="824" height="824" rx="185.4" fill="#000000" '
                    'fill-opacity="0.32" filter="url(#ish)"></rect>', "")
    svg = swap(svg, "translate(100 100) scale(8.24)", "scale(10.24)")
    svg = swap(svg, '<rect x="0" y="0" width="100" height="100" rx="22.5" fill="url(#tg)">',
               '<rect x="0" y="0" width="100" height="100" fill="url(#tg)">')
    svg = swap(svg, '<rect x="0" y="0" width="100" height="100" rx="22.5" fill="url(#th)">',
               '<rect x="0" y="0" width="100" height="100" fill="url(#th)">')
    svg = swap(svg, '<rect x="0.4" y="0.4" width="99.2" height="99.2" rx="22.1" fill="none" '
                    'stroke="url(#tr)" stroke-width="0.8"></rect>', "")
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
    icon = ROOT / "Resources" / "AppIcon.icon"
    scratch = pathlib.Path(tempfile.mkdtemp(prefix="app-icon-"))
    jobs = []

    # The app's icon: a full-bleed layer per appearance.
    (icon / "Assets").mkdir(parents=True, exist_ok=True)
    (icon / "icon.json").write_text(json.dumps(ICON_JSON, indent=2) + "\n")
    for name in ("light", "dark"):
        svg = scratch / f"AppIcon-{name}-fullbleed.svg"
        svg.write_text(fullbleed((sources / f"AppIcon-{name}.svg").read_text()))
        jobs.append((str(svg), [(str(icon / "Assets" / f"{name}.png"), 1024)]))

    # The Dock's own picture before macOS 26 (see DockIcon.swift): the classic
    # master for the app's appearance. 512pt at 1x and 2x.
    for name, svg in (("DockIconLight", "AppIcon-light.svg"), ("DockIconDark", "AppIcon-dark.svg")):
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
