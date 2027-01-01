extends RefCounted
const CalendarState=preload("res://uw2_core/world_state.gd")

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
# Only saves made in the old two-ship battle use these generic prizes.
const PRIZE_COUNT := 10
const PRIZE_LIMIT := 2
const PRIZE_NAME := "威尼斯桨帆船"
const PRIZE_HULL := 60
const PRIZE_CREW := 160
const PRIZE_GUNS := 40
const PRIZE_AMMO := 15

const LINES := {
	"letter": [
		"公会老人　哟，有寄给你的信到啦。",
		"约翰　嗯？谁寄来的？",
		"公会老人　听完可别吓一跳——是昔日同你一道航海的宣教师恩里科寄来的！",
		"洛克　这可真是稀奇！提督，快念给老汉听听吧！",
		"约翰　唔，我瞧瞧……「提督：想来您如今仍在碧波之上大展宏图吧。",
		"约翰　不知神之国度可曾寻得？」",
		"洛克　一上来就专往痛处戳呀！他说的八成便是祭司王约翰王国吧。",
		"约翰　「倘若至今尚未觅得，在下此处恰有一条紧要线索。",
		"约翰　务望能与您当面详陈。」",
		"洛克　搞什么嘛，偏偏卖关子吊人胃口！直接写在信里不就结了！",
		"约翰　别急，他把缘由写在后头了。「在下原也打算于信中详述，奈何事关机密，实在干系重大。」",
		"约翰　「倘若中途走漏风声，恐酿成轩然大波。务请提督亲赴此地一叙。」",
		"约翰　「在下眼下身处一座名为堺的港口。临笔之际，谨向我主祈祷诸位安康顺遂，就此搁笔。」",
		"约翰　干系重大的机密……究竟是什么事呢？",
		"洛克　谁晓得哩！反正跑一趟亲眼瞧瞧不就明白啦！",
		"约翰　嗯，说得也是。",
	],
	"letter_hint": [
		"卡洛塔　约翰大人，找到露琪亚了吗？",
		"约翰　还没有，实在抱歉，至今仍无音讯……",
		"卡洛塔　说起来，听说公会有寄给约翰大人的信呢。",
		"卡洛塔　莫非是恩里科神父寄来的吧？",
		"洛克　提督，咱们赶紧过去瞧瞧吧！",
	],
	"letter_manor": [
		"管家马尔科　哎呀，约翰少爷，欢迎归来。",
		"管家马尔科　听说公会有寄给约翰少爷的信呢。",
	],
	"letter_notice": [
		"居民　约翰大人，听说公会有寄给您的信呢。",
	],
	"sakai_manor": [
		"管家马尔科　哎呀，约翰少爷，欢迎归来。",
		"管家马尔科　您已经去过公会了吗？",
		"约翰　嗯，是恩里科神父寄来的信。我正打算远航日本去见他一面。",
		"约翰　所以一时半会儿怕是回不来了。",
		"管家马尔科　原来如此。那老奴这就替您转禀公爵大人。",
		"管家马尔科　此外，不知可否烦请您替老奴向恩里科神父带句话？就说马尔科向他问好。",
		"约翰　好，我一定带到。",
	],
	"sakai_tavern": [
		"卡洛塔　哎呀，约翰大人！恩里科神父在信里怎么说？",
		"约翰　怕是得亲自赶赴堺港当面问过他才行……",
		"卡洛塔　这样啊…………",
		"洛克　嗨呀，快打起精神来呀！这可不像您平日的做派！",
	],
	"sakai_hint": [
		"约翰　打扰了，请问方便问个路吗？",
		"堺港居民　哎哟，西洋客官！有啥贵干呐？",
		"约翰　我——们正在寻找一位名叫「恩里科」的宣教——师，请问您可认得？",
		"洛克　提督，您好好说话成不成啊！",
		"堺港居民　真是个风趣的西洋客官呐！诸位要寻的，多半就是那位伴天连神父吧？",
		"堺港居民　他老人家就住在这城东北边儿呢！",
	],
	"sakai_enrico": [
		"约翰　哟，恩里科！你如今便在这座城里落脚了吗？",
		"恩里科　哎呀，提督，真是久违了！您近来一切安好吧？",
		"约翰　嗯，托你日日替我祈祷的福，精神好着呢。",
		"约翰　言归正传，你说的关于祭司王约翰王国的线索，究竟是怎么回事？",
		"约翰　那封信写得实在耐人寻味呀。",
		"恩里科　信中语焉不详，实在万分抱歉。",
		"恩里科　然而此等隐秘，断不可教旁人窥破半分。",
		"恩里科　实不相瞒，寄信前约莫一个月，我在此地邂逅了一位荷兰人，",
		"恩里科　名唤恩斯特·洛佩斯。",
		"恩里科　恩斯特常年周游列国、航海远行，以绘制地图为业。",
		"恩里科　于是我便向他打听，可曾见过祭司王约翰王国。",
		"恩里科　岂料……",
		"约翰　岂料如何？",
		"恩里科　他说曾听闻过相关风声。而据那传闻所言，居然……",
		"恩里科　竟坐落在新大陆某条大河的上游！",
		"约翰　荒谬！那里怎么可能会有祭司王约翰王国！",
		"恩里科　我当时亦是如此答道。他沉吟片刻，压低声音对我说道：",
		"恩里科　「不错，那本就是人为伪造之物，是葡萄牙人设下的阴谋。」",
		"恩里科　他发现的，正是被人蓄意捏造出来的祭司王约翰王国啊！",
		"恩里科　因此，我才提笔给提督寄了那封信。",
		"恩里科　为防信件途中落入他人之手，这才省去了紧要细节。",
		"洛克　可话又说回来，纵然找着一座冒牌国度，公爵大人也不会认账呀！",
		"约翰　不，那倒未必。",
		"恩里科　诚如提督所言。",
		"恩里科　我细思之下，猛然醒悟——{称呼}公爵大人苦苦寻觅的……",
		"恩里科　说不定正是那座冒牌的祭司王约翰王国！",
		"约翰　不错！父亲大人多半是从何处听闻了风声，这才命我出海探查真相！",
		"洛克　那那个叫啥来着的画地图的家伙，到底说那座冒牌国度藏在哪儿啦？",
		"恩里科　他并未道明精确方位，只是伸手指向自己地图上的一处所在。",
		"恩里科　那地方位于新大陆南方，须沿大河溯流而上。",
		"约翰　南美大陆吗……总之，先去探个究竟吧！",
		"恩里科　是，我身负传道重任，实在无暇随行，还望诸位一路多加保重。",
		"约翰　嗯，多谢你的情报，你也保重，传道之事加油啊！",
		"约翰　对了，你还记得吗？管家马尔科托我向你问好呢。",
		"恩里科　啊，是马尔科先生吗？真是令人怀念呢！",
		"恩里科　那烦请提督回国后，代我转告马尔科先生，就说我在此地一切安好。",
		"约翰　放心，回去之后我定当转告。",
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
	"wrong_tavern": [
		"洛克　提督，这儿可不是酒馆哪！",
		"约翰　我知道。",
	],
	"rudolf_intro": [
		"露琪亚　呀！别过来！再敢往前一步，我就咬舌自尽给你们看！",
		"海盗头目　嘿嘿嘿，有意思！你倒咬一个给爷瞧瞧啊！",
		"海盗头目　老子接的差事本来就是要你的命！",
		"海盗头目　你是在这儿咬舌自尽，还是上吊抹脖子，对老子来说都一样！",
		"洛克　哎哟喂！那姑娘不正是露琪亚吗！",
		"约翰　洛克，快救人！",
	],
	"rudolf_win": [
		"海盗头目　臭小子，少他娘的得意忘形了！",
	],
	"rudolf_loss": [
		"海盗头目　嘿嘿，老子连这丫头带你们一块儿送下地狱！",
	],
	"rescue": [
		"约翰　洛克，怎么了！？",
		"洛克　对不住，提督！有个喽啰把露琪亚挟作人质了！",
		"露琪亚　约翰大人，别管我，快逃吧！",
		"海盗头目　来吧来吧！乖乖扔下佩剑，给老子站那儿排好队！",
		"约翰　无可奈何……悉听尊便。",
		"海盗头目　嘿嘿嘿，真是个蠢货！",
		"海盗　呃啊——！",
		"卡特琳娜　约翰，这里由我挡着，趁这空当快带那姑娘突围！",
		"约翰　卡特琳娜，大恩不言谢！",
	],
	"council": [
		"洛克　逃到这儿就安全啦！",
		"约翰　露琪亚，你没事吧？",
		"露琪亚　谢谢你，约翰。",
		"洛克　话说回来，露琪亚姑娘，你怎么会流落到这等偏僻地方来呀？",
		"露琪亚　说来话长，我就长话短说吧。",
		"露琪亚　那是很久以前的事了，我被方才那位女海盗骗上了船。",
		"露琪亚　听她说有位贵族大人想见我，我满心以为那便是你呀……",
		"露琪亚　她本人似乎并无恶意，可船一靠岸，把我交给的却是马丁内斯侯爵。",
		"露琪亚　只因我无意间听破了神圣王国的秘密，他才将我掳走软禁起来的。",
		"露琪亚　我本无意偷听，却偏偏撞见那家伙正在向手下发号施令。",
		"露琪亚　那帮人正谋划着一桩骇人听闻的勾当！",
		"露琪亚　他们竟惨无人道地奴役原住民，在密林深处筑起了一座城镇。",
		"露琪亚　他们妄图将那里伪装成圣地，笼络狂热的基督教徒，",
		"露琪亚　借此组建大军，莫说伊斯兰世界，简直企图称霸整个天下！",
		"约翰　竟妄图掀起第二次十字军东征吗！绝不能容忍此等恶行！",
		"洛克　提督说得在理！决不能让这帮奸贼用这种骗人把戏篡夺国家呀！",
		"约翰　那你又是怎么逃出来的？",
		"露琪亚　我原被关在神圣王国那座城的地牢里，有一天，一位神秘的老爷爷出手救了我。",
		"露琪亚　那位老爷爷似乎也是囚徒。我与他一道乘船逃了出来，",
		"露琪亚　可惜半道上还是被普雷斯蒂亚那帮人撞见了。",
		"露琪亚　我和老爷爷走散了，只好孤身一人逃到这座港城来。",
		"约翰　原来如此，我全明白了。洛克，",
		"约翰　只要铲除首恶马丁内斯侯爵，那个叫普雷斯蒂亚的结社不过是一盘散沙、乌合之众！",
		"约翰　露琪亚，你知道马丁内斯眼下藏身何处吗？",
		"露琪亚　要说藏身处，定是在那座城里无疑，可我只顾着逃命，压根儿弄不清方位在哪儿。",
		"约翰　不要紧，露琪亚。找出那座城镇，本就是我的使命。",
		"约翰　马丁内斯定要由我亲手讨伐！",
		"卡特琳娜　不，那是我的使命。",
		"约翰　卡特琳娜，你平安无事太好了！不过，你怎么会来到此地？",
		"卡特琳娜　因为我查明了杀兄真凶——正是马丁内斯侯爵害死了我哥哥！",
		"约翰　什么！？",
		"卡特琳娜　兄长当年奉命探察新大陆，",
		"卡特琳娜　却在探索途中，洞悉了葡萄牙人暗设「神圣王国」的阴谋。",
		"卡特琳娜　按照《托尔德西里亚斯条约》，西经46度以西皆属我西班牙的领地。",
		"卡特琳娜　因此神圣王国乃是对条约的公然践踏！",
		"约翰　为了防止他回去禀报，便袭击船只杀人灭口么……",
		"卡特琳娜　马丁内斯的藏身之处，我已然知晓。不过那里是座固若金汤的要塞，",
		"卡特琳娜　寻常手段根本无计可施。",
		"卡特琳娜　更何况，我身边还缠着另一位棘手的劲敌。",
		"约翰　你是说埃泽基尔司令与无敌舰队吧？",
		"卡特琳娜　正是。眼下他定还在这一带四处搜捕我的踪迹。",
		"约翰　正面强攻的确毫无胜算。不过，倒还剩下一条破局之策。",
		"卡特琳娜　什么法子？",
		"约翰　把神圣王国的阴谋告知埃泽基尔司令，请他借兵相助。",
		"卡特琳娜　呵呵，我当你要说出什么高见……那绝无可能！",
		"卡特琳娜　我是遭西班牙海军通缉的海盗，而你则是敌国之人，不是吗？",
		"约翰　不试一试怎会知道结果？无论如何，咱们已别无他法了。",
		"卡特琳娜　说得也是……与祖国海军周旋厮杀，我也早已疲惫不堪了。便去投降吧。",
		"约翰　那么，出航便定在明早吧。露琪亚一路奔波，想必也累坏了。",
		"卡特琳娜　嗯，我没意见。",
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
		"埃泽基尔司令　前方舰队，立刻停船！否则本舰队即刻开火！",
		"约翰　且慢！我有要事，欲与埃泽基尔司令一谈！",
		"埃泽基尔司令　本官便是司令官埃泽基尔。",
		"约翰　在下乃葡萄牙的约翰·{称呼}，出身{称呼}公爵家。",
		"约翰　我方绝无交战之意，只因有要事相托，特此前来寻访阁下。",
		"埃泽基尔司令　我方亦无意与贵舰队交锋。然本官身负火急军令。",
		"埃泽基尔司令　须先将那海盗缉拿剿灭！",
		"埃泽基尔司令　阁下之言，容本官完成军务后再行聆听。",
		"卡特琳娜　请留步，司令！我现在便向您投降！",
		"埃泽基尔司令　你说什么！？",
		"卡特琳娜　所以，请您听一听那位葡萄牙人的呈辞吧！恳请您了，司令！",
		"埃泽基尔司令　既如此，本官便以骑士之礼洗耳恭听。讲吧！",
		"约翰　说来实乃家丑，但我不得不向阁下道出葡萄牙的内情。",
		"约翰　如今葡萄牙国内已分裂为两派：一派是主张开明革新的{称呼}家，另一派",
		"约翰　则是以门阀贵族为首的马丁内斯侯爵一党。",
		"约翰　{称呼}家虽出身寒微贵族，却深蒙国王陛下信赖，亦颇得国民拥戴。",
		"约翰　马丁内斯一党对此极为愤懑，竟暗中谋划了一桩惊天阴谋。",
		"约翰　他们企图在南美密林深处伪造一座祭司王约翰王国，借此蛊惑笼络基督教徒，",
		"约翰　妄图向世界发动第二次十字军东征。",
		"约翰　他们将那处巢穴称作「神圣王国」。",
		"约翰　其真正野心，乃是将整个世界统统置于自己的掌控之下！",
		"卡特琳娜　神圣王国在亚马逊河上游修筑了一座要塞。",
		"卡特琳娜　我兄长米凯尔无意间发现了它，却在返航禀报途中，惨遭马丁内斯一党暗害！",
		"埃泽基尔司令　嗯，实不相瞒，本官麾下的侦察队亦曾来报，称亚马逊河上游确有一座形迹可疑的要塞。",
		"埃泽基尔司令　想来那便是你们所说的神圣王国了。",
		"埃泽基尔司令　既如此，本官断不能坐视不理。此番便助你们一臂之力！",
		"埃泽基尔司令　同为伊比利亚子民，正该并肩共赴此战！",
		"约翰　多谢司令成全！便由我舰队在前引路，请随我们前来！",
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
		"马丁内斯侯爵　唔噢——老夫的舰队、老夫的夙愿，老夫的宏图霸业……竟葬送在法雷尔家的毛头小子手里……呃啊——",
		"约翰　你的野望，已然化作泡影！下地狱去为你犯下的滔天罪行赎罪吧！",
		"洛克　 提督……",
		"约翰　怎么了，洛克？",
		"洛克　没什么，只是觉着……仿佛看到了公爵大人年轻时的模样啊。",
		"约翰　是吗？走吧，咱们回里斯本去！",
		"卡特琳娜　 约翰。",
		"约翰　卡特琳娜，你那边战况如何？",
		"卡特琳娜　自马丁内斯伏诛那一刻起，他们便成了乌合之众，不堪一击、溃不成军了。",
		"卡特琳娜　而且埃泽基尔司令也已成功摧毁敌军要塞了呢。",
		"洛克　提督，已目视确认埃泽基尔司令的舰影！对方升起信号旗了！",
		"约翰　旗语说了些什么？",
		"洛克　「恭贺贵舰队大获全胜，亦期来日重逢、再决雌雄。」提督，以上便是全部旗语。",
		"约翰　重逢与再战么……真希望下回相见，依然能以盟友身份并肩而立啊。",
		"洛克　提督，咱们该如何回复？",
		"约翰　不必了，就此作罢吧。比起这个，全帆启航，回里斯本去！",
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
		"莱昂　嗯。",
		"莱昂　洛克。",
		"洛克　在，老爷。",
		"莱昂　依你看，约翰现在怎么样？",
		"洛克　是，比起从前，少爷可坚强多了。",
		"莱昂　有你这句话，我就放心了。",
		"莱昂　约翰。",
		"约翰　在，父亲。",
		"莱昂　我要向陛下举荐你，接替我出任葡萄牙宰相。",
		"莱昂　你愿意吧？",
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
		"航海日志　航海足迹",
		"航海日志　从海盗卡恩手里救出阿尔贝托王子的，竟是一直追杀我的红发女海盗卡特琳娜·艾兰茨。那一次，多亏洛克机警，我们才得以脱险。",
		"航海日志　与卡特琳娜相遇",
		"航海日志　在马萨瓦，我们见到了阿克苏姆王国最后的国王塔法里一世。此后，等待我们的是一场与奥斯曼舰队的海上恶战。",
		"航海日志　马萨瓦的秘密",
		"航海日志　在日本的长崎，我与恩里科道别。虽说心里万分不舍，可传教是他的使命。为了让他安心上路，我们笑着告了别。",
		"航海日志　长崎惜别",
		"航海日志　能从海盗手里救出露琪亚，还得感谢当初劫走她的卡特琳娜。正是这件事让我下定决心，要与卡特琳娜和埃泽基尔的无敌舰队联手，粉碎马丁内斯的野心。",
		"航海日志　救出露琪亚",
		"航海日志　回到里斯本，迎接我们的是雷鸣般的欢呼声。父亲终于承认，我已经是一名真正的航海者了。",
	],
	"lost": [
		"航海日志　约翰的旗舰未能离开亚马孙河。他的航海记录就此中断。",
	],
}

const ROOM_STAGES := {
	"letter": LETTER, "letter_hint": LETTER, "letter_manor": LETTER, "letter_notice": LETTER,
	"sakai_manor": SAKAI_VISIT, "sakai_tavern": SAKAI_VISIT,
	"sakai_hint": SAKAI_VISIT, "sakai_enrico": SAKAI_VISIT,
	"south_arrival": SOUTH_AMERICA, "street_chase": SOUTH_AMERICA, "wrong_tavern": SOUTH_AMERICA,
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
var marco_greeting := false
var south_visits := 0
var chase_seed := randi()
var chase_pending := false
var pursuit_ticks := 0
var rendezvous_day := -1
var duel: Duel
var encounter_group := -1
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
					_: return open_scene("letter_notice", port, slot)
		SAKAI_VISIT:
			if port == LISBON:
				match slot:
					MANOR: return open_scene("sakai_manor", port, slot)
					TAVERN: return open_scene("sakai_tavern", port, slot)
			if port == SAKAI:
				if slot == MANOR:
					return open_scene("sakai_enrico", port, slot)
				return open_scene("sakai_hint", port, slot)
		SOUTH_AMERICA:
			if is_south_port(port):
				if slot == TAVERN and south_visits >= 2:
					south_port = port
					return open_scene("rudolf_intro", port, slot)
				if slot != TAVERN and south_visits >= 2:
					return open_scene("wrong_tavern", port, slot)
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
	pursuit_ticks = 0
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
		encounter_group = fleet_id
		open_scene("martinez" if retreats == 0 else "martinez_rematch")
		if retreats == 0: page = 1 # JP first contact begins at 1140.
		return true
	return false


const Contacts := preload("res://fleet_contacts_catalog.gd")
const Crew := preload("res://recruit_population.gd")
# MD JP $17D2 + $90 * fleet, treasury word +$24, carried item +$1D.
# A flagship is not necessarily the first ship. E.g. $FF746A -> $FFD5F0 for 62.
# Fallback for story-only ships without an active world record. These are
# snapshot values, not constants in the cartridge (see JP_CLOCK_AND_EVENTS).
const PURSES := [35,109,108,109,108,108,109,30,40,109]
const GOODS := [255,62,61,255,57,54,54,255,255,56]
const COURSES := [0,3,3,0,0,2,0,0,0,0]
const RIVER_SHIPS := ["carrack","carrack","carrack","carrack","md_ship_10","md_ship_10","nao","md_ship_10","md_ship_10","md_ship_10"]


static func contact_models(slot:int) -> Array:
	return RIVER_SHIPS if slot == 60 else Contacts._ships.fleets[str(slot)]


@warning_ignore("integer_division")
func amazon_opponent(live:Dictionary={}) -> Dictionary:
	if encounter_group < 60 or encounter_group > 69: return {}
	var profile := {"record":60,"combat":16,"navigation":7,"abilities":[95,100,100,100,68,80,70,51]}
	for value: Dictionary in Contacts.COMMANDERS.data:
		if int(value.fleet) == encounter_group:
			profile = value
			break
	var name := "海盗提督"
	for entry: Dictionary in Crew.FIXED_NAMES.data.entries.crew:
		if int(entry.get("md_record", -1)) == int(profile.record):
			name = entry.name
			break
	var level := int(profile.combat)
	var nav := int(profile.navigation)
	var tier := level / 8 if level < 24 else 3 + nav % 3
	var captain := {"id":"md_crew_%03d" % int(profile.record), "name":name, "navigation":nav, "combat_level":level,
		"courage":int(profile.abilities[4]), "swordsmanship":int(profile.abilities[5]), "luck":int(profile.abilities[7]),
		"weapon_id": Contacts.DUEL_WEAPONS[tier], "armor_id": Contacts.DUEL_ARMOR[mini(nav,24) / 8]}
	var models: Array = contact_models(encounter_group)
	var ships: Array[Dictionary] = []
	var flag := 0
	for index in models.size():
		var model: String = models[index]
		var ship := Contacts.encounter_specs(model).duplicate()
		if int(ship.hull_max) > int(ships[flag].hull_max if not ships.is_empty() else 0): flag = index
		ship.merge({"id":"amazon-%d-%d" % [encounter_group,index], "model_id":model,
			"name":"海盗舰 %d" % (index+1)})
		ships.append(ship)
	ships[flag].name = name + "旗舰"
	var index:=encounter_group-60
	return {"nation":6, "slot":encounter_group, "mission_id":"amazon", "admiral":captain, "ships":ships, "flagship_id":ships[flag].id,
		"gold":Contacts.victory_gold(int(live.get("treasury",PURSES[index]))),
		"sea_course":int(live.get("sea_course",COURSES[index])), "loot_item":int(live.get("loot_item",GOODS[index]))}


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
			if encounter_group == -1: _fill_prizes()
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
	# JP 1067 replaces the ordinary suggestion (1069) on the chase branch.
	if scene == "south_arrival" and chase_pending and page == 2:
		page = LINES[scene].size()
	# 1029–1031 are the message from Marco after reading the letter.
	if scene == "sakai_enrico" and page == 33 and not marco_greeting:
		page = LINES[scene].size()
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
		"letter_manor", "sakai_manor":
			if completed == "sakai_manor": marco_greeting = true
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
			pursuit_ticks = 0
		"martinez", "martinez_rematch":
			battle_active = true
			edge_steps_remaining = BATTLE_EDGE_MOVES
			return "finale_battle"
		"victory":
			if encounter_group == -1:
				open_scene("prize_notice")
			else:
				stage = RETURN_LISBON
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
	var data := {"journal_revision": 1, "encounter_group": encounter_group, "south_revision": 1, "pursuit_ticks": pursuit_ticks, "sakai_revision": 1, "marco_greeting": marco_greeting, "letter_revision": 1, "stage": stage, "scene": scene, "page": page, "port": scene_port, "slot": scene_slot,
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
	var group: Variant = data.get("encounter_group", -1)
	if not valid_integer(group, -1, 69) or (group != -1 and group < 60): return false
	var next_stage: Variant = data.get("stage")
	var next_scene: Variant = data.get("scene")
	var next_page: Variant = data.get("page")
	if not data.has("journal_revision"):
		if next_scene == "ending":
			if not valid_integer(next_page,0,14): return false
			next_page = [0,1,2,3,4,5,6,7,11,12,13,14,15,16,17][int(next_page)]
		elif next_scene == "epilogue":
			if not valid_integer(next_page,0,5): return false
			next_page = [1,3,7,9,9,9][int(next_page)]
	if next_scene == "victory" and not data.has("encounter_group"):
		if not valid_integer(next_page, 0, 10): return false
		next_page = [0,1,2,5,6,10,11,12,13,14,15][int(next_page)]
	# Older saves collapsed two letter breaks and the explanation on 0985–0986.
	if not data.has("letter_revision"):
		if next_scene == "letter":
			if not valid_integer(next_page, 0, 12): return false
			next_page = [0,1,2,3,4,6,7,9,10,12,13,14,15][int(next_page)]
		elif next_scene == "letter_hint":
			if not valid_integer(next_page, 0, 0): return false
			next_page = 2
	var next_greeting: Variant = data.get("marco_greeting", false)
	if not next_greeting is bool: return false
	if not data.has("sakai_revision"):
		if next_scene == "sakai_enrico":
			if not valid_integer(next_page, 0, 19): return false
			next_page = [0, 1, 2, 5, 7, 10, 12, 13, 15, 16, 18, 21, 22, 23, 26, 27, 28, 30, 31, 32][int(next_page)]
		elif next_scene == "sakai_hint":
			if not valid_integer(next_page, 0, 1): return false
			next_page = 0 if next_page == 0 else 3
	var elapsed: Variant = data.get("pursuit_ticks", 0)
	if not valid_integer(elapsed, 0, 1000000): return false
	if not data.has("south_revision"):
		var breaks := {
			"rudolf_intro":[0,1,2,4,5], "rescue":[0,1,2,3,4,5,7,8],
			"council":[0,1,2,3,4,7,8,10,12,14,15,16,17,18,21,24,25,27,28,29,30,31,33,35,36,38,39,40,41,44,46,47,48,49],
			"alliance":[0,1,2,3,5,8,11,12,17,19,22,23,25,27]}
		if breaks.has(next_scene):
			if not valid_integer(next_page, 0, breaks[next_scene].size()-1): return false
			next_page = breaks[next_scene][int(next_page)]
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
	if not valid_integer(next_visits, 0, 2) or not valid_integer(next_day, -1, CalendarState.MAX_DAYS+365):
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
	pursuit_ticks = int(elapsed)
	marco_greeting = next_greeting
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
	encounter_group = int(group)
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
		"letter_notice": return port == LISBON and slot >= 0 and slot not in [GUILD, TAVERN, MANOR]
		"letter_hint", "sakai_tavern": return port == LISBON and slot == TAVERN
		"letter_manor", "sakai_manor", "ending", "epilogue": return port == LISBON and slot == MANOR
		"sakai_hint": return port == SAKAI and slot >= 0 and slot != MANOR
		"sakai_enrico": return port == SAKAI and slot == MANOR
		"south_arrival", "street_chase", "wrong_tavern": return is_south_port(port) and slot >= 0 and slot != TAVERN
		"rudolf_intro", "rudolf_win", "rudolf_loss", "rescue": return port == mission_port and is_south_port(port) and slot == TAVERN
		"council", "wait_morning", "too_early", "too_late": return port == mission_port and is_south_port(port) and slot == PIER
	return false


func valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) \
		and value >= minimum and value <= maximum
