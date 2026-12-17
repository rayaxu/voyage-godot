extends SceneTree
const Form:=preload("res://jp_battle_formation.gd")
const Stream:=preload("res://jp_battle_damage.gd")

func _initialize() -> void:
	var samples:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var errors:=0
	var vessels:=0
	for sample:Array in samples:
		var inputs:Array=sample[0]
		var stream:=Stream.new(int(inputs[0]))
		var cells:={}
		for raw:Array in inputs[2]: cells[Vector2i(raw[0],raw[1])]=true
		var result:=[]
		for side:Array in inputs[1]:
			var formation:=[]
			var order:=range(side[3].size())
			var lead:=Form.flagship(side[3])
			order.erase(lead)
			order.push_front(lead)
			var points:=Form.place(stream,cells,Form.anchor(Vector2i(side[0]-100,side[1]-300)),order.size())
			for i in points.size():
				vessels+=1
				formation.append([order[i],points[i].x,points[i].y,Form.facing(side[2])])
			result.append(formation)
		var matches:=stream.state==int(sample[1][1])
		for team in 2:
			if result[team].size()!=sample[1][0][team].size(): matches=false
			for i in result[team].size():
				for k in 4:
					if result[team][i][k]!=int(sample[1][0][team][i][k]): matches=false
		if not matches:
			errors+=1
			if errors==1: print(sample," vs ",result," ",stream.state)
	print("JP deployment cases=",samples.size()," vessels=",vessels," failures=",errors)
	quit(int(errors!=0 or samples.size()!=720))
