extends SceneTree
## A matching chapter number in a different edition is not a resume point.
const Title = preload("res://opening.tscn")
const Game = preload("res://joao_opening.gd")
const Slots = preload("res://opening_slots.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	var host = Title.instantiate()
	root.add_child(host)
	current_scene = host
	host.music.set_muted(true)
	var base := "user://edition_checks_" + str(OS.get_process_id()) + "_" + str(Time.get_ticks_usec())
	assert(DirAccess.make_dir_recursive_absolute(base) == OK)
	host.slots.directory = base
	await process_frame
	for id in ["ming", "urano"]:
		var g := Game.new()
		g.start_east(id)
		g.generate_new_treasure_layout(1011)
		var fresh: Dictionary = JSON.parse_string(JSON.stringify(g.to_save()))
		assert(Game.new().restore(fresh))
		assert(g.east.finish(g, 0))
		var saved: Dictionary = JSON.parse_string(JSON.stringify(g.to_save()))
		assert(saved.east.edition == Game.East.EDITION)
		assert(Game.new().restore(saved))
		var old: Dictionary = saved.duplicate(true)
		old.east.erase("edition")
		var migrated := Game.new()
		assert(migrated.restore(old))
		assert(migrated.east.step == 1 and not migrated.has_reached_ending())
		assert(migrated.east.save_state().edition == Game.East.EDITION and not old.east.has("edition"))
		assert(not Game.East.incompatible_story("joao", old.east))
		var future: Dictionary = saved.duplicate(true)
		future.east.edition += 1
		assert(not Game.new().restore(future))
		var slot := "manual" if id == "ming" else "auto"
		assert(host.slots.write(slot, fresh, {}))
		assert(host.slots.write(slot, future, {}))
		var top: Dictionary = host.slots.candidates(slot).front()
		var source := base.path_join("joao-%s-%d.json" % [slot, top.bank])
		var digest := FileAccess.get_sha256(source)
		assert(not digest.is_empty())
		var prior = host.game
		host._load_slot(slot)
		assert(host.game == prior and host.notice.contains("另一版剧情"))
		assert(FileAccess.get_sha256(source) == digest)
		assert(host.slots.write(slot, saved, {}))
		assert(FileAccess.get_sha256(source) == digest)
		var archive := base.path_join("other-editions")
		assert(DirAccess.make_dir_recursive_absolute(archive) == OK)
		var keep := archive.path_join(source.get_file().get_basename() + "-" + digest + ".json")
		var collision := FileAccess.open(keep, FileAccess.WRITE)
		collision.store_string("blocked")
		collision.close()
		assert(not host.slots.write(slot, fresh, {}))
		assert(FileAccess.get_sha256(source) == digest)
		assert(DirAccess.rename_absolute(keep, keep + ".fixture") == OK)
		assert(host.slots.write(slot, fresh, {}))
		assert(FileAccess.get_sha256(keep) == digest)
		assert(FileAccess.get_sha256(source) != digest)
		var current: Dictionary = host.slots.candidates(slot).front()
		assert(Game.new().restore(current.game))
		assert(host.slots.write(slot, old, {}))
		host._load_slot(slot)
		assert(host.game != prior and host.game.captain_id == id and host.game.east.step == 1)
		assert(host.game.east.save_state().edition == Game.East.EDITION)
		print("EDITION_BANK ", id, " ", slot, " backup and migration verified")
	host.music.set_muted(false)
	host.music.stop()
	host.music.stream = null
	host.queue_free()
	OS.delay_msec(180)
	for frame in 8:await process_frame
	print("EDITION_GUARD_OK")
	quit()
