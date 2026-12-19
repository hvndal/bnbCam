#!/usr/bin/env python3
"""Build the BeforeCam grain tile, its imageset entry and a grain preview.

Outputs
  BeforeCam/Resources/Assets.xcassets/GrainTile.imageset/GrainTile.png
  BeforeCam/Resources/Assets.xcassets/GrainTile.imageset/Contents.json
  tools/redesign/assets/grain-preview.png

Grain tile
  256 x 256, 8-bit greyscale (mode L). Each pixel is round(128 + d) clamped to
  0..255, where d is Gaussian with standard deviation 18, drawn with random.gauss
  after random.seed(20261219). The output is deterministic.

Seamless wrap: opposite-edge equal-power cross-fade
  1. Draw an extended 288 x 288 field f of independent deviations. The extra
     32 columns and 32 rows continue past the right and bottom edges.
  2. Horizontal pass. For each left-edge column x in 0..31:
         g[y][x] = sin(t) * f[y][x] + cos(t) * f[y][x + 256],
         t = (pi / 2) * (x + 0.5) / 32.
     Each left-edge column is cross-faded with the column that continues past
     the opposite (right) edge. Column 0 is almost entirely that overflow
     column, and column 31 is almost entirely its own column.
  3. Vertical pass. The same cross-fade on the top 32 rows, using the rows that
     continue past the bottom edge.
  4. Keep the top-left 256 x 256 block and quantise.

Why the wrap has no seam
  - The first column is the continuation of the last column in the extended
    field, so tiles placed side by side join without a step. Rows and corners
    follow the same rule.
  - sin^2 + cos^2 = 1, so every pixel keeps the full 18 standard deviation.
    The blended edges are not weaker than the centre.
  - No field sample feeds two output pixels, so no correlated line forms at the
    join, and no column or row is duplicated.
  - For a noise tile, neighbouring pixels are uncorrelated anyway. The cross-fade
    keeps mean and variance uniform across the join and makes the wrap a
    continuation of the extended field, rather than a jump between unrelated
    edge samples.

Preview
  tools/redesign/assets/grain-preview.png is 390 x 844 RGB. The top half is royal
  #1B2C85 and the bottom half is oat #E9DFC9. The grain tile is repeated from the
  origin, without scaling, and composited with the standard overlay blend at
  6 percent opacity:
      out = base + 0.06 * (overlay(base, grain) - base)
  computed per channel and rounded to 8 bits.

Run: python3 tools/redesign/make_assets.py   (needs Pillow only)
"""

import json
import math
import os
import random

from PIL import Image

SEED = 20261219
SIZE = 256
BLEND = 32
SIGMA = 18.0
MEAN = 128

PREVIEW_SIZE = (390, 844)
ROYAL = (0x1B, 0x2C, 0x85)
OAT = (0xE9, 0xDF, 0xC9)
GRAIN_OPACITY = 0.06

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, os.pardir, os.pardir))
CATALOG = os.path.join(REPO, "BeforeCam", "Resources", "Assets.xcassets")
IMAGESET = os.path.join(CATALOG, "GrainTile.imageset")
TEMPLATE_CONTENTS = os.path.join(CATALOG, "BrandMark.imageset", "Contents.json")
ASSETS_DIR = os.path.join(HERE, "assets")
PREVIEW_PATH = os.path.join(ASSETS_DIR, "grain-preview.png")


def _ramp(width):
    """Return (own, overflow) weights for each band index, with sin^2 + cos^2 = 1."""
    pairs = []
    for i in range(width):
        t = (math.pi / 2.0) * (i + 0.5) / width
        pairs.append((math.sin(t), math.cos(t)))
    return pairs


def grain_rows(size=SIZE, blend=BLEND):
    """Return `size` rows of `size` integers in 0..255."""
    random.seed(SEED)
    ext = size + blend
    field = [[SIGMA * random.gauss(0.0, 1.0) for _ in range(ext)] for _ in range(ext)]
    ramp = _ramp(blend)

    # Horizontal pass: left-edge columns are cross-faded with the overflow columns.
    for row in field:
        for x in range(blend):
            own, over = ramp[x]
            row[x] = own * row[x] + over * row[x + size]

    # Vertical pass: top rows are cross-faded with the overflow rows.
    rows = []
    for y in range(size):
        if y < blend:
            own, over = ramp[y]
            top, beyond = field[y], field[y + size]
            rows.append([own * top[x] + over * beyond[x] for x in range(size)])
        else:
            rows.append(field[y][:size])

    return [[min(255, max(0, int(round(MEAN + v)))) for v in row] for row in rows]


def grain_image(scale=1):
    size = SIZE * scale
    flat = bytes(v for row in grain_rows(size, BLEND * scale) for v in row)
    return Image.frombytes("L", (size, size), flat)


def _overlay(base, blend):
    """Standard overlay on 0..1 values. The base decides between multiply and screen."""
    if base < 0.5:
        return 2.0 * base * blend
    return 1.0 - 2.0 * (1.0 - base) * (1.0 - blend)


def _overlay_lut(channel_value):
    """Map each grain value to the 6 percent overlay result for one 8-bit channel."""
    base = channel_value / 255.0
    lut = []
    for g in range(256):
        mixed = base + GRAIN_OPACITY * (_overlay(base, g / 255.0) - base)
        lut.append(min(255, max(0, int(round(mixed * 255.0)))))
    return bytes(lut)


def preview_image(grain):
    width, height = PREVIEW_SIZE
    split = height // 2
    grain_bytes = grain.tobytes()
    bands = []
    for c in range(3):
        top_lut = _overlay_lut(ROYAL[c])
        bottom_lut = _overlay_lut(OAT[c])
        data = bytearray()
        for y in range(height):
            src = grain_bytes[(y % SIZE) * SIZE:(y % SIZE + 1) * SIZE]
            line = (src * (width // SIZE + 1))[:width]
            data += line.translate(top_lut if y < split else bottom_lut)
        bands.append(Image.frombytes("L", (width, height), bytes(data)))
    return Image.merge("RGB", bands)


def write_contents():
    with open(TEMPLATE_CONTENTS, encoding="utf-8") as fh:
        contents = json.load(fh)
    contents["images"] = [
        {"filename": "GrainTile.png", "idiom": "universal", "scale": "1x"},
        {"filename": "GrainTile@2x.png", "idiom": "universal", "scale": "2x"},
        {"filename": "GrainTile@3x.png", "idiom": "universal", "scale": "3x"},
    ]
    with open(os.path.join(IMAGESET, "Contents.json"), "w", encoding="utf-8") as fh:
        json.dump(contents, fh, indent=2)
        fh.write("\n")


def main():
    os.makedirs(IMAGESET, exist_ok=True)
    os.makedirs(ASSETS_DIR, exist_ok=True)
    grain = grain_image()
    grain_path = os.path.join(IMAGESET, "GrainTile.png")
    grain.save(grain_path, "PNG")
    for scale in (2, 3):
        grain_image(scale).save(os.path.join(IMAGESET, f"GrainTile@{scale}x.png"), "PNG")
    write_contents()
    preview_image(grain).save(PREVIEW_PATH, "PNG")
    print("wrote", grain_path, grain.mode, grain.size)
    print("wrote", PREVIEW_PATH)


if __name__ == "__main__":
    main()
