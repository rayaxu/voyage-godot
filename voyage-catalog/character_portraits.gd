extends RefCounted

const Patrol := preload("res://eastern_patrol.gd")
const Profiles := preload("res://captain_profiles.gd")
const PortPeople := preload("res://port_people.gd")
const DrawnNames := preload("res://hd/named.json")
# Alternate nameplates are script cues, not new members of the cast.
# Scope anonymous speakers by story so the two "老人" never share a face.
# This only tags the generated texture for the illustrated portrait layer.
const CHAPTER_FACES := {
	"catalina": {"佛朗哥":"story/sanudo", "弗朗哥":"story/sanudo",
		"弗朗科":"story/sanudo", "落水军官":"story/ghisi"},
	"pietro": {"老人":"story/fabrice"},
	"otto": {"陌生人":"portraits_npc/ezekiel"},
	"ali": {"老人":"citizen/ottoman_man", "酒馆女郎":"story/radia"}
}
const CHAPTER_JOBS := {
	"造船师":"shipwright", "造船厂职员":"shipwright", "港务员":"harbormaster",
	"出港所职员":"harbormaster", "俘虏":"captured_officer", "海盗头子":"pirate_chief",
	"追捕队":"guard_captain", "港民":"townsfolk", "港口居民":"townsfolk",
	"当地人":"townsfolk", "另一名水手":"sailor", "码头工人":"sailor"
}
static var _named_views := {}
const SIZE := Vector2i(40, 48)
const NON_SPEAKERS := ["", "旁白", "选项", "系统", "告示", "酒馆告示"]
const VARIANTS_PER_BASE := 8 * 8 * 8
const BASE_COUNT := 6
const GENERATED_FACE_COUNT := BASE_COUNT * VARIANTS_PER_BASE

const STORY_IDENTITIES := {
	"卡米洛": "camillo", "洛克": "rocco", "洛克·阿莱姆克尔": "rocco",
	"多明戈": "domingo", "多明戈·马尼亚纳": "domingo",
	"恩里科": "enrico", "恩里科·马廖尼": "enrico",
	"阿尔贝托": "alberto", "阿尔贝托王太子": "alberto",
	"莱昂": "leon", "莱昂公爵": "leon", "马丁内斯": "martinez", "马丁内斯侯爵": "martinez",
	"安东尼奥": "antonio", "鲁道夫": "rudolf", "露琪亚": "lucia",
	"斯塔滕": "staten", "墨卡托": "mercator", "保拉": "paula",
	"拉迪娅": "radia", "萨法": "safa", "萨利姆": "salim", "夏洛克": "shylock",
	"苏莱曼大帝": "suleiman", "亨利八世": "henry", "吉尔伯特": "gilbert", "吉尔伯特卿": "gilbert",
	"马修": "matthew", "马修·罗伊": "matthew",
	"萨努德": "sanudo", "弗朗科·萨努德": "sanudo",
	"吉吉": "ghisi", "安德烈亚·吉吉": "ghisi",
	"佩罗": "perot", "普雷特·佩罗": "perot",
	"法雷尔家管家": "ferrero_steward",
	"马尔科": "ferrero_steward", "管家马尔科": "ferrero_steward",
	"公爵夫人": "mother", "法雷尔公爵夫人": "mother", "母亲": "mother",
	"露琪亚的母亲": "lucia_mother",
	"约翰的母亲": "mother", "法布里斯": "fabrice",
}

const NPC_IDENTITIES := {
	"交易所主人": "market_master", "交易所老板": "market_master", "交易所掌柜": "market_master",
	"酒馆老板": "tavern_keeper", "酒馆主人": "tavern_keeper", "酒馆掌柜": "tavern_keeper",
	"造船厂老板": "shipwright", "造船所老板": "shipwright", "造船厂师傅": "shipwright",
	"码头管理员": "harbormaster", "港口管事": "harbormaster", "港口官员": "harbormaster",
	"港口职员": "harbormaster", "码头职员": "harbormaster", "港务官": "harbormaster",
	"港务总管": "harbormaster", "出港所港务官": "harbormaster",
	"道具店老板": "outfitter", "道具店掌柜": "outfitter", "店主": "outfitter", "店家老板": "outfitter",
	"银行职员": "banker", "银行掌柜": "banker", "银行老板": "banker", "银行家": "banker",
	"公会老人": "guild_elder", "公会职员": "guild_elder", "行会职员": "guild_elder",
	"旅馆老板": "innkeeper", "旅馆主人": "innkeeper", "旅馆老板娘": "innkeeper_woman",
	"神父": "priest", "司祭": "priest", "费利佩司祭": "felipe", "僧侣": "monk", "方丈": "monk",
	"占卜师": "fortune_teller", "守杖人": "staff_keeper", "清真寺司事": "mosque_keeper",
	"宫门侍卫": "guard", "奉行所与力": "guard", "王宫卫兵": "guard", "卫兵": "guard", "王宫侍从": "palace_attendant", "侍从": "palace_attendant",
	"埃泽基尔司令": "ezekiel", "埃泽基尔": "ezekiel", "捕缚队队长": "guard_captain",
	"葡萄牙国王": "king_portugal", "曼努埃尔国王": "king_portugal",
	"君主": "monarch", "他国君主": "foreign_monarch", "国王": "monarch",
	"塔法里一世": "aksum_king", "马萨瓦国王": "aksum_king", "梅孔贝": "mekombe",
	"拉迪诺": "ladino", "卡洛塔": "carlota", "乔瓦尼": "giovanni",
	"女招待": "server", "滩边船工": "shipwright", "聚落居民": "townsfolk", "守泊人": "harbormaster",
	"水手": "sailor", "海盗": "pirate", "海盗头目": "pirate_chief", "被俘航海士": "captured_officer",
	"债主": "debt_collector", "居民": "townsfolk", "堺港居民": "townsfolk_sakai",
	"酒客": "tavern_patron", "酒客们": "tavern_patron", "醉汉": "tavern_patron",
	"宅邸管事": "house_steward", "收藏家": "house_steward",
}

const FACILITY_HOSTS := {
	"market": "交易所主人", "tavern": "酒馆老板", "shipyard": "造船厂老板",
	"pier": "港务官", "inn": "旅馆老板", "palace": "王宫卫兵", "guild": "公会老人",
	"home": "宅邸管事", "bank": "银行职员", "outfitter": "道具店老板", "church": "神父",
}

const REGIONAL_IDENTITIES := {
	"istanbul": {"market_master": "market_ottoman", "tavern_keeper": "tavern_ottoman"},
	"basra": {"market_master": "market_arabian", "tavern_keeper": "tavern_arabian"},
	"massawa": {"market_master": "market_east_african", "tavern_keeper": "tavern_east_african"},
}

static var _generated_cache: Dictionary[int, Texture2D] = {}
static var _generated_layers: Image
static var _speaker_codes: Dictionary[String, int] = {}
static var _assigned_codes: Dictionary[int, bool] = {}


static func story_art(id: String) -> Texture2D:
	if id.is_empty() or not id.is_valid_identifier():
		return null
	var path := "res://art/story/%s.png" % id
	return load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else null


# Each nation has a 3 by 3 block. The numeric patrol suffix is stable across saves.
static func _naval_face(key: String) -> AtlasTexture:
	var slot := key.right(2).to_int() - 1
	var row := (0 if key.begins_with("ming") else 3) + floori(slot / 3.0)
	var face := AtlasTexture.new()
	face.atlas = preload("res://art/officers/eastern_navy.png")
	face.region = Rect2((slot % 3) * SIZE.x, row * SIZE.y, SIZE.x, SIZE.y)
	return face


static func for_officer(officer: Dictionary) -> Texture2D:
	var id := str(officer.get("id",""))
	if id.begins_with("branch_") and officer.has("face_code"):
		return generated_face(int(officer.face_code))
	if id.begins_with(Patrol.PREFIX):
		var key := id.trim_prefix(Patrol.PREFIX)
		if Patrol.ROSTER.has(key): return _naval_face(key)
	var slot:=int(officer.get("portrait_slot",-1))
	if slot>=0 and slot<28 and str(officer.get("id","")).begins_with("guild_"):
		var face:=AtlasTexture.new()
		face.atlas=preload("res://art/officers/guild_senior.png")
		face.region=Rect2((slot%5)*40,floori(slot/5.0)*48,40,48)
		return face
	var record := int(officer.get("md_record", -1))
	if record >= 0 and officer.get("id", "") == "md_random_%03d" % record:
		var code := int(officer.get("face_code", -1))
		if code >= 0x8000 and code <= 0xdffe:
			return generated_face(code)
		return null
	if record >= 0 and officer.get("id", "") == "md_crew_%03d" % record:
		var path := "res://art/officers/md_crew_%03d.png" % record
		if ResourceLoader.exists(path, "Texture2D"):
			return load(path) as Texture2D
	var spoken:=str(officer.get("name",""))
	if spoken.is_empty() and DrawnNames.data.full.has(id):spoken=DrawnNames.data.full[id]
	var original:=for_person(spoken)
	# Older saves can keep a renamed *fixed* officer. The ID takes precedence
	# over the display name, and the original texture remains recoverable.
	if original!=null and original.has_meta(&"hd_code") and DrawnNames.data.ids.has(id):
		return _named_view(original,DrawnNames.data.ids[id])
	return original


static func generated_face(code: int) -> Texture2D:
	var group := (code >> 12) - 8
	if group < 0 or group >= BASE_COUNT:
		return null
	# Bits 9–11 do not select an atlas layer.
	code &= 0xf1ff
	if _generated_cache.has(code):
		return _generated_cache[code]
	if _generated_layers == null:
		_generated_layers = preload("res://art/officers/generated_layers.png").get_image()
		_generated_layers.convert(Image.FORMAT_RGBA8)
	var face := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for layer in 4:
		var variant := (code >> (3 * layer)) & 7
		var origin := Vector2i(SIZE.x * variant, SIZE.y * (4 * group + layer))
		face.blend_rect(_generated_layers, Rect2i(origin, SIZE), Vector2i.ZERO)
	var texture := ImageTexture.create_from_image(face)
	texture.set_meta("hd_code",code)
	_generated_cache[code] = texture
	return texture

static func has_speaker(person: String) -> bool:
	return person.strip_edges() not in NON_SPEAKERS


const EAST_FACES := {"许栋":"xu_dong","周恪":"zhou_ke","陈老五":"chen_laowu","林致远":"lin_zhiyuan","巴尔加斯":"vargas"}
static var _east_faces := {}

static func _east_portrait(id:String)->Texture2D:
	if not _east_faces.has(id):
		var drawing:Dictionary=preload("res://data/east_cast.json").data[id]
		var inks:=PackedColorArray()
		for tone in drawing.portrait_palette.split(" "):inks.append(Color(tone))
		var picture:=Image.create_empty(40,48,false,Image.FORMAT_RGBA8)
		for y in 48:
			var row:String=drawing.portrait[y]
			for x in 40:
				picture.set_pixel(x,y,inks["0123456789abcdef".find(row[x])])
		_east_faces[id]=ImageTexture.create_from_image(picture)
		_east_faces[id].set_meta("hd_subject","cast/"+id)
	return _east_faces[id]

static func for_person(person: String, captain_id := "", region := "") -> Texture2D:
	person = person.strip_edges()
	for patrol_id in Patrol.ROSTER:
		if person == Patrol.ROSTER[patrol_id][0]: return _naval_face(patrol_id)
	if person == "南京守备太监": return preload("res://art/portraits_npc/nanjing_keeper.png")
	if person == "朝廷公家": return preload("res://art/portraits_npc/kyoto_envoy.png")
	if EAST_FACES.has(person):return _east_portrait(EAST_FACES[person])
	if person in ["李光缙","浦野新八郎","新八郎"]: return Profiles.portrait("ming" if person=="李光缙" else "urano")
	var east_resident := ["阿澄", "李寓西", "李美华"].find(person)
	if east_resident >= 0:
		return load("res://art/portraits_npc/resident_%02d.png" % (east_resident + 2))
	if not has_speaker(person):
		return null
	var identity: String = STORY_IDENTITIES.get(person, "")
	if not identity.is_empty():
		var texture := story_art(identity)
		if is_portrait(texture):
			return texture
	for id: String in Profiles.ROWS:
		var profile: Array = Profiles.ROWS[id]
		if person in [profile[0], profile[1]]:
			var texture := story_art(id)
			if is_portrait(texture):
				return texture
			break
	identity = NPC_IDENTITIES.get(person, "")
	if person == "国王" and captain_id == "joao":
		identity = "king_portugal"
	var local := PortPeople.portrait(region, identity if not identity.is_empty() else person, identity == "monk")
	if local != null:
		return local
	var npc := _npc_art(identity, region)
	if npc != null:return npc
	var base := _generated_for_person(person)
	if base!=null and DrawnNames.data.names.has(person):
		return _named_view(base,DrawnNames.data.names[person])
	if base != null and identity.is_empty():
		var role: String = CHAPTER_FACES.get(captain_id, {}).get(person, "")
		if not role.is_empty():return _named_view(base, role)
		if CHAPTER_JOBS.has(person):return _named_view(base, "portraits_npc/" + str(CHAPTER_JOBS[person]))
	if base == null or identity != "server":return base
	# The procedural face also belongs to the officer pool. Tag a separate
	# full-sized atlas view so its other uses never become a tavern server.
	var face_view := AtlasTexture.new()
	face_view.atlas=base
	face_view.region=Rect2(Vector2.ZERO,base.get_size())
	face_view.set_meta("hd_villager",region+":server")
	return face_view


static func for_facility(facility_key: String, region := "") -> Texture2D:
	return for_person(facility_host_name(facility_key, region), "", region)


static func facility_host_name(facility_key: String, region := "") -> String:
	if facility_key == "palace":
		if region == "sakai": return "奉行所与力"
		if region == "port_136": return "宫门侍卫"
	if facility_key == "church" and region in ["istanbul", "basra"]:
		return "清真寺司事"
	return FACILITY_HOSTS.get(facility_key, "")


static func is_portrait(texture: Texture2D) -> bool:
	if texture == null: return false
	if texture.get_size() == Vector2(SIZE): return true
	# The Eastern captains and resident portraits use square close-ups.
	if texture.get_size() != Vector2(72,72): return false
	var path := texture.resource_path
	return path in ["res://art/portraits_npc/nanjing_keeper.png", "res://art/portraits_npc/kyoto_envoy.png",
		"res://art/captains/ming.png", "res://art/captains/urano.png"] \
		or path.match("res://art/portraits_npc/resident_??.png")


static func _npc_art(identity: String, region: String) -> Texture2D:
	if identity.is_empty():
		return null
	var local: Dictionary = REGIONAL_IDENTITIES.get(region, {})
	var path := "res://art/portraits_npc/%s.png" % local.get(identity, identity)
	if ResourceLoader.exists(path, "Texture2D"):
		var texture := load(path) as Texture2D
		if is_portrait(texture):
			return texture
	return null


# These twenty new characters have fixed appearances even without the HD
# overlay. Use a tiny per-character 3-bit RGB display cache from the same
# approved in-game art. Keep the assigned random code for save compatibility
# and fallback. Never replace or annotate a shared procedural face.
const CHAIR_CELLS=preload("res://data/merchant_chair_cells.json")
static var _chairs:={}
static func _chair(subject:String, fallback:Texture2D)->Texture2D:
	if _chairs.has(subject):return _chairs[subject]
	if not CHAIR_CELLS.data.has(subject):return fallback
	var raw:=Marshalls.base64_to_raw(CHAIR_CELLS.data[subject])
	var pixels:=raw.decompress(SIZE.x*SIZE.y*3,FileAccess.COMPRESSION_DEFLATE)
	if pixels.size()!=SIZE.x*SIZE.y*3:return fallback
	var face:=Image.create_from_data(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8,pixels)
	_chairs[subject]=ImageTexture.create_from_image(face)
	return _chairs[subject]


static func _named_view(base:Texture2D, subject:String)->Texture2D:
	if base.has_meta(&"hd_named") and base.get_meta(&"hd_named")==subject:return base
	if base is AtlasTexture and base.has_meta(&"hd_named"):base=generated_face(int(base.get_meta(&"hd_code")))
	var code:=int(base.get_meta(&"hd_code"))
	var token:=subject+"@"+str(code)
	if _named_views.has(token):return _named_views[token]
	var view:=AtlasTexture.new()
	view.atlas=_chair(subject,base)
	view.region=Rect2(Vector2.ZERO,base.get_size())
	view.set_meta(&"hd_named",subject)
	view.set_meta(&"hd_code",code)
	_named_views[token]=view
	return view


static func _generated_for_person(person: String) -> Texture2D:
	if _speaker_codes.has(person):
		return generated_face(_speaker_codes[person])
	var first := posmod(person.hash(), GENERATED_FACE_COUNT)
	# Keep a speaker's slot after probing so two names in the session never share
	# a face code while there are free combinations.
	for offset in GENERATED_FACE_COUNT:
		var slot := (first + offset) % GENERATED_FACE_COUNT
		var code := _code_from_slot(slot)
		if not _assigned_codes.has(code):
			_speaker_codes[person] = code
			_assigned_codes[code] = true
			return generated_face(code)
	return generated_face(_code_from_slot(first))


static func _code_from_slot(slot: int) -> int:
	return 0x8000 + ((slot >> 9) << 12) + (slot & (VARIANTS_PER_BASE - 1))
