extends RefCounted
## Only a strictly shorter voyage can replace the legacy chart. Distances use
## four neighbours and the game's 2 x 2 hull. See tests/bake_canal_chart.gd.
const Terrain = preload("res://lisbon_terrain.gd")
const Survey = preload("res://data/canal_chart.json")
const W = Terrain.WORLD.x
const N = W*Terrain.WORLD.y
const STEP = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
static var _gradients:={}
static var _port:=-1
static var _shortcuts:=PackedByteArray()

static func _field(key:String)->PackedByteArray:
	return Marshalls.base64_to_raw(key).decompress(N,FileAccess.COMPRESSION_ZSTD)

static func _position(index:int)->Vector2i:
	return Vector2i(index%W,index/W)

static func _choice(flags:int,mask:int)->int:
	if mask!=3:return flags & mask & 3
	if flags & 24:return 3
	if (flags & 3)==3:return 2 if flags & 4 else 1
	return flags & 3

static func passage(a:int,b:int,mask:int)->int:
	if not mask or a<0 or b<0 or a>=Survey.data.ports.size() or b>=Survey.data.ports.size():return 0
	return _choice(int(Survey.data.pairs[b][a]),mask)

static func distance(a:int,b:int,gate:int)->int:
	if gate==1:return int(Survey.data.s[a]+Survey.data.s[b])
	if gate==2:return int(Survey.data.p[a]+Survey.data.p[b])
	if gate==3:return int(Survey.data.between)+mini(int(Survey.data.s[a]+Survey.data.p[b]),int(Survey.data.p[a]+Survey.data.s[b]))
	return 0

static func _approach(start:Vector2i,gate:int)->Array[Vector2i]:
	var end:=int(Survey.data.from_suez if gate==1 else Survey.data.from_panama)
	if not _gradients.has(gate):
		_gradients[gate]=_field(Survey.data.suez if gate==1 else Survey.data.panama)
	var field:PackedByteArray=_gradients[gate]
	var cells:Array[Vector2i]=[start]
	var at:=start.y*W+start.x
	var dir:=0
	while at!=end:
		var choices:=field[at]
		if not choices:return []
		# Maintain course when more than one step is equally good.
		while (choices & (1<<dir))==0:dir=(dir+1)%4
		start+=STEP[dir]
		start.x=posmod(start.x,W)
		at=start.y*W+start.x
		cells.append(start)
	return cells

static func _build(start:Vector2i,b:int,flags:int,gate:int)->Array[Vector2i]:
	var first:=gate
	var last:=gate
	if gate==3:
		first=1 if flags&8 else 2
		last=3-first
	var path:=_approach(start,first)
	var tail:=_approach(_position(int(Survey.data.ports[b])),last)
	if path.is_empty() or tail.is_empty():return []
	if gate==3:
		var leg:Array=Survey.data.connector
		for i in range(1,leg.size()):
			path.append(_position(int(leg[i if first==1 else -1-i])))
	tail.pop_back()
	tail.reverse()
	path.append_array(tail)
	return path

static func trade(a:int,b:int,gate:int)->Array[Vector2i]:
	if gate==0 or passage(a,b,gate)!=gate:return []
	return _build(_position(int(Survey.data.ports[a])),b,int(Survey.data.pairs[b][a]),gate)

static func voyage(start:Vector2i,b:int,mask:int)->Array[Vector2i]:
	if mask==0 or b<0 or b>=Survey.data.ports.size():return []
	var at:=start.x+start.y*W
	if start.x<0 or start.x>=W or at<0 or at>=N:return []
	if b!=_port:
		_shortcuts=_field(Survey.data.shortcuts[b])
		_port=b
	var flags:=_shortcuts[at]
	var gate:=_choice(flags,mask)
	if gate:return _build(start,b,flags,gate)
	if Survey.data.cells.has(float(at)):
		return _from_lock(start,b,mask)
	return []

static func _from_lock(start:Vector2i,b:int,mask:int)->Array[Vector2i]:
	var packed:Array=Survey.data.locks[b]
	var bytes:=Marshalls.base64_to_raw(packed[1]).decompress(int(packed[0]),FileAccess.COMPRESSION_ZSTD)
	var orders:Dictionary=JSON.parse_string(bytes.get_string_from_utf8())
	var key:=str(mask*N+start.x+start.y*W)
	if not orders.has(key):return []
	var result:Array[Vector2i]=[start]
	for ch in str(orders[key]).to_ascii_buffer():
		start+=STEP[ch-48]
		start.x=posmod(start.x,W)
		result.append(start)
	return result
