extends RefCounted
## Private goodwill belongs to a single house. National and personal
## standing are settled independently, even under a valid letter of marque.
const Rules=preload("res://voyage_rules.gd")
const WEIGHTS:={"守成":110,"逐利":115,"开拓":120,"争雄":130,"称霸":150}
const STEP:=10

static func threshold()->int:
	return Rules.integer("商会/union/goodwill",80)

static func minimum()->int:
	return Rules.integer("商会/union/share",20)

static func goodwill(b,id:String)->int:
	# Prior games record introductions, including completed ship plans.
	var legacy:=mini(100,STEP*int(b.state.partners.get(id,0)))
	return int(b.state.get("goodwill",{}).get(id,legacy))

static func earn(b,id:String)->int:
	var old:=goodwill(b,id)
	b.state.partners[id]=int(b.state.partners.get(id,0))+1
	var value:=mini(100,old+STEP)
	b.state.get_or_add("goodwill",{})[id]=value
	return value-old

static func cost()->int:
	return Rules.integer("商会/union/raid",30)

static func attack(b,id:String)->int:
	var old:=goodwill(b,id)
	b.state.partners[id]=maxi(0,int(b.state.partners.get(id,0))-1)
	var value:=maxi(0,old-cost())
	b.state.get_or_add("goodwill",{})[id]=value
	return old-value

static func valid(b,d:Dictionary)->bool:
	var values:Variant=d.get("goodwill",{})
	if not values is Dictionary or values.size()>b.firms.size():return false
	for id in values:
		if not d.partners.has(id) or not b.firms.has(id) or not b._num(values[id],100):return false
		values[id]=int(values[id])
	return true

static func rival(g,id:String)->Dictionary:
	var b=g.merchant_board
	var nation:int=b.Raids.FLAGS.find(b.firms[id].flag)
	return {"nation":nation,"war":g.merchant_realm.hostile(nation)}

static func warning(g,id:String)->String:
	var b=g.merchant_board
	var a:=rival(g,id)
	var p:Dictionary=b.Raids.policy(g,a.nation,a.war)
	var bits:=PackedStringArray()
	bits.append(("持证" if p.writ!="" else "受命" if a.war else "无证")+"·"+p.name)
	if p.trade>0:bits.append("商业声望−%d"%p.trade)
	if p.foreign>0:bits.append("对方好感−%d"%p.foreign)
	if p.home<0:bits.append("本国好感%d"%p.home)
	if p.home>0:bits.append("胜后本国+%d"%p.home)
	var lost:=mini(goodwill(b,id),cost())
	if lost>0:bits.append("商会友好−%d"%lost)
	return "　".join(bits)

static func reward(g,id:String)->String:
	var b=g.merchant_board
	var a:=rival(g,id)
	var p:Dictionary=b.Raids.policy(g,a.nation,a.war)
	var receipt:=""
	if p.home>0:
		var favor:int=g.diplomacy.adjust_merchant_standing(g.country_id,p.home)
		if favor>0:receipt+="本国好感 +%d。"%favor
	if a.war:receipt+=g.merchant_realm._credit("shipping")
	return receipt

static func mutual_war(g,id:String)->bool:
	var b=g.merchant_board
	var a:=rival(g,id)
	if a.war or b.World.Wars.fighting(b,g.country_id,a.nation):return true
	var members:Array=b.state.world.rivalry.get("members",[])
	return id in members and "self" in members

static func ask(b,id:String,n:int,seats:int,friendly:int)->int:
	# A share of historical outfitting cost, not the cash in the owner's
	# purse. This is paid to the outgoing partners, not plunder for the victor.
	var amount:=Rules.integer("商会/union/base",50000)
	for i in range(2,n+1):amount+=roundi(b.fleet_price(i)*0.40)
	amount+=seats*Rules.integer("商会/union/chair",40000)
	var steps:=clampi(floori((friendly-threshold())/10.0),0,2)
	return maxi(100,ceili(amount*(1.0-0.1*steps)/100.0)*100)

static func offer(g,id:String)->Dictionary:
	var b=g.merchant_board
	if not b.active() or not b.firms.has(id) or b.absorbed(id) or not b.acquainted(id):return {}
	var port:int=g.current_port_id()
	var zone:int=b.region(port)
	if zone<0:return {}
	var home:int=b.region(int(b.firms[id].home_id))
	var local:Dictionary=b.ranking(home)
	var share:=int(local.scores.get("self",0))
	var total:int=local.total
	# Do not allow an uncharted rival empire to be bought cheaply. Never
	# disclose a hidden port, its share or an undiscovered firm's identity.
	var firms:={"self":true}
	firms[id]=true
	var scores:Dictionary=b.strength_table({"firms":firms,"zones":range(b.Data.data.regions.size())})
	var mine:int=scores.self.score
	var other:int=scores[id].score
	var ratio:int=Rules.integer("商会/union/"+b.policy(id),int(WEIGHTS[b.policy(id)]))
	var required:=maxi(1,ceili(other*ratio/100.0))
	var friendly:=goodwill(b,id)
	var fleets:int=b.owned_slots(id).size()
	var seats:int=b.state.chairs.values().count(id)
	var price:=ask(b,id,fleets,seats,friendly)
	var until:int=b.Showdown.rest(b,id)
	var needed:=maxi(0,threshold()-friendly)
	var issue:=""
	if not g._can_use_merchant_counter(6):issue="请到公会洽谈合并。"
	elif not b.Showdown.mark(b).is_empty():issue="已有战书在身，先到公会撤回。"
	elif not g._story_quiet() or not b.state.engagement.is_empty() or g.fleet_battle!=null:issue="眼下无法商谈合并。"
	elif mutual_war(g,id):issue="双方正在交战，须待和谈。"
	elif until>0:issue="决战后休战，尚余 %d 天。"%until
	elif b.Raids.heat(b,id)>0:issue="商船遇袭，须等对方平息怒气。"
	elif b.Surrender.busy(b,id):issue="先结清或退回双方货单，转运须等到港。"
	elif friendly<threshold():issue="再交 %d 单合作货物，可请会长议事。"%ceili(needed/float(STEP))
	elif zone!=home:issue="请到对方母港所在的经营区签约。"
	elif g.realm_port_blocked(port) or g.trade_convoys.resident_target(b,port)<0:issue="本港无法设立贸易驻队。"
	elif share*100<minimum()*total:issue="本会在该区的份额尚不足 %d%%。"%minimum()
	elif mine<required:issue="对方尚不愿让出商号，须再壮大本会。"
	elif g.balance<price:issue="现款尚缺 %d 金。"%[price-g.balance]
	return {"id":id,"port":port,"home":home,"friendly":friendly,"seats":seats,"fleets":fleets,
		"share":share,"total":total,"mine":mine,"other":other,"ratio":ratio,"required":required,
		"price":price,"capital":Rules.integer("商会/showdown/capital",12000),"issue":issue}

static func accept(g,quote:Dictionary)->bool:
	if quote.is_empty() or quote.get("issue","")!="":return false
	var id:String=quote.get("id","")
	if offer(g,id)!=quote:return false
	var b=g.merchant_board
	if not g.trade_convoys.enroll_local(g,id,quote.port,quote.capital):return false
	g.balance-=int(quote.price)
	b.state.world.absorbed[id]["settlement"]=int(quote.price)
	g.last_receipt="与%s商会合并，付安置金 %d 金。%s率驻队在%s经营。"%[b.label(id),quote.price,b.president(id).name,b.Map.data[quote.port].name]
	b.World.flash(b,g,g._bank_elapsed_days,g.last_receipt)
	return true
