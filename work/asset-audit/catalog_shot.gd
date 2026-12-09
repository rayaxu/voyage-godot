extends SceneTree
## Screenshot the catalogue's discovery section.
##
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/asset-audit/catalog_shot.gd

const CatalogView = preload("res://catalog_view.gd")

var _frames := 0
var _out := ""
var _view


func _initialize() -> void:
	_out = ProjectSettings.globalize_path("res://").path_join("../work/asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out)
	_view = CatalogView.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_view)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 12:
		# CATEGORIES order: crew, ports, villages, discoveries, equipment, goods, ships
		_view._show_category(3)
		_view._show_item(3)   # skip the three expansion records
	if _frames == 24:
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			var path := _out + "/catalog_discoveries.png"
			image.save_png(path)
			print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
		quit(0)
		return true
	return false
