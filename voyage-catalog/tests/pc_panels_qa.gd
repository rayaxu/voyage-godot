extends SceneTree

const Title=preload("res://opening.tscn")
const Archive=preload("res://captain_archive.gd")
const Folio=preload("res://voyage_folio.gd")
const Options=preload("res://pc_options.gd")

var h
var faults:Dictionary={}
var checks:=0

func _initialize():run.call_deferred()

func check_panel():
	for i in 5:await process_frame
	var shade:Control=h._port_popup
	var panel:Control=shade.get_child(0).get_child(0)
	var view=Rect2(Vector2.ZERO,h.get_viewport_rect().size)
	if not view.grow(1).encloses(panel.get_global_rect()):
		faults["%s beyond %s"%[shade.name,view.size]]=panel.get_global_rect()
	for button in shade.find_children("*","Button",true,false):
		if not button.is_visible_in_tree() or button.text.is_empty():continue
		if button.get_combined_minimum_size().x>button.size.x+1:
			faults["%s text %s"%[shade.name,button.text]]=button.size
		var p=button.get_parent()
		while p!=null and p!=panel:
			if p is ScrollContainer:
				if button.get_global_rect().end.x>p.get_global_rect().end.x+1:
					faults["%s wide %s"%[shade.name,button.text]]=button.size
				break
			p=p.get_parent()
	if not shade.is_ancestor_of(h.get_viewport().gui_get_focus_owner()):
		faults[shade.name+" no focus"]=true
	checks+=1

func run():
	create_timer(45).timeout.connect(func():quit(2))
	h=Title.instantiate()
	root.add_child(h)
	h.slots.directory="user://display_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(h.slots.directory)
	await process_frame
	h.md_ui.switch(true)
	h._start_game("ming")
	await process_frame
	for i in 2:
		h.game.notes.target=i
		for key in Archive.SLOTS:assert(h._save("ming-"+key))
	for mode in [Vector2i(960,540),Vector2i(1280,720),Vector2i(1280,540)]:
		root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
		root.content_scale_size=mode
		await process_frame
		print("VIEW ",h.get_viewport_rect().size)
		assert(h.get_viewport_rect().size.is_equal_approx(Vector2(mode)))
		h._open_voyage_book()
		await check_panel()
		for j in 5:
			h._open_voyage_log(j)
			await check_panel()
			Folio.open(h,j)
			await check_panel()
		h._open_voyage_chart()
		var chart=h._port_popup.find_child("ChartAtlas",true,false)
		for i in 6:
			chart.switch(i,-1)
			await check_panel()
		Archive.select(h)
		await check_panel()
		Archive.browse(h,"ming")
		await check_panel()
		Archive.confirm(h,"ming","ming-book1")
		await check_panel()
		Options.show_options(h)
		await check_panel()
		h._close_port_popup()
	# Use a free-reading state. The Ming prologue owns the controller during its cutscene.
	h._start_game("joao")
	await process_frame
	var board=h.game.merchant_board
	board.World.open_issue(board,h.game,h.game._bank_elapsed_days)
	assert(not board.state.world.issues.is_empty())
	h._open_voyage_log(4)
	await check_panel()
	var link=h._port_popup.find_child("LogGazette",true,false)
	assert(link!=null)
	var gamepad=h.get_node("VoyageGamepad")
	assert(gamepad._focus_scope()==h._port_popup)
	var reading=h._port_popup.find_child("JournalScroll",true,false)
	var back=reading.get_parent().get_child(-1)
	back.grab_focus()
	gamepad._focus_step(Vector2.ZERO,1)
	var owner=h.get_viewport().gui_get_focus_owner()
	assert(reading.is_ancestor_of(owner))
	gamepad._focus_step(Vector2.ZERO,-1)
	assert(h.get_viewport().gui_get_focus_owner()==back)
	gamepad._focus_step(Vector2.ZERO,-1)
	assert(h.get_viewport().gui_get_focus_owner().name==&"JournalTab4")
	link.pressed.emit()
	await check_panel()
	assert(h._port_popup.name==&"PortGazette")
	h._popup_back.call()
	await check_panel()
	assert(h.get_viewport().gui_get_focus_owner().name==&"JournalTab4")
	Folio.open(h,1)
	await check_panel()
	assert(not h._turn_journal(1))
	var scroll=h._port_popup.find_child("JournalScroll",true,false)
	if scroll.get_v_scroll_bar().page<scroll.get_v_scroll_bar().max_value:
		assert(h._turn_journal(1,true) and scroll.scroll_vertical>0)
		h._port_popup.find_child("JournalScroll",true,false).get_parent().get_child(-1).grab_focus()
		assert(h._turn_journal(-1) and scroll.scroll_vertical==0)
	h.queue_free()
	await process_frame
	print("PC_PANEL_LAYOUT ",checks," ",faults)
	quit(0 if faults.is_empty() else 1)
