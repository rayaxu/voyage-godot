extends RefCounted
## The tile ids and the walk mask are the originals supplied by PortUI.
## No visual coordinate, prop, building size or drawing style is used here.
const SIDE := 32
var plants := PackedByteArray()

static func foliage(tile: int) -> bool:
	return tile == 0x19 or tile == 0x1a or (tile >= 0x28 and tile <= 0x2f)

func configure(tiles: PackedByteArray) -> void:
	plants.resize(SIDE*SIDE)
	plants.fill(0)
	if tiles.size() != plants.size(): return
	# Preserve the perimeter. Some towns draw bushes in the off-map margin.
	for y in range(1,SIDE-1):
		for x in range(1,SIDE-1):
			var index := y*SIDE+x
			if foliage(tiles[index]): plants[index] = 1

func opens(x: int, y: int) -> bool:
	return x >= 0 and x < SIDE and y >= 0 and y < SIDE and plants[y*SIDE+x] != 0
