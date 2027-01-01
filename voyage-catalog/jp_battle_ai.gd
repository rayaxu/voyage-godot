extends RefCounted

# MD JP $144F0, $1EA30 and $1F732. Coordinates use odd columns shifted down.
const SIZE := Vector2i(32,31)
const EVEN := [Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(-1,-1)]
const ODD := [Vector2i(0,-1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0)]
const EXITS := [0,31,960,991,15,16,448,480,479,511,975,976]

static func step(cell: Vector2i, face: int) -> Vector2i:
	return cell + (ODD if cell.x & 1 else EVEN)[face]

static func key(cell: Vector2i) -> int:
	return cell.x + 32*cell.y

static func coords(k: int) -> Vector2i:
	return Vector2i(k & 31,k >> 5)

static func distance(a: Vector2i,b: Vector2i) -> int:
	var dx := absi(a.x-b.x)
	var dy := absi(2*(a.y-b.y)+(a.x&1)-(b.x&1))
	return (dx + maxi(dx,dy)) >> 1

static func in_arc(a: Vector2i,b: Vector2i,face: int,reach: int) -> bool:
	var gap := distance(a,b)
	if gap == 1 or gap > reach: return false
	var dx := b.x-a.x
	var dy := 2*(b.y-a.y)+(b.x&1)-(a.x&1)
	if face%3 == 0: return absi(dy)<=absi(dx)
	return absi(dy)>=absi(dx) and (dx*dy>=0 if face%3==1 else dx*dy<=0)

# $1FD00 uses one shared 32-bit draw. Fleet group is the commander's slot.
@warning_ignore("integer_division")
static func order(seed: int, courage: int, group: int, ammo: int, sail: bool) -> Array:
	var next := (seed*0x41c64e6d+0x3039)&0xffffffff
	var mode := 2 if ((next >> 16)&32767)%50 > courage else 3
	if ammo>0 and sail: mode |= 16
	if group%10 in [1,2,3,4] and group/10!=6: mode |= 8
	return [mode,next]

static func outcome(first: int, second: int, player: int, dusk: bool) -> int:
	if dusk: return 1
	for i in 2:
		var state := first if i==0 else second
		if state: return (5 if i==player else 4) - (2 if state&4 else 0)
	return 0

static func choose(actor: Dictionary, opponents: Array, lock := -1) -> Array:
	var indices := range(opponents.size())
	if lock >= 0 and lock < opponents.size(): indices.push_front(lock)
	for i in indices:
		var foe: Dictionary = opponents[i]
		if foe.hull<=0 or foe.crew<=0 or int(foe.mode)&64: continue
		if distance(actor.cell,foe.cell)==1: return [2,i]
		if actor.ammo and in_arc(actor.cell,foe.cell,actor.face,actor.reach): return [1,i]
	return [0,-1]

var actor: Dictionary
var rivals: Array
var wind := 0
var blocked := {}
var mask := {}
var value := {}
var paths := {}
var turning := 0

func _threat(cell: Vector2i) -> int:
	var total := 0
	for foe in rivals:
		# $1E4F8 / $1E522 reload the original coordinate on the interior branch.
		if cell.x>foe.cell.x and foe.cell.x<26: continue
		if cell.y>foe.cell.y and foe.cell.y<26: continue
		var gap := distance(foe.cell,cell)
		if gap == 1: total += int(foe.contact)
		elif foe.ammo and in_arc(foe.cell,cell,foe.face,foe.reach): total += int(foe.ratings[gap-1])
	return total & 255

func _score(cell: Vector2i,face: int) -> void:
	if not (int(actor.mode)&3): return
	var k := key(cell)
	var ranged := 2 if int(actor.mode)&16 else 1
	for foe in rivals:
		var gap := distance(cell,foe.cell)
		var points := -1
		if actor.ammo and in_arc(cell,foe.cell,face,actor.reach):
			points = int(foe.ratings[gap-1])*ranged
		if gap == 1: points = int(foe.contact)*(3-ranged)
		if points>=int(value.get(k,0)):
			value[k] = points & 255
			mask[k] = 128 | face

# $1E744: cells are marked when a further step is affordable. Keep visit
# order because an equal attack score can overwrite the recorded facing.
@warning_ignore("integer_division")
func _visit(cell: Vector2i,face: int,budget: int,momentum: int,path: Array) -> void:
	var k := key(cell)
	if not paths.has(k): paths[k] = []
	paths[k].append(path)
	var ready := mini(100,momentum+turning)
	for delta in [-1,0,1]:
		if delta and ready<50: continue
		var f: int = (face+delta+6)%6
		var dest := step(cell,f)
		if not Rect2i(Vector2i.ZERO,SIZE).has_point(dest) or blocked.has(dest): continue
		var cost := 1+mini(absi(f-wind),6-absi(f-wind))
		if delta==0: cost = 5 + cost*int(actor.speed)/100
		else: cost = 5 if cost<3 else 10-int(actor.rudder)*5/100
		if cost>budget: continue
		_score(dest,f)
		mask[k] = int(mask.get(k,15))|16
		_visit(dest,f,budget-cost,ready if delta==0 else 0,path+[f])

func _protect(ally: Dictionary) -> void:
	var count := 0
	var last := -1
	for f in 6:
		var pos := step(ally.cell,f)
		if not Rect2i(Vector2i.ZERO,SIZE).has_point(pos): continue
		if blocked.has(pos) and pos!=actor.cell: count+=1
		else: last = key(pos)
		# $1E9BC and $1E9E2 only clear a tile when movement bit 4 is set.
		# An attack-only facing in the bow hex survives this pass.
		if f==ally.face and (int(mask.get(key(pos),0)) & 16): mask.erase(key(pos))
	if count==5 and (int(mask.get(last,0)) & 16): mask.erase(last)

@warning_ignore("integer_division")
func _destination(mode: int,goal: Vector2i) -> int:
	var keys := mask.keys()
	keys.sort()
	var best := 0
	var limit := 255
	var far := 0
	var weight := 0 if mode!=4 else 255
	for k in keys:
		if not (int(mask[k])&16): continue
		var cell := coords(k)
		var travel := distance(actor.cell,cell)
		if mode>=8:
			if cell.x in [0,31] or cell.y in [0,30]:
				if travel>far:
					far = travel
					best = k
			elif far==0:
				for exit_cell in EXITS:
					var gap := distance(cell,coords(exit_cell))
					if gap<limit:
						limit = gap
						best = k
			continue
		var gap := distance(cell,goal)
		var score := int(value.get(k,0))
		var threshold := weight
		if mode==0:
			gap = _threat(cell)
			score = 0
		elif mode==4:
			score = _threat(cell)
			threshold = ((weight*(10*mini(10,gap))/100+9)/10*10)&255
		else:
			gap = maxi(gap,actor.reach)
			threshold = ((weight*(120-10*mini(10,gap))/100+9)/10*10)&255
		if gap>limit: continue
		if gap==limit:
			if score==threshold and travel<=far: continue
			if (score>threshold if mode==4 else score<threshold): continue
		limit=gap
		weight=score
		far=travel
		best=k
	return best

func _route(k: int, goal: Vector2i) -> Array:
	var wanted := int(mask.get(k,15))&15
	if k==key(actor.cell):
		if wanted<6: return [wanted]
		var nearest := 255
		var facing := -1
		for delta in [-1,0,1]:
			var f: int = (int(actor.face)+delta+6)%6
			# $1ECFE tests the three bows even off-map. $1D948 uses unsigned
			# word X and doubled Y. $1EE22 compares only the low byte.
			var bow := step(actor.cell, f)
			var gap := distance(Vector2i(bow.x & 0xffff, bow.y & 0x7fff), goal) & 0xff
			if gap<nearest:
				nearest=gap
				facing=f
		return [facing] if facing >= 0 else []
	var fewest := 15
	var route := []
	for candidate in paths.get(k,[]):
		if wanted!=15:
			if candidate[-1]==wanted: route=candidate
			continue
		var turns := 0
		var previous := int(actor.face)
		for i in candidate.size():
			if previous!=candidate[i]: turns+=1
			previous=candidate[i]
		if turns<fewest:
			fewest=turns
			route=candidate
	return route

@warning_ignore("integer_division")
func _movement(own:Array,opponents:Array,index:int,wind_dir:int,force:int,obstacles:Dictionary)->int:
	actor = own[index]
	rivals = opponents
	wind = wind_dir
	blocked = obstacles.duplicate()
	mask.clear()
	value.clear()
	paths.clear()
	for ship in own+opponents: blocked[ship.cell]=true
	var raw := int(actor.skill)*int(actor.rudder)/200
	turning = mini(100,raw + raw*int(actor.level)/15)
	raw = (20+8*force*int(actor.speed)/150)*int(actor.skill)/100
	var budget := clampi(raw + raw*int(actor.level)/15,10,25)
	return budget

func plot_helm(unit:Dictionary, wind_dir:int, force:int, obstacles:Dictionary)->Dictionary:
	var budget:=_movement([unit],[],0,wind_dir,force,obstacles)
	_visit(actor.cell,actor.face,budget,actor.momentum,[])
	var routes:={}
	for k in paths:
		if k==key(actor.cell):continue
		var route:=_route(k,actor.cell)
		if not route.is_empty():routes[coords(k)]=route
	return routes

func plan(own: Array, opponents: Array, index: int, wind_dir: int, force: int, obstacles := {}) -> Array:
	var budget:=_movement(own,opponents,index,wind_dir,force,obstacles)
	var lead: Dictionary = own[0]
	var mode := int(actor.mode)&14
	# $13EAE leaves the old destination untouched when a ship escapes.
	if mode>=8 and (actor.cell.x in [0,31] or actor.cell.y in [0,30]):
		return [-1,[]]
	var goal: Vector2i = opponents[0].cell
	mask[key(actor.cell)] = 31
	for delta in [-1,0,1]: _score(actor.cell,(int(actor.face)+delta+6)%6)
	_visit(actor.cell,actor.face,mini(budget,int(actor.get("budget",budget))),actor.momentum,[])
	for ship in own: _protect(ship)
	var dest := _destination(mode,lead.cell if mode in [4,6] else goal)
	var path := _route(dest,goal)
	# $FFA95C retains zero when there is no eligible destination.
	# $143C0 consumes the path, then $14388 tests the ship's actual cell.
	return [dest,path]
