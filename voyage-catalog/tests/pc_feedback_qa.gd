extends "res://tests/gamepad_qa.gd"

func _run()->void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://test-compose-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var pad=_view.get_node("VoyageGamepad")
	_check(pad.circle_accept,"east button accepts by default")
	await _press_pad(JOY_BUTTON_START)
	await _press_pad(JOY_BUTTON_START)
	var target:=_button_text(_view._body,"航海资料库")
	_check(is_instance_valid(target),"title catalog button")
	if is_instance_valid(target):
		for i in 3:
			if _viewport.gui_get_focus_owner()==target:break
			await _press_pad(JOY_BUTTON_DPAD_RIGHT)
			if _viewport.gui_get_focus_owner()!=target:await _press_pad(JOY_BUTTON_DPAD_DOWN)
		_check(_viewport.gui_get_focus_owner()==target,"reach catalog from initial focus")
		target.grab_focus()
		await _press_pad(JOY_BUTTON_B)
		_check(_view.page=="catalog","enter with circle")
		var c=pad._catalog()
		if c!=null and is_instance_valid(c._items):
			for i in 7:
				print("CAT ",c._category," ",c._records.size())
				for n in c._records.size():c._show_item(n)
				c._show_item(0)
				_check(c._records.size()>1,"visible records")
				await _press_pad(JOY_BUTTON_DPAD_DOWN)
				_check(c._items.get_selected_items()[0]==1 and c._selected_record.name==c._records[1].name,"single down updates record")
				await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
				_check(c._categories.selected==(i+1)%7,"shoulder immediately switches list")
			await _press_pad(JOY_BUTTON_LEFT_SHOULDER)
			_check(c._category=="ships","left shoulder wraps")
		else:_check(false,"catalog loaded")
		await _press_pad(JOY_BUTTON_A)
		_check(_view.page=="title","cross returns")
	var tavern:=_fixture("port_94_room")
	tavern.seville_slot=1
	await _mount(tavern)
	var room=_view._interior
	var sizes=[room._counter_row.size,room.md_counter_slot.size]
	print("INN enter ",sizes)
	await _finish_entry()
	print("INN menu ",room._counter_row.size,room.md_counter_slot.size)
	_check(sizes==[room._counter_row.size,room.md_counter_slot.size],"same inn stage size")
	var game:=_fixture("port_94_room")
	game.seville_slot=10
	await _mount(game)
	await _finish_entry()
	print("TEMPLE ",game.current_port_id()," ",game.facility_name(10)," ",_view._interior._fac_npc_name.text," ",_view._action_ids())
	_check(game.facility_name(10)=="佛寺" and _view._interior._fac_npc_name.text=="方丈","temple and abbot")
	var worship:=_button_text(_view.md_ui.counter,"上香祈福") if is_instance_valid(_view.md_ui.counter) else null
	_check(is_instance_valid(worship),"pray button")
	if is_instance_valid(worship):
		worship.grab_focus()
		await _press_pad(JOY_BUTTON_B)
		_check(_popup("PrayerReceipt")!=null and game.prayed_this_visit,"visible prayer reply")
		await _press_pad(JOY_BUTTON_A)
		_check(not is_instance_valid(_view._port_popup),"close prayer")
	var all_items:Dictionary={}
	for port in 146:
		for tick in [4,16]:
			for id in Game.Outfitter.stock(port,tick):all_items[id]=true
	for id in all_items:
		var entry:=Game.Outfitter.item(id)
		_check(not str(entry.summary).strip_edges().is_empty() and Game.Outfitter.icon_texture(id)!=null and entry.price>0,"catalogue integrity "+str(entry.name))
	var shop:=_fixture("shop")
	await _mount(shop)
	await _finish_entry()
	var gold:=int(shop.balance)
	var pack=shop.inventory.duplicate(true)
	for md in [true,false]:
		if md:_view.md_ui._shop_stock(true)
		else:_view._open_shop_items(true)
		await _settle()
		var panel=_view._port_popup
		var preview=panel.find_child("ShopPreview",true,false)
		_check(preview!=null and preview.is_visible_in_tree(),"preview shown on opening")
		if preview==null:continue
		var choices=preview.rows.get_children()
		print("BROWSER ",md," ",preview.size," ",preview.rows.size," ",choices.size())
		for n in choices.size():
			var row=choices[n]
			if n>0:await _press_pad(JOY_BUTTON_DPAD_DOWN)
			var item:=Game.Outfitter.item(int(row.get_meta("stock_id")))
			_check(preview.selected==item.id and preview.icon.texture==Game.Outfitter.icon_texture(item.id) and preview.icon.texture!=null and preview.summary.text==item.summary and not preview.summary.text.is_empty() and preview.price.text.contains(str(item.price)),"pad preview "+str(item.name))
			_check(row.size.x>row.get_theme_font("font").get_string_size(row.text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+row.get_node("ItemPrice").get_minimum_size().x+(52 if row.icon else 20),"price clear of name")
		if choices.size()>1:
			var mouse:=InputEventMouseMotion.new()
			mouse.position=choices[0].get_global_rect().get_center()
			mouse.global_position=mouse.position
			_viewport.push_input(mouse,true)
			await _settle()
			_check(preview.selected==choices[0].get_meta("stock_id"),"mouse previews first row")
			_check(choices[0].has_focus() and not choices.back().has_focus(),"mouse preview matches single confirm target")
			mouse=InputEventMouseMotion.new()
			mouse.position=preview.get_global_rect().get_center()
			mouse.global_position=mouse.position
			_viewport.push_input(mouse,true)
			await _settle()
			_check(preview.selected==choices.back().get_meta("stock_id"),"returns to keyboard selection")
			_key(KEY_UP)
			await _settle()
			_check(preview.selected==choices[-2].get_meta("stock_id"),"up arrow changes preview")
		_check(shop.balance==gold and shop.inventory==pack,"browsing free")
		if md:
			await _press_pad(JOY_BUTTON_B)
			_check(_popup("OutfitQuote")!=null,"circle goes to quote")
			await _press_pad(JOY_BUTTON_A)
			_check(_popup("OutfitStock")!=null and shop.balance==gold and shop.inventory==pack,"cross cancels quote")
		_view._close_port_popup()
		await _settle()
	await _mount(_fixture("pier"))
	_view._act("sail")
	await _settle()
	_view._act("confirm_sail")
	await _settle()
	var sea:=_view.sea
	sea.set_physics_process(false)
	_axis(JOY_AXIS_LEFT_X,0.85)
	_axis(JOY_AXIS_LEFT_Y,-0.8)
	_axis(JOY_AXIS_LEFT_Y,0.0)
	_axis(JOY_AXIS_LEFT_X,0.0)
	await _settle()
	_check(sea._gamepad_course==Vector2.ZERO and sea._ordered_course.is_equal_approx(Vector2(1,-1).normalized()),"analog release holds diagonal")
	_button(JOY_BUTTON_DPAD_LEFT,true)
	_button(JOY_BUTTON_DPAD_DOWN,true)
	_button(JOY_BUTTON_DPAD_LEFT,false)
	_button(JOY_BUTTON_DPAD_DOWN,false)
	await _settle()
	_check(sea._ordered_course.is_equal_approx(Vector2(-1,1).normalized()),"D-pad release holds diagonal")
	_button(JOY_BUTTON_DPAD_LEFT,true)
	_button(JOY_BUTTON_DPAD_DOWN,true)
	_button(JOY_BUTTON_DPAD_LEFT,false)
	# Automatic physics is suspended above. Poll the helm once, before
	# the following rendered frame, the same way the sea normally does.
	sea._physics_process(1.0 / 60.0)
	_check(sea._gamepad_course==Vector2.DOWN and sea._ordered_course==Vector2.DOWN,"holding the remaining direction turns on the next physics tick")
	_button(JOY_BUTTON_DPAD_DOWN,false)
	var sites:Array[Dictionary]=[{"name":"泉州","fame":175}]
	_view._report_sea_sightings(sites)
	await _settle()
	await _press_pad(JOY_BUTTON_X)
	await _press_pad(JOY_BUTTON_START)
	_check(_popup("SightingReport")!=null,"commands do not replace a new discovery")
	_view._report_sea_sightings(sites)
	for code in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN]:
		await _press_pad(code)
		_check(_popup("SightingReport")!=null and sea.dialogue_paused,"helm cannot dismiss report")
	await _press_pad(JOY_BUTTON_B)
	_check(_popup("SightingReport")!=null and not sea.has_meta("pending_sightings"),"circle advances to queued report")
	await _press_pad(JOY_BUTTON_B)
	_check(not is_instance_valid(_view._port_popup) and not sea.dialogue_paused,"circle closes report")
	_view._report_sea_sightings(sites)
	await _settle()
	await _press_pad(JOY_BUTTON_A)
	_check(not is_instance_valid(_view._port_popup),"cross closes report")
	_view._open_voyage_log()
	await _settle()
	for i in 5:
		await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
		var strip=_view._port_popup.find_child("ReadingTabs",true,false)
		_check(strip.get_meta("page")==((i+1)%5),"log changes directly")
	_view._close_port_popup()
	_view._open_voyage_chart()
	await _settle()
	var atlas=_view._port_popup.find_child("ChartAtlas",true,false)
	await _press_pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(atlas.layer==5,"atlas shoulder")
	_view._close_port_popup()
	await _finish()
