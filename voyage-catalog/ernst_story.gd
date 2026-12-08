extends RefCounted

enum {
	SEEK_MERCATOR, AT_FIRST_PIER, SURVEYING, WITH_PAULA, ATLAS_REPUTATION,
	ROYAL_ACADEMY, ZIPANG_READY, SEEK_ZIPANG, VISIT_ZIPANG, ASK_PAULA,
	ASK_YELLOW_SEA, TRACE_YELLOW_RIVER, FIND_HOME, COMPLETE,
}

const AMSTERDAM := 33
const CHANG_AN := 97
const PIER := 3
const WORKSHOP := 7
const PAULA_FAME := 1000
const ATLAS_FAME := 5000
const ACADEMY_FAME := 20000
const ZIPANG_FAME := 40000
const FIRST_FAR_PORT := 43
const FIRST_ASIAN_PORT := 82
const FIRST_EAST_ASIAN_PORT := 94
const FIRST_JAPANESE_PORT := 98
const LAST_JAPANESE_PORT := 99
const STARTING_GOLD := 5000
const STARTING_SAILORS := 20
const STARTING_SUPPLIES := 400

const LINES := {
	"contract": [
		"墨卡托　你好，恩斯特。我正找你，有件事想请你帮忙。",
		"恩斯特　你尽管说。我能在大学教书，也是多亏你的举荐。",
		"墨卡托　你也是地理学家。远方的地理，你也想亲眼瞧瞧吧？",
		"恩斯特　新大陆、近东、亚洲……要是有机会，我想走遍全世界。可我一个讲师，拿不出远航的钱。",
		"墨卡托　我也想亲眼看看这个世界，但身子骨不好，又怕坐船。你身体好，也喜欢冒险。",
		"恩斯特　是啊。大学里的日子太平静，我想试试另一种活法。",
		"墨卡托　那么，我来出钱。你愿意替我出海考察各地的地形吗？",
		"恩斯特　真的？那可太好了。可地形要怎么考察？",
		"墨卡托　照你自己的想法航行就好。走过的航路会记在海图上。",
		"恩斯特　把走过的航路绘成海图，再把结果带回来给你？",
		"墨卡托　对，我会据此把世界地图绘完整。",
		"恩斯特　绘一张世界地图是件大事。各国的地理学家、绘图师和探险家都是我们的对手。",
		"墨卡托　既然要做，就要赶在他们前面，画出更准确的地图。到时候，我们用两个人的名字发表。",
		"恩斯特　好，我答应。",
		"墨卡托　这是眼下的经费。船我也已经备好了。",
		"恩斯特　准备得真快。船有名字了吗？",
		"墨卡托　还没有。我想把取名的事留给你。",
		"恩斯特　那好，船就代你跟我一起航海。我给它取名「墨卡托号」。",
		"墨卡托　谢谢你。你初次领船出海，我还替你请了一位好航海士，斯塔滕先生。",
		"斯塔滕　初次见面。我叫斯塔滕，是个航海士。",
		"恩斯特　我是恩斯特。此去路长，免不了遇上难事，就请你帮忙了。",
		"斯塔滕　我受过您父亲的照顾。少爷吩咐什么，我就做什么。",
		"恩斯特　谢谢，不过别叫我少爷啦。既然上了船，就叫我提督吧。",
		"斯塔滕　提督，我记住了，少爷。",
		"恩斯特　……算了。墨卡托，我这就出发。",
		"墨卡托　记得回来报告考察的结果。祝你一路平安。",
	],
	"workshop_hint": [
		"店主　恩斯特老师，欢迎。",
		"恩斯特　别叫我老师，我听着怪不好意思的。",
		"店主　墨卡托先生来找过您。没说是什么事，只说在家等您。",
		"恩斯特　墨卡托找我？那我去看看。",
	],
	"departure_reminder": [
		"墨卡托　记得把考察结果带回来。祝你一路平安。",
		"恩斯特　我记住了。那就回头见，墨卡托。",
	],
	"first_pier": [
		"斯塔滕　少爷……提督，咱们先往哪儿走？",
		"恩斯特　先看看北欧吧。斯塔滕，你知道峡湾吗？",
		"斯塔滕　知道。巨大的冰川滑下山坡，在地上刻出了山谷。",
		"恩斯特　正是。这些峡湾让北欧的海岸线格外曲折。我想亲眼看看。",
		"斯塔滕　可别去得太靠北。撞上浮冰，转眼就能沉船。",
		"斯塔滕　先跑些近路，等有了经验，再往远处走。也得留心船上的粮食。",
		"恩斯特　我会小心的。不过，这点钱要支撑远航，还是有些紧。",
		"斯塔滕　地中海附近有些收藏家。跟他们签约，把发现的珍奇事物报告给他们，可以赚些经费。",
		"恩斯特　这主意不错。这样的发现容易找吗？",
		"斯塔滕　遇见聚落就上岸看看。每处都有一样值得找的东西，没发现就多款待几次当地人。",
		"恩斯特　原来如此。你懂得不少呢。",
		"斯塔滕　都是跟您父亲学的，少……提督。",
		"恩斯特　原来是父亲。我也想早点成为能超过他的地理学家。",
	],
	"report": [
		"墨卡托　你好，恩斯特。航海还顺利吗？来，给我看看你测绘的海图。",
	],
	"report_with_paula": [
		"墨卡托　你好，恩斯特。这位姑娘是？",
		"保拉　初次见面，我叫保拉。您就是绘制世界地图的墨卡托先生吧？我见过您的地图，画得真好。",
		"墨卡托　谢谢你。",
		"恩斯特　她要找自己的故乡，暂时和我们一道航行。",
		"墨卡托　希望你能找到故乡。恩斯特，来给我看看你的海图吧。",
	],
	"renew": [
		"墨卡托　我听说你跟另一位绘图师签了约。希望这只是传闻。",
		"墨卡托　原来是真的？我以为我们的交情，经得起这样的考验。",
		"墨卡托　那就请你重新和我签约。以后别再这样了，朋友和信用都经不起这样损耗。",
	],
	"paula": [
		"斯塔滕　少爷，您听说了吗？墨卡托先生的地图有名了，署的可是你们两个人的名字。",
		"恩斯特　那我更得努力。走吧，出海！",
		"保拉　请等一等。可以让我上船吗？",
		"斯塔滕　小孩子可不能上船。快回去吧。",
		"保拉　您是船长吗？我能帮上忙，我会说各地的语言。",
		"恩斯特　我是船长。你叫什么名字？",
		"保拉　我叫保拉，是个译员。我想搭你们的船，去找自己的故乡。",
		"恩斯特　找故乡？我是恩斯特，正在为绘制世界地图而航行。",
		"保拉　您就是地图上和墨卡托一同署名的恩斯特先生吗？",
		"恩斯特　是我。你方便说说为什么想上船吗？",
		"保拉　养父前些日子去世了。临终前，他告诉我，我不是他的亲生女儿。",
		"保拉　十年前，四岁的我在塞维利亚集市走丢了。他收留了我。",
		"保拉　他是个走遍各地的商人，曾四处寻找我的亲生父母，最后仍没找到，就亲手把我养大了。",
		"保拉　他临终还惦记着我的故乡。我想亲自去找找。求您让我搭船吧。",
		"斯塔滕　提督，这么小的姑娘，竟然要一个人去找家乡。您就答应吧，我也替她求您。",
		"恩斯特　斯塔滕，你刚才明明……好吧，就跟我们走。",
		"保拉　太感谢您了！",
	],
	"atlas_reputation": [
		"保拉　听说墨卡托先生的地图越来越有名了。你们知道吗？",
		"斯塔滕　那是最新、最准确的海图，出名是应该的。",
		"恩斯特　听你这么一说，我更有干劲了。",
	],
	"atlas_publication": [
		"保拉　许多国家都在出版墨卡托先生的地图集。听说光一个月的版税就有二十多万金币。",
		"斯塔滕　他的收入倒是不少。我总觉得有点不公平。",
		"恩斯特　我本来就喜欢航海。能和你们一起走这么远，也多亏他给了我这个机会。",
	],
	"academy": [
		"保拉　墨卡托先生的制图本领得了肯定，有人举荐他进皇家学会。",
		"斯塔滕　我怎么觉得，他把提督的功劳也算在自己头上了？",
		"恩斯特　画出准确的海图就让我高兴了。别的航海者也用得上。",
	],
	"zipang_dream": [
		"斯塔滕　提督，你有什么梦想？我小时候就有个心愿。",
		"保拉　你能说给我们听听吗？",
		"斯塔滕　你们听说过黄金之国日本吗？",
		"恩斯特　是马可·波罗说的、遥远东方的那个岛国？",
		"斯塔滕　正是。我小时候读了他的书，就一直想去那儿。",
		"恩斯特　如果真有这个国家，我一定要把它画进地图。",
		"保拉　那我们一起去找吧！",
	],
	"zipang_unknown": [
		"斯塔滕　这里莫非就是日本？",
		"港务员　不是。你们说的日本是什么地方？",
	],
	"zipang_northeast": [
		"斯塔滕　这里莫非就是日本？",
		"港务员　不是，日本还要往东北走。",
		"斯塔滕　原来日本就在附近。提督，我们去看看吧！",
	],
	"zipang_arrival": [
		"港务员　西洋人确实把这里叫作日本。",
		"斯塔滕　这里就是日本？",
		"恩斯特　这真是传闻中的黄金之国吗？",
		"斯塔滕　看着倒不像。我们进港四处看看吧。",
	],
	"paula_memory": [
		"恩斯特　斯塔滕，你发现了吗？这里的人长得有点像保拉。",
		"斯塔滕　这么一说，肤色也相近。",
		"保拉　难道这个港口就是我的故乡？",
		"恩斯特　保拉，我一直没好意思问。你还记得自己的身世吗？或许能找到线索。",
		"保拉　父母的事、为什么走散，我几乎都不记得。",
		"恩斯特　别着急。你还记得老家的景色吗？有山，或是一条大河？",
		"保拉　山和河都想不起来……等等，我记得有一片海。可海水并不是蓝色的。",
		"恩斯特　不是蓝的？那是什么颜色？",
		"保拉　很浑浊，黄黄的，是一片黄色的海。",
		"斯塔滕　黄色的大海？哪有这样的海？",
		"保拉　我记得很清楚，真的。",
		"斯塔滕　我知道她没说谎。咱们去找人打听，看谁见过这样的海。",
	],
	"yellow_sea_miss": [
		"恩斯特　请问你听说过一片黄色的海吗？",
		"当地人　黄色的海？还真没听说过。",
	],
	"yellow_sea_rumor": [
		"恩斯特　请问你听说过一片黄色的海吗？",
		"当地人　没听说过黄色的海。倒有一条水是黄色的河，大家叫它黄河。",
		"恩斯特　黄河？",
		"当地人　那是一条非常宽阔的河。河口在北纬37度、东经120度附近。",
	],
	"yellow_river": [
		"恩斯特　只打听到黄河。你还想得起什么吗？",
		"斯塔滕　说不定就是这条黄河的入海口。",
		"保拉　他们说那条河很宽，对吧？我记得那片黄水总朝同一个方向流。",
		"保拉　那里好像没有潮涨潮落，风里也没海水的咸腥味。",
		"恩斯特　那或许真是一条河，宽得让人以为是海。",
		"斯塔滕　那还等什么！我们去黄河看看。",
	],
	"chang_an": [
		"保拉　这座房子……",
		"恩斯特　保拉，你认得这里吗？",
		"斯塔滕　难道就是这儿？",
		"保拉　印象很模糊，但我想……一定就是这里。",
		"恩斯特　啊，难道二位就是保拉的……",
		"恩斯特　恭喜你，保拉。你终于找到故乡了。",
		"保拉　谢谢你，恩斯特先生。",
		"恩斯特　还见到了亲生父母，简直像一场梦。",
		"保拉　是啊。",
		"恩斯特　我们也该告别了……保拉，今后还能一起出海吗？",
		"保拉　我还可以上你的船？",
		"恩斯特　当然可以。我等你。",
		"旁白　恩斯特·洛佩斯和保拉再次登船。他将继续航行，寻找绘制更准确的世界地图所需的资料。",
	],
	"epilogue": [
		"航海日志　受墨卡托所托，我出海考察地形。在一个港口遇见了名叫保拉的姑娘，她认真的眼神打动了我，我决定帮她寻找故乡。",
		"航海日志　我从未忘记这趟航程的本意。只是每发现一座新港口，我都怕再看见她失望的神情。她的故乡到底在哪儿？",
		"航海日志　斯塔滕梦想中的日本，跟传闻中的黄金之国相去甚远。我却并不失望，因为我们终于找到了保拉故乡的线索。",
		"航海日志　她的故乡像是一直盼着她回来，给了她世上难得的礼物——家人。恭喜你，保拉。",
		"航海日志　一起走了这么远，同甘共苦，彼此心生牵挂也是自然的吧。我问她愿不愿意再同我航海，她温柔地笑了。",
		"恩斯特·洛佩斯的航程　完",
	],
}

var stage := SEEK_MERCATOR
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1
var paula_intro_reported := false
var voyage_rng := randi()


func enter(port: int, slot: int, adventure_fame := 0, map_client_is_mercator := true) -> bool:
	if port < 0 or port > LAST_JAPANESE_PORT or not scene.is_empty() or slot < 0 or slot > 10:
		return false
	if port == AMSTERDAM and slot == WORKSHOP:
		match stage:
			SEEK_MERCATOR:
				return open_scene("contract", port, slot)
			AT_FIRST_PIER:
				return open_scene("departure_reminder", port, slot)
			COMPLETE:
				return false
			_:
				if not map_client_is_mercator:
					return open_scene("renew", port, slot)
				if not paula_intro_reported and stage >= WITH_PAULA:
					return open_scene("report_with_paula", port, slot)
				return open_scene("report", port, slot)
	match stage:
		SEEK_MERCATOR:
			if port == AMSTERDAM and slot not in [5, 8, 10]:
				return open_scene("workshop_hint", port, slot)
		AT_FIRST_PIER:
			if port == AMSTERDAM and slot == PIER:
				return open_scene("first_pier", port, slot)
		SURVEYING:
			if port == AMSTERDAM and slot == PIER and adventure_fame >= PAULA_FAME:
				return open_scene("paula", port, slot)
		WITH_PAULA:
			if slot == PIER and port >= FIRST_FAR_PORT and adventure_fame >= ATLAS_FAME:
				return open_scene("atlas_reputation", port, slot)
		ATLAS_REPUTATION:
			if slot == PIER and port >= FIRST_FAR_PORT and adventure_fame >= ACADEMY_FAME and roll(2) == 0:
				return open_scene("atlas_publication", port, slot)
		ROYAL_ACADEMY:
			if slot == PIER and port >= FIRST_FAR_PORT and adventure_fame >= ZIPANG_FAME and roll(2) == 0:
				return open_scene("academy", port, slot)
		ZIPANG_READY:
			if slot == PIER and port < FIRST_EAST_ASIAN_PORT:
				return open_scene("zipang_dream", port, slot)
		SEEK_ZIPANG:
			if slot == PIER and port >= FIRST_ASIAN_PORT and port <= CHANG_AN:
				var hint := "zipang_northeast" if port >= FIRST_EAST_ASIAN_PORT else "zipang_unknown"
				return open_scene(hint, port, slot)
		VISIT_ZIPANG:
			if slot == PIER and port >= FIRST_JAPANESE_PORT:
				return open_scene("zipang_arrival", port, slot)
		ASK_PAULA:
			if port >= FIRST_JAPANESE_PORT and slot not in [PIER, WORKSHOP]:
				return open_scene("paula_memory", port, slot)
		ASK_YELLOW_SEA:
			if port >= FIRST_EAST_ASIAN_PORT and slot != WORKSHOP:
				var rumor := "yellow_sea_rumor" if roll(3) == 0 else "yellow_sea_miss"
				return open_scene(rumor, port, slot)
		TRACE_YELLOW_RIVER:
			if port >= FIRST_EAST_ASIAN_PORT and slot == PIER:
				return open_scene("yellow_river", port, slot)
		FIND_HOME:
			if port == CHANG_AN and slot == WORKSHOP:
				return open_scene("chang_an", port, slot)
	return false


func advance(action: String) -> String:
	if action != "ernst_next" or scene.is_empty():
		return ""
	page += 1
	if page < LINES[scene].size():
		return ""
	var completed := scene
	var finished_port := scene_port
	var finished_slot := scene_slot
	scene = ""
	page = 0
	scene_port = -1
	scene_slot = -1
	match completed:
		"contract":
			stage = AT_FIRST_PIER
			return "ernst_contract"
		"departure_reminder", "workshop_hint":
			return "exterior"
		"first_pier":
			stage = SURVEYING
		"report":
			return "ernst_report"
		"report_with_paula":
			paula_intro_reported = true
			return "ernst_report"
		"renew":
			return "ernst_renew_contract"
		"paula":
			stage = WITH_PAULA
			return "ernst_paula"
		"atlas_reputation":
			stage = ATLAS_REPUTATION
		"atlas_publication":
			stage = ROYAL_ACADEMY
		"academy":
			stage = ZIPANG_READY
		"zipang_dream":
			stage = SEEK_ZIPANG
			return "exterior"
		"zipang_northeast":
			stage = VISIT_ZIPANG
			return "ernst_japan_unlocked"
		"zipang_arrival":
			stage = ASK_PAULA
			return "exterior"
		"paula_memory":
			stage = ASK_YELLOW_SEA
		"yellow_sea_rumor":
			stage = TRACE_YELLOW_RIVER
			if finished_slot == PIER:
				open_scene("yellow_river", finished_port, finished_slot)
		"yellow_river":
			stage = FIND_HOME
			return "ernst_chang_an_unlocked"
		"chang_an":
			open_scene("epilogue", CHANG_AN, WORKSHOP)
		"epilogue":
			stage = COMPLETE
			return "ernst_complete"
	return ""


func is_complete() -> bool:
	return stage == COMPLETE


func text() -> String:
	return "" if scene.is_empty() else LINES[scene][page]


func actions() -> Array[Dictionary]:
	if scene.is_empty():
		return []
	return [{"id": "ernst_next", "label": "继续"}]


func save_state() -> Dictionary:
	return {"stage": stage, "scene": scene, "page": page, "port": scene_port,
		"slot": scene_slot, "paula_intro_reported": paula_intro_reported, "voyage_rng": voyage_rng}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var next_stage: Variant = data.get("stage")
	var next_scene: Variant = data.get("scene")
	var next_page: Variant = data.get("page")
	var next_port: Variant = data.get("port")
	var next_slot: Variant = data.get("slot")
	var next_paula: Variant = data.get("paula_intro_reported", false)
	var next_rng: Variant = data.get("voyage_rng", 0)
	if not valid_integer(next_stage, SEEK_MERCATOR, COMPLETE) or not next_scene is String:
		return false
	if not next_paula is bool or (next_paula and next_stage < WITH_PAULA):
		return false
	if not valid_integer(next_rng, 0, 0xFFFFFFFF):
		return false
	if next_scene.is_empty():
		if next_page != 0 or next_port != -1 or next_slot != -1:
			return false
	elif not LINES.has(next_scene) or not valid_integer(next_page, 0, LINES[next_scene].size() - 1):
		return false
	elif not valid_integer(next_port, 0, LAST_JAPANESE_PORT) or not valid_integer(next_slot, 0, 10):
		return false
	elif not valid_scene(next_scene, int(next_stage), int(next_port), int(next_slot)):
		return false
	stage = int(next_stage)
	scene = next_scene
	page = int(next_page)
	scene_port = int(next_port)
	scene_slot = int(next_slot)
	paula_intro_reported = next_paula
	voyage_rng = int(next_rng)
	return true


func open_scene(name: String, port: int, slot: int) -> bool:
	scene = name
	page = 0
	scene_port = port
	scene_slot = slot
	return true


func valid_scene(name: String, current_stage: int, port: int, slot: int) -> bool:
	match name:
		"contract":
			return current_stage == SEEK_MERCATOR and port == AMSTERDAM and slot == WORKSHOP
		"workshop_hint":
			return current_stage == SEEK_MERCATOR and port == AMSTERDAM and slot not in [5, 7, 8, 10]
		"first_pier":
			return current_stage == AT_FIRST_PIER and port == AMSTERDAM and slot == PIER
		"departure_reminder":
			return current_stage == AT_FIRST_PIER and port == AMSTERDAM and slot == WORKSHOP
		"report", "renew":
			return current_stage >= SURVEYING and current_stage < COMPLETE and port == AMSTERDAM and slot == WORKSHOP
		"report_with_paula":
			return current_stage >= WITH_PAULA and current_stage < COMPLETE and port == AMSTERDAM and slot == WORKSHOP
		"paula":
			return current_stage == SURVEYING and port == AMSTERDAM and slot == PIER
		"atlas_reputation":
			return current_stage == WITH_PAULA and port >= FIRST_FAR_PORT and slot == PIER
		"atlas_publication":
			return current_stage == ATLAS_REPUTATION and port >= FIRST_FAR_PORT and slot == PIER
		"academy":
			return current_stage == ROYAL_ACADEMY and port >= FIRST_FAR_PORT and slot == PIER
		"zipang_dream":
			return current_stage == ZIPANG_READY and port < FIRST_EAST_ASIAN_PORT and slot == PIER
		"zipang_unknown":
			return current_stage == SEEK_ZIPANG and port >= FIRST_ASIAN_PORT and port < FIRST_EAST_ASIAN_PORT and slot == PIER
		"zipang_northeast":
			return current_stage == SEEK_ZIPANG and port >= FIRST_EAST_ASIAN_PORT and port <= CHANG_AN and slot == PIER
		"zipang_arrival":
			return current_stage == VISIT_ZIPANG and port >= FIRST_JAPANESE_PORT and slot == PIER
		"paula_memory":
			return current_stage == ASK_PAULA and port >= FIRST_JAPANESE_PORT and slot not in [PIER, WORKSHOP]
		"yellow_sea_rumor", "yellow_sea_miss":
			return current_stage == ASK_YELLOW_SEA and port >= FIRST_EAST_ASIAN_PORT and slot != WORKSHOP
		"yellow_river":
			return current_stage == TRACE_YELLOW_RIVER and port >= FIRST_EAST_ASIAN_PORT and slot == PIER
		"chang_an", "epilogue":
			return current_stage == FIND_HOME and port == CHANG_AN and slot == WORKSHOP
	return false


func roll(limit: int) -> int:
	voyage_rng = (voyage_rng * 0x5D588B65 + 1) & 0xFFFFFFFF
	return ((voyage_rng >> 8) & 0x7FFF) % limit


func valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) \
		and value >= minimum and value <= maximum
