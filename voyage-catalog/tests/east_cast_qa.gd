extends SceneTree
const Bank=preload("res://rpg_stage/actor_sprite_bank.gd")
const Bridge=preload("res://port_ui_bridge.gd")
const Stage=preload("res://east_stage.gd")
const East=preload("res://rpg_stage/east_cast.gd")

func _initialize():
	run.call_deferred()

func run():
	var cast:={"李光缙":"ming","浦野新八郎":"urano","阿澄":"sumi","沈棠":"tang","伊内斯":"ines","李寓西": "yuxi", "李美华": "meihua", "杨辛": "yangxin", "椎名宗景": "shiina", "奉行": "magistrate", "米拉姆": "miram", "领舟人": "guide"}
	var portraits=preload("res://character_portraits.gd")
	var faces:={}
	cast.merge(portraits.EAST_FACES)
	assert(portraits.EAST_FACES.size()==5)
	for person in portraits.EAST_FACES:
		var texture:Texture2D=portraits.for_person(person)
		assert(texture.get_size()==Vector2(40,48))
		var key:=hash(texture.get_image().get_data())
		assert(not faces.has(key))
		faces[key]=true
	var hashes:={}
	for person in cast:
		var id:String=cast[person]
		assert(Stage.ROLES[person][0]==id and Bank.has_actor(id))
		assert(East.DRAWINGS.data.has(id))
		var stand:Dictionary=Bridge.walk_poses({"captain_id":id}) if id in ["ming","urano"] else {}
		for dir in Bank.DIRECTIONS:
			var still:Texture2D=Bank.get_frame(id,dir,-1)
			if id in ["ming","urano"]:assert(stand[dir]==still)
			for index in [-1,1,3]:
				var frame:Texture2D=Bank.get_frame(id,dir,index)
				assert(frame.get_size()==Vector2(16,16))
				var pixels:=frame.get_image()
				assert(pixels.get_used_rect().end.y==16)
				var digest:=hash(pixels.get_data())
				assert(not hashes.has(digest),id+" "+dir+" "+str(index))
				hashes[digest]=true
				var highlights:=0
				var tones:={}
				for y in 16:
					for x in 16:
						var c:=pixels.get_pixel(x,y)
						tones[c.to_rgba32()]=true
						if c.get_luminance()>.88:highlights+=1
				assert(tones.size()<=16 and tones.size()>=6)
				assert(highlights>=1 or dir=="up",person+" "+dir)
		print("CAST ",person," ",id)
	assert(hashes.size()==204)
	print("EAST_CAST_OK 204")
	quit()
