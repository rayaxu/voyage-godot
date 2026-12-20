extends RefCounted
## Small per-display cache. Preserve the original MD faces exactly. Larger
## regional portraits share the MD pitch and a dedicated 16-colour palette.
const FACE_SHADER := preload("res://md_story_face.gdshader")
const CATALINA := preload("res://art/md_interface/catalina.res")
const MAX_INKS := 16
const CAPACITY := 128
var _cache: Dictionary = {}
var _catalina_ink: ShaderMaterial

func apply(rect: TextureRect, active: bool) -> void:
	var mat := rect.material as ShaderMaterial
	if rect.material and (not mat or mat.shader != FACE_SHADER): return
	var face := rect.texture
	# The existing Catalina dialogue portrait is the high-colour version.
	# Keep that source in the two legacy profiles and use the cartridge
	# palette in MD. Do not mutate the shared texture or expression ID.
	if active and face and face.resource_path == "res://art/story/catalina.png":
		if not _catalina_ink:
			_catalina_ink = ShaderMaterial.new()
			_catalina_ink.shader = FACE_SHADER
			_catalina_ink.set_shader_parameter("md_face", CATALINA)
		if mat != _catalina_ink: rect.material = _catalina_ink
		return
	# Original 40x48, generated faces using MD parts and 64x80 captain
	# illustrations do not pass through this conversion.
	if not active or face == null or face.get_width() != face.get_height() or face.get_width() < 64:
		if mat: rect.material = null
		return
	var region := Rect2(0, 0, 1, 1)
	var base := face
	if face is AtlasTexture:
		base = face.atlas
		if not base: return
		region = Rect2(face.region.position / base.get_size(), face.region.size / base.get_size())
	var path := base.resource_path
	if not (path.begins_with("res://art/portraits_npc/") or path.begins_with("res://art/captains/")):
		if mat: rect.material = null
		return
	var span := minf(rect.size.x, rect.size.y) * (rect.get_viewport_transform() * rect.get_global_transform()).get_scale().y
	if span < 1.0: return
	var pitch := maxf(ceilf(span / 68.0), roundf(span / 55.0))
	var side := clampi(roundi(span / pitch), 1, 68)
	var key := "%s/%s/%d" % [path, region, side]
	if not _cache.has(key):
		var sample := sample_square(face, side)
		if not sample:
			if mat: rect.material = null
			return
		var next := ShaderMaterial.new()
		next.shader = FACE_SHADER
		next.set_shader_parameter("md_face", sample)
		next.set_shader_parameter("region", Vector4(region.position.x, region.position.y, region.size.x, region.size.y))
		if _cache.size() >= CAPACITY: _cache.erase(_cache.keys()[0])
		_cache[key] = next
	if mat != _cache[key]: rect.material = _cache[key]

func sample_square(face: Texture2D, side: int) -> ImageTexture:
	# AtlasTexture.get_image() returns only the selected tile.
	var image := face.get_image()
	if not image or image.is_empty(): return null
	if image.is_compressed() and image.decompress() != OK: return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(side, side, Image.INTERPOLATE_LANCZOS)
	_ink_edges(image)
	_reduce(image)
	return ImageTexture.create_from_image(image)

# Pick colours from the face itself. Repeated skin and hair tones carry more
# weight, while bright eyes and coloured ornaments still get a palette slot.
func _reduce(image: Image) -> void:
	var inks := PackedInt32Array()
	var counts := PackedInt32Array()
	counts.resize(512)
	var data := image.get_data()
	var histogram := PackedInt32Array()
	var common := 0
	for p in range(0, data.size(), 4):
		var r := mini(7, int((data[p] + 17) / 34.0))
		var g := mini(7, int((data[p + 1] + 17) / 34.0))
		var b := mini(7, int((data[p + 2] + 17) / 34.0))
		var index := (r << 6) | (g << 3) | b
		inks.append(index)
		if counts[index] == 0: histogram.append(index)
		counts[index] += 1
		if counts[index] > counts[common]: common = index
	var nearest := PackedInt32Array()
	var distance := PackedInt32Array()
	nearest.resize(512)
	distance.resize(512)
	distance.fill(100000)
	for k in mini(MAX_INKS, histogram.size()):
		var selected := common
		var score := -1.0
		for j in histogram:
			var dr := (j >> 6) - (selected >> 6)
			var dg := ((j >> 3) & 7) - ((selected >> 3) & 7)
			var db := (j & 7) - (selected & 7)
			var error := 3 * dr * dr + 5 * dg * dg + 2 * db * db
			if error < distance[j]:
				distance[j] = error
				nearest[j] = selected
			var cost := distance[j] * sqrt(float(counts[j]))
			if cost > score:
				score = cost
				common = j
	for j in inks.size():
		var ink := nearest[inks[j]]
		var p := 4 * j
		data[p] = (ink >> 6) * 34
		data[p + 1] = ((ink >> 3) & 7) * 34
		data[p + 2] = (ink & 7) * 34
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, data)

# Emphasise existing contours at the reduced size. Limit the correction to
# local luminance so dark outlines do not acquire coloured halos.
func _ink_edges(image: Image) -> void:
	var side := image.get_width()
	var pixels := image.get_data()
	var light := PackedFloat32Array()
	light.resize(side * side)
	for i in light.size():
		var p := i * 4
		light[i] = pixels[p] * .299 + pixels[p+1] * .587 + pixels[p+2] * .114
	for y in range(1, side - 1):
		for x in range(1, side - 1):
			var i := side * y + x
			var a := (light[i - side] + light[i + side] + light[i-1] + light[i+1]) * .25
			var change := clampf((light[i] - a) * (.84 if light[i] < a else .26), -59.0, 22.0)
			for c in range(3):
				var k := i * 4 + c
				pixels[k] = clampi(roundi(pixels[k] + change), 0, 255)
	image.set_data(side, side, false, Image.FORMAT_RGBA8, pixels)
