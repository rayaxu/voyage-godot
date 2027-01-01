extends StyleBox
## The MD content margins stay in charge of layout. The painted edge, shadow
## and page curl use screen units. The writing surface has a separate grain
## scale so a long line of dialogue never turns the fibres into stripes.
const Index=preload("res://hd/artbook.json")
var plate:Texture2D
var base:StyleBoxTexture
var zone:=Rect2()
var feature:=.16
var trim:=36.
const GRAIN_SCALE:=.52
const SHADOW:=Color(.13,.065,.025,.40)

func adapt(native:StyleBoxTexture,sheet:Texture2D,edge:float=.16,pixels:float=36.) -> StyleBox:
	base=native
	trim=pixels
	feature=maxf(.195,edge)
	if sheet is AtlasTexture:
		plate=sheet.atlas
		zone=sheet.region
	else:
		plate=sheet
		# The ship register and the standalone chapter viewer pass the full sheet.
		var crop:Array=Index.data.page.parchment[0]
		zone=Rect2(crop[0],crop[1],crop[2],crop[3])
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		set_content_margin(side,native.get_margin(side))
	return self

# Each knot holds client coordinates, source texels, and coverage. A single
# indexed grid keeps adjoining cells on identical vertices at fractional zoom.
func _grid(to:RID,xs:Array,ys:Array,tint:Color,offset:=Vector2.ZERO) -> void:
	var points:=PackedVector2Array()
	var uv:=PackedVector2Array()
	var colors:=PackedColorArray()
	var idx:=PackedInt32Array()
	var pitch:=xs.size()
	var source_size:=plate.get_size()
	for y in ys:
		for x in xs:
			points.append(Vector2(x.x,y.x)+offset)
			uv.append(Vector2(x.y,y.y)/source_size)
			colors.append(Color(tint,tint.a*x.z*y.z))
	for row in range(ys.size()-1):
		for col in range(pitch-1):
			var i:=row*pitch+col
			idx.append_array(PackedInt32Array([i,i+1,i+pitch,i+1,i+pitch+1,i+pitch]))
	RenderingServer.canvas_item_add_triangle_array(to,idx,points,colors,uv,PackedInt32Array(),PackedFloat32Array(),plate.get_rid())

func _rim(start:float,span:float,src:float,width:float,edge:float)->Array:
	var cut:=width*feature
	# Run along the hand-painted border in alternate directions. An odd
	# number of runs lands on the matching far corner without a seam.
	# Both groups of small corner ticks stay outside the repeating section.
	var inner:=span-2.*edge
	var factor:=inner*cut/(edge*(width-2.*cut))
	var runs:=1+2*floori(factor/2.85)
	var axis:=[Vector3(start,src,1.)]
	for i in range(runs+1):
		var texel:=src+cut if i%2==0 else src+width-cut
		axis.append(Vector3(start+edge+inner*float(i)/runs,texel,1.))
	axis.append(Vector3(start+span,src+width,1.))
	return axis

# Mirror the blank interior at its boundaries. Fade into the painted washes,
# staying inside the compass, border and curled corner of the master sheet.
func _grain(start:float,span:float,src:float,width:float,edge:float)->Array:
	var pad:=minf(edge*.90,span*.30)
	var fade:=minf(22.,(span-2.*pad)*.28)
	var core:=span-2.*pad
	var sample_width:=width*.55
	var interval:=sample_width*GRAIN_SCALE
	var marks:Array[float]=[0.,fade,core-fade,core]
	var first:=fposmod((interval-core)*.5,interval)
	while first<core:
		if first>.01 and absf(first-fade)>.01 and absf(first-core+fade)>.01 and core-first>.01:
			marks.append(first)
		first+=interval
	marks.sort()
	var result:=[]
	for at in marks:
		var phase:=fposmod((at-core*.5)/interval+.5,2.)
		var coord:=src+width*.225+sample_width*(1.-absf(1.-phase))
		var alpha:=clampf(minf(at,core-at)/fade,0.,1.)
		result.append(Vector3(start+pad+at,coord,alpha))
	return result

func _draw(to:RID,box:Rect2) -> void:
	if not plate or not box.has_area():return
	var limit:=minf(box.size.x,box.size.y)
	var cap:=trim
	if base.texture:
		cap=minf(cap,2.*minf(base.get_margin(SIDE_TOP),base.get_margin(SIDE_LEFT))+4.)
	var edge:=minf(cap,limit*.20)
	if box.size.x>box.size.y*4.:edge=minf(edge,18.)
	var xs:=_rim(box.position.x,box.size.x,zone.position.x,zone.size.x,edge)
	var ys:=_rim(box.position.y,box.size.y,zone.position.y,zone.size.y,edge)
	var color:=base.modulate_color
	_grid(to,xs,ys,color*SHADOW,Vector2(1.,1.7))
	_grid(to,xs,ys,color)
	if limit>=24.:
		var paper_x:=_grain(box.position.x,box.size.x,zone.position.x,zone.size.x,edge)
		var paper_y:=_grain(box.position.y,box.size.y,zone.position.y,zone.size.y,edge)
		_grid(to,paper_x,paper_y,Color(color,color.a*.86))
