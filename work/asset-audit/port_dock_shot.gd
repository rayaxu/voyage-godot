extends SceneTree
## 截一张「交易所页面 + 右下五钮」的图，确认设施页不再丢按钮。
##
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/asset-audit/port_dock_shot.gd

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
	game._set_ship_supply(0, "food", 240)
	game._set_ship_supply(0, "water", 180)
	game.seville_tick = 28
	_view.game = game
	_view.page = "play"
	_view._render()          # 先把 _fade_location 记成 square
	_view._act("market")     # 进城 → 交易所，触发墨色淡出
	_view._sync_facility_dock()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_build()
	if _frames == 4:
		# 停掉淡出补间，把相位固定在 0.55，才好拍到过渡中途的样子。
		for tween in _view.get_tree().get_processed_tweens():
			tween.kill()
		_view._fade.modulate.a = 0.55
	if _frames == 6:
		_save("port_transition_mid.png")
		_view._fade.modulate.a = 0.0
	if _frames == 40:
		_save("port_facility_dock.png")
		quit(0)
		return true
	return false


func _save(name: String) -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		return
	var path := _out + "/" + name
	image.save_png(path)
	print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
