extends RefCounted
const Art=preload("res://hd/bank.gd")
const Markers=preload("res://hd/windows.json")
static func install(ink:ShaderMaterial,region:String,canvas:Texture2D,seed_value:float):
	if not canvas or not Markers.data.has(region) or not Art.RECTS.data.has(region):return
	var outlines:Array=Art.RECTS.data[region]
	var markers:Array=Markers.data[region]
	var frames=PackedVector4Array()
	var panes=PackedVector4Array()
	var size=canvas.get_size()
	for i in 12:
		var spot:Array=outlines[i] if i<outlines.size() else [0,0,1,1]
		frames.append(Vector4(spot[0]/size.x,spot[1]/size.y,spot[2]/size.x,spot[3]/size.y))
		for pos in 5:
			var mark=Vector4.ZERO
			if i<markers.size() and pos<markers[i].size():
				var m=markers[i][pos]
				mark=.01*Vector4(m[0],m[1],m[2],m[3])
			panes.append(mark)
	ink.set_shader_parameter("frames",frames)
	ink.set_shader_parameter("panes",panes)
	ink.set_shader_parameter("latitude",seed_value)
	ink.set_shader_parameter("paper",region in ["joseon","ming","japan","ryukyu"])
	var columns=1 if outlines.size()==1 else 2 if outlines.size()<=6 else 4
	ink.set_shader_parameter("columns",columns)
	ink.set_shader_parameter("rows",ceili(float(outlines.size())/float(columns)))
	ink.set_shader_parameter("lights",true)
