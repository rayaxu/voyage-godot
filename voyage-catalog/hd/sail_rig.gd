extends RefCounted
## Chart-only profiles. Naval combat has its own six-direction art and timing.
## A page packs exact stationary originals, rigid hulls, and movable oars.
const Art = preload("res://hd/bank.gd")
const PROFILE = preload("res://hd/heading_pilot.json")
const COUNT := 12
const PREFIX := "k8_"
static func select_page(key:String, face:int, phase:int) -> Dictionary:
	if not Art.on or not PROFILE.data.has(key) or face<0 or face>=8:
		return {}
	var entry:Dictionary=PROFILE.data[key]
	var spec:Dictionary=entry.face[face]
	var moving:bool=phase>=0 and not spec.oars.is_empty()
	var sheet:=PREFIX+key
	var body:=Art.atlas(sheet,face+(8 if moving else 0),entry.rect)
	if body==null:return {}
	return {"body":body, "spec":spec, "active":moving, "page":sheet, "rect":entry.rect}

# The blade drives aft under water, feathers out, then comes forward clear.
# Height and fore/aft sweep are projected separately. The metal socket never
# moves relative to the deck. Different banks share a single cadence.
static func blade_vector(rest:Vector2, course:Vector2, tick:int) -> Vector2:
	var beat:=TAU*float(tick)/float(COUNT)
	var power:=cos(beat)
	var lift:=maxf(0.,-sin(beat))
	var reach:=rest.length()
	var lateral:=Vector2(course.x,course.y*.82)
	var travel:=lateral*reach*(.50*power)
	var shown:=rest+travel-Vector2.DOWN*(.155*reach*lift)
	return shown.normalized()*clampf(shown.length(),.81*reach,1.075*reach)
static func stroke(c:CanvasItem,page:Dictionary,pin:Vector2,pivot:Vector2,course:Vector2,
		scale:float,roll:float,tint:Color,phase:int,night:float,pull:=1.,behind:=false) -> void:
	var powered:=maxf(0.,sin(TAU*phase/COUNT))*pull
	var size:=float(page.spec.span)*scale
	var ink:=Color(.74,.923,.932,.66*powered*(1.-.65*night))
	for piece:Array in page.spec.oars:
		# A rear oar disappears under the illustrated sail as it moves.
		# Earlier atlas versions store only seven values per near oar.
		if (piece.size()>7 and bool(piece[7]))!=behind:continue
		var oar:=Art.atlas(page.page,int(piece[0]),page.rect)
		if oar==null:continue
		var socket:=pin+((Vector2(piece[1],piece[2])-pivot)*scale).rotated(roll)
		var lever:=Vector2(piece[3],piece[4])
		var swung:=lever.lerp(blade_vector(lever,course,phase),pull)
		var angle:=lever.angle_to(swung)
		# A single affine pose of a loose oar around the pin. No changes
		# to the position, angle, size or shading of the hull.
		var q:=scale*swung.length()/lever.length()
		c.draw_set_transform(socket,roll+angle,Vector2.ONE*q)
		c.draw_texture(oar,-Vector2(piece[5],piece[6]),tint)
		c.draw_set_transform(Vector2.ZERO)
		if powered>.18:
			var tip:=socket+(swung*scale).rotated(roll)
			var half:=(Vector2(.79,0.)+course*.195).normalized()
			var wake:=tip-course*size*.01
			c.draw_line(wake-half*size*.020,wake+half*size*.018,ink,maxf(size*.009,.57),true)
			if powered>.64 and size>40.:
				c.draw_circle(wake-course*size*.027+Vector2.DOWN*.6,maxf(.4,size*.0052),ink,true,-1.,true)

# Trace the visible edge of this heading's wooden hull. A detached oval is
# particularly conspicuous at full bow and stern on the illustrated ships.
static func shoal(c:CanvasItem, page:Dictionary, centre:Vector2, pivot:Vector2, scale:float,
		roll:float, heading:int, t:float, sailing:bool, night:float, hero:bool, pull:=1.) -> void:
	var border:Array=page.spec.edge
	var count:=border.size()/2
	var size:=float(page.spec.span)*scale
	var prow:=float(page.spec.peak)
	var light:=(1.-night*.68)*(1. if hero else .77)
	var contour:=PackedVector2Array()
	var ink:=PackedVector2Array()
	var shade:=PackedColorArray()
	var rim:=PackedVector2Array()
	var glow:=PackedColorArray()
	var curl:=PackedVector2Array()
	var crest:=PackedColorArray()
	for j in count:
		contour.append(centre+((Vector2(border[j*2],border[j*2+1])-pivot)*scale).rotated(roll))
	for j in count:
		var u:=float(j)/(count-1)
		var v:=contour[j]
		var delta:=contour[mini(j+2,count-1)]-contour[maxi(j-2,0)]
		var outer:=Vector2(-delta.y,delta.x).normalized()
		var off:=outer.lerp(Vector2.DOWN,.22).normalized()
		var end:=smoothstep(.0,.16,u)*(1.-smoothstep(.84,1.,u))
		var near_bow:=1.-smoothstep(.02,.40,absf(u-prow))
		if heading==0:near_bow=.37+.51*absf(2.*u-1.)
		var chop:=.56+.24*sin(21.1*u-3.48*t)+.20*sin(57.7*u-5.09*t)
		var glitter:=.47+.35*sin(88.*u-4.7*t)+.18*cos(46.*u+5.55*t)
		var drive:=near_bow*pull if sailing else .0
		var pulse:=end*(.005+.006*chop+.013*drive)
		ink.append(v+.004*size*Vector2.ONE)
		shade.append(Color(.008,.082,.136,(.41+.34*end)*smoothstep(0.,.055,minf(u,1.-u))))
		rim.append(v+off*size*pulse)
		glow.append(Color(.061,.649,.849,light*end*(.28+.29*chop+.19*drive)))
		curl.append(v+off*size*(pulse+(.006+.011*chop)*drive))
		var sparkle:=.09+.28*glitter+.19*chop+(.27+.40*glitter)*drive
		crest.append(Color(.785,.948,.933,light*end*minf(.96,sparkle)*(lerpf(.44,.92,pull) if sailing else .44)))
		if drive*glitter>.49 and end>.58 and j%2==0:
			var foam=v+off*(pulse+.018+.032*glitter)*size
			c.draw_circle(foam,maxf(.34,.007*size*chop),Color(.81,.96,.981,.64*light*chop),true,-1.,true)
	c.draw_polyline_colors(ink,shade,maxf(1.25,size*.042),true)
	c.draw_polyline_colors(rim,glow,maxf(.89,size*.032),true)
	c.draw_polyline_colors(curl,crest,maxf(.66,size*.013),true)
