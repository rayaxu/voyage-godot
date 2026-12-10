extends RefCounted

const Dialogue := preload("res://joao_dialogue.gd")

const Duel = preload("res://joao_yard_duel.gd")

enum {
	WAITING, LETTER, SAKAI_VISIT, SOUTH_AMERICA, COUNCIL, DEPARTURE,
	SEEK_ALLIES, SEEK_MARTINEZ, RETURN_LISBON, COMPLETE, LOST,
}

const FAME_REQUIRED := 40000
const LISBON := 0
const SAKAI := 98
const SOUTH_FIRST := 42
const SOUTH_LAST := 56
const TAVERN := 1
const PIER := 3
const GUILD := 6
const MANOR := 7
const FIRST_DEPARTURE_TICK := 18
const LAST_DEPARTURE_TICK := 29
const FIRST_CHASE_TICK := 10
const LAST_CHASE_TICK := 35
const LEGACY_CHASE_SEED := 3
const CHASE_RNG_MULTIPLIER := 0x5D588B65
const CHASE_RNG_MASK := 0xFFFFFFFF
const BATTLE_EDGE_MOVES := 4
# Martinez's fleet surrenders ten ships after the duel; the player may keep two.
const PRIZE_COUNT := 10
const PRIZE_LIMIT := 2
const PRIZE_NAME := "威尼斯桨帆船"
const PRIZE_HULL := 60
const PRIZE_CREW := 160
const PRIZE_GUNS := 40
const PRIZE_AMMO := 15

const LINES := {
	"letter": [
		"公会职员　你有一封信。",
		"约翰　谁寄来的？",
		"公会职员　是以前和你一同航海的传教士恩里科。",
		"洛克　这可真是意外。提督，快念给我听听。",
		"约翰　「提督，想必您依然在海上大展身手。不知您可已找到上帝的国度？」",
		"洛克　一上来就问到痛处。他说的准是祭司王约翰的国度。",
		"约翰　「倘若还没找到，我有条重要的线索，想当面告诉您。」",
		"洛克　净叫人着急，怎么不写在信里呢？",
		"约翰　别急，下面还有。「消息关系重大，一旦泄露，恐有祸事。务请亲自来一趟。」",
		"约翰　「我现在住在一座叫堺的港口。愿上帝保佑各位平安。恩里科谨上。」",
		"约翰　到底是什么消息，这么要紧？",
		"洛克　到了堺，亲口问他不就知道了。",
		"约翰　那就去一趟日本吧。",
	],
	"letter_hint": [
		"卡洛塔　约翰先生，听说公会收到一封给您的信。说不定是恩里科神父寄来的。",
	],
	"letter_manor": [
		"马尔科　约翰少爷，欢迎回来。听说公会收到一封给您的信。",
	],
	"sakai_hint": [
		"约翰　打扰一下，请问您认识一位叫恩里科的传教士吗？",
		"酒馆老板　您找的是那位神父吧？他住在城东北边。",
	],
	"sakai_enrico": [
		"约翰　恩里科！你现在住在这里了？",
		"恩里科　提督，好久不见。您一切可好？",
		"约翰　托你天天为我祈祷，样样都好。信里那条线索究竟是什么？",
		"恩里科　请原谅我说得含糊。那件事不能让别人知道。",
		"恩里科　寄信前一个月，我遇到一个荷兰人，名叫埃尔内斯特·洛佩斯。他常年航海，以绘制地图为业。",
		"恩里科　我问他，有没有见过祭司王约翰的国度。",
		"约翰　他怎么说？",
		"恩里科　他说听过传闻。那国度据说在新大陆一条大河的上游。",
		"约翰　这怎么可能？",
		"恩里科　我也这么说。他想了想，低声告诉我，那国度是人造的，是葡萄牙人的阴谋。",
		"恩里科　他找到的是一个冒充祭司王约翰国度的地方。我怕信落在别人手里，所以没写明。",
		"洛克　找到一个假王国，公爵恐怕不会认账吧。",
		"约翰　那可不一定。",
		"恩里科　说不定公爵要找的，正是这个冒牌的国度。",
		"约翰　也许父亲早就听说过这件事，才派我去找。",
		"洛克　那位画地图的人，有没有说冒牌国度在哪儿？",
		"恩里科　没有明说。他只指了指地图上的一点，在新大陆南部，沿一条大河溯流而上。",
		"约翰　看来得去南美一趟。我会亲眼看看。",
		"恩里科　我还有传教的工作，不能同行。请务必小心。",
		"约翰　谢谢。你也多保重。",
	],
	"south_arrival": [
		"洛克　总算平安到了南美。",
		"约翰　接下来从哪里找起？",
		"洛克　眼下也没个准地方。咱们到各处看看吧。",
	],
	"street_chase": [
		"洛克　咦？好像有人被追，难道是打起来了？",
		"约翰　往酒馆那边去了。洛克，跟我去看看。",
	],
	"rudolf_intro": [
		"露琪亚　别过来！再近一步，我死也不跟你们回去！",
		"鲁道夫　嘿，倒是有意思。你试试呀。",
		"鲁道夫　我们奉命杀你。你怎么死，对我们可没分别。",
		"洛克　那不是露琪亚小姐吗！",
		"约翰　洛克，快救她！",
	],
	"rudolf_win": [
		"鲁道夫　小子，别太得意了。",
	],
	"rudolf_loss": [
		"鲁道夫　嘿嘿，我送你和那姑娘一块上路。",
	],
	"rescue": [
		"约翰　洛克，你那边怎么样？",
		"洛克　抱歉，提督。他有个手下拿露琪亚当人质。",
		"露琪亚　约翰，别管我了，快逃！",
		"鲁道夫　把剑扔掉，给我站过去。",
		"约翰　没办法了。随你的便。",
		"鲁道夫　嘿，真是个傻瓜……啊！",
		"卡特琳娜　约翰，这里交给我。趁现在，带那姑娘走！",
		"约翰　卡特琳娜，这份情我记下了。",
	],
	"council": [
		"洛克　到了这里就安全了。",
		"约翰　露琪亚，你没受伤吧？",
		"露琪亚　我没事。谢谢你，约翰。",
		"洛克　露琪亚小姐，你怎么会到了这偏远地方？",
		"露琪亚　我挑要紧的讲吧。很久以前，刚才那位姑娘骗我上了船。她说一位贵族想见我，我还以为是你。",
		"露琪亚　她似乎没存坏心，可她把我带到了马丁内斯侯爵那里。",
		"露琪亚　我无意中听见他向部下发号施令，知道了神圣王国的秘密。他们才要把我关起来。",
		"露琪亚　他们奴役当地居民，在密林深处筑城，又冒称那是圣地，招揽狂热的信徒。",
		"露琪亚　他们想组建一支军队，先征服伊斯兰世界，再控制整个世界。",
		"约翰　他们想再发动一次十字军东征？不能让他们得逞。",
		"洛克　就是！可不能让这帮骗子谋夺天下。",
		"约翰　你是怎么逃出来的？",
		"露琪亚　我原来被关在城里的牢房。一天，有个古怪的老人救我出来。他似乎也是囚犯。",
		"露琪亚　我们乘船逃走，被普雷斯特亚的人追上。混乱中我和老人失散，只好一个人逃到这座港。",
		"约翰　只要除掉马丁内斯，普雷斯特亚就会散伙。你知道侯爵在哪儿吗？",
		"露琪亚　他应该在那座城。我只顾逃命，实在说不清方位。",
		"约翰　没关系。找到那座城，本来就是我的使命。马丁内斯就交给我。",
		"卡特琳娜　不，那是我的事。",
		"约翰　卡特琳娜，你平安就好。你怎么也在这里？",
		"卡特琳娜　因为杀我哥哥的人找到了。是马丁内斯侯爵。",
		"约翰　什么？",
		"卡特琳娜　哥哥奉命来探查新大陆，在途中发现了神圣王国的阴谋。",
		"卡特琳娜　按《托尔德西利亚斯条约》，西经四十六度以西属于西班牙。他们造这座城，严重违反了条约。",
		"约翰　所以他们要在他报告之前袭击那支舰队，把知道内情的人都灭口。",
		"卡特琳娜　我知道马丁内斯躲在哪儿，可那里是座要塞，强攻没用。",
		"卡特琳娜　何况我身后还有另一支难缠的舰队。",
		"约翰　是埃泽基尔司令和西班牙舰队吧？",
		"卡特琳娜　对。他们还在这片海域搜捕我。",
		"约翰　正面硬打确实没有胜算。不过，我们还可以请埃泽基尔帮忙。",
		"卡特琳娜　怎么可能？我是被西班牙通缉的海盗，而你是敌国人。",
		"约翰　不试怎么知道？眼下也没别的路了。",
		"卡特琳娜　说得也是。我也厌倦了和祖国的海军交战。那我就向他们投降。",
		"约翰　明早出港。先让露琪亚休息一晚吧。",
		"卡特琳娜　好，就这么定了。",
	],
	"wait_morning": [
		"洛克　约的是明早。今晚先到旅店歇着吧。",
	],
	"too_early": [
		"洛克　还太早。请先回旅店再歇一会儿。",
	],
	"too_late": [
		"卡特琳娜　约翰，你来迟了！出港改到明天早晨。",
	],
	"alliance": [
		"埃泽基尔　前方舰队，停船！再向前就开火。",
		"约翰　等一下！我要见埃泽基尔司令。",
		"埃泽基尔　我就是司令埃泽基尔。",
		"约翰　我是葡萄牙的约翰·法雷尔。我们无意交战，有件事想请您帮忙。",
		"埃泽基尔　我也无意和贵舰队交战。不过，我有军令在身，要缉拿那名海盗。办完再听你说。",
		"卡特琳娜　请等一等，司令。我愿意投降。请先听听这位葡萄牙人的话。",
		"埃泽基尔　既然如此，我以骑士的礼节听你们说。请讲。",
		"约翰　容我先说说葡萄牙的内情。我们法雷尔家主张改革，马丁内斯侯爵却代表旧门阀，两派一直不和。",
		"约翰　侯爵在南美的密林里建立了一个冒牌的祭司王约翰国度，要召集教徒，发动第二次十字军东征。",
		"约翰　他们称之为神圣王国，想借这支军队控制整个世界。要塞就建在亚马孙河上游。",
		"卡特琳娜　我哥哥米凯尔发现了秘密，归途中被马丁内斯的人杀害了。",
		"埃泽基尔　我的侦察队也在上游发现一座可疑的要塞，想来正是你们说的神圣王国。",
		"埃泽基尔　此事不能坐视。这一回，我们同为伊比利亚人，并肩作战吧。",
		"约翰　多谢您。请跟着我们的舰队走。",
	],
	"martinez": [
		"马丁内斯　哼，你不是要打败我吗？",
		"约翰　马丁内斯，你的阴谋已经败露了！",
		"马丁内斯　那又如何？只要把你们全葬在这里，结果还是一样。",
		"埃泽基尔　我的舰队去突袭要塞。这里交给你们了！",
		"卡特琳娜　我去引开其余舰队。趁这机会打败马丁内斯。",
		"卡特琳娜　说好了，约翰。替我报仇。",
	],
	"martinez_rematch": [
		"马丁内斯　哼，你还要逃到什么时候？",
		"约翰　马丁内斯，你的阴谋已经败露了！",
		"卡特琳娜　这一次，别让他跑了。",
	],
	"victory": [
		"马丁内斯　我的舰队、我的筹划、我的野心……居然败在法雷尔家的小子手下……",
		"约翰　你的野心到此为止。为你犯下的罪行付出代价吧。",
		"洛克　提督……您真像公爵年轻时的样子。",
		"约翰　是吗？走，回里斯本吧。",
		"卡特琳娜　马丁内斯一死，他的人很快就散了。埃泽基尔司令也已经摧毁了要塞。",
		"洛克　看见司令的舰影了，提督。他们升起了信号旗。",
		"约翰　是什么意思？",
		"洛克　「祝贺贵舰队获胜，愿有朝一日再见、再战。」报告完毕。",
		"约翰　再见、再战吗？下回也愿我们仍是同一边的人。",
		"洛克　要给他们回信号吗，提督？",
		"约翰　不必了。向里斯本进发。",
	],
	"ending": [
		"马尔科　约翰少爷，欢迎回来。",
		"约翰　我回来了，马尔科。",
		"马尔科　老爷盼您回来，已经等了很久。",
		"约翰　父亲，我回来了。",
		"莱昂　这一路航海，辛苦你了。",
		"约翰　父亲，请让我向您报告这一趟的见闻。",
		"莱昂　西班牙的使臣已经告诉我了。听说你干得很出色。",
		"约翰　若没有埃泽基尔司令相助，单凭我自己绝不可能打赢。",
		"莱昂　洛克，依你看，约翰现在怎么样？",
		"洛克　比起从前，已经可靠多了。",
		"莱昂　有你这句话，我就放心了。",
		"莱昂　约翰。",
		"约翰　在，父亲。",
		"莱昂　我会向国王举荐你，接任葡萄牙宰相。",
		"莱昂　就这么定了。",
	],
	"prize_notice": [
		"洛克　提督，敌人投降了。马丁内斯的舰队全数挂起白旗。",
		"卡特琳娜　清点完毕。敌舰十艘，船况都还能用。",
		"洛克　按规矩，打赢的一方可以收编俘获的船。不过咱们舰队眼下只腾得出两个位置。",
		"约翰　十艘里挑两艘吗。那就好好看看。",
	],
	"prize_pick": [
		"洛克　提督，挑哪两艘？看中了说一声，也可以一艘都不收。",
	],
	"prize_taken": [
		"洛克　收编好了。船名先沿用原来的，想改的话到出港所或船厂登记。",
	],
	"prize_full": [
		"洛克　两艘都收下了。剩下的船解开缆绳，让它们漂走吧。",
	],
	"epilogue": [
		"航海日志　从安东尼奥手中救出阿尔贝托王子的，是一直把我当作仇敌的红发女海盗卡特琳娜。",
		"航海日志　我们在马萨瓦见到阿克苏姆的塔法里一世，随后与奥斯曼舰队交战。",
		"航海日志　卡特琳娜帮我们救出了露琪亚。后来，我们和埃泽基尔司令联手，挫败了马丁内斯的阴谋。",
		"航海日志　回到里斯本，我们受到了热烈欢迎。父亲终于承认我是一名真正的航海者。",
		"大航海时代　许多航海者乘着小小的帆船，驶向没有海图的海洋。他们凭着不屈的精神开辟了航路。",
		"约翰·法雷尔的航程　完",
	],
	"lost": [
		"航海日志　约翰的旗舰未能离开亚马孙河。他的航海记录就此中断。",
	],
}

const ROOM_STAGES := {
	"letter": LETTER, "letter_hint": LETTER, "letter_manor": LETTER,
	"sakai_hint": SAKAI_VISIT, "sakai_enrico": SAKAI_VISIT,
	"south_arrival": SOUTH_AMERICA, "street_chase": SOUTH_AMERICA,
	"rudolf_intro": SOUTH_AMERICA, "rudolf_win": SOUTH_AMERICA,
	"rudolf_loss": SOUTH_AMERICA, "rescue": SOUTH_AMERICA,
	"council": COUNCIL, "wait_morning": DEPARTURE,
	"too_early": DEPARTURE, "too_late": DEPARTURE, "ending": RETURN_LISBON,
	"epilogue": RETURN_LISBON,
}
const SEA_STAGES := {
	"alliance": SEEK_ALLIES, "martinez": SEEK_MARTINEZ,
	"martinez_rematch": SEEK_MARTINEZ, "victory": SEEK_MARTINEZ, "lost": LOST,
	"prize_notice": SEEK_MARTINEZ, "prize_pick": SEEK_MARTINEZ,
	"prize_taken": SEEK_MARTINEZ, "prize_full": SEEK_MARTINEZ,
}

var stage := WAITING
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1
var south_port := -1
var south_visits := 0
var chase_seed := randi()
var chase_pending := false
var rendezvous_day := -1
var duel: Duel
var battle_active := false
var edge_steps_remaining := 0
var retreats := 0
var captured: Array[Dictionary] = []
var prizes_taken := 0
var at_battle_edge: bool:
	get:
		return battle_active and edge_steps_remaining == 0


func enter(port: int, slot: int, tick: int, fame: int, nagasaki_complete: bool, day := 0) -> bool:
	if not nagasaki_complete or not scene.is_empty() or is_duel() or is_battle():
		return false
	match stage:
		WAITING:
			if fame >= FAME_REQUIRED and (port != LISBON or slot not in [TAVERN, MANOR]):
				stage = LETTER
		LETTER:
			if port == LISBON:
				match slot:
					GUILD: return open_scene("letter", port, slot)
					TAVERN: return open_scene("letter_hint", port, slot)
					MANOR: return open_scene("letter_manor", port, slot)
		SAKAI_VISIT:
			if port == SAKAI:
				if slot == MANOR:
					return open_scene("sakai_enrico", port, slot)
				return open_scene("sakai_hint", port, slot)
		SOUTH_AMERICA:
			if is_south_port(port):
				if slot == TAVERN and south_visits >= 2:
					south_port = port
					return open_scene("rudolf_intro", port, slot)
				if slot != TAVERN and south_visits < 2:
					chase_seed = (chase_seed * CHASE_RNG_MULTIPLIER + 1) & CHASE_RNG_MASK
					var roll := ((chase_seed >> 8) & 0x7FFF) % 10
					chase_pending = roll == 0 and tick >= FIRST_CHASE_TICK and tick <= LAST_CHASE_TICK
					return open_scene("south_arrival", port, slot)
		COUNCIL:
			if port == south_port and slot == PIER:
				rendezvous_day = day + 1
				return open_scene("council", port, slot)
		DEPARTURE:
			if port == south_port and slot == PIER:
				return departure_warning(port, tick, day)
		RETURN_LISBON:
			if port == LISBON and slot == MANOR:
				return open_scene("ending", port, slot)
	return false


func depart(port: int, tick: int, day: int) -> bool:
	if stage != DEPARTURE:
		return not is_sea_scene() and scene.is_empty()
	if port != south_port:
		return true
	if not scene.is_empty():
		return false
	if departure_warning(port, tick, day):
		return false
	stage = SEEK_ALLIES
	return true


func departure_warning(port: int, tick: int, day: int) -> bool:
	if day < rendezvous_day:
		return open_scene("wait_morning", port, PIER)
	if tick < FIRST_DEPARTURE_TICK:
		return open_scene("too_early", port, PIER)
	if tick > LAST_DEPARTURE_TICK:
		rendezvous_day = day + 1
		return open_scene("too_late", port, PIER)
	return false


func encounter(fleet_id: int) -> bool:
	if not scene.is_empty() or is_battle():
		return false
	if stage == SEEK_ALLIES and fleet_id >= 15 and fleet_id <= 19:
		return open_scene("alliance")
	if stage == SEEK_MARTINEZ and fleet_id >= 60 and fleet_id <= 69:
		return open_scene("martinez" if retreats == 0 else "martinez_rematch")
	return false


func is_duel() -> bool:
	return duel != null


func is_battle() -> bool:
	return stage == SEEK_MARTINEZ and battle_active


func is_sea_scene() -> bool:
	return is_battle() or SEA_STAGES.has(scene)


func is_complete() -> bool:
	return stage == COMPLETE


func maneuver_to_edge() -> bool:
	if not is_battle() or at_battle_edge:
		return false
	edge_steps_remaining -= 1
	return true


func battle_ended(outcome: String, left_tactical_map := false) -> bool:
	if not is_battle() or (outcome == "retreat" and not (at_battle_edge or left_tactical_map)):
		return false
	match outcome:
		"win":
			_fill_prizes()
			open_scene("victory")
		"retreat", "draw":
			retreats += 1
		"loss":
			stage = LOST
			open_scene("lost")
		_:
			return false
	battle_active = false
	edge_steps_remaining = 0
	return true


func text(player_names: Array = Dialogue.DEFAULT_NAMES) -> String:
	if not LINES.has(scene):
		return ""
	return Dialogue.text("finale", scene, page, LINES[scene][page], player_names)


func script_message_id() -> String:
	return Dialogue.message_id("finale", scene, page)


func actions() -> Array[Dictionary]:
	if is_duel():
		var choices: Array[Dictionary] = []
		var cards: Array[Dictionary] = duel.snapshot().cards
		for index in cards.size():
			choices.append({"id": "card_%d" % index, "label": "%s %d" % [cards[index].action, cards[index].value]})
		return choices
	if scene == "prize_pick" and not captured.is_empty():
		var options: Array[Dictionary] = [{"id": "finale_prize_skip", "label": "放弃收编"}]
		for index in captured.size():
			options.append({"id": "finale_prize_%d" % index,
				"label": "收编%s（候选第 %d 艘，船况 %d）" % [captured[index].name, index + 1, int(captured[index].hull)]})
		return options
	if scene.is_empty():
		return []
	return [{"id": "finale_next", "label": "继续"}]


func prize_summary() -> String:
	if captured.is_empty():
		return ""
	return "已收编 %d / %d 艘，尚有 %d 艘候选" % [prizes_taken, PRIZE_LIMIT, captured.size()]


func _fill_prizes() -> void:
	captured.clear()
	prizes_taken = 0
	for index in PRIZE_COUNT:
		captured.append({"id": "martinez-prize-%d" % index, "name": PRIZE_NAME,
			"hull": PRIZE_HULL, "crew": PRIZE_CREW, "guns": PRIZE_GUNS, "ammo": PRIZE_AMMO})


func advance(action: String, weapon: String = "", armor := 0, attributes: Dictionary = {}, host = null, ship_name_input := "") -> String:
	if is_duel():
		if action not in ["card_0", "card_1", "card_2", "card_3", "card_4", "card_5"]:
			return ""
		duel.choose(int(action.get_slice("_", 1)))
		var result: String = duel.snapshot().result
		if not result.is_empty():
			duel = null
			open_scene("rudolf_win" if result == "win" else "rudolf_loss", south_port, TAVERN)
		return ""
	if scene.is_empty():
		return ""
	if scene == "prize_pick":
		return _resolve_prize_pick(action, host, ship_name_input)
	if action != "finale_next":
		return ""
	page += 1
	if page < LINES[scene].size():
		return ""
	var completed := scene
	var completed_port := scene_port
	var completed_slot := scene_slot
	scene = ""
	page = 0
	scene_port = -1
	scene_slot = -1
	match completed:
		"prize_notice":
			open_scene("prize_pick")
		"prize_taken":
			if prizes_taken < PRIZE_LIMIT and not captured.is_empty():
				open_scene("prize_pick")
			else:
				stage = RETURN_LISBON
		"prize_full":
			stage = RETURN_LISBON
		"letter":
			stage = SAKAI_VISIT
		"letter_manor":
			return "exterior"
		"sakai_enrico":
			stage = SOUTH_AMERICA
			return "exterior"
		"south_arrival":
			south_visits = 1
			if chase_pending:
				chase_pending = false
				open_scene("street_chase", completed_port, completed_slot)
		"street_chase":
			south_visits = 2
		"rudolf_intro":
			duel = Duel.new(-1, attributes.merged({"equipped_weapon": weapon, "armor": armor}, true), "rudolf")
			return "finale_duel"
		"rudolf_win", "rudolf_loss":
			open_scene("rescue", completed_port, completed_slot)
		"rescue":
			stage = COUNCIL
			return "exterior"
		"council":
			stage = DEPARTURE
			return "exterior"
		"wait_morning", "too_early", "too_late":
			return "exterior"
		"alliance":
			stage = SEEK_MARTINEZ
		"martinez", "martinez_rematch":
			battle_active = true
			edge_steps_remaining = BATTLE_EDGE_MOVES
			return "finale_battle"
		"victory":
			open_scene("prize_notice")
		"ending":
			open_scene("epilogue", LISBON, MANOR)
		"epilogue":
			stage = COMPLETE
			return "finale_complete"
		"lost":
			return "finale_lost"
	return ""


func _resolve_prize_pick(action: String, host, ship_name_input: String) -> String:
	if action == "finale_prize_skip":
		captured.clear()
		prizes_taken = 0
		scene = ""
		page = 0
		stage = RETURN_LISBON
		return ""
	if not action.begins_with("finale_prize_"):
		return ""
	var selection := action.trim_prefix("finale_prize_")
	var index := selection.to_int()
	if selection != str(index) or index < 0 or index >= captured.size() or host == null:
		return ""
	if not host.receive_prize(captured[index], ship_name_input):
		return ""
	captured.remove_at(index)
	prizes_taken += 1
	if prizes_taken >= PRIZE_LIMIT or captured.is_empty():
		open_scene("prize_full")
	else:
		open_scene("prize_taken")
	return ""


func save_state() -> Dictionary:
	var data := {"stage": stage, "scene": scene, "page": page, "port": scene_port, "slot": scene_slot,
		"south_port": south_port, "south_visits": south_visits, "rendezvous_day": rendezvous_day,
		"chase_seed": chase_seed, "chase_pending": chase_pending,
		"battle_active": battle_active, "edge_steps_remaining": edge_steps_remaining, "retreats": retreats}
	if not captured.is_empty():
		data["captured"] = captured.duplicate(true)
		data["prizes_taken"] = prizes_taken
	if is_duel():
		data["duel"] = duel.save_state()
	return data


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var next_stage: Variant = data.get("stage")
	var next_scene: Variant = data.get("scene")
	var next_page: Variant = data.get("page")
	var next_port: Variant = data.get("port")
	var next_slot: Variant = data.get("slot")
	var next_south: Variant = data.get("south_port")
	var next_visits: Variant = data.get("south_visits")
	var next_chase_seed: Variant = data.get("chase_seed", LEGACY_CHASE_SEED)
	var next_chase_pending: Variant = data.get("chase_pending", false)
	var next_day: Variant = data.get("rendezvous_day")
	var next_active: Variant = data.get("battle_active")
	var next_edge: Variant = data.get("edge_steps_remaining")
	var next_retreats: Variant = data.get("retreats")
	if not valid_integer(next_stage, WAITING, LOST) or not next_scene is String or not next_active is bool:
		return false
	if not valid_integer(next_port, -1, 129) or not valid_integer(next_slot, -1, 11):
		return false
	if not valid_integer(next_south, -1, SOUTH_LAST) or (next_south != -1 and next_south < SOUTH_FIRST):
		return false
	if not valid_integer(next_visits, 0, 2) or not valid_integer(next_day, -1, 1000000):
		return false
	if not valid_integer(next_chase_seed, 0, CHASE_RNG_MASK) or not next_chase_pending is bool:
		return false
	if next_chase_pending and (next_scene != "south_arrival" or next_visits >= 2):
		return false
	if not valid_integer(next_edge, 0, BATTLE_EDGE_MOVES) or not valid_integer(next_retreats, 0, 1000000):
		return false
	if next_active and (next_stage != SEEK_MARTINEZ or not next_scene.is_empty()):
		return false
	if (not next_active and next_edge != 0) or (next_stage < DEPARTURE and next_retreats != 0):
		return false
	if (next_stage < SOUTH_AMERICA and next_visits != 0) or (next_stage >= COUNCIL and next_south == -1):
		return false
	if (next_stage < COUNCIL and next_day != -1) or (next_stage >= DEPARTURE and next_day < 0):
		return false
	if next_scene.is_empty():
		if not valid_integer(next_page, 0, 0) or next_port != -1 or next_slot != -1:
			return false
	elif not LINES.has(next_scene) or not valid_integer(next_page, 0, LINES[next_scene].size() - 1):
		return false
	elif ROOM_STAGES.has(next_scene):
		if ROOM_STAGES[next_scene] != next_stage or not valid_room(next_scene, int(next_port), int(next_slot), int(next_south)):
			return false
	elif SEA_STAGES.get(next_scene, -1) != next_stage or next_port != -1 or next_slot != -1:
		return false
	var next_captured: Variant = data.get("captured", [])
	var next_prizes: Variant = data.get("prizes_taken", 0)
	if not next_captured is Array or next_captured.size() > PRIZE_COUNT:
		return false
	if not valid_integer(next_prizes, 0, PRIZE_LIMIT):
		return false
	var restored_captured: Array[Dictionary] = []
	for entry: Variant in next_captured:
		if not entry is Dictionary or not entry.get("id", "") is String:
			return false
		restored_captured.append(entry.duplicate(true))
	if next_scene == "prize_pick" and restored_captured.is_empty():
		return false
	var next_duel: Duel
	if data.has("duel"):
		if next_stage != SOUTH_AMERICA or not next_scene.is_empty() or next_south < SOUTH_FIRST or not data.duel is Dictionary:
			return false
		next_duel = Duel.new(0, {}, "rudolf")
		if not next_duel.restore_state(data.duel) or not next_duel.snapshot().result.is_empty():
			return false
	stage = int(next_stage)
	scene = next_scene
	page = int(next_page)
	scene_port = int(next_port)
	scene_slot = int(next_slot)
	south_port = int(next_south)
	south_visits = int(next_visits)
	chase_seed = int(next_chase_seed)
	chase_pending = next_chase_pending
	rendezvous_day = int(next_day)
	battle_active = next_active
	edge_steps_remaining = int(next_edge)
	retreats = int(next_retreats)
	duel = next_duel
	captured = restored_captured
	prizes_taken = int(next_prizes)
	return true


func open_scene(name: String, port := -1, slot := -1) -> bool:
	scene = name
	page = 0
	scene_port = port
	scene_slot = slot
	return true


func is_south_port(port: int) -> bool:
	return port >= SOUTH_FIRST and port <= SOUTH_LAST


func valid_room(name: String, port: int, slot: int, mission_port: int) -> bool:
	match name:
		"letter": return port == LISBON and slot == GUILD
		"letter_hint": return port == LISBON and slot == TAVERN
		"letter_manor", "ending", "epilogue": return port == LISBON and slot == MANOR
		"sakai_hint": return port == SAKAI and slot >= 0 and slot != MANOR
		"sakai_enrico": return port == SAKAI and slot == MANOR
		"south_arrival", "street_chase": return is_south_port(port) and slot >= 0 and slot != TAVERN
		"rudolf_intro", "rudolf_win", "rudolf_loss", "rescue": return port == mission_port and is_south_port(port) and slot == TAVERN
		"council", "wait_morning", "too_early", "too_late": return port == mission_port and is_south_port(port) and slot == PIER
	return false


func valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) \
		and value >= minimum and value <= maximum
