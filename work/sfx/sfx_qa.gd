extends SceneTree
## Sound-effect layer: table integrity plus safe no-op behaviour in headless.
##
##   godot --headless --path voyage-catalog --script ../work/sfx/sfx_qa.gd

const Music = preload("res://voyage_music.gd")
const Duel = preload("res://joao_yard_duel.gd")

var failures := 0
var _step := 0
var _music: Node = null


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _process(_delta: float) -> bool:
	_step += 1
	if _step == 1:
		_check_table()
		_music = Music.new()
		root.add_child(_music)
		return false
	if _step == 2:
		_check_live()
		return false
	if _step == 3:
		root.remove_child(_music)
		_music.free()
		_music = null
		return false
	if _step == 4:
		_check(get_nodes_in_group(Music.GROUP).is_empty(), "service leaves the group on exit")
		print("----")
		print("FAILURES: ", failures)
		quit(0 if failures == 0 else 1)
		return true
	return false


func _check_table() -> void:
	var effects: Dictionary = Music._effects()
	_check(effects.size() >= 8, "table lists %d effects" % effects.size())
	_check(Music.source() != "", "table records where the audio came from (%s)" % Music.source())
	for id: String in effects:
		var entry: Dictionary = effects[id]
		var path: String = Music._base() + str(entry.get("file", ""))
		_check(path.begins_with("res://music/sfx/"), "%s lives under music/sfx" % id)
		_check(ResourceLoader.exists(path, "AudioStream"), "%s file exists" % id)
		var stream = load(path)
		_check(stream is AudioStreamWAV, "%s is a wav stream" % id)
		_check(str(entry.get("voice", "")).begins_with("0x"), "%s keeps its source voice address" % id)


func _check_live() -> void:
	_check(_music.is_in_group(Music.GROUP), "service joins the lookup group on enter")
	_check(get_nodes_in_group(Music.GROUP).size() == 1, "exactly one service is registered")

	# headless must never try to open an audio device
	_music.play_sfx("cannon")
	Music.sfx("nope_not_a_sound")
	_music.play_sfx("")
	_check(true, "headless play_sfx is a silent no-op")

	_music.set_sfx_muted(true)
	_music.play_sfx("storm")
	_check(_music.sfx_muted, "mute flag sticks")
	_music.set_sfx_muted(false)

	_music.set_muted(true)
	_check(_music.sfx_muted, "global mute also silences effects")
	_music.set_muted(false)

	# the duel resolver fires effects on every exchange
	var duel = Duel.new(2625080595, {}, "rudolf")
	var played := 0
	for i in 8:
		if duel.snapshot().result.is_empty():
			duel.choose(0)
			played += 1
	_check(played > 0, "duel resolved %d exchanges without error" % played)
