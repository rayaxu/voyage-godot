extends RefCounted
## Istanbul tavern. The aisle to the door stays open for Salim, Safa and
## Rustem. Loading during the proposal must not bring the family back.
const Stage=preload("res://rpg_stage/rpg_stage.gd")
const Rooms=preload("res://rpg_stage/opening_choreography.gd")

static func opening(page:int, setup:Dictionary)->Array:
	var steps:Array=[]
	for npc:Dictionary in setup.npc_spots:
		if npc.id in ["server","host"]:continue
		steps.append(Rooms.npc_place_step(npc))
	steps.append({"op":"place","actor":"radia","sprite":"istanbul_server","cell":[3.5,7.5],
		"face":"right" if page<11 else "down"})
	if page>=6:
		steps.append({"op":"place","actor":"ali","sprite":"ali","cell":[5,7.5],
			"face":"left" if page<12 else "down"})
		return steps
	steps.append_array([
		{"op":"place","actor":"safa","sprite":"safa","cell":[6.5,7.5],"face":"right" if page in [4,5] else "left"},
		{"op":"place","actor":"rustem","sprite":"rustem","cell":[8,7.5],"face":"left"}])
	if page==0:
		steps.append_array([
			{"op":"place","actor":"ali","sprite":"ali","cell":[5,12],"face":"up"},
			{"op":"walk","actor":"ali","path":[[5,10.5]],"speed":5},
			{"op":"place","actor":"salim","sprite":"salim","cell":[5,12],"face":"up"},
			{"op":"parallel","walks":[{"actor":"ali","path":[[5,9]],"speed":5},
				{"actor":"salim","path":[[5,10.5]],"speed":5}]}])
	else:
		steps.append({"op":"place","actor":"salim","sprite":"salim","cell":[5,10.5],"face":"up"})
		steps.append({"op":"place","actor":"ali","sprite":"ali","cell":[4,8.5] if page==5 else [5,9],
			"face":"right" if page==5 else "up"})
	return steps

static func page_changed(stage:Stage,page:int)->void:
	if not stage.has_actor("radia") or stage.is_motion_busy():return
	match page:
		4:stage.set_actor_facing("safa","right")
		5:
			if stage.actor_cell("ali")==Vector2(4,8.5):return
			stage.play_steps([{"op":"walk","actor":"ali","path":[[4.5,8.5],[4,8.5]]},
				{"op":"face","actor":"ali","face":"right"}])
		6:
			if not stage.has_actor("safa"):return
			stage.play_steps([
				{"op":"parallel","walks":[
					{"actor":"salim","path":[[5,12]],"speed":5},
					{"actor":"safa","path":[[5,7.5]],"speed":5},
					{"actor":"rustem","path":[[6.5,7.5]],"speed":5}]},
				{"op":"remove","actor":"salim"},
				{"op":"parallel","walks":[
					{"actor":"safa","path":[[5,12]],"speed":5},
					{"actor":"rustem","path":[[5,7.5],[5,10.5]],"speed":5}]},
				{"op":"remove","actor":"safa"},
				{"op":"exit_door","actor":"rustem","speed":5,"fade":0.12},
				{"op":"remove","actor":"rustem"},
				{"op":"walk","actor":"ali","path":[[5,8.5],[5,7.5]],"speed":5},
				{"op":"face","actor":"ali","face":"left"}])
		11:stage.set_actor_facing("radia","down")
		12:stage.set_actor_facing("ali","down")
