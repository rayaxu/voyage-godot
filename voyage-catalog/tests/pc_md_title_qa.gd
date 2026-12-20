extends "res://tests/pc_street_contact_qa.gd"
## Verify the four display profiles, title raster and viewport fit.
var gpu:=false
var err_count:=0
var frames_out:=0

func check(condition:bool,label:String)->void:
	if not condition:
		push_error("PIXEL_FAIL "+label)
		err_count+=1

func shoot(tag:String)->void:
	await _settle()
	if not gpu or OS.get_cmdline_user_args().is_empty():return
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	var err:=pic.save_png(OS.get_cmdline_user_args()[0].path_join(tag+".png"))
	check(err==OK,"save "+tag)
	frames_out+=1
	if _view.display_style=="scan":print("GRID ",tag," ",_view._pixels._grid);print("PROTECT ",tag," ",_view._pixels._count," ",_view._pixels._sent.slice(0,_view._pixels._count))

func select_mode(n:int)->void:
	_view._select_display(n)
	await _settle()
	check(_view._pixels.visible==(n>=2),"MD veil "+str(n))
	for mask in get_nodes_in_group("voyage_crt_masks"):
		if _view.is_ancestor_of(mask):
			check(mask.visible==(n==0),"legacy mask "+str(n))
	for art in get_nodes_in_group("voyage_display_art"):
		if _view.is_ancestor_of(art):
			check((art.material==_view._hd_material)==(n==1),"Scale4x material "+str(n))

func _run() -> void:
	gpu=DisplayServer.get_name()!="headless"
	if not gpu:
		print("SKIP requires a rendering device")
		quit(0)
		return
	preload("res://tests/replay_input.gd").isolate_helm()
	_view=OpeningScene.instantiate() as View
	root.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://title25"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	await _settle()
	_view.md_ui.switch(false)
	await _settle()
	await create_timer(.5).timeout
	var art:=_view.find_child("TitleVoyageArt",true,false) as TextureRect
	check(is_instance_valid(art),"mounted title")
	if not art:
		quit(1)
		return
	check(art.is_visible_in_tree(),"visible title")
	for m in [0,1,2,3,0,2]:
		await select_mode(m)
		var tx:=art.get_viewport_transform()*art.get_global_transform()
		var room:=Rect2(tx.origin,tx.get_scale()*art.size)
		var box:=Rect2()
		if art.has_method(&"_fit"):
			box=art.call("_fit")
			box=Rect2(tx*box.position,tx.get_scale()*box.size)
			if m>=2:
				check(art.texture==null,"MD draw")
				var k:=box.size/Vector2(236,199)
				check(k.x>=1 and absf(k.y-k.x)<.001 and absf(k.x-roundf(k.x))<.001,"square pixels")
				check(room.grow(.55).encloses(box),"uncropped title")
				if m==3:check(absf(_view._pixels._grid.x-k.x)<.001,"title scan pitch")
			else:
				check(art.texture!=null,"classic modes keep full art")
		print("TITLE ",m," room ",room," frame ",box," scale ",tx.get_scale())
		await shoot("title_"+str(m))
	await _controller()
	_view.queue_free()
	await _settle()
	await create_timer(.32).timeout
	print("FINAL_TITLE ",err_count," ",_failures)
	quit(0 if err_count+_failures==0 else 1)

func _pad(code:JoyButton)->void:
	for held in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=7
		e.button_index=code
		e.pressed=held
		root.push_input(e,true)
	await _settle()

func _check_art(layer:TextureRect,tag:String)->void:
	var tx:=layer.get_viewport_transform()*layer.get_global_transform()
	var tex:=layer.texture.get_size()
	var real:=tx.get_scale()*layer.size
	var k:=real/tex
	var origin:=tx.origin
	print("ART ",tag," texture ",tex," top ",origin," actual ",real," px ",k)
	if is_instance_valid(_view.find_child("MDOpeningStage",true,false)):
		check(k.x>=.999 and absf(k.x-roundf(k.x))<.001 and absf(k.y-k.x)<.001,"integer grid "+tag)
		check(origin.distance_to(origin.round())<.002,"integer corner "+tag)
		var bounds:=Rect2(Vector2.ZERO,Vector2(root.get_texture().get_size()))
		check(bounds.grow(.51).encloses(Rect2(origin,real)),"on screen "+tag)

func _controller()->void:
	await select_mode(2)
	var pad=_view.get_node("VoyageGamepad")
	pad.circle_accept=true
	_view.md_ui.switch(true)
	await _settle()
	var film:TextureRect
	for n in _view._body.find_children("*","TextureRect",true,false):
		if n.get_script()==preload("res://md_intro.gd"):film=n
	check(film!=null,"intro on MD mode")
	if not film:return
	film.set_process(false)
	for tick in [0,10,60,117,505,1260,2050]:
		film._elapsed=(float(tick)+.2)/60.0
		film._process(0)
		await _settle()
		_check_art(film,"intro"+str(tick))
		if tick in [117,505,2050]:await shoot("intro"+str(tick))
	await _pad(JOY_BUTTON_START)
	check(_view.md_ui.title_step==_view.md_ui.TitleStep.PROMPT,"Start skips")
	await shoot("prompt")
	await _pad(JOY_BUTTON_START)
	check(_view.md_ui.title_step==_view.md_ui.TitleStep.MENU,"Start menu")
	await shoot("menu")
	for art in _view._body.find_children("*","TextureRect",true,false):
		if art.texture and art.texture.get_width()==224:_check_art(art,"logo")
	await _pad(JOY_BUTTON_B)
	check(_view.page=="select","circle opens cards")
	var box:=_view.find_child("CaptainFiles",true,false)
	check(box!=null,"eight cards")
	if box==null:return
	await _settle()
	var under=box.get_parent().get_child(0)
	_check_art(under,"ship")
	var order:Array=[]
	for slot in box.get_children():
		var b=slot.get_child(0)
		check(b is Button,"select key")
		var ill:TextureRect=b.get_child(0)
		_check_art(ill,str(slot.name))
		order.append(str(slot.name))
		b.grab_focus()
		await _settle()
		var count:=0
		for sibling in box.get_children():
			if sibling.get_child(0).get_child(0).material==null:count+=1
		check(count==1 and ill.material==null,"focus "+str(slot.name))
		await shoot("select_"+str(slot.name))
	check(order.size()==8,"eight choices")
	await select_mode(3)
	await shoot("scan_cards")
	await select_mode(1)
	await shoot("classic_cards")
	await select_mode(2)
	if is_instance_valid(_view.find_child("MDOpeningStage",true,false)):
		for slot in box.get_children():
			var art=slot.get_child(0).get_child(0)
			check(art.texture.get_width()==40,"restored "+str(slot.name))
	await _pad(JOY_BUTTON_A)
	await create_timer(.52).timeout
	await _settle()
	check(_view.page=="title","cross returns to title")
	print("CARD_ROW ",order," page ",_view.page)
