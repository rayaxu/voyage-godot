# Short round-trips use the cartridge's actual neutral, helm and confirm frames.
# This replay never writes a clock, a berth, a bank balance or a food count.
var _return_consumed := false
func _try_return(port: int) -> bool:
	var path := OS.get_environment("APPDATA").path_join("return_pad.json")
	if _return_consumed or not FileAccess.file_exists(path): return true
	var pad: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if view.sea._nearby_port()!=port: return true
	_return_consumed = true
	var helm = view.sea
	var origin: int = helm.departure_frame
	var course: Vector2 = {"left":Vector2.LEFT,"right":Vector2.RIGHT,"down":Vector2.DOWN,"up":Vector2.UP}[pad.direction]
	if origin<0 or Engine.get_physics_frames()-origin>int(pad.neutral):
		return _expect(false,"Failed to capture the departure frame")
	while Engine.get_physics_frames()-origin<int(pad.neutral): await process_frame
	print("JP_HELM ",[Engine.get_physics_frames()-origin,view.game.seville_tick,view.game._bank_elapsed_days,helm._ship,helm.md_interface])
	helm.set_gamepad_course(course)
	while Engine.get_physics_frames()-origin<int(pad.release): await process_frame
	helm.set_gamepad_course(Vector2.ZERO)
	while Engine.get_physics_frames()-origin<int(pad.confirm): await process_frame
	var button := view.find_child("ConfirmPortDock",true,false) as Button
	print("JP_RETURN ",[Engine.get_physics_frames()-origin,view.game.seville_tick,view.game._bank_elapsed_days,view.game._water_tenths,view.game._food_tenths])
	print("JP_QUAY ",[Engine.get_physics_frames()-origin,view.game.seville_tick,view.game._bank_elapsed_days,view.game._water_tenths,helm._ship])
	if not _expect(button!=null and button.is_visible_in_tree(),"Approach did not raise port confirmation"): return false
	return await _press(button,"Confirm the recorded return to port")
