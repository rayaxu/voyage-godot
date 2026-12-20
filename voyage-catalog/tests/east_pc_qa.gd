extends SceneTree
const OpeningScene=preload("res://opening.tscn")
var view
func _initialize():
	run.call_deferred()
func settle():
	for n in 4:await process_frame
func key(code:Key):
	for held in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.pressed=held
		root.push_input(e,true)
	await settle()
func run():
	view=OpeningScene.instantiate()
	root.add_child(view)
	current_scene=view
	view.slots.directory="user://md_keys_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	view.music.set_muted(true)
	await settle()
	assert(view.md_ui.enabled)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	assert(view.page=="select" and view.find_child("CaptainFiles",true,false)!=null)
	await key(KEY_DOWN)
	await key(KEY_RIGHT)
	await key(KEY_RIGHT)
	assert(root.gui_get_focus_owner().get_parent().name=="ming")
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	assert(view.game.captain_id=="ming" and view._east_page.index==0)
	await key(KEY_SPACE)
	assert(view._east_page.index==1)
	for i in view._east_page.scene.lines.size()-1:await key(KEY_ENTER)
	assert(not view.game._ship and is_instance_valid(view.port_ui))
	view._act("door_2")
	await settle()
	assert(view._east_page.scene.room=="shipyard")
	for i in view._east_page.scene.lines.size():await key(KEY_ENTER)
	assert(view.game.east.step==1 and view.game._ship and is_instance_valid(view.port_ui))
	await key(KEY_TAB)
	assert(is_instance_valid(view._command_overlay))
	view._close_port_popup()
	for id in ["ming","urano"]:
		view._start_game(id)
		var g=view.game
		if id=="ming":g.receive_longwind()
		g._departed=true
		g.location="street"
		g.east.step=8 if id=="ming" else 11
		g.east.choices="0".repeat(g.east.step)
		view._render()
		await settle()
		# Reach the original survey prompt through all pending personal scenes.
		while view._east_page.scene.has("bond_index"):
			var prelude=view._east_page
			for line in prelude.scene.lines.size()-1:await key(KEY_ENTER)
			assert(prelude.deciding)
			await key(KEY_ENTER)
			for line in prelude.scene.after[0].size()+1:await key(KEY_ENTER)
			assert(prelude!=view._east_page)
		var stage=view._east_page
		for i in stage.scene.lines.size()-1:await key(KEY_ENTER)
		assert(stage.deciding and stage.chosen<0)
		await key(KEY_RIGHT)
		await key(KEY_ENTER)
		assert(stage.chosen==1 and not stage.deciding)
		await key(KEY_SPACE)
		assert(g.east.choices.ends_with("1"))
		print("MD_KEY_SELECT ",id)
	view.music.stop()
	view.queue_free()
	await settle()
	print("EAST_MD_KEYBOARD_OK")
	quit()
