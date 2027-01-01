extends Node
## Directly playable local preview and optional walk to the manor. Selected by the sample's override.cfg
## only. It never restores a save or rewrites the R35 campaign opening.
const Frame=preload("res://opening.tscn")
const Core=preload("res://joao_opening.gd")
const Art=preload("res://hd/bank.gd")
var host

func _ready():
	host=Frame.instantiate()
	host.display_style="native"
	var story:=OS.get_cmdline_user_args().has("--ferreiro")
	host.slots.directory="user://ferreiro_opening" if story else "user://lisbon_only"
	# The save banks write atomic files, but expect the parent to exist.
	# Never fall back to the user's campaign directory on an I/O failure.
	var dir_error:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(host.slots.directory))
	if dir_error!=OK:
		push_warning("里斯本试玩无法准备独立存档目录 "+error_string(dir_error))
	add_child(host)
	host._clear(host._column)
	host._pixels.select("native")
	host.display_style="native"
	host.md_ui.switch(true)
	Art.on=true
	Art.period=-1
	var state=Core.new()
	if story:
		state.location="street"
	else:
		# An at-sea-return checkpoint must contain both the commission
		# and the ship's initial crew. Use the game's own setup actions.
		state.location="manor"
		state.act("accept")
		state.location="yard"
		state.act("take_ship")
		state.location="church"
		state.act("recruit")
		# The castle and the house are both open at this story point.
		# Use the same prerequisites the actual save reader requires.
		state._departed=true
		state._sea_days=Core.STOWAWAY_TRIGGER_DAYS
		state._advance_bank_calendar(state._sea_days-1)
		state._stowaway_step=Core.STOWAWAY_JOINED
		state.chart.fame=2000
		state.identity_armed=true
		state.tavern_seen=true
		state.crown.stage=2
		state.location="square"
	state.seville_tick=22
	host.game=state
	host.page="play"
	host._street_facing="up" if story else "down"
	host.street_cell=Vector2i(25,14) if story else Vector2i(16,6)
	host._render()
	if story and is_instance_valid(host.port_ui):
		var at:Vector2=host.port_ui.player_pos
		host.port_ui.set_meta(&"opening_frame",Vector4(at.x,at.y,0.,-96.))
		host.port_ui._update_world_camera(true)
	await get_tree().process_frame
	if is_instance_valid(host.port_ui):
		host.port_ui._update_world_camera(true)
	print("TEJO_READY ",state.current_port_id(),"   ",state.captain_id," / ",OS.get_user_data_dir().get_file())
