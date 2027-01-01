extends RefCounted
## Only the input layer deals in physical button numbers. The existing
## screens continue to receive their original, context-sensitive commands.
const FILE := "user://key_bindings.json"
const NONE := -1
const LT := 100
const RT := 101
const GROUPS := ["基本操作", "航海与港口", "系统与翻页", "海战与图鉴", "手柄"]
const PAGES := [
	["up","down","left","right","ok","back","menu","orders","space","act"],
	["look","stop","records","info","flag","directory","tavern","depart","prev","next"],
	["system","editor","save","load","art","ocean","light","home","end","group"],
	["nw","north","ne","west","east","sw","south","se","anchor","menu"],
	["accept","cancel","command","inspect","previous","following","start","speed","quick_save","quick_load",
	 "pad_up","pad_down","pad_left","pad_right","furl","logbook","ships","flagship","display","scribe"]
]
# Title, original game key, secondary default, contextual help. Commands
# that differ at sea or in combat (e.g. Space/Enter, Tab/B) stay distinct.
const KEYS := {
	"up":["向上／向北",KEY_UP,KEY_W,"向北航行、向上行走或移动光标。"],
	"down":["向下／向南",KEY_DOWN,KEY_S,"向南航行、向下行走或移动光标。"],
	"left":["向左／向西",KEY_LEFT,KEY_A,"向西航行、向左行走或移动光标。"],
	"right":["向右／向东",KEY_RIGHT,KEY_D,"向东航行、向右行走或移动光标。"],
	"ok":["确认",KEY_ENTER,KEY_KP_ENTER,"选择、继续对白、靠岸或确认海战指令。"],
	"back":["取消",KEY_ESCAPE,NONE,"关闭当前窗口。自由行动时可呼出指令。"],
	"menu":["指令／海战换舰",KEY_TAB,NONE,"海战中切换舰船或攻击方式，按住 Shift 反向切换。"],
	"orders":["指令／退出指令",KEY_B,NONE,"打开指令，在十字指令或确认手势中返回。"],
	"space":["靠岸／收帆",KEY_SPACE,NONE,"能靠岸时靠岸，否则收帆。菜单中也可确认。"],
	"act":["交谈／调查",KEY_E,NONE,"在港内与面前的人或设施互动。资料库中切换到下一类。"],
	"look":["瞭望",KEY_C,NONE,"航行中瞭望，在十字指令里执行选项，在舰船图鉴里切换对照。"],
	"stop":["收帆停船",KEY_X,NONE,"海上收帆，即使靠近港口也不自动上岸。"],
	"records":["海上资料",KEY_V,NONE,"航行中打开或收起资料指令。"],
	"info":["舰船／港口情报",KEY_I,NONE,"航行中或出港前查看船只，在街上查看当地情报。"],
	"flag":["设为旗舰／码头",KEY_F,NONE,"在船只资料中更换旗舰。港区可用时打开码头。"],
	"directory":["港口导览",KEY_M,NONE,"在港区打开或关闭设施目录。"],
	"tavern":["酒馆",KEY_L,NONE,"在港区可用时打开酒馆。"],
	"depart":["出港／上一类",KEY_Q,NONE,"在港区可用时打开出港确认。资料库中切换到上一类。"],
	"prev":["上一页",KEY_PAGEUP,NONE,"切换日志、海图、行情及资料库页面。"],
	"next":["下一页",KEY_PAGEDOWN,NONE,"切换日志、海图、行情及资料库页面。"],
	"system":["系统菜单",KEY_F1,KEY_PAUSE,"自由行动时打开系统菜单，可进入游戏设置。"],
	"editor":["内容编辑",KEY_F4,NONE,"标题画面编辑开局方案，游戏中编辑本局副本。"],
	"save":["即时存档",KEY_F5,NONE,"写入当前船长的即时存档。可清除快捷键，避免误按。"],
	"load":["即时读档",KEY_F6,NONE,"读取当前船长的即时存档。可清除快捷键，避免误读。"],
	"art":["高清／像素",KEY_F8,NONE,"切换高清与原版像素画面。"],
	"ocean":["切换海面",KEY_F7,NONE,"高清画面切换海面样式，图鉴内切换预览。"],
	"light":["光照预览",KEY_F9,NONE,"高清画面预览不同时辰，不改变游戏时间。"],
	"home":["海图归位／首艘",KEY_HOME,NONE,"海图回到当前位置。图鉴跳到第一艘。"],
	"end":["图鉴末艘",KEY_END,NONE,"舰船图鉴跳到最后一艘。"],
	"group":["图鉴分类",KEY_G,NONE,"舰船图鉴切换船型分类。"],
	"nw":["海战光标／左上",KEY_KP_7,NONE,"海战中按指定方向移动光标。"],
	"north":["海战光标／上",KEY_KP_8,NONE,"海战中按指定方向移动光标。"],
	"ne":["海战光标／右上",KEY_KP_9,NONE,"海战中按指定方向移动光标。"],
	"west":["海战光标／左",KEY_KP_4,NONE,"海战中按指定方向移动光标。"],
	"east":["海战光标／右",KEY_KP_6,NONE,"海战中按指定方向移动光标。"],
	"sw":["海战光标／左下",KEY_KP_1,NONE,"海战中按指定方向移动光标。"],
	"south":["海战光标／下",KEY_KP_2,NONE,"海战中按指定方向移动光标。"],
	"se":["海战光标／右下",KEY_KP_3,NONE,"海战中按指定方向移动光标。"],
	"anchor":["图鉴停航／开航",KEY_P,NONE,"舰船图鉴内切换停航或开航预览。"]
}
# Last eight options translate to an existing keyboard command. No shortcut
# for loading/saving is assigned to a trigger or stick by default.
const PAD := {
	"accept":["确认",JOY_BUTTON_B,""], "cancel":["取消",JOY_BUTTON_A,""],
	"command":["指令",JOY_BUTTON_X,""], "inspect":["瞭望／情报",JOY_BUTTON_Y,""],
	"previous":["上页／上艘",JOY_BUTTON_LEFT_SHOULDER,""],"following":["下页／下艘",JOY_BUTTON_RIGHT_SHOULDER,""],
	"start":["系统菜单",JOY_BUTTON_START,""],"speed":["切换航速",JOY_BUTTON_BACK,""],
	"pad_up":["上",JOY_BUTTON_DPAD_UP,""], "pad_down":["下",JOY_BUTTON_DPAD_DOWN,""],
	"pad_left":["左",JOY_BUTTON_DPAD_LEFT,""], "pad_right":["右",JOY_BUTTON_DPAD_RIGHT,""],
	"quick_save":["即时存档",NONE,"save"], "quick_load":["即时读档",NONE,"load"],
	"furl":["收帆",NONE,"stop"], "logbook":["海上资料",NONE,"records"],
	"ships":["舰船／港情",NONE,"info"], "flagship":["设为旗舰",NONE,"flag"],
	"display":["高清／像素",NONE,"art"],"scribe":["内容编辑",NONE,"editor"]
}
const PAD_NAMES := {
	JOY_BUTTON_A:"× / A", JOY_BUTTON_B:"○ / B", JOY_BUTTON_X:"□ / X", JOY_BUTTON_Y:"△ / Y",
	JOY_BUTTON_LEFT_SHOULDER:"L1 / LB", JOY_BUTTON_RIGHT_SHOULDER:"R1 / RB",
	JOY_BUTTON_START:"Options / Start", JOY_BUTTON_BACK:"Share / Back",
	JOY_BUTTON_LEFT_STICK:"L3 / LS", JOY_BUTTON_RIGHT_STICK:"R3 / RS",
	JOY_BUTTON_DPAD_UP:"十字上", JOY_BUTTON_DPAD_DOWN:"十字下",
	JOY_BUTTON_DPAD_LEFT:"十字左", JOY_BUTTON_DPAD_RIGHT:"十字右",
	LT:"L2 / LT", RT:"R2 / RT"
}
const SPECIAL := {
	KEY_UP:"↑", KEY_DOWN:"↓", KEY_LEFT:"←", KEY_RIGHT:"→", KEY_ESCAPE:"Esc",
	KEY_ENTER:"Enter", KEY_SPACE:"空格", KEY_KP_ENTER:"小键盘 Enter", KEY_TAB:"Tab",
	KEY_PAGEUP:"PgUp", KEY_PAGEDOWN:"PgDn", KEY_HOME:"Home", KEY_END:"End",
	KEY_PAUSE:"Pause", KEY_INSERT:"Insert", KEY_KP_ADD:"小键盘 +", KEY_KP_SUBTRACT:"小键盘 -",
	KEY_KP_MULTIPLY:"小键盘 *", KEY_KP_DIVIDE:"小键盘 /", KEY_KP_PERIOD:"小键盘 ."
}

static func title(id:String)->String:
	return PAD[id][0] if PAD.has(id) else KEYS[id][0]

static func label(code:int,pad:=false)->String:
	if code==NONE:return "—"
	if pad:return PAD_NAMES.get(code,"—")
	if SPECIAL.has(code):return SPECIAL[code]
	if code>=KEY_KP_0 and code<=KEY_KP_9:return "小键盘 "+str(code-KEY_KP_0)
	if code>=32 and code<=126:return String.chr(code)
	return OS.get_keycode_string(code)

static func valid_key(code:int)->bool:
	return SPECIAL.has(code) or (code>=KEY_F1 and code<=KEY_F12) or \
		(code>=KEY_KP_0 and code<=KEY_KP_9) or (code>=KEY_A and code<=KEY_Z) or \
		(code>=KEY_0 and code<=KEY_9) or code in [KEY_COMMA,KEY_PERIOD,KEY_SLASH,KEY_SEMICOLON,KEY_APOSTROPHE,KEY_BRACKETLEFT,KEY_BRACKETRIGHT,KEY_BACKSLASH,KEY_MINUS,KEY_EQUAL,KEY_QUOTELEFT]

static func defaults()->Dictionary:
	var out:={}
	for id in KEYS:out[id]=[KEYS[id][1],KEYS[id][2]]
	for id in PAD:out[id]=[PAD[id][1]]
	return out

static func owner(data:Dictionary,pad:bool,code:int)->Array:
	if code!=NONE:
		for id in (PAD if pad else KEYS):
			var slot:int=data[id].find(code)
			if slot>=0:return [id,slot]
	return []

static func required(id:String)->bool:
	if PAD.has(id):return PAD[id][1]!=NONE
	return id not in ["save","load"]

static func change(data:Dictionary,id:String,slot:int,code:int)->Dictionary:
	# Return a candidate. Never overwrite a binding before confirmation.
	var pad:=PAD.has(id)
	var previous:int=data[id][slot]
	if previous==code:return {"note":"按键没有变化。"}
	if code!=NONE and not (PAD_NAMES.has(code) if pad else valid_key(code)):
		return {"note":"不支持这个按键。"}
	var other:=owner(data,pad,code)
	var draft:=data.duplicate(true)
	var note:=""
	if not other.is_empty():
		var peer:String=other[0]
		draft[peer][other[1]]=previous
		if peer!=id:
			if previous==NONE and required(peer) and draft[peer].all(func(n):return n==NONE):
				return {"note":"「%s」只剩这一个键。请先给它改键，或直接与主键互换。"%title(peer)}
			if previous==NONE:
				note="将 %s 从「%s」移给「%s」？"%[label(code,pad),title(peer),title(id)]
			else:
				note="与「%s」交换按键？　%s ↔ %s"%[title(peer),label(previous,pad),label(code,pad)]
	draft[id][slot]=code
	for act in [id] if other.is_empty() else [id,other[0]]:
		if draft[act][0]==NONE:
			var idx:int=draft[act].find_custom(func(n):return n!=NONE)
			if idx<0:
				if required(act):return {"note":"「%s」至少保留一个按键。"%title(act)}
				continue
			draft[act][0]=draft[act][idx]
			draft[act][idx]=NONE
	return {"layout":draft,"confirm":note}

static func legacy(prefs:ConfigFile)->Dictionary:
	var data:=defaults()
	if prefs.get_value("controller","circle",true)==false:
		data.accept=[JOY_BUTTON_A]
		data.cancel=[JOY_BUTTON_B]
	var aliases:={}
	for id in ["up","down","left","right","ok","back","menu","info","look","stop","records"]:
		var value=prefs.get_value("keys",str(KEYS[id][1]),KEY_NONE)
		if not value is int or not valid_key(value) or value in aliases.values():continue
		if not (value in range(KEY_A,KEY_Z+1) or value in range(KEY_0,KEY_9+1) or value in range(KEY_F2,KEY_F12+1)):continue
		if value in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_B,KEY_F4,KEY_I,KEY_C,KEY_X]:continue
		if id=="records" and value==KEY_V:continue
		aliases[id]=value
	for id in aliases:
		var code:int=aliases[id]
		var peer:=owner(data,false,code)
		if not peer.is_empty():
			# Old R17 aliases (e.g. F5 or V) won over newer hotkeys. Keep
			# them, giving the displaced shortcut a free, visible key.
			for spare in [KEY_F2,KEY_F3,KEY_F11,KEY_F12,KEY_J,KEY_K,KEY_N,KEY_O,KEY_R,KEY_U,KEY_Y,KEY_Z,KEY_H,KEY_T,KEY_0,KEY_9,KEY_8,KEY_7,KEY_6,KEY_5,KEY_4,KEY_3,KEY_2,KEY_1]:
				if not spare in aliases.values() and owner(data,false,spare).is_empty():
					data[peer[0]][peer[1]]=spare
					break
		if data[id][1]==NONE:data[id][1]=code
		else:data[id].append(code)
	return data

static func checked(raw:Variant)->Dictionary:
	if not raw is Dictionary or raw.size()!=KEYS.size()+PAD.size():return {}
	var parsed:={}
	var seen:={}
	for pad in [false,true]:
		seen.clear()
		for id in (PAD if pad else KEYS):
			var slots=raw.get(id)
			if not slots is Array or not (slots.size()==1 if pad else slots.size() in [2,3]):return {}
			parsed[id]=[]
			for value in slots:
				if not (value is int or value is float) or not is_finite(value) or value< -1 or value>0x1ffffff or int(value)!=value:return {}
				var n:=int(value)
				if n!=NONE:
					if seen.has(n) or not (PAD_NAMES.has(n) if pad else valid_key(n)):return {}
					seen[n]=true
				parsed[id].append(n)
			if parsed[id][0]==NONE and (required(id) or parsed[id].any(func(n):return n!=NONE)):return {}
	return parsed

static func read_file(path:String)->Dictionary:
	if not FileAccess.file_exists(path):return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>32768:return {}
	var json:=JSON.new()
	if json.parse(file.get_as_text())!=OK or not json.data is Dictionary or json.data.get("schema")!=1:return {}
	return checked(json.data.get("bindings"))

static func read_saved(prefs:ConfigFile,path:=FILE)->Dictionary:
	var values:=read_file(path)
	if not values.is_empty():return {"values":values,"notice":""}
	values=read_file(path+".bak")
	if not values.is_empty():return {"values":values,"notice":"已从备份恢复键位。请应用一次以修复设置文件。"}
	var notice:=""
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak"):
		notice="键位文件无法读取，已临时使用原有设置。"
	elif prefs.has_section("keys"):
		notice="已沿用旧附加键，请核对系统快捷键。"
	return {"values":legacy(prefs),"notice":notice}

static func write_saved(data:Dictionary,path:=FILE)->bool:
	if checked(data)!=data:return false
	var temp:=path+".new"
	var tmp:=FileAccess.open(temp,FileAccess.WRITE)
	if not tmp:return false
	tmp.store_string(JSON.stringify({"schema":1,"bindings":data},"\t"))
	tmp.close()
	if read_file(temp)!=data:return false
	var folder:=DirAccess.open(path.get_base_dir())
	if not folder:return false
	var key:=path.get_file()
	# Only replace a known-good backup with a checked, complete file.
	var backed:=not read_file(path).is_empty()
	if backed and folder.rename(key,key+".bak")!=OK:return false
	if folder.rename(key+".new",key)!=OK:
		if backed:folder.rename(key+".bak",key)
		return false
	return true

const TAG:=&"voyage_key_router"

static func router(node:Node):
	if is_instance_valid(node) and node.is_inside_tree() and node.get_viewport().has_meta(TAG):
		return node.get_viewport().get_meta(TAG)
	return null

static func hint(node:Node,id:String,brief:=false)->String:
	var route=router(node)
	var pad:=PAD.has(id)
	var code:int=route.values[id][0] if is_instance_valid(route) else (PAD[id][1] if pad else KEYS[id][1])
	var text:=label(code,pad)
	if not brief:return text
	if pad:
		text=text.get_slice(" / ",0).replace("十字上","↑").replace("十字下","↓").replace("十字左","←").replace("十字右","→")
	return text.replace("小键盘 ","Num").replace("Options","Start")

static func movement(node:Node)->Vector2:
	var route=router(node)
	if is_instance_valid(route):
		return route.walk_vector()
	var x:=int(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A))
	var y:=int(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W))
	return Vector2(x,y)
