extends RefCounted
# The two court delegates never walk. Their idle cells use the MD 16px grid.
const INK := {
	"k":"21131c", "n":"312335","h":"5f5165","b":"9c4d38","s":"e99962","f":"ffcf89","w":"fff3c4",
	"y":"ffce43","g":"a86e32","j":"28a777","r":"a21d24","l":"ea4432","d":"661b2a",
	"p":"643784","u":"a570be","v":"392447","t":"4da899"
}
const KEEPER := [
	"......kkkk......",
	".....khnnnk.....",
	"....khnnnnnk....",
	"....kyygjyyk....",
	"....kfffffsk....",
	"...kskbsbkssk...",
	"....ksffssbk....",
	".....kbssbk.....",
	"....klrwwrdk....",
	"...klrgyygrdk...",
	"...klyssfsydk...",
	"...krdkggkdrk...",
	"....krygyrdk....",
	"....klrrrddk....",
	"....kddddddk....",
	".....kk..kk....."
]
const ENVOY := [
	"........kkk.....",
	".......khnk.....",
	"......khnnk.....",
	".....khnnnk.....",
	"....knnnnnnk....",
	"....kfffffsk....",
	"....kskffksk....",
	"....kbfsffbk....",
	".....kbbssk.....",
	"....kupwtpuk....",
	"...kupuwwpupk...",
	"...kpvsffsppk...",
	"...kuppvppupk...",
	"....kppttppk....",
	"....kvvvvvvk....",
	".....kk..kk....."
]
static func animation(id:String) -> Dictionary:
	var rows:Array=KEEPER if id=="nanjing_keeper" else ENVOY
	var image:=Image.create(16,16,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in 16:
		for x in 16:
			var key:String=rows[y][x]
			if key!=".":image.set_pixel(x,y,Color(INK[key]))
	var texture:=ImageTexture.create_from_image(image)
	return {"fps":1.0,"directions":{"down":{"idle":texture,"walk":[texture]}}}
