extends SceneTree

const Options:=preload("res://pc_options.gd")
const Opening:=preload("res://opening.tscn")

class KeyLog extends Node:
	var events:Array[InputEventKey]=[]
	func _input(event:InputEvent)->void:
		if event is InputEventKey:events.append(event)

func _initialize()->void:
	run.call_deferred()

func run()->void:
	create_timer(12).timeout.connect(func():quit(1))
	var host=Opening.instantiate()
	root.add_child(host)
	await process_frame
	assert(open_settings(host))
	host._close_port_popup()
	host.md_ui.switch(true)
	await process_frame
	for gate in ["SkipIntro","PushStart"]:
		var prompt:Button=host.find_child(gate,true,false)
		if is_instance_valid(prompt):prompt.pressed.emit()
		await process_frame
	assert(open_settings(host))
	var options=host.get_node("PCSettings")
	var music:OptionButton=host._port_popup.find_child("Soundtrack",true,false)
	var effects:OptionButton=host._port_popup.find_child("EffectsEdition",true,false)
	assert(music.selected==0 and effects.selected==0)
	music.item_selected.emit(1)
	assert(host.music.soundtrack=="md" and host.music.effect_mix=="soft")
	effects.item_selected.emit(1)
	music.item_selected.emit(0)
	assert(host.music.soundtrack=="hd" and host.music.effect_mix=="md")
	var balance:CheckButton=host._port_popup.find_child("StormBalance",true,false)
	assert(balance.button_pressed and Options.Weather.storm_balance)
	balance.button_pressed=false
	assert(not Options.Weather.storm_balance and balance.text=="日版频率")
	Options.Weather.storm_balance=true
	options._change("video","fullscreen",true)
	options._change("video","resolution",2)
	assert(options._resolution_index()==2)
	options._change("audio","music",50)
	options._change("audio","effects",25)
	options._change("audio","effects_muted",true)
	Options.set_music_muted(host,false)
	assert(not host.music.muted and host.music.sfx_muted)
	assert(is_equal_approx(host.music.volume_db,-8.0+linear_to_db(0.5)))
	assert(is_equal_approx(host.music.sfx_volume_db,-7.0+linear_to_db(0.25)))
	var spy:=KeyLog.new()
	root.add_child(spy)
	# Key settings now live in their own editor. A replacement affects
	# play only after Apply. The secondary W binding must keep working.
	var wind:OptionButton=host._port_popup.find_child("WindAtSea",true,false)
	assert(is_instance_valid(wind) and wind.item_count==3)
	assert(not host._port_popup.find_child("CoursePointer",true,false))
	var open:Button=host._port_popup.find_child("OpenKeySettings",true,false)
	open.pressed.emit()
	await process_frame
	var sheet=options.route.sheet
	var north:Button=sheet.find_child("up_0",true,false)
	north.pressed.emit()
	assert(sheet.mode=="capture" and sheet.selected=="up")
	key(KEY_SHIFT,true)
	key(KEY_SHIFT,false)
	assert(sheet.mode=="capture" and sheet.data.up[0]==KEY_UP)
	key(KEY_F2,true)
	key(KEY_F2,false)
	await process_frame
	assert(sheet.mode=="edit" and sheet.data.up[0]==KEY_F2)
	assert(options.route.values.up[0]==KEY_UP)
	sheet.find_child("Apply",true,false).pressed.emit()
	await process_frame
	assert(options.route.values.up[0]==KEY_F2 and options.route.values.up[1]==KEY_W)
	spy.events.clear()
	key(KEY_F2,true)
	key(KEY_F2,false)
	assert(spy.events.any(func(event:InputEventKey):return event.keycode==KEY_UP and event.pressed))
	assert(spy.events.any(func(event:InputEventKey):return event.keycode==KEY_UP and not event.pressed))
	host.queue_free()
	await process_frame
	var restored=Opening.instantiate()
	root.add_child(restored)
	await process_frame
	Options.apply_saved(restored)
	assert(not Options.Weather.storm_balance)
	restored.get_node("PCSettings")._change("gameplay","storm_balance",true)
	assert(Options.Weather.storm_balance)
	assert(restored.get_node("PCSettings")._resolution_index()==2)
	assert(restored.get_node("PCSettings").route.values.up[0]==KEY_F2)
	assert(restored.music.sfx_muted and not restored.music.muted)
	assert(restored.music.soundtrack=="hd" and restored.music.effect_mix=="md")
	var legacy:=ConfigFile.new()
	assert(legacy.load(Options.CONFIG)==OK)
	legacy.erase_section_key("audio","effects_edition")
	legacy.set_value("audio","soundtrack","md")
	assert(legacy.save(Options.CONFIG)==OK)
	restored.queue_free()
	await process_frame
	var migrated=Opening.instantiate()
	root.add_child(migrated)
	await process_frame
	Options.apply_saved(migrated)
	assert(migrated.music.soundtrack=="md" and migrated.music.effect_mix=="md")
	migrated.get_node("PCSettings")._change("audio","soundtrack","hd")
	assert(migrated.music.soundtrack=="hd" and migrated.music.effect_mix=="md")
	assert(legacy.load(Options.CONFIG)==OK and legacy.get_value("audio","effects_edition")=="md")
	print("PC_OPTIONS_OK")
	quit()

func open_settings(host:Control)->bool:
	for button in host.find_children("*","Button",true,false):
		if button.text=="游戏设置" and button.is_visible_in_tree():
			button.pressed.emit()
			return is_instance_valid(host._port_popup) and host._port_popup.name==Options.PANEL_NAME
	return false

func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=pressed
	root.push_input(event,true)
