extends RefCounted
# JP $1DF62, $1E01A, $1F0B8 and $1F49E. Uses the battle's shared RNG.
# Draw counts measured from the active-ship pointer and RNG in two
# seven-ship turns. Branches with a duel or a sinking need separate traces.
const SELECT_DRAWS := 18
const STEP_DRAWS := 9
const SALVO_START := 12
const SALVO_RECOVERY := 45
const BOARD_END := 98
var state: int

# Measured between damage and selection of the next vessel. The slow
# part follows the longer screen axis of the 16x16 staggered grid.
# Equal hex ranges need not take the same number of presentation draws.
static func salvo_end(source: Vector2i, target: Vector2i) -> int:
	var x := 16 * absi(source.x - target.x)
	var y := 8 * absi(2 * (source.y - target.y) + (source.x & 1) - (target.x & 1))
	return SALVO_RECOVERY + maxi(x, y)


# JP $1D710/$1D7A0/$1D81A. Only the admiral can draw on posts 3 and 5.
# The boarding coefficient was already set at deployment ($1FFFA).
static func assist(stats:Dictionary,aides:Array) -> void:
	for aide:Dictionary in aides:
		var data:Dictionary=aide.get("stats",{})
		stats.leadership=maxi(stats.leadership,int(data.get("统率力",0)))
		stats.sword=maxi(stats.sword,int(data.get("剑术",0)))
		stats.combat=maxi(stats.combat,int(data.get("战斗等级",0)))
		if int(aide.get("skills",0))&4: stats.gunner=1

func _init(seed:int) -> void:
	state=seed

# Battle presentation shares the $766E stream with the damage routine.
# Synchronized from the boundary before the first enemy is selected.
func advance(draws:int) -> void:
	for i in draws: state=(state*0x41c64e6d+0x3039)&0xffffffff

func roll(limit:int) -> int:
	if limit<=0: return 0
	state=(state*0x41c64e6d+0x3039)&0xffffffff
	return ((state>>16)&32767)%limit

# JP $1FFFA reads the range and power before looking up $90ADC.
static func ratings(power:int,reach:int) -> Array:
	var values:=[0,0,0,0,0]
	for i in range(1,mini(5,reach)): values[i]=(11-i)*power
	return values

@warning_ignore("integer_division")
static func contact(sword:int, level:int, lead:bool) -> int:
	return (sword/2+sword*level/100)*(3 if lead else 2)/3

@warning_ignore("integer_division")
func _loss(a:Dictionary) -> int:
	var hands := (int(a.crew)+roll(10))*int(a.troops)/100
	var base := hands*int(a.contact)/100
	return clampi(base*(50+roll(int(a.sword)/2))/100,1,preload("res://voyage_rules.gd").integer("规则/boarding/limit",50))

static func boarding_loss(loss: int, protected: bool) -> int:
	return loss-floori(loss*preload("res://voyage_rules.gd").integer("规则/boarding/mitigation",15)/100.0) if protected else loss

func board(a:Dictionary,b:Dictionary,protect_a:=false,protect_b:=false) -> void:
	b.crew=maxi(0,b.crew-boarding_loss(_loss(a),protect_b))
	# Counterattack uses survivors, even when the minimum roll is the only loss.
	a.crew=maxi(0,a.crew-boarding_loss(_loss(b),protect_a))

@warning_ignore("integer_division")
func fire(a:Dictionary,b:Dictionary,gap:int,guard := false) -> int:
	var command := int(a.leadership)*int(a.combat)/100 + int(a.leadership)/2
	var guns := int(a.guns)
	# $1E0A0 branches on MOVE.B's sign flag, including counts 128..255.
	var gunners := mini((guns+int(guns>=128))/2,int(a.crew)*int(a.troops)/100/2)
	var power := int(a.ratings[clampi(gap-1,0,4)])*gunners/10
	var divisor := 20 if a.gunner else 40
	var hit := ((power+divisor-1)/divisor)*command/100
	hit = hit*(50+roll(int(a.sword)/2))/100
	hit = clampi(hit,1,50+roll(int(a.combat)/2))
	var wear := 0
	if hit>=10 or roll(5)==0:
		wear = [1,1,1,1,2,2,2,2,4,4,4,4,3,3,5,5,6,6,7][roll(19)]
	if hit>=20: wear = [3,3,5,5,6,6,7][roll(7)]
	if hit>=40: wear=7
	hit = roundi(hit*preload("res://voyage_rules.gd").integer("规则/boarding/power",100)/100.0)
	var prevented := floori(hit*preload("res://voyage_rules.gd").integer("规则/boarding/guard",20)/100.0) if guard else 0
	b.hull=clampi(b.hull-hit+prevented,0,b.hull_max)
	b.crew=maxi(0,b.crew-hit/2-roll(3))
	if wear&1: b.hull_max=maxi(b.hull_max-1,int(b.stock)/4)
	if wear&2: b.speed=maxi(0,b.speed-hit/2-roll(3))
	if wear&4: b.rudder=maxi(0,b.rudder-hit/2-roll(3))
	return wear
