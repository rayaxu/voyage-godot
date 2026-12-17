extends "res://tests/ernst_continuous_qa.gd"
## Regression for headless and offscreen QA. Losing application focus must
## still pause the game until a normal resume notification is received.
var tested:=false
func departure(dest:int)->bool:
	if not await super.departure(dest):return false
	var sea=host.sea
	var point=sea._ship
	var tick=g.seville_tick
	sea.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if not sea._application_suspended:return fail("suspend")
	for i in 90:sea._physics_process(1.0/60.0)
	if not sea._ship.is_equal_approx(point) or g.seville_tick!=tick:return fail("drift while paused")
	tested=true
	return true

func navigate(dest:int)->bool:
	if not await super.navigate(dest):return false
	if tested and calls==1:
		note("RESUME_OK")
	return true

func main()->bool:
	if not await begin("ernst") or not await walk_intro() or not await read_scene():return false
	if not await visit(7,"departure_reminder") or not await visit(3,"first_pier"):return false
	if not await navigate(32):return false
	return tested and calls==1
