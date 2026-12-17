class_name PortUITheme
extends RefCounted

## Exact 16-bit MD Aged Parchment Palette & 9-Slice Theme Builder
## Matches the reference sailing UI (960x540 base, crisp nearest-neighbor pixel art).

const COL_INK       := Color("#261a12")
const COL_SEPIA     := Color("#5c3f26")
const COL_BRONZE    := Color("#88623a")
const COL_BRASS     := Color("#d9b25f")
const COL_GOLD_HI   := Color("#f2dc9b")
const COL_PAPER_HI  := Color("#f8f3e2")
const COL_PAPER_LT  := Color("#efe2be")
const COL_PAPER_MD  := Color("#e4d2a6")
const COL_PAPER_DK  := Color("#d8c496")
const COL_CRIMSON   := Color("#8b2b22")
const COL_CRIMSON_B := Color("#9e342a")
const COL_GREEN     := Color("#206520")
const COL_BLUE      := Color("#2e6094")

const UI_TEX_DIR := "res://port_ui/assets/ui/"

static var _tex_cache: Dictionary = {}
static var _font_cache: Font = null


static func get_tex(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var path := UI_TEX_DIR + filename
	if not path.ends_with(".png") and not path.ends_with(".svg"):
		path += ".png"
	var tex: Texture2D = load(path)
	_tex_cache[filename] = tex
	return tex


static func get_pixel_font() -> Font:
	if _font_cache != null:
		return _font_cache

	# Priority 1: Bundled pixel Chinese font if you drop Zpix / FusionPixel / SimSun in res://port_ui/assets/fonts/
	var candidates := [
		"res://port_ui/assets/fonts/zpix.ttf",
		"res://port_ui/assets/fonts/fusion-pixel-12px-monospaced-zh_hans.ttf",
		"res://port_ui/assets/fonts/simsun.ttc",
	]
	for p in candidates:
		if ResourceLoader.exists(p):
			var ff: FontFile = load(p)
			if ff:
				ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
				ff.hinting = TextServer.HINTING_NORMAL
				ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
				_font_cache = ff
				return _font_cache

	# Priority 2: System Songti / Mingti bitmap-crisp fallback (PC & Android)
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["SimSun", "NSimSun", "Songti SC", "Noto Serif CJK SC", "Noto Sans CJK SC"])
	sys.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	sys.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	_font_cache = sys
	return _font_cache


static func make_9slice(tex_name: String, margin: float = 10.0, pad_h: float = 6.0, pad_v: float = 4.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = get_tex(tex_name)
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return sb


static func build_theme() -> Theme:
	var theme := Theme.new()
	var font := get_pixel_font()
	theme.default_font = font
	theme.default_font_size = 12

	# Panels
	theme.set_stylebox("panel", "PanelContainer", make_9slice("panel_parchment_chart", 12.0, 8.0, 6.0))
	theme.set_stylebox("panel", "OrnatePanel", make_9slice("panel_parchment_ornate", 18.0, 12.0, 10.0))
	theme.set_stylebox("panel", "InsetPanel", make_9slice("panel_parchment_inset", 8.0, 8.0, 6.0))

	# Standard Parchment Buttons
	var btn_n := make_9slice("btn_normal", 10.0, 6.0, 4.0)
	var btn_h := make_9slice("btn_hover", 10.0, 6.0, 4.0)
	var btn_p := make_9slice("btn_pressed", 10.0, 6.0, 4.0)
	var btn_d := make_9slice("btn_closed", 10.0, 6.0, 4.0)
	theme.set_stylebox("normal", "Button", btn_n)
	theme.set_stylebox("hover", "Button", btn_h)
	theme.set_stylebox("pressed", "Button", btn_p)
	theme.set_stylebox("focus", "Button", btn_h)
	theme.set_stylebox("disabled", "Button", btn_d)

	theme.set_color("font_color", "Button", COL_INK)
	theme.set_color("font_hover_color", "Button", COL_INK)
	theme.set_color("font_pressed_color", "Button", COL_SEPIA)
	theme.set_color("font_disabled_color", "Button", COL_SEPIA)

	# Crimson Primary CTA Button ("出航" - twin of sailing UI's "靠港")
	theme.set_type_variation("CrimsonButton", "Button")
	theme.set_stylebox("normal", "CrimsonButton", make_9slice("btn_crimson_normal", 10.0, 6.0, 4.0))
	theme.set_stylebox("hover", "CrimsonButton", make_9slice("btn_crimson_hover", 10.0, 6.0, 4.0))
	theme.set_stylebox("pressed", "CrimsonButton", make_9slice("btn_crimson_pressed", 10.0, 6.0, 4.0))
	theme.set_stylebox("focus", "CrimsonButton", make_9slice("btn_crimson_hover", 10.0, 6.0, 4.0))
	theme.set_color("font_color", "CrimsonButton", COL_PAPER_HI)
	theme.set_color("font_hover_color", "CrimsonButton", COL_GOLD_HI)
	theme.set_color("font_pressed_color", "CrimsonButton", COL_PAPER_LT)

	# Labels
	theme.set_color("font_color", "Label", COL_INK)

	# Progress Bars (Commerce / Industry antique bronze meters)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color("#b89d6b")
	bar_bg.border_color = COL_INK
	bar_bg.set_border_width_all(1)
	var bar_fg := StyleBoxFlat.new()
	bar_fg.bg_color = COL_BRONZE
	bar_fg.border_color = COL_GOLD_HI
	bar_fg.border_width_top = 1
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", bar_fg)

	return theme
