extends SceneTree

const DuelView = preload("res://joao_duel_view.gd")
var picked: Array[int] = []


func _initialize() -> void:
	call_deferred("_check")


func _check() -> void:
	var view := DuelView.new()
	root.add_child(view)
	view.size = Vector2(904, 424)
	view.selected.connect(func(index: int): picked.append(index))
	var state := {
		"round": 1, "phase": "attack", "joao_score": 100, "antonio_score": 100,
		"cards": [
			{"action": "突刺", "value": 1}, {"action": "劈砍", "value": 5},
			{"action": "劈砍", "value": 7}, {"action": "重击", "value": 8},
			{"action": "突刺", "value": 6}, {"action": "重击", "value": 8},
		],
	}
	view.show_duel(state)
	await process_frame
	await process_frame
	var first := view.find_child("Card1", true, false) as Button
	var last := view.find_child("Card6", true, false) as Button
	assert(first and last)
	assert(first.text == "突刺  1" and last.text == "重击  8")
	assert(first.size.x >= 64 and first.size.y >= 64)
	assert(Rect2(Vector2.ZERO, view.size).encloses(last.get_global_rect()))
	if "--preview" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("../work/joao-duel-view-preview.png")
	last.pressed.emit()
	first.pressed.emit()
	assert(picked == [5])
	state.phase = "defense"
	state.cards[0] = {"action": "招架", "value": 6}
	state.last_exchange = {
		"player_card": {"action": "重击", "value": 8},
		"opponent_card": {"action": "格挡", "value": 4},
		"score_change": 20,
	}
	view.show_duel(state)
	first = view.find_child("Card1", true, false)
	assert(first.text == "招架  6" and first.icon)
	first.pressed.emit()
	assert(picked == [5, 0])
	state.result = "win"
	view.show_duel(state)
	assert(view.find_child("Card1", true, false) == null)
	print("Duel view passed")
	quit()

