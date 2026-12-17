extends SceneTree
## Drive the production OpeningView and record its GPU viewport and live state.

const OPENING := preload("res://opening.tscn")
const View := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const Battle := preload("res://naval_battle.gd")
const BattleView := preload("res://naval_battle_view.gd")
const Profiles := preload("res://captain_profiles.gd")
const PC := Vector2i(960, 540)
const PHONE := Vector2i(1158, 540)
const MANOR_COVER := Vector2i(22, 7)
const TAVERN_CELL := Vector2i(27, 19)
const IDS := [
	"01_title_select", "02_lisbon_street", "03_town_command_menu", "04_tavern_scene",
	"05_manor_two_stage", "06_shipyard_menus", "07_market_flow", "08_port_office_flow",
	"09_inn_bank_guild_shop", "10_sea_chart_and_menu", "11_sea_seville_bump_dock",
	"12_battle_and_duel",
]

var viewport: SubViewport
var view: View
var output: String
var checkpoints := {}
var index := 0
var failures: Array[String] = []
var completed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless" \
			or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		push_error("Use the capture runner with one output directory and GPU GL Compatibility.")
		quit(2)
		return
	output = args[0].replace("\\", "/")
	DirAccess.make_dir_recursive_absolute(output)
	preload("res://tests/replay_input.gd").isolate_helm()
	seed(903)
	viewport = SubViewport.new()
	viewport.size = PC
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	view = OPENING.instantiate() as View
	viewport.add_child(view)
	view.slots.directory = "user://r11-md-mirror/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	view.music.set_muted(false)
	view.crt = false
	view.show_dpad = false
	view._render()
	var tasks: Array[Callable] = [
		_title, _street, _town_menu, _tavern, _manor, _shipyard, _market,
		_pier, _other_facilities, _sea_menu, _seville, _combat,
	]
	for step in tasks.size():
		index = step
		checkpoints[IDS[index]] = {
			"status": "unverified", "captures": {}, "observed": {}, "fixture": [], "issues": [],
		}
		print("R11 capturing ", IDS[index])
		await tasks[step].call()
		_require(_row().status == "captured", "primary capture completed")
		_write_report()
	completed = true
	_write_report()
	print("R11 captured ", checkpoints.values().filter(func(row: Dictionary) -> bool:
		return row.status == "captured").size(), "/", IDS.size(), " primary checkpoints")
	view.music.stop()
	viewport.queue_free()
	await _settle()
	quit(0 if failures.is_empty() else 1)


func _write_report() -> void:
	var file := FileAccess.open(output.path_join("mirror.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot write mirror.json")
		quit(2)
		return
	file.store_string(JSON.stringify({
		"schema": 2, "engine": "Godot", "version": Engine.get_version_info().string,
		"completed": completed, "project_path": ProjectSettings.globalize_path("res://"),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_video_adapter_api_version(),
		"display_server": DisplayServer.get_name(), "audio_driver": "Dummy",
		"checkpoints": checkpoints, "capture_issues": failures,
	}, "\t") + "\n")


func _row() -> Dictionary:
	return checkpoints[IDS[index]]


func _observe(values: Dictionary) -> void:
	_row().observed.merge(_json_value(values), true)


func _note(value: String) -> void:
	_row().fixture.append(value)


func _require(ok: bool, reason: String) -> bool:
	if not ok:
		var message := "%s: %s" % [IDS[index], reason]
		failures.append(message)
		_row().issues.append(reason)
		print("R11 issue ", message)
	return ok


func _settle(count := 3) -> void:
	for frame in count:
		await process_frame


func _snapshot(label: String, primary := false, extra := {}) -> void:
	await _settle()
	# Page transitions darken the frame. Sample the settled pixels for parity.
	for frame in 24:
		if not is_instance_valid(view._fade) or view._fade.modulate.a <= 0.001:
			break
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := viewport.get_texture().get_image()
	if not _require(shot != null and not shot.is_empty() and shot.get_size() == viewport.size,
			"GPU readback failed for " + label):
		return
	var id: String = IDS[index]
	var name := id + ".png" if primary else "%s/%s.png" % [id, label]
	var destination := output.path_join(name)
	DirAccess.make_dir_recursive_absolute(destination.get_base_dir())
	if not _require(shot.save_png(destination) == OK, "PNG write failed for " + label):
		return
	_row().captures[label] = {
		"png": name, "size": [shot.get_width(), shot.get_height()], "sha256": FileAccess.get_sha256(destination),
		"state": _state(), "ui": _ui_inventory(), "extra": _json_value(extra),
	}
	if primary:
		_row().primary = label
		_row().status = "captured"


func _phone(label: String) -> void:
	viewport.size = PHONE
	await _snapshot(label + "_s23u")
	viewport.size = PC
	await _settle()


func _json_value(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key: Variant in value:
			result[str(key)] = _json_value(value[key])
		return result
	if value is Array or value is PackedStringArray:
		var result := []
		for item: Variant in value:
			result.append(_json_value(item))
		return result
	if value is Vector2 or value is Vector2i:
		return [value.x, value.y] if Vector2(value).is_finite() else null
	if value is Vector3 or value is Vector3i:
		return [value.x, value.y, value.z]
	if value is Rect2:
		return [value.position.x, value.position.y, value.size.x, value.size.y]
	if value is StringName or value is NodePath:
		return str(value)
	if value is Object:
		return null
	return value


func _state() -> Dictionary:
	var stream := view.music.stream as AudioStreamOggVorbis
	var state := {"page": view.page, "popup": str(view._port_popup.name) if is_instance_valid(view._port_popup) else "", "audio": {
		"track": view.music.current, "resource": view.music.stream.resource_path if view.music.stream else "",
		"playing": view.music.playing, "muted": view.music.muted, "paused": view.music.stream_paused,
		"length_seconds": stream.get_length() if stream != null else 0.0,
		"looping": stream != null and stream.loop,
	}}
	var game: Game = view.game
	if game == null:
		return state
	state.merge({
		"location": game.location, "captain": game.captain_id, "port": game.current_port_id(),
		"gold": game.balance, "clock_half_hours": game.seville_tick,
		"clock": Game.Seville.clock_text(game.seville_tick), "date": game.calendar_date(game._bank_elapsed_days),
		"at_sea": game.is_at_sea(), "sea_days": game._sea_days, "crew": game.sailors,
		"water_tenths": game.fleet_supply("water"), "food_tenths": game.fleet_supply("food"),
		"materials_tenths": game.fleet_supply("materials"), "ammo_tenths": game.fleet_supply("ammo"),
		"cargo": game.cargo, "inventory": game.inventory, "weapon": game.equipped_weapon,
		"armor": game.equipped_armor, "actions": game.actions(),
	})
	if state.popup == "CargoFormationPanel":
		var fleet := game.fleet_yard_roster()
		var holds := []
		for ship in fleet.size():
			var supplies := {}
			for kind: String in Game.SUPPLY_NAMES:
				supplies[kind] = game.ship_supply(ship, kind)
			holds.append({"id": fleet[ship].id, "cargo": game.ship_manifest(ship), "supplies": supplies})
		state.formation_holds = holds
	if state.popup == "MooringPanel":
		state.mooring_active = game.fleet_yard_roster().map(func(ship: Dictionary) -> String: return ship.id)
		state.mooring_dock = game.moored_ships_at(game.current_port_id()).map(func(ship: Dictionary) -> String: return ship.id)
	if is_instance_valid(view.port_ui):
		var town: PortUI = view.port_ui
		var clip := town._world_frame.get_global_rect()
		var world := town._world_root.get_global_transform_with_canvas()
		var player := town._player_sprite
		var tile_pitch := world.get_scale() * town.tile_size
		state.town = {
			"cell": town.player_cell(), "pixel": town.player_pos, "direction": town.player_dir,
			"camera": town._world_root.position, "clock_label": town._lbl_clock_time.text,
			"pedestrians_visible": town._street_pedestrians_visible(),
			"player_rect": town._player_sprite.get_global_rect(),
			"roof_visible": is_instance_valid(town._roof_overlay) and town._roof_overlay.is_visible_in_tree(),
			"frame": clip, "visible_tiles": clip.size / tile_pitch,
			"camera_tiles": (world.affine_inverse() * clip.position) / town.tile_size,
			"tile_pitch": tile_pitch, "map_width_tiles": town.map_w,
			"player_center": player.get_global_transform_with_canvas() * (player.size * 0.5),
			"map_origin": world.origin, "map_scale": world.get_scale(),
			"lighting_period": town.state.get("lighting_period", ""),
		}
	if is_instance_valid(view._live_stage):
		var stage := view._live_stage
		var actors := {}
		for id: String in stage._actors:
			actors[id] = {"cell": stage.actor_cell(id), "facing": stage.actor_facing(id),
				"visible": stage._actors[id].sprite.is_visible_in_tree()}
		var backdrop := stage._backdrop
		var backdrop_rect := backdrop.get_rect() if backdrop.texture != null else Rect2()
		state.stage = {
			"actors": actors, "beat": stage.current_beat, "moving": stage.is_motion_busy(),
			"free_walk": stage._free_walk_enabled, "replay_vblank": stage._replay_frame,
			"backdrop": backdrop.texture.resource_path if backdrop.texture else "",
			"backdrop_rect": backdrop.get_global_transform_with_canvas() * backdrop_rect,
		}
	if is_instance_valid(view._interior):
		var interior := view._interior
		var text := interior._story_text_lbl if interior.view_mode == Interior.Mode.STORY else interior._fac_npc_quote
		if is_instance_valid(text):
			state.dialogue = {"text": text.text, "lines": text.get_line_count(),
				"visible_lines": text.get_visible_line_count(), "visible": text.is_visible_in_tree(),
				"rect": text.get_global_rect()}
	if is_instance_valid(view.sea):
		var sea := view.sea
		var chart := sea._map_rect()
		var visible := sea._visible_chart()
		var transform := sea.get_global_transform_with_canvas()
		state.sea = {
			"ship": sea.ship_state(), "paused": sea.dialogue_paused, "sails": sea.sail_level,
			"bump_latched": sea._bump_dock_latched, "wind": game.sailing_weather.direction,
			"wind_strength": game.sailing_weather.strength,
			"fleets_enabled": sea.regular_fleets_enabled,
			"fleet_day": sea.regular_fleet_day,
			"visible_chart": visible, "chart_rect": transform * chart,
			"flagship_rect": transform * sea._ship_draw_rect(sea._project(sea.ship_position(), chart), chart.size / visible.size),
			"flagship_sprite": sea._ship_sprite(sea.ship_heading(), int(sea._sail_phase)),
			"flagship_atlas": Sea.SHIP_SPRITES.resource_path,
		}
	if game.fleet_battle != null:
		state.battle = game.fleet_battle.snapshot()
		state.battle_actions = game.fleet_battle.actions()
	var battle := view.find_child("FleetBattle", true, false) as BattleView
	if state.has("battle") and is_instance_valid(battle) and is_instance_valid(battle._map):
		battle._layout_view()
		var needle := battle.find_child("WindNeedle", true, false) as TextureRect
		var tactical := {"map": battle._map.get_global_rect(), "moves_visible": battle._moves_visible(),
			"compass_visible": needle != null and needle.is_visible_in_tree(), "badges": [], "destinations": []}
		for fleet: Array in [state.battle.player_fleet, state.battle.enemy_fleet]:
			for slot in fleet.size():
				var point := _battle_point(battle, fleet[slot].cell)
				tactical.badges.append(battle._badge_rect(point, battle._view_scale, slot + 1))
		for action: Dictionary in state.battle_actions:
			if action.has("cell"):
				tactical.destinations.append(_battle_point(battle, action.cell))
		state.tactical = tactical
	return _json_value(state)


func _ui_inventory() -> Array:
	var records := []
	for node: Node in view.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or not (control is BaseButton or control is Label
				or control is RichTextLabel or control is LineEdit or control is Range):
			continue
		var box := control.get_global_rect()
		var clipped := box.intersection(Rect2(Vector2.ZERO, Vector2(viewport.size)))
		var parent := control.get_parent_control()
		while parent != null:
			if parent.clip_contents:
				clipped = clipped.intersection(parent.get_global_rect())
			parent = parent.get_parent_control()
		var item := {"node": str(view.get_path_to(control)), "type": control.get_class(),
			"rect": _json_value(box), "visible_rect": _json_value(clipped), "on_screen": clipped.has_area()}
		if control is Button or control is Label or control is RichTextLabel or control is LineEdit:
			item.text = control.text
		if control is BaseButton:
			item.disabled = control.disabled
			item.focus = control.has_focus()
			item.focus_ink = control.get_theme_color("font_focus_color").to_html(false)
		if control is Button and control.icon != null:
			item.icon = control.icon.resource_path
			if control.icon is AtlasTexture:
				item.icon_atlas = control.icon.atlas.resource_path
				item.icon_region = _json_value(control.icon.region)
		if control is OptionButton:
			item.options = []
			for choice in control.item_count:
				item.options.append({"text": control.get_item_text(choice), "disabled": control.is_item_disabled(choice)})
			item.selected = control.selected
		if control is Range:
			item.merge({"value": control.value, "min": control.min_value, "max": control.max_value})
		if not control.tooltip_text.is_empty():
			item.tooltip = control.tooltip_text
		records.append(item)
	return records


func _named(node_name: String) -> Button:
	return view.find_child(node_name, true, false) as Button


func _find_text(scope: Node, label: String) -> Button:
	if not is_instance_valid(scope):
		return null
	for node: Button in scope.find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and node.text == label:
			return node
	return null


func _action_button(id: String) -> Button:
	for action: Dictionary in view.game.actions():
		if action.id == id:
			return _find_text(view._interior, action.label)
	return null


func _popup(node_name: String) -> bool:
	return is_instance_valid(view._port_popup) and view._port_popup.name == node_name


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	viewport.push_input(event, true)


func _press_key(code: Key) -> void:
	_key(code, true)
	_key(code, false)
	await _settle()


func _start_key() -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_START
	event.pressed = true
	viewport.push_input(event, true)
	await _settle()


func _close_popups() -> void:
	for attempt in 5:
		if not is_instance_valid(view._port_popup) and not is_instance_valid(view._sea_commands_panel):
			return
		await _press_key(KEY_ESCAPE)


func _tap(point: Vector2, mouse_button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = mouse_button
		event.position = point
		event.global_position = point
		event.pressed = pressed
		viewport.push_input(event, true)


func _click(button: Button) -> bool:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		return false
	_tap(button.get_global_rect().get_center())
	return true


func _activate(button: Button, detail: String) -> bool:
	if not _require(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, detail):
		return false
	button.pressed.emit()
	await _settle()
	return true


func _escort(game: Game, staffed := true) -> void:
	var model := Game.FleetYard.Shipyard.native_shipyard_model("caravela_latina")
	game._append_yard_vessel("mirror-escort", "caravela_latina", model.merged({"name": "晨星号"}, true))
	if staffed:
		game._set_escort_crew(game.fleet_prizes[0], 5)


func _fixture(location: String, tick := 18, cell := Vector2i(27, 19), ready := true) -> Game:
	var game := Game.new()
	game.location = location
	game.seville_tick = tick
	game._forced_entry_cost_ticks = 1
	if ready:
		game._commissioned = true
		game._ship = true
		game._enrico = true
		game._tavern_gift = true
		game._visited_mother = true
		game._sailors = 20
		game.balance = 1000
		game.configure_campaign_flagship("coastal_caravel")
		game._set_ship_supply(0, "food", 100)
		game._set_ship_supply(0, "water", 100)
		game._set_ship_supply(0, "materials", 0)
		game._set_ship_supply(0, "ammo", 0)
	view.game = game
	view.page = "play"
	view.street_cell = cell
	view._street_facing = "up"
	view._completed_replays.clear()
	view._pending_town_scene = ""
	view._render()
	return game


func _enter(facade: String) -> bool:
	if not _require(is_instance_valid(view.port_ui), "town mount before " + facade):
		return false
	var town = view.port_ui
	for building: Dictionary in town.buildings:
		if building.id == facade:
			town._cancel_walk_path()
			town.player_pos = town._cell_center(building.approach_cell)
			town._update_world_camera(true)
			var dispatched: bool = town.try_enter_ahead(Vector2.UP)
			await _settle()
			return dispatched
	return _require(false, "facade unavailable " + facade)


func _finish_motion() -> void:
	var stage := view._live_stage
	if is_instance_valid(stage):
		stage.set_process(false)
		for frame in 2400:
			if not is_instance_valid(stage) or stage != view._live_stage or not stage.is_motion_busy():
				break
			stage._process(1.0 / 120.0)
		if is_instance_valid(stage):
			stage.set_process(true)
	await _settle()


func _story_beat(target: String) -> bool:
	for turn in 48:
		await _finish_motion()
		if not is_instance_valid(view._live_stage) or not is_instance_valid(view._interior) \
				or view._interior.view_mode != Interior.Mode.STORY:
			break
		if view._live_stage.current_beat == target and view._interior._story_dialogue.is_visible_in_tree():
			return true
		var next: Button
		for item: Button in view._interior.story_actions().find_children("*", "Button", true, false):
			if item.is_visible_in_tree() and not item.disabled:
				next = item
				break
		if next == null:
			break
		next.pressed.emit()
		await _settle(1)
	return _require(false, "story beat " + target + " was not reached")


func _title() -> void:
	await _snapshot("title")
	_require(_click(_find_text(view, "新游戏")), "click New Game on the title page")
	await _settle()
	var grid := view.find_child("CaptainFiles", true, false) as GridContainer
	if not _require(grid != null and grid.get_child_count() == 6, "six protagonist cards"):
		return
	var slots: Array[String] = []
	for card: Node in grid.get_children():
		slots.append(str(card.name))
	await _snapshot("select", true)
	await _phone("select")
	_observe({"grid": [slots.slice(0, 3), slots.slice(3, 6)]})
	var confirmed_profiles := []
	for id: String in slots:
		if not await _activate(_find_text(grid.get_node(id), "选择" + Profiles.ROWS[id][0]), "open " + id + " profile"):
			continue
		if not _require(_popup("CaptainConfirmDialog"), "captain confirmation for " + id):
			continue
		var dossier: Control = view._port_popup
		var bio := dossier.find_child("CaptainBio", true, false) as Label
		var origin := dossier.find_child("CaptainOrigin", true, false) as Label
		var portrait := dossier.find_child("CaptainPortrait", true, false) as TextureRect
		var entry := dossier.find_child("CaptainNameInput", true, false) as LineEdit
		var start := _named("ConfirmCaptain")
		var profile: Array = Profiles.ROWS[id]
		var matched: bool = bio != null and bio.text == profile[4] and origin != null \
			and origin.text == "%s　%d 岁" % [profile[2], profile[3]] \
			and portrait != null and portrait.texture == Profiles.portrait(id) \
			and entry != null and entry.editable and entry.text == profile[1] and start != null and start.has_focus()
		await _snapshot("profile_" + id)
		await _press_key(KEY_ESCAPE)
		var cancelled := not is_instance_valid(view._port_popup) and view.page == "select" and view.game == null
		if id == "joao":
			await _snapshot("cancel_profile")
		if matched and cancelled:
			confirmed_profiles.append(id)
	await _activate(_find_text(grid.get_node("joao"), "选择约翰"), "reopen João with the default name")
	await _press_key(KEY_ENTER)
	_observe({"confirmed_profiles": confirmed_profiles,
		"default_start": view.game != null and view.game.captain_id == "joao" and view._captain_display_name() == Profiles.ROWS.joao[1]})
	await _snapshot("after_joao")
	view._return_to_title()
	await _settle()
	await _activate(_find_text(view, "新游戏"), "reopen New Game with scratch autosave")
	await _activate(_find_text(view, "选择奥托"), "open Otto's profile")
	var entry := view.find_child("CaptainNameInput", true, false) as LineEdit
	if _require(entry != null, "editable name before replacing an autosave"):
		entry.text = "阿兰·威尔斯"
		await _snapshot("edited_name")
		await _activate(_named("ConfirmCaptain"), "confirm edited name")
		await _snapshot("replace_save")
		await _activate(_named("CancelReplaceSave"), "return to the edited name")
		entry = view.find_child("CaptainNameInput", true, false) as LineEdit
		var kept_edit := entry != null and entry.text == "阿兰·威尔斯"
		await _activate(_named("ConfirmCaptain"), "confirm edited name again")
		await _activate(_named("ConfirmReplaceSave"), "replace scratch autosave")
		var edited := view.game != null and view.game.captain_id == "otto" and view._captain_display_name() == "阿兰·威尔斯"
		_observe({"edited_name_retained": kept_edit and edited})
		await _snapshot("after_otto")


func _street() -> void:
	_note("The same Lisbon tile (27,19) is used in every Godot lighting sample. The MD dawn reference is the ROM-derived Lisbon CRAM catalog.")
	for fixture: Array in [["day", 17], ["dawn", 10], ["controlled_day", 18], ["dusk", 34], ["night", 42]]:
		_fixture("street", fixture[1], TAVERN_CELL, false)
		await _settle()
		await _snapshot(fixture[0], fixture[0] == "day")
		if fixture[0] == "day":
			await _phone("day")
			var town: PortUI = view.port_ui
			if is_instance_valid(town):
				town._process(0.20)
				await _snapshot("pedestrian_motion")
		else:
			# Each period frame is followed by the other phase of the 16-VBlank water cycle.
			await _settle(13)
			await _snapshot(fixture[0] + "_water")
	_fixture("summons", 16, MANOR_COVER, false)
	if is_instance_valid(view.port_ui):
		var town = view.port_ui
		town.set_process(false)
		for frame in 100:
			if town.is_cutscene_motion_busy():
				town._process(1.0 / 60.0)
		await _snapshot("roof_rocco")
	_observe({"light_samples": [17, 10, 18, 34, 42]})


func _town_menu() -> void:
	_note("Post-handover street cell and clock match the ROM. The first formation check uses a single ship. An escort, cargo, a discovery and equipment then populate the branch ledgers.")
	var game := _fixture("square", 21, Vector2i(27, 25))
	game.inventory.assign(["刺剑", "望远镜"])
	game.cargo["0"] = 3
	var site: Dictionary = game.discoveries.VILLAGES.data[0]
	game.discoveries.scan(Vector2(site.x, site.y))
	game.discoveries.enter_village(int(site.id))
	game.discoveries.entertain(20)
	game.discoveries.explore(20)
	game.discoveries.leave_village()
	view._render()
	await _settle()
	var town: PortUI = view.port_ui
	if not _require(town != null, "town for command keys"):
		return
	town.set_process(false)
	var before: Vector2i = town.player_cell()
	await _press_key(KEY_I)
	_require(_popup("TownInfoPanel"), "I opens the town information ledger")
	await _snapshot("info")
	await _close_popups()
	await _press_key(KEY_B)
	var menu := view._command_grid
	if not _require(_popup("CommandOverlay") and is_instance_valid(menu), "B opens the town command overlay"):
		return
	var menu_tiles := {}
	for tile: Button in menu.get_children():
		if tile.is_visible_in_tree():
			menu_tiles[str(tile.name)] = {"tooltip": tile.tooltip_text, "caption": tile.accessibility_name}
	await _snapshot("icons", true)
	await _phone("icons")
	await _press_key(KEY_ESCAPE)
	_observe({"menu_tiles": menu_tiles, "cancel_closed": not is_instance_valid(view._command_overlay),
		"cancel_preserves_cell": before == town.player_cell(), "open_key": "B", "cancel_key": "Escape"})
	await _snapshot("close_menu")
	await _press_key(KEY_B)
	if await _activate(_named("CommandCargoTile"), "open town cargo with a single flagship") \
			and await _activate(_named("CargoFormationButton"), "open formation with a single flagship"):
		_require(_popup("CargoFormationPanel"), "single-ship Cargo Formation mounts in town")
		await _snapshot("cargo_formation_single")
	await _close_popups()
	_escort(game)
	game.fleet_prizes[0].cargo["5"] = 7
	game._set_ship_supply(0, "materials", 30)
	game._set_ship_supply(0, "ammo", 20)
	for branch: Array in [
		["book", "CommandBookTile", [
			["discoveries", "BookDiscoveriesButton"], ["equipment", "BookEquipmentButton"], ["log", "BookVoyageLogButton"]]],
		["cargo", "CommandCargoTile", [["cargo_info", "CargoInfoButton"], ["cargo_formation", "CargoFormationButton"],
			["cargo_list", "CargoListButton"]]],
		["fleet", "CommandFleetTile", []],
		["officers", "CommandOfficersTile", [["wages", "OfficerWagesButton"]]],
		["crew", "CommandCrewTile", [["crew_rations", "CrewRationsButton"]]],
	]:
		await _press_key(KEY_B)
		if await _activate(_named(branch[1]), "open " + branch[0]):
			await _snapshot(branch[0])
			for leaf: Array in branch[2]:
				if await _activate(_named(leaf[1]), "open " + leaf[0]):
					await _snapshot(leaf[0])
					if leaf[0] == "cargo_formation":
						await _capture_cargo_transfers(town)
					else:
						await _press_key(KEY_ESCAPE)
		await _close_popups()
	await _capture_system_menu()


func _capture_cargo_transfers(town: PortUI) -> void:
	if not _require(_popup("CargoFormationPanel"), "two-ship Cargo Formation mounts in town"):
		return
	var before := town.player_cell()
	var quantity := view.find_child("CargoTransferQuantity", true, false) as SpinBox
	if _require(quantity != null, "formation quantity selector"):
		quantity.value = 2
		if _require(_click(_named("CargoTransferConfirm")), "transfer two commodities to the escort"):
			await _snapshot("cargo_transferred")
	var items := _named("CargoTransferItem") as OptionButton
	var water := -1
	if items != null:
		for option in items.item_count:
			if items.get_item_metadata(option) == "water":
				water = option
				break
	if _require(water >= 0, "formation lists fresh water"):
		items.select(water)
		items.item_selected.emit(water)
		quantity = view.find_child("CargoTransferQuantity", true, false) as SpinBox
		quantity.value = 1.5
		if _require(_click(_named("CargoTransferConfirm")), "transfer 1.5 barrels of water to the escort"):
			await _snapshot("cargo_supplies_transferred")
	_tap(Vector2(PC) * 0.5, MOUSE_BUTTON_RIGHT)
	await _snapshot("cargo_formation_cancel")
	_observe({"formation_cancel_preserves_cell": before == town.player_cell()})
	_require(_popup("CargoMenuPanel"), "right-click returns from formation to the cargo menu")


func _capture_system_menu() -> void:
	var game := view.game
	var gold := game.balance
	var position := view.sea.ship_position() if is_instance_valid(view.sea) else Vector2.ZERO
	await _start_key()
	if not _require(_popup("CommandOverlay") and view._port_popup.get_meta(&"system_menu", false),
			"controller Start opens the independent system root"):
		return
	await _snapshot("system")
	if await _activate(_named("CommandChartTile"), "Start > chart"):
		var chart := view.find_child("VoyageChartWindow", true, false) as AcceptDialog
		if _require(chart != null and chart.visible, "Start opens a live chart window"):
			await _snapshot("system_chart", false, {"window_visible": chart.visible, "title": chart.title})
			chart.get_ok_button().pressed.emit()
		await _settle()
	await _press_key(KEY_F1)
	if await _activate(_named("CommandPortLookupTile"), "Start > place names"):
		var search := view.find_child("PortNameSearch", true, false) as LineEdit
		if _require(_popup("PortLookupPanel") and search != null, "place names has a live search"):
			search.text = "里斯本"
			search.text_changed.emit(search.text)
			await _snapshot("system_places")
	await _close_popups()
	await _press_key(KEY_F1)
	if await _activate(_named("CommandSaveTile"), "Start > manual save"):
		var saved: Array = view.slots.candidates("manual")
		var wrote: bool = not saved.is_empty() and saved[0].game.balance == gold
		await _snapshot("system_save", false, {"saved_gold": saved[0].game.balance if wrote else null})
		await _close_popups()
		game.balance += 340
		await _press_key(KEY_F1)
		if await _activate(_named("CommandLoadTile"), "Start > open load list"):
			await _snapshot("system_load")
			if await _activate(_named("LoadManualSave"), "load the manual slot"):
				var same_place := is_instance_valid(view.sea) and view.sea.ship_position().is_equal_approx(position) \
					if game.is_at_sea() else is_instance_valid(view.port_ui)
				_observe({"system_save_load": wrote and view.game.balance == gold and same_place})
				if is_instance_valid(view.sea):
					view.sea.set_physics_process(false)
				await _snapshot("system_loaded")


func _tavern() -> void:
	_note("Prologue rig starts at the exterior's Red Whale door after the summons. Ordinary service uses a later play state.")
	_fixture("street", 16, Vector2i(27, 19), false)
	await _settle()
	# The first door transitions through the game's normal entrance method.
	if not await _enter("tavern") or view.game.location != "inn_intro":
		view.game.location = "inn_intro"
		view._render()
		_note("Set the prologue's inn_intro location directly after staging the live door.")
	if _require(is_instance_valid(view._live_stage), "opening stage for the Red Whale"):
		await _snapshot("entry_walk")
		if await _story_beat("0062"):
			await _snapshot("lucia_dialogue", true, {"dialogue_id": 62})
		if await _story_beat("0065"):
			await _snapshot("performance", false, {"dialogue_id": 65})
			await _phone("performance")
			_observe({"performance_cue": view.music.current})
			if _require(view.music.current == "lucia_song" and view.music.playing,
					"Lucia's stage cue is playing"):
				view.music.seek(maxf(0.0, view.music.stream.get_length() - 0.25))
				var deadline := Time.get_ticks_msec() + 4000
				while view.music.current == "lucia_song" and Time.get_ticks_msec() < deadline:
					await process_frame
				_require(view.music.current == "tavern" and view.music.playing,
					"the ordinary tavern score resumes when the cue ends")
			await _snapshot("post_performance")
	var game := _fixture("square", 18)
	game._departed = true
	await _settle()
	if _require(await _enter("tavern"), "ordinary tavern uses the mapped front door"):
		await _snapshot("normal_entry")
		await _finish_motion()
		await _snapshot("proprietor")
		var stream := view.music.stream
		_observe({"proprietor_options": game.actions(), "stage": _state().get("stage", {}),
			"score_sha256": FileAccess.get_sha256(stream.resource_path) if stream != null else ""})
		if _click(_named("TavernGambleTile")):
			await _snapshot("gamble")
			await _press_key(KEY_ESCAPE)
		if await _activate(_action_button("tavern_drinks"), "Carlota opens the bottle selector"):
			await _snapshot("treat")
			var cash := game.balance
			if await _activate(_action_button("tavern_drink_1"), "confirm one bottle"):
				_observe({"bottle_cost": cash - game.balance})
				await _snapshot("treat_paid")
			await _activate(_action_button("tavern_services"), "return from drinks")
		if await _activate(_action_button("hire_sailors"), "Carlota opens hiring"):
			await _snapshot("recruit")
			await _activate(_action_button("tavern_services"), "return from hiring")
		if await _activate(_action_button("dismiss_sailors"), "Carlota opens dismissal"):
			await _snapshot("dismiss")
			if await _activate(_action_button("tavern_dismiss_ship_0"), "select the flagship for dismissal"):
				await _snapshot("dismiss_quantity")
				var crew := game.sailors
				var gold := game.balance
				if await _activate(_action_button("dismiss_sailor_1"), "dismiss one sailor"):
					_observe({"dismiss_crew_delta": game.sailors - crew, "dismiss_gold_delta": game.balance - gold})
					await _snapshot("dismissed")
			await _activate(_action_button("tavern_services"), "return from dismissal")
		if await _activate(_action_button("tavern_waitress"), "open the separate waitress service"):
			await _snapshot("waitress_quote")
			var cash := game.balance
			if await _activate(_action_button("host_visit"), "pay the waitress quote"):
				_observe({"waitress_cost": cash - game.balance})
				await _snapshot("waitress_paid")
				await _activate(_action_button("host_leave"), "finish the waitress conversation")
		if is_instance_valid(view._live_stage) and view._live_stage._actors.has("lucia"):
			var sprite: Sprite2D = view._live_stage._actors["lucia"].sprite
			_tap(sprite.to_global(sprite.offset + sprite.texture.get_size() * 0.5))
			await _finish_motion()
			await _snapshot("lucia_counter")


func _manor() -> void:
	_note("Pre-commission João fixture. Native door dispatch and real story buttons drive Marco to Leon and Rocco.")
	_fixture("street", 17, Vector2i(25, 13), false)
	await _settle()
	if not await _enter("home"):
		view._act("go_home")
		await _settle()
	if await _story_beat("0022"):
		await _snapshot("foyer", true)
	if await _story_beat("0025"):
		await _snapshot("hall")
	if await _story_beat("0054"):
		await _snapshot("hall_rocco")


func _shipyard() -> void:
	_note("Same ship, purse and time as the MD counter sample. Observe the runtime category IDs and actual mounted controls.")
	var game := _fixture("square")
	await _settle()
	if not _require(await _enter("yard"), "shipyard door dispatch"):
		return
	await _finish_motion()
	var yard := view._shipyard_panel
	if not _require(is_instance_valid(yard), "mounted shipyard menu"):
		return
	_observe({"model_menu": game.shipyard_menu_snapshot()})
	await _snapshot("menu", true)
	await _phone("menu")
	for pair: Array in [["Category_build", "build_list"], ["Category_used", "buy_level2"],
		["Category_repair", "repair"]]:
		if await _activate(_named(pair[0]), "shipyard " + pair[0]):
			await _snapshot(pair[1])
			if pair[0] == "Category_build":
				var first := _named("Vessel_" + str(yard._data.categories[0].items[0].id))
				if await _activate(first, "show the first build specification"):
					await _snapshot("specs")
			await _activate(_named("BackToShipyardMenu"), "return to shipyard root")
	_escort(game, false)
	yard.populate(game.shipyard_menu_snapshot())
	await _settle()
	_note("An unstaffed escort opens Sell and gives Remodel an actual vessel choice. Lisbon's capital restriction is preserved in the primary frame.")
	if await _activate(_named("Category_sell"), "sell opens with two vessels"):
		await _activate(_named("Vessel_mirror-escort"), "select the unstaffed escort to quote a sale")
		await _snapshot("sell")
		await _activate(_named("BackToShipyardMenu"), "return from sell")
	if await _activate(_named("Category_remodel"), "open the refit categories"):
		await _snapshot("remodel")
		if await _activate(_named("Refit_figure"), "figurehead opens the vessel picker"):
			var selector := yard.find_child("RemodelVessel", true, false) as OptionButton
			if _require(selector != null and selector.selected == -1 and selector.item_count == 2,
					"remodel asks which vessel after the service"):
				await _snapshot("remodel_vessels")
				selector.select(1)
				selector.item_selected.emit(1)
				await _snapshot("remodel_choices")
	_note("Madeira is an investable non-capital. This supplemental path exercises the industrial quote independently of Lisbon.")
	game = _fixture("madeira")
	await _settle()
	if _require(await _enter("yard"), "Madeira shipyard for industrial investment"):
		await _finish_motion()
		if await _activate(_named("Category_invest"), "open industrial investment"):
			await _snapshot("invest")


func _market() -> void:
	_note("Native door at 09:00 with 1000 gold and empty cargo. Dairy is catalog commodity ID 11 on both engines.")
	var game := _fixture("square")
	await _settle()
	if not _require(await _enter("market"), "market door dispatch"):
		return
	await _finish_motion()
	var panel := view._market_panel
	if not _require(is_instance_valid(panel), "mounted market ledger"):
		return
	await _snapshot("menu", true)
	await _phone("menu")
	var tabs: Array[String] = []
	for tab: Button in panel._tabs:
		tabs.append(tab.text)
	_observe({"tabs": tabs, "buy_rows": game.market_buy_rows(), "buy_tile_ids": panel._row_buttons.keys()})
	for pair: Array in [[Market.Page.BUY, "goods"], [Market.Page.OVERVIEW, "inspect"]]:
		if await _activate(panel._tabs[pair[0]], "market tab " + pair[1]):
			await _snapshot(pair[1])
	await _activate(panel._tabs[Market.Page.BUY], "return to Buy")
	const DAIRY := 11
	if await _activate(panel._row_buttons.get(DAIRY), "select dairy"):
		var gold := game.balance
		var quantity := game.merchant_stock(DAIRY)
		var price := game.market_price(DAIRY, true)
		var needs_ship := panel._ship_card.visible and not panel._quantity_row.visible and panel._confirm.disabled
		await _snapshot("select_ship", false, {"quantity_hidden": not panel._quantity_row.visible})
		if not await _activate(_named("MarketShip_0"), "select Hermes II"):
			return
		_observe({"ship_required_before_quantity": needs_ship and panel._quantity_row.visible and panel._buy_ship_index() == 0})
		var limit := panel._checkout_limit()
		await _snapshot("quantity")
		_tap(Vector2(PC) * 0.5, MOUSE_BUTTON_RIGHT)
		await _snapshot("quantity_cancel")
		var clean := game.balance == gold and game.merchant_stock(DAIRY) == quantity
		await _activate(panel._tabs[Market.Page.BUY], "reopen buy")
		await _activate(panel._row_buttons.get(DAIRY), "reselect dairy")
		await _activate(_named("MarketShip_0"), "reselect the flagship")
		await _activate(panel._confirm, "submit one dairy")
		_observe({"purchase": {"commodity": "dairy", "unit_price": price,
			"quantity": 1, "limit": limit, "gold_before": gold, "gold_after": game.balance,
			"cargo_delta": game.merchant_stock(DAIRY) - quantity, "cargo_id": DAIRY}, "cancel_unchanged": clean})
		await _snapshot("bought_one")
		await _activate(panel._tabs[Market.Page.SELL], "sell tab")
		await _snapshot("sell")
		_escort(game)
		view._render()
		await _settle()
		panel = view._market_panel
		await _activate(panel._tabs[Market.Page.BUY], "open Buy with an escort")
		await _activate(panel._row_buttons.get(DAIRY), "choose dairy for the second ship")
		if await _activate(_named("MarketShip_1"), "select the staffed escort"):
			var quote := game.trade_quote(DAIRY, true, 1, 1)
			await _snapshot("quantity_escort")
			if await _activate(panel._confirm, "buy one dairy for the escort"):
				_observe({"escort_settled": game.balance == int(quote.cash_after)
					and game.ship_manifest(0).get("11", 0) == 1 and game.ship_manifest(1).get("11", 0) == 1})
				await _snapshot("bought_escort")
	var invest := _find_text(panel, "商业投资")
	if invest != null and not invest.disabled:
		await _activate(invest, "market investment")
		await _snapshot("invest")


func _pier() -> void:
	_note("Native facility dispatch after staging Hermes II with 20 crew and 100 tenths of water and food.")
	var game := _fixture("square")
	await _settle()
	if not _require(await _enter("pier"), "port-office door dispatch"):
		return
	await _finish_motion()
	var counter = view.find_child("SupplyCounter", true, false)
	if not _require(counter != null, "port office mounts the provision counter"):
		return
	await _snapshot("menu", true)
	await _phone("menu")
	_observe({"actions": game.actions(), "food_quote": game.supply_price("food"),
		"water_quote": game.supply_price("water"), "materials_quote": game.supply_price("materials"),
		"ammo_quote": game.supply_price("ammo")})
	for kind in ["water", "food"]:
		var old_gold := game.balance
		var old_supply := game.ship_supply(0, kind)
		counter.quantity.value = 1
		await _snapshot(kind + "_quote")
		if await _activate(counter.get(kind + "_button"), "purchase one barrel of " + kind):
			_observe({kind + "_purchase": {"unit_price": old_gold - game.balance,
				"supply_delta_tenths": game.ship_supply(0, kind) - old_supply}})
			await _snapshot(kind + "_one")
		counter = view.find_child("SupplyCounter", true, false)
		if counter == null:
			break
	if await _activate(_named("MooringTile"), "open Mooring from the Port Office"):
		_require(_popup("MooringPanel"), "Mooring mounts the fleet register")
		await _snapshot("mooring")
		await _close_popups()
	await _capture_mooring(game)
	if not await _activate(_action_button("sail"), "Port Office Sail action"):
		return
	await _snapshot("sail_prompt")
	await _press_key(KEY_I)
	var keyboard := _popup("SailShipInfoPanel")
	if _require(keyboard, "I opens Ship Info from Sail confirmation"):
		await _snapshot("ship_info")
	await _close_popups()
	if await _activate(_named("SailFleetInfoTile"), "open Ship Info from the touch tile"):
		var touch := _popup("SailShipInfoPanel")
		await _snapshot("ship_info_touch")
		await _close_popups()
		_observe({"ship_info_returns_to_confirmation": keyboard and touch and game._departure_confirmation
			and _action_button("confirm_sail") != null and game.location == "pier"})


func _capture_mooring(game: Game) -> void:
	_escort(game)
	if not await _activate(_named("MooringTile"), "inspect mooring with an escort"):
		return
	await _snapshot("mooring_fleet")
	if _require(_click(_named("MoorShip0")), "store the escort at the Port Office"):
		await _snapshot("mooring_stored")
		var saved := view.slots.candidates("auto")
		var restored := Game.new()
		_observe({"mooring_persisted": not saved.is_empty() and restored.restore(saved[0].game)
			and restored.fleet_prizes.is_empty() and restored.moored_ships_at(0).size() == 1
			and restored.moored_ships_at(0)[0].id == "mirror-escort"})
		if _require(_click(_named("UnmoorShip0")), "retrieve the escort from the same port"):
			await _snapshot("mooring_retrieved")
			if _require(_click(_named("MoorShip0")), "leave the escort docked for the single-ship departure fixture"):
				await _settle()
	await _close_popups()


func _other_facilities() -> void:
	_note("Facilities use separate fixtures at the ROM entrance tile. Wake and counter choices use real controls.")
	var game := _fixture("square")
	await _settle()
	if _require(await _enter("inn"), "inn door"):
		await _finish_motion()
		await _snapshot("inn_menu", true)
		var hour := view.find_child("InnWakeHour", true, false) as SpinBox
		if _require(hour != null, "selectable live wake hour"):
			_observe({"inn_default_wake_half_hours": int(hour.value) * 2, "inn_numeric_range": [hour.min_value, hour.max_value]})
			# Exercise the alternate hour and restore the default for the comparable wake measurement.
			hour.value = 22
			await _snapshot("inn_custom_hour")
			hour.value = 8
			if await _activate(_find_text(view._interior, "住宿至次日"), "accept the 08:00 stay"):
				for frame in 720:
					if not is_instance_valid(view._inn_sleep_layer):
						break
					await process_frame
				await _snapshot("inn_0800")
				_observe({"wake_clock": game.seville_tick, "wake_location": game.location})
	_fixture("square")
	await _settle()
	if _require(await _enter("bank"), "bank door"):
		await _finish_motion()
		await _snapshot("bank")
		var counter = view.find_child("BankCounter", true, false)
		if counter != null:
			_observe({"bank_options": counter.OPERATIONS.values()})
			for item in counter.operation.item_count:
				counter.operation.select(item)
				counter.operation.item_selected.emit(item)
				await _snapshot("bank_option_" + str(item))
	_fixture("square")
	await _settle()
	if _require(await _enter("guild"), "guild door"):
		await _snapshot("guild_free_walk")
		var stage := view._live_stage
		if stage != null and stage._actors.has("guild_clerk"):
			_observe({"guild_free_walk": stage.actor_cell("captain"), "guild_auto_walk": stage.is_motion_busy()})
			var sprite: Sprite2D = stage._actors["guild_clerk"].sprite
			_tap(sprite.to_global(sprite.offset + sprite.texture.get_size() * 0.5))
			stage.set_process(false)
			for frame in 240:
				if not is_instance_valid(stage) or not stage.is_walking():
					break
				stage._process(1.0 / 60.0)
			if is_instance_valid(stage):
				stage.set_process(true)
			await _snapshot("guild_root")
			if await _activate(_named("GuildJobsTile"), "Guild opens Job Brokerage"):
				await _snapshot("guild_jobs")
				await _close_popups()
			if await _activate(_named("GuildNationInfoTile"), "Guild opens Nation Info"):
				await _snapshot("guild_nations")
				await _close_popups()
			if await _activate(_named("GuildPortLocationTile"), "Guild opens Port Locations"):
				var search := view.find_child("PortNameSearch", true, false) as LineEdit
				if _require(search != null, "Guild Port Locations offers a live query"):
					search.text = "里斯本"
					search.text_changed.emit(search.text)
				await _snapshot("guild_ports")
				await _close_popups()
	var gates := {}
	for pair: Array in [["day", 18], ["night", 4], ["tick_3", 3], ["tick_5", 5], ["tick_6", 6]]:
		game = _fixture("square", pair[1])
		game.inventory.append("望远镜")
		await _settle()
		await _enter("shop")
		gates[str(pair[1])] = game.location != "square" and is_instance_valid(view._live_stage)
		if gates[str(pair[1])]:
			await _finish_motion()
			await _snapshot("shop_" + pair[0] + "_menu")
		else:
			await _snapshot("shop_" + pair[0])
		if pair[1] == 4 and gates["4"]:
			_observe({"shop_0200_stock": game.actions()})
			if await _activate(_named("ShopBuyTile"), "Item Shop opens the Buy list"):
				await _snapshot("shop_night_list")
				var item := _named("ShopItem_outfit_buy_0")
				if item == null:
					for node: Button in view._port_popup.find_children("*", "Button", true, false):
						if node.name.begins_with("ShopItem_outfit_buy_"):
							item = node
							break
				if await _activate(item, "open the item's specifications"):
					var dialog := view.find_child("ShopItemDetails", true, false) as ConfirmationDialog
					if _require(dialog != null and dialog.visible, "item details window opens before buying"):
						await _snapshot("shop_item", false, {"window_visible": dialog.visible, "title": dialog.title})
						dialog.get_cancel_button().pressed.emit()
						await _settle()
				await _close_popups()
			if await _activate(_named("ShopSellTile"), "Item Shop opens the Sell list"):
				await _snapshot("shop_sell")
				await _close_popups()
	_observe({"shop_gates": gates})


func _at_sea() -> Game:
	var game := _fixture("square")
	await _settle()
	if await _enter("pier"):
		await _finish_motion()
		if await _activate(_action_button("sail"), "open first departure confirmation"):
			var confirm := _action_button("confirm_sail")
			if not _require(is_instance_valid(confirm) and confirm.is_visible_in_tree() and not confirm.disabled, "confirm the first departure"):
				return null
			confirm.pressed.emit()
	if not _require(game.is_at_sea() and is_instance_valid(view.sea), "actual first departure from the Lisbon office"):
		return null
	view.sea.set_physics_process(false)
	view.sea._step_helm(Vector2.ZERO, 1.0 / 60.0)
	await _settle()
	if not _require(not view.sea.dialogue_paused and not _popup("PortDockConfirm"), "departure leaves a free helm"):
		return null
	view._refresh_sailing_status()
	return game


func _sea_menu() -> void:
	_note("Normal Lisbon departure uses the same provisioning as the ROM. Keyboard B and C and controller Start are exercised on the chart.")
	var game := await _at_sea()
	if game == null:
		return
	await _snapshot("chart", true)
	await _phone("chart")
	await _press_key(KEY_B)
	await _snapshot("info_menu")
	await _close_popups()
	await _capture_system_menu()
	game = view.game
	await _press_key(KEY_C)
	var panel := view._sea_commands_panel
	if not _require(is_instance_valid(panel) and view.sea.dialogue_paused, "C reaches the dedicated sea command console"):
		return
	var tiles := {}
	for id: String in panel._tiles:
		tiles[id] = panel._tiles[id].tooltip_text
	await _snapshot("sailing_menu")
	await _phone("sailing_menu")
	var pages: Array[String] = []
	for id: String in panel._tiles:
		if id in ["crew", "officers", "close"]:
			continue
		var tile: Button = panel._tiles[id]
		if tile.is_visible_in_tree() and await _activate(tile, "sea command " + id):
			pages.append(id)
			await _snapshot("sea_" + id)
	_observe({"sea_command_pages": tiles, "action_pages_opened": pages,
		"starting_provisions_tenths": [game.fleet_supply("water"), game.fleet_supply("food")],
		"first_departure_delta_tenths": game.fleet_supply("water") - 100})
	await _press_key(KEY_ESCAPE)
	_observe({"cancel_unpauses_chart": not view.sea.dialogue_paused})
	await _press_key(KEY_C)
	if await _activate(_named("Command_port_travel"), "C > Port Travel"):
		if await _activate(_named("TravelDestination0"), "select Lisbon from the nearby ports"):
			_require(_popup("PortDockConfirm"), "Port Travel opens an actual dock confirmation")
			await _snapshot("travel_dock_prompt")
			await _activate(_named("CancelPortDock"), "cancel the port travel prompt")
	await _close_popups()
	await _capture_sea_contact(game)


func _capture_sea_contact(game: Game) -> void:
	_note("The Signal and Attack target runs stage the helm beside a currently encounterable live fleet to test the menu, independently of the MD fleet schedule.")
	var helm := view.sea
	var world := view._runtime_bridge.sync_from_legacy(game, helm)
	var target := ""
	for id: String in world.ai_fleets:
		var fleet: Dictionary = world.ai_fleets[id]
		if fleet.encounterable and int(fleet.nation) < 6 and game.diplomacy.relation(game.country_id, int(fleet.nation)) > 40:
			helm._ship = Vector2(fleet.position[0], fleet.position[1])
			var scan := view._sea_command_snapshot()
			if scan.fleets.any(func(contact: Dictionary) -> bool: return "greet" in contact.get("actions", [])):
				target = id
				break
	if not _require(not target.is_empty(), "nearby fleet eligible for Signal and Attack"):
		return
	await _press_key(KEY_C)
	var panel := view._sea_commands_panel
	if panel == null:
		_require(false, "C opens the nearby-fleet commands")
		return
	if await _activate(_named("Command_fleets"), "C > fleet negotiation"):
		await _snapshot("negotiate_target")
		if await _activate(_named("InspectFleet"), "inspect the nearby fleet"):
			await _snapshot("negotiate_inspected")
	if await _activate(_named("Command_signal"), "C > Signal"):
		await _snapshot("signal_target")
		if await _activate(_named("SignalFleet"), "hail the selected fleet"):
			await _snapshot("signal_reply")
	if await _activate(_named("Command_attack"), "C > Attack"):
		await _snapshot("attack_target")
		if await _activate(_named("AttackFleet"), "engage the selected fleet"):
			_observe({"contact_fixture": target, "attack_started_battle": is_instance_valid(view._negotiated_battle)})
			await _snapshot("attack_engaged")
	await _settle()
	_observe({"battle_pauses_chart": view.sea.dialogue_paused})


func _point_sea(at: Vector2, direction: Vector2) -> bool:
	return view.sea.restore_ship({"x": at.x, "y": at.y, "dx": direction.x, "dy": direction.y,
		"chart": Sea.CHART_VERSION})


func _bump_seville() -> Control:
	_key(KEY_UP, true)
	for frame in 120:
		if is_instance_valid(view._port_popup):
			break
		view.sea._physics_process(1.0 / 60.0)
	_key(KEY_UP, false)
	await _settle()
	return view.find_child("PortDockConfirm", true, false) as Control


func _seville() -> void:
	_note("Restore at the Guadalquivir mouth, manually steer the live helm through the bend, then deliver real Up and confirm/cancel input.")
	var game := await _at_sea()
	if game == null:
		return
	var sea := view.sea
	const MOUTH := Vector2(130, 376)
	var trace := []
	if _point_sea(MOUTH, Vector2.RIGHT):
		await _snapshot("approach")
		for frame in 800:
			var at := sea.ship_position()
			if at.is_equal_approx(Sea.SEVILLE_ANCHORAGE) or at.x >= Sea.SEVILLE_ANCHORAGE.x:
				break
			var heading := Vector2.RIGHT if at.x < 137.65 or at.y == 374.0 else Vector2(1, -1)
			var delta := 1.0 / 60.0
			sea._step_helm(heading, delta)
			if frame % 12 == 0:
				trace.append(sea.ship_position())
	var berth := sea.ship_position()
	var used_berth := not sea._within_berth(1, Sea.SEVILLE_ANCHORAGE)
	_observe({"river_trace": trace, "position_after_manual_route": berth, "reset_to_berth": false})
	if not _require(not used_berth and not is_instance_valid(view._port_popup), "reach the Seville berth without teleporting"):
		return
	if not _require(is_instance_valid(await _bump_seville()), "Up at Seville opens the live bump prompt"):
		return
	await _snapshot("dock_prompt", true)
	await _phone("dock_prompt")
	_click(_named("CancelPortDock"))
	await _settle()
	var stayed := game.is_at_sea() and not is_instance_valid(view._port_popup)
	await _snapshot("cancel")
	if not _require(is_instance_valid(await _bump_seville()), "renewed bump after cancel"):
		return
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await _settle()
	_observe({"cancel_keeps_at_sea": stayed, "docked_outside_port_office":
		is_instance_valid(view.port_ui) and view.port_ui.player_cell() == game.facility_steps().get(3),
		"destination": game.location, "confirm_key": "Enter"})
	await _snapshot("docked")


func _battle_point(battle: BattleView, cell: Vector2i) -> Vector2:
	return battle._map.get_global_rect().position + battle._project_cell(cell, battle._view_origin, battle._view_scale)


func _combat() -> void:
	_note("A fleet battle starts at the native 15:30 clock with two friendly and five opposing ships. Hulls, range, wind and equipment are controlled fixtures.")
	var game := await _at_sea()
	if game == null:
		return
	var profile := {
		"mode": "fleet", "duel_variant": "generic", "duel_seed": 903,
		"sunset_enabled": true, "start_clock": 31,
		"equipped_weapon": "刺剑",
		"player": {"cell": [6, 3], "name": game.ship_name, "type": "coastal_caravel", "commander": "约翰·法雷尔",
			"hull": 32, "hull_max": 36, "crew": 20, "guns": 8, "ammo": 24},
		"player_escorts": [{"cell": [4, 3], "type": "nao", "name": "圣加布里埃尔号", "commander": "罗科",
			"hull": 54, "hull_max": 60, "crew": 32, "guns": 12, "ammo": 10}],
		"enemy": {"cell": [7, 8], "type": "md_ship_10", "name": "葡萄牙旗舰", "commander": "拉斐尔·塞拉诺",
			"hull": 60, "hull_max": 66, "crew": 80, "guns": 16, "ammo": 30},
		"enemy_escorts": [
			{"cell": [3, 8], "type": "brigantine", "name": "海燕号", "commander": "菲利佩"},
			{"cell": [6, 9], "type": "barcha", "name": "南风号", "commander": "迪奥戈"},
			{"cell": [8, 10], "type": "caravela_latina", "name": "晨星号", "commander": "曼努埃尔"},
			{"cell": [4, 11], "type": "md_ship_06", "name": "信使号", "commander": "安东尼奥"},
		],
	}
	game.sailing_weather.direction = 3
	game.sailing_weather.strength = 5
	game.fleet_battle = Battle.new(profile)
	view._render()
	await _settle()
	if not _require(view.find_child("FleetBattle", true, false) != null, "live tactical view mounts"):
		return
	await _snapshot("battle", true)
	await _phone("battle")
	var before_inspection := game.fleet_battle.save_state()
	if await _activate(_named("InformationTab"), "open tactical Information"):
		await _snapshot("fleet_own")
		if await _activate(_named("EnemyFleetTab"), "switch to opposing fleet"):
			await _snapshot("fleet_enemy")
		await _activate(_named("CloseBattleInfo"), "close fleet inspection")
		_observe({"inspection_preserves_battle": game.fleet_battle.save_state() == before_inspection})
	if await _activate(_named("TacticsTab"), "open tactical orders"):
		await _snapshot("tactics")
	if await _activate(_named("MoveTab"), "open movement destinations"):
		await _snapshot("move")
		var moves := game.fleet_battle.actions().filter(func(action: Dictionary) -> bool: return action.has("cell"))
		var battle := view.find_child("FleetBattle", true, false) as BattleView
		if _require(battle != null and not moves.is_empty(), "fleet flagship has legal move hexes"):
			var move: Dictionary = moves[0]
			_tap(_battle_point(battle, move.cell))
			await _settle()
			_require(game.fleet_battle.snapshot().choose_heading, "clicking a legal hex opens heading selection")
			await _snapshot("heading")
			if await _activate(_named("head_move_north"), "choose north heading"):
				await _snapshot("after_round")

	_note("A second instance moves the opposing flagship into boarding range. Boarding and the captain's duel run from the same saved encounter position.")
	profile.enemy.cell = [7, 3]
	game.fleet_battle = Battle.new(profile)
	view._render()
	await _settle()
	if await _activate(_named("AttackTab"), "open Attack in boarding range"):
		await _snapshot("attack")
		var turn := int(game.fleet_battle.snapshot().turn)
		if await _activate(_named("board_0"), "board the opposing flagship"):
			await _snapshot("boarded")
			var committed: bool = int(game.fleet_battle.snapshot().turn) > turn or not game.fleet_battle.snapshot().result.is_empty()
			_observe({"boarding_committed": _require(committed, "boarding advances the battle")})
	game.fleet_battle = Battle.new(profile)
	view._render()
	await _settle()
	if await _activate(_named("AttackTab"), "reopen Attack for the flagship duel"):
		await _activate(_named("challenge_flagship"), "challenge the opposing captain in boarding range")
	if _require(game.fleet_battle != null and game.fleet_battle._duel != null and _named("Card6") != null,
			"adjacent flagship challenge mounts a playable deck duel"):
		await _snapshot("duel")
		await _phone("duel")
		_observe({"duel_actions": game.fleet_battle.actions()})
		if await _activate(_named("Card6"), "choose a live duel card"):
			await _snapshot("duel_after_card")
			_require(not game.fleet_battle.snapshot().duel.last_exchange.is_empty(), "the selected duel card resolves an exchange")
