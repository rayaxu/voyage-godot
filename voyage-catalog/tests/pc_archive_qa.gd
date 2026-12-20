extends SceneTree
const Title=preload("res://opening.tscn")
const Archive=preload("res://captain_archive.gd")
func _initialize():run.call_deferred()
func run():
	var h=Title.instantiate()
	root.add_child(h)
	h.slots.directory="user://slots_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(h.slots.directory)
	await process_frame
	h._archives()
	assert(h._port_popup.name=="ArchiveProfiles")
	Archive.browse(h,"joao")
	for expected in ["ArchiveProfiles",""]:
		var key:=InputEventKey.new()
		key.keycode=KEY_ESCAPE
		key.pressed=true
		root.push_input(key,true)
		key=key.duplicate()
		key.pressed=false
		root.push_input(key,true)
		await process_frame
		if expected.is_empty():assert(not is_instance_valid(h._port_popup))
		else:assert(h._port_popup.name==expected)
	var marks:={}
	for id in h.Profiles.ROWS:
		h._start_game(id)
		await process_frame
		h._open_load_menu()
		Archive.browse(h,id)
		assert(h._port_popup.name=="CaptainArchive")
		for n in range(1,5):
			var key:String=id+"-book"+str(n)
			Archive.confirm(h,id,key)
			h.game.notes.target=n
			Archive.record(h,id,key)
			assert(h.slots.candidates(key).front().game.pilot.mark==n)
		h._close_port_popup()
		h.game.notes.target=5
		assert(h._save("manual"))
		assert(h._autosave())
		h.game.notes.target=6
		assert(h._autosave())
		assert(h.slots.candidates(id+"-auto").size()==2)
		marks[id]=h.game.balance
		var entry:Dictionary=h.slots.candidates(id+"-auto").front().game
		var label:=Archive.description(h.game,entry)
		assert(label.contains(h.game.calendar_text()) and label.contains(str(h.game.balance)))
	for id in marks:
		for suffix in ["auto","manual","book1","book2","book3","book4"]:
			var key:String=id+"-"+suffix
			var a:Array=h.slots.candidates(key)
			assert(not a.is_empty())
			Archive.read(h,key,a[0].bank,a[0].sequence)
			assert(h.game.captain_id==id and h.game.balance==marks[id])
			assert(h.game.notes.target==int(a[0].game.pilot.mark))
			if suffix=="auto":
				Archive.read(h,key,a[1].bank,a[1].sequence)
				assert(h.game.notes.target==5)
			await process_frame
		print("ARCHIVE_OK ",id)
	var other=preload("res://opening_slots.gd").new()
	other.directory=h.slots.directory+"/legacy"
	DirAccess.make_dir_recursive_absolute(other.directory)
	assert(other.write("manual",{"captain_id":"joao","large":"a".repeat(320000)},{}))
	assert(Archive.write(other,"manual",{"captain_id":"ming"},{}))
	assert(other.candidates("joao-manual").front().game.large.length()==320000)
	assert(not other.write("manual",{"large":"z".repeat(1100000)},{}))
	assert(other.candidates("manual").front().game.captain_id=="ming")
	h.queue_free()
	await process_frame
	print("PC_ARCHIVE_OK 8 profiles, 32 journals, 8 historical autosaves, migration, oversize rejection")
	quit()