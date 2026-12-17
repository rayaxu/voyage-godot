extends RefCounted
const CalendarState=preload("res://uw2_core/world_state.gd")

const Dialogue := preload("res://joao_dialogue.gd")

enum {
	AL_REQUEST, LISBON_TAVERN, BASRA_TAVERN, ISTANBUL_TAVERN, ISTANBUL_LODGE,
	AL_TIP, MASSAWA_ARRIVAL, MASSAWA_TEMPLE, FIRST_AUDIENCE, PIETRO_PLAN, PIETRO_REQUEST,
	RETURN_AUDIENCE, SIEGE_RUMOR, DEFENSE_AUDIENCE, CATALINA_TRUCE, READY_FOR_BATTLE,
	BATTLE, PIETRO_DELIVERY, CORONATION, FAREWELL, COMPLETE, LOST,
}

const LISBON := 0
const ISTANBUL := 2
const MASSAWA := 74
const BASRA := 76
const TAVERN := 1
const PIER := 3
const LODGE := 4
const MANOR := 7
const TEMPLE := 10
const FAME_REQUIRED := 16000
const SEA_DAYS_REQUIRED := 5
const BATTLE_EDGE_MOVES := 4

const MOTHER_GREETING := [
	"管家马尔科　哎呀，约翰少爷，欢迎回家。",
	"法雷尔公爵夫人　约翰，可千万别太勉强自己啊。愿天主时刻庇佑于你。",
]
const PIETRO_INQUIRY := [
	"管家马尔科　哎呀，约翰少爷，欢迎回家。",
	"约翰　皮耶特罗那边有什么消息传来吗？",
	"管家马尔科　回少爷，那位先生向来不会在半途捎信回来。在有所斩获之前，怕是不会有音讯的。",
]

const LINES := {
	"al_request": [
		"洛克　提督，那个女海盗现在怎么样了？",
		"约翰　她可不像是会就此罢手的人。",
		"恩里科　她暂时大概追不过来。听说埃泽基尔司令正到处搜捕她。",
		"阿里　借一步说话，好吗？",
		"洛克　你是哪位？",
		"阿里　我叫阿里·维赞，是个贸易商人。你们刚才说的是那个红发女海盗吗？",
		"约翰　是啊，怎么了？",
		"洛克　总不会她又在找我们吧？",
		"阿里　不是为了那事。你就是葡萄牙的约翰吧？",
		"约翰　对，是我。",
		"阿里　里斯本酒馆的露琪亚失踪了。听说是让那个女海盗抓走的。",
		"约翰　什么？",
		"阿里　这位是我的同伴萨利姆。我们到里斯本酒馆时，老板娘卡洛塔托我们带个口信。",
		"阿里　她请你一定要把露琪亚找回来。",
		"洛克　居然用这种卑鄙的手段！",
		"约翰　谢谢你专程来告诉我，阿里。",
		"阿里　慢着，你是不是忘了一件要紧事？",
		"约翰　还有什么？",
		"阿里　我们这些伊斯兰商人，一向讲究有来有往。",
		"约翰　那么，你想要金币？",
		"阿里　谁不喜欢金币？不过，我有另一件事想托付你。",
		"阿里　我有个失散的妹妹，叫萨法。若还活着，她现在该有十六七岁了。",
		"阿里　假如你在路上找到她，能把她带到伊斯坦布尔的旅店吗？",
		"约翰　好。如果找到她，我一定帮你们团聚。",
		"阿里　那就说定了。告辞。",
		"约翰　现在该怎么办呢？",
		"洛克　那还用说？找到那个女海盗，叫她把人交出来。",
		"恩里科　这可难说啊。",
		"洛克　怎么，你对我的主意有什么不满吗？",
		"恩里科　我总觉得背后另有隐情。她真会做出这么卑劣的事吗？",
		"约翰　我们先回里斯本，把事情弄清楚再行动。",
	],
	"carlotta": [
		"卡洛塔　约翰先生，你终于回来了！",
		"约翰　阿里告诉我露琪亚失踪了。究竟发生了什么？",
		"卡洛塔　我们也不知道是谁带走了她。只听说她失踪那晚驶离港口的船，是那女海盗的船。",
		"洛克　一定是她还记着那笔账！",
		"恩里科　洛克，手上没有证据，先别急着下结论。",
		"约翰　无论如何，卡特琳娜知道些什么，我们得找到她。",
		"约翰　路上也留意萨法的消息，别忘了阿里的委托。",
		"洛克　明白。",
	],
	"safa": [
		"洛克　老板，见过一个叫卡特琳娜的女海盗吗？",
		"酒馆老板　跟葡萄牙人过不去的那个？最近没听到她的消息。",
		"恩里科　那您可曾听说过一个叫萨法的姑娘？",
		"酒馆老板　萨法就是本店的招牌姑娘。",
		"洛克　呼，总算找到了。",
		"约翰　能请她出来说几句话吗？",
		"酒馆老板　看来你们有事。好，我去叫她。",
		"萨法　您找我有什么事？",
		"约翰　我想问问你的家人。",
		"萨法　家人？我孤身一人，哪来的家人。",
		"约翰　你真的没有哥哥吗？",
		"萨法　也许曾经有过吧，但至少不会是你这样一个西洋人。",
		"萨法　你该不会是想用几句好话把我骗到别的港口，再把我卖掉吧？",
		"恩里科　小姐，我向上帝起誓，我们绝不会做这样的事。",
		"洛克　看来再说下去也没用。",
		"约翰　回伊斯坦布尔把消息告诉阿里。",
		"约翰　他也是航海家，让他亲自来见她吧。",
	],
	"salim": [
		"约翰　你认识一个叫阿里的贸易商人吗？",
		"酒馆老板　请稍等。",
		"酒馆老板　萨利姆，有位阿里的熟人来找他。",
		"萨利姆　原来是你们，好久不见。阿里现在住在旅店。",
		"约翰　多谢，我们这就去看看。",
	],
	"al_report": [
		"约翰　请问贸易商人阿里在这里吗？",
		"旅店老板　他在房间里，我去请他过来。",
		"阿里　约翰，好久不见。萨法的事怎么样了？",
		"约翰　我找到一个叫萨法的姑娘，但还不能确定她就是你妹妹。",
		"约翰　我跟她谈过，她说自己没有家人。",
		"阿里　明白了。我亲自去一趟。",
		"阿里　劳烦你替我打听了这么久。",
		"约翰　她在巴士拉，波斯湾最深处的那座港。",
		"约翰　祝你和妹妹顺利重逢。再见。",
		"阿里　你也一路保重。",
	],
	"al_tip": [
		"阿里　哟！站在那儿的不是约翰吗？",
		"约翰　嗯？这不是阿里嘛，好久不见了。",
		"阿里　我这不也正四处找你，想当面向你道谢嘛。托你的福，我终于见到妹妹了！",
		"约翰　那可真是太好了，我这一趟总算也没白忙活。",
		"阿里　话说回来，里斯本那位姑娘，你可寻到踪迹了？",
		"约翰　唉，说来惭愧，至今仍毫无头绪……我都快要灰心了。",
		"洛克　从那以后就再没听到那女海盗的消息了。她该不会在什么地方遇难了吧？",
		"阿里　哪儿的话，可千万不能丢了希望啊！",
		"阿里　就连我为了寻回萨法，都耗费了十余载光阴呢。",
		"约翰　说得也是。对了，阿里，今日寻我所为何事？听你方才说一直在找我呢。",
		"阿里　对了，你还记得我从前同你说过的话吗？",
		"约翰　嗯？什么话？",
		"阿里　伊斯兰商人无利不起早。",
		"阿里　然而，托你的福，我得以与失散多年的妹妹团圆。",
		"阿里　这份利钱我还没付给你呢，今日便是特意来把这笔账结清的。",
		"洛克　你小子倒挺讲义气嘛！不过嘛，咱这帮人眼下可不缺钱花。",
		"阿里　休要胡说！我们伊斯兰商人，可绝不肯白白多花一枚金币！",
		"恩里科　真是种古怪的自尊心呢。",
		"阿里　你们这些人啊，是不会懂的。",
		"阿里　约翰，你正在寻访祭司王约翰王国，对吧？",
		"阿里　我是听一位意大利冒险家这么说起的。",
		"约翰　不错，正是如此。",
		"阿里　你可曾听过马萨瓦这座港口？它就在红海的非洲沿岸一带。",
		"阿里　据萨法同我讲起，那座港口自古以来便聚居着我们口中的「异教徒」。",
		"阿里　我琢磨着，兴许能帮上你一点忙。",
		"阿里　只是，这消息是从我这儿打听来的，你务必要替我保密啊。",
		"阿里　若叫人晓得我竟袒护异教徒，定会触怒苏莱曼大帝的逆鳞。",
		"约翰　我明白了。劳你特意赶来报信，实在感激不尽。",
		"阿里　嗯，你也加把劲啊！",
		"约翰　洛克，你怎么看？",
		"洛克　这嘛，真假虽然一时说不准，但怎么着都值得一去瞧瞧！",
	],
	"arrival": [
		"洛克　提督，我们总算到了马萨瓦。",
		"约翰　到了这里，该从哪儿问起呢？祭司王约翰的国度，听起来仍像个传说。",
		"恩里科　这类事，该找懂行的人问问。",
		"约翰　找谁呢？",
		"恩里科　城南有座寺院。我们去问问那里的神职人员吧。",
	],
	"temple": [
		"约翰　打扰了，请问里面有人在吗？",
		"僧侣　有何贵干？看诸位装束，似乎是葡萄牙来的客人。",
		"约翰　在下有一事相询，特地自遥远的伊比利亚远道而来。",
		"僧侣　那可真是舟车劳顿了。请讲无妨，我定当知无不言。",
		"约翰　那我便直言不讳了，请问您可曾听闻过祭司王约翰王国的传闻？",
		"约翰　据说那是一个无比强盛的基督教王国。",
		"僧侣　唉，前来询问此事的旅人，算上阁下，也不知已是第几位了……",
		"僧侣　一切不过是镜花水月罢了。无论是祭司王约翰，还是传说中的基督教王国。",
		"约翰　镜花水月？这么说，那王国并不存在于此地吗？",
		"僧侣　是的，大可以说是子虚乌有。只是……",
		"约翰　只是？",
		"僧侣　此事原不该对外人道破，但念在阁下不远万里而来，我便破例指点一二吧。",
		"僧侣　请前往城西南方的那座馆邸吧，或许，阁下心中的疑惑便能豁然开朗。",
	],
	"audience": [
		"洛克　提督，怪了去了，这儿瞧着好像空无一人呐。",
		"约翰　不，绝不会没有人的。",
		"梅孔贝　尔等是何许人也？",
		"洛克　哎哟，失礼了，实在失礼了！",
		"约翰　我等乃是来自葡萄牙的航海者。敢问阁下便是这座馆邸的主人吗？",
		"梅孔贝　非也，主人正卧病在床。",
		"梅孔贝　本该道一声远来是客，然情势所迫，实在不便款待。还请诸位速速离去。",
		"约翰　请留步！在下唯有一事恳请赐教。",
		"约翰　它究竟是否真实存在？",
		"梅孔贝　哼，什么祭司王约翰王国，那不过是一场虚幻泡影罢了。何况，如今为时已晚。",
		"梅孔贝　行了，快离开这座港口吧。",
		"塔法里一世　住手，梅孔贝。且将真相告知这几位客人吧。",
		"梅孔贝　老爷，这未免太过……",
		"塔法里一世　将一切深掩于秘而不宣的帷幕之下，未免太过残忍，你不这么觉得吗？无论对我们，还是对这几位远客而言。",
		"塔法里一世　不错，祭司王约翰王国既可以说存在，也可以说不复存在。不，或许该说它曾经存在过吧。",
		"洛克　提督，这老爷子到底在打什么哑谜呐？老汉我可听得云里雾里的。",
		"约翰　嘘，安静些，洛克。",
		"塔法里一世　简而言之，若祭司王约翰王国确有其地，想必便是这片土地了。",
		"约翰　什么？！",
		"塔法里一世　此地子民自千年之前起，便与诸位一样，皆是虔诚的基督教信徒。",
		"塔法里一世　诸位可曾察觉，方才在寺院见到的那位僧侣，其实正是三十年前踏足此地的葡萄牙人。",
		"洛克　这么说，这儿就是祭司王约翰王国了不成？！",
		"洛克　提督，太好啦！这下咱们就能昂首挺胸回公爵府复命去喽！",
		"塔法里一世　然而，那终究不过是一场浮生旧梦。往昔荣光，于今又有何用呢？",
		"洛克　？？？？？",
		"塔法里一世　此国昔日曾名阿克苏姆。然久远之前内乱骤起，分裂为数个小王国。",
		"塔法里一世　从此国力日衰，人心惶惶。",
		"塔法里一世　诸位可知，我等为何要修筑伊斯兰清真寺与楼宇来掩人耳目？",
		"塔法里一世　皆是为了免与强盛的伊斯兰势力为敌。可如今，一切都到尽头了。",
		"塔法里一世　伊斯兰诸邦已识破我等本意，决意覆灭此国。邻近诸邦，如今皆已沦亡。",
		"塔法里一世　不日之间，数以千计、万计的大军便将压境而来。",
		"约翰　难道就没有守护这个国家的办法了吗？",
		"梅孔贝　不，并非全无生机。若能整合尚存的诸王国，建立新阿克苏姆王国，",
		"梅孔贝　或许尚有一战之力，足以抗衡伊斯兰势力。",
		"塔法里一世　住口吧，梅孔贝。多说亦是徒劳。只要那柄权杖一日不在……",
		"约翰　权杖？",
		"梅孔贝　那是象征阿克苏姆皇位的「圣者之杖」。",
		"梅孔贝　可惜，据说早已在昔年内乱中遗失于不知何处。",
		"约翰　既然如此，就由我们去寻回那柄权杖吧！",
		"塔法里一世　您说什么？！",
		"约翰　我绝不能对教中同胞见死不救。恩里科先生、洛克，你们没有异议吧？",
		"恩里科　那是自然！对基督教弟兄坐视不理，主也绝不会宽恕我们。",
		"洛克　没错！到了这步田地，哪有临阵脱逃的道理！",
		"约翰　您也听见了，这件事就请放心交给我们吧。",
	],
	"pietro_plan": [
		"恩里科　话说回来，提督，您手里可有什么线索吗？",
		"约翰　这个嘛，话虽是放出去了，可眼下确实……",
		"洛克　提督，线索倒是谈不上，不过老汉我认识个顶擅长干这行当的主儿！",
		"约翰　哎？你说什么？",
		"洛克　一个名叫皮耶特罗·康迪的意大利汉子！",
		"洛克　其实有件事一直没跟您说。公爵夫人想着将来也许能帮上您，一直在资助一位冒险家。",
		"洛克　那人最擅长寻找宝物。",
		"恩里科　那人靠得住吗？",
		"约翰　事到如今，也顾不得挑挑拣拣了。走，全速赶回里斯本！",
	],
	"pietro_request": [
		"法雷尔公爵夫人　哎呀，约翰，怎么突然赶回来了？",
		"约翰　母亲大人，孩儿此番归来，实有一事相求。",
		"法雷尔公爵夫人　不知所求何事？只要是母亲力所能及的。",
		"约翰　是，实因事出紧急，孩儿正在寻找名为「圣者之杖」的秘宝。",
		"约翰　故而想借用那位名叫皮耶特罗的冒险家一臂之力。",
		"法雷尔公爵夫人　我明白了。那母亲便代你转告皮耶特罗先生吧。他眼下记得应该在……",
		"皮耶特罗　嗨，公爵夫人！在下皮耶特罗·康迪，刚从黄金之国日本平安归来！",
		"法雷尔公爵夫人　哎呀，来得可真巧！世上竟有这般凑巧的事！",
		"约翰　皮耶特罗先生，其实我有一事相托。",
		"皮耶特罗　相托？既然是{称呼}家开口，只要不是谈钱的事，",
		"皮耶特罗　一切都好商量！",
		"约翰　您可曾听闻「圣者之杖」的下落？据说是流传于阿拉伯一带的传说。",
		"皮耶特罗　哦，你是说10世纪覆灭的阿克苏姆王国秘宝吧？记得没错的话……",
		"皮耶特罗　那古国似乎曾雄踞非洲东北部呢。",
		"约翰　嗯，方位与那座港城分毫不差！请问关于这件秘宝，您可掌握什么线索吗？",
		"皮耶特罗　小伙子，你可真不懂咱们冒险家啊。",
		"皮耶特罗　寻宝最有意思的，就是一路找下去的过程！",
		"皮耶特罗　一旦已经找到手的财宝，哪怕价值连城，在我眼里也毫无趣味可言。",
		"约翰　那……这该如何是好？",
		"皮耶特罗　刚才不都说了嘛，我欠着{称呼}家一份人情。这宝物，就包在我身上替你找出来吧！",
		"约翰　太感谢了，这份情义我铭记在心！",
		"皮耶特罗　哪里的话，这本就跟我的消遣差不多。",
		"皮耶特罗　不过要是真没找着，你可不许埋怨我啊！",
		"皮耶特罗　我这就动身去寻，找着了宝贝，该送到哪儿去交差呢？",
		"约翰　那就有劳您辛苦一趟，送到马萨瓦港吧。",
		"皮耶特罗　行，一言为定！回头见！",
		"法雷尔公爵夫人　既已托付给那位先生，便尽可安心了。无论多么艰巨的难事，他向来都能不负所托。",
		"洛克　不错，那小子嘴上虽没个正形，倒是个信得过的真汉子，提督！咱们这就回马萨瓦静候佳音吧！",
	],
	"return_audience": [
		"麦孔贝　是约翰先生。找到圣者之杖了吗？",
		"约翰　还没有，请再等一等。",
		"塔法里一世　敌军眼看就要攻过来了。",
		"塔法里一世　虽然不该催促你，还是请尽快找到它。",
	],
	"home_before_tip": MOTHER_GREETING,
	"home_tip": MOTHER_GREETING,
	"home_temple": MOTHER_GREETING,
	"home_king": MOTHER_GREETING,
	"home_plan": MOTHER_GREETING,
	"home_siege": PIETRO_INQUIRY,
	"home_truce": PIETRO_INQUIRY,
	"home_sortie": PIETRO_INQUIRY,
	"home_support": PIETRO_INQUIRY,
	"home_delivery": PIETRO_INQUIRY,
	"king_waiting": [
		"梅孔贝　哦，约翰阁下！您平安无恙就好！",
		"约翰　城中战况如今如何？",
		"梅孔贝　眼下尚能勉力固守，可终究只是时间问题。",
		"梅孔贝　果然没有「圣者之杖」，还是……",
	],
	"manor_secret": [
		"管家马尔科　哎呀，约翰少爷，欢迎回家。",
		"约翰　咦，我怎么跑回里斯本来了？",
		"管家马尔科　您竟然发现了隐藏事件呢！恭喜恭喜！那么，作为嘉奖，谨奉上1万枚金币吧。",
		"管家马尔科　不过还请先返回马萨瓦港，否则剧情可是无法继续推进的哦。",
	],
	"pietro_news": [
		"管家马尔科　少爷，欢迎回家。",
		"约翰　皮耶特罗有消息吗？",
		"管家马尔科　那位先生从不在半途捎信，恐怕要等有了收获才有音讯。",
	],
	"waiting_armed": [
		"洛克　也不知圣者之杖找到了没有。",
		"约翰　现在只能等皮耶特罗的消息了。",
	],
	"siege_rumor": [
		"港民　客人，听说了吗？奥斯曼要大举进攻马萨瓦。",
		"约翰　他们终于动手了。",
		"洛克　提督，咱们赶紧去王宫吧！",
	],
	"defense_audience": [
		"梅孔贝　约翰阁下！权、权杖找到了吗？",
		"约翰　实在万分抱歉，目前仍未寻得。",
		"梅孔贝　唉……难道我国终究逃不过覆亡之劫吗……",
		"塔法里一世　无妨，已经够了。约翰阁下为了我国，亦是倾尽全力了。",
		"塔法里一世　纵然如此仍不免倾覆，那便也是天主的旨意罢。",
		"约翰　陛下，此刻绝不能轻言放弃！与伊斯兰大军背水一战吧！我等虽微力薄技，亦愿……",
		"梅孔贝　可敌军实在势大啊！若仅是陆上敌兵尚且罢了，偏偏海路亦有夹击之势……",
		"约翰　既如此，敌方舰队便由我来迎击！",
		"约翰　诸位请即刻集结尚存兵力，竭尽所能拖延时间！",
		"塔法里一世　哦，竟愿为我等做到这般地步……约翰阁下，实在不知该如何致谢才好……",
		"约翰　时间紧迫，咱们这就迎敌死战吧！",
	],
	"truce": [
		"卡特琳娜　可算让我找到你了，约翰。",
		"洛克　哇啊！怎么又冒出来了！偏偏挑在这种火烧眉毛的节骨眼儿上！",
		"恩里科　比起这个，眼下难道不该先问清露琪亚小姐的下落吗？",
		"卡特琳娜　露琪亚……哦，里斯本酒馆那姑娘啊。倒确实觉得有些对不住她呢。",
		"约翰　这么说，果然是你掳走了她？！",
		"卡特琳娜　不错，论结果的确如此。不过是我被你杀死的那些海盗残党给蒙骗了罢了。",
		"卡特琳娜　可比起你们干下的勾当，这点小事根本算不得什么！",
		"洛克　好个蛮不讲理的混账丫头！",
		"约翰　先别管这些——露琪亚平安无事吗？！",
		"卡特琳娜　谁知道呢。我虽将那伙海盗斩尽杀绝了，船舱里却压根不见她的踪影。",
		"卡特琳娜　闲话就到此为止吧。来，拔出你的剑！",
		"约翰　卡特琳娜，抱歉，我现在实在没工夫陪你纠缠。",
		"约翰　我马上就得去迎战伊斯兰舰队了。",
		"卡特琳娜　你说什么？你打算一个人去硬撼那整支舰队？",
		"约翰　你见着他们了？伊斯兰的舰队？",
		"卡特琳娜　就停泊在红海入口处的亚丁港外海。难道他们是要袭击这座港口？！",
		"约翰　不错，正是如此。我无论如何都要守住这座港口。",
		"约翰　能否请你暂且让开一条路？我虽不知你为何苦苦追杀我，但待此战了结之后，我定与你做个了断！",
		"卡特琳娜　好吧，今日暂且放你一马。",
		"卡特琳娜　不过，与我一决生死的约定，你可千万别食言！",
	],
	"sea_sortie": [
		"约翰　不能让他们靠近马萨瓦。我们得把这支舰队拦下来。",
		"洛克　可他们的船比我们多太多了，提督。",
		"恩里科　上帝一直在看顾我们。相信祂吧。",
	],
	"fleet_support": [
		"洛克　呼……敌方舰队究竟还有多少支啊……",
		"约翰　皮耶特罗一定会把权杖找回来的，咬紧牙关撑到那一刻吧！",
		"恩里科　提督，又有另一支舰队正在逼近！",
		"洛克　该死，又是敌人的生力军吗！",
		"恩里科　不，请等一下！那舰影我好像见过……是西班牙最新锐战舰「利贝利翁号」！",
		"洛克　那不是那丫头的船嘛！",
		"卡特琳娜　约翰，见你磨磨蹭蹭半天不来，我特意过来接你了。",
		"约翰　卡特琳娜，你……",
		"卡特琳娜　别误会了！我可没打算原谅你！",
		"卡特琳娜　只是在我亲手取你性命之前，可容不得你死在旁人手里！",
		"卡特琳娜　其余舰队交给我来应付，你只管把眼前这支舰队收拾干净！",
	],
	"delivery": [
		"皮耶特罗　约翰，我等你半天了。",
		"约翰　皮耶特罗！找到圣者之杖了吗？",
		"皮耶特罗　那根杖啊……听说十世纪那场内乱时，它和王宫一块儿被烧掉了。",
		"约翰　什么？那还怎么统一各国，建立新王朝？",
		"皮耶特罗　开个玩笑。你瞧，这就是圣者之杖，货真价实。",
		"洛克　这玩笑开得也太大了，险些吓掉我半条命！",
		"皮耶特罗　天下还没有我找不出来的宝物。",
		"约翰　多亏有你，这个国家有救了。",
		"洛克　咱们赶紧把杖送给国王吧！",
	],
	"coronation": [
		"麦孔贝　约翰先生，您平安回来了！",
		"约翰　战况如何？",
		"麦孔贝　眼下还顶得住，不过撑不了多久了。",
		"约翰　请带我去见陛下。我终于拿到圣者之杖了。",
		"麦孔贝　什么？这就是传说中的那根杖！",
		"塔法里一世　约翰先生，你回来了。",
		"麦孔贝　陛下，您快看看这个。",
		"塔法里一世　这便是圣者之杖啊！和王家世代相传的描述一模一样。",
		"麦孔贝　这样就能联合邻近诸国了。",
		"塔法里一世　约翰先生，劳你为我们奔波。实在感激不尽。",
		"约翰　陛下，快请抬起头来。",
		"塔法里一世　我想把王家世代相传的宝冠赠给你。",
		"塔法里一世　比起你为我们做的事，这点谢礼算不得什么。希望你用得上。",
		"约翰　那我就恭敬不如从命了。",
		"塔法里一世　本该设宴款待你，可眼下还有战事，实在不能如愿。",
		"塔法里一世　等战事平息了，请你再来一趟。",
		"约翰　我盼着那一天。我还有一个约定要赴，这就告辞了。",
		"约翰　愿新阿克苏姆王国繁荣昌盛。",
		"塔法里一世　你也一路珍重。",
	],
	"farewell": [
		"卡特琳娜　我等你多时了，约翰。",
		"约翰　卡特琳娜，日前援手之恩谢过了。那么，咱们也该做个了断了吧。",
		"恩里科　卡特琳娜小姐，恕我冒昧，能向您请教一件事吗？",
		"卡特琳娜　什么事？",
		"恩里科　您为何会认定约翰先生就是您的仇人呢？",
		"卡特琳娜　因为有人亲眼目睹了——目睹了你们一族卑劣无耻的行径。",
		"卡特琳娜　1522年4月10日，西班牙王室舰队在圣多明各港补给之时，",
		"卡特琳娜　遭到了葡萄牙舰队的火攻偷袭。",
		"卡特琳娜　而指挥那场火攻的，正是法雷尔一族！",
		"卡特琳娜　据说指挥舰的主桅上挂着法雷尔家的纹章——马耳他骑士团的红十字。",
		"卡特琳娜　那红十字就染在旗上！",
		"皮耶特罗　这可就蹊跷了呀。",
		"卡特琳娜　你是什么人？",
		"皮耶特罗　还没自我介绍。我是皮耶特罗·康迪，热那亚来的冒险家。",
		"皮耶特罗　所谓蹊跷，指的正是法雷尔家私设舰队那档子事儿。约翰，不妨由你来向她解释一番吧？",
		"约翰　你或许难以置信，但在1522年4月之时，法雷尔家根本没有私设舰队。",
		"约翰　诚然，家父莱昂·法雷尔昔日确曾拥有一支所向披靡的舰队。",
		"约翰　可自与母亲成婚以后，他便再未出海远航。",
		"约翰　那时候，舰队便已尽数归属葡萄牙王室所有了。",
		"约翰　所以，在我亲手组建船队之前，法雷尔家根本就不存在什么舰队。",
		"卡特琳娜　那你倒是说说，我兄长米凯尔与副官埃尔南，究竟是谁杀害的！？",
		"约翰　这一点我也无从得知。凶手或许真是葡萄牙人也未可知。",
		"约翰　但至少有一点可以确定——此事与法雷尔家并无直接干系。",
		"卡特琳娜　无从得知…………是啊，连仇人是谁都弄不清了呢。",
		"卡特琳娜　你走吧。",
		"约翰　我若有空也会替你留心追查的。毕竟那是冒用我法雷尔家名号的恶徒。",
		"卡特琳娜　少废话，快从我眼前消失！身为女海盗，我可不稀罕葡萄牙人的施舍！",
	],
	"lost": [
		"航海日志　约翰在马萨瓦外海失去了旗舰。他的航海日志到此结束。",
	],
}

const SCENES := {
	AL_REQUEST: "al_request", LISBON_TAVERN: "carlotta", BASRA_TAVERN: "safa",
	ISTANBUL_TAVERN: "salim", ISTANBUL_LODGE: "al_report", AL_TIP: "al_tip",
	MASSAWA_ARRIVAL: "arrival", MASSAWA_TEMPLE: "temple", FIRST_AUDIENCE: "audience",
	PIETRO_PLAN: "pietro_plan", PIETRO_REQUEST: "pietro_request", RETURN_AUDIENCE: "return_audience",
	SIEGE_RUMOR: "siege_rumor", DEFENSE_AUDIENCE: "defense_audience", CATALINA_TRUCE: "truce",
	PIETRO_DELIVERY: "delivery", CORONATION: "coronation", FAREWELL: "farewell", LOST: "lost",
}

var stage := AL_REQUEST
var scene := ""
var page := 0
var battles_completed := 0
var massawa_return_month := -1
var siege_audience_month := -1
var defense_ticks := 0
var defense_group := 0
var return_met := false
var siege_audience_ready := false
var battle_active := false
var edge_steps_remaining := 0
var at_battle_edge: bool:
	get:
		return battle_active and edge_steps_remaining == 0
var al_tip_armed := false


# JP chapter 3. The same greeting has different message numbers at each step.
static func lisbon_scene(current: int, tip: bool, waves: int) -> String:
	match current:
		AL_TIP: return "home_tip" if tip else "home_before_tip"
		MASSAWA_ARRIVAL, MASSAWA_TEMPLE: return "home_temple"
		FIRST_AUDIENCE: return "home_king"
		PIETRO_PLAN: return "home_plan"
		RETURN_AUDIENCE: return "pietro_news"
		SIEGE_RUMOR, DEFENSE_AUDIENCE: return "home_siege"
		CATALINA_TRUCE: return "home_truce"
		READY_FOR_BATTLE, BATTLE: return "home_sortie" if waves == 0 else "home_support"
		PIETRO_DELIVERY: return "home_delivery"
		CORONATION: return "manor_secret"
	return ""


func enter(port: int, slot: int, _adventure_fame: int, _sea_days: int, year: int, month: int, day: int, pursuit_complete: bool) -> bool:
	if not pursuit_complete or not scene.is_empty() or battle_active:
		return false
	if slot == MANOR:
		if port == LISBON:
			scene = lisbon_scene(stage, al_tip_armed, battles_completed)
		elif port == MASSAWA and stage == PIETRO_DELIVERY:
			scene = "king_waiting"
		if not scene.is_empty(): return true
	match stage:
		AL_REQUEST:
			if port != LISBON and slot == TAVERN:
				scene = SCENES[stage]
		LISBON_TAVERN:
			if port == LISBON and slot == TAVERN:
				scene = SCENES[stage]
		BASRA_TAVERN:
			if port == BASRA and slot == TAVERN:
				scene = SCENES[stage]
		ISTANBUL_TAVERN:
			if port == ISTANBUL and slot == TAVERN:
				scene = SCENES[stage]
		ISTANBUL_LODGE:
			if port == ISTANBUL and slot == LODGE:
				scene = SCENES[stage]
		AL_TIP:
			if al_tip_armed:
				scene = SCENES[stage]
		MASSAWA_ARRIVAL:
			if port == MASSAWA and slot == TAVERN:
				scene = SCENES[stage]
			elif port == MASSAWA and slot == TEMPLE:
				stage = MASSAWA_TEMPLE
				scene = SCENES[stage]
		PIETRO_PLAN:
			if port == MASSAWA:
				scene = SCENES[stage]
		PIETRO_DELIVERY:
			if port == MASSAWA and slot != MANOR:
				scene = SCENES[stage]
		MASSAWA_TEMPLE:
			if port == MASSAWA and slot == TEMPLE:
				scene = SCENES[stage]
		FIRST_AUDIENCE, DEFENSE_AUDIENCE, CORONATION:
			if port == MASSAWA and slot == MANOR:
				scene = SCENES[stage]
		RETURN_AUDIENCE:
			if port == MASSAWA:
				var current_month := month_index(year, month)
				if massawa_return_month < 0:
					massawa_return_month = current_month
				if slot == MANOR:
					if current_month > massawa_return_month:
						siege_audience_month = current_month
					siege_audience_ready = siege_audience_month >= 0 and day >= 11
					scene = SCENES[stage]
				elif return_met:
					scene = "waiting_armed"
		PIETRO_REQUEST:
			if port == LISBON and slot == MANOR:
				scene = SCENES[stage]
		SIEGE_RUMOR:
			if port == MASSAWA:
				if slot == MANOR:
					stage = DEFENSE_AUDIENCE
				scene = SCENES[stage]
		CATALINA_TRUCE, FAREWELL:
			if port == MASSAWA and slot == PIER:
				scene = SCENES[stage]
	return not scene.is_empty()


func docked(_port: int, _year: int, _month: int, _day: int, adventure_fame := 0, sea_days := 0) -> void:
	if stage == AL_TIP and adventure_fame >= FAME_REQUIRED and sea_days >= SEA_DAYS_REQUIRED:
		al_tip_armed = true


func depart(port: int) -> bool:
	if port != MASSAWA or stage != READY_FOR_BATTLE:
		return false
	stage = BATTLE
	return true


func encounter() -> bool:
	if stage != BATTLE or battle_active or not scene.is_empty():
		return false
	scene = "sea_sortie" if battles_completed == 0 else "fleet_support"
	return true


# JP work RAM $25E2 + $90*n, ten-byte vessel records at +$2C.
# Each group has its own flagship and escorts, independent of the wave number.
const RED_SEA_SHIPS := {
	59: ["flanders_galley", 180, 80, 30],
	60: ["md_ship_20", 320, 90, 50],
	51: ["md_ship_11", 120, 70, 30],
	49: ["carrack", 100, 50, 30],
}
const RED_SEA_GROUPS := [[59,59,59,59,59,60,60], [59,59,59,59,60,60],
	[51,51,51,51,51,49,49], [51,51,51,51,51,49], [51,51,51,51,49,49]]


# FF:0680[commander].fleet links officers 28..32 to records 25..29.
const Contacts:=preload("res://fleet_contacts_catalog.gd")
const DEFENSE_GOLD:=[135,135,60,136,135]
const DEFENSE_ITEMS:=[60,67,255,66,55]

func defense_from_fleets(fleets:Dictionary) -> Dictionary:
	# The five commander records start at 28, their fleet purses at 25.
	var live:Dictionary= fleets.get("md-%02d"%(25+defense_group),{})
	return defense_opponent(defense_group,live if live.get("mode","reserved")!="reserved" else {})


func defense_opponent(group: int, live:Dictionary={}) -> Dictionary:
	group=clampi(group,0,RED_SEA_GROUPS.size()-1)
	var ships: Array[Dictionary] = []
	var types: Array = RED_SEA_GROUPS[clampi(group, 0, RED_SEA_GROUPS.size() - 1)]
	for i in types.size():
		var spec: Array = RED_SEA_SHIPS[types[i]]
		var hull: int = spec[2]
		ships.append({"id":"massawa-%d-%d" % [group,i], "model_id":spec[0],
			"name":"奥斯曼舰 %d" % (i + 1), "crew":spec[1], "guns":spec[3],
			"hull_max":hull, "hull":hull})
	# $FF7468 points to $FFD610 in the first Red Sea squadron (sixth vessel).
	# $1FE32 compares byte +3 (maximum hull), retaining the first tie.
	var lead := 0
	for i in range(1,ships.size()):
		if int(ships[i].hull_max)>int(ships[lead].hull_max): lead = i
	return {"nation":2, "slot":28+group, "ships":ships, "flagship_id":ships[lead].id, "mission_id":"massawa",
		"gold":Contacts.victory_gold(int(live.get("treasury",DEFENSE_GOLD[group]))),
		"sea_course":int(live.get("sea_course",0)), "loot_item":int(live.get("loot_item",DEFENSE_ITEMS[group]))}


func settle_defense(report: Dictionary) -> bool:
	if not is_battle() or not report.get("ok", false): return false
	match report.outcome:
		"retreat":
			if report.get("reason") != "edge": return false
			edge_steps_remaining = 0
		"draw":
			battle_active = false
			edge_steps_remaining = 0
			return true
	return battle_ended(report.outcome)


func maneuver_to_edge() -> bool:
	if not is_battle() or at_battle_edge:
		return false
	edge_steps_remaining -= 1
	return true


func battle_ended(outcome: String) -> bool:
	if not is_battle() or (outcome == "retreat" and not at_battle_edge):
		return false
	match outcome:
		"win", "retreat":
			battles_completed += 1
			if battles_completed == 2:
				stage = PIETRO_DELIVERY
		"loss":
			stage = LOST
			scene = SCENES[LOST]
		_:
			return false
	battle_active = false
	edge_steps_remaining = 0
	return true


func is_battle() -> bool:
	return stage == BATTLE and battle_active


func is_sea_scene() -> bool:
	return is_battle() or scene in ["sea_sortie", "fleet_support", SCENES[LOST]]


func text(player_names: Array = Dialogue.DEFAULT_NAMES) -> String:
	if not LINES.has(scene):
		return ""
	return Dialogue.text("massawa", scene, page, LINES[scene][page], player_names)


func script_message_id() -> String:
	return Dialogue.message_id("massawa", scene, page)


func actions() -> Array[Dictionary]:
	if scene.is_empty(): return []
	return [{"id": "massawa_next", "label": "继续"}]


func advance(action: String) -> String:
	if action != "massawa_next" or scene.is_empty():
		return ""
	page += 1
	# JP pays on leaving 0870. A save on 0871 already contains the award.
	if scene == "manor_secret" and page == 3: return "manor_bonus"
	if page < LINES[scene].size():
		return ""
	var completed_scene := scene
	scene = ""
	page = 0
	if completed_scene in ["king_waiting", lisbon_scene(stage, al_tip_armed, battles_completed)]: return ""
	if stage == BATTLE:
		battle_active = true
		edge_steps_remaining = BATTLE_EDGE_MOVES
		return "massawa_battle"
	var completed := stage
	if stage != LOST:
		stage += 1
	match completed:
		AL_TIP:
			al_tip_armed = false
		BASRA_TAVERN, MASSAWA_TEMPLE, FIRST_AUDIENCE, PIETRO_PLAN, PIETRO_REQUEST, DEFENSE_AUDIENCE:
			return "exterior"
		RETURN_AUDIENCE:
			if completed_scene == "waiting_armed":
				# Waiting in a facility does not advance to the siege on its own.
				stage = RETURN_AUDIENCE
				return ""
			return_met = true
			if not siege_audience_ready:
				stage = RETURN_AUDIENCE
			siege_audience_ready = false
			return "exterior"
		PIETRO_DELIVERY:
			return "massawa_staff"
		CORONATION:
			return "massawa_crown"
		LOST:
			return "massawa_lost"
	return ""


func save_state() -> Dictionary:
	return {"stage": stage, "scene": scene, "page": page, "request_revision": 2, "safa_revision": 1, "istanbul_revision": 1, "tip_revision": 1, "farewell_revision": 1, "fleet_support_revision": 1, "truce_revision": 1, "defense_audience_revision": 1, "pietro_request_revision": 1, "pietro_plan_revision": 1, "audience_revision": 1, "temple_revision": 1, "battles": battles_completed,
		"return_month": massawa_return_month, "return_met": return_met, "defense_ticks": defense_ticks, "defense_group": defense_group, "battle_active": battle_active, "at_battle_edge": at_battle_edge,
		"edge_steps_remaining": edge_steps_remaining, "al_tip_armed": al_tip_armed,
		"siege_audience_ready": siege_audience_ready, "siege_audience_month": siege_audience_month}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var next_stage: Variant = data.get("stage")
	var next_scene: Variant = data.get("scene")
	var next_page: Variant = data.get("page")
	if data.get("scene") == "al_request" and not data.has("request_revision") and next_page in [27, 28]:
		next_page = int(next_page) + 2
	if next_scene == "al_tip" and not data.has("tip_revision"):
		# Match the first original message of each older, sometimes merged, page.
		if not valid_integer(next_page, 0, 21): return false
		next_page = [0,1,2,3,4,5,6,7,9,12,14,15,16,19,21,22,23,25,27,28,29,30][int(next_page)]
	if next_scene == "temple" and not data.has("temple_revision"):
		if not valid_integer(next_page, 0, 10): return false
		next_page = [0,1,2,3,4,6,7,8,9,11,12][int(next_page)]
	if next_scene == "audience" and not data.has("audience_revision"):
		if not valid_integer(next_page, 0, 22): return false
		next_page = [0,2,4,5,7,9,11,13,14,17,19,21,23,27,31,32,34,35,36,38,41,42,43][int(next_page)]
	if next_scene == "pietro_plan" and not data.has("pietro_plan_revision"):
		if not valid_integer(next_page, 0, 6): return false
		next_page = [0,1,2,3,4,7,8][int(next_page)]
	if next_scene == "pietro_request" and not data.has("pietro_request_revision"):
		if not valid_integer(next_page, 0, 18): return false
		next_page = [0,1,5,6,7,8,9,11,12,14,15,18,19,20,21,24,25,26,27][int(next_page)]
	if next_scene == "defense_audience" and not data.has("defense_audience_revision"):
		if not valid_integer(next_page, 0, 7): return false
		next_page = [0,1,2,5,6,7,9,10][int(next_page)]
	if next_scene == "truce" and not data.has("truce_revision"):
		if not valid_integer(next_page, 0, 17): return false
		next_page = [0,1,2,3,4,5,6,7,8,9,10,11,13,14,15,16,17,18][int(next_page)]
	if next_scene == "fleet_support" and not data.has("fleet_support_revision"):
		if not valid_integer(next_page, 0, 9): return false
		next_page = [0,1,2,3,4,5,6,7,8,10][int(next_page)]
	if next_scene == "farewell" and not data.has("farewell_revision"):
		if not valid_integer(next_page, 0, 22): return false
		next_page = [0,1,2,4,5,6,8,9,11,12,13,14,15,16,17,19,20,21,22,23,24,25,26][int(next_page)]
	# Old pages combined the two calls to Salim, and Ali's two sentences.
	if not data.has("istanbul_revision") and next_scene in ["salim","al_report"]:
		var old_last := 3 if next_scene == "salim" else 8
		if not valid_integer(next_page, 0, old_last): return false
		if next_page > (1 if next_scene == "salim" else 5): next_page = int(next_page) + 1
	# Old saves merged the two halves of msg 0585 and had two introductory pages.
	if next_scene == "safa" and not data.has("safa_revision"):
		if not valid_integer(next_page, 0, 14): return false
		if next_page >= 1: next_page = int(next_page) + 1
	var next_battles: Variant = data.get("battles")
	var next_return: Variant = data.get("return_month")
	var next_active: Variant = data.get("battle_active", false)
	var next_edge: Variant = data.get("at_battle_edge", false)
	var next_tip: Variant = data.get("al_tip_armed", false)
	var next_audience: Variant = data.get("siege_audience_ready", false)
	var next_audience_month: Variant = data.get("siege_audience_month", -1)
	if not valid_integer(next_stage, AL_REQUEST, LOST) or not next_scene is String:
		return false
	if not valid_integer(next_battles, 0, 2) or not valid_integer(next_return, -1, CalendarState.MAX_DAYS):
		return false
	if not next_active is bool or (next_active and (next_stage != BATTLE or not next_scene.is_empty())):
		return false
	if not next_edge is bool or (next_edge and not next_active):
		return false
	var prior_edge_steps := BATTLE_EDGE_MOVES if next_active and not next_edge else 0
	var next_edge_steps: Variant = data.get("edge_steps_remaining", prior_edge_steps)
	if not valid_integer(next_edge_steps, 0, BATTLE_EDGE_MOVES) or (not next_active and next_edge_steps != 0):
		return false
	if next_active and next_edge != (next_edge_steps == 0):
		return false
	if not next_tip is bool or (next_tip and next_stage != AL_TIP) or (next_scene == SCENES[AL_TIP] and not next_tip):
		return false
	if not next_audience is bool or (next_audience and next_scene != SCENES[RETURN_AUDIENCE]):
		return false
	if not valid_integer(next_audience_month, -1, CalendarState.MAX_DAYS):
		return false
	if next_audience_month >= 0 and (next_stage < RETURN_AUDIENCE or next_audience_month <= next_return):
		return false
	var allowed_scene: String = SCENES.get(int(next_stage), "")
	var elapsed: Variant = data.get("defense_ticks", 0)
	if not valid_integer(elapsed, 0, 100000000): return false
	var met: Variant = data.get("return_met", next_audience_month >= 0 or next_stage > RETURN_AUDIENCE)
	if not met is bool or (met and (next_stage < RETURN_AUDIENCE or next_return < 0)):
		return false
	if next_stage == RETURN_AUDIENCE and next_scene == "waiting_armed" and met:
		allowed_scene = "waiting_armed"
	if next_stage == BATTLE:
		allowed_scene = "sea_sortie" if next_battles == 0 else "fleet_support"
	if not next_scene.is_empty() and next_scene == lisbon_scene(int(next_stage), next_tip, int(next_battles)):
		allowed_scene = next_scene
	if next_stage == PIETRO_DELIVERY and next_scene == "king_waiting":
		allowed_scene = next_scene
	if next_scene.is_empty():
		if not valid_integer(next_page, 0, 0):
			return false
	elif allowed_scene != next_scene or not valid_integer(next_page, 0, LINES[next_scene].size() - 1):
		return false
	if next_stage < RETURN_AUDIENCE and next_return != -1:
		return false
	if (next_stage > RETURN_AUDIENCE or next_scene == SCENES[RETURN_AUDIENCE]) and next_return < 0:
		return false
	if next_stage < BATTLE and next_battles != 0:
		return false
	if next_stage in [BATTLE, LOST] and next_battles == 2:
		return false
	if next_stage > BATTLE and next_stage != LOST and next_battles != 2:
		return false
	stage = int(next_stage)
	scene = next_scene
	page = int(next_page)
	battles_completed = int(next_battles)
	massawa_return_month = int(next_return)
	return_met = met
	if not valid_integer(data.get("defense_group", 0), 0, RED_SEA_GROUPS.size() - 1): return false
	defense_group = int(data.get("defense_group", 0))
	defense_ticks = int(elapsed)
	battle_active = next_active
	edge_steps_remaining = int(next_edge_steps)
	al_tip_armed = next_tip
	siege_audience_ready = next_audience
	siege_audience_month = int(next_audience_month)
	return true


func month_index(year: int, month: int) -> int:
	return year * 12 + month


func valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) \
		and value >= minimum and value <= maximum

