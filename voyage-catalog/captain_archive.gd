extends RefCounted
const Profiles=preload("res://captain_profiles.gd")
const SLOTS={"auto":"自动","manual":"即时","book1":"手记一","book2":"手记二","book3":"手记三","book4":"手记四","edited":"编辑副本"}

# Keep the two quick-access filenames usable by older clients and recovery tools.
# Before either file rotates, preserve the most recent legacy captain record.
static func write(slots,key:String,game:Dictionary,sea:Dictionary)->bool:
	if not key in ["auto","manual"]:return slots.write(key,game,sea)
	var id:String=game.get("captain_id","joao")
	if not Profiles.ROWS.has(id):return false
	for record in slots.candidates(key):
		var previous:String=record.game.get("captain_id","joao") if record.game.get("captain_id","joao") is String else ""
		if previous==id or not Profiles.ROWS.has(previous):continue
		var old:=previous+"-"+key
		if slots.candidates(old).is_empty() and not slots.write(old,record.game,record.sea):return false
	if not slots.write(id+"-"+key,game,sea):return false
	return slots.write(key,game,sea)

static func select(h)->void:
	var body:VBoxContainer=h._open_ledger("船长档案　·　选择航海家","ArchiveProfiles",Vector2(510,0))
	var grid:=GridContainer.new()
	grid.columns=2
	body.add_child(grid)
	for id in Profiles.ROWS:
		var button:Button=h._menu_button(grid,Profiles.ROWS[id][1],browse.bind(h,id),39)
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.name="Archive_"+id
	h._ledger_back(body)
	grid.get_child(0).grab_focus()

static func description(model,record:Dictionary)->String:
	var day:Variant=record.get("bank_elapsed_days",0)
	var gold:Variant=record.get("balance",0)
	var where:Variant=record.get("location","")
	if not (day is float or day is int) or not (gold is float or gold is int) or not where is String:return "档案资料异常"
	if not is_finite(day) or day<0 or day>model.CalendarState.MAX_DAYS or not is_finite(gold):return "档案资料异常"
	var date:Vector3i=model.calendar_date(int(day))
	var place:="海上"
	if where!="sea":
		var port:Variant=record.get("regional_id",-1) if where=="regional_pier" else model.TOWN_IDS.get(where.trim_suffix("_room"),0)
		place="陆上"
		if (port is int or port is float) and port>=0 and port<model.discoveries.PORTS.data.size():
			place=str(model.discoveries.PORTS.data[int(port)].name)
			var aliases:Variant=record.get("harbor_aliases",{})
			if aliases is Dictionary and aliases.get(str(int(port))) is String:place=aliases[str(int(port))].left(12)
	if record.get("voyage_lost",false)==true:place="航程遇难"
	elif record.has("epilogue_seconds"):place="终章"
	return "%d年%d月%d日　·　%s　·　%d 金"%[date.x,date.y,date.z,place,int(gold)]

static func browse(h,id:String)->void:
	var own:bool=h.page=="play" and h.game!=null and h.game.captain_id==id
	var body:VBoxContainer=h._open_ledger("%s　·　航程簿"%Profiles.ROWS[id][1],"CaptainArchive",Vector2(650,0))
	var rows:VBoxContainer=h._sheet_items(body,316)
	var first:Button
	var calendar=h.Opening.new() if h.game==null else h.game
	for key in SLOTS:
		var name:String=id+"-"+key
		var entries:Array=h.slots.candidates(name)
		# Before the first write, the current two legacy banks may be all that exist.
		if entries.is_empty() and key in ["auto","manual"]:
			name=key
			for r in h.slots.candidates(key):
				if r.game.get("captain_id","joao")==id:entries.append(r)
		var writable:bool=own and key.begins_with("book")
		if entries.is_empty():
			var empty:Button=h._menu_button(rows,SLOTS[key]+"　　　　空白",confirm.bind(h,id,name),34)
			empty.disabled=not writable
			if writable and not first:first=empty
			continue
		for i in entries.size():
			var item:Dictionary=entries[i]
			if item.game.get("captain_id","joao")!=id:continue
			var strip:=HBoxContainer.new()
			rows.add_child(strip)
			var label:String=("上一次"+SLOTS[key] if i>0 else SLOTS[key])+"　·　"+description(calendar,item.game)
			var load_btn:Button=h._menu_button(strip,label,read.bind(h,name,item.bank,item.sequence),34)
			load_btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			load_btn.clip_text=true
			load_btn.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			load_btn.tooltip_text=label
			if not first:first=load_btn
			if writable and i==0:
				var rewrite:Button=h._menu_button(strip,"覆写",confirm.bind(h,id,name),34)
				rewrite.custom_minimum_size.x=76
				rewrite.add_theme_color_override("font_color",Color("#902411"))
	h._ledger_back(body,select.bind(h))
	if first:first.grab_focus()

static func confirm(h,id:String,name:String)->void:
	var body:VBoxContainer=h._open_ledger("记下这段航程","ConfirmArchive",Vector2(430,0))
	h._ledger_text(body,Profiles.ROWS[id][1]+"　"+SLOTS[name.get_slice("-",1)])
	var before:Array=h.slots.candidates(name)
	if not before.is_empty():h._ledger_text(body,"原有记录　"+description(h.game,before[0].game))
	h._ledger_text(body,"本次记录　"+description(h.game,h.game.to_save()))
	h._popup_back=browse.bind(h,id)
	if h.md_ui.enabled:
		h._ledger_text(body,"要在这里写下手记吗？" if before.is_empty() else "要覆盖这份手记吗？")
		h.md_ui.binary(body, "写入手记", record.bind(h,id,name), "返回", h._popup_back, true)
		return
	var cancel:Button=h._menu_button(body,"返回",h._popup_back,38)
	h._menu_button(body,"写入手记",record.bind(h,id,name),38,true)
	cancel.grab_focus()

static func record(h,id:String,name:String)->void:
	if h.page!="play" or h.game.captain_id!=id or not name.begins_with(id+"-book"):return
	var success:bool=h._save(name)
	browse(h,id)
	h._message("航程已记下。" if success else "手记未写入，请检查存储空间。")

static func read(h,name:String,bank:int,seq:float)->void:
	for r in h.slots.candidates(name):
		if r.bank==bank and r.sequence==seq:
			h._close_port_popup()
			h._load_slot(name,bank)
			return
	h._message("档案已变动，请重新选择。")
