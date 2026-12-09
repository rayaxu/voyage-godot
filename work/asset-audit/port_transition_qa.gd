extends SceneTree

## 换页过渡：进出设施时盖一层墨色淡出，同页刷新不闪，且淡层不吃点击。

const Game := preload("res://joao_opening.gd")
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
	game.location = "square"
	game.balance = 5000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	view.game = game
	view.page = "play"
	view._render()
	await process_frame

	check(view._fade != null, "the view owns a transition layer")
	check(view._fade.size.x > 100 and view._fade.size.y > 100,
		"the transition layer covers the screen (%s)" % str(view._fade.size))
	check(view._fade.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"the transition layer lets clicks through")
	check(view._fade.modulate.a < 0.05, "nothing is drawn over the first page (%f)" % view._fade.modulate.a)

	# 进城 → 交易所：应该闪一层墨色
	view._act("market")
	check(game.location == "market", "the market page opened (%s)" % game.location)
	check(view._fade.modulate.a > 0.5, "entering a facility fades in (%f)" % view._fade.modulate.a)

	for i in 30:
		await process_frame
	check(view._fade.modulate.a < 0.1, "the fade clears quickly (%f)" % view._fade.modulate.a)

	# 同页刷新不该再闪
	view._render()
	check(view._fade.modulate.a < 0.1, "re-rendering the same page does not flash again")

	# 回城内也要闪
	view._act("back")
	check(view._fade.modulate.a > 0.5, "leaving the facility fades too (%f)" % view._fade.modulate.a)

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
