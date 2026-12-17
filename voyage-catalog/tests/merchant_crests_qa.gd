extends "res://tests/merchant_raids_qa.gd"
const Badges=preload("res://merchant_crests.gd")

func company_ids(panel) -> Array:
	var ids:=[]
	for line in panel.find_children("*","RichTextLabel",true,false):
		if not line.has_meta("company_ids"):continue
		assert(line.size.y>0 and line.get_content_height()<=line.size.y+1,"clipped text")
		ids.append_array(Array(line.get_meta("company_ids")))
	return ids

func run():
	var g=voyage()
	var firms=g.merchant_board.Data.data.companies
	var flags:={}
	for firm in firms:
		var art:=Badges.texture(firm.id)
		assert(art!=null and Badges.code(firm.id)==firm.flag)
		assert(Badges.tip(firm.id)==firm.nation+" · "+firm.name+"商会")
		assert(Badges.at_sea({"id":"merchant/"+firm.id,"flag":"other","captain":999})==firm.id)
		assert(Badges.positions(firm.name+"商会").get(0)==firm.id)
		assert(flags.get_or_add(firm.flag,art)==art)
	assert(firms.size()==20 and flags.size()==8)
	for art in flags.values():assert(flags.values().count(art)==1)
	assert(Badges.texture("self",1)==flags.es and Badges.code("self",6)=="own")
	assert(Badges.at_sea({"id":"navy/es_1"})=="" and Badges.texture("")==null)
	assert(Badges.positions("用星盘测量，经过灯塔，远处有白帆。").is_empty())
	assert(Badges.positions("银湾、潟湖、灯塔等结成包围网，牵制金穗商会。").size()==4)
	var screen:=SubViewport.new()
	screen.size=Vector2i(960,540)
	screen.gui_embed_subwindows=true
	root.add_child(screen)
	var view:=View.new()
	view.game=g
	view.page="play"
	screen.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var target=find_target(g,"es")
	var sea=view.sea
	sea.set_physics_process(false)
	sea._ship=target.position
	sea._anchor_seconds=0.0
	sea.dialogue_paused=false
	sea.set_regular_fleet_day(g._sea_days,true)
	view._begin_regular_encounter(target.id)
	await process_frame
	var choice=view.find_child("FleetTarget",true,false)
	assert(choice!=null and choice.icon==flags.es and choice.tooltip_text==Badges.tip(Badges.at_sea(target)))
	view._close_sea_commands()
	g._advance_bank_calendar(181)
	view._arrive("seville")
	await create_timer(0.55).timeout
	var news=company_ids(view._port_popup)
	assert(news.size()>=2,"monthly paper")
	view._close_port_popup()
	g._advance_bank_calendar(45)
	g.location="seville_room"
	g.seville_slot=6
	g.seville_tick=18
	view._open_company("nations")
	await process_frame
	await process_frame
	var local=g.merchant_board.entrants(g.merchant_board.region(g.current_port_id()))
	for firm in firms:
		var line=view._port_popup.find_child("NationCompanies_"+firm.flag,true,false)
		assert(line!=null and line.get_child(0).texture==flags[firm.flag])
		assert(line.get_parent().size.y<=line.get_parent().get_parent().size.y+1,"directory overflow")
		var count:=0
		for item in line.get_children():
			if item is Label and item.text==firm.name+"商会":
				count+=1
				assert(item.tooltip_text.contains(firm.home) and item.tooltip_text.contains(firm.trade))
				assert((item.get_theme_color("font_color")==View.InteriorTheme.COL_CRIMSON)==(firm.id in local))
		assert(count==1)
	for tab in ["orders","people","plans","standings"]:
		view._open_company(tab)
		await process_frame
		await process_frame
		assert(not company_ids(view._port_popup).is_empty(),tab)
	g.location="sakai_room"
	view._open_company("standings")
	await process_frame
	await process_frame
	var east=company_ids(view._port_popup)
	assert("ming_3" in east and "jp_1" in east)
	view._close_port_popup()
	screen.queue_free()
	await process_frame
	print("CRESTS_OK 20 companies, 8 flags, directory, bulletin, orders, recruitment, plans, standings, encounter")
	quit()
