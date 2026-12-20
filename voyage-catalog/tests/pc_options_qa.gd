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
	var rows:Array[Node]=host._port_popup.find_children("*","HBoxContainer",true,false)
	for row in rows:
		if row.get_child_count()==2 and row.get_child(0) is Label and row.get_child(0).text=="上／向北":
			(row.get_child(1) as Button).pressed.emit()
			break
	assert(options._capture_target==KEY_UP)
	key(KEY_W,true)
	assert(options._capture_target==KEY_UP and options._key_for(KEY_UP)==KEY_NONE)
	key(KEY_F2,true)
	key(KEY_F2,false)
	assert(options._capture_target==KEY_NONE and options._key_for(KEY_UP)==KEY_F2)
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
	assert(restored.get_node("PCSettings")._key_for(KEY_UP)==KEY_F2)
	assert(restored.music.sfx_muted and not restored.music.muted)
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
