extends RefCounted
## Resolve the flag from the company, never from the ship's captain or the port owner.
const COMPANIES=preload("res://data/merchant_companies.json")
const Court=preload("res://court.gd")
const FLAGS=Court.COUNTRY_FLAGS
const ART={
	"pt":preload("res://port_ui/assets/ui/crest_portugal.png"),
	"es":preload("res://port_ui/assets/ui/crest_spain.png"),
	"ot":preload("res://port_ui/assets/ui/crest_ottoman.png"),
	"en":preload("res://port_ui/assets/ui/crest_england.png"),
	"it":preload("res://port_ui/assets/ui/crest_italy.png"),
	"nl":preload("res://port_ui/assets/ui/crest_netherlands.png"),
	"ming":preload("res://port_ui/assets/ui/crest_ming.png"),
	"jp":preload("res://port_ui/assets/ui/crest_japan.svg"),
	"own":preload("res://art/md_interface/anchor.res")
}
const CROPS={
	"pt":Rect2(3,0,16,24),"es":Rect2(6,3,20,29),"ot":Rect2(5,3,25,29),
	"en":Rect2(5,4,20,28),"it":Rect2(4,5,23,26),"nl":Rect2(2,4,24,28)
}
static var _icons:Dictionary={}
static var _firms:Dictionary={}
static var _names:Dictionary={}

static func _static_init() -> void:
	for firm in COMPANIES.data.companies:
		_firms[firm.id]=firm
		_names[firm.name]=firm.id
	for code in ART:
		if code in CROPS:
			var part:=AtlasTexture.new()
			part.atlas=ART[code]
			part.region=CROPS[code]
			_icons[code]=part
		else:_icons[code]=ART[code]

static func code(id:String,flag:=-1) -> String:
	if id=="self":return FLAGS[flag] if Court._nation_valid(flag) else "own"
	return _firms.get(id,{}).get("flag","")

static func texture(id:String,flag:=-1) -> Texture2D:
	return _icons.get(code(id,flag))

static func painting(id:String,flag:=-1)->Texture2D:
	var original=texture(id,flag)
	if not original or not preload("res://hd/bank.gd").on:return original
	var book=preload("res://hd/portraits.gd")
	var badge=book.sample(book.identity(original))
	return badge if badge else original
static func in_text(container:Control,id:String,flag:=-1)->Texture2D:
	return preload("res://hd/blazon.gd").registered(container,texture(id,flag))
static func tip(id:String,flag:=-1) -> String:
	if id=="self":
		var nation:=Court.country_name(flag) if Court._nation_valid(flag) else "海盗旗"
		return nation+" · 本商会"
	if not _firms.has(id):return ""
	var firm:Dictionary=_firms[id]
	return "%s · %s商会"%[firm.nation,firm.name]

static func at_sea(row:Dictionary) -> String:
	var value:=str(row.get("id",row.get("fleet_id","")))
	return value.trim_prefix("merchant/").get_slice("@",0) if value.begins_with("merchant/") else ""

static func icon(id:String) -> TextureRect:
	var badge:=TextureRect.new()
	badge.texture=texture(id)
	badge.custom_minimum_size=Vector2(24,24)
	badge.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	badge.tooltip_text=tip(id)
	badge.mouse_filter=Control.MOUSE_FILTER_PASS
	badge.name="CompanyCrest"
	return badge

# Single-company rows use the exact ID. For newspaper sentences and existing
# saves only mark full names or the delimited members of a coalition.
static func positions(value:String,id:String="") -> Dictionary:
	var found:={}
	if id=="self" or _firms.has(id):
		var at:=value.find("本商会" if id=="self" else str(_firms[id].name))
		if at>=0:found[at]=id
		return found
	var coalition:=value.find("等结成包围网")
	for short_name:String in _names:
		var offset:=0
		while true:
			var at:=value.find(short_name,offset)
			if at<0:break
			offset=at+short_name.length()
			var prefix:=value.left(at)
			var tail:=value.substr(offset)
			var member:=at<coalition and (at==0 or prefix.ends_with("、") or prefix.ends_with("　")) and (tail.begins_with("、") or offset==coalition)
			if member or tail.begins_with("商会") or tail.begins_with("接回承运。") or tail.begins_with("主持。") or (prefix.ends_with("　") and tail.begins_with(" · ")):
				found[at]=_names[short_name]
	return found

static func inline_text(parent:Control,value:String,marks:Dictionary,flag:int,font:Font,px:int,tint:Color) -> RichTextLabel:
	var row:=RichTextLabel.new()
	row.fit_content=true
	row.scroll_active=false
	row.bbcode_enabled=false
	row.mouse_filter=Control.MOUSE_FILTER_PASS
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	row.add_theme_font_override("normal_font",font)
	row.add_theme_font_size_override("normal_font_size",px)
	row.add_theme_color_override("default_color",tint)
	row.add_theme_constant_override("line_separation",2)
	row.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	var indexes:=marks.keys()
	indexes.sort()
	var cursor:=0
	var ids:=PackedStringArray()
	for at:int in indexes:
		var id:String=marks[at]
		var art:=in_text(row,id,flag)
		var name:String="本商会" if id=="self" else _firms[id].name
		var size:=Vector2(art.get_size())
		var scale_factor:=minf(float(px+4)/size.y,float(px+7)/size.x)
		row.add_text(value.substr(cursor,at-cursor))
		row.push_hint(tip(id,flag))
		row.add_image(art,roundi(size.x*scale_factor),roundi(size.y*scale_factor),Color.WHITE,INLINE_ALIGNMENT_CENTER)
		var full_name:=name+("商会" if value.substr(at+name.length()).begins_with("商会") else "")
		var joined:="\u202f"
		for ch in full_name:joined+="\u2060"+ch
		row.add_text(joined)
		row.pop()
		cursor=at+full_name.length()
		ids.append(id)
	row.add_text(value.substr(cursor))
	row.set_meta("company_ids",ids)
	parent.add_child(row)
	return row
