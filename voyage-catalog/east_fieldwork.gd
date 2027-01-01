extends RefCounted
## Marginal notes in the two captains' books. Optional, tied to an actual
## passage and goods paid for at a counter, never to a calendar or a replay.
const GOAL:=12
var route:=-1
var origin:=-1
var article:=-1
var boxes:=0
var delivered:=0
var destination:=-1

func save_state()->Dictionary:
	return {"route":route,"origin":origin,"article":article,"boxes":boxes,
		"delivered":delivered,"destination":destination}

func restore(raw:Variant,id:String,step:int)->bool:
	if not raw is Dictionary:return false
	if raw.is_empty():return true
	var initial:=save_state()
	for key in initial:
		var value:Variant=raw.get(key)
		if not (value is int or value is float) or not is_finite(value) or value!=int(value):return false
	if raw.route< -1 or raw.route>1:return false
	if raw.route!=-1 and not ((id=="ming" and step>=5) or (id=="urano" and step>=12)):return false
	if raw.origin==-1:
		for key in initial:
			if key!="route" and raw[key]!=initial[key]:return false
	else:
		if id!="ming" or step<5:return false
		var data=preload("res://overseas_registry.gd").markets.data
		if raw.origin<0 or raw.origin>=data.ports.size() or raw.article<0 or raw.article>=data.names.size():return false
		if raw.boxes<0 or raw.delivered<0 or raw.delivered>GOAL or raw.boxes+raw.delivered>GOAL:return false
		if raw.boxes+raw.delivered==0:return false
		if raw.delivered==0:
			if raw.destination!=-1:return false
		elif raw.destination<0 or raw.destination>=data.ports.size() or raw.destination==raw.origin:return false
	for key in initial:set(key,int(raw[key]))
	return true

func transaction(game,port:int,good:int,buying:bool,count:int)->String:
	if game.captain_id!="ming" or game.east.step<5 or game.east.step>9 or count<=0 or delivered>=GOAL:return ""
	if buying:
		if boxes==0 and delivered==0:
			origin=port
			article=good
		if good==article and origin==port:boxes=mini(GOAL-delivered,boxes+count)
		return ""
	if good!=article or boxes==0:return ""
	var amount:=mini(boxes,count)
	boxes-=amount
	if origin==port:
		if delivered==0 and boxes==0:
			origin=-1
			article=-1
		return ""
	destination=port
	delivered+=amount
	if delivered<GOAL:return "寓西记下了两地的行价。账上已有 %d 箱。"%delivered
	var credit:int=game.economy.grant_trade_fame(100)
	return "李寓西把两地的收条贴进了《海国见闻录》。贸易声望 +%d。"%credit

func next_page(game,point:Vector2)->String:
	if route!=-1:return ""
	if game.captain_id=="ming" and game.east.step==5 and Rect2(765,505,158,95).has_point(point):return "shoal"
	if game.captain_id=="urano" and game.east.step==12 and game.east.first_choice>=0 and Rect2(1792,482,81,78).has_point(point):return "drift"
	return ""

func finish(game,kind:String,answer:int)->bool:
	if route!=-1 or answer not in [0,1] or not game.is_at_sea():return false
	if kind=="shoal" and game.captain_id=="ming" and game.east.step==5:pass
	elif kind=="drift" and game.captain_id=="urano" and game.east.step==12 and game.east.first_choice>=0:pass
	else:return false
	route=answer
	game.chart.fame+=clampi(50000-int(game.adventure_fame),0,100)
	return true

func journal_notes(game)->Dictionary:
	# Completed entries already have a permanent record on the encounters page.
	# Once the encounter window has passed it must never look like a new errand.
	var notes:={}
	if game.captain_id=="ming" and game.east.step in range(5,10):
		if route<0 and game.east.step==5:
			notes["测水"]="南下穿过南海时，留心浅滩。"
		if not game.east.malacca_invested and game.east.step<=6:
			notes["修泊位"]="在马六甲的交易所或造船厂投资一次。"
		if delivered<GOAL:
			if origin<0:
				notes["记货价"]="在一港买同一种货 %d 箱，运到别港卖出。"%GOAL
			else:
				var port:String=game._snapshot_port_name(origin)
				var cargo:String=game.MARKET_DATA.data.names[article]
				var rest:=GOAL-delivered-boxes
				if rest>0:
					notes["记货价"]="%s已售 %d/%d 箱。回%s再买 %d 箱，到别港卖出。"%[cargo,delivered,GOAL,port,rest]
				else:
					notes["记货价"]="%s已售 %d/%d 箱。把余下 %d 箱卖到%s以外的港口。"%[cargo,delivered,GOAL,port,boxes,port]
	if game.captain_id=="urano" and game.east.step==12 and game.east.first_choice>=0 and route<0:
		notes["断桨"]="留心牙买加近岸漂来的断桨。"
	return notes


func journal(game)->String:
	var notes:=journal_notes(game)
	if notes.is_empty():return ""
	return "\n可选见闻　"+"\n".join(notes.values())


static func story(kind:String)->Dictionary:
	if kind=="shoal":
		return {"field":kind,"title":"南海 · 一根测绳","room":"sakai_entry","lines":[
			["李寓西","急","光缙，水手又来讨铅了。昨日才领走一块，拿去做什么了？"],
			["李光缙","交","在你脚下呢。你摸摸，铅底下粘的什么？"],
			["李寓西","趋","烂泥。……这边还有几粒白沙。"],
			["李光缙","交","昨日还在泥底抛锚，今早一退潮，整片白沙都露出来了。旧图却画得跟海门一般宽。"],
			["李寓西","来","我在账簿里夹了张白纸。趁天色还亮，我们先测哪一头？"]],
			"options":["放小艇，量退潮时的水深","绕到背风处，找等潮的泊位"],
			"after":[[
				["李光缙","来","第三个结没入水里就喊我！……好，三寻。"],
				["李寓西","交","记下了。旁边再画条小船，省得吃水深的跟进来。"],
			["李光缙","交","把时辰也记上。涨潮再来量一回。"]
			],[
				["李寓西","趋","炊烟往南飘，湾里那几条船的旗子倒一动也不动。"],
				["李光缙","交","就是此处。把那两座山头画上。下回从海上望见两道山影叠在一处，便知该转向了。"],
			["李寓西","交","船户已经摇着桨来迎了。今晚就在湾里歇吧。"]
			]],"results":["记下退潮水深。南海救援时渔船每回合多行一格。冒险声望 +100，至上限为止。","记下候潮泊地。南海救援可多用两回合。冒险声望 +100，至上限为止。"]}
	return {"field":kind,"title":"牙买加 · 断桨","room":"sea","port":50,"lines":[
		["阿澄","迎","左舷漂来一截木头。哥，看上面那两道红漆！"],
		["浦野新八郎","追","是桨柄。……水里还有一截！"],
		["阿澄","追","那是只手！快停船！"],
		["浦野新八郎","救","小舟翻了，船底攀着两个孩子。一个还在踢水，另一个没动静了。"],
		["阿澄","迎","哥，浪又要过来了！"]],
		"options":["把船横过来给他们挡浪","顺流送去一只空水桶"],
		"after":[[
			["浦野新八郎","布","阿澄，抓紧缆绳！……现在，拉！"],
			["阿澄","救","小的脚肿成这样了。慢点，别碰他那只脚。"],
			["浦野新八郎","救","你弟弟在这里。来，把毯子拉到肩上。"]
		],[
			["阿澄","迎","抓住了！大的把弟弟托上去了。"],
			["浦野新八郎","救","我拽着你呢。手松开，先喘口气。"],
			["阿澄","救","毯子来了！一人一条，湿衣服先换下来。"]
		]],"results":["两个孩子裹着干毯子睡下了。冒险声望 +100，至上限为止。","兄弟俩指着北边的海湾，似乎认得回家的路。冒险声望 +100，至上限为止。"]}
