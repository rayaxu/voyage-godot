extends RefCounted

# JP $5256A. A coordinate is an integer hull origin plus two 0..59 remainders.
# Keep the port/terrain test at cell crossings, never on interpolated pixels.
const DIR := [Vector2i.UP,Vector2i(1,-1),Vector2i.RIGHT,Vector2i(1,1),
	Vector2i.DOWN,Vector2i(-1,1),Vector2i.LEFT,Vector2i(-1,-1)]
const BLOCKED := Vector4i(-1,-1,0,0)

static func encode(at: Vector2) -> Vector4i:
	var pos := Vector2i((at*60.0).round())
	return Vector4i(floori(pos.x/60.0),floori(pos.y/60.0),posmod(pos.x,60),posmod(pos.y,60))

static func position(state: Vector4i) -> Vector2:
	return Vector2(state.x,state.y)+Vector2(state.z,state.w)/60.0

static func pulse(state: Vector4i, course: int, units: int, water: Callable) -> Vector4i:
	var origin := Vector2i(state.x,state.y)
	var axis: Vector2i = DIR[course]
	var rem := Vector2i(state.z,state.w) + axis*units
	var carry := Vector2i(int(rem.x>=60)-int(rem.x<0), int(rem.y>=60)-int(rem.y<0))
	if carry==Vector2i.ZERO: return Vector4i(origin.x,origin.y,rem.x,rem.y)
	var cell := origin + carry
	# The native 2x2 footprint skips the seam column and holds latitude.
	if cell.x<0 or cell.x>=2159:
		cell.x+=axis.x
		cell.y=origin.y
	elif not water.call(cell):
		if not water.call(origin+axis): return BLOCKED
		if carry.x: rem.x = 59 if axis.x>0 else 0
		if carry.y: rem.y = 59 if axis.y>0 else 0
		return Vector4i(origin.x,origin.y,rem.x,rem.y)
	rem -= carry*60
	return Vector4i(posmod(cell.x,2160),posmod(cell.y,1080),mini(rem.x,59),mini(rem.y,59))

# $527FE, $52820, $52844 all reuse the original speed and origin.
static func steer(state: Vector4i, course: int, units: int, water: Callable) -> Vector4i:
	for turn in [0,1,-1]:
		var dest := pulse(state,posmod(course+int(turn),8),units,water)
		if dest!=BLOCKED: return dest
	return BLOCKED
