extends Control
class_name PortUI

## Uncharted Waters 2 (MD Remake) - Walkable Top-Down Port UI
## Authentic 16-bit Mega Drive top-down walkable Lisbon map + Old-Paper HUD
## Dual-adapted for:
##   - PC Desktop (16:9, WASD / Arrow Keys / Click-to-Walk + Hotkeys E/M/F/L/S/T/ESC)
##   - Samsung Galaxy S23 Ultra (19.3:9 landscape, drag-to-steer, optional brass D-pad,
##     tap-to-walk, and a safe-area HUD)

signal depart_requested(live_state: Dictionary)
signal facility_opened(facility_id: String)
signal closed_door_requested(action_id: String)
signal street_action_requested(action_id: String)
signal dpad_visibility_changed(shown: bool)
signal state_changed(live_state: Dictionary)
signal cutscene_beat_reached(beat_id: String)
signal cutscene_finished()

## The standalone preview still uses the original ten demo facilities.
const Street := preload("res://lisbon_street.gd")
const SpriteBank := preload("res://rpg_stage/actor_sprite_bank.gd")
const MDReplay := preload("res://rpg_stage/md_replay.gd")
const MD_FOREGROUND_PATH := "res://data/md_town_foreground_tiles.json"
const MD_PALETTES_PATH := "res://data/md_town_palettes.json"
const MD_TILE := 16
const MD_SIDE := 32
const MD_ATLAS_SIDE := 256
const MD_VIEW_TILES := Vector2(16, 14)
const MD_WATER_SHADER := """
shader_type canvas_item;
uniform sampler2D water_mask : filter_nearest, repeat_disable;
uniform sampler2D water_palette : source_color, filter_nearest, repeat_disable;
uniform float seconds_per_frame;

void fragment() {
	int index = int(texture(water_mask, UV).r * 255.0 + 0.5);
	if (index > 0) {
		int frame = int(mod(floor(TIME / seconds_per_frame), 2.0));
		COLOR.rgb = texelFetch(water_palette, ivec2(index - 1, frame), 0).rgb;
	}
}
"""
const MD_UI_SOURCE := {"shop": "itemshop", "yard": "shipyard", "home": "tavern",
	"fortune_teller": "guild"}

@export var layout_profile: PortResponsiveLayout.ProfileMode = PortResponsiveLayout.ProfileMode.AUTO
@export var show_s23u_safe_overlay: bool = false
@export var enable_paper_shader: bool = true
## Roof signboards naming every building. Off by default: the original town's
## buildings read on their own, and the plates cover the art.
@export var show_building_signs: bool = false
@export var show_dpad: bool = false:
	set(value):
		show_dpad = value
		if current_metrics != null:
			_update_dpad_visibility()

const WALK_SPEED := 124.0  # Logical px/sec along cobblestone streets
const TownWalk := preload("res://jp_town_walk.gd")
const MDGrid = preload("res://md_pixel_display.gd")
const ACTOR_SIZE := Vector2(32, 32)
const FOOT_HALF_WIDTH := 7.0
const WALK_REPATH_SECONDS := 0.2
const STREET_STEPS := [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
const DRAG_THRESHOLD := 10.0
const TOUCH_MOUSE_GUARD_MS := 250
const CUTSCENE_WALK_SPEED := 96.0
const CUTSCENE_CAMERA_HOLD := 0.35


class CutsceneActor:
	var node: TextureRect
	var sprite_id: String
	var position: Vector2
	var facing: String


class CutsceneWalk:
	var path: Array[Vector2] = []
	var speed: float
	var elapsed := 0.0

var state: Dictionary = {}
var map_data: Dictionary = {}
var map_w: int = 40
var map_h: int = 24
var tile_size: int = 32
var walkable_rows: Array = []
var buildings: Array = []
var npcs: Array = []

var active_modal: String = ""
var current_metrics: PortResponsiveLayout.LayoutMetrics = null

# Walkable Player State (in world pixels of 1280x768 Lisbon map)
var player_pos: Vector2 = Vector2(19.5 * 32.0, 17.5 * 32.0)
var player_dir: String = "down"
var walk_anim_t: float = 0.0
var walk_path: Array[Vector2] = []
var _walk_repath_delay := 0.0
var _yield_floor := Vector2.INF
var _blocked_seconds := 0.0
var _passing_index := -1
var _passing_steps: Array[Vector2i] = []
var auto_enter_target: String = ""
var _auto_talk_target: String = ""
var _greet_resident := -1
var _door_press_latched := false
var nearby_building: Dictionary = {}
var nearby_npc: Dictionary = {}
var _company_chat := {}
var dpad_vec: Vector2 = Vector2.ZERO
var _md_top: Control
var _md_bottom: Control
var gamepad_direction := Vector2.ZERO
# The original finishes a street tile even if the D-pad is released mid-step.
const PAD_STEP_SECONDS := TownWalk.STEP_SECONDS
var _pad_goal := Vector2.INF
var street_conversations: Dictionary = {}

var _theme_ref: Theme
## Optional purchase callback. When set, the host owns money and stock and the
## shop drawer only renders what it is handed (see port_ui_bridge.gd).
var purchase_handler: Callable
## True once a host has bound live state: facility taps then go out as
## `facility_opened` and the built-in demo drawers stay closed.
var _host_bound := false
var _paper_mat: ShaderMaterial

# World Layer (Walkable Top-Down Town + Sprites + Roof Signboards)
var _world_clip: Control
var _world_frame: Control
var _world_root: Control
var _actor_layer: Control
var _roof_overlay: TextureRect
var _building_overlay: Control
var _town_map_rect: TextureRect
var _minimap_tex_rect: TextureRect
## MD original town data (art/towns/<port>.png + data/<port>_tiles.json) drives
## the map when it exists; the bundled redrawn town is only a fallback.
var port_id := "lisbon"
var quay_layout := {}
var _md_town_tex: ImageTexture
var _md_foreground_tex: ImageTexture
var _md_tiles := PackedByteArray()
var _md_mode := false
var _md_period_textures: Dictionary
var _md_water_material: ShaderMaterial
# OpeningView remounts PortUI after room visits. Keep one town ready to reuse.
static var _md_cached_town: Dictionary
static var _md_palette_data: Dictionary
static var _md_water_shader: Shader
var _door_cells: Dictionary = {}
var _streets_from_pier: Array[Vector2i] = []
# A sign is a tap target, not a physical entrance. Some MD signs are
# standing on the street or three rows above the door, outside the facade.
const MD_SIGN_SLOT := [-1, 3, 4, 1, 11, 9, 10, 10, 0, 6, 7, 8, 2, 7, 5, -1]
var _sign_cells: Dictionary = {}
var _npc_blocked_cells: Dictionary = {}
var _roof_tags: Dictionary = {} # id -> Button
var _npc_nodes: Array[TextureRect] = []
var _player_sprite: TextureRect
var _conversation_markers: Control
var _door_prompt_pill: PanelContainer
var _door_prompt_lbl: Label:
	get:
		return _speech_text

# HUD Safe Layer
var _safe_root: MarginContainer
var _overlay_guide: Control
var _drawer_dimmer: ColorRect
var _drawer_center: CenterContainer

# Top HUD
var _lbl_date: Label
var _lbl_gold: Label
## 左上角小头像：接进游戏后换成当前主角的立绘（原版队友/主角头像）。
var _captain_portrait: TextureRect
## 港口牌上的国别纹章：按港口所属国更换，中立港不显示。
var _plaque_crest: TextureRect
## 门口不挂闭市牌，推门失败时在对白栏显示通知。
var _closed_marks: Array[PanelContainer] = []
var _closed_hint_timer := 0.0
var _lbl_food: Label
var _lbl_water: Label
var _lbl_crew: Label
var _lbl_hull: Label

var _lbl_port_name: Label
var _lbl_port_zone: Label
var _lbl_port_stats: Label

var _sundial_tex: TextureRect
var _clock_btn: Button
var _clock_badge: PanelContainer
var _town_instruments: HBoxContainer
var _lbl_clock_time: Label
var _lbl_clock_status: Label
## 城内小地图默认关闭（`show_minimap=false`）；速行导览不受影响。
@export var show_minimap: bool = false
var _minimap_frame: Control
var _minimap_button: Button
var _minimap_player_dot: ColorRect
## 小地图上的设施点：每种设施一个颜色，找交易所/旅馆不用再满城跑。
var _minimap_facility_dots: Array[ColorRect] = []
var _minimap_blink_t: float = 0.0

# Bottom HUD
var _dpad_widget: _BrassDPadControl
var _dpad_toggle: Button
var _pc_walk_bar: PanelContainer
var _lbl_pc_zone_hint: Label
var _lbl_profile_chip: Label

var _cmd_box: HBoxContainer
var _quick_directory_button: Button
var _btn_context: Button
var _context_highlight: StyleBoxTexture
var _ic_context: TextureRect
var _lbl_context: Label
var _hk_context: Label
var _cmd_buttons: Array[Dictionary] = []
var _btn_sail: Button
var _hk_sail: Label

# Speech Scroll (NPC Talk)
var _speech_panel: PanelContainer
var _speech_portrait: TextureRect
var _speech_name: Label
var _speech_text: Label
var _speaking_resident := -1

# Center Antique Ledger Drawer (10 Facilities + Fast-Travel Directory + Sail Confirm)
var _drawer_panel: PanelContainer
var _drawer_icon: TextureRect
var _drawer_title: Label
var _drawer_subtitle: Label
var _drawer_npc_portrait: TextureRect
var _drawer_npc_quote: Label
var _drawer_body: VBoxContainer
var _drawer_footer: HBoxContainer


## Load the ROM town on the UI's 32 px grid. Each source tile is 16×16.
func _load_md_town(id: String) -> bool:
	if _md_cached_town.get("id") != id:
		var town := _md_build_town(id)
		if town.is_empty():
			return false
		_md_cached_town = town
	_md_tiles = _md_cached_town["tiles"]
	_md_period_textures = _md_cached_town["periods"]
	_md_water_material = null
	var mask: ImageTexture = _md_cached_town.get("water_mask")
	if mask != null:
		if _md_water_shader == null:
			_md_water_shader = Shader.new()
			_md_water_shader.code = MD_WATER_SHADER
		_md_water_material = ShaderMaterial.new()
		_md_water_material.shader = _md_water_shader
		_md_water_material.set_shader_parameter("water_mask", mask)
		_md_water_material.set_shader_parameter("seconds_per_frame", _md_cached_town["water_frame_seconds"])
	_md_mode = true
	return true


func _md_build_town(id: String) -> Dictionary:
	var atlas_id := str(quay_layout.get("atlas", id))
	var atlas_path := "res://art/towns/%s.png" % atlas_id
	if not ResourceLoader.exists(atlas_path) or (quay_layout.is_empty() and not FileAccess.file_exists("res://data/%s_streets.json" % id)):
		return {}
	var rows: Variant = quay_layout.tiles if not quay_layout.is_empty() else JSON.parse_string(FileAccess.get_file_as_string("res://data/%s_tiles.json" % id))
	if not rows is Array or rows.size() != MD_SIDE:
		return {}
	var tile_ids := PackedByteArray()
	for line: String in rows:
		if line.length() != MD_SIDE * 2 or not line.is_valid_hex_number(false):
			return {}
		tile_ids.append_array(line.hex_decode())

	if _md_palette_data.is_empty() and FileAccess.file_exists(MD_PALETTES_PATH):
		var palette_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MD_PALETTES_PATH))
		if palette_data is Dictionary:
			_md_palette_data = palette_data
	var style_id := str(PortUIBridge.town_style(atlas_id).get("atlas", atlas_id))
	var occlusion: Variant = JSON.parse_string(FileAccess.get_file_as_string(MD_FOREGROUND_PATH))
	var masks: Dictionary = occlusion.get("towns", {}).get(style_id, {}).get("tiles", {}) if occlusion is Dictionary else {}
	var town: Dictionary = _md_palette_data.get("towns", {}).get(style_id, {})
	var atlases: Dictionary = _md_palette_data.get("index_atlases", {})
	var compressed := str(atlases.get(str(int(town.get("tileset", -1))), ""))
	var periods := {}
	var result := {"id": id, "tiles": tile_ids, "periods": periods}
	if not compressed.is_empty():
		var indices := Marshalls.base64_to_raw(compressed).decompress(
			MD_ATLAS_SIDE * MD_ATLAS_SIDE, FileAccess.COMPRESSION_DEFLATE)
		var family: Dictionary = _md_palette_data.get("families", {}).get(str(int(town["palette_family"])), {})
		if indices.size() == MD_ATLAS_SIDE * MD_ATLAS_SIDE and not family.is_empty():
			var backdrop := int(town["backdrop_index"])
			for period: String in family["periods"]:
				var bank: Dictionary = family["periods"][period]
				var rgb: PackedByteArray = str(bank["rgb"]).hex_decode()
				var atlas := _md_palette_atlas(indices, rgb, backdrop)
				var textures := _md_period_images(atlas, masks, tile_ids, id,period)
				var water: Array = bank["water_rgb"]
				var water_rgb: PackedByteArray = (str(water[0]) + str(water[1])).hex_decode()
				textures["water"] = ImageTexture.create_from_image(
					Image.create_from_data(2, 2, false, Image.FORMAT_RGB8, water_rgb))
				periods[period] = textures
			var cycle: Dictionary = _md_palette_data["water_cycle"]
			result["water_mask"] = _md_water_mask(indices, cycle["indices"], tile_ids)
			result["water_frame_seconds"] = float(cycle["vblanks_per_frame"]) / float(cycle["ntsc_hz"])
	if not periods.has("day"):
		var texture := load(atlas_path) as Texture2D
		var atlas := texture.get_image() if texture != null else null
		if atlas == null or atlas.get_size() != Vector2i(MD_ATLAS_SIDE, MD_ATLAS_SIDE):
			return {}
		atlas.convert(Image.FORMAT_RGB8)
		periods["day"] = _md_period_images(atlas, masks, tile_ids,id,"day")
	return result


func _md_palette_atlas(indices: PackedByteArray, rgb: PackedByteArray, backdrop: int) -> Image:
	var pixels := PackedByteArray()
	pixels.resize(indices.size() * 3)
	for i in indices.size():
		var offset := (indices[i] if indices[i] != 0 else backdrop) * 3
		var pixel := i * 3
		pixels[pixel] = rgb[offset]
		pixels[pixel + 1] = rgb[offset + 1]
		pixels[pixel + 2] = rgb[offset + 2]
	return Image.create_from_data(MD_ATLAS_SIDE, MD_ATLAS_SIDE, false, Image.FORMAT_RGB8, pixels)


func _md_water_mask(indices: PackedByteArray, water: Array, tile_ids: PackedByteArray) -> ImageTexture:
	var mask := PackedByteArray()
	mask.resize(indices.size())
	var first := int(water[0])
	var second := int(water[1])
	for i in indices.size():
		if indices[i] == first:
			mask[i] = 1
		elif indices[i] == second:
			mask[i] = 2
	var atlas := Image.create_from_data(MD_ATLAS_SIDE, MD_ATLAS_SIDE, false, Image.FORMAT_R8, mask)
	return ImageTexture.create_from_image(_md_blit_layout(atlas, tile_ids))


# Yingtian borrows Lisbon's north gate. Both atlases reuse the same tile
# numbers elsewhere, so limit the foreign palette and priority to the wall.
func _md_palace_wall(surface: Image, foreground: Image, tiles: PackedByteArray, period: String, id: String) -> void:
	var town: Dictionary = _md_palette_data.towns.lisbon
	var compressed: String = _md_palette_data.index_atlases[str(int(town.tileset))]
	var indices := Marshalls.base64_to_raw(compressed).decompress(
		MD_ATLAS_SIDE * MD_ATLAS_SIDE, FileAccess.COMPRESSION_DEFLATE)
	var family: Dictionary = _md_palette_data.families[str(int(town.palette_family))]
	var rgb := str(family.periods[period].rgb).hex_decode()
	var atlas := _md_palette_atlas(indices, rgb, int(town.backdrop_index))
	if id == "sakai":
		# Japanese streets have no royal crest in tile 14.
		var pin := tiles.find(0x0e)
		if pin >= 0:
			var dest := Rect2i(Vector2i(pin % MD_SIDE, pin >> 5) * MD_TILE, Vector2i.ONE * MD_TILE)
			surface.blit_rect(atlas, Rect2i(_md_atlas_origin(0x0e), dest.size), dest.position)
			foreground.fill_rect(dest, Color.TRANSPARENT)
		return
	for y in 6:
		for x in range(4, 32):
			if y == 5 and not (x in range(11, 15) or x in range(19, 23)):
				continue
			var source := _md_atlas_origin(tiles[y * MD_SIDE + x])
			var dest := Rect2i(Vector2i(x, y) * MD_TILE, Vector2i.ONE * MD_TILE)
			surface.blit_rect(atlas, Rect2i(source, dest.size), dest.position)
			foreground.fill_rect(dest, Color.TRANSPARENT)


func _md_period_images(atlas: Image, masks: Dictionary, tile_ids: PackedByteArray, id:String, period:String) -> Dictionary:
	var map_image := _md_blit_layout(atlas, tile_ids)
	preload("res://east_landmarks.gd").finish_facades(map_image, atlas, id, tile_ids)
	preload("res://east_landmarks.gd").render(map_image,id,period)
	var foreground := _md_blit_layout(_md_foreground_atlas(atlas, masks), tile_ids)
	if id in ["port_136", "sakai"]:
		_md_palace_wall(map_image, foreground, tile_ids, period, id)
	map_image.resize(map_image.get_width() * 2, map_image.get_height() * 2, Image.INTERPOLATE_NEAREST)
	return {"map": ImageTexture.create_from_image(map_image),
		"foreground": ImageTexture.create_from_image(foreground)}


func _md_blit_layout(atlas: Image, tile_ids: PackedByteArray) -> Image:
	var extent := MD_SIDE * MD_TILE
	var image := Image.create_empty(extent, extent, false, atlas.get_format())
	for y in MD_SIDE:
		for x in MD_SIDE:
			var origin := _md_atlas_origin(tile_ids[y * MD_SIDE + x])
			var source := Rect2i(origin, Vector2i(MD_TILE, MD_TILE))
			image.blit_rect(atlas, source, Vector2i(x, y) * MD_TILE)
	return image


func _md_atlas_origin(tile: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(tile % 16, tile / 16) * MD_TILE


## Copy the catalog colors wherever the original VDP plane could cover a sprite.
## The rows capture 8×8 priority and preserve the pattern's transparent pixels.
func _md_foreground_atlas(atlas: Image, masks: Dictionary) -> Image:
	var result := Image.create_empty(atlas.get_width(), atlas.get_height(), false, Image.FORMAT_RGBA8)
	for key: String in masks:
		var rows := str(masks[key]).hex_decode()
		if rows.size() != MD_TILE * 2:
			continue
		var origin := _md_atlas_origin(key.to_int())
		for y in MD_TILE:
			var row := (int(rows[y * 2]) << 8) | int(rows[y * 2 + 1])
			for x in MD_TILE:
				if row & (0x8000 >> x):
					var pixel := origin + Vector2i(x, y)
					result.set_pixelv(pixel, atlas.get_pixelv(pixel))
	return result


## lisbon_streets.json uses '#' for blocked and '.' for walkable.
func _md_walkable() -> Array[String]:
	var rows: Variant = quay_layout.streets if not quay_layout.is_empty() else JSON.parse_string(
		FileAccess.get_file_as_string("res://data/%s_streets.json" % port_id))
	var out: Array[String] = []
	if not rows is Array:
		return out
	for row: Variant in rows:
		var line := str(row)
		var converted := ""
		for i in line.length():
			converted += "1" if line[i] == "." else "0"
		out.append(converted)
	while out.size() < 32:
		out.append("00000000000000000000000000000000")
	return out


## Presentation data from the bundled preview. The host supplies the actual doors.
var _base_buildings: Array = []
var _base_npcs: Array = []
## 兼容独立预览原有的十字键选项。
@export var drag_steering: bool = true
var _drag_ring: Control
var _drag_finger_id: int = -1
var _mouse_drag_active: bool = false
var _pressed_resident: TextureRect
var _touch_input_seen := false
var _last_touch_ms := 0
var _pointer_on_dpad := false
var _drag_active := false
var _drag_moved := false
var _drag_origin := Vector2.ZERO
var _drag_current := Vector2.ZERO
## 宿主提供四向精灵表和可用的单帧资源。
var walk_poses: Dictionary = {}
var _walk_animation: Dictionary = {}
@export var show_npcs: bool = true:
	set(value):
		show_npcs = value
		if is_node_ready():
			_refresh_street_pedestrians()
var _npc_poses: Array[Dictionary] = []
var _npc_animation: Dictionary = {}
var _npc_cells: Array[Vector2i] = []
var _npc_dirs: Array[String] = []
# 路人每帧照常走动，但不能推进进店计时、天气与战斗共用的随机序列。
var _pedestrian_rng := TownWalk.new()
var _crowd_elapsed := 0.0
var _npc_positions: Array[Vector2] = []
var _npc_anim_times: Array[float] = []

var _cutscene_steps: Array = []
var _cutscene_index := 0
var _cutscene_waiting_for_beat := false
var _cutscene_hold := 0.0
var _cutscene_actors: Dictionary[String, CutsceneActor] = {}
var _cutscene_walks: Dictionary[String, CutsceneWalk] = {}
var _cutscene_camera_target: Variant = "player"
var _cutscene_replay: MDReplay
var _cutscene_frame := 0.0
var _cutscene_end_frame := 0
var _cutscene_scroll := Vector2.INF
var _cutscene_captured_presses: Dictionary[String, bool] = {}
var _cutscene_touch_emulation := false


func _realign_buildings_to_md() -> void:
	var source := {}
	for b: Dictionary in _base_buildings:
		source[str(b.get("id", ""))] = b
	var doors: Dictionary = state.get("doors", Street.ENTRANCES)
	var rebuilt: Array = []
	var facades: Dictionary = PortUIBridge.town_style(port_id).get("facades", {})
	for md_id: String in doors:
		var entry: Dictionary = source.get(MD_UI_SOURCE.get(md_id, md_id), {}).duplicate(true)
		if entry.is_empty():
			continue
		var ref: Variant = doors[md_id]
		if not (ref is Dictionary or ref is Vector2i):
			continue
		var approach: Vector2i = ref["approach_cell"] if ref is Dictionary else ref
		var door: Vector2i = ref["door_cell"] if ref is Dictionary else approach + Vector2i.UP
		entry["id"] = md_id
		entry["door_cell"] = door
		entry["approach_cell"] = approach
		entry["door_tx"] = approach.x
		entry["door_ty"] = approach.y
		var slot := str(int(ref.get("rom_slot", -1))) if ref is Dictionary else ""
		var bounds: Array = facades.get(slot, [maxi(door.x - 2, 0), maxi(door.y - 2, 0), 5, 3])
		entry["tx"] = int(bounds[0])
		entry["ty"] = int(bounds[1])
		entry["tw"] = int(bounds[2])
		entry["th"] = int(bounds[3])
		if md_id == "home":
			entry["label"] = "宅邸"
			entry["icon"] = "icon_palace"
			entry["npc"] = "portrait_captain"
			entry["title"] = "里斯本 · 法雷尔宅邸"
			entry["quote"] = "「约翰少爷，欢迎回来。公爵大人正等着听您这一路的见闻。」"
			entry["open_night"] = true
		if ref is Dictionary:
			entry["rom_slot"] = ref.get("rom_slot", -1)
			entry["action_id"] = ref.get("action_id", "")
			entry["label"] = ref.get("label", entry["label"])
			entry["title"] = "%s · %s" % [state.get("port", {}).get("name", port_id), entry["label"]]
		rebuilt.append(entry)
	buildings = rebuilt


func _building_footprint(building: Dictionary) -> Rect2i:
	return Rect2i(int(building["tx"]), int(building["ty"]), int(building["tw"]), int(building["th"]))


func _rebuild_street_exclusions() -> void:
	_door_cells.clear()
	_sign_cells.clear()
	_npc_blocked_cells.clear()
	var markers := {}
	if _md_mode and _md_cached_town.get("id", "") == port_id:
		var tiles: PackedByteArray = _md_cached_town.tiles
		for pos in tiles.size():
			var tile := tiles[pos]
			if tile < MD_SIGN_SLOT.size() and MD_SIGN_SLOT[tile] >= 0:
				markers[MD_SIGN_SLOT[tile]] = Vector2i(pos % MD_SIDE, pos >> 5)
	for building: Dictionary in buildings:
		var door := _door_cell(building)
		_door_cells[door] = building
		var slot: int = building.get("rom_slot", -1)
		if markers.has(slot):
			var sign_cell: Vector2i = markers[slot]
			if sign_cell.distance_squared_to(door) <= 16:
				_sign_cells[sign_cell] = building
				_npc_blocked_cells[sign_cell] = true
		_npc_blocked_cells[door] = true
		var approach := _approach_cell(building)
		_npc_blocked_cells[approach] = true
		# Leave a full step for disembarking, including when a resident wanders back.
		if building.get("id","") == "pier":
			_npc_blocked_cells[approach + (approach - door).sign()] = true
		var doorway_footprint := Rect2i(int(building.door_tx) - 2, int(building.door_ty) - 3, 5, 4)
		for footprint: Rect2i in [_building_footprint(building), doorway_footprint]:
			for y in range(footprint.position.y, footprint.end.y):
				for x in range(footprint.position.x, footprint.end.x):
					_npc_blocked_cells[Vector2i(x, y)] = true
	# Walkable art can also appear across a river or behind a continuous wall.
	# Restrict both placement and wandering to the part reached from the quay.
	_restrict_residents_to_town()


func _restrict_residents_to_town() -> void:
	_streets_from_pier = []
	if not _md_mode:
		return
	var start := Vector2i(-1, -1)
	for building: Dictionary in buildings:
		if building.get("id", "") == "pier":
			start = _approach_cell(building)
			break
	if not _is_tile_walkable(start.x, start.y):
		return
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for step: Vector2i in STREET_STEPS:
			var next := cell + step
			if seen.has(next) or _door_cells.has(next) or not _is_tile_walkable(next.x, next.y):
				continue
			seen[next] = true
			queue.append(next)
	_streets_from_pier = queue
	for y in map_h:
		for x in map_w:
			if not _is_npc_walkable_cell(x, y):
				continue
			var cell := Vector2i(x, y)
			if not seen.has(cell) or not _has_resident_exit(cell):
				_npc_blocked_cells[cell] = true


# For example, the patch between the Fuzhou pier and the shoreline has
# room to stand but no neighbouring square that a pedestrian may use.
func _has_resident_exit(cell: Vector2i) -> bool:
	for step: Vector2i in STREET_STEPS:
		if _is_npc_street_cell(cell + step):
			return true
	return false


## City NPCs start near landmarks or their preview coordinates.
const NPC_ANCHORS := {
	"sailor1": Vector2i(16, 22),     # 出港所西侧石板路
	"merchant1": Vector2i(10, 23),   # 交易所门前横街
	"guard1": Vector2i(16, 8),       # 王宫南侧大道
}


func _realign_npcs_to_streets() -> void:
	var use_anchors := _md_mode and port_id == "lisbon"
	var regional_anchors: Array = PortUIBridge.town_style(port_id).get("npc_anchors", [])
	var occupied := {}
	# Expansion anchors often point to the exact tile used to leave a shop.
	# Start a little farther away, but keep the nearby street open to walkers.
	for b: Dictionary in buildings:
		for d: Vector2i in STREET_STEPS:
			occupied[_approach_cell(b) + d] = true
	var rebuilt: Array = []
	for entry: Dictionary in _base_npcs:
		var copy: Dictionary = entry.duplicate(true)
		var anchor := Vector2i(int(copy.get("tx", 16)), int(copy.get("ty", 16)))
		if use_anchors:
			anchor = NPC_ANCHORS.get(str(copy.get("id", "")), anchor)
		elif rebuilt.size() < regional_anchors.size():
			var pair: Array = regional_anchors[rebuilt.size()]
			anchor = Vector2i(int(pair[0]), int(pair[1]))
		var cell := _nearest_npc_walkable(anchor, occupied)
		if cell.x < 0:
			var used := {}
			for person: Dictionary in rebuilt:
				used[Vector2i(person.tx, person.ty)] = true
			cell = _nearest_npc_walkable(anchor, used)
		occupied[cell] = true
		copy["tx"] = cell.x
		copy["ty"] = cell.y
		preload("res://harbor_residents.gd").assign(copy,port_id,rebuilt.size())
		rebuilt.append(copy)
	npcs = rebuilt


func _nearest_npc_walkable(anchor: Vector2i, occupied: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance := INF
	for y in map_h:
		for x in map_w:
			var cell := Vector2i(x, y)
			var between := float(anchor.distance_squared_to(cell))
			if between < distance and not occupied.has(cell) and _is_npc_walkable_cell(x, y):
				best = cell
				distance = between
	return best


func _is_npc_street_cell(cell: Vector2i) -> bool:
	return _is_npc_walkable_cell(cell.x, cell.y)


func _is_npc_walkable_cell(tx: int, ty: int) -> bool:
	if _md_mode and not TownWalk.within_street(tx, ty):
		return false
	return _is_tile_walkable(tx, ty) and not _npc_blocked_cells.has(Vector2i(tx, ty))


func _ready() -> void:
	MDGrid.register(self, _pixel_profile_changed)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	state = PortData.create_default_state()
	map_data = PortData.load_town_map_json()
	map_w = int(map_data.get("map_w", 40))
	map_h = int(map_data.get("map_h", 24))
	tile_size = int(map_data.get("tile_size", 32))
	walkable_rows = map_data.get("walkable", [])
	buildings = map_data.get("buildings", [])
	_base_buildings = buildings.duplicate(true)
	npcs = map_data.get("npcs", [])
	_base_npcs = npcs.duplicate(true) if quay_layout.is_empty() else []

	# MD original town wins over the bundled redrawn map whenever it exists.
	var md_loaded := _load_md_town(port_id)
	if md_loaded:
		map_w = 32
		map_h = 32
		tile_size = 32
		walkable_rows = _md_walkable()
		_realign_buildings_to_md()
	_rebuild_street_exclusions()
	_realign_npcs_to_streets()

	var sp: Dictionary = map_data.get("spawn", {"tx": 19, "ty": 17})
	var spawn_cell := Vector2i(int(sp["tx"]), int(sp["ty"]))
	if md_loaded:
		# 里斯本城内：法雷尔宅邸门前（与 lisbon_street.gd 的 MANOR 同一格）
		spawn_cell = Vector2i(25, 13)
	player_pos = Vector2((float(spawn_cell.x) + 0.5) * tile_size,
		(float(spawn_cell.y) + 0.5) * tile_size)

	_theme_ref = PortUITheme.build_theme()
	theme = _theme_ref

	if enable_paper_shader and ResourceLoader.exists("res://port_ui/shaders/aged_parchment.gdshader"):
		_paper_mat = ShaderMaterial.new()
		_paper_mat.shader = load("res://port_ui/shaders/aged_parchment.gdshader")

	_build_scene_tree()
	_sync_npc_nodes()
	_update_player_sprite()
	_refresh_all()
	_apply_responsive_layout()

	get_viewport().size_changed.connect(_apply_responsive_layout)
	_world_frame.resized.connect(_update_world_camera.bind(true))
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_cancel_pointer()
			stop_town_cutscene()
	)


func bind_live_state(external_state: Dictionary) -> void:
	var doors_changed: bool = external_state.has("doors") and external_state["doors"] != state.get("doors")
	for k in external_state.keys():
		state[k] = external_state[k]
	if not external_state.has("lighting_period"):
		if external_state.has("clock_tick"):
			state["lighting_period"] = PortUIBridge.lighting_period(int(state["clock_tick"]))
		elif external_state.has("time_phase"):
			state.erase("lighting_period")
	if not _host_bound:
		_host_bound = true
		_clock_btn.disabled = true
		_clock_btn.tooltip_text = ""
		_clock_btn.hide()
		_sundial_tex.hide()
		_lbl_clock_status.hide()
		_lbl_clock_time.reparent(_clock_badge, false)
		_lbl_clock_time.add_theme_font_size_override("font_size", 15)
		_clock_badge.show()
		_lbl_port_zone.text = ""
		_lbl_port_zone.hide()
		_cmd_box.hide()
		if is_instance_valid(_minimap_button):
			_minimap_button.hide()
	# 宿主会带来当前城镇的门表与出生点（里斯本与各外港都不一样）。
	if external_state.has("doors"):
		var bound_port := str(state.get("port", {}).get("id", port_id))
		if bound_port != port_id and _load_md_town(bound_port):
			stop_town_cutscene()
			doors_changed = true
			street_ground = null
			port_id = bound_port
			_recheck_ground_after_speech = false
			map_w = 32
			map_h = 32
			tile_size = 32
			walkable_rows = _md_walkable()
			_world_root.size = Vector2(map_w, map_h) * tile_size
			_town_map_rect.size = _world_root.size
			_cancel_pointer()
			_cancel_walk_path()
	if doors_changed:
		_realign_buildings_to_md()
		_rebuild_street_exclusions()
		_realign_npcs_to_streets()
		_sync_npc_nodes()
		_rebuild_roof_tags()
	if external_state.has("spawn_cell") and not is_cutscene_active():
		var cell: Vector2i = state["spawn_cell"]
		if _door_cells.has(cell):
			cell = _approach_cell(_door_cells[cell])
		# 新建房屋可能盖住旧档位置。保留有效的街道坐标，不借用里斯本的出生点。
		if not _is_player_street_cell(cell):
			cell = _nearest_pier_street(cell)
		if _is_player_street_cell(cell):
			player_pos = _cell_center(cell)
			_cancel_walk_path()
			_door_press_latched = false
			walk_anim_t = 0.0
	if external_state.has("street_conversations"):
		street_conversations = state["street_conversations"]
		_conversation_markers.queue_redraw()
	walk_poses = state.get("walk_poses", {})
	_walk_animation = state.get("walk_animation", {})
	_npc_animation = state.get("npc_animation", {})
	_update_player_sprite()
	if state.has("captain_portrait") and state["captain_portrait"] != null and _captain_portrait != null:		# 立绘是 64×80 的半身像，小方格里只取头肩部分，脸才看得清。
		var art: Texture2D = state["captain_portrait"]
		var crop := AtlasTexture.new()
		crop.atlas = art
		# 只取脸和头发那一块（原图 64×80，左下角那把刺剑的亮光不取）。
		crop.region = Rect2(10, 0, minf(44.0, art.get_width()), minf(44.0, art.get_height()))
		_captain_portrait.texture = crop
	var supplied: Dictionary = state.get("npc_poses", {})
	for index in mini(npcs.size(), _npc_poses.size()):
		var key := str(npcs[index].get("sprite", ""))
		_npc_poses[index] = supplied.get(key, {})
		_place_npc(index)
	_sort_actors()
	_apply_responsive_layout()
	_refresh_all()
	_update_proximity()


func mount_command_triggers(triggers: Control) -> void:
	_town_instruments.add_child(triggers)
	_town_instruments.move_child(triggers, _clock_badge.get_index())


func _sync_npc_nodes() -> void:
	if _greet_resident >= 0:
		_cancel_walk_path()
	_crowd_elapsed = 0.0
	for index in mini(npcs.size(), _npc_nodes.size()):
		var npc: Dictionary = npcs[index]
		_npc_cells[index] = Vector2i(int(npc["tx"]), int(npc["ty"]))
		_npc_positions[index] = _cell_center(_npc_cells[index])
		_npc_anim_times[index] = 0.0
		# 新增城镇没有原版的朝向表，面向可走的街道，避免对墙原地踏步。
		_npc_dirs[index] = "down"
		for step: Vector2i in STREET_STEPS:
			if _is_npc_street_cell(_npc_cells[index] + step):
				_npc_dirs[index] = _dir_name(step)
				break
		_place_npc(index)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if is_cutscene_active():
		if not _cutscene_waiting_for_beat:
			_advance_cutscene_replay(delta)
			_advance_cutscene_walks(delta)
			_cutscene_hold = maxf(0.0, _cutscene_hold - delta)
			if is_cutscene_motion_busy():
				_sort_actors()
			else:
				_run_cutscene_steps()
		_update_world_camera(_cutscene_scroll.is_finite(), delta)
		return
	# Blink player dot on Top-Right Live Town Minimap
	_minimap_blink_t += delta * 4.5
	if _minimap_player_dot:
		_minimap_player_dot.color = Color("#ff4638") if int(_minimap_blink_t) % 2 == 0 else Color("#f8f3e2")

	if active_modal != "":
		return

	var move_vec := _read_movement_input()
	var previous := player_pos
	var pad_step := _host_bound and (_pad_goal.is_finite() or not gamepad_direction.is_zero_approx())
	# Continuous keyboard travel can touch the edge of a doorway half
	# a tile before the actor reaches the row. Let the player turn at the
	# middle of that row just as when using a controller. A deliberate new
	# key press, a tap, and an explicit confirmation still respond at once.
	var street_keys := _host_bound and not _drag_moved and dpad_vec.is_zero_approx()
	var door_consumed := _step_pad(delta) if pad_step else try_enter_ahead(move_vec, street_keys)
	if not is_visible_in_tree():
		return
	if door_consumed:
		walk_anim_t = 0.0
	elif pad_step:
		pass # Already moved by _step_pad.
	elif move_vec.length_squared() > 0.01:
		_cancel_walk_path()
		_close_speech()
		_move_player_by(move_vec.normalized() * WALK_SPEED * delta)
	else:
		_walk_repath_delay = maxf(0.0, _walk_repath_delay - delta)
		_follow_walk_path(WALK_SPEED * delta)
		if walk_path.is_empty():
			if _blocked_seconds > 0.0 or _passing_index >= 0:
				_forget_passing()
		elif player_pos == previous and _passing_index < 0:
			_blocked_seconds += delta
		else:
			_blocked_seconds = 0.0

	walk_anim_t = walk_anim_t + delta if not door_consumed and player_pos != previous else 0.0
	_update_world_camera(false, delta)
	_update_player_sprite()
	_update_npcs(delta)
	_sort_actors()
	if _closed_hint_timer > 0.0 and not door_consumed:
		_closed_hint_timer = maxf(0.0, _closed_hint_timer - delta)
		if _closed_hint_timer == 0.0:
			_close_speech()
	_update_proximity()
	_update_minimap_dot()
	if walk_path.is_empty():
		if _greet_resident >= 0:
			_finish_resident_walk()
		elif not _auto_talk_target.is_empty():
			var action_id := _auto_talk_target
			_auto_talk_target = ""
			if _street_pedestrians_visible() and street_conversations.has(action_id):
				street_action_requested.emit(action_id)
		elif not auto_enter_target.is_empty():
			auto_enter_target = ""
			_push_door_once()


# ---------------------------------------------------------------------------
# Town Cutscene Director
# ---------------------------------------------------------------------------
## Start a script on the mounted town. A beat pauses until the host resumes it.
func play_town_cutscene(steps: Array) -> void:
	stop_town_cutscene()
	if steps.is_empty() or not is_node_ready():
		return
	if not active_modal.is_empty():
		close_drawer()
	_cancel_pointer()
	_cancel_walk_path()
	_close_speech()
	walk_anim_t = 0.0
	_update_player_sprite()
	_safe_root.hide()
	_building_overlay.hide()
	_cutscene_steps = steps.duplicate(true)
	_refresh_street_pedestrians()
	_run_cutscene_steps()


func is_cutscene_active() -> bool:
	return not _cutscene_steps.is_empty()


func is_cutscene_motion_busy() -> bool:
	return _cutscene_replay != null or _cutscene_hold > 0.0 or not _cutscene_walks.is_empty()


func resume_cutscene_beat() -> void:
	if _cutscene_waiting_for_beat:
		_cutscene_waiting_for_beat = false
		_run_cutscene_steps()


## Apply the rest of the current beat's stage directions and stop at its dialogue.
func skip_cutscene_motion() -> void:
	if is_cutscene_motion_busy():
		_advance_cutscene_replay(INF)
		_advance_cutscene_walks(0.0, true)
		_cutscene_hold = 0.0
		_run_cutscene_steps(true)


## Cancel playback and release the town controls. cutscene_finished is for completion.
func stop_town_cutscene() -> void:
	if not is_cutscene_active():
		return
	_cutscene_steps.clear()
	_cutscene_index = 0
	_cutscene_waiting_for_beat = false
	_cutscene_hold = 0.0
	_cutscene_walks.clear()
	_cutscene_replay = null
	_cutscene_scroll = Vector2.INF
	_cutscene_camera_target = "player"
	for actor: CutsceneActor in _cutscene_actors.values():
		_actor_layer.remove_child(actor.node)
		actor.node.queue_free()
	_cutscene_actors.clear()
	_player_sprite.show()
	_refresh_street_pedestrians()
	_cancel_pointer()
	_door_press_latched = _door_input_held()
	walk_anim_t = 0.0
	_update_player_sprite()
	_sort_actors()
	_safe_root.show()
	_building_overlay.show()
	_update_proximity()
	_update_minimap_dot()


func _run_cutscene_steps(skip_motion := false) -> void:
	while _cutscene_index < _cutscene_steps.size():
		var step: Variant = _cutscene_steps[_cutscene_index]
		_cutscene_index += 1
		if step is Dictionary and step.get("op") == "beat" and not str(step.get("id", "")).is_empty():
			_cutscene_waiting_for_beat = true
			_sort_actors()
			if skip_motion:
				_update_world_camera(true)
			cutscene_beat_reached.emit(str(step["id"]))
			return
		if not step is Dictionary or not _start_cutscene_step(step):
			push_warning("Invalid town cutscene step %d: %s" % [_cutscene_index, str(step)])
			stop_town_cutscene()
			return
		if skip_motion:
			_advance_cutscene_replay(INF)
			_advance_cutscene_walks(0.0, true)
			_cutscene_hold = 0.0
		elif is_cutscene_motion_busy():
			_sort_actors()
			return
	stop_town_cutscene()
	cutscene_finished.emit()


func _start_cutscene_step(step: Dictionary) -> bool:
	var id := str(step.get("actor", ""))
	var facing := str(step.get("face", "down"))
	match step.get("op", ""):
		"replay":
			_cutscene_replay = step.clip
			_cutscene_frame = float(step.first)
			_cutscene_end_frame = int(step.last)
			_advance_cutscene_replay(0.0)
		"spawn":
			return _spawn_cutscene_actor(id, str(step.get("sprite", "")), _cutscene_cell(step.get("cell")), facing)
		"move_player":
			var cell := _cutscene_cell(step.get("cell"))
			if not _is_cutscene_street_cell(cell) or not facing in SpriteBank.DIRECTIONS:
				return false
			_pose_cutscene_actor("player", _cell_center(cell), facing)
		"walk":
			return _start_cutscene_walks([step])
		"parallel":
			return _start_cutscene_walks(step.get("walks"))
		"face":
			if not _has_cutscene_actor(id) or not facing in SpriteBank.DIRECTIONS:
				return false
			_pose_cutscene_actor(id, _cutscene_actor_position(id), facing)
		"look_around":
			return _queue_cutscene_looks(id, step.get("dirs"), step.get("hold", 0.35))
		"wait":
			_cutscene_hold = _cutscene_number(step.get("sec"))
			return _cutscene_hold >= 0.0
		"camera":
			var target: Variant = step.get("target")
			if target is String:
				if not _has_cutscene_actor(target):
					return false
			else:
				target = _cutscene_cell(target)
				if target == Vector2i(-1, -1):
					return false
			_cutscene_camera_target = target
			_cutscene_hold = CUTSCENE_CAMERA_HOLD
		"remove":
			if not _cutscene_actors.has(id):
				return false
			var actor := _cutscene_actors[id]
			_actor_layer.remove_child(actor.node)
			actor.node.queue_free()
			_cutscene_actors.erase(id)
			if _cutscene_camera_target is String and _cutscene_camera_target == id:
				_cutscene_camera_target = "player"
		_:
			return false
	return true


func _advance_cutscene_replay(delta: float) -> void:
	if _cutscene_replay == null:
		return
	_cutscene_frame = minf(_cutscene_frame + delta * _cutscene_replay.fps, _cutscene_end_frame)
	var frame := floori(_cutscene_frame)
	var poses := _cutscene_replay.poses_at(frame)
	var captain := str(_cutscene_replay.source.captain)
	var scale_to_town := float(tile_size) / MDReplay.TILE
	_cutscene_scroll = _cutscene_replay.scroll_at(frame) * scale_to_town
	_player_sprite.visible = poses.has(captain)
	for id: String in _cutscene_actors:
		_cutscene_actors[id].node.visible = poses.has(id)
	for id: String in poses:
		var pose: Dictionary = poses[id]
		var point: Vector2 = pose.pixel * scale_to_town + Vector2.ONE * tile_size * 0.5
		var node := _player_sprite
		if id == captain:
			player_pos = point
			player_dir = pose.face
		else:
			if not _cutscene_actors.has(id):
				_create_cutscene_actor(id, pose.sprite)
			var actor := _cutscene_actors[id]
			actor.position = point
			actor.facing = pose.face
			node = actor.node
		node.texture = SpriteBank.get_frame(pose.sprite, pose.face, pose.animation)
		_position_actor(node, point)
	_sort_actors()
	if _cutscene_frame >= _cutscene_end_frame:
		_cutscene_replay = null


func _cutscene_number(value: Variant) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return float(value)
	return -1.0


func _cutscene_cell(value: Variant) -> Vector2i:
	var cell := Vector2i(-1, -1)
	if value is Vector2i:
		cell = value
	elif value is Array and value.size() == 2:
		var x := _cutscene_number(value[0])
		var y := _cutscene_number(value[1])
		if x >= 0.0 and x < map_w and y >= 0.0 and y < map_h and x == floorf(x) and y == floorf(y):
			cell = Vector2i(int(x), int(y))
	return cell if Rect2i(0, 0, map_w, map_h).has_point(cell) else Vector2i(-1, -1)


func _is_cutscene_street_cell(cell: Vector2i) -> bool:
	return _is_tile_walkable(cell.x, cell.y) and not _door_cells.has(cell)


func _has_cutscene_actor(id: String) -> bool:
	return id == "player" or _cutscene_actors.has(id)


func _cutscene_actor_position(id: String) -> Vector2:
	return player_pos if id == "player" else _cutscene_actors[id].position


func _spawn_cutscene_actor(id: String, sprite_id: String, cell: Vector2i, facing: String) -> bool:
	if id.is_empty() or _has_cutscene_actor(id) or not _is_cutscene_street_cell(cell) or not facing in SpriteBank.DIRECTIONS:
		return false
	if not SpriteBank.has_actor(sprite_id):
		return false
	_create_cutscene_actor(id, sprite_id)
	_pose_cutscene_actor(id, _cell_center(cell), facing)
	return true


func _create_cutscene_actor(id: String, sprite_id: String) -> void:
	var actor := CutsceneActor.new()
	actor.node = TextureRect.new()
	actor.node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	actor.node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actor.sprite_id = sprite_id
	_actor_layer.add_child(actor.node)
	_cutscene_actors[id] = actor


func _pose_cutscene_actor(id: String, point: Vector2, facing: String, elapsed := 0.0) -> void:
	if id == "player":
		player_pos = point
		player_dir = facing
		walk_anim_t = elapsed
		_update_player_sprite()
		return
	var actor := _cutscene_actors[id]
	actor.position = point
	actor.facing = facing
	var frame := floori(elapsed * SpriteBank.get_fps(actor.sprite_id)) if elapsed > 0.0 else -1
	actor.node.texture = SpriteBank.get_frame(actor.sprite_id, facing, frame)
	_position_actor(actor.node, point)


func _queue_cutscene_looks(id: String, dirs: Variant, hold: Variant) -> bool:
	var seconds := _cutscene_number(hold)
	if not _has_cutscene_actor(id) or not dirs is Array or dirs.is_empty() or seconds < 0.0:
		return false
	for direction: Variant in dirs:
		if not direction in SpriteBank.DIRECTIONS:
			return false
	for index in range(dirs.size() - 1, -1, -1):
		_cutscene_steps.insert(_cutscene_index, {"op": "wait", "sec": seconds})
		_cutscene_steps.insert(_cutscene_index, {"op": "face", "actor": id, "face": dirs[index]})
	return true


## Waypoints are connected by straight street segments. Validate every crossed tile.
func _start_cutscene_walks(walks: Variant) -> bool:
	if not walks is Array or walks.is_empty():
		return false
	for spec: Variant in walks:
		if not spec is Dictionary:
			return false
		var id := str(spec.get("actor", ""))
		var path: Variant = spec.get("path")
		var speed := _cutscene_number(spec.get("speed", CUTSCENE_WALK_SPEED))
		if not _has_cutscene_actor(id) or _cutscene_walks.has(id) or not path is Array or path.is_empty() or speed <= 0.0:
			return false
		var point := _cutscene_actor_position(id)
		var cell := _cell_at(point)
		if not _is_cutscene_street_cell(cell):
			return false
		var walk := CutsceneWalk.new()
		walk.speed = speed
		if not point.is_equal_approx(_cell_center(cell)):
			walk.path.append(_cell_center(cell))
		for waypoint: Variant in path:
			var goal := _cutscene_cell(waypoint)
			if not _is_cutscene_street_cell(goal) or (cell.x != goal.x and cell.y != goal.y):
				return false
			var step := (goal - cell).sign()
			while cell != goal:
				cell += step
				if not _is_cutscene_street_cell(cell):
					return false
			walk.path.append(_cell_center(goal))
		_cutscene_walks[id] = walk
	return true


func _advance_cutscene_walks(delta: float, skip_motion := false) -> void:
	for id: String in _cutscene_walks.keys():
		var walk := _cutscene_walks[id]
		var point := _cutscene_actor_position(id)
		var facing := player_dir if id == "player" else _cutscene_actors[id].facing
		var budget := INF if skip_motion else walk.speed * delta
		while not walk.path.is_empty() and budget > 0.0:
			var target := walk.path[0]
			var offset := target - point
			var distance := offset.length()
			if not offset.is_zero_approx():
				facing = _movement_facing(offset)
			if distance > budget:
				point = point.move_toward(target, budget)
				break
			point = target
			walk.path.pop_front()
			budget -= distance
		if walk.path.is_empty():
			_cutscene_walks.erase(id)
			walk.elapsed = 0.0
		else:
			walk.elapsed += delta
		_pose_cutscene_actor(id, point, facing, walk.elapsed)


# A pedestrian can step into a cul-de-sac whose only permitted exit is
# under the captain's feet (e.g. the alley south of Hamburg church). The
# usual repath cannot succeed while both keep their squares. Yield one
# legal step only on point-and-walk, keeping the player's actual goal.
func _yield_at_dead_end(blocked: Vector2i) -> void:
	if _greet_resident >= 0 or _yield_floor.is_finite() or not _npc_cells.has(blocked):
		return
	var here := player_cell()
	if not _is_npc_street_cell(here) or here.distance_squared_to(blocked) != 1:
		return
	for offset: Vector2i in STREET_STEPS:
		var exit := blocked + offset
		if exit != here and _is_npc_street_cell(exit):
			return # Keep normal street traffic and manual movement intact.
	# Prefer a spot outside the resident's route. They must be able to
	# move off 'here' in another direction after leaving 'blocked'.
	for offset: Vector2i in STREET_STEPS:
		var side := here + offset
		if side == blocked or not _is_player_street_cell(side) or _pedestrian_occupies(side):
			continue
		for step: Vector2i in STREET_STEPS:
			var lane := here + step
			if lane == side or lane == blocked or not _is_npc_street_cell(lane) or _pedestrian_occupies(lane):
				continue
			_yield_floor = _cell_center(side)
			walk_path.push_front(_yield_floor)
			return


func _follow_walk_path(distance: float) -> void:
	# Keeping our own cell at the front prevents the path reservation from
	# claiming the resident's exit a second time while we wait beside it.
	if not walk_path.is_empty() and player_pos == _yield_floor:
		if _walk_repath_delay > 0.0:
			return
		_walk_repath_delay = WALK_REPATH_SECONDS
		var onward := _compute_bfs_path(_cell_at(walk_path.back()), true)
		if onward.is_empty():
			return
		walk_path = onward
		_yield_floor = Vector2.INF
	while not walk_path.is_empty() and distance > 0.0:
		var target := walk_path[0]
		if _pedestrian_occupies(_cell_at(target)):
			if _walk_repath_delay == 0.0:
				_walk_repath_delay = WALK_REPATH_SECONDS
				var path := _compute_bfs_path(_cell_at(walk_path.back()), true)
				if not path.is_empty():
					walk_path = path
					_yield_floor = Vector2.INF
				else:
					_yield_at_dead_end(_cell_at(target))
			return
		var diff := target - player_pos
		var length := diff.length()
		_update_facing(diff)
		if length <= distance:
			player_pos = target
			if target == _yield_floor:
				return
			walk_path.pop_front()
			distance -= length
		else:
			player_pos += diff * (distance / length)
			return


func _step_pad(delta: float) -> bool:
	var distance := tile_size * delta / PAD_STEP_SECONDS
	while distance > 0.001:
		if not _pad_goal.is_finite():
			var axis := gamepad_direction
			if axis.is_zero_approx():
				_door_press_latched = false
				break
			var dir := Vector2(signf(axis.x), 0) if absf(axis.x) > absf(axis.y) else Vector2(0, signf(axis.y))
			_cancel_walk_path()
			_close_speech()
			_update_facing(dir)
			if try_enter_ahead(dir):
				return true
			var goal := player_cell() + Vector2i(dir)
			if not _is_player_street_cell(goal) or _pedestrian_occupies(goal):
				break
			_pad_goal = _cell_center(goal)
		var remaining := player_pos.distance_to(_pad_goal)
		player_pos = player_pos.move_toward(_pad_goal, distance)
		distance -= remaining
		if remaining <= 0.001 or player_pos.is_equal_approx(_pad_goal):
			player_pos = _pad_goal
			_pad_goal = Vector2.INF
	return false


func _cancel_walk_path() -> void:
	_greet_resident = -1
	_pad_goal = Vector2.INF
	_walk_repath_delay = 0.0
	_yield_floor = Vector2.INF
	_forget_passing()
	walk_path.clear()
	auto_enter_target = ""
	_auto_talk_target = ""


## An upward intent is eligible at the approach tile and within the doorway width.
func _door_ahead(direction: Vector2) -> Dictionary:
	if absf(direction.y) < 0.1 or absf(direction.x) > absf(direction.y):
		return {}
	var cell := player_cell()
	var door := _building_at_door(cell + (Vector2i.DOWN if direction.y>0 else Vector2i.UP))
	if not door.is_empty() and _approach_cell(door) == cell:
		var center := _cell_center(cell)
		if absf(player_pos.x - center.x) <= tile_size * 0.5 - FOOT_HALF_WIDTH:
			return door
	if not _host_bound and direction.y<0:
		# The standalone demo also opens from the square below its approach marker.
		return _building_at_door(cell + Vector2i.UP * 2)
	return {}


func _building_at_door(cell: Vector2i) -> Dictionary:
	var building: Dictionary = _door_cells.get(cell, {})
	if not building.is_empty() and _can_enter_facility(building["id"]):
		return building
	return {}


## Building thresholds face north. A southbound path can also end at a
## transition, but it is only entered from its marked approach cell.
## Returns true when the press was consumed by a door.
func try_enter_ahead(direction: Vector2, continuous_key := false) -> bool:
	if is_cutscene_active():
		return false
	if absf(direction.y) < 0.1 or absf(direction.x) > absf(direction.y):
		if not _door_input_held():
			_door_press_latched = false
		return false
	var door := _door_ahead(direction)
	if door.is_empty():
		return false
	if _door_press_latched:
		return true
	if continuous_key:
		var centre := _cell_center(_approach_cell(door))
		if (centre.y - player_pos.y) * signf(direction.y) > 0.05:
			return false
	_door_press_latched = true
	_cancel_walk_path()
	player_pos = _cell_center(_approach_cell(door))
	player_dir = "down" if direction.y>0 else "up"
	walk_anim_t = 0.0
	_update_player_sprite()
	_sort_actors()
	_enter_facility(door)
	return true


func _push_door_once() -> void:
	_door_press_latched = false
	if not try_enter_ahead(Vector2.UP):try_enter_ahead(Vector2.DOWN)
	_door_press_latched = false


const KeyLayout=preload("res://voyage_layout.gd")

func _door_input_held() -> bool:
	return _drag_moved or _pointer_on_dpad or absf(gamepad_direction.y)>0.5 or KeyLayout.movement(self).y!=0

func _read_movement_input() -> Vector2:
	if _drag_moved:return dpad_vec
	return dpad_vec+gamepad_direction+KeyLayout.movement(self)

func _move_player_by(delta_pos: Vector2) -> void:
	_update_facing(delta_pos)
	var steps := maxi(1, ceili(delta_pos.length() / 8.0))
	var step := delta_pos / steps
	for i in steps:
		var next_x := Vector2(player_pos.x + step.x, player_pos.y)
		if _is_world_pos_walkable(next_x):
			player_pos.x = next_x.x
		var next_y := Vector2(player_pos.x, player_pos.y + step.y)
		if _is_world_pos_walkable(next_y):
			player_pos.y = next_y.y


func _update_facing(v: Vector2) -> void:
	if absf(v.x) > absf(v.y) or absf(v.y) > 0.01:
		player_dir = _movement_facing(v)


func _movement_facing(v: Vector2) -> String:
	if absf(v.x) > absf(v.y):
		return "right" if v.x > 0 else "left"
	return "down" if v.y > 0 else "up"


# Optional player-only ground layer. Original street data, scripts and
# pedestrian cell rules remain authoritative for all other actors.
var street_ground = null
var _recheck_ground_after_speech := false

func use_ground(next) -> void:
	if next == street_ground: return
	street_ground = next
	_recheck_ground_after_speech = false
	if street_ground != null:
		street_ground.configure(_md_tiles)
		return
	# F8 restores the old blocked plants. If the captain is on a plant
	# (or has one foot across its edge), move only as far as necessary.
	_cancel_walk_path()
	if is_cutscene_active() or _ground_supports_feet(): return
	# A pixel shrub can occupy the spot from which we hailed the resident.
	# Hold that spot for the whole conversation, including an F8 round trip.
	if _speaking_resident >= 0:
		_recheck_ground_after_speech = true
		return
	_reseat_on_pixel_ground()


func _reseat_on_pixel_ground() -> void:
	var cell := player_cell()
	if not _is_player_street_cell(cell) or _pedestrian_occupies(cell):
		cell = _nearest_pier_street(cell)
	player_pos = _cell_center(cell)
	_update_player_sprite()
	_sort_actors()
	_update_world_camera(true)


func _ground_supports_feet() -> bool:
	var feet := _actor_feet(player_pos)
	for q: Vector2 in [feet.position,feet.end,Vector2(feet.position.x,feet.end.y),Vector2(feet.end.x,feet.position.y)]:
		if not _is_player_street_cell(_cell_at(q)): return false
	return true


func _cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size


func _cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / tile_size).floor())


func player_cell() -> Vector2i:
	return _cell_at(player_pos)


func _door_cell(building: Dictionary) -> Vector2i:
	return building.get("door_cell", Vector2i(int(building["door_tx"]), int(building["door_ty"])))


func _approach_cell(building: Dictionary) -> Vector2i:
	return building.get("approach_cell", _door_cell(building))


func _is_tile_walkable(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return false
	if ty >= walkable_rows.size():
		return true
	var row: String = walkable_rows[ty]
	return tx < row.length() and row[tx] == "1"


func _is_world_pos_walkable(pos: Vector2) -> bool:
	var feet := _actor_feet(pos)
	for corner: Vector2 in [feet.position, Vector2(feet.end.x, feet.position.y),
			Vector2(feet.position.x, feet.end.y), feet.end]:
		var cell := _cell_at(corner)
		if not _is_player_street_cell(cell) or _pedestrian_occupies(cell):
			return false
	return true


func _actor_feet(pos: Vector2) -> Rect2:
	return Rect2(pos - Vector2(FOOT_HALF_WIDTH, 4), Vector2(FOOT_HALF_WIDTH * 2, 12))


func _npc_origin_cell(index: int) -> Vector2i:
	var target := _npc_cells[index]
	return target - Vector2i((_cell_center(target) - _npc_positions[index]).sign())


func _pedestrian_occupies(cell: Vector2i, vacating: int = -1) -> bool:
	for index in _npc_nodes.size():
		if _npc_nodes[index].visible and (cell == _npc_cells[index] or (index != vacating and cell == _npc_origin_cell(index))):
			return true
	return false


func _nearest_pier_street(origin: Vector2i) -> Vector2i:
	var best := origin
	var distance := INF
	for cell in _streets_from_pier:
		var d := Vector2(origin).distance_squared_to(Vector2(cell))
		if d < distance and not _door_cells.has(cell) and not _pedestrian_occupies(cell):
			best = cell
			distance = d
	return best


func _is_player_street_cell(cell: Vector2i) -> bool:
	var ground_ok := _is_tile_walkable(cell.x,cell.y)
	if not ground_ok and street_ground != null:
		ground_ok = street_ground.opens(cell.x,cell.y)
	return ground_ok and (not _host_bound or not _door_cells.has(cell))


func _compute_bfs_path(goal_tile: Vector2i, avoid_pedestrians := false, vacating: int = -1) -> Array[Vector2]:
	var start := player_cell()
	if not _is_player_street_cell(goal_tile) or (avoid_pedestrians and _pedestrian_occupies(goal_tile, vacating)):
		return []
	if start == goal_tile:
		return [_cell_center(goal_tile)]

	var queue: Array[Vector2i] = [start]
	var came_from: Dictionary = {start: start}
	var found := false

	while queue.size() > 0:
		var cur: Vector2i = queue.pop_front()
		if cur == goal_tile:
			found = true
			break
		for d in STREET_STEPS:
			var nxt: Vector2i = cur + d
			if not came_from.has(nxt) and _is_player_street_cell(nxt) and (not avoid_pedestrians or not _pedestrian_occupies(nxt, vacating)):
				came_from[nxt] = cur
				queue.append(nxt)

	if not found:
		return []

	var rev: Array[Vector2] = []
	var c := goal_tile
	while c != start:
		rev.append(_cell_center(c))
		c = came_from[c]
	rev.reverse()
	if not player_pos.is_equal_approx(_cell_center(start)):
		rev.push_front(_cell_center(start))
	return rev


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_cutscene_active():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		match kev.keycode:
			KEY_ESCAPE:
				if active_modal != "":
					close_drawer()
				elif _speech_panel.visible:
					_close_speech()
				elif _host_bound:
					return
				get_viewport().set_input_as_handled()
			KEY_E, KEY_ENTER, KEY_SPACE:
				if active_modal == "":
					_trigger_context_action()
					get_viewport().set_input_as_handled()
			KEY_M:
				if active_modal == "_quicknav":
					close_drawer()
				else:
					open_quick_directory()
				get_viewport().set_input_as_handled()
			KEY_F:
				open_facility("pier")
				get_viewport().set_input_as_handled()
			KEY_L:
				open_facility(_tavern_id())
				get_viewport().set_input_as_handled()
			KEY_Q:
				open_sail_confirm()
				get_viewport().set_input_as_handled()
			KEY_T:
				if not _host_bound:
					cycle_time_phase()
				get_viewport().set_input_as_handled()
			KEY_F9:
				_cycle_preview_profile()
				get_viewport().set_input_as_handled()
			KEY_F10:
				if _host_bound:return
				show_s23u_safe_overlay = not show_s23u_safe_overlay
				_overlay_guide.visible = show_s23u_safe_overlay
				_overlay_guide.queue_redraw()
				get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Scene Tree Construction
# ---------------------------------------------------------------------------
func _build_scene_tree() -> void:
	# 1. Walkable Top-Down Lisbon World Viewport
	_world_clip = Control.new()
	_world_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_clip.clip_contents = true
	add_child(_world_clip)

	_world_frame = Control.new()
	_world_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_frame.clip_contents = true
	_world_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_clip.add_child(_world_frame)

	_world_root = Control.new()
	_world_root.size = Vector2(map_w * tile_size, map_h * tile_size)
	_world_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_frame.add_child(_world_root)

	# 拖拽超过阈值后在城图上方显示罗盘。
	_drag_ring = Control.new()
	_drag_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drag_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_ring.z_index = 10
	_drag_ring.hide()
	_drag_ring.draw.connect(_draw_drag_ring)
	_world_clip.add_child(_drag_ring)

	_town_map_rect = TextureRect.new()
	_town_map_rect.position = Vector2.ZERO
	_town_map_rect.size = Vector2(map_w * tile_size, map_h * tile_size)
	_town_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_town_map_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_town_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_root.add_child(_town_map_rect)

	_actor_layer = Control.new()
	_actor_layer.name = "Actors"
	_actor_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# OpeningView attaches its CRT pass after these children, so the composited
	# town, sprites and foreground share one pass.
	_town_map_rect.add_child(_actor_layer)

	for n in npcs:
		var nr := TextureRect.new()
		nr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		nr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_actor_layer.add_child(nr)
		_npc_nodes.append(nr)
		_npc_poses.append({})
		_npc_cells.append(Vector2i(int(n["tx"]), int(n["ty"])))
		_npc_dirs.append("down")
		_npc_positions.append(Vector2.ZERO)
		_npc_anim_times.append(0.0)

	# Walkable Pixel Captain Sprite
	_player_sprite = TextureRect.new()
	_player_sprite.texture = PortUITheme.get_tex("sprite_captain_down")
	_player_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_player_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actor_layer.add_child(_player_sprite)

	_roof_overlay = TextureRect.new()
	_roof_overlay.name = "TownForeground"
	_roof_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_roof_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_roof_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_town_map_rect.add_child(_roof_overlay)
	_roof_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_building_overlay = Control.new()
	_building_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_root.add_child(_building_overlay)
	_rebuild_roof_tags()

	_conversation_markers = Control.new()
	_conversation_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_conversation_markers.z_index = 1
	_conversation_markers.draw.connect(_draw_street_conversations)
	_world_root.add_child(_conversation_markers)

	# Keep the old prompt node hidden for callers that inspect its visibility.
	_door_prompt_pill = PanelContainer.new()
	_door_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_door_prompt_pill.hide()
	_world_root.add_child(_door_prompt_pill)

	# Safe-Area HUD Container
	_safe_root = MarginContainer.new()
	_safe_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_root)

	var hud_vbox := VBoxContainer.new()
	hud_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_root.add_child(hud_vbox)

	# Captain status, port plaque and town instruments.
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_vbox.add_child(top_row)
	_md_top = top_row

	top_row.add_child(_build_captain_card())

	var sp_tl := Control.new()
	sp_tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(sp_tl)

	top_row.add_child(_build_slim_port_plaque())

	var sp_tr := Control.new()
	sp_tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(sp_tr)

	top_row.add_child(_build_top_right_radar())

	var hud_spacer := Control.new()
	hud_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_vbox.add_child(hud_spacer)

	# NPC Dialogue Scroll (anchored cleanly above bottom edge)
	_speech_panel = _build_speech_scroll()
	_speech_panel.visible = false
	hud_vbox.add_child(_speech_panel)

	# Optional touch steering and quick travel. The full dock is for preview.
	var bottom_row := HBoxContainer.new()
	bottom_row.alignment = BoxContainer.ALIGNMENT_END
	bottom_row.add_theme_constant_override("separation", 8)
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_vbox.add_child(bottom_row)
	_md_bottom = bottom_row

	var left_wrap := VBoxContainer.new()
	left_wrap.alignment = BoxContainer.ALIGNMENT_END
	left_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(left_wrap)

	_dpad_widget = _BrassDPadControl.new()
	_dpad_widget.custom_minimum_size = Vector2(118, 118)
	left_wrap.add_child(_dpad_widget)

	_pc_walk_bar = _build_pc_walk_bar()
	left_wrap.add_child(_pc_walk_bar)

	var sp_bot := Control.new()
	sp_bot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(sp_bot)

	bottom_row.add_child(_build_bottom_5_dock())
	_quick_directory_button = Button.new()
	_quick_directory_button.name = "QuickDirectoryButton"
	_quick_directory_button.text = "速行"
	_quick_directory_button.custom_minimum_size = Vector2(62, 44)
	_quick_directory_button.focus_mode = Control.FOCUS_NONE
	_quick_directory_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_quick_directory_button.pressed.connect(open_quick_directory)
	_quick_directory_button.hide()
	bottom_row.add_child(_quick_directory_button)

	# 4. S23 Ultra Safe-Area Debug Overlay (F10)
	_overlay_guide = _SafeAreaGuideOverlay.new()
	_overlay_guide.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_guide.visible = show_s23u_safe_overlay
	add_child(_overlay_guide)

	# The dimmer intercepts clicks over the whole HUD. The shared drawer sits
	# above it and centers in the safe region above the command dock.
	_drawer_dimmer = ColorRect.new()
	_drawer_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_dimmer.color = Color(0.11, 0.07, 0.04, 0.44)
	_drawer_dimmer.z_index = _drag_ring.z_index + 1
	_drawer_dimmer.hide()
	_drawer_dimmer.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
			close_drawer()
	)
	add_child(_drawer_dimmer)

	_drawer_center = CenterContainer.new()
	_drawer_center.name = "ModalCenter"
	_drawer_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_center.z_index = _drawer_dimmer.z_index
	add_child(_drawer_center)
	_drawer_panel = _build_facility_drawer()
	_drawer_panel.hide()
	_drawer_center.add_child(_drawer_panel)
	resized.connect(_fit_drawer)
	_cmd_box.minimum_size_changed.connect(_fit_drawer)


func _build_captain_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "CaptainCard"
	card.custom_minimum_size = Vector2(206, 46)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_chart", 12, 7, 4))
	if _paper_mat:
		card.material = _paper_mat

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	card.add_child(hb)

	_captain_portrait = TextureRect.new()
	_captain_portrait.texture = PortUITheme.get_tex("portrait_captain")
	_captain_portrait.custom_minimum_size = Vector2(32, 32)
	_captain_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_captain_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_captain_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_captain_portrait)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(info)

	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 4)
	info.add_child(r1)
	_lbl_date = _make_label("5月17日", 12, PortUITheme.COL_CRIMSON)
	r1.add_child(_lbl_date)
	_lbl_gold = _make_label("12,480G", 12, PortUITheme.COL_SEPIA)
	_lbl_gold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r1.add_child(_lbl_gold)

	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 4)
	info.add_child(r2)
	_lbl_food = _add_captain_stat(r2, "icon_food", "24")
	_lbl_water = _add_captain_stat(r2, "icon_water", "18")
	_lbl_crew = _add_captain_stat(r2, "icon_crew", "20")
	_lbl_hull = _add_captain_stat(r2, "icon_ship", "100")

	return card


func _add_captain_stat(row: HBoxContainer, icon_name: String, value: String) -> Label:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 2)
	row.add_child(pair)
	var icon := _make_icon(icon_name, 13)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pair.add_child(icon)
	var label := _make_label(value, 11, PortUITheme.COL_INK)
	pair.add_child(label)
	return label


func _build_slim_port_plaque() -> PanelContainer:
	var plaque := PanelContainer.new()
	plaque.name = "PortPlaque"
	plaque.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_ornate", 14, 10, 3))
	plaque.custom_minimum_size = Vector2(200, 42)
	plaque.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if _paper_mat:
		plaque.material = _paper_mat

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	plaque.add_child(rows)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 5)
	rows.add_child(row)
	_plaque_crest = _make_icon("crest_portugal", 18)
	_plaque_crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	row.add_child(_plaque_crest)

	_lbl_port_name = _make_label("里斯本", 14, PortUITheme.COL_INK)
	row.add_child(_lbl_port_name)
	_lbl_port_zone = _make_label("葡萄牙首都 · 码头大道", 11, PortUITheme.COL_SEPIA)
	_lbl_port_zone.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_lbl_port_zone)

	_lbl_port_stats = _make_label("商业840 · 工业720 · 物价102%", 11, PortUITheme.COL_SEPIA)
	_lbl_port_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_lbl_port_stats)

	return plaque


func _build_top_right_radar() -> HBoxContainer:
	var hb := HBoxContainer.new()
	_town_instruments = hb
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 6)
	hb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	_dpad_toggle = Button.new()
	_dpad_toggle.custom_minimum_size = Vector2(66, 34)
	_dpad_toggle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_dpad_toggle.focus_mode = Control.FOCUS_NONE
	_dpad_toggle.tooltip_text = "显示或隐藏虚拟十字键"
	_dpad_toggle.add_theme_font_size_override("font_size", 11)
	_dpad_toggle.pressed.connect(func():
		show_dpad = not show_dpad
		dpad_visibility_changed.emit(show_dpad)
	)
	hb.add_child(_dpad_toggle)

	_clock_btn = Button.new()
	_clock_btn.custom_minimum_size = Vector2(76, 84)
	_clock_btn.focus_mode = Control.FOCUS_NONE
	_clock_btn.tooltip_text = "切换预览时辰 [T]"
	_clock_btn.pressed.connect(func():
		if not _host_bound:
			cycle_time_phase()
	)
	hb.add_child(_clock_btn)

	var cv := VBoxContainer.new()
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 1)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_btn.add_child(cv)

	_sundial_tex = TextureRect.new()
	_sundial_tex.texture = PortUITheme.get_tex("sundial_day")
	_sundial_tex.custom_minimum_size = Vector2(44, 44)
	_sundial_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sundial_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_sundial_tex)

	_lbl_clock_time = _make_label("14:00 昼", 12, PortUITheme.COL_INK)
	_lbl_clock_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_clock_time.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_clock_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_lbl_clock_time)

	_lbl_clock_status = _make_label("开市中", 11, PortUITheme.COL_GREEN)
	_lbl_clock_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_lbl_clock_status)

	_clock_badge = PanelContainer.new()
	_clock_badge.name = "TownClockBadge"
	_clock_badge.custom_minimum_size = Vector2(68, 32)
	_clock_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_badge.add_theme_stylebox_override("panel", PortUITheme.make_9slice("btn_normal", 10, 6, 4))
	_clock_badge.hide()
	hb.add_child(_clock_badge)

	# Right: LIVE Top-Down Town Minimap with Real-Time Blinking Captain Marker!
	# 默认关掉：城内图信息量太低（32×32 的图缩到 84×52，色点分不清设施），
	# 想要时把 show_minimap 打开即可，速行导览（右下「速行」/ M 键）仍然在。
	if show_minimap:
		_minimap_button = _build_minimap_button()
		hb.add_child(_minimap_button)

	return hb


func _build_minimap_button() -> Button:
	var map_btn := Button.new()
	map_btn.custom_minimum_size = Vector2(108, 84)
	map_btn.tooltip_text = "点击打开全城速行导览 [%s]"%KeyLayout.hint(self,"directory",true)
	map_btn.pressed.connect(open_quick_directory)

	var mv := VBoxContainer.new()
	mv.set_anchors_preset(Control.PRESET_FULL_RECT)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.add_theme_constant_override("separation", 2)
	mv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_btn.add_child(mv)

	_minimap_frame = Control.new()
	_minimap_frame.custom_minimum_size = Vector2(84, 52)
	_minimap_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_minimap_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_child(_minimap_frame)

	var map_tex := TextureRect.new()
	map_tex.texture = PortUITheme.get_tex("minimap_lisbon_topdown")
	map_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	map_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_frame.add_child(map_tex)
	_minimap_tex_rect = map_tex

	_minimap_player_dot = ColorRect.new()
	_minimap_player_dot.size = Vector2(4, 4)
	_minimap_player_dot.color = Color("#ff4638")
	_minimap_player_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_frame.add_child(_minimap_player_dot)

	var map_lbl := _make_label("城内图 [%s]"%KeyLayout.hint(self,"directory",true), 11, PortUITheme.COL_SEPIA)
	map_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(map_lbl)

	return map_btn


func _build_pc_walk_bar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_chart", 10.0, 10.0, 5.0))
	bar.custom_minimum_size = Vector2(392, 32)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	bar.add_child(hb)

	_lbl_pc_zone_hint = _make_label("WASD / 点击行走 · 门前按 W 进门", 11, PortUITheme.COL_SEPIA)
	hb.add_child(_lbl_pc_zone_hint)

	var pbtn := Button.new()
	pbtn.flat = true
	pbtn.tooltip_text = "切换 PC / 三星 S23 Ultra 触控预览 [F9]"
	pbtn.pressed.connect(_cycle_preview_profile)
	_lbl_profile_chip = _make_label("[PC]", 11, PortUITheme.COL_CRIMSON)
	pbtn.add_child(_lbl_profile_chip)
	hb.add_child(pbtn)

	return bar


func _build_bottom_5_dock() -> HBoxContainer:
	_cmd_box = HBoxContainer.new()
	_cmd_box.alignment = BoxContainer.ALIGNMENT_END
	_cmd_box.add_theme_constant_override("separation", 4)

	# 1. Contextual Enter/Talk Button
	var ctx := _make_dock_tile("进入", "icon_enter", "E", false)
	_btn_context = ctx["btn"]
	_context_highlight = PortUITheme.make_9slice("btn_active", 10.0, 6.0, 4.0)
	_ic_context = ctx["icon"]
	_lbl_context = ctx["label"]
	_hk_context = ctx["hk"]
	_btn_context.pressed.connect(_trigger_context_action)
	_cmd_box.add_child(_btn_context)
	_cmd_buttons.append(ctx)

	# 2. Quick Directory / Fast Travel ("速行")
	var qn := _make_dock_tile("速行", "icon_quicknav", "M", false)
	qn["btn"].pressed.connect(open_quick_directory)
	_cmd_box.add_child(qn["btn"])
	_cmd_buttons.append(qn)

	# 3. Fleet & Supply ("船队")
	var fl := _make_dock_tile("船队", "icon_fleet", "F", false)
	fl["btn"].pressed.connect(func(): open_facility("pier"))
	_cmd_box.add_child(fl["btn"])
	_cmd_buttons.append(fl)

	# 4. Captain's Log ("日志")
	var lg := _make_dock_tile("日志", "icon_logbook", "L", false)
	lg["btn"].pressed.connect(func(): open_facility(_tavern_id()))
	_cmd_box.add_child(lg["btn"])
	_cmd_buttons.append(lg)

	# 5. Crimson Set Sail CTA ("出航" - twin of sailing UI's "靠港"!)
	var sl := _make_dock_tile("出航", "icon_sail", "Q", true)
	_btn_sail = sl["btn"]
	_hk_sail = sl["hk"]
	_btn_sail.pressed.connect(open_sail_confirm)
	_cmd_box.add_child(_btn_sail)

	return _cmd_box


func _make_dock_tile(lbl_txt: String, icon_name: String, hk_txt: String, is_crimson: bool) -> Dictionary:
	var btn := Button.new()
	if is_crimson:
		btn.theme_type_variation = "CrimsonButton"

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var ic := _make_icon(icon_name, 18)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(ic)

	var lbl := _make_label(lbl_txt, 12, PortUITheme.COL_PAPER_HI if is_crimson else PortUITheme.COL_INK)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lbl)

	var hk := _make_label(hk_txt, 9, PortUITheme.COL_GOLD_HI if is_crimson else PortUITheme.COL_BRONZE)
	hk.position = Vector2(6, 4)
	hk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hk)

	return {"btn": btn, "icon": ic, "label": lbl, "hk": hk}


func _build_speech_scroll() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_ornate", 16.0, 12.0, 8.0))
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.custom_minimum_size = Vector2(440, 62)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	p.add_child(hb)

	_speech_portrait = TextureRect.new()
	_speech_portrait.custom_minimum_size = Vector2(40, 48)
	_speech_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_speech_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_speech_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(_speech_portrait)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)

	_speech_name = _make_label("", 12, PortUITheme.COL_CRIMSON)
	vb.add_child(_speech_name)
	_speech_text = _make_label("", 12, PortUITheme.COL_INK)
	_speech_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_speech_text)

	var cls := Button.new()
	cls.text = "✕"
	cls.custom_minimum_size = Vector2(26, 26)
	cls.pressed.connect(_close_speech)
	hb.add_child(cls)

	return p


func _build_facility_drawer() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_ornate", 18.0, 14.0, 12.0))
	if _paper_mat:
		panel.material = _paper_mat

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	panel.add_child(root_vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root_vb.add_child(hdr)

	_drawer_icon = _make_icon("icon_market", 18)
	hdr.add_child(_drawer_icon)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title_box)

	_drawer_title = _make_label("", 15, PortUITheme.COL_INK)
	title_box.add_child(_drawer_title)
	_drawer_subtitle = _make_label("", 11, PortUITheme.COL_SEPIA)
	title_box.add_child(_drawer_subtitle)

	var seal := TextureRect.new()
	seal.texture = PortUITheme.get_tex("wax_seal_crimson")
	seal.custom_minimum_size = Vector2(22, 22)
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hdr.add_child(seal)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(30, 28)
	close_btn.pressed.connect(close_drawer)
	hdr.add_child(close_btn)

	var npc_well := PanelContainer.new()
	npc_well.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_inset", 8.0, 8.0, 6.0))
	root_vb.add_child(npc_well)

	var npc_hb := HBoxContainer.new()
	npc_hb.add_theme_constant_override("separation", 10)
	npc_well.add_child(npc_hb)

	_drawer_npc_portrait = TextureRect.new()
	_drawer_npc_portrait.custom_minimum_size = Vector2(36, 36)
	_drawer_npc_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	npc_hb.add_child(_drawer_npc_portrait)

	_drawer_npc_quote = _make_label("", 12, PortUITheme.COL_INK)
	_drawer_npc_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_drawer_npc_quote.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_npc_quote.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	npc_hb.add_child(_drawer_npc_quote)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	_drawer_body = VBoxContainer.new()
	_drawer_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_body.add_theme_constant_override("separation", 4)
	scroll.add_child(_drawer_body)

	_drawer_footer = HBoxContainer.new()
	_drawer_footer.alignment = BoxContainer.ALIGNMENT_END
	_drawer_footer.add_theme_constant_override("separation", 6)
	root_vb.add_child(_drawer_footer)

	return panel


# ---------------------------------------------------------------------------
# World Movement, Tap-to-Walk, Camera Follow & Proximity Detection
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if _world_clip == null or not is_visible_in_tree():
		return
	if is_cutscene_active() or not _cutscene_captured_presses.is_empty() or _cutscene_touch_emulation:
		if _consume_cutscene_input(event) or is_cutscene_active():
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if not active_modal.is_empty():
			close_drawer()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if active_modal.is_empty() and event.keycode in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
			if not event.pressed:
				if not _door_input_held():
					_door_press_latched = false
			elif not event.echo:
				var south:bool=event.keycode in [KEY_DOWN,KEY_S]
				if try_enter_ahead(Vector2.DOWN if south else Vector2.UP):
					get_viewport().set_input_as_handled()
					return
				if south:return
				var action_id := _nearby_street_action()
				if action_id.is_empty():
					return
				# A conversation can share a threshold (e.g. the London permit
				# tip). Keep moving toward the door. Confirm or tap still talks.
				var approach := player_cell() + Vector2i.UP
				var ahead := _building_at_door(approach + Vector2i.UP)
				if not ahead.is_empty() and _approach_cell(ahead) == approach:
					return
				get_viewport().set_input_as_handled()
				street_action_requested.emit(action_id)
		return

	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_touch_input_seen = true
		_last_touch_ms = Time.get_ticks_msec()
		if _mouse_drag_active:
			_cancel_pointer()
		if event is InputEventScreenDrag:
			if event.index == _drag_finger_id:
				get_viewport().set_input_as_handled()
				_move_pointer(event.position)
		elif event.pressed and not event.canceled:
			if _drag_finger_id == -1 and _start_pointer(event.position):
				_drag_finger_id = event.index
				get_viewport().set_input_as_handled()
		elif event.index == _drag_finger_id:
			get_viewport().set_input_as_handled()
			if event.canceled:
				_cancel_pointer()
			else:
				_finish_pointer(event.position)
		return

	if event is InputEventMouseButton or event is InputEventMouseMotion:
		# HUD buttons can still receive Godot's emulated clicks through GUI input.
		if event.device == InputEvent.DEVICE_ID_EMULATION or _recent_touch_input():
			return
		if event is InputEventMouseMotion:
			if _mouse_drag_active:
				get_viewport().set_input_as_handled()
				_move_pointer(event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and _drag_finger_id == -1 and not _mouse_drag_active:
				_mouse_drag_active = _start_pointer(event.position)
				if _mouse_drag_active:
					get_viewport().set_input_as_handled()
			elif not event.pressed and _mouse_drag_active:
				get_viewport().set_input_as_handled()
				_finish_pointer(event.position)


func _recent_touch_input() -> bool:
	return _touch_input_seen and Time.get_ticks_msec() - _last_touch_ms < TOUCH_MOUSE_GUARD_MS


func _consume_cutscene_input(event: InputEvent) -> bool:
	var moving := is_cutscene_motion_busy()
	var binding := ""
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			if moving or _cutscene_captured_presses.has("mouse"):
				get_viewport().set_input_as_handled()
				return true
			return false
		_touch_input_seen = true
		_last_touch_ms = Time.get_ticks_msec()
		binding = "touch:%d" % event.index
		if event is InputEventScreenDrag:
			var captured := moving or _cutscene_captured_presses.has(binding)
			if captured:
				get_viewport().set_input_as_handled()
			return captured
		if event.pressed and not event.canceled:
			_cutscene_touch_emulation = moving
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION or _recent_touch_input():
			if moving or _cutscene_touch_emulation:
				get_viewport().set_input_as_handled()
				return true
			return false
		binding = "mouse"
	elif event.is_action("ui_accept") or (event is InputEventKey and event.keycode == KEY_E):
		if event is InputEventKey:
			binding = "key:%d" % (event.keycode if event.keycode else event.physical_keycode)
		elif event is InputEventJoypadButton:
			binding = "pad:%d:%d" % [event.device, event.button_index]
	if binding.is_empty():
		return false
	var captured := _cutscene_captured_presses.has(binding)
	if not moving and not captured:
		return false
	# Capture the release and any key echo, even when the press has opened a dialogue.
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_canceled():
		_cutscene_captured_presses.erase(binding)
	elif moving and not captured and not event.is_echo():
		_cutscene_captured_presses[binding] = true
		skip_cutscene_motion()
	return true


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_cancel_pointer()
		_cutscene_captured_presses.clear()
		_cutscene_touch_emulation = false


## Keeps callers of the standalone preview's original input hook working.
func _on_world_tap(event: InputEvent) -> void:
	_input(event)


func _pointer_local(control: Control, point: Vector2) -> Vector2:
	return control.get_global_transform_with_canvas().affine_inverse() * point


func _contains_pointer(control: Control, point: Vector2) -> bool:
	return control.is_visible_in_tree() and Rect2(Vector2.ZERO, control.size).has_point(_pointer_local(control, point))


func _hits_hud(control: Control, point: Vector2) -> bool:
	if not control.visible:
		return false
	if control.mouse_filter != Control.MOUSE_FILTER_IGNORE and (control is BaseButton or control is ScrollContainer
			or control == _speech_panel or control == _drawer_panel) and _contains_pointer(control, point):
		return true
	for child in control.get_children():
		if child is Control and _hits_hud(child, point):
			return true
	return false


func _can_tap_world(point: Vector2) -> bool:
	return (active_modal.is_empty() and _contains_pointer(_world_frame, point)
		and not _contains_pointer(_dpad_widget, point) and not _hits_hud(_safe_root, point)
		and not _hits_hud(_world_root, point))


func _start_pointer(point: Vector2) -> bool:
	if active_modal.is_empty() and _contains_pointer(_dpad_widget, point):
		_pointer_on_dpad = true
		_move_pointer(point)
		return true
	if not _can_tap_world(point):
		return false
	_begin_drag(_pointer_local(_world_clip, point))
	# 记住按下时指向的人，松开时他可能已经走出半格。只认头像和上衣中部，
	# 透明边角仍可点选旁边的招牌。拖动则交回行走逻辑。
	_pressed_resident = null
	if _street_pedestrians_visible():
		var pos := _pointer_local(_world_root, point)
		var index := _pointed_resident(pos)
		if index >= 0:
			var person := _npc_nodes[index]
			var box := person.get_rect()
			var offset := (pos - box.get_center()).abs()
			if offset.x <= box.size.x * 0.23 and offset.y <= box.size.y * 0.29:
				_pressed_resident = person
	return true


func _move_pointer(point: Vector2) -> void:
	if _pointer_on_dpad:
		dpad_vec = _dpad_widget.direction_at(_pointer_local(_dpad_widget, point))
	else:
		_update_drag(_pointer_local(_world_clip, point))


func _begin_drag(at: Vector2) -> void:
	_drag_active = true
	_drag_moved = false
	_drag_origin = at
	_drag_current = at
	_close_speech()


func _update_drag(at: Vector2) -> void:
	if not _drag_active:
		return
	_drag_current = at
	var offset := _drag_current - _drag_origin
	var beyond_threshold := offset.length_squared() >= DRAG_THRESHOLD * DRAG_THRESHOLD
	if not _drag_moved and beyond_threshold:
		_drag_moved = true
		_cancel_walk_path()
		_drag_ring.show()
	if _drag_moved:
		dpad_vec = offset.normalized() if beyond_threshold else Vector2.ZERO
		_update_facing(dpad_vec)
		_drag_ring.queue_redraw()


func _finish_pointer(point: Vector2) -> void:
	var local := _pointer_local(_world_clip, point)
	if _drag_active and not _drag_moved:
		_update_drag(local)
	var is_tap := _drag_active and not _drag_moved and _can_tap_world(point)
	var person := _pressed_resident
	_cancel_pointer()
	if is_tap:
		if is_instance_valid(person) and person.visible and _street_pedestrians_visible():
			var index := _npc_nodes.find(person)
			if index >= 0:
				_walk_to_resident(index)
				return
		_tap_walk(point)


func _cancel_pointer() -> void:
	_pressed_resident = null
	_drag_finger_id = -1
	_mouse_drag_active = false
	_pointer_on_dpad = false
	_drag_active = false
	_drag_moved = false
	dpad_vec = Vector2.ZERO
	if not _door_input_held():
		_door_press_latched = false
	if _drag_ring != null:
		_drag_ring.hide()


## 点选按画面上的人形命中。MD 小人头部比其落脚格高半格。
func _pointed_resident(point: Vector2) -> int:
	var found := -1
	for i in _npc_nodes.size():
		var person := _npc_nodes[i]
		if not person.visible or not person.get_rect().has_point(point):
			continue
		if found < 0 or person.get_index() > _npc_nodes[found].get_index():
			found = i
	return found


## 喊住路人，等他迈完当前一步，走到最近的可达相邻格。
## 优先绕开其他人。狭路上可以等人让路，但不能穿过要交谈的对象。
func _walk_to_resident(index: int) -> void:
	_cancel_walk_path()
	var end := _npc_cells[index]
	var chosen: Array[Vector2] = []
	for avoid in [true, false]:
		for offset: Vector2i in STREET_STEPS:
			# 被喊住的行人会走完当前一步，桥头也可以选他正腾出的格子。
			# 真正移动时仍由 _follow_walk_path 等待落脚，两人不会穿过彼此。
			var candidate := _compute_bfs_path(end + offset, avoid, index)
			if candidate.is_empty() or _cell_center(end) in candidate:
				continue
			if chosen.is_empty() or candidate.size() < chosen.size():
				chosen = candidate
		if not chosen.is_empty():
			break
	if chosen.is_empty():
		return
	walk_path = chosen
	_greet_resident = index


func _finish_resident_walk() -> void:
	var index := _greet_resident
	if not _street_pedestrians_visible() or index >= _npc_nodes.size() or not _npc_nodes[index].visible:
		_cancel_walk_path()
		return
	if _npc_positions[index] != _cell_center(_npc_cells[index]):
		return
	_greet_resident = -1
	if player_cell().distance_squared_to(_npc_cells[index]) != 1:
		return
	_update_facing(_npc_positions[index] - player_pos)
	_update_player_sprite()
	_update_proximity()
	_speak_to_resident(index)


func _tap_walk(at: Vector2) -> void:
	var point := _pointer_local(_world_root, at)
	var cell := _cell_at(point)
	if _sign_cells.has(cell):
		var facility: String = _sign_cells[cell].id
		if _can_enter_facility(facility):
			_walk_to_building(facility)
			return
	if _street_pedestrians_visible():
		for action_id: String in street_conversations:
			if street_conversations[action_id]["position"] == cell:
				_walk_to_conversation(action_id)
				return
		var resident := _pointed_resident(point)
		if resident >= 0:
			_walk_to_resident(resident)
			return

	var door := _building_at_door(cell)
	if not door.is_empty():
		_walk_to_building(door["id"])
		return
	if _is_player_street_cell(cell):
		_set_walk_destination(cell)
		return
	for building: Dictionary in buildings:
		if _building_footprint(building).has_point(cell) and _can_enter_facility(building["id"]):
			_walk_to_building(building["id"])
			return


func _set_walk_destination(cell: Vector2i, facility_id := "", action_id := "") -> void:
	if is_cutscene_active():
		return
	var path := _compute_bfs_path(cell, true)
	if path.is_empty():
		path = _compute_bfs_path(cell)
	if not path.is_empty():
		_greet_resident = -1
		walk_path = path
		_walk_repath_delay = 0.0
		_yield_floor = Vector2.INF
		_forget_passing()
		auto_enter_target = facility_id
		_auto_talk_target = action_id


func _walk_to_conversation(action_id: String) -> void:
	var conversation: Dictionary = street_conversations[action_id]
	_set_walk_destination(conversation["stand"], "", action_id)


func _nearby_street_action() -> String:
	if not _street_pedestrians_visible():
		return ""
	var best_distance := float(tile_size) * 1.125
	var nearest := ""
	for action_id: String in street_conversations:
		var distance := player_pos.distance_to(_cell_center(street_conversations[action_id]["stand"]))
		if distance <= best_distance:
			best_distance = distance
			nearest = action_id
	return nearest


func _draw_street_conversations() -> void:
	var ink := Color("#261a12")
	var gold := Color("#ead29a")
	for conversation: Dictionary in street_conversations.values():
		var point := _cell_center(conversation["position"])
		_conversation_markers.draw_circle(point, 11.0, ink)
		_conversation_markers.draw_circle(point, 11.0, gold, false, 1.5)
		_conversation_markers.draw_line(point - Vector2(0, 5), point + Vector2(0, 1), gold, 2.0)
		_conversation_markers.draw_circle(point + Vector2(0, 5), 1.4, gold)


## 拖拽时的方向指示：黄铜圆环 + 指向线 + 箭头，和航海 UI 的罗盘导引同风格。
func _draw_drag_ring() -> void:
	if not _drag_moved:
		return
	var origin := _drag_origin
	var delta := (_drag_current - origin).limit_length(56.0)
	var tip_point := origin + delta
	var ink := Color("#261a12")
	var brass := Color("#d9b25f")
	var paper := Color("#f8f3e2")
	var radius := 30.0
	_drag_ring.draw_arc(origin, radius, 0.0, TAU, 32, ink, 4.0)
	_drag_ring.draw_arc(origin, radius, 0.0, TAU, 32, brass, 1.5)
	for i in 16:
		var angle := float(i) / 16.0 * TAU
		var point := origin + Vector2.from_angle(angle) * radius
		_drag_ring.draw_rect(Rect2(point - Vector2(2, 2), Vector2(4, 4)), ink)
		_drag_ring.draw_rect(Rect2(point - Vector2(1, 1), Vector2(2, 2)),
			Color("#a63228") if i == 12 else brass)
	if delta.length() > 1.0:
		_drag_ring.draw_line(origin, tip_point, ink, 3.0)
		_drag_ring.draw_line(origin, tip_point, brass, 1.0)
		_drag_ring.draw_rect(Rect2(tip_point - Vector2(4, 4), Vector2(8, 8)), ink)
		_drag_ring.draw_rect(Rect2(tip_point - Vector2(3, 3), Vector2(6, 6)), paper)
	if delta.length() > 2.0:
		var direction := delta.normalized()
		var tip := origin + direction * radius
		var side := direction.orthogonal() * 6.0
		var back := tip - direction * 11.0
		_drag_ring.draw_colored_polygon(PackedVector2Array([
			tip + direction * 2.0, back + side + direction * 2.0, back - side + direction * 2.0
		]), ink)
		_drag_ring.draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), brass)


func _walk_to_building(bid: String) -> void:
	if _host_bound:
		bid = PortUIBridge.facade_id(bid)
	if not _can_enter_facility(bid):
		return
	for b: Dictionary in buildings:
		if b["id"] == bid:
			_set_walk_destination(_approach_cell(b), bid)
			return


func _animated_pose(animation: Dictionary, direction: String, elapsed: float) -> Texture2D:
	var poses: Dictionary = animation.get("directions", {}).get(direction, {})
	if poses.is_empty():
		return null
	if elapsed == 0.0:
		return poses["idle"]
	var walk: Array = poses["walk"]
	return walk[floori(elapsed * float(animation["fps"])) % walk.size()]


func _update_player_sprite() -> void:
	var pose := _animated_pose(_walk_animation, player_dir, walk_anim_t)
	if pose == null:
		pose = walk_poses.get(player_dir)
	if pose == null and not _host_bound:
		var frame := floori(walk_anim_t * SpriteBank.get_fps("joao")) if walk_anim_t > 0.0 else -1
		pose = SpriteBank.get_frame("joao", player_dir, frame)
	if pose == null:
		var tex_name := "sprite_captain_" + player_dir
		if player_dir == "down" and int(walk_anim_t * 7.0) % 2 == 1:
			tex_name = "sprite_captain_step"
		pose = PortUITheme.get_tex(tex_name)
	_player_sprite.texture = pose
	_position_actor(_player_sprite, player_pos)


func _street_pedestrians_visible() -> bool:
	if not show_npcs or is_cutscene_active():
		return false
	if state.has("clock_tick"):
		return PortUIBridge.town_pedestrians_visible(int(state["clock_tick"]))
	var hour := str(state.get("hour_text", "14:00"))
	var tick := hour.get_slice(":", 0).to_int() * 2 + int(hour.get_slice(":", 1) == "30")
	return PortUIBridge.town_pedestrians_visible(tick)


func _refresh_street_pedestrians() -> void:
	var present := _street_pedestrians_visible()
	if present:
		var reserved := {}
		var player_feet := _actor_feet(player_pos)
		for corner: Vector2 in [player_feet.position, player_feet.end,
				Vector2(player_feet.end.x, player_feet.position.y),
				Vector2(player_feet.position.x, player_feet.end.y)]:
			reserved[_cell_at(corner)] = true
		for index in _npc_nodes.size():
			if reserved.has(_npc_cells[index]) or reserved.has(_npc_origin_cell(index)):
				var occupied := reserved.duplicate()
				for other in _npc_nodes.size():
					if other != index:
						occupied[_npc_cells[other]] = true
						occupied[_npc_origin_cell(other)] = true
				var cell := _nearest_npc_walkable(_npc_cells[index], occupied)
				_npc_cells[index] = cell
				_npc_positions[index] = _cell_center(cell)
				_npc_anim_times[index] = 0.0
				_place_npc(index)
	for index in _npc_nodes.size():
		_npc_nodes[index].visible = present and _is_npc_street_cell(_npc_cells[index])
	_conversation_markers.visible = present
	if not present:
		nearby_npc = {}
		if _closed_hint_timer == 0.0:
			_close_speech()
		if not _auto_talk_target.is_empty() or _greet_resident >= 0:
			_cancel_walk_path()


## 保留主角脚下、手柄目标、点选的下一步及其他行人尚未离开的格子。
func _resident_can_stand(index: int, cell: Vector2i) -> bool:
	if not _is_npc_street_cell(cell):
		return false
	if cell == _npc_cells[index]:
		return true
	if _pedestrian_occupies(cell):
		return false
	if _pad_goal.is_finite() and _cell_at(_pad_goal) == cell:
		return false
	if not walk_path.is_empty():
		if _cell_at(walk_path[0]) == cell or (_greet_resident >= 0 and _cell_at(walk_path.back()) == cell):
			return false
	var bounds := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
	return not bounds.intersects(_actor_feet(player_pos))


# A long single-file street (e.g. Naples) can keep the captain following
# one stationary pedestrian indefinitely. Only assist a point-and-walk
# that failed to detour for two seconds. Never steer a crowd, conversation,
# manual walk or a resident that cannot reach a free side street.
func _forget_passing() -> void:
	_blocked_seconds = 0.0
	_passing_index = -1
	_passing_steps.clear()


func _request_passing() -> void:
	_blocked_seconds = 0.0
	if not _host_bound or walk_path.is_empty() or _greet_resident >= 0 or _speaking_resident >= 0 or not _auto_talk_target.is_empty():
		return
	var goal := _cell_at(walk_path.back())
	if not _compute_bfs_path(goal, true).is_empty():
		return
	var lane := {}
	for point in _compute_bfs_path(goal):
		lane[_cell_at(point)] = true
	var who := -1
	for index in _npc_nodes.size():
		if not _npc_nodes[index].visible:
			continue
		var at := _npc_cells[index]
		if lane.has(at):
			if who >= 0 or player_cell().distance_squared_to(at) > 4:
				return
			who = index
		elif player_cell().distance_squared_to(at) <= 4:
			return
	if who < 0 or _npc_positions[who] != _cell_center(_npc_cells[who]):
		return
	# Use only legal resident cells. Find the first space off the narrow
	# stretch, leaving the exit and the player's route clear.
	var start := _npc_cells[who]
	var frontier: Array[Vector2i] = [start]
	var visited := {start: start}
	for _depth in 8:
		var more: Array[Vector2i] = []
		for cell in frontier:
			for step: Vector2i in STREET_STEPS:
				var side := cell + step
				if visited.has(side) or not _resident_can_stand(who, side):
					continue
				visited[side] = cell
				if not lane.has(side):
					_passing_index = who
					while side != start:
						_passing_steps.push_front(side)
						side = visited[side]
					return
				more.append(side)
		if more.is_empty():
			return
		frontier = more


func _plan_pedestrians() -> void:
	if _blocked_seconds >= 2.0:
		_request_passing()
	if _passing_index >= 0 and (walk_path.is_empty() or _passing_index >= _npc_nodes.size() or not _npc_nodes[_passing_index].visible or _greet_resident >= 0 or _speaking_resident >= 0):
		_forget_passing()
	for index in _npc_nodes.size():
		if index == _speaking_resident or index == _greet_resident or not _npc_nodes[index].visible:
			continue
		var origin := _npc_cells[index]
		if _npc_positions[index] != _cell_center(origin):
			continue # 对话结束时先迈完上次被打断的步子。
		var facing := TownWalk.HEADINGS.find(_npc_dirs[index])
		var turn := _pedestrian_rng.choose(index, origin, facing, _resident_can_stand)
		if index == _passing_index:
			# Keep the standard step duration and both ends of a step reserved.
			var next := _passing_steps[0]
			var dir := TownWalk.DELTAS.find(next - origin)
			if dir < 0 or not _resident_can_stand(index, next):
				_forget_passing()
			else:
				turn = Vector3i(next.x, next.y, dir)
				_passing_steps.pop_front()
				if _passing_steps.is_empty():
					_forget_passing()
		_npc_cells[index] = Vector2i(turn.x, turn.y)
		if turn.z != facing:
			_npc_dirs[index] = TownWalk.HEADINGS[turn.z]
			_place_npc(index)


## 一步与手柄等时。按逻辑步长切分 delta，30/60/120 Hz 都在落脚时让开原格。
func _update_npcs(delta: float) -> void:
	if not _street_pedestrians_visible() or _npc_nodes.is_empty():
		return
	while delta > 0.0000001:
		if _crowd_elapsed == 0.0:
			_plan_pedestrians()
		var elapsed := minf(delta, TownWalk.STEP_SECONDS - _crowd_elapsed)
		_crowd_elapsed += elapsed
		delta -= elapsed
		if _crowd_elapsed + 0.0000001 >= TownWalk.STEP_SECONDS:
			_crowd_elapsed = 0.0
		var distance := tile_size * elapsed / TownWalk.STEP_SECONDS
		for index in _npc_nodes.size():
			if index == _speaking_resident or not _npc_nodes[index].visible:
				continue
			var target := _cell_center(_npc_cells[index])
			var from := _npc_positions[index]
			if from == target:
				continue
			if from.distance_to(target) <= distance + 0.001:
				_npc_positions[index] = target
				_npc_anim_times[index] = 0.0
			else:
				_npc_positions[index] = from.move_toward(target, distance)
				_npc_anim_times[index] += elapsed
			_place_npc(index)


func _dir_name(step: Vector2i) -> String:
	if step.y > 0:
		return "down"
	if step.y < 0:
		return "up"
	return "right" if step.x > 0 else "left"


func _place_npc(index: int) -> void:
	var node: TextureRect = _npc_nodes[index]
	var direction := _npc_dirs[index]
	var walker:=str(npcs[index].get("walker","townsfolk"))
	var pose := _animated_pose(SpriteBank.get_animation(walker), direction, _npc_anim_times[index])
	if pose == null:
		pose = _npc_poses[index].get(direction)
	if pose == null:
		var elapsed := _npc_anim_times[index]
		var frame := floori(elapsed * SpriteBank.get_fps("townsfolk")) if elapsed > 0.0 else -1
		pose = SpriteBank.get_frame("townsfolk", direction, frame)
	node.texture = pose if pose != null else PortUITheme.get_tex(npcs[index]["sprite"])
	_position_actor(node, _npc_positions[index])


func _position_actor(sprite: TextureRect, cell_center: Vector2) -> void:
	sprite.size = ACTOR_SIZE
	# On MD the SAT origin is half a tile above the actor's logical cell.
	var foot_y := cell_center.y if _md_mode else cell_center.y + tile_size * 0.5
	sprite.position = Vector2(cell_center.x - ACTOR_SIZE.x * 0.5, foot_y - ACTOR_SIZE.y)
	if _md_mode and MDGrid.enabled(self):
		sprite.position = (sprite.position * .5).round() * 2.0


func _sort_actors() -> void:
	var ordered := _actor_layer.get_children()
	ordered.sort_custom(func(a: TextureRect, b: TextureRect) -> bool:
		var a_foot := a.position.y + a.size.y
		var b_foot := b.position.y + b.size.y
		if a_foot == b_foot:
			return a.get_index() < b.get_index()
		return a_foot < b_foot
	)
	for index in ordered.size():
		if ordered[index].get_index() != index:
			_actor_layer.move_child(ordered[index], index)


func _rebuild_roof_tags() -> void:
	for tag: Button in _roof_tags.values():
		_building_overlay.remove_child(tag)
		tag.queue_free()
	_roof_tags.clear()
	if not show_building_signs:
		return
	for building: Dictionary in buildings:
		var bid: String = building["id"]
		var tag := Button.new()
		tag.text = building["label"]
		tag.custom_minimum_size = Vector2(54, 20)
		tag.size = tag.custom_minimum_size
		tag.add_theme_stylebox_override("normal", PortUITheme.make_9slice("btn_normal", 6.0, 4.0, 1.0))
		tag.add_theme_stylebox_override("hover", PortUITheme.make_9slice("btn_hover", 6.0, 4.0, 1.0))
		tag.add_theme_font_size_override("font_size", 11)
		var roof := _building_footprint(building)
		tag.position = Vector2(roof.get_center().x * tile_size - 11.0, roof.position.y * tile_size + 2.0)
		tag.pressed.connect(_walk_to_building.bind(bid))
		_building_overlay.add_child(tag)
		_roof_tags[bid] = tag


var _pixel_camera := Vector2.INF

func _pixel_profile_changed() -> void:
	if not is_instance_valid(_world_frame) or not is_node_ready(): return
	_update_world_camera(true)
	_update_player_sprite()
	for i in mini(_npc_positions.size(), _npc_nodes.size()):
		_position_actor(_npc_nodes[i], _npc_positions[i])

func _md_raster() -> Vector3:
	if not _md_mode or not is_instance_valid(_world_root) or not _world_root.is_visible_in_tree():
		return Vector3.ZERO
	# Follow the scale, never the camera easing or the actor's feet.
	return MDGrid.raster(_world_frame, 2.0 * _world_root.scale.y, Vector2.ZERO, 20.0)


func _update_world_camera(instant: bool, delta := 0.0) -> void:
	var vp := _world_frame.size
	if vp.y <= 0.0:
		return
	# The viewport height sets the MD tile scale. Wider screens show more columns.
	var zoom := vp.y / (MD_VIEW_TILES.y * tile_size) if _md_mode else 1.0
	var pixel_mode := _md_mode and MDGrid.enabled(self)
	if pixel_mode:
		var physical := MDGrid.target_scale(_world_frame)
		var step := MDGrid.street_step(vp.y * physical)
		var frame_width := vp.x * physical / MDGrid.equal_axes(_world_frame, 1.0).x
		step = maxf(step, ceilf(frame_width / (map_w * 16.0) - .0001))
		zoom = step / (physical * 2.0)
	_world_root.scale = MDGrid.equal_axes(_world_frame, zoom) if pixel_mode else Vector2.ONE * zoom
	var world_sz := _world_root.size * _world_root.scale
	var focus := player_pos
	# Optional framing for a preview instance. The movement, picking and
	# doorway tests always operate in unmodified street coordinates.
	if has_meta(&"opening_frame"):
		var framing: Vector4 = get_meta(&"opening_frame")
		var distance := player_pos.distance_to(Vector2(framing.x, framing.y))
		focus += Vector2(framing.z, framing.w) * (1.0 - smoothstep(64.0, 336.0, distance))
	if _md_mode:
		focus.y -= ACTOR_SIZE.y * 0.5
	if is_cutscene_active():
		if _cutscene_scroll.is_finite():
			var view_tiles := MD_VIEW_TILES if _md_mode else Vector2(20, 14)
			focus = _cutscene_scroll + view_tiles * tile_size * 0.5
		elif _cutscene_camera_target is Vector2i:
			focus = _cell_center(_cutscene_camera_target)
		else:
			focus = _cutscene_actor_position(_cutscene_camera_target)
	var target := vp * 0.5 - focus * _world_root.scale
	target.x = clampf(target.x, minf(0.0, vp.x - world_sz.x), 0.0)
	target.y = clampf(target.y, minf(0.0, vp.y - world_sz.y), 0.0)
	var rate := 1.0 - exp(-12.0 * delta)
	if pixel_mode:
		# Keep the easing accumulator separate so slow walks cannot stall at a rounding boundary.
		_pixel_camera = target if instant or not _pixel_camera.is_finite() else _pixel_camera.lerp(target, rate)
		_world_root.position = MDGrid.align(_pixel_camera, _world_frame)
	else:
		_pixel_camera = Vector2.INF
		_world_root.position = target if instant else _world_root.position.lerp(target, rate)


## 小地图上的设施点：按门的位置等比铺在 84×52 的框里。
const MINIMAP_DOT_COLOURS := {
	"market": Color("#d9b25f"), "tavern": Color("#a63228"), "inn": Color("#bf8154"), "yard": Color("#8a6a3a"),
	"pier": Color("#4f7fb5"), "palace": Color("#7a4fa6"), "guild": Color("#4f8f5a"),
	"bank": Color("#3f8f8f"), "shop": Color("#c07a3a"), "church": Color("#efe6d0"),
	"home": Color("#c8a06a"),
}


func _rebuild_minimap_dots() -> void:
	for dot in _minimap_facility_dots:
		if is_instance_valid(dot):
			dot.queue_free()
	_minimap_facility_dots.clear()
	if _minimap_frame == null:
		return
	var extent := _minimap_frame.size if _minimap_frame.size.x > 0.0 else Vector2(84, 52)
	for b in buildings:
		var door := Vector2(_door_cell(b)) + Vector2(0.5, 0.5)
		var dot := ColorRect.new()
		dot.size = Vector2(2, 2)
		dot.color = MINIMAP_DOT_COLOURS.get(str(b.get("id", "")), Color("#e8dcc0"))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.position = Vector2(
			roundf(door.x / float(maxi(map_w, 1)) * extent.x - 1.0),
			roundf(door.y / float(maxi(map_h, 1)) * extent.y - 1.0))
		_minimap_frame.add_child(dot)
		_minimap_facility_dots.append(dot)
	# 玩家点永远画在设施点之上
	if _minimap_player_dot != null:
		_minimap_frame.move_child(_minimap_player_dot, -1)


func _update_minimap_dot() -> void:
	if _minimap_player_dot == null or _minimap_frame == null:
		return
	var tx := player_pos.x / float(tile_size)
	var ty := player_pos.y / float(tile_size)
	# The frame is 84x52; spread the dot proportionally over whatever grid the
	# active map uses (MD 32x32 or the bundled 40x24).
	var extent := _minimap_frame.size if _minimap_frame.size.x > 0.0 else Vector2(84, 52)
	_minimap_player_dot.position = Vector2(
		roundf(tx / float(maxi(map_w, 1)) * extent.x - 2.0),
		roundf(ty / float(maxi(map_h, 1)) * extent.y - 2.0))


## A blocked door answers through the same HUD scroll as street dialogue.
func show_door_notice(message: String) -> void:
	if is_cutscene_active():
		return
	_speech_portrait.hide()
	_speech_name.text = "门前告示"
	_speech_text.text = message
	_speech_panel.show()
	_closed_hint_timer = 3.0


# A doorway and a pedestrian can both be in reach. Looking at a
# pedestrian should not send the captain back into the building behind him.
func _facing_pedestrian() -> int:
	if not _street_pedestrians_visible():
		return -1
	var ahead := player_cell()
	match player_dir:
		"left": ahead += Vector2i.LEFT
		"right": ahead += Vector2i.RIGHT
		"up": ahead += Vector2i.UP
		"down": ahead += Vector2i.DOWN
		_: return -1
	for i in _npc_nodes.size():
		if _npc_nodes[i].visible and (_npc_cells[i] == ahead or _npc_origin_cell(i) == ahead):
			if _npc_positions[i].distance_to(player_pos) <= tile_size * 1.55:
				return i
	return -1


func _update_proximity() -> void:
	if is_cutscene_active():
		return
	nearby_building = {}
	nearby_npc = {}
	var best_b_dist := 44.0
	for b: Dictionary in buildings:
		if not _can_enter_facility(b["id"]):
			continue
		var dist := player_pos.distance_to(_cell_center(_approach_cell(b)))
		if dist < best_b_dist:
			best_b_dist = dist
			nearby_building = b

	var best_n_dist := 44.0
	if _street_pedestrians_visible():
		for index in _npc_positions.size():
			if not _npc_nodes[index].visible:
				continue
			var dist := player_pos.distance_to(_npc_positions[index])
			if dist < best_n_dist:
				best_n_dist = dist
				nearby_npc = npcs[index]
		var facing := _facing_pedestrian()
		if facing >= 0:
			nearby_npc = npcs[facing]
			nearby_building = {}

	if _host_bound:
		return
	var action_id := _nearby_street_action()
	if not action_id.is_empty():
		_set_talk_context(str(street_conversations[action_id].get("name", "路人")))
	elif not nearby_building.is_empty():
		var lbl: String = nearby_building["label"]
		_lbl_context.text = "进" + lbl.substr(0, 2)
		_ic_context.texture = PortUITheme.get_tex("icon_enter")
		_highlight_context_button()
		var status := str(state.get("port", {}).get("status", ""))
		var relation := str(state.get("port", {}).get("relation", ""))
		# 「本国首都 · 本国」是重复信息，只在同盟/友好/中立/敌对时补一句。
		if relation.is_empty() or relation == "本国":
			relation = ""
		if not relation.is_empty():
			status = ("%s · %s" % [status, relation]) if not status.is_empty() else relation
		_lbl_port_zone.text = ("%s · 门前：%s" % [status, lbl]) if not status.is_empty() else ("门前：%s" % lbl)
	elif not nearby_npc.is_empty():
		_set_talk_context(nearby_npc["name"])
	else:
		_lbl_context.text = "探索"
		_ic_context.texture = PortUITheme.get_tex("icon_enter")
		if _btn_context.has_theme_stylebox_override("normal"):
			_btn_context.remove_theme_stylebox_override("normal")
		var zone := "港务码头" if player_pos.y > 18 * tile_size else ("王宫广场" if player_pos.y < 9 * tile_size else "中央喷泉广场")
		_lbl_port_zone.text = "葡萄牙首都 · %s" % zone


func _set_talk_context(npc_name: String) -> void:
	_lbl_context.text = "交谈"
	_ic_context.texture = PortUITheme.get_tex("icon_talk")
	_highlight_context_button()
	_lbl_port_zone.text = "遇见：%s" % npc_name


func _highlight_context_button() -> void:
	if not _btn_context.has_theme_stylebox_override("normal"):
		_btn_context.add_theme_stylebox_override("normal", _context_highlight)


func _trigger_context_action(allow_directory := true) -> void:
	var action_id := _nearby_street_action()
	if not action_id.is_empty():
		street_action_requested.emit(action_id)
	elif not nearby_building.is_empty():
		open_facility(nearby_building["id"])
	elif _street_pedestrians_visible() and not nearby_npc.is_empty():
		_speak_to_resident(npcs.find(nearby_npc))
	elif allow_directory:
		open_quick_directory()


func _speak_to_resident(index: int) -> void:
	if index < 0 or index >= _npc_nodes.size() or not _npc_nodes[index].visible:
		return
	_close_speech()
	_speaking_resident = index
	_npc_dirs[index] = _movement_facing(player_pos - _npc_positions[index])
	_npc_anim_times[index] = 0.0
	_place_npc(index)
	var resident: Dictionary = npcs[index]
	var portrait := str(resident.get("portrait", ""))
	# A street encounter and a counter in this port can reuse one MD portrait.
	# Give the compositor the encounter, without tagging the shared Texture2D.
	_speech_portrait.set_meta(&"hd_quayside", str(port_id))
	_speech_portrait.texture = SpriteBank.load_texture(portrait) if portrait.begins_with("res://art/portraits_npc/") else null
	_speech_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_speech_portrait.visible = _speech_portrait.texture != null
	_speech_name.text = resident["name"]
	_speech_text.text = resident["dialog"]
	var news: Array = state.get("company_news", [])
	if not news.is_empty():
		var key := str(port_id) + "/" + str(resident["name"])
		var count := int(_company_chat.get(key, 0))
		if count % 2 == 0:
			_speech_text.text = news[posmod(key.hash() + floori(count / 2.0), news.size())]
		_company_chat[key] = count + 1
	_speech_panel.visible = true


func _close_speech() -> void:
	if is_instance_valid(_speech_portrait) and _speech_portrait.has_meta(&"hd_quayside"):
		_speech_portrait.remove_meta(&"hd_quayside")
	# If hailed in the middle of a stride, resume facing the destination.
	if _speaking_resident >= 0 and _speaking_resident < _npc_cells.size():
		var left := _cell_center(_npc_cells[_speaking_resident]) - _npc_positions[_speaking_resident]
		if not left.is_zero_approx():
			_npc_dirs[_speaking_resident] = _movement_facing(left)
	_speaking_resident = -1
	_closed_hint_timer = 0.0
	_speech_panel.visible = false
	if _recheck_ground_after_speech:
		_recheck_ground_after_speech = false
		if street_ground == null and not is_cutscene_active() and not _ground_supports_feet():
			_reseat_on_pixel_ground()


# ---------------------------------------------------------------------------
# Responsive Layout Adaptation (PC 16:9 <-> Samsung Galaxy S23 Ultra 19.3:9)
# ---------------------------------------------------------------------------
func _apply_responsive_layout() -> void:
	var vp_size := get_viewport_rect().size
	current_metrics = PortResponsiveLayout.compute(vp_size, layout_profile)
	var m := current_metrics

	_safe_root.add_theme_constant_override("margin_left", int(m.safe_left))
	_safe_root.add_theme_constant_override("margin_top", int(m.safe_top))
	_safe_root.add_theme_constant_override("margin_right", int(m.safe_right))
	_safe_root.add_theme_constant_override("margin_bottom", int(m.safe_bottom))

	_update_dpad_visibility()
	_dpad_widget.custom_minimum_size = Vector2(m.dpad_size, m.dpad_size)
	# 键位提示只在独立预览里出现；接进游戏后不需要教玩家按什么键。
	_pc_walk_bar.visible = not m.show_dpad and not _host_bound
	_quick_directory_button.visible = _host_bound and m.is_touch_profile

	_cmd_box.add_theme_constant_override("separation", m.cmd_gap)
	for item in _cmd_buttons:
		item["btn"].custom_minimum_size = m.cmd_btn_size
		item["hk"].visible = m.show_hotkeys

	_btn_sail.custom_minimum_size = m.sail_btn_size
	_hk_sail.visible = m.show_hotkeys
	_fit_drawer()
	_lbl_profile_chip.text = "[%s]" % m.profile_tag

	if _overlay_guide is _SafeAreaGuideOverlay:
		_overlay_guide.metrics = m
		_overlay_guide.queue_redraw()

	_update_world_camera(true)


func _fit_drawer() -> void:
	if current_metrics == null:
		return
	var m := current_metrics
	var dock_height := _cmd_box.get_combined_minimum_size().y if _cmd_box.visible else 0.0
	if _quick_directory_button.visible:
		dock_height = _quick_directory_button.get_combined_minimum_size().y
	var dock_inset := m.safe_bottom + dock_height + 8.0
	_drawer_center.offset_left = m.safe_left
	_drawer_center.offset_top = m.safe_top
	_drawer_center.offset_right = -m.safe_right
	_drawer_center.offset_bottom = -dock_inset
	var available := size - Vector2(m.safe_left + m.safe_right, m.safe_top + dock_inset)
	_drawer_panel.custom_minimum_size = Vector2(m.drawer_width, m.drawer_height).min(available.max(Vector2.ZERO))


func _update_dpad_visibility() -> void:
	var shown := current_metrics.show_dpad and (show_dpad or not drag_steering)
	if not shown and _pointer_on_dpad:
		_cancel_pointer()
	_dpad_widget.visible = shown
	_dpad_toggle.visible = current_metrics.is_touch_profile and not _host_bound
	_dpad_toggle.text = "十字键 开" if shown else "十字键 关"


func _cycle_preview_profile() -> void:
	if layout_profile == PortResponsiveLayout.ProfileMode.AUTO or layout_profile == PortResponsiveLayout.ProfileMode.PC_16_9:
		layout_profile = PortResponsiveLayout.ProfileMode.S23U_TOUCH
		show_s23u_safe_overlay = true
	else:
		layout_profile = PortResponsiveLayout.ProfileMode.PC_16_9
		show_s23u_safe_overlay = false
	_overlay_guide.visible = show_s23u_safe_overlay
	_apply_responsive_layout()


# ---------------------------------------------------------------------------
# Refresh & Interactive Modals (10 Facilities + Fast-Travel + Sail Confirm)
# ---------------------------------------------------------------------------
func _refresh_all() -> void:
	var phase: int = state.get("time_phase", PortData.TimePhase.DAY)
	var pkey := PortData.phase_key(phase)

	# 港口牌纹章：按港口所属国更换，中立/无主港留空。
	if _plaque_crest != null:
		var crest_key := str(state.get("port", {}).get("crest", ""))
		_plaque_crest.visible = not crest_key.is_empty()
		if not crest_key.is_empty():
			_plaque_crest.texture = PortUITheme.get_tex(crest_key)
	_refresh_street_pedestrians()
	_rebuild_minimap_dots()

	if _md_mode:
		var period := str(state.get("lighting_period", pkey))
		var textures: Dictionary = _md_period_textures.get(period, _md_period_textures["day"])
		_md_town_tex = textures["map"]
		_md_foreground_tex = textures["foreground"]
		if _md_water_material != null:
			_md_water_material.set_shader_parameter("water_palette", textures["water"])
		_town_map_rect.texture = _md_town_tex
		_town_map_rect.material = _md_water_material
		_roof_overlay.texture = _md_foreground_tex
		_roof_overlay.material = _md_water_material
		if _minimap_tex_rect != null:
			_minimap_tex_rect.texture = _md_town_tex
			_minimap_tex_rect.material = _md_water_material
			_minimap_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_minimap_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	else:
		_town_map_rect.texture = PortUITheme.get_tex("town_lisbon_topdown_" + pkey)
		_roof_overlay.texture = null
		if _minimap_tex_rect != null:
			_minimap_tex_rect.texture = PortUITheme.get_tex("minimap_lisbon_topdown")
			_minimap_tex_rect.expand_mode = TextureRect.EXPAND_KEEP_SIZE
			_minimap_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sundial_tex.texture = PortUITheme.get_tex("sundial_" + pkey)

	_lbl_date.text = "%d月%d日" % [state.get("month", 5), state.get("day", 17)]
	_lbl_gold.text = "%sG" % _format_int(state.get("gold", 0))
	_lbl_food.text = str(state.get("food", 0))
	_lbl_water.text = str(state.get("water", 0))
	_lbl_crew.text = str(state.get("crew", 0))
	_lbl_hull.text = str(state.get("hull", 100))

	var port: Dictionary = state.get("port", {})
	_lbl_port_name.text = port.get("name", "里斯本")
	_lbl_port_stats.text = "商业%d · 工业%d · 物价%d%%" % [port.get("commerce", 840), port.get("industry", 720), port.get("market_index", 102)]

	var is_night := (phase == PortData.TimePhase.NIGHT)
	var hour := str(state.get("hour_text", "14:00"))
	if _host_bound and state.has("clock_tick"):
		var tick := posmod(int(state["clock_tick"]), 48)
		hour = "%02d:%02d" % [floori(tick / 2.0), (tick % 2) * 30]
	var treasure_hour: bool = state["clock_tick"] in [4, 5] if state.has("clock_tick") else hour in ["02:00", "02:30"]
	var treasure_night: bool = treasure_hour and buildings.any(func(building: Dictionary) -> bool:
		return building["id"] == "shop")
	_lbl_clock_time.text = hour if _host_bound else "%s %s" % [hour, PortData.phase_short(phase)]
	_lbl_clock_status.text = "白昼"
	if treasure_night:
		_lbl_clock_status.text = "秘宝夜"
	elif is_night:
		_lbl_clock_status.text = "夜间"
	elif phase == PortData.TimePhase.DUSK:
		_lbl_clock_status.text = "黄昏"
	_lbl_clock_status.add_theme_color_override("font_color", PortUITheme.COL_CRIMSON if treasure_night else PortUITheme.COL_INK)

	state_changed.emit(state)


func cycle_time_phase() -> void:
	if _host_bound:
		return
	var nxt := (int(state.get("time_phase", 0)) + 1) % 3
	state["time_phase"] = nxt
	match nxt:
		PortData.TimePhase.DAY:
			state["hour_text"] = "14:00"
		PortData.TimePhase.DUSK:
			state["hour_text"] = "18:30"
		PortData.TimePhase.NIGHT:
			state["hour_text"] = "02:00"
	_refresh_all()


func set_md_interface(active: bool) -> void:
	_md_top.visible = not active
	_md_bottom.visible = not active


func open_quick_directory() -> void:
	if is_cutscene_active():
		return
	_cancel_pointer()
	active_modal = "_quicknav"
	_close_speech()
	_drawer_dimmer.visible = true
	_drawer_panel.visible = true
	_drawer_icon.texture = PortUITheme.get_tex("icon_quicknav")
	_drawer_title.text = "%s · 设施导览" % state.get("port", {}).get("name", "")
	_drawer_subtitle.text = "选择设施自动沿街步行前往，或直接入内办理"
	_drawer_npc_portrait.texture = PortUITheme.get_tex("portrait_captain")
	_drawer_npc_quote.text = ""

	_clear_drawer()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	_drawer_body.add_child(grid)

	var rh: int = current_metrics.row_height if current_metrics else 28
	for b in buildings:
		var bid: String = b["id"]
		if not _can_enter_facility(bid):
			continue
		var closed := _is_facility_closed(b)
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		grid.add_child(row)

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, rh + 4)
		btn.text = b["label"]
		btn.disabled = closed
		btn.pressed.connect(func():
			close_drawer()
			_walk_to_building(bid)
		)
		row.add_child(btn)

		var fast := Button.new()
		fast.text = "直达"
		fast.custom_minimum_size = Vector2(46, rh + 4)
		fast.disabled = closed
		fast.pressed.connect(func():
			var approach := _approach_cell(b)
			if _compute_bfs_path(approach).is_empty():
				return
			close_drawer()
			player_pos = _cell_center(approach)
			_update_world_camera(true)
			_push_door_once()
		)
		row.add_child(fast)

	var cls := Button.new()
	cls.text = "返回街道"
	cls.custom_minimum_size = Vector2(90, rh)
	cls.pressed.connect(close_drawer)
	_drawer_footer.add_child(cls)


func _can_enter_facility(fid: String) -> bool:
	return state.get("location", "") != "street" or fid == "home"


func _tavern_id() -> String:
	return "tavern" if _host_bound and state.has("doors") else "inn"


func _is_facility_closed(building: Dictionary) -> bool:
	if _host_bound:
		var open_flag: Variant = state.get("facility_open", {}).get(building["id"])
		return open_flag is bool and not open_flag
	return int(state.get("time_phase", 0)) == PortData.TimePhase.NIGHT and not building["open_night"]


func open_facility(fid: String) -> void:
	if is_cutscene_active() or not _can_enter_facility(fid):
		return
	if _host_bound:
		if not active_modal.is_empty():
			close_drawer()
		_walk_to_building(fid)
		return
	for b in buildings:
		if b["id"] == fid:
			_enter_facility(b)
			return


func _enter_facility(bdef: Dictionary) -> void:
	var fid := str(bdef["id"])
	if _host_bound:
		var action_id := str(bdef.get("action_id", ""))
		if _is_facility_closed(bdef):
			show_door_notice("%s 现已打烊" % bdef.get("label", "这里"))
			if not action_id.is_empty():
				closed_door_requested.emit(action_id)
			return
		if action_id.is_empty():
			facility_opened.emit(fid)
		else:
			street_action_requested.emit(action_id)
		return

	_cancel_pointer()
	if _is_facility_closed(bdef):
		show_door_notice("“%s夜间已经打烊了，去旅馆睡到明早再来看看吧。”" % bdef["label"])
		return

	active_modal = fid
	_close_speech()
	_drawer_dimmer.visible = true
	_drawer_panel.visible = true
	_drawer_icon.texture = PortUITheme.get_tex(bdef["icon"])
	_drawer_title.text = bdef["title"]
	_drawer_npc_portrait.texture = PortUITheme.get_tex(bdef["npc"])
	_drawer_npc_quote.text = bdef["quote"]
	_populate_facility_body(fid)
	_refresh_all()
	facility_opened.emit(fid)


func close_drawer() -> void:
	active_modal = ""
	_drawer_dimmer.visible = false
	_drawer_panel.visible = false
	_refresh_all()


func _clear_drawer() -> void:
	for container: Container in [_drawer_body, _drawer_footer]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()


func _populate_facility_body(fid: String) -> void:
	_clear_drawer()
	# The MD door ids are the game's facility ids; the drawer copy still uses the
	# bundled names for the item shop and the shipyard.
	fid = {"shop": "itemshop", "yard": "shipyard"}.get(fid, fid)
	var rh: int = current_metrics.row_height if current_metrics else 28
	var is_night := int(state.get("time_phase", 0)) == PortData.TimePhase.NIGHT

	match fid:
		"market":
			_drawer_subtitle.text = "物价 %d%% · 货舱 %d/%d · 金币 %sG" % [state["port"]["market_index"], state["cargo_used"], state["cargo_max"], _format_int(state["gold"])]
			for g in state["goods"]:
				var row := HBoxContainer.new()
				row.custom_minimum_size = Vector2(0, rh)
				row.add_theme_constant_override("separation", 6)
				_drawer_body.add_child(row)
				row.add_child(_cell_label(g["name"], 70, PortUITheme.COL_INK))
				row.add_child(_cell_label(g["origin"], 76, PortUITheme.COL_SEPIA))
				row.add_child(_cell_label("买%dG" % g["buy"], 54, PortUITheme.COL_GREEN if g["trend"] == "down" else PortUITheme.COL_INK))
				row.add_child(_cell_label("卖%dG" % g["sell"], 54, PortUITheme.COL_SEPIA))
				row.add_child(_cell_label("%d箱" % g["owned"], 42, PortUITheme.COL_INK))
				var b1 := Button.new()
				b1.text = "买5"
				b1.custom_minimum_size = Vector2(46, rh - 2)
				b1.pressed.connect(func(): _trade_good(g, 5))
				row.add_child(b1)
				var b2 := Button.new()
				b2.text = "卖5"
				b2.custom_minimum_size = Vector2(46, rh - 2)
				b2.pressed.connect(func(): _trade_good(g, -5))
				row.add_child(b2)

		"itemshop":
			var has_secret := false
			for it in state.get("items", []):
				if it.get("secret", false):
					has_secret = true
					break
			if is_night and not has_secret:
				_drawer_subtitle.text = "凌晨 02:00 · 今夜这间店没有特别进货"
			elif is_night:
				_drawer_subtitle.text = "【凌晨 02:00 秘宝时刻】稀有装备现身！"
			else:
				_drawer_subtitle.text = "普通营业中（凌晨 02:00 或有隐藏进货）"
			for it in state["items"]:
				if it["secret"] and not is_night:
					continue
				var btxt := "已拥有" if it["owned"] else ("购入 %dG" % it["price"])
				_add_action_row(it["name"], it["desc"], btxt, func():
					if it["owned"]:
						return
					if purchase_handler.is_valid():
						purchase_handler.call(it)
						return
					if state["gold"] >= it["price"]:
						state["gold"] -= it["price"]
						it["owned"] = true
						open_facility("itemshop")
				)

		"church":
			_drawer_subtitle.text = "当前提督运气值：%d · 礼拜可保航程平安" % state["luck"]
			_add_action_row("虔诚礼拜", "免费祈福，降低出海遭遇暴风雨的几率", "祈祷", func():
				_drawer_npc_quote.text = "“神父为您诵念了航海平安祷文，愿海风顺遂。”"
			)
			_add_action_row("向教会捐献善款 (500G)", "提升主角隐藏运气值 (+5)", "捐献 500G", func():
				if state["gold"] >= 500:
					state["gold"] -= 500
					state["luck"] = mini(100, state["luck"] + 5)
					open_facility("church")
			)

		"pier":
			_drawer_subtitle.text = "旗舰：%s · 粮 %d/%d · 水 %d/%d" % [state["flagship_name"], state["food"], state["food_max"], state["water"], state["water_max"]]
			_add_action_row("补充干粮 (+20 桶)", "费用 100G · 当前 %d/%d" % [state["food"], state["food_max"]], "补粮", func():
				if state["gold"] >= 100 and state["food"] < state["food_max"]:
					state["gold"] -= 100
					state["food"] = mini(state["food_max"], state["food"] + 20)
					open_facility("pier")
			)
			_add_action_row("补充淡水 (+20 桶)", "费用 40G · 当前 %d/%d" % [state["water"], state["water_max"]], "补水", func():
				if state["gold"] >= 40 and state["water"] < state["water_max"]:
					state["gold"] -= 40
					state["water"] = mini(state["water_max"], state["water"] + 20)
					open_facility("pier")
			)
			_add_action_row("一键补满全舰队粮水", "快速备齐远洋给养", "一键补满", func():
				var cost: int = maxi(0, state["food_max"] - state["food"]) * 5 + maxi(0, state["water_max"] - state["water"]) * 2
				if cost > 0 and state["gold"] >= cost:
					state["gold"] -= cost
					state["food"] = state["food_max"]
					state["water"] = state["water_max"]
					open_facility("pier")
			)
			var go := Button.new()
			go.theme_type_variation = "CrimsonButton"
			go.text = "扬帆出航"
			go.custom_minimum_size = Vector2(96, rh + 2)
			go.pressed.connect(open_sail_confirm)
			_drawer_footer.add_child(go)

		"tavern":
			_drawer_subtitle.text = "水手 %d/%d · 士气高昂" % [state["crew"], state["crew_max"]]
			_add_action_row("招募水手 (+5 名)", "安家费 150G · 上限 %d" % state["crew_max"], "招募", func():
				if state["gold"] >= 150 and state["crew"] < state["crew_max"]:
					state["gold"] -= 150
					state["crew"] = mini(state["crew_max"], state["crew"] + 5)
					open_facility("tavern")
			)
			_add_action_row("请水手喝一杯 (80G)", "打听最新航路行情与城内秘密", "请客", func():
				if state["gold"] >= 80:
					state["gold"] -= 80
					var r: Array = state["rumors"]
					_drawer_npc_quote.text = "“%s”" % r[randi() % r.size()]
					_refresh_all()
			)

		"shipyard":
			_drawer_subtitle.text = "船体 %d/%d · 舰队 %d 艘" % [state["hull"], state["hull_max"], state["ships"]]
			_add_action_row("修缮橡木船体 (120G)", "恢复旗舰耐久至 100%", "修船", func():
				if state["gold"] >= 120:
					state["gold"] -= 120
					state["hull"] = state["hull_max"]
					open_facility("shipyard")
			)
			for sh in state["shipyard_catalogue"]:
				_add_action_row("%s (舱%d / 员%d)" % [sh["name"], sh["cargo"], sh["crew"]], "造价 %sG" % _format_int(sh["price"]), "订造", func():
					if state["gold"] >= sh["price"]:
						state["gold"] -= sh["price"]
						state["ships"] += 1
						state["cargo_max"] += sh["cargo"]
						state["crew_max"] += sh["crew"]
						open_facility("shipyard")
				)

		"inn":
			_drawer_subtitle.text = "今日 %s · 房费 20G / 晚" % PortData.format_date(state)
			_add_action_row("投宿至次日清晨 (20G)", "推进日期并重开白昼集市", "投宿", func():
				if state["gold"] >= 20:
					state["gold"] -= 20
					state["day"] += 1
					state["voyage_day"] += 1
					state["time_phase"] = PortData.TimePhase.DAY
					state["hour_text"] = "08:00"
					open_facility("inn")
			)
			_add_action_row("等至凌晨 02:00", "守候道具店秘宝营业时刻", "小憩至2时", func():
				state["time_phase"] = PortData.TimePhase.NIGHT
				state["hour_text"] = "02:00"
				close_drawer()
			)

		"guild":
			_drawer_subtitle.text = "商业公会委托栏"
			for c in state["contracts"]:
				_add_action_row(c["title"], "报酬 %sG · %d日" % [_format_int(c["reward"]), c["days"]], "已接" if c["accepted"] else "承接", func():
					c["accepted"] = true
					open_facility("guild")
				)

		"bank":
			_drawer_subtitle.text = "随身 %sG · 存款 %sG" % [_format_int(state["gold"]), _format_int(state["bank_deposit"])]
			_add_action_row("存入 1,000G", "安全存放于圣若热银行", "存入", func():
				if state["gold"] >= 1000:
					state["gold"] -= 1000
					state["bank_deposit"] += 1000
					open_facility("bank")
			)
			_add_action_row("取出 1,000G", "提取杜卡特金币随身携带", "取出", func():
				if state["bank_deposit"] >= 1000:
					state["bank_deposit"] -= 1000
					state["gold"] += 1000
					open_facility("bank")
			)

		"home":
			_drawer_subtitle.text = "法雷尔宅邸 · 管家马尔科在门口迎候"
			_add_action_row("在宅邸休息", "歇到次日清晨，全队恢复精神", "休息到明早", func():
				state["hour_text"] = "08:00"
				state["time_phase"] = PortData.TimePhase.DAY
				open_facility("home")
			)
			_add_action_row("问候公爵", "听父亲说说这一路的功过", "向父亲问安", func():
				_drawer_npc_quote.text = "「只要你还在海上，家里就一直是你的后盾。」"
			)
		"palace":
			_drawer_subtitle.text = "爵位：%s · 商%d / 工%d" % [state["title"], state["port"]["commerce"], state["port"]["industry"]]
			_add_action_row("投资商业 (+1,000G)", "提升里斯本商业度", "投资商业", func():
				if state["gold"] >= 1000:
					state["gold"] -= 1000
					state["port"]["commerce"] = mini(1000, state["port"]["commerce"] + 25)
					open_facility("palace")
			)
			_add_action_row("投资工业 (+1,000G)", "提升造船厂技术", "投资工业", func():
				if state["gold"] >= 1000:
					state["gold"] -= 1000
					state["port"]["industry"] = mini(1000, state["port"]["industry"] + 25)
					open_facility("palace")
			)

	var ret := Button.new()
	ret.text = "返回街道"
	ret.custom_minimum_size = Vector2(90, rh)
	ret.pressed.connect(close_drawer)
	_drawer_footer.add_child(ret)


func open_sail_confirm() -> void:
	if is_cutscene_active():
		return
	_cancel_pointer()
	active_modal = "_sail"
	_close_speech()
	_drawer_dimmer.visible = true
	_drawer_panel.visible = true
	_drawer_icon.texture = PortUITheme.get_tex("icon_sail")
	_drawer_title.text = "起锚出航确认"
	_drawer_subtitle.text = "离开 里斯本 驶入大西洋"
	_drawer_npc_portrait.texture = preload("res://art/portraits_npc/harbormaster.png")
	_drawer_npc_quote.text = "“风向正北，确认舰队粮水无误后，即可解缆起航！”"

	_clear_drawer()
	var rh: int = current_metrics.row_height if current_metrics else 28
	var warn: bool = int(state["food"]) < 30 or int(state["water"]) < 30
	_add_action_row(
		"舰队：%d艘 · 水手 %d/%d · 货舱 %d/%d" % [state["ships"], state["crew"], state["crew_max"], state["cargo_used"], state["cargo_max"]],
		"粮食 %d / 淡水 %d %s" % [state["food"], state["water"], "（⚠ 给养不足 30 桶，建议先补给）" if warn else "（给养充足）"],
		"前往补给",
		func(): open_facility("pier")
	)

	var cancel := Button.new()
	cancel.text = "继续逛城"
	cancel.custom_minimum_size = Vector2(90, rh)
	cancel.pressed.connect(close_drawer)
	_drawer_footer.add_child(cancel)

	var go := Button.new()
	go.theme_type_variation = "CrimsonButton"
	go.text = "扬帆出航"
	go.custom_minimum_size = Vector2(102, rh)
	go.pressed.connect(func():
		if _host_bound:
			open_facility("pier")
		else:
			depart_requested.emit(state)
			close_drawer()
	)
	_drawer_footer.add_child(go)


func _trade_good(good: Dictionary, delta: int) -> void:
	if delta > 0:
		var qty: int = mini(delta, state["cargo_max"] - state["cargo_used"])
		var cost: int = qty * int(good["buy"])
		if qty > 0 and state["gold"] >= cost:
			state["gold"] -= cost
			good["owned"] += qty
			state["cargo_used"] += qty
	else:
		var qty: int = mini(-delta, int(good["owned"]))
		if qty > 0:
			state["gold"] += qty * int(good["sell"])
			good["owned"] -= qty
			state["cargo_used"] -= qty
	open_facility("market")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _make_label(txt: String, font_sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	return l


func _make_icon(icon_name: String, sz: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = PortUITheme.get_tex(icon_name)
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return tr


func _cell_label(txt: String, min_w: int, col: Color) -> Label:
	var l := _make_label(txt, 12, col)
	l.custom_minimum_size = Vector2(min_w, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _add_action_row(title: String, desc: String, btn_txt: String, cb: Callable) -> void:
	var rh: int = current_metrics.row_height if current_metrics else 28
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_inset", 8.0, 8.0, 4.0))
	_drawer_body.add_child(well)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	well.add_child(hb)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1)
	hb.add_child(vb)

	vb.add_child(_make_label(title, 12, PortUITheme.COL_INK))
	vb.add_child(_make_label(desc, 11, PortUITheme.COL_SEPIA))

	var btn := Button.new()
	btn.text = btn_txt
	btn.custom_minimum_size = Vector2(88, rh)
	btn.pressed.connect(cb)
	hb.add_child(btn)


static func _format_int(n: int) -> String:
	var s := str(n)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return out


# ---------------------------------------------------------------------------
# Antique Brass Virtual D-Pad Widget for Samsung Galaxy S23 Ultra Touch
# ---------------------------------------------------------------------------
class _BrassDPadControl extends Control:
	var _tex: Texture2D

	func _ready() -> void:
		_tex = PortUITheme.get_tex("dpad_parchment")
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if _tex:
			draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)

	func direction_at(local_pos: Vector2) -> Vector2:
		var delta := local_pos - size * 0.5
		if delta.length() < 12.0:
			return Vector2.ZERO
		if absf(delta.x) > absf(delta.y):
			return Vector2(signf(delta.x), 0.0)
		return Vector2(0.0, signf(delta.y))


class _SafeAreaGuideOverlay extends Control:
	var metrics: PortResponsiveLayout.LayoutMetrics = null

	func _draw() -> void:
		if metrics == null:
			return
		var s := size
		var r := Rect2(
			Vector2(metrics.safe_left, metrics.safe_top),
			Vector2(s.x - metrics.safe_left - metrics.safe_right, s.y - metrics.safe_top - metrics.safe_bottom)
		)
		draw_rect(r, Color(0.95, 0.78, 0.28, 0.85), false, 1.5)
		if metrics.is_touch_profile:
			var cam_pos := Vector2(15.0, s.y * 0.5)
			draw_circle(cam_pos, 9.0, Color(0.05, 0.05, 0.06, 0.95))
			draw_arc(cam_pos, 9.5, 0.0, TAU, 24, Color(0.95, 0.35, 0.30, 0.9), 1.5)
			draw_rect(Rect2(Vector2(s.x * 0.5 - 70.0, s.y - 6.0), Vector2(140.0, 3.0)), Color(1.0, 1.0, 1.0, 0.55), true)
