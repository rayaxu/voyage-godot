extends RefCounted


static func isolate_helm() -> void:
	Input.set_meta(&"voyage_replay", true)
	# The replay sends its own inputs. Ignore external joystick
	# axes in this process so a connected controller cannot steer the fixture.
	for action in [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadMotion or event is InputEventJoypadButton:
				InputMap.action_erase_event(action, event)
		Input.action_release(action)
