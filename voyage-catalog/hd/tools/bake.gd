extends SceneTree
## Desktop texture packs. Run with Godot's editor binary, e.g.
## godot --headless --path <game> --script res://hd/tools/bake.gd
## Raw sheets are unmodified. R35 hydro maps contain hard data; never filter.
const INPUT="res://hd/media/"
const DEST="res://hd/gpu/"
const STAMP=0x35424856
var total_bytes:=0
var old_bytes:=0
var reused=0
var baked=0
var failed=0
var quality=[]
var rebuild=false
var alerts={}
func _initialize():work.call_deferred()
func one(name:String):
	var input=INPUT+name
	if not name.ends_with(".bin") or name.begins_with("hydro_"):return
	var key=name.get_basename()
	var path=DEST+key+".hbt"
	var id=FileAccess.get_md5(input)
	var original=FileAccess.open(input,FileAccess.READ)
	old_bytes+=original.get_length()
	if not rebuild and FileAccess.file_exists(path):
		var current=FileAccess.open(path,FileAccess.READ)
		if current.get_32()==STAMP:
			var length=current.get_length()
			current.seek(24)
			var check=current.get_buffer(32).get_string_from_ascii()
			var expected=current.get_32()
			if check==id and length==expected+60:
				total_bytes+=length
				reused+=1
				return
	var src=Image.new()
	var err=src.load_png_from_buffer(original.get_buffer(original.get_length()))
	original.close()
	if err!=OK:
		push_error("unreadable "+key)
		failed+=1
		return
	var size=src.get_size()
	var w:int=(size.x+3)/4*4
	var h:int=(size.y+3)/4*4
	var mode:="rgba"
	# Dimensions must still match the atlas directory exactly. Keep the
	# plot on whole pixels; UV-sampled backgrounds keep a full 0..1 span.
	# Repeated textures must fill their BC7 blocks right to the edge.
	# Padding ferry_sward with blank pixels draws a dark grid on all meadows.
	if key.begins_with("room_") or key in ["terrain","harbour","harbour_e","ferry_sward"]:
		if size!=Vector2i(w,h):src.resize(w,h,Image.INTERPOLATE_CUBIC)
	elif size!=Vector2i(w,h):
		var ext=Image.create_empty(w,h,false,src.get_format())
		ext.blit_rect(src,Rect2i(Vector2i.ZERO,size),Vector2i.ZERO)
		src=ext
	if src.get_format()!=Image.FORMAT_RGBA8:src.convert(Image.FORMAT_RGBA8)
	src.generate_mipmaps()
	var original_art=src.duplicate() as Image
	var rc=src.compress(Image.COMPRESS_BPTC)
	if rc==OK:
		mode="bc7"
		var test=src.duplicate() as Image
		if test.decompress()==OK:
			test.convert(Image.FORMAT_RGBA8)
			test.clear_mipmaps()
			original_art.clear_mipmaps()
			var stats=original_art.compute_image_metrics(test,true)
			var result=stats.get("peak_snr",stats.get("psnr",0.))
			if result>0. and result<120.:quality.append(float(result))
			if result>0 and result<38.0:
				original_art.generate_mipmaps()
				alerts[key]=snappedf(result,.01)
				src=original_art
				mode="rgb"
	else:
		push_error("Texture compiler missing in editor "+key)
		failed+=1
		return
	var raw=src.get_data()
	var product=raw.compress(FileAccess.COMPRESSION_ZSTD)
	if product.is_empty() or product.decompress(raw.size(),FileAccess.COMPRESSION_ZSTD)!=raw:
		failed+=1
		push_error("Unstable package "+key)
		return
	var batch=FileAccess.open(path,FileAccess.WRITE)
	if batch==null:
		failed+=1
		push_error("Cannot write cache "+key)
		return
	for v in [STAMP,src.get_width(),src.get_height(),src.get_format(),raw.size(),1]:
		batch.store_32(v)
	batch.store_buffer(id.to_ascii_buffer())
	batch.store_32(product.size())
	batch.store_buffer(product)
	total_bytes+=batch.get_length()
	batch.close()
	baked+=1
	if baked%25==0:print("Paint ",baked," ",key," ",mode)

func work():
	var opts=OS.get_cmdline_user_args()
	rebuild="clean_bake" in opts
	var t=Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	var paths=DirAccess.get_files_at(INPUT)
	var count=0
	for name in paths:
		if "few" in opts and name.get_basename() not in ["crew_sailors","town_iberia","room_inn","oil_00","room_shipyard","chart_gables","tokens_0","terrain"]:continue
		one(name)
		count+=1
		if count%8==0:await process_frame
	if not quality.is_empty():
		quality.sort()
		print("Quality dB ",quality.min()," / ",quality[quality.size()/2]," / ",quality.max()," exact storage ",alerts)
	print("Cache generated ",baked," reused ",reused," raw ",old_bytes," packed ",total_bytes, " elapsed ",(Time.get_ticks_usec()-t)/1000000.)
	print("ASSERTIONS ",baked+reused," FAIL ",failed)
	quit(1 if failed>0 else 0)
