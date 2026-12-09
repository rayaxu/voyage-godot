extends SceneTree

## Portrait lookup must resolve every name the story can hand it, and must fail
## quietly for the roles that have no plate yet.

const Portraits := preload("res://character_portraits.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func _initialize() -> void:
	# Aliases resolved 2026-12-09: the butler and the duchess were speaking
	# without a portrait because only the long names were mapped.
	for name in ["马尔科", "管家马尔科", "法雷尔家管家", "公爵夫人", "母亲"]:
		check(Portraits.for_person(name) != null, "portrait resolves: " + name)

	for name in ["洛克", "恩里科", "露琪亚", "马丁内斯", "墨卡托", "萨利姆", "拉迪娅"]:
		check(Portraits.for_person(name) != null, "portrait resolves: " + name)

	for id: String in Portraits.Profiles.ROWS:
		var row: Array = Portraits.Profiles.ROWS[id]
		check(Portraits.for_person(row[0]) != null, "captain portrait resolves: " + str(row[0]))

	# Roles with no plate yet must return null instead of a broken texture.
	for name in ["公会职员", "酒馆老板", "路人甲"]:
		check(Portraits.for_person(name) == null, "missing plate is reported as null: " + name)

	check(Portraits.story_art("") == null, "empty id returns null")
	check(Portraits.story_art("not a slug") == null, "invalid slug returns null")

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
