extends Control
class_name PortUI

## Uncharted Waters 2 (MD Remake) - Walkable Top-Down Port UI
## Authentic 16-bit Mega Drive top-down walkable Lisbon map + Old-Paper HUD
## Dual-adapted for:
##   - PC Desktop (16:9, WASD / Arrow Keys / Click-to-Walk + Hotkeys E/M/F/L/S/T/ESC)
##   - Samsung Galaxy S23 Ultra (19.3:9 landscape, Left Antique Brass D-Pad + Tap-to-Walk
##     + Enlarged Right-Thumb 5-Button Dock + Punch-hole/Curved-edge Safe Areas)

signal depart_requested(live_state: Dictionary)
signal facility_opened(facility_id: String)
signal state_changed(live_state: Dictionary)

## The ten in-town door cells are the MD original's, shared with the side-view
## street walker so both views agree on where a door is.
const Street := preload("res://lisbon_street.gd")
const MD_FACILITIES := ["palace", "home", "yard", "church", "pier", "inn", "shop",
	"market", "guild", "bank"]
const MD_UI_SOURCE := {"shop": "itemshop", "yard": "shipyard", "home": "tavern"}

@export var layout_profile: PortResponsiveLayout.ProfileMode = PortResponsiveLayout.ProfileMode.AUTO
@export var show_s23u_safe_overlay: bool = false
@export var enable_paper_shader: bool = true
## Roof signboards naming every building. Off by default: the original town's
## buildings read on their own, and the plates cover the art.
@export var show_building_signs: bool = false

const WALK_SPEED := 124.0  # Logical px/sec along cobblestone streets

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
var auto_enter_target: String = ""
var nearby_building: Dictionary = {}
var nearby_npc: Dictionary = {}
var dpad_vec: Vector2 = Vector2.ZERO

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
var _world_root: Control
var _town_map_rect: TextureRect
var _minimap_tex_rect: TextureRect
## MD original town data (art/towns/<port>.png + data/<port>_tiles.json) drives
## the map when it exists; the bundled redrawn town is only a fallback.
var port_id := "lisbon"
var _md_town_tex: ImageTexture
var _md_mode := false
var _roof_tags: Dictionary = {} # id -> Button
var _npc_nodes: Array[TextureRect] = []
var _player_sprite: TextureRect
var _door_prompt_pill: PanelContainer
var _door_prompt_lbl: Label

# HUD Safe Layer
var _safe_root: MarginContainer
var _overlay_guide: Control
var _drawer_dimmer: ColorRect

# Top HUD
var _lbl_date: Label
var _lbl_gold: Label
## 左上角小头像：接进游戏后换成当前主角的立绘（原版队友/主角头像）。
var _captain_portrait: TextureRect
## 港口牌上的国别纹章：按港口所属国更换，中立港不显示。
var _plaque_crest: TextureRect
## 状态栏里的一行"当前在忙什么"；没有内容时隐藏。
var _lbl_focus: Label
## 打烊/未开放的设施在门口挂的小字（不是建筑名牌）。
var _closed_marks: Array[Label] = []
## 「已经打烊」提示的剩余显示时间，期间不让 proximity 把浮动条改回「进入」。
var _closed_hint_timer := 0.0
var _lbl_food: Label
var _lbl_water: Label
var _lbl_crew: Label
var _lbl_hull: Label

var _lbl_port_name: Label
var _lbl_port_zone: Label
var _lbl_port_stats: Label

var _sundial_tex: TextureRect
var _lbl_clock_time: Label
var _lbl_clock_status: Label
## 城内小地图默认关闭（`show_minimap=false`）；速行导览不受影响。
@export var show_minimap: bool = false
var _minimap_frame: Control
var _minimap_player_dot: ColorRect
## 小地图上的设施点：每种设施一个颜色，找交易所/旅馆不用再满城跑。
var _minimap_facility_dots: Array[ColorRect] = []
var _minimap_blink_t: float = 0.0

# Bottom HUD (S23U D-Pad / PC Walk Bar + 5-Button Command Dock mirroring Sailing HUD!)
var _dpad_widget: Control
var _pc_walk_bar: PanelContainer
var _lbl_pc_zone_hint: Label
var _lbl_profile_chip: Label

var _cmd_box: HBoxContainer
var _btn_context: Button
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

# Center Antique Ledger Drawer (10 Facilities + Fast-Travel Directory + Sail Confirm)
var _drawer_panel: PanelContainer
var _drawer_icon: TextureRect
var _drawer_title: Label
var _drawer_subtitle: Label
var _drawer_npc_portrait: TextureRect
var _drawer_npc_quote: Label
var _drawer_body: VBoxContainer
var _drawer_footer: HBoxContainer


## Builds the MD original town image (32x32 tiles of 16 px, doubled to 32 px per
## tile so the UI keeps its 32 px grid) plus the walkable rows from the ROM-derived
## street grid. Returns false when this port has no MD town data.
func _load_md_town(id: String) -> bool:
	var atlas_path := "res://art/towns/%s.png" % id
	var tiles_path := "res://data/%s_tiles.json" % id
	var streets_path := "res://data/%s_streets.json" % id
	if not (ResourceLoader.exists(atlas_path) and FileAccess.file_exists(tiles_path)
			and FileAccess.file_exists(streets_path)):
		return false
	var atlas := load(atlas_path) as Texture2D
	if atlas == null:
		return false
	var atlas_image := atlas.get_image()
	if atlas_image == null or atlas_image.get_size() != Vector2i(256, 256):
		return false
	var rows: Variant = JSON.parse_string(FileAccess.get_file_as_string(tiles_path))
	if not rows is Array or rows.size() != 32:
		return false
	var image := Image.create_empty(512, 512, false, Image.FORMAT_RGB8)
	for y in 32:
		var line: String = str(rows[y])
		if line.length() != 64 or not line.is_valid_hex_number(false):
			return false
		var bytes := line.hex_decode()
		for x in 32:
			var tile := int(bytes[x])
			@warning_ignore("integer_division")
			var source := Rect2i((tile % 16) * 16, (tile / 16) * 16, 16, 16)
			image.blit_rect(atlas_image, source, Vector2i(x * 16, y * 16))
	image.resize(1024, 1024, Image.INTERPOLATE_NEAREST)
	_md_town_tex = ImageTexture.create_from_image(image)
	_md_mode = true
	return true


## lisbon_streets.json uses '#' for blocked and '.' for walkable.
func _md_walkable() -> Array[String]:
	var rows: Variant = JSON.parse_string(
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


## Rebuilds the facility list on the MD door cells from lisbon_street.ENTRANCES,
## reusing the bundled UI copy (label/title/icon/quote) but dropping the tavern,
## which the original town does not have as a separate door.
## Original facility copy as loaded from the bundled map data; realignment always
## rebuilds from this so re-binding never eats the renamed entries.
var _base_buildings: Array = []
var _base_npcs: Array = []
## 全域拖拽转向：按住任意位置拖动给方向，松手停；轻点仍点地寻路。
@export var drag_steering: bool = true
const DRAG_THRESHOLD := 12.0
var _drag_ring: Control
var _drag_active := false
var _drag_moved := false
var _drag_origin := Vector2.ZERO
var _drag_current := Vector2.ZERO
## MD 原版行走图（art/actors/<captain>_{up,down,left,right}.png），由宿主注入；
## 没注入时才退回自带的重绘小人。原版城内只有主角走动，NPC 默认不显示。
var walk_poses: Dictionary = {}
@export var show_npcs: bool = true
var _npc_poses: Array[Dictionary] = []
var _npc_cells: Array[Vector2i] = []
var _npc_dirs: Array[String] = []
var _npc_timers: Array[float] = []


func _realign_buildings_to_md() -> void:
	var source := {}
	for b in (_base_buildings if not _base_buildings.is_empty() else buildings):
		source[str(b.get("id", ""))] = b
	var doors: Dictionary = state.get("doors", Street.ENTRANCES)
	var rebuilt: Array = []
	for md_id in MD_FACILITIES:
		if not doors.has(md_id):
			continue
		var entry: Dictionary = source.get(MD_UI_SOURCE.get(md_id, md_id), {}).duplicate(true)
		if entry.is_empty():
			continue
		var cell: Vector2i = doors[md_id]
		entry["id"] = md_id
		entry["door_tx"] = cell.x
		entry["door_ty"] = cell.y
		@warning_ignore("integer_division")
		entry["tx"] = clampi(cell.x - 2, 0, 31)
		entry["ty"] = clampi(cell.y - 3, 0, 31)
		entry["tw"] = 5
		entry["th"] = 3
		if md_id == "home":
			entry["label"] = "宅邸"
			entry["title"] = "里斯本 · 法雷尔宅邸"
			entry["icon"] = "icon_palace"
			entry["npc"] = "portrait_captain"
			entry["quote"] = "「约翰少爷，欢迎回来。公爵大人正等着听您这一路的见闻。」"
			entry["open_night"] = true
		rebuilt.append(entry)
	if not rebuilt.is_empty():
		buildings = rebuilt


## Snaps each city NPC onto the nearest walkable MD street cell near the landmark
## it belongs to (harbour, market square, palace), instead of the bundled 40x24
## coordinates which mean nothing on the original grid.
const NPC_ANCHORS := {
	"sailor1": Vector2i(19, 23),     # 码头栈桥前
	"merchant1": Vector2i(11, 21),   # 交易所前广场
	"guard1": Vector2i(16, 7),       # 王宫台阶下
}


func _realign_npcs_to_md() -> void:
	if npcs.is_empty():
		return
	var foreign_town := port_id != "lisbon"
	var rebuilt: Array = []
	for entry: Dictionary in (_base_npcs if not _base_npcs.is_empty() else npcs):
		var copy: Dictionary = entry.duplicate(true)
		var anchor: Vector2i = NPC_ANCHORS.get(str(copy.get("id", "")), Vector2i(-1, -1))
		if foreign_town or anchor.x < 0:
			# 外港没有这些地标：直接就近吸附到原坐标旁的街上。
			@warning_ignore("integer_division")
			anchor = Vector2i(int(copy.get("tx", 16)), int(copy.get("ty", 16)))
		var cell := _nearest_walkable(anchor)
		copy["tx"] = cell.x
		copy["ty"] = cell.y
		rebuilt.append(copy)
	npcs = rebuilt


func _nearest_walkable(cell: Vector2i) -> Vector2i:
	if _is_tile_walkable(cell.x, cell.y):
		return cell
	for radius in range(1, 13):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var probe := cell + Vector2i(dx, dy)
				if _is_tile_walkable(probe.x, probe.y):
					return probe
	return cell


func _ready() -> void:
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
	_base_npcs = npcs.duplicate(true)

	# MD original town wins over the bundled redrawn map whenever it exists.
	port_id = str(state.get("port", {}).get("id", "lisbon"))
	var md_loaded := _load_md_town(port_id)
	if md_loaded:
		map_w = 32
		map_h = 32
		tile_size = 32
		walkable_rows = _md_walkable()
		_realign_buildings_to_md()
		_realign_npcs_to_md()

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
	_refresh_all()
	_apply_responsive_layout()
	_update_world_camera(true)

	get_viewport().size_changed.connect(_apply_responsive_layout)


func bind_live_state(external_state: Dictionary) -> void:
	for k in external_state.keys():
		state[k] = external_state[k]
	_host_bound = true
	# 宿主会带来当前城镇的门表与出生点（里斯本与各外港都不一样）。
	if state.has("doors"):
		_realign_buildings_to_md()
		_realign_npcs_to_md()
		_sync_npc_nodes()
	if state.has("spawn_cell"):
		var cell: Vector2i = state["spawn_cell"]
		# 回到城内时想把船长放回刚才那扇门前；那一格若不可走就退回原出生点。
		if _is_tile_walkable(cell.x, cell.y):
			player_pos = Vector2((float(cell.x) + 0.5) * tile_size,
				(float(cell.y) + 0.5) * tile_size)
			walk_path.clear()
	if state.has("walk_poses"):
		walk_poses = state["walk_poses"]
		_update_player_sprite()
	if state.has("captain_portrait") and state["captain_portrait"] != null and _captain_portrait != null:		# 立绘是 64×80 的半身像，小方格里只取头肩部分，脸才看得清。
		var art: Texture2D = state["captain_portrait"]
		var crop := AtlasTexture.new()
		crop.atlas = art
		# 只取脸和头发那一块（原图 64×80，左下角那把刺剑的亮光不取）。
		crop.region = Rect2(10, 0, minf(44.0, art.get_width()), minf(44.0, art.get_height()))
		_captain_portrait.texture = crop
	if state.has("npc_poses"):
		var supplied: Dictionary = state["npc_poses"]
		for index in mini(npcs.size(), _npc_poses.size()):
			var key := str(npcs[index].get("sprite", ""))
			if supplied.has(key):
				_npc_poses[index] = supplied[key]
				_place_npc(index)
	_apply_responsive_layout()
	_refresh_all()


func _sync_npc_nodes() -> void:
	for index in mini(npcs.size(), _npc_nodes.size()):
		var npc: Dictionary = npcs[index]
		_npc_nodes[index].position = Vector2(
			(float(npc["tx"]) + 0.5) * tile_size - 16.0,
			(float(npc["ty"]) + 0.5) * tile_size - 22.0)


func _process(delta: float) -> void:
	# Blink player dot on Top-Right Live Town Minimap
	_minimap_blink_t += delta * 4.5
	if _minimap_player_dot:
		_minimap_player_dot.color = Color("#ff4638") if int(_minimap_blink_t) % 2 == 0 else Color("#f8f3e2")

	if active_modal != "":
		return

	var move_vec := _read_movement_input()
	# 原版操作：站在门前按上方向键直接进门，不需要额外的确认键。
	if try_enter_ahead(move_vec):
		return
	var moving := false

	if move_vec.length_squared() > 0.01:
		walk_path.clear()
		auto_enter_target = ""
		_close_speech()
		_move_player_by(move_vec.normalized() * WALK_SPEED * delta)
		moving = true
	elif walk_path.size() > 0:
		var target := walk_path[0]
		var diff := target - player_pos
		var step := WALK_SPEED * delta
		if diff.length() <= step:
			player_pos = target
			walk_path.remove_at(0)
			if walk_path.is_empty() and auto_enter_target != "":
				var tid := auto_enter_target
				auto_enter_target = ""
				open_facility(tid)
		else:
			_update_facing(diff)
			player_pos += diff.normalized() * step
		moving = true

	if moving:
		walk_anim_t += delta * 8.0
	else:
		walk_anim_t = 0.0

	_update_player_sprite()
	_update_npcs(delta)
	_update_proximity()
	_update_world_camera(false)
	_update_minimap_dot()


## The tile directly in front of the captain, in the pressed direction.
func _door_ahead(direction: Vector2) -> Dictionary:
	var tile := Vector2i(int(floor(player_pos.x / tile_size)), int(floor(player_pos.y / tile_size)))
	var ahead := tile
	if absf(direction.y) >= absf(direction.x):
		ahead.y += -1 if direction.y < 0.0 else 1
	else:
		ahead.x += 1 if direction.x > 0.0 else -1
	for b in buildings:
		if int(b["door_tx"]) == ahead.x and int(b["door_ty"]) == ahead.y:
			return b
	return {}


## Walking up into a door enters the building, like the Mega Drive original.
## Returns true when the press was consumed by a door.
func try_enter_ahead(direction: Vector2) -> bool:
	if direction.y > -0.1:
		return false
	var door := _door_ahead(direction)
	if door.is_empty():
		return false
	open_facility(str(door["id"]))
	return true


func _read_movement_input() -> Vector2:
	var v := dpad_vec
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	return v


func _move_player_by(delta_pos: Vector2) -> void:
	_update_facing(delta_pos)
	var next_x := Vector2(player_pos.x + delta_pos.x, player_pos.y)
	if _is_world_pos_walkable(next_x):
		player_pos.x = next_x.x
	var next_y := Vector2(player_pos.x, player_pos.y + delta_pos.y)
	if _is_world_pos_walkable(next_y):
		player_pos.y = next_y.y


func _update_facing(v: Vector2) -> void:
	if absf(v.x) > absf(v.y):
		player_dir = "right" if v.x > 0 else "left"
	elif absf(v.y) > 0.01:
		player_dir = "down" if v.y > 0 else "up"


func _is_tile_walkable(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return false
	if ty >= walkable_rows.size():
		return true
	var row: String = walkable_rows[ty]
	return tx < row.length() and row[tx] == "1"


func _is_world_pos_walkable(pos: Vector2) -> bool:
	# Small foot collision box around Captain's boots
	var r := 7.0
	for off in [Vector2(-r, -4), Vector2(r, -4), Vector2(-r, 8), Vector2(r, 8)]:
		var p: Vector2 = pos + off
		if not _is_tile_walkable(int(floor(p.x / tile_size)), int(floor(p.y / tile_size))):
			return false
	return true


func _compute_bfs_path(goal_tile: Vector2i) -> Array[Vector2]:
	var start := Vector2i(int(floor(player_pos.x / tile_size)), int(floor(player_pos.y / tile_size)))
	if not _is_tile_walkable(goal_tile.x, goal_tile.y):
		return []
	if start == goal_tile:
		return [Vector2((goal_tile.x + 0.5) * tile_size, (goal_tile.y + 0.5) * tile_size)]

	var queue: Array[Vector2i] = [start]
	var came_from: Dictionary = {start: start}
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var found := false

	while queue.size() > 0:
		var cur: Vector2i = queue.pop_front()
		if cur == goal_tile:
			found = true
			break
		for d in dirs:
			var nxt: Vector2i = cur + d
			if not came_from.has(nxt) and _is_tile_walkable(nxt.x, nxt.y):
				came_from[nxt] = cur
				queue.append(nxt)

	if not found:
		return []

	var rev: Array[Vector2] = []
	var c := goal_tile
	while c != start:
		rev.append(Vector2((c.x + 0.5) * tile_size, (c.y + 0.5) * tile_size))
		c = came_from[c]
	rev.reverse()
	return rev


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		match kev.keycode:
			KEY_ESCAPE:
				if active_modal != "":
					close_drawer()
				elif _speech_panel.visible:
					_close_speech()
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
				open_facility("inn")
				get_viewport().set_input_as_handled()
			KEY_Q:
				open_sail_confirm()
				get_viewport().set_input_as_handled()
			KEY_T:
				cycle_time_phase()
				get_viewport().set_input_as_handled()
			KEY_F9:
				_cycle_preview_profile()
				get_viewport().set_input_as_handled()
			KEY_F10:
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
	_world_clip.gui_input.connect(_on_world_tap)
	add_child(_world_clip)

	_world_root = Control.new()
	_world_root.size = Vector2(map_w * tile_size, map_h * tile_size)
	_world_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_clip.add_child(_world_root)

	# 全域拖拽转向的方向指示环（手指按住海面/街道即出现，松手消失）。
	_drag_ring = Control.new()
	_drag_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drag_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_ring.draw.connect(_draw_drag_ring)
	_world_clip.add_child(_drag_ring)

	_town_map_rect = TextureRect.new()
	_town_map_rect.position = Vector2.ZERO
	_town_map_rect.size = Vector2(map_w * tile_size, map_h * tile_size)
	_town_map_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_town_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_root.add_child(_town_map_rect)

	# World-space NPCs
	for n in npcs:
		var nr := TextureRect.new()
		nr.texture = PortUITheme.get_tex(n["sprite"])
		nr.size = Vector2(32, 32)
		nr.position = Vector2((float(n["tx"]) + 0.5) * tile_size - 16.0, (float(n["ty"]) + 0.5) * tile_size - 22.0)
		nr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nr.visible = show_npcs
		_world_root.add_child(nr)
		_npc_nodes.append(nr)
		_npc_poses.append({})
		_npc_cells.append(Vector2i(int(n["tx"]), int(n["ty"])))
		_npc_dirs.append("down")
		_npc_timers.append(randf_range(0.4, 2.2))

	# Walkable Pixel Captain Sprite
	_player_sprite = TextureRect.new()
	_player_sprite.texture = PortUITheme.get_tex("sprite_captain_down")
	_player_sprite.size = Vector2(32, 40)
	_player_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_root.add_child(_player_sprite)

	# 屋顶招牌默认不挂：原版建筑本身就能认出来，牌子反而挡画面。
	# 需要时把 SHOW_BUILDING_SIGNS 打开即可。
	if show_building_signs:
		for b in buildings:
			var bid: String = b["id"]
			var tag := Button.new()
			tag.custom_minimum_size = Vector2(54, 20)
			tag.size = Vector2(54, 20)
			tag.add_theme_stylebox_override("normal", PortUITheme.make_9slice("btn_normal", 6.0, 4.0, 1.0))
			tag.add_theme_stylebox_override("hover", PortUITheme.make_9slice("btn_hover", 6.0, 4.0, 1.0))
			tag.add_theme_font_size_override("font_size", 11)
			tag.text = b["label"]
			var cx := (float(b["tx"]) + float(b["tw"]) * 0.5) * tile_size
			var cy := float(b["ty"]) * tile_size + (12.0 if bid != "pier" else 34.0)
			tag.position = Vector2(cx - 27.0, cy - 10.0)
			tag.pressed.connect(func(): _walk_to_building(bid))
			_world_root.add_child(tag)
			_roof_tags[bid] = tag

	# Floating World-Space Door Prompt Pill above Captain when near a door/NPC
	_door_prompt_pill = PanelContainer.new()
	_door_prompt_pill.add_theme_stylebox_override("panel", PortUITheme.make_9slice("btn_active", 6.0, 6.0, 2.0))
	_door_prompt_pill.visible = false
	_door_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_door_prompt_lbl = _make_label("进入 交易所", 11, PortUITheme.COL_INK)
	_door_prompt_pill.add_child(_door_prompt_lbl)
	_world_root.add_child(_door_prompt_pill)

	# 2. Warm Sepia Dimmer (only covers world; HUD stays crisp & bright!)
	_drawer_dimmer = ColorRect.new()
	_drawer_dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drawer_dimmer.color = Color(0.11, 0.07, 0.04, 0.44)
	_drawer_dimmer.visible = false
	_drawer_dimmer.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			close_drawer()
	)
	add_child(_drawer_dimmer)

	# 3. Safe-Area HUD Container
	_safe_root = MarginContainer.new()
	_safe_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_root)

	var hud_vbox := VBoxContainer.new()
	hud_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_root.add_child(hud_vbox)

	# --- TOP ROW: Captain Status | Slim Port Plaque | Brass Clock + Live Town Minimap ---
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_vbox.add_child(top_row)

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

	# --- CENTER HOST (Drawer + NPC Speech Scroll) ---
	var center_host := CenterContainer.new()
	center_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_vbox.add_child(center_host)

	_drawer_panel = _build_facility_drawer()
	_drawer_panel.visible = false
	center_host.add_child(_drawer_panel)

	# NPC Dialogue Scroll (anchored cleanly above bottom edge)
	_speech_panel = _build_speech_scroll()
	_speech_panel.visible = false
	hud_vbox.add_child(_speech_panel)

	# --- BOTTOM ROW: Left D-Pad (S23U) or Walk Info (PC) | Right 5-Button Dock ---
	var bottom_row := HBoxContainer.new()
	bottom_row.alignment = BoxContainer.ALIGNMENT_END
	bottom_row.add_theme_constant_override("separation", 8)
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_vbox.add_child(bottom_row)

	var left_wrap := VBoxContainer.new()
	left_wrap.alignment = BoxContainer.ALIGNMENT_END
	left_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(left_wrap)

	_dpad_widget = _BrassDPadControl.new()
	_dpad_widget.custom_minimum_size = Vector2(118, 118)
	_dpad_widget.direction_changed.connect(func(v): dpad_vec = v)
	left_wrap.add_child(_dpad_widget)

	_pc_walk_bar = _build_pc_walk_bar()
	left_wrap.add_child(_pc_walk_bar)

	var sp_bot := Control.new()
	sp_bot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(sp_bot)

	bottom_row.add_child(_build_bottom_5_dock())

	# 4. S23 Ultra Safe-Area Debug Overlay (F10)
	_overlay_guide = _SafeAreaGuideOverlay.new()
	_overlay_guide.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_guide.visible = show_s23u_safe_overlay
	add_child(_overlay_guide)


func _build_captain_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(344, 56)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if _paper_mat:
		card.material = _paper_mat

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	card.add_child(hb)

	_captain_portrait = TextureRect.new()
	_captain_portrait.texture = PortUITheme.get_tex("portrait_captain")
	_captain_portrait.custom_minimum_size = Vector2(36, 36)
	_captain_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_captain_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_captain_portrait)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(info)

	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	info.add_child(r1)
	_lbl_date = _make_label("1522年5月17日 第7日", 12, PortUITheme.COL_CRIMSON)
	r1.add_child(_lbl_date)
	_lbl_focus = _make_label("", 12, PortUITheme.COL_SEPIA)
	_lbl_focus.clip_text = true
	_lbl_focus.custom_minimum_size.x = 82
	r1.add_child(_lbl_focus)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(sp)
	r1.add_child(_make_icon("icon_gold", 14))
	_lbl_gold = _make_label("12,480G", 12, PortUITheme.COL_SEPIA)
	r1.add_child(_lbl_gold)

	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 6)
	info.add_child(r2)
	r2.add_child(_make_icon("icon_food", 15))
	_lbl_food = _make_label("24", 12, PortUITheme.COL_INK)
	r2.add_child(_lbl_food)
	r2.add_child(_make_icon("icon_water", 15))
	_lbl_water = _make_label("18", 12, PortUITheme.COL_INK)
	r2.add_child(_lbl_water)
	r2.add_child(_make_icon("icon_crew", 15))
	_lbl_crew = _make_label("20", 12, PortUITheme.COL_INK)
	r2.add_child(_lbl_crew)
	r2.add_child(_make_icon("icon_ship", 15))
	_lbl_hull = _make_label("100", 12, PortUITheme.COL_INK)
	r2.add_child(_lbl_hull)

	return card


func _build_slim_port_plaque() -> PanelContainer:
	var plaque := PanelContainer.new()
	plaque.add_theme_stylebox_override("panel", PortUITheme.make_9slice("panel_parchment_ornate", 18.0, 12.0, 5.0))
	plaque.custom_minimum_size = Vector2(288, 52)
	plaque.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if _paper_mat:
		plaque.material = _paper_mat

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	plaque.add_child(hb)

	_plaque_crest = TextureRect.new()
	_plaque_crest.texture = PortUITheme.get_tex("crest_portugal")
	_plaque_crest.custom_minimum_size = Vector2(30, 36)
	_plaque_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_plaque_crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_plaque_crest)

	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 1)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(mid)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	mid.add_child(row1)
	_lbl_port_name = _make_label("里斯本", 15, PortUITheme.COL_INK)
	row1.add_child(_lbl_port_name)
	_lbl_port_zone = _make_label("葡萄牙首都 · 码头大道", 11, PortUITheme.COL_SEPIA)
	_lbl_port_zone.size_flags_vertical = Control.SIZE_SHRINK_END
	row1.add_child(_lbl_port_zone)

	_lbl_port_stats = _make_label("商业 840  ·  工业 720  ·  物价 102%", 11, PortUITheme.COL_BRONZE)
	mid.add_child(_lbl_port_stats)

	var seal := TextureRect.new()
	seal.texture = PortUITheme.get_tex("wax_seal_crimson")
	seal.custom_minimum_size = Vector2(22, 22)
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(seal)

	return plaque


func _build_top_right_radar() -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	# Left: Brass Sundial Clock (Click to advance Day -> Dusk -> 02:00 Secret Night!)
	var clock_btn := Button.new()
	clock_btn.custom_minimum_size = Vector2(76, 84)
	clock_btn.tooltip_text = "切换时辰 (白昼 / 黄昏 / 凌晨02:00) [T]"
	clock_btn.pressed.connect(cycle_time_phase)
	hb.add_child(clock_btn)

	var cv := VBoxContainer.new()
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 1)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_btn.add_child(cv)

	_sundial_tex = TextureRect.new()
	_sundial_tex.texture = PortUITheme.get_tex("sundial_day")
	_sundial_tex.custom_minimum_size = Vector2(44, 44)
	_sundial_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sundial_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_sundial_tex)

	_lbl_clock_time = _make_label("14:00 昼", 12, PortUITheme.COL_INK)
	_lbl_clock_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_lbl_clock_time)

	_lbl_clock_status = _make_label("开市中", 11, PortUITheme.COL_GREEN)
	_lbl_clock_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_lbl_clock_status)

	# Right: LIVE Top-Down Town Minimap with Real-Time Blinking Captain Marker!
	# 默认关掉：城内图信息量太低（32×32 的图缩到 84×52，色点分不清设施），
	# 想要时把 show_minimap 打开即可，速行导览（右下「速行」/ M 键）仍然在。
	if show_minimap:
		hb.add_child(_build_minimap_button())

	return hb


func _build_minimap_button() -> Button:
	var map_btn := Button.new()
	map_btn.custom_minimum_size = Vector2(108, 84)
	map_btn.tooltip_text = "点击打开全城速行导览 [M]"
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

	var map_lbl := _make_label("城内图 [M]", 11, PortUITheme.COL_SEPIA)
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
	# Exact 5-button visual twin of the user's Sailing HUD bottom-right bar!
	_cmd_box = HBoxContainer.new()
	_cmd_box.alignment = BoxContainer.ALIGNMENT_END
	_cmd_box.add_theme_constant_override("separation", 4)

	# 1. Contextual Enter/Talk Button
	var ctx := _make_dock_tile("进入", "icon_enter", "E", false)
	_btn_context = ctx["btn"]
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
	lg["btn"].pressed.connect(func(): open_facility("inn"))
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
	_speech_portrait.custom_minimum_size = Vector2(36, 36)
	_speech_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(_speech_portrait)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)

	_speech_name = _make_label("老水手佩德罗", 12, PortUITheme.COL_CRIMSON)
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
func _on_world_tap(ev: InputEvent) -> void:
	if active_modal != "":
		return
	# 全域触摸转向：按住拖动给方向，松手停；轻点仍是点地寻路。
	if ev is InputEventScreenDrag:
		_update_drag(ev.position)
		return
	if ev is InputEventMouseMotion:
		if _drag_active:
			_update_drag(ev.position)
		return
	var local := Vector2.ZERO
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		local = ev.position
	elif ev is InputEventScreenTouch:
		local = ev.position
	else:
		return
	if (ev as InputEvent).is_pressed():
		_begin_drag(local)
	else:
		_end_drag(local)


func _begin_drag(at: Vector2) -> void:
	_drag_active = true
	_drag_moved = false
	_drag_origin = at
	_drag_current = at
	_close_speech()
	if _drag_ring != null:
		_drag_ring.queue_redraw()


func _update_drag(at: Vector2) -> void:
	if not _drag_active:
		return
	_drag_current = at
	var delta := _drag_current - _drag_origin
	if delta.length() >= DRAG_THRESHOLD:
		_drag_moved = true
		walk_path.clear()
		auto_enter_target = ""
		dpad_vec = delta.normalized()
		_update_facing(delta)
	if _drag_ring != null:
		_drag_ring.queue_redraw()


func _end_drag(at: Vector2) -> void:
	if not _drag_active:
		return
	_drag_current = at
	dpad_vec = Vector2.ZERO
	var was_drag := _drag_moved
	_drag_active = false
	_drag_moved = false
	if _drag_ring != null:
		_drag_ring.queue_redraw()
	if was_drag:
		return
	# 没拖动就是一次轻点：沿用原来的点地/点建筑寻路。
	_tap_walk(at)


func _tap_walk(at: Vector2) -> void:
	var world_click: Vector2 = at - _world_root.position
	var tx := int(floor(world_click.x / tile_size))
	var ty := int(floor(world_click.y / tile_size))

	# Check if player tapped a building body -> walk directly to its doorway and enter!
	for b in buildings:
		if tx >= int(b["tx"]) and tx < int(b["tx"]) + int(b["tw"]) and ty >= int(b["ty"]) and ty < int(b["ty"]) + int(b["th"]):
			_walk_to_building(b["id"])
			return

	# Otherwise BFS walk to tapped cobblestone tile
	var path := _compute_bfs_path(Vector2i(tx, ty))
	if path.size() > 0:
		auto_enter_target = ""
		walk_path = path


## 拖拽时的方向指示：黄铜圆环 + 指向线 + 箭头，和航海 UI 的罗盘导引同风格。
func _draw_drag_ring() -> void:
	if not _drag_active:
		return
	var origin := _drag_origin
	var delta := _drag_current - _drag_origin
	var ink := Color("#261a12")
	var brass := Color("#d9b25f")
	var paper := Color("#f8f3e2")
	var radius := 30.0
	for i in 16:
		var angle := float(i) / 16.0 * TAU
		var point := origin + Vector2.from_angle(angle) * radius
		_drag_ring.draw_rect(Rect2(point - Vector2(2, 2), Vector2(4, 4)), ink)
		_drag_ring.draw_rect(Rect2(point - Vector2(1, 1), Vector2(2, 2)),
			Color("#a63228") if i == 12 else brass)
	if delta.length() > 1.0:
		_drag_ring.draw_line(origin, _drag_current, ink, 3.0)
		_drag_ring.draw_line(origin, _drag_current, brass, 1.0)
	_drag_ring.draw_rect(Rect2(_drag_current - Vector2(4, 4), Vector2(8, 8)), ink)
	_drag_ring.draw_rect(Rect2(_drag_current - Vector2(3, 3), Vector2(6, 6)), paper)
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
	for b in buildings:
		if b["id"] == bid:
			var d_tile := Vector2i(int(b["door_tx"]), int(b["door_ty"]))
			var path := _compute_bfs_path(d_tile)
			if path.size() > 0:
				walk_path = path
				auto_enter_target = bid
			else:
				open_facility(bid)
			return


func _update_player_sprite() -> void:
	var pose: Texture2D = walk_poses.get(player_dir, null)
	var md_art := pose != null
	if pose == null:
		var tex_name := "sprite_captain_" + player_dir
		if player_dir == "down" and int(walk_anim_t) % 2 == 1:
			tex_name = "sprite_captain_step"
		pose = PortUITheme.get_tex(tex_name)
	_player_sprite.texture = pose
	_player_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player_sprite.size = Vector2(32, 32 if md_art else 40)
	_player_sprite.position = Vector2(roundf(player_pos.x - 16.0),
		roundf(player_pos.y - (20.0 if md_art else 28.0)))


## 城内百姓在街上来回走：隔一两秒随机挑一个可走的相邻格挪过去，并转向。
func _update_npcs(delta: float) -> void:
	if not show_npcs:
		return
	for index in _npc_nodes.size():
		_npc_timers[index] -= delta
		if _npc_timers[index] > 0.0:
			continue
		_npc_timers[index] = randf_range(1.0, 2.8)
		var directions := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
		var step: Vector2i = directions[randi() % directions.size()]
		var next: Vector2i = _npc_cells[index] + step
		if not _is_tile_walkable(next.x, next.y):
			continue
		_npc_cells[index] = next
		_npc_dirs[index] = _dir_name(step)
		_place_npc(index)


func _dir_name(step: Vector2i) -> String:
	if step.y > 0:
		return "down"
	if step.y < 0:
		return "up"
	return "right" if step.x > 0 else "left"


func _place_npc(index: int) -> void:
	var node: TextureRect = _npc_nodes[index]
	var cell: Vector2i = _npc_cells[index]
	var poses: Dictionary = _npc_poses[index] if index < _npc_poses.size() else {}
	var pose: Texture2D = poses.get(_npc_dirs[index], null)
	var sprite_w := 32.0
	var sprite_h := 32.0
	if pose != null:
		node.texture = pose
		node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# 原版百姓是 24×32 的源图，按城图同样的 2 倍放大，脚底对齐格子下沿。
		sprite_w = pose.get_width() * 2.0
		sprite_h = pose.get_height() * 2.0
		node.size = Vector2(sprite_w, sprite_h)
	node.position = Vector2((float(cell.x) + 0.5) * tile_size - sprite_w * 0.5,
		(float(cell.y) + 1.0) * tile_size - sprite_h)


## 打烊/未开放的设施：门口挂一小条「闭市」（只是提示，不是建筑名牌）。
func _rebuild_closed_marks() -> void:
	for mark in _closed_marks:
		if is_instance_valid(mark):
			mark.queue_free()
	_closed_marks.clear()
	if _world_root == null:
		return
	var open_state: Dictionary = state.get("facility_open", {})
	for b in buildings:
		var bid := str(b.get("id", ""))
		if not open_state.has(bid) or bool(open_state[bid]):
			continue
		var mark := Label.new()
		mark.text = "闭市"
		mark.add_theme_font_size_override("font_size", 10)
		mark.add_theme_color_override("font_color", PortUITheme.COL_INK)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.position = Vector2((float(b["door_tx"]) + 0.5) * tile_size - 12.0,
			float(b["door_ty"]) * tile_size - 4.0)
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel",
			PortUITheme.make_9slice("btn_closed", 6.0, 4.0, 1.0))
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.position = mark.position
		plate.add_child(mark)
		mark.position = Vector2(4, 1)
		_world_root.add_child(plate)
		_closed_marks.append(mark)


func _update_world_camera(instant: bool) -> void:
	var vp := get_viewport_rect().size
	var world_sz := Vector2(map_w * tile_size, map_h * tile_size)
	var target := vp * 0.5 - player_pos
	target.x = clampf(target.x, minf(0.0, vp.x - world_sz.x), 0.0)
	target.y = clampf(target.y, minf(0.0, vp.y - world_sz.y), 0.0)
	if instant:
		_world_root.position = target.round()
	else:
		_world_root.position = _world_root.position.lerp(target, 0.14).round()


## 小地图上的设施点：按门的位置等比铺在 84×52 的框里。
const MINIMAP_DOT_COLOURS := {
	"market": Color("#d9b25f"), "inn": Color("#a63228"), "yard": Color("#8a6a3a"),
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
		var dot := ColorRect.new()
		dot.size = Vector2(2, 2)
		dot.color = MINIMAP_DOT_COLOURS.get(str(b.get("id", "")), Color("#e8dcc0"))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.position = Vector2(
			roundf((float(b["door_tx"]) + 0.5) / float(maxi(map_w, 1)) * extent.x - 1.0),
			roundf((float(b["door_ty"]) + 0.5) / float(maxi(map_h, 1)) * extent.y - 1.0))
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


## 闭市的提示：把门前的浮动小条改成「闭市」，两秒内不再被 proximity 刷新覆盖。
func _flash_closed_hint(bdef: Dictionary) -> void:
	var label := str(bdef.get("label", "这里"))
	_door_prompt_pill.visible = true
	_door_prompt_lbl.text = "%s 已经打烊" % label
	_door_prompt_pill.position = Vector2(roundf(player_pos.x - 46.0), roundf(player_pos.y - 54.0))
	_closed_hint_timer = 2.0


func _update_proximity() -> void:
	if _closed_hint_timer > 0.0:
		_closed_hint_timer = maxf(0.0, _closed_hint_timer - get_process_delta_time())
		return
	nearby_building = {}
	nearby_npc = {}
	var best_b_dist := 44.0
	for b in buildings:
		var dpos := Vector2((float(b["door_tx"]) + 0.5) * tile_size, (float(b["door_ty"]) + 0.5) * tile_size)
		var dist := player_pos.distance_to(dpos)
		if dist < best_b_dist:
			best_b_dist = dist
			nearby_building = b

	var best_n_dist := 44.0
	if show_npcs:
		for n in npcs:
			var npos := Vector2((float(n["tx"]) + 0.5) * tile_size, (float(n["ty"]) + 0.5) * tile_size)
			var dist := player_pos.distance_to(npos)
			if dist < best_n_dist:
				best_n_dist = dist
				nearby_npc = n

	if not nearby_building.is_empty():
		var lbl: String = nearby_building["label"]
		var open_state: Dictionary = state.get("facility_open", {})
		var closed := open_state.has(str(nearby_building["id"])) \
			and not bool(open_state[str(nearby_building["id"])])
		_door_prompt_pill.visible = true
		_door_prompt_lbl.text = ("%s · 闭市" % lbl) if closed else ("进入 %s" % lbl)
		_door_prompt_pill.position = Vector2(roundf(player_pos.x - 36.0), roundf(player_pos.y - 54.0))
		_lbl_context.text = "进" + lbl.substr(0, 2)
		_ic_context.texture = PortUITheme.get_tex("icon_enter")
		_btn_context.add_theme_stylebox_override("normal", PortUITheme.make_9slice("btn_active", 10.0, 6.0, 4.0))
		var status := str(state.get("port", {}).get("status", ""))
		var relation := str(state.get("port", {}).get("relation", ""))
		# 「本国首都 · 本国」是重复信息，只在同盟/友好/中立/敌对时补一句。
		if relation.is_empty() or relation == "本国":
			relation = ""
		if not relation.is_empty():
			status = ("%s · %s" % [status, relation]) if not status.is_empty() else relation
		_lbl_port_zone.text = ("%s · 门前：%s" % [status, lbl]) if not status.is_empty() else ("门前：%s" % lbl)
	elif not nearby_npc.is_empty():
		_door_prompt_pill.visible = true
		_door_prompt_lbl.text = "交谈 %s" % nearby_npc["name"]
		_door_prompt_pill.position = Vector2(roundf(player_pos.x - 44.0), roundf(player_pos.y - 54.0))
		_lbl_context.text = "交谈"
		_ic_context.texture = PortUITheme.get_tex("icon_talk")
		_btn_context.add_theme_stylebox_override("normal", PortUITheme.make_9slice("btn_active", 10.0, 6.0, 4.0))
		_lbl_port_zone.text = "葡萄牙首都 · 遇见：%s" % nearby_npc["name"]
	else:
		_door_prompt_pill.visible = false
		_lbl_context.text = "探索"
		_ic_context.texture = PortUITheme.get_tex("icon_enter")
		_btn_context.remove_theme_stylebox_override("normal")
		var zone := "港务码头" if player_pos.y > 18 * tile_size else ("王宫广场" if player_pos.y < 9 * tile_size else "中央喷泉广场")
		_lbl_port_zone.text = "葡萄牙首都 · %s" % zone


func _trigger_context_action() -> void:
	if not nearby_building.is_empty():
		open_facility(nearby_building["id"])
	elif not nearby_npc.is_empty():
		_speech_portrait.texture = PortUITheme.get_tex(nearby_npc["portrait"])
		_speech_name.text = nearby_npc["name"]
		_speech_text.text = nearby_npc["dialog"]
		_speech_panel.visible = true
	else:
		open_quick_directory()


func _close_speech() -> void:
	_speech_panel.visible = false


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

	_dpad_widget.visible = m.show_dpad and not drag_steering
	_dpad_widget.custom_minimum_size = Vector2(m.dpad_size, m.dpad_size)
	# 键位提示只在独立预览里出现；接进游戏后不需要教玩家按什么键。
	_pc_walk_bar.visible = not m.show_dpad and not _host_bound

	_cmd_box.add_theme_constant_override("separation", m.cmd_gap)
	for item in _cmd_buttons:
		item["btn"].custom_minimum_size = m.cmd_btn_size
		item["hk"].visible = m.show_hotkeys

	_btn_sail.custom_minimum_size = m.sail_btn_size
	_hk_sail.visible = m.show_hotkeys
	_drawer_panel.custom_minimum_size = Vector2(m.drawer_width, m.drawer_height)
	_lbl_profile_chip.text = "[%s]" % m.profile_tag

	if _overlay_guide is _SafeAreaGuideOverlay:
		_overlay_guide.metrics = m
		_overlay_guide.queue_redraw()

	_update_world_camera(true)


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
	_rebuild_closed_marks()
	_rebuild_minimap_dots()

	if _md_mode and _md_town_tex != null:
		_town_map_rect.texture = _md_town_tex
		match phase:
			PortData.TimePhase.DUSK:
				_town_map_rect.modulate = Color(1.0, 0.86, 0.72)
			PortData.TimePhase.NIGHT:
				_town_map_rect.modulate = Color(0.45, 0.5, 0.78)
			_:
				_town_map_rect.modulate = Color(1, 1, 1)
		if _minimap_tex_rect != null:
			_minimap_tex_rect.texture = _md_town_tex
			_minimap_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_minimap_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	else:
		_town_map_rect.modulate = Color(1, 1, 1)
		_town_map_rect.texture = PortUITheme.get_tex("town_lisbon_topdown_" + pkey)
		if _minimap_tex_rect != null:
			_minimap_tex_rect.texture = PortUITheme.get_tex("minimap_lisbon_topdown")
			_minimap_tex_rect.expand_mode = TextureRect.EXPAND_KEEP_SIZE
			_minimap_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sundial_tex.texture = PortUITheme.get_tex("sundial_" + pkey)

	_lbl_date.text = "%s 第%d日" % [PortData.format_date(state), state.get("voyage_day", 7)]
	if _lbl_focus != null:
		var focus := str(state.get("focus", ""))
		_lbl_focus.text = "" if focus.is_empty() else "· " + focus
		_lbl_focus.visible = not focus.is_empty()
	_lbl_gold.text = "%sG" % _format_int(state.get("gold", 0))
	_lbl_food.text = str(state.get("food", 0))
	_lbl_water.text = str(state.get("water", 0))
	_lbl_crew.text = str(state.get("crew", 0))
	_lbl_hull.text = str(state.get("hull", 100))

	var port: Dictionary = state.get("port", {})
	_lbl_port_name.text = port.get("name", "里斯本")
	_lbl_port_stats.text = "商业 %d · 工业 %d · 物价 %d%%" % [port.get("commerce", 840), port.get("industry", 720), port.get("market_index", 102)]

	var is_night := (phase == PortData.TimePhase.NIGHT)
	_lbl_clock_time.text = "%s %s" % [state.get("hour_text", "14:00"), PortData.phase_short(phase)]
	_lbl_clock_status.text = "秘宝夜" if is_night else "开市中"
	_lbl_clock_status.add_theme_color_override("font_color", PortUITheme.COL_CRIMSON if is_night else PortUITheme.COL_GREEN)

	for b in buildings:
		var bid: String = b["id"]
		if _roof_tags.has(bid):
			var closed: bool = is_night and not b["open_night"]
			var tag: Button = _roof_tags[bid]
			tag.text = (b["label"] + "·闭") if closed else b["label"]
			tag.add_theme_stylebox_override("normal", PortUITheme.make_9slice("btn_closed" if closed else "btn_normal", 6.0, 4.0, 1.0))

	state_changed.emit(state)


func cycle_time_phase() -> void:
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


func open_quick_directory() -> void:
	active_modal = "_quicknav"
	_close_speech()
	_drawer_dimmer.visible = true
	_drawer_panel.visible = true
	_drawer_icon.texture = PortUITheme.get_tex("icon_quicknav")
	_drawer_title.text = "里斯本 · 全城设施导览（速行）"
	_drawer_subtitle.text = "选择设施自动沿街步行前往，或直接入内办理"
	_drawer_npc_portrait.texture = PortUITheme.get_tex("portrait_captain")
	_drawer_npc_quote.text = "“也可在城内自由漫步，或在凌晨 02:00 前往城西道具店寻觅隐藏秘宝！”"

	_clear_drawer()
	var is_night := int(state.get("time_phase", 0)) == PortData.TimePhase.NIGHT
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	_drawer_body.add_child(grid)

	var rh: int = current_metrics.row_height if current_metrics else 28
	for b in buildings:
		var bid: String = b["id"]
		var closed: bool = is_night and not b["open_night"]
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		grid.add_child(row)

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, rh + 4)
		btn.text = "%s%s" % [b["label"], " (夜间闭市)" if closed else ""]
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
			player_pos = Vector2((float(b["door_tx"]) + 0.5) * tile_size, (float(b["door_ty"]) + 0.5) * tile_size)
			_update_world_camera(true)
			open_facility(bid)
		)
		row.add_child(fast)

	var cls := Button.new()
	cls.text = "返回街道"
	cls.custom_minimum_size = Vector2(90, rh)
	cls.pressed.connect(close_drawer)
	_drawer_footer.add_child(cls)


func open_facility(fid: String) -> void:
	var bdef: Dictionary = {}
	for b in buildings:
		if b["id"] == fid:
			bdef = b
			break
	if bdef.is_empty():
		return
	# A bound host owns the facilities: hand the tap over instead of drawing the
	# demo drawer, so the game's own pages (trade, recruit, bank) stay in charge.
	if _host_bound:
		facility_opened.emit(fid)
		return

	var is_night := int(state.get("time_phase", 0)) == PortData.TimePhase.NIGHT
	if is_night and not bdef["open_night"]:
		_speech_portrait.texture = PortUITheme.get_tex("portrait_captain")
		_speech_name.text = "营业时间提示"
		_speech_text.text = "“%s夜间已经打烊了，去旅馆睡到明早再来看看吧。”" % bdef["label"]
		_speech_panel.visible = true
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
	for c in _drawer_body.get_children():
		c.queue_free()
	for c in _drawer_footer.get_children():
		c.queue_free()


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
	active_modal = "_sail"
	_close_speech()
	_drawer_dimmer.visible = true
	_drawer_panel.visible = true
	_drawer_icon.texture = PortUITheme.get_tex("icon_sail")
	_drawer_title.text = "起锚出航确认"
	_drawer_subtitle.text = "离开 里斯本 驶入大西洋"
	_drawer_npc_portrait.texture = PortUITheme.get_tex("portrait_harbormaster")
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
	signal direction_changed(dir: Vector2)
	var _active := false
	var _tex: Texture2D

	func _ready() -> void:
		_tex = PortUITheme.get_tex("dpad_parchment")
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if _tex:
			draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_active = event.pressed
			if _active:
				_emit_dir(event.position)
			else:
				direction_changed.emit(Vector2.ZERO)
			accept_event()
		elif event is InputEventMouseMotion and _active:
			_emit_dir(event.position)
			accept_event()
		elif event is InputEventScreenTouch:
			_active = event.pressed
			if _active:
				_emit_dir(event.position)
			else:
				direction_changed.emit(Vector2.ZERO)
			accept_event()
		elif event is InputEventScreenDrag:
			_emit_dir(event.position)
			accept_event()

	func _emit_dir(local_pos: Vector2) -> void:
		var delta := local_pos - size * 0.5
		if delta.length() < 12.0:
			direction_changed.emit(Vector2.ZERO)
		elif absf(delta.x) > absf(delta.y):
			direction_changed.emit(Vector2(signf(delta.x), 0.0))
		else:
			direction_changed.emit(Vector2(0.0, signf(delta.y)))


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
