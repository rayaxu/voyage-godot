extends RefCounted
## Three independent sea encounters. The warrant travels by letter. Regional
## captains carry it, so an alternative route can avoid a patrol altogether.
const PASSAGES := {6: "wake", 7: "bounty", 9: "witness"}
const BITS := {"wake": 1, "bounty": 2, "witness": 4}
const PLANS := {
	"wake": {"title":"断羽 · 尾灯","brief":"博多派来的两条快船追上了片羽丸。趁天还黑，把他们甩在身后。",
		"manifest":"追牒第一道 · 堺奉行所","goal":"旗舰抵达西缘后撤出，或击退两艘追船。","limit":12,
		"player":[11,15],"hostiles":[["博多巡船",[15,14],46,38,10],["船行快艇",[13,19],37,32,8]],"transports":[]},
	"bounty": {"title":"西行客 · 买命钱","brief":"拦路船认得片羽丸的船印。带头的船主手里有一纸从堺辗转寄来的赏格。",
		"manifest":"辨认船头挂着铜锣的雇船","goal":"十六回合内迫使领头的铜锣船停航，僚船便会散去。","limit":16,
		"player":[17,12],"hostiles":[["铜锣船",[12,12],66,54,17],["赏格快艇",[18,17],46,34,13]],"transports":[]},
	"witness": {"title":"换海 · 无名的签押","brief":"有人冒用英格兰的名义拦船。奥托只拦住东侧的尾船，迎头那一关得由片羽丸自己闯。",
		"manifest":"友舰 · 奥托的巡舰，由他自行指挥","goal":"旗舰驶抵西缘后撤出，或迫使前方的拦路船停航。","limit":15,
		"player":[16,15],"hostiles":[["拦路船",[9,14],72,64,22],["跟梢船",[21,16],61,50,14]],"transports":[]}
}

static func valid(mask:Variant,id:String,step:int)->bool:
	if not (mask is int or mask is float) or mask<0 or mask>7 or int(mask)!=mask:return false
	if id!="urano":return mask==0
	for milestone:int in PASSAGES:
		if step<milestone and (int(mask)&BITS[PASSAGES[milestone]])!=0:return false
	return true

static func patrol(step:int,mask:int,point:Vector2)->String:
	var kind:String=PASSAGES.get(step,"")
	if kind.is_empty() or (mask&BITS[kind])!=0:return ""
	match kind:
		"wake":
			if point.x>=840 and point.x<=1010 and point.y>=415 and point.y<=543:return kind
		"bounty":
			if point.x>=641 and point.x<=743 and point.y>=490 and point.y<=664:return kind
		"witness":
			# Include the western approaches to the Strait for a Suez voyage.
			if point.x>=30 and point.x<=128 and point.y>=382 and point.y<=645:return kind
	return ""

static func scene(kind:String,after:bool,mask:int)->Dictionary:
	var s:={"title":PLANS[kind].title,"room":"sea","pursuit":kind,"returning":after,"lines":[]}
	match kind:
		"wake":
			s.lines=[
				["阿澄","追","哥，把尾灯吹了。"],
				["浦野新八郎","追","可后面那两条船不就跟丢了？"],
				["阿澄","迎","就是要甩开他们。舅父给家里那盏灯补了块红纸，连这块补丁他们也照着糊了一片。"],
				["浦野新八郎","迎","……船行的人？"],
				["阿澄","布","嗯。方才冲我们喊话的，是常来收船钱的平六。他说奉行拿到了幕府的追牒。"],
				["浦野新八郎","散","平六还欠我一顿酒呢。吹灯！趁月亮没出来，往西走！"]
			] if not after else [
				["浦野新八郎","散","听不见橹声了。阿澄，火折子呢？"],
				["阿澄","散","再等等。我怕一亮灯，他们又咬上来。"],
				["浦野新八郎","散","那就摸黑吃。给，饭团。"],
				["阿澄","散","……哥，你连包饭团的竹叶也咬下去了。"]
			]
		"bounty":
			s.lines=[
				["阿澄","迎","前面那条船上，有人拿笔在空中比画写字。"],
				["浦野新八郎","迎","浦……野……我没见过他。"],
				["阿澄","布","他写的是赏金数目。十、百……真够大方，我们兄妹俩够买三条船了。"],
				["浦野新八郎","追","这回连来历都不用问了。听，前船有人在敲锣。" if mask&1 else "隔了这么远，堺的文书倒比我们先到了。"],
				["阿澄","追","哥，听！锣一响，后船才转舵。"],
				["浦野新八郎","布","认准那面铜锣。我要问问，谁肯出这笔钱！"]
			] if not after else [
				["阿澄","救","这是他交出来的赏格。你闻闻，纸上有股什么气味？"],
				["浦野新八郎","救","丁香。我们在马六甲歇脚的货栈里，连枕头都是这股味道。"],
				["阿澄","迎","背面写着「领赏凭船印一枚」。哥，没说要活人。"],
				["浦野新八郎","散","把印收好。今晚我来守，你睡舱里。"]
			]
		"witness":
			s.lines=[
				["阿澄","追","哥你看，后面那条船方才还挂着商旗。怎么转眼成了英格兰的官船？"],
				["浦野新八郎","迎","前船刚送来拘票，后船又要验船。喂！哪位才是奥托提督？"],
				["奥托","援","我就是。英格兰海军奥托。烦请把他们给你的那张纸递过来。"],
				["阿澄","援","您先说清楚。上月十七，您人在哪里？"],
				["奥托","援","在岸上拔牙。左边，倒数第二颗。怎么？"],
				["阿澄","递","这就怪了。那天您还在海上，亲笔签了拘拿我们兄妹的文书。"],
				["奥托","递","拿来我看看。……呵，连我那一笔歪钩也学了去。"],
				["奥托","拦","他们收旗了！尾船交给我。年轻人，烦你从西侧绕过去！"]
			] if not after else [
				["奥托","递","姑娘，把纸翻过来。我在背面签了真名。"],
				["阿澄","递","等一等，墨还没干。……果然，有个歪钩。"],
				["浦野新八郎","递","到了里斯本，我该去哪里还您这份人情？"],
				["奥托","援","里斯本？替我给城里的牙医带句话——上回他说只疼一下。"],
				["阿澄","援","那到底疼了几下？"],
				["奥托","散","让他下回自己坐上去试试。祝二位一路顺风！"]
			]
	return s
