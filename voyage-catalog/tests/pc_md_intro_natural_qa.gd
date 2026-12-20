extends "res://tests/pc_md_title_qa.gd"
## Let the menu play to the end on real process time. The game owns its
## frame clock and is never asked to seek, shorten the film or skip a frame.

func _run() -> void:
	gpu=DisplayServer.get_name()!="headless"
	if not gpu:
		quit(2)
		return
	preload("res://tests/replay_input.gd").isolate_helm()
	_view=OpeningScene.instantiate() as View
	root.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://intro_natural"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	await _settle()
	_view.get_node("VoyageGamepad").circle_accept=true
	await select_mode(2)
	var t0:=Time.get_ticks_msec()
	_view.md_ui.switch(true)
	await _settle()
	var film
	for n in _view._body.find_children("*","TextureRect",true,false):
		if n.get_script()==preload("res://md_intro.gd"):film=n
	check(is_instance_valid(film),"intro exists")
	if not is_instance_valid(film):
		quit(3)
		return
	var dims:={}
	var seen:={}
	var old_tick:=-1
	var old_size:=Vector2.ZERO
	var cnt:=0
	var target:int=film._timeline.size()
	var unique:int=film._frames.size()
	var clock0:float=film._elapsed
	while _view.md_ui.title_step==_view.md_ui.TitleStep.INTRO and Time.get_ticks_msec()-t0<63000:
		if not is_instance_valid(film):break
		if film.texture:
			var p:Vector2=film.texture.get_size()
			var t:int=int(film._elapsed*60.0)
			check(t>=old_tick,"motion only forward")
			old_tick=t
			if p!=old_size:
				_check_art(film,"live"+str(t))
				old_size=p
			seen[film._last]=true
			dims[p]=true
			cnt+=1
		await process_frame
	var elapsed:=Time.get_ticks_msec()-t0
	print("PLAYBACK start ",clock0," duration ",elapsed," ticks ",target," last ",old_tick," samples ",cnt," pictures ",seen.size(),"/",unique," sizes ",dims)
	check(_view.md_ui.title_step==_view.md_ui.TitleStep.PROMPT,"auto return to prompt")
	check(old_tick>=target-6 and old_tick<=target,"last real frame")
	check(elapsed>39000 and elapsed<61000,"one full caption-free intro")
	check(dims.has(Vector2(256,224)) and dims.has(Vector2(320,224)),"both art widths")
	await shoot("natural_prompt")
	await _pad(JOY_BUTTON_START)
	check(_view.md_ui.title_step==_view.md_ui.TitleStep.MENU,"START after intro")
	await _pad(JOY_BUTTON_B)
	check(_view.page=="select","circle after intro")
	var box:=_view.find_child("CaptainFiles",true,false)
	if box==null:
		quit(4)
		return
	var order:=[]
	for key in [-1,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_LEFT]:
		if key!=-1:
			await _pad(key)
			await create_timer(.10).timeout
		var selected:=root.gui_get_focus_owner()
		if selected and box.is_ancestor_of(selected):
			order.append(str(selected.get_parent().name))
	print("INPUT_ROW ",order)
	check(order==["joao","catalina","otto","ernst","urano","ming","ali","pietro"],"eight D-pad positions")
	await _pad(JOY_BUTTON_A)
	await create_timer(.6).timeout
	await _settle()
	check(_view.page=="title","cross returns")
	_view.queue_free()
	await _settle()
	await create_timer(.35).timeout
	print("FINAL_LIVE ",err_count," ",_failures)
	quit(0 if err_count+_failures==0 else 1)
