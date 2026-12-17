
# Read-only sampling after input, including silent stage changes.
var _observed:={}
func _process(_elapsed:float) -> bool:
	if not is_instance_valid(view) or view.game==null: return false
	var campaign_model:=view.game
	var role:String=campaign_model.captain_id
	if role=="joao" and not campaign_model._departed: _observe_lisbon(campaign_model)
	var branches:Array=["crown","pursuit","massawa","nagasaki","finale"] if role=="joao" else ["campaign" if role=="catalina" else role]
	for key:String in branches:
		if key not in campaign_model: continue
		var story:Variant=campaign_model.get(key)
		var next:=[role,key,story.stage,story.scene,story.page]
		if role=="ernst" and not story.scene.is_empty() and story.has_method("page_span"):next.append(story.page_span())
		if _observed.get(key,[])!=next:
			print("JP_EVENT ",JSON.stringify(next))
			_observed[key]=next
	return false

var _first_text:={}
var _last_line:=""
func _observe_lisbon(g) -> void:
	if _first_text.is_empty():
		const Map:=preload("res://joao_dialogue.gd")
		for key:String in Map.MAP.data.modules.opening.scenes:
			for idx in Map.MAP.data.modules.opening.scenes[key].size():
				var text:=Map.text("opening",key,idx,"",g.player_names)
				if text.is_empty():continue
				_first_text[text]=[] if _first_text.has(text) else ["joao","opening",-1,key,idx]
	var line:String=g.narrative_text()
	if line!=_last_line:
		_last_line=line
		if _first_text.has(line) and not _first_text[line].is_empty():
			print("JP_EVENT ",JSON.stringify(_first_text[line]))
