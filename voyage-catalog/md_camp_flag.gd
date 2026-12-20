# JP VDP 0x70 and 0x74. Signal flag, 16x16, four display ticks per pose.
extends RefCounted

const INK := ["#00000000", "#ac8941", "#622020", "#cdcecd", "#8b898b", "#8b89ee", "#4144cd", "#41ee41", "#00aa00", "#202020", "#eeeeee", "#cd2000", "#eece8b", "#eeeeac", "#ee4441", "#000000"]
const CELLS := [
	[
		"0f00000000000000",
		"fcfffffff0000000",
		"fff2beebbff00000",
		"f1fbeeceebbfff00",
		"fcfbbecceeebbbf0",
		"fcfbeecccebbbf00",
		"fcfbbeeeeeebf000",
		"fcfb2fff2bbbbf00",
		"f1fff000ff2bbbf0",
		"f1f0000000fffbf0",
		"f1f0000000000ff0",
		"f1f0000000000000",
		"f1f0000000000000",
		"f2f0000000000000",
		"f1f0000000000000",
		"f2f0000000000000",
	],
	[
		"0f00000000000000",
		"fcfff00000000000",
		"fffb2ff00000fff0",
		"f1fbbbefffffbbbf",
		"fcfbbeeeeeeeebf0",
		"fcfbbbeecceebf00",
		"fcfbbeecccebbbbf",
		"fcfbbbeecceeebf0",
		"f1fff2beeeeeff00",
		"f1f00ff2bbb2f000",
		"f1f0000fffff0000",
		"f1f0000000000000",
		"f1f0000000000000",
		"f2f0000000000000",
		"f1f0000000000000",
		"f2f0000000000000",
	],
]

static var _cache: Dictionary = {}


static func texture(frame: int) -> Texture2D:
	if not _cache.has(frame):
		var tile := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		var rows: Array = CELLS[frame]
		for y in 16:
			for x in 16:
				var index := String(rows[y])[x].hex_to_int()
				tile.set_pixel(x, y, Color(INK[index]))
		_cache[frame] = ImageTexture.create_from_image(tile)
	return _cache[frame]
