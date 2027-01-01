extends Control
## Scenery only. The voyage keeps its original timed actions; a sea scene
## reads a chart origin from EastWaters, never the player's navigation state.
const Ocean=preload("res://hd/ocean.gd")
const Art=preload("res://hd/bank.gd")
var flotilla=preload("res://hd/fleet_drama.gd").new()
var surface
var stage
var picture=Rect2(0.,0.,960.,439.)
var water_frames=0
var last_palette=-1
var night_watch=false
func setup(owner_stage):
	stage=owner_stage
	name="SeaBackdrop"
	size=picture.size
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true
	hide()
	stage.backdrop.add_child(self)
# Reframe only the painted backdrop, in the same chart area. The stage's
# original positions are also used by the dialogue, boarding rope and lights.
func framing(water)->Vector2:
	if water.drift:return Vector2(-3,5)
	# Both the pilot's skiff and the ships outside the Jamaica yard
	# use this bay. Frame the water south of the island in both scenes.
	if water.canoe or (water.port==50 and stage.scene.get("voyage_key","")=="urano12"):
		return Vector2(0,5)
	if water.pursuit=="wake":return Vector2(-2,0)
	return Vector2.ZERO

func present():
	var open=Art.on and stage.place in stage.SEAS and not stage.water.reading_chart
	if not open:
		if visible:hide()
		return
	var sea=stage.water
	if surface==null:
		surface=Ocean.new()
		surface.mount(self,true)
		surface.set_process(false)
		surface.shader_mat.set_shader_parameter("coast",true)
		surface.shader_mat.set_shader_parameter("combat",false)
		surface.freeze=true
		surface.enabled=true
		surface.show()
	surface.bind_chart(sea.chart)
	if last_palette!=Art.ocean:
		surface.apply_surface(Art.ocean)
		last_palette=Art.ocean
	night_watch=sea.lantern_run or sea.pursuit=="wake"
	surface.shader_mat.set_shader_parameter("time_bands",Ocean.DARK if night_watch else Ocean.STILL)
	surface.celestial=Art.tint(3 if night_watch else 1)
	surface.strength=1.45 if sea.storm else .83
	surface.clock=stage.elapsed
	surface.frame(picture,Rect2(Vector2(sea.ocean)+framing(sea),picture.size/32.),2 if sea.storm else 0)
	if not visible:show()
	queue_redraw()
func _draw():
	if not visible or not surface or not is_instance_valid(stage):return
	var sea=stage.water
	surface.detail(self,picture,sea.chart,Vector2(32,32))
	flotilla.run(self,sea,stage.scene,stage.elapsed,stage.cut_time,maxi(0,stage.index-stage.entered),stage.age)
	sea.weather(self,stage.elapsed)
	if stage.entered>0 and stage.cut_time<.18:
		draw_rect(picture,Color(0,0,0,1-stage.cut_time/.18))
	water_frames+=1
