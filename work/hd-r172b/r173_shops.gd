extends SceneTree
const Game=preload("res://joao_opening.gd")
const Opening=preload("res://opening.tscn")
const Art=preload("res://hd/bank.gd")
const Rules=preload("res://voyage_rules.gd")
var host
var errors=0
var checked=0
func verify(ok,msg):
	checked+=1
	if not ok:
		errors+=1
		if errors<8:print("FAIL ",msg)
func _initialize():
	root.position=Vector2i(-24100,-22000)
	Input.set_meta("voyage_replay",true)
	run.call_deferred()
func wait_for(n=3):
	for k in n:await process_frame
func snap(label):
	await wait_for(5)
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var img=root.get_texture().get_image()
		verify(img!=null and img.save_png(OS.get_cmdline_user_args()[0]+"/screens/"+label+".png")==OK,"screenshot "+label)
		img.resize(960,540,Image.INTERPOLATE_NEAREST)
		img.save_png(OS.get_cmdline_user_args()[0]+"/screens/sm_"+label+".png")
func keytap(code):
	var key=InputEventKey.new()
	key.keycode=code
	key.pressed=true
	root.push_input(key,true)
	key.pressed=false
	root.push_input(key,true)
	await wait_for()

const Layout=preload("res://voyage_layout.gd")
var route
func input_key(code,pressed,echo=false):
	var e=InputEventKey.new()
	e.pressed=pressed
	e.keycode=code
	e.physical_keycode=code
	e.echo=echo
	if code>=32 and code<=126:e.unicode=code
	root.push_input(e,true)
func joy(code,pressed):
	var e=InputEventJoypadButton.new()
	e.device=1234
	e.pressed=pressed
	e.button_index=code
	root.push_input(e,true)
func tap(code):
	joy(code,true)
	joy(code,false)
	await wait_for()
func axis(code,val):
	var e=InputEventJoypadMotion.new()
	e.device=1234
	e.axis=code
	e.axis_value=val
	root.push_input(e,true)
func point(pt,idx=MOUSE_BUTTON_LEFT):
	var motion=InputEventMouseMotion.new()
	motion.position=pt
	motion.global_position=pt
	root.push_input(motion,true)
	await wait_for(2)
	for on in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=pt
		e.global_position=pt
		e.pressed=on
		e.button_index=idx
		e.button_mask=idx if on else 0
		root.push_input(e,true)
		await wait_for(2)
func click(b):
	await point(b.get_global_rect().get_center())
func start():
	verify("isolation" in ProjectSettings.globalize_path("user://"),"isolated config")
	if errors:quit(1);return
	host=Opening.instantiate()
	host.display_style="native"
	root.add_child(host)
	host.slots.directory="user://test"
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	host.music.set_sfx_muted(true)
	host.md_ui.switch(true)
	Art.on=true
	await wait_for(5)
	host.page="title"
	route=host.get_node_or_null("VoyageKeys")
	verify(route!=null and Layout.router(host)==route,"router loaded")
func focus():
	var b=root.gui_get_focus_owner()
	return str(b.name) if b else "none"
func finish():
	if is_instance_valid(route.sheet):route.sheet.detach()
	host.queue_free()
	await wait_for(10)
	print("KEYS_RESULT ",checked," checks ",errors," failures")
	quit(1 if errors else 0)
func sample(no=1):
	var src=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]+"/samples/joao-ming-book"+str(no)+"-0.json"))
	var g=Game.new()
	verify(g.restore(src.game),"load")
	return g
func reloaded(g):
	var dest=Game.new()
	verify(dest.restore(JSON.parse_string(JSON.stringify(g.to_save()))),"reloaded")
	return dest
const Duel=preload("res://merchant_showdown.gd")
func prepare(g,local=true):
	var b=g.merchant_board
	var port=g.current_port_id()
	var z=b.region(port)
	g.location="port_"+str(port)+"_room"
	g.seville_slot=6
	g.seville_tick=24
	var id=""
	for rival in b.entrants(z):
		if not Duel.here(b,z,rival):continue
		b.introduce(rival,port)
		if id.is_empty() or Duel.strength(b,rival)>Duel.strength(b,id):id=rival
	if local:
		b.record_sale(port,"self",2500000)
		b.close_sales_month()
	verify(g._can_use_merchant_counter(6),"guild room")
	return id
func find_it(n):
	return host._port_popup.find_child(n,true,false) if is_instance_valid(host._port_popup) else null
func boat(g,n=0):
	var model=g._flagship_class()
	var vessel={"id":"tester"+str(n),"name":["临海","望潮","双桅","鲲鹏","白鹭","海燕","远志","福星","久安"][n%9],"type":g._fleet_class,"cell":[0,0],"hull":g._flagship_hull(),"hull_max":g._flagship_hull_max(),"movement":int(model.movement),"guns":0,"gun_kind":g._installed_gun_kind({"id":"flagship"}),"ammo":0,"crew_max":int(model.crew),"cargo":{},"food_tenths":0,"water_tenths":0,"materials_tenths":0}
	g._set_escort_crew(vessel,12)
	g.fleet_prizes.append(vessel)
	g._yard_fittings[vessel.id]={"layout":{"hold":150,"crew":30,"gunports":0}}
func hire(g,n=3):
	var all=g.recruit_roster._catalog.keys()
	for k in range(0,n):
		g.recruit_roster.hire(g.recruit_roster._details(all[k]))
func openroom(g):
	prepare(g,false)
	host.game=g
	host.page="play"
	host._render()
	await wait_for(12)
func multi(g):
	var b=g.merchant_board
	var m=g.trade_convoys
	for i in 3:
		var sid="tester"+str(i)
		var pool=m.candidate_officers(g,sid)
		verify(pool.size()>=1,"free officers")
		if pool.is_empty():return
		var er=m.station(g,sid,pool[0].id,5000,"tester4" if i==0 else "",i==0,"profit" if i==0 else "auto")
		verify(er.is_empty(),"station "+er)
		if not er.is_empty():return
	var o=m._find("tester0")
	g._advance_bank_calendar(50)
	print("commission ",o.state," ",o.branch.years," ",o.event," ",o.payout," ",o.net)
	m.recall(g,"tester1")
	var t=m._find("tester2")
	t.last_loss="船身受损，损失货物 3 箱。"

func labels():
	var ls=PackedStringArray()
	for c in host._port_popup.find_children("*","Control",true,false):
		if c is Label or c is Button:ls.append(c.text)
	return " | ".join(ls)

func mode():
	var args=OS.get_cmdline_user_args()
	return args[1] if args.size()>1 else "check_"
func art():
	return not mode().contains("pixel")
func panel():
	return find_it("TradeConvoyLedger")
func start_case():
	await start()
	Art.on=art()
	await wait_for(4)
func sheet(which):
	var popup=host._port_popup
	if not is_instance_valid(popup):
		verify(false,"no popup expected "+which)
		return false
	verify(popup.name==which,"expected "+which+" visible "+str(popup.name))
	var paper=popup.get_child(0).get_child(0)
	var box=paper.get_global_rect()
	var vp=host.get_viewport_rect()
	verify(vp.grow(2).encloses(box),"paper outside "+which+" "+str(box)+" vs "+str(vp))
	if is_instance_valid(host._interior):
		verify(popup.color==Color.BLACK,"background "+which+" "+str(popup.color))
	verify(root.gui_get_focus_owner()!=null and popup.is_ancestor_of(root.gui_get_focus_owner()),"focus outside "+which)
	var scrollbar=find_it("JournalScroll")
	if scrollbar!=null:
		var bar=scrollbar.get_v_scroll_bar()
		var pages=bar.max_value>bar.page+0.5
		verify(pages==find_it("PageHint").visible,"page hint mismatch "+which)
	return popup.name==which
func reveal(tag):
	await wait_for(4)
	if is_instance_valid(host._port_popup):
		sheet(str(host._port_popup.name))
	await snap(mode()+tag)
func ok_press():
	input_key(KEY_ENTER,true)
	await wait_for(2)
	input_key(KEY_ENTER,false)
	await wait_for(5)
func do_click(id):
	var ref=find_it(id)
	if ref==null or not ref.is_visible_in_tree() or ref.disabled:
		verify(false,"cannot click "+id+" at "+focus())
		return false
	await click(ref)
	await wait_for(4)
	return true
func print_focus(label=""):
	print(label, " ",str(host._port_popup.name) if is_instance_valid(host._port_popup) else "none"," focus ",focus())
func check_tab(page):
	var tabs=find_it("ReadingTabs")
	verify(tabs!=null and tabs.get_meta("page")==page,"page "+str(page))

func in_shop(g,slot):
	host._close_port_popup()
	g.seville_slot=slot
	g.seville_tick=18
	host._render()
	await wait_for(10)
func run():
	await start_case()
	var g=sample()
	g.balance=120500
	await openroom(g)
	for i in 3:boat(g,i)
	var ui=host.md_ui
	await in_shop(g,8)
	verify(g.at_bank() and g.bank_limit("deposit")>0,"bank ready")
	var money=g.balance
	var account=g.bank_account
	if g.at_bank() and g.bank_limit("deposit")>0:
		ui.bank.open(host,"deposit")
		await reveal("bank")
		verify(not labels().contains("左右选位") and ui.bank.digits.tooltip_text.contains("选位"),"bank hint")
		await tap(JOY_BUTTON_DPAD_LEFT)
		await wait_for()
		verify(ui.bank.amount==g.bank_limit("deposit"),"bank total")
		await tap(JOY_BUTTON_B)
		await wait_for()
		sheet("MDBankCheck")
		await reveal("check")
		await tap(JOY_BUTTON_A)
		await create_timer(0.4).timeout
		await wait_for(5)
		sheet("MDBankAmount")
		await keytap(KEY_ESCAPE)
		await wait_for(4)
		verify(not is_instance_valid(host._port_popup) and g.balance==money and g.bank_account==account,"bank cancel")
	await in_shop(g,1)
	print("hire limit ",g.hire_limit(0)," price ",g.hire_price()," slot ",g._open_facility_slot()," loc ",g.location)
	verify(g.hire_price()>0 and g.hire_limit(0)>0,"tavern")
	if g.hire_limit(0)>0:
		ui._hire_start()
		await reveal("hire")
		await tap(JOY_BUTTON_B)
		await wait_for(5)
		sheet("MDHireAmount")
		if ui._hire_editor:
			verify(ui._hire_editor.tooltip_text.contains("选位"),"hire tip")
			for step in str(g.hire_limit(0)).length():await tap(JOY_BUTTON_DPAD_LEFT)
			verify(ui._hire_count==g.hire_limit(0),"max hire")
			await reveal("hireall")
			await tap(JOY_BUTTON_B)
			await wait_for(5)
			sheet("MDHireQuote")
			await reveal("hireq")
			await tap(JOY_BUTTON_A)
			await create_timer(0.4).timeout
			await wait_for(6)
			sheet("MDHireAmount")
			verify(g.balance==money,"cancel funds")
	ui._ration_start()
	await wait_for(7)
	verify(ui._ration_editor.tooltip_text.contains("选位"),"ration tip")
	await tap(JOY_BUTTON_DPAD_LEFT)
	await wait_for()
	verify(ui._ration_pick[0]==100,"water all")
	await tap(JOY_BUTTON_B)
	await wait_for(5)
	await tap(JOY_BUTTON_DPAD_LEFT)
	await reveal("rations")
	await tap(JOY_BUTTON_B)
	await wait_for(5)
	verify(ui._ration_pick[0]==100 and ui._ration_pick[1]==100,"food all")
	await reveal("rationconfirm")
	g.raid_food=24
	ui.raid_amount(0)
	await reveal("raid")
	verify(ui._raid_editor.tooltip_text.contains("选位"),"raid tip")
	host._close_port_popup()
	await finish()
