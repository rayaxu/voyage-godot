extends RefCounted
## Eight headings at the same 16×16 scale and mast height as the other
## vessels. Fore and aft are different views, port mirrors starboard.
## The small pennant and foam change on the second sailing frame only.
const Regional = preload("res://regional_ships.gd")
const PALETTE := {
	"#":Color("#202020"), "R":Color("#cd2000"), "D":Color("#622020"),
	"G":Color("#ac8941"), "Y":Color("#eece8b"), "W":Color("#eeeeee"),
	"S":Color("#cdcecd"), "B":Color("#8b89ee"), "A":Color("#ee6941")
}
# The Haicang's orange highlights pick out the ribs of two red sails.
const HAICANG := [
[
".....####......",
"....#YR#G#.....",
".....###G###...",
"..####G#G#AY#..",
"..#YAAARRRRD#..",
"..#DGGGDDDDD#..",
".#YAARRRRRRD#..",
".#DGGGDDDDDD#..",
"..#ARRRDRRD#...",
".############..",
".#YYGWWWWWGY#..",
"..#DGDDDDGG#...",
"..#GRRYYYRG#...",
"...#DDRRRD#....",
"....######....."
],[
"....#####......",
"...#AYR#G#.....",
"....####G###...",
"..####.#G#YR#..",
"..#YAA##G#AD#..",
".#AARDD#GYRR#..",
".#DDGDD#GDDR#..",
".#ARRRD#ARRD###",
"..#DDDGY###G#Y#",
".######G#AAR#G#",
".#YGWWG####YG#.",
".#DYYYYGGYYGD#.",
"..#DRRDDDGRD#..",
"...#DYRRRRD#...",
"....#######...."
],[
"......###......",
"....##YR#G#....",
"..###.###G##...",
".#YRA#.#GYRA#..",
".#GDD#.#GDDRD#.",
".#ARR#.#GYARR#.",
".#RDD#.#GDDDD#.",
".#YAR#.#GARRD#.",
".##GG###G####.#",
"##D##GYG#G###G#",
"#YYGGGG###GYYY#",
".#DRRRYGGYGRD#.",
".#DGGDDRRRDD#..",
"..#DRRYGYRD#...",
"...########...."
],[
"......####.....",
"....##YR#G#....",
"....#####G##...",
"..###.#YYAAA#..",
".#YA###DDGDD#..",
".#GD##YARRRRD#.",
".#AR##GDDDDDD#.",
".#RD##YARRRRD#.",
".##G##DDDGDD#..",
".#DY#YARRRD###.",
"..#D####G##GY#.",
"..#DRYG###GY#..",
"...#DRRYYRRD#..",
"....##DGGGD#...",
"......#####...."
],[
"......#####....",
"......#G#RY#...",
"....###G#####..",
"...#YAAGRRRD#..",
"...#GDDGDDDD#..",
"..#YAARGARRRD#.",
"..#GDDDGDDDDD#.",
"..#YAARGARRRD#.",
"..#GDDDGDDDDD#.",
".#G#ARRGRRRD#G#",
"..#Y###G####Y#.",
"..#DRGYGYGRRD#.",
"...#DRYGYRRD#..",
"....#RDGDRD#...",
".....##G##....."
]]
# Shuinsen: high stern, a light square sail with a vermilion seal.
const RED_SEAL := [
[
"......####.....",
".....#WR#G#....",
"......###G##...",
"..###########..",
".#GWWWWWWWWYS#.",
".#SWWWRRWWWWG#.",
".#SWWRRRRWWWG#.",
".#SWWWRRWWWWG#.",
"..#YYYYYYYYG#..",
".#####GG#####..",
".#YWSSWWSSWY#..",
"..#RRGYGYRR#...",
"..#DGDDDDGD#...",
"...#DYYYYD#....",
"....######....."
],[
"......###......",
"....##RW#G#....",
"....#####G##...",
"..####WWWGYS#..",
"..#WWWWWRRGY#..",
"..#SWWWRRRGY#..",
".#GWWWWRRGYG##.",
".#GWWWWYYY#SWG#",
"..#YYYYGG##SGY#",
"..##G###GG##Y#.",
".#YYYYWS##YGG#.",
".#RRRGGGGGRD#..",
"..#DDYYYYRD#...",
"...#GDDRRD#....",
"....######....."
],[
"......####.....",
"....##RW#G#....",
"...######G##...",
"..#W#..#YSWW#..",
"..#SW##GWWWR#..",
"..#SW##GWWRR#..",
".#GWW##GWWWRG#.",
".#GYY##GWWWYG#.",
".###G###YYYY##.",
"##YG#GG#G####G#",
"#YYGWWGGGYYYYY#",
".#RRRGGYYYRRD#.",
".#DYGDDDRRDD#..",
"..##DDYYGD##...",
"....######....."
],[
"......####.....",
"....##RW#G#....",
"....#####G###..",
"..####YYYYYY#..",
".#WW#WWWWWWYG#.",
".#WS#WWWRRWWG#.",
".#SG#WWRRRWWG#.",
".#SG#WWWRRWWG#.",
".##Y#SWWWWWYG#.",
".#DY##YYYYYG##.",
"..#RR####G##Y#.",
"..#DDYGG#GYG#..",
"...##RRYGYRD#..",
".....#DRGGD#...",
"......#####...."
],[
"......#####....",
"......#G#RW#...",
"....###G#####..",
"...#YYYYYYYG#..",
"..#GWWWWWWWWG#.",
"..#SWWWRRWWWG#.",
"..#SWWRRRRWWG#.",
"..#SWWWRRWWWG#.",
"..#SWWWWWWWWG#.",
".#G#YYYYYYYG#G#",
"..#Y###G####Y#.",
"...#RGWGWGRR#..",
"...#DDYGYDD#...",
"....#RDGDR#....",
".....##G##....."
]]

static var cache := {}

static func for_model(model_id:String, fallback:Texture2D) -> Texture2D:
	var kind := Regional.art_id(model_id)
	if kind != "haicang" and kind != "red_seal": return fallback
	if not cache.has(kind):
		cache[kind] = _sheet(HAICANG if kind == "haicang" else RED_SEAL)
	return cache[kind]

static func _sheet(views:Array) -> Texture2D:
	var atlas := Image.create_empty(128,32,false,Image.FORMAT_RGBA8)
	for facing in 8:
		var side := mini(facing,8-facing)
		for frame in 2:
			var corner := Vector2i(facing*16,frame*16)
			for row in views[side].size():
				var line:String = views[side][row]
				for col in line.length():
					var ink := line[col]
					if ink == ".": continue
					var x := col
					if frame == 1 and row == 1 and ink in ["A","R","Y","W"]:
						ink = "Y" if ink == "R" else "R"
					if facing > 4: x = 15 - x
					atlas.set_pixelv(corner+Vector2i(x,row), PALETTE[ink])
			# Spray follows the hull. The transparent corner pixels stay
			# transparent so that shallow water and ports show underneath.
			for x in range(1+frame,15-frame):
				var y := 15 - int(absf(x-7.5)*0.43)
				if side==2:y-=int(x<=3)
				if posmod(x+side+frame,5)==0:continue
				if atlas.get_pixelv(corner+Vector2i(x,y)).a>0:continue
				var foam := "W" if posmod(x+frame,3) else "S"
				atlas.set_pixelv(corner+Vector2i(x,y),PALETTE[foam])
	return ImageTexture.create_from_image(atlas)
