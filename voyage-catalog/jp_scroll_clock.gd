extends RefCounted

# MD JP $12FBA starts an eight-VBlank sprite scroll. $12F38 waits
# for it, overlapping other fleet and map work. Time in this object
# is measured in logical 60 Hz frames, never host rendering time.
const PERIOD := 8
var delay := 0
var remaining := 0.0
var launching := false
var first_scroll := false
var _edge_poll := false
var tick := 0

func start(idle_frames:float, half_hour:int, stopped:bool) -> void:
	# Godot has already emitted the idle half-hour before accepting a
	# direction at remainder zero. Do not increment it a second time.
	# The JP input poll $05EC is still open on the first reload after
	# weather work. At midnight the calendar shifts that poll one tick.
	tick=posmod(half_hour,48)
	var poll_open:=stopped and is_zero_approx(idle_frames) and (tick==1 or (tick>2 and tick%8==2))
	if poll_open:tick-=1
	first_scroll=false
	launching=stopped
	_edge_poll=stopped and (is_equal_approx(idle_frames,1.0) or is_equal_approx(idle_frames,float(PERIOD-1)))
	delay=0
	remaining=PERIOD-idle_frames+(PERIOD if stopped and not poll_open else 0)

# Transient work for this same pulse, consumed synchronously by
# advance_fleet_clock before the game accepts another input/save.
var prior_cell:=Vector2i.ZERO
var _axes := 0
var _vertical:=false
var _south:=false
var _seam_ahead:=false
var _reload := 0
var _prior := 0
var _starting := false

@warning_ignore("integer_division")
func schedule(before:Vector2i, after:Vector2i, east_edge:=false) -> void:
	prior_cell=before
	_prior=delay
	_starting=launching
	tick=(tick+1)%48
	var x:=before.x!=after.x
	var y:=before.y!=after.y
	# $12E64 and $12E9E refresh the exposed column and row.
	# Estimate the preparation time, not the distance travelled.
	var work:=1+int(x)+int(x and y)
	var tile_x:=floori(before.x/24.0)!=floori(after.x/24.0)
	var tile_y:=floori(before.y/24.0)!=floori(after.y/24.0)
	var reload_frames:=0
	if tile_x or tile_y:
		# $AA3E / $3C6D4 replace a 24-cell sector. Only count
		# the part that cannot overlap the preceding scroll.
		reload_frames=6+int(tile_x and (tile_y or after.x>before.x))
	_axes=int(x)+int(y)
	_vertical=y and not x
	_south=after.y>before.y
	var next_cell:=after+(after-before).sign()
	_seam_ahead=after/24!=next_cell/24
	_reload=reload_frames
	if launching:
		remaining=1.0
		work=int(x or y)+int(x and y)
		# Even the first pulse has calendar work when it crosses midnight.
		# The first half-hour is shorter, so account for it here rather
		# than charging another full scroll.
		if tick==0: work+=1+int(x or y)
		elif tick%8==0 and (x or y): work+=1
	else:
		remaining=maxi(PERIOD-delay,reload_frames)
		if tick==0: work+=1+int(x)
		# Approximate the additional world update at four-hour intervals.
		# New-day work already includes the first weather refresh.
		# A sub-cell step exposes no new map row or column.
		elif tick%8==0 and (x or y):
			# A concurrent sector rebuild holds the counter at $7FFF
			# before the new scroll starts, so this frame cannot overlap.
			# Beyond the last pair of fleet slots ($7080 reaches 70)
			# a diagonal redraw already covers the update.
			if x and y and tick>35 and not first_scroll and not (tile_y and not tile_x):
				pass
			elif reload_frames > PERIOD-delay:
				remaining+=1
			else:
				work+=1
		elif tick>1 and tick%8==1 and (x or y):
			if x or delay<3: work+=1
		elif tick==39 and east_edge and y and not x:
			# Last pre-weather row after the fleet sweep, before midnight.
			work+=1
		# With no slack after replacing a sector the short vertical redraw
		# spills into a second VBlank ($1285E -> $073E). The next scroll
		# can absorb it. No extra redraw for a fractional step.
		if reload_frames > 0 and reload_frames >= PERIOD-delay:
			work = maxi(2, work)
	delay=work
	remaining+=work
	first_scroll=launching
	launching=false

# Local sprite load and $3D23C route expansion overlap the eight
# VBlanks. Unknown contacts keep the ordinary scheduling estimate.
func finish_fleets(rebuild:bool, nearby:int, service:=false, entry:=false, routes:=0, outgoing:=false, arrival:=false, held_at_anchor:=false, following_service:=false, row_only:=false, coast_entry:=false) -> void:
	if _starting:
		# The short first pulse can still overlap a route expansion.
		var extra:=4 if rebuild else 0
		if tick>1 and tick%8==1:extra+=1
		delay+=extra
		remaining+=extra+int(service)
		# During a route stall $AA10 is already reloaded on the first
		# visible step. A paired service can also straddle that reload
		# when no new tile is exposed. The first displacement stays put.
		# At the two polls bordering reload, consecutive service pairs
		# can defer the first counter write until the following VBlank.
		# Measured for a row-only sub-cell pulse without weather work.
		var deferred_reload:=_edge_poll and following_service and row_only and extra==0
		_edge_poll=false
		if held_at_anchor or (service and _axes==0 and not deferred_reload):
			delay=mini(PERIOD,delay+1)
		return
	var change:=0
	# The memory fill is normally hidden by scrolling, except while a
	# sector is replaced and the counter is already waiting at $7FFF.
	var fill_stall:=(_reload>=PERIOD-_prior and nearby>=2) or (_reload==PERIOD-_prior and nearby==0 and tick%8>1)
	var extra_wait:=int(service and _reload>0 and fill_stall)
	# A saturated counter can't be polled twice within the same
	# VBlank when another local row has to be serviced.
	if _prior==PERIOD and nearby==3 and not _reload and _vertical:
		extra_wait=int(tick%8!=1 or service)
	if outgoing:extra_wait=clampi(_prior,1,3)
	# A scheduled offshore arrival normally fits inside the remaining
	# scroll. A second simultaneous path search consumes that slack.
	if coast_entry and _reload and not rebuild and not entry and nearby>=3:
		change=PERIOD-delay
	elif coast_entry and _reload and not rebuild and not entry and nearby<=1:
		# A scheduled offshore step entering the new chart during the
		# sector fill must intersect the route with the edge first.
		extra_wait+=mini(_prior,2)+int(_axes==2)+int(_vertical and _prior>1)
	elif entry and rebuild and _reload:
		change=PERIOD-delay
		extra_wait=4
	elif entry and arrival and _reload:
		change=PERIOD-delay
		extra_wait=3
	elif routes>=2 and _reload:
		# Two local entrants saturate $AA10. CPU work continues after
		# the eight VBlanks, but the *following* counter cannot go negative.
		change=PERIOD-delay
		extra_wait=0 if _axes==1 and _reload>PERIOD-_prior else 2
	elif entry and _reload:
		# The incoming local route is built inside the sector redraw.
		# Its last VBlank overlaps the *next* counter reload.
		change=mini(4,PERIOD-delay)
		extra_wait=int(remaining+change<2*PERIOD)
		# When both the weather and the incoming path need the last
		# sector poll, that poll was already included in schedule().
		if _axes==2 and nearby==3 and not service and _reload>=PERIOD-_prior and (tick%8<=1 or _prior>1):
			extra_wait=0
		elif tick>0 and tick%8==0 and _reload>PERIOD-_prior:
			extra_wait-=1
	elif rebuild:
		change=3+int(_axes>0)
		if routes==1 and _reload==6 and nearby>=4 and _axes==1:
			# A single route arriving just after midnight overlaps
			# the row fill. Later arrivals can block the next poll.
			if _prior==2 and tick%8!=1:
				if tick>=8:extra_wait+=1
			elif tick!=1:change+=1
		if not _reload and _vertical and tick in [8,16] and nearby==2:
			# A route computed during the morning row update uses its
			# final poll. Count the poll only once.
			change-=1
		if _reload and _axes==2 and _prior>=4:
			# Route entry during a busy sector replacement delays the
			# counter itself. Don't charge all of it to post-reload work.
			extra_wait=1
			change=2
	elif arrival and _prior>=PERIOD-1 and not _reload:
		extra_wait=4
	elif nearby==2 and tick==1 and _reload==6 and _axes==2 and _prior>=5 and not service:
		# The midnight calendar work already overlaps the incoming row.
		extra_wait-=1
	elif nearby==2 and tick in [8,16] and _axes==1 and not _vertical and _prior==2 and not _reload:
		# The morning refresh overlaps the previous column update.
		change=-1
	elif nearby==0 and tick==0 and _axes==2 and not _reload:
		change=-1
	elif _vertical and not _reload and nearby==2 and tick==0:
		# Midnight advances the calendar even on a pure row refresh.
		change=1
	elif nearby>=3 and tick>35 and tick%8==0 and _axes==2 and not _reload and delay==3:
		change=1
	elif nearby>=4 and tick%8==1 and tick>1 and not _reload and _axes<=1:
		change=1
	elif _vertical and delay==1 and not _reload and (nearby>=4 or (nearby==3 and (
			(_south and _seam_ahead and tick==2) or
			(not _south and tick>0 and _prior<3 and (tick<8 or (tick<16 and _prior==2)))))):
		# Three early contacts or four later ones can spill into a second VBlank.
		change=1
	elif nearby==0 and tick in [0,1] and not _reload and _axes==0:
		change=-1
	elif nearby>=0 and nearby<2 and _axes==2 and _prior<PERIOD-1 and tick>0 and tick%8==0 and not _reload and delay==4:
		change=-1
	elif nearby==2 and _axes==2 and not _reload and not first_scroll and not _seam_ahead and (tick==16 or (tick==8 and _south)):
		# The pre-noon update can overlap diagonal redraw. In the
		# earlier cycle this is reliable only on a southbound row.
		change=-1
	elif tick==25 and not _reload and (nearby==0 or (nearby==2 and _vertical and delay==2)):
		change=-1
	elif nearby==2 and tick in [24,25] and _axes>0 and delay>_axes:
		# With two contacts at noon the weather preparation fits into
		# the preceding scroll in the Lisbon trace.
		if tick==24 and _reload>PERIOD-_prior:
			extra_wait-=1
		elif tick==24 or _axes==2 or delay>=3:
			change=-1
	elif nearby in [0,3] and _axes==1 and not _vertical and tick==0 and not _reload:
		# The day-change update can reuse a completed column.
		change=-1
	elif nearby==3 and _vertical and _south and delay==1 and not _reload and tick>1 and tick%8==1:
		change=1
	elif nearby==0 and _reload==6 and _axes==1 and not service and delay>1+int(not _vertical) and (
			not _vertical or (tick!=0 and not (tick>1 and tick%8==1 and _reload>=PERIOD-_prior))):
		# With no local sprites, sector replacement includes the
		# final row/column poll even on the weather boundary.
		change=-1
	elif nearby==0 and _axes==2 and _reload==7 and tick>0 and tick%8==0 and tick<40 and _reload>PERIOD-_prior:
		extra_wait-=1
	elif tick>1 and tick%8==1 and _axes==2 and _reload and not service and (
			nearby==0 or (nearby==2 and _reload==6 and _prior>=4)):
		change=-1
	elif nearby==0 and _axes==0 and tick%8>1:
		change=-1
	elif nearby==0 and _reload==6 and _axes==1 and _prior==3 and tick%8>1:
		extra_wait=1
		change=-1
	elif nearby==0 and _reload==7 and _axes==2 and tick%8>1:
		change=-1
	elif nearby>=0 and nearby<2 and tick>0 and tick%8==0 and _axes==1 and not _reload:
		change=-1
	change=clampi(change,-delay,PERIOD-delay)
	delay+=change
	remaining=maxf(1.0,remaining+change+extra_wait)

func save() -> Dictionary:
	return {"delay":delay,"remaining":remaining,"launching":launching,"edge_poll":_edge_poll,"first_scroll":first_scroll,"tick":tick}

func restore(d:Variant) -> bool:
	if not d is Dictionary or not d.get("launching") is bool:return false
	if not d.get("first_scroll",false) is bool:return false
	if not d.get("edge_poll",false) is bool or (d.get("edge_poll",false) and not d.launching):return false
	for key in ["delay","remaining","tick"]:
		var value:Variant=d.get(key)
		if not (value is int or value is float) or not is_finite(value):return false
	if d.delay<0 or d.delay>PERIOD or floor(d.delay)!=d.delay:return false
	if d.tick<0 or d.tick>=48 or floor(d.tick)!=d.tick:return false
	# The counter itself saturates at eight. A path still running on the
	# outgoing sector can use three extra polls. Two simultaneous paths
	# can hold a saturated counter for a fourth poll.
	var max_wait:=maxi(2*PERIOD,PERIOD+3+int(d.delay))
	if d.launching or d.delay==PERIOD:max_wait=2*PERIOD+4
	if d.remaining<=0.0 or d.remaining>max_wait:return false
	delay=int(d.delay)
	remaining=float(d.remaining)
	first_scroll=d.get("first_scroll",false)==true
	launching=d.launching
	_edge_poll=d.get("edge_poll",false)
	tick=int(d.tick)
	return true
