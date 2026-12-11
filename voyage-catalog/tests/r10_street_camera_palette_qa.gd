extends SceneTree

const Bridge := preload("res://port_ui_bridge.gd")
const Game := preload("res://joao_opening.gd")
const Town := preload("res://port_ui/scenes/port_ui.tscn")
const DATA := "res://data/md_town_palettes.json"
const CAPTURE_DIR := "C:/Users/rayax/.gemini/antigravity/brain/72d0b791-a97c-4ea8-9811-f3f3c389018e"
const TAVERN := Vector2i(27, 19)
const HOURS := {"dawn": 10, "day": 18, "dusk": 34, "night": 42}
const PHASES := {"dawn": 0, "day": 0, "dusk": 1, "night": 2}
const ROOF := Vector2i(27, 15) * 16 + Vector2i(4, 1)
const WINDOW := Vector2i(28, 16) * 16 + Vector2i(3, 0)
const SIGN := Vector2i(28, 17) * 16 + Vector2i(5, 3)
const STREET := Vector2i(25, 19) * 16 + Vector2i(1, 0)
const WATER := Vector2i(31, 25) * 16 + Vector2i(11, 14)
const PROBES := {ROOF: 41, WINDOW: 36, SIGN: 12, STREET: 21, WATER: 22}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		_check(false, "QA timed out")
		_finish()
	)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not _check(data is Dictionary and data.get("version") == 1, "ROM palette catalog loads"):
		_finish()
		return
	var periods := _test_catalog(data)
	var game := Game.new()
	game.location = "street"
	game.seville_tick = 18
	root.size = Vector2i(960, 540)
	var ui := Town.instantiate() as PortUI
	root.add_child(ui)
	ui.bind_live_state(Bridge.live_state(game, TAVERN))
	ui.set_process(false)
	await process_frame
	_test_render_textures(ui, game, periods)
	_test_camera_and_pointer(ui, false)
	root.size = Vector2i(1158, 540)
	await process_frame
	await process_frame
	_test_camera_and_pointer(ui, true)
	if "--capture" in OS.get_cmdline_user_args():
		await _capture(ui, game, periods)
	_finish()


func _check(ok: bool, label: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
	print("PASS  " if ok else "FAIL  ", label)
	return ok


func _finish() -> void:
	print("ASSERTIONS PASSED: %d/%d" % [_checks - _failures, _checks])
	print("FAILURES: %d" % _failures)
	quit(1 if _failures else 0)


func _test_catalog(data: Dictionary) -> Dictionary:
	var source: Dictionary = data["source"]
	var families: Dictionary = data["families"]
	var towns: Dictionary = data["towns"]
	_check(source["rom_crc32"] == "E040F0DA" and source["clock_palette_table"] == "$090EC0"
		and PackedInt32Array(source["slots_by_four_hours"]) == PackedInt32Array([3, 0, 1, 1, 2, 3]),
		"JP MD ROM clock dispatch is preserved")
	_check(towns.size() == 100 and data["index_atlases"].size() == 9 and families.size() == 10,
		"100 towns use nine VDP tilesets and ten ROM palette families")
	for key: String in families:
		var family: Dictionary = families[key]["periods"]
		var distinct := {}
		for period: String in HOURS:
			var bank: Dictionary = family[period]
			var rgb := str(bank["rgb"])
			distinct[rgb] = true
			_check(int(bank["tick"]) == HOURS[period] and int(bank["sample_vblank"]) > 0
				and _matches_cram(str(bank["cram"]), rgb), "%s family %s matches all 64 sampled CRAM words" % [period, key])
			var frames: Array = bank["water_rgb"]
			_check(frames == [rgb.substr(22 * 6, 12), rgb.substr(23 * 6, 6) + rgb.substr(22 * 6, 6)]
				and frames[0] != frames[1], "%s family %s swaps CRAM entries 22 and 23" % [period, key])
		_check(distinct.size() == HOURS.size(), "family %s contains four distinct palettes" % key)
	var cycle: Dictionary = data["water_cycle"]
	_check(PackedInt32Array(cycle["indices"]) == PackedInt32Array([22, 23]) and int(cycle["vblanks_per_frame"]) == 16,
		"water uses the native 16-VBlank cadence")
	var lisbon: Dictionary = families[str(int(towns["lisbon"]["palette_family"]))]["periods"]
	_check(_entry(lisbon["night"], 41) == "2020ac" and _entry(lisbon["night"], 34) == "204441"
		and _entry(lisbon["night"], 12) == "eece8b" and _entry(lisbon["day"], 12) == "eece8b"
		and _entry(lisbon["day"], 41) == "4144ee", "night cools the roof and masonry and keeps the tavern sign gold")
	return lisbon


func _matches_cram(cram_hex: String, rgb_hex: String) -> bool:
	var cram := cram_hex.hex_decode()
	var rgb := rgb_hex.hex_decode()
	if cram.size() != 128 or rgb.size() != 192:
		return false
	var rb := [0, 32, 65, 98, 139, 172, 205, 238]
	var green := [0, 32, 68, 101, 137, 170, 206, 238]
	for i in 64:
		var word := (cram[2 * i] << 8) | cram[2 * i + 1]
		if word & ~0x0eee or rgb[3 * i] != rb[(word >> 1) & 7] \
				or rgb[3 * i + 1] != green[(word >> 5) & 7] or rgb[3 * i + 2] != rb[(word >> 9) & 7]:
			return false
	return true


func _entry(bank: Dictionary, index: int) -> String:
	return str(bank["rgb"]).substr(index * 6, 6)


func _test_render_textures(ui: PortUI, game: Game, periods: Dictionary) -> void:
	_check(ui._md_period_textures.size() == 4, "Lisbon caches four map and foreground texture pairs")
	var maps := {}
	for period: String in HOURS:
		game.seville_tick = HOURS[period]
		var live := Bridge.live_state(game, TAVERN)
		ui.bind_live_state(live)
		_check(live["lighting_period"] == period and int(live["time_phase"]) == PHASES[period],
			"the bridge supplies %s alongside its legacy phase" % period)
		var image := ui._town_map_rect.texture.get_image()
		var overlay := ui._roof_overlay.texture.get_image()
		var pixels_match := true
		for point: Vector2i in PROBES:
			pixels_match = pixels_match and image.get_pixelv(point * 2).to_html(false) == _entry(periods[period], PROBES[point])
		_check(pixels_match and overlay.get_pixelv(ROOF) == image.get_pixelv(ROOF * 2)
			and overlay.get_pixelv(STREET).a == 0.0, "%s recolors the ground and preserves roof priority pixels" % period)
		maps[period] = ui._town_map_rect.texture
	game.seville_tick = 18
	ui.bind_live_state(Bridge.live_state(game, TAVERN))
	_check(ui._town_map_rect.texture == maps["day"] and maps["day"] != maps["dawn"],
		"returning to day reuses the cached texture and dawn has its own texture")
	ui.bind_live_state({"time_phase": 1})
	_check(ui._town_map_rect.texture == maps["dusk"], "legacy clients can still select dusk by time_phase")
	ui.bind_live_state(Bridge.live_state(game, TAVERN))


func _test_camera_and_pointer(ui: PortUI, touch: bool) -> void:
	var label := "1158×540 touch" if touch else "960×540 mouse"
	var viewport := Vector2(1158 if touch else 960, 540)
	var clip := ui._world_clip.get_global_rect()
	var transform := ui._world_root.get_global_transform_with_canvas()
	var inverse := transform.affine_inverse()
	var view := clip.size / ui._world_root.scale / ui.tile_size
	var tile_px := viewport.y / 14.0
	var origin := (inverse * clip.position) / ui.tile_size
	var sprite := ui._player_sprite
	var sprite_center := sprite.size * 0.5
	var player_frame := (sprite.get_global_transform_with_canvas() * sprite_center - clip.position) / clip.size
	var east_origin := ui.map_w - viewport.x / tile_px
	_check(root.get_visible_rect().size == viewport and clip.is_equal_approx(Rect2(Vector2.ZERO, viewport))
		and ui._world_frame.get_global_rect().is_equal_approx(clip)
		and view.is_equal_approx(viewport / tile_px), "%s fills the viewport at 14 tiles high" % label)
	_check(ui.player_cell() == TAVERN and origin.is_equal_approx(Vector2(east_origin, 12))
		and player_frame.is_equal_approx(Vector2((TAVERN.x + 0.5 - east_origin) / view.x, 0.5)),
		"%s centers the captain vertically at the tavern and clamps to the east edge" % label)
	_check(ui._town_map_rect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and ui._roof_overlay.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and ui._actor_layer.get_global_transform_with_canvas().is_equal_approx(transform)
		and ui._roof_overlay.get_global_transform_with_canvas().is_equal_approx(transform)
		and ui._roof_overlay.size.is_equal_approx(ui._town_map_rect.size), "%s shares the crisp map transform with actors and the roof" % label)
	print("Camera %s spans %s tiles at %.3f px/tile. Captain %.1f%% across, %.1f%% down." % [
		label, view, ui.tile_size * ui._world_root.scale.y, player_frame.x * 100.0, player_frame.y * 100.0])

	var goal := Vector2i(8, 20)
	var local := ui._cell_center(goal) - Vector2(15.25, 15.25)
	var screen := transform * local
	_check(screen.x < (viewport.x - 16.0 * tile_px) * 0.5 and (inverse * screen).distance_to(local) < 0.001,
		"%s round-trips a point near two tile edges in the widened view" % label)
	_pointer(screen, touch, true)
	_pointer(screen, touch, false)
	_check(not ui.walk_path.is_empty() and ui.walk_path.back() == ui._cell_center(goal),
		"%s targets the visible street cell %s" % [label, goal])
	ui._cancel_walk_path()
	if touch:
		_pointer(screen, true, true)
		var drag := InputEventScreenDrag.new()
		drag.position = screen + Vector2(24, 0)
		root.push_input(drag, true)
		_check(ui.dpad_vec == Vector2.RIGHT and ui._drag_ring.visible, "touch drag still steers east at street zoom")
		_pointer(drag.position, true, false)

	var edge_x := ui._world_root.position.x
	ui.player_pos = ui._cell_center(Vector2i(16, TAVERN.y))
	ui._update_world_camera(false, 1.0 / 60.0)
	var eased_x := ui._world_root.position.x
	ui._update_world_camera(true)
	ui._update_player_sprite()
	var centered := sprite.get_global_transform_with_canvas() * sprite_center
	_check(edge_x < eased_x and eased_x < ui._world_root.position.x and is_equal_approx(centered.x, clip.get_center().x),
		"%s eases toward the captain and centers horizontally away from map edges" % label)

	ui.player_pos = ui._cell_center(Vector2i.ZERO)
	ui._update_world_camera(true)
	_check(ui._world_root.position.is_zero_approx(), "%s clamps at the north and west edges" % label)
	ui.player_pos = ui._cell_center(Vector2i(31, 31))
	ui._update_world_camera(true)
	_check((ui._world_root.position + ui._world_root.size * ui._world_root.scale).is_equal_approx(clip.size),
		"%s clamps at the south and east edges" % label)
	ui.player_pos = ui._cell_center(TAVERN)
	ui._update_world_camera(true)
	ui._update_player_sprite()


func _pointer(point: Vector2, touch: bool, pressed: bool) -> void:
	if touch:
		var finger := InputEventScreenTouch.new()
		finger.position = point
		finger.pressed = pressed
		root.push_input(finger, true)
	else:
		var button := InputEventMouseButton.new()
		button.position = point
		button.global_position = point
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		root.push_input(button, true)


func _capture(ui: PortUI, game: Game, periods: Dictionary) -> void:
	if not _check(DisplayServer.get_name() != "headless", "GPU capture uses a windowed renderer"):
		return
	var wide_shot := await _read_frame()
	_check(wide_shot != null and wide_shot.get_size() == Vector2i(1158, 540)
		and _frame_edges_match_map(ui, wide_shot, periods["day"]), "1158×540 framebuffer renders the map at both edges")
	root.size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(CAPTURE_DIR)
	for period: String in HOURS:
		game.seville_tick = HOURS[period]
		ui.bind_live_state(Bridge.live_state(game, TAVERN))
		var shot := await _read_frame()
		var path := CAPTURE_DIR.path_join("r10-lisbon-%s-cram.png" % period)
		if not _check(shot != null and shot.get_size() == Vector2i(960, 540) and shot.save_png(path) == OK,
				"saved Lisbon %s GPU capture" % period):
			continue
		_check(_frame_edges_match_map(ui, shot, periods[period]), "%s 960×540 framebuffer renders the map at both edges" % period)
		var valid := true
		for point: Vector2i in [ROOF, WINDOW, SIGN, STREET]:
			valid = valid and _frame_pixel(ui, shot, point) == _entry(periods[period], PROBES[point])
		_check(valid, "%s framebuffer shows the exact roof, window, sign and street colors" % period)
		var observed := {}
		for sample in 12:
			var water := _frame_pixel(ui, shot, WATER) + _frame_pixel(ui, shot, WATER + Vector2i.UP)
			observed[water] = true
			if observed.size() >= 2:
				break
			await create_timer(0.07).timeout
			shot = await _read_frame()
		var expected: Array = periods[period]["water_rgb"]
		_check(observed.size() == 2 and observed.has(expected[0]) and observed.has(expected[1]),
			"%s shoreline shows both ROM water frames on the GPU" % period)


func _read_frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _frame_pixel(ui: PortUI, frame: Image, native_pixel: Vector2i) -> String:
	var point := ui._world_root.get_global_transform_with_canvas() * (Vector2(native_pixel) * 2.0 + Vector2.ONE)
	return frame.get_pixelv(Vector2i(point.floor())).to_html(false)


func _frame_edges_match_map(ui: PortUI, frame: Image, bank: Dictionary) -> bool:
	var texture := ui._town_map_rect.texture.get_image()
	var inverse := ui._town_map_rect.get_global_transform_with_canvas().affine_inverse()
	var bounds := Rect2i(Vector2i.ZERO, texture.get_size())
	var water_colors := [_entry(bank, 22), _entry(bank, 23)]
	for x: int in [0, frame.get_width() - 1]:
		for y: int in [200, 240, 280, 320]:
			var sample := Vector2i((inverse * (Vector2(x, y) + Vector2(0.5, 0.5))).floor())
			if not bounds.has_point(sample):
				return false
			var ground := texture.get_pixelv(sample).to_html(false)
			var pixel := frame.get_pixel(x, y).to_html(false)
			if pixel != ground and not (water_colors.has(ground) and water_colors.has(pixel)):
				return false
	return true
