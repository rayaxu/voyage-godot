extends RefCounted

const Player := preload("res://story_player.gd")
const MAP := preload("res://data/joao_story_map.json")
const DEFAULT_NAMES := Player.DEFAULT_NAMES["joao"]


static func message_id(module: String, scene: String, page: int) -> String:
	var span := _page_span(module, scene, page)
	return "" if span.is_empty() else "%04d" % int(span[0])


static func text(module: String, scene: String, page: int, fallback: String,
		player_names: Array = DEFAULT_NAMES) -> String:
	var data: Dictionary = MAP.data.modules[module]
	var aliases: Dictionary = data.get("speaker_aliases", {})
	if data.get("scene_aliases", {}).has(scene):
		aliases = aliases.merged(data.scene_aliases[scene], true)
	var span := _page_span(module, scene, page)
	var given: String = player_names[0]
	var surname: String = player_names[1] if not str(player_names[1]).is_empty() else DEFAULT_NAMES[1]
	var mapped := Player.span_narrative("joao", span, given, surname, {}, aliases, {},
		data.get("inline_plates", []))
	if not mapped.is_empty():
		# 马丁内斯的败词在语料中直接写出了默认姓氏。
		return mapped.replace("法雷尔家", surname + "家") if int(span[0]) == 1163 else mapped
	# 祭司王约翰是历史传说中的人物，名字与主角相同。
	var legacy := fallback.replace("祭司王约翰", "{祭司王}")
	return Player.legacy_narrative("joao", legacy, given, surname).replace("{祭司王}", "祭司王约翰")


static func _page_span(module: String, scene: String, page: int) -> Array:
	return Player.page_span(MAP.data.modules[module].scenes, scene, page)
