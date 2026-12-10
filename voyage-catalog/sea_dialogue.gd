extends "res://interior_ui/scripts/interior_view.gd"

signal continued

var portrait: TextureRect:
	get: return _story_portrait
var line: Label:
	get: return _story_text_lbl
var speaker: Label:
	get: return _story_speaker_lbl
var next: Button


func show_page(person: String, art: String, words: String, officer: Dictionary = {}) -> void:
	var face := Portraits.story_art(art)
	if not officer.is_empty():
		face = Portraits.for_officer(officer)
	if not Portraits.is_portrait(face):
		face = Portraits.for_person(person)
	var choices: Array[Dictionary] = [{"label": "继续", "callback": func(): continued.emit()}]
	set_story_dialogue(person, words, face, choices)
	next = story_actions().get_child(0)
	next.grab_focus()
