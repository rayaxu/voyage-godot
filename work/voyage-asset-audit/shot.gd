extends SceneTree
## Boots the real project scene graph offscreen-less (windowed run) and dumps
## PNG screenshots of the title screen plus captain select, so the delivered
## art can be inspected without a human at the keyboard.
##
## run:
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/voyage-asset-audit/shot.gd

const SHOTS := {
	60: "title",
	150: "next",
}

var _frames := 0
var _out_dir := ""


func _initialize() -> void:
	_out_dir = ProjectSettings.globalize_path("res://").path_join("../work/voyage-asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var scene := load("res://opening.tscn")
	if scene == null:
		push_error("opening.tscn missing")
		quit(1)
		return
	root.add_child(scene.instantiate())


func _process(_delta: float) -> bool:
	_frames += 1
	if SHOTS.has(_frames):
		var img := root.get_texture().get_image()
		if img != null and not img.is_empty():
			var path := "%s/%s.png" % [_out_dir, SHOTS[_frames]]
			img.save_png(path)
			print("SHOT ", path, " ", img.get_width(), "x", img.get_height())
	if _frames >= 160:
		quit(0)
		return true
	return false
