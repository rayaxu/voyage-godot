extends "res://tests/merchant_raids_qa.gd"

const Sea = preload("res://lisbon_sea.gd")
const FRAME := 1.0 / 60.0

func run():
	var game = voyage()
	var sea := Sea.new()
	sea.md_interface = true
	sea.voyage_model = game
	sea.discoveries = game.discoveries
	root.add_child(sea)
	sea.size = Vector2(960, 540)
	sea.set_physics_process(false)
	sea.depart_from("lisbon")
	var moving := 0
	var previous := sea._camera_anchor()
	for direction in [Vector2.LEFT, Vector2.DOWN, Vector2.UP, Vector2(-1, 1), Vector2(1, -1)]:
		for frame in 108:
			sea._step_helm(direction, FRAME)
			var anchor := sea._camera_anchor()
			var shift := sea._longitude_delta(previous, anchor).abs() * Sea.Terrain.TILE_PX
			assert(shift == shift.round() and shift.x <= 1 and shift.y <= 1)
			if shift != Vector2.ZERO:
				moving += 1
			var chart := sea._map_rect()
			var view := sea._visible_chart()
			var pin := sea._project_chart_position(anchor, chart, view)
			var sprite := sea._ship_draw_rect(pin, chart.size / view.size)
			assert(sprite.get_center().distance_to(chart.get_center()) < 0.01)
			previous = anchor
	assert(moving > 50)
	sea.stop_sailing()
	var saved := sea.ship_state()
	var distance := sea.ship_position()
	for frame in 16:
		sea._advance_chart(FRAME)
	assert(sea.ship_state() == saved and sea.ship_position() == distance)
	assert(sea._camera_anchor() == distance.floor())
	sea._chart_anchor = Vector2(2159, 400)
	sea._chart_target = Vector2(1, 400)
	for frame in 16:
		previous = sea._camera_anchor()
		sea._advance_chart(FRAME)
		assert(sea._longitude_delta(previous, sea._camera_anchor()) == Vector2(0.125, 0))
	assert(sea.restore_ship(saved))
	assert(sea._camera_anchor() == distance.floor())
	sea.depart_from("lisbon")
	assert(sea._camera_anchor() == Sea.ANCHORAGE)
	sea.queue_free()
	await process_frame
	print("SEA_CAMERA_OK 540 frames, ", moving, " in motion, stop, wrap, reload, depart")
	quit()
