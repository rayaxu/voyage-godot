extends SceneTree
## Render the wired HUD over the real sea view (not the demo scene), so the
## status bar, wind needle and ship marker can be eyeballed with live values.
##
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/asset-audit/hud_live_shot.gd

const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Bridge := preload("res://hud_bridge.gd")

var _frames := 0
var _out := ""
var _game: Game
var _sea: Sea
var _hud: SailingHUD
var _bridge: Bridge


func _initialize() -> void:
	_out = ProjectSettings.globalize_path("res://").path_join("../work/asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out)


func _build() -> void:
	_game = Game.new()
	_game.location = "sea"
	_game._sailors = 20
	_game._sea_days = 12
	_game._departure_day = 5
	_game.configure_campaign_flagship("coastal_caravel")
	_game._set_ship_supply(0, "food", 240)
	_game._set_ship_supply(0, "water", 180)
	_game.sailing_weather.direction = 2
	_game.sailing_weather.strength = 5

	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(layer)

	_sea = Sea.new()
	_sea.voyage_model = _game
	layer.add_child(_sea)
	_sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_hud = load("res://hud/scenes/SailingHUD.tscn").instantiate() as SailingHUD
	layer.add_child(_hud)

	_bridge = Bridge.new()
	layer.add_child(_bridge)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_build()
	if _frames == 6:
		if not _bridge.bind(_hud, _sea, _game):
			print("bridge failed to bind")
			quit(1)
			return true
		_hud.show_log_message("触控 HUD 已接入：状态栏读的是实况数据", 30.0)
	if _frames == 50:
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			var path := _out + "/hud_live.png"
			image.save_png(path)
			print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
		quit(0)
		return true
	return false
