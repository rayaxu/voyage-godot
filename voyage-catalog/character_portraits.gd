extends RefCounted

const Profiles := preload("res://captain_profiles.gd")
const STORY_IDENTITIES := {
	"卡米洛": "camillo", "洛克": "rocco", "洛克·阿莱姆克尔": "rocco",
	"多明戈": "domingo", "多明戈·马尼亚纳": "domingo",
	"恩里科": "enrico", "恩里科·马廖尼": "enrico",
	"阿尔贝托": "alberto", "莱昂": "leon", "马丁内斯": "martinez",
	"安东尼奥": "antonio", "鲁道夫": "rudolf", "露琪亚": "lucia",
	"斯塔滕": "staten", "墨卡托": "mercator", "保拉": "paula",
	"拉迪娅": "radia", "萨法": "safa", "萨利姆": "salim", "夏洛克": "shylock",
	"苏莱曼大帝": "suleiman", "亨利八世": "henry", "吉尔伯特": "gilbert",
	"马修": "matthew", "马修·罗伊": "matthew",
	"萨努德": "sanudo", "弗朗科·萨努德": "sanudo",
	"吉吉": "ghisi", "安德烈亚·吉吉": "ghisi",
	"佩罗": "perot", "普雷特·佩罗": "perot",
	"法雷尔家管家": "ferrero_steward",
	"马尔科": "ferrero_steward", "管家马尔科": "ferrero_steward",
	"公爵夫人": "mother", "母亲": "mother",
	"露琪亚的母亲": "lucia_mother",
	"约翰的母亲": "mother", "法布里斯": "fabrice",
}


static func story_art(id: String) -> Texture2D:
	if id.is_empty() or not id.is_valid_identifier():
		return null
	var path := "res://art/story/%s.png" % id
	return load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else null


static func for_officer(officer: Dictionary) -> Texture2D:
	var record := int(officer.get("md_record", -1))
	if record>=0 and officer.get("id","")=="md_random_%03d"%record:
		var code := int(officer.get("face_code",-1))
		if code<0x8000 or code>0xdffe:return null
		return generated_face(code)
	if record >= 0 and officer.get("id", "") == "md_crew_%03d" % record:
		var path := "res://art/officers/md_crew_%03d.png" % record
		if ResourceLoader.exists(path, "Texture2D"):
			return load(path) as Texture2D
	return for_person(officer.name)


static var generated_cache := {}
static var generated_layers: Image

static func generated_face(code:int) -> Texture2D:
	if generated_cache.has(code):return generated_cache[code]
	if generated_layers==null:
		generated_layers=preload("res://art/officers/generated_layers.png").get_image()
		generated_layers.convert(Image.FORMAT_RGBA8)
	var face:=Image.create_empty(40,48,false,Image.FORMAT_RGBA8)
	var group: int=(code>>12)-8
	for layer in 4:
		var variant: int=(code>>(3*layer))&7
		var region:=Rect2(40*variant,48*(4*group+layer),40,48)
		face.blend_rect(generated_layers,region,Vector2i.ZERO)
	var texture:=ImageTexture.create_from_image(face)
	generated_cache[code]=texture
	return texture


static func for_person(person: String, captain_id := "") -> Texture2D:
	var identity: String = STORY_IDENTITIES.get(person, "")
	if captain_id == "joao":
		identity = {"母亲": "mother", "国王": "king"}.get(person, identity)
	if not identity.is_empty():
		return story_art(identity)
	for id: String in Profiles.ROWS:
		var profile: Array = Profiles.ROWS[id]
		if person in [profile[0], profile[1]]:
			var portrait := story_art(id)
			return portrait if portrait != null else Profiles.portrait(id)
	return null
