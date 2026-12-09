extends SceneTree
## Render the port UI inside this project with live game data: midday, then the
## 02:00 treasure night driven by the voyage clock (seville_tick = 4).
##
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/asset-audit/port_ui_shot.gd

const Game := preload("res://joao_opening.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const PORT_UI := preload("res://port_ui/scenes/port_ui.tscn")

var _frames := 0
var _out := ""
var _game: Game
var _ui: Control


func _initialize() -> void:
	_out = ProjectSettings.globalize_path("res://").path_join("../work/asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out)


func _build() -> void:
	_game = Game.new()
	_game.location = "square"
	_game.balance = 12480
	_game._sailors = 20
	_game.configure_campaign_flagship("coastal_caravel")
	_game._set_ship_supply(0, "food", 240)
	_game._set_ship_supply(0, "water", 180)
	_game.seville_tick = 28  # 14:00
	# 让状态栏的「当前在忙什么」有东西可显示（公会委托进行中）。
	_game.collector_contract = true
	_ui = PORT_UI.instantiate()
	root.add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.bind_live_state(Bridge.live_state(_game))


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_build()
	if _frames == 30:
		_save("port_ui_day.png")
	if _frames == 34:
		_game.seville_tick = 4  # 02:00
		_ui.bind_live_state(Bridge.live_state(_game))
	if _frames == 60:
		_save("port_ui_night.png")
	if _frames == 64:
		_ui.queue_free()
		_ui = null
		_game.location = "seville"
		_game.seville_tick = 28
		_ui = PORT_UI.instantiate()
		root.add_child(_ui)
		_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_ui.bind_live_state(Bridge.live_state(_game))
	if _frames == 90:
		_save("port_ui_seville.png")
	if _frames == 94:
		# 全域拖拽转向：按住并往上拉，截下方向指示环。
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = Vector2(520, 330)
		_ui._on_world_tap(press)
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(570, 250)
		_ui._on_world_tap(motion)
	if _frames == 104:
		_save("port_ui_drag.png")
		quit(0)
		return true
	return false


func _save(name: String) -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		print("no image for ", name)
		return
	var path := _out + "/" + name
	image.save_png(path)
	print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
