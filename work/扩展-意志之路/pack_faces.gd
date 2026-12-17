extends SceneTree
func _initialize():
	var src := Image.load_from_file("res://商会头像原画.png")
	var atlas := Image.create_empty(200,288,false,Image.FORMAT_RGBA8)
	src.convert(Image.FORMAT_RGBA8)
	for i in 20:
		var face := src.get_region(Rect2i([0,254,504,754,1006][i%5],[0,315,628,943][i/5],246,308))
		face.resize(40,48,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(face,Rect2i(0,0,40,48),Vector2i(40*(i%5),48*(i/5)))
	src=Image.load_from_file("res://商会头像原画二.png")
	src.convert(Image.FORMAT_RGBA8)
	for i in 8:
		var face := src.get_region(Rect2i(405*(i%4)+2,486*(i/4)+2,400,480))
		face.resize(40,48,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(face,Rect2i(0,0,40,48),Vector2i(40*(i%5),192+48*(i/5)))
	assert(atlas.save_png("res://商会头像.png")==OK)
	quit()
