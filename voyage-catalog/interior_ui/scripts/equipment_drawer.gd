class_name EquipmentDrawer
extends PanelContainer

signal action_requested(action_id: String)
signal closed()

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Outfitter := preload("res://outfitter.gd")
const SLOTS := {"weapon": "佩剑 / 武器", "armor": "护甲 / 防具"}
const REMOVE_ACTIONS := {"weapon": "unequip", "armor": "unequip_armor"}

const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
const Cues := preload("res://ledger_cues.gd")
# The street and the log already provide their own background. The
# freestanding shop drawer can still use its normal counter skin.
var paper_sheet := false
var _data: Dictionary = {}
var _slot_labels: Dictionary[String, Label] = {}
var _slot_icons: Dictionary[String, TextureRect] = {}
var _items: VBoxContainer
var _close_button: Button
var _anchors: Array[Control] = []


func _ready() -> void:
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = InteriorSkin.build_theme()
	theme_type_variation = "LedgerPanel"
	var size_hint := Vector2(580,0) if paper_sheet else Vector2(528,440)
	custom_minimum_size = custom_minimum_size.max(size_hint.min(get_viewport_rect().size - Vector2(56,80)))
	if paper_sheet:
		add_theme_stylebox_override("panel",Paper.paper())
	_build()
	_refresh()


## weapon / armor are the equipped names. Items carry name, slot and optional count.
## An empty slot marks a carried item. Equipable items may supply a custom equip_action.
func populate(data: Dictionary) -> void:
	_data = data.duplicate(true)
	if is_node_ready():
		_refresh()


func focus_close() -> void:
	_close_button.grab_focus()


func _build() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var seal := TextureRect.new()
	seal.texture = InteriorSkin.get_tex("wax_seal_crimson")
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.custom_minimum_size.x = 24
	header.add_child(seal)
	var title := _label("船长装备", 20, InteriorSkin.COL_INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close_button = _action("关闭")
	_close_button.name = "CloseEquipment"
	_close_button.pressed.connect(func(): closed.emit())
	header.add_child(_close_button)
	column.add_child(HSeparator.new())

	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 8)
	column.add_child(slots)
	for slot: String in SLOTS:
		var card := PanelContainer.new()
		card.theme_type_variation = "InsetPanel"
		if paper_sheet:card.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slots.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		_slot_icons[slot] = _add_icon(row)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", 2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var caption:String = ("武器" if slot=="weapon" else "防具") if paper_sheet else SLOTS[slot]
		text.add_child(_label(caption, 15 if paper_sheet else 12, InteriorSkin.COL_SEPIA))
		var value := _label("", 16, InteriorSkin.COL_CRIMSON)
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_slot_labels[slot] = value
		text.add_child(value)

	if paper_sheet:column.add_child(HSeparator.new())
	column.add_child(_label("行囊", 16 if paper_sheet else 14, InteriorSkin.COL_SEPIA))
	var scroll := ScrollContainer.new()
	scroll.name = "PackScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.get_v_scroll_bar().custom_minimum_size.x = 8
	column.add_child(scroll)
	_items = VBoxContainer.new()
	_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items.add_theme_constant_override("separation", 4)
	scroll.add_child(_items)
	if paper_sheet:
		scroll.custom_minimum_size.y = 280
		_items.add_theme_constant_override("separation",8)
		Cues.fit_rows(_items,24)
		_items.resized.connect(Cues.align_tail.bind(_items),CONNECT_DEFERRED)
		scroll.resized.connect(Cues.align_tail.bind(_items),CONNECT_DEFERRED)


func _refresh() -> void:
	_anchors.clear()
	for child in _items.get_children():
		_items.remove_child(child)
		child.queue_free()
	for slot: String in SLOTS:
		var equipped := str(_data.get(slot, ""))
		_slot_labels[slot].text = "空置" if equipped.is_empty() else equipped
		if paper_sheet:
			_slot_icons[slot].get_parent().visible=not equipped.is_empty()
			if equipped.is_empty():_slot_labels[slot].text="未装备"
		_slot_labels[slot].tooltip_text = equipped
		_slot_icons[slot].texture = null if equipped.is_empty() else _item_texture(equipped)

	var shown_equipment: Array[String] = []
	for item: Dictionary in _pack_items():
		var item_name := str(item.get("name", ""))
		var slot := str(item.get("slot", ""))
		if item_name.is_empty():
			continue
		var equipped := SLOTS.has(slot) and str(_data.get(slot, "")) == item_name
		_add_item(item, item_name, slot, equipped)
		if equipped:
			shown_equipment.append(slot)
	for slot: String in SLOTS:
		var equipped := str(_data.get(slot, ""))
		if not equipped.is_empty() and not slot in shown_equipment:
			_add_item({}, equipped, slot, true)
	if _items.get_child_count() == 0:
		_items.add_child(_label("暂无随身物品。" if paper_sheet else "行囊为空", 15, InteriorSkin.COL_SEPIA))


func _pack_items() -> Array:
	var items: Array = _data.get("items", []).duplicate()
	# The opening view supplies the equipment actions in its snapshot. Read the
	# same host's pack for held items such as tools, consumables and gifts.
	var host := get_parent()
	while host != null:
		if "game" in host:
			var game: Variant = host.get("game")
			if game is RefCounted and game.has_method("equipment_summary") and "inventory" in game:
				var represented := {}
				for item: Dictionary in items:
					represented[str(item.get("name", ""))] = true
				var counts := {}
				for item_name: String in game.inventory:
					if not represented.has(item_name):
						counts[item_name] = int(counts.get(item_name, 0)) + 1
				for item_name: String in counts:
					items.append({"name": item_name, "count": counts[item_name]})
				break
		host = host.get_parent()
	return items


func _add_item(item: Dictionary, item_name: String, slot: String, equipped: bool) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = "InsetPanel"
	if paper_sheet:card.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_items.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	_add_icon(row).texture = _item_texture(item_name)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 2)
	row.add_child(details)
	var record := item if item.has("kind") and item.has("detail") else Outfitter.identify(item_name)
	var heading := item_name
	if not record.is_empty():
		heading += Outfitter.description(record)
		var worn := Outfitter.identify(str(_data.get(slot, "")))
		if not equipped and not worn.is_empty():
			heading += " (%+d)" % (int(record.detail) - int(worn.detail))
	var item_label := _label(heading, 14, InteriorSkin.COL_INK)
	item_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(item_label)
	var summary := str(record.get("summary", "")).strip_edges()
	if not summary.is_empty():
		var description := _label(summary, 13, InteriorSkin.COL_SEPIA)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(description)
	var count := maxi(1, int(item.get("count", 1)))
	if count > 1:
		row.add_child(_label("×%d" % count, 12, InteriorSkin.COL_SEPIA))
	if not SLOTS.has(slot):
		var held := _label("持有", 13, InteriorSkin.COL_SEPIA)
		held.custom_minimum_size = Vector2(76, 36)
		held.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(held)
		held.focus_mode = Control.FOCUS_ALL
		held.set_meta("read_only_item", true)
		held.accessibility_name = heading
		held.focus_entered.connect(func(): held.text = "▷ 持有")
		held.focus_exited.connect(func(): held.text = "持有")
		_anchors.append(held)
		return
	var button := _action("卸下" if equipped else "装备")
	if not equipped and not paper_sheet:
		button.theme_type_variation = "CrimsonButton"
		button.add_theme_color_override("font_focus_color", InteriorSkin.COL_PAPER_HI)
	var action_id := str(REMOVE_ACTIONS[slot] if equipped else item.get("equip_action", "equip_" + item_name))
	button.set_meta("action_id", action_id)
	button.tooltip_text = button.text + item_name
	button.pressed.connect(func(): action_requested.emit(action_id))
	row.add_child(button)
	_anchors.append(button)


# Every item gets a focus point, including keys and treasures. Focus the
# destination row before scrolling so Confirm never acts on a hidden item.
func scroll_page(step: int) -> bool:
	if _anchors.is_empty(): return true
	var scroll := _items.get_parent() as ScrollContainer
	var bar := scroll.get_v_scroll_bar()
	var goal := clampi(scroll.scroll_vertical + step * maxi(40, int(bar.page)-40),0,maxi(0,int(bar.max_value-bar.page)))
	if paper_sheet:goal=Cues.turn(scroll,goal,step)
	scroll.scroll_vertical = goal
	var best := 0
	var gap := INF
	for i in _anchors.size():
		var pos := _anchors[i].global_position.y - _items.global_position.y
		var distance := absf(pos-goal) if pos>=goal else INF
		if distance < gap:
			gap = distance
			best = i
	_anchors[best].grab_focus()
	return true


func _add_icon(row: HBoxContainer) -> TextureRect:
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = InteriorSkin.COL_PAPER_DK
	style.border_color = InteriorSkin.COL_BRASS.darkened(0.21)
	style.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 3)
	frame.add_theme_stylebox_override("panel", style)
	if paper_sheet:frame.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	row.add_child(frame)

	var icon := TextureRect.new()
	icon.name = "ItemIcon"
	icon.custom_minimum_size = Vector2(Outfitter.ICON_SIZE, Outfitter.ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(icon)
	return icon


func _item_texture(item_name: String) -> Texture2D:
	var texture := Outfitter.icon_texture(item_name)
	return texture if texture != null else Outfitter.icon_texture(Outfitter.PACK_ICON)


func _action(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(76, 36)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_focus_color", InteriorSkin.COL_INK)
	if paper_sheet:
		Paper.choice(button,true)
		Cues.link(button)
		button.add_theme_font_size_override("font_size",16)
	return button


func _label(caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
