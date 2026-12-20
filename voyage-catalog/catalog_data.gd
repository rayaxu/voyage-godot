extends RefCounted

const PortPlanData = preload("res://port_plan_data.gd")

const CATEGORIES := {
	"crew": "海员",
	"ports": "港口",
	"villages": "村落",
	"discoveries": "发现物",
	"equipment": "装备",
	"goods": "特产",
	"ships": "舰船",
}

var _entries: Dictionary = {}
var _sources: Dictionary = {}


func load_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "无法打开资料文件 %s" % path
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return "资料文件第 %d 行 %s" % [json.get_error_line(), json.get_error_message()]
	if not json.data is Dictionary or json.data.get("schema_version") != 1:
		return "资料格式版本有误"
	var groups: Variant = json.data.get("entries")
	var sources: Variant = json.data.get("sources")
	if not groups is Dictionary or not sources is Dictionary or groups.size() != CATEGORIES.size():
		return "资料类别或来源有误"
	var index: Dictionary = {}
	for category in CATEGORIES:
		var records: Variant = groups.get(category)
		if not records is Array or records.is_empty():
			return "缺少%s条目" % CATEGORIES[category]
		var group: Dictionary = {}
		for record in records:
			if not record is Dictionary:
				return "%s条目必须为对象" % CATEGORIES[category]
			for field in ["id", "name", "origin", "description"]:
				var value: Variant = record.get(field)
				if not value is String or value.strip_edges().is_empty():
					return "%s条目缺少 %s" % [CATEGORIES[category], field]
			if group.has(record.id):
				return "编号重复 %s/%s" % [category, record.id]
			var refs: Variant = record.get("sources")
			if not refs is Array or refs.is_empty():
				return "%s缺少来源" % record.name
			for source in refs:
				var url: Variant = sources.get(source)
				if not url is String or not url.begins_with("https://"):
					return "%s有无效来源 %s" % [record.name, source]
			group[record.id] = record
		index[category] = group
	var error := _check_links(index)
	if not error.is_empty():
		return error
	for port in index.ports.values():
		error = PortPlanData.validate(port, index.goods)
		if not error.is_empty():
			return "%s　%s" % [port.name, error]
	_entries = index
	_sources = sources
	return ""


func records(category: String) -> Array:
	var rows: Array = _entries[category].values()
	if category == "discoveries":
		return rows.filter(func(row: Dictionary) -> bool: return not row.has("alias_of"))
	return rows


func record(category: String, id: String) -> Dictionary:
	return _entries[category][id]


func source_url(id: String) -> String:
	return _sources[id]


func _check_links(index: Dictionary) -> String:
	for finding: Dictionary in index.discoveries.values():
		if not finding.has("alias_of"):
			continue
		var original: Dictionary = index.discoveries.get(str(finding.alias_of), {})
		if original.is_empty() or original.has("alias_of"):
			return "%s的原条目无效" % finding.name
	for group in index.values():
		for record in group.values():
			var links: Variant = record.get("links", {})
			if not links is Dictionary:
				return "%s的关联格式有误" % record.name
			for category in links:
				if not index.has(category) or not links[category] is Array:
					return "%s的关联类别无效 %s" % [record.name, category]
				for id in links[category]:
					if not id is String or not index[category].has(id):
						return "%s关联了不存在的条目 %s/%s" % [record.name, category, id]
	return ""
