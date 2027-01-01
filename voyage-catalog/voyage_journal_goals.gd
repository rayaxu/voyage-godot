extends RefCounted

## Read-only journal headings for the six western campaigns. Read the last
## accepted stage, never enter a location or ask a story to roll an event.
## Don't print a port from a later stage, internal ticks, flags or odds.
const A=preload("res://ali_story.gd")
const O=preload("res://otto_story.gd")
const P=preload("res://pietro_story.gd")
const C=preload("res://catalina_story.gd")
const E=preload("res://ernst_story.gd")
const M=preload("res://joao_massawa.gd")
const N=preload("res://joao_nagasaki.gd")
const F=preload("res://joao_finale.gd")

static func current(g)->String:
	match g.captain_id:
		"joao":return _joao(g)
		"catalina":return _catalina(g)
		"otto":return _otto(g)
		"pietro":return _pietro(g)
		"ali":return _ali(g)
		"ernst":return _ernst(g)
	return ""

static func _ernst(g)->String:
	match g.ernst.stage:
		E.SEEK_MERCATOR:return "去阿姆斯特丹的地图工房找墨卡托。"
		E.AT_FIRST_PIER:return "到阿姆斯特丹港务所，动身测绘海岸。"
		E.SURVEYING:return "回阿姆斯特丹港务所。" if g.adventure_fame>=E.PAULA_FAME else "沿未测绘的海岸航行，带海图回工房报告。"
		E.WITH_PAULA,E.ATLAS_REPUTATION,E.ROYAL_ACADEMY:return "继续测绘远海，在海外港务所打听图册的消息。"
		E.ZIPANG_READY:return "返航途中，到东亚以外的港务所听听船员的消息。"
		E.SEEK_ZIPANG:return "往亚洲去，在港务所打听日本的方位。"
		E.VISIT_ZIPANG:return "到日本靠岸，拜访当地港务所。"
		E.ASK_PAULA:return "进日本港城，陪保拉寻找旧日的踪迹。"
		E.ASK_YELLOW_SEA:return "在东亚各港打听黄海的消息。"
		E.TRACE_YELLOW_RIVER:return "去东亚港务所打听黄河水道。"
		E.FIND_HOME:return "去%s的地图工房。"%g._snapshot_port_name(E.CHANG_AN)
		E.COMPLETE:return "测绘之旅已经结束。"
	return ""

static func _pietro(g)->String:
	var p=g.pietro
	match p.stage:
		P.CREDITORS:return "去热那亚的酒馆或港务所，打听债主的动静。"
		P.CAMILO:return "到热那亚酒馆找卡米洛。"
		P.SPONSOR:return "去里斯本的宅邸，找愿意资助航行的收藏家。"
		P.LISBON_OFFICE,P.STAFF_DEPARTURE:return "到里斯本港务所准备出航。"
		P.MEDAL_OFFER:return "带上 10000 金，在海外酒馆留意寻宝的消息。"
		P.FIND_MEDAL:return "带黄金徽章到港务所。" if P.MEDAL in g.inventory else "照藏宝图寻找黄金徽章。"
		P.STAFF_COMMISSION:return "回里斯本宅邸见收藏家。" if g.collector_port==0 and g.adventure_fame>=10000 else "探访村落，把见闻报给里斯本的收藏家。"
		P.ARABIAN_RUMOR:return "到阿拉伯海一带的酒馆打听圣杖。"
		P.FORTUNE_TELLER:return "去%s找占卜师。"%g._snapshot_port_name(p.fortune_port)
		P.GUARDIAN:return "去%s酒馆找守护人。"%g._snapshot_port_name(p.guardian_port)
		P.FIND_STAFF:return "带圣杖到%s酒馆。"%g._snapshot_port_name(74) if P.STAFF in g.inventory else "循线索寻找圣者之杖。"
		P.ZIPANG_MESSAGE:return "继续探险，靠岸后到港务所查收消息。"
		P.JAPAN:return "到日本两港的港务所打听消息。" if p.japan_flags==0 else "再到日本另一座港口问讯。"
		P.RESCUE:return "赶往%s港务所救人。"%g._snapshot_port_name(p.rescue_port)
		P.HOME:return "回里斯本宅邸复命。"
		P.COMPLETE:return "寻宝之旅已经结束。"
	return ""

static func _ali(g)->String:
	var a=g.ali
	if a.stage in [A.REPAY,A.FIRST_AUDIENCE] and a.noble_rank==0:
		if a.royal_errand:return "带十箱锡矿石到伊斯坦布尔王宫复命。"
		if a.royal_notice:return "苏丹传召，回伊斯坦布尔王宫。"
		if a.stage==A.FIRST_AUDIENCE:
			return "去外港的港务所打听苏丹的消息。" if g.economy.trade_fame>=500 else "继续经商，留意外港的消息。"
	match a.stage:
		A.REPAIRS:return "去伊斯坦布尔造船厂，问问修船要多少钱。"
		A.SUBSCRIPTIONS:
			var places:=PackedStringArray()
			for i in [1,2,4]:
				if not (a.funding&i):places.append({1:"酒馆",2:"港务所",4:"银行"}[i])
			return "去伊斯坦布尔造船厂领船。" if places.is_empty() else "在伊斯坦布尔筹措船款，尚须去"+"、".join(places)+"。"
		A.FIRST_SAIL:return "在伊斯坦布尔招足水手，备好补给后出海。"
		A.REPAY:
			var owed:=PackedStringArray()
			for slot in A.CREDITORS:
				if not (a.debts&A.CREDITORS[slot]):owed.append({1:"酒馆",2:"造船厂",3:"港务所",8:"银行"}[slot])
			return "跑商还债，伊斯坦布尔的"+"、".join(owed)+"还没结清。"
		A.FIRST_AUDIENCE:return "回伊斯坦布尔王宫觐见苏丹。"
		A.RUMORS:
			if a.rumor_flags&1:return "去港务所准备出海。"
			if not (a.rumor_flags&2):return "去伊斯坦布尔港务所打听战况。"
			return "继续行商，筹足 100 万金。"
		A.JOAO:return "与约翰在伊斯坦布尔港务所会合。" if a.joao_talked else "去伊斯坦布尔酒馆打听消息。"
		A.DECOY:return "挂上约翰的船帆，出港引开追兵。"
		A.LETTER:return "回伊斯坦布尔酒馆取信。" if a.letter_ready else "先在海上等候约翰的回信。"
		A.SAFA:return "回伊斯坦布尔酒馆报信。" if a.safa_found else "到巴士拉酒馆打听萨法。"
		A.THIRTY_ALLIES:return "回伊斯坦布尔银行。" if a.port_notice else "为奥斯曼争取三十座同盟港，再到港务所问讯。"
		A.BANK_ASSIGNMENT:return "去威尼斯总行见拉迪诺。"
		A.VENICE_PIER:return "到威尼斯港务所准备出航。"
		A.DUCHESS:return "到里斯本公爵府拜访公爵夫人。"
		A.LISBON_PIER:return "在里斯本港务所打听去向。"
		A.JAPAN:return "到堺港酒馆追查欠款。" if a.heard_sakai_clue else "到日本的港务所和酒馆打听欠款人的行踪。"
		A.REPAY_VENICE:return "带足 40 万金，回威尼斯银行交款。"
		A.SECOND_AUDIENCE:return "回伊斯坦布尔王宫面见苏丹。"
		A.FAMILY:return "到外地同盟港的酒馆打听战事。" if a.port_notice else "继续经商，在外港的港务所留意消息。"
		A.BASRA:return "去巴士拉酒馆。"
		A.HOUSE,A.HOMECOMING:return "回伊斯坦布尔酒馆。"
		A.QUOTE:return "去威尼斯银行问明宅邸的身价。"
		A.RAISE_FUNDS:return "为宅邸备足 %d 块金锭，去威尼斯银行。"%a.quotation
		A.COMPLETE:return "宅邸的事已办妥。"
	return ""

static func _otto(g)->String:
	var o=g.otto
	match o.stage:
		O.AUDIENCE:return "到伦敦王宫觐见国王。"
		O.YARD:return "到伦敦造船厂领船。"
		O.PIER:return "去伦敦港务所查看船只。"
		O.MATTHEW:return "去伦敦酒馆找马修。"
		O.SCOUT,O.LAUNCH:return "出海后与马修商议下一步。"
		O.SEVILLE:return "到塞维利亚酒馆打听军港的动静。"
		O.STEAL:return "去塞维利亚港务所，准备夺船。"
		O.PURSUER:return "进港打听追兵的下落。"
		O.FIRST_BATTLE:return "备好人手和火炮，在港外迎击追兵。"
		O.FIVE_THOUSAND:return "回伦敦酒馆见马修。" if g.piracy_fame>=5000 else "袭击敌舰，打响私掠舰队的名号。"
		O.GHOST,O.MARKET:return "到交易所打听幽灵船的消息。"
		O.MEETING:
			var left:int=o.due-g._bank_elapsed_days*48-g.seville_tick
			if left<=-4:return "回%s酒馆打听失约的消息。"%g._snapshot_port_name(o.meeting_port)
			return "去%s酒馆赴约。"%g._snapshot_port_name(o.meeting_port) if left<=0 else "到%s酒馆赴约，距约定时辰还有 %d 小时。"%[g._snapshot_port_name(o.meeting_port),ceili(float(left)/2)]
		O.INTELLIGENCE:
			if o.english and not o.informed and g.piracy_fame>=15000:return "回伦敦酒馆，听听新来的情报。"
			return "在海上继续作战，留意港务所的消息。"
		O.REPORT:return "留意港务所送来的军令。"
		O.ROYAL_ORDER,O.HOMECOMING:return "回伦敦王宫复命。"
		O.GUILD:return "去伦敦公会打听无敌舰队的航向。"
		O.ARMADA_ONE:return "到南特一带搜索敌舰。"
		O.ARMADA_TWO:return "到圣多明各外海搜索敌舰。" if o.caribbean_tip_known else "在加勒比各港打听敌舰去向。"
		O.INTERCESSION:return "驶往亚马孙河一带寻找舰队。"
		O.THIRTY_THOUSAND:return "继续与西班牙舰队交锋，到港务所打听战况。"
		O.CHALLENGE:return "在欧洲各地的酒馆打听新消息。"
		O.APPOINTMENT:return "进港商议决战部署。" if o.challenged else "到塞维利亚找司令。可向造船厂打听司令室的位置。"
		O.LAST_BATTLE:
			var date:Vector3i=g.calendar_date(maxi(0,o.due))
			return "赶赴约定海域，与埃泽基尔决战。" if o.due<=g._bank_elapsed_days else "决战定在 %d 月 %d 日。先整备舰队。"%[date.y,date.z]
		O.COMPLETE:return "已经向国王交令。"
	return ""

static func _catalina(g)->String:
	var c=g.campaign
	match c.stage:
		C.YARD:return "在塞维利亚造船厂打听兄长的消息。"
		C.ORDERS,C.REFUSAL:return "回塞维利亚司令室，面见埃泽基尔。"
		C.RUMOR,C.DEFECTION:return "去塞维利亚酒馆找萨努德。"
		C.SEIZURE:return "赶到塞维利亚港务所。"
		C.BRIEFING:return "出航后和萨努德商量去向。"
		C.WARRANT:return "在海上打响名号后，到酒馆打听消息。"
		C.CHASE_ONE,C.CHASE_TWO:return "港外有追兵。出航前备好船员和武器。"
		C.JOAO_RUMOR:return "继续作战，留意交易所传来的消息。"
		C.JOAO_TAVERN:return "到酒馆打听法雷尔家少爷的行踪。"
		C.INVESTIGATE,C.FIRST_LEAD,C.SECOND_LEAD,C.THIRD_LEAD:return "逐港追查约翰的行踪，酒馆和交易所都去问问。"
		C.FIRST_PASSAGE,C.SECOND_PASSAGE,C.EXIT_AFTER_JOAO:return "离港继续追踪。"
		C.SHIPYARD:
			var late:bool=c.due_tick>=0 and g._bank_elapsed_days>floori(c.due_tick/48.0)
			return "赶到%s的%s。"%[g._snapshot_port_name(c.clue_port),"港务所" if late else "造船厂"]
		C.PEROT_INTRO:return "继续作战，进港后在城里留意消息。"
		C.PEROT_TAVERN:return "到%s酒馆见佩罗。"%g._snapshot_port_name(c.clue_port)
		C.PEROT_TIP:return "去%s酒馆查证佩罗的话。"%g._snapshot_port_name(c.tip_port)
		C.PEROT_AFTER:
			if c.investigation_step>=5:return "在下一家酒馆继续打听。"
			var task:=["在城里继续搜寻。","回酒馆问讯。","在港城里四处走走。","赶去交易所。","转去港务所。"]
			return g._snapshot_port_name(c.tip_port)+"　"+task[clampi(c.investigation_step,0,4)]
		C.LISBON_TAVERN:return "到里斯本酒馆找露琪亚。"
		C.LISBON_INN:return "去里斯本旅馆等露琪亚。"
		C.CEUTA:return "到休达旅馆打听消息。" if c.investigation_step==0 else "再去休达酒馆。"
		C.ALEXANDRIA:return "到亚历山大交易所查访。"
		C.PEROT_FIGHT,C.OTTOMANS,C.MARTINEZ:return "整备舰队，迎击"+c.mission_name()+"。"
		C.FIFTEEN_THOUSAND:return "继续在海上作战，靠港打听敌情。"
		C.CAPTIVE:return "打赢海战，设法从俘虏口中问出线索。"
		C.MASSAWA,C.MASSAWA_CITY:return "进%s城打听消息。"%g._snapshot_port_name(74)
		C.MASSAWA_OFFICE:return "到%s港务所问讯。"%g._snapshot_port_name(74)
		C.AKSUM:return "到%s官邸求见。"%g._snapshot_port_name(74)
		C.THIRTY_THOUSAND:return "继续远航，留意船上传来的消息。"
		C.FOREIGN_INN:return "到里斯本以外的旅馆打听消息。"
		C.LISBON_MANOR:return "前往里斯本公爵府。"
		C.SOUTH_SEARCH:return "在美洲各港上岸搜寻。"
		C.RUDOLF:return "去%s酒馆追查线索。"%g._snapshot_port_name(c.clue_port)
		C.COUNCIL:return "到%s港务所会合。"%g._snapshot_port_name(c.clue_port)
		C.ALLIES:return "出港和西班牙舰队会合。"
		C.COMPLETE:return "仇怨已了。"
	return ""

static func _joao(g)->String:
	if not g._commissioned:
		return "到红鲸亭去见露琪亚。" if g.location in ["summons","inn_intro"] else "回里斯本公爵府见父亲。"
	if not g._departed:
		if not g._ship:return "去里斯本造船厂领船。"
		if not g._enrico:return "到里斯本教堂，请恩里科神父同行。"
		if g._tavern_gift and not g._visited_mother:return "临行前可在夜里十点至午夜回家向母亲辞行。"
		if g.balance==0 and not g._tavern_gift:return "到红鲸亭与露琪亚道别。"
		return "备好水粮，到里斯本港务所出航。"
	if g.pursuit.stage==14:return _africa(g)
	if g.crown.stage<6:
		match g.crown.stage:
			0:
				if g.tavern_seen:return "到波尔多造船厂寻找多明戈。"
				if g.identity_armed:return "白天去波尔多或马德拉酒馆打听消息。"
				if g._stowaway_step!=g.STOWAWAY_JOINED:return "驶离近岸，备足几天的水粮去远航。"
				return "继续探访各港和村落，沿途留意船上客人的来历。"
			1:return "到外港的港务所，和同伴商量去向。"
			2,4:return "回里斯本公爵府。"
			3:return "到里斯本王宫陈情。"
			5:return "到里斯本港务所辞行。"
	match g.pursuit.stage:
		0,5,9,11:return "整备船队，再度出航。"
		1:return "继续远航，回伊比利亚一带打听消息。"
		2:return "在里斯本、马德拉或波尔多的酒馆打听追兵。"
		3,7:return "在当地城里继续查访，当心埋伏。"
		4,8:return "到遇袭港的港务所会合。"
		6:return "回里斯本酒馆问讯。"
		10:return "航行一天后，回伊比利亚附近的港务所问讯。"
		12:return "迎战卡特琳娜。"
		13:return "决斗已有分晓，听听对方怎么说。"
		15:return "决斗失利。"
		16:return "调整位置，再与卡特琳娜交锋。"
	return ""

static func _africa(g)->String:
	var city:String=g._snapshot_port_name(M.MASSAWA)
	if g.massawa.stage!=M.COMPLETE:
		match g.massawa.stage:
			M.AL_REQUEST:return "到里斯本以外的酒馆打听消息。"
			M.LISBON_TAVERN:return "回里斯本红鲸亭。"
			M.BASRA_TAVERN:return "去巴士拉酒馆问讯。"
			M.ISTANBUL_TAVERN:return "到伊斯坦布尔酒馆寻人。"
			M.ISTANBUL_LODGE:return "去伊斯坦布尔旅馆。"
			M.AL_TIP:return "进城打探消息。" if g.massawa.al_tip_armed else "继续远航探险，靠岸后进城打听消息。"
			M.MASSAWA_ARRIVAL:return "去%s酒馆打听消息。"%city
			M.MASSAWA_TEMPLE:return "去%s的礼拜堂。"%city
			M.RETURN_AUDIENCE:
				if g.massawa.return_met:return "在%s等候消息，过些日子再去官邸。"%city
				return "回%s官邸复命。"%city
			M.FIRST_AUDIENCE,M.SIEGE_RUMOR,M.DEFENSE_AUDIENCE,M.CORONATION:return "到%s官邸求见。"%city
			M.PIETRO_PLAN,M.PIETRO_DELIVERY:return "到%s城里找同伴。"%city
			M.PIETRO_REQUEST:return "到里斯本公爵府求援。"
			M.CATALINA_TRUCE,M.FAREWELL:return "去%s港务所会合。"%city
			M.READY_FOR_BATTLE,M.BATTLE:return "整备舰队，出港迎敌。"
		return ""
	if g.nagasaki.stage==N.WAITING:return "继续远航，到外港酒馆和同伴谈谈。"
	if g.nagasaki.stage==N.TO_NAGASAKI:
		if g.prize_captain=="enrico" or g.fleet_prizes.any(func(ship):return g.crew_officer(ship.id,"captain")=="md_crew_070"):
			return "卸下恩里科的船长职务，再去长崎港务所。"
		return "送恩里科去长崎港务所。"
	match g.finale.stage:
		F.WAITING:return "继续远航探险，靠岸后留意家书。"
		F.LETTER:return "去里斯本公会收信。"
		F.SAKAI_VISIT:return "去堺港的宅邸拜访。"
		F.SOUTH_AMERICA:return "沿南美各港寻人，进城后到酒馆问讯。"
		F.COUNCIL:return "到%s港务所议事。"%g._snapshot_port_name(g.finale.south_port)
		F.DEPARTURE:return "次日上午到%s港务所出航。"%g._snapshot_port_name(g.finale.south_port)
		F.SEEK_ALLIES:return "在海上与友军会合。"
		F.SEEK_MARTINEZ:return "在海上追击马丁内斯舰队。"
		F.RETURN_LISBON:return "回里斯本公爵府。"
		F.COMPLETE:return "远航归来，家人已经团聚。"
	return ""
