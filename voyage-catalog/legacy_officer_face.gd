extends RefCounted

# Through 0.21 the population generator advanced the portrait draw without storing it.
# Its eight consecutive ability draws, skills and birthplace survive in the save.
const MULT := 0x41c64e6d
const ADD := 0x3039
const MASK := 0x7fffffff
static var low_words := {}

static func step(state: int) -> int:
	return (state * MULT + ADD) & MASK

static func recover(entry: Dictionary, attributes: Array) -> int:
	var group := int(entry.get("flags",0))-32
	if group not in range(6) or not entry.has("skills"):return -1
	var abilities := PackedInt32Array()
	for key: String in attributes:
		var draw := int(entry.stats.get(key,0))-60
		if draw not in range(35):return -1
		abilities.append(draw)
	if low_words.is_empty():
		for low in 65536:
			var second := step(low)
			var third := step(second)
			var key := ((second >> 16) % 35)*35 + ((third >> 16) % 35)
			if not low_words.has(key):low_words[key]=[]
			low_words[key].append(low)
	var result := -1
	for high in range(abilities[0],32768,35):
		var offset2 := (MULT*high) & 0x7fff
		var offset3 := (MULT*offset2) & 0x7fff
		# Adding the high-word contribution may wrap once at 32768.
		for wrap2 in [0,32768]:
			var residue2 := posmod(abilities[1]-offset2+int(wrap2),35)
			for wrap3 in [0,32768]:
				var residue3 := posmod(abilities[2]-offset3+int(wrap3),35)
				for low: int in low_words.get(residue2*35+residue3,[]):
					var state := (high<<16)|low
					var valid := true
					for i in range(1,8):
						state=step(state)
						if (state>>16)%35!=abilities[i]:
							valid=false
							break
					if not valid:continue
					for i in 4:state=step(state) # Two draws per experience level.
					state=step(state)
					if (1 if (state>>16)&1 else 4)!=int(entry.facility):continue
					state=step(state)
					if (state>>16)%16!=int(entry.skills):continue
					state=step(state)
					var code := 0x8000|(group<<12)|((state>>16)%4095)
					if (step(state)>>16)%42!=int(entry.port):continue
					if result>=0 and result!=code:return -1
					result=code
	return result
