extends SceneTree
## 截一张「对白总检」页面的图：真实对话框里看译文、立绘、段名。

const Game := preload("res://joao_opening.gd")
const VIEW := preload("res://opening.tscn")

var _frames := 0
var _out := ""
var _view: Control


func _initialize() -> void:
	_out = ProjectSettings.globalize_path("res://").path_join("../work/asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out)


func _build() -> void:
	_view = VIEW.instantiate()
	root.add_child(_view)
	var game := Game.new()
	game.location = "square"
	game.balance = 12480
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	_view.game = game
	_view.page = "play"
	_view.open_story_preview("otto")
	_view._story_preview_step(5)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_build()
	if _frames == 40:
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			var path := _out + "/story_preview.png"
			image.save_png(path)
			print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
		quit(0)
		return true
	return false
