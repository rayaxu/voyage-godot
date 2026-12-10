#!/usr/bin/env python3
"""
Pixel-exact renderer for the 16th-Century Building Interior UI Showcase
Uses the ACTUAL MD room art, portraits, and shop_items.png from voyage-catalog!
Outputs 4 showcase screens into h:/AI/interior_ui_preview/renders/:
  1. render_interior_palace_pc.png     (PC 16:9 - Otto & Henry VIII Story Mode, direct contrast to screenshot 1)
  2. render_interior_market_pc.png     (PC 16:9 - Joao Lisbon Royal Market High-Density Ledger, direct contrast to screenshot 2)
  3. render_interior_tavern_s23u.png   (Samsung S23 Ultra 19.3:9 - Red Whale Tavern + Lucia + Officer Cards)
  4. render_interior_outfitter_s23u.png(Samsung S23 Ultra 19.3:9 - 02:00 AM Secret Outfitter with real shop_items.png)
"""

import os
from PIL import Image, ImageDraw, ImageFont

VC_DIR   = r"F:\dsh\voyage-godot\voyage-catalog"
INT_TEX  = os.path.join(VC_DIR, "interior_ui", "assets", "ui")
PORT_TEX = os.path.join(VC_DIR, "port_ui", "assets", "ui")
ART_DIR  = os.path.join(VC_DIR, "art")
OUT_DIR  = r"h:\AI\interior_ui_preview\renders"
os.makedirs(OUT_DIR, exist_ok=True)

INK       = (0x26, 0x1A, 0x12, 255)
SEPIA     = (0x5C, 0x3F, 0x26, 255)
BRONZE    = (0x88, 0x62, 0x3A, 255)
BRASS     = (0xD9, 0xB2, 0x5F, 255)
GOLD_HI   = (0xF2, 0xDC, 0x9B, 255)
PAPER_HI  = (0xF8, 0xF3, 0xE2, 255)
PAPER_LT  = (0xEF, 0xE2, 0xBE, 255)
PAPER_DK  = (0xD8, 0xC4, 0x96, 255)
CRIMSON   = (0x8B, 0x2B, 0x22, 255)
GREEN     = (0x20, 0x65, 0x20, 255)
BAR_BG    = (0xB8, 0x9D, 0x6B, 255)

_CACHE = {}
_FONTS = {}


def tex(name: str) -> Image.Image:
    if name not in _CACHE:
        fn = name if name.endswith(".png") else name + ".png"
        for d in (INT_TEX, PORT_TEX):
            p = os.path.join(d, fn)
            if os.path.exists(p):
                _CACHE[name] = Image.open(p).convert("RGBA")
                break
    return _CACHE[name]


def art(rel_path: str) -> Image.Image:
    key = "art:" + rel_path
    if key not in _CACHE:
        _CACHE[key] = Image.open(os.path.join(ART_DIR, rel_path)).convert("RGBA")
    return _CACHE[key]


def font(size: int):
    if size not in _FONTS:
        for fp in [r"C:\Windows\Fonts\simsun.ttc", r"C:\Windows\Fonts\mingliub.ttc"]:
            if os.path.exists(fp):
                _FONTS[size] = ImageFont.truetype(fp, size)
                break
    return _FONTS[size]


def draw_text(img, xy, text, size, color, anchor="la", bold=False, shadow=None):
    d = ImageDraw.Draw(img)
    d.fontmode = "1"
    f = font(size)
    if shadow:
        d.text((xy[0] + 1, xy[1] + 1), text, font=f, fill=shadow, anchor=anchor)
    d.text(xy, text, font=f, fill=color, anchor=anchor)
    if bold and size >= 15:
        d.text((xy[0] + 1, xy[1]), text, font=f, fill=color, anchor=anchor)


def draw_9slice(dst, box, tex_name, ml, mt=None, mr=None, mb=None):
    if mt is None: mt = ml
    if mr is None: mr = ml
    if mb is None: mb = mt
    x0, y0, w, h = box
    src = tex(tex_name)
    sw, sh = src.size
    ml = min(ml, w // 2, sw // 2 - 1)
    mr = min(mr, w // 2, sw // 2 - 1)
    mt = min(mt, h // 2, sh // 2 - 1)
    mb = min(mb, h // 2, sh // 2 - 1)
    cw, ch = sw - ml - mr, sh - mt - mb
    dw, dh = w - ml - mr, h - mt - mb

    patch = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    patch.paste(src.crop((0, 0, ml, mt)), (0, 0))
    patch.paste(src.crop((sw - mr, 0, sw, mt)), (w - mr, 0))
    patch.paste(src.crop((0, sh - mb, ml, sh)), (0, h - mb))
    patch.paste(src.crop((sw - mr, sh - mb, sw, sh)), (w - mr, h - mb))

    top_t = src.crop((ml, 0, sw - mr, mt))
    bot_t = src.crop((ml, sh - mb, sw - mr, sh))
    for tx in range(0, dw, cw):
        tw = min(cw, dw - tx)
        patch.paste(top_t.crop((0, 0, tw, mt)), (ml + tx, 0))
        patch.paste(bot_t.crop((0, 0, tw, mb)), (ml + tx, h - mb))

    left_t = src.crop((0, mt, ml, sh - mb))
    right_t = src.crop((sw - mr, mt, sw, sh - mb))
    for ty in range(0, dh, ch):
        th = min(ch, dh - ty)
        patch.paste(left_t.crop((0, 0, ml, th)), (0, mt + ty))
        patch.paste(right_t.crop((0, 0, mr, th)), (w - mr, mt + ty))

    mid_t = src.crop((ml, mt, sw - mr, sh - mb))
    for ty in range(0, dh, ch):
        th = min(ch, dh - ty)
        for tx in range(0, dw, cw):
            tw = min(cw, dw - tx)
            patch.paste(mid_t.crop((0, 0, tw, th)), (ml + tx, mt + ty))

    dst.alpha_composite(patch, (x0, y0))


def fill_walnut_desk(canvas):
    tile = tex("bg_walnut_desk")
    tw, th = tile.size
    for y in range(0, canvas.height, th):
        for x in range(0, canvas.width, tw):
            canvas.paste(tile, (x, y))


def blit_cover(canvas, box, src_img: Image.Image, v_bias=0.5):
    x0, y0, w, h = box
    sw, sh = src_img.size
    scale = max(w / sw, h / sh)
    nw, nh = int(round(sw * scale)), int(round(sh * scale))
    resized = src_img.resize((nw, nh), Image.NEAREST)
    cx = max(0, (nw - w) // 2)
    cy = max(0, int((nh - h) * v_bias))
    canvas.paste(resized.crop((cx, cy, cx + w, cy + h)), (x0, y0))


def blit_contain(canvas, box, src_img: Image.Image):
    x0, y0, w, h = box
    sw, sh = src_img.size
    scale = min(w / sw, h / sh)
    nw, nh = max(1, int(round(sw * scale))), max(1, int(round(sh * scale)))
    resized = src_img.resize((nw, nh), Image.NEAREST)
    canvas.alpha_composite(resized, (x0 + (w - nw) // 2, y0 + (h - nh) // 2))


def draw_meter(canvas, x, y, w, h, ratio, fill_col=BRONZE):
    d = ImageDraw.Draw(canvas)
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=BAR_BG, outline=INK)
    fw = max(1, int((w - 2) * max(0.0, min(1.0, ratio))))
    d.rectangle((x + 1, y + 1, x + fw, y + h - 2), fill=fill_col)
    d.line((x + 1, y + 1, x + fw, y + 1), fill=GOLD_HI)


def draw_top_ribbon(canvas, sl, st, sr, title, meta, show_purse=True, gold="12,480G", cargo="舱34/120"):
    w = canvas.width - sl - sr
    h = 38
    draw_9slice(canvas, (sl, st, w, h), "panel_parchment_chart", 12)
    canvas.alpha_composite(tex("crest_portugal").resize((18, 22), Image.NEAREST), (sl + 10, st + 8))
    draw_text(canvas, (sl + 34, st + 19), title, 14, INK, anchor="lm")
    draw_text(canvas, (sl + 186, st + 19), meta, 12, SEPIA, anchor="lm")

    # Right compact utility pills
    ux = sl + w - 10
    for ulbl in ("菜单", "像素", "存档", "航海士"):
        uw = 46 if len(ulbl) == 2 else 54
        ux -= uw
        draw_9slice(canvas, (ux, st + 7, uw, 24), "btn_normal", 6)
        draw_text(canvas, (ux + uw // 2, st + 19), ulbl, 11, INK, anchor="mm")
        ux -= 4

    if show_purse:
        ux -= 10
        # Crew, Water, Food, Cargo, Gold right to left
        for ic_n, val, col in [("icon_crew", "20", INK), ("icon_water", "18", CRIMSON), ("icon_food", "24", CRIMSON)]:
            ux -= 38
            canvas.alpha_composite(tex(ic_n), (ux, st + 11))
            draw_text(canvas, (ux + 18, st + 19), val, 12, col, anchor="lm")
        ux -= 64
        draw_text(canvas, (ux, st + 19), cargo, 12, SEPIA, anchor="lm")
        ux -= 74
        canvas.alpha_composite(tex("icon_gold"), (ux, st + 11))
        draw_text(canvas, (ux + 17, st + 19), gold, 12, CRIMSON, anchor="lm")
    return st + h + 8


def draw_s23u_guides(canvas, sl, st, sr, sb):
    ov = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    w, h = canvas.size
    tint = (217, 178, 95, 32)
    od.rectangle((0, 0, sl - 1, h), fill=tint)
    od.rectangle((w - sr, 0, w, h), fill=tint)
    for x in range(sl, w - sr, 8):
        od.line((x, st, min(x + 4, w - sr), st), fill=(242, 220, 155, 200))
        od.line((x, h - sb, min(x + 4, w - sr), h - sb), fill=(242, 220, 155, 200))
    for y in range(st, h - sb, 8):
        od.line((sl, y, sl, min(y + 4, h - sb)), fill=(242, 220, 155, 200))
        od.line((w - sr, y, w - sr, min(y + 4, h - sb)), fill=(242, 220, 155, 200))
    od.ellipse((6, h // 2 - 10, 26, h // 2 + 10), fill=(10, 10, 12, 255), outline=(220, 80, 68, 255), width=2)
    od.rounded_rectangle((w // 2 - 72, h - 7, w // 2 + 72, h - 4), radius=2, fill=(255, 255, 255, 165))
    canvas.alpha_composite(ov)


def wrap_s23u(screen_img, caption):
    sw, sh = screen_img.size
    px, py = 26, 20
    frame = Image.new("RGBA", (sw + px * 2, sh + py * 2 + 26), (22, 18, 16, 255))
    d = ImageDraw.Draw(frame)
    d.rounded_rectangle((6, 6, sw + px * 2 - 7, sh + py * 2 - 7), radius=14, fill=(44, 42, 46, 255), outline=(128, 120, 110, 255), width=2)
    d.rounded_rectangle((12, 12, sw + px * 2 - 13, sh + py * 2 - 13), radius=10, fill=(10, 10, 12, 255))
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius=8, fill=255)
    frame.paste(screen_img, (px, py), mask)
    d.ellipse((px + 8, py + sh // 2 - 8, px + 24, py + sh // 2 + 8), fill=(8, 8, 10, 255), outline=(45, 48, 56, 255), width=1)
    draw_text(frame, (frame.width // 2, sh + py * 2 + 12), caption, 12, PAPER_LT, anchor="mm")
    return frame


# ---------------------------------------------------------------------------
# RENDER 1: PC 16:9 - Story Mode (Palace Audience with Henry VIII — Direct Contrast to Screenshot 1!)
# ---------------------------------------------------------------------------
def render_palace_story_pc():
    w, h = 960, 540
    sl, st, sr, sb = 10, 8, 10, 8
    canvas = Image.new("RGBA", (w, h), INK)
    fill_walnut_desk(canvas)

    y = draw_top_ribbon(canvas, sl, st, sr, "伦敦王宫 · 谒见厅", "1522年5月17日 · 奥托·斯宾诺拉", show_purse=False)

    # Upper Full-Width Mahogany & Brass Gallery Frame (showing original MD palace art cleanly!)
    scroll_h = 148
    frame_h = (h - sb - scroll_h - 8) - y
    frame_w = w - sl - sr
    # Center-frame a crisp wide gallery viewport (keep palace nicely proportioned, dark velvet matte on sides if super wide)
    palace_box = (sl + 10, y + 10, frame_w - 20, frame_h - 20)
    blit_cover(canvas, palace_box, art("story/lisbon_trial.png"), v_bias=0.02)
    draw_9slice(canvas, (sl, y, frame_w, frame_h), "frame_wood_brass_9slice", 14)

    # Hanging mahogany & brass room signboard top-left
    draw_9slice(canvas, (sl + 18, y + 16, 152, 26), "plaque_hanging_9slice", 10, 8)
    draw_text(canvas, (sl + 94, y + 29), "伦敦王宫 · 谒见厅", 12, GOLD_HI, anchor="mm")

    # Subtle top-right chapter pill
    draw_9slice(canvas, (sl + frame_w - 134, y + 16, 116, 26), "plaque_hanging_9slice", 10, 8)
    draw_text(canvas, (sl + frame_w - 76, y + 29), "第一章 · 皇家私掠", 11, PAPER_LT, anchor="mm")

    # Lower Full-Width Curled-Corner Rolled Parchment Dialogue Scroll!
    sy = y + frame_h + 8
    draw_9slice(canvas, (sl, sy, frame_w, scroll_h), "panel_scroll_rolled", 16, 14, 20, 18)

    # Framed Original MD Henry VIII Portrait (40x48 scaled 2x = 80x96!)
    px0, py0 = sl + 20, sy + 18
    p_in = (px0 + 9, py0 + 9, 80, 96)
    blit_cover(canvas, p_in, art("story/henry.png"))
    draw_9slice(canvas, (px0, py0, 98, 114), "frame_wood_brass_9slice", 14)

    # Speaker Nameplate + Wax Seal + Brass Divider
    tx = px0 + 114
    canvas.alpha_composite(tex("wax_seal_crimson").resize((22, 22), Image.NEAREST), (tx, sy + 18))
    draw_text(canvas, (tx + 28, sy + 20), "亨利八世", 16, CRIMSON, bold=True)
    draw_text(canvas, (tx + 106, sy + 24), "英格兰国王", 12, BRONZE)
    canvas.alpha_composite(tex("divider_brass_ornate"), (tx, sy + 44))

    # Crisp Multi-Line Literary Dialogue (ZERO literal " / " slashes!)
    lines = [
        "哦，来得好！",
        "今日召卿前来，不为别事，",
        "乃是看重卿的才干，有要事相托。",
    ]
    ly = sy + 60
    for ln in lines:
        draw_text(canvas, (tx + 2, ly), ln, 16, INK)
        ly += 24

    # Classic blinking advance triangle beside curled corner
    canvas.alpha_composite(tex("prompt_tri_gold"), (sl + frame_w - 164, sy + scroll_h - 24))

    # Right tactile action buttons (no awkward bottom PortDock cutting across the red carpet!)
    bx = sl + frame_w - 144
    draw_9slice(canvas, (bx, sy + 32, 118, 42), "btn_crimson_normal", 10)
    draw_text(canvas, (bx + 59, sy + 53), "继续剧情", 13, PAPER_HI, anchor="mm", shadow=(0x4C, 0x14, 0x0E, 255))
    draw_9slice(canvas, (bx, sy + 82, 118, 34), "btn_normal", 10)
    draw_text(canvas, (bx + 59, sy + 99), "回顾前文", 12, SEPIA, anchor="mm")

    return canvas


# ---------------------------------------------------------------------------
# Helper: Facility Split Skeleton (Left Room + Rolled Scroll + Clean 5-Dock | Right Leather-Bound Ledger)
# ---------------------------------------------------------------------------
def build_facility_base(w, h, s23u, top_title, top_meta, room_art_path, room_plaque, npc_portrait_img, npc_name, npc_lines, ledger_icon, ledger_title, ledger_sub, tabs, active_tab):
    sl, st, sr, sb = (34, 10, 26, 14) if s23u else (10, 8, 10, 8)
    canvas = Image.new("RGBA", (w, h), INK)
    fill_walnut_desk(canvas)
    y0 = draw_top_ribbon(canvas, sl, st, sr, top_title, top_meta, show_purse=True)

    avail_w = w - sl - sr
    avail_h = h - sb - y0
    gap = 10
    left_w = int(avail_w * (0.435 if s23u else 0.445))
    right_w = avail_w - left_w - gap

    # --- LEFT COLUMN ---
    dock_h = 56 if s23u else 50
    scroll_h = 98 if s23u else 94
    room_h = avail_h - dock_h - scroll_h - 16

    # 1. Carved Mahogany Room Frame (crisp 1.5:1 ratio matching MD room art!)
    blit_cover(canvas, (sl + 10, y0 + 10, left_w - 20, room_h - 20), art(room_art_path), v_bias=0.45)
    draw_9slice(canvas, (sl, y0, left_w, room_h), "frame_wood_brass_9slice", 14)
    draw_9slice(canvas, (sl + 16, y0 + 14, 148, 24), "plaque_hanging_9slice", 10, 8)
    draw_text(canvas, (sl + 90, y0 + 26), room_plaque, 12, GOLD_HI, anchor="mm")

    # 2. Curled-Corner Proprietor Rolled Scroll
    sy = y0 + room_h + 8
    draw_9slice(canvas, (sl, sy, left_w, scroll_h), "panel_scroll_rolled", 16, 14, 20, 18)
    draw_9slice(canvas, (sl + 14, sy + 13, 56, 66), "panel_parchment_inset", 8)
    blit_contain(canvas, (sl + 18, sy + 17, 48, 58), npc_portrait_img)
    draw_text(canvas, (sl + 78, sy + 16), npc_name, 12, CRIMSON)
    ly = sy + 35
    for ln in npc_lines:
        draw_text(canvas, (sl + 78, ly), ln, 12, INK)
        ly += 18

    # 3. Clean Non-Overlapping Bottom 5-Button Navigation Dock!
    dy = sy + scroll_h + 8
    dgap = 5 if s23u else 4
    sail_extra = 10
    std_w = (left_w - 4 * dgap - sail_extra) // 5
    dx = sl
    dock_items = [
        ("返回", "icon_enter", False),
        ("速行", "icon_quicknav", False),
        ("船队", "icon_fleet", False),
        ("日志", "icon_logbook", False),
        ("出航", "icon_sail", True),
    ]
    for idx, (dlbl, dic, is_c) in enumerate(dock_items):
        bw = (left_w - (dx - sl)) if idx == 4 else std_w
        draw_9slice(canvas, (dx, dy, bw, dock_h), "btn_crimson_normal" if is_c else "btn_normal", 10)
        ic = tex(dic)
        if s23u:
            ic = ic.resize((18, 18), Image.NEAREST)
        canvas.alpha_composite(ic, (dx + (bw - ic.width) // 2, dy + (11 if s23u else 9)))
        draw_text(canvas, (dx + bw // 2, dy + dock_h - 14), dlbl, 12, PAPER_HI if is_c else INK, anchor="mm",
                  shadow=(0x4C, 0x14, 0x0E, 255) if is_c else None)
        dx += bw + dgap

    # --- RIGHT COLUMN: Full-Height Leather-Bound High-Density Aged Parchment Ledger! ---
    rx = sl + left_w + gap
    draw_9slice(canvas, (rx, y0, right_w, avail_h), "panel_ledger_page", 22, 16, 16, 16)

    # Ledger Header
    lx = rx + 24
    lw = right_w - 38
    canvas.alpha_composite(tex(ledger_icon).resize((20, 20), Image.NEAREST), (lx, y0 + 13))
    draw_text(canvas, (lx + 26, y0 + 11), ledger_title, 15, INK, bold=True)
    draw_text(canvas, (lx + 26, y0 + 29), ledger_sub, 11, SEPIA)
    canvas.alpha_composite(tex("wax_seal_crimson"), (lx + lw - 24, y0 + 12))

    # Ornate Brass Rule Divider
    div = tex("divider_brass_ornate")
    canvas.alpha_composite(div, (lx + (lw - div.width) // 2, y0 + 46))

    # Tabs Row
    ty = y0 + 58
    if tabs:
        tgap = 4
        tw = (lw - tgap * (len(tabs) - 1)) // len(tabs)
        tx = lx
        for tid, tlbl in tabs:
            draw_9slice(canvas, (tx, ty, tw, 28), "btn_active" if tid == active_tab else "btn_normal", 8)
            draw_text(canvas, (tx + tw // 2, ty + 14), tlbl, 12, INK, anchor="mm")
            tx += tw + tgap
        body_y = ty + 34
    else:
        body_y = ty + 2

    return canvas, (lx, body_y, lw, y0 + avail_h - 14 - body_y), (sl, st, sr, sb)


# ---------------------------------------------------------------------------
# RENDER 2: PC 16:9 - Lisbon Royal Market High-Density Ledger (Direct Contrast to Screenshot 2!)
# ---------------------------------------------------------------------------
def render_market_pc():
    canvas, (lx, by, lw, bh), _ = build_facility_base(
        960, 540, False,
        "里斯本 · 皇家交易所", "1522年5月17日 14:00 · 约翰·法雷尔",
        "lisbon/market.png", "里斯本 · 皇家交易所",
        tex("portrait_merchant"), "交易所老板",
        ["“今日里斯本岩盐丰收，行情低至 88%！", "运往塞维利亚或北欧诸港，必能获利颇丰。”"],
        "icon_market", "皇家交易所账簿", "商业度 840 · 物价 102% · 旗舰：赫尔墨斯II号",
        [("buy", "本港出售 (5)"), ("sell", "高价收购 (4)"), ("invest", "商业投资")], "buy",
    )

    # Compact Cargo + Quick-Qty Control Bar
    draw_9slice(canvas, (lx, by, lw, 30), "panel_parchment_inset", 8)
    draw_text(canvas, (lx + 10, by + 15), "货舱 34 / 120", 12, INK, anchor="lm")
    draw_meter(canvas, lx + 96, by + 11, 84, 8, 34 / 120.0)
    draw_text(canvas, (lx + 190, by + 15), "交易量:", 11, SEPIA, anchor="lm")
    qx = lx + 236
    for ql, act in [("×1", False), ("×5", True), ("×10", False), ("满仓", False)]:
        qw = 42 if ql != "满仓" else 48
        draw_9slice(canvas, (qx, by + 4, qw, 22), "btn_active" if act else "btn_normal", 6)
        draw_text(canvas, (qx + qw // 2, by + 15), ql, 11, INK, anchor="mm")
        qx += qw + 4

    # High-Density Multi-Column Trade Table (ZERO useless "—" rows!)
    ty = by + 36
    cols = [(lx + 8, "交易品"), (lx + 106, "行情"), (lx + 162, "买价"), (lx + 216, "卖价"), (lx + 266, "持有"), (lx + lw - 114, "快捷交易")]
    for cx, ch in cols:
        draw_text(canvas, (cx, ty + 2), ch, 11, BRONZE)
    d = ImageDraw.Draw(canvas)
    d.line((lx + 4, ty + 18, lx + lw - 4, ty + 18), fill=BRONZE)

    goods = [
        ("岩盐 ★特产", "88% ↓",  "24G", "20G", "14箱", GREEN, True),
        ("杏仁 ★特产", "96% ↓",  "48G", "42G", "10箱", GREEN, True),
        ("橄榄油",     "102%",   "78G", "70G", "6箱",  INK,   False),
        ("葡萄酒",     "104% ↑", "92G", "84G", "4箱",  CRIMSON, False),
        ("羊毛",       "98%",    "64G", "58G", "0箱",  INK,   False),
    ]
    ry = ty + 22
    rh = 32
    for nm, pct, buy, sell, own, pcol, spec in goods:
        draw_9slice(canvas, (lx, ry, lw, rh), "panel_parchment_inset", 6)
        draw_text(canvas, (lx + 8, ry + 16), nm, 12, CRIMSON if spec else INK, anchor="lm")
        draw_text(canvas, (lx + 106, ry + 16), pct, 12, pcol, anchor="lm")
        draw_text(canvas, (lx + 162, ry + 16), buy, 12, INK, anchor="lm")
        draw_text(canvas, (lx + 216, ry + 16), sell, 12, SEPIA, anchor="lm")
        draw_text(canvas, (lx + 266, ry + 16), own, 12, INK, anchor="lm")
        bx = lx + lw - 116
        draw_9slice(canvas, (bx, ry + 4, 52, 24), "btn_normal", 6)
        draw_text(canvas, (bx + 26, ry + 16), "买 5", 11, INK, anchor="mm")
        draw_9slice(canvas, (bx + 56, ry + 4, 52, 24), "btn_normal" if own != "0箱" else "btn_closed", 6)
        draw_text(canvas, (bx + 82, ry + 16), "卖 5", 11, INK if own != "0箱" else SEPIA, anchor="mm")
        ry += rh + 4

    # High-Demand Buyback Reference Strip (replaces the old 9-row "—" spam with 2 compact high-value lines!)
    ry += 4
    draw_9slice(canvas, (lx, ry, lw, 46), "panel_parchment_chart", 8)
    draw_text(canvas, (lx + 10, ry + 12), "本港高价收购参考（输入品）：", 11, BRONZE)
    draw_text(canvas, (lx + 10, ry + 29), "烟草 收220G ↑   茶 收200G ↑   丁香 收138G ↑   肉豆蔻 收94G ↑", 12, CRIMSON)

    # Pinned Ledger Footer Actions
    fy = by + bh - 34
    draw_9slice(canvas, (lx, fy, 134, 32), "btn_normal", 8)
    draw_text(canvas, (lx + 67, fy + 16), "各港物价走势", 12, SEPIA, anchor="mm")
    draw_9slice(canvas, (lx + lw - 246, fy, 114, 32), "btn_active", 8)
    draw_text(canvas, (lx + lw - 189, fy + 16), "一键满仓岩盐", 12, INK, anchor="mm")
    draw_9slice(canvas, (lx + lw - 124, fy, 124, 32), "btn_crimson_normal", 8)
    draw_text(canvas, (lx + lw - 62, fy + 16), "全部清仓卖出", 12, PAPER_HI, anchor="mm", shadow=(0x4C, 0x14, 0x0E, 255))

    return canvas


# ---------------------------------------------------------------------------
# RENDER 3: Samsung S23 Ultra 19.3:9 - Red Whale Tavern (Lucia + Rocco Officer Card!)
# ---------------------------------------------------------------------------
def render_tavern_s23u():
    canvas, (lx, by, lw, bh), safe = build_facility_base(
        1158, 540, True,
        "里斯本 · 红鲸亭酒馆", "1522年5月17日 18:30 · 约翰·法雷尔",
        "lisbon/tavern.png", "红鲸亭 · 酒馆",
        art("story/lucia.png"), "吧女 · 露琪亚",
        ["“哎呀，约翰！你可算回来了——", "先喝杯马德拉葡萄酒，水手们正聊新航路呢！”"],
        "icon_tavern", "红鲸亭 · 招募与情报账簿", "在籍水手 20 / 36 · 舰队士气 96% · 葡萄牙海员云集",
        [("crew", "招募与请客"), ("officers", "会见航海士 (2)"), ("rumors", "酒馆传闻")], "officers",
    )

    # Top Morale + Quick Crew Strip
    draw_9slice(canvas, (lx, by, lw, 38), "panel_parchment_inset", 8)
    draw_text(canvas, (lx + 10, by + 19), "水手 20/36 · 士气 96%", 12, INK, anchor="lm")
    draw_meter(canvas, lx + 162, by + 15, 92, 8, 0.96, GREEN)
    draw_9slice(canvas, (lx + lw - 216, by + 5, 102, 28), "btn_normal", 8)
    draw_text(canvas, (lx + lw - 165, by + 19), "招募水手 +5", 12, INK, anchor="mm")
    draw_9slice(canvas, (lx + lw - 108, by + 5, 100, 28), "btn_normal", 8)
    draw_text(canvas, (lx + lw - 58, by + 19), "请客打听 80G", 12, SEPIA, anchor="mm")

    # High-Density Officer Profile Card #1 (Rocco Alemkel using REAL art/story/rocco.png!)
    oy = by + 46
    oh = 114
    draw_9slice(canvas, (lx, oy, lw, oh), "panel_parchment_inset", 8)
    draw_9slice(canvas, (lx + 10, oy + 12, 68, 82), "frame_wood_brass_9slice", 10)
    blit_contain(canvas, (lx + 16, oy + 18, 56, 70), art("story/rocco.png"))

    draw_text(canvas, (lx + 88, oy + 12), "洛克·阿莱姆克尔", 15, INK, bold=True)
    draw_text(canvas, (lx + 216, oy + 15), "航海 Lv.30 · 战斗 Lv.32 · 忠诚 100", 12, CRIMSON)
    draw_text(canvas, (lx + 88, oy + 36), "统率 75   航海 82   知识 84   直觉 90", 12, SEPIA)
    draw_text(canvas, (lx + 88, oy + 56), "勇气 93   剑术 92   魅力 70   运气 70", 12, SEPIA)
    draw_text(canvas, (lx + 88, oy + 78), "“老汉跟着公爵大人闯荡半生，少爷只管掌舵！”", 12, BRONZE)

    draw_9slice(canvas, (lx + lw - 118, oy + 12, 108, 34), "btn_active", 8)
    draw_text(canvas, (lx + lw - 64, oy + 29), "任命大副", 12, INK, anchor="mm")
    draw_9slice(canvas, (lx + lw - 118, oy + 52, 108, 34), "btn_normal", 8)
    draw_text(canvas, (lx + lw - 64, oy + 69), "请喝一杯", 12, SEPIA, anchor="mm")

    # Officer Profile Card #2 (Enrico Malioni)
    oy2 = oy + oh + 8
    draw_9slice(canvas, (lx, oy2, lw, oh), "panel_parchment_inset", 8)
    draw_9slice(canvas, (lx + 10, oy2 + 12, 68, 82), "frame_wood_brass_9slice", 10)
    enrico_p = art("story/enrico.png") if os.path.exists(os.path.join(ART_DIR, "story/enrico.png")) else tex("portrait_merchant")
    blit_contain(canvas, (lx + 16, oy2 + 18, 56, 70), enrico_p)

    draw_text(canvas, (lx + 88, oy2 + 12), "恩里科·马廖尼", 15, INK, bold=True)
    draw_text(canvas, (lx + 206, oy2 + 15), "航海 Lv.1 · 传教士学者 · 月薪 120G", 12, BRONZE)
    draw_text(canvas, (lx + 88, oy2 + 36), "统率 66   航海 48   知识 93   直觉 55", 12, SEPIA)
    draw_text(canvas, (lx + 88, oy2 + 56), "勇气 62   剑术 48   魅力 82   运气 100", 12, SEPIA)
    draw_text(canvas, (lx + 88, oy2 + 78), "“愿随提督远航东方，探访传说中的黄金国日本。”", 12, BRONZE)

    draw_9slice(canvas, (lx + lw - 118, oy2 + 12, 108, 34), "btn_crimson_normal", 8)
    draw_text(canvas, (lx + lw - 64, oy2 + 29), "邀请入伙", 12, PAPER_HI, anchor="mm", shadow=(0x4C, 0x14, 0x0E, 255))
    draw_9slice(canvas, (lx + lw - 118, oy2 + 52, 108, 34), "btn_normal", 8)
    draw_text(canvas, (lx + lw - 64, oy2 + 69), "请喝一杯 30G", 12, SEPIA, anchor="mm")

    # Pinned Footer
    fy = by + bh - 36
    draw_9slice(canvas, (lx, fy, 152, 34), "btn_normal", 8)
    draw_text(canvas, (lx + 76, fy + 17), "赠予露琪亚礼物", 12, CRIMSON, anchor="mm")
    draw_9slice(canvas, (lx + lw - 140, fy, 140, 34), "btn_normal", 8)
    draw_text(canvas, (lx + lw - 70, fy + 17), "查看全舰队名册", 12, INK, anchor="mm")

    draw_s23u_guides(canvas, *safe)
    return canvas


# ---------------------------------------------------------------------------
# RENDER 4: Samsung S23 Ultra 19.3:9 - 02:00 AM Secret Outfitter with REAL shop_items.png!
# ---------------------------------------------------------------------------
def render_outfitter_s23u():
    canvas, (lx, by, lw, bh), safe = build_facility_base(
        1158, 540, True,
        "里斯本 · 航海道具店", "1522年5月17日 02:00 秘宝夜 · 约翰·法雷尔",
        "lisbon/outfitter.png", "道具店 · 02:00 秘宝",
        tex("portrait_merchant"), "道具店掌柜（压低声音）",
        ["“嘘……唯有凌晨两点才敢摆出来的秘宝！", "圣骑士板甲与黄金星盘，提督可要掌掌眼？”"],
        "icon_itemshop", "航海装备与凌晨秘宝柜", "背囊 3 / 8 · 当前武器：细剑 · 护甲：皮甲",
        [("buy", "秘宝与装备 (4)"), ("sell", "变卖持有物 (3)"), ("equip", "装备更换")], "buy",
    )

    atlas = art("shop_items.png")
    def shop_icon(item_id):
        col, row = item_id % 10, item_id // 10
        return atlas.crop((col * 32, row * 32, col * 32 + 32, row * 32 + 32))

    # 4 high-density visual equipment cards using REAL 32x32 shop_items.png sprites!
    catalog = [
        (16, "圣骑士板甲  ★ 凌晨秘宝", "【02:00限定】甲板单挑防御 +38 · 葡萄牙王室锻造", "9,800G", True),
        (21, "黄金星盘    ★ 凌晨秘宝", "【02:00限定】极精准测量经纬度 · 远洋探索利器",   "8,200G", True),
        (24, "镀金望远镜",             "远洋瞭望仪 · 大幅扩展海上港湾与敌舰视野",         "3,600G", False),
        (4,  "托莱多西洋剑",           "西班牙精钢细剑 · 甲板单挑攻击 +18",               "4,500G", False),
    ]
    ry = by + 4
    rh = 64
    for iid, nm, desc, price, secret in catalog:
        draw_9slice(canvas, (lx, ry, lw, rh), "btn_active" if secret else "panel_parchment_inset", 8)
        # Framed 32x32 real MD icon scaled cleanly
        draw_9slice(canvas, (lx + 10, ry + 10, 44, 44), "panel_parchment_inset", 6)
        canvas.alpha_composite(shop_icon(iid), (lx + 16, ry + 16))
        draw_text(canvas, (lx + 64, ry + 14), nm, 14, CRIMSON if secret else INK)
        draw_text(canvas, (lx + 64, ry + 38), desc, 12, SEPIA)
        draw_9slice(canvas, (lx + lw - 118, ry + 14, 108, 36), "btn_crimson_normal" if secret else "btn_normal", 8)
        draw_text(canvas, (lx + lw - 64, ry + 32), price, 13, PAPER_HI if secret else INK, anchor="mm",
                  shadow=(0x4C, 0x14, 0x0E, 255) if secret else None)
        ry += rh + 7

    fy = by + bh - 36
    draw_text(canvas, (lx + 6, fy + 17), "提示：凌晨 02:00–02:59 限定货柜仅刷新 1 小时，离店前请确认背囊空位。", 11, CRIMSON, anchor="lm")
    return canvas


def main():
    print("Rendering 1. PC 16:9 Palace Story Mode (Henry VIII)...")
    r1 = render_palace_story_pc()
    r1.resize((1920, 1080), Image.NEAREST).save(os.path.join(OUT_DIR, "render_interior_palace_pc.png"))

    print("Rendering 2. PC 16:9 Lisbon Royal Market High-Density Ledger...")
    r2 = render_market_pc()
    r2.resize((1920, 1080), Image.NEAREST).save(os.path.join(OUT_DIR, "render_interior_market_pc.png"))

    print("Rendering 3. Samsung S23 Ultra 19.3:9 Red Whale Tavern + Safe Guides...")
    r3 = render_tavern_s23u()
    wrap_s23u(r3, "Samsung Galaxy S23 Ultra (19.3:9 -> 1158x540 · 室内酒馆高密度账簿 + 挖孔/曲面安全区)").save(
        os.path.join(OUT_DIR, "render_interior_tavern_s23u.png")
    )

    print("Rendering 4. Samsung S23 Ultra 19.3:9 02:00 AM Secret Outfitter...")
    r4 = render_outfitter_s23u()
    wrap_s23u(r4, "Samsung Galaxy S23 Ultra (19.3:9 -> 1158x540 · 凌晨02:00秘宝道具店 · 实装原版 shop_items.png)").save(
        os.path.join(OUT_DIR, "render_interior_outfitter_s23u.png")
    )
    print(f"Done! All 4 interior renders saved to {OUT_DIR}")


if __name__ == "__main__":
    main()
