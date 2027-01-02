extends RefCounted
const Regional = preload("res://regional_ships.gd")

# Verified in the MD E040F0DA shop records ($0D851C, $0D8544, $0D8472).
const JoaoDialogue := preload("res://joao_dialogue.gd")
const Finale = preload("res://joao_finale.gd")
const NavalBattle = preload("res://naval_battle.gd")
const FleetContacts = preload("res://sea_fleet_encounters.gd")
const SeaObservation = preload("res://sea_observation.gd")
const SeaHealth = preload("res://sea_health.gd")
const TreasureCharts = preload("res://treasure_charts.gd")
var _excavated_royal: Array[int] = []
var treasure_seed := -1
var _treasure_rows: Array[int] = []
var sea_health := SeaHealth.new()
var sea_item_notice := ""
const FleetCatalog = preload("res://fleet_contacts_catalog.gd")
const FleetYard = preload("res://fleet_shipyard.gd")
const YARD_RIGS := {
	"original": {"name": "船型原配", "wind_class": -1, "note": "恢复该船原有的风向效率"},
	"lateen": {"name": "三角帆装", "wind_class": 5, "note": "逆风时比横帆保留更多推进效率"},
	"square": {"name": "横帆装", "wind_class": 4, "note": "顺风时比三角帆有更高的推进效率"},
}
const Outfitter = preload("res://outfitter.gd")
const GuildJobs = preload("res://guild_jobs.gd")
const GuildCourtDialogue := preload("res://guild_court_dialogue.gd")
const RecruitRoster = preload("res://recruit_roster.gd")
const VoyageExperience = preload("res://voyage_experience.gd")
const SailingWeather = preload("res://sailing_weather.gd")
const MarketRates = preload("res://market_rates.gd")
const Economy = preload("res://economy.gd")
const Letters = preload("res://court_letters.gd")
const Court = preload("res://court.gd")
const Petition=preload("res://royal_petition.gd")
const Diplomacy = preload("res://diplomacy.gd")
const COURT_SHIP_MODELS := ["barcha","hansa_cog","md_ship_02","md_ship_03","md_ship_04","caravela_latina","md_ship_06","brigantine"]
const COURT_REGIONS := ["欧洲","新大陆","西非","东非","中近东","印度","东南亚","东亚"]
const Ali = preload("res://ali_story.gd")
const Catalina = preload("res://catalina_story.gd")
const Otto = preload("res://otto_story.gd")
const Pietro = preload("res://pietro_story.gd")
const Ernst = preload("res://ernst_story.gd")
const Cartography = preload("res://cartography.gd")
const Nagasaki = preload("res://joao_nagasaki.gd")
const Massawa = preload("res://joao_massawa.gd")
const Harbors = preload("res://md_harbors.gd")
const Daily = preload("res://joao_daily.gd")
const VoyageMusic = preload("res://voyage_music.gd")
static var TOWN_IDS := Harbors.town_ids()
const Pursuit = preload("res://joao_pursuit.gd")
const Crown = preload("res://joao_crown_story.gd")
const Seville = preload("res://seville_facilities.gd")
const ITEM_NAMES := {"cat":"猫","ottoman_tax":"奥斯曼免税证","quadrant": "四分仪", "telescope": "望远镜", "rapier": "刺剑", "hairpin": "银发饰", "flamberge": "波刃剑", "sextant":"六分仪","medal_map":Pietro.MEDAL_MAP,"staff_map":Pietro.STAFF_MAP,"medal":Pietro.MEDAL,"staff":"圣者之杖", "crown":"王家宝冠"}
const SHIP := "赫尔墨斯二号"
const LOCATIONS := {
	"summons": "里斯本 · 宅邸外", "inn_intro": "红鲸亭", "street": "里斯本街头",
	"manor": "法雷尔宅邸", "palace": "里斯本王宫", "square": "里斯本", "yard": "造船厂", "church": "教堂",
	"market": "交易所", "guild": "公会", "bank": "银行", "shop": "道具店", "inn": "红鲸亭", "home": "法雷尔宅邸", "pier": "出港所", "sea": "航海", "regional_pier": "出港所", "seville": "塞维利亚", "seville_room": "塞维利亚", "bordeaux": "波尔多", "bordeaux_room": "波尔多", "madeira": "马德拉", "madeira_room": "马德拉", "massawa": "马萨瓦", "massawa_room": "马萨瓦", "basra": "巴士拉", "basra_room": "巴士拉", "istanbul": "伊斯坦布尔", "istanbul_room": "伊斯坦布尔", "nagasaki": "长崎", "nagasaki_room": "长崎"
}
const LISBON_SLOTS := {"inn":1, "pier":3, "home":7, "bank":8, "market":0, "guild":6, "yard":2, "church":10, "shop":9, "palace":5}
const ROOM_ACTION_SLOTS := {"tavern": 1, "lodging": 4, "fortune": 11}
const INTRO_ROOM_SLOTS := {"inn_intro": 1, "manor": 7}
const VISIT_LABELS := {
	"yard": "去造船厂", "church": "去教堂", "market": "去交易所", "guild": "去公会", "shop": "去道具店",
	"inn": "去红鲸亭", "home": "回宅邸", "pier": "去出港所", "bank": "去银行"
}
const DAY_TICKS := 48
const OPENING_TICK := 16
const MOTHER_VISIT_TICK := 44
const NO_DOOR_CELL := Vector2i(-1, -1)
const BANK_SLOT := 8
const BANK_CASH_CAP := 600000000
const CalendarState=preload("res://uw2_core/world_state.gd")
const BANK_ACCOUNT_CAP := CalendarState.SAVINGS_LIMIT
const BANK_DEPOSIT_THRESHOLD := 1000
const BANK_MONTH_LENGTHS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
# ROM $013544 grants February 29 in century years divisible by 100 and not 400.
const BANK_CYCLE_DAYS := 146003
const BANK_EPOCH := 22 * 365 + 1 + 136 # 1522-05-17, measured from 1500-01-01.
const HOLD_SPACE := 80
const STARTING_SUPPLY := 10
const LEGACY_CARGO_SPACE := HOLD_SPACE - 2 * STARTING_SUPPLY
const MAX_BALANCE := 2147483647
const SUPPLY_SCALE := 10
const SUPPLY_NAMES := {"water": "淡水", "food": "粮食", "materials": "资材", "ammo": "炮弹"}
const STARTING_SAILORS := 20
const MAX_SAILORS := 30 # Hermes II's berth limit in the MD hiring counter.
const TAVERN_BOTTLE_PRICE := 3
const TAVERN_BOTTLE_LIMIT := 50
const WAITRESS_VISIT_PRICE := 10
const SHORTAGE_GRACE := 6
const MAX_SHORTAGE_PROGRESS := SHORTAGE_GRACE + 5 # Legacy save counter, not a mortality curve.
const SeaRations = preload("res://sea_rations.gd")
# Scale the Lisbon–Seville path to the captured 35 hours sailing plus dock entry.
const DISTANCE_PER_CLOCK_TICK := 0.654
const FIRST_DEPARTURE_TICK := 36
const STOWAWAY_TRIGGER_DAYS := 3
const STOWAWAY_NOT_STARTED := -1
const STOWAWAY_JOINED := -2
const STOWAWAY_ROSTER_STEP := 17
const DOMINGO := "多明戈·马尼亚纳"
# Japanese MD deck sequence, captured from the third consecutive midnight.
const STOWAWAY_LINES := [
	["洛克", "rocco", "少爷，出事了！我们抓到一个偷渡客。"],
	["约翰", "joao", "洛克，拜托你叫我提督，好吗？"],
	["约翰", "joao", "不过，居然有人偷偷溜上我的船，真是个怪人。"],
	["洛克", "rocco", "现在可不是感叹的时候。喏，就是这家伙。"],
	["偷渡客", "domingo", "疼疼疼！你干什么，粗鲁的家伙！"],
	["洛克", "rocco", "谁粗鲁了，你这小子！"],
	["约翰", "joao", "好了，洛克，住手。喂，你叫什么名字？"],
	["偷渡客", "domingo", "今天是星期几？"],
	["约翰", "joao", "是星期日。"],
	["偷渡客", "domingo", "那就叫多明戈吧。就是星期日。"],
	["约翰", "joao", "你不肯说真名吗？也罢，你既然这么想上这艘船，就留下吧。"],
	["洛克", "rocco", "少爷……不，提督。您是认真的吗？"],
	["洛克", "rocco", "要让这么个来历不明的家伙入伙？"],
	["约翰", "joao", "有什么不好？伙伴多些也热闹。恩里科神父，您觉得呢？"],
	["恩里科", "enrico", "在神面前，人人平等。这或许是神赐予我们的考验。"],
	["洛克", "rocco", "啧，真没办法。喂，小子！"],
	["洛克", "rocco", "提督肯放你一马，让你留在船上。还不快道谢。"],
	["多明戈", "domingo", "谢谢，我很感激。"],
	["约翰", "joao", "不过没有姓也不方便。有了，西班牙语里，‘明天’叫马尼亚纳。"],
	["约翰", "joao", "就用这个姓吧。"],
	["多明戈", "domingo", "好，就这么定了。"],
]
static var MARKET_DATA := preload("res://overseas_registry.gd").markets
const INTRO := ["summons", "inn_intro", "street", "manor"]

var location := "summons"
var notes=preload("res://pilot_notes.gd").new()
var captain_id := "joao"
var player_names := JoaoDialogue.DEFAULT_NAMES.duplicate()
const CAPTAIN_NATIONS := {"ming":7, "urano":8, "joao": 0, "catalina": 1, "otto": 3, "ernst": 5, "pietro": 4, "ali": 2}
func japan_warrant() -> bool:
	return captain_id == "urano" and east.step >= 6 and not east.complete(captain_id)


func stateless() -> bool:
	return captain_id == "urano" and east.step >= 6 and diplomacy.allegiance < 0


var country_id: int:
	get:
		if stateless(): return Court.STATELESS
		if diplomacy.allegiance>=0: return diplomacy.allegiance
		return CAPTAIN_NATIONS.get(captain_id, 0)
var ali := Ali.new()
var economy := Economy.new()
var court := Court.new()
var diplomacy := Diplomacy.new()
var guild_jobs := GuildJobs.new()
var trade_convoys := preload("res://trade_convoys.gd").new()
var market_rates := MarketRates.new()
var recruit_roster := RecruitRoster.new()
var voyage_experience := VoyageExperience.new()
var sailing_weather := SailingWeather.new()
var _storm_announced := false
var storm_impact_notice := false
var weather_notice := ""
var pending_forecast := ""
var campaign := Catalina.new()
var otto := Otto.new()
var pietro := Pietro.new()
var collector_port := 27
var ernst := Ernst.new()
var chart := Cartography.new()
var captain_name: String:
	get: return {"ming":"李光缙","urano":"浦野新八郎","catalina":"卡特琳娜·艾兰茨","ernst":"恩斯特·洛佩斯", "pietro":"皮耶特罗·康迪",
		"ali":"阿里·维赞","otto":"奥托·斯宾诺拉"}.get(captain_id, "约翰·法雷尔")

const East = preload("res://east_voyages.gd")
var east := East.new()
const Isthmus := preload("res://east_isthmus.gd")
var isthmus := Isthmus.new()
const MingTreasure := preload("res://ming_treasure_yard.gd")
var ming_treasure_delivered := false

func start_east(id: String, before_deed:=false) -> void:
	assert(id in East.IDS)
	captain_id = id
	voyage_experience = VoyageExperience.new(id)
	merchant_board.longwind=id=="ming"
	economy.open_overseas()
	market_rates.open_overseas()
	merchant_board.bind_market(economy,market_rates)
	merchant_board.start(_bank_elapsed_days)
	MerchantBoard.World.Wars.sync(self,_bank_elapsed_days)
	discoveries.overseas_enabled = true
	discoveries.set_initial_layout(id)
	discoveries.japan_unlocked = true
	regional_mode = 1
	location = "port_94" if id == "ming" else "port_131"
	chart = Cartography.new(true)
	seville_tick = 16
	_commissioned = true
	_ship = id!="ming" or not before_deed
	_fleet_class = "haicang" if id == "ming" else "red_seal"
	_sailors = 30 if _ship else 0
	_water_tenths = 12 * _sailors
	_food_tenths = 12 * _sailors
	balance = 3600 if id == "ming" else 2200
	if _ship:assign_crew_officer("flagship","accountant","asumi" if id=="urano" else "yuxi")


func receive_longwind()->void:
	if captain_id!="ming" or _ship or east.step!=0:return
	_ship=true
	_fleet_class="haicang"
	_sailors=30
	_water_tenths=12*_sailors
	_food_tenths=12*_sailors
	assign_crew_officer("flagship","accountant","yuxi")

func start_ali() -> void:
	captain_id="ali"
	voyage_experience = VoyageExperience.new(captain_id)
	discoveries.set_initial_layout(captain_id)
	discoveries.japan_unlocked=true
	location=str(TOWN_IDS.find_key(2))
	seville_tick=16

func start_otto() -> void:
	captain_id = "otto"
	voyage_experience = VoyageExperience.new(captain_id)
	discoveries.set_initial_layout(captain_id)
	discoveries.japan_unlocked = true
	location = str(TOWN_IDS.find_key(29))
	seville_tick = 16

func start_catalina() -> void:
	captain_id = "catalina"
	voyage_experience = VoyageExperience.new(captain_id)
	discoveries.set_initial_layout(captain_id)
	discoveries.japan_unlocked = true
	location = "seville_room"
	seville_tick = 16
	seville_slot = 2
	# JP enters the yard before the first street walk. Its visit
	# consumes a normal door draw, charged only on returning outside.
	_begin_facility_visit(2,"seville",_draw_facility_cost(2))
	campaign._open(1,2)

func start_pietro() -> void:
	captain_id = "pietro"
	voyage_experience = VoyageExperience.new(captain_id)
	discoveries.set_initial_layout(captain_id)
	discoveries.japan_unlocked = true
	location = str(TOWN_IDS.find_key(8))
	seville_tick = 16

func start_ernst() -> void:
	captain_id = "ernst"
	voyage_experience = VoyageExperience.new(captain_id)
	location = "port_33"
	seville_tick = 16
	chart.trained = true
	discoveries.changan_locked = true

func at_workshop() -> bool:
	return location.ends_with("_room") and seville_slot == 7 and Cartography.MASTERS.has(current_port_id()) and facility_open(7)

func workshop_tuition() -> int:
	if captain_id=="otto" and otto.promise_penalty:return 0
	var aptitudes: Array = discoveries.STARTS.data[captain_id].aptitudes.duplicate()
	if voyage_experience.crew_training.has(captain_id) or voyage_experience.combat_bonus.slice(1,4).max() > 0:
		for i in 3: aptitudes[i] = captain_attribute(i+1)
	return Cartography.tuition(aptitudes)

func captain_attribute(index:int) -> int:
	if captain_id=="otto" and otto.promise_penalty and index in range(6):return 10
	var base := int(SHORE_RECORDS.data[captain_id].attributes[index])
	if index in range(6): base = mini(100, base + int(voyage_experience.combat_bonus[index]))
	if index < 4 and voyage_experience.crew_training.has(captain_id):
		base = mini(100, base + int(voyage_experience.crew_training[captain_id].bonus[index]))
	if index==6:return maxi(50,base-raid_charm_loss) if raid_charm_loss>0 else base
	if index==7:
		var luck_base := 100 if _church_gift == "donated" else base
		if devotion_luck >= 0: luck_base = devotion_luck
		return maxi(0, luck_base - raid_luck_loss)
	return base

func sailing_captain_profile() -> Vector2i:
	return Vector2i(captain_attribute(1),captain_attribute(7))


@warning_ignore("integer_division")
func explore_village() -> Dictionary:
	var result := discoveries.explore(_sailors,captain_attribute(7),captain_attribute(3),captain_attribute(5),voyage_experience.combat)
	if result.status == "found":
		court.record_discovery(discoveries.village_id)
		notes.findings[str(discoveries.village_id)]=_bank_elapsed_days
	if result.has("casualty_rate"):
		result.crew_lost = _village_crew_losses(int(result.casualty_rate))
	return result


var raid_food := 0
var raid_charm_loss := 0
var raid_luck_loss := 0
const TAVERN_HOSTS = preload("res://data/md_tavern_hosts.json")
# MD officer records 69–78, excluding passengers outside the assigned officer slots.
const STORY_OFFICERS = preload("res://data/md_story_officers.json")
const OfficerPortraits := preload("res://character_portraits.gd")
const OfficerProfiles := preload("res://captain_profiles.gd")
# Age, nationality and skill bits from the matching records in the reference person table.
const STORY_OFFICER_DETAILS := {
	"md_crew_069": [65, 0, 20], "md_crew_070": [24, 0, 2], "md_crew_071": [17, 0, 1],
	"md_crew_072": [20, 1, 20], "md_crew_073": [26, 1, 20], "md_crew_075": [27, 3, 20],
	"md_crew_076": [31, 4, 18], "md_crew_077": [37, 5, 16], "md_crew_078": [19, 2, 20],
}
const ADMIRAL_SKILLS := {"ming":18, "urano":17, "joao": 1, "catalina": 4, "otto": 4, "ernst": 24, "pietro": 16, "ali": 3}
const DeckDuties := preload("res://deck_duties.gd")
const OFFICER_POST_LABELS := {"sailmaster":"操帆手", "helmsman":"操舵手", "watchman":"瞭望手", "cook":"主厨", "carpenter":"船匠", "artillerist":"炮击手", "assault":"冲锋队长", "doctor":"船医", "admiral": "提督", "captain": "舰长", "vice": "副官",
	"accountant": "会计", "navigator": "首席航海士", "reserve": "候补", "candidate": "来客"}
const OFFICER_SKILL_NAMES := ["测量", "制图", "炮术", "会计", "交涉", "操帆"]
const STARTING_VICE := {"catalina":"弗朗科·萨努德","otto":"马修","pietro":"卡米洛","ernst":"斯塔滕","ali":"萨利姆"}
const PARTNER_LUCK := [
	"你的同伴似乎命中多灾。", "你的同伴近来运势欠佳。", "你的同伴运势平平。",
	"你的同伴是个有福之人。", "好强的运势！这份好运也会助你一臂之力。"
]
const PARTNER_LOYALTY := [
	"再这样下去，这位同伴恐怕会离你而去。", "这位同伴对你没什么好感。",
	"这位同伴开始向你敞开心扉了。", "这位同伴开始对你怀有忠心。", "这位同伴对你忠心不二。"
]
var _choosing_fortune_partner := false
var host_affection := {}
var _host_conversation_port := -1
var _tavern_service := ""
var _tavern_quantity := 1
var _tavern_ship := -1
var _shared_finding_today := false
var devotion_luck := -1
var prayed_this_visit := false
# Japanese MD $952FE, port entries with religious facility type 2.
const MOSQUE_PORTS := [2,4,5,18,19,20,21,22,25,72,73,74,75,76,77,78,79,80]
const LIFE_FORTUNES := [
	"可怕……我从你的面相中看到了凶兆。难道你注定要与不幸为邻吗？",
	"你的运势看来不太好。千万小心意外。",
	"你的运势很平常。人生要靠自己开拓。",
	"你是个有福气的人。往后要对自己有信心。",
	"多么旺盛的运势！你的人生看来前途无量。",
]

func lucia_missing() -> bool:
	return captain_id == "joao" and current_port_id() == 0 and massawa.stage >= Massawa.LISBON_TAVERN and finale.stage < Finale.COUNCIL


func local_host() -> Dictionary:
	if lucia_missing(): return {}
	var port := current_port_id()
	for host: Dictionary in TAVERN_HOSTS.data:
		var flags := int(host.flags)
		if int(host.port) == port and flags & 8 and not (flags & 64):
			return host.merged({"name": "露琪亚"}, true) if port == 0 else host
	return {}


func fleet_officers() -> Array[Dictionary]:
	var members := _base_officers().filter(func(officer: Dictionary) -> bool: return not trade_convoys.owns_officer(officer.id))
	for i in members.size():
		members[i] = voyage_experience.officer_record(members[i])
		var detail:Array=STORY_OFFICER_DETAILS.get(members[i].id,[])
		if not detail.is_empty() and not members[i].has("skills"): members[i]=members[i].merged({"skills":detail[2]})
	return members


func _base_officers() -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	for name: String in crew_names:
		if name == East.MEIHUA.name and east.meihua_aboard(captain_id):
			members.append(East.MEIHUA.duplicate(true))
		elif name=="林致远" and captain_id=="ming":
			members.append(East.NAVIGATOR.duplicate(true))
		elif STORY_OFFICERS.data.has(name):
			var actor: Dictionary = STORY_OFFICERS.data[name]
			# JP FF1795 onward contains wages in units of 10, parallel to
			# FF1777. Only apply the two-unit default to verified story slots.
			if actor.id in ["md_crew_069", "md_crew_070", "md_crew_071", "md_crew_072",
					"md_crew_075", "md_crew_076", "md_crew_077", "md_crew_078"]:
				actor = actor.merged({"wage":20})
			members.append(actor)
	members.append_array(recruit_roster.officers())
	members.append_array(merchant_board.officers())
	return members


func fortune_partners() -> Dictionary:
	var options := {}
	for officer: Dictionary in fleet_officers():
		options[officer.id] = [officer.name, int(officer.stats.get("运气", 0)), officer.loyalty]
	return options


# MD JP: the helm checks the flagship's vice officer, not the admiral.
func can_navigate_to_port() -> bool:
	var vice: Dictionary = weather_officers().get("vice", {})
	if vice.is_empty(): return false
	var record: Array = STORY_OFFICER_DETAILS.get(vice.id, [])
	var mask := int(vice.get("skills", record[2] if not record.is_empty() else 0))
	return mask >= 0 and (mask & 16) != 0


func weather_officers() -> Dictionary:
	var officers := {}
	var vice := crew_officer("flagship","vice")
	var navigator := crew_officer("flagship","navigator")
	for member: Dictionary in fleet_officers():
		if member.id == vice: officers["vice"] = member
		elif member.id == navigator: officers["navigator"] = member
	return officers


func weather_luck() -> int:
	var highest := captain_attribute(7)
	for member: Dictionary in weather_officers().values():
		highest = maxi(highest, int(member.stats.get("运气",0)))
	return highest


func weather_reporter() -> Dictionary:
	var officers := weather_officers()
	var vice: Dictionary = officers.get("vice",{})
	var reporter: Dictionary = officers.get("navigator",{})
	if not vice.is_empty() and (reporter.is_empty() or int(vice.stats["直觉"]) > int(reporter.stats["直觉"])):
		reporter = vice
	return reporter


func _weather_forecast(event: String) -> String:
	var reporter := weather_reporter()
	if reporter.is_empty() or sailing_weather._roll(100) > int(reporter.stats["直觉"]):
		return "瞭望员　云势不对，这是暴风雨的前兆。" if event == "warning" else ""
	return "%s　%s" % [reporter.name, weather_report_text(event, reporter)]


func weather_report_text(event: String, reporter: Dictionary) -> String:
	if event == "warning": return "提督，云势不对。这是暴风雨的前兆。"
	var words: String
	if int(reporter.stats["知识"]) < 70:
		words = "提督，我总有种不好的预感。"
	else:
		match event:
			"calm_warning": words = "提督，海上气氛不对，可能快要没风了。"
			"fog_warning": words = "提督，风里带着潮气，可能要起雾了。"
	return words


func partner_reading(partner: Array) -> String:
	return "%s\n%s\n%s" % [partner[0], PARTNER_LUCK[clampi(int(partner[1]),0,100)/25],
		PARTNER_LOYALTY[clampi(int(partner[2]),0,100)/25]]


func love_fortune() -> String:
	var host := local_host()
	if host.is_empty():
		return "只要你还在这座港口，爱神就不会向你微笑。"
	var affection := int(host_affection.get(str(current_port_id()), 0))
	if affection < 50:
		return "你得有所行动。只是一味沉默，谁也赢不来爱情。"
	if affection < 80:
		return "继续努力吧。这样下去，你的心意终会得到回应。"
	return "一位名叫%s的姑娘，似乎已经对你动了心。" % host.name


func _offer_host_conversation(options: Array[Dictionary]) -> void:
	if not _at_tavern_counter():
		return
	var host := local_host()
	if host.is_empty() or captain_id == "catalina": return
	if _host_conversation_port != current_port_id():
		_offer(options, "host_visit", "请%s喝一杯 · %d 金币" % [host.name, WAITRESS_VISIT_PRICE])
		return
	_offer(options, "host_leave", "结束交谈")
	var has_story := false
	for site: Dictionary in discoveries.village_records():
		if discoveries.has_finding(int(site.id)):
			has_story = true
			_offer(options, "host_story_%d" % int(site.id), "讲述发现 · " + str(site.finding))
	if not has_story:
		_offer(options, "host_no_story", "聊聊航海发现")
	for item_name: String in inventory:
		var record := Outfitter.identify(item_name)
		if int(record.get("kind", -1)) in [10, 11] and item_name != "王家宝冠":
			_offer(options, "host_gift_%d" % record.id, "把%s送给%s" % [item_name, host.name])


@warning_ignore("integer_division")
func _share_host_finding(id: int) -> void:
	var host := local_host()
	var site := discoveries.village_data(id)
	var gain := int(site.importance) / 10 + 1
	var keen_listener := ((int(host.flags) >> 4) & 3) >= 2
	if keen_listener: gain *= 2
	if keen_listener or not _shared_finding_today:
		var key := str(current_port_id())
		host_affection[key] = mini(100, int(host_affection.get(key, 0)) + gain)
		_shared_finding_today = true
	last_receipt = "你向%s讲起了发现%s的经过。" % [host.name, site.finding]


func _give_host_gift(id: int) -> void:
	var host := local_host()
	var record := Outfitter.item(id)
	var preference := (int(host.flags) >> 4) & 3
	var gain := mini(int(record.detail), 10)
	if preference == 3 or preference == int(record.kind) - 10:
		gain *= 2
	var key := str(current_port_id())
	host_affection[key] = mini(100, int(host_affection.get(key, 0)) + gain)
	inventory.erase(record.name)
	last_receipt = "%s收下了%s。" % [host.name, record.name]


func life_fortune() -> String:
	var reading: String = LIFE_FORTUNES[captain_attribute(7) / 25]
	var expected_flag: int = {"joao":0,"catalina":6,"otto":3,"ali":2}.get(captain_id,-1)
	if expected_flag >= 0 and fleet_flag() != expected_flag:
		return reading + "\n你最好恢复原来的国籍。继续留在现在的国籍，很难有新的进展。"
	var category := "冒险"
	var fame := adventure_fame
	var threshold := 40000
	if captain_id == "ali":
		category = "贸易"
		fame = economy.trade_fame
	elif captain_id in ["catalina","otto"]:
		category = "海盗"
		fame = piracy_fame
		threshold = 30000
	if fame < threshold: reading += "\n再提高你的%s声望吧。新的命运之门会为你打开。" % category
	return reading

func career_fortune() -> String:
	var xp := voyage_experience.remaining_experience()
	var reading := "你的航海等级还差 %d 点经验就能提升。\n战斗等级还差 %d 点经验。" % [xp.x, xp.y]
	if fleet_flag() == Diplomacy.PIRATE_FLAG: return reading
	# Fortune-teller's own rank table at $953CA in the Japanese MD.
	const FAME_BY_RANK := [500,2000,4500,8000,12500,18000,24500,32000,40000,0]
	var fame := maxi(adventure_fame, maxi(piracy_fame, economy.trade_fame))
	var needed := int(FAME_BY_RANK[_court_rank()]) - fame
	if needed > 0: return reading + "\n想获得下一个爵位，你还需要 %d 点声望。" % needed
	return reading + "\n我还从水晶球里看到，一位贵人正在找你。"

func eastern_temple(port:=-1)->bool:
	var place:=current_port_id() if port<0 else port
	return preload("res://port_people.gd").has_temple(place)

func at_worship_counter() -> bool:
	if location == "church":
		return _enrico and country_id != 2 and (not _second_church_visit or _church_gift != "pending" or _sea_days > 0) and facility_open(10)
	return location.ends_with("_room") and seville_slot == 10 and facility_open(10) and ((current_port_id() in MOSQUE_PORTS) == (country_id == 2))

func _gain_devotion_luck(amount: int) -> void:
	devotion_luck = mini(100, captain_attribute(7) + amount)
	raid_luck_loss = 0

@warning_ignore("integer_division")
func _donate_at_worship(amount: int) -> bool:
	if amount < 0 or amount > balance: return false
	if amount == 0: return true
	var ratio := balance / amount
	if ratio <= 10 and amount >= 100 * (1 + sailing_weather._roll(5)):
		_gain_devotion_luck(11 - ratio)
	balance -= amount
	last_receipt = "多谢施主。此款自当用来赈济贫苦。" if eastern_temple() else "谢谢您的善意。这些钱会用来帮助穷人。"
	return true

@warning_ignore("integer_division")
func _village_crew_losses(rate: int) -> int:
	var total := 0
	for index in cargo_ships():
		var crew := _sailors if index==0 else int(fleet_prizes[index-1].staff)
		var lost := crew * rate / 100
		if index==0:_sailors -= lost
		else: _set_escort_crew(fleet_prizes[index-1], crew - lost)
		total += lost
	return total

func raid_village() -> Dictionary:
	if discoveries.village_id<0 or raid_food>0:return {}
	raid_food = 20 + 10*sailing_weather._roll(5)
	var lost := 0
	if sailing_weather._roll(4)==0:
		lost = _village_crew_losses(discoveries.village_loss_rate(captain_attribute(5),voyage_experience.combat))
	raid_charm_loss += clampi(captain_attribute(6)-50,0,2)
	raid_luck_loss += mini(captain_attribute(7),2)
	discoveries.hospitality = 0
	return {"food":raid_food,"lost":lost}

func load_raid_food(index: int, barrels: int) -> bool:
	if discoveries.village_id<0 or barrels<=0 or barrels>raid_food or index not in cargo_ships() or barrels>ship_hold_space(index):return false
	# The MD transfer screen commits both stocks in whole barrels.
	for kind: String in ["water","food"]:
		var stock := ship_supply(index,kind)
		_set_ship_supply(index,kind,stock - stock % SUPPLY_SCALE)
	_set_ship_supply(index,"food",ship_supply(index,"food")+barrels*SUPPLY_SCALE)
	raid_food -= barrels
	return true

func entertain_village() -> bool:
	for index in cargo_ships():
		var food_stock := ship_supply(index,"food")
		var cost := discoveries.entertain(food_stock)
		if cost>0:
			_set_ship_supply(index,"food",food_stock-cost)
			return true
	return false

var balance := 0


static func receivable_cash(cash: int, amount: int) -> int:
	return mini(maxi(0, BANK_CASH_CAP - cash), maxi(0, amount))


func credit_cash(amount: int) -> int:
	var credited := receivable_cash(balance, amount)
	balance += credited
	return credited


var bank_account: int:
	get: return _bank_hundreds * 100 + _bank_coins
var _bank_hundreds := 0
var _bank_coins := 0
var _bank_elapsed_days := 0
var inventory: Array[String] = []
var cargo: Dictionary = {} # ROM goods IDs serialized as decimal strings.
@warning_ignore("integer_division")
var water: int:
	get: return _water_tenths / SUPPLY_SCALE
@warning_ignore("integer_division")
var food: int:
	get: return _food_tenths / SUPPLY_SCALE
var sailors: int:
	get: return _sailors
var voyage_lost: bool:
	get: return _voyage_lost or fleet_defeated or (finale.stage == Finale.LOST and finale.scene.is_empty()) or pursuit.stage == 15 or (massawa.stage == Massawa.LOST and massawa.scene.is_empty())
var sea_event_active: bool:
	get: return _stowaway_step >= 0
# Use the same ships, portions and units (tenths of a barrel) as _issue_rations.
# Only count complete days, without rounding the fleet's remaining stock first.
# Crew, watch, the cook and any infestation are held at their current values.
func sailing_supplies() -> Dictionary:
	var water_left := 0
	var food_left := 0
	var water_need := 0
	var food_need := 0
	var spoilage := 0
	var cook := deck_bonus("cook")
	for index in cargo_ships():
		var grain := ship_supply(index, "food")
		var portion := _ship_ration(index, "food", cook)
		water_left += ship_supply(index, "water")
		food_left += grain
		water_need += _ship_ration(index, "water", cook)
		food_need += portion
		if sea_health.rats:
			spoilage += clampi(grain - portion, 0, SUPPLY_SCALE)
	# Custom rules can turn consumption off. A missing stock still causes
	# shortages in SeaRations.issue, even when the normal portion costs zero.
	var days := -1
	if _sailors == 0 or water_left <= 0 or food_left <= 0:
		days = 0
	else:
		if water_need > 0:
			days = floori(float(water_left) / water_need)
		if food_need + spoilage > 0:
			var food_days := floori(float(food_left) / (food_need + spoilage))
			days = food_days if days < 0 else mini(days, food_days)
	return {"water":water_left, "food":food_left, "days":days,
			"water_need":water_need, "food_need":food_need, "spoilage":spoilage,
			"crew":_fleet_crew_count(), "manned":_sailors > 0}


func supply_warning(stock: Dictionary) -> String:
	if not is_at_sea(): return ""
	if _sailors == 0: return "水手已全部倒下"
	if stock.water == 0 and stock.food == 0: return "水粮已尽"
	if stock.water == 0: return "淡水已尽"
	if stock.food == 0: return "粮食已尽"
	if stock.water < stock.water_need and stock.food < stock.food_need: return "水粮不足一日"
	if stock.water < stock.water_need: return "淡水不足一日"
	if stock.food < stock.food_need: return "粮食不足一日"
	return ""


var supply_alert: String:
	get:
		return supply_warning(sailing_supplies()) if is_at_sea() else ""

var supply_notice: String:
	get:
		var alert := supply_alert
		if alert.is_empty(): return ""
		if _sailors == 0: return alert + "。"
		return alert + "，请尽快靠港补给。"

var departure_notice: String:
	get:
		if not _can_use_departure_counter(): return ""
		var unstaffed := _ship_without_navigation_watch()
		if not unstaffed.is_empty(): return "%s没有操船水手，请招募水手或调整分工后再出港。" % unstaffed
		if _least_supply() < _minimum_departure_supply():
			# Purchases are in whole barrels. A rounded total can hide
			# a small deficit, so quote the actual top-up at the pier.
			var needed := _minimum_departure_supply()
			var top_up := PackedStringArray()
			for kind in ["water","food"]:
				var lack := needed - fleet_supply(kind)
				if lack > 0:
					top_up.append("%s %d 桶" % [SUPPLY_NAMES[kind], ceili(float(lack) / SUPPLY_SCALE)])
			return "出港前还需补充%s。" % "、".join(top_up)
		if not _departure_confirmation: return ""
		var losses := _castoff_losses()
		if losses.y > 0 and losses.y == _sailors:
			return "出港所职员　船长，旗舰上只剩 %d 名水手了。士气这么低，一开船就会全倒下。还要出港吗？" % _sailors
		var at_risk := losses.x
		if at_risk > 0:
			var storm := "外海还有暴风雨的风险。" if departure_storm_risk() else ""
			return "出港所职员　船上士气太低，照此配给，开船时恐有 %d 名水手倒下。%s还要出港吗？" % [at_risk, storm]
		if departure_storm_risk():
			var supply := "补给也不多。" if _least_supply() < 10 * _fleet_crew_count() else ""
			return "出港所职员　外海有起暴风雨的风险。先检查船身，备好圣香油。%s还要出港吗？" % supply
		var crew := _fleet_crew_count()
		var order:=MerchantBoard.Showdown.mark(merchant_board)
		if not order.is_empty():
			var consequences:=MerchantBoard.Agreement.warning(self,order.id)
			return "出港所职员　%s商会的 %d 艘船已在港外列阵。粮水可用 %d 天，出港应战吗？\n%s"%[merchant_board.label(order.id),order.ships,floori(float(_least_supply())/maxi(1,crew)),consequences]
		if _least_supply() < 10 * crew: return "出港所职员　补给不多，确定要出港吗？"
		@warning_ignore("integer_division")
		var days := _least_supply() / crew
		# MD JP 042972 shows six months only above 180, not at 180.
		if days > 180: return "出港所职员　可以航行六个月以上。要出港吗？"
		return "出港所职员　大约可以航行 %d 天。要出港吗？" % days
var crew_names: Array[String]:
	get:
		if captain_id in East.IDS:
			var hands: Array[String] = [captain_name, "阿澄" if captain_id=="urano" else "李寓西"]
			if _ship and east.meihua_aboard(captain_id):
				hands.append(East.MEIHUA.name)
			if captain_id=="ming" and east.step>=11:hands.append("林致远")
			return hands
		if captain_id == "otto":
			var officers: Array[String] = [captain_name]
			if otto.stage >= Otto.SCOUT or otto.scene=="matthew_joins": officers.append("马修")
			return officers
		if captain_id == "ali":
			var members: Array[String] = [captain_name]
			if ali.stage >= Ali.SUBSCRIPTIONS:members.append("萨利姆")
			return members
		if captain_id == "catalina":
			var members: Array[String] = [captain_name]
			if _ship: members.append("弗朗科·萨努德")
			if campaign.stage>=Catalina.JOAO_RUMOR:members.append("安德烈亚·吉吉")
			if campaign.stage >= Catalina.LISBON_INN and campaign.stage <= Catalina.CEUTA: members.append("露琪亚")
			return members
		if captain_id == "pietro":
			var party: Array[String] = [captain_name]
			if _ship: party.append("卡米洛")
			if pietro.stage == Pietro.HOME: party.append("法布里斯·法雷尔")
			return party
		if captain_id == "ernst":
			var members: Array[String] = [captain_name]
			if _ship: members.append("斯塔滕")
			if ernst.stage >= Ernst.WITH_PAULA: members.append("保拉")
			return members
		var names: Array[String] = ["约翰·法雷尔"]
		if _commissioned:
			names.append("洛克·阿莱姆克尔")
		if _enrico:
			names.append("恩里科·马廖尼")
		if crown.stage != 6 and (_stowaway_step == STOWAWAY_JOINED or _stowaway_step >= STOWAWAY_ROSTER_STEP):
			names.append(DOMINGO)
		return names
var ship_name: String:
	get:
		if _ship and _yard_fittings.get("flagship", {}).has("name"):
			return str(_yard_fittings.flagship.name)
		if _ship and captain_id == "otto": return "巴克斯号" if _fleet_class == "bacchus" else "辛普尔顿号"
		return {"ming":"长风号","urano":"片羽丸","ali":"萨瓦尼号","catalina":campaign.chosen_ship,"ernst":"墨卡托号","pietro":"猎鹰号"}.get(captain_id,SHIP) if _ship else ""
var _commissioned := false
# Cash arrives before equipment and the scene's final transition.
# A legacy save beyond this point may still have the grant pending.
var _opening_grant_paid:=false

func _opening_grant(amount:int, finishing:bool)->void:
	if not _opening_grant_paid:credit_cash(amount)
	_opening_grant_paid=not finishing

var _ship := false
var _enrico := false
var _tavern_gift := false
var farewell_page := -1
const FAREWELL_PAYMENT_PAGE := 15
const FAREWELL_LINES := [
	"老板娘　约翰少爷，到底出了什么事？满城都在议论呢。",
	"露琪亚　你真的要出海了？",
	"约翰　是啊，这是我们法雷尔家的传统。",
	"约翰　不过，出海的钱还没着落呢。",
	"露琪亚　那你就当个吟游诗人赚钱吧！我来唱歌。",
	"老板娘　露琪亚，别说傻话了。",
	"老板娘　约翰少爷，这里有一千枚金币。请您拿去用吧。",
	"洛克　嘿，看这酒馆生意冷清，你倒攒下了不少私房钱啊。",
	"老板娘　我们酒馆生意冷清，还真是对不住您了！",
	"老板娘　来，约翰少爷，请收下吧。",
	"约翰　不，这钱我不能收。我现在可还不起。",
	"老板娘　不要紧的。",
	"老板娘　公爵原本不让我说，其实这钱是他托我保管的。",
	"老板娘　他说，要是约翰少爷来了，就交给您。",
	"约翰　父亲他……",
	"洛克　不过，拿这些钱出海，还是少了点。",
	"洛克　对了，少爷，去找夫人商量商量怎么样？",
	"约翰　这可办不到。我连家门都进不去了。",
	"露琪亚　什么呀，我替你捎个口信就是了。",
	"约翰　喂，露琪亚！",
	"洛克　怎么样？她怎么说？",
	"露琪亚　她想让你晚上十点到午夜之间去宅邸。",
	"老板娘　那就去旅馆住下，请他们晚上十点叫你出发。",
	"老板娘　想自己定时间，他们问你早上八点出发好不好时，选取消就行了。",
	"约翰　谢谢你，露琪亚。谢谢您，卡洛塔。",
]
var _visited_mother := false
var mother_page := -1
const MOTHER_LINES := [
	"母亲　约翰，你父亲都告诉我了。",
	"母亲　他竟然要你立刻离开这个家，真够狠心的。",
	"约翰　请别担心。我一定会找到祭司王约翰的国度，回到您身边。",
	"洛克　夫人，这是法雷尔家的人命里注定要做的事。",
	"洛克　对了，提督……啊，不，公爵大人，听说他和哪位贵族起了争执？",
	"母亲　是啊，我听说他和马丁内斯侯爵意见不合。",
	"洛克　这就是症结了。公爵大人因此走不开，离不了国。",
	"洛克　依我看，他正需要一位出色的提督替他出海。",
	"母亲　哎呀，洛克，真看不出你心思这么灵。",
	"洛克　那是，我跟公爵大人多少年了。",
	"洛克　不管怎么说，少爷肯出海，总算有了长进。",
	"洛克　要锻炼男子汉，还有什么地方比船上更好？",
	"母亲　既然如此，约翰就托付给你了。",
	"母亲　还有，约翰，露琪亚都告诉我了。你正为出海的盘缠发愁吧？",
	"母亲　事情来得突然，我没来得及准备金币。这个你拿去吧。",
	"母亲　这件银发饰，是你父亲当年送给我的。",
	"母亲　把它卖了，换些盘缠。别告诉你父亲。",
	"母亲　约翰，一路上千万小心。愿上帝保佑你。",
]
var _church_gift := "pending"
var _second_church_visit := false
var _departed := false
var trade_lesson_seen := false
var sailing_lesson_seen := false
# Player-chosen supply harbor names belong to this campaign, never the shared ROM catalog.
var harbor_aliases: Dictionary = {}


func can_name_harbor() -> bool:
	return location == "regional_pier" and regional_id >= 0 and regional_id < discoveries.PORTS.data.size() and bool(discoveries.PORTS.data[regional_id].supply)


func set_harbor_alias(value: String) -> bool:
	if not can_name_harbor() or not _valid_harbor_alias(value): return false
	var key := str(regional_id)
	if value == str(discoveries.PORTS.data[regional_id].name):
		harbor_aliases.erase(key)
	else:
		harbor_aliases[key] = value
	return true


static func _valid_harbor_alias(value: String) -> bool:
	if value.is_empty() or value != value.strip_edges() or value.length() > 8: return false
	for i in value.length():
		var ch := value.unicode_at(i)
		if ch < 32 or ch == 127 or ch in [0x2028,0x2029]: return false
	return true


var yard_lesson_seen := false
var merchant_lesson_seen := false
var daily_visits: Dictionary = {}
var _departure_confirmation := false
var _water_tenths := 0
var _food_tenths := 0
var sea_ration_percent := {"food": 100.0, "water": 100.0}
var _sailors := 0
var _shortage_progress := 0
var crew_morale: Dictionary = {}
var _voyage_lost := false
const CATALINA_PRIZE_ID := "md-catalina-royal"
var prize_ship_name := "":
	get:
		var vessel := _first_royal()
		return str(vessel.name) if not vessel.is_empty() else prize_ship_name
var _sea_days := 0
var _sea_distance := 0.0
var _departure_day := 0
var _continuous_sea_days := 0
var _stowaway_step := STOWAWAY_NOT_STARTED
var discoveries := preload("res://adventure_fame.gd").new()
var massawa := Massawa.new()
var nagasaki := Nagasaki.new()
var finale := Finale.new()
var naval: NavalBattle
var fleet_battle: NavalBattle
var fleet_contacts := FleetContacts.new(FleetCatalog.voyages(), recruit_roster, economy)
var fleet_defeated := false
# Part of the next tactical battle seed. A bridge session ends on reload.
var battle_sequence := 0
const MOORING_LIMIT := 10
var fleet_prizes: Array[Dictionary] = []
var moored_ships: Dictionary = {}
var _fleet_hull := -1
var _fleet_ammo := -1
var _fleet_guns := -1
var _fleet_class := ""
# Keep the hull's old ID and movement while it carries the flag. An isthmus
# rental temporarily replaces the fleet, but the parked hull still owns its ID.
var _flagship_berth := {}
const Raids = preload("res://merchant_raids.gd")
const MerchantBoard = preload("res://merchant_board.gd")
var merchant_board:=MerchantBoard.new()
const MerchantRealm = preload("res://merchant_realm.gd")
var merchant_realm := MerchantRealm.new()
const CanalProjects := preload("res://canal_projects.gd")
var canal_projects := CanalProjects.new()


func canal_mask() -> int:
	return canal_projects.active_mask(_bank_elapsed_days)


func canal_pier_project() -> String:
	if not at_supply_pier() or not _story_quiet():
		return ""
	return canal_projects.project_at_port(current_port_id())
var regional_mode := 0
var _regional_hunt_paid := false
var _fleet_yard := FleetYard.Shipyard.new()
var _used_yard_sold := {}
var _loaded_sale_vessel := ""
var _flagship_successor := ""
var _yard_fittings := {}
var _earned_piracy_fame := 0
var prize_captain := "":
	get:
		var vessel := _first_royal()
		if vessel.is_empty(): return prize_captain
		var id := crew_officer(vessel.id, "captain")
		return str({"md_crew_070":"enrico","md_crew_069":"rocco"}.get(id, ""))
var pursuit := Pursuit.new()
var crown := Crown.new()
var equipped_weapon := ""
var equipped_armor := ""
var adventure_fame: int:
	get: return mini(50000, chart.fame + discoveries.total() + guild_jobs.adventure_bonus + (1000 if pietro.stage >= Pietro.STAFF_COMMISSION else 0) + (5000 if pietro.stage >= Pietro.ZIPANG_MESSAGE else 0) + (1000 if crown.stage >= 5 else 0) + (5000 if massawa_restored() else 0) + (Nagasaki.DEPARTURE_FAME if nagasaki.stage == Nagasaki.COMPLETE else 0))
var piracy_fame: int:
	get:
		return clampi(_earned_piracy_fame + _story_piracy_fame() - guild_jobs.piracy_loss, 0, NavalBattle.MAX_PIRACY_FAME)
var collector_contract := false
# Coordinates are reachable water cells adjoining the ROM harbor symbol.
# Food quotes are one-barrel transactions measured by measure_regional_piers.py.
static var REGIONAL_PIERS := Harbors.regional_piers()
var regional_id := -1
# Last sea cell before entering port. Older saves use the chart's default berth.
var dock_cell: Array = []


func remember_berth(position: Vector2) -> void:
	var id := current_port_id()
	var port: Dictionary = discoveries.PORTS.data[id]
	# The JP fleet retains both 1/60-cell offsets even when changing
	# flagships in port. Keep the three-field format for integral berths.
	var cell := position.floor()
	var fraction := Vector2i(((position-cell)*60.0).round())
	var exact := cell+Vector2(fraction)/60.0==position and fraction.x<60 and fraction.y<60
	if not exact:cell=position.round()
	if absf(cell.x - port.x) <= 2 and absf(cell.y - port.y) <= 2:
		dock_cell = [id, int(cell.x), int(cell.y)]
		if exact and fraction!=Vector2i.ZERO:dock_cell.append_array([fraction.x,fraction.y])
	else:
		dock_cell = []


var identity_armed := false
var tavern_page := -1
var tavern_seen := false
var shipyard_lead_seen := false
var last_action_notice := ""
var last_recruit_feedback: Dictionary = {}
var last_receipt := "":
	set(value):
		last_receipt = value
		last_action_notice = value
var door_denied_notice := ""
var facility_return_cell := NO_DOOR_CELL
var _denied_facility_slot := -1
var _visit_sequence := 0
var _active_visit: Dictionary = {}
var market_haggle_price := Callable()
var market_trade_blocked := false
var _forced_entry_cost_ticks := -1
# A Game must never draw its next visit from unrelated UI, archive or test
# instances. Old saves bootstrap once from an already persisted game word.
var _facility_word := -1
# Optional source of the pre-draw word, shared by deterministic input replays.
# The other systems consuming the MD global random stream still run separately.
var facility_seed_source := Callable()
const MISSING_LINES := [
	"洛克　提督，有件事我一直放心不下。",
	"约翰　怎么了，洛克？",
	"洛克　刚才在码头上，我听到了一个奇怪的传闻。",
	"洛克　也不知道是真是假。听说葡萄牙的王储最近失踪了。",
	"约翰　什么？阿尔贝托殿下失踪了？",
	"约翰　要是真的，这事可非同小可……",
	"恩里科　王室和法雷尔公爵家都有不少仇敌。",
	"恩里科　国外有西班牙和奥斯曼帝国，国内还有奉行门阀主义的马丁内斯侯爵……",
	"洛克　对了，提督，您见过阿尔贝托殿下吧？",
	"约翰　见过，不过那是很久以前的事了。",
	"约翰　他和我不一样，做什么都很认真。我们俩其实不太谈得来。",
	"约翰　可他真心为葡萄牙的将来着想，这点我很佩服。",
	"约翰　咦，多明戈呢？怎么没见到他？",
	"洛克　说不定是去旅馆了吧。",
	"约翰　我还是有点担心。我先回旅馆看看。",
]
var seville_tick := OPENING_TICK
var seville_slot := -1


static var FOREIGN_TOWNS := Harbors.foreign_towns()
static var PORT_DOORS := Harbors.door_tables()

func foreign_port() -> String:
	var port := location.trim_suffix("_room")
	return port if port in FOREIGN_TOWNS else ""

func facility_steps() -> Dictionary:
	var steps := {}
	var town := foreign_port()
	if town.is_empty() and location != "regional_pier":
		town = "lisbon"
	if PORT_DOORS.has(town):
		var doors: Dictionary = PORT_DOORS[town].data
		for key: String in doors:
			var pair: Array = doors[key]
			steps[int(key)] = Vector2i(int(pair[0]), int(pair[1]))
	elif town == "seville":
		for slot in Seville.STEPS.size():
			steps[slot] = Seville.STEPS[slot]
	return steps

func facility_name(slot: int, target_port:=-1) -> String:
	var place:=current_port_id() if target_port<0 else target_port
	var alias:=preload("res://east_landmarks.gd").address(place,slot)
	if not alias.is_empty():return alias
	if place == Harbors.SANTA_BARBARA:
		if slot == 2:return "滩边船坞"
		if slot == 3:return "汲水码头"
		if slot == 4:return "聚落会客处"
	if slot == 10 and eastern_temple(place):return "佛寺"
	if slot == 10 and place in MOSQUE_PORTS: return "清真寺"
	if slot == 7 and place in [9,18,27,34]: return "收藏家宅邸"
	if captain_id in ["catalina","otto"] and place == 1 and slot == 7: return "司令室"
	if slot == 7 and Cartography.MASTERS.has(place): return Cartography.MASTERS[place] + "的地图工房"
	if place == TOWN_IDS.massawa and slot == 7:
		return "王宫" if massawa.stage >= Massawa.SIEGE_RUMOR else "西南宅邸"
	return "收藏家宅邸" if place == 27 and slot == 7 else Seville.NAMES[slot]

func massawa_restored() -> bool:
	return massawa.stage in [Massawa.FAREWELL, Massawa.COMPLETE]

func has_reached_ending() -> bool:
	if captain_id in East.IDS: return east.complete(captain_id)
	return ali.is_complete() or finale.is_complete() or ernst.is_complete() or pietro.is_complete() or campaign.is_complete() or otto.is_complete()


func current_port_id() -> int:
	if location == "regional_pier": return regional_id
	return int(TOWN_IDS.get(foreign_port(), 0))

func _audience_pending() -> bool:
	return location == "massawa_room" and seville_slot == 7 and massawa.stage in [Massawa.RETURN_AUDIENCE, Massawa.SIEGE_RUMOR, Massawa.DEFENSE_AUDIENCE, Massawa.CORONATION]

func facility_open(slot: int) -> bool:
	return facility_steps().has(slot) and _facility_open_at(slot, _facility_tick(slot))


func _facility_open_at(slot: int, tick: int) -> bool:
	if not Seville.is_open(slot, tick):
		return false
	if slot != 7:
		return not Harbors.exterior_only(current_port_id(), slot)
	return _residence_open(tick)


func _residence_open(tick: int) -> bool:
	if captain_id == "joao" and current_port_id() == 0:
		if location in ["street", "manor"] or (tavern_seen and crown.stage in [2, 4]):
			return true
		if nagasaki.stage == Nagasaki.TO_NAGASAKI:
			return true
		if massawa.stage == Massawa.COMPLETE and nagasaki.stage == Nagasaki.WAITING:
			return true
		if massawa.stage == Massawa.PIETRO_REQUEST or not Massawa.lisbon_scene(massawa.stage, massawa.al_tip_armed, massawa.battles_completed).is_empty():
			return true
		if finale.stage in [Finale.LETTER, Finale.SAKAI_VISIT, Finale.RETURN_LISBON]:
			return true
		return not _departed and _tavern_gift and not _visited_mother and tick >= MOTHER_VISIT_TICK
	if captain_id=="otto" and current_port_id()==1 and otto.stage==Otto.APPOINTMENT and not otto.challenged:return true
	if captain_id=="ali" and current_port_id()==0:return ali.stage==Ali.DUCHESS
	if captain_id == "catalina":
		if foreign_port() == "seville": return campaign.stage <= Catalina.SEIZURE
		if foreign_port() == "lisbon": return campaign.stage in [Catalina.PEROT_TIP, Catalina.FIFTEEN_THOUSAND, Catalina.CAPTIVE, Catalina.LISBON_MANOR]
		if foreign_port() == "massawa": return campaign.stage >= Catalina.AKSUM
	if captain_id == "pietro" and foreign_port() == "lisbon": return pietro.stage >= Pietro.SPONSOR
	if captain_id == "ernst" and current_port_id() == Ernst.CHANG_AN: return ernst.stage >= Ernst.FIND_HOME
	if foreign_port() == "sakai": return finale.stage == Finale.SAKAI_VISIT
	if foreign_port() == "massawa":
		return massawa.stage in [Massawa.FIRST_AUDIENCE, Massawa.PIETRO_PLAN, Massawa.RETURN_AUDIENCE, Massawa.SIEGE_RUMOR, Massawa.DEFENSE_AUDIENCE, Massawa.PIETRO_DELIVERY, Massawa.CORONATION, Massawa.FAREWELL, Massawa.COMPLETE]
	return foreign_port() == "bordeaux" or Harbors.mansion_open(current_port_id())


static func _room_slot(room: String, slot: int) -> int:
	if room.ends_with("_room"):
		return slot
	return int(LISBON_SLOTS.get(room, INTRO_ROOM_SLOTS.get(room, -1)))


func _visit_is_current() -> bool:
	return not _active_visit.is_empty() and int(_active_visit.port_id) == current_port_id() \
		and int(_active_visit.slot) == _room_slot(location, seville_slot)


func _facility_tick(slot := -1) -> int:
	if _visit_is_current() and not _active_visit.clock_committed and (slot == -1 or slot == int(_active_visit.slot)):
		return int(_active_visit.entry_tick)
	return seville_tick


func _begin_facility_visit(slot: int, street: String, cost: int) -> void:
	_visit_sequence += 1
	market_trade_blocked = false
	_reset_tavern_service()
	var place := daily_place()
	if not place.is_empty() and cost > 0:
		daily_visits[place] = int(daily_visits.get(place, 0)) + 1
	_active_visit = {"visit_id": _visit_sequence, "port_id": current_port_id(), "slot": slot,
		"entry_day": _bank_elapsed_days, "entry_tick": seville_tick, "entry_cost": cost,
		"clock_committed": cost == 0, "return_cell": facility_steps().get(slot, NO_DOOR_CELL),
		"return_location": street, "greeting": Daily.visit_greeting(captain_id, place, _visit_sequence,
			int(daily_visits.get(place, 0)), _bank_elapsed_days, seville_tick)}

	if slot==4 and street=="square" and captain_id=="joao" and _commissioned and not _departed:
		_active_visit.greeting=_lisbon_lodging_greeting()


func _lisbon_lodging_greeting() -> Dictionary:
	# MD JP $DDCC6 uses EB 00 0003. The VM at $55D8E draws once
	# from the entry seed, before any time spent sleeping or shopping.
	var seed_value:=Ernst.event_seed(calendar_date(_bank_elapsed_days),_facility_tick(4),
		voyage_experience.navigation,voyage_experience.navigation_xp)
	var draw:=(seed_value*0x5d588b65+1)&0xffffffff
	var index:=((draw>>8)&0x7fff)%3
	var line:=JoaoDialogue.text("opening","lisbon_lodging",index,"",player_names)
	var speaker:=line.get_slice("　",0)
	return {"visit_id":_visit_sequence,"speaker":speaker,"text":line.trim_prefix(speaker+"　"),
		"plate":"","index":index,"count":3}


func _finish_facility_visit(wake_tick := -1, embarking := false) -> void:
	var cost := 0
	market_trade_blocked = false
	_reset_tavern_service()
	if not _active_visit.is_empty():
		facility_return_cell = _active_visit.return_cell
		if not _active_visit.clock_committed:
			cost = int(_active_visit.entry_cost)
		_active_visit = {}
	if wake_tick >= 0:
		var previous_day := _bank_elapsed_days
		_advance_bank_calendar(1)
		# Waiting overnight gets a new draw on the next passage. The facility
		# RNG is tracked separately from the sea weather RNG.
		if _bank_elapsed_days > previous_day:
			sailing_weather._roll(1)
		seville_tick = wake_tick
		sailing_weather.begin_day(_bank_elapsed_days, wake_tick)
	elif embarking:
		# A successful departure doesn't return to the street.
		# The JP clock is unchanged until the first sea tick.
		return
	elif seville_tick + cost >= DAY_TICKS:
		_advance_bank_calendar(1)
		seville_tick = 0
	else:
		seville_tick += cost


func _return_from_facility(wake_tick := -1) -> void:
	var street := foreign_port() if location.ends_with("_room") else "square"
	if _visit_is_current():
		street = _active_visit.return_location
	else:
		facility_return_cell = facility_steps().get(_room_slot(location, seville_slot), NO_DOOR_CELL)
		_active_visit = {}
	_finish_facility_visit(wake_tick)
	location = street
	seville_slot = -1
	diplomacy.cancel_asylum()


func _ticks_until_open(slot: int) -> int:
	for ticks in range(1, DAY_TICKS + 1):
		if _facility_open_at(slot, (seville_tick + ticks) % DAY_TICKS):
			return ticks
	return 0


func _deny_door(message: String) -> void:
	door_denied_notice = message
	last_receipt = message


# $2A162 calls $766E(3) and adds one. The global RNG at $7636
# ($FFA950) is distinct from the scenario VM's inn greeting draw.
static func _next_facility_word(word:int) -> int:
	return (word*0x41c64e6d+0x3039)&0xffffffff


static func facility_entry_cost(seed_word:int) -> int:
	return 1+((_next_facility_word(seed_word)>>16)&0x7fff)%3


func _try_enter_facility(slot: int) -> bool:
	if not facility_steps().has(slot):
		return false
	if not _facility_open_at(slot, seville_tick):
		if _ticks_until_open(slot) > 0:
			_denied_facility_slot = slot
			_deny_door("%s现在不营业。港内时间 %s。" % [facility_name(slot), Seville.clock_text(seville_tick)])
		else:
			_deny_door("%s的门锁着，暂时无法进入。" % facility_name(slot))
		return true
	if slot == 5 and _guard_blocks_palace():
		return true
	var street := location
	if street in FOREIGN_TOWNS or slot == 4:
		location = (street if street in FOREIGN_TOWNS else "lisbon") + "_room"
		seville_slot = slot
	elif street == "summons":
		location = "inn_intro"
	elif street == "street":
		location = "manor"
	else:
		location = str(LISBON_SLOTS.find_key(slot))
	_begin_facility_visit(slot, street, _draw_facility_cost(slot))
	_on_facility_entry(slot)
	return true


func _draw_facility_cost(slot: int) -> int:
	if _forced_entry_cost_ticks>=0:return clampi(_forced_entry_cost_ticks,1,3)
	if facility_seed_source.is_valid():
		return facility_entry_cost(int(facility_seed_source.call(slot,seville_tick)))
	if _facility_word<0:
		_facility_word=treasure_seed if treasure_seed>=0 else int(sailing_weather.seed)&0xffffffff
	_facility_word=_next_facility_word(_facility_word)
	return 1+((_facility_word>>16)&0x7fff)%3


func _on_facility_entry(slot: int) -> void:
	if slot == 10:
		prayed_this_visit = false
		if location == "church" and _enrico:
			_second_church_visit = true
	if slot == 3 and _stowaway_step == STOWAWAY_JOINED and adventure_fame >= 2000:
		identity_armed = true
	var tick := _facility_tick(slot)
	if slot == 1 and location in ["bordeaux_room", "madeira_room"] and identity_armed and not tavern_seen and tick >= 16 and tick <= 35:
		tavern_page = 0
	if slot in [2, 3, 5, 7]:
		_check_crown_entry()
	_check_pursuit_entry()
	if slot == 3 and at_supply_pier():
		_announce_court_invitation(3)
	if slot == 6 and Court.issuer_at(current_port_id()) >= Court.MING:
		_announce_court_invitation(6)


func _wait_for_opening(slot: int) -> bool:
	var ticks := _ticks_until_open(slot)
	if ticks == 0:
		return false
	var arrival := seville_tick + ticks
	if arrival >= DAY_TICKS:
		_advance_bank_calendar(1)
	seville_tick = arrival % DAY_TICKS
	if _room_slot(location, seville_slot) != slot:
		return _try_enter_facility(slot)
	_on_facility_entry(slot)
	return true


func consume_notice() -> String:
	var notice := last_action_notice
	last_receipt = ""
	return notice


func _appointment_ticks() -> int:
	if not location.ends_with("_room"):return 0
	var now:=_bank_elapsed_days*48+seville_tick
	if captain_id=="catalina" and campaign.stage==Catalina.LISBON_INN and campaign.investigation_step==1 and current_port_id()==0 and seville_slot==4:
		return maxi(0,campaign.due_tick-now)
	if captain_id=="otto" and otto.stage==Otto.MEETING and current_port_id()==otto.meeting_port and seville_slot==1:
		return maxi(0,otto.due-now)
	return 0

func inn_port_information() -> String:
	var state := economy.port_state(current_port_id())
	if state.is_empty():
		return ""
	var owner: int = state.owner
	var status := "中立港" if owner == Economy.NEUTRAL else "%s同盟港" % Court.COUNTRY_NAMES[owner]
	var lines: Array[String] = ["%s · %s" % [port_display_name(), status]]
	for nation in Court.COUNTRY_IDS:
		lines.append("%s　%d%%" % [Court.COUNTRY_NAMES[nation], state.shares[nation]])
	return "\n".join(lines)

func street_conversations() -> Dictionary:
	if location==Harbors.SANTA_TOWN and seville_tick>=8 and seville_tick<40:
		return {"santa_current":{"position":Vector2i(9,15),"stand":Vector2i(8,15),"name":"领舟人"}}
	if foreign_port() == "port_29" and not location.ends_with("_room") and seville_tick >= 8 and seville_tick < 40:
		return {"street_permit_tip": {"position": Vector2i(3, 16), "stand": Vector2i(2, 16)}}
	return {}

func calendar_text() -> String:
	var date := calendar_date(_bank_elapsed_days)
	return "%d年%d月%d日" % [date.x, date.y, date.z]

func port_display_name() -> String:
	return "阿克苏姆" if foreign_port() == "massawa" and massawa_restored() else str(discoveries.PORTS.data[TOWN_IDS[foreign_port()]].name)

func title_text() -> String:
	if location == "regional_pier": return _snapshot_port_name(regional_id) + " · 出港所"
	if location.ends_with("_room"):
		return port_display_name() + " · " + facility_name(seville_slot)
	return port_display_name() if location in FOREIGN_TOWNS else str(LOCATIONS[location])


func location_kind() -> String:
	if location in FOREIGN_TOWNS: return "foreign_street"
	if location.ends_with("_room"): return "foreign_room"
	return location

const OPENING_PAGES := {
	"pier_crown": "恩里科　提督，得赶快带殿下去王宫。",
	"summons": "洛克　少爷！约翰少爷！又跑到哪儿去了？\n约翰　要是让洛克逮住，又得听他念叨半天。好久没去了，去红鲸亭坐坐吧。",
	"inn_intro": "露琪亚　约翰，你用鲁特琴伴奏，我来唱，好吗？\n老板娘　露琪亚，你跟公子说话也这么随便！约翰少爷，府上的洛克正到处找您呢。",
	"street": "约翰　看来躲不过了。我这就回家看看，父亲究竟有什么事。",
	"manor": "莱昂　约翰，书本上的东西你已经学得够多了。出海去，替我找到传说中的祭司王约翰王国。你的船在造船厂。\n莱昂　洛克，我把他交给你。海上该怎样掌船、怎样带人，你尽管教他。",
	"square": "从港区可去造船厂领船，也可以到教堂拜访神父。",
	"yard_delivered": "赫尔墨斯二号已交付。这艘三角帆卡拉维尔船在港内等你。",
	"yard_offer": "洛克　老师傅，公爵的船可完工了？\n造船师　赫尔墨斯二号早就备好了！跟莱昂公爵当年出海的第一艘船一样，挂三角帆，手生也容易掌舵。",
	"church_completed": "恩里科已在长崎踏上传教之旅。",
	"church_recruit": "司祭　这位是方济各会派来的恩里科神父。教廷希望他去日本传教，想请你载他一程。\n约翰　日本？父亲说那是远东海上的美丽岛国。可我连伊比利亚都没离开过啊。\n恩里科　哪怕要走上几年也没关系。请带我去日本吧。",
	"church_gift": "司祭　约翰少爷，恩里科神父就托付给您了。还有，这些金币请收下，贴补些出海的费用吧。",
	"church_joined": "恩里科已加入船队，将随约翰一同出航。",
	"market_no_ship": "交易所老板　您有了船，再来找我吧。",
	"shop_rapier": "店员为约翰留了一柄刺剑，作为启航的赠礼。",
	"inn_mother": "露琪亚答应替约翰给母亲捎个口信。",
	"inn_present": "红鲸亭的老板娘和露琪亚都在。",
	"home_done": "约翰已经向母亲道过别了。",
	"home_invitation": "露琪亚捎来了回话。母亲请约翰在晚上十点到午夜之间来宅邸。",
	"home_closed": "宅邸的门安静地关着。",
	"pier_no_ship": "洛克提醒约翰，先到造船厂接收公爵为他订造的船。",
	"pier_after_nagasaki": "船队已备妥，可以出港。",
	"pier_no_enrico": "赫尔墨斯二号已就绪。出发前，先到教堂与恩里科神父会合。",
	"pier_no_cash": "洛克　少爷，咱们身上一枚金币都没有。红鲸亭的老板娘跟公爵是老相识，也许能帮得上忙。\n出港所职员　打算现在启航吗？",
	"pier_ready": "赫尔墨斯二号已备妥。洛克和恩里科都在船上。",
	"bordeaux_inn": "旅馆老板　多明戈？他刚跟一个人匆匆往造船厂那边去了。",
	"seville_manor": "洛克　提督，这座宅邸上了锁，我们进不去。",
	"church_accept": "约翰　谢谢您。那我就不客气了。",
	"church_donate": "约翰　司祭，我不能收您这么贵重的金币。请替我捐给那些生活困苦的人吧。\n司祭　您真是位虔诚的人。愿上帝保佑您。",
	"church_decline": "约翰　不行，我不能再给您添麻烦了。\n司祭　您真是位谦逊的人。",
}


func _opening_line(scene: String) -> String:
	return _opening_dialogue(scene, 0, OPENING_PAGES[scene])


func _opening_dialogue(scene: String, page: int, fallback: String) -> String:
	return JoaoDialogue.text("opening", scene, page, fallback, player_names) if captain_id == "joao" else fallback


func narrative_text() -> String:
	if captain_id in East.IDS: return east.hint(self)
	if not ali.scene.is_empty():
		if ali.scene in ["first_sultan", "second_sultan"]:
			return ali.text(economy.allied_port_count(2))
		return ali.text()
	if captain_id=="ali" and ali.stage==Ali.RAISE_FUNDS and location.ends_with("_room") and seville_slot==8 and current_port_id()==13:return "夏洛克给宅邸的报价是 %d 块金锭（%d 金币）。" % [ali.quotation,ali.quotation*10000]
	if not otto.scene.is_empty(): return otto.text()
	if not campaign.scene.is_empty():return campaign.text()
	if not pietro.scene.is_empty(): return pietro.text()
	if not ernst.scene.is_empty(): return ernst.text()
	if captain_id != "joao" and location == "sea": return ship_name + "正在航行。"
	if not finale.scene.is_empty(): return finale.text(player_names)
	if finale.is_complete(): return "约翰·法雷尔航海记　完"
	if not nagasaki.scene.is_empty(): return nagasaki.text(player_names)
	if massawa.is_battle():
		return "海战　旗舰已抵达战场边缘，可以撤退。" if massawa.at_battle_edge else "海战　还需机动 %d 次才能抵达战场边缘。" % massawa.edge_steps_remaining
	if not massawa.scene.is_empty(): return massawa.text(player_names)
	if pursuit.stage == 16 and pursuit.scene.is_empty():
		return "海战　十回合内未分胜负。选择机动，拉开与敌舰的距离。"
	if _choosing_royal():
		var available := _royal_places()
		if not available: return "洛克　没有空余船位或可以任命的船长了。"
		return "洛克　还能收编 %d 艘皇家桨帆船。每艘耐久 60，火炮 30，货舱 260，随船水手 32 名。" % available
	if not pursuit.scene.is_empty(): return pursuit.text(player_names)
	if not crown.scene.is_empty(): return crown.text(player_names)
	if at_workshop():
		if chart.client == current_port_id(): return "已签订测绘契约。已绘 %d 格，本次可报告 %d 格。" % [chart.surveyed, chart.pending]
		if not chart.trained: return "绘图师可以教授制图术。航海术、知识、直感三项能力均须达到 75。"
		return "绘图师愿意接受你在海上测绘的成果。"
	if location == "pier" and crown.stage == 2: return _opening_line("pier_crown")
	if location == "palace": return _court_status()
	if tavern_page >= 0: return _opening_dialogue("missing", tavern_page, MISSING_LINES[tavern_page])
	if farewell_page >= 0: return _opening_dialogue("farewell", farewell_page, FAREWELL_LINES[farewell_page])
	if mother_page >= 0: return _opening_dialogue("mother", mother_page, MOTHER_LINES[mother_page])
	var guild_line := _guild_room_dialogue()
	if not guild_line.is_empty(): return guild_line
	match location_kind():
		"summons": return _opening_line("summons")
		"inn_intro": return _opening_line("inn_intro")
		"street": return _opening_line("street")
		"manor": return _opening_line("manor")
		"square": return _opening_line("square")
		"yard":
			return _opening_line("yard_delivered") if _ship else _opening_line("yard_offer")
		"church":
			if nagasaki.stage == Nagasaki.COMPLETE: return _opening_line("church_completed")
			if not _enrico:
				return _opening_line("church_recruit")
			if _second_church_visit and _church_gift == "pending" and _sea_days == 0:
				return _opening_line("church_gift")
			return _opening_line("church_joined")
		"market": return "" if _ship else _opening_line("market_no_ship")
		"bank": return "" if at_bank() else "门关着。港内时间　" + Seville.clock_text(seville_tick)
		"shop":
			if _may_claim_rapier(): return _opening_line("shop_rapier")
			var tick := _facility_tick(9)
			if not Outfitter.is_open(tick): return "门关着。港内时间　" + Seville.clock_text(tick)
			return "今夜柜台开放特别库存。" if Outfitter.is_night(tick) else "道具店柜台正在营业。"
		"inn":
			if _visited_mother: return ""
			return _opening_line("inn_mother") if _tavern_gift else _opening_line("inn_present")
		"home":
			if _visited_mother:
				return _opening_line("home_done")
			if _tavern_gift:
				return _opening_line("home_invitation")
			return _opening_line("home_closed")
		"pier":
			if not _ship: return _opening_line("pier_no_ship")
			if nagasaki.stage == Nagasaki.COMPLETE: return _opening_line("pier_after_nagasaki")
			if not _enrico: return _opening_line("pier_no_enrico")
			if balance == 0 and not _departed:
				return _opening_line("pier_no_cash")
			return _opening_line("pier_ready")
		"sea": return "赫尔墨斯二号正在航行。"
		"foreign_street": return calendar_text() + "　" + Seville.clock_text(seville_tick)
		"foreign_room":
			if location in ["bordeaux_room","madeira_room"] and seville_slot == 4 and tavern_seen and not shipyard_lead_seen and crown.stage == 0:
				return _opening_line("bordeaux_inn")
			if _at_collector():
				return "你已与这位收藏家签订独家报告契约。" if collector_contract and collector_port == current_port_id() else "收藏家想与你签订契约，由你向他报告旅途中发现的事物。"
			if captain_id == "joao" and location == "seville_room" and seville_slot == 7: return _opening_line("seville_manor")
			if not facility_open(seville_slot): return "门关着。港内时间　" + Seville.clock_text(seville_tick)
			if seville_slot == 5: return _court_status()
			return ""
	return ""


func actions() -> Array[Dictionary]:
	if not ali.scene.is_empty() or ali.is_complete():return ali.actions()
	if fleet_battle != null:
		if not str(fleet_battle.snapshot().result).is_empty(): return [{"id": "fleet_finish", "label": "确认海战结算"}]
		return fleet_battle.actions()
	if otto.is_complete(): return []
	if otto.duel != null or otto.battle != null or not otto.scene.is_empty(): return otto.actions(balance)
	if campaign.is_complete():return []
	if not campaign.scene.is_empty() or campaign.battle != null or campaign.duel != null:return campaign.actions()
	if pietro.is_complete(): return []
	if not pietro.scene.is_empty(): return pietro.actions()
	if ernst.is_complete(): return []
	if not ernst.scene.is_empty(): return ernst.actions()
	if finale.is_complete(): return []
	if finale.is_battle() and naval != null: return naval.actions()
	if finale.is_duel() or not finale.scene.is_empty(): return finale.actions()
	if not nagasaki.scene.is_empty(): return nagasaki.actions()
	if massawa.is_battle():
		if massawa.at_battle_edge: return [{"id":"massawa_retreat", "label":"下令撤退"}]
		return [{"id":"massawa_maneuver", "label":"驶向战场边缘"}]
	if not massawa.scene.is_empty(): return massawa.actions()
	if _choosing_royal() and _royal_places() == 0:
		return [{"id":"leave_prize", "label":"结束收编"}]
	if pursuit.is_sea_scene() or not pursuit.scene.is_empty(): return pursuit.actions()
	if not crown.scene.is_empty(): return crown.actions()
	var result: Array[Dictionary] = []
	if diplomacy.requested_asylum >= 0 and _court_issuer() == diplomacy.requested_asylum:
		_offer_court_actions(result)
		if result.is_empty(): _offer(result,"court_asylum_cancel","撤回申请")
		return result
	if _choosing_fortune_partner:
		var members := fortune_partners()
		for id: String in members:
			_offer(result, "read_partner_" + id, str(members[id][0]))
		_offer(result, "cancel_partner", "结束占卜")
		return result
	if _host_conversation_port >= 0 and _host_conversation_port == current_port_id():
		_offer_host_conversation(result)
		if not result.is_empty(): return result
	if mother_page >= 0:
		_offer(result, "mother_next", "继续")
		return result
	if farewell_page >= 0:
		_offer(result, "farewell_next", "继续")
		return result
	if tavern_page >= 0:
		_offer(result, "missing_next", "继续")
		return result
	if _at_tavern_counter():
		_offer_tavern_services(result)
		if not _tavern_service.is_empty():
			# Match the room's real exit. act("back") resolves to to_street abroad.
			_offer(result, "to_street" if location.ends_with("_room") else "back", "回到港区")
			return result
	match location_kind():
		"summons", "inn_intro": _offer(result, "next", "继续")
		"street": _offer(result, "go_home", "回家见父亲")
		"manor": _offer(result, "accept", "领命，与洛克同行")
		"square":
			if _ship or crown.stage in [2, 3] or nagasaki.stage == Nagasaki.TO_NAGASAKI: _offer(result, "palace", "去王宫")
			for id in VISIT_LABELS:
				_offer(result, id, VISIT_LABELS[id])
			_offer(result, "lodging", "去旅馆")
		"yard":
			if not _ship: _offer(result, "take_ship", "接收赫尔墨斯二号")
			elif not facility_open(2): _offer(result, "wait_open", "等到开门")
		"market":
			if not facility_open(0): _offer(result, "wait_open", "等到开门")
		"church":
			if not _enrico and not _departed: _offer(result, "recruit", "邀请神父同行")
			elif _sea_days == 0 and _second_church_visit and _church_gift == "pending":
				_offer(result, "accept_gift", "收下 1,000 金币")
				_offer(result, "donate_gift", "托司祭捐给穷人")
				_offer(result, "decline_gift", "婉谢赠礼")
		"shop":
			if _at_outfitter() and _may_claim_rapier():
				_offer(result, "get_rapier", "领取赠礼 · 刺剑")
			if not _at_outfitter():
				_offer(result, "wait_open", "等到开门")
		"inn":
			if not facility_open(1):
				_offer(result, "wait_open", "等到开门")
			elif not _tavern_gift:
				_offer(result, "tavern_gift", "向酒馆的朋友道别")
		"home":
			if _tavern_gift and not _visited_mother:
				if _facility_tick(7) >= MOTHER_VISIT_TICK:
					_offer(result, "night_visit", "拜别母亲")
				elif not _departed:
					_offer(result, "wait_open", "等到夜间拜别母亲")
		"pier", "regional_pier":
			if location == "regional_pier" and TOWN_IDS.find_key(regional_id) != null:
				_offer(result, "enter_harbor_town", "沿小径进入聚落" if regional_id==Harbors.SANTA_BARBARA else "进入港口街区")
			_offer_departure(result, "出港")
		"sea":
			if sea_event_active: _offer(result, "sea_event_next", "继续")
		"guild":
			if not facility_open(6):
				_offer(result, "wait_open", "等到开门")
		"bank":
			if not at_bank():
				_offer(result, "wait_open", "等到开门")
		"palace":
			if not facility_open(5): _offer(result, "wait_open", "等到开门")
			_offer(result, "back", "回到港区")
		"foreign_street":
			if current_port_id()==Harbors.SANTA_BARBARA:
				_offer(result,"santa_return_shore","沿小径返回补给岸")
			for id: String in street_conversations():
				_offer(result, id, "向领舟人请教潮流" if id=="santa_current" else "和路人聊聊免税证")
			if finale.stage == Finale.DEPARTURE and current_port_id() == finale.south_port:
				if _bank_elapsed_days < finale.rendezvous_day or seville_tick > Finale.LAST_DEPARTURE_TICK:
					_offer(result, "wait_rendezvous", "在港内等到次日上午九点")
				elif seville_tick < Finale.FIRST_DEPARTURE_TICK:
					_offer(result, "wait_rendezvous", "在港内等到今天上午九点")
			for slot in facility_steps():
				_offer(result, "door_%d" % slot, "去" + facility_name(slot))
			if not (location in ["bordeaux","madeira"] and crown.stage == 1):
				_offer_departure(result, "离开" + port_display_name())
		"foreign_room":
			if current_port_id()==Harbors.SANTA_BARBARA and seville_slot==4:
				_offer(result,"santa_current","请居民指点近岸潮流")
				_offer(result,"santa_water","问问取水的规矩")
				_offer(result,"to_street","回到聚落小径")
				return result
			if seville_slot == 11 and facility_open(11):
				_offer(result, "fortune_life", "占卜人生运势")
				_offer(result, "fortune_career", "占卜事业运")
				if captain_id != "catalina": _offer(result, "fortune_love", "占卜恋爱运")
				if not fortune_partners().is_empty(): _offer(result, "fortune_partner", "占卜伙伴运")
			if seville_slot == 4 and facility_open(4):
				if not Court.CAPITALS.has(current_port_id()) and not economy.port_state(current_port_id()).is_empty():
					_offer(result, "inn_port_info", "查询本港各国支持率")
				_offer(result, "inn_stay", "在旅馆住宿")
			if _appointment_ticks() > 0:
				_offer(result,"wait_appointment","等到约定时间")
			if at_workshop():
				if not chart.trained and workshop_tuition() > 0 and balance >= workshop_tuition():
					_offer(result, "learn_map", "学习制图术　%d 金币" % workshop_tuition())
				if chart.trained and chart.client != current_port_id():
					_offer(result, "sign_map", "与绘图师签约")
				if chart.client == current_port_id() and chart.pending > 0:
					_offer(result, "submit_map", "报告地理发现")
				if not TreasureCharts.first_held(inventory).is_empty() and balance >= TreasureCharts.APPRAISAL_PRICE:
					_offer(result,"appraise_treasure_map","鉴定藏宝图 · 20000 金币")
			if _audience_pending(): _offer(result, "massawa_audience", "上前觐见国王")
			if _at_collector() and (not collector_contract or collector_port != current_port_id()):
				_offer(result, "sign_collector", "签订独家报告契约")
			if _at_collector() and collector_contract and collector_port == current_port_id():
				for report: Dictionary in discoveries.pending_reports():
					_offer(result, "report_%d" % report.id, "报告发现 · " + str(report.finding))
			if seville_slot != 7 and not Harbors.exterior_only(current_port_id(), seville_slot) and not facility_open(seville_slot):
				_offer(result, "wait_open", "等到开门")
			if seville_slot == 3:
				_offer_departure(result, "离开" + port_display_name())
			_offer(result, "to_street", "回到" + port_display_name() + "街头")
	_offer_court_actions(result)
	if at_worship_counter():
		_offer(result, "worship_pray", "上香祈福" if eastern_temple() else "礼拜")
		_offer(result, "worship_donate", "添香油钱" if eastern_temple() else "捐款")
	_offer_outfitter(result)
	_offer_guild_jobs(result)
	if treasure_guild_open():_offer(result,"treasure_clue","打听王室寻宝委托")
	if at_supply_pier() and not prize_ship_name.is_empty():
		if _enrico and prize_captain != "enrico": _offer(result, "captain_enrico", "任命恩里科为俘获船船长")
		if prize_captain != "rocco": _offer(result, "captain_rocco", "任命洛克为俘获船船长")
	_offer_fleet_yard(result)
	if not market_sell_rows().is_empty():
		_offer(result, "sell_all_cargo", "卖出全部船货")
	if captain_id == "otto" and otto.stage == Otto.LAST_BATTLE and otto.challenged and _bank_elapsed_days < otto.due:
		if location.ends_with("_room") and seville_slot == 4 and facility_open(4):
			_offer(result, "otto_wait_date", "在旅馆等到约定日期")
	if captain_id == "otto" and otto.stage == Otto.MEETING and current_port_id() == otto.meeting_port:
		if location.ends_with("_room") and seville_slot == 1 and _bank_elapsed_days * 48 + seville_tick < otto.due and Seville.is_open(1, otto.due % 48):
			_offer(result, "otto_wait_meeting", "在酒馆等到约定时刻")
	if location in VISIT_LABELS:
		_offer(result, "back", "回到港区")
	if _denied_facility_slot >= 0:
		var label := "等到夜间拜别母亲" if _denied_facility_slot == 7 else "等到开门"
		_offer(result, "wait_open", label)
	return result


func _choosing_royal() -> bool:
	return pursuit.scene == "catalina_win" and pursuit.page == Pursuit.LINES.catalina_win.size() - 1


func _first_royal() -> Dictionary:
	for vessel in fleet_prizes:
		if str(vessel.id).begins_with(CATALINA_PRIZE_ID):
			return vessel
	return {}


func _royal_candidates() -> Array[String]:
	var candidates: Array[String] = []
	var busy := {}
	for vessel in fleet_prizes:
		busy[crew_officer(vessel.id, "captain")] = true
	# In the JP three-officer party the accountant takes command before the mate.
	for person: Dictionary in _base_officers():
		if person.id != captain_id and not busy.has(person.id) and _officer_aboard(person.id):
			candidates.push_front(person.id)
	return candidates


func _royal_places() -> int:
	return mini(NavalBattle.FLEET_LIMIT - 1 - fleet_prizes.size() - merchant_realm.reserved(), _royal_candidates().size())


func _take_royal(chosen_name: String) -> bool:
	if not _choosing_royal() or _royal_places() <= 0: return false
	var officer := _royal_candidates()[0]
	var model := FleetYard.Shipyard.campaign_model("md_ship_21")
	# The prize is the fitted variant (60 hull, 160 berths, 30 guns,
	# 260 hold), not a newly built ship with the yard's default layout.
	var name := "拉·雷亚尔号" if _first_royal().is_empty() else "拉·雷亚尔%d号" % (fleet_prizes.size() + 1)
	var candidate := {"id": CATALINA_PRIZE_ID, "type": model.id, "cell": [0, 0],
		"name": name, "hull": 60, "hull_max": 60, "crew": 0, "crew_max": model.used_crew,
		"guns": model.used_guns, "ammo": 0, "movement": model.movement, "cargo": {}}
	if not receive_prize(candidate, chosen_name): return false
	var ship: Dictionary = fleet_prizes.back()
	if not assign_crew_officer(ship.id, "captain", officer):
		fleet_prizes.pop_back()
		return false
	_set_escort_crew(ship, 32)
	crew_morale[ship.id] = 60
	return true


func rename_prize(name: String) -> bool:
	var trimmed := name.strip_edges()
	if prize_ship_name.is_empty() or trimmed.is_empty() or trimmed.length() > 24: return false
	var vessel := _first_royal()
	if not vessel.is_empty():
		vessel.name = trimmed
		return true
	prize_ship_name = trimmed
	return true

func _offer(list: Array[Dictionary], id: String, label: String) -> void:
	list.append({"id": id, "label": label})


func has_tax_permit(issuer: int) -> bool:
	return Outfitter.permit(issuer,true).get("name","") in inventory


func has_privateer_permit(issuer: int) -> bool:
	return Court._nation_valid(issuer) and Outfitter.permit(issuer,false).get("name","") in inventory


func fleet_flag() -> int:
	var seized_under_pirate_colours := captain_id=="catalina" and _ship and diplomacy.allegiance<0
	return Diplomacy.PIRATE_FLAG if diplomacy.pirate_flag or seized_under_pirate_colours else country_id


func _court_fame() -> Dictionary:
	return {"adventure":adventure_fame,"trade":economy.trade_fame,"piracy":piracy_fame}


func _court_rank() -> int:
	return maxi(court.rank,ali.noble_rank)


func _uses_shared_court() -> bool:
	return captain_id!="ali" or ali.stage>=Ali.RUMORS


func _court_issuer() -> int:
	if location=="palace" or (location.ends_with("_room") and seville_slot==5):
		return Court.issuer_at(current_port_id())
	return -1


func _court_open() -> bool:
	return _room_slot(location, seville_slot) == 5 and facility_open(5)


func _court_can_enter(issuer: int) -> bool:
	if issuer == Court.JAPAN and japan_warrant(): return false
	return issuer>=0 and (stateless() or fleet_flag()==Diplomacy.PIRATE_FLAG or court.admit(issuer,country_id,_court_rank()))


func _court_can_request_asylum(issuer: int) -> bool:
	# JP $4788C: FF014C & 6 covers both a summons awaiting an audience
	# and an accepted royal order (6..12). Independent guild work is allowed.
	# Let a pledge saved in progress on an older version finish or be withdrawn.
	return _court_can_enter(issuer) and issuer!=fleet_flag() and court.commission.is_empty() \
		and (court.invitation < 0 or diplomacy.requested_asylum == issuer)


func leave_japanese_service() -> void:
	if not japan_warrant(): return
	if diplomacy.allegiance == Court.JAPAN: diplomacy.allegiance = -1
	if diplomacy.requested_asylum == Court.JAPAN: diplomacy.cancel_asylum()
	if court.invitation == Court.JAPAN: court.invitation = -1
	if int(court.commission.get("nation",-1)) == Court.JAPAN: court.commission.clear()
	if not stateless(): return
	MerchantRealm.Fronts.refresh(self, _bank_elapsed_days)
	merchant_board._note(east.aboard(self,"堺奉行所削去船籍。片羽丸撤下日本旗，从今只凭船上的人照应彼此。"))


func asylum_line(issuer: int) -> String:
	var nation := Court.country_name(issuer)
	match diplomacy.asylum_stage:
		1: return "你可愿从今往后，悬%s旗，效忠我国？" % nation
		2: return "船长，换了国旗，故国交托的差事和原先的心愿，恐怕就办不成了。"
		3: return "我再问你一遍。果真决意投效%s吗？" % nation
		4: return "好！命书记官将你的姓名和船名一并记入%s船籍。" % nation
	return ""


func _court_status() -> String:
	var issuer := _court_issuer()
	if not _court_open():
		return "王宫尚未开放。"
	if not _court_can_enter(issuer):
		if issuer == Court.JAPAN and japan_warrant(): return "堺奉行所的追牒还挂在门口，不能在这里露面。"
		if issuer >= Court.MING:
			return Letters.office(issuer) + "　请出示官帖或爵位凭证。\n本国船长声望达到 500，可去本国港务所或都城公会领帖。"
		return "卫兵　请携召见通知或爵位凭证入宫。"
	if diplomacy.requested_asylum==issuer:
		return asylum_line(issuer)
	if issuer>=Court.MING:
		var desk:="%s　%s %d　态度 %d"%[Letters.office(issuer),Letters.title(issuer),_court_rank(),diplomacy.standing(issuer)]
		if not court.commission.is_empty():desk+="\n"+Letters.journal(self).trim_prefix(Letters.office(issuer)+"　")
		elif court.invitation==issuer:desk+="\n帖子已验过，请进来领差。"
		else:desk+="\n名下没有待办的差事。"
		return desk
	var status := "%s王宫　爵位 %d"%[Court.COUNTRY_NAMES[issuer],_court_rank()]
	status+="\n王室对你的态度 %d"%diplomacy.standing(issuer)
	if has_tax_permit(issuer):
		var expiry := Court.expiry(calendar_date(_bank_elapsed_days))
		status+="\n免税许可证适用于该国同盟港，至 %d 年 %d 月 1 日失效。"%[floori(expiry/100.0),expiry%100]
	if has_privateer_permit(issuer):
		status+="\n持有该国的私掠证。"
	if court.can_deliver(issuer):
		status+="\n可向该国君主呈交王室委托。"
	elif court.commission.get("kind") in ["letter", "treaty"] and int(court.commission.adversary) == issuer and court.commission.delivered:
		status += "\n" + _court_dialogue(court.commission.kind, "foreign_reminder", {}, int(court.commission.nation))
	if issuer!=int(court.commission.get("nation",-1)):
		return status
	var goal: int=court.commission.target
	match court.commission.kind:
		"cargo": status+="\n王室委托　交付 %d 箱%s。"%[goal,MARKET_DATA.data.names[int(court.commission.good)]]
		"alliance": status+="\n王室委托　将同盟港数量增加到 %d。"%goal
		"treasure": status+="\n王室委托　寻找%s，带回王宫。公会可以帮你打听消息。"%Outfitter.item(court.commission.treasure).name
		"discovery": status+="\n王室委托　调查新地点，找到一项此前未知的发现物。"
		"naval": status+="\n王室委托　击败一支%s海军舰队。"%Court.COUNTRY_NAMES[int(court.commission.adversary)]
		"letter","treaty":
			if court.commission.delivered: status+="\n已获得答复，可向本国王室复命。"
			else:
				var contact: String = Court.COUNTRY_NAMES[int(court.commission.adversary)]
				status+="\n王室委托　赴%s呈递国书。"%contact if court.commission.kind=="letter" else "\n王室委托　赴%s商议条约。"%contact
		"adventure": status+="\n王室委托　将冒险声望提高到 %d。"%goal
		"piracy": status+="\n王室委托　将海盗声望提高到 %d。"%goal
	var allies := economy.allied_port_count(country_id)
	var stock := merchant_stock(int(court.commission.good))
	if not court.commission_ready(issuer, _court_fame(), allies, stock, discoveries.findings_count()):
		var progress := _court_dialogue(court.commission.kind, "progress", {
			"cargo_shortfall": goal - stock, "allies_target": goal, "relic_name": royal_relic_name(),
		}, int(court.commission.get("adversary", -1)))
		if not progress.is_empty(): status += "\n" + progress
	return status


func _court_dialogue(kind: String, event: String, values: Dictionary = {}, nation := -1) -> String:
	var here:=_court_issuer()
	if here>=Court.MING or nation>=Court.MING:
		match event:
			"briefing":return Letters.briefing(self)
			"assignment":
				if here>=Court.MING:return "" # The briefing already names the destination.
				if kind=="naval":return "请击败一支%s海军舰队。"%Court.country_name(nation)
				if kind=="treaty":return "请往%s商议条约。"%Letters.office(nation)
				return "请将国书送往%s。"%Letters.office(nation)
			"foreign_reply":
				return "条约已用印。请把这份带回去。" if kind=="treaty" else "国书收下了。回书在此，沿途请收好。"
			"foreign_reminder":return "回书已经交给你了，请送回%s。"%Letters.office(nation)
			"complete","complete_legacy","complete_promotion":return Letters.completed(kind,here,values)
			"progress":return Letters.journal(self)
		return ""
	return GuildCourtDialogue.render("court", kind, event, _dialogue_player(), values, nation)


func _court_finding_name(commission: Dictionary) -> String:
	var id := int(commission.get("finding_id", -1))
	if id < 0 and int(commission.target) == 1:
		var findings: Array = discoveries.export_state().findings
		if not findings.is_empty(): id = int(findings[0])
	if id < 0:
		return ""
	return str(discoveries.village_data(id).get("finding", ""))


func _announce_court_invitation(slot: int) -> void:
	if not _uses_shared_court() or fleet_flag()==Diplomacy.PIRATE_FLAG or not _ship or not ali.scene.is_empty() or not facility_open(slot):
		return
	court.rank=_court_rank()
	var state := economy.port_state(current_port_id())
	if court.announce(country_id,int(state.get("owner",-1)),_court_fame()):
		last_receipt=Letters.summons(country_id)


func _offer_court_actions(choices: Array[Dictionary]) -> void:
	var issuer := _court_issuer()
	if not _court_open() or not _court_can_enter(issuer):
		return
	if diplomacy.requested_asylum==issuer:
		match diplomacy.asylum_stage:
			1: _offer(choices,"court_asylum_oath","愿意效忠")
			2: _offer(choices,"court_asylum_warning","继续")
			3: _offer(choices,"court_asylum_confirm","决意投效")
			4: _offer(choices,"court_asylum_enter","领受船籍")
		if diplomacy.asylum_stage != 4: _offer(choices,"court_asylum_cancel","作罢")
		return
	var authority:=Letters.authority(issuer)
	if issuer>=Court.MING:
		_offer(choices,"court_register","查阅差帖")
		_offer(choices,"court_papers","询问免税证与私掠证")
	_offer(choices,"court_diplomacy","查看各国关系")
	if Petition.eligible(self):_offer(choices,"court_petition","提请宣战")
	_offer(choices,"court_influence","各海域同盟与收益")
	if issuer==fleet_flag():
		var grant := diplomacy.royal_gold(issuer)
		_offer(choices,"court_aid_gold","领取%s援助 · %d 金币"%[authority,grant] if grant>0 else "申请资金援助")
		var ship_index := diplomacy.royal_ship(issuer)
		if ship_index>=0:
			var model := FleetYard.Shipyard.campaign_model(COURT_SHIP_MODELS[ship_index])
			_offer(choices,"court_aid_ship","领取%s船舶 · %s"%[authority,model.name])
		else:
			_offer(choices,"court_aid_ship","申请船舶援助")
	if _court_can_request_asylum(issuer):
		_offer(choices,"court_asylum","请求入籍" if stateless() else "亡命 · 改投他国")
	if _uses_shared_court() and court.invitation==issuer:
		_offer(choices,"court_commission","接受%s委托"%authority)
	if court.can_deliver(issuer):
		_offer(choices,"court_deliver","呈递国书" if court.commission.kind=="letter" else "商议条约")
	var good: int=court.commission.get("good",-1)
	if court.commission_ready(issuer,_court_fame(),economy.allied_port_count(country_id),merchant_stock(good),discoveries.findings_count()):
		_offer(choices,"court_complete","呈报%s委托"%authority)
	var permit_cost := Court.tax_permit_cost(issuer,country_id,_court_rank())
	if balance>=permit_cost and not has_tax_permit(issuer) and inventory.size()<Outfitter.PACK_LIMIT:
		var label := "免税证　%d 金币" if issuer >= Court.MING else "申请免税许可证 · %d 金币"
		_offer(choices,"court_permit",label%permit_cost if permit_cost>0 else "申请免税许可证")
	if Court.eligible_for_privateer(issuer,fleet_flag(),_court_fame()) and not has_privateer_permit(issuer) and inventory.size()<Outfitter.PACK_LIMIT:
		_offer(choices,"court_privateer","申请私掠证")


func propose_war(quote:Dictionary)->bool:
	return Petition.ratify(self,quote)


func _court_action(action_id: String, ship_name_input := "") -> bool:
	var issuer := _court_issuer()
	var fame := _court_fame()
	var allies := economy.allied_port_count(country_id)
	match action_id:
		"court_papers":
			if issuer < Court.MING: return false
			var cost := Court.tax_permit_cost(issuer,country_id,_court_rank())
			var tax := "已领" if has_tax_permit(issuer) else ("%d 金币" % cost if cost > 0 else "可免费领用")
			var raid := "已领" if has_privateer_permit(issuer) else "本国船长海盗声望须达 1000，且不低于其余两项。"
			if not has_privateer_permit(issuer) and Court.eligible_for_privateer(issuer,fleet_flag(),fame):
				raid = "可免费领用"
			last_receipt = "免税证　%s　现有 %d 金币。\n私掠证　%s" % [tax, balance, raid]
			if inventory.size() >= Outfitter.PACK_LIMIT: last_receipt += "\n行囊已满，请腾出位置再来。"
			return true
		"court_register":
			last_receipt=_court_status()
			return true
		"court_influence":
			var rows: Array[String] = []
			var ports: Array[int] = economy.regional_alliances(issuer)
			var revenues: Array[int] = economy.regional_revenues(issuer)
			for region in COURT_REGIONS.size():
				rows.append("%s　同盟港 %d　收益 %d"%[COURT_REGIONS[region],ports[region],revenues[region]])
			last_receipt="\n".join(rows)
			return true
		"court_aid_gold":
			var grant := diplomacy.royal_gold(issuer)
			if grant<=0 or balance+grant>BANK_CASH_CAP:
				last_receipt=Letters.authority(issuer)+"暂时无法发放援助款。" if grant<=0 else "携带的金币过多，暂无法领款。"
				return true
			balance+=grant
			diplomacy.claim_royal_gold(issuer)
			last_receipt="已领取%s的资金援助。"%Letters.authority(issuer)
			return true
		"court_aid_ship":
			var ship_index := diplomacy.royal_ship(issuer)
			if ship_index<0 or not _ship or not realm_ship_room():
				last_receipt=Letters.authority(issuer)+"暂时没有可以拨给你的船。" if ship_index<0 else "船队当前无法接收新船。"
				return true
			var model: String = COURT_SHIP_MODELS[ship_index]
			var quote := FleetYard.Shipyard.used_offer(ship_index)
			# Royal vessels have the standard used layout and 90% of the base durability.
			quote.hull = int(quote.duration) * 9 / 10
			if not ship_name_input.is_empty(): quote.name = ship_name_input
			var id := "royal-%d-%d"%[issuer,_bank_elapsed_days]
			_append_yard_vessel(id,model,quote)
			diplomacy.claim_royal_ship(issuer)
			last_receipt="%s已加入船队。"%quote.name
			return true
		"court_asylum":
			return _court_can_request_asylum(issuer) and diplomacy.request_asylum(issuer,fleet_flag())
		"court_asylum_cancel":
			if diplomacy.requested_asylum != issuer: return false
			diplomacy.cancel_asylum()
			return true
		"court_asylum_oath","court_asylum_warning","court_asylum_confirm":
			if not _court_can_request_asylum(issuer) or diplomacy.requested_asylum != issuer: return false
			diplomacy.asylum_stage += 1
			return true
		"court_asylum_enter":
			if diplomacy.asylum_stage != 4 or not _court_can_request_asylum(issuer) or not diplomacy.confirm_asylum(issuer,fleet_flag()): return false
			MerchantRealm.Fronts.refresh(self,_bank_elapsed_days)
			court.invitation=-1
			last_receipt="你已加入%s，舰队改悬该国旗帜。"%Court.COUNTRY_NAMES[issuer]
			return true
		"court_petition":
			last_receipt="请先指明国家与战区。"
			return true
		"court_diplomacy":
			var rows: Array[String] = []
			for nation in Court.COUNTRY_IDS:
				rows.append("%s　国间关系 %d　个人态度 %d"%[Court.COUNTRY_NAMES[nation],diplomacy.relation(issuer,nation),diplomacy.standing(nation)])
			if issuer==fleet_flag() and merchant_board.active() and _court_rank()<Petition.rank_needed():
				rows.append("%s达到 %d 级可向本国请战。"%[Letters.title(issuer),Petition.rank_needed()])
			last_receipt="\n".join(rows)
			return true
		"court_commission":
			var available: Array=MARKET_DATA.data.ports[current_port_id()].buy
			var candidates: Array[int]=[]
			for good: int in available.size():
				if int(available[good])<=0:continue
				# The shared catalog also contains overseas goods. A base-world
				# save cannot trade them, nor can a port that has yet to unlock them.
				if good>=46 and (not merchant_board.active() or market_rates.price(current_port_id(),good,true,int(economy.port_state(current_port_id()).commerce),true)<=0):continue
				candidates.append(good)
			var chosen := -1 if candidates.is_empty() else candidates[(court.rank+_bank_elapsed_days)%candidates.size()]
			var targets: Array[int]=[]
			var defeated: Array=fleet_contacts.save_state().resolved
			for commander: Dictionary in FleetCatalog.COMMANDERS.data:
				var fleet_name := "md-%02d"%int(commander.fleet)
				var nation := FleetCatalog.national_affiliation(fleet_name)
				if nation>=0 and nation!=country_id and nation not in targets and fleet_name not in defeated:
					targets.append(nation)
			var adversary := -1 if targets.is_empty() else targets[(_bank_elapsed_days+court.rank)%targets.size()]
			var objective := {"discoveries":discoveries.findings_count(),"adversary":adversary,
				"cargo_units":10+((_bank_elapsed_days+court.rank*7)%11)}
			var assignment := (_bank_elapsed_days+court.rank)%4
			var relic := next_royal_treasure()
			if Court.leading_career(fame)=="adventure" and assignment>=2 and relic>=0:
				for pair in [[31,84],[23,102]]:
					var seller:=recruit_roster.contact_details(pair[1])
					if seller.is_empty() or recruit_roster.is_hired(seller.id):continue
					objective.treasure={"guild":pair[0],"seller":pair[1],"treasure":relic}
					break
			if Court.leading_career(fame)=="trade" and assignment>=2:
				objective.envoy="letter" if assignment==2 else "treaty"
			if not court.begin_commission(issuer,country_id,fame,allies,chosen,(_bank_elapsed_days+court.rank)%2==0 or chosen<0,objective):
				return false
			var kind: String = court.commission.kind
			var briefing := _court_dialogue(kind, "briefing", {
				"allies_to_add": int(court.commission.target) - allies, "relic_name": royal_relic_name(),
			})
			var lines: Array[String] = [briefing]
			var assignment_line := _court_dialogue(kind, "assignment", {}, int(court.commission.get("adversary", -1)))
			if not assignment_line.is_empty(): lines.append(assignment_line)
			var rank_line := _court_dialogue(kind, "first_rank" if court.rank == 0 else "promotion")
			if not rank_line.is_empty(): lines.append(rank_line)
			last_receipt = "\n".join(lines)
			return true
		"court_deliver":
			var treaty: bool = court.commission.get("kind")=="treaty"
			if not court.deliver(issuer): return false
			diplomacy.deliver_envoy(country_id,issuer,treaty)
			MerchantBoard.World.Wars.sync(self,_bank_elapsed_days)
			last_receipt = _court_dialogue(court.commission.kind, "foreign_reply", {}, int(court.commission.nation))
			if issuer>=Court.MING or int(court.commission.nation)>=Court.MING:
				last_receipt += "\n"+Letters.journal(self)
			else:last_receipt += "\n收到%s王室的答复，请回本国复命。"%Court.COUNTRY_NAMES[issuer]
			return true
		"court_privateer":
			if not Court.eligible_for_privateer(issuer,fleet_flag(),fame) or has_privateer_permit(issuer) or inventory.size()>=Outfitter.PACK_LIMIT: return false
			inventory.append(Outfitter.permit(issuer,false).name)
			last_receipt="收到%s颁发的私掠证。"%Letters.seal(issuer)
			return true
		"court_complete":
			var commission := court.commission
			var good: int=commission.good
			var units: int=commission.target
			var relic:=royal_relic_name()
			if not relic.is_empty() and relic not in inventory:return false
			if not court.complete_commission(issuer,fame,allies,merchant_stock(good),discoveries.findings_count()):return false
			if captain_id=="ali": ali.noble_rank=1
			if good>=0:take_goods(good,units)
			var event := "complete"
			var finding := _court_finding_name(commission) if commission.kind == "discovery" else ""
			if commission.kind == "discovery" and finding.is_empty():
				event = "complete_legacy"
			elif commission.kind == "alliance" and court.rank > 1:
				event = "complete_promotion"
			var completion := _court_dialogue(commission.kind, event, {
				"allies_actual": allies, "finding_name": finding, "relic_name": relic,
			})
			last_receipt = "%s升至第 %d 级。"%[Letters.title(issuer),court.rank] if issuer>=Court.MING else "王室确认委托完成，授予第 %d 级爵位。"%court.rank
			if not completion.is_empty(): last_receipt = completion + "\n" + last_receipt
			if not relic.is_empty():
				inventory.erase(relic)
				last_receipt += "献宝赏金实收 %d 金币。" % credit_cash(100000)
			return true
		"court_permit":
			if not Court._nation_valid(issuer) or has_tax_permit(issuer) or inventory.size()>=Outfitter.PACK_LIMIT:return false
			var date := calendar_date(_bank_elapsed_days)
			var cost := Court.tax_permit_cost(issuer,country_id,_court_rank())
			if balance<cost:return false
			balance-=cost
			inventory.append(Outfitter.permit(issuer,true).name)
			var expiry := Court.expiry(date)
			last_receipt="收到%s免税许可证，至 %d 年 %d 月 1 日失效。"%[Court.COUNTRY_NAMES[issuer],floori(expiry/100.0),expiry%100]
			return true
	return false


const SHORE_RECORDS=preload("res://data/native_shore.json")
const ShoreTerrain = preload("res://lisbon_terrain.gd")
const NO_CAMP := Vector2i(-1, -1)
const NATIVE_LANDING_CURSORS := {
	Vector2i.UP: Vector2i(0,-1), Vector2i(1,-1): Vector2i(1,-1),
	Vector2i.RIGHT: Vector2i(2,0), Vector2i(1,1): Vector2i(2,1),
	Vector2i.DOWN: Vector2i(1,2), Vector2i(-1,1): Vector2i(0,2),
	Vector2i.LEFT: Vector2i(-1,1), Vector2i(-1,-1): Vector2i(-1,0),
}
var camp_cell := NO_CAMP
var camp_spring := false


# Only the commercial deck can be fixed by a player. Retain the original
# campaign draw for treasure, combat and weather; a load keeps its own deck.
func merchant_draw(seed_value:int)->int:
	var prescribed:=preload("res://voyage_rules.gd").integer("商会/registration/draw",0)
	return prescribed if prescribed>0 else seed_value

func generate_new_treasure_layout(seed: int) -> void:
	treasure_seed = seed
	merchant_board.roll_presidents(merchant_draw(seed))
	var layout := TreasureCharts.native_layout(seed)
	_treasure_rows.assign(layout.charts)
	discoveries.set_initial_layout(captain_id,layout.active)


func treasure_site(item: int) -> Vector2i:
	if item < 90 or item > 99: return NO_CAMP
	if _treasure_rows.is_empty(): return TreasureCharts.treasure_site(captain_id,item)
	return TreasureCharts.site_at_row(_treasure_rows[item-90])


func treasure_chart_site(name: String) -> Vector2i:
	return treasure_site(TreasureCharts.chart_id(name)+10)


func next_royal_treasure() -> int:
	if _treasure_rows.is_empty(): return TreasureCharts.first_royal_treasure(captain_id,_excavated_royal)
	var best := TreasureCharts.SHORE_ROWS
	var chosen := -1
	for item in range(90,97):
		var row := _treasure_rows[item-90]
		if row < best and item not in _excavated_royal:
			best = row
			chosen = item
	return chosen


func _active_treasure_sites() -> Array[Vector2i]:
	var sites: Array[Vector2i] = []
	if court.commission.get("kind")=="treasure" and court.commission.phase==4 and royal_chart_name() in inventory:
		sites.append(royal_site())
	if captain_id=="pietro":
		if pietro.stage==Pietro.FIND_MEDAL and Pietro.MEDAL_MAP in inventory:
			sites.append(treasure_site(97))
		if pietro.stage==Pietro.FIND_STAFF and Pietro.STAFF_MAP in inventory:
			sites.append(treasure_site(98))
	return sites


func _covered_by_shore_cursor(ship_cell: Vector2i, cursor: Vector2i, site: Vector2i) -> bool:
	# Native $54E26 considers the 2 × 2 cells just above and left of the cursor.
	var delta := ship_cell + cursor - site
	delta.x = posmod(delta.x+1080,2160)-1080
	return delta.x in [0,1] and delta.y in [0,1]


func shore_target(ship_cell: Vector2i, direction: Vector2i) -> Vector2i:
	var standard := ship_cell + direction*2
	standard.x = posmod(standard.x,ShoreTerrain.WORLD.x)
	if treasure_seed >= 0:
		var sites := _active_treasure_sites()
		if standard in sites: return standard
		var cursor: Vector2i = NATIVE_LANDING_CURSORS[direction]
		for site in sites:
			if _covered_by_shore_cursor(ship_cell,cursor,site): return site
	if Outfitter.Expedition.LEAD_LINE in inventory and not shore_landing_allowed(ship_cell, standard):
		var sounded := ship_cell + direction * 3
		sounded.x = posmod(sounded.x, ShoreTerrain.WORLD.x)
		if shore_landing_allowed(ship_cell, sounded): return sounded
	return standard


func shore_landing_allowed(ship_cell: Vector2i, land_cell: Vector2i) -> bool:
	if not is_at_sea() or voyage_lost or sea_event_active or discoveries.village_id >= 0: return false
	var dx := absi(posmod(land_cell.x - ship_cell.x + 1080, 2160) - 1080)
	var dy := absi(land_cell.y - ship_cell.y)
	var allowed := dx in [0,2] and dy in [0,2] and maxi(dx,dy)==2
	if not allowed and Outfitter.Expedition.LEAD_LINE in inventory:
		allowed = dx in [0, 3] and dy in [0, 3] and maxi(dx, dy) == 3
	if not allowed:
		var relative := land_cell - ship_cell
		relative.x = posmod(relative.x+1080,2160)-1080
		allowed = relative in NATIVE_LANDING_CURSORS.values()
	if not allowed and treasure_seed>=0 and (land_cell==camp_cell or land_cell in _active_treasure_sites()):
		for cursor: Vector2i in NATIVE_LANDING_CURSORS.values():
			if _covered_by_shore_cursor(ship_cell,cursor,land_cell):
				allowed=true
				break
	if not allowed: return false
	var terrain := ShoreTerrain.new()
	terrain.sync_canals(canal_mask())
	if not terrain.is_water(ship_cell): return false
	var tile := terrain.shore_tile(land_cell)
	if (tile >= 0x80 and tile <= 0x86) or (tile >= 0xbc and tile <= 0xc7): return true
	# Preserve existing quest coordinates in saves that started before common shore landing.
	return not terrain.is_water(land_cell) and (land_cell == royal_site() or
		(captain_id == "pietro" and land_cell in [treasure_site(97),treasure_site(98)]))


func begin_camp(ship_cell: Vector2i, land_cell: Vector2i) -> bool:
	if camp_cell != NO_CAMP or not shore_landing_allowed(ship_cell, land_cell): return false
	camp_cell = land_cell
	pending_forecast = ""
	var luck := captain_attribute(7)
	var chance := posmod(hash(Vector3i(land_cell.x, land_cell.y, _bank_elapsed_days * 48 + seville_tick)), 100)
	camp_spring = ShoreTerrain.new().shore_tile(land_cell) != 0x86 and chance < luck
	return true


func leave_camp() -> void:
	camp_cell = NO_CAMP
	camp_spring = false


@warning_ignore("integer_division")
func camp_collect_water(index: int, barrels: int) -> bool:
	if camp_cell == NO_CAMP or not camp_spring or barrels <= 0 or index not in cargo_ships(): return false
	if barrels > ship_hold_space(index): return false
	_set_ship_supply(index, "water", (ship_supply(index, "water") / SUPPLY_SCALE + barrels) * SUPPLY_SCALE)
	return true


func camp_repair_damage(index: int, part: String) -> int:
	if camp_cell == NO_CAMP or index not in cargo_ships(): return 0
	if index == 0:
		match part:
			"hull": return _flagship_hull_max() - _flagship_hull()
			"rudder": return sailing_weather.rudder_wear
			"propulsion": return sailing_weather.propulsion_wear
	if index > 0 and part == "hull":
		var vessel: Dictionary = fleet_prizes[index - 1]
		return int(vessel.hull_max) - int(vessel.hull)
	if index > 0 and part in ["rudder", "propulsion"]:
		return int(_yard_fittings.get(fleet_prizes[index - 1].id, {}).get(part + "_wear",0))
	return 0


@warning_ignore("integer_division")
func camp_repair_limit(index: int, part: String) -> int:
	var damage := camp_repair_damage(index, part)
	var points:=5+deck_bonus("carpenter")
	return mini((damage + points - 1) / points, fleet_supply("materials") / SUPPLY_SCALE)


func camp_repair(index: int, part: String, cost: int) -> int:
	if cost <= 0 or cost > camp_repair_limit(index,part): return 0
	var damage := camp_repair_damage(index,part)
	var remaining := cost * SUPPLY_SCALE
	for source in cargo_ships():
		var stock := ship_supply(source, "materials")
		var used := mini(remaining, stock)
		_set_ship_supply(source, "materials", stock - used)
		remaining -= used
		if remaining == 0: break
	var repaired := mini(damage, cost * (5+deck_bonus("carpenter")))
	if index > 0:
		var vessel: Dictionary = fleet_prizes[index - 1]
		if part == "hull": vessel.hull += repaired
		else: _yard_fittings[vessel.id][part + "_wear"] -= repaired
	else:
		match part:
			"hull": _fleet_hull = _flagship_hull() + repaired
			"rudder": sailing_weather.rudder_wear -= repaired
			"propulsion": sailing_weather.propulsion_wear -= repaired
	return repaired

func royal_relic_name() -> String:
	if court.commission.get("kind")!="treasure":return ""
	return Outfitter.item(int(court.commission.treasure)).name

func royal_chart_name() -> String:
	if royal_relic_name().is_empty():return ""
	return Outfitter.item(int(court.commission.treasure)-10).name

func royal_site() -> Vector2i:
	if royal_relic_name().is_empty():return Vector2i(-1,-1)
	return treasure_site(int(court.commission.treasure))

func treasure_guild_open() -> bool:
	return court.commission.get("kind")=="treasure" and int(court.commission.phase)<4 and _open_facility_slot()==6

func treasure_seller(id: String) -> bool:
	return court.commission.get("kind")=="treasure" and id=="md_crew_%03d"%int(court.commission.seller)

func buy_treasure_chart(id: String) -> bool:
	if not treasure_seller(id) or court.commission.phase!=3 or balance<1000 or inventory.size()>=Outfitter.PACK_LIMIT:return false
	if recruit_roster.offer(id,current_port_id(),officer_facility(),_bank_elapsed_days,_facility_tick()).is_empty():return false
	var chart_name:=royal_chart_name()
	if chart_name in inventory:return false
	inventory.append(chart_name)
	balance-=1000
	court.commission.phase=4
	return true

func search_shore(ship_cell: Vector2i, land_cell: Vector2i) -> String:
	if not shore_landing_allowed(ship_cell,land_cell): return ""
	var treasure := ""
	var map := ""
	if court.commission.get("kind")=="treasure" and court.commission.phase==4 and land_cell==royal_site():
		var chart_index:=inventory.find(royal_chart_name())
		if chart_index<0:return ""
		var relic:=royal_relic_name()
		inventory[chart_index]=relic
		court.commission.phase=5
		if int(court.commission.treasure) not in _excavated_royal:
			_excavated_royal.append(int(court.commission.treasure))
		return relic
	if captain_id!="pietro":return ""
	if pietro.stage == Pietro.FIND_MEDAL and land_cell == treasure_site(97):
		treasure = Pietro.MEDAL
		map = Pietro.MEDAL_MAP
	elif pietro.stage == Pietro.FIND_STAFF and land_cell == treasure_site(98):
		treasure = Pietro.STAFF
		map = Pietro.STAFF_MAP
	var index := inventory.find(map)
	if index < 0 or treasure in inventory: return ""
	inventory[index] = treasure
	return treasure

func _at_collector() -> bool:
	return location.ends_with("_room") and seville_slot == 7 and (current_port_id() in [9,18,27,34] or (captain_id == "pietro" and location == "lisbon_room" and pietro.stage >= Pietro.LISBON_OFFICE))

func _can_use_departure_counter() -> bool:
	if captain_id in ["ming","urano","ali"]:return _ship and (at_supply_pier() or location in FOREIGN_TOWNS)
	if captain_id in ["pietro","catalina","otto"]:
		return _ship and (captain_id != "otto" or otto.stage >= Otto.SCOUT) and (at_supply_pier() or location in FOREIGN_TOWNS)
	if captain_id == "ernst":
		return _ship and ernst.stage >= Ernst.SURVEYING and (at_supply_pier() or location in FOREIGN_TOWNS)
	if pursuit.stage in [4,8] and foreign_port() == pursuit.rumor_port: return false
	return _ship and (_enrico or _departed) and (at_supply_pier() or location in FOREIGN_TOWNS)


func _least_supply() -> int:
	return mini(fleet_supply("water"),fleet_supply("food"))


func _ship_without_navigation_watch() -> String:
	if _sailors * int(crew_watch("flagship")[0]) < 100: return ship_name
	for vessel: Dictionary in fleet_prizes:
		if int(vessel.staff) * int(crew_watch(vessel.id)[0]) < 100:
			return str(vessel.name)
	return ""


func _fleet_crew_count() -> int:
	var total := _sailors
	for ship: Dictionary in fleet_prizes:
		total += int(ship.staff)
	return total


func _minimum_departure_supply() -> int:
	return SeaRations.with_cook(SeaRations.provision_cost(2 * _fleet_crew_count(),_fleet_class=="variant_ot_2"),deck_bonus("cook"))


func offers_trade_lesson() -> bool:
	return captain_id == "joao" and location == "pier" and not _departed and not trade_lesson_seen \
		and _commissioned and _ship and _enrico and balance > 0 and _story_quiet()


func finish_trade_lesson(appoint: bool) -> bool:
	if not offers_trade_lesson():
		return false
	if appoint:
		var accountant := str(STORY_OFFICERS.data["恩里科·马廖尼"].id)
		var mate := str(STORY_OFFICERS.data["洛克·阿莱姆克尔"].id)
		if not _crew_management_allowed("flagship") or not _officer_aboard(accountant) or not _officer_aboard(mate):
			return false
		assign_crew_officer("flagship", "accountant", accountant)
		assign_crew_officer("flagship", "vice", mate)
	trade_lesson_seen = true
	return true


func _ready_to_depart() -> bool:
	return _can_use_departure_counter() and _ship_without_navigation_watch().is_empty() and _least_supply() >= _minimum_departure_supply()


func departure_storm_risk() -> bool:
	var port := current_port_id()
	if sailing_weather.oil_days > 0 or port < 0: return false
	var position := Harbors.berth(port)
	if dock_cell.size() in [3, 5] and dock_cell[0] == port:
		position = Vector2(dock_cell[1], dock_cell[2])
	var date := calendar_date(_bank_elapsed_days)
	return SailingWeather.storm_risk(position, date.y, date.x)


func _offer_departure(list: Array[Dictionary], label: String) -> void:
	if not _ready_to_depart():
		return
	if _departure_confirmation:
		_offer(list, "confirm_sail", "出港决战" if merchant_board.state.has("showdown") else "确认出港")
		_offer(list, "cancel_sail", "取消出港")
	else:
		_offer(list, "sail", label)


func act(action_id: String, inn_hour: int = 8, donation: int = 0, ship_name_input := "") -> bool:
	if action_id == "tavern_drink" or action_id.begins_with("tavern_drink_"):
		var bottles := "1" if action_id == "tavern_drink" else action_id.trim_prefix("tavern_drink_")
		return bottles.is_valid_int() and _buy_tavern_round(bottles.to_int())
	if action_id.begins_with("dismiss_sailor_"):
		var count := action_id.trim_prefix("dismiss_sailor_")
		return count.is_valid_int() and dismiss_sailors(count.to_int(), maxi(0, _tavern_ship))
	if action_id == "host_visit":
		return _visit_waitress()
	if action_id == "inn_sleep":
		action_id = "inn_stay"
	elif action_id == "back" and location.ends_with("_room"):
		action_id = "to_street"
	elif action_id == "unequip_weapon":
		action_id = "unequip"
	elif action_id in ROOM_ACTION_SLOTS or action_id == "inn":
		if location in FOREIGN_TOWNS:
			action_id = "door_%d" % int(ROOM_ACTION_SLOTS.get(action_id, 1))
		elif action_id == "tavern":
			action_id = "inn"
	var equipment := action_id.begins_with("equip_") or action_id in ["unequip", "unequip_armor"]
	var options := equipment_options() if equipment else actions()
	if not options.any(func(entry: Dictionary): return entry.id == action_id):
		return false
	if action_id == "court_aid_ship" or action_id.begins_with("fleet_yard_used_"):
		if not _valid_optional_ship_name(ship_name_input):
			return false
		ship_name_input = ship_name_input.strip_edges()
	if action_id == "inn_stay" and (inn_hour < 0 or inn_hour > 23):
		return false
	var was_in_visit := _visit_is_current()
	var performed := _act_authorized(action_id, inn_hour, donation, ship_name_input, equipment)
	if was_in_visit and not _visit_is_current() and not _active_visit.is_empty():
		_finish_facility_visit()
	if performed and _room_slot(location, seville_slot) == 2:
		_register_open_yard()
	return performed


func _act_authorized(action_id: String, inn_hour: int, donation: int, ship_name_input: String, equipment: bool) -> bool:
	_departure_confirmation = false
	if not action_id.begins_with("fleet_yard_handover_"):
		_flagship_successor = ""
	if not action_id.begins_with("fleet_yard_confirm_loaded_"):
		_loaded_sale_vessel = ""
	last_receipt = ""
	door_denied_notice = ""
	var denied_slot := _denied_facility_slot
	_denied_facility_slot = -1
	facility_return_cell = NO_DOOR_CELL
	if equipment:
		return _apply_outfitter_action(action_id)
	if action_id.begins_with("door_"):
		return _try_enter_facility(action_id.trim_prefix("door_").to_int())
	if location == "square" and (LISBON_SLOTS.has(action_id) or action_id == "lodging"):
		return _try_enter_facility(int(LISBON_SLOTS.get(action_id, 4)))
	if (location == "summons" and action_id == "next") or action_id == "go_home":
		return _try_enter_facility(1 if location == "summons" else 7)
	if action_id == "wait_open":
		return _wait_for_opening(denied_slot if denied_slot >= 0 else _room_slot(location, seville_slot))
	if action_id == "sell_all_cargo":
		return _sell_all_cargo()
	if action_id == "host_no_story":
		last_receipt = "等你在旅途中有了新发现，再来讲给我听吧。"
		return true
	if action_id.begins_with("host_story_"):
		_share_host_finding(action_id.trim_prefix("host_story_").to_int())
		return true
	if action_id.begins_with("host_gift_"):
		_give_host_gift(action_id.trim_prefix("host_gift_").to_int())
		return true
	_host_conversation_port = -1
	if action_id == "host_leave":
		_reset_tavern_service()
		return true
	if ((action_id.begins_with("tavern_") and action_id != "tavern_gift") or action_id in ["hire_sailors", "dismiss_sailors"]) \
			and _at_tavern_counter():
		return _act_tavern_service(action_id)
	if action_id == "cancel_partner" or action_id.begins_with("read_partner_"):
		_choosing_fortune_partner = false
		if action_id != "cancel_partner":
			last_receipt = partner_reading(fortune_partners()[action_id.trim_prefix("read_partner_")])
		return true
	if action_id in ["fortune_life","fortune_career","fortune_love","fortune_partner"]:
		if balance < 50:
			last_receipt = "占卜需要 50 金币，你带的钱不够。"
		else:
			balance -= 50
			match action_id:
				"fortune_life": last_receipt = life_fortune()
				"fortune_career": last_receipt = career_fortune()
				"fortune_love": last_receipt = love_fortune()
				"fortune_partner":
					_choosing_fortune_partner = true
					last_receipt = "你想问哪位同伴的运势？"
		return true
	if action_id == "worship_pray":
		var luck_before:=captain_attribute(7)
		if prayed_this_visit:
			last_receipt = "方才已替施主祈过福了。且安心去吧。" if eastern_temple() else "方才已为你祈祷过了。愿你一路平安。"
			return true
		_gain_devotion_luck(sailing_weather._roll(2))
		prayed_this_visit = true
		last_receipt = "阿弥陀佛。愿施主此番出海，风平浪静，满船平安。" if eastern_temple() else "礼拜已毕。愿你和船上的人平安归来。"
		if captain_attribute(7)>luck_before:last_receipt+="　运气 +%d"%(captain_attribute(7)-luck_before)
		return true
	if action_id == "worship_donate": return _donate_at_worship(donation)
	if action_id.begins_with("guild_job_"):
		return _guild_job_action(action_id.trim_prefix("guild_job_"))
	if action_id=="treasure_clue":
		var hunt:=court.commission
		if not treasure_guild_open():return false
		if current_port_id()==int(hunt.guild) and int(hunt.phase)>=1:
			hunt.phase=maxi(int(hunt.phase),2)
			var dealer:=recruit_roster.officer_whereabouts(int(hunt.seller))
			if dealer.is_empty() or int(dealer.port) < 0:
				last_receipt="%s的线索人%s目前不在港内。"%[Outfitter.item(hunt.treasure).name,dealer.get("name","")]
			else:
				last_receipt="%s知道%s的下落。去%s找这位航海士吧。"%[dealer.name,Outfitter.item(hunt.treasure).name,discoveries.PORTS.data[int(dealer.port)].name]
		else:
			hunt.phase=maxi(int(hunt.phase),1)
			last_receipt="%s公会可能有%s的消息。"%[discoveries.PORTS.data[int(hunt.guild)].name,Outfitter.item(hunt.treasure).name]
		return true
	if action_id.begins_with("court_"):
		return _court_action(action_id, ship_name_input)
	if not ali.scene.is_empty():
		var effect := ali.advance(action_id,self)
		if effect=="repairs":_commissioned=true
		if effect=="ship":
			_ship=true
			configure_campaign_flagship("coastal_caravel")
		if effect in ["accept_assignment","decline_assignment","repairs","bank","tavern","office","office_advice","ship","rank","first_sultan","second_sultan","joao","decoy_pier"]:
			location=foreign_port()
			seville_slot=-1
		return true
	if fleet_battle != null:
		return _finish_fleet_battle() if action_id == "fleet_finish" else fleet_battle.act(action_id)
	if otto.duel != null:return otto.play_card(action_id)
	if otto.battle != null:
		return otto.finish_battle(self) if action_id == "otto_settle" else otto.battle.act(action_id)
	if not otto.scene.is_empty():
		var effect := otto.advance(action_id, self)
		if otto.scene=="commission" and otto.page>=25:_opening_grant(300,false)
		match effect:
			"commission":
				_commissioned = true
				_opening_grant(300,true)
				court.rank = 1
				equipped_weapon = Outfitter.item(1).name
				equipped_armor = Outfitter.item(16).name
				inventory.append_array([equipped_weapon,equipped_armor,Outfitter.item(32).name])
			"simpleton":
				_ship = true
				configure_campaign_flagship("coastal_caravel")
				_sailors = 20
				_water_tenths = 200
				_food_tenths = 200
			"bacchus":
				configure_campaign_flagship("bacchus")
				_fleet_ammo = 50
				_sailors = 150
				_water_tenths = 2000
				_food_tenths = 2000
			"audience", "exterior", "matthew_joins":
				if location.ends_with("_room"):
					location = foreign_port()
					seville_slot = -1
		return true
	if action_id.begins_with("fleet_yard_") or action_id.begins_with("fleet_staff_") or action_id.begins_with("fleet_recall_"):
		return _fleet_yard_action(action_id, ship_name_input)
	if action_id == "otto_wait_date":
		_advance_bank_calendar(otto.due - _bank_elapsed_days)
		return true
	if action_id == "otto_wait_meeting":
		_advance_bank_calendar(floori(float(otto.due) / 48.0) - _bank_elapsed_days)
		seville_tick = otto.due % 48
		_check_pursuit_entry()
		return true
	if campaign.battle != null:
		return campaign.finish_battle(self) if action_id == "campaign_settle" else campaign.battle.act(action_id)
	if not campaign.scene.is_empty() or campaign.duel != null:
		var change := campaign.advance(action_id, self, ship_name_input)
		if action_id.begins_with("campaign_capture_"):
			return campaign.captured.is_empty()
		if change == "seizure":
			_ship = true
			_commissioned = true
			configure_campaign_flagship("rebellion")
			_sailors = 120
			_water_tenths = 1000
			_food_tenths = 1000
			cargo["31"] = 10
		if change in ["yard","orders","saber","encouragement","rumor","refusal","defection","manor_reward","manor_greeting","avoid_lisbon_manor","avoid_lisbon_tavern"]:
			location = foreign_port()
			seville_slot = -1
		if change == "allies": campaign.target = Vector2(1922,656)
		return true
	if not pietro.scene.is_empty():
		var result := pietro.advance(action_id)
		if pietro.scene=="sponsor" and pietro.page>=14:_opening_grant(5000,false)
		match result:
			"debt": _bank_hundreds = -10
			"camilo":
				_ship = true
				_commissioned = true
				_sailors = 20
				_water_tenths = 200
				_food_tenths = 200
			"sponsor":
				_opening_grant(5000,true)
				_bank_hundreds = 0
				_bank_coins = 0
				for item: String in ["望远镜","六分仪"]:
					if not inventory.has(item): inventory.append(item)
				collector_contract = true
				collector_port = 0
			"full_price","discount":
				balance -= 2000 if result == "full_price" else 1000
				inventory.append(Pietro.MEDAL_MAP)
			"renew_sponsor":
				collector_contract = true
				collector_port = 0
			"guardian": inventory.append(Pietro.STAFF_MAP)
			"delivery": inventory.erase(Pietro.STAFF)
			"ali": discoveries.japan_unlocked = true
		if result in ["debt","debt_bank","debt_church","camilo","sponsor","commission"]:
			location = foreign_port()
			seville_slot = -1
		return true
	if not ernst.scene.is_empty():
		var effect := ernst.advance(action_id)
		if ernst.scene=="contract" and ernst.page>=15:_opening_grant(Ernst.STARTING_GOLD,false)
		if effect == "ernst_contract":
			_opening_grant(Ernst.STARTING_GOLD,true)
			_ship = true
			_commissioned = true
			_sailors = Ernst.STARTING_SAILORS
			_water_tenths = Ernst.STARTING_SUPPLIES
			_food_tenths = Ernst.STARTING_SUPPLIES
			chart.sign(Ernst.AMSTERDAM)
		if effect in ["exterior", "ernst_contract"]:
			location = foreign_port()
			seville_slot = -1
		if effect == "ernst_renew_contract": chart.sign(Ernst.AMSTERDAM)
		if effect == "ernst_japan_unlocked": discoveries.japan_unlocked = true
		if effect == "ernst_chang_an_unlocked": discoveries.changan_locked = false
		return true
	if action_id == "learn_map":
		balance -= workshop_tuition()
		chart.trained = true
		return true
	if action_id == "sign_map": return chart.sign(current_port_id())
	if action_id == "submit_map":
		var previous_cash := balance
		var previous_fame := adventure_fame
		var receipt := chart.report(current_port_id())
		if receipt.is_empty(): return false
		credit_cash(int(receipt.gold))
		merchant_board.Voyage.remember(self, "survey")
		last_receipt = "报告地理发现，获得 %d 金币和 %d 冒险声望。" % [maxi(0, balance - previous_cash), adventure_fame - previous_fame]
		return true
	if action_id == "appraise_treasure_map":
		if not at_workshop() or balance < TreasureCharts.APPRAISAL_PRICE: return false
		var map := TreasureCharts.first_held(inventory)
		var site := treasure_chart_site(map)
		if site.x < 0: return false
		balance -= TreasureCharts.APPRAISAL_PRICE
		last_receipt = "%s所指的大致位置是%s。" % [map,SeaObservation.bearing(Vector2(site),5)]
		return true
	if finale.is_battle() and naval != null:
		if not naval.act(action_id): return false
		var state := naval.snapshot()
		if not str(state.result).is_empty():
			if not finale.battle_ended(state.result, state.result == "retreat"): return false
			if state.result == "win":
				var credited := credit_cash(3600)
				last_receipt = "敌方旗舰投降，获得 %d 金币。" % credited
			if state.result != "loss":
				_sailors = int(state.player.crew)
				_fleet_ammo = int(state.player.ammo)
			naval = null
		return true
	if finale.is_duel() or not finale.scene.is_empty():
		match finale.advance(action_id, equipped_weapon, duel_armor(), captain_duel_attributes(), self, ship_name_input):
			"finale_battle":
				if finale.encounter_group == -1:
					naval = _martinez_battle(_sailors, equipped_weapon, duel_armor(), campaign_flagship_profile())
			"exterior":
				location = foreign_port() if not foreign_port().is_empty() else "square"
				seville_slot = -1
		return true
	if action_id == "wait_appointment":
		var ticks:=_appointment_ticks()
		if ticks<=0:return false
		var arrival:=seville_tick+ticks
		_advance_bank_calendar(floori(arrival/48.0))
		seville_tick=arrival%48
		if captain_id=="catalina" and campaign.stage==Catalina.LISBON_INN:
			campaign.investigation_step=maxi(2,campaign.investigation_step)
		_check_pursuit_entry()
		return true
	if action_id == "wait_rendezvous":
		var days := maxi(0, finale.rendezvous_day - _bank_elapsed_days)
		if seville_tick > Finale.LAST_DEPARTURE_TICK:
			days = maxi(1, days)
		_advance_bank_calendar(days)
		seville_tick = Finale.FIRST_DEPARTURE_TICK
		return true
	if not nagasaki.scene.is_empty():
		match nagasaki.advance(action_id):
			"japan_unlocked": discoveries.japan_unlocked = true
			"enrico_departed": _enrico = false
			"exterior":
				location = foreign_port() if not foreign_port().is_empty() else "square"
				seville_slot = -1
		return true
	if action_id in ["captain_enrico", "captain_rocco"]:
		var vessel := _first_royal()
		if not vessel.is_empty():
			return assign_crew_officer(vessel.id, "captain", "md_crew_070" if action_id == "captain_enrico" else "md_crew_069")
		prize_captain = action_id.trim_prefix("captain_")
		return true
	if not massawa.scene.is_empty():
		match massawa.advance(action_id):
			"manor_bonus": credit_cash(10000)
			"exterior":
				location = foreign_port() if not foreign_port().is_empty() else "square"
				seville_slot = -1
			"massawa_staff":
				if "圣者之杖" not in inventory: inventory.append("圣者之杖")
			"massawa_crown":
				inventory.erase("圣者之杖")
				if "王家宝冠" not in inventory: inventory.append("王家宝冠")
				location = "massawa"
				seville_slot = -1
		return true
	if action_id == "massawa_maneuver": return massawa.maneuver_to_edge()
	if action_id == "massawa_retreat": return massawa.battle_ended("retreat")
	if action_id == "massawa_audience":
		_check_massawa_entry()
		return true
	if pursuit.is_sea_scene() or not pursuit.scene.is_empty():
		if action_id == "maneuver":
			seville_tick = (seville_tick + 1) % 48
			if seville_tick == 0: _advance_bank_calendar(1)
		if action_id == "take_prize":
			if not _take_royal(ship_name_input): return false
			if _royal_places() > 0: return true
		match pursuit.advance(action_id, equipped_weapon, duel_armor(), captain_duel_attributes()):
			"exterior":
				location = "square" if foreign_port().is_empty() else foreign_port()
				seville_slot = -1
			"catalina_gold": credit_cash(100)
		return true
	if not crown.scene.is_empty():
		match crown.advance(action_id, equipped_weapon, duel_armor(), captain_duel_attributes()):
			"sword":
				if not inventory.has("波刃剑"): inventory.append("波刃剑")
			"lisbon_exterior": location = "square"
			"bordeaux_exterior":
				location = foreign_port()
				seville_slot = -1
		return true
	if action_id.begins_with("outfit_"):
		return _apply_outfitter_action(action_id)
	match action_id:
		"next": location = "street"
		"accept":
			_commissioned = true
			location = "square"
		"take_ship":
			_ship = true
			if captain_id == "joao":
				configure_campaign_flagship("coastal_caravel")
			_sailors = STARTING_SAILORS
			_water_tenths = STARTING_SUPPLY * SUPPLY_SCALE
			_food_tenths = STARTING_SUPPLY * SUPPLY_SCALE
		"recruit": _enrico = true
		"accept_gift":
			_church_gift = "kept"
			credit_cash(1000)
			last_receipt = _opening_line("church_accept")
		"donate_gift":
			_church_gift = "donated"
			devotion_luck = 100
			raid_luck_loss = 0
			last_receipt = _opening_line("church_donate")
		"decline_gift":
			_church_gift = "declined"
			last_receipt = _opening_line("church_decline")
		"tavern_gift":
			farewell_page = 0
		"farewell_next":
			farewell_page += 1
			if farewell_page == FAREWELL_PAYMENT_PAGE:
				credit_cash(1000)
			if farewell_page == FAREWELL_LINES.size():
				_tavern_gift = true
				farewell_page = -1
		"sign_collector":
			collector_contract = true
			collector_port = current_port_id()
		"missing_next":
			tavern_page += 1
			if tavern_page == MISSING_LINES.size():
				tavern_seen = true
				tavern_page = -1
				location = foreign_port()
				seville_slot = -1
		"night_visit":
			mother_page = 0
		"mother_next":
			mother_page += 1
			if mother_page == MOTHER_LINES.size():
				mother_page = -1
				_visited_mother = true
				if "银发饰" not in inventory: inventory.append("银发饰")
				location = "square"
		"get_rapier": inventory.append("刺剑")
		"to_street", "back":
			_return_from_facility()
		"inn_stay":
			_return_from_facility(inn_hour * 2)
		"inn_port_info":
			last_receipt = inn_port_information()
		"street_permit_tip":
			last_receipt = "在王宫可以申请免税证。买卖货物时出示当地认可的免税证，可以免缴交易税。"
		"enter_harbor_town":
			location = str(TOWN_IDS.find_key(regional_id))
			regional_id = -1
			seville_slot = -1
		"santa_return_shore":
			location="regional_pier"
			regional_id=Harbors.SANTA_BARBARA
			seville_slot=-1
		"santa_current":
			last_receipt="领舟人　傍晚风转向，沙嘴外的水先变急。要走就贴着深水，看到白浪断开再向岬外转舵。"
		"santa_water":
			last_receipt="聚落居民　码头木桶里留的是给来船的水。溪口上头是住家的用水点，别把船桶搁在那儿。"
		"sail": _departure_confirmation = true
		"confirm_sail": _depart()
		"cancel_sail": pass
		"sea_event_next": _advance_stowaway()
		_:
			if action_id.begins_with("report_"):
				var previous_fame := adventure_fame
				var previous_cash := balance
				var receipt := discoveries.report(action_id.trim_prefix("report_").to_int(),collector_port)
				if receipt.is_empty(): return false
				credit_cash(int(receipt.gold))
				merchant_board.Voyage.discovery(self, int(receipt.id))
				last_receipt = "%s：获得 %d 金币，冒险声望 +%d" % [receipt.finding, maxi(0, balance - previous_cash), adventure_fame - previous_fame]
			else:
				return false
	return true

func _check_massawa_entry() -> void:
	if pursuit.stage != 14: return
	var slot := seville_slot if location.ends_with("_room") else int(LISBON_SLOTS.get(location, 3 if location == "regional_pier" else -1))
	if slot < 0: return
	var is_open := location == "regional_pier" or facility_open(slot)
	if not is_open: return
	var date := calendar_date(_bank_elapsed_days)
	if nagasaki.stage == Nagasaki.COMPLETE:
		finale.enter(current_port_id(), slot, _facility_tick(slot), adventure_fame, true, _bank_elapsed_days)
		return
	if massawa.stage == Massawa.COMPLETE:
		nagasaki.enter(current_port_id(), slot, adventure_fame, true, prize_captain == "enrico" or fleet_prizes.any(func(ship: Dictionary): return crew_officer(ship.id, "captain") == "md_crew_070"))
		return
	massawa.enter(current_port_id(), slot, adventure_fame, _sea_days - _departure_day, date.x, date.y, date.z, true)

func _check_pursuit_entry() -> void:
	if captain_id=="ali":
		if location.ends_with("_room") and facility_open(seville_slot):ali.enter(current_port_id(),seville_slot,self)
		return
	if captain_id == "otto":
		if location.ends_with("_room") and facility_open(seville_slot):
			otto.enter(current_port_id(), seville_slot, self)
		return
	if captain_id == "catalina":
		if location.ends_with("_room") and facility_open(seville_slot):
			campaign.enter(current_port_id(),seville_slot,self)
		return
	if captain_id == "pietro":
		if location.ends_with("_room") and facility_open(seville_slot):
			pietro.enter(current_port_id(), seville_slot, self)
		return
	if captain_id == "ernst":
		if location.ends_with("_room") and facility_open(seville_slot):
			var dispatch:=Ernst.event_seed(calendar_date(_bank_elapsed_days),_facility_tick(seville_slot),
				voyage_experience.navigation,voyage_experience.navigation_xp)
			ernst.enter(current_port_id(), seville_slot, adventure_fame, chart.client == Ernst.AMSTERDAM,dispatch)
		return
	_check_massawa_entry()
	if pursuit.stage == 0: return
	if location.ends_with("_room"):
		pursuit.enter(foreign_port(), seville_slot, _facility_tick(seville_slot), adventure_fame, facility_open(seville_slot), _sea_days - _departure_day)
	elif location == "regional_pier":
		pursuit.enter("pier_%d" % regional_id, 3, seville_tick, adventure_fame, true, _sea_days - _departure_day)
	else:
		if LISBON_SLOTS.has(location):
			var slot: int = LISBON_SLOTS[location]
			pursuit.enter("lisbon", slot, _facility_tick(slot), adventure_fame, facility_open(slot), _sea_days - _departure_day)

func _check_crown_entry() -> void:
	if captain_id != "joao": return
	var open := facility_open(_room_slot(location, seville_slot))
	crown.enter(crown.room_key(location,seville_slot), tavern_seen, open)


func _depart() -> void:
	var agreed_port:=current_port_id()
	if not finale.depart(current_port_id(), seville_tick, _bank_elapsed_days):
		if location in FOREIGN_TOWNS:
			location += "_room"
			seville_slot = 3
		return
	var legacy_departure := not _visit_is_current() or bool(_active_visit.clock_committed)
	var leaving_pier := at_supply_pier()
	if _visit_is_current():
		_finish_facility_visit(-1, captain_id == "joao" and leaving_pier)
	if not _departed:
		# Opening day starts with a nonzero JP scenario clock. Later days
		# inherit their phase from midnight or the inn, even after docking.
		if _bank_elapsed_days == 0:
			sailing_weather.begin_day(0, seville_tick)
		# Preserve the first voyage clock in pier checkpoints that predate visits.
		if captain_id == "joao":
			if legacy_departure:
				seville_tick = FIRST_DEPARTURE_TICK
			fleet_contacts.first_joao_departure(sailing_weather.seed)
		elif captain_id == "otto":
			fleet_contacts.first_otto_departure(sailing_weather.seed)
		_consume_sea_days(1)
	elif leaving_pier:
		# On re-embarkation JP issues rations without a date change. This is not a
		# calendar rollover and must not advance the voyage day counter.
		_issue_rations()
	if pursuit.stage == 10 and _sea_days > _departure_day:
		pursuit.sailed_since_second_reunion = true
	east.deferred = false
	_departure_day = _sea_days
	pursuit.depart(crown.stage == 6)
	massawa.depart(current_port_id())
	if captain_id == "ali":ali.departure()
	if captain_id == "catalina": campaign.departure(current_port_id())
	if captain_id == "otto": otto.departure(current_port_id(), self)
	merchant_board.Voyage.depart(self)
	merchant_realm.depart(current_port_id())
	_departed = true
	location = "sea"
	sailing_weather.begin_passage(_bank_elapsed_days, seville_tick)
	regional_id = -1
	seville_slot = -1
	MerchantBoard.Showdown.depart(self,agreed_port)


func realm_port_nation(port_id: int) -> int:
	return int(economy.port_state(port_id).get("owner", -1))


func realm_port_blocked(port_id: int) -> bool:
	return merchant_realm.hostile(realm_port_nation(port_id))


func realm_ship_room() -> bool:
	return fleet_prizes.size() + merchant_realm.reserved() < NavalBattle.FLEET_LIMIT - 1


func _can_use_port_services() -> bool:
	return _ship and _port_interaction_available()


func _port_interaction_available() -> bool:
	if tavern_page >= 0 or farewell_page >= 0 or mother_page >= 0:
		return false
	for story in [ali, campaign, otto, pietro, ernst, finale]:
		if not story.scene.is_empty() or story.is_complete(): return false
	if fleet_battle != null or naval != null or otto.battle != null or campaign.battle != null: return false
	if otto.duel != null or campaign.duel != null or finale.is_duel(): return false
	return nagasaki.scene.is_empty() and massawa.scene.is_empty() and pursuit.scene.is_empty() and crown.scene.is_empty()


func _can_use_merchant_counter(slot: int) -> bool:
	return _open_facility_slot() == slot and _can_use_port_services()


# New-game opt-in and a visit to the guild use the same opening ledger.
# Neither loading a save nor switching the global preset can start a campaign.
func register_merchants()->bool:
	if merchant_board.active():return false
	economy.open_overseas()
	market_rates.open_overseas()
	merchant_board.bind_market(economy,market_rates)
	merchant_board.start(_bank_elapsed_days)
	merchant_board.meet_in_port(current_port_id())
	MerchantBoard.World.Wars.sync(self,_bank_elapsed_days)
	discoveries.overseas_enabled=true
	discoveries.sighting_revision+=1
	if regional_mode==0:regional_mode=1
	return true


func conclude_company_merger(quote:Dictionary)->bool:
	return MerchantBoard.Agreement.accept(self,quote)

func company_action(action:String,id:="") -> bool:
	var z:=merchant_board.region(current_port_id())
	if z<0 or not _can_use_merchant_counter(1 if action=="hire" else 6):return false
	if action=="register":
		if not register_merchants():return false
		last_receipt="商会已登记。各地公会可接货单，酒馆可查转会消息。"
		return true
	if not merchant_board.active():return false
	match action:
		"challenge_boss":return MerchantBoard.Showdown.sign(self,id)
		"cancel_boss":return MerchantBoard.Showdown.withdraw(self,id)
		"commission","handover":
			var result:=MerchantBoard.Commissions.handle(self,action,id)
			if result.is_empty():return false
			merchant_board._note(result)
			last_receipt=result
		"partner","solo":
			if not merchant_board.accept(self,id,action=="partner"):return false
			last_receipt="货单已签。请在起港交易所买入，运至指定港卖出。"
		"cancel":
			if not merchant_board.cancel(id):return false
			last_receipt="已退单，这笔货单不计销售额。"
		"hire":
			if not merchant_board.hireable(id,z) or officer_capacity_count()>=RecruitRoster.MAX_OFFICERS:return false
			var p:Dictionary=merchant_board.people[id]
			var fee:=2*int(p.wage)
			if balance<fee:return false
			balance-=fee
			merchant_board.hire(id,z)
			last_receipt="%s加入船队，支付聘金 %d 金。"%[p.name,fee]
		_:return false
	return true


func investment_sector() -> String:
	if not trading_port().is_empty():return "commerce"
	if _at_fleet_shipyard():return "industry"
	return ""

func invest(amount: int) -> Dictionary:
	var sector:=investment_sector()
	if sector.is_empty():return {}
	var previous_owner: int = economy.port_state(current_port_id()).get("owner",-1)
	var result:=economy.invest(current_port_id(),country_id,sector,amount,balance)
	if result.ok:
		balance-=int(result.cost)
		if captain_id=="ming" and east.step in [5,6] and current_port_id()==86 and not east.malacca_invested:
			east.malacca_invested=true
			merchant_board._note("长风出资修整马六甲西滩泊位。当地船户答应替我们修船。")
		if result.owner!=previous_owner: diplomacy.switch_alliance(previous_owner,result.owner)
		MerchantBoard.World.Wars.sync(self,_bank_elapsed_days)
	return result

func trading_port() -> String:
	if _can_use_merchant_counter(0):
		return "lisbon" if location == "market" else foreign_port()
	return ""


func at_bank() -> bool:
	return _open_facility_slot() == BANK_SLOT and _port_interaction_available()


func bank_limit(operation: String) -> int:
	if not at_bank(): return 0
	var account := bank_account
	match operation:
		"deposit":
			if balance <= BANK_DEPOSIT_THRESHOLD or account < 0: return 0
			return mini(balance, BANK_ACCOUNT_CAP - account)
		"withdraw":
			if balance > BANK_CASH_CAP - 100: return 0
			return mini(maxi(account, 0), BANK_CASH_CAP - balance)
		"borrow":
			# MD bank counter $44d56 compares the signed hundreds before adding coins.
			var rank := _court_rank()
			var credit_hundreds := 10 + 100 * rank * rank
			if account > 0 or _bank_hundreds <= -credit_hundreds: return 0
			return mini(credit_hundreds * 100 + account, maxi(0, BANK_CASH_CAP - balance))
		"repay": return mini(balance, maxi(-account, 0))
		_: return 0


func bank_quote(operation: String, quantity: int) -> Dictionary:
	if quantity <= 0 or quantity > bank_limit(operation):
		return {}
	var transfer := quantity if operation in ["deposit", "repay"] else -quantity
	return {"cash": balance - transfer, "account": bank_account + transfer}


func bank_transaction(operation: String, quantity: int) -> bool:
	var quote := bank_quote(operation, quantity)
	if quote.is_empty():
		return false
	balance = int(quote.cash)
	_set_bank_account(int(quote.account), true)
	var label: String = {"deposit": "已存入", "withdraw": "已取出", "borrow": "已借入", "repay": "已偿还"}[operation]
	last_action_notice = "%s %d 金币。" % [label, quantity]
	return true


@warning_ignore("integer_division")
func _guard_blocks_palace() -> bool:
	var issuer := Court.issuer_at(current_port_id())
	if issuer<0 or diplomacy.standing(issuer)>80: return false
	var response := diplomacy.roll_guard_response(issuer,captain_id,voyage_experience.combat)
	if response.is_empty(): return false
	if response=="escape":
		_deny_door("卫兵试图拘捕船长。你脱身回到街上。")
	else:
		balance /= 5
		if bank_account>0:
			var account := bank_account
			_set_bank_account(account-account*4/5,false)
		_deny_door("卫兵拘捕了船长。王室收走约五分之四的钱财，随后赦免并释放你。")
	return true


func _set_bank_account(amount: int, at_counter: bool) -> void:
	# The ROM till and monthly update encode exact negative hundreds differently.
	@warning_ignore("integer_division")
	var hundreds := amount / 100 - int(at_counter and amount < 0)
	_bank_hundreds = hundreds if at_counter or amount>=0 else floori(amount / 100.0)
	_bank_coins = amount - 100 * _bank_hundreds


var payroll_notice := ""


func monthly_wages() -> int:
	var total := 0
	for actor: Dictionary in _base_officers():
		total += int(actor.get("wage",0))
	return total


func _advance_bank_calendar(days: int) -> void:
	if not trade_convoys.active():
		_advance_bank_calendar_base(days)
		return
	var remaining := mini(days, CalendarState.MAX_DAYS - _bank_elapsed_days)
	while remaining > 0 and trade_convoys.active():
		_advance_bank_calendar_base(1)
		trade_convoys.advance_day(self)
		remaining -= 1
	_advance_bank_calendar_base(remaining)


func _advance_bank_calendar_base(days: int) -> void:
	# Settle each month with the owners at that time, even on a long voyage.
	var remaining:=mini(days,CalendarState.MAX_DAYS-_bank_elapsed_days)
	while remaining>0:
		var step:=remaining
		if merchant_board.active() and remaining>1:
			# Once the sea clock is live, NPC orders and companies share port
			# stocks, influence and prices. Resolve them in calendar order even
			# during a multi-day stay, before calculating the following day.
			step=1 if fleet_contacts.has_live_clock() else mini(remaining,MerchantBoard._next_month(self,_bank_elapsed_days)-_bank_elapsed_days)
		_settle_calendar_step(step)
		remaining-=step


func _settle_calendar_step(days: int) -> void:
	if days <= 0: return
	sailing_weather.oil_days = maxi(0, sailing_weather.oil_days - days)
	_shared_finding_today = false
	var previous_days := _bank_elapsed_days
	_bank_elapsed_days = mini(_bank_elapsed_days + days, CalendarState.MAX_DAYS)
	merchant_realm.advance_shipping(self,previous_days,_bank_elapsed_days)
	merchant_board.advance(_bank_elapsed_days,self)
	merchant_realm.advance(self,_bank_elapsed_days)
	var months := _bank_month_index(_bank_elapsed_days) - _bank_month_index(previous_days)
	if months>0:
		var date := calendar_date(_bank_elapsed_days)
		if date.x*100+date.y>=Court.expiry(calendar_date(previous_days)):
			for issuer in Court.COUNTRY_IDS:
				var permit: String=Outfitter.permit(issuer,true).name
				while permit in inventory:inventory.erase(permit)
	var fleet_month_start := previous_days
	for month in months:
		var boundary := MerchantBoard._next_month(self, fleet_month_start)
		fleet_contacts.settle_days(self, fleet_month_start, boundary)
		fleet_month_start = boundary
		economy.settle_month()
		var monthly_revenues:=FleetContacts.country_revenues(economy)
		for nation in Court.COUNTRY_IDS:
			var revenue:=0
			if nation<Economy.NATION_COUNT:
				revenue=int(monthly_revenues[nation])
			else:
				for amount in economy.regional_revenues(nation):revenue+=amount
			diplomacy.accrue_royal_aid(nation,revenue,_court_rank())
		fleet_contacts.plan_month(self, fleet_month_start, monthly_revenues)
		fleet_contacts.advance_month(_sea_days,monthly_revenues)
		market_rates.settle_month()
		recruit_roster.advance_month()
		# $303C0 accumulates salaries for all occupied slots. If there
		# isn't enough gold, $30408 skips the whole payment.
		var wages := monthly_wages()
		if wages > 0:
			var paid := balance >= wages
			if paid: balance -= wages
			if is_at_sea():
				payroll_notice = ("提督，已经给大家发了 %d 金币的薪金。" if paid else "提督，资金不足，无法发放本月的 %d 金币薪金。") % wages
	fleet_contacts.settle_days(self, fleet_month_start, _bank_elapsed_days)
	MerchantBoard.World.Wars.close_settled(self,_bank_elapsed_days)
	if bank_account==0:return
	for month in months:
		var account := bank_account
		var next:=CalendarState.balance_after_interest(account)
		_set_bank_account(next, false)
		if next == account: break


func _bank_month_index(elapsed_days: int) -> int:
	var date := calendar_date(elapsed_days)
	return date.x * 12 + date.y - 1

func calendar_date(elapsed_days: int) -> Vector3i:
	var day := BANK_EPOCH + elapsed_days
	@warning_ignore("integer_division")
	var cycle := day / BANK_CYCLE_DAYS
	day %= BANK_CYCLE_DAYS
	for year in 400:
		var leap := int(year in [0, 200, 300])
		if day >= 365 + leap:
			day -= 365 + leap
			continue
		for month in BANK_MONTH_LENGTHS.size():
			var month_days: int = BANK_MONTH_LENGTHS[month] + (leap if month == 1 else 0)
			if day < month_days:
				return Vector3i(1500 + cycle * 400 + year, month + 1, day + 1)
			day -= month_days
	return Vector3i.ZERO


func cargo_count() -> int:
	var total := 0
	for quantity: int in cargo.values():
		total += quantity
	return total


func hold_used() -> int:
	return ship_supply_space(0) + cargo_count()


func hold_capacity() -> int:
	return int(_flagship_class().get("hold", HOLD_SPACE))

func hold_free() -> int:
	return ship_hold_space(0)


var _materials_tenths := 0

func ship_supply(index: int, kind: String) -> int:
	if kind == "ammo":
		return (_flagship_ammo() if index == 0 else int(fleet_prizes[index - 1].ammo)) * SUPPLY_SCALE
	if index > 0:
		return int(fleet_prizes[index - 1].get(kind + "_tenths", 0))
	match kind:
		"water": return _water_tenths
		"food": return _food_tenths
		"materials": return _materials_tenths
	return 0

func _set_ship_supply(index: int,kind: String,value: int) -> void:
	if kind == "ammo":
		@warning_ignore("integer_division")
		var barrels := value / SUPPLY_SCALE
		if index == 0:
			_fleet_ammo = barrels
		else:
			fleet_prizes[index - 1].ammo = barrels
	elif index > 0:
		fleet_prizes[index - 1][kind + "_tenths"] = value
	else:
		match kind:
			"water": _water_tenths = value
			"food": _food_tenths = value
			"materials": _materials_tenths = value

func fleet_supply(kind: String) -> int:
	var total:=0
	for index in cargo_ships():total+=ship_supply(index,kind)
	return total

func stock_text(kind: String,index:=0) -> String:
	if not SUPPLY_NAMES.has(kind):return ""
	var tenths:=fleet_supply(kind) if index==ALL_SHIPS else ship_supply(index,kind)
	var barrels:=float(tenths)/SUPPLY_SCALE
	# Round only the readout. Stock, stowage, consumption and saving all
	# use tenths. Fleet totals are rounded after adding the raw stocks.
	if kind in ["water","food"]:
		return str(roundi(barrels))
	return str(int(barrels)) if tenths%SUPPLY_SCALE==0 else "%.1f"%barrels


func at_supply_pier() -> bool:
	var at_pier := location in ["pier", "regional_pier"] or (location.ends_with("_room") and seville_slot == 3)
	return at_pier and _can_use_port_services()


func supply_price(kind: String) -> int:
	if not at_supply_pier(): return 0
	return market_rates.provision_price(current_port_id(), kind)


func supply_limit(kind: String,index:=0) -> int:
	if not at_supply_pier() or not SUPPLY_NAMES.has(kind) or index<0 or index>fleet_prizes.size():return 0
	var free:=ship_hold_space(index)
	var price:=supply_price(kind)
	if price==0:return free
	@warning_ignore("integer_division")
	return mini(free,balance/price)

## Keep partial barrels. Full provisioning fills each available hold with water
## and food, compensating for any imbalance before splitting the remaining space.
@warning_ignore("integer_division")
func full_supply_quote() -> Dictionary:
	if not at_supply_pier(): return {}
	var plan := {"water": 0, "food": 0, "cost": 0, "loads": []}
	for index in cargo_ships():
		var room := ship_hold_space(index)
		if room == 0: continue
		var delta := (ship_supply(index, "food") - ship_supply(index, "water")) / SUPPLY_SCALE
		var water := clampi((room + delta) / 2, 0, room)
		# Both halves truncate separately on MD. A 145-unit empty hold
		# takes 72 + 72, leaving the last space free for manual loading.
		var food := clampi((room - delta) / 2, 0, room)
		if water + food == 0: continue
		plan.loads.append({"index":index, "water":water, "food":food})
		plan.water += water
		plan.food += food
	plan.cost = plan.water * supply_price("water") + plan.food * supply_price("food")
	return plan


func fill_ship_stores(request: Dictionary, vessel: int) -> bool:
	var plan := full_supply_quote()
	if plan.is_empty() or request != plan: return false
	for row: Dictionary in plan.loads:
		if row.index != vessel: continue
		var cost: int = row.water * supply_price("water") + row.food * supply_price("food")
		if cost > balance: return false
		for kind in ["water","food"]:
			_set_ship_supply(vessel,kind,ship_supply(vessel,kind) + int(row[kind])*SUPPLY_SCALE)
		balance -= cost
		return true
	return false


func fill_stores(request: Dictionary) -> bool:
	var plan := full_supply_quote()
	if plan.is_empty() or request != plan or plan.loads.is_empty() or plan.cost > balance: return false
	for load_row: Dictionary in plan.loads:
		for kind: String in ["water", "food"]:
			var total := ship_supply(load_row.index, kind) + int(load_row[kind]) * SUPPLY_SCALE
			_set_ship_supply(load_row.index, kind, total)
	balance -= plan.cost
	return true


func resupply(kind: String,quantity: int,index:=0) -> bool:
	if quantity<=0 or quantity>supply_limit(kind,index):return false
	var cost := quantity * supply_price(kind)
	balance -= cost
	_set_ship_supply(index,kind,ship_supply(index,kind)+quantity*SUPPLY_SCALE)
	last_action_notice = "已补给 %d 桶%s，支付 %d 金币。" % [quantity, SUPPLY_NAMES[kind], cost]
	return true

@warning_ignore("integer_division")
func discard_limit(kind: String,index:=0) -> int:
	if not at_supply_pier() or not SUPPLY_NAMES.has(kind) or index<0 or index>fleet_prizes.size():return 0
	return ship_supply(index,kind)/SUPPLY_SCALE

func discard_supply(kind: String,quantity: int,index:=0) -> bool:
	if quantity<=0 or quantity>discard_limit(kind,index):return false
	_set_ship_supply(index,kind,ship_supply(index,kind)-quantity*SUPPLY_SCALE)
	_departure_confirmation = _departure_confirmation and _ready_to_depart()
	last_action_notice = "已卸下 %d 桶%s。" % [quantity, SUPPLY_NAMES[kind]]
	return true


func _escort_layout(ship: Dictionary) -> Dictionary:
	return _escort_layout_with_fittings(ship, _yard_fittings.get(ship.id, {}))


static func _escort_layout_with_fittings(ship: Dictionary, fittings: Dictionary) -> Dictionary:
	var layout: Dictionary = fittings.get("layout", {})
	if not layout.is_empty():
		return layout
	var model := FleetYard.Shipyard.native_shipyard_model(ship.get("type", ""))
	if str(ship.id).begins_with("md-") and not model.is_empty():
		return {"hold": int(model.used_hold), "gunports": int(model.used_guns)}
	return {"hold": int(model.get("hold", 0)), "gunports": int(model.get("guns", ship.guns))}


func _escort_capacity(ship: Dictionary) -> int:
	return int(_escort_layout(ship).hold)

func merchant_stock(id: int) -> int:
	var units:=int(cargo.get(str(id),0))
	for ship: Dictionary in fleet_prizes:
		units+=int(ship.get("cargo",{}).get(str(id),0))
	return units

func merchant_capacity() -> int:
	var total:=hold_capacity()
	for ship: Dictionary in fleet_prizes:
		if int(ship.get("staff",0))>0:total+=_escort_capacity(ship)
	return total

const MANIFEST_SLOTS := 5
const ALL_SHIPS := -1
const MARKET_CHECKOUT_SHIP := -2
var _market_checkout_ship := ALL_SHIPS

func ship_manifest(index: int) -> Dictionary:
	return cargo if index==0 else fleet_prizes[index-1].cargo

func ship_hold_space(index: int) -> int:
	return maxi(0, _ship_hold_remaining(index))


func _ship_hold_remaining(index: int) -> int:
	if index == 0:
		return hold_capacity() - hold_used()
	var ship := fleet_prizes[index - 1]
	return _escort_capacity(ship) - _manifest_units(ship.cargo) - ship_supply_space(index)


## Commodities use units. Supplies use tenths of a barrel, with whole barrels for materials and ammunition.
@warning_ignore("integer_division")
# A moored escort can give up the whole watch. A flagship or ship under way
# must retain a sailor. As with hiring, use the current refitted berth count.
func sailor_transfer_limit(source: int, target: int) -> int:
	if not _can_use_port_services() or voyage_lost or source == target \
			or source < 0 or target < 0 or source > fleet_prizes.size() or target > fleet_prizes.size():
		return 0
	var roster := fleet_yard_roster()
	var origin := roster[source]
	var destination := roster[target]
	if origin.hull <= 0 or destination.hull <= 0:
		return 0
	var reserve := 1 if source == 0 or is_at_sea() else 0
	return maxi(0, mini(int(origin.crew) - reserve, int(destination.crew_max) - int(destination.crew)))


func transfer_town_sailors(source: int, target: int, count: int) -> bool:
	if is_at_sea() or count <= 0 or count > sailor_transfer_limit(source, target):
		return false
	for index: int in [source, target]:
		var change := count if index == target else -count
		if index == 0:
			_sailors += change
		else:
			var escort := fleet_prizes[index - 1]
			_set_escort_crew(escort, int(escort.staff) + change)
	_departure_confirmation = false
	return true


func town_transfer_limit(source: int, target: int, item: String) -> int:
	if is_at_sea() or not _can_use_port_services() or voyage_lost or source == target \
			or source < 0 or target < 0 or source > fleet_prizes.size() or target > fleet_prizes.size():
		return 0
	var space := _ship_hold_remaining(target)
	if space < 0:
		return 0
	if SUPPLY_NAMES.has(item):
		var stock := ship_supply(source, item)
		if item in ["water", "food"]:
			# Partial barrels share the same hold space as the supply already aboard.
			var remainder := ship_supply(target, item) % SUPPLY_SCALE
			return mini(stock, (space + 1) * SUPPLY_SCALE - 1 - remainder)
		return mini(stock / SUPPLY_SCALE, space) * SUPPLY_SCALE
	if not item.is_valid_int() or item != str(item.to_int()) or item.to_int() not in range(MARKET_DATA.data.names.size()):
		return 0
	var manifest := ship_manifest(target)
	if not manifest.has(item) and manifest.size() >= MANIFEST_SLOTS:
		return 0
	return mini(int(ship_manifest(source).get(item, 0)), space)


func transfer_town_cargo(source: int, target: int, item: String, quantity: int) -> bool:
	if quantity <= 0 or quantity > town_transfer_limit(source, target, item):
		return false
	if SUPPLY_NAMES.has(item):
		if item in ["materials", "ammo"] and quantity % SUPPLY_SCALE != 0:
			return false
		_set_ship_supply(source, item, ship_supply(source, item) - quantity)
		_set_ship_supply(target, item, ship_supply(target, item) + quantity)
	else:
		_change_manifest(ship_manifest(source), item.to_int(), -quantity)
		_change_manifest(ship_manifest(target), item.to_int(), quantity)
	_departure_confirmation = _departure_confirmation and _ready_to_depart()
	return true

func ship_supply_space(index: int) -> int:
	var occupied := 0
	for kind: String in SUPPLY_NAMES:
		@warning_ignore("integer_division")
		occupied += ship_supply(index, kind) / SUPPLY_SCALE
	return occupied

func cargo_ships(selected:=ALL_SHIPS,include_unstaffed:=false) -> Array[int]:
	var ships: Array[int]=[]
	for index in range(fleet_prizes.size()+1):
		if selected!=ALL_SHIPS and selected!=index:continue
		if index==0 or include_unstaffed or int(fleet_prizes[index-1].get("staff",0))>0:ships.append(index)
	return ships

func room_for_goods(index: int,id: int) -> int:
	var hold:=ship_manifest(index)
	# The MD vessel selector ($3DD52) requires one unoccupied slot even for a top-up.
	if id>=0 and hold.size()>=MANIFEST_SLOTS:return 0
	return ship_hold_space(index)

func merchant_space(id: int=-1, selected:=ALL_SHIPS) -> int:
	var space:=0
	for index in cargo_ships(selected):space+=room_for_goods(index,id)
	return space

func _manifest_units(hold: Dictionary) -> int:
	var total:=0
	for n in hold.values():total+=int(n)
	return total

func _change_manifest(hold: Dictionary,id: int,delta: int) -> void:
	var key:=str(id)
	var amount:=int(hold.get(key,0))+delta
	if amount>0:hold[key]=amount
	else:hold.erase(key)

func take_goods(id: int,units: int) -> bool:
	if units<=0 or merchant_stock(id)<units:return false
	merchant_board.fill(self,-1,id,false,units)
	for index in range(fleet_prizes.size()+1):
		var hold:=ship_manifest(index)
		var used:=mini(units,int(hold.get(str(id),0)))
		_change_manifest(hold,id,-used)
		units-=used
		if units==0:break
	return true

func _load_goods(id: int, units: int) -> bool:
	var loads := {}
	for index in cargo_ships():
		var amount := mini(units, _freight_space(index, id))
		if amount > 0:
			loads[index] = amount
			units -= amount
		if units == 0: break
	if units > 0: return false
	for index: int in loads:
		_change_manifest(ship_manifest(index), id, loads[index])
	return true

func _freight_space(index: int, id: int) -> int:
	var manifest := ship_manifest(index)
	if manifest.size() >= MANIFEST_SLOTS and not manifest.has(str(id)):
		return 0
	return ship_hold_space(index)

func market_goods() -> Array[Dictionary]:
	var goods: Array[Dictionary] = []
	var port := trading_port()
	if port.is_empty(): return goods
	var port_id := int(TOWN_IDS[port])
	var state := economy.port_state(port_id)
	var commerce := int(state.commerce)
	var exempt := has_tax_permit(int(state.owner))
	for id in MARKET_DATA.data.names.size():
		var purchase := _adjust_market_price(market_rates.price(port_id, id, true, commerce, exempt), true, id)
		if purchase > 0 or merchant_stock(id)>0:
			var sale := _adjust_market_price(market_rates.price(port_id, id, false, commerce, exempt), false, id)
			goods.append({"id":id, "name":MARKET_DATA.data.names[id], "buy":purchase, "sell":sale})
	return goods


## Unit prices are the current counter prices. Limits and totals include fleet
## space, cash and price changes between ships.
func market_buy_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for good: Dictionary in market_goods():
		if good.buy <= 0:
			continue
		var quote := trade_quote(int(good.id), true, MAX_BALANCE, ALL_SHIPS)
		rows.append(good.merged({"price": good.buy, "limit": quote.units, "total_gold": quote.total}))
	return rows


func market_buy_slot_ids() -> Array:
	# Offers are stored in the native row order, with the specialty in its own slot.
	var offers: Dictionary = MarketRates.RULES.data.ports[current_port_id()].offers
	return offers.keys().filter(func(id):return merchant_board.active() or int(id)<46).map(func(id: String): return int(id))


## The ledger's existing two-argument buy signal settles synchronously in its host.
func with_market_checkout_ship(ship: int, checkout: Callable) -> void:
	var previous := _market_checkout_ship
	_market_checkout_ship = ship
	checkout.call()
	_market_checkout_ship = previous


func market_sell_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for good: Dictionary in market_goods():
		var boxes := merchant_stock(int(good.id))
		if good.sell <= 0 or boxes <= 0:
			continue
		var quote := trade_quote(int(good.id), false, boxes)
		rows.append(good.merged({"price": good.sell, "boxes": boxes, "limit": quote.units,
			"total_gold": int(quote.cash_after) - balance}))
	return rows


## Quotes in product order using the same per-vessel settlement as single sales.
## total_gold is the amount credited to the purse after its cap.
func sell_all_cargo_preview() -> Dictionary:
	var items: Array[Dictionary] = []
	var preview := {"total_boxes": 0, "total_gold": 0, "items": items}
	if market_trade_blocked or trading_port().is_empty():
		return preview
	var rates := _trade_rate_snapshot(current_port_id())
	var cash := balance
	for id in MARKET_DATA.data.names.size():
		var boxes := merchant_stock(id)
		if boxes <= 0:
			continue
		var quote := _plan_trade(id, false, boxes, ALL_SHIPS, cash, rates)
		if quote.units == 0:
			continue
		items.append({"id": id, "name": MARKET_DATA.data.names[id], "boxes": quote.units,
			"total_gold": int(quote.cash_after) - cash, "gross_gold": quote.total, "lots": quote.lots})
		cash = int(quote.cash_after)
		preview.total_boxes += int(quote.units)
	preview.total_gold = cash - balance
	return preview


func _sell_all_cargo() -> bool:
	var preview := sell_all_cargo_preview()
	if preview.total_boxes == 0:
		return false
	for item: Dictionary in preview.items:
		_commit_trade_lots(int(item.id), false, item.lots)
	balance += int(preview.total_gold)
	notes.high_sale=maxi(notes.high_sale,int(preview.total_gold))
	last_action_notice = "已卖出 %d 类船货，共 %d 箱，实收 %d 金币。" % [
		preview.items.size(), preview.total_boxes, preview.total_gold]
	for item: Dictionary in preview.items:
		_company_trade(int(item.id),false,int(item.boxes),int(item.gross_gold),item.lots)
	return true


func market_price(id: int, buying: bool) -> int:
	var port := trading_port()
	if port.is_empty() or id < 0 or id >= MARKET_DATA.data.names.size(): return 0
	var port_id:=int(TOWN_IDS[port])
	var state:=economy.port_state(port_id)
	var owner:=int(state.owner)
	var exempt := has_tax_permit(owner)
	return _adjust_market_price(market_rates.price(port_id, id, buying, int(state.commerce), exempt), buying, id)


func _adjust_market_price(base_price: int, buying: bool, good_id: int) -> int:
	if base_price > 0 and market_haggle_price.is_valid() and _visit_is_current():
		return int(market_haggle_price.call(base_price, buying, int(_active_visit.visit_id), good_id))
	return base_price


func market_terms_text() -> String:
	if trading_port().is_empty():
		return ""
	var port := current_port_id()
	var state := economy.port_state(port)
	var terms := "持证免征买入税" if has_tax_permit(int(state.owner)) else "买入税 20%"
	var rules: Dictionary = MarketRates.RULES.data.ports[port]
	var special := int(rules.special)
	if special in range(MARKET_DATA.data.names.size()) and (market_price(special,true)>0 or int(state.commerce) >= int(rules.offers[str(special)][0])):
		terms += "　特产 " + str(MARKET_DATA.data.names[special])
		if market_price(special, true) == 0:
			terms += "（暂缺）"
	if merchant_board.active():
		for good in preload("res://data/overseas.json").data.goods:
			if good.origin==port and good.id!=special:
				terms+="　"+str(good.name)
	return terms


func trade_quote(id: int,buying: bool,requested: int,selected:=MARKET_CHECKOUT_SHIP) -> Dictionary:
	if market_trade_blocked or requested <= 0 or trading_port().is_empty() or id < 0 or id >= MARKET_DATA.data.names.size():
		return {"units": 0, "total": 0, "lots": [], "cash_after": balance}
	if selected == MARKET_CHECKOUT_SHIP:
		selected = _market_checkout_ship if buying else ALL_SHIPS
	return _plan_trade(id, buying, requested, selected, balance, _trade_rate_snapshot(current_port_id()))


func _trade_rate_snapshot(port: int) -> Array[int]:
	var rates: Array[int] = []
	rates.resize(10)
	var groups: Array = MarketRates.RULES.data.groups
	for id in groups.size():
		var group := int(groups[id])
		if rates[group] == 0:
			rates[group] = market_rates.base_percent(port, id)
	return rates


@warning_ignore("integer_division")
func _plan_trade(id: int, buying: bool, requested: int, selected: int, cash: int, rates: Array[int], agreed_price := 0) -> Dictionary:
	var plan := {"units": 0, "total": 0, "lots": [], "cash_after": cash}
	var port := current_port_id()
	var state:=economy.port_state(port)
	var commerce:=int(state.commerce)
	var exempt:=has_tax_permit(int(state.owner))
	var group := int(MarketRates.RULES.data.groups[id])
	for index in cargo_ships(selected,not buying):
		var rate := rates[group]
		var price := _adjust_market_price(market_rates.quoted_at(port, id, buying, commerce, exempt, rate), buying, id)
		if price<=0:break
		if agreed_price > 0:
			price = agreed_price
		var available:=room_for_goods(index,id) if buying else int(ship_manifest(index).get(str(id),0))
		var units:=mini(available,requested-int(plan.units))
		if buying:
			units=mini(units,int(plan.cash_after)/price)
		if units<=0:continue
		plan.lots.append({"ship":index,"units":units,"price":price})
		plan.units+=units
		plan.total+=units*price
		# The MD sale counter unloads the entire lot, then caps the purse ($3F05C).
		if buying:
			plan.cash_after -= units * price
		else:
			plan.cash_after += receivable_cash(int(plan.cash_after), units * price)
		var effect:=market_rates.trade_effect(port,id,buying,units,price,commerce,rate)
		rates[group] = effect.x
		for category in rates.size():
			rates[category] = clampi(rates[category] + effect.y, 50, 150)
		if plan.units == requested:
			break
	return plan

func trade_limit(id: int,buying: bool,selected:=ALL_SHIPS) -> int:
	return int(trade_quote(id,buying,MAX_BALANCE,selected).units)

func trade(id: int,buying: bool,quantity: int,selected:=ALL_SHIPS) -> bool:
	return not settle_trade(id,buying,quantity,selected).is_empty()

func settle_trade(id: int,buying: bool,quantity: int,selected:=MARKET_CHECKOUT_SHIP) -> Dictionary:
	var quote:=trade_quote(id,buying,quantity,selected)
	return _settle_quote(id, buying, quantity, quote)


## A counteroffer applies to one shipment. Never change the posted price.
## JP $3E4BC. Lisbon example: 45 -> 40 -> 44 -> 42.
func purchase_terms(id: int, bid: int) -> Dictionary:
	var price := market_price(id, true)
	if market_trade_blocked or price <= 0 or bid < 1 or bid > price:
		return {}
	var owner := int(economy.port_state(current_port_id()).owner)
	var accountant := crew_officer("flagship", "accountant")
	var trained := false
	if not accountant.is_empty():
		for member in fleet_officers():
			if member.id != accountant: continue
			var ref: Array = STORY_OFFICER_DETAILS.get(accountant, [])
			var mask := int(member.get("skills", ref[2] if not ref.is_empty() else 0))
			trained = mask >= 0 and (mask & 2) != 0
			break
	return MarketRates.bid_terms(price, bid, _court_rank(), owner == country_id,
		(int(ADMIRAL_SKILLS.get(captain_id, 0)) & 1) != 0, trained)


func settle_purchase_bid(id: int, quantity: int, vessel: int, bid: int, expected_price: int) -> Dictionary:
	if trading_port().is_empty() or (vessel != ALL_SHIPS and vessel not in cargo_ships()) or quantity <= 0:
		return {}
	var terms := purchase_terms(id, bid)
	if terms.is_empty() or expected_price <= 0 or terms.price != expected_price: return {}
	var plan := _plan_trade(id, true, quantity, vessel, balance, _trade_rate_snapshot(current_port_id()), expected_price)
	return _settle_quote(id, true, quantity, plan)


func _settle_quote(id: int, buying: bool, quantity: int, quote: Dictionary) -> Dictionary:
	if quantity<=0 or quote.units!=quantity:return {}
	var cash_before := balance
	_commit_trade_lots(id, buying, quote.lots)
	balance = int(quote.cash_after)
	quote["paid"] = absi(balance - cash_before)
	if not buying:notes.high_sale=maxi(notes.high_sale,int(quote.paid))
	var operation := "买入" if buying else "卖出"
	var payment := "支付" if buying else "实收"
	last_action_notice = "已%s %d 箱%s，%s %d 金币。" % [
		operation, quantity, MARKET_DATA.data.names[id], payment, quote.paid]
	_company_trade(id,buying,quantity,int(quote.total),quote.lots)
	return quote


func _company_trade(id:int,buying:bool,quantity:int,gross:int,lots:Array) -> void:
	if not buying:
		merchant_board.record_counter_sale(current_port_id(),id,quantity,gross,lots)
	var memo:=east.field.transaction(self,current_port_id(),id,buying,quantity)
	if not memo.is_empty():last_action_notice+="\n"+memo
	var msg:=merchant_board.fill(self,current_port_id(),id,buying,quantity)
	if not msg.is_empty():last_action_notice+="\n"+msg


func _commit_trade_lots(id: int, buying: bool, lots: Array) -> void:
	var port:=current_port_id()
	var commerce:=int(economy.port_state(port).commerce)
	for lot: Dictionary in lots:
		_change_manifest(ship_manifest(lot.ship),id,lot.units if buying else -int(lot.units))
		market_rates.record_trade(port,id,buying,lot.units,lot.price,commerce)


func _at_tavern_counter() -> bool:
	return (location == "inn" or location.ends_with("_room")) and _open_facility_slot() == 1 and _port_interaction_available()


func _reset_tavern_service() -> void:
	_tavern_service = ""
	_tavern_quantity = 1
	_tavern_ship = -1


func _offer_tavern_services(options: Array[Dictionary]) -> void:
	match _tavern_service:
		"drinks":
			_offer(options, "tavern_drink_%d" % _tavern_quantity,
				"请喝 %d 瓶 · %d 金币" % [_tavern_quantity, TAVERN_BOTTLE_PRICE * _tavern_quantity])
			_offer_tavern_quantity(options, TAVERN_BOTTLE_LIMIT, "瓶")
		"dismiss":
			if _tavern_ship < 0:
				for ship in cargo_ships(ALL_SHIPS, true):
					if dismiss_limit(ship) > 0:
						var name := ship_name if ship == 0 else str(fleet_prizes[ship - 1].name)
						_offer(options, "tavern_dismiss_ship_%d" % ship, name)
			else:
				var limit := dismiss_limit(_tavern_ship)
				if limit > 0:
					var name := ship_name if _tavern_ship == 0 else str(fleet_prizes[_tavern_ship - 1].name)
					_offer(options, "dismiss_sailor_%d" % _tavern_quantity,
						"%s · 解雇 %d 名水手" % [name, _tavern_quantity])
					_offer_tavern_quantity(options, limit, "名")
				_offer(options, "dismiss_sailors", "重新选择船只")
		"waitress":
			_offer_host_conversation(options)
		"":
			_offer(options, "tavern_drinks", "请水手喝酒 · %d 金/瓶" % TAVERN_BOTTLE_PRICE)
			_offer(options, "hire_sailors", "雇用水手")
			_offer(options, "dismiss_sailors", "解雇水手")
			var host := local_host()
			if not host.is_empty() and captain_id != "catalina":
				_offer(options, "tavern_waitress", "与%s交谈" % host.name)
	if not _tavern_service.is_empty():
		_offer(options, "tavern_services", "返回酒馆柜台")


func _offer_tavern_quantity(options: Array[Dictionary], limit: int, unit: String) -> void:
	for step in [-1, 1, 10]:
		var count := _tavern_quantity + int(step)
		if count >= 1 and count <= limit:
			_offer(options, "tavern_quantity_%d" % count, "%+d %s · %d %s" % [step, unit, count, unit])


func _act_tavern_service(action_id: String) -> bool:
	match action_id:
		"tavern_drinks", "tavern_waitress":
			_reset_tavern_service()
			_tavern_service = action_id.trim_prefix("tavern_")
		"hire_sailors":
			_tavern_service = "recruit" if _ship else ""
			if not _ship:
				last_receipt = "请先领船，再雇用水手。"
		"dismiss_sailors":
			_reset_tavern_service()
			_tavern_service = "dismiss"
			if not cargo_ships(ALL_SHIPS, true).any(func(ship: int): return dismiss_limit(ship) > 0):
				last_receipt = "舰队没有可解雇的水手。"
		"tavern_services":
			_reset_tavern_service()
		_:
			if action_id.begins_with("tavern_dismiss_ship_"):
				_tavern_ship = action_id.trim_prefix("tavern_dismiss_ship_").to_int()
				_tavern_quantity = 1
			elif action_id.begins_with("tavern_quantity_"):
				_tavern_quantity = action_id.trim_prefix("tavern_quantity_").to_int()
			else:
				return false
	return true


func _buy_tavern_round(bottles: int) -> bool:
	if not _at_tavern_counter() or bottles < 1 or bottles > TAVERN_BOTTLE_LIMIT:
		return false
	var cost := TAVERN_BOTTLE_PRICE * bottles
	if balance < cost:
		last_receipt = "请水手喝酒需要 %d 金币，现款不足。" % cost
		return true
	balance -= cost
	last_receipt = "请水手喝了 %d 瓶酒，支付 %d 金币。" % [bottles, cost]
	_announce_court_invitation(1)
	return true


func _visit_waitress() -> bool:
	if not _at_tavern_counter() or captain_id == "catalina" or local_host().is_empty() or _host_conversation_port == current_port_id():
		return false
	if balance < WAITRESS_VISIT_PRICE:
		last_receipt = "请客需要 %d 金币，你带的钱不够。" % WAITRESS_VISIT_PRICE
	else:
		balance -= WAITRESS_VISIT_PRICE
		_tavern_service = "waitress"
		_host_conversation_port = current_port_id()
		last_receipt = ""
	return true


func recruitment_port() -> String:
	if _tavern_service != "recruit" or officer_facility() != 1:
		return ""
	return "lisbon" if location == "inn" else foreign_port()


@warning_ignore("integer_division")
func hire_price() -> int:
	if not _at_tavern_counter() or not _ship: return 0
	return int(economy.port_state(current_port_id()).commerce) / 20 + 5


func sailor_capacity(ship: int) -> int:
	if ship == 0: return int(_flagship_class().crew)
	if ship < 1 or ship > fleet_prizes.size(): return 0
	return int(fleet_prizes[ship-1].crew_max)


func hire_limit(ship := 0) -> int:
	var price := hire_price()
	var capacity := sailor_capacity(ship)
	if price == 0 or capacity == 0: return 0
	var aboard := _sailors if ship == 0 else int(fleet_prizes[ship-1].staff)
	@warning_ignore("integer_division")
	return maxi(0, mini(capacity - aboard, balance / price))


func hire_sailors(quantity: int, ship := 0) -> bool:
	if quantity <= 0 or quantity > hire_limit(ship): return false
	balance -= quantity * hire_price()
	# An unstaffed new ship has no veterans. MD FF3F6C goes from
	# the empty record's 100 to 60 when the first crew boards.
	if ship == 0 and _sailors == 0:
		crew_morale["flagship"] = 60
	elif ship > 0 and int(fleet_prizes[ship-1].staff) == 0:
		crew_morale[fleet_prizes[ship-1].id] = 60
	if ship == 0: _sailors += quantity
	else:
		var escort := fleet_prizes[ship-1]
		_set_escort_crew(escort, int(escort.staff) + quantity)
	return true


func dismiss_limit(ship := 0) -> int:
	if not _at_tavern_counter() or not _ship:
		return 0
	if ship == 0:
		# Keep a crew aboard the flagship so it remains a valid in-port save.
		return maxi(0, _sailors - 1)
	return maxi(0, int(fleet_prizes[ship - 1].staff)) if ship > 0 and ship <= fleet_prizes.size() else 0


func dismiss_sailors(quantity: int, ship := 0) -> bool:
	if quantity <= 0 or quantity > dismiss_limit(ship):
		return false
	var name := ship_name
	if ship == 0:
		_sailors -= quantity
	else:
		var escort := fleet_prizes[ship - 1]
		name = str(escort.name)
		_set_escort_crew(escort, int(escort.staff) - quantity)
	if _tavern_service == "dismiss":
		_tavern_quantity = 1
		if dismiss_limit(ship) == 0:
			_tavern_ship = -1
	last_receipt = "%s已解雇 %d 名水手。" % [name, quantity]
	return true


func officer_offers() -> Array[Dictionary]:
	var facility := officer_facility()
	if facility < 0:
		return []
	return recruit_roster.offers(current_port_id(), facility, _bank_elapsed_days, _facility_tick(facility))


func officer_facility() -> int:
	if not _can_use_port_services(): return -1
	var slot := _open_facility_slot()
	return slot if slot in [1, 4] else -1


func officer_capacity_count() -> int:
	return crew_names.size() - 1 + recruit_roster.count() + merchant_board.state.hires.size()


func officer_response(entry: Dictionary) -> String:
	# The legacy invitation button uses the empty result to open wage confirmation.
	var id := str(entry.get("id", ""))
	var current := _current_officer_offer(id)
	var reply := _officer_recruit_block(id, current)
	if reply.is_empty():
		_recruit_reply(id, current, "offered", "月薪 %d 金币的话，我愿意随您出海。" % int(current.wage), true)
		return ""
	_recruit_reply(id, current, reply[0], reply[1], false)
	return last_action_notice


func _current_officer_offer(id: String) -> Dictionary:
	var facility := officer_facility()
	return recruit_roster.offer(id, current_port_id(), facility, _bank_elapsed_days, _facility_tick(facility))


func _officer_recruit_block(id: String, entry: Dictionary) -> Array[String]:
	if _officer_aboard(id) or id == captain_id:
		return ["already_joined", "我已经在您的舰队效力了。"]
	if entry.is_empty():
		return ["unavailable", "我现在不在这里应募，请到我落脚的地方再谈。"]
	if treasure_seller(id) and int(court.commission.phase) < 4:
		return ["commission", "请先与我谈妥藏宝图的事，再议入伙。"]
	if officer_capacity_count() >= RecruitRoster.MAX_OFFICERS:
		return ["full", "舰队的航海士名额已满，腾出空位后我们再谈。"]
	if int(entry.facility) == 1 and int(entry.loyalty) <= 30:
		return ["affection", "我还不够了解您，不如先喝一杯聊聊？"]
	if voyage_experience.navigation + voyage_experience.combat <= int(entry.rank):
		return ["experience", "等您多积累些航海或海战经验，我再随您出海。"]
	if balance < int(entry.wage):
		return ["funds", "先备足首月薪金 %d 金币，我们再谈入伙。" % int(entry.wage)]
	return []


func _recruit_reply(id: String, entry: Dictionary, outcome: String, message: String, ok: bool) -> bool:
	var subject: Dictionary = entry if not entry.is_empty() else recruit_roster._catalog.get(id, {})
	if subject.is_empty():
		for officer: Dictionary in fleet_officers():
			if officer.id == id:
				subject = officer
				break
	var speaker := str(subject.get("name", captain_name if id == captain_id else "航海士"))
	last_recruit_feedback = _officer_portrait_fields(subject, id, speaker)
	last_recruit_feedback.merge({"officer_id": id, "speaker": speaker,
		"outcome": outcome, "message": message, "ok": ok})
	last_receipt = "%s：%s" % [speaker, message]
	return ok


func hire_officer(id: String) -> bool:
	var entry := _current_officer_offer(id)
	var reply := _officer_recruit_block(id, entry)
	if not reply.is_empty():
		return _recruit_reply(id, entry, reply[0], reply[1], false)
	recruit_roster.hire(entry)
	return _recruit_reply(id, entry, "joined", "承蒙提督赏识，愿随您扬帆四海！", true)


func treat_officer(id: String) -> bool:
	var entry := _current_officer_offer(id)
	if entry.is_empty() or int(entry.facility) != 1:
		return _recruit_reply(id, entry, "unavailable", "眼下不便饮酒，改日到酒馆再聊吧。", false)
	if balance < int(entry.drink_cost):
		return _recruit_reply(id, entry, "funds", "一杯酒要 %d 金币，等您带足钱我们再喝。" % int(entry.drink_cost), false)
	var pending := guild_jobs.job
	if pending.get("kind") == "debt" and pending.phase == GuildJobs.ACTIVE and pending.get("borrower", -1) == entry.get("md_record"):
		last_receipt = ""
		var settled := _guild_job_action("deliver")
		var receipt := last_action_notice if not last_action_notice.is_empty() else "我们先谈谈账款吧。"
		return _recruit_reply(id, entry, "debt", receipt, settled)
	balance -= int(entry.drink_cost)
	recruit_roster.buy_drink(entry, captain_id)
	if treasure_seller(id) and court.commission.phase==2:court.commission.phase=3
	return _recruit_reply(id, entry, "treated", "多谢款待！我愿意再听听您的航海计划。", true)


## The lists use stable person IDs. The portrait path identifies the source atlas
## for generated faces, which are resolved by CharacterPortraits with face_code.
func admiral_status() -> Dictionary:
	var contributions: Array[Dictionary] = []
	for nation: int in Court.COUNTRY_IDS:
		contributions.append({"nation": nation, "name": Court.country_name(nation), "value": diplomacy.standing(nation) - Diplomacy.INITIAL_STANDING})
	var flag := fleet_flag()
	var title := "无"
	if _court_rank() > 0 and Court._nation_valid(flag):
		title = "%s %d" % [Letters.title(flag) if flag >= Court.MING else "爵位", _court_rank()]
	return {"allegiance": Court.country_name(flag), "rank": title, "cash": balance, "bank": bank_account,
		"fame": {"trade": economy.trade_fame, "piracy": piracy_fame, "adventure": adventure_fame},
		"contributions": contributions}


func officer_roster_snapshot() -> Dictionary:
	var flagship_name := ship_name if _ship else "尚无旗舰"
	var ships: Array[Dictionary] = []
	var appointments := {}
	if _ship:
		ships.append({"id": "flagship", "name": flagship_name})
		for escort: Dictionary in fleet_prizes:
			ships.append({"id": escort.id, "name": escort.name})
		for vessel: Dictionary in ships:
			var posts: Array = ["vice", "accountant", "navigator"] + DeckDuties.SLOTS if vessel.id == "flagship" else ["captain"]
			for post: String in posts:
				var assigned := crew_officer(vessel.id, post)
				vessel[post] = assigned
				if not assigned.is_empty():
					appointments[assigned] = [post, vessel.name]
	var profile: Array = OfficerProfiles.ROWS[captain_id]
	var captain_stats := {"年龄": profile[3], "航海等级": voyage_experience.navigation, "战斗等级": voyage_experience.combat}
	for index in RecruitRoster.Population.ABILITIES.size():
		captain_stats[RecruitRoster.Population.ABILITIES[index]] = captain_attribute(index)
	var members: Array[Dictionary] = [_officer_card({"id": captain_id, "name": captain_name,
		"stats": captain_stats, "nationality": profile[2], "skills": ADMIRAL_SKILLS[captain_id],
		"wage": 0, "loyalty": 100}, "admiral", flagship_name)]
	for member: Dictionary in fleet_officers():
		var assignment: Array = appointments.get(member.id, ["reserve", flagship_name])
		members.append(_officer_card(member, assignment[0], assignment[1]))
	var facility := officer_facility()
	var candidates: Array[Dictionary] = []
	if not is_at_sea() and location != "regional_pier" and _can_use_port_services():
		for slot in [1, 4]:
			if not facility_open(slot):
				continue
			for candidate: Dictionary in recruit_roster.offers(current_port_id(), slot, _bank_elapsed_days, _facility_tick(slot)):
				var card := _officer_card(candidate, "candidate", "未入伙")
				card.facility = slot
				card.venue = facility_name(slot)
				card.recruitable = slot == facility
				card.recruit_action = "hire_officer"
				card.treat_action = "treat_officer" if slot == 1 else ""
				card.drink_cost = int(candidate.drink_cost)
				card.chart_action = "buy_treasure_chart" if slot == facility and treasure_seller(candidate.id) and court.commission.phase == 3 else ""
				card.chart_name = royal_chart_name() if not card.chart_action.is_empty() else ""
				candidates.append(card)
	return {"members": members, "candidates": candidates, "ships": ships, "facility": facility,
		"admiral_status": admiral_status(),
		"can_assign": _crew_management_allowed("flagship"), "count": officer_capacity_count(),
		"limit": RecruitRoster.MAX_OFFICERS, "port_name": "海上" if is_at_sea() else _snapshot_port_name(),
		"feedback": last_recruit_feedback.duplicate(true), "notice": last_action_notice}


func _officer_portrait_fields(entry: Dictionary, id: String, name: String) -> Dictionary:
	var texture := OfficerPortraits.for_officer(entry) if not entry.is_empty() else OfficerPortraits.for_person(name)
	if not OfficerPortraits.is_portrait(texture):
		texture = OfficerPortraits.for_person(name)
	var path := texture.resource_path if texture != null else ""
	return {"portrait_slot": int(entry.get("portrait_slot",-1)), "portrait_key": id if not id.is_empty() else name,
		"portrait_path": path if not path.is_empty() else "res://art/officers/generated_layers.png",
		"md_record": int(entry.get("md_record", -1)), "face_code": int(entry.get("face_code", -1))}


func _officer_card(entry: Dictionary, post: String, vessel: String) -> Dictionary:
	var stats: Dictionary = entry.get("stats", {})
	var reference: Array = STORY_OFFICER_DETAILS.get(entry.id, [])
	var attrs := {}
	var derived := {}
	var base := 0
	var observed := 0
	for key: String in RecruitRoster.Population.ABILITIES:
		if stats.has(key):
			base += int(stats[key])
			observed += 1
	var average := roundi(float(base) / observed) if observed > 0 else 50
	for key: String in RecruitRoster.Population.ABILITIES:
		attrs[key] = int(stats.get(key, average))
		if not stats.has(key):
			derived[key] = "按已知能力均值推算，无记录时取 50。"
	var nav := int(stats.get("航海等级", 1))
	var combat := int(stats.get("战斗等级", 1))
	if not stats.has("航海等级"):
		derived.nav_lv = "使用航海士名册的初始等级 1。"
	if not stats.has("战斗等级"):
		derived.combat_lv = "使用航海士名册的初始等级 1。"
	var age := int(stats.get("年龄", reference[0] if not reference.is_empty() else clampi(18 + maxi(nav, combat), 18, 65)))
	if not stats.has("年龄") and reference.is_empty():
		derived.age = "以 18 岁加较高的航海或战斗等级估算，最高 65 岁。"
	var nation := int(entry.get("flags", reference[1] if not reference.is_empty() else 15)) & 15
	var nationality := str(entry.get("nationality", Court.COUNTRY_NAMES[nation] if nation < Court.COUNTRY_NAMES.size() else "未登记"))
	if nation == 6 and not entry.has("nationality"):
		nationality = "海盗"
	var mask := int(entry.get("skills", reference[2] if not reference.is_empty() else -1))
	var fallback_skills := [int(attrs["航海术"]), int(attrs["知识"]), int(attrs["勇气"]),
		int(attrs["知识"]), int(attrs["魅力"]), int(attrs["航海术"])]
	var skills := {}
	for index in OFFICER_SKILL_NAMES.size():
		var key: String = OFFICER_SKILL_NAMES[index]
		if mask < 0 or key == "操帆":
			skills[key] = fallback_skills[index] >= 75
			derived[key] = "按对应能力达到 75 推算。"
		else:
			skills[key] = (mask & (16 >> index)) != 0
	var xp := voyage_experience.officer_xp(entry.id)
	if post == "admiral":
		xp = Vector2i(voyage_experience.navigation_xp, voyage_experience.combat_xp)
	var card := _officer_portrait_fields(entry, entry.id, entry.name)
	card.merge({"id": entry.id, "name": entry.name, "nationality": nationality, "age": age,
		"nav_lv": nav, "combat_lv": combat, "nav_xp": xp.x, "combat_xp": xp.y,
		"attrs": attrs, "skills": skills, "posted_skills": maxi(0,mask),
		"role": OFFICER_POST_LABELS[post], "role_id": post, "ship_name": vessel,
		"loyalty": int(entry.get("loyalty", 0)), "salary": int(entry.get("wage", 0)), "derived": derived,
		"recruitable": false, "recruit_action": "", "treat_action": "", "already_joined": post != "candidate"})
	return card


## Handles model actions from OfficerAssignmentPanel. The host handles navigation.
func apply_officer_action(action_id: String, payload: Dictionary) -> bool:
	var id := str(payload.get("officer_id", ""))
	match action_id:
		"hire_officer": return hire_officer(id)
		"treat_officer": return treat_officer(id)
		"buy_treasure_chart":
			var bought := buy_treasure_chart(id)
			return _recruit_reply(id, {}, "chart", "藏宝图交给您了。" if bought else "眼下还不能交付藏宝图，请检查金币与行囊。", bought)
		"assign_crew_officer":
			var post := str(payload.get("post", ""))
			var vessel := str(payload.get("vessel_id", "flagship"))
			if id.is_empty() or not assign_crew_officer(vessel, post, id):
				return false
			last_receipt = "已任命%s。" % OFFICER_POST_LABELS[post]
			return true
		"relieve_officer":
			if not _officer_aboard(id):
				return false
			for vessel: Dictionary in fleet_yard_roster():
				for post: String in FleetYard.POSTS:
					if crew_officer(vessel.id, post) == id and assign_crew_officer(vessel.id, post, ""):
						last_receipt = "已卸任，列为候补。"
						return true
	return false


func is_at_sea() -> bool:
	return location == "sea"


func sea_event_speaker() -> String:
	return STOWAWAY_LINES[_stowaway_step][0] if sea_event_active else ""


func sea_event_portrait() -> String:
	return STOWAWAY_LINES[_stowaway_step][1] if sea_event_active else ""


func sea_event_text() -> String:
	if not sea_event_active:
		return ""
	var line: Array = STOWAWAY_LINES[_stowaway_step]
	var shown := _opening_dialogue("stowaway", _stowaway_step, "%s　%s" % [line[0], line[2]])
	return shown.split("　", true, 1)[1]


func _advance_stowaway() -> void:
	_stowaway_step += 1
	if _stowaway_step == STOWAWAY_LINES.size():
		_stowaway_step = STOWAWAY_JOINED
		_continuous_sea_days = 0


func _midnight_dialogue() -> bool:
	return otto.scene in ["scout","launch"] or campaign.scene == "briefing"


func advance_sea_day() -> void:
	if is_at_sea() and not _midnight_dialogue() and ali.scene.is_empty() and not sea_event_active and not finale.is_sea_scene() and not massawa.is_sea_scene() and not pursuit.is_sea_scene() and not voyage_lost:
		_advance_voyage_days(1)
		if captain_id=="ali" and not voyage_lost:ali.sea_time(48,1)
		if sea_event_active or _midnight_dialogue() or voyage_lost:
			seville_tick = 0
			_sea_distance = 0.0


func pass_sea_ticks(ticks: int, player_cell := Vector2i(-1,-1)) -> void:
	if ticks<=0 or _midnight_dialogue() or not is_at_sea() or voyage_lost or sea_event_active or not ali.scene.is_empty():return
	var elapsed:=seville_tick+ticks
	var days:=floori(elapsed/48.0)
	_advance_voyage_days(days,true,player_cell)
	if captain_id=="ali" and not voyage_lost:ali.sea_time(ticks,days)
	var until := 0 if sea_event_active or _midnight_dialogue() or voyage_lost else elapsed%48
	fleet_contacts.service_offshore(self,player_cell,seville_tick if days==0 else 0,until)
	seville_tick=until

func sail_distance(distance: float, player_cell := Vector2i(-1,-1)) -> void:
	if not ali.scene.is_empty() or not otto.scene.is_empty() or otto.battle != null or not campaign.scene.is_empty() or campaign.battle != null or fleet_battle != null: return
	if not is_at_sea() or sea_event_active or finale.is_sea_scene() or massawa.is_sea_scene() or pursuit.is_sea_scene() or voyage_lost or not is_finite(distance) or distance <= 0.0:
		return
	var traveled := _sea_distance + distance
	var ticks := floorf(traveled / DISTANCE_PER_CLOCK_TICK)
	if not is_finite(ticks): return
	var elapsed := ticks + seville_tick
	var days := int(minf(floorf(elapsed / 48.0), MAX_BALANCE))
	_advance_voyage_days(days,false,player_cell)
	if captain_id=="ali" and not voyage_lost:ali.sea_time(int(ticks),days)
	var until := 0 if sea_event_active or _midnight_dialogue() or voyage_lost else int(fmod(elapsed, 48.0))
	fleet_contacts.service_offshore(self,player_cell,seville_tick if days==0 else 0,until)
	seville_tick = until
	_sea_distance = 0.0 if sea_event_active or _midnight_dialogue() or voyage_lost else fmod(traveled, DISTANCE_PER_CLOCK_TICK)


func _advance_voyage_days(days: int, roll_hazards := false, player_cell := Vector2i(-1,-1)) -> void:
	if days == 0: return
	# Bulk sailing must stop on the same midnight as 1-tick sailing.
	if _sea_days == _departure_day and ((captain_id == "otto" and otto.stage in [Otto.SCOUT, Otto.LAUNCH]) \
			or (captain_id == "catalina" and campaign.stage == Catalina.BRIEFING)):
		days = 1
	var stowaway_pending := captain_id == "joao" and _stowaway_step == STOWAWAY_NOT_STARTED and _sailors > 0
	if stowaway_pending:
		days = mini(days, STOWAWAY_TRIGGER_DAYS - _continuous_sea_days)
	for day in days:
		fleet_contacts.service_offshore(self,player_cell,seville_tick if day==0 else 0,48)
		_consume_sea_days(1, roll_hazards)
		_advance_bank_calendar(1)
		if voyage_lost: return
	if captain_id == "catalina": campaign.sea_day(_sea_days - _departure_day,piracy_fame)
	if captain_id == "otto": otto.sea_day(_sea_days - _departure_day, piracy_fame, self)
	if stowaway_pending and _sailors > 0:
		_continuous_sea_days += days
		if _continuous_sea_days == STOWAWAY_TRIGGER_DAYS:
			_stowaway_step = 0
			VoyageMusic.sfx("sea_event")


func _consume_sea_days(days: int, roll_hazards := false) -> int:
	for day in days:
		if _voyage_lost: return day
		_sea_days = mini(_sea_days + 1, CalendarState.MAX_DAYS)
		if _sailors == 0:
			_voyage_lost = true
			return day + 1
		_issue_rations()
		if roll_hazards:
			var profile := sailing_captain_profile()
			var had_rats := sea_health.rats
			var had_scurvy := sea_health.scurvy
			sea_health.advance_day(_sea_days - _departure_day, profile.y, voyage_experience.navigation, Outfitter.CAT in inventory, sailing_weather._roll)
			# only on the day the trouble starts, not every day it lasts
			if (sea_health.rats and not had_rats) or (sea_health.scurvy and not had_scurvy):
				var alarms := PackedStringArray()
				if sea_health.rats and not had_rats:
					alarms.append("提督，船上闹老鼠了！得赶快想个办法。")
				if sea_health.scurvy and not had_scurvy:
					alarms.append("提督，水手们得了坏血病！")
				sea_health.notice = "\n".join(alarms)
				VoyageMusic.sfx("sea_event")
		_apply_sea_health()
	return days


func _apply_sea_health() -> void:
	if not sea_health.rats and not sea_health.scurvy: return
	for index in cargo_ships():
		if sea_health.rats:
			_set_ship_supply(index,"food",maxi(0,ship_supply(index,"food") - SUPPLY_SCALE))
		if sea_health.scurvy:
			var knowledge := captain_attribute(2)
			if index > 0:
				var assigned := crew_officer(fleet_prizes[index - 1].id,"captain")
				for member: Dictionary in fleet_officers():
					if member.id == assigned:
						knowledge = int(member.stats.get("知识",knowledge))
						break
			var lost := SeaHealth.scurvy_losses(knowledge,sailing_weather._roll(2))
			if index == 0:
				_sailors = maxi(0,_sailors - lost)
			else:
				var escort: Dictionary = fleet_prizes[index - 1]
				_set_escort_crew(escort, maxi(0,int(escort.staff) - lost))
	if _sailors == 0: _voyage_lost = true

func _ration_roster() -> Array[Dictionary]:
	var ships: Array[Dictionary] = []
	for index in cargo_ships():
		var id: String = "flagship" if index == 0 else str(fleet_prizes[index - 1].get("id", ""))
		var leader := captain_attribute(0)
		if index > 0 and not id.is_empty():
			var captain := crew_officer(id, "captain")
			for member: Dictionary in fleet_officers():
				if member.id == captain:
					leader = int(member.stats.get("统率力", leader))
					break
		ships.append({"id": id, "index": index, "leader": leader, "morale": crew_morale.get(id, 100),
			"crew": _sailors if index == 0 else fleet_prizes[index - 1].staff,
			"food": ship_supply(index, "food"), "water": ship_supply(index, "water")})
	return ships


# Forecast only the serving that will be issued on boarding. This must
# never spend stocks, roll the RNG, advance the calendar or apply losses.
func departure_crew_loss() -> int:
	return _castoff_losses().x


# Whole fleet and flagship, in that order. Simulate on the disposable roster.
func _castoff_losses() -> Vector2i:
	if _departed and not at_supply_pier(): return Vector2i.ZERO
	var preview := _ration_roster()
	if preview.is_empty(): return Vector2i.ZERO
	SeaRations.issue(preview, sea_ration_percent, false, _fleet_class == "variant_ot_2", deck_bonus("cook"))
	var remaining := 0
	for ship in preview: remaining += int(ship.crew)
	return Vector2i(_fleet_crew_count() - remaining, _sailors - int(preview[0].crew))


func low_crew_morale() -> bool:
	if _sailors > 0 and int(crew_morale.get("flagship", 100)) < SeaRations.LOW_MORALE: return true
	for ship in fleet_prizes:
		if int(ship.staff) > 0 and int(crew_morale.get(ship.id, 100)) < SeaRations.LOW_MORALE: return true
	return false


func _issue_rations() -> void:
	var ships := _ration_roster()
	SeaRations.issue(ships, sea_ration_percent, camp_cell != NO_CAMP or discoveries.village_id >= 0, _fleet_class=="variant_ot_2", deck_bonus("cook"))
	for ship in ships:
		if not ship.id.is_empty(): crew_morale[ship.id] = ship.morale
		_set_ship_supply(ship.index, "food", ship.food)
		_set_ship_supply(ship.index, "water", ship.water)
		if ship.index == 0:
			_sailors = ship.crew
			var missing := int(ship.has("food_missing")) + int(ship.has("water_missing"))
			_shortage_progress = mini(MAX_SHORTAGE_PROGRESS, _shortage_progress + missing) if missing else 0
			if _sailors == 0: _voyage_lost = true
		elif fleet_prizes[ship.index - 1].staff != ship.crew:
			_set_escort_crew(fleet_prizes[ship.index - 1], ship.crew)


func _ship_ration(index: int, kind: String, cook := -1) -> int:
	if cook < 0: cook = deck_bonus("cook")
	var crew := _sailors if index == 0 else int(fleet_prizes[index - 1].staff)
	return SeaRations.daily_amount(crew, int(sea_ration_percent[kind]), camp_cell != NO_CAMP or discoveries.village_id >= 0, _fleet_class=="variant_ot_2", cook)


func _daily_ration(kind: String) -> int:
	var total := 0
	for index in cargo_ships():
		total += _ship_ration(index, kind)
	return total


func dock_seville() -> bool:
	return dock_foreign("seville")


func _can_dock() -> bool:
	if not is_at_sea() or voyage_lost or _sailors <= 0: return false
	if camp_cell != NO_CAMP or discoveries.village_id >= 0 or sea_event_active: return false
	if fleet_battle != null or otto.battle != null or campaign.battle != null or naval != null: return false
	if otto.duel != null or campaign.duel != null: return false
	return not finale.is_sea_scene() and not massawa.is_sea_scene() and not pursuit.is_sea_scene()


func dock_regional(id: int) -> bool:
	if (id in [98, 99] and not discoveries.japan_unlocked) or (id == 97 and discoveries.changan_locked): return false
	if id>=130 and not merchant_board.active():return false
	if not REGIONAL_PIERS.has(id) or not _can_dock() or realm_port_blocked(id): return false
	regional_id = id
	_enter_harbor("regional_pier")
	return true


func dock_foreign(port: String) -> bool:
	if port == Harbors.SANTA_TOWN:return dock_regional(Harbors.SANTA_BARBARA)
	if port == "lisbon": return dock_lisbon()
	if int(TOWN_IDS.get(port,-1))>=130 and not merchant_board.active():return false
	if port not in FOREIGN_TOWNS or (port in ["nagasaki","sakai"] and not discoveries.japan_unlocked) or (port == "port_97" and discoveries.changan_locked): return false
	if not _can_dock() or realm_port_blocked(int(TOWN_IDS.get(port,-1))): return false
	_enter_harbor(port)
	return true


func dock_lisbon(street_arrival := false) -> bool:
	if not _can_dock() or realm_port_blocked(0): return false
	# In MD mode disembark outside. The third pursuit conversation starts
	# only when the player walks back into the harbor office.
	# The guild reminder plays when entering a building, not on the quay.
	if street_arrival and captain_id == "joao" and (pursuit.stage == 10 or finale.stage == Finale.LETTER):
		_enter_harbor("square")
		if _stowaway_step == STOWAWAY_JOINED and adventure_fame >= 2000:
			identity_armed = true
		return true
	_enter_harbor("pier" if captain_id == "joao" else "lisbon")
	return true


func passage_reports(preview := true) -> Array[String]:
	var model := voyage_experience
	if preview:
		model = VoyageExperience.new(captain_id)
		if not model.restore(voyage_experience.save_state()): return []
	var stats := {"航海等级":model.navigation}
	for i in VoyageExperience.SKILLS.size():
		stats[VoyageExperience.SKILLS[i]] = mini(100, int(SHORE_RECORDS.data[captain_id].attributes[i]) + int(model.combat_bonus[i]))
	var members: Array[Dictionary] = [{"id":captain_id, "name":"提督", "stats":stats, "admiral":true, "full_rate":true}]
	var leaders := [crew_officer("flagship", "vice")]
	for ship: Dictionary in fleet_prizes:
		leaders.append(crew_officer(ship.id,"captain"))
	for officer: Dictionary in _base_officers():
		members.append({"id":officer.id, "name":officer.name, "stats":officer.stats,
			"admiral":false, "full_rate":officer.id in leaders})
	return model.award_passage(_sea_days - _departure_day, members, sailing_weather.seed)


func _enter_harbor(port_location: String) -> void:
	location = port_location
	merchant_realm.dock(current_port_id(), _sea_days - _departure_day + 1)
	sailing_weather.enter_port()
	storm_impact_notice = false
	_storm_announced = false
	weather_notice = ""
	pending_forecast = ""
	sea_health = SeaHealth.new()
	sea_item_notice = ""
	if port_location in ["pier", "regional_pier"] and _stowaway_step == STOWAWAY_JOINED and adventure_fame >= 2000:
		identity_armed = true
	passage_reports(false)
	_continuous_sea_days = 0
	var arrival_tick:=seville_tick+1+east.inspection_ticks(captain_id,current_port_id())
	seville_tick=arrival_tick%DAY_TICKS
	if arrival_tick>=DAY_TICKS:_advance_bank_calendar(1)
	notes.visit(self,true)
	merchant_board.meet_in_port(current_port_id())
	_arrive_used_yard(current_port_id())
	if port_location == "pier":
		_begin_facility_visit(3, "square", 0)
	var date := calendar_date(_bank_elapsed_days)
	massawa.docked(current_port_id(), date.x, date.y, date.z, adventure_fame, _sea_days - _departure_day)
	if port_location == "pier": _check_crown_entry()
	if port_location in ["pier","regional_pier"]: _check_pursuit_entry()
	merchant_board.Voyage.dock(self, _sea_days - _departure_day)


static func _martinez_battle(crew: int, weapon: String, armor := 0, flagship := {}) -> NavalBattle:
	# The commander who closes to challenge João is the reinforcing Hayreddin.
	var profile := {"equipped_weapon": weapon, "player": {"crew": crew, "hull": 100, "guns": 0, "ammo": 0},
		"enemy": {"crew": 320, "guns": 50}}
	if not flagship.is_empty():
		profile.player = flagship
	if armor > 0:
		profile.duel_attributes = {"armor": armor}
	return NavalBattle.new(profile)


func can_contact_fleets() -> bool:
	if camp_cell != NO_CAMP or not pending_forecast.is_empty(): return false
	if not ali.scene.is_empty() or not ernst.scene.is_empty() or not pietro.scene.is_empty(): return false
	if otto.duel != null or campaign.duel != null: return false
	if not otto.scene.is_empty() or otto.battle != null or otto.is_complete(): return false
	return (is_at_sea() and campaign.battle == null and campaign.scene.is_empty() and _sailors > 0 and fleet_battle == null and not voyage_lost and not sea_event_active
		and discoveries.village_id < 0 and not finale.is_sea_scene() and not massawa.is_sea_scene() and not pursuit.is_sea_scene())


func _flagship_class() -> Dictionary:
	var spec := _with_flagship_layout(FleetYard.flagship(_fleet_class, captain_id), _yard_fittings)
	if not _flagship_berth.is_empty() and not isthmus.hired():
		return spec.merged({"movement":_flagship_berth.movement}, true)
	return spec


static func _with_flagship_layout(spec: Dictionary, fittings: Dictionary) -> Dictionary:
	var layout: Dictionary = fittings.get("flagship", {}).get("layout", {})
	if layout.is_empty():
		return spec
	var custom := spec.duplicate()
	custom.merge({"hold": layout.hold, "crew": layout.crew, "guns": layout.gunports,
		"hull": fittings.flagship.get("hull_max", spec.hull)}, true)
	return custom


func configure_campaign_flagship(model_id: String) -> bool:
	if not FleetYard.STARTER_CLASSES.has(model_id) or fleet_battle != null:
		return false
	if not isthmus.hired(): _flagship_berth.clear()
	_fleet_class = model_id
	var previous: Dictionary = _yard_fittings.get("flagship", {})
	var assignments := {}
	for field in ["officers", "watch"]:
		if previous.has(field):
			assignments[field] = previous[field]
	if assignments.is_empty():
		crew_morale.erase("flagship")
		_yard_fittings.erase("flagship")
	else:
		_yard_fittings["flagship"] = assignments
	sailing_weather.refit()
	var spec := _flagship_class()
	_fleet_hull = int(spec.hull)
	_fleet_guns = int(spec.battery)
	_fleet_ammo = _fleet_guns
	return true


func _flagship_guns() -> int:
	return (50 if captain_id == "catalina" else 0) if _fleet_guns < 0 else _fleet_guns


func _flagship_ammo() -> int:
	return (50 if captain_id == "catalina" else 0) if _fleet_ammo < 0 else _fleet_ammo


func _flagship_hull() -> int:
	var maximum := _flagship_hull_max()
	return maximum if _fleet_hull < 0 else mini(_fleet_hull, maximum)


@warning_ignore("integer_division")
func _flagship_hull_max() -> int:
	var spec := _flagship_class()
	var base := int(spec.hull)
	var stock := int(SailingWeather.fittings(_fleet_class, spec).stock_hull)
	return maxi(mini(base, stock / 4), base - sailing_weather.hull_wear)


# Stock gun order verified against JP $D9468. Missing kinds on legacy ships
# follow the same default as the shipyard equipment panel.
const SAILING_GUN_IDS := {"cannon":1, "demi_cannon":2, "cannon_pedro":3, "culverin":4, "demi_culverin":5, "saker":6}


func _sailing_load_percent(index: int, profile: Dictionary) -> int:
	var ship: Dictionary = {"id":"flagship", "staff":_sailors, "guns":_flagship_guns()} if index == 0 else fleet_prizes[index-1]
	var used := ship_supply_space(index) + _manifest_units(ship_manifest(index))
	var gun := int(SAILING_GUN_IDS.get(_installed_gun_kind(ship), 2))
	var mass := SailingWeather.sailing_load(used, int(ship.staff), int(ship.guns), gun)
	var percent := SailingWeather.load_percent(mass, int(profile.berth_capacity))
	return mini(100,percent) if profile.get("regional",false) else percent


func _returning_empty(course:int, at:Vector2)->bool:
	if _fleet_class!="variant_jp_3" or not cargo.is_empty():return false
	var origin:=int(merchant_realm.state.get("return_port",-1))
	if origin==merchant_realm.state.departure or not Regional.returning(origin,at,course):return false
	for vessel in fleet_prizes:
		if not vessel.get("cargo",{}).is_empty():return false
	return true

func sailing_knots(course: int, at:=Vector2.INF) -> int:
	var flagship := _yard_weather_fittings("flagship", _fleet_class, _flagship_class())
	var captain := sailing_captain_profile()
	flagship.merge({"crew": _sailors, "navigation_watch": crew_watch("flagship")[0], "minimum_watch": flagship.crew,
		"load_percent": _sailing_load_percent(0, flagship), "navigation_level": voyage_experience.navigation,
		"navigation_skill": captain.x}, true)
	flagship.rudder = maxi(0, int(flagship.rudder) - sailing_weather.rudder_wear)
	flagship.propulsion = maxi(0, int(flagship.propulsion) - sailing_weather.propulsion_wear)
	var profiles: Array[Dictionary] = [flagship]
	for index in cargo_ships():
		if index == 0:
			continue
		var escort: Dictionary = fleet_prizes[index - 1]
		var profile := _escort_weather_fittings(escort)
		var seamanship := _escort_seamanship(escort)
		profile.merge({"crew": int(escort.staff), "navigation_watch": crew_watch(escort.id)[0], "minimum_watch": profile.crew,
			"load_percent": _sailing_load_percent(index, profile), "navigation_level": seamanship.x,
			"navigation_skill": seamanship.y}, true)
		profiles.append(profile)
	var score:=SailingWeather.fleet_knots(sailing_weather.direction, sailing_weather.strength, course, profiles, sailing_weather.current)
	var wind:=posmod(sailing_weather.direction-course,8)
	var bonus:=Regional.speed_multiplier(_fleet_class,wind,_returning_empty(course,at))
	var base:=mini(40,roundi(score*bonus)) if bonus!=1.0 else score
	var scale:=preload("res://voyage_rules.gd").integer("规则/sea/speed",100)
	var deck:=DeckDuties.speed(DeckDuties.from_game(self,["sailmaster","helmsman"]),wind)
	return clampi(roundi((base*scale/100.0)*(1.0+deck/100.0)),1,40) if base>0 else 0


func _escort_seamanship(escort: Dictionary) -> Vector2i:
	var skill := captain_attribute(1)
	var level: int = voyage_experience.navigation
	var assigned := crew_officer(escort.id, "captain")
	if not assigned.is_empty():
		for member: Dictionary in fleet_officers():
			if member.id == assigned:
				return Vector2i(int(member.stats.get("航海等级",level)), int(member.stats.get("航海术",skill)))
	return Vector2i(level,skill)


func _escort_weather_fittings(escort: Dictionary) -> Dictionary:
	var type := str(escort.type)
	var build := _yard_weather_fittings(str(escort.id), type, FleetYard.flagship(type, captain_id))
	var settings: Dictionary = _yard_fittings.get(escort.id, {})
	build.rudder = maxi(0, int(build.rudder) - int(settings.get("rudder_wear",0)))
	build.propulsion = maxi(0, int(build.propulsion) - int(settings.get("propulsion_wear",0)))
	return build


func _yard_weather_fittings(vessel_id: String, type: String, model: Dictionary) -> Dictionary:
	var build := SailingWeather.fittings(type, model)
	var rig := str(_yard_fittings.get(vessel_id, {}).get("rig", "original"))
	if rig != "original":
		build.wind_class = YARD_RIGS[rig].wind_class
	return build


@warning_ignore("integer_division")
func update_sailing_weather(position: Vector2) -> void:
	if not is_at_sea() or not _ship or voyage_lost or fleet_defeated:
		return
	var now := _bank_elapsed_days * 48 + seville_tick
	if sailing_weather.current < 0:
		sailing_weather.current = int(SailingWeather.NATIVE.data.currents[SailingWeather.sector(position)])
	if sailing_weather.last_weather_tick == now:
		return
	var weather_date := calendar_date(_bank_elapsed_days)
	if not sailing_weather.weather_due(now, position, weather_date.y, weather_date.x):
		return
	var captain := sailing_captain_profile()
	if not sailing_weather.storm:
		_storm_announced = false
	var change := sailing_weather.advance(position, weather_date.y, now, weather_luck(), _fleet_figurehead_protection(), weather_date.x)
	weather_notice = ""
	if change in ["warning","calm_warning","fog_warning"]:
		weather_notice = _weather_forecast(change)
		if camp_cell == NO_CAMP and discoveries.village_id < 0 and not weather_notice.is_empty(): pending_forecast = change
	elif change == "fog":
		weather_notice = "雾太浓了，四周什么也看不清。"
	elif change == "fog_end":
		weather_notice = "雾终于散了。"
	elif change == "calm":
		weather_notice = "海面无风，帆已经垂下来了。"
	elif change == "calm_end":
		weather_notice = "无风期过去了。"
	elif change == "hit":
		sailing_weather.storm_animation_roll()
		if camp_cell == NO_CAMP and discoveries.village_id < 0:
			storm_impact_notice = not _storm_announced
			_storm_announced = true
			_storm_damage(captain.x)
			# JP $26CE4 stops before the storm-end roll when the flagship sinks.
			if _voyage_lost:return
		var warning := sailing_weather.finish_storm_phase(position, weather_date.y, weather_luck(), _fleet_figurehead_protection(), weather_date.x)
		if not warning.is_empty():
			_storm_announced = false
			if camp_cell == NO_CAMP and discoveries.village_id < 0 and not _weather_forecast(warning).is_empty():
				pending_forecast = warning


@warning_ignore("integer_division")
func _storm_damage(navigation_skill: int) -> void:
	var fittings := SailingWeather.fittings(_fleet_class, _flagship_class())
	var damage := sailing_weather.damage(voyage_experience.navigation, navigation_skill, fittings.seaworthy)
	var shelter:=_fleet_class=="variant_en_2" and sailing_weather.signal_ready
	sailing_weather.signal_ready=_fleet_class=="variant_en_2" and not shelter
	if shelter:
		# Keep the same weather RNG stream even when no ship is hit.
		for index in cargo_ships():
			if index==0:continue
			var escort:Dictionary=fleet_prizes[index-1]
			var ability:=_escort_seamanship(escort)
			var fit:=SailingWeather.fittings(escort.type,FleetYard.flagship(escort.type,captain_id))
			sailing_weather.damage(ability.x,ability.y,fit.seaworthy)
		weather_notice="回声号打出旗语，众船一齐转舵，避过了浪头。"
		return
	var remaining := maxi(0, _flagship_hull() - damage)
	sailing_weather.hull_wear = mini(int(_flagship_class().hull), sailing_weather.hull_wear + 1)
	sailing_weather.rudder_wear = mini(int(fittings.rudder), sailing_weather.rudder_wear + damage / 2)
	sailing_weather.propulsion_wear = mini(int(fittings.propulsion), sailing_weather.propulsion_wear + damage / 2)
	_fleet_hull = mini(remaining, _flagship_hull_max())
	merchant_board.Voyage.storm(self)
	weather_notice = "暴风雨损伤旗舰，剩余耐久 %d。" % _fleet_hull
	if _fleet_hull == 0:
		_sailors = 0
		_voyage_lost = true
		return
	var sunk: Array[int] = []
	var damaged := 0
	for index in cargo_ships():
		if index == 0: continue
		var ship: Dictionary = fleet_prizes[index - 1]
		var profile := _escort_seamanship(ship)
		var spec := FleetYard.flagship(str(ship.type), captain_id)
		var build := SailingWeather.fittings(ship.type,spec)
		var points := sailing_weather.damage(profile.x, profile.y, build.seaworthy)
		var previous_max := int(ship.hull_max)
		ship.hull_max = maxi(mini(previous_max, int(build.stock_hull) / 4), previous_max - 1)
		ship.hull = clampi(int(ship.hull) - points, 0, int(ship.hull_max))
		var settings: Dictionary = _yard_fittings.get(ship.id, {})
		settings.rudder_wear = mini(int(build.rudder), int(settings.get("rudder_wear",0)) + points / 2)
		settings.propulsion_wear = mini(int(build.propulsion), int(settings.get("propulsion_wear",0)) + points / 2)
		_yard_fittings[ship.id] = settings
		damaged += 1
		if ship.hull == 0: sunk.append(index - 1)
	for offset in range(sunk.size() - 1, -1, -1):
		var index := sunk[offset]
		crew_morale.erase(fleet_prizes[index].id)
		_yard_fittings.erase(fleet_prizes[index].id)
		fleet_prizes.remove_at(index)
	if damaged > 0:
		weather_notice += " %d 艘伴舰受损。" % damaged
	if not sunk.is_empty():
		weather_notice += " %d 艘伴舰沉没。" % sunk.size()


@warning_ignore("integer_division")
func _fleet_figurehead_protection() -> int:
	var installed := 0
	var ships := cargo_ships()
	for index in ships:
		var id: String = "flagship" if index == 0 else fleet_prizes[index - 1].id
		installed += int(_yard_fittings.get(id, {}).get("figure", -1)) + 1
	return installed / ships.size()


func use_storm_oil(item: String, position: Vector2) -> bool:
	if item != Outfitter.STORM_OIL or item not in inventory or not is_at_sea() or voyage_lost: return false
	inventory.remove_at(inventory.find(item))
	var stopped := sailing_weather.storm
	if stopped:
		var weather_date := calendar_date(_bank_elapsed_days)
		sailing_weather.resume_normal_wind(position, weather_date.y, weather_date.x)
	sailing_weather.use_oil()
	if pending_forecast == "warning": pending_forecast = ""
	weather_notice = "暴风雨平息。" if stopped else "使用了圣香油。"
	return true


func use_sea_consumable(item: String, position: Vector2) -> bool:
	if not is_at_sea() or voyage_lost or item not in inventory: return false
	if Outfitter.identify(item).get("kind", -1) != Outfitter.CONSUMABLE_KIND: return false
	if item == Outfitter.STORM_OIL: return use_storm_oil(item,position)
	inventory.remove_at(inventory.find(item))
	match item:
		Outfitter.RAT_POISON:
			sea_item_notice = "船上的老鼠消失了。" if sea_health.rats else "用掉了灭鼠药，船上没有发现老鼠。"
			sea_health.rats = false
		Outfitter.LIME_JUICE:
			sea_item_notice = "船员的坏血病痊愈了。" if sea_health.scurvy else "用掉了青柠汁，船员没有坏血病。"
			sea_health.scurvy = false
		_:
			sea_item_notice = "在这里无法使用。"
	return true


func fleet_roster_text() -> String:
	if not _ship:
		return ""
	var ready := 0
	for prize: Dictionary in fleet_prizes:
		if int(prize.get("staff", 0)) > 0:
			ready += 1
	var text := "%s　耐久 %d　火炮 %d　弹药 %d" % [_flagship_class().name, _flagship_hull(), _flagship_guns(), _flagship_ammo()]
	text += "\n舰队旗帜　%s" % ("海盗旗" if fleet_flag()==Diplomacy.PIRATE_FLAG else Court.country_name(country_id))
	if not fleet_prizes.is_empty():
		text += "\n随队船只 %d 艘，已配员 %d 艘" % [fleet_prizes.size(), ready]
	return text


func _held_hulls() -> Dictionary:
	var held := {_fleet_class:true}
	isthmus.reserve({},held)
	for vessel in fleet_prizes:held[vessel.get("type","")]=true
	for port in moored_ships.values():
		for vessel in port:held[vessel.get("type","")]=true
	for fleet in trade_convoys.snapshot():
		held[fleet.ship.get("type","")]=true
		if fleet.has("guard"):held[fleet.guard.ship.get("type","")]=true
		for extra: Dictionary in fleet.get("branch", {}).get("extra", []):held[extra.ship.get("type","")]=true
	for order in _fleet_yard.save_campaign_contracts().values():held[order.id]=true
	return held


func _local_plans(port:int,industry:int) -> Array[String]:
	var result := FleetYard.Shipyard.campaign_models(port,industry)
	if regional_mode>0:
		var held := _held_hulls()
		for id in Regional.entries:
			if captain_id == "ming" and id == MingTreasure.HULL: continue
			if Regional.eligible(id,port,industry,regional_mode,held,{"hunt":_regional_hunt_paid,"licenses":merchant_board.state.licenses,"exports":merchant_board.state.exports}):result.append(id)
	return result


func _local_quote(port:int,id:String,industry:int,material:String) -> Dictionary:
	var yard = FleetYard.Shipyard
	if captain_id == "ming" and id == MingTreasure.HULL: return {}
	if not Regional.entries.has(id):return yard.campaign_quote(port,id,industry,material)
	if not Regional.eligible(id,port,industry,regional_mode,_held_hulls(),{"hunt":_regional_hunt_paid,"licenses":merchant_board.state.licenses,"exports":merchant_board.state.exports}):return {}
	if material not in yard.campaign_materials(industry):material="teak"
	var spec: Dictionary=yard.campaign_build(id,material)
	spec.days=yard.delivery_days(int(spec.duration),industry)+(10 if spec.has("company") else 0)
	spec.ship_note=Regional.label(id,port)
	return spec


func _at_fleet_shipyard() -> bool:
	return _can_use_merchant_counter(2)


func _yard_services() -> Dictionary:
	return {
		"fleet_yard_repair": FleetYard.repair_price(_flagship_hull_max() - _flagship_hull(), sailing_weather.rudder_wear, sailing_weather.propulsion_wear),
	}


## Register the visit before an immediate autosave, even if the window is not drawn.
func _register_open_yard() -> void:
	var port := current_port_id()
	if port == Harbors.SANTA_BARBARA or not _at_fleet_shipyard():
		return
	merchant_realm.visit_yard(self)
	if realm_ship_room() and not _fleet_yard.has_used_yard(port):
		_arrive_used_yard(port)


## Two-level shipyard catalogue. Item actions are understood by apply_shipyard_menu_action().
func shipyard_menu_snapshot() -> Dictionary:
	if current_port_id()==Harbors.SANTA_BARBARA:return {}
	_register_open_yard() # Also covers older saves taken before the first draw.
	var port := current_port_id()
	var state := economy.port_state(port)
	var industry := int(state.get("industry", 0))
	var open := _at_fleet_shipyard()
	var ships := fleet_yard_roster()
	var build: Array[Dictionary] = []
	var used: Array[Dictionary] = []
	var sell: Array[Dictionary] = []
	var remodel: Array[Dictionary] = []
	var repair: Array[Dictionary] = []
	var investment: Array[Dictionary] = []
	var materials: Array[Dictionary] = []
	var room_in_fleet := realm_ship_room()
	if open:
		var pending := _fleet_yard.contract(str(port))
		if not pending.is_empty() and not MingTreasure.project_order(captain_id, port, pending):
			var days := maxi(0, int(pending.ready_day) - _bank_elapsed_days)
			var order := _shipyard_hull_card(FleetYard.Shipyard.ordered_ship(pending))
			order.merge({"status": "建造中" if days > 0 else "已完工", "days": days, "price": 0,
				"action": "fleet_yard_wait" if days > 0 else "fleet_yard_collect",
				"confirm": "等待完工" if days > 0 else "领取新船",
				"reason": "舰队船位已满" if not room_in_fleet and days == 0 else ""}, true)
			build.append(order)
		elif pending.is_empty() and room_in_fleet and not merchant_realm.yard_busy(port):
			var plans:=_local_plans(port,industry)
			notes.record_yard(self,port,plans)
			for model: String in plans:
				var card := _shipyard_hull_card(_local_quote(port, model, industry, _fleet_yard.campaign_material))
				card.action = "fleet_yard_build_" + model
				card.confirm = "确认下单"
				build.append(card)
			if not build.is_empty():
				for material: String in FleetYard.Shipyard.campaign_materials(industry):
					materials.append({"id": material, "name": FleetYard.Shipyard.CAMPAIGN_MATERIALS[material],
						"action": "fleet_yard_material_" + material})
		if room_in_fleet:
			for slot in 5:
				var lot := _used_yard_offer(port, slot)
				if lot.is_empty():
					continue
				var card := _shipyard_hull_card(lot)
				card.id = "used-%d" % slot
				card.action = "fleet_yard_used_%d" % slot
				card.confirm = "确认买船"
				used.append(card)
		if ships.size() > 1:
			var sale := {"id": "flagship", "name": ship_name, "price": flagship_resale_value(),
				"action": "shipyard_sell", "confirm": "确认出售旗舰", "successors": [],
				"warning": "旗舰的船员与船上库存将随船移出舰队。"}
			for index in fleet_prizes.size():
				var vessel: Dictionary = fleet_prizes[index]
				if _can_promote_escort(index):
					sale.successors.append({"id": vessel.id, "name": vessel.name})
				var loaded: bool = vessel.cargo.keys().any(func(good): return str(good).is_valid_int())
				sell.append({"id": vessel.id, "name": vessel.name, "price": FleetYard.resale_value(vessel),
					"action": "shipyard_sell", "confirm": "确认卖船",
					"reason": "请先召回船上的水手" if int(vessel.staff) > 0 else "",
					"warning": "出售将一并放弃这艘船上的货物。" if loaded else ""})
			if sale.successors.is_empty():
				sale.reason = "暂无可接任旗舰的船只"
			sell.push_front(sale)
		for vessel: Dictionary in ships:
			var card := vessel.duplicate()
			var native := FleetYard.Shipyard.native_shipyard_model(vessel.type)
			card.model = str(native.get("id", vessel.type))
			var repair_card := card.duplicate()
			var quote := fleet_yard_quote(vessel.id, "repair", 0, 0, "")
			repair_card.status = "%d/100" % floori(100.0 * int(vessel.hull) / maxi(1, int(vessel.hull_max)))
			repair_card.confirm = "一键修理"
			if quote.is_empty():
				repair_card.reason = "船体完好，无需修理"
			else:
				repair_card.price = int(quote.price)
				repair_card.action = "fleet_yard_service"
			repair.append(repair_card)
			card.services = _shipyard_refits(vessel, native)
			remodel.append(card)
		var limit := economy.investment_limit(port, "industry", balance)
		if limit > 0:
			investment.append({"id": "industry", "name": "本港工业", "industry": industry,
				"pending": int(state.industry_pending), "limit": limit,
				"action": "shipyard_invest", "confirm": "确认投资"})
	var categories: Array[Dictionary] = [
		_shipyard_category("build", "新造船", "icon_shipyard", build, "舰队船位已满" if not room_in_fleet else "造船位已为异地订单保留" if merchant_realm.yard_busy(port) else "本港暂不能建造新船"),
		_shipyard_category("buy_used", "买二手船", "icon_ship", used, "舰队船位已满" if not room_in_fleet else "本港暂无二手船"),
		_shipyard_category("repair", "船体修理", "icon_pier", repair, "舰队暂无可修理船只"),
		_shipyard_category("sell", "卖船", "icon_market", sell, "舰队仅剩一艘船"),
		_shipyard_category("remodel", "改造", "icon_sail", remodel, "舰队暂无可改造船只"),
		_shipyard_category("invest", "工业投资", "icon_gold", investment, _shipyard_invest_reason(state)),
	]
	var treasure := MingTreasure.card(self)
	if not treasure.is_empty():
		categories.insert(1, _shipyard_category("ming_treasure", "宝船复造", "icon_shipyard", [treasure], ""))
	if not open:
		for category: Dictionary in categories:
			category.reason = "请在营业时间到访造船所"
	return {"horn_unlocked":_regional_hunt_paid,"regional_mode":regional_mode, "categories": categories, "available": open, "port_id": port, "port_name": _snapshot_port_name(),
		"industry": industry, "balance": balance, "bank_account": bank_account, "fleet_count": ships.size(), "fleet_limit": NavalBattle.FLEET_LIMIT,
		"materials": materials, "material": _fleet_yard.campaign_material, "notice": last_action_notice}


func _snapshot_port_name(port := -1) -> String:
	if port < 0:
		port = current_port_id()
	if port == TOWN_IDS.massawa and massawa_restored():
		return "阿克苏姆"
	if harbor_aliases.has(str(port)): return str(harbor_aliases[str(port)])
	return str(discoveries.PORTS.data[port].name) if port >= 0 and port < discoveries.PORTS.data.size() else "本港"


func _shipyard_category(id: String, title: String, icon: String, items: Array[Dictionary], empty_reason: String) -> Dictionary:
	return {"id": id, "title": title, "icon": icon, "items": items, "enabled": not items.is_empty(),
		"reason": empty_reason if items.is_empty() else ""}


func _shipyard_invest_reason(state: Dictionary) -> String:
	if state.is_empty() or (bool(state.protected) and not Economy.allows_protected_investment(current_port_id(), "industry")):
		return "本港不开放投资"
	if int(state.industry_pending) >= Economy.MAX_COMMITMENT:
		return "已达本月投资上限"
	return "可用现款不足"


func _shipyard_hull_card(model: Dictionary) -> Dictionary:
	var card := model.duplicate()
	var ratings := SailingWeather.fittings(model.id, model)
	card.merge({"model": model.id, "hull_max": model.hull, "rudder": ratings.rudder,
		"propulsion": ratings.propulsion, "capacity": model.volume,
		"crew_max": model.crew, "gunports": model.guns})
	return card


func _shipyard_refits(vessel: Dictionary, native: Dictionary) -> Array[Dictionary]:
	var cannons: Array[Dictionary] = []
	for kind: String in FleetYard.CANNONS:
		var gun: Dictionary = FleetYard.CANNONS[kind].duplicate()
		gun.id = kind
		cannons.append(gun)
	var figures: Array[Dictionary] = []
	for index in FleetYard.FIGUREHEADS.size():
		figures.append({"id": index, "name": FleetYard.FIGUREHEADS[index], "price": FleetYard.figurehead_price(index)})
	var rig := str(_yard_fittings.get(vessel.id, {}).get("rig", "original"))
	var rigs: Array[Dictionary] = []
	if not native.is_empty():
		var factory := SailingWeather.fittings(vessel.type, native)
		if not factory.oared:
			for option: String in YARD_RIGS:
				if option != "original" and YARD_RIGS[option].wind_class == factory.wind_class:
					continue
				var choice: Dictionary = YARD_RIGS[option].duplicate()
				choice.id = option
				choice.price = int(native.base_price_unit)
				rigs.append(choice)
	return [
		{"id": "figurehead", "service": "figure", "name": "船首像", "options": figures, "current": vessel.figure},
		{"id": "guns", "service": "arm", "name": "武装", "options": cannons, "current": vessel.installed_gun_kind,
			"reason": "这艘船没有炮门" if int(vessel.gunports) == 0 else ""},
		{"id": "layout", "name": "舱室分配", "volume": int(native.get("volume", 0)),
			"price": int(native.get("base_price_unit", 0)), "reason": "暂无此船的舱容图纸" if native.is_empty() else ""},
		{"id": "rename", "name": "更改船名", "price": 0},
		{"id": "rig", "service": "sails", "name": "帆装", "options": rigs, "current": rig,
			"reason": "这艘船只适用原配帆装" if rigs.is_empty() else ""},
	]


## Accepts the panel's action and revalidates stock, vessels, prices and funds.
func apply_shipyard_menu_action(action_id: String, payload: Dictionary) -> bool:
	if not _at_fleet_shipyard() or int(payload.get("port_id", current_port_id())) != current_port_id():
		return false
	if current_port_id()==Harbors.SANTA_BARBARA and action_id not in ["fleet_yard_repair","fleet_yard_service"]:
		return false
	match action_id:
		"regional_mode":
			regional_mode=(regional_mode+1)%Regional.MODES.size()
			last_receipt="当前船厂目录 · "+Regional.MODES[regional_mode]
			return true
		"fleet_yard_service":
			var vessel := str(payload.get("vessel_id", ""))
			var service := str(payload.get("service", ""))
			if not fleet_yard_service(vessel, service, int(payload.get("first", 0)), int(payload.get("second", 0)), str(payload.get("detail", ""))):
				last_receipt = "报价已变化，请核对船况与现款。"
				return false
			last_receipt = "已修复船体、转向与推进。" if service == "repair" else "船只改造已完成。"
			return true
		"shipyard_invest":
			var result := invest(int(payload.get("amount", 0)))
			var ok := bool(result.get("ok", false))
			last_receipt = "已投入 %d 金币发展本港工业。" % int(result.cost) if ok else "金额超出本港可投资额度。"
			return ok
		"shipyard_sell":
			return _shipyard_sell_from_menu(str(payload.get("vessel_id", "")), str(payload.get("successor_id", "")))
	if action_id.begins_with("fleet_yard_build_") and payload.has("design"):
		if not actions().any(func(entry: Dictionary): return entry.id == action_id): return false
		var design: Variant = payload.design
		if not FleetYard.Shipyard.valid_design(action_id.trim_prefix("fleet_yard_build_"), design): return false
		return _fleet_yard_action(action_id, "", design)
	if action_id.begins_with("fleet_yard_"):
		return act(action_id, 8, 0, str(payload.get("ship_name", "")))
	return false


func _shipyard_sell_from_menu(vessel_id: String, successor: String) -> bool:
	if vessel_id == "flagship":
		return act("fleet_yard_successor_" + successor) and act("fleet_yard_handover_" + successor)
	var index := fleet_prizes.find_custom(func(vessel: Dictionary): return vessel.id == vessel_id)
	if index < 0:
		return false
	if fleet_prizes[index].cargo.keys().any(func(good): return str(good).is_valid_int()):
		return act("fleet_yard_quote_loaded_" + vessel_id) and act("fleet_yard_confirm_loaded_" + vessel_id)
	return act("fleet_yard_sell_%d" % index)


func _offer_fleet_yard(options: Array[Dictionary]) -> void:
	if _at_fleet_shipyard():
		var labels := {"fleet_yard_repair": "修理旗舰"}
		var services := _yard_services()
		for id: String in services:
			var cost: int = services[id]
			if cost > 0 and cost <= balance:
				_offer(options, id, "%s · %d 金币" % [labels[id], cost])
		if current_port_id()==Harbors.SANTA_BARBARA:return
		for index in fleet_prizes.size():
			var owned: Dictionary = fleet_prizes[index]
			if _can_promote_escort(index):
				if owned.id == _flagship_successor:
					_offer(options, "fleet_yard_handover_" + str(owned.id), "确认出售旗舰 · 由%s接任" % owned.name)
					_offer(options, "fleet_yard_cancel_handover", "保留当前旗舰")
				else:
					_offer(options, "fleet_yard_successor_" + str(owned.id), "出售旗舰 · 选择%s接任" % owned.name)
			if int(owned.get("staff", 0)) != 0: continue
			var label := "出售%s · %d 金币" % [owned.name, FleetYard.resale_value(owned)]
			if owned.get("cargo",{}).keys().any(func(good):return str(good).is_valid_int()):
				if _loaded_sale_vessel == owned.id:
					_offer(options, "fleet_yard_confirm_loaded_" + str(owned.id), "确认出售%s并放弃船上货物" % owned.name)
					_offer(options, "fleet_yard_cancel_sale", "保留船只和货物")
				else:
					_offer(options, "fleet_yard_quote_loaded_" + str(owned.id), label)
			else:
				_offer(options, "fleet_yard_sell_%d" % index, label)
		var port := current_port_id()
		var pending := _fleet_yard.contract(str(port))
		var treasure := MingTreasure.card(self)
		if not treasure.is_empty() and not str(treasure.action).is_empty() and str(treasure.reason).is_empty():
			_offer(options, str(treasure.action), str(treasure.confirm))
		if not pending.is_empty() and not MingTreasure.project_order(captain_id, port, pending):
			var days := int(pending.ready_day) - _bank_elapsed_days
			if days > 0:
				_offer(options, "fleet_yard_wait", "等待造船 · %d 天" % days)
			elif realm_ship_room():
				_offer(options, "fleet_yard_collect", "领取订造船")
		elif pending.is_empty() and realm_ship_room() and not merchant_realm.yard_busy(port):
			var industry := int(economy.port_state(port).industry)
			var models := _local_plans(port, industry)
			if not models.is_empty():
				for material: String in FleetYard.Shipyard.campaign_materials(industry):
					if material != _fleet_yard.campaign_material:
						_offer(options, "fleet_yard_material_" + material, "船材改用%s" % FleetYard.Shipyard.CAMPAIGN_MATERIALS[material])
			for id: String in models:
				var spec := _local_quote(port, id, industry, _fleet_yard.campaign_material)
				_offer(options, "fleet_yard_build_" + id, "订购%s · %d 金币 · %d 天" % [spec.name, spec.price, spec.days])
		if realm_ship_room():
			for slot in 5:
				var lot := _used_yard_offer(port, slot)
				if not lot.is_empty():
					_offer(options, "fleet_yard_used_%d" % slot, "现船%s · %d 金币" % [lot.name, lot.price])
	if at_supply_pier() and not fleet_prizes.is_empty():
		for index in fleet_prizes.size():
			var escort: Dictionary = fleet_prizes[index]
			var staff := int(escort.get("staff", 0))
			if staff == 0 and _sailors > 1:
				var hands := mini(FleetYard.STAFF_BATCH, mini(_sailors - 1, escort.crew_max))
				_offer(options, "fleet_staff_%d" % index, "调派 %d 名水手至%s" % [hands, escort.name])
			elif staff > 0 and _sailors + staff <= int(_flagship_class().crew):
				_offer(options, "fleet_recall_%d" % index, "召回%s的水手" % escort.name)


@warning_ignore("integer_division")
func _fleet_yard_action(id: String, ship_name_input := "", design := {}) -> bool:
	if id in [MingTreasure.START, MingTreasure.WAIT, MingTreasure.COLLECT]:
		return _ming_treasure_yard_action(id)
	if id.begins_with("fleet_staff_"):
		var prize := fleet_prizes[int(id.get_slice("_", 2))]
		var hands := mini(FleetYard.STAFF_BATCH, mini(_sailors - 1, prize.crew_max))
		_set_escort_crew(prize, hands)
		_sailors -= hands
	elif id.begins_with("fleet_recall_"):
		var prize := fleet_prizes[int(id.get_slice("_", 2))]
		_sailors += int(prize.staff)
		_set_escort_crew(prize, 0)
	elif id.begins_with("fleet_yard_material_"):
		_fleet_yard.campaign_material = id.trim_prefix("fleet_yard_material_")
		last_receipt = "当前船材为%s。" % FleetYard.Shipyard.CAMPAIGN_MATERIALS[_fleet_yard.campaign_material]
	elif id.begins_with("fleet_yard_used_"):
		var port := current_port_id()
		var slot := id.get_slice("_", 3).to_int()
		var lot := _used_yard_offer(port, slot)
		if lot.is_empty() or balance < int(lot.price) or not realm_ship_room():
			last_receipt = "金币不足，无法购买现船。"
			return true
		balance -= int(lot.price)
		_fleet_yard.remove_used_lot(port, slot)
		if not ship_name_input.is_empty():
			lot.name = ship_name_input
		var base_id := "used-%d-%d" % [port, slot]
		_append_yard_vessel(base_id, lot.id, lot)
		last_receipt = "%s已立即加入船队。" % lot.name
	elif id.begins_with("fleet_yard_build_"):
		var model := id.trim_prefix("fleet_yard_build_")
		var port := current_port_id()
		var material := _fleet_yard.campaign_material
		var quote := _local_quote(port, model, int(economy.port_state(port).industry), material)
		if quote.is_empty() or quote.price > balance:
			last_receipt = "金币不足，无法订造这艘船。"
			return true
		if not realm_ship_room() or merchant_realm.yard_busy(port): return false
		if not _fleet_yard.order(str(port), model, _bank_elapsed_days, int(quote.days), quote.material, design):
			return false
		balance -= int(quote.price)
		last_receipt = "已订造%s，%d 天后交船。" % [quote.name, quote.days]
	elif id.begins_with("fleet_yard_successor_"):
		_flagship_successor = id.trim_prefix("fleet_yard_successor_")
		last_receipt = "旗舰售价 %d 金币。确认后，旧旗舰的船员和库存随船移出舰队。" % flagship_resale_value()
	elif id.begins_with("fleet_yard_handover_"):
		var index := fleet_prizes.find_custom(func(ship): return ship.id == _flagship_successor)
		if index < 0 or not _can_promote_escort(index): return false
		var price := flagship_resale_value()
		MerchantBoard.OldHull.sold(self,price)
		_promote_escort(index)
		_flagship_successor = ""
		last_receipt = "%s已接任旗舰，售船实收 %d 金币。" % [ship_name, credit_cash(price)]
	elif id in ["fleet_yard_cancel_sale", "fleet_yard_cancel_handover"]:
		return true
	elif id.begins_with("fleet_yard_quote_loaded_"):
		_loaded_sale_vessel = id.trim_prefix("fleet_yard_quote_loaded_")
		last_receipt = "出售后将一并失去这艘船上的货物。"
	elif id.begins_with("fleet_yard_sell_") or id.begins_with("fleet_yard_confirm_loaded_"):
		var index: int
		if id.begins_with("fleet_yard_confirm_loaded_"):
			index = fleet_prizes.find_custom(func(ship: Dictionary): return ship.id == _loaded_sale_vessel)
			if index < 0: return false
			_loaded_sale_vessel = ""
		else:
			index = int(id.get_slice("_", 3))
		var vessel: Dictionary = fleet_prizes[index]
		var proceeds := FleetYard.resale_value(vessel)
		var credited := credit_cash(proceeds)
		crew_morale.erase(vessel.id)
		_yard_fittings.erase(vessel.id)
		fleet_prizes.remove_at(index)
		last_receipt = "已出售%s，收到 %d 金币。" % [vessel.name, credited]
		if credited < proceeds: last_receipt += "现款已达上限，未收取 %d 金币。" % (proceeds - credited)
	elif id == "fleet_yard_wait":
		var pending := _fleet_yard.contract(str(current_port_id()))
		_advance_bank_calendar(int(pending.ready_day) - _bank_elapsed_days)
	elif id == "fleet_yard_collect":
		return _collect_local_yard_order(current_port_id())
	elif id == "fleet_yard_repair":
		return fleet_yard_service("flagship", "repair")
	else:
		return false
	return true


func _used_yard_offer(port: int, slot: int) -> Dictionary:
	if not _fleet_yard.has_used_yard(port):
		_arrive_used_yard(port)
	return _fleet_yard.cached_used_offer(port, slot)


func _arrive_used_yard(port: int) -> void:
	var state := economy.port_state(port)
	if state.is_empty():
		return
	_fleet_yard.arrive_used_yard(port, int(state.industry), int(state.commerce), captain_id == "joao" and not _departed)
	# Earlier saves kept tombstones for every port instead of three live stocks.
	for slot in 5:
		var key := "%d-%d" % [port, slot]
		if _used_yard_sold.erase(key):
			_fleet_yard.remove_used_lot(port, slot)


func _ming_treasure_yard_action(action: String) -> bool:
	var card := MingTreasure.card(self)
	if card.is_empty() or card.action != action or not str(card.reason).is_empty():
		return false
	match action:
		MingTreasure.START:
			var build := MingTreasure.quote(self)
			if not _fleet_yard.order(str(MingTreasure.YARD_PORT), MingTreasure.HULL, _bank_elapsed_days, int(build.days)):
				return false
			balance -= int(build.price)
			last_receipt = "应天船厂已开始复造郑和宝船，预计 %d 天交付。" % build.days
			merchant_board._note(last_receipt)
		MingTreasure.WAIT:
			_advance_bank_calendar(int(card.days))
		MingTreasure.COLLECT:
			return _collect_local_yard_order(MingTreasure.YARD_PORT)
	return true


func _collect_local_yard_order(port: int) -> bool:
	var pending := _fleet_yard.contract(str(port))
	if pending.is_empty() or _bank_elapsed_days < int(pending.ready_day) or not realm_ship_room():
		return false
	var treasure: bool = captain_id == "ming" and pending.id == MingTreasure.HULL
	if treasure and (ming_treasure_delivered or MingTreasure.fleet_copies(_fleet_class, fleet_prizes, moored_ships, trade_convoys.snapshot()) > 0):
		return false
	var quote := FleetYard.Shipyard.ordered_ship(pending)
	if quote.is_empty() or not _fleet_yard.collect(str(port)):
		return false
	_append_yard_vessel("yard-%d-%d" % [port, pending.ready_day], pending.id, quote)
	# MD JP, Bordeaux: FF1777 roster 45 46. Rocco leaves the vice post
	# to captain the new ship. The prize officer order is different.
	var available := _royal_candidates()
	if not available.is_empty():
		assign_crew_officer(fleet_prizes.back().id, "captain", available.back())
	last_receipt = "%s已加入船队。" % quote.name
	if treasure:
		ming_treasure_delivered = true
		last_receipt += "可在「船队概览」选中宝船，设为旗舰。"
		merchant_board._note("郑和宝船在应天船厂正式交付。")
	return true


func _available_vessel_id(base_id: String) -> String:
	return _unused_vessel_id(base_id, _reserved_vessel_ids())


func _reserved_vessel_ids() -> Dictionary:
	var reserved := _yard_fittings.merged(trade_convoys.vessel_ids())
	var flag_id: String = _flagship_berth.get("id","")
	if not flag_id.is_empty(): reserved[flag_id] = true
	isthmus.reserve(reserved,{})
	for ship: Dictionary in fleet_prizes:
		reserved[ship.id] = true
	for dock: Array in moored_ships.values():
		for ship: Dictionary in dock:
			reserved[ship.id] = true
	return reserved


func next_captured_vessel_sequence(sequence: int) -> int:
	for id: String in _reserved_vessel_ids():
		var serial := id.trim_prefix("vessel-")
		if serial != id and serial.is_valid_int():
			sequence = maxi(sequence, serial.to_int() + 1)
	return sequence


static func _unused_vessel_id(base_id: String, reserved: Dictionary) -> String:
	var id := base_id if not base_id.is_empty() else "prize"
	var stem := id
	var ordinal := 2
	while id == "flagship" or reserved.has(id):
		id = "%s-%d" % [stem, ordinal]
		ordinal += 1
	return id


static func _set_escort_crew(ship: Dictionary, count: int) -> void:
	ship.staff = count
	ship.crew = count


func moored_ships_at(port_id: int) -> Array[Dictionary]:
	if moored_ships.has(port_id):
		return moored_ships[port_id]
	return []


func moor_ship_issue(prize_index: int) -> String:
	if not at_supply_pier() or _departure_confirmation:
		return "请在出港所办理系留。"
	if prize_index == -1:
		return "旗舰不可系留。"
	if prize_index < 0 or prize_index >= fleet_prizes.size() or fleet_prizes[prize_index].id == "flagship":
		return "请选择一艘随队护航船。"
	if moored_ships_at(current_port_id()).size() >= MOORING_LIMIT:
		return "本港泊位已满。"
	if not _mooring_hold_empty(fleet_prizes[prize_index]):
		return "请先调走船上的货物和补给。"
	return ""


func moor_ship(prize_index: int) -> bool:
	if not moor_ship_issue(prize_index).is_empty():
		return false
	var ship := fleet_prizes[prize_index]
	var fittings: Dictionary = _yard_fittings.get(ship.id, {})
	# The officers stay with the fleet. Preserve the ship's refits and watch settings in port.
	fittings.erase("officers")
	ship.fittings = fittings
	crew_morale.erase(ship.id)
	_yard_fittings.erase(ship.id)
	fleet_prizes.remove_at(prize_index)
	var port := current_port_id()
	var dock := moored_ships_at(port)
	dock.append(ship)
	moored_ships[port] = dock
	return true


func unmoor_ship(moored_index: int) -> bool:
	if not at_supply_pier() or _departure_confirmation or not realm_ship_room():
		return false
	var port := current_port_id()
	var dock := moored_ships_at(port)
	if moored_index < 0 or moored_index >= dock.size():
		return false
	var ship := dock[moored_index]
	var fittings: Dictionary = ship.fittings
	ship.erase("fittings")
	if not fittings.is_empty():
		_yard_fittings[ship.id] = fittings
	dock.remove_at(moored_index)
	if dock.is_empty():
		moored_ships.erase(port)
	fleet_prizes.append(ship)
	return true


func _mooring_hold_empty(ship: Dictionary) -> bool:
	return _manifest_units(ship.cargo) == 0 and int(ship.ammo) == 0 \
		and int(ship.get("water_tenths", 0)) == 0 and int(ship.get("food_tenths", 0)) == 0 \
		and int(ship.get("materials_tenths", 0)) == 0


func _restore_moored_ships(raw: Variant, active_ids: Dictionary) -> Variant:
	if not raw is Dictionary:
		return null
	var ids := active_ids.duplicate()
	var docks := {}
	for key: Variant in raw:
		# The in-memory keys are port IDs. JSON writes object keys as strings.
		var port := str(key).to_int()
		var bank: Variant = raw[key]
		if str(key) != str(port) or port < 0 or port >= discoveries.PORTS.data.size() or docks.has(port) \
				or not bank is Array or bank.is_empty() or bank.size() > MOORING_LIMIT:
			return null
		var dock: Array[Dictionary] = []
		for saved: Variant in bank:
			var ship := NavalBattle.restore_captured_ship(saved)
			if ship.is_empty() or ship.id == "flagship" or ids.has(ship.id) or not _mooring_hold_empty(ship) \
					or not _whole_number(saved.get("staff", 0), ship.crew_max):
				return null
			var fittings: Variant = _restore_yard_fittings({ship.id: saved.get("fittings", {})})
			if fittings == null or fittings[ship.id].has("officers"):
				return null
			ship.fittings = fittings[ship.id]
			FleetCatalog.restore_prize_type(ship)
			_set_escort_crew(ship, int(saved.get("staff", 0)))
			ids[ship.id] = true
			dock.append(ship)
		docks[port] = dock
	return docks


static func _valid_optional_ship_name(value: String) -> bool:
	return not value.contains("\n") and not value.contains("\r") and value.strip_edges().length() <= 24


func receive_prize(source: Dictionary, ship_name_input := "") -> bool:
	if not realm_ship_room() or not _valid_optional_ship_name(ship_name_input):
		return false
	var candidate := source.duplicate()
	if not candidate.get("id", "") is String: return false
	if candidate.get("type") == MingTreasure.HULL and _held_hulls().has(MingTreasure.HULL):
		return false
	if captain_id == "joao" and finale.scene == "prize_pick" and str(candidate.get("id", "")).begins_with("martinez-prize-"):
		# The finale records the prize at surrender, before it has a fleet position.
		var model := FleetYard.Shipyard.campaign_model("md_ship_20")
		candidate.merge({"type": model.id, "cell": [0, 0], "hull_max": Finale.PRIZE_HULL, "movement": model.movement})
	candidate.id = _available_vessel_id(candidate.get("id", ""))
	var prize := NavalBattle.restore_captured_ship(candidate)
	if prize.is_empty(): return false
	var chosen_name := ship_name_input.strip_edges()
	if not chosen_name.is_empty():
		prize.name = chosen_name
	FleetCatalog.restore_prize_type(prize)
	_set_escort_crew(prize, 0)
	fleet_prizes.append(prize)
	return true


func _append_yard_vessel(base_id: String, model: String, quote: Dictionary) -> void:
	var id := _available_vessel_id(base_id)
	fleet_prizes.append({"id": id, "name": quote.name, "type": model, "hull": quote.hull,
		"hull_max": quote.hull, "crew": 0, "crew_max": quote.crew, "guns": 0, "gun_kind": "", "ammo": 0,
		"cargo": {}, "movement": quote.movement, "cell": [0, 0], "staff": 0})
	_yard_fittings[id] = {"layout": {"crew": quote.crew, "gunports": quote.guns, "hold": quote.hold}}


func flagship_resale_value() -> int:
	var profile := campaign_flagship_profile()
	profile.type = _fleet_class
	if _fleet_class.is_empty():
		var galleon := captain_id == "catalina" or (captain_id == "otto" and otto.stage >= Otto.LAUNCH)
		profile.type = "md_ship_10" if galleon else "caravela_latina"
	return FleetYard.resale_value(profile)


func _can_promote_escort(index: int) -> bool:
	if isthmus.hired(): return false
	var ship: Dictionary = fleet_prizes[index]
	if not _whole_number(ship.get("hull_wear", 0), 10000 - int(ship.hull_max)): return false
	# Some original captains start with an implicit ship class. Once an
	# explicit layout is recorded we can put that same hull back in command.
	if FleetYard.Shipyard.native_shipyard_model(ship.type).is_empty() and not (
			ship.type == "" and _yard_fittings.get(ship.id,{}).has("layout")): return false
	for key in ship.cargo:
		if not str(key).is_valid_int() or str(int(key)) != str(key) or int(key) < 0 or int(key) >= MARKET_DATA.data.names.size(): return false
	return _manifest_units(ship.cargo) + ship_supply_space(index + 1) <= _escort_capacity(ship)


# The admiral's posts are keyed by duty ("flagship" / escort captain).
# Sailors, stores, watch orders, fittings and damage stay with the hull.
func flagship_change_issue(vessel_id: String) -> String:
	if vessel_id == "flagship": return "这艘船已经是旗舰。"
	if not _crew_management_allowed(vessel_id) or fleet_defeated or not _story_quiet() or sea_event_active \
			or otto.duel != null or campaign.duel != null or finale.is_duel():
		return "此时无法更换旗舰。"
	if isthmus.hired(): return "归还租船后才能更换旗舰。"
	var index := fleet_prizes.find_custom(func(v): return v.id == vessel_id)
	if index < 0: return "这艘船不在本队。"
	var vessel := fleet_prizes[index]
	if _flagship_hull() <= 0 or int(vessel.hull) <= 0: return "船体已损毁，无法换旗。"
	if is_at_sea() and int(vessel.staff) <= 0: return "这艘船没有水手。请先在「航行」里调配水手。"
	if not _can_promote_escort(index):
		return "请先腾出货舱。" if _ship_hold_remaining(index+1) < 0 else "请先核对船型和货物，这艘船暂不能接任。"
	return ""


func set_flagship(vessel_id: String) -> bool:
	if not flagship_change_issue(vessel_id).is_empty(): return false
	var index := fleet_prizes.find_custom(func(v): return v.id == vessel_id)
	var incoming := fleet_prizes[index]
	var gear: Dictionary = _yard_fittings.get("flagship", {}).duplicate(true)
	var outgoing_id: String = _flagship_berth.get("id", "")
	if outgoing_id.is_empty(): outgoing_id = _available_vessel_id("former-flag")
	var spec := _flagship_class()
	var gun := _installed_gun_kind({"id":"flagship"})
	var outgoing := {
		"id":outgoing_id, "name":ship_name, "type":_fleet_class, "cell":[0,0],
		"hull":_flagship_hull(), "hull_max":_flagship_hull_max(), "movement":int(spec.movement),
		"guns":_flagship_guns(), "gun_kind":gun, "ammo":_flagship_ammo(), "crew_max":int(spec.crew),
		"cargo":cargo, "food_tenths":_food_tenths, "water_tenths":_water_tenths,
		"materials_tenths":_materials_tenths
	}
	_set_escort_crew(outgoing, _sailors)
	var morale := int(crew_morale.get("flagship",100))
	for field in ["name", "hull_max", "officers"]:
		gear.erase(field)
	gear.layout = {"crew":int(spec.crew), "gunports":int(spec.guns), "hold":hold_capacity()}
	gear.rudder_wear = sailing_weather.rudder_wear
	gear.propulsion_wear = sailing_weather.propulsion_wear
	# An escort stores its effective maximum. Carry only the wear not already
	# capped by the permanent-damage floor so returning to command cannot heal it.
	if int(spec.hull) > int(outgoing.hull_max):
		outgoing.hull_wear = int(spec.hull) - int(outgoing.hull_max)
	var posts: Dictionary = _yard_fittings.get(incoming.id,{}).get("officers",{})
	if posts.has("captain"): gear.officers = {"captain":posts.captain}

	# Same berth, different hull. No sale, yard receipt or passage of time.
	_promote_escort(index)
	fleet_prizes.insert(index,outgoing)
	_yard_fittings[outgoing_id] = gear
	crew_morale[outgoing_id] = morale
	_flagship_successor = ""
	_loaded_sale_vessel = ""
	_departure_confirmation = _departure_confirmation and _ready_to_depart()
	return true


func _promote_escort(index: int) -> void:
	var ship: Dictionary = fleet_prizes[index]
	var layout := _escort_layout(ship).duplicate()
	layout.crew = int(ship.crew_max)
	layout.gunports = maxi(int(layout.gunports), int(ship.guns))
	var gear: Dictionary = _yard_fittings.get(ship.id, {}).duplicate(true)
	var posts: Dictionary = _yard_fittings.get("flagship", {}).get("officers", {}).duplicate()
	gear.officers = posts
	gear.layout = layout
	_flagship_berth = {"id":ship.id, "movement":int(ship.movement)}
	var wear := int(ship.get("hull_wear",0))
	gear.hull_max = int(ship.hull_max) + wear
	gear.name = ship.name if not str(ship.name).strip_edges().is_empty() else FleetYard.flagship(ship.type,captain_id).name
	var gun := _installed_gun_kind(ship)
	if not gun.is_empty(): gear.gun_kind = gun
	sailing_weather.hull_wear = wear
	sailing_weather.rudder_wear = int(gear.get("rudder_wear", 0))
	sailing_weather.propulsion_wear = int(gear.get("propulsion_wear", 0))
	for field in ["rudder_wear", "propulsion_wear"]:
		gear.erase(field)
	crew_morale["flagship"] = crew_morale.get(ship.id, 100)
	crew_morale.erase(ship.id)
	_yard_fittings.erase(ship.id)
	_yard_fittings.flagship = gear
	_fleet_class = ship.type
	_fleet_hull = int(ship.hull)
	_fleet_guns = int(ship.guns)
	_fleet_ammo = int(ship.ammo)
	_sailors = int(ship.staff)
	_water_tenths = int(ship.get("water_tenths", 0))
	_food_tenths = int(ship.get("food_tenths", 0))
	_materials_tenths = int(ship.get("materials_tenths", 0))
	cargo = ship.cargo.duplicate()
	fleet_prizes.remove_at(index)


func fleet_yard_roster() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _ship:
		return result
	var flagship := _flagship_class()
	var ship := {"id": "flagship", "name": ship_name, "type": _fleet_class, "hull": _flagship_hull(),
		"hull_max": _flagship_hull_max(), "crew_max": flagship.crew, "crew": _sailors, "guns": _flagship_guns(),
		"gunports": flagship.guns, "ammo": _flagship_ammo(), "hold": hold_capacity(), "occupied": hold_used()}
	var flagship_build := SailingWeather.fittings(_fleet_class, flagship)
	ship.rudder = maxi(0, int(flagship_build.rudder) - sailing_weather.rudder_wear)
	ship.propulsion = maxi(0, int(flagship_build.propulsion) - sailing_weather.propulsion_wear)
	result.append(_yard_vessel_details(ship))
	for index in fleet_prizes.size():
		var owned: Dictionary = fleet_prizes[index]
		var entry := owned.duplicate()
		var layout := _escort_layout(owned)
		entry.gunports = int(layout.gunports)
		entry.crew = int(owned.staff)
		entry.hold = int(layout.hold)
		entry.occupied = _manifest_units(owned.cargo) + ship_supply_space(index + 1)
		var current := _escort_weather_fittings(owned)
		entry.rudder = current.rudder
		entry.propulsion = current.propulsion
		result.append(_yard_vessel_details(entry))
	return result


func _yard_vessel_details(ship: Dictionary) -> Dictionary:
	var fittings: Dictionary = _yard_fittings.get(ship.id, {})
	var model := FleetYard.Shipyard.native_shipyard_model(ship.type)
	ship.minimum_crew = int(model.get("minimum_crew", ship.crew_max))
	ship.maximum_crew = int(model.get("crew", ship.crew_max))
	ship.maximum_gunports = int(model.get("guns", ship.gunports))
	ship.can_refit = not model.is_empty()
	ship.figure = int(fittings.get("figure", -1))
	ship.installed_gun_kind = _installed_gun_kind(ship)
	ship.gun_kind = ship.installed_gun_kind
	if ship.gun_kind == "":
		ship.gun_kind = "demi_cannon"
	return ship


func _installed_gun_kind(ship: Dictionary) -> String:
	var fittings: Dictionary = _yard_fittings.get(ship.id, {})
	# Acquisition does not create a yard transaction. Both stolen galleons
	# start with JP class 4, even in saves without an explicit refit.
	var stock := "culverin" if ship.id == "flagship" and _fleet_class in ["bacchus", "rebellion"] else ""
	return str(fittings.get("gun_kind", ship.get("gun_kind", stock)))


func fleet_yard_quote(vessel_id: String, service: String, first: int, second: int, detail: String) -> Dictionary:
	if isthmus.hired() and vessel_id=="flagship" and service!="repair": return {}
	if not _at_fleet_shipyard() or (current_port_id()==Harbors.SANTA_BARBARA and service!="repair"):
		return {}
	var ship := {}
	for vessel: Dictionary in fleet_yard_roster():
		if vessel.id == vessel_id:
			ship = vessel
			break
	if ship.is_empty(): return {}
	var quote := {"ship": ship}
	match service:
		"repair":
			if vessel_id == "flagship":
				quote.price = _yard_services().fleet_yard_repair
			else:
				var fittings: Dictionary = _yard_fittings.get(vessel_id, {})
				quote.price = FleetYard.repair_price(int(ship.hull_max) - int(ship.hull), int(fittings.get("rudder_wear",0)), int(fittings.get("propulsion_wear",0)))
			if int(quote.price) == 0: return {}
		"arm":
			if first < 0 or first > int(ship.gunports) or not FleetYard.CANNONS.has(detail): return {}
			if first == int(ship.guns) and (first == 0 or detail == ship.installed_gun_kind): return {}
			quote.price = first * int(FleetYard.CANNONS[detail].price)
		"layout":
			quote.layout = FleetYard.refit_quote(ship.type, first, second)
			if quote.layout.is_empty() or int(quote.layout.hold) < int(ship.occupied): return {}
			if first == int(ship.crew_max) and second == int(ship.gunports) and int(quote.layout.hold) == int(ship.hold):
				return {}
			quote.price = quote.layout.price
		"figure":
			var price := FleetYard.figurehead_price(first)
			if price < 0 or first == int(ship.figure): return {}
			quote.price = price
		"sails":
			var model := FleetYard.Shipyard.native_shipyard_model(ship.type)
			if model.is_empty() or not YARD_RIGS.has(detail): return {}
			var factory := SailingWeather.fittings(ship.type, model)
			var current := str(_yard_fittings.get(vessel_id, {}).get("rig", "original"))
			if factory.oared or detail == current: return {}
			if detail != "original" and int(YARD_RIGS[detail].wind_class) == int(factory.wind_class): return {}
			quote.price = int(model.base_price_unit)
		"rename":
			var name := detail.strip_edges()
			if name.is_empty() or name.length() > 24 or name.contains("\n") or name.contains("\r") or name == ship.name: return {}
			quote.name = name
			quote.price = 0
		_: return {}
	return quote


func fleet_yard_service(vessel_id: String, service: String, first := 0, second := 0, detail := "") -> bool:
	var quote := fleet_yard_quote(vessel_id, service, first, second, detail)
	if quote.is_empty() or int(quote.price) > balance:
		return false
	var ship: Dictionary = quote.ship
	var fittings: Dictionary = _yard_fittings.get(vessel_id, {})
	match service:
		"repair":
			ship.hull = ship.hull_max
			if vessel_id == "flagship":
				sailing_weather.repair()
			else:
				fittings.erase("rudder_wear")
				fittings.erase("propulsion_wear")
		"arm":
			ship.guns = first
			fittings.gun_kind = detail
		"layout":
			merchant_board.Voyage.remember(self,"refit")
			fittings.layout = {"crew": first, "gunports": second, "hold": int(quote.layout.hold)}
			ship.crew_max = first
			ship.crew = mini(int(ship.crew), first)
			ship.guns = mini(int(ship.guns), second)
		"figure":
			fittings.figure = first
		"sails":
			if detail == "original": fittings.erase("rig")
			else: fittings.rig = detail
		"rename":
			ship.name = quote.name
			if vessel_id == "flagship": fittings.name = quote.name
	if vessel_id == "flagship":
		_fleet_hull = int(ship.hull)
		_fleet_guns = int(ship.guns)
		_fleet_ammo = int(ship.ammo)
		_sailors = int(ship.crew)
	else:
		for owned: Dictionary in fleet_prizes:
			if owned.id != vessel_id: continue
			for field: String in ["hull", "ammo", "guns", "crew_max", "name"]:
				owned[field] = ship[field]
			_set_escort_crew(owned, int(ship.crew))
			break
	if fittings.is_empty(): _yard_fittings.erase(vessel_id)
	else: _yard_fittings[vessel_id] = fittings
	balance -= int(quote.price)
	return true


func deck_bonus(post:String) -> int:
	return int(DeckDuties.from_game(self,[post]).get(post,0))

@warning_ignore("integer_division")
func sea_lookout_reach() -> int:
	var lookouts := _sailors * int(crew_watch("flagship")[1]) / 100
	for index in cargo_ships():
		if index > 0:
			var escort: Dictionary = fleet_prizes[index - 1]
			lookouts = maxi(lookouts, int(escort.staff) * int(crew_watch(escort.id)[1]) / 100)
	return SeaObservation.reach(lookouts, SeaObservation.SPYGLASS in inventory) + deck_bonus("watchman")


func sea_lookout_intuition() -> int:
	var intuition := captain_attribute(3)
	for member: Dictionary in fleet_officers():
		intuition = maxi(intuition, int(member.stats.get("直觉", 0)))
	return intuition


func crew_watch(vessel_id: String) -> Array:
	return _yard_fittings.get(vessel_id, {}).get("watch", FleetYard.DEFAULT_WATCH).duplicate()


func crew_officer(vessel_id: String, post: String) -> String:
	var assigned: Dictionary = _yard_fittings.get(vessel_id, {}).get("officers", {})
	if assigned.has(post):
		var id := str(assigned[post])
		return id if _officer_aboard(id) else ""
	if vessel_id == "flagship" and post == "vice":
		var name: String = STARTING_VICE.get(captain_id,"")
		if name in crew_names: return str(STORY_OFFICERS.data[name].id)
	return ""


func _officer_aboard(id: String) -> bool:
	if id.is_empty() or trade_convoys.owns_officer(id): return false
	if id == East.MEIHUA.id: return _ship and east.meihua_aboard(captain_id)
	if id==East.NAVIGATOR.id:return captain_id=="ming" and east.step>=11
	if recruit_roster.is_hired(id) or merchant_board.state.hires.has(id): return true
	for name: String in crew_names:
		if STORY_OFFICERS.data.has(name) and STORY_OFFICERS.data[name].id == id:
			return true
	return false


func _crew_management_allowed(vessel_id: String) -> bool:
	if not _ship or fleet_battle != null or naval != null or otto.battle != null or campaign.battle != null or voyage_lost:
		return false
	return vessel_id == "flagship" or fleet_prizes.any(func(ship: Dictionary): return ship.id == vessel_id)


func set_crew_watch(vessel_id: String, navigation: int, lookout: int) -> bool:
	if not _crew_management_allowed(vessel_id) or navigation < 0 or lookout < 0 or navigation + lookout > 100:
		return false
	var data: Dictionary = _yard_fittings.get(vessel_id, {})
	data.watch = [navigation, lookout, 100 - navigation - lookout]
	_yard_fittings[vessel_id] = data
	_departure_confirmation = _departure_confirmation and _ready_to_depart()
	return true


func assign_crew_officer(vessel_id: String, post: String, officer_id: String) -> bool:
	if not _crew_management_allowed(vessel_id) or not FleetYard.POSTS.has(post) or (post == "captain") == (vessel_id == "flagship"):
		return false
	if not officer_id.is_empty() and not _officer_aboard(officer_id):
		return false
	# Record the default appointment before moving or relieving the starting mate.
	var flagship: Dictionary = _yard_fittings.get("flagship",{})
	var flag_posts: Dictionary = flagship.get("officers",{})
	var vice := crew_officer("flagship","vice")
	if not vice.is_empty() and (officer_id == vice or (vessel_id == "flagship" and post == "vice")):
		flag_posts["vice"] = ""
		flagship.officers = flag_posts
		_yard_fittings["flagship"] = flagship
	clear_officer_appointments(officer_id)
	var data: Dictionary = _yard_fittings.get(vessel_id, {})
	var officers: Dictionary = data.get("officers", {})
	if officer_id.is_empty() and post != "vice":
		officers.erase(post)
	else:
		officers[post] = officer_id
	data.officers = officers
	_yard_fittings[vessel_id] = data
	return true


func clear_officer_appointments(officer_id: String) -> void:
	if officer_id.is_empty():
		return
	for info: Dictionary in _yard_fittings.values():
		var officers: Dictionary = info.get("officers", {})
		for post: String in officers.keys():
			if officers[post] == officer_id:
				if post == "vice":
					officers[post] = ""
				else:
					officers.erase(post)


static func _restore_yard_fittings(raw: Variant) -> Variant:
	if not raw is Dictionary:
		return null
	var legacy: Dictionary = raw.duplicate(true)
	var rigs := {}
	for id: Variant in legacy:
		var row: Variant = legacy[id]
		if row is Dictionary and row.has("rig"):
			var rig: Variant = row.rig
			if not rig is String or rig == "original" or not YARD_RIGS.has(rig):
				return null
			rigs[id] = rig
			row.erase("rig")
	var fittings: Variant = FleetYard.restore_fittings(legacy)
	if fittings != null:
		for id: String in rigs:
			fittings[id].rig = rigs[id]
	return fittings


func captain_duel_attributes() -> Dictionary:
	return {"strength": captain_attribute(5), "fencing": voyage_experience.combat, "armor": duel_armor()}


func _battle_stats(id:String, fit:Dictionary) -> Dictionary:
	var info := {"troops":int(crew_watch(id)[2]),"rudder":fit.rudder,"speed":fit.propulsion,"stock":fit.stock_hull}
	if id=="flagship":
		info.merge({"skill":captain_attribute(1),"level":voyage_experience.navigation,"combat":voyage_experience.combat,
			"sword":captain_attribute(5),"leadership":captain_attribute(0),"gunner":int((int(ADMIRAL_SKILLS[captain_id])&4)!=0)})
		info.base_contact=NavalBattle.Damage.contact(info.sword,info.combat,true)
		NavalBattle.Damage.assist(info,weather_officers().values())
		info.merge(DeckDuties.from_game(self,DeckDuties.COMBAT))
		info.rudder=maxi(0,int(info.rudder)-sailing_weather.rudder_wear)
		info.speed=maxi(0,int(info.speed)-sailing_weather.propulsion_wear)
	var assigned := crew_officer(id,"captain")
	for actor in fleet_officers():
		if actor.id!=assigned: continue
		var attrs:Dictionary=actor.stats
		info.merge({"level":int(attrs.get("航海等级",1)),"skill":int(attrs.get("航海术",70)),
			"combat":int(attrs.get("战斗等级",1)),"sword":int(attrs.get("剑术",70)),"leadership":int(attrs.get("统率力",70)),
			"gunner":int((int(actor.get("skills",0))&4)!=0)})
	return info


func campaign_flagship_profile() -> Dictionary:
	var spec := _flagship_class()
	return {"tactics":_battle_stats("flagship",_yard_weather_fittings("flagship",_fleet_class,spec)),"id": "flagship", "name": ship_name, "crew": _sailors,
		"crew_max": spec.crew, "type": _fleet_class if Regional.entries.has(_fleet_class) else spec.name, "movement": spec.movement,
		"hull": _flagship_hull(), "hull_max": _flagship_hull_max(),
		"guns": _flagship_guns(), "ammo": _flagship_ammo(),
		"gun_kind": _installed_gun_kind({"id":"flagship"}),
		"duel_attributes": captain_duel_attributes()}


func campaign_escort_profiles() -> Array[Dictionary]:
	var escorts: Array[Dictionary] = []
	for prize: Dictionary in fleet_prizes:
		var staff: int = prize.get("staff", 0)
		if staff <= 0:
			continue
		var escort := prize.duplicate(true)
		escort.erase("cell")
		escort.crew = staff
		escort.tactics = _battle_stats(escort.id,_escort_weather_fittings(escort))
		escort.gun_kind = _installed_gun_kind(prize)
		escorts.append(escort)
	return escorts


func _may_claim_rapier() -> bool:
	return captain_id == "joao" and not _departed and "刺剑" not in inventory and inventory.size() < Outfitter.PACK_LIMIT


func _at_outfitter() -> bool:
	return _open_facility_slot() == 9


func _offer_outfitter(options: Array[Dictionary]) -> void:
	if _at_outfitter():
		for id: int in Outfitter.stock(current_port_id(), _facility_tick(9)):
			var record := Outfitter.item(id)
			_offer(options, "outfit_buy_%d" % id, "买入%s · %d 金币%s" % [record.name, record.price, Outfitter.description(record)])
		for name: String in inventory:
			var record := Outfitter.identify(name)
			var price := Outfitter.resale(record)
			if price > 0 and name != "王家宝冠" and not (name == "刺剑" and captain_id == "joao" and not _departed):
				_offer(options, "outfit_sell_%d" % record.id, "出售%s · %d 金币" % [name, price])


func equipment_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for item: Dictionary in equipment_summary().items:
		if not item.equipped:
			_offer(options, "equip_" + item.name, "装备" + item.name)
	if not equipped_weapon.is_empty():
		_offer(options, "unequip", "卸下" + equipped_weapon)
	if not equipped_armor.is_empty():
		_offer(options, "unequip_armor", "卸下" + equipped_armor)
	return options


func equipment_summary() -> Dictionary:
	var items: Array[Dictionary] = []
	for name: String in inventory:
		var item := Outfitter.identify(name)
		if Outfitter.is_weapon(item):
			item["slot"] = "weapon"
			item["equipped"] = name == equipped_weapon
		elif Outfitter.is_armor(item):
			item["slot"] = "armor"
			item["equipped"] = name == equipped_armor
		else:
			continue
		# Equipment actions use the exact inventory key, including legacy aliases.
		item["name"] = name
		items.append(item)
	return {"weapon": equipped_weapon, "armor": equipped_armor, "items": items}


func _apply_outfitter_action(id: String) -> bool:
	if id == "unequip":
		equipped_weapon = ""
	elif id == "unequip_armor":
		equipped_armor = ""
	elif id.begins_with("equip_"):
		var name := id.trim_prefix("equip_")
		if Outfitter.is_armor(Outfitter.identify(name)):
			equipped_armor = name
		else:
			equipped_weapon = name
	else:
		var record := Outfitter.item(id.get_slice("_", 2).to_int())
		var name: String = record.name
		if id.begins_with("outfit_buy_"):
			if name in inventory and record.kind != Outfitter.CONSUMABLE_KIND:
				last_receipt = "您已经有%s了。" % name
				return true
			if balance < record.price or inventory.size() >= Outfitter.PACK_LIMIT:
				last_receipt = "金币不足。" if balance < record.price else "行囊已满。"
				return true
			balance -= int(record.price)
			inventory.append(name)
			last_receipt = "已买入%s。" % name
		else:
			inventory.erase(name)
			if name == equipped_weapon: equipped_weapon = ""
			if name == equipped_armor: equipped_armor = ""
			var resale := Outfitter.resale(record)
			var credited := credit_cash(resale)
			last_receipt = "已出售%s。" % name
			if credited < resale:
				last_receipt += "现款已达上限，实际收到 %d 金币。" % credited
	return true


func duel_armor() -> int:
	if equipped_armor.is_empty(): return 0
	return int(Outfitter.identify(equipped_armor).get("detail", 0))


func _guild_terms(pending: Dictionary) -> Dictionary:
	var date := calendar_date(_bank_elapsed_days)
	var terms := GuildJobs.terms_for(pending, date)
	if pending.has("slot_seed") and pending.phase == GuildJobs.REFERRAL:
		var quote := GuildJobs.merchant_quote(pending.kind, int(terms.origin), date, voyage_experience.navigation + voyage_experience.navigation_xp, merchant_space())
		if pending.kind == "transport":
			var room := 0
			for index in cargo_ships():
				room += _freight_space(index, int(quote[0]))
			quote[1] = mini(int(quote[1]), room)
		return terms.merged({"good": quote[0], "quantity": quote[1]}, true)
	if pending.kind != "debt" or not pending.has("borrower"):
		return terms
	var record := int(pending.borrower)
	if record < 0 and current_port_id() == int(terms.origin) and _open_facility_slot() == 8:
		var eligible := {}
		for candidate in range(79, 120):
			var person := recruit_roster.officer_whereabouts(candidate)
			if not person.is_empty() and int(person.port) >= 0 and int(person.port) < 42:
				eligible[candidate] = true
		record = GuildJobs.draw_borrower(date, voyage_experience.navigation, voyage_experience.navigation_xp, eligible)
	var person := recruit_roster.officer_whereabouts(record)
	if person.is_empty(): return terms.merged({"debtor": -1, "destination": -1}, true)
	return terms.merged({"debtor": record, "name": person.name, "destination": int(person.port),
		"facility": int(person.facility), "drink": int(person.drink_cost) if person.facility == 1 else 0}, true)


func _dialogue_player() -> Array:
	if captain_id in East.IDS: return ["新八郎","浦野"] if captain_id=="urano" else ["光缙","李"]
	var names: Array = {
		"ali": ali.player_names, "catalina": campaign.player_names, "ernst": ernst.player_names,
		"otto": otto.player_names, "pietro": pietro.player_names, "joao": player_names,
	}[captain_id]
	var defaults: Array = GuildCourtDialogue.Player.DEFAULT_NAMES[captain_id]
	return [defaults[0] if str(names[0]).is_empty() else names[0], defaults[1] if str(names[1]).is_empty() else names[1]]


func _guild_dialogue(kind: String, event: String, terms: Dictionary, days := 0, shortfall := 0) -> String:
	var destination := int(terms.destination)
	var borrower := str(terms.get("name", ""))
	if kind == "debt" and borrower.is_empty():
		borrower = str(recruit_roster.officer_whereabouts(int(terms.debtor)).get("name", ""))
	var parts := borrower.split("·", true, 1)
	return GuildCourtDialogue.render("guild", kind, event, _dialogue_player(), {
		"origin_port": discoveries.PORTS.data[int(terms.origin)].name,
		"destination_port": discoveries.PORTS.data[destination].name if destination >= 0 else "",
		"borrower_given": parts[0],
		"borrower_family": parts[1] if parts.size() > 1 else "",
		"days_left": days, "cargo_shortfall": shortfall, "reward": int(terms.reward),
		"term_months": GuildJobs.TERM_MONTHS, "pirates_required": GuildJobs.HUNT_TARGET,
	})


func _guild_listings(port: int) -> Dictionary:
	if port >= 130 and not merchant_board.active(): return {}
	return guild_jobs.available_at(port, calendar_date(_bank_elapsed_days), voyage_experience.navigation + voyage_experience.navigation_xp)


func _guild_room_dialogue() -> String:
	if not _ship:
		return ""
	var slot := _open_facility_slot()
	if slot not in [0, 6, 8]:
		return ""
	var port := current_port_id()
	var pending := guild_jobs.job
	if pending.is_empty():
		if slot != 6:
			return ""
		var count:=_guild_listings(port).size()
		if not count:return ""
		return "今日有 %d 桩差事。请翻翻委托簿，看看哪桩顺路。"%count
	var kind: String = pending.kind
	var terms := _guild_terms(pending)
	var at_origin := port == int(terms.origin) and slot == GuildJobs.origin_slot(kind)
	if pending.phase == GuildJobs.REFERRAL and at_origin:
		if kind == "debt" and int(terms.debtor) < 0:
			return ""
		var event := "no_room" if kind == "transport" and int(terms.quantity) <= 0 else "counter_offer"
		return _guild_dialogue(kind, event, terms)
	if pending.phase != GuildJobs.ACTIVE:
		return ""
	var at_freight_destination := kind == "transport" and slot == 0 and port == int(terms.destination)
	if not at_origin and not at_freight_destination:
		return ""
	var counter := "origin" if at_origin else "destination"
	if _bank_elapsed_days > int(pending.deadline):
		return _guild_dialogue(kind, "expired_" + counter, terms)
	return _guild_dialogue(kind, "progress_" + counter, terms, _guild_days_left(pending))


func _guild_days_left(pending: Dictionary) -> int:
	if pending.has("issued"):
		return _guild_clock(int(pending.issued)) + GuildJobs.TERM_MONTHS * GuildJobs.MONTH_TICKS - _guild_clock(_bank_elapsed_days)
	return int(pending.deadline) - _bank_elapsed_days


func guild_job_details(id: String) -> Dictionary:
	var pending := guild_jobs.job
	var listing := id.begins_with("guild_job_list_")
	if listing:
		var port := current_port_id()
		var entry: Dictionary = _guild_listings(port).get(id.trim_prefix("guild_job_list_"), {})
		if entry.is_empty():
			return {}
		pending = GuildJobs.preview(entry, port, _bank_elapsed_days, _guild_deadline())
	if pending.is_empty():
		return {}
	var terms := _guild_terms(pending)
	var kind: String = pending.kind
	var referral: bool = listing and pending.phase == GuildJobs.REFERRAL
	var origin := _snapshot_port_name(int(terms.origin))
	var first:=origin+facility_name(GuildJobs.origin_slot(kind),int(terms.origin))
	var fields:Dictionary={}
	if referral:fields["洽谈"]=first+"，谈妥后开始计时。"
	match kind:
		"letter":
			first=_snapshot_port_name(terms.destination)+facility_name(6,int(terms.destination))
			fields["送达"]=first
			fields["领赏"]=origin+facility_name(6,int(terms.origin))
			var letter:=GuildJobs.Mail.note(int(terms.origin),int(terms.destination))
			if not letter.is_empty():fields["信中所言"]="“"+letter+"”"
		"hunt":
			first="海上 · 海盗提督"
			fields["目标"]="击败 %d 名海盗提督。"%GuildJobs.HUNT_TARGET
			fields["领赏"]=origin+facility_name(6,int(terms.origin))
		"debt":
			if terms.get("name","")!="":
				if int(terms.destination)>=0:
					fields["债务人"]="%s　%s%s"%[terms.name,_snapshot_port_name(terms.destination),facility_name(terms.facility,int(terms.destination))]
				else:fields["债务人"]="%s　目前不在港内"%terms.name
			fields["本金"]="%d 金币，追回后交还%s银行。"%[terms.principal,origin]
		"procure","transport":
			var quantity:=int(terms.quantity)
			fields["预计货物" if referral else "交付货物"]="%s %d 箱"%[MARKET_DATA.data.names[terms.good],quantity]
			if kind=="transport":
				fields["运送"]=origin+" → "+_snapshot_port_name(terms.destination)+"交易所"
			else:
				fields["交货"]=origin+"交易所　预付款 %d 金币"%terms.advance
			if referral:fields["货量"]="以到店时的委托和可用舱位为准。"
	# Plain text and the paper sheet share the same data.
	var parts:Array[String]=[GuildJobs.LABELS[kind]]
	for key:String in fields:parts.append(key+"　"+str(fields[key]))
	parts.append("期限 %d 个月　报酬 %d 金币"%[GuildJobs.TERM_MONTHS,terms.reward])
	return {"text":"\n".join(parts),"fields":fields,"first":first,"kind":kind,"reward":terms.reward,
		"referral":referral,"can_start":referral or int(terms.get("quantity",1))>0}


func guild_job_status() -> String:
	var pending := guild_jobs.job
	if pending.is_empty():
		return ""
	var terms := _guild_terms(pending)
	var label: String = GuildJobs.LABELS[pending.kind]
	if pending.phase == GuildJobs.REFERRAL:
		return "%s · 去%s的%s确认委托" % [label, discoveries.PORTS.data[terms.origin].name, facility_name(GuildJobs.origin_slot(pending.kind),int(terms.origin))]
	if pending.phase == GuildJobs.CLAIM:
		if pending.kind == "debt":
			return "%s · 到%s银行归还 %d 金币本金，领取报酬" % [label, discoveries.PORTS.data[terms.origin].name, terms.principal]
		if pending.kind=="letter":
			return "%s · 回%s%s领赏" % [label, _snapshot_port_name(int(terms.origin)), facility_name(6,int(terms.origin))]
		return "%s · 回%s领赏" % [label, discoveries.PORTS.data[terms.origin].name]
	var remaining := _guild_days_left(pending)
	var time := "已逾期" if remaining < 0 else "尚余 %d 天" % remaining
	if pending.kind == "hunt":
		return "%s · %s · 击败一名海盗提督" % [label, time]
	if pending.kind == "debt" and int(terms.destination) < 0:
		return "%s · %s · 债务人%s目前不在港内" % [label, time, terms.get("name", "")]
	var destination: String = discoveries.PORTS.data[int(terms.destination)].name
	if pending.kind == "debt":
		return "%s · %s · 到%s的%s找%s" % [label, time, destination, facility_name(int(terms.get("facility", 1)),int(terms.destination)), terms.get("name", "让·拉穆西奥")]
	if terms.has("good"):
		return "%s · %s · 向%s交付 %d 箱%s" % [label, time, destination, int(terms.quantity) - int(pending.units), MARKET_DATA.data.names[terms.good]]
	if pending.kind=="letter":
		return "%s · %s · 送到%s%s" % [label, time, destination, facility_name(6,int(terms.destination))]
	return "%s · %s · 目的地%s" % [label, time, destination]


func _open_facility_slot() -> int:
	var slot := _room_slot(location, seville_slot)
	return slot if slot >= 0 and facility_open(slot) else -1


func _offer_guild_jobs(options: Array[Dictionary]) -> void:
	if not _ship:
		return
	var port := current_port_id()
	var slot := _open_facility_slot()
	if slot < 0:
		return
	var pending := guild_jobs.job
	if pending.is_empty():
		if slot == 6:
			var listings := _guild_listings(port)
			for id: String in listings:
				var entry: Dictionary = listings[id]
				var detail: String = "%d 名 · %d 金币" % [GuildJobs.HUNT_TARGET, GuildJobs.TEMPLATES.hunt.reward] if entry.kind == "hunt" else discoveries.PORTS.data[entry.port].name
				if entry.kind == "transport":
					var freight := GuildJobs.terms_for(entry)
					detail += " → " + str(discoveries.PORTS.data[freight.destination].name)
				_offer(options, "guild_job_list_" + id, "%s · %s" % [GuildJobs.LABELS[entry.kind], detail])
		return
	var kind: String = pending.kind
	var terms := _guild_terms(pending)
	var qualifying_origin := port == int(terms.origin) and slot == GuildJobs.origin_slot(kind)
	if qualifying_origin and pending.phase == GuildJobs.REFERRAL:
		if kind == "debt" and terms.debtor < 0: return
		var description := "接受委托 · 报酬 %d 金币" % terms.reward
		if terms.has("good"):
			description += " · %d 箱%s" % [terms.quantity, MARKET_DATA.data.names[terms.good]]
		if kind == "debt" and terms.has("name"):
			description += " · 债务人%s" % terms.name
		_offer(options, "guild_job_start", description)
	elif qualifying_origin and pending.phase == GuildJobs.CLAIM:
		_offer(options, "guild_job_claim", "领取公会委托报酬")
	elif pending.phase == GuildJobs.ACTIVE and port == int(terms.destination) and slot == int(terms.get("facility", GuildJobs.delivery_slot(kind))):
		var label := "投递书信" if kind == "letter" else "交付委托货物"
		if kind == "debt":
			if pending.has("borrower") and recruit_roster.offer("md_crew_%03d" % int(terms.debtor), port, slot, _bank_elapsed_days, _facility_tick(slot)).is_empty(): return
			var borrower_name: String = terms.get("name", "让·拉穆西奥")
			label = "向%s收款" % borrower_name if terms.drink == 0 else "请%s喝酒 · %d 金币" % [borrower_name, terms.drink]
		_offer(options, "guild_job_deliver", label)
	if pending.phase != GuildJobs.ACTIVE: return
	var missing_goods := terms.has("good") and port == int(terms.destination) and slot == 0 and merchant_stock(int(terms.good)) == 0
	if qualifying_origin or missing_goods:
		if _bank_elapsed_days > int(pending.deadline):
			_offer(options, "guild_job_expired", "确认委托逾期")
		elif not (kind == "procure" and not missing_goods):
			_offer(options, "guild_job_cancel_hunt" if kind == "hunt" else "guild_job_cancel", "放弃%s委托" % GuildJobs.LABELS[kind])


func _guild_clock(day: int) -> int:
	var date := calendar_date(day)
	# The Japanese MD guild counts each month as 30 ticks, including for deadlines.
	return ((date.x - 1501) * 12 + date.y - 1) * GuildJobs.MONTH_TICKS + date.z - 1

func _guild_deadline() -> int:
	var due := _guild_clock(_bank_elapsed_days) + GuildJobs.TERM_MONTHS * GuildJobs.MONTH_TICKS
	var day := _bank_elapsed_days + 1
	while _guild_clock(day) <= due:
		day += 1
	return day - 1


func _guild_job_action(action: String) -> bool:
	if action.begins_with("list_"):
		var listed := action.trim_prefix("list_")
		if not guild_jobs.accept_listing(listed, current_port_id(), calendar_date(_bank_elapsed_days), _bank_elapsed_days, _guild_deadline(), voyage_experience.navigation + voyage_experience.navigation_xp):
			return false
		last_receipt = guild_job_status()
		return true
	var pending := guild_jobs.job
	var kind: String = pending.kind
	var terms := _guild_terms(pending)
	if action == "start":
		if kind == "transport":
			if terms.quantity <= 0:
				last_receipt = _guild_dialogue(kind, "no_room", terms)
				return true
			if not _load_goods(int(terms.good), int(terms.quantity)):
				last_receipt = "请腾出可装%s的货舱，共需 %d 个空位。" % [MARKET_DATA.data.names[terms.good], terms.quantity]
				return true
		var advance_paid := credit_cash(int(terms.get("advance", 0)))
		if kind == "procure":
			pending.advance_paid = advance_paid
		if pending.has("borrower"): pending.borrower = terms.debtor
		if pending.has("slot_seed"): pending.accepted_cargo = [terms.good, terms.quantity]
		guild_jobs.start(_bank_elapsed_days, _guild_deadline(), calendar_date(_bank_elapsed_days))
		var accepted := "loaded" if kind == "transport" else "advanced"
		last_receipt = guild_job_status()
		if kind != "debt":
			last_receipt = _guild_dialogue(kind, accepted, terms) + "\n" + last_receipt
		if terms.has("advance"):
			last_receipt += "。预付款 %d 金币，实收 %d 金币。" % [terms.advance, advance_paid]
		return true
	if action in ["expired", "cancel", "cancel_hunt"] or (action == "deliver" and terms.has("good") and _bank_elapsed_days > int(pending.deadline)):
		var cancelled := action in ["cancel", "cancel_hunt"]
		var retained := 9 if cancelled else 8
		if kind in ["hunt", "debt"]:
			_set_piracy_fame(GuildJobs.reduced_fame(piracy_fame, retained))
		# An overdue freight referral closed by the shipper carries no fame
		# penalty. The consignee applies the normal late-delivery reduction.
		if kind != "hunt" and not (kind == "transport" and not cancelled and current_port_id() == int(terms.origin)):
			economy.trade_fame = GuildJobs.reduced_fame(economy.trade_fame, retained)
		last_receipt = "已放弃委托。" if cancelled else "委托已逾期，无法领取报酬。"
		if not cancelled:
			var event := "expired_destination" if kind == "transport" and current_port_id() != int(terms.origin) else "expired_origin"
			last_receipt = _guild_dialogue(kind, event, terms) + "\n" + last_receipt
		if cancelled and kind == "procure":
			var refunded := mini(balance, int(pending.get("advance_paid", terms.advance)))
			balance -= refunded
			last_receipt += "已从现款退还预付款 %d 金币。" % refunded
		guild_jobs.finish()
		return true
	if action == "deliver":
		if kind == "debt":
			if balance < int(terms.drink):
				last_receipt = "请酒的金币不足。"
				return true
			balance -= int(terms.drink)
			var collected := credit_cash(int(terms.principal))
			pending.phase = GuildJobs.CLAIM
			pending.late = _bank_elapsed_days > int(pending.deadline)
			last_receipt = "已收回欠款 %d 金币。" % collected
			if collected < int(terms.principal):
				last_receipt += "现款已达上限。"
			last_receipt += "请到%s银行归还 %d 金币本金。" % [discoveries.PORTS.data[terms.origin].name, terms.principal]
			return true
		if terms.has("good"):
			var needed := int(terms.quantity) - int(pending.units)
			var supplies := mini(needed, merchant_stock(int(terms.good)))
			if supplies > 0:
				take_goods(int(terms.good), supplies)
				pending.units += supplies
			if supplies < needed:
				last_receipt = "尚缺 %d 箱货物。" % (needed - supplies)
				if supplies > 0:
					last_receipt = "本次交付 %d 箱%s，尚缺 %d 箱。" % [supplies, MARKET_DATA.data.names[terms.good], needed - supplies]
					last_receipt = _guild_dialogue(kind, "short_delivery", terms, _guild_days_left(pending),
						needed - supplies) + "\n" + last_receipt
				return true
		if kind != "procure":
			pending.phase = GuildJobs.CLAIM
			pending.late = _bank_elapsed_days > int(pending.deadline)
			var event := "delivered_late" if pending.late else "delivered"
			last_receipt = _guild_dialogue(kind, event, terms) + "\n" + guild_job_status()
			return true
	var reward := int(terms.reward)
	if kind == "debt":
		if balance < int(terms.principal):
			economy.trade_fame = GuildJobs.reduced_fame(economy.trade_fame, 5)
			guild_jobs.finish()
			last_receipt = _guild_dialogue(kind, "principal_missing", terms) + "\n追回的款项不足，银行拒绝结算。"
			return true
		balance -= int(terms.principal)
	if pending.late or (kind == "debt" and _bank_elapsed_days > int(pending.deadline)):
		reward = floori(reward / 2.0)
	else:
		economy.grant_trade_fame(int(terms.get("trade", 0)))
		credit_piracy_fame(int(terms.get("piracy", 0)))
		guild_jobs.adventure_bonus = mini(50000, guild_jobs.adventure_bonus + int(terms.get("adventure", 0)))
	# finish() also runs on cancellation or expiry. Only award a paid hunt here.
	if kind=="hunt" and pending.phase==GuildJobs.CLAIM and action=="claim":_regional_hunt_paid=true
	var premium:=floori(reward*0.1) if kind=="transport" and _fleet_class=="variant_es_1" else 0
	var credited := credit_cash(reward+premium)
	guild_jobs.finish()
	if kind == "debt":
		last_receipt = "已归还本金 %d 金币，收到报酬 %d 金币。" % [terms.principal, credited]
		if reward < int(terms.reward): last_receipt += "逾期报酬减半。"
	elif credited < reward+premium:
		last_receipt = "委托报酬 %d 金币，实收 %d 金币。现款已达上限。" % [reward+premium, credited]
	else:
		last_receipt = "收到公会委托报酬 %d 金币。" % (reward+premium)
	if premium>0:last_receipt+=" 联署货契加成 %d 金币。"%premium
	var event := "settled_late" if reward < int(terms.reward) else "settled"
	var settlement := _guild_dialogue(kind, event, terms)
	if not settlement.is_empty():
		last_receipt = settlement + "\n" + last_receipt
	return true


func contact_fleet(id: String, position: Vector2, course:=8, fraction:=0.0, defense:=false) -> bool:
	if not can_contact_fleets():
		return false
	if id.begins_with("merchant/"):
		fleet_battle = Raids.begin(self,id.trim_prefix("merchant/"),position,course,fraction,defense)
		return fleet_battle != null
	fleet_battle = fleet_contacts.begin(id, position, _sea_days, campaign_flagship_profile(),
		campaign_escort_profiles(), equipped_weapon, {}, course)
	if fleet_battle != null: merchant_realm.note_engagement(id,_bank_elapsed_days)
	return fleet_battle != null


func apply_campaign_ship_damage(settlement: Dictionary) -> void:
	notes.battle(settlement)
	var awards: Array = settlement.get("attack_awards", []).duplicate()
	var bonus := int(settlement.get("settlement_experience",0))
	if bonus>0: awards.append(bonus)
	var remaining := int(settlement.get("combat_experience", 0))
	if not awards.is_empty():
		var attributes := []
		for i in 6: attributes.append(captain_attribute(i))
		voyage_experience.award_attacks(awards, attributes, sailing_weather.seed)
		for points in awards: remaining -= int(points)
	# The admiral is first in the native roster. Older saves only have a total.
	if remaining > 0: voyage_experience.gain_combat(remaining)
	var participants := fleet_officers()
	for vessel in settlement.player_fleet.slice(1):
		var captain := crew_officer(vessel.id,"captain")
		if captain.is_empty(): continue
		var earned:Array=settlement.get("escort_awards",{}).get(vessel.id,[]).duplicate()
		if bonus>0 and vessel.hull>0 and vessel.crew>0: earned.append(bonus)
		for actor in participants:
			if actor.id==captain:
				voyage_experience.award_officer(actor,earned,sailing_weather.seed)
				break
	var flagship: Dictionary = settlement.player_fleet[0]
	var wear: Dictionary = settlement.get("wear",{})
	var damage: Dictionary = wear.get("flagship",{})
	sailing_weather.hull_wear = mini(int(_flagship_class().hull),sailing_weather.hull_wear+int(damage.get("hull_loss",0)))
	sailing_weather.rudder_wear = mini(100,sailing_weather.rudder_wear+int(damage.get("rudder_loss",0)))
	sailing_weather.propulsion_wear = mini(100,sailing_weather.propulsion_wear+int(damage.get("speed_loss",0)))
	_fleet_hull = mini(int(flagship.hull),_flagship_hull_max())
	_fleet_ammo = flagship.ammo
	_sailors = flagship.crew
	fleet_defeated = settlement.result == "loss"
	for escort: Dictionary in settlement.player_fleet.slice(1):
		for index in range(fleet_prizes.size() - 1, -1, -1):
			if fleet_prizes[index].id != escort.id:
				continue
			if escort.hull <= 0:
				crew_morale.erase(escort.id)
				_yard_fittings.erase(escort.id)
				fleet_prizes.remove_at(index)
			else:
				var owned: Dictionary = fleet_prizes[index]
				var losses: Dictionary = wear.get(escort.id,{})
				owned.hull_max = maxi(1,int(owned.hull_max)-int(losses.get("hull_loss",0)))
				owned.hull = mini(int(escort.hull),int(owned.hull_max))
				if losses.get("rudder_loss",0)>0 or losses.get("speed_loss",0)>0:
					var gear: Dictionary = _yard_fittings.get(escort.id,{})
					gear.rudder_wear=mini(100,int(gear.get("rudder_wear",0))+int(losses.rudder_loss))
					gear.propulsion_wear=mini(100,int(gear.get("propulsion_wear",0))+int(losses.speed_loss))
					_yard_fittings[escort.id]=gear
				owned.ammo = escort.ammo
				_set_escort_crew(owned, int(escort.crew))
			break


## Where the revisit greetings apply, or "" when this location has none.
func daily_place() -> String:
	match location:
		"manor": return "manor"
		"home": return "manor_leon" if captain_id == "joao" else ""
		"pier": return "pier" if _ship else ""
		"inn", "inn_intro": return "tavern"
		"church":
			if _enrico or nagasaki.stage == Nagasaki.COMPLETE: return "church"
	return ""


func note_daily_visit(place: String) -> void:
	# Legacy callers may stage a room directly. Live visits count on entry.
	if place.is_empty() or _visit_is_current():
		return
	daily_visits[place] = int(daily_visits.get(place, 0)) + 1


## Cycle position for `place`. Session visits rotate first, the calendar keeps
## it stable after a reload instead of replaying the same line forever.
func daily_index(place: String) -> int:
	var count := Daily.count(captain_id, place)
	if count <= 0:
		return 0
	var visits := maxi(0, int(daily_visits.get(place, 0)) - 1)
	return posmod(visits + _bank_elapsed_days * 2 + seville_tick / 8, count)


func _story_quiet() -> bool:
	if not ali.scene.is_empty() or not otto.scene.is_empty() or not campaign.scene.is_empty():
		return false
	if not pietro.scene.is_empty() or not ernst.scene.is_empty():
		return false
	if not finale.scene.is_empty() or not nagasaki.scene.is_empty() or not massawa.scene.is_empty():
		return false
	if not pursuit.scene.is_empty() or not crown.scene.is_empty():
		return false
	if tavern_page >= 0 or farewell_page >= 0 or mother_page >= 0:
		return false
	return true


func visit_greeting() -> Dictionary:
	if not _visit_is_current() or not _port_interaction_available() or location in INTRO:
		return {}
	if (location == "pier" and crown.stage == 2) or _host_conversation_port >= 0 or _choosing_fortune_partner:
		return {}
	if location == "church" and _second_church_visit and _church_gift == "pending" and _sea_days == 0:
		return {}
	var greeting: Dictionary = _active_visit.greeting
	return greeting.duplicate()


## Revisit greeting for this location, "" when a scene owns the panel.
func daily_greeting() -> String:
	if _visit_is_current():
		# The legacy view appends this string to any existing room dialogue.
		var greeting := visit_greeting()
		if greeting.is_empty() or not narrative_text().is_empty():
			return ""
		return "%s　%s" % [greeting.speaker, greeting.text]
	if not _departed or location == "sea" or not _story_quiet():
		return ""
	var place := daily_place()
	if place.is_empty():
		return ""
	var row: Dictionary = Daily.line(captain_id, place, daily_index(place))
	return str(row.get("text", ""))


func daily_speaker() -> String:
	if _visit_is_current():
		return "" if daily_greeting().is_empty() else str(_active_visit.greeting.speaker)
	var place := daily_place()
	if place.is_empty() or not _story_quiet():
		return ""
	return str(Daily.line(captain_id, place, daily_index(place)).get("speaker", ""))


func _story_piracy_fame() -> int:
	var won := pursuit.stage == 14 or pursuit.scene in ["catalina_win", "catalina_aftermath"]
	return (1000 if crown.stage >= 5 else 0) + (500 if won else 0)


func _set_piracy_fame(value: int) -> void:
	var earned := clampi(value, 0, NavalBattle.MAX_PIRACY_FAME) - _story_piracy_fame()
	_earned_piracy_fame = maxi(0, earned)
	guild_jobs.piracy_loss = maxi(0, -earned)


func credit_piracy_fame(amount: int) -> int:
	var previous := piracy_fame
	_set_piracy_fame(previous + maxi(0, amount))
	return piracy_fame - previous


func _finish_fleet_battle() -> bool:
	if fleet_battle==null:return false
	if MerchantBoard.Showdown.underway(merchant_board):return MerchantBoard.Showdown.settle(self)
	if not merchant_board.state.engagement.is_empty(): return Raids.settle(self)
	var id := fleet_contacts.active_id()
	var settlement := fleet_battle.claim_settlement(func(result: Dictionary) -> bool:
		return fleet_contacts.finish(id, result, _sea_days))
	if settlement.is_empty():
		return false
	apply_campaign_ship_damage(settlement)
	if settlement.get("resolution")=="enemy_escaped":
		var opponent := Diplomacy.PIRATE_FLAG if FleetCatalog.is_pirate(id) else FleetCatalog.national_affiliation(id)
		var flag := fleet_flag()
		var fame := diplomacy.victory_fame(settlement.piracy_fame,flag,opponent,has_privateer_permit(flag),true)
		last_receipt="敌方旗舰成功脱离。获得 %d 海盗声望，未获得战利品。" % credit_piracy_fame(fame)
	elif settlement.result == "win":
		var opposing_nation := FleetCatalog.national_affiliation(id)
		court.record_naval_victory(opposing_nation)
		if FleetCatalog.is_pirate(id): opposing_nation = Diplomacy.PIRATE_FLAG
		var flag := fleet_flag()
		var licensed := has_privateer_permit(flag)
		var fame := diplomacy.victory_fame(settlement.piracy_fame,flag,opposing_nation,licensed)
		var sanction := 0 if merchant_realm.military_enemy(id) else diplomacy.record_victory(flag, opposing_nation, licensed, settlement.diplomacy_rolls)
		MerchantBoard.World.Wars.sync(self,_bank_elapsed_days)
		if sanction==1 and _court_rank()==0: sanction=0
		if sanction>0:
			court.rank=0
			if captain_id=="ali": ali.noble_rank=0
			court.commission.clear()
			court.invitation=-1
		if not fleet_contacts.is_reformed(id):
			recruit_roster.release_fleet_commander(id)
		if captain_id == "catalina": campaign.ordinary_win()
		var earned := credit_piracy_fame(fame)
		var credited := credit_cash(int(settlement.gold))
		var captured := 0
		for prize: Dictionary in settlement.captured_ships:
			if receive_prize(prize):
				captured += 1
		last_receipt = "海战获胜：%d 金币，%d 海盗声望，接收 %d 艘缴获船。" % [credited, earned, captured]
		var loot:=int(settlement.get("loot_item",255))
		if FleetCatalog.can_take_loot(inventory.size(),loot>=50 and loot<=69):
			var item:String=Outfitter.item(loot).name
			inventory.append(item)
			last_receipt+=" 缴获%s。"%item
		if credited < int(settlement.gold): last_receipt += "\n现款已达上限，未收取 %d 金币。" % (int(settlement.gold) - credited)
		if sanction==2: last_receipt+="\n王室撤销了本国的庇护，舰队改悬海盗旗。"
		elif sanction==1: last_receipt+="\n王室撤销了你的爵位。"
		var result_note := merchant_realm.victory(id)
		if not result_note.is_empty(): last_receipt += "\n" + result_note
		if FleetCatalog.is_pirate(id) and guild_jobs.record_pirate_victory(_bank_elapsed_days):
			last_receipt += "\n已完成讨伐，回委托公会领取报酬。"
	elif settlement.result == "retreat":
		last_receipt = "舰队撤离，船员伤亡与弹药消耗已登记。"
	elif settlement.result == "draw":
		last_receipt = "日落休战，双方舰队已脱离。"
	fleet_battle = null
	return true


func _save_facility_visit() -> Dictionary:
	if not _visit_is_current():
		return {}
	var saved := _active_visit.duplicate(true)
	var cell: Vector2i = saved.return_cell
	saved.return_cell = [cell.x, cell.y]
	return saved


func _read_facility_visit(value: Variant, sequence: int, room: String, slot: int, day: int) -> Variant:
	if not value is Dictionary:
		return null
	if value.is_empty():
		return {}
	var room_slot := _room_slot(room, slot)
	var port := int(TOWN_IDS.get(room.trim_suffix("_room"), 0))
	if room_slot < 0 or value.get("slot") != room_slot or value.get("port_id") != port:
		return null
	var id: Variant = value.get("visit_id")
	if not _whole_number(id, sequence) or id == 0:
		return null
	if not _whole_number(value.get("entry_day"), day) or not _whole_number(value.get("entry_tick"), DAY_TICKS - 1):
		return null
	if not _whole_number(value.get("entry_cost"), 3) or not value.get("clock_committed") is bool:
		return null
	if value.entry_cost == 0 and not value.clock_committed:
		return null
	var cell: Variant = value.get("return_cell")
	if not cell is Array or cell.size() != 2 or not _whole_number(cell[0], 31) or not _whole_number(cell[1], 31):
		return null
	var street: Variant = value.get("return_location", room.trim_suffix("_room") if room.ends_with("_room") else "square")
	if street != room.trim_suffix("_room") and (port != 0 or street not in ["square", "street", "summons"]):
		return null
	var greeting: Variant = value.get("greeting", {})
	if not greeting is Dictionary:
		return null
	var restored_greeting: Dictionary = greeting.duplicate()
	if not restored_greeting.is_empty():
		if greeting.get("visit_id") != id or not greeting.get("speaker") is String \
				or not greeting.get("plate") is String or not greeting.get("text") is String:
			return null
		if not _whole_number(greeting.get("index"), MAX_BALANCE) or not _whole_number(greeting.get("count"), MAX_BALANCE):
			return null
		restored_greeting.visit_id = int(id)
		restored_greeting.index = int(greeting.index)
		restored_greeting.count = int(greeting.count)
	return {"visit_id": int(id), "port_id": port, "slot": room_slot,
		"entry_day": int(value.entry_day), "entry_tick": int(value.entry_tick), "entry_cost": int(value.entry_cost),
		"clock_committed": value.clock_committed, "return_cell": Vector2i(cell[0], cell[1]),
		"return_location": street, "greeting": restored_greeting}


func to_save() -> Dictionary:
	var result := {"version": 2, "location": location, "balance": balance, "inventory": inventory.duplicate(), "cargo": cargo.duplicate(),
		"court":court.save_state(),
		"diplomacy":diplomacy.save_state(),
		"guild_jobs":guild_jobs.save_state(),
		"east":east.save_state(), "ming_treasure_delivered":ming_treasure_delivered, "captain_id": captain_id, "opening_grant_paid":_opening_grant_paid, "ali":ali.save_state(),"economy":economy.save_state(),"market_rates":market_rates.save_state(), "campaign":campaign.save_state(), "otto":otto.save_state(), "pietro":pietro.save_state(), "collector_port":collector_port, "ernst": ernst.save_state(), "chart": chart.save_state(),
		"naval": naval.save_state() if naval != null else {},
		"fleet_battle": fleet_battle.save_state() if fleet_battle != null else {},
		"fleet_contacts": fleet_contacts.save_state(), "fleet_defeated": fleet_defeated,
		"battle_sequence": battle_sequence,
		"recruit_roster": recruit_roster.save_state(),
		"voyage_experience": voyage_experience.save_state(),
		"pending_forecast":pending_forecast, "sailing_weather": sailing_weather.save_state(), "sea_health": sea_health.save_state(), "shore_camp": [camp_cell.x, camp_cell.y, camp_spring],
		"raid_food":raid_food,"raid_charm_loss":raid_charm_loss,"raid_luck_loss":raid_luck_loss,
		"shared_finding_today":_shared_finding_today, "host_affection":host_affection.duplicate(), "devotion_luck":devotion_luck,"prayed_this_visit":prayed_this_visit,
		"paid_visit": "partner" if _choosing_fortune_partner else ("host" if _host_conversation_port >= 0 else ""),
		"excavated_royal": _excavated_royal.duplicate(), "treasure_seed": treasure_seed,
		"fleet_prizes": fleet_prizes.duplicate(true), "moored_ships": moored_ships.duplicate(true),
		"fleet_hull": _fleet_hull, "fleet_ammo": _fleet_ammo,
		"fleet_class": _fleet_class, "fleet_guns": _fleet_guns,
		"merchant_board":merchant_board.save_state(),
		"merchant_realm":merchant_realm.state.duplicate(true),
		"canals":canal_projects.save_state(),
		"regional_mode":regional_mode, "regional_hunt_paid":_regional_hunt_paid, "fleet_yard_contracts": _fleet_yard.save_campaign_contracts(),
		"fleet_yard_material": _fleet_yard.campaign_material,
		"used_yard_sold": _used_yard_sold.duplicate(),
		"used_yard_stock": _fleet_yard.save_used_yards(),
		"fleet_yard_fittings": _yard_fittings.duplicate(true),
		"earned_piracy_fame": _earned_piracy_fame,
		"water_tenths": _water_tenths, "food_tenths": _food_tenths, "materials_tenths": _materials_tenths,
		"sailors": _sailors, "shortage_progress": _shortage_progress, "crew_morale": crew_morale.duplicate(), "voyage_lost": _voyage_lost,
		"commissioned": _commissioned, "ship": _ship, "enrico": _enrico, "tavern_gift": _tavern_gift, "visited_mother": _visited_mother,
		"church_gift": _church_gift, "second_church_visit": _second_church_visit,
		"farewell_page": farewell_page,
		"mother_page": mother_page,
		"departed": _departed, "trade_lesson_seen": trade_lesson_seen, "sailing_lesson_seen": sailing_lesson_seen, "harbor_aliases": harbor_aliases.duplicate(), "yard_lesson_seen": yard_lesson_seen, "merchant_lesson_seen": merchant_lesson_seen, "departure_confirmation": _departure_confirmation,
		"loaded_sale_vessel": _loaded_sale_vessel,
		"flagship_successor": _flagship_successor,
		"sea_days": _sea_days, "sea_distance": _sea_distance, "departure_day": _departure_day,
		"continuous_sea_days": _continuous_sea_days, "stowaway_step": _stowaway_step,
		"discovered_ports": discoveries.export_state(), "collector_contract": collector_contract,
		"finale": finale.save_state(), "nagasaki": nagasaki.save_state(), "prize_captain": prize_captain, "massawa": massawa.save_state(), "prize_ship_name": prize_ship_name, "pursuit": pursuit.save_state(), "crown": crown.save_state(), "equipped_weapon": equipped_weapon, "equipped_armor": equipped_armor,
		"dock_cell": dock_cell.duplicate(), "regional_id": regional_id, "identity_armed": identity_armed, "tavern_seen": tavern_seen, "shipyard_lead_seen": shipyard_lead_seen, "tavern_page": tavern_page,
		"seville_tick": seville_tick, "seville_slot": seville_slot,
		"visit_sequence": _visit_sequence, "active_visit": _save_facility_visit(), "daily_visits": daily_visits.duplicate(),
		"bank_hundreds": _bank_hundreds, "bank_coins": _bank_coins, "bank_elapsed_days": _bank_elapsed_days}
	if notes.active():result.pilot=notes.save()
	if _facility_word>=0:result.facility_word=_facility_word
	if isthmus.hired():result.isthmus=isthmus.receipt.duplicate(true)
	if not _flagship_berth.is_empty(): result.flagship_berth = _flagship_berth.duplicate()
	if not trade_convoys.vessel_ids().is_empty():
		result.trade_convoys = trade_convoys.save_state()
	return result


@warning_ignore("integer_division")
static func _convoy_free_hold(ship: Dictionary, fittings: Dictionary) -> int:
	var supplies := int(ship.ammo)
	for kind: String in ["water_tenths", "food_tenths", "materials_tenths"]:
		supplies += int(ship.get(kind, 0)) / SUPPLY_SCALE
	return int(_escort_layout_with_fittings(ship, fittings).hold) - supplies


func restore(data: Dictionary) -> bool:
	if not data.get("regional_hunt_paid",false) is bool:return false
	var mode: Variant = data.get("regional_mode",0)
	if not (mode is int or mode is float) or mode!=floor(mode) or mode<0 or mode>2:return false
	var confirm_sail: Variant = data.get("departure_confirmation", false)
	if not confirm_sail is bool: return false
	var paid_visit: Variant = data.get("paid_visit", "")
	if paid_visit not in ["", "partner", "host"]: return false
	var pilot=preload("res://pilot_notes.gd").new()
	if not pilot.read(data.get("pilot",{})):return false
	var saved_captain: Variant = data.get("captain_id", "joao")
	if saved_captain not in ["ming","urano","joao", "ernst","pietro","catalina","otto","ali"]: return false
	var next_recruits := RecruitRoster.new()
	if data.has("recruit_roster") and not next_recruits.restore(data.recruit_roster): return false
	var next_east := East.new()
	if not next_east.restore(saved_captain,data.get("east",{})): return false
	var next_treasure_delivery: Variant = data.get("ming_treasure_delivered", false)
	if not next_treasure_delivery is bool or (next_treasure_delivery and saved_captain != "ming"): return false
	var next_experience := VoyageExperience.new(saved_captain)
	if data.has("voyage_experience") and not next_experience.restore(data.voyage_experience): return false
	var next_weather := SailingWeather.new()
	if data.has("sailing_weather"):
		if not next_weather.restore(data.sailing_weather): return false
	else:
		# Older pier slots predate saved weather. Give each slot a repeatable first voyage.
		next_weather.seed = JSON.stringify(data).hash()
	if not data.get("recruit_roster", {}).has("population"):
		next_recruits.population.seed = ("roster/%d" % next_weather.seed).hash()
	if data.has("facility_word") and not _whole_number(data.facility_word,0xffffffff):return false
	var saved_treasure_seed: Variant = data.get("treasure_seed",-1)
	if not (saved_treasure_seed==-1 or _whole_number(saved_treasure_seed,0xffffffff)): return false
	var next_layout := TreasureCharts.native_layout(int(saved_treasure_seed)) if saved_treasure_seed>=0 else {}
	var next_health := SeaHealth.new()
	if data.has("sea_health") and not next_health.restore(data.sea_health): return false
	if data.get("location") != "sea" and (next_health.rats or next_health.scurvy): return false
	var shore: Variant = data.get("shore_camp", [-1, -1, false])
	if not shore is Array or shore.size() != 3 or not shore[2] is bool: return false
	for coordinate in 2:
		var component: Variant = shore[coordinate]
		if not (component is int or component is float) or not is_finite(component) or component != floor(component): return false
	var next_camp := Vector2i(shore[0], shore[1])
	if next_camp != NO_CAMP and (data.get("location") != "sea" or not Rect2i(Vector2i.ZERO, ShoreTerrain.WORLD).has_point(next_camp)): return false
	if next_camp == NO_CAMP and shore[2]: return false
	var next_rates:=MarketRates.new()
	if data.has("market_rates"):
		if not next_rates.restore(data.market_rates): return false
	else:
		next_rates.rng_state = ("market/%d" % next_weather.seed).hash()
	var next_economy:=Economy.new()
	var saved_board:Variant=data.get("merchant_board",{})
	if not saved_board is Dictionary:return false
	if saved_board.get("start",-1)!=-1:
		next_economy.open_overseas()
		next_rates.open_overseas()
	if data.has("economy") and (not data.economy is Dictionary or not next_economy.restore(data.economy)):return false
	var next_court:=Court.new()
	if data.has("court") and (not data.court is Dictionary or not next_court.restore(data.court)):return false
	var dug: Variant = data.get("excavated_royal",[])
	if not dug is Array or dug.size()>7: return false
	var next_excavated: Array[int] = []
	for value in dug:
		if not _whole_number(value,96) or int(value)<90 or int(value) in next_excavated: return false
		next_excavated.append(int(value))
	if next_court.commission.get("kind")=="treasure" and int(next_court.commission.phase)==5 and int(next_court.commission.treasure) not in next_excavated:
		next_excavated.append(int(next_court.commission.treasure))
	var next_diplomacy := Diplomacy.new()
	if data.has("diplomacy") and (not data.diplomacy is Dictionary or not next_diplomacy.restore(data.diplomacy)):return false
	var next_guild_jobs := GuildJobs.new()
	if not next_guild_jobs.restore(data.get("guild_jobs", {})): return false
	var next_ali:=Ali.new()
	if data.has("ali") and not next_ali.restore(data.ali):return false
	if saved_captain=="ali":
		if not data.has("ali") or data.get("ship")!=(next_ali.stage>=Ali.FIRST_SAIL) or data.get("commissioned")!=(next_ali.stage>=Ali.SUBSCRIPTIONS):return false
		if next_ali.scene_port>=0 and (not str(data.location).ends_with("_room") or TOWN_IDS.get(str(data.location).trim_suffix("_room"),-1)!=next_ali.scene_port or data.get("seville_slot")!=next_ali.scene_slot):return false
		if not next_ali.scene.is_empty() and next_ali.scene_port<0 and data.location!="sea":return false
	elif next_ali.stage!=Ali.REPAIRS or not next_ali.scene.is_empty():return false
	var next_otto := Otto.new()
	if data.has("otto") and not next_otto.restore(data.otto): return false
	if saved_captain == "otto":
		if not data.has("otto") or data.get("ship") != (next_otto.stage >= Otto.PIER) or data.get("commissioned") != (next_otto.stage >= Otto.YARD): return false
	elif next_otto.stage != Otto.AUDIENCE or not next_otto.scene.is_empty() or next_otto.battle != null:
		return false
	var next_chart := Cartography.new(saved_captain in East.IDS)
	if not next_chart.restore(data.get("chart", {})): return false
	var next_campaign := Catalina.new()
	if data.has("campaign") and not next_campaign.restore(data.campaign):return false
	if saved_captain == "catalina":
		if not data.has("campaign") or data.get("ship") != (next_campaign.stage >= Catalina.BRIEFING) or data.get("commissioned") != data.get("ship"):return false
		if next_campaign.battle != null and data.location != "sea":return false
		if not next_campaign.scene.is_empty():
			if next_campaign.scene_port == -1 and data.location != "sea":return false
			if next_campaign.scene_port >= 0 and (not str(data.location).ends_with("_room") or TOWN_IDS.get(str(data.location).trim_suffix("_room"),-1) != next_campaign.scene_port or data.seville_slot != next_campaign.scene_slot):return false
	elif next_campaign.stage != Catalina.YARD or not next_campaign.scene.is_empty() or next_campaign.battle != null:return false
	var next_pietro := Pietro.new()
	if data.has("pietro") and not next_pietro.restore(data.pietro): return false
	if saved_captain == "pietro":
		if not data.has("pietro") or data.get("ship") != (next_pietro.stage >= Pietro.SPONSOR) or data.get("commissioned") != data.get("ship"): return false
	elif next_pietro.stage != Pietro.CREDITORS or not next_pietro.scene.is_empty(): return false
	var next_ernst := Ernst.new()
	if data.has("ernst") and not next_ernst.restore(data.ernst): return false
	if saved_captain == "ernst" and (not data.has("ernst") or not next_chart.trained): return false
	if saved_captain != "ernst" and (next_ernst.stage != Ernst.SEEK_MERCATOR or not next_ernst.scene.is_empty()): return false
	var version: Variant = data.get("version")
	if not (version is int or version is float) or (version != 1 and version != 2) or not data.get("location") is String:
		return false
	if not LOCATIONS.has(data.location) and str(data.location).trim_suffix("_room") not in FOREIGN_TOWNS:
		return false
	if not _whole_number(data.get("balance"), MAX_BALANCE):return false
	if not _whole_number(data.get("sea_days"), CalendarState.MAX_DAYS):return false
	for key in ["commissioned", "ship", "enrico", "tavern_gift", "second_church_visit", "departed"]:
		if not data.get(key) is bool: return false
	if data.get("church_gift") not in ["pending", "donated", "kept", "declined"] or not data.get("inventory") is Array:
		return false
	var items: Array[String] = []
	if not data.get("merchant_lesson_seen", false) is bool: return false
	if not data.get("yard_lesson_seen", false) is bool: return false
	var aliases: Variant = data.get("harbor_aliases", {})
	if not aliases is Dictionary: return false
	for key: Variant in aliases:
		if not key is String or not key.is_valid_int(): return false
		var id := int(key)
		if str(id) != key or id < 0 or id >= discoveries.PORTS.data.size() or not discoveries.PORTS.data[id].supply: return false
		if not aliases[key] is String or not _valid_harbor_alias(aliases[key]): return false
	if not data.get("trade_lesson_seen", false) is bool or not data.get("sailing_lesson_seen", false) is bool: return false
	var saved_farewell: Variant = data.get("farewell_page", -1)
	if not (saved_farewell is int or saved_farewell is float) or not _whole_number(saved_farewell + 1, FAREWELL_LINES.size()): return false
	if saved_farewell >= 0 and (saved_captain != "joao" or data.location != "inn" or data.tavern_gift or not data.commissioned): return false
	for item in data.inventory:
		if item == "银梳": item = "铂金梳"
		elif item == "银胸针": item = "铂金胸针"
		elif item == "金牌地图": item = Pietro.MEDAL_MAP
		elif item == "圣者之杖地图": item = Pietro.STAFF_MAP
		elif item == "黄金奖章": item = Pietro.MEDAL
		elif item == "赎罪券": item = "免罪符"
		if not item is String or (item not in ITEM_NAMES.values() and Outfitter.identify(item).is_empty()):
			return false
		# $2189C uses any empty slot. Different fleets can carry the same
		# clothing or jewellery, including the two Amazon fleets with #54.
		if item in items and Outfitter.identify(item).get("kind", -1) not in [Outfitter.CONSUMABLE_KIND,10,11]:
			return false
		items.append(item)
	if saved_captain == "joao" and data.commissioned == (data.location in INTRO):
		return false
	if saved_captain == "ernst":
		if (next_ernst.stage != Ernst.SEEK_MERCATOR) != data.ship or data.commissioned != data.ship: return false
		if not data.departed and str(data.location).trim_suffix("_room") != "port_33": return false
		if data.enrico or data.tavern_gift or data.second_church_visit or data.church_gift != "pending": return false
	var grant_paid:Variant=data.get("opening_grant_paid",false)
	if not grant_paid is bool:return false
	if grant_paid:
		match saved_captain:
			"otto":
				if next_otto.scene!="commission" or next_otto.page<25 or data.balance!=300:return false
			"ernst":
				if next_ernst.scene!="contract" or next_ernst.page<15 or data.balance!=Ernst.STARTING_GOLD:return false
			"pietro":
				if next_pietro.scene!="sponsor" or next_pietro.page<14:return false
			_:return false
	if not data.commissioned:
		if data.ship or data.enrico or data.tavern_gift:return false
		var can_have_property:bool = saved_captain=="catalina" and next_campaign.inherited_saber
		if not can_have_property and (not items.is_empty() or (data.balance!=0 and not grant_paid)):return false
	var next_finale := Finale.new()
	if data.has("finale") and not next_finale.restore(data.finale): return false
	var next_nagasaki := Nagasaki.new()
	if data.has("nagasaki") and not next_nagasaki.restore(data.nagasaki): return false
	var enrico_left := next_nagasaki.stage == Nagasaki.COMPLETE
	if enrico_left and data.enrico: return false
	if (data.second_church_visit and not (data.enrico or enrico_left)) or (data.church_gift != "pending" and not data.second_church_visit):
		return false
	var visited_mother: Variant = data.get("visited_mother",saved_captain=="joao" and data.tavern_gift and "银发饰" in items)
	if not visited_mother is bool or (visited_mother and (saved_captain!="joao" or not data.tavern_gift)): return false
	var saved_mother: Variant = data.get("mother_page", -1)
	if not (saved_mother is int or saved_mother is float) or not _whole_number(saved_mother + 1, MOTHER_LINES.size()): return false
	if saved_mother >= 0 and (saved_captain != "joao" or data.location != "home" or not data.tavern_gift or visited_mother): return false
	if data.departed and not (data.ship and (saved_captain != "joao" or data.enrico or enrico_left)):
		return false
	var saved_port := str(data.location).trim_suffix("_room")
	if (data.location == "sea" or (saved_captain == "joao" and saved_port in FOREIGN_TOWNS
			and data.location != "lisbon_room") or data.sea_days > 0) and not data.departed:
		return false
	var tick: Variant = data.get("seville_tick", 11)
	var slot: Variant = data.get("seville_slot", -1)
	if not _whole_number(tick, 47):
		return false
	if not (slot is int or slot is float) or not is_finite(float(slot)) or slot != int(slot):
		return false
	if data.location == "lisbon_room" and saved_captain == "joao" and not data.departed and slot != 4:
		return false
	if next_diplomacy.requested_asylum>=0:
		var pending_capital := 0 if data.location=="palace" else int(TOWN_IDS.get(saved_port,-1))
		var eastern_guild: bool = next_diplomacy.requested_asylum>=Court.MING and str(data.location).ends_with("_room") and int(slot)==6
		if (data.location!="palace" and (not str(data.location).ends_with("_room") or int(slot)!=5) and not eastern_guild) or Court.issuer_at(pending_capital)!=next_diplomacy.requested_asylum:
			return false
	if not next_otto.scene.is_empty():
		if next_otto.scene_port == -1:
			if data.location != "sea": return false
		elif not str(data.location).ends_with("_room") or TOWN_IDS.get(saved_port, -1) != next_otto.scene_port or int(slot) != next_otto.scene_slot:
			return false
	if next_otto.battle != null and data.location != "sea": return false
	if next_otto.duel != null and (TOWN_IDS.get(saved_port,-1)!=29 or not str(data.location).ends_with("_room") or int(slot)!=1):return false
	if not next_pietro.scene.is_empty() and (not str(data.location).ends_with("_room") or TOWN_IDS.get(saved_port,-1) != next_pietro.scene_port or int(slot) != next_pietro.scene_slot): return false
	if not next_ernst.scene.is_empty() and (not str(data.location).ends_with("_room") or TOWN_IDS.get(saved_port, -1) != next_ernst.scene_port or int(slot) != next_ernst.scene_slot): return false
	if str(data.location).ends_with("_room") and PORT_DOORS.has(saved_port):
		if not PORT_DOORS[saved_port].data.has(str(int(slot))): return false
	elif data.location == "seville_room":
		if slot < 0 or slot >= Seville.STEPS.size(): return false
	elif slot != -1:
		return false
	var holds: Variant = data.get("cargo", {})
	if not holds is Dictionary: return false
	var manifest := {}
	var total := 0
	var saved_fleet_class: Variant = data.get("fleet_class", "")
	if not saved_fleet_class is String: return false
	if saved_fleet_class.is_empty() and data.ship and saved_captain == "otto" and next_otto.stage >= Otto.LAUNCH:
		saved_fleet_class = "bacchus"
	if (not saved_fleet_class.is_empty() and FleetYard.Shipyard.campaign_model(saved_fleet_class).is_empty()
			and not FleetYard.LEGACY_CLASSES.has(saved_fleet_class) and not FleetYard.STARTER_CLASSES.has(saved_fleet_class)): return false
	var fittings: Variant = _restore_yard_fittings(data.get("fleet_yard_fittings", {}))
	if fittings == null: return false
	for ship_fittings:Dictionary in fittings.values():
		var assigned: Array = ship_fittings.get("officers", {}).values()
		if East.MEIHUA.id in assigned and (not data.ship or not next_east.meihua_aboard(saved_captain)):
			return false
		if East.NAVIGATOR.id in assigned and (saved_captain!="ming" or next_east.step<11):
			return false
	var saved_fleet_spec := _with_flagship_layout(FleetYard.flagship(saved_fleet_class, saved_captain), fittings)
	var hold_max := int(saved_fleet_spec.get("hold",HOLD_SPACE))
	var cargo_capacity := LEGACY_CARGO_SPACE if version == 1 else hold_max
	for id: Variant in holds:
		var units: Variant = holds[id]
		if not id is String or not id.is_valid_int() or str(id.to_int()) != id or id.to_int() < 0 or id.to_int() >= MARKET_DATA.data.names.size():
			return false
		if not _whole_number(units, cargo_capacity) or units == 0:
			return false
		total += int(units)
		if total > cargo_capacity or not data.ship: return false
		manifest[id] = int(units)
	var legacy_supply := STARTING_SUPPLY * SUPPLY_SCALE if data.ship else 0
	var saved_water: Variant = legacy_supply if version == 1 else data.get("water_tenths")
	var saved_food: Variant = legacy_supply if version == 1 else data.get("food_tenths")
	var saved_materials: Variant = data.get("materials_tenths", 0)
	var supply_capacity := hold_max * SUPPLY_SCALE + SUPPLY_SCALE - 1 if data.ship else 0
	if not _whole_number(saved_water, supply_capacity) or not _whole_number(saved_food, supply_capacity):
		return false
	if not _whole_number(saved_materials, supply_capacity) or int(saved_materials) % SUPPLY_SCALE != 0:
		return false
	if total + floori(float(saved_water) / SUPPLY_SCALE) + floori(float(saved_food) / SUPPLY_SCALE) + floori(float(saved_materials) / SUPPLY_SCALE) > hold_max:
		return false
	var saved_distance: Variant = 0.0 if version == 1 else data.get("sea_distance")
	if not (saved_distance is int or saved_distance is float) or not is_finite(float(saved_distance)):
		return false
	if saved_distance < 0.0 or saved_distance >= DISTANCE_PER_CLOCK_TICK or (saved_distance != 0.0 and not data.departed):
		return false
	var legacy_sailors := STARTING_SAILORS if data.ship else 0
	var saved_sailors: Variant = data.get("sailors", legacy_sailors) if version == 2 else legacy_sailors
	var saved_shortage: Variant = data.get("shortage_progress", 0) if version == 2 else 0
	var morale: Variant = data.get("crew_morale", {})
	if not morale is Dictionary or morale.size() > 10: return false
	for id in morale:
		# In-memory departure snapshots can contain StringName keys from dot access.
		if not (id is String or id is StringName) or not _whole_number(morale[id], 100): return false
	var saved_loss: Variant = data.get("voyage_lost", false) if version == 2 else false
	var saved_fleet_defeat: Variant = data.get("fleet_defeated", false)
	var crew_capacity := int(saved_fleet_spec.crew)
	if not _whole_number(saved_sailors, crew_capacity if data.ship else 0) or not _whole_number(saved_shortage, MAX_SHORTAGE_PROGRESS) or not saved_loss is bool or not saved_fleet_defeat is bool:
		return false
	if not data.departed and saved_shortage != 0:
		return false
	var storm_loss: bool = saved_loss and next_weather.hull_wear > 0 and data.get("fleet_hull", -1) == 0
	var promoted_in_port: bool = data.location != "sea" and fittings.get("flagship", {}).has("hull_max")
	if data.ship and saved_sailors == 0 and not promoted_in_port and not (saved_captain=="ali" and not data.departed) and not saved_fleet_defeat and not storm_loss and not (saved_loss and (next_health.scurvy or morale.get("flagship", 100) < 20)) and (data.location != "sea" or saved_shortage < SHORTAGE_GRACE):
		return false
	if saved_loss and (saved_sailors != 0 or data.location != "sea"):
		return false
	if data.has("continuous_sea_days") != data.has("stowaway_step"):
		return false
	var departure_day: Variant = data.get("departure_day", data.sea_days)
	if not _whole_number(departure_day, int(data.sea_days)): return false
	var saved_streak: Variant = data.get("continuous_sea_days", 0)
	var saved_stowaway: Variant = data.get("stowaway_step", STOWAWAY_NOT_STARTED)
	if not _whole_number(saved_streak, STOWAWAY_TRIGGER_DAYS) or saved_streak > data.sea_days:
		return false
	if not (saved_stowaway is int or saved_stowaway is float) or not _whole_number(saved_stowaway - STOWAWAY_JOINED, STOWAWAY_LINES.size() - STOWAWAY_JOINED - 1):
		return false
	if (saved_streak > 0 and data.location != "sea") or (saved_stowaway != STOWAWAY_NOT_STARTED and not data.departed):
		return false
	if saved_stowaway != STOWAWAY_NOT_STARTED and data.sea_days < STOWAWAY_TRIGGER_DAYS:
		return false
	if saved_stowaway >= 0:
		if saved_streak != STOWAWAY_TRIGGER_DAYS or saved_sailors == 0 or tick != 0 or saved_distance != 0.0:
			return false
	elif saved_streak == STOWAWAY_TRIGGER_DAYS or (saved_stowaway == STOWAWAY_JOINED and saved_streak != 0):
		return false
	var elapsed_at_sea := maxi(0, int(data.sea_days) - 1)
	var has_bank := data.has("bank_elapsed_days")
	if data.has("bank_hundreds") != has_bank or data.has("bank_coins") != has_bank:
		return false
	var bank_days: Variant = data.get("bank_elapsed_days", elapsed_at_sea)
	var bank_hundreds: Variant = data.get("bank_hundreds", 0)
	var bank_coins: Variant = data.get("bank_coins", 0)
	if not _whole_number(bank_days, CalendarState.MAX_DAYS) or bank_days < elapsed_at_sea:
		return false
	var next_realm := MerchantRealm.new()
	if not next_realm.restore(data.get("merchant_realm",{}),int(bank_days)): return false
	var next_canals := CanalProjects.new()
	if not next_canals.restore(data.get("canals", {}), int(bank_days)): return false
	var next_board:=MerchantBoard.new()
	next_board.roll_presidents(int(saved_treasure_seed))
	next_board.bind_market(next_economy,next_rates)
	if not next_board.restore(data.get("merchant_board",{}),int(bank_days),_bank_month_index(int(bank_days)),next_canals):return false
	for flag in next_board.state.overseas_standing:
		var nation := Court.COUNTRY_FLAGS.find(flag)
		next_diplomacy.adjust_merchant_standing(nation,int(next_board.state.overseas_standing[flag])-Diplomacy.INITIAL_STANDING)
	next_board.state.overseas_standing.clear()
	var realm_issuer:=int(next_diplomacy.allegiance if next_diplomacy.allegiance>=0 else CAPTAIN_NATIONS.get(saved_captain,0))
	if saved_captain == "urano" and next_east.step >= 6 and next_diplomacy.allegiance < 0:
		realm_issuer = Court.STATELESS
		if not MerchantRealm.Fronts.valid(next_realm.state.contract,next_board,realm_issuer):
			if not MerchantRealm.Fronts.valid(next_realm.state.contract,next_board,Court.JAPAN): return false
	elif not MerchantRealm.Fronts.valid(next_realm.state.contract,next_board,realm_issuer): return false
	if next_realm.state.charter_day>=0 and (not next_board.active() or next_realm.state.charter_day<next_board.state.start):return false
	if next_board.state.jobs.any(func(j):return j.has("carrier")) and next_realm.state.charter_day<0:return false
	if next_board.state.hires.size()+next_recruits.count()>RecruitRoster.MAX_OFFICERS:return false
	var sequence: Variant = data.get("visit_sequence", 0)
	var saved_daily_visits: Variant = data.get("daily_visits", {})
	if not _whole_number(sequence, MAX_BALANCE) or not saved_daily_visits is Dictionary:
		return false
	var next_daily_visits := {}
	for place: Variant in saved_daily_visits:
		if not place is String or not _whole_number(saved_daily_visits[place], MAX_BALANCE):
			return false
		next_daily_visits[place] = int(saved_daily_visits[place])
	var saved_visit: Variant = _read_facility_visit(data.get("active_visit", {}), int(sequence),
		str(data.location), int(slot), int(bank_days))
	if saved_visit == null:
		return false
	if not (bank_hundreds is int or bank_hundreds is float) or not _whole_number(bank_hundreds + 10000, floori(BANK_ACCOUNT_CAP / 100.0) + 10000):
		return false
	if not _whole_number(bank_coins, 100) or (bank_coins == 100 and bank_hundreds >= -1):
		return false
	var opening_debt := -10 if saved_captain == "pietro" and next_pietro.stage == Pietro.CAMILO else 0
	if int(bank_hundreds) * 100 + int(bank_coins) > BANK_ACCOUNT_CAP or (not data.commissioned and (bank_hundreds != opening_debt or bank_coins != 0 or bank_days != 0)):
		return false
	var contract: Variant = data.get("collector_contract", false)
	if not contract is bool or (contract and not data.departed): return false
	var saved_collector: Variant = data.get("collector_port", 27 if contract else -1)
	if not (saved_collector == -1 or _whole_number(saved_collector, 34)): return false
	var collector_id := int(saved_collector)
	if collector_id not in [-1,0,9,18,27,34] or (contract and collector_id == -1) or (collector_id == 0 and saved_captain != "pietro"): return false
	var ledger := preload("res://adventure_fame.gd").new()
	ledger.japan_unlocked = next_nagasaki.is_japan_unlocked() or (saved_captain in ["ming","urano","pietro","catalina","otto","ali"]) or (saved_captain == "ernst" and next_ernst.stage >= Ernst.VISIT_ZIPANG)
	ledger.changan_locked = saved_captain == "ernst" and next_ernst.stage < Ernst.FIND_HOME
	var saved_discoveries: Variant = data.get("discovered_ports", [])
	if not next_layout.is_empty():
		if saved_discoveries is Array:
			saved_discoveries = {"sightings": saved_discoveries}
		if not saved_discoveries is Dictionary: return false
		var profile: Variant = saved_discoveries.get("layout", "")
		if profile != "" and profile != saved_captain: return false
		saved_discoveries = saved_discoveries.merged({"layout": saved_captain}, true)
	ledger.overseas_enabled=next_board.active()
	if not next_board.active():
		if int(TOWN_IDS.get(str(data.location).trim_suffix("_room"),-1))>=130:return false
		if int(next_guild_jobs.job.get("board",-1))>=130:return false
	if not ledger.restore_state(saved_discoveries,next_layout.get("active",PackedByteArray())): return false
	if pilot.destination_site>=0:
		var place:Dictionary=ledger.village_data(pilot.destination_site)
		if place.is_empty() or ledger.site_locked(place) or not ledger.has_sighted(pilot.destination_site):return false
	if next_court.commission.has("finding_id") and not ledger.has_finding(int(next_court.commission.finding_id)): return false
	if ledger.village_id >= 0 and (data.location != "sea" or saved_loss or saved_stowaway >= 0): return false
	var attr: Array = SHORE_RECORDS.data[saved_captain].attributes
	if not _whole_number(data.get("raid_food",0),60) or (data.get("raid_food",0)>0 and ledger.village_id<0):return false
	var luck_base := 100 if data.church_gift == "donated" else int(attr[7])
	if not data.get("shared_finding_today", false) is bool: return false
	var saved_affection: Variant = data.get("host_affection", {})
	if not saved_affection is Dictionary: return false
	for key: Variant in saved_affection:
		if not key is String or not _whole_number(saved_affection[key], 100): return false
		if not TAVERN_HOSTS.data.any(func(host): return str(int(host.port)) == key and (int(host.flags) & 72) == 8): return false
	var saved_forecast: Variant = data.get("pending_forecast","")
	if saved_forecast not in ["","warning","calm_warning","fog_warning"]: return false
	if not saved_forecast.is_empty() and data.location != "sea": return false
	var saved_devotion: Variant = data.get("devotion_luck",-1)
	if not (saved_devotion is int or saved_devotion is float) or not _whole_number(saved_devotion + 1,101): return false
	if not data.get("prayed_this_visit",false) is bool: return false
	if saved_devotion >= 0: luck_base = int(saved_devotion)
	if not _whole_number(data.get("raid_charm_loss",0),maxi(0,int(attr[6])-50)) or not _whole_number(data.get("raid_luck_loss",0),luck_base):return false
	var saved_dock: Variant = data.get("dock_cell", [])
	if not saved_dock is Array: return false
	if not saved_dock.is_empty():
		if saved_dock.size()==5 and (not _whole_number(saved_dock[3],59) or not _whole_number(saved_dock[4],59)):return false
		if saved_dock.size() not in [3,5] or not _whole_number(saved_dock[0], discoveries.PORTS.data.size()-1): return false
		if not _whole_number(saved_dock[1],2159) or not _whole_number(saved_dock[2],1079): return false
		var quay: Dictionary = discoveries.PORTS.data[int(saved_dock[0])]
		if absf(saved_dock[1] - quay.x) > 2 or absf(saved_dock[2] - quay.y) > 2: return false
	var pier_id: Variant = data.get("regional_id", -1)
	if not (pier_id is int or pier_id is float) or pier_id != int(pier_id): return false
	if data.location == "regional_pier":
		if int(pier_id)>=130 and not next_board.active():return false
		if not REGIONAL_PIERS.has(int(pier_id)) or not data.departed: return false
	elif pier_id != -1: return false
	var armed: Variant = data.get("identity_armed", false)
	var seen: Variant = data.get("tavern_seen", false)
	var lead_seen: Variant = data.get("shipyard_lead_seen", false)
	if not lead_seen is bool or (lead_seen and seen != true): return false
	var page: Variant = data.get("tavern_page", -1)
	if not armed is bool or not seen is bool or not (page is int or page is float): return false
	if not _whole_number(page + 1, MISSING_LINES.size()): return false
	if armed and (saved_stowaway != STOWAWAY_JOINED or ledger.total() + next_chart.fame + next_guild_jobs.adventure_bonus < 2000): return false
	if (seen or page >= 0) and not armed: return false
	if page >= 0 and (seen or data.location not in ["bordeaux_room","madeira_room"] or slot != 1 or tick < 16 or tick > 35): return false
	var next_crown := Crown.new()
	if not next_crown.restore(data.get("crown", {}), next_crown.room_key(data.location, int(slot)), seen): return false
	var weapon: Variant = data.get("equipped_weapon", "")
	if not weapon is String or (weapon != "" and (weapon not in items or not Outfitter.is_weapon(Outfitter.identify(weapon)))): return false
	var armor: Variant = data.get("equipped_armor", "")
	if not armor is String or (armor != "" and (armor not in items or not Outfitter.is_armor(Outfitter.identify(armor)))): return false
	if data.location == "palace" and not data.ship and next_crown.stage not in [2,3] and next_nagasaki.stage != Nagasaki.TO_NAGASAKI: return false
	var next_pursuit := Pursuit.new()
	if data.has("pursuit"):
		if not next_pursuit.restore(data.pursuit): return false
		if next_pursuit.stage > 0 and next_crown.stage != 6: return false
		if next_pursuit.stage >= 2 and ledger.total() + next_chart.fame + next_guild_jobs.adventure_bonus + 1000 < Pursuit.FAME_REQUIRED: return false
		if next_pursuit.is_sea_scene():
			if data.location != "sea" or ledger.village_id >= 0 or saved_loss: return false
		elif not next_pursuit.scene.is_empty():
			var in_foreign_room := str(data.location).ends_with("_room")
			var current_port := saved_port if in_foreign_room else "lisbon"
			var current_slot := int(slot) if in_foreign_room else int(LISBON_SLOTS.get(data.location, -1))
			if next_pursuit.rumor_port != current_port or current_slot < 0: return false
			if next_pursuit.scene.ends_with("rumor") and current_slot != Pursuit.TAVERN: return false
			if (next_pursuit.scene.ends_with("reunion") or next_pursuit.scene == "third_pier") != (current_slot == Pursuit.PIER): return false
	elif data.location in ["sea","regional_pier"] or data.location in FOREIGN_TOWNS or data.location.ends_with("_room"):
		next_pursuit.depart(next_crown.stage == 6)
	var prize: Variant = data.get("prize_ship_name", "")
	if not prize is String or prize.length() > 24 or prize != prize.strip_edges(): return false
	if not prize.is_empty() and next_pursuit.stage != 14 and next_pursuit.scene != "catalina_aftermath" and not (next_pursuit.scene == "catalina_win" and next_pursuit.page == Pursuit.LINES.catalina_win.size() - 1): return false
	if next_pursuit.stage == 15 and data.location != "sea": return false
	var next_massawa := Massawa.new()
	if data.has("massawa") and not next_massawa.restore(data.massawa): return false
	# Old saves retain Massawa's completed waves, but no counter for optional fights.
	var previous_waves := next_massawa.battles_completed if saved_captain == "joao" else 0
	var saved_battle_sequence: Variant = data.get("battle_sequence", previous_waves)
	if not _whole_number(saved_battle_sequence, CalendarState.MAX_SEQUENCE): return false
	if next_pursuit.stage != 14 and (next_massawa.stage != Massawa.AL_REQUEST or not next_massawa.scene.is_empty()): return false
	if next_massawa.is_sea_scene() and (data.location != "sea" or ledger.village_id >= 0 or saved_stowaway >= 0 or saved_loss): return false
	if not next_massawa.is_sea_scene() and data.location == "sea" and not next_massawa.scene.is_empty(): return false
	if ("王家宝冠" in items) != (next_massawa.stage in [Massawa.FAREWELL,Massawa.COMPLETE]): return false
	if saved_captain != "pietro" and ("圣者之杖" in items) != (next_massawa.stage == Massawa.CORONATION): return false
	if next_massawa.stage != Massawa.COMPLETE and (next_nagasaki.stage != Nagasaki.WAITING or not next_nagasaki.scene.is_empty()): return false
	if (saved_port in ["nagasaki","sakai"] or pier_id in [98,99]) and not ledger.japan_unlocked: return false
	if (saved_port == "port_97" or pier_id == 97) and ledger.changan_locked: return false
	if not next_nagasaki.scene.is_empty():
		var scene_port := int(TOWN_IDS.get(saved_port, 0))
		var scene_slot := int(slot) if str(data.location).ends_with("_room") else int(LISBON_SLOTS.get(data.location,-1))
		if scene_port != next_nagasaki.scene_port or scene_slot != next_nagasaki.scene_slot: return false
	var captain: Variant = data.get("prize_captain", "")
	if captain not in ["","rocco","enrico"] or (captain != "" and prize.is_empty()) or (captain == "enrico" and not data.enrico): return false
	if next_nagasaki.stage != Nagasaki.COMPLETE and (next_finale.stage != Finale.WAITING or not next_finale.scene.is_empty()): return false
	if next_finale.is_sea_scene():
		if data.location != "sea" or ledger.village_id >= 0 or saved_loss or saved_stowaway >= 0: return false
	elif not next_finale.scene.is_empty() or next_finale.is_duel():
		var town := int(TOWN_IDS.get(saved_port, 0))
		var room := int(slot) if str(data.location).ends_with("_room") else int(LISBON_SLOTS.get(data.location, -1))
		if next_finale.is_duel():
			if town != next_finale.south_port or room != Finale.TAVERN: return false
		elif next_finale.scene_port != town or next_finale.scene_slot != room: return false
	var stored_battle: Variant = data.get("naval", {})
	if not stored_battle is Dictionary: return false
	var next_contacts := FleetContacts.new(FleetCatalog.voyages(), next_recruits, next_economy)
	var contacts_state: Variant = data.get("fleet_contacts", {})
	if not contacts_state is Dictionary or not next_contacts.restore_state(contacts_state): return false
	var stored_fleet: Variant = data.get("fleet_battle", {})
	var saved_fleet_hull: Variant = data.get("fleet_hull", -1)
	var saved_fleet_ammo: Variant = data.get("fleet_ammo", -1)
	var saved_fleet_guns: Variant = data.get("fleet_guns", -1)
	var saved_earned_fame: Variant = data.get("earned_piracy_fame", 0)
	var saved_fleet_prizes: Variant = data.get("fleet_prizes", [])
	var next_fleet_yard := FleetYard.Shipyard.new()
	if not next_fleet_yard.restore_campaign_contracts(data.get("fleet_yard_contracts", {})): return false
	var yard_material: Variant = data.get("fleet_yard_material", "teak")
	if not yard_material is String or not FleetYard.Shipyard.CAMPAIGN_MATERIALS.has(yard_material) or yard_material == "ironclad": return false
	next_fleet_yard.campaign_material = yard_material
	var legacy_yard_seed := hash([saved_captain, int(data.get("bank_elapsed_days", 0))]) & 0xffffffff
	var saved_yard_stock: Variant = data.get("used_yard_stock", {"seed": legacy_yard_seed, "stock": []})
	if not next_fleet_yard.restore_used_yards(saved_yard_stock): return false
	var sold_lots: Variant = data.get("used_yard_sold", {})
	if not sold_lots is Dictionary or sold_lots.size() > 500:
		return false
	var deferred_sold_lots := {}
	for lot: Variant in sold_lots:
		if not lot is String or lot.get_slice_count("-") != 2 or sold_lots[lot] != true:
			return false
		var lot_port := int(lot.get_slice("-", 0))
		var lot_index := int(lot.get_slice("-", 1))
		if lot != "%d-%d" % [lot_port, lot_index] or lot_port < 0 or (lot_port >= 100 and (lot_port<130 or lot_port>=146)) or lot_index < 0 or lot_index >= 5:
			return false
		if next_fleet_yard.has_used_yard(lot_port):
			next_fleet_yard.remove_used_lot(lot_port, lot_index)
		else:
			deferred_sold_lots[lot] = true
	if not (saved_fleet_hull == -1 or _whole_number(saved_fleet_hull, int(saved_fleet_spec.hull))): return false
	if not (saved_fleet_guns == -1 or _whole_number(saved_fleet_guns, int(saved_fleet_spec.guns))): return false
	# Old saves did not charge hold space for an existing stock of rounds.
	if not (saved_fleet_ammo == -1 or _whole_number(saved_fleet_ammo, hold_max)): return false
	if not _whole_number(saved_earned_fame, NavalBattle.MAX_PIRACY_FAME) or not stored_fleet is Dictionary: return false
	if not saved_fleet_prizes is Array or saved_fleet_prizes.size() >= NavalBattle.FLEET_LIMIT: return false
	if saved_fleet_defeat and (data.location != "sea" or not data.departed or saved_loss or not stored_fleet.is_empty()): return false
	if saved_fleet_hull == 0 and not (saved_fleet_defeat or storm_loss): return false
	if not data.ship and (saved_fleet_hull != -1 or saved_earned_fame != 0): return false
	var pact:Dictionary=MerchantBoard.Showdown.mark(next_board)
	if not pact.is_empty():
		if not data.ship or trade_convoys.resident_target(next_board,pact.port)<0:return false
		if not next_contacts.active_id().is_empty():return false
		if pact.fighting:
			if data.location!="sea" or not MerchantBoard.Showdown.matches(next_board,stored_fleet):return false
		elif data.location=="sea" or not stored_fleet.is_empty():return false
		elif (int(data.get("regional_id",-1)) if data.location=="regional_pier" else int(TOWN_IDS.get(str(data.location).trim_suffix("_room"),0)))!=pact.port:return false
	elif not next_board.state.engagement.is_empty():
		var issuer := realm_issuer
		var pirate: bool = next_diplomacy.pirate_flag or (saved_captain=="catalina" and next_diplomacy.allegiance<0)
		var licensed: bool = Court._nation_valid(issuer) and not pirate and Outfitter.permit(issuer,false).get("name","") in items
		var saved_fleet_flag := Diplomacy.PIRATE_FLAG if next_diplomacy.pirate_flag or (
			saved_captain == "catalina" and data.ship and next_diplomacy.allegiance < 0) else issuer
		if not next_contacts.active_id().is_empty() or not Raids.matches(next_board, stored_fleet, next_realm, next_diplomacy, issuer, licensed, saved_fleet_flag):
			return false
	elif stored_fleet.is_empty() != next_contacts.active_id().is_empty(): return false
	var next_fleet: NavalBattle
	var prizes: Array[Dictionary] = []
	var reserved_ids: Dictionary = fittings.duplicate()
	for captured: Variant in saved_fleet_prizes:
		var owned := NavalBattle.restore_captured_ship(captured)
		if owned.is_empty() or owned.id == "flagship": return false
		if not _whole_number(captured.get("staff", 0), owned.crew_max): return false
		if not _whole_number(captured.get("hull_wear", 0), 10000 - int(owned.hull_max)): return false
		reserved_ids[captured.id] = true
		FleetCatalog.restore_prize_type(owned)
		_set_escort_crew(owned, int(captured.get("staff", 0)))
		prizes.append(owned)
	var seen_ids := {}
	for owned: Dictionary in prizes:
		if seen_ids.has(owned.id):
			# Older captures could share an ID. Keyed fittings and active battles cannot disambiguate them.
			if fittings.has(owned.id) or not stored_fleet.is_empty() or not stored_battle.is_empty() or next_otto.battle != null or next_campaign.battle != null:
				return false
			owned.id = _unused_vessel_id(owned.id, reserved_ids)
			reserved_ids[owned.id] = true
		seen_ids[owned.id] = true
	var next_moorings: Variant = _restore_moored_ships(data.get("moored_ships", {}), seen_ids)
	if next_moorings == null or (not data.ship and not next_moorings.is_empty()):
		return false
	# Older saves can retain fittings and officer posts after an escort leaves the fleet.
	for vessel_id: String in fittings.keys():
		if vessel_id != "flagship" and not seen_ids.has(vessel_id):
			fittings.erase(vessel_id)
	var all_ids := seen_ids.duplicate()
	var saved_berth: Variant = data.get("flagship_berth", {})
	if not saved_berth is Dictionary: return false
	var next_berth := {}
	if not saved_berth.is_empty():
		if not data.ship or not saved_berth.get("id") is String or not _whole_number(saved_berth.get("movement"), 3):
			return false
		var flag_id: String = saved_berth.id
		if flag_id.is_empty() or flag_id == "flagship" or saved_berth.movement < 1 or seen_ids.has(flag_id):
			return false
		next_berth = {"id":flag_id, "movement":int(saved_berth.movement)}
		all_ids[flag_id] = true
	for dock: Array in next_moorings.values():
		for moored: Dictionary in dock:
			if all_ids.has(moored.id): return false
			all_ids[moored.id] = true
	var next_trade_convoys := preload("res://trade_convoys.gd").new()
	if not next_trade_convoys.restore(data.get("trade_convoys", {}), all_ids, fittings,
			func(who):return next_recruits.is_hired(who) or next_board.state.hires.has(who) or next_board.is_resident_chief(who), _restore_yard_fittings, _convoy_free_hold, next_board.active(),next_canals,int(bank_days)):
		return false
	if not next_trade_convoys.valid_charters(next_board):return false
	if not data.ship and not next_trade_convoys.vessel_ids().is_empty():
		return false
	var next_crossing:=Isthmus.new()
	all_ids.merge(next_trade_convoys.vessel_ids())
	if not next_crossing.decode(self,data.get("isthmus",{}),all_ids):return false
	if next_crossing.hired() and (saved_captain!="urano" or next_east.step<12 or not data.departed or not data.ship \
			or saved_fleet_class!=Isthmus.HULL or fittings.get("flagship",{}).get("name","")!=Isthmus.NAME):
		return false
	if saved_captain == "ming":
		var delivered_copies := MingTreasure.fleet_copies(saved_fleet_class, prizes, next_moorings, next_trade_convoys.snapshot())
		var treasure_orders: int = next_fleet_yard.save_campaign_contracts().values().filter(
			func(order: Dictionary) -> bool: return order.id == MingTreasure.HULL).size()
		if delivered_copies + treasure_orders > 1 or (treasure_orders > 0 and next_treasure_delivery):
			return false
		next_treasure_delivery = next_treasure_delivery or delivered_copies > 0
	if not stored_fleet.is_empty():
		if data.location != "sea" or saved_loss or saved_stowaway >= 0 or ledger.village_id >= 0 or not data.ship: return false
		if next_otto.battle != null or not next_otto.scene.is_empty(): return false
		if next_finale.is_sea_scene() or next_massawa.is_sea_scene() or next_pursuit.is_sea_scene(): return false
		next_fleet = NavalBattle.new()
		if not next_fleet.restore_state(stored_fleet) or stored_fleet.get("settlement_claimed", false): return false
		var fleet_state := next_fleet.snapshot()
		if not fleet_state.fleet_mode or int(fleet_state.player.crew) > int(saved_sailors): return false
		if int(fleet_state.get("battlefield", {}).get("allied_count", 0)) > 0:
			var owned: Array[String] = []
			for ship: Dictionary in prizes:
				if int(ship.get("staff", 0)) > 0:
					owned.append(ship.id)
			# The reserve squadron is carried only by the tactical save.
			var enlisted: Array[String] = []
			for vessel: Dictionary in fleet_state.player_fleet.slice(1):
				if not vessel.get("allied", false):
					enlisted.append(vessel.id)
			if fleet_state.player.id != "flagship" or enlisted != owned:
				return false
	var next_battle: NavalBattle
	if next_finale.is_battle() and next_finale.encounter_group == -1:
		next_battle = _martinez_battle(int(saved_sailors), str(weapon), int(Outfitter.identify(armor).get("detail", 0)))
		if not stored_battle.is_empty():
			if not next_battle.restore_state(stored_battle): return false
			var tactical := next_battle.snapshot()
			if not str(tactical.result).is_empty() or int(tactical.player.crew) > int(saved_sailors): return false
	elif not stored_battle.is_empty(): return false
	naval = next_battle
	fleet_battle = next_fleet
	fleet_contacts = next_contacts
	battle_sequence = int(saved_battle_sequence)
	recruit_roster = next_recruits
	trade_convoys = next_trade_convoys
	voyage_experience = next_experience
	if data.location != "sea": next_weather.enter_port()
	sailing_weather = next_weather
	weather_notice = ""
	_excavated_royal = next_excavated
	treasure_seed = int(saved_treasure_seed)
	_facility_word = int(data.get("facility_word",-1))
	_treasure_rows.assign(next_layout.get("charts",[]))
	sea_health = next_health
	sea_item_notice = ""
	camp_cell = next_camp
	camp_spring = shore[2]
	fleet_defeated = saved_fleet_defeat
	fleet_prizes = prizes
	moored_ships = next_moorings
	_fleet_hull = int(saved_fleet_hull)
	_fleet_ammo = int(saved_fleet_ammo)
	_fleet_class = saved_fleet_class
	_fleet_guns = int(saved_fleet_guns)
	_fleet_yard = next_fleet_yard
	merchant_board=next_board
	merchant_board.longwind=saved_captain=="ming"
	canal_projects = next_canals
	merchant_realm=next_realm
	regional_mode=int(mode)
	_regional_hunt_paid=data.get("regional_hunt_paid",false)
	_used_yard_sold = deferred_sold_lots
	_yard_fittings = fittings
	_flagship_berth = next_berth
	last_recruit_feedback = {}
	last_receipt = ""
	_earned_piracy_fame = int(saved_earned_fame)
	captain_id = str(saved_captain)
	notes=pilot
	east = next_east
	isthmus=next_crossing
	ming_treasure_delivered = next_treasure_delivery
	otto = next_otto
	economy=next_economy
	court=next_court
	diplomacy=next_diplomacy
	guild_jobs=next_guild_jobs
	market_rates=next_rates
	merchant_board.bind_market(economy,market_rates)
	ali=next_ali
	campaign = next_campaign
	pietro = next_pietro
	collector_port = int(saved_collector)
	ernst = next_ernst
	chart = next_chart
	finale = next_finale
	# Retain old saves with a name only. New saves derive both fields from the actual ship.
	prize_captain = captain if _first_royal().is_empty() else ""
	nagasaki = next_nagasaki
	massawa = next_massawa
	prize_ship_name = prize if _first_royal().is_empty() else ""
	pursuit = next_pursuit
	equipped_weapon = weapon
	equipped_armor = armor
	crown = next_crown
	discoveries = ledger
	raid_food = int(data.get("raid_food",0))
	raid_charm_loss = int(data.get("raid_charm_loss",0))
	raid_luck_loss = int(data.get("raid_luck_loss",0))
	_host_conversation_port = -1
	_reset_tavern_service()
	_choosing_fortune_partner = false
	_shared_finding_today = data.get("shared_finding_today", false)
	host_affection = saved_affection.duplicate()
	pending_forecast = saved_forecast
	devotion_luck = int(saved_devotion)
	prayed_this_visit = data.get("prayed_this_visit",false)
	dock_cell = saved_dock.duplicate()
	regional_id = int(pier_id)
	identity_armed = armed
	tavern_seen = seen
	shipyard_lead_seen = lead_seen
	tavern_page = int(page)
	collector_contract = contract
	_bank_hundreds = int(bank_hundreds)
	_bank_coins = int(bank_coins)
	_bank_elapsed_days = int(bank_days)
	cargo = manifest
	_water_tenths = int(saved_water)
	_food_tenths = int(saved_food)
	_materials_tenths = int(saved_materials)
	_sailors = int(saved_sailors)
	_shortage_progress = int(saved_shortage)
	crew_morale = morale.duplicate()
	_voyage_lost = saved_loss
	seville_tick = int(tick)
	seville_slot = int(slot)
	location = data.location
	_opening_grant_paid=grant_paid
	balance = int(data.balance)
	inventory = items
	_commissioned = data.commissioned
	if saved_captain=="otto" and _commissioned and not has_privateer_permit(3) and inventory.size()<Outfitter.PACK_LIMIT:
		inventory.append(Outfitter.item(32).name)
	_ship = data.ship
	_enrico = data.enrico
	_tavern_gift = data.tavern_gift
	farewell_page = int(saved_farewell)
	_visited_mother = visited_mother
	mother_page = int(saved_mother)
	_church_gift = data.church_gift
	_second_church_visit = data.second_church_visit
	_departed = data.departed
	trade_lesson_seen = data.get("trade_lesson_seen", _departed)
	harbor_aliases = aliases.duplicate()
	sailing_lesson_seen = data.get("sailing_lesson_seen", false)
	yard_lesson_seen = data.get("yard_lesson_seen", false)
	merchant_lesson_seen = data.get("merchant_lesson_seen", false)
	_visit_sequence = int(sequence)
	# Before R33 an unfinished eastern oath was saved in the guild. Only
	# migrate that visit, leaving trade, other guild work and elapsed time alone.
	if seville_slot == 6 and next_diplomacy.requested_asylum >= Court.MING:
		seville_slot = 5
		if not saved_visit.is_empty():
			saved_visit.slot = 5
			var gate: Vector2i = facility_steps()[5]
			saved_visit.return_cell = gate
			saved_visit.greeting = {}
	_active_visit = saved_visit
	market_trade_blocked = false
	sea_ration_percent = {"food": 100.0, "water": 100.0}
	daily_visits = next_daily_visits
	door_denied_notice = ""
	last_receipt = ""
	facility_return_cell = NO_DOOR_CELL
	_denied_facility_slot = -1
	var legacy_slot := _room_slot(location, seville_slot)
	if not data.has("active_visit") and legacy_slot >= 0:
		var legacy_street := foreign_port() if location.ends_with("_room") else "square"
		_begin_facility_visit(legacy_slot, legacy_street, 0)
	_departure_confirmation = confirm_sail and _ready_to_depart()
	_sea_days = int(data.sea_days)
	_sea_distance = float(saved_distance)
	_departure_day = int(departure_day)
	_continuous_sea_days = int(saved_streak)
	_stowaway_step = int(saved_stowaway)
	_loaded_sale_vessel = ""
	var sale: Variant = data.get("loaded_sale_vessel", "")
	_flagship_successor = ""
	var successor: Variant = data.get("flagship_successor", "")
	if successor is String and not successor.is_empty() and _at_fleet_shipyard() and fleet_prizes.any(func(ship): return ship.id == successor):
		_flagship_successor = successor
	if sale is String and not sale.is_empty() and _at_fleet_shipyard() and fleet_prizes.any(func(ship): return ship.id == sale):
		_loaded_sale_vessel = sale
	if paid_visit == "partner" and _open_facility_slot() == 11:
		_choosing_fortune_partner = not fortune_partners().is_empty()
	elif paid_visit == "host" and _open_facility_slot() == 1 and not local_host().is_empty():
		_host_conversation_port = current_port_id()
	if japan_warrant() and (diplomacy.allegiance == Court.JAPAN or court.invitation == Court.JAPAN or court.commission.get("nation",-1) == Court.JAPAN or diplomacy.requested_asylum == Court.JAPAN):
		leave_japanese_service()
	elif stateless():
		MerchantRealm.Fronts.refresh(self,_bank_elapsed_days)
	return true


func _whole_number(value: Variant, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= maximum and value == int(value)

