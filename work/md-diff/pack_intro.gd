extends SceneTree

func _initialize() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.READ)
	var movie := Resource.new()
	var count := f.get_32()
	var unique := f.get_32()
	movie.set_meta("timeline",f.get_buffer(count*4).to_int32_array())
	var frames := []
	for i in unique:
		var data := f.get_buffer(f.get_32())
		var size := data.decompress(320*224*3, FileAccess.COMPRESSION_DEFLATE).size()
		if size not in [256*192*3,256*224*3,320*224*3]:
			push_error("Unexpected size %s" % size)
			quit(1)
			return
		frames.append(data)
	movie.set_meta("frames",frames)
	print("MD title: ",count," frames, ",unique," unique")
	quit(ResourceSaver.save(movie,"res://art/md_interface/intro.res",ResourceSaver.FLAG_COMPRESS))
