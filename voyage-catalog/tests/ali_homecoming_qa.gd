extends SceneTree
## Compare walking in from the door with loading the same saved dialogue page.
const Home = preload("res://rpg_stage/ali_homecoming.gd")
const Stage = preload("res://rpg_stage/rpg_stage.gd")
const Ali = preload("res://ali_story.gd")
const Bank = preload("res://rpg_stage/actor_sprite_bank.gd")
const CAST := ["ali","radia","salim","safa","rustem"]

func _initialize():
	run.call_deferred()

func mount(page:int):
	var stage=Stage.new()
	root.add_child(stage)
	stage.set_process(false)
	stage.mode=Stage.Mode.STORY
	assert(stage.load_room("tavern"))
	stage.play_steps(Home.opening(page,Stage.Choreography.facility_setup(1,"istanbul")))
	return stage

func layout(stage,skip:bool)->Dictionary:
	if skip:stage.skip_active_walk()
	for i in 240:
		if not stage.is_motion_busy():break
		for a in CAST:
			if not stage.has_actor(a):continue
			for b in CAST:
				if a!=b and stage.has_actor(b):
					assert(stage.actor_cell(a).distance_to(stage.actor_cell(b))>=0.94,a+" "+b)
		stage._process(1.0/60)
	assert(not stage.is_motion_busy())
	var state:={}
	for a in CAST:
		if stage.has_actor(a):state[a]=[stage.actor_cell(a),stage.actor_facing(a)]
	return state

func run():
	var hashes:={}
	assert(Bank.has_actor("rustem"))
	for dir in Bank.DIRECTIONS:
		for col in [-1,1,3]:
			var pixels=Bank.get_frame("rustem",dir,col).get_image()
			var bounds=pixels.get_used_rect()
			assert(bounds.end.y==16 and bounds.size.y==13)
			var digest=hash(pixels.get_data())
			assert(not hashes.has(digest))
			hashes[digest]=true
	var story=Ali.new()
	story.stage=Ali.HOMECOMING
	story._open("ending",2,1)
	for skip in [false,true]:
		var live=mount(0)
		for page in 14:
			story.page=page
			var loaded=Ali.new()
			assert(loaded.restore(JSON.parse_string(JSON.stringify(story.save_state()))))
			assert(loaded.text()==story.text() and not story.text().is_empty())
			if page!=0:Home.page_changed(live,page)
			var reference=layout(live,skip)
			var resumed=mount(loaded.page)
			Home.page_changed(resumed,loaded.page)
			assert(reference==layout(resumed,skip),"page "+str(page))
			assert(reference.size()==(5 if page<6 else 2))
			if page==8:assert(reference.ali[1]=="left" and reference.radia[1]=="right")
			resumed.free()
		live.free()
	print("ALI_HOME_OK 14 pages, walk + skip, 28 page restores, 12 child poses")
	quit()
