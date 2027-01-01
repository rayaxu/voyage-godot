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
func run():
	await start_case()
	var g=sample()
	g.balance=500000
	await openroom(g)
	var m=g.trade_convoys
	for i in 6:boat(g,i)
	hire(g,6)
	multi(g)
	var before=JSON.stringify(g.to_save())
	var cash=g.balance
	var orig=m.snapshot()
	var total=0
	for item in orig:total+=item.payout
	print("teams ",orig.map(func(item):return str([item.ship.name,item.officer,item.state,item.payout,item.branch.policy])))
	host._open_trade_convoys()
	await reveal("list")
	verify(panel()!=null and panel()._mode=="list" and focus()=="ConvoyRow1","list "+focus())
	verify(find_it("ConvoyTotal").text.contains(str(total)),"sum")
	verify(not labels().contains("地区贡献") and not labels().contains("领队能力"),"no scores")
	await tap(JOY_BUTTON_DPAD_DOWN)
	verify(focus()=="ConvoyRow2","pad down "+focus())
	await tap(JOY_BUTTON_B)
	await reveal("second")
	verify(labels().contains("望潮") and panel()._mode=="detail","2nd team")
	await tap(JOY_BUTTON_A)
	verify(focus()=="ConvoyRow2","return focus "+focus())
	await keytap(KEY_UP)
	verify(focus()=="ConvoyRow1","key row1 "+focus())
	await ok_press()
	await reveal("first")
	verify(panel()._mode=="detail" and labels().contains("白鹭"),"guard visible")
	verify(focus()=="ConvoyRecords","default book "+focus())
	await ok_press()
	await reveal("records")
	verify(panel()._mode=="book","book")
	await keytap(KEY_ESCAPE)
	verify(focus()=="ConvoyRecords","book return "+focus())
	verify(m.snapshot()==orig and cash==g.balance,"view has no effects")
	print("state before and after reads ",before==JSON.stringify(g.to_save()))
	verify(before==JSON.stringify(g.to_save()),"no save data touched")
	await tap(JOY_BUTTON_DPAD_UP)
	print_focus("to policy")
	verify(focus()=="ConvoyPolicy","select policy "+focus())
	if find_it("ConvoyPolicy")!=null:
		find_it("ConvoyPolicy").grab_focus()
		await tap(JOY_BUTTON_B)
		await tap(JOY_BUTTON_DPAD_UP)
		await snap(mode()+"select")
		await tap(JOY_BUTTON_A)
		verify(m._find("tester0").branch.policy=="profit","cancel policy")
		await tap(JOY_BUTTON_B)
		await tap(JOY_BUTTON_DPAD_UP)
		await tap(JOY_BUTTON_B)
		await reveal("policy")
		verify(m._find("tester0").branch.policy=="safe","policy persisted "+m._find("tester0").branch.policy)
		verify(focus()=="ConvoyPolicy","policy retain "+focus())
	var payout=m._find("tester0").payout
	verify(payout>0,"eligible for claim")
	if payout>0:
		await do_click("ConvoyClaim")
		await reveal("paid")
		verify(g.balance==cash+payout and m._find("tester0").payout==0,"paid once")
		verify(find_it("ConvoyClaim")==null and labels().contains(str(payout)),"receipt "+labels().left(130))
		verify(focus()!="ConvoyRecall","safe claim focus")
	if await do_click("ConvoyRecall"):
		await reveal("recall")
		verify(m._find("tester0").recall and find_it("ConvoyPolicy")==null and find_it("ConvoyRecall")==null,"recall")
		await tap(JOY_BUTTON_A)
		verify(focus()=="ConvoyRow1","go back after recall")
	for i in 150:
		if m._find("tester0").state=="recalled":break
		g._advance_bank_calendar(1)
	print("return state ",m._find("tester0").state)
	host._open_trade_convoys()
	await wait_for(5)
	await do_click("ConvoyRow1")
	await reveal("return")
	var returning=m._find("tester0")
	var hulls=g.fleet_prizes.size()
	var credit=g.balance+returning.cash+returning.payout
	if await do_click("ConvoyRecover"):
		await reveal("recovered")
		verify(m.snapshot().size()==2 and m._find("tester0").is_empty(),"recovered fleet")
		verify(g.fleet_prizes.size()==hulls+2+returning.branch.extra.size(),"regained hulls")
		verify(g.balance==credit,"balance after recovery")
		verify(g.fleet_prizes.any(func(ship):return ship.id=="tester4"),"escort returned")
		verify(not m.owns_officer(returning.officer),"leader back")
	await finish()
