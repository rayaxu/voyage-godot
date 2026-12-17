extends RefCounted

static func open_mail(driver,key:String,sender:String)->bool:
	await driver.press_button(JOY_BUTTON_X)
	await driver.settle(3)
	if not is_instance_valid(driver.host._port_popup):return driver.failure("no commands")
	if not await driver.pad_choose(driver.host._port_popup.find_child("book",true,false)):return driver.failure("book shortcut")
	await driver.settle(3)
	var book_button:Button
	for b in driver.host._port_popup.find_children("*","Button",true,false):
		if b.text=="航海志":book_button=b
	if not await driver.pad_choose(book_button):return driver.failure("book")
	await driver.settle(3)
	if not await driver.pad_choose(driver.host._port_popup.find_child("BookVoyageLogButton",true,false)):return driver.failure("open journal")
	await driver.settle(4)
	var tile=driver.host._port_popup.find_child("VoyageEventsTile",true,false)
	if not is_instance_valid(tile):return driver.failure("mail tile "+key)
	driver.note("LOG "+key+" "+tile.text)
	if sender not in tile.text:return driver.failure("mail hint "+key)
	await driver.snap("notice_"+key)
	if "--read-pages" in OS.get_cmdline_user_args():
		if not await preload("res://tests/journal_paging_qa.gd").inspect(driver,"log_"+key):return false
	if not await driver.pad_choose(tile):return driver.failure("journal focus "+key)
	await driver.settle(5)
	if "--read-pages" in OS.get_cmdline_user_args():
		if not await preload("res://tests/journal_paging_qa.gd").inspect(driver,"mail_"+key):return false
	return true

static func back_to_street(driver)->bool:
	for j in 6:
		if not is_instance_valid(driver.host._port_popup):break
		driver.note("BACK "+str(driver.host._port_popup.name))
		await driver.press_button(JOY_BUTTON_B)
		await driver.settle(5)
	if is_instance_valid(driver.host._port_popup):return driver.failure("return to street")
	return true
