#!/usr/bin/env python3
"""Prepare the four in-phone screens for the App Store screenshots from the design mock-ups.

  python3 tools/make_store_mock_screens.py     # docs/screens/brand/*.png -> fastlane/screenshots/raw/1..4.png

The sources in docs/screens/brand/ are the designed screens in the royal / oat / cream brand
(designs, not captures of a running build). This script removes third-party platform names
from them (store screenshots must not show other companies' brands) and writes the files
tools/make_store_screenshots.py expects. When real captures exist, save them over raw/1..4.png.
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)
SRC, OUT = "docs/screens/brand", "fastlane/screenshots/raw"
S = 4  # supersampling for the redrawn pills


def font(weight, px):
    for p in (f"/usr/share/fonts/opentype/inter/Inter-{weight}.otf", f"build/fonts/NotoSans-{'Bold' if weight != 'Regular' else 'Medium'}.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, px)
    raise SystemExit("Inter not found; install Inter or run tools/make_store_screenshots.py --fetch-fonts")


def pills(im, box, bg, items, size=20, gap=16, x0=None, h=42):
    """Paint `box` with bg, then draw rounded pills. items: (text, fill, text_colour, weight, tick)."""
    x1, y1, x2, y2 = box
    W, H = (x2 - x1) * S, (y2 - y1) * S
    layer = Image.new("RGB", (W, H), bg)
    d = ImageDraw.Draw(layer)
    x = ((x0 if x0 is not None else x1) - x1) * S
    cy = H // 2
    for text, fill, colour, weight, tick in items:
        f = font(weight, size * S)
        tw = d.textlength(text, font=f)
        tickw = 30 * S if tick else 0
        w = int(tw + tickw + 34 * S)
        d.rounded_rectangle((x, cy - h * S // 2, x + w, cy + h * S // 2), radius=h * S // 2, fill=fill)
        tx = x + 17 * S
        if tick:
            d.line([(tx + 2 * S, cy), (tx + 8 * S, cy + 6 * S), (tx + 19 * S, cy - 7 * S)], fill=colour, width=int(2.4 * S), joint="curve")
            tx += tickw
        d.text((tx, cy), text, font=f, fill=colour, anchor="lm")
        x += w + gap * S
    im.paste(layer.resize((x2 - x1, y2 - y1), Image.LANCZOS), (x1, y1))


def main():
    os.makedirs(OUT, exist_ok=True)
    # 1 Stays: the platform tag on the first card becomes a neutral "Rental" tag.
    im = Image.open(f"{SRC}/stays.png").convert("RGB")
    tag = (52, 571, 222, 641)                                # a pill that fully covers the old tag
    layer = Image.new("RGBA", ((tag[2] - tag[0]) * S, (tag[3] - tag[1]) * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    w, h = layer.size
    d.rounded_rectangle((3 * S, 3 * S, w - 3 * S, h - 3 * S), radius=h // 2, fill=(248, 242, 228, 255), outline=(255, 255, 255, 255), width=2 * S)
    d.text((w // 2, h // 2), "Rental", font=font("Medium", 25 * S), fill=(16, 26, 77, 255), anchor="mm")
    layer = layer.resize((tag[2] - tag[0], tag[3] - tag[1]), Image.LANCZOS)
    im.paste(layer, tag[:2], layer)
    im.save(f"{OUT}/1.png")
    # 2 Camera, 3 Compare: unchanged.
    Image.open(f"{SRC}/camera.png").convert("RGB").save(f"{OUT}/2.png")
    Image.open(f"{SRC}/compare.png").convert("RGB").save(f"{OUT}/3.png")
    # 4 Export: preset chips renamed to what the report is for, without platform names.
    im = Image.open(f"{SRC}/export.png").convert("RGB")
    bg = im.getpixel((12, 512))
    grey, ink = (226, 219, 203), (88, 92, 110)
    pills(im, (0, 482, 804, 548), bg, [
        ("Damage claim", (233, 223, 201), (27, 44, 133), "Medium", True),
        ("Deposit dispute", grey, ink, "Medium", False),
        ("Insurance", grey, ink, "Medium", False),
        ("Landlord", grey, ink, "Medium", False)], x0=32)
    im.save(f"{OUT}/4.png")
    print("Wrote", ", ".join(f"{OUT}/{n}.png" for n in (1, 2, 3, 4)))


if __name__ == "__main__":
    main()
