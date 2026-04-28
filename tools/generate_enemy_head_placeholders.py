#!/usr/bin/env python3
"""
One-off: writes res://assets/enemies/heads/{id}_head.png for Enemy Sheet v1.
Visuals: tier-colored square + border + optional flying strip (matches iso_enemy tier badge colors) + id text.
Requires: Pillow (pip install pillow)
"""
from __future__ import annotations

import os
import sys

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    print("Install Pillow: pip install pillow", file=sys.stderr)
    sys.exit(1)

SZ = 48
BORDER = 3
FLY_H = 7

# (id, tier_letter, flying) — tier from Enemy Sheet v1 rebalanced
ROWS: list[tuple[str, str, bool]] = [
    ("S1", "S", False),
    ("S2", "S", False),
    ("S3", "S", False),
    ("S4", "S", True),
    ("S5", "S", False),
    ("M1", "M", False),
    ("M2", "M", False),
    ("M3", "M", False),
    ("M4", "M", False),
    ("M5", "M", True),
    ("L1", "L", False),
    ("L2", "L", False),
    ("L3", "L", False),
    ("L4", "L", False),
    ("L5", "L", False),
    ("XL1", "XL", False),
    ("XL2", "XL", False),
    ("XL3", "XL", True),
    ("XL4", "XL", False),
    ("XL5", "XL", False),
    ("XS", "S", False),  # fragment: use XS colors, not tier S
]


def tier_colors(eid: str, tier: str) -> tuple[tuple[int, int, int], tuple[int, int, int]]:
    """RGB main, RGB ring — aligned with iso_enemy._make_tier_placeholder_head"""
    if eid == "XS":
        return (26, 26, 36), (209, 89, 115)
    t = tier.upper()
    if t == "S":
        return (20, 107, 128), (89, 242, 224)
    if t == "M":
        return (38, 97, 36), (140, 255, 97)
    if t == "L":
        return (117, 51, 15), (255, 158, 46)
    if t == "XL":
        return (97, 13, 71), (255, 56, 199)
    return (46, 51, 72), (140, 199, 242)


def draw_placeholder(eid: str, tier: str, flying: bool) -> Image.Image:
    main_rgb, ring_rgb = tier_colors(eid, tier)
    sun = (255, 235, 89)
    im = Image.new("RGBA", (SZ, SZ), (0, 0, 0, 0))
    px = im.load()
    for y in range(SZ):
        for x in range(SZ):
            if x < BORDER or y < BORDER or x >= SZ - BORDER or y >= SZ - BORDER:
                c = ring_rgb
            else:
                c = main_rgb
            if flying and y < FLY_H:
                c = tuple(
                    int(c[i] * 0.55 + sun[i] * 0.45)  # lerp ~0.45 toward sun
                    for i in range(3)
                )
            px[x, y] = c + (255,)

    draw = ImageDraw.Draw(im)
    label = eid
    # Try common fonts for crisp small text
    font = None
    for path in (
        "C:/Windows/Fonts/arialbd.ttf",
        "C:/Windows/Fonts/arial.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    ):
        if os.path.isfile(path):
            try:
                font = ImageFont.truetype(path, 13 if len(label) <= 2 else 11)
                break
            except OSError:
                pass
    if font is None:
        font = ImageFont.load_default()

    # Text size (Pillow 10+)
    try:
        bbox = draw.textbbox((0, 0), label, font=font)
        tw = bbox[2] - bbox[0]
        th = bbox[3] - bbox[1]
    except Exception:
        tw, th = 24, 12
    tx = (SZ - tw) // 2
    ty = (SZ - th) // 2 - 1
    for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)):
        draw.text((tx + ox, ty + oy), label, font=font, fill=(0, 0, 0, 255))
    draw.text((tx, ty), label, font=font, fill=(255, 255, 255, 255))
    return im


def main() -> None:
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, "assets", "enemies", "heads")
    os.makedirs(out_dir, exist_ok=True)
    for eid, tier, fly in ROWS:
        img = draw_placeholder(eid, tier, fly)
        path = os.path.join(out_dir, f"{eid}_head.png")
        img.save(path, "PNG")
        print("Wrote", path)
    print("Done.", len(ROWS), "files.")


if __name__ == "__main__":
    main()
