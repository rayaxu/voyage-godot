extends "res://tests/pc_purse_frames_qa.gd"
## Buy at the maximum quantity, then move the cursor before the market
## finishes repainting. The number and stock must never be debited twice.
func _trace(order, tag:String, before:int, after:int, first:int, blank:bool)->void:
	if tag=="food1":
		await process_frame
		_button(JOY_BUTTON_B,true)
		_button(JOY_BUTTON_B,false)
		await process_frame
		_check(order.purse.coins.text==str(before),"supplies prior balance visible")
		_axis(JOY_AXIS_LEFT_X,0.13)
		_axis(JOY_AXIS_LEFT_X,0.0)
		_check(order.purse.coins.text==str(before),"axis noise ignored")
		_button(JOY_BUTTON_DPAD_LEFT,true)
		_button(JOY_BUTTON_DPAD_LEFT,false)
		_check(order.purse.coins.text==str(after) and order.purse.coins.self_modulate.a==1.0,"supplies reveal cost on input")
		_check(order.buttons[1].text=="11" and not order.buttons[1].has_meta("awaiting_stock"),"food total on input")
		await _settle()
		_check(order.selected==0,"left input retained for water")
		_check(order.purse.coins.text==str(after) and _view.game.balance==after,"supplies correct after redraw")
		return
	if tag!="buy27":
		await super._trace(order,tag,before,after,first,blank)
		return
	await process_frame
	_button(JOY_BUTTON_B,true)
	_button(JOY_BUTTON_B,false)
	var on_clear:bool="--clear" in OS.get_cmdline_user_args()
	var pause:=first-1 if on_clear else 1
	for i in pause:await process_frame
	var purse=order.purse
	_check(_view.game.balance==after,"buy settled")
	_check(purse.coins.self_modulate.a==0 if on_clear else purse.coins.text==str(before),"earlier stage visible")
	if on_clear:
		_axis(JOY_AXIS_LEFT_Y,0.9)
		_axis(JOY_AXIS_LEFT_Y,0.0)
	else:
		_button(JOY_BUTTON_DPAD_DOWN,true)
		_button(JOY_BUTTON_DPAD_DOWN,false)
	var titles:Control=_view._port_popup.find_child("GoodsHeadings",true,false)
	_check(titles!=null and titles.modulate.a==1.0,"columns shown on new input")
	for frame in 10:
		_check(purse.coins.self_modulate.a==1 and purse.coins.text==str(after) and purse.bars.self_modulate.a==1 and _view.game.balance==after,"correct on interrupted frame %d"%frame)
		await process_frame
	print("INTERRUPT frame ",pause," settled ",_view.game.balance," displayed ",purse.coins.text)
