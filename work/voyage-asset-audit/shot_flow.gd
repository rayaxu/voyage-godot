extends SceneTree
## Walks the real UI (title -> captain select -> Lisbon opening) and dumps a
## screenshot at each step, so the art/dialogue wiring can be checked without
## a human at the keyboard.
##
## run:
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/voyage-asset-audit/shot_flow.gd

var _frames := 0
var _out_dir := ""
var _view: Node = null


func _initialize() -> void:
	_out_dir = ProjectSettings.globalize_path("res://").path_join("../work/voyage-asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load("res://opening.tscn")
	if packed == null:
		push_error("opening.tscn missing")
		quit(1)
		return
	_view = packed.instantiate()
	root.add_child(_view)


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("SHOT FAILED ", name)
		return
	var path := "%s/%s.png" % [_out_dir, name]
	img.save_png(path)
	print("SHOT ", path)


func _process(_delta: float) -> bool:
	_frames += 1
	match _frames:
		45:
			_shot("01_title")
		80:
			if _view != null and _view.has_method("_navigate"):
				_view._navigate("select")
		120:
			_shot("02_select")
		150:
			if _view != null and _view.has_method("_start_game"):
				_view._start_game("joao")
		230:
			_shot("03_joao_start")
		285:
			_shot("04_joao_start_b")
		320:
			quit(0)
			return true
	return false
