# Hand sprites from the MD JP yes/no prompt, palette index 0 is transparent.
# Left at rest / raised, then right at rest / lowered. Each row has 24 pixels.
extends RefCounted

const INK := ["#00000000", "#ac8941", "#622020", "#cdcecd", "#8b898b", "#8b89ee", "#4144cd", "#41ee41", "#00aa00", "#202020", "#eeeeee", "#cd2000", "#eece8b", "#eeeeac", "#ee4441", "#000000"]
const CELLS := [
	[
		"000000000000000000000000",
		"000000000000000000000000",
		"aaaaaaaaaaaaaaaaaaaaa900",
		"adddddddddddddddddddd900",
		"adddddddddddddddddddd900",
		"adddddddddddddddddddd900",
		"adddddddddccccccddddd900",
		"addddddddc999919cdddd900",
		"adddddddc9ddcc9c9cddd900",
		"addddddd9dccc9dc99cdd900",
		"addddddc9c199cd9cd9cd900",
		"addddddc9cc9cc9cd99cd900",
		"addddddc9ccc99cc9cc9c900",
		"addddddc9cdc19c9cc99c900",
		"addddddc9cdd1c9cc9c9d900",
		"adddddddc9ccccc99c9cd900",
		"adddddddc9cccccc99cdd900",
		"adddddddc9cc1ccc9cddd900",
		"addddddc9ccd1119cdddd900",
		"adddddc9ccddcc9cddddd900",
		"addddddddcdcc9cdddddd900",
		"adddddddddcccdddddddd900",
		"adddddddddddddddddddd900",
		"999999999999999999999900",
	],
	[
		"000000000000000000000000",
		"000000000000000000000000",
		"aaaaaaaaaaaaaaaaaaaaa900",
		"a1ddddddddddddddddddd900",
		"ac2dddddddddddddddddd900",
		"adcdc999cdddddddddddd900",
		"addd91cd9cddcccdddddd900",
		"adddd9ccd9cc999cddddd900",
		"add2dd9cd9c99cc9cdddd900",
		"ad1ddd9ccc99cdc99cddd900",
		"a1cdddc9cc91cd9cd9cdd900",
		"acddddc91c9cc9cd99cdd900",
		"adddddc9ccc99cc9cc9cd900",
		"adddddc9cdc19c9cc99cd900",
		"adddddc9cdd1c9cc9c9cd900",
		"addddddc9ccccc99c9cdd900",
		"addddddc9cccccc99cddd900",
		"addddddc9cc1ccc9cdddd900",
		"adddddc9ccd1119cddddd900",
		"addddc9ccddcc9cdddddd900",
		"adddddddcdcc9cddddddd900",
		"addddddddcccddddddddd900",
		"adddddddddddddddddddd900",
		"999999999999999999999900",
	],
	[
		"000000000000000000000000",
		"000000000000000000000000",
		"aaaaaaaaaaaaaaaaaaaaa900",
		"addddddd221cddddddddd900",
		"addcccddddd221ddddddd900",
		"adc999cddddddd1cddddd900",
		"ac91d19cddcccdddddddd900",
		"ac91cd19cc999cccddddd900",
		"adc91cc9999cc999cdddd900",
		"addc9cc9c9c9cc9c9cddd900",
		"adddc99cc199cc9c9cddd900",
		"adddc9cdc9cc9c9c9cddd900",
		"adddc9dcc91c9c999cddd900",
		"adddc9dc9999291119cdd900",
		"adddc9ccc21111ccc9cdd900",
		"addddc9cccccc1ccc9cdd900",
		"adddddc911ccc1cc9cddd900",
		"addddddc99cccccc9cddd900",
		"adddddddcc9ccdcc9cddd900",
		"addddddddc9ccdddc9cdd900",
		"addddddddc9cccccddddd900",
		"addddddddddcccddddddd900",
		"adddddddddddddddddddd900",
		"999999999999999999999900",
	],
	[
		"000000000000000000000000",
		"000000000000000000000000",
		"aaaaaaaaaaaaaaaaaaaaa900",
		"adddddddddddddcccdddd900",
		"adddddddc22ddc999cddd900",
		"adddddc12dddc91c19cdd900",
		"addddc1dddddc9cd19cdd900",
		"adddcddddddc9cd19cddd900",
		"addddddddddc9cc9cdddd900",
		"addddddddcc9ccc9cdddd900",
		"adddddddc999999c9cddd900",
		"addddddc9cddcc9cc9cdd900",
		"adddddc91ccdc9cc9c9cd900",
		"adddddc9cc999cc9cc9cd900",
		"adddddc9c211299cc999c900",
		"adddddc9c1cc129c9cc9c900",
		"addddddc9ccc1119cc9cd900",
		"adddddddc9ccccc199cdd900",
		"addddddc9ccc1c19ccddd900",
		"adddddc9cccdc99cddddd900",
		"addddddcccddc9cdddddd900",
		"adddddddddccc9cdddddd900",
		"adddddddddddddddddddd900",
		"999999999999999999999900",
	],
]


static var _cache: Dictionary = {}


static func texture(frame: int) -> Texture2D:
	if not _cache.has(frame):
		var tile := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		var rows: Array = CELLS[frame]
		for y in 24:
			for x in 24:
				var index := String(rows[y])[x].hex_to_int()
				tile.set_pixel(x, y, Color(INK[index]))
		_cache[frame] = ImageTexture.create_from_image(tile)
		_cache[frame].set_meta(&"hd_subject","hand/"+str(frame))
	return _cache[frame]
