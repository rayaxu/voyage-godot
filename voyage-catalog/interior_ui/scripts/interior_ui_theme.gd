class_name InteriorUITheme
extends RefCounted

## 16th-Century Aged Parchment, Mahogany & Antique Brass Theme for Building Interiors
## Reuses res://port_ui/assets/ui/ riveted parchment buttons & icons plus bespoke
## res://interior_ui/assets/ui/ leather-bound ledger, rolled scroll & wood-brass frame.
## Drops directly into opening_view.gd, iberian_market_view.gd, provision_counter.gd,
## and iberian_bank_view.gd without changing game logic.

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

const INTERIOR_TEX_DIR := "res://interior_ui/assets/ui/"
const PORT_TEX_DIR     := "res://port_ui/assets/ui/"

static var _tex_cache: Dictionary = {}


static func get_tex(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var fn := filename if filename.ends_with(".png") else (filename + ".png")
	for dir_path: String in [INTERIOR_TEX_DIR, PORT_TEX_DIR]:
		var full := dir_path + fn
		if ResourceLoader.exists(full):
			var tex: Texture2D = load(full)
			_tex_cache[filename] = tex
			return tex
	return null


static func get_font() -> Font:
	return preload("res://fonts/md_type.gd").TEXT


static func make_9slice(
	tex_name: String,
	ml: float, mt: float, mr: float, mb: float,
	pl: float = 8.0, pt: float = 6.0, pr: float = 8.0, pb: float = 6.0
) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = get_tex(tex_name)
	sb.texture_margin_left = ml
	sb.texture_margin_top = mt
	sb.texture_margin_right = mr
	sb.texture_margin_bottom = mb
	sb.content_margin_left = pl
	sb.content_margin_top = pt
	sb.content_margin_right = pr
	sb.content_margin_bottom = pb
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return sb


## Convert literal MD export line-break slashes (" / ") into real readable line breaks.
static func clean_dialogue_text(raw: String) -> String:
	var s := raw.strip_edges()
	s = s.replace(" /  / ", "\n\n")
	s = s.replace(" / ", "\n")
	s = s.replace("/ ", "\n")
	return s


static func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = get_font()
	theme.default_font_size = 16

	# --- Panel Variants ---
	theme.set_stylebox("panel", "PanelContainer", make_9slice("panel_parchment_chart", 12, 12, 12, 12, 8, 6, 8, 6))

	theme.set_type_variation("LedgerPanel", "PanelContainer")
	theme.set_stylebox("panel", "LedgerPanel", make_9slice("panel_ledger_page", 22, 16, 16, 16, 24, 12, 14, 12))

	theme.set_type_variation("ScrollDialoguePanel", "PanelContainer")
	theme.set_stylebox("panel", "ScrollDialoguePanel", make_9slice("panel_scroll_rolled", 16, 14, 20, 18, 14, 10, 18, 14))

	theme.set_type_variation("WoodFramePanel", "PanelContainer")
	theme.set_stylebox("panel", "WoodFramePanel", make_9slice("frame_wood_brass_9slice", 14, 14, 14, 14, 10, 10, 10, 10))

	theme.set_type_variation("HangingPlaque", "PanelContainer")
	theme.set_stylebox("panel", "HangingPlaque", make_9slice("plaque_hanging_9slice", 10, 8, 10, 8, 10, 4, 10, 4))

	theme.set_type_variation("InsetPanel", "PanelContainer")
	theme.set_stylebox("panel", "InsetPanel", make_9slice("panel_parchment_inset", 8, 8, 8, 8, 8, 6, 8, 6))

	# --- Riveted Aged-Parchment Buttons ---
	var btn_n := make_9slice("btn_normal", 10, 10, 10, 10, 10, 5, 10, 5)
	var btn_h := make_9slice("btn_hover", 10, 10, 10, 10, 10, 5, 10, 5)
	var btn_p := make_9slice("btn_pressed", 10, 10, 10, 10, 10, 6, 10, 4)
	var btn_d := make_9slice("btn_closed", 10, 10, 10, 10, 10, 5, 10, 5)
	theme.set_stylebox("normal", "Button", btn_n)
	theme.set_stylebox("hover", "Button", btn_h)
	theme.set_stylebox("pressed", "Button", btn_p)
	theme.set_stylebox("focus", "Button", btn_h)
	theme.set_stylebox("disabled", "Button", btn_d)
	theme.set_color("font_color", "Button", COL_INK)
	theme.set_color("font_hover_color", "Button", COL_INK)
	theme.set_color("font_focus_color", "Button", COL_CRIMSON)
	theme.set_color("font_hover_pressed_color", "Button", COL_CRIMSON)
	theme.set_color("font_pressed_color", "Button", COL_SEPIA)
	theme.set_color("font_disabled_color", "Button", COL_BRONZE)

	# --- Active Golden Tab / Selected Button ---
	theme.set_type_variation("ActiveParchmentButton", "Button")
	var btn_a := make_9slice("btn_active", 10, 10, 10, 10, 10, 5, 10, 5)
	theme.set_stylebox("normal", "ActiveParchmentButton", btn_a)
	theme.set_stylebox("hover", "ActiveParchmentButton", btn_a)
	theme.set_stylebox("pressed", "ActiveParchmentButton", btn_p)
	theme.set_stylebox("focus", "ActiveParchmentButton", btn_a)
	theme.set_color("font_color", "ActiveParchmentButton", COL_INK)
	theme.set_color("font_hover_color", "ActiveParchmentButton", COL_INK)
	theme.set_color("font_focus_color", "ActiveParchmentButton", COL_CRIMSON)
	theme.set_color("font_hover_pressed_color", "ActiveParchmentButton", COL_CRIMSON)

	# --- Crimson Primary CTA Button ---
	theme.set_type_variation("CrimsonButton", "Button")
	theme.set_stylebox("normal", "CrimsonButton", make_9slice("btn_crimson_normal", 10, 10, 10, 10, 10, 5, 10, 5))
	theme.set_stylebox("hover", "CrimsonButton", make_9slice("btn_crimson_hover", 10, 10, 10, 10, 10, 5, 10, 5))
	theme.set_stylebox("pressed", "CrimsonButton", make_9slice("btn_crimson_pressed", 10, 10, 10, 10, 10, 6, 10, 4))
	theme.set_stylebox("focus", "CrimsonButton", make_9slice("btn_crimson_hover", 10, 10, 10, 10, 10, 5, 10, 5))
	theme.set_stylebox("disabled", "CrimsonButton", btn_d)
	theme.set_color("font_color", "CrimsonButton", COL_PAPER_HI)
	theme.set_color("font_hover_color", "CrimsonButton", COL_GOLD_HI)
	theme.set_color("font_focus_color", "CrimsonButton", COL_GOLD_HI)
	theme.set_color("font_hover_pressed_color", "CrimsonButton", COL_GOLD_HI)
	theme.set_color("font_pressed_color", "CrimsonButton", COL_PAPER_LT)
	theme.set_color("font_disabled_color", "CrimsonButton", COL_SEPIA)

	# --- Vintage Ivory Input Wells (LineEdit / SpinBox / OptionButton) ---
	var inp_n := make_9slice("input_parchment_9slice", 6, 6, 6, 6, 8, 4, 8, 4)
	var inp_read_only := make_9slice("panel_parchment_inset", 8, 8, 8, 8, 8, 4, 8, 4)
	theme.set_stylebox("normal", "LineEdit", inp_n)
	theme.set_stylebox("focus", "LineEdit", inp_n)
	theme.set_stylebox("read_only", "LineEdit", inp_read_only)
	theme.set_color("font_color", "LineEdit", COL_INK)
	theme.set_color("font_placeholder_color", "LineEdit", COL_BRONZE)
	theme.set_color("caret_color", "LineEdit", COL_CRIMSON)
	theme.set_color("selection_color", "LineEdit", Color(0.85, 0.70, 0.37, 0.45))

	var spin_arrows := get_tex("spin_updown")
	if spin_arrows:
		theme.set_icon("updown", "SpinBox", spin_arrows)

	theme.set_stylebox("normal", "OptionButton", inp_n)
	theme.set_stylebox("hover", "OptionButton", btn_h)
	theme.set_stylebox("pressed", "OptionButton", btn_p)
	theme.set_stylebox("focus", "OptionButton", inp_n)
	theme.set_stylebox("disabled", "OptionButton", inp_read_only)
	theme.set_color("font_color", "OptionButton", COL_INK)
	theme.set_color("font_hover_color", "OptionButton", COL_INK)
	theme.set_color("font_focus_color", "OptionButton", COL_CRIMSON)
	theme.set_color("font_hover_pressed_color", "OptionButton", COL_CRIMSON)
	theme.set_color("font_pressed_color", "OptionButton", COL_SEPIA)
	theme.set_color("font_disabled_color", "OptionButton", COL_SEPIA)
	var arrow := get_tex("arrow_brass_down")
	if arrow:
		theme.set_icon("arrow", "OptionButton", arrow)

	# PopupMenu (OptionButton dropdown list in aged parchment!)
	theme.set_stylebox("panel", "PopupMenu", make_9slice("panel_parchment_chart", 12, 12, 12, 12, 6, 6, 6, 6))
	var pop_hi := StyleBoxFlat.new()
	pop_hi.bg_color = Color(0.85, 0.70, 0.37, 0.55)
	pop_hi.border_color = COL_SEPIA
	pop_hi.set_border_width_all(1)
	theme.set_stylebox("hover", "PopupMenu", pop_hi)
	theme.set_color("font_color", "PopupMenu", COL_INK)
	theme.set_color("font_hover_color", "PopupMenu", COL_INK)

	# --- Antique Brass VScrollBar ---
	theme.set_stylebox("scroll", "VScrollBar", make_9slice("scroll_track_walnut", 3, 4, 3, 4, 0, 0, 0, 0))
	var grab := make_9slice("scroll_grabber_brass", 3, 4, 3, 4, 0, 0, 0, 0)
	theme.set_stylebox("grabber", "VScrollBar", grab)
	theme.set_stylebox("grabber_highlight", "VScrollBar", grab)
	theme.set_stylebox("grabber_pressed", "VScrollBar", grab)

	# --- Antique Bronze Progress Bar ---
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

	# --- Labels & RichText ---
	theme.set_color("font_color", "Label", COL_INK)
	theme.set_color("default_color", "RichTextLabel", COL_INK)

	# --- HSeparator ---
	var sep := StyleBoxFlat.new()
	sep.bg_color = COL_BRONZE
	sep.content_margin_top = 1
	sep.content_margin_bottom = 0
	theme.set_stylebox("separator", "HSeparator", sep)

	return theme
