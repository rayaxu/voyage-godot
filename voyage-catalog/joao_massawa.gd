extends RefCounted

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
		"洛克　这儿已经到了中东。那姑娘会在这座港吗？",
		"约翰　问问老板就知道了。老板，你这儿有个叫萨法的姑娘吗？",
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
		"约翰　回伊斯坦布尔把消息告诉阿里。让他亲自来见她吧。",
	],
	"salim": [
		"约翰　你认识一个叫阿里的贸易商人吗？",
		"酒馆老板　稍等。萨利姆，有位阿里的熟人来找他。",
		"萨利姆　原来是你们，好久不见。阿里现在住在旅店。",
		"约翰　多谢，我们这就去看看。",
	],
	"al_report": [
		"约翰　请问贸易商人阿里在这里吗？",
		"旅店老板　他在房间里，我去请他过来。",
		"阿里　约翰，好久不见。萨法的事怎么样了？",
		"约翰　我找到一个叫萨法的姑娘，但还不能确定她就是你妹妹。",
		"约翰　我跟她谈过，她说自己没有家人。",
		"阿里　明白了。我亲自去一趟。劳烦你替我打听了这么久。",
		"约翰　她在巴士拉，波斯湾最深处的那座港。",
		"约翰　祝你和妹妹顺利重逢。再见。",
		"阿里　你也一路保重。",
	],
	"al_tip": [
		"阿里　那边的是约翰吗？",
		"约翰　是阿里啊，好久不见！",
		"阿里　我找你是为了道谢。多亏了你，我终于见到妹妹了。",
		"约翰　这趟总算没白跑。",
		"阿里　里斯本那个姑娘，你找到了吗？",
		"约翰　一点线索也没有。我都快要放弃了。",
		"洛克　那女海盗一点消息都没有，是不是在哪儿遇了难？",
		"阿里　别放弃。我找萨法也花了十多年。",
		"约翰　说得是。你刚才说特地来找我？",
		"阿里　记得我说过的话吗？我们商人做事，讲究有来有往。",
		"阿里　你帮我找到妹妹，这份人情我还没还。",
		"洛克　你倒是讲义气，不过我们眼下并不缺钱。",
		"阿里　我们可不会白花一枚金币。我给你带来一条消息。",
		"阿里　一个意大利冒险家说，你在找祭司王约翰的国度？",
		"约翰　没错。",
		"阿里　知道马萨瓦吗？那是红海非洲一侧的一座港。",
		"阿里　萨法说，那里很久以前就住着一些我们称为异教徒的人。也许和你要找的国度有关。",
		"阿里　别说是我告诉你的。让苏莱曼大帝知道我给他们帮忙，可就糟了。",
		"约翰　我会保密。谢谢你专程带来消息。",
		"阿里　祝你好运。",
		"约翰　洛克，你怎么看？",
		"洛克　说不准，不过值得去亲眼看看。",
	],
	"arrival": [
		"洛克　提督，我们总算到了马萨瓦。",
		"约翰　到了这里，该从哪儿问起呢？祭司王约翰的国度，听起来仍像个传说。",
		"恩里科　这类事，该找懂行的人问问。",
		"约翰　找谁呢？",
		"恩里科　城南有座寺院。我们去问问那里的神职人员吧。",
	],
	"temple": [
		"约翰　打扰了，请问有人在吗？",
		"僧侣　几位有什么事？看装束，像是从葡萄牙来的。",
		"约翰　我们从伊比利亚远道而来，有一件事想向您请教。",
		"僧侣　路上辛苦了。只要我知道，都可以告诉您。",
		"约翰　您可曾听过祭司王约翰的国度？据说那是个强大的基督教王国。",
		"僧侣　已经有许多人来问过这件事了。",
		"僧侣　祭司王约翰也好，传说中的基督教王国也好，都是幻影。",
		"约翰　幻影？这么说，它并不在这里？",
		"僧侣　也可以说它并不存在。不过……",
		"僧侣　本不该说这些，但几位远道而来，我就指一条路吧。",
		"僧侣　去城西南的宅邸一趟。也许在那里，你们能找到答案。",
	],
	"audience": [
		"洛克　奇怪，提督，这里好像没人。",
		"麦孔贝　你们是什么人？",
		"恩里科　我们是葡萄牙来的航海者。请问您是这宅邸的主人吗？",
		"麦孔贝　主人病卧在床。恕不接待，几位请回吧。",
		"恩里科　请留步。我们只想知道这里是不是祭司王约翰的国度。这样的国度当真存在吗？",
		"麦孔贝　那不过是幻影。再说，现在已经太迟了。你们尽快离开这座港吧。",
		"塔法里一世　慢着，麦孔贝。我们把实情告诉他们吧。",
		"塔法里一世　与其始终把真相藏起来，不如坦白说清楚。",
		"塔法里一世　祭司王约翰的国度，可以说有，也可以说没有。说曾经有过，或许更妥当。",
		"塔法里一世　若真有那样的国度，恐怕就是这片土地。",
		"塔法里一世　这里的人信奉基督教已有一千年。你们刚才见到的僧侣，便是三十年前来到此地的葡萄牙人。",
		"洛克　这么说，这里就是我们要找的地方！提督，您可以回去向公爵交代了。",
		"塔法里一世　过去的荣光又有什么用？这里从前叫阿克苏姆。内乱使王国分裂，国力日衰，人心纷乱。",
		"塔法里一世　我们修起伊斯兰式的寺院和建筑，是为了掩人耳目。如今对方知道了实情，邻国已亡，大军不久就要来攻打我们。",
		"约翰　就没有办法保住这个国家了吗？",
		"麦孔贝　如果能联合还存续的小王国，建立新阿克苏姆，或许还有一战之力。",
		"塔法里一世　没有那根杖，说什么都没有用。",
		"约翰　什么杖？",
		"麦孔贝　象征阿克苏姆皇位的圣者之杖。传说它在内乱中遗失了。",
		"约翰　那就由我们把它找回来。我们不能丢下同胞不管。",
		"恩里科　当然。主不会让我们在此袖手旁观。",
		"洛克　事到如今可不能掉头逃走，提督。",
		"约翰　找杖的事，请交给我们吧。",
	],
	"pietro_plan": [
		"恩里科　提督，您有什么找杖的线索吗？",
		"约翰　刚才话是说出去了，办法倒还没有……",
		"洛克　没有线索，不过我知道谁擅长找这类东西。",
		"约翰　是谁？",
		"洛克　一个叫皮耶特罗·康迪的意大利人。他擅长寻宝，公爵夫人一直资助他，说不定能帮到您。",
		"恩里科　此人靠得住吗？",
		"约翰　眼下也没有别的办法。走，回里斯本。",
	],
	"pietro_request": [
		"公爵夫人　约翰，你怎么突然回来了？",
		"约翰　母亲，我有事想请您帮忙。我们正在找一件叫圣者之杖的宝物，想借助冒险家皮耶特罗的本领。",
		"公爵夫人　我明白了。我会转告皮耶特罗，他现在似乎……",
		"皮耶特罗　公爵夫人！我皮耶特罗·康迪，从黄金之国日本平安回来了。",
		"公爵夫人　来得正好！",
		"约翰　皮耶特罗，有件事想请你帮忙。",
		"皮耶特罗　法雷尔家的事，只要不是借钱，尽管说。",
		"约翰　你听过阿拉伯一带流传的圣者之杖吗？",
		"皮耶特罗　阿克苏姆王国的秘宝吧。那王国在非洲东北，十世纪就灭亡了。",
		"约翰　地方对得上。你对这件宝物有什么线索吗？",
		"皮耶特罗　寻宝最有意思的是把它找出来。东西一旦找到，再值钱我也不稀罕。",
		"约翰　那该怎么办？",
		"皮耶特罗　我欠法雷尔家一份人情。让我去找吧。",
		"约翰　谢谢，麻烦你了。",
		"皮耶特罗　我就是喜欢找宝物。不过，要是找不着，你可别怪我。找到了送去哪儿？",
		"约翰　劳驾送到马萨瓦港。",
		"皮耶特罗　好，回头见！",
		"恩里科　交给他就可以放心了。他做事再难也会有始有终。",
		"洛克　说话虽然不中听，人倒可靠。我们去马萨瓦等消息吧！",
	],
	"return_audience": [
		"麦孔贝　是约翰先生。找到圣者之杖了吗？",
		"约翰　还没有，请再等一等。",
		"塔法里一世　敌军眼看就要攻过来了。",
		"塔法里一世　虽然不该催促你，还是请尽快找到它。",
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
		"塔法里一世　约翰先生，杖找到了吗？",
		"约翰　很抱歉，还没有。",
		"塔法里一世　这国家到底要亡了吗？你已为我国竭尽全力。若仍逃不掉，那便是上帝的旨意。",
		"约翰　陛下，别放弃。我们可以一同抵挡奥斯曼军队。",
		"麦孔贝　敌军强大。只对付陆兵尚可，要是他们从海上夹击……",
		"约翰　敌人的舰队交给我。请您集结余下的兵力，尽可能争取时间。",
		"塔法里一世　约翰先生，真不知道该怎样谢你。",
		"约翰　时间不多了，准备迎战吧。",
	],
	"truce": [
		"卡特琳娜　我可找到你了，约翰。",
		"洛克　她又来了！怎么偏偏是这种时候？",
		"恩里科　我们还是先问问露琪亚小姐的事吧。",
		"卡特琳娜　里斯本酒馆那个姑娘？这件事是我对不起她。",
		"约翰　果然是你带走了她？",
		"卡特琳娜　结果确实如此。我被你杀死的海盗留下的那帮人骗了。",
		"卡特琳娜　不过，跟你们干的事比起来，这又算什么？",
		"洛克　真不像话！",
		"约翰　露琪亚现在平安吗？",
		"卡特琳娜　我不知道。我消灭了那群海盗，找遍船舱也没见到她。",
		"卡特琳娜　闲话到此为止。拔剑吧。",
		"约翰　卡特琳娜，我现在没法奉陪。我还要去对付奥斯曼舰队。",
		"卡特琳娜　什么？你要和那整支舰队打？",
		"约翰　你看见他们了？",
		"卡特琳娜　他们在红海入口的亚丁港外下锚。难道是要来攻这个港？",
		"约翰　不错，我必须保住这座港。",
		"约翰　请让我过去。不管你为什么追我，等这仗打完，我们再做个了断。",
		"卡特琳娜　好，今天放你一马。不过你得守约。",
	],
	"sea_sortie": [
		"约翰　不能让他们靠近马萨瓦。我们得把这支舰队拦下来。",
		"洛克　可他们的船比我们多太多了，提督。",
		"恩里科　上帝一直在看顾我们。相信祂吧。",
	],
	"fleet_support": [
		"洛克　呼！他们究竟还有多少支舰队？",
		"约翰　皮耶特罗一定会找到圣者之杖。我们只需坚持到那时。",
		"洛克　提督，又有一支舰队接近了！",
		"约翰　可恶，又来了援军？",
		"恩里科　等一下，那艘船我认得。是西班牙的新锐军舰叛逆号。",
		"洛克　那是那姑娘的船！",
		"卡特琳娜　约翰，你慢得要命，我只好来接你了。",
		"约翰　卡特琳娜……你怎么来了？",
		"卡特琳娜　别误会，我可没原谅你。只是你要是在我报仇之前就死了，我可不答应。",
		"卡特琳娜　别的舰队交给我，你就专心对付眼前这一支。",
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
		"卡特琳娜　我在等你呢，约翰。",
		"约翰　卡特琳娜，多谢你那天出手相助。咱们这就来做个了断？",
		"恩里科　卡特琳娜小姐，我能请教一件事吗？",
		"恩里科　您为什么认定约翰是您的仇人？",
		"卡特琳娜　有目击者看见了你们家族那桩卑鄙的事。",
		"卡特琳娜　1522年4月10日，西班牙皇家舰队在圣多明各港补给时，遭葡萄牙舰队纵火袭击。",
		"卡特琳娜　指挥纵火的，就是法雷尔家族的人。",
		"卡特琳娜　指挥舰的主桅上，分明挂着法雷尔家的红色马耳他十字。",
		"皮耶特罗　这就怪了。",
		"卡特琳娜　你又是谁？",
		"皮耶特罗　还没自我介绍。我是皮耶特罗·康迪，热那亚来的冒险家。",
		"皮耶特罗　奇怪的是那支法雷尔家的私人舰队。约翰，你自己跟她说吧。",
		"约翰　你也许难以相信，但1522年4月，法雷尔家并没有私人舰队。",
		"约翰　我父亲莱昂从前确有一支强大的舰队。",
		"约翰　可他和母亲结婚后就不再出海，舰队也交给了葡萄牙王室。",
		"约翰　在我组建自己的舰队以前，法雷尔家没有舰队。",
		"卡特琳娜　那我哥哥米凯尔和副官埃尔南，到底是谁害死的？",
		"约翰　我不知道。也有可能真是葡萄牙人干的。",
		"约翰　但至少可以肯定，这件事和法雷尔家没有直接关系。",
		"卡特琳娜　不知道……原来连你也不知道。",
		"卡特琳娜　你走吧。",
		"约翰　有机会我也会查清此事。对方毕竟冒用了法雷尔家的名号。",
		"卡特琳娜　快走吧。女海盗可不用葡萄牙人来可怜。",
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
var siege_audience_ready := false
var battle_active := false
var edge_steps_remaining := 0
var at_battle_edge: bool:
	get:
		return battle_active and edge_steps_remaining == 0
var al_tip_armed := false


func enter(port: int, slot: int, _adventure_fame: int, _sea_days: int, year: int, month: int, day: int, pursuit_complete: bool) -> bool:
	if not pursuit_complete or not scene.is_empty():
		return false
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
				elif siege_audience_month > massawa_return_month and current_month > massawa_return_month and day >= 11:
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
	if page < LINES[scene].size():
		return ""
	var completed_scene := scene
	scene = ""
	page = 0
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
				return ""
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
	return {"stage": stage, "scene": scene, "page": page, "battles": battles_completed,
		"return_month": massawa_return_month, "battle_active": battle_active, "at_battle_edge": at_battle_edge,
		"edge_steps_remaining": edge_steps_remaining, "al_tip_armed": al_tip_armed,
		"siege_audience_ready": siege_audience_ready, "siege_audience_month": siege_audience_month}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var next_stage: Variant = data.get("stage")
	var next_scene: Variant = data.get("scene")
	var next_page: Variant = data.get("page")
	var next_battles: Variant = data.get("battles")
	var next_return: Variant = data.get("return_month")
	var next_active: Variant = data.get("battle_active", false)
	var next_edge: Variant = data.get("at_battle_edge", false)
	var next_tip: Variant = data.get("al_tip_armed", false)
	var next_audience: Variant = data.get("siege_audience_ready", false)
	var next_audience_month: Variant = data.get("siege_audience_month", -1)
	if not valid_integer(next_stage, AL_REQUEST, LOST) or not next_scene is String:
		return false
	if not valid_integer(next_battles, 0, 2) or not valid_integer(next_return, -1, 100000):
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
	if not valid_integer(next_audience_month, -1, 100000):
		return false
	if next_audience_month >= 0 and (next_stage < RETURN_AUDIENCE or next_audience_month <= next_return):
		return false
	var allowed_scene: String = SCENES.get(int(next_stage), "")
	if next_stage == RETURN_AUDIENCE and next_scene == "waiting_armed" and next_audience_month > next_return:
		allowed_scene = "waiting_armed"
	if next_stage == BATTLE:
		allowed_scene = "sea_sortie" if next_battles == 0 else "fleet_support"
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

