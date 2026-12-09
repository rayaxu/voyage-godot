extends SceneTree

## 设施页也要保留右下五钮：进城用的那排键，进了交易所/道具店不该消失。

const Game := preload("res://joao_opening.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const VIEW := preload("res://opening.tscn")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func _initialize() -> void:
	_run()


func _run() -> void:
	var view: Control = VIEW.instantiate()
	root.add_child(view)
	await process_frame

	var game := Game.new()
	game.location = "market"
	game.balance = 5000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	view.game = game

	view._sync_facility_dock()
	await process_frame
	check(is_instance_valid(view._facility_dock), "facility page gets the five-button dock")
	check(view._facility_dock.button_count() == 5,
		"dock keeps five buttons on the market page (%d)" % view._facility_dock.button_count())

	# 回城内
	view._facility_dock.command.emit("context")
	await process_frame
	check(game.location == "square", "the back key returns to the town (%s)" % game.location)

	# 非设施页（城内）不该挂 dock —— 城里已经有港口 UI 的 5 钮
	view._sync_facility_dock()
	check(not is_instance_valid(view._facility_dock), "the town page does not double-mount the dock")

	# 船队键：从设施页回到城内再进码头
	game.location = "market"
	view._sync_facility_dock()
	await process_frame
	if is_instance_valid(view._facility_dock):
		view._facility_dock.command.emit("fleet")
		await process_frame
		check(game.location == "pier", "the fleet key walks through to the pier (%s)" % game.location)

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
