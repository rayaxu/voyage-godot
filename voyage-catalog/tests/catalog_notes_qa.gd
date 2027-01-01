extends SceneTree

# godot --headless --path voyage-catalog --script res://tests/catalog_notes_qa.gd
const Scene = preload("res://catalog.tscn")
const Reader = preload("res://catalog_reader.gd")
const Books = preload("res://catalog_data.gd")
const Outfitter = preload("res://outfitter.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func expect(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", context)


func run() -> void:
	var panel = Scene.instantiate()
	root.add_child(panel)
	await process_frame
	var total := 0
	var seen := {}
	var notes: Dictionary = Reader.NOTES.data
	var aliases: Dictionary = Reader.DISCOVERY_NAMES.data.discoveries
	var legacy := {"id": "unlisted", "description": "旧档"}
	expect(Reader.description("equipment", legacy) == "旧档", "fallback to unlisted description")
	expect(aliases.size() == 98, "discovery pointer table")
	expect(notes.size() == Books.CATEGORIES.size(), "catalogue categories")
	for position in Books.CATEGORIES.size():
		panel._show_category(position)
		var section: String = panel._category
		var pages: Dictionary = notes[section]
		var original := JSON.stringify(panel._records)
		expect(panel._items.item_count == pages.size(), section + " index count")
		for index in panel._records.size():
			var record: Dictionary = panel._records[index]
			var code := str(record.id)
			var key := section + "/" + code
			var text := str(pages.get(code, ""))
			expect(not seen.has(key), key + " duplicate")
			seen[key] = true
			total += 1
			panel._items.select(index)
			panel._show_item(index)
			var body: String = panel._detail.get_parsed_text()
			expect(body.begins_with(record.name), key + " title")
			expect(text.length() >= 12 and body.count(text) == 1, key + " missing or repeated entry")
			for marker in ["人物表第", "发现物表编号", "未定位", "船体参数表", "�"]:
				expect(not marker in body, key + " placeholder " + marker)
			if code.begins_with("md_disc_"):
				var discovery: Dictionary = aliases[code.trim_prefix("md_disc_")]
				expect(discovery.name == record.name, key + " discovery identity")
				expect(("日文名　" + str(discovery.name_ja)) in body, key + " Japanese name")
			if record.has("item_id"):
				var item: Dictionary = Outfitter.item(int(record.item_id))
				if item.price > 0:
					expect(("标价　%d 金币" % item.price) in body, key + " price")
				var detail := Outfitter.description(item).trim_prefix(" · ")
				expect(detail.is_empty() or detail in body, key + " combat stats")
			if code.begins_with("harbour_") or code.begins_with("village_") or code.begins_with("commodity_"):
				expect(record.description in body, key + " generated fields")
			if section == "ships":
				if record.has("md_base_price"):
					expect(("原版船体基价　%d 金币" % record.md_base_price) in body, key + " base price")
				expect("货舱 " in body and "炮位 " in body, key + " ship stats")
			if index % 24 == 0:
				await process_frame
		expect(original == JSON.stringify(panel._records), section + " immutable records")
		print(section, " ", panel._records.size())
	panel.queue_free()
	await process_frame
	await process_frame
	print("CATALOG ", total, " ASSERTIONS ", checks, " FAIL ", failures)
	quit(int(failures > 0))
