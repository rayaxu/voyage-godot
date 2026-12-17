extends SceneTree
# Compare sampled C8 instructions from the door animation onward, including
# quiet visits, and independently assert the resulting gameplay stage.
const G := preload("res://joao_opening.gd")
const E := G.Ernst
var failures := 0
var pages := 0

func check(ok:bool, name:String) -> void:
	if not ok:
		print("FAIL ", name)
		failures+=1

func _initialize() -> void:
	var file:String=OS.get_cmdline_user_args()[0]
	var phases:=FileAccess.get_file_as_string(file.get_basename()+".phases").split("\n",false)
	var msgs:={}
	for line in FileAccess.get_file_as_string(file).split("\n",false):
		var row:Array=JSON.parse_string(line)
		if not msgs.has(row[0]):msgs[row[0]]=[]
		msgs[row[0]].append(int(row[7]))
	for line in phases:
		var row:Array=JSON.parse_string(line)
		var key:String=row[0]
		var args:=key.split("-")
		var seen:=[]
		if args[0]=="ernst":
			var stages:={"11":E.SEEK_ZIPANG,"20":E.VISIT_ZIPANG,"21":E.ASK_PAULA,"30":E.ASK_YELLOW_SEA,"31":E.TRACE_YELLOW_RIVER,"40":E.FIND_HOME}
			var e:=E.new()
			e.stage=stages["%d%d"%[row[1][1],row[1][2]]]
			e.voyage_rng=0 # select the successful rumor branch, not an RNG equivalence check
			e.enter(int(args[2]),3,40000)
			for i in 40:
				if e.scene.is_empty():break
				var span:=e.page_span()
				seen.append_array(range(int(span[0]),int(span[1])+1))
				var copy:=E.new()
				check(copy.restore(JSON.parse_string(JSON.stringify(e.save_state()))) and copy.text()==e.text(),key+" restore")
				e=copy
				e.advance("ernst_next")
				pages+=1
			check(e.scene=="" and e.stage==stages["%d%d"%[row[2][1],row[2][2]]],key+" transition")
		else:
			var g:=G.new()
			g.start_ali()
			g.ali.stage=G.Ali.RAISE_FUNDS
			g.ali.quotation=502
			g.balance=int(args[2])
			g.ali.enter(13,8,g)
			for i in 32:
				if g.ali.scene.is_empty():break
				var span:=g.ali._message_span()
				seen.append_array(range(int(span[0]),int(span[1])+1))
				var copy:=G.Ali.new()
				check(copy.restore(JSON.parse_string(JSON.stringify(g.ali.save_state()))) and copy.text()==g.ali.text(),key+" restore")
				g.ali.advance(g.ali.actions()[0].id,g)
				pages+=1
			var expected:=G.Ali.HOMECOMING if int(row[2][1])==3 else G.Ali.RAISE_FUNDS
			check(g.ali.scene=="" and g.ali.stage==expected and g.balance==int(args[2]),key+" stage/gold")
		var trace:Array=msgs.get(key,[])
		check(trace.size()==int(row[3]) and trace.is_empty()==seen.is_empty(),key+" dispatch")
		var cursor:=0
		for id in trace:
			var pos:=seen.find(id,cursor)
			check(pos>=0,key+" order "+str(id))
			cursor=pos+1
	var saved:=E.new()
	saved.stage=E.VISIT_ZIPANG
	saved.enter(99,3,40000)
	var legacy:=saved.save_state()
	legacy.erase("pier_intro")
	check(saved.restore(legacy) and saved.script_message_id()=="0186","old Japanese arrival save")
	var legacy_ali:=G.new()
	legacy_ali.start_ali()
	legacy_ali.ali.quotation=502
	legacy_ali.ali.stage=G.Ali.RAISE_FUNDS
	legacy_ali.ali.enter(13,8,legacy_ali)
	var old:=legacy_ali.ali.save_state()
	old.erase("bank_intro")
	check(legacy_ali.ali.restore(old) and legacy_ali.ali.script_message_id()=="0912","old bank save")
	print("JP doors ",phases.size()," pages ",pages," errors ",failures)
	quit(int(failures>0 or phases.size()!=16))
