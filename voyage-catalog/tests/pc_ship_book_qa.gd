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
	_view.slots.directory="user://ship-review"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var art = preload("res://ship_art.gd")
	var tiles = preload("res://md_counter_tiles.gd")
	var pier:=_fixture("pier")
	pier.trade_lesson_seen=true
	pier.sailing_lesson_seen=true
	var model:=Game.FleetYard.Shipyard.native_shipyard_model("md_ship_10")
	pier._append_yard_vessel("qa-escort", "md_ship_10", model.merged({"name":"晨星号"},true))
	pier.fleet_prizes[0].guns=24
	pier._yard_fittings["qa-escort"]={"figure":7, "gun_kind":"culverin"}
	await _mount(pier)
	await _finish_entry()
	_view._show_facility_fleet()
	await _settle()
	var book:=_view._port_popup.find_child("FleetBook",true,false)
	if not _check(is_instance_valid(book),"fleet information in port"):
		await _finish()
		return
	_check(book.compact and book.index==0 and book.title.text==pier.ship_name,"flagship")
	_check(book.picture.texture==tiles.texture("fleet_caravela_latina") and not book.picture.wet.has_area(),"native waterline")
	for tile in ["turn","sail","gunports","sailors","ammo","cargo","water","food","cannon_00","figure_00"]:
		_check(is_instance_valid(book.find_child("Tile_"+tile,true,false)),tile)
	await _shot("empty")
	_check_layout(book)
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(book.index==1 and book.title.text=="晨星号","next")
	_check(book.picture.texture==tiles.texture("fleet_md_ship_10"),"galleon")
	for tile in ["cannon_04","figure_08"]:
		_check(is_instance_valid(book.find_child("Tile_"+tile,true,false)),tile)
	_check(book.find_child("Tile_figure_00",true,false)==null,"old plate gone")
	await _shot("equipped")
	_check_layout(book)
	await _press_pad(JOY_BUTTON_B)
	_check(not book.compact and _has_text(book,"船员","货舱","值守","配给"),"read exact watch and remaining supplies")
	await _shot("detail")
	await _press_pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(book.index==0 and not book.compact,"detail persists")
	await _press_pad(JOY_BUTTON_B)
	_check(book.compact and book.index==0,"return to icons")
	await _press_pad(JOY_BUTTON_A)
	_check(not is_instance_valid(_view._port_popup),"back to pier")
	for id in art.MODELS:
		for yard in [false,true]:
			var texture:Texture2D=art.register_plate(id,yard)
			_check(texture!=null and texture.get_size()==Vector2(64,48), id+" native ship")
	for id in range(1,7):
		_check(tiles.texture("cannon_%02d"%id).get_size()==Vector2(32,32),"gun plate")
	for id in range(1,9):
		_check(tiles.texture("figure_%02d"%id).get_size()==Vector2(32,32),"figurehead")
	var ming:=Game.new()
	ming.start_east("ming",true)
	ming.east.finish(ming,0)
	_check(ming.act("door_2") and ming.east.finish(ming,0) and ming.act("to_street"),"ship delivered")
	await _mount(ming)
	_view._open_sail_ship_info()
	await _settle()
	book=_view._port_popup.find_child("FleetBook",true,false)
	_check(book.compact and book.picture.texture!=null,"regional")
	_check(book.picture.texture==art.plate(ming._fleet_class),"Longwind uses its own illustration")
	await _shot("longwind")
	_check_layout(book)
	await _finish()

func _check_layout(book:Control) -> void:
	var atlas:=book.find_child("MDSeaRegister",true,false) as Control
	if not _check(is_instance_valid(atlas) and atlas.is_visible_in_tree(),"sea header visible"):return
	var canvas:=_viewport.get_visible_rect()
	var art:Rect2=book.picture.get_global_rect()
	var heading:Rect2=atlas.header.get_global_rect()
	var caption:Rect2=atlas.caption.get_global_rect()
	_check(canvas.encloses(art) and canvas.encloses(heading) and canvas.encloses(caption),"hull, sky and name on screen")
	_check(art.position.y>=heading.end.y and art.end.y<=caption.position.y,"waterline and hull clear of text")
	_check(book.nav.get_global_rect().position.y>=caption.end.y and canvas.grow(1).encloses(book.nav.get_global_rect()),"navigation below the sea")
	_check(heading.end.y<=atlas.HORIZON,"readouts in sky")
