extends SceneTree
## Prepared checkpoints for scene continuity. east_performance runs the full controllers.
const Game=preload("res://joao_opening.gd")
const Stage=preload("res://east_stage.gd")
var gpu:=false
var pictures:=0
var checked:=0

func _initialize()->void:
	gpu=DisplayServer.get_name()!="headless"
	_run.call_deferred()

func _game(id:String, chapter:int):
	var g:=Game.new()
	g.start_east(id)
	g.east.step=chapter
	g.east.armada=id=="ming" and chapter>=10
	g.east.choices="0".repeat(chapter)
	g._departed=true
	g.regional_id=int(g.east.current(g).port)
	g.location="street" if g.regional_id==0 else "regional_pier"
	assert(g.east.ready(g))
	return g

func _show(data:Dictionary)->Stage:
	assert(not data.is_empty())
	var p:=Stage.new()
	p.setup(data)
	root.add_child(p)
	p.set_process(false)
	return p

func _frame(p:Stage,tag:String="",seconds:=1.85)->void:
	p._process(seconds)
	checked+=1
	assert(p.who.text.length()>0 and p.text.text!="" and not p.text.text.begins_with("#"))
	if not p.deciding and p.face.visible:assert(p.face.texture!=null)
	if p.place in Stage.SEAS:
		assert(p.actors.is_empty())
	else:
		var positions:Array[Vector2]=[]
		for person in p.actors.values():
			var foot:Vector2=person.pos
			for other:Vector2 in positions:
				var gap:Vector2=(foot-other).abs()
				assert(gap.x>=24 or gap.y>=26,tag+" overlap")
			positions.append(foot)
	if not gpu or tag.is_empty():return
	await process_frame
	assert(p.text.get_line_count()<=2 and p.who.get_line_count()==1,tag+" wrap")
	await RenderingServer.frame_post_draw
	var dest:=OS.get_cmdline_user_args()[0].path_join(tag+".png")
	var err:=root.get_texture().get_image().save_png(dest)
	assert(err==OK,tag+" saving")
	pictures+=1

func _calicut()->void:
	var g=_game("urano",8)
	var p:=_show(g.east.approach(g))
	assert(p.place=="sea" and p.text.text.begins_with("米拉姆！"))
	await _frame(p,"J09_01")
	p.next()
	assert(p.speaker=="米拉姆" and p.who.text=="米拉姆" and p.text.text.begins_with("往东引！"))
	assert(p.face.texture==load("res://art/portraits_npc/resident_09.png"))
	await _frame(p,"J09_02")
	p.free()

func _relay()->void:
	var g=_game("ming",10)
	var p:=_show(g.east.scene_data(g))
	var saved:=p.water
	var first_pos:=Vector2.ZERO
	for i in p.scene.lines.size():
		assert(p.place=="sea" and p.water.port==(135 if i in [5,6] else 86))
		if i==7:assert(p.water==saved and p.water.boats[0].pos==first_pos)
		if i==5 or i==7:
			assert(p.cut_time==0.0 and p.entered==i and p.sheet.modulate.a==0.0)
			await _frame(p,"M11_cut_"+str(i),.045)
		if i==7:
			assert("马六甲" in p.who.text)
		if i==4:assert(p.water.black_flag and p.water.courier)
		if i in [5,6]:
			assert("双屿" in p.who.text and p.water.black_flag and not p.water.courier and p.water!=saved)
		await _frame(p,("M11_%02d"%(i+1)) if i in [4,5,6,7] else "")
		if i==4:first_pos=p.water.boats[0].pos
		assert(p.sheet.modulate.a==1.0)
		p.next()
	assert(p.relay_origin.is_empty())
	p.free()

func _letter()->void:
	var g=_game("ming",11)
	var p:=_show(g.east.approach(g))
	assert(p.scene.lines.size()==8)
	for i in p.scene.lines.size():
		assert(p.place==("quanzhou_pier" if i<5 else "sea"))
		assert(p.speaker!="沈棠" and not "沈棠" in p.text.text)
		assert(Stage.Props.prop(p.scene,i)==("chart" if i==2 else ""))
		await _frame(p,("M12_p_%02d"%(i+1)) if i in [2,3,5] else "")
		p.next()
	p.free()
	p=_show(g.east.scene_data(g))
	assert(p.scene.lines.size()==10)
	for i in p.scene.lines.size():
		assert(p.place==("sea" if i<6 else "quanzhou_pier"))
		var prop:=Stage.Props.prop(p.scene,i)
		if i<6:assert(prop=="")
		else:
			assert(not p.actors.has("沈棠") and not p.actors.has("林致远"))
			assert(p.actors.size()==3 and p.actors.has("李寓西") and p.actors.has("李光缙") and p.actors.has("李美华"))
			if i==6:
				assert(p.speaker=="李美华" and p.listener=="李光缙" and prop=="letter")
				var walker:Dictionary=p.actors["李光缙"]
				assert(walker.origin.distance_to(walker.dest)>=22)
				await _frame(p,"M12_entry",walker.duration*.46)
			elif i==7 or i==8:
				assert(p.who.text=="沈棠　〔杭州来信〕" and p.speaker=="李光缙")
				assert(p.face.texture is AtlasTexture and prop=="open")
			else:assert(p.speaker=="李光缙" and "打完了" in p.text.text and prop=="letter")
		await _frame(p,("M12_%02d"%(i+1)) if i>=5 else "")
		p.next()
	p.free()
	# Rapid skip must not leave the remote portrait as an actor.
	p=_show(g.east.scene_data(g))
	for i in 9:p.next()
	assert(p.speaker=="李光缙" and p.actors.size()==3 and p.actors.has(p.listener))
	p.free()

func _bindery(first:int,answer:int)->void:
	var g=_game("urano",11)
	g.east.bonds.path=str(first)
	g.east.pursuits=4 if answer else 0
	var b:Dictionary=g.east.bonds.scene_data(g)
	assert(b.step==11 and b.lines.size()==9 and ("铜镇" if first==0 else "门帘") in b.lines[0][2])
	var p:=_show(b)
	var shop:=p.room
	assert(p.actors.has("浦野新八郎") and p.actors.has("阿澄"))
	var label:="J12_%d%d_"%[first,answer]
	for i in 9:
		assert(p._bindery() and p.room==shop and p.entered==0)
		await _frame(p,label+str(i+1) if i in [0,5,8] else "")
		if not p.deciding:p.next()
	assert(p.deciding)
	p._choose(answer)
	for i in b.after[answer].size():
		assert(p._bindery() and p.room==shop and p.entered==0)
		await _frame(p,label+"a" if i==0 else "")
		p.next()
	assert(p.who.text=="航海手记" and p.text.text==b.results[answer] and p.room==shop)
	p.free()
	assert(g.east.bonds.finish(g,1,answer))
	p=_show(g.east.scene_data(g))
	assert(p._bindery() and p.room==shop)
	assert(p.actors.has("浦野新八郎") and p.actors.has("阿澄"))
	assert(("奥托" in p.text.text)==(answer==1) and "旧契抄件" in p.text.text)
	await _frame(p,label+"deed")
	p.free()

func _sign(answer:int)->void:
	var g=_game("urano",13)
	g.east.bonds.path="000"
	var b:Dictionary=g.east.bonds.scene_data(g)
	var p:=_show(b)
	for i in b.lines.size():
		assert(not "我喜欢你" in p.text.text)
		if not p.deciding:p.next()
	assert(p.deciding)
	p._choose(answer)
	var confessed:=false
	for i in b.after[answer].size():
		if "我喜欢你" in p.text.text:confessed=true
		await _frame(p,("J14_%d_"%answer)+str(i+1))
		p.next()
	assert(confessed==(answer==0))
	p.free()
	var s:Dictionary=g.east.scene_data(g)
	assert("空木牌" in s.results[1])
	p=_show(s)
	for i in s.lines.size()-1:p.next()
	assert(p.deciding and not p._sign_hung())
	p._choose(answer)
	assert(p._sign_hung() and p.chosen==answer)
	await _frame(p,"J14_sign_%d"%answer)
	p.free()
	g.east.sign_pending=true
	var second:Dictionary=g.east.scene_data(g)
	assert("挂上去试了试" in second.lines[2][2])
	p=_show(second)
	for i in 4:
		assert(p._sign_hung())
		p.next()
	assert(not p._sign_hung())
	p.free()

func _run()->void:
	await _calicut()
	await _relay()
	await _letter()
	for first in 2:
		for answer in 2:await _bindery(first,answer)
	for answer in 2:await _sign(answer)
	if checked!=98:
		push_error("Incomplete scene review: %d/98"%checked)
		quit(2)
		return
	print("PC_NEON_HANDOFF_OK ",checked," checks, ",pictures," pictures. Calicut, Shuangyu, Quanzhou, 4 bindery paths, 2 promises.")
	quit(0)
