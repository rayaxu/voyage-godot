extends "res://tests/east_edition_banks_qa.gd"
## Replay the historical *game state* archives in a separate process.
## Navigation coordinates were not captured with twelve old sea checkpoints.
## Use --archive=<directory containing 八人航程实测 and 返港与点灯实测>.
const Game=preload("res://joao_opening.gd")
const Sources={
	"joao":"约翰","catalina":"卡特琳娜","ali":"阿里","otto":"奥托",
	"ernst":"恩斯特","pietro":"皮耶特罗","ming":"大明","urano":"日本"
}
var changed:={}
var errors:=0
var slots:=Slots.new()

func _initialize():
	var folder:=ProjectSettings.globalize_path("res://").path_join("../work/扩展-意志之路")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--archive="):folder=arg.trim_prefix("--archive=")
	slots.directory="user://audit_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(slots.directory)
	for captain:String in Sources:
		var folder_name:String=Sources[captain]
		var path:="八人航程实测/"+folder_name+"/checkpoints.zip"
		if captain in ["ming","urano"]:path="返港与点灯实测/"+folder_name+"存档.zip"
		var zip:=ZIPReader.new()
		if zip.open(folder.path_join(path))!=OK:
			push_error("missing "+path)
			quit(1)
			return
		var begin:=checked
		for file in zip.get_files():
			if file.contains("/") or not file.ends_with(".json"):continue
			var data=JSON.parse_string(zip.read_file(file).get_string_from_utf8())
			if not audit(captain,file,data):
				errors+=1
				if errors<8:push_error(captain+" "+file)
		zip.close()
		print("REOPEN ",captain," ",checked-begin)
	print("ARCHIVES ",checked," sea models ",afloat," changed ",changed," errors ",errors)
	quit(0 if checked==389 and changed.is_empty() and errors==0 and failures==0 else 1)

func audit(captain:String,file:String,input:Dictionary)->bool:
	if input.captain_id!=captain:return false
	if not slots.write("review",input,{}):return false
	var candidates:=slots.candidates("review")
	if candidates.is_empty():return false
	var bank:Dictionary=candidates.front()
	if JSON.stringify(bank.game)!=JSON.stringify(input):return false
	var game:=Game.new()
	if not game.restore(bank.game):return false
	slots.confirm_loaded("review",int(bank.bank))
	if game.is_at_sea():afloat+=1
	var result:Dictionary=JSON.parse_string(JSON.stringify(game.to_save()))
	# These particular source archives predate the 13/14 chapter split.
	# Check the new milestones, warrants and battle counts independently.
	label = captain + "/" + file
	var expected := expected_save(input,game) if captain in ["ming","urano"] else _with_oath_fields(input,game)
	for k in expected:
		if not result.has(k) or result[k]!=expected[k]:
			if not changed.has(k):
				print("DIFF ",captain," ",file," ",k," ",str(expected[k]).left(80)," vs ",str(result.get(k)).left(80))
			changed[k]=int(changed.get(k,0))+1
	checked+=1
	return true
