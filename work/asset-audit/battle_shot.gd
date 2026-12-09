extends SceneTree
## Render a fleet battle, fire one broadside, and capture the effect frame.
##
##   godot --path voyage-catalog --audio-driver Dummy \
##         --script ../work/asset-audit/battle_shot.gd

const Battle = preload("res://naval_battle.gd")
const View = preload("res://naval_battle_view.gd")

var _frames := 0
var _out := ""
var _battle


func _initialize() -> void:
	_out = ProjectSettings.globalize_path("res://").path_join("../work/asset-audit/shots")
	DirAccess.make_dir_recursive_absolute(_out)
	var profile := {
		"mode": "fleet",
		"player": {"type": "md_ship_10", "crew": 120, "hull": 100, "guns": 40, "ammo": 30},
		"player_escorts": [
			{"type": "caravela_latina", "crew": 40, "hull": 40, "guns": 10, "ammo": 10},
			{"type": "nao", "crew": 80, "hull": 60, "guns": 20, "ammo": 20},
		],
		"enemy": {"type": "md_ship_20", "name": "威尼斯舰队", "crew": 200, "hull": 90, "guns": 40, "ammo": 40},
		"enemy_escorts": [
			{"type": "flanders_galley", "crew": 100, "hull": 70, "guns": 30, "ammo": 30},
			{"type": "md_ship_23", "crew": 100, "hull": 60, "guns": 20, "ammo": 20},
			{"type": "barcha", "crew": 20, "hull": 24, "guns": 5, "ammo": 5},
		],
		"objective": "flagship",
	}
	_battle = Battle.new(profile)
	var view = View.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(view)
	view.show_battle(_battle, false, "joao")
	view.set_sea_state("wave")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 6:
		_battle._fire(_battle._player, _battle._enemy)
	if _frames == 11:
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			var path := _out + "/battle_fx.png"
			image.save_png(path)
			print("SHOT ", path, " ", image.get_width(), "x", image.get_height())
	if _frames >= 30:
		quit(0)
		return true
	return false
