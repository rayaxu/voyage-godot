extends SceneTree
const Reel=preload("res://epilogue_view.gd")
var checks:=0
var failed:=0

func expect(ok:bool,tag:String):
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",tag)

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var gpu:=DisplayServer.get_name()!="headless"
	for id in ["joao","catalina","otto","ernst","pietro","ali"]:
		var panel=Reel.new()
		panel.captain=id
		root.add_child(panel)
		panel.set_process(false)
		for res in [Vector2(640,360),Vector2(960,720),Vector2(1280,540),Vector2(960,540)]:
			panel.size=res
			var scale=minf(res.x/256,res.y/136)
			var width=94 if id=="catalina" else 112
			for s in [0,12,24,36,38,48,60,72,78,99]:
				panel.seconds=s
				panel.advance(0.0)
				var tag=id+str(res)+" "+str(s)
				var cap=panel.caption
				expect(cap.visible==(s<78),tag+" visible")
				if s<78:
					var pos=cap.position
					var target_y={0:112,12:9,24:-94,36:-197,38:126,48:40,60:-63,72:-166}[s]
					expect(absf(pos.y/scale-target_y)<1.0,tag+" offset")
					expect(cap.get_line_count()==6,tag+" count")
					expect(cap.get_minimum_size().x<=width*scale,tag+" overlap")
					expect(absf(panel.scroll_window.size.y-136.0*scale)<=1,tag+" crop")
					expect(panel.scroll_window.clip_contents,tag+" clipping")
					expect((pos.x<100*scale)==(id in ["joao","catalina","pietro"]),tag+" side")
				if gpu and res==Vector2(960,540) and s in [12,48,60]:
					await process_frame
					await RenderingServer.frame_post_draw
					var file="user://%s_scroll_%s.png"%[id,s]
					expect(root.get_texture().get_image().save_png(file)==OK,tag+" png")
		panel.queue_free()
		await process_frame
	print("EPILOGUE_SCROLL ",checks," checks ",failed," failures")
	quit(int(failed>0))
