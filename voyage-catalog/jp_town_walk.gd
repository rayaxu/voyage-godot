extends RefCounted
## 日版 $02AF68。城内行人每 8 帧决定一次走向，方向号从上起顺时针。
## 独立的随机状态，不因在码头等了一会儿而改动海上遭遇或商店抽取。
const STEP_SECONDS := 8.0 / 60.0
const DELTAS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const HEADINGS := ["up", "right", "down", "left"]
var seed: int = RandomNumberGenerator.new().randi()


func _roll(limit: int) -> int:
	seed = (seed * 0x41C64E6D + 0x3039) & 0xFFFFFFFF
	return ((seed >> 16) & 0x7FFF) % limit


## MD 城镇 32×32，行人范围比主角内缩一格。
static func within_street(x: int, y: int) -> bool:
	return x >= 1 and x <= 30 and y >= 2 and y <= 30


## 返回落脚点和朝向。地形与拥挤情况由街道场景检查。
func choose(index: int, origin: Vector2i, heading: int, vacant: Callable) -> Vector3i:
	if heading & 4:
		return Vector3i(origin.x, origin.y, heading)
	if _roll(10) == 0:
		heading = _roll(4)
	var dest := origin
	if _roll(5) == 0:
		dest += DELTAS[heading]
	if not vacant.call(index, dest):
		heading = (heading + _roll(3) - 1) & 3
		dest = origin
	return Vector3i(dest.x, dest.y, heading)
