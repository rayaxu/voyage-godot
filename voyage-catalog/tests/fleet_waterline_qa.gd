extends SceneTree
const Art=preload("res://ship_art.gd")
const Book=preload("res://fleet_info_book.gd")
func _initialize():
	call_deferred("_test")

func _test():
	var p:=Book.HullPlate.new()
	root.add_child(p)
	p.size=Vector2(200,150)
	var models=Art.MODELS+Art.Regional.entries.keys()
	var misses:=0
	for model in models:
		p.show_hull(Art.plate(model))
		if not p.wet.has_area() or p.wet.size.x<p.texture.get_width()*0.12 or p.wet.end.y>=p.texture.get_height()-5:
			print("FAIL ",model," ",p.wet)
			misses+=1
		elif model in ["barcha","haicang","caravela_latina","md_ship_10"]:print(model," ",p.wet)
		await process_frame
	print("WATERLINE ",models.size()," plates ",p.bounds.size()," distinct. failures=",misses)
	quit(int(misses>0))
