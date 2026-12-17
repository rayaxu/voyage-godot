extends RefCounted
## Shared nine-slice. Edge wear, foxing and the rolled corners stay at pixel scale.
const SIZE := 208
const CUT := 34
static var _skin: StyleBoxTexture


static func paper() -> StyleBoxTexture:
	if _skin != null:
		return _skin
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1592
	for y in SIZE:
		var side := mini(y, SIZE - y - 1)
		for x in SIZE:
			var end := mini(x, SIZE - x - 1)
			var d := minf(side - _wave(x), end - _wave(y + 39))
			var curl := (SIZE - 1 - x) + (SIZE - 1 - y)
			var roll := x + y
			if d < 0.0 or curl < 19 or roll < 12:
				continue
			var grain := rng.randf_range(-0.022, 0.021)
			var wear := maxf(0.0, 1.0 - d / 15.0)
			var stain := 0.012 * sin(x * 0.13 + y * 0.08) + 0.009 * sin(y * 0.71)
			var tone := grain + stain
			var hue := Color("#f6e6b4").lerp(Color("#bb6827"), wear * wear * 0.88)
			hue = Color(hue.r + tone, hue.g + tone, hue.b + tone * 0.8)
			if d < 1.5: hue = Color("#512811")
			elif d < 2.8: hue = Color("#9e5120")
			elif d < 3.8: hue = Color("#f0bc60")
			elif d < 5.0: hue = Color("#b37732")
			elif rng.randf() < 0.012 + wear * 0.12:
				hue = hue.lerp(Color("#98612d"), rng.randf_range(0.06,0.35))
			# Folded dog-ears, with a dark seam and a pale lit lip.
			if curl < 31 or roll < 22:
				var k := (curl - 19) if curl < 31 else (roll - 12)
				if k < 2 or k == 9: hue = Color("#73380f")
				elif k < 4: hue = Color("#ffedac")
				elif k < 9: hue = Color("#edba67").lerp(Color("#aa5e23"),(k-4)/5.0)
				else: hue = Color("#cb9147")
			image.set_pixel(x,y,hue)
	# A fine interrupted rule and ink diamonds inside the rim.
	for n in range(17,SIZE-17):
		if n < 25 or n > SIZE-26: continue
		for point in [Vector2i(n,10),Vector2i(n,SIZE-11),Vector2i(10,n),Vector2i(SIZE-11,n)]:
			image.set_pixelv(point,Color("#c69454"))
	for cx in [17,SIZE-18]:
		for cy in [17,SIZE-18]:
			for i in range(-5,6):
				for j in range(-5,6):
					var dist := absi(i) + absi(j)
					if dist == 4 or dist < 2:
						image.set_pixel(cx+i,cy+j,Color("#9e5626"))
	_skin = StyleBoxTexture.new()
	_skin.texture = ImageTexture.create_from_image(image)
	for edge in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		_skin.set_texture_margin(edge, CUT)
		_skin.set_content_margin(edge, 23 if edge in [SIDE_LEFT,SIDE_RIGHT] else 16)
	_skin.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	_skin.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return _skin


static func _wave(n: int) -> float:
	return 1.6 + sin(n * 0.092) * 0.95 + sin(n * 0.47) * 0.48 + sin(n * 1.3) * 0.39


static func selection() -> StyleBoxFlat:
	var band := StyleBoxFlat.new()
	band.bg_color = Color("#7b301a")
	band.border_color = Color("#ba8142")
	band.set_border_width_all(1)
	band.set_corner_radius_all(2)
	return band
