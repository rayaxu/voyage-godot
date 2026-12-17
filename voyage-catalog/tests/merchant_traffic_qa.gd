extends SceneTree
const Game=preload("res://joao_opening.gd")
const Sea=preload("res://lisbon_sea.gd")
const Lane=preload("res://fleet_route.gd")
class Crowded extends Sea:
	func merchant_contacts() -> Array[Dictionary]:
		var out:Array[Dictionary]=[]
		for i in 64:
			out.append({"name":"test","position":_ship+Vector2((i%8-4)*2,(floori(i/8.0)-4)*2),"heading":Vector2.LEFT})
		return out

func _initialize():
	check.call_deferred()

func check():
	var route=Lane.new(Vector2i(118,358),Vector2i(142,372),0,[])
	var flags=[]
	for i in 10:flags.append({"flags":1})
	assert(Lane.group_at_limit(5,flags))
	route.in_port=true
	route.port_timer=0
	route.position=Vector2i(118,358)*Lane.SUBCELLS
	var order=route.issue_order({"mode":1,"port":1},5,0,[Vector2i(118,358),Vector2i(142,372)],flags,Rect2i(0,0,1,1),func(_cell):return false)
	assert(not route.in_port and order.port==1)
	var game=Game.new()
	var sea=Crowded.new()
	sea.size=Vector2(1280,720)
	sea._ship=Vector2(123,377)
	sea.voyage_model=game
	sea.discoveries=game.discoveries
	sea.dialogue_paused=true
	root.add_child(sea)
	var visible=sea.merchant_pins(sea._map_rect())
	assert(visible.size()==64,str(visible.size()))
	sea.queue_redraw()
	await process_frame
	await process_frame
	print("VIEWPORT_OK 64 / 64, PEER_QUOTA_BYPASS_OK")
	sea.queue_free()
	await process_frame
	quit()
