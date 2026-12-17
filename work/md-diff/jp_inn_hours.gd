extends SceneTree
const G=preload("res://joao_opening.gd")
func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var seen:={}
	var errors:=0
	var g:=G.new()
	g._commissioned=true
	g._bank_elapsed_days=1
	g.location="lisbon_room"
	g.seville_slot=4
	g.voyage_experience.navigation=1
	g.voyage_experience.navigation_xp=0
	for row in rows:
		var hour:=int(row.hour)
		if hour<0 or hour>=24 or int(row.tick)!=2*hour or seen.has(hour):errors+=1
		seen[hour]=true
		g.seville_tick=2*hour
		g._begin_facility_visit(4,"square",1)
		var seed_value:=G.Ernst.event_seed(g.calendar_date(1),g.seville_tick,1,0)
		var greeting:=g.visit_greeting()
		if greeting.is_empty() or greeting.speaker!="旅馆老板" or greeting.text.is_empty():
			errors+=1
			continue
		var span:=G.JoaoDialogue._page_span("opening","lisbon_lodging",greeting.index)
		if seed_value!=row.seed or ((seed_value*0x5d588b65+1)&0xffffffff)!=row.next or span[0]!=row.ids[0] or span[1]!=row.ids[-1]:
			print("Mismatch ",row," ",greeting)
			errors+=1
		g.seville_tick=(g.seville_tick+3)%48
		if g.visit_greeting()!=greeting:errors+=1
	if seen.size()!=24:errors+=1
	g._departed=true
	g._begin_facility_visit(4,"square",1)
	if not g.visit_greeting().is_empty():errors+=1
	print("Inn hours ",seen.size()," failures ",errors)
	quit(int(errors!=0))
