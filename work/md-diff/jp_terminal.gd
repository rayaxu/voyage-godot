extends SceneTree

# Launch once per hero with a copy of their last automatic slot in a fresh profile.
const Ending := preload("res://epilogue_view.gd")
const Scene := preload("res://opening.tscn")
const View := preload("res://opening_view.gd")
var view: View

func _initialize() -> void:
	call_deferred("_run")

func _wait() -> void:
	for i in 6: await process_frame

func _click(label: String) -> bool:
	for b:Button in view.find_children("*", "Button", true, false):
		if b.text != label or b.disabled or not b.is_visible_in_tree(): continue
		var point:=b.get_global_transform_with_canvas()*(b.size*0.5)
		for down in [true,false]:
			var mouse:=InputEventMouseButton.new()
			mouse.button_index=MOUSE_BUTTON_LEFT
			mouse.position=point
			mouse.global_position=point
			mouse.pressed=down
			root.push_input(mouse,true)
		await _wait()
		return true
	return false

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or OS.get_environment("APPDATA").replace("\\","/").to_lower()!=args[1].replace("\\","/").to_lower():
		quit(2)
		return
	var captain:=args[0]
	root.size=Vector2i(960,540)
	view=Scene.instantiate()
	root.add_child(view)
	current_scene=view
	await _wait()
	if not await _click("继续自动存档") or view.game==null or view.game.captain_id!=captain or not view.game.has_reached_ending():
		print("FAIL ",captain," load ending ",view.page)
		quit(1)
		return
	for phase in 4:
		var panel:=view._epilogue as Ending
		if not is_instance_valid(panel) or not panel.is_visible_in_tree() or panel.captain!=captain or panel.phase!=phase or panel.picture.texture==null:
			print("FAIL ",captain," phase ",phase)
			quit(1)
			return
		print(captain," phase ",phase," ",panel.picture.texture.resource_path)
		if not await _click("跳至下一幕"):
			print("FAIL ending button")
			quit(1)
			return
	var done:=view.page=="title" and not is_instance_valid(view._epilogue)
	print(captain," ending to title ",done)
	quit(int(not done))
