extends SceneTree
## Render the imported touch HUD so its look can be checked inside our project.
##
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/asset-audit/hud_shot.gd

var _frames := 0
var _out := ""


func _initialize() -> void:
	_out = ProjectSettings.globalize_path("res://").path_join("../work/asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out)
	var packed := load("res://hud/scenes/SailingDemo.tscn")
	if packed == null:
		print("HUD scene missing")
		quit(1)
		return
	root.add_child(packed.instantiate())


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 40:
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			var path := _out + "/hud_demo.png"
			image.save_png(path)
			print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
		quit(0)
		return true
	return false
