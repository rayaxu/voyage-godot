extends "res://tests/pc_asylum_qa.gd"

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://oath"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var church:=_fixture("church")
	church._enrico=false
	church._departed=false
	await _mount(church)
	await _finish_entry()
	await create_timer(0.3).timeout
	_check(_has_text(_view,"约翰","欢迎") and not church._enrico, "first visit to the Lisbon church")
	await _shot("church_first")
	var palace:=foreign_palace()
	await _mount(palace)
	await _finish_entry()
	await create_timer(0.3).timeout
	var list:=_view.md_ui.counter.actions
	var arrangement := list.get_children().map(func(b):return b.text)
	_check(arrangement == ["谒见","亡命","资金援助","船舶援助"],"palace commands")
	_check(not list.get_child(1).disabled and list.get_child(2).disabled and list.get_child(3).disabled,"foreign aid disabled")
	await _shot("palace")
	await _press_pad(JOY_BUTTON_B)
	_check(_button_text(list,"查看各国关系")!=null,"audience retains standing and alliances")
	await _shot("audience")
	await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_B)
	_check(palace.diplomacy.asylum_stage==1,"oath by pad")
	await _shot("palace_oath")
	await _press_pad(JOY_BUTTON_A)
	_check(palace.diplomacy.asylum_stage==0 and palace.country_id==0,"cancel without changing flag")
	palace=foreign_palace()
	palace.court.invitation=0
	await _mount(palace)
	await _finish_entry()
	_check(_view.md_ui.counter.actions.get_child(1).disabled,"summons disables asylum on visible counter")
	var yard:=_fixture(str(Game.TOWN_IDS.find_key(76))+"_room")
	yard.seville_slot=2
	yard._departed=true
	yard.balance=1000
	yard._water_tenths=100
	yard._food_tenths=100
	yard.yard_lesson_seen=true
	await _mount(yard)
	await _finish_entry()
	var stage=_view._live_stage
	var target:=Vector2(_view._interior._counter_cell(stage))
	print("DOOR ",stage.actor_cell("captain")," -> ",target)
	_button(JOY_BUTTON_DPAD_UP,true)
	var until:=Time.get_ticks_msec()+4500
	while stage.actor_cell("captain")!=target and Time.get_ticks_msec()<until:
		await process_frame
	_button(JOY_BUTTON_DPAD_UP,false)
	await _finish_entry()
	for i in 2:
		if _view.md_ui.menu_open:break
		await _press_pad(JOY_BUTTON_B)
		await _finish_entry()
	await _shot("yard")
	if not _check(_view.md_ui.menu_open,"open shipyard from floor"):
		await _finish()
		return
	await _pick("继续")
	await _shot("services")
	await _pick("改造")
	await _pick("船首像")
	await _pick("继续")
	await _pick(yard.ship_name)
	await _pick("继续")
	if not _check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="MDFigurehead","carving choice by pad"):
		await _finish()
		return
	var node:=_view._port_popup.find_child("FigureChoices",true,false)
	_check(node.get_child_count()==8,"eight figureheads")
	_check(_has_text(_view._port_popup,"27/27","20/30","20/80","1000"),"current load and price before installation")
	await _shot("figure")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_B)
	_check(yard.balance==1000 and _has_text(_view,"提督","2000"),"preview only, admiral")
	await _shot("figure_cost")
	await _press_pad(JOY_BUTTON_A)
	_check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="MDFigurehead","cancel resumes figures")
	for i in 3:await _press_pad(JOY_BUTTON_A)
	await _pick("新造船")
	if not _check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="MDHullOffer","new hull offer"):
		await _finish()
		return
	var book=_view._port_popup.find_child("HullRegister",true,false)
	_check(book.page==0,"starts at first hull")
	await _shot("first")
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(book.page==1 and _has_text(book,"阿拉伯单桅帆船","0/35","0/15"),"shoulder opens dhow directly")
	await _shot("dhow")
	await _press_pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(book.page==0,"previous hull")
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _press_pad(JOY_BUTTON_B)
	_check(not is_instance_valid(_view._port_popup) and _view._shipyard_panel._item_id=="md_ship_02" and yard.balance==1000,"transfer to yard editor, no charge")
	await _shot("configure")
	await _finish()

func _pick(caption:String) -> void:
	for i in 12:
		var active=_viewport.gui_get_focus_owner()
		if active is Button and active.text==caption:
			await _press_pad(JOY_BUTTON_B)
			_check(true,"pad "+caption)
			return
		await _press_pad(JOY_BUTTON_DPAD_DOWN)
	_check(false,"cannot reach "+caption)
