extends RefCounted

const Catalog := preload("res://uw2_core/catalog.gd")
const Text := preload("res://story_zh.gd")
const Choreography := preload("res://data/md_choreography.json")
const Common := preload("res://data/guild_court_map.json")
const Routes := preload("res://uw2_core/story/campaign_routes.json")
const Maps := {
	"joao": preload("res://data/joao_story_map.json"), "otto": preload("res://data/otto_opening_map.json"),
	"catalina": preload("res://data/catalina_story_map.json"), "ali": preload("res://data/ali_story_map.json"),
	"pietro": preload("res://data/pietro_story_map.json"), "ernst": preload("res://data/ernst_story_map.json"),
}
const ProjectDialogue := {
	"joao": preload("res://data/joao_crown_story.json"), "otto": preload("res://data/otto_dialogue.json"),
	"catalina": preload("res://data/catalina_dialogue.json"), "ali": preload("res://data/ali_dialogue.json"),
	"pietro": preload("res://data/pietro_dialogue.json"), "ernst": preload("res://data/ernst_dialogue.json"),
}
const ROOMS := ["market", "tavern", "shipyard", "pier", "inn", "palace", "guild", "manor",
	"bank", "shop", "church", "fortune", "manor", "palace"]
const DEFAULT_NAMES := {"joao": ["约翰", "法雷尔"], "otto": ["奥托", "斯宾诺拉"], "catalina": ["卡特琳娜", "艾兰茨"],
	"ali": ["阿里", "维赞"], "pietro": ["皮耶特罗", "康迪"], "ernst": ["恩斯特", "洛佩斯"]}
const PORT_MUSIC := ["iberia", "iberia", "ottoman", "iberia", "iberia", "iberia"]
# Stable presentation keys. They can be resolved by a client without loading
# any portrait resource in the simulation.
const PORTRAITS := {
	"卡洛塔": "carlota", "露琪亚": "lucia", "洛克": "rocco", "洛克·阿莱姆克尔": "rocco", "管家马尔科": "ferrero_steward",
	"马尔科": "ferrero_steward", "莱昂": "leon", "莱昂公爵": "leon", "法雷尔公爵夫人": "mother", "约翰的母亲": "mother",
	"王宫侍从": "palace_attendant", "王宫卫兵": "guard", "吉尔伯特卿": "gilbert", "亨利八世": "henry", "国王": "monarch",
	"葡萄牙国王": "king_portugal", "马修": "matthew", "墨卡托": "mercator", "斯塔滕": "staten", "保拉": "paula",
	"拉迪娅": "radia", "萨利姆": "salim", "萨法": "safa", "夏洛克": "shylock", "苏莱曼大帝": "suleiman",
	"卡米洛": "camillo", "法布里斯": "fabrice", "萨努德": "sanudo", "弗朗科·萨努德": "sanudo", "吉吉": "ghisi",
	"安德烈亚·吉吉": "ghisi", "恩里科": "enrico", "安东尼奥": "antonio", "多明戈": "domingo", "阿尔贝托王太子": "alberto",
	"佩罗": "perot", "马丁内斯侯爵": "martinez", "马丁内斯": "martinez", "鲁道夫": "rudolf", "埃泽基尔司令": "ezekiel",
	"酒馆老板": "tavern_keeper", "酒馆主人": "tavern_keeper", "酒馆掌柜": "tavern_keeper", "酒客": "tavern_patron",
	"港务官": "harbormaster", "码头管理员": "harbormaster", "造船厂老板": "shipwright", "交易所主人": "market_master",
	"公会老人": "guild_elder", "银行职员": "banker", "旅馆老板": "innkeeper", "占卜师": "fortune_teller", "神父": "priest",
}

static var _recordings: Dictionary = _index(Choreography.data.scenes, "scene_id")
static var _rules: Dictionary = _index_routes()


static func _index(rows: Array, column: String) -> Dictionary:
	var indexed := {}
	for row: Dictionary in rows:
		indexed[row[column]] = row
	return indexed


static func _index_routes() -> Dictionary:
	var indexed := {}
	for captain: String in Routes.data.routes:
		indexed[captain] = _index(Routes.data.routes[captain], "id")
	return indexed


static func rule(captain: String, key: String) -> Dictionary:
	return _rules.get(captain, {}).get(key, {})


static func rules(captain: String) -> Array:
	return Routes.data.routes.get(captain, [])


static func encounter(id: String) -> Dictionary:
	return Catalog.plain(Routes.data.battles.get(id, {}))


static func source_counts() -> Dictionary:
	var stages := 0
	var beats := 0
	for captain: String in Maps:
		stages += Text.stages(captain).size()
	for recording: Dictionary in _recordings.values():
		for step: Dictionary in recording.steps:
			beats += int(step.op == "beat")
	return {"messages": Text.total(), "stages": stages, "choreography_scenes": _recordings.size(),
		"choreography_beats": beats, "campaign_maps": Maps.size()}


static func common_spans(group: String, chapter: String, phase: String, args: Dictionary) -> Dictionary:
	if group not in ["guild", "court"]:
		return {}
	var entry: Dictionary = Common.data[group].get(chapter, {}).get(phase, {})
	if entry.is_empty():
		return {}
	var spans: Array = entry.get("spans", [])
	if entry.has("by_nation"):
		var nation: Variant = args.get("nation_id")
		if not Catalog.integer(nation, 0, entry.by_nation.size() - 1):
			return {}
		spans = [entry.by_nation[int(nation)]]
	var rendering := {"spans": spans, "names": {}, "numbers": {}}
	for field: String in ["names", "numbers"]:
		for token: String in entry.get(field, {}):
			var key: String = entry[field][token]
			if not args.has(key):
				return {}
			rendering[field][token] = args[key]
	return Catalog.plain(rendering)


static func compile(captain: String, route: Dictionary, context: Dictionary, token: int) -> Dictionary:
	var stage_kind: String = route.get("stage_kind", "room" if int(context.slot) >= 0 else ("sea" if int(context.port) < 0 else "town"))
	var stage_slot: int = context.slot
	var room: String = ROOMS[stage_slot] if stage_slot >= 0 else ""
	var recording_id: String = route.get("choreography", "")
	var recording: Dictionary = _recordings.get(recording_id, {})
	var beats: Array[Dictionary] = []
	if not recording.is_empty():
		stage_kind = recording.stage_kind
		stage_slot = int(recording.stage_slot)
		room = "" if recording.room_id == null else str(recording.room_id)
		beats = _recorded_beats(captain, recording, context)
	else:
		beats = _mapped_beats(captain, route, context)
	if beats.is_empty():
		beats.append({"source": "transition"})
	for idx in beats.size():
		var beat := beats[idx]
		beat.beat_id = "%d/%d" % [token, idx]
		var by_message: Dictionary = route.get("beat_effects", {})
		beat.on_complete_effects = Catalog.plain(by_message.get(beat.get("rom_id", ""), []))
	var last := beats.back() as Dictionary
	last.on_complete_effects.append_array(Catalog.plain(route.get("effects", [])))
	last.choices = Catalog.plain(route.get("choices", []))
	var bgm := "sea_" + captain if stage_kind == "sea" else str(PORT_MUSIC[int(context.nation)])
	return Catalog.plain({"scene_id": "%s/%s" % [captain, route.id], "token": token, "port_id": int(context.port),
		"slot": int(context.slot), "stage_slot": stage_slot, "stage_kind": stage_kind, "room_id": room,
		"bgm_key": str(route.get("bgm_key", bgm)), "choreography_scene_id": recording_id,
		"visit_id": int(context.visit_id), "return_mode": route.get("return_mode", "resume_counter" if stage_kind == "room" else "release"),
		"cast": recording.get("cast", []), "map": recording.get("map", {}), "beats": beats})


static func _recorded_beats(captain: String, recording: Dictionary, context: Dictionary) -> Array[Dictionary]:
	var beats: Array[Dictionary] = []
	var motion: Array = []
	for step: Dictionary in recording.steps:
		if step.op != "beat":
			motion.append(step)
			continue
		var beat := {"rom_id": str(step.rom_address), "rom_address": str(step.rom_address), "source": str(step.source)}
		if step.dialogue_id != null:
			var line := _line(captain, "%04d" % int(step.dialogue_id), context)
			if not line.is_empty():
				beat = line
				beat.script_address = str(step.rom_address)
		beat.motion_gate = {"steps": motion, "step_id": step.step_id, "requires": step.requires,
			"at": step.at, "rom_frames": step.rom_frames, "confirm_frames": step.confirm_frames}
		beats.append(beat)
		motion = []
	if not motion.is_empty():
		beats.append({"source": "motion", "motion_gate": {"steps": motion}})
	return beats


static func _mapped_beats(captain: String, route: Dictionary, context: Dictionary) -> Array[Dictionary]:
	var beats: Array[Dictionary] = []
	var key: String = route.get("map_scene", "")
	var module: Dictionary = Maps[captain].data
	if captain == "joao":
		module = module.modules.get(route.get("module", "opening"), {})
	var spans: Array = route.get("spans", module.get("scenes", {}).get(key, []))
	var fallback: Array = []
	if route.get("fallback", true) and (captain != "joao" or route.get("module") == "crown"):
		fallback = ProjectDialogue[captain].data.get(key, [])
	var text_group: String = route.get("text_group", captain)
	for idx in maxi(spans.size(), fallback.size() if spans.is_empty() else 0):
		var span: Array = spans[idx] if idx < spans.size() else []
		if span.size() >= 2:
			for number in range(int(span[0]), int(span[1]) + 1):
				var beat := _line(text_group, "%04d" % number, context)
				if beat.is_empty():
					continue
				if span.size() == 4:
					beat.text = "\n".join(str(beat.text).split("\n").slice(int(span[2]), int(span[3]) + 1))
				elif span.size() == 3:
					var paragraphs := str(beat.text).split("\n\n")
					if int(span[2]) < paragraphs.size():
						beat.text = paragraphs[int(span[2])]
				if number in module.get("inline_plates", []) and not str(beat.nameplate).is_empty():
					beat.text = "%s\n%s" % [beat.nameplate, beat.text]
				beats.append(beat)
		elif idx < fallback.size() and not str(fallback[idx]).is_empty():
			beats.append(_project_line(captain, str(fallback[idx]), context))
	return beats


static func _line(group: String, id: String, context: Dictionary) -> Dictionary:
	var row := Text.line(group, id)
	if row.is_empty():
		return {}
	var speaker := Text.render(str(row.speaker), context.given, context.family)
	var names: Dictionary = context.get("names", {})
	if group == "otto" and id in ["0322", "0326"]:
		names = {"名称4": "埃斯特万", "名称3": "奥尔特加"}.merged(names, true)
	return {"rom_id": id, "rom_address": "0x%06X" % int(row.rom), "speaker": speaker,
		"nameplate": Text.render(str(row.plate), context.given, context.family), "portrait_key": _portrait(speaker, context),
		"text": Text.render(str(row.text), context.given, context.family, context.get("numbers", {}), names).replace(" / ", "\n"),
		"source": "story_zh", "text_stage": Text.stage_at(group, id)}


static func _project_line(captain: String, raw: String, context: Dictionary) -> Dictionary:
	var separator := raw.find("　")
	var speaker := raw.left(separator) if separator > 0 and separator < 24 else ""
	var body := raw.substr(separator + 1) if not speaker.is_empty() else raw
	var names: Array = DEFAULT_NAMES[captain]
	var rendered := Text.render(body.replace(str(names[0]), "{玩家名}").replace(str(names[1]), "{称呼}"),
		context.given, context.family, context.get("numbers", {}), context.get("names", {}))
	return {"speaker": speaker, "text": rendered.replace(" / ", "\n"), "portrait_key": _portrait(speaker, context), "source": "project_text"}


static func _portrait(speaker: String, context: Dictionary) -> String:
	for captain: String in DEFAULT_NAMES:
		if speaker == DEFAULT_NAMES[captain][0]:
			return captain
	if speaker == context.given:
		return context.captain
	return str(PORTRAITS.get(speaker, context.get("officer_portraits", {}).get(speaker, "")))
