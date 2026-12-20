extends SceneTree
## Verify the name used in the narrative, then compare every actual first
## turn with its briefing. Fixtures do not modify the shipped story book.
const Game := preload("res://joao_opening.gd")
const Conflict := preload("res://east_conflict.gd")
var port: SubViewport
var checks := 0
var errors := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, reason: String) -> void:
	checks += 1
	if not condition:
		push_error(reason)
		errors += 1

func voyage(hero: String, chapter: int, new_name := "") -> Game:
	var g := Game.new()
	g.captain_id = hero
	g._ship = true
	g._sailors = 28
	g.east.step = chapter
	g.east.choices = "0".repeat(chapter)
	if not new_name.is_empty():
		g._yard_fittings.flagship = {"name":new_name}
	return g

func story() -> void:
	var ming := voyage("ming",2,"定海号")
	var urano := voyage("urano",2,"苍松丸")
	check(str(ming.east.approach(ming).lines).contains("长风商会李光缙！"), "identify by company after transfer")
	check(str(urano.east.scene_data(urano).lines).contains("片羽丸头一回"),"ship in forged receipt")
	var first:=voyage("ming",2)
	check(str(first.east.approach(first).lines).contains("长风号李光缙！"), "historical dialogue remains intact")
	for row in [["ming",4,true],["ming",5,false],["ming",7,false],["ming",10,false],["ming",11,false],
			["urano",7,false],["urano",7,true],["urano",8,false],["urano",12,false],["urano",13,true]]:
		var g := voyage(row[0],row[1],"东海试航号")
		if row[2]:g.east.first_choice=0
		var was:=g.to_save()
		var ref := "长风号" if row[0]=="ming" else "片羽丸"
		var book := str(g.east.scene_data(g).lines)
		if g.east.current(g).has("before"):
			book += str(g.east.approach(g).lines)
		check(book.contains(g.ship_name) and not book.contains(ref), "own vessel "+str(row))
		check(not book.contains("东海试航号吃水浅"),"no assumed draft "+str(row))
		check(g.to_save()==was,"no effect on current game "+str(row))
		check(not str(g.east.BOOK.data).contains(g.ship_name), "no shared data mutation "+str(row))

func briefing(kind: String, width: int) -> void:
	var hero := "urano" if kind.begins_with("urano") or Conflict.Pursuit.PLANS.has(kind) else "ming"
	var g := voyage(hero,11 if hero=="ming" else 10,"东海试航号")
	if hero=="ming":
		g.east.armada=true
		g.east.malacca_invested=true
		g.east.field.route=0
		g.east.field.delivered=g.east.field.GOAL
		g.east.meetings["visit/warehouse"]=0
	var before:=g.to_save()
	var screen:=Conflict.new()
	screen.setup(g,kind)
	port.add_child(screen)
	for i in 5:await process_frame
	var loadout:=screen.find_child("FlagshipProfile",true,false) as Label
	var text:=loadout.text if is_instance_valid(loadout) else ""
	var panel:=screen._intro.get_child(0) as PanelContainer
	var bounds:=Rect2(Vector2.ZERO,Vector2(port.size)).grow(1)
	check(bounds.encloses(panel.get_global_rect()), "%s panel at %d %s"%[kind,width,panel.get_global_rect()])
	check(g.to_save()==before,"preview changed state "+kind)
	if kind=="bounty":check(screen._plan().brief.contains("片羽丸的船印"), "seal unchanged")
	var focus:=port.gui_get_focus_owner() as Button
	check(focus!=null and focus.get_theme_color("font_focus_color").get_luminance()<0.25,"focused action dark enough "+kind)
	check(loadout!=null and loadout.is_visible_in_tree(),"visible profile "+kind)
	if width==960 and kind in ["ming_rescue","ming_xudong","urano10","witness"] and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		port.get_texture().get_image().save_png("user://brief_"+kind+".png")
	screen._start()
	for i in 3:await process_frame
	var chart=screen._chart
	check(chart._state.courses.size()==chart._state.player_fleet.size()+chart._state.enemy_fleet.size(),"headings "+kind)
	check(chart._state.courses.all(func(n):return n>=0 and n<6),"six directions "+kind)
	if width==960 and kind in ["ming1","ming_rescue","ming_xudong","urano9","urano10","witness"] and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		port.get_texture().get_image().save_png("user://battle_"+kind+".png")
	var player:Dictionary=screen._model.snapshot().player
	var expected:="%s　耐久%d　水手%d　火炮%d门　弹药%d"%[g.ship_name,player.hull,player.crew,player.guns,player.ammo]
	check(text==expected,kind+" profile "+text+" expected "+expected)
	check(g.to_save()==before,"start changed world "+kind)
	print("FLAGSHIP ",kind," ",width," ",text)
	port.remove_child(screen)
	screen.queue_free()
	await process_frame

func _run() -> void:
	port=SubViewport.new()
	port.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(port)
	story()
	for width in [960,720]:
		port.size=Vector2i(width,540)
		for kind in Conflict.SCENES.keys()+Conflict.Pursuit.PLANS.keys():
			await briefing(kind,width)
	port.queue_free()
	await process_frame
	print("FLAGSHIP ",checks," checks FAILURES: ",errors)
	quit(0 if errors==0 else 1)
