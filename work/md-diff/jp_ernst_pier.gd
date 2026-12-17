extends SceneTree
const Ernst:=preload("res://ernst_story.gd")
var errors:=0
var pages:=0
func check(ok:bool, msg:String) -> void:
	if ok:return
	errors+=1
	if errors<=8:print("FAIL ",msg)

func _initialize() -> void:
	var samples:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	for row:Dictionary in samples:
		var story:=Ernst.new()
		var chapter:=int(row.chapter)
		var start:=Ernst.WITH_PAULA+chapter-2
		story.stage=start
		var seed:=Ernst.event_seed(Vector3i(1522,5,17),int(row.tick),11,120)
		story.enter(53,3,int(row.fame),true,seed)
		var got:=[]
		var suffix:="%d %d %d"%[chapter,row.tick,row.fame]
		for i in 10:
			if story.scene=="":break
			got.append(int(story.script_message_id()))
			check(not story.text().is_empty(),"text "+suffix)
			var resume:=Ernst.new()
			check(resume.restore(JSON.parse_string(JSON.stringify(story.save_state()))) and resume.text()==story.text(),"save "+suffix)
			story=resume
			story.advance("ernst_next")
			pages+=1
		var cursor:=0
		for msg in row.messages:
			var pos:=got.find(int(msg),cursor)
			check(pos>=0,"VM message %d "%msg+suffix+" "+str(got))
			cursor=pos+1
		check((not got.is_empty())==(not row.messages.is_empty()),"dispatch "+suffix)
		check(story.stage==start+int(row.progressed),"stage "+suffix)
	print("Ernst JP samples=",samples.size()," page reloads=",pages," errors=",errors)
	quit(int(samples.size()!=54 or errors>0))
