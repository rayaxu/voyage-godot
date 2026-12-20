extends SceneTree
## Verify the dossier after a real redraw, not only the layout metrics.
## This suite changes modes. Run with an isolated APPDATA and pass its
## capture folder after --. The runner sets VOY_TEST to the same path.
const Opening := preload("res://opening.tscn")
const Game := preload("res://joao_opening.gd")
const Ink := preload("res://md_story_face.gd")
const Street := preload("res://lisbon_street.gd")
var view
var pane
var dir: String
var fixed: Dictionary = {}
var errors := 0
var images := 0
var tests := 0
var samples := 0

func _initialize() -> void:
	_start.call_deferred()

func check(ok: bool, why: String) -> void:
	tests += 1
	if not ok:
		push_error(why)
		errors += 1

func settle() -> void:
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw

func rect(what: Control) -> Rect2:
	var tx := what.get_viewport_transform() * what.get_global_transform()
	return Rect2(tx.origin, tx.get_scale() * what.size)

func check_face(what: TextureRect, seal: String, pic: Image, main: bool) -> void:
	var box := rect(what)
	var source: Texture2D = what.texture
	if source.resource_path == "res://art/story/catalina.png":source=Ink.CATALINA
	if source.get_size()!=Vector2(40,48): return
	var ink := source.get_image()
	if ink.is_compressed(): ink.decompress()
	ink.clear_mipmaps()
	ink.convert(Image.FORMAT_RGB8)
	var step := maxi(1,roundi(minf(box.size.x/40.0,box.size.y/48.0)))
	var desired := Vector2i(40,48)*step
	var center := Vector2i((box.get_center() - Vector2(desired) * .5).round())
	ink.resize(desired.x,desired.y,Image.INTERPOLATE_NEAREST)
	var matched := false
	var xy := center
	for shift in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(-1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1)]:
		var origin: Vector2i = center + shift
		var bounds := Rect2i(origin,desired)
		if not Rect2i(Vector2i.ZERO,pic.get_size()).encloses(bounds):continue
		var block := pic.get_region(bounds)
		block.convert(Image.FORMAT_RGB8)
		var equal := block.get_data()==ink.get_data()
		if equal:
			matched = true
			xy=origin
			break
	samples += 1
	print("CARD_TEST ",JSON.stringify([seal,main,step,str(box),matched,str(xy),source.resource_path]))
	check(matched,seal+" integers")
	if main:
		var summary=rect(pane.find_child("OfficerName",true,false))
		check(box.end.x+1<=summary.position.x,seal+" title")
	else:
		var n:Node=what
		while n and not n is Button:n=n.get_parent()
		if n:check(rect(n).grow(.5).encloses(box),seal+" clip in list")

func record(k:String,all:bool) -> void:
	await settle()
	var pic:=root.get_texture().get_image()
	var portrait:TextureRect=pane.find_child("DossierPortrait",true,false)
	if not portrait:check(false,k+" dossier");return
	if all:
		check_layout(k)
		check_face(portrait,k,pic,true)
		var row:Control=pane._list.get_child(0)
		for p in row.find_children("*","TextureRect",true,false):
			if p.texture and p.texture.get_size()==Vector2(40,48):
				check_face(p,k,pic,false)
				break
	check(pic.save_png(dir.path_join(k+".png"))==OK,k+" save")
	images+=1

func check_layout(k: String) -> void:
	var r:=rect(pane._dossier_scroll)
	if pane._dossier_page==0:
		var stats: Control = pane.find_child("OfficerSkills", true,false)
		if stats:
			if not fixed.has("skills"):fixed["skills"]=rect(stats).position
			check(fixed["skills"].distance_to(rect(stats).position)<.1, "skills moved "+k)
	var who:=rect(pane.find_child("OfficerName",true,false))
	if not fixed.has("name"): fixed["name"] = who.position
	check(fixed["name"].distance_to(who.position) < .1, "name moved " + k)
	var child:Control=pane.find_child("OfficerContributions" if pane._dossier_page==1 else "OfficerSkills", true,false)
	check(child != null, k + " missing lower row")
	if child:
		var bottom:=rect(child)
		print("FITS ",k," ",r," ",bottom," text ",who)
		check(r.grow(1.1).encloses(bottom),k+" lower crop")
	check(r.grow(1.1).encloses(who),k+" identity")

func _start() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP ROSTER GPU test requires a rendering device")
		quit()
		return
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0].is_empty() or args[0] != OS.get_environment("VOY_TEST"):
		print("SKIP ROSTER test requires a dedicated capture folder and profile")
		quit()
		return
	dir = args[0]
	if not DirAccess.dir_exists_absolute(dir) or not OS.get_user_data_dir().simplify_path().begins_with(dir.simplify_path() + "/"):
		push_error("Use a separate test profile inside the capture folder")
		quit(2)
		return
	root.unfocusable=true
	view=Opening.instantiate()
	root.add_child(view)
	view.music.set_muted(true)
	view.slots.directory="user://dossier"
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	view.md_ui.switch(true)
	view._select_display(2)
	await settle()
	var g:=Game.new()
	view._pending_town_scene=""
	view._completed_replays.clear()
	view.game=g
	view.street_cell=Street.MANOR
	view.page="play"
	view._render()
	await settle()
	view._show_officer_roster()
	await settle()
	pane=view._port_popup.find_child("OfficerAssignmentPanel",true,false)
	var data:Dictionary=view._officer_roster_snapshot()
	await record("joao",true)
	pane._set_dossier_page(1)
	await record("rank",true)
	pane._set_dossier_page(0)
	for idx in [0,1,3,2]:
		view._select_display(idx)
		await record("switch_"+str(idx),idx>=2)
	for key in ["catalina","ernst","otto","pietro","ali"]:
		var guest:=Game.new()
		guest.call("start_"+key)
		var snap:Dictionary=guest.officer_roster_snapshot()
		pane.open_roster(snap)
		await record(key,true)
	for key in ["ming","urano"]:
		var guest:=Game.new()
		guest.start_east(key,true)
		var snap:Dictionary=guest.officer_roster_snapshot()
		pane.open_roster(snap)
		await record(key,true)
		view._select_display(1)
		await record(key+"_old",false)
		view._select_display(2)
		await record(key+"_again",true)
	pane.open_roster(data)
	await record("joao_back",true)
	check(samples == 20 and images == 18, "portrait samples missing")
	print("ROSTER ",root.size," captures ",images," checks ",tests," faults ",errors)
	view.queue_free()
	pane=null
	view=null
	for frame in 6: await process_frame
	quit(0 if errors==0 else 2)
