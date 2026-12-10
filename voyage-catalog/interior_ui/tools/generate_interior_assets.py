#!/usr/bin/env python3
"""
Uncharted Waters 2 (MD Remake) - Building Interior UI Pixel Art Generator
Creates bespoke 16th-century aged-paper, mahogany-brass frame, rolled dialogue
scroll (homage to original MD room_05.png), bound ledger page, and vintage
form-control textures inside:
  F:/dsh/voyage-godot/voyage-catalog/interior_ui/assets/ui/

Matches the exact palette of hud/ (Sailing UI) and port_ui/ (Walkable Port UI).
"""

import math
import os
import random
from PIL import Image, ImageDraw

OUT_DIR = r"F:\dsh\voyage-godot\voyage-catalog\interior_ui\assets\ui"
os.makedirs(OUT_DIR, exist_ok=True)

# Exact unified palette from Sailing HUD + Port UI
INK        = (0x26, 0x1A, 0x12, 255)
ESPRESSO   = (0x1B, 0x12, 0x0C, 255)
MAHOG_DK   = (0x34, 0x20, 0x13, 255)
MAHOG_MD   = (0x4D, 0x30, 0x1C, 255)
MAHOG_LT   = (0x6B, 0x45, 0x29, 255)
SEPIA      = (0x5C, 0x3F, 0x26, 255)
BRONZE     = (0x88, 0x62, 0x3A, 255)
TAN        = (0xB6, 0x92, 0x62, 255)
BRASS      = (0xD9, 0xB2, 0x5F, 255)
GOLD_HI    = (0xF2, 0xDC, 0x9B, 255)

PAPER_HI   = (0xF8, 0xF3, 0xE2, 255)
PAPER_LT   = (0xEF, 0xE2, 0xBE, 255)
PAPER_MD   = (0xE4, 0xD2, 0xA6, 255)
PAPER_DK   = (0xD8, 0xC4, 0x96, 255)
PAPER_SH   = (0xD0, 0xBA, 0x8A, 255)
PAPER_DP   = (0xBC, 0xA0, 0x6E, 255)
PAPER_EDGE = (0xA4, 0x86, 0x56, 255)

CRIMSON_HI = (0xB8, 0x42, 0x36, 255)
CRIMSON_LT = (0x9E, 0x34, 0x2A, 255)
CRIMSON_MD = (0x84, 0x28, 0x20, 255)
CRIMSON_DK = (0x66, 0x1C, 0x16, 255)
TRANSP     = (0, 0, 0, 0)


def save(img: Image.Image, name: str):
    img.save(os.path.join(OUT_DIR, name), "PNG")


def put(px, x, y, c, w, h):
    if 0 <= x < w and 0 <= y < h:
        px[x, y] = c


def rivet(px, cx, cy, col=GOLD_HI, w=999, h=999):
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            put(px, cx + dx, cy + dy, INK, w, h)
    put(px, cx, cy, col, w, h)


# 1. Tileable 16-bit Dark Walnut Drafting Desk Backdrop (64x64)
def make_walnut_desk():
    w, h = 64, 64
    img = Image.new("RGBA", (w, h), ESPRESSO)
    px = img.load()
    rng = random.Random(1522)
    # Horizontal aged oak/walnut planks with subtle pixel woodgrain
    for y in range(h):
        plank_seam = (y % 16 == 0)
        plank_hi = (y % 16 == 1)
        for x in range(w):
            if plank_seam:
                px[x, y] = (0x14, 0x0D, 0x08, 255)
            elif plank_hi:
                px[x, y] = (0x2A, 0x1C, 0x12, 255)
            else:
                wave = math.sin(x * 0.19 + (y // 16) * 2.1 + math.sin(y * 0.4))
                if wave > 0.55 and (x + y) % 2 == 0:
                    px[x, y] = (0x26, 0x19, 0x10, 255)
                elif wave < -0.55:
                    px[x, y] = (0x1A, 0x11, 0x0B, 255)
                else:
                    px[x, y] = (0x21, 0x16, 0x0E, 255) if (x + y) % 2 == 0 else (0x1D, 0x13, 0x0C, 255)
                if rng.random() < 0.015:
                    px[x, y] = (0x17, 0x0F, 0x09, 255)
    # Subtle vertical plank join nails
    for py, jx in [(0, 22), (16, 48), (32, 12), (48, 38)]:
        for dy in range(1, 16):
            px[jx, py + dy] = (0x14, 0x0D, 0x08, 255)
    return img


# 2. Carved Mahogany & Antique Brass Gallery Frame (9-slice 64x64, margin 14px, transparent center!)
def make_wood_brass_frame():
    w, h = 64, 64
    img = Image.new("RGBA", (w, h), TRANSP)
    px = img.load()
    border = 11

    for y in range(h):
        for x in range(w):
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d >= border:
                continue
            # Chamfer outer corner
            if (x == 0 or x == w - 1) and (y == 0 or y == h - 1):
                continue
            if d == 0:
                px[x, y] = INK
            elif d == 1:
                px[x, y] = MAHOG_LT if (x < w - 2 and y < h - 2) else ESPRESSO
            elif d in (2, 3, 4, 5):
                # Rich carved mahogany wood molding
                bayer = (x + y) % 2 == 0
                if d == 2:
                    px[x, y] = MAHOG_LT if bayer else MAHOG_MD
                elif d == 5:
                    px[x, y] = MAHOG_DK
                else:
                    px[x, y] = MAHOG_MD if bayer else MAHOG_DK
            elif d == 6:
                px[x, y] = INK
            elif d == 7:
                # Gleaming antique brass inner fillet!
                px[x, y] = GOLD_HI if (x < w - 8 and y < h - 8) else BRONZE
            elif d == 8:
                px[x, y] = BRASS if (x + y) % 2 == 0 else BRONZE
            elif d == 9:
                px[x, y] = INK
            elif d == 10:
                # Subtle inner shadow falling onto pixel room art
                px[x, y] = (0x1A, 0x10, 0x0A, 140)

    # Ornate antique brass corner clasps on all 4 corners!
    corners = [(2, 2, 1, 1), (w - 3, 2, -1, 1), (2, h - 3, 1, -1), (w - 3, h - 3, -1, -1)]
    for cx, cy, dx, dy in corners:
        for k in range(0, 11):
            for t in range(0, 5):
                if k < 5 or t < 4:
                    xx = cx + dx * k
                    yy = cy + dy * t
                    is_edge = (k == 10 or t == 4 or (k >= 5 and t == 3))
                    put(px, xx, yy, INK if is_edge else (GOLD_HI if (k + t) % 2 == 0 and t < 2 else BRASS), w, h)
                    xx2 = cx + dx * t
                    yy2 = cy + dy * k
                    is_edge2 = (k == 10 or t == 4 or (k >= 5 and t == 3))
                    put(px, xx2, yy2, INK if is_edge2 else (GOLD_HI if (k + t) % 2 == 0 and t < 2 else BRASS), w, h)
        rivet(px, cx + dx * 2, cy + dy * 2, PAPER_HI, w, h)

    return img


# 3. Authentic MD Curled-Corner Aged Parchment Dialogue Scroll (96x64, 9-slice margin 16px)
# Direct homage to the iconic Uncharted Waters II curled parchment scroll seen in room_05.png!
def make_rolled_scroll():
    w, h = 96, 64
    img = Image.new("RGBA", (w, h), TRANSP)
    px = img.load()
    rng = random.Random(152205)

    # Organic deckled parchment boundary (subtle 1px waviness along top/bottom edges)
    def top_y(x):
        return 2 + (1 if ((x // 7) % 3 == 0 and 8 < x < w - 12) else 0)

    def bot_y(x):
        return h - 5 - (1 if ((x // 9) % 3 == 1 and 8 < x < w - 16) else 0)

    for y in range(h):
        for x in range(w):
            ty, by = top_y(x), bot_y(x)
            # Bottom-right curled corner cutout
            if x > w - 14 and y > h - 14 and (x - (w - 14)) + (y - (h - 14)) > 14:
                continue
            if x < 2 or x > w - 3 or y < ty or y > by:
                continue

            # Drop shadow below scroll
            if y == by:
                px[x, y] = INK
                if y + 1 < h:
                    px[x, y + 1] = (0x1B, 0x10, 0x0A, 150)
                continue
            if y == ty or x == 2 or x == w - 3:
                px[x, y] = INK
                continue

            dist = min(x - 2, (w - 3) - x, y - ty, by - y)
            bayer = (x + y) % 2 == 0
            if dist == 1:
                px[x, y] = PAPER_HI if (y == ty + 1 or x == 3) else PAPER_EDGE
            elif dist <= 3:
                px[x, y] = PAPER_DK if bayer else PAPER_SH
            elif dist <= 5:
                px[x, y] = PAPER_MD if bayer else PAPER_DK
            else:
                fiber = (y % 5 == 0)
                c = PAPER_LT if (bayer or fiber) else PAPER_MD
                if rng.random() < 0.012:
                    c = PAPER_DK
                px[x, y] = c

    # Inner delicate sepia ruling border
    for x in range(6, w - 14):
        put(px, x, 6, BRONZE if x % 2 == 0 else TAN, w, h)
        put(px, x, h - 9, BRONZE if x % 2 == 0 else TAN, w, h)
    for y in range(6, h - 10):
        put(px, 6, y, BRONZE if y % 2 == 0 else TAN, w, h)
        if y < h - 16:
            put(px, w - 7, y, BRONZE if y % 2 == 0 else TAN, w, h)

    # Classic MD curled-up parchment corner flap at bottom-right!
    cx0, cy0 = w - 15, h - 15
    for dy in range(0, 12):
        for dx in range(0, 12):
            if dx + dy <= 11:
                gx, gy = cx0 + dx, cy0 + dy
                if dx == 0 or dy == 0 or dx + dy == 11:
                    put(px, gx, gy, INK, w, h)
                elif dx + dy <= 4:
                    put(px, gx, gy, PAPER_HI, w, h)
                elif dx + dy <= 8:
                    put(px, gx, gy, PAPER_DK if (dx + dy) % 2 == 0 else PAPER_SH, w, h)
                else:
                    put(px, gx, gy, PAPER_EDGE, w, h)
    # Shadow tucked beneath the fold
    for k in range(1, 11):
        put(px, cx0 - 1, cy0 + k, PAPER_DP, w, h)
        put(px, cx0 + k, cy0 - 1, PAPER_DP, w, h)

    return img


# 4. Open 16th-Century Bound Ledger Page (88x88, 9-slice margin: L=22, R=16, T=16, B=16)
# Features a rich stitched leather book spine on the left + aged rag-paper rulings!
def make_bound_ledger_page():
    w, h = 88, 88
    img = Image.new("RGBA", (w, h), TRANSP)
    px = img.load()
    rng = random.Random(152299)

    spine_w = 12  # Left stitched walnut leather book spine + inner gutter shadow

    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if x < spine_w:
                # Leather bookbinding spine!
                bayer = (x + y) % 2 == 0
                if x == 1:
                    px[x, y] = MAHOG_LT
                elif x in (2, 3, 4):
                    px[x, y] = MAHOG_MD if bayer else MAHOG_DK
                elif x in (5, 6, 7):
                    px[x, y] = MAHOG_LT if bayer else MAHOG_MD
                elif x in (8, 9):
                    px[x, y] = MAHOG_DK
                elif x == 10:
                    px[x, y] = INK
                else:
                    px[x, y] = BRONZE  # Brass binding clasp edge
            else:
                # Aged rag-paper ledger sheet!
                # Gutter crease shadow fading right from spine
                gx = x - spine_w
                dist_r = (w - 2) - x
                dist_v = min(y - 1, (h - 2) - y)
                bayer = (x + y) % 2 == 0
                if gx <= 1:
                    c = PAPER_EDGE
                elif gx <= 3:
                    c = PAPER_DP if bayer else PAPER_SH
                elif gx <= 6:
                    c = PAPER_SH if bayer else PAPER_DK
                elif dist_r <= 2 or dist_v <= 2:
                    c = PAPER_SH if bayer else PAPER_DK
                elif dist_r <= 5 or dist_v <= 5:
                    c = PAPER_DK if bayer else PAPER_MD
                else:
                    # Subtle horizontal antique ledger lines every 12px!
                    if (y - 6) % 12 == 0 and x % 2 == 0:
                        c = PAPER_DK
                    else:
                        c = PAPER_LT if bayer else PAPER_MD
                    if rng.random() < 0.01:
                        c = PAPER_DK
                px[x, y] = c

    # Outer 1px chamfered ink border
    for x in range(1, w - 1):
        px[x, 0] = INK
        px[x, h - 1] = INK
    for y in range(1, h - 1):
        px[0, y] = INK
        px[w - 1, y] = INK

    # Leather spine raised brass bands & gold stitching marks
    for band_y in (10, h - 12):
        for bx in range(1, spine_w - 1):
            px[bx, band_y] = INK
            px[bx, band_y + 1] = GOLD_HI if bx < 6 else BRASS
            px[bx, band_y + 2] = BRONZE
            px[bx, band_y + 3] = INK
    # Fine gold binding cord stitches down the center of the spine
    for sy in range(18, h - 16, 8):
        px[4, sy] = GOLD_HI
        px[5, sy] = BRASS
        px[6, sy] = BRONZE

    # Right page inner sepia frame + right-side brass corner rivets
    for x in range(spine_w + 3, w - 4):
        px[x, 3] = SEPIA
        px[x, h - 4] = SEPIA
    for y in range(3, h - 3):
        px[w - 4, y] = SEPIA
    # Brass rivets on right corners + top/bottom spine corners
    rivet(px, w - 4, 3, GOLD_HI, w, h)
    rivet(px, w - 4, h - 4, GOLD_HI, w, h)
    rivet(px, spine_w + 3, 3, BRASS, w, h)
    rivet(px, spine_w + 3, h - 4, BRASS, w, h)

    # Stacked parchment page thickness lines on far right edge (x = w-3, w-2)
    for y in range(4, h - 4):
        px[w - 2, y] = PAPER_SH if y % 2 == 0 else PAPER_EDGE
        px[w - 3, y] = PAPER_HI

    return img


# 5. Hanging Wooden & Brass Room Nameplate Plaque (64x28, 9-slice margin 10px)
def make_hanging_plaque():
    w, h = 64, 28
    img = Image.new("RGBA", (w, h), TRANSP)
    px = img.load()
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            bayer = (x + y) % 2 == 0
            if y == 1 or x == 1:
                px[x, y] = MAHOG_LT
            elif y == h - 2 or x == w - 2:
                px[x, y] = ESPRESSO
            elif y == 3 or y == h - 4 or x == 3 or x == w - 4:
                px[x, y] = BRASS if (x + y) % 2 == 0 else BRONZE
            else:
                px[x, y] = MAHOG_MD if bayer else MAHOG_DK
    for x in range(1, w - 1):
        px[x, 0] = INK
        px[x, h - 1] = INK
    for y in range(1, h - 1):
        px[0, y] = INK
        px[w - 1, y] = INK
    for rx, ry in [(3, 3), (w - 4, 3), (3, h - 4), (w - 4, h - 4)]:
        rivet(px, rx, ry, GOLD_HI, w, h)
    return img


# 6. Recessed Ivory Writing Input Well for LineEdit / SpinBox / OptionButton (48x32, 9-slice margin 6px)
def make_input_well():
    w, h = 48, 32
    img = Image.new("RGBA", (w, h), TRANSP)
    px = img.load()
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if y == 1 or x == 1:
                px[x, y] = SEPIA
            elif y == 2 or x == 2:
                px[x, y] = PAPER_DK
            elif y == h - 2 or x == w - 2:
                px[x, y] = PAPER_HI
            else:
                px[x, y] = PAPER_HI if (x + y) % 2 == 0 else PAPER_LT
    for x in range(1, w - 1):
        px[x, 0] = INK
        px[x, h - 1] = INK
    for y in range(1, h - 1):
        px[0, y] = INK
        px[w - 1, y] = INK
    return img


# 7. Ornate Antique Brass Horizontal Divider (160x9)
def make_brass_divider():
    w, h = 160, 9
    img = Image.new("RGBA", (w, h), TRANSP)
    px = img.load()
    mid = w // 2
    for x in range(4, w - 4):
        px[x, 4] = BRONZE if x % 2 == 0 else SEPIA
        if 12 < x < w - 12:
            px[x, 3] = BRASS if x % 3 != 0 else TAN
    # End caps
    for ex in (3, w - 4):
        for dy in (-1, 0, 1):
            px[ex, 4 + dy] = INK
        px[ex, 4] = BRASS
    # Center antique diamond medallion
    for dy in range(-3, 4):
        hw = 4 - abs(dy)
        for dx in range(-hw, hw + 1):
            c = INK if abs(dx) == hw else (GOLD_HI if dy < 0 else BRASS)
            px[mid + dx, 4 + dy] = c
    px[mid, 4] = CRIMSON_LT
    return img


# 8. Small UI Controls: Brass Dropdown Arrow, Golden Dialogue Advance Triangle, Scrollbar Parts
def make_small_controls():
    # Dropdown arrow 12x12
    arr = Image.new("RGBA", (12, 12), TRANSP)
    d = ImageDraw.Draw(arr)
    d.polygon([(2, 3), (9, 3), (5, 8)], fill=BRASS, outline=INK)
    d.line([(3, 4), (8, 4)], fill=GOLD_HI)
    save(arr, "arrow_brass_down.png")

    # Classic golden dialogue advance triangle 12x8
    tri = Image.new("RGBA", (12, 8), TRANSP)
    d2 = ImageDraw.Draw(tri)
    d2.polygon([(1, 1), (10, 1), (5, 6)], fill=CRIMSON_LT, outline=INK)
    d2.line([(3, 2), (8, 2)], fill=GOLD_HI)
    save(tri, "prompt_tri_gold.png")

    # Slim antique brass scrollbar grabber (10x24, 9-slice margin 4px)
    gr = Image.new("RGBA", (10, 24), TRANSP)
    px = gr.load()
    for y in range(1, 23):
        for x in range(1, 9):
            px[x, y] = GOLD_HI if x == 2 else (BRONZE if x >= 7 else BRASS)
    for x in range(1, 9):
        px[x, 0] = INK
        px[x, 23] = INK
    for y in range(1, 23):
        px[0, y] = INK
        px[9, y] = INK
    save(gr, "scroll_grabber_brass.png")

    # Walnut scrollbar track (10x24)
    tr = Image.new("RGBA", (10, 24), TRANSP)
    pxt = tr.load()
    for y in range(24):
        for x in range(10):
            pxt[x, y] = INK if x in (0, 9) else (PAPER_DP if (x + y) % 2 == 0 else PAPER_SH)
    save(tr, "scroll_track_walnut.png")


def make_spin_updown():
    img = Image.new("RGBA", (14, 22), TRANSP)
    draw = ImageDraw.Draw(img)
    draw.polygon([(6, 1), (7, 1), (12, 8), (12, 9), (1, 9), (1, 8)], fill=INK)
    draw.polygon([(6, 3), (7, 3), (10, 8), (3, 8)], fill=BRASS)
    draw.line([(6, 4), (4, 7)], fill=GOLD_HI)
    draw.line([(5, 8), (10, 8)], fill=BRONZE)

    draw.polygon([(1, 12), (12, 12), (12, 13), (7, 20), (6, 20), (1, 13)], fill=INK)
    draw.polygon([(3, 13), (10, 13), (7, 18), (6, 18)], fill=BRASS)
    draw.line([(4, 13), (9, 13)], fill=GOLD_HI)
    draw.line([(8, 16), (7, 18)], fill=BRONZE)
    return img


def main():
    print("Generating bespoke 16th-century Building Interior UI textures...")
    save(make_walnut_desk(), "bg_walnut_desk.png")
    save(make_wood_brass_frame(), "frame_wood_brass_9slice.png")
    save(make_rolled_scroll(), "panel_scroll_rolled.png")
    save(make_bound_ledger_page(), "panel_ledger_page.png")
    save(make_hanging_plaque(), "plaque_hanging_9slice.png")
    save(make_input_well(), "input_parchment_9slice.png")
    save(make_brass_divider(), "divider_brass_ornate.png")
    make_small_controls()
    save(make_spin_updown(), "spin_updown.png")
    print(f"Done! Saved all interior UI textures -> {OUT_DIR}")


if __name__ == "__main__":
    main()
