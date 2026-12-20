extends RefCounted

static func inspect(driver,tag:String)->bool:
	var host=driver.host
	var page=host._port_popup
	var scroll=page.find_child("JournalScroll",true,false) as ScrollContainer
	var hint=page.find_child("PageHint",true,false) as Label
	if not is_instance_valid(scroll) or not is_instance_valid(hint):return driver.failure("missing scroll")
	var bar:=scroll.get_v_scroll_bar()
	if bar.max_value<=bar.page:return not hint.visible
	var first=host.game.to_save().duplicate(true)
	var end:=int(bar.max_value-bar.page)
	var steps:=0
	# Walk to the first visible action if present. Scrolling beyond it
	# must leave no dangerous button focused outside the reading area.
	if scroll.find_children("*","Button",true,false).any(func(b):return b.is_visible_in_tree() and not b.disabled):
		# LB/RB now switch actual tabs, replacing the entire ledger.
		if is_instance_valid(page.find_child("ReadingTabs", true, false)):
			await driver.press_button(JOY_BUTTON_DPAD_DOWN)
		else:
			await driver.press_button(JOY_BUTTON_RIGHT_SHOULDER)
		if not is_instance_valid(scroll): return driver.failure("journal closed on focus "+tag)
	for attempt in 48:
		if scroll.scroll_vertical>=end-1:break
		var position=scroll.scroll_vertical
		await driver.press_button(JOY_BUTTON_DPAD_RIGHT)
		await driver.settle(3)
		if not is_instance_valid(page) or host._port_popup!=page or scroll.scroll_vertical<=position:return driver.failure("reading down "+tag)
		var owner=driver.root.gui_get_focus_owner()
		if is_instance_valid(owner) and scroll.is_ancestor_of(owner) and not scroll.get_global_rect().encloses(owner.get_global_rect()):return driver.failure("hidden action")
		steps+=1
	if scroll.scroll_vertical<end-1 or "上页" not in hint.text:return driver.failure("unread last page "+tag)
	await driver.snap("foot_"+tag)
	for attempt in 48:
		if scroll.scroll_vertical==0:break
		if attempt==0:
			await driver.press_button(JOY_BUTTON_DPAD_LEFT)
		else:
			await tap(driver,KEY_PAGEUP)
	if scroll.scroll_vertical!=0 or "下页" not in hint.text:return driver.failure("missing top "+tag)
	await tap(driver,KEY_PAGEDOWN)
	if scroll.scroll_vertical<=0:return driver.failure("page down "+tag)
	await tap(driver,KEY_LEFT)
	if scroll.scroll_vertical!=0:return driver.failure("key left "+tag)
	if host.game.to_save()!=first:return driver.failure("reading changed campaign")
	driver.note("READ "+tag+" "+str([steps,end]))
	return true

static func tap(driver,code:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.pressed=down
		driver.root.push_input(e,true)
	await driver.settle(5)
