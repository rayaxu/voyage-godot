extends "res://tests/gamepad_qa.gd"

func _run()->void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://counter-review"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var tiles:=preload("res://md_counter_tiles.gd")
	for key in ["coins","ingot","bank"]:
		var card:=tiles.texture(key).get_image()
		var valid:=card.get_size()==Vector2i(16,16)
		for corner in [Vector2i(0,0),Vector2i(15,0),Vector2i(0,15),Vector2i(15,15)]:
			valid=valid and card.get_pixelv(corner)==Color("#4144cd")
		for x in 16:
			for y in 16:
				valid=valid and card.get_pixel(x,y).a==1.0
		_check(valid,"blue currency tile "+key)
	_check(tiles.texture("luck").get_image().get_pixel(0,0).a==0,"do not tint other symbols")
	var pier:=_fixture("pier")
	pier.balance=1000
	pier.sailing_lesson_seen=true
	pier.trade_lesson_seen=true
	for pair in [[0,0],[1,0],[4,0],[5,1],[9,1],[10,1],[24,2],[25,3],[254,25],[255,26],[259,26],[289,29],[9995,1000]]:
		for key in ["food","water"]:
			pier._set_ship_supply(0,key,pair[0])
			_check(pier.stock_text(key)==str(pair[1]) and pier.ship_supply(0,key)==pair[0],"%s %d tenths -> %d without mutation"%[key,pair[0],pair[1]])
	pier._water_tenths=pier._minimum_departure_supply()-1
	pier._food_tenths=pier._minimum_departure_supply()
	_check(pier.departure_notice.contains("淡水 1 桶") and not pier.departure_notice.contains("粮食"), "minimum short by a tenth still requires a real bucket")
	var fleet:=_fixture("pier")
	var model:=Game.FleetYard.Shipyard.native_shipyard_model("md_ship_10")
	fleet._append_yard_vessel("qa-other", "md_ship_10",model.merged({"name":"晨星号"},true))
	fleet._set_escort_crew(fleet.fleet_prizes[0],5)
	fleet._set_ship_supply(0,"water",23)
	fleet._set_ship_supply(1,"water",32)
	_check(fleet.stock_text("water",fleet.ALL_SHIPS)=="6" and fleet.stock_text("water",0)=="2" and fleet.stock_text("water",1)=="3", "sum tenths first")
	fleet._set_ship_supply(0,"food",15)
	fleet._set_ship_supply(1,"food",15)
	_check(fleet.stock_text("food",fleet.ALL_SHIPS)=="3" and fleet.stock_text("food",0)=="2" and fleet.stock_text("food",1)=="2", "avoid rounding each vessel before adding")
	pier._water_tenths=289
	pier._food_tenths=259
	var space:=pier.ship_hold_space(0)
	await _mount(pier)
	await _finish_entry()
	_view._show_facility_fleet()
	await _settle()
	var book=_view._port_popup.find_child("FleetBook",true,false)
	var water=book.find_child("Value_water",true,false)
	var food=book.find_child("Value_food",true,false)
	_check(water.text=="29" and food.text=="26","fleet 28.9 / 25.9 -> 29 / 26")
	for key in ["nav_lv","battle_lv","turn","sail","gunports","sailors","cargo","cannon","water","food","ammo"]:
		var tile=book.find_child("Tile_"+key,true,false)
		var plate: Image = tile.texture.get_image()
		_check(plate.get_pixel(0,0).a==0 and tile.get_node_or_null("TilePaper")==null,"no paper backing "+key)
		if key=="sailors":
			_check(plate.get_pixel(5,9)==Color("#eeeeac") and plate.get_pixel(16,12)==Color("#eeeeac"),"both faces keep original skin colour")
			_check(plate.get_pixel(10,1).a==0 and plate.get_pixel(10,10)==Color("#202020"),"clear between the men, original ink")
		if key=="turn":
			_check(plate.get_pixel(10,8).a==0,"hollow turning arrow")
	await _shot("fleet")
	await _press_pad(JOY_BUTTON_B)
	_check(_has_text(book,"库存 29 桶","库存 26 桶"),"detail tab also rounds water / food")
	await _shot("detail")
	await _press_pad(JOY_BUTTON_A)
	_view.md_ui._supplies()
	await _settle()
	await _shot("pier")
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_B)
	var sheet=_view.md_ui.provision
	if not _check(sheet!=null and sheet.buttons.size()>=2,"pier supply menu"):
		await _finish()
		return
	_check(sheet.buttons[0].text=="29" and sheet.buttons[1].text=="26","single ship counter")
	_check(pier._water_tenths==289 and pier._food_tenths==259 and pier.balance==1000 and pier.ship_hold_space(0)==space and pier.discard_limit("food")==25,"all raw counts and limits unchanged")
	await _shot("counter")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_B)
	var n:int=sheet.maximum
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	_check(n>0 and sheet.amount==n and n==space,"left reaches true maximum")
	await _press_pad(JOY_BUTTON_B)
	for i in 16:await process_frame
	_check(pier._food_tenths==259+10*n and sheet.buttons[1].text==str(26+n),"receipt keeps fractional amount")
	_check(pier.ship_hold_space(0)==0 and pier.balance==1000-n*pier.supply_price("food"),"actual capacity and charge on receipt")
	await _shot("receipt")
	await _finish()
