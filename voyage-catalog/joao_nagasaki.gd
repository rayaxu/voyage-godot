extends RefCounted

const Dialogue := preload("res://joao_dialogue.gd")

enum {WAITING, TO_NAGASAKI, COMPLETE}

const FAME_REQUIRED := 30000
const DEPARTURE_FAME := 1000
const LISBON := 0
const SAKAI := 98
const NAGASAKI := 99
const LAST_REQUEST_PORT := 93
const TAVERN := 1
const PIER := 3
const PALACE := 5
const MANOR := 7

const LINES := {
	"request": [
		"恩里科　提督，冒昧打扰。我有一件事想求您。",
		"约翰　怎么了，恩里科？突然这么客气。",
		"恩里科　我今天是以传教士的身份来求您。",
		"恩里科　这些年随您航海，对我而言意义非凡。",
		"恩里科　我亲眼见到了中东和非洲，也在大大小小的港口增长了见识。",
		"恩里科　可我一时只顾着高兴，险些忘了最要紧的事。我原来是要去日本传教的。",
		"恩里科　说实话，我舍不得和大家分开，所以一直开不了口。如今也该作个了断了。",
		"恩里科　提督，请您带我去日本吧。",
		"约翰　好。我们说好了的。虽然舍不得你，到底还是要送你去。",
		"洛克　日本有一座叫长崎的港。我们送您到那儿吧。",
		"恩里科　叫您为我的私事费心了。",
	],
	"lisbon_manor": [
		"马尔科　约翰少爷，欢迎回来。",
		"约翰　下一趟航海要送恩里科去长崎。这回我们恐怕要很久才能回来。",
		"恩里科　马尔科先生，承蒙您多方照顾。",
		"马尔科　是吗？那可真叫人舍不得。",
	],
	"lisbon_palace": [
		"侍从　约翰先生，欢迎您。",
		"约翰　能让我见见阿尔贝托王子吗？",
		"侍从　请稍候。",
		"阿尔贝托　约翰，怎么来了？",
		"约翰　下一趟航海，我们要送恩里科去日本的长崎。",
		"恩里科　这恐怕就是我向殿下辞行的最后一面了。",
		"阿尔贝托　是吗？那可真叫人舍不得。",
	],
	"lisbon_tavern": [
		"卡洛塔　约翰先生，您回来啦。",
		"约翰　卡洛塔，下一趟航海，我们要送恩里科去日本的长崎。",
		"恩里科　承蒙您多方照顾。",
		"卡洛塔　是吗？那可真叫人舍不得。",
		"恩里科　露琪亚小姐的事，我到了日本也会留心打听。",
		"恩里科　一有消息，我就托过往的航海者捎信。",
		"卡洛塔　谢谢您还惦记着她。",
	],
	"captain_warning": [
		"恩里科　提督，临别前，请另选一位船长接管我负责的船，或者把船卖掉。",
		"约翰　好，这个容易。",
	],
	"farewell": [
		"恩里科　提督，多谢您一路照顾。",
		"恩里科　我这就踏上传教之旅。也许很久不能见面了，祝您一路顺风。",
		"洛克　唉，他这就走了。",
		"约翰　是啊。以后船上少了他，真会让人觉得寂寞。",
	],
	"home_blessing": [
		"管家马尔科　少爷，欢迎回来。",
		"法雷尔公爵夫人　千万别勉强自己。愿主保佑你。",
	],
	"lucia_inquiry": [
		"卡洛塔　找到露琪亚了吗？",
		"约翰　还没有……她一定会平安无事的。请打起精神来。",
		"洛克　掌柜的，愁眉苦脸可不像您呀！",
		"卡洛塔　露琪亚的事，拜托您了。",
	],
	"nagasaki_tavern": [
		"约翰　这就是长崎啊。真是座有风情的港，住在这里想必也不错。",
		"洛克　莱昂公爵在您这般年纪时，常来这座港。",
		"洛克　这儿有一种很好喝的酒叫清酒，也能喝到朗姆酒呢。",
		"恩里科　这里的人看起来都很和善。他们一定肯听我讲上帝的教诲。",
	],
}

var stage := WAITING
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1


func enter(port: int, slot: int, adventure_fame: int, massawa_complete: bool, enrico_captain := false) -> bool:
	if not massawa_complete or not scene.is_empty():
		return false
	var next_scene := ""
	match stage:
		WAITING:
			if port == LISBON and slot == MANOR:
				next_scene = "home_blessing"
			elif port == LISBON and slot == TAVERN:
				next_scene = "lucia_inquiry"
			elif port > LISBON and port <= LAST_REQUEST_PORT and slot == TAVERN and adventure_fame >= FAME_REQUIRED:
				next_scene = "request"
		TO_NAGASAKI:
			if port == NAGASAKI:
				if slot == PIER:
					next_scene = "captain_warning" if enrico_captain else "farewell"
				elif slot >= 0:
					next_scene = "nagasaki_tavern"
			elif port == LISBON:
				match slot:
					TAVERN: next_scene = "lisbon_tavern"
					PALACE: next_scene = "lisbon_palace"
					MANOR: next_scene = "lisbon_manor"
	if next_scene.is_empty():
		return false
	scene = next_scene
	scene_port = port
	scene_slot = slot
	return true


func is_japan_unlocked() -> bool:
	return stage >= TO_NAGASAKI


func text(player_names: Array = Dialogue.DEFAULT_NAMES) -> String:
	if not LINES.has(scene):
		return ""
	return Dialogue.text("nagasaki", scene, page, LINES[scene][page], player_names)


func script_message_id() -> String:
	return Dialogue.message_id("nagasaki", scene, page)


func actions() -> Array[Dictionary]:
	if scene.is_empty():
		return []
	return [{"id": "nagasaki_next", "label": "继续"}]


func advance(action: String) -> String:
	if action != "nagasaki_next" or scene.is_empty():
		return ""
	page += 1
	if page < LINES[scene].size():
		return ""
	var completed := scene
	scene = ""
	page = 0
	scene_port = -1
	scene_slot = -1
	match completed:
		"request":
			stage = TO_NAGASAKI
			return "japan_unlocked"
		"farewell":
			stage = COMPLETE
			return "enrico_departed"
		"captain_warning", "lisbon_manor":
			return "exterior"
	return ""


func save_state() -> Dictionary:
	return {"lisbon_revision": 1, "stage": stage, "scene": scene, "page": page, "port": scene_port, "slot": scene_slot}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var next_stage: Variant = data.get("stage")
	var next_scene: Variant = data.get("scene")
	var next_page: Variant = data.get("page")
	var next_port: Variant = data.get("port")
	var next_slot: Variant = data.get("slot")
	if not valid_integer(next_stage, WAITING, COMPLETE) or not next_scene is String:
		return false
	if not valid_integer(next_port, -1, 129) or not valid_integer(next_slot, -1, 11):
		return false
	if next_scene == "lisbon_tavern" and not data.has("lisbon_revision"):
		if not valid_integer(next_page, 0, 5): return false
		if int(next_page) == 5: next_page = 6
	if next_scene.is_empty():
		if not valid_integer(next_page, 0, 0) or next_port != -1 or next_slot != -1:
			return false
	elif not LINES.has(next_scene) or not valid_integer(next_page, 0, LINES[next_scene].size() - 1):
		return false
	elif not valid_context(int(next_stage), next_scene, int(next_port), int(next_slot)):
		return false
	stage = int(next_stage)
	scene = next_scene
	page = int(next_page)
	scene_port = int(next_port)
	scene_slot = int(next_slot)
	return true


func valid_context(current_stage: int, current_scene: String, port: int, slot: int) -> bool:
	if current_scene == "request":
		return current_stage == WAITING and port > LISBON and port <= LAST_REQUEST_PORT and slot == TAVERN
	if current_scene == "home_blessing":
		return current_stage == WAITING and port == LISBON and slot == MANOR
	if current_scene == "lucia_inquiry":
		return current_stage == WAITING and port == LISBON and slot == TAVERN
	if current_stage != TO_NAGASAKI:
		return false
	match current_scene:
		"farewell", "captain_warning": return port == NAGASAKI and slot == PIER
		"nagasaki_tavern": return port == NAGASAKI and slot >= 0 and slot != PIER
		"lisbon_tavern": return port == LISBON and slot == TAVERN
		"lisbon_palace": return port == LISBON and slot == PALACE
		"lisbon_manor": return port == LISBON and slot == MANOR
	return false


func valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) \
		and value >= minimum and value <= maximum
