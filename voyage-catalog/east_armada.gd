extends RefCounted
## London is a mandatory observation. Only its plans carry into the final battle.
const CHAPTER := 9

static func ready(g) -> bool:
	return g.captain_id=="ming" and g.east.step==CHAPTER and not g.is_at_sea() \
		and not g.voyage_lost and g.current_port_id()==29 and g.location in ["port_29","regional_pier"] \
		and g._port_interaction_available()

static func refit(player:Dictionary)->void:
	player.hull+=42
	player.hull_max=maxi(player.hull,player.hull_max)
	player.guns+=16
	player.movement+=1
