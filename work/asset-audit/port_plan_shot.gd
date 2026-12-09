extends SceneTree
## Render a port plan so the painted ground + building icons can be checked.
##
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/asset-audit/port_plan_shot.gd

const Plan = preload("res://port_plan.gd")

var _frames := 0
var _out := ""
var _plan: Control


func _initialize() -> void:
	_out = ProjectSettings.globalize_path("res://").path_join("../work/asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out)
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/expansion.json"))
	var entries: Dictionary = raw.get("entries", {})
	var ports: Array = entries.get("ports", [])
	var layout: Dictionary = {}
	var picked := ""
	for port: Dictionary in ports:
		if port.get("layout") is Dictionary and not (port.get("layout") as Dictionary).is_empty():
			layout = port.layout
			picked = str(port.get("id", ""))
			break
	if layout.is_empty():
		print("no port layout found")
		quit(1)
		return
	print("layout from port ", picked)
	_plan = Plan.new()
	_plan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_plan)
	_plan.display(layout)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 20:
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			var path := _out + "/port_plan.png"
			image.save_png(path)
			print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
		quit(0)
		return true
	return false
