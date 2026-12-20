extends SceneTree
## Review --banks captures in a new scene tree. Menu loading is shared with
## normal manual saves. The source files are opened read-only.
const Title=preload("res://opening.tscn")
const Slots=preload("res://opening_slots.gd")
var host
var afloat:=0
var checked:=0
var failures:=0
var ending:=0
var biggest:=0
var label:=""
var output:=""

func _initialize():run.call_deferred()

func check(ok:bool,cause:String)->void:
	if not ok:
		failures+=1
		if failures<16:push_error(label+" "+cause)

var compatible:=0
var rounded:=0
var old_yards:=0
var full_checks:=0
var legacy:="--legacy" in OS.get_cmdline_user_args()

# Compare the JSON actually written back by the UI. Only the fleet clock may
# round off at the last decimal. Money, position, cargo and events are exact.
func compare(path:String,a:Variant,b:Variant)->void:
	if typeof(a)==typeof(b) and a==b:return
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):check(false,"dropped "+path+"."+str(k))
			else:compare(path+"."+str(k),a[k],b[k])
		for k in b:
			if a.has(k):continue
			if path=="game" and k=="epilogue_seconds" and b[k]==0 and host.game.has_reached_ending():
				compatible+=1
			elif legacy and path=="game.trade_convoys.fleets[].ship" and k=="gun_kind" and b[k]=="":
				compatible+=1
			else:check(false,"added "+path+"."+str(k))
		return
	if a is Array and b is Array:
		check(a.size()==b.size(),"length "+path)
		for i in mini(a.size(),b.size()):compare(path+"[]",a[i],b[i])
		return
	if path=="game.fleet_contacts.navigation.subtick" and a is float and b is float and absf(a-b)<1.0e-9:
		rounded+=1
		return
	check(false,"changed "+path+" "+str(a).left(32)+" -> "+str(b).left(32))

# Some pre-registration saves were taken inside a yard before its first
# catalogue was shown. Predict the stock from the original seed and port
# independently. Do not accept arbitrary changes to the seed or the offers.
func _with_oath_fields(saved:Dictionary,game)->Dictionary:
	var expected:=saved.duplicate(true)
	# Pre-R31 files lack the hex battle serial. Only Joao's Massawa waves
	# are recoverable. Derive it from the input, never the restored game.
	if not expected.has("battle_sequence"):
		expected.battle_sequence=float(saved.get("massawa",{}).get("battles",0)) if saved.captain_id=="joao" else 0.0
		compatible+=1
	# Before the oath screens, a pending petition had only one possible prompt.
	if expected.has("diplomacy") and not expected.diplomacy.has("asylum_stage"):
		expected.diplomacy.asylum_stage=0.0 if expected.diplomacy.requested_asylum==-1 else 1.0
		compatible+=1
		# R6 had no warrant. Check the exact revoked invitation and notice,
		# including the day and truncation of a full ten-entry bulletin.
		if saved.captain_id=="urano" and saved.east.edition==2 and saved.east.step>=6 and saved.east.step<14 and saved.court.invitation==8 and saved.diplomacy.allegiance<0:
			expected.court.invitation=-1.0
			var news:Array=expected.merchant_board.news
			# Build the expected name from the serialized fitting, independently
			# of the runtime display logic. The old trial boats were renamed.
			var vessel := str(saved.get("fleet_yard_fittings", {}).get("flagship", {}).get("name", "片羽丸"))
			if vessel.is_empty() or not saved.get("ship", false): vessel = "片羽丸"
			news.push_front("第 %d 日　堺奉行所削去船籍。%s撤下日本旗，从今只凭船上的人照应彼此。"%[int(saved.merchant_board.day)+1, vessel])
			if news.size()>10:news.pop_back()
			check(game.stateless() and game.japan_warrant(),"lost Japanese warrant")
	return expected


func expected_save(saved:Dictionary,game)->Dictionary:
	if not legacy:return saved
	var expected:=_with_oath_fields(saved,game)
	if not game._at_fleet_shipyard():return expected
	var prior=preload("res://joao_opening.gd").new()
	if not prior.restore(saved.duplicate(true)):
		check(false,"legacy yard restore")
		return saved
	prior._register_open_yard()
	var preview:Dictionary=JSON.parse_string(JSON.stringify(prior.to_save()))
	var port:=str(prior.current_port_id())
	if expected.has("merchant_realm") and expected.merchant_realm.has("yards"):
		if not expected.merchant_realm.yards.has(port) and preview.merchant_realm.yards.has(port):
			expected.merchant_realm.yards[port]=true
			old_yards+=1
	if expected.has("used_yard_stock") and expected.used_yard_stock!=preview.used_yard_stock:
		expected.used_yard_stock=preview.used_yard_stock
		print("LEGACY_STOCK ",label," port ",port)
	return expected

func verify(file:String)->void:
	label=file.get_file()
	var data=JSON.parse_string(FileAccess.get_file_as_string(file))
	if not data is Dictionary or not data.has("game") or not data.has("sea"):
		check(false,"invalid capture")
		return
	var saved:Dictionary=data.game
	var size:=FileAccess.get_file_as_bytes(file).size()
	biggest=maxi(biggest,size)
	check(size<=Slots.MAX_SAVE_BYTES,"oversize")
	if not host.slots.write("manual",saved,data.sea):
		check(false,"slot write")
		return
	var old=host.game
	host._load_slot("manual")
	if host.game==old:
		check(false,"slot rejected")
		return
	var game=host.game
	var expected:=expected_save(saved,game)
	var loaded:Dictionary=JSON.parse_string(JSON.stringify(game.to_save()))
	for key in ["captain_id","location","regional_id","balance","bank_elapsed_days","fleet_class","fleet_prizes",
		"water_tenths","food_tenths","fleet_hull","cargo","inventory","seville_tick","east","bank_coins","bank_hundreds",
		"ali","ernst","otto","pietro","campaign","pursuit","nagasaki","massawa","finale","crown","fleet_battle",
		"merchant_board","court","diplomacy","market_rates","guild_jobs","economy","canals","merchant_realm"]:
		if expected.has(key):check(expected[key]==loaded.get(key),"changed "+key)
	var at_sea:bool=game.is_at_sea() and not game.has_reached_ending() and not game.voyage_lost
	if game.has_reached_ending():
		ending+=1
		check(is_instance_valid(host._epilogue),"ending not visible")
	elif at_sea:
		afloat+=1
		if not is_instance_valid(host.sea):
			check(false,"no sea")
			return
		host.sea.set_physics_process(false)
		var nav:Dictionary=JSON.parse_string(JSON.stringify(host.sea.ship_state()))
		for key in ["x","y","dx","dy"]:
			check(absf(float(nav[key])-float(data.sea[key]))<0.0001,"heading/position "+key)
		for key in ["sail_level","target_x","target_y","target_port_id","under_way","pending_launch","scroll_clock","clock_remainder","canal_legs"]:
			check(nav.get(key)==data.sea.get(key),"pilot "+key+" "+str([nav.get(key),data.sea.get(key)]))
		if saved.has("departure_snapshot"):check(not host._last_departure.is_empty(),"departure")
	check(host._save("manual"),"resave")
	var banks=host.slots.candidates("manual")
	check(not banks.is_empty() and banks[0].game.captain_id==saved.captain_id,"bank")
	if not banks.is_empty():
		var actual:Dictionary=JSON.parse_string(JSON.stringify(banks[0]))
		compare("game",expected,actual.game)
		compare("sea",data.sea,actual.sea)
		full_checks+=1
	checked+=1
	await process_frame
	await process_frame

func run():
	var folder:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--folder="):folder=arg.trim_prefix("--folder=")
	if folder=="" or not DirAccess.dir_exists_absolute(folder):
		push_error("Pass --folder=<path to banks> after --")
		quit(2)
		return
	preload("res://tests/replay_input.gd").isolate_helm()
	host=Title.instantiate()
	root.add_child(host)
	current_scene=host
	host.music.set_muted(true)
	output="user://audit_banks_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	host.slots.directory=output
	await process_frame
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".json"):continue
		await verify(folder.path_join(file))
	host.music.set_muted(false)
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	OS.delay_msec(180)
	for i in 10:await process_frame
	check(checked==full_checks,"missing full comparison")
	print("FULL_SAVE_REVIEW ",full_checks," rounded ",rounded," defaults ",compatible," legacy yards ",old_yards)
	print("SLOT_REVIEW ",checked," sea ",afloat," endings ",ending," bytes ",biggest," faults ",failures)
	quit(0 if checked>0 and failures==0 else 1)
