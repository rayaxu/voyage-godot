extends SceneTree
## 截一张图：奥托开篇第 6 页（消息 0005）在真实对话界面里的样子。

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
	game.captain_id = "otto"
	game.location = "palace"
	game.balance = 8000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game.otto.scene = "commission"
	game.otto.page = 5
	_view.game = game
	_view.page = "play"
	_view._render()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_build()
	if _frames == 40:
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			var path := _out + "/otto_opening_0005.png"
			image.save_png(path)
			print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
		quit(0)
		return true
	return false
