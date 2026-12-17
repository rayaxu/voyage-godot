extends RefCounted
# JP $1FDA8 -> $203EE -> $20542 / $2042E.
const Stream := preload("res://jp_battle_damage.gd")

static func flagship(max_hulls:Array) -> int:
	var lead := 0
	for i in range(1,max_hulls.size()):
		if int(max_hulls[i]) > int(max_hulls[lead]): lead=i
	return lead

@warning_ignore("integer_division")
static func facing(course:int) -> int:
	return (course*5/7)%6

static func anchor(relative:Vector2i) -> Vector2i:
	return Vector2i(12,12)+relative.clamp(Vector2i(-2,-2),Vector2i(2,2))*4

static func place(stream:Stream, used:Dictionary, center:Vector2i, count:int) -> Array[Vector2i]:
	var result:Array[Vector2i]=[]
	for i in count:
		var cell:=center
		# On a blocked flagship square the 68000 uses the original X
		# as the base of BOTH rolls. Escorts use the actual flagship.
		var origin:=Vector2i(center.x,center.x) if i==0 else result[0]
		var attempts:=0
		while (i>0 and attempts==0) or used.has(cell) or cell.x<0 or cell.y<0 or cell.x>=32 or cell.y>=31:
			if attempts>=1024: return []
			cell=origin+Vector2i(stream.roll(8)-4,stream.roll(8)-4)
			attempts+=1
		used[cell]=true
		result.append(cell)
	return result
