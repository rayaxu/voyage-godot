extends "res://tests/bake_canal_chart.gd"
## Reference breadth-first flood on the complete map for every harbour and
## construction state. No run-time gradients or gate assumptions in the oracle.
const Chart=preload("res://canal_chart.gd")
const Routes=preload("res://merchant_canal_routes.gd")
var errors:=0

func check(ok:bool,info:Array):
	if ok:return
	if errors<12:push_error(str(info))
	errors+=1

func _initialize():
	var start:=Time.get_ticks_msec()
	queue.resize(N)
	blocked=base_chart()
	var seas:=[]
	for mask in 4:
		var terrain:=Terrain.new()
		terrain.sync_canals(mask)
		seas.append(terrain)
	for port in Harbors.HARBORS.data:
		var at:=int(port.berth[0])+int(port.berth[1])*W
		check(at==Chart.Survey.data.ports[int(port.id)],["origin",port.id])
		ports.append(at)
	var entrances:={}
	for cell:Vector2i in Terrain.CanalProjects.water_cells(3):
		for diff in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.UP,Vector2i(-1,-1)]:
			entrances[cell+diff]=true
	var redirects:=0
	var new_cells:=0
	var redirected_steps:=0
	var changes:={}
	var checked:=0
	var sailed:=0
	var seaorders:=0
	var deviations:=0
	for dest in ports.size():
		var old:=flood(ports[dest],0)
		for mask in range(1,4):
			var current:=flood(ports[dest],mask)
			for point:Vector2i in entrances:
				var index:=point.x+W*point.y
				if current[index]<0:continue
				var path:=Chart.voyage(point,dest,mask)
				if old[index]==current[index]:
					check(path.is_empty(),["original coast",point,dest,mask])
				else:
					check(path.size()==current[index]+1 and path.front()==point and path.back()==Vector2i(Harbors.berth(dest)),
						["redirect",point,dest,mask,path.size()-1,current[index]])
					if old[index]<0:new_cells+=1
					for step in range(1,path.size()):
						var a:=path[step-1]
						var b:=path[step]
						var dx:=absi(b.x-a.x)
						var left:=current[b.y*W+b.x]
						if left!=current[index]-step or mini(dx,W-dx)+absi(b.y-a.y)!=1 or not seas[mask].is_water(b):
							check(false,["lock step",point,dest,mask,a,b,step])
							break
						redirected_steps+=1
				redirects+=1
			for src in ports.size():
				if src==dest:continue
				var gate:=Chart.passage(src,dest,mask)
				var from:=ports[src]
				var before:=old[from]
				var now:=current[from]
				check(gate==Chart.passage(dest,src,mask),["reverse",src,dest,mask])
				checked+=1
				if not gate:
					# A local shoreline widening could also shave a cell without
					# traversing a lock. Count separately from through voyages.
					if now<before:
						deviations+=1
						if deviations<8:print("LOCAL ",src," ",dest," ",mask," ",before," ",now)
					continue
				check((gate & mask) == gate and Chart.distance(src,dest,gate)==now and now<before,
					["distance",src,dest,mask,gate,before,now,Chart.distance(src,dest,gate)])
				changes[Vector2i(mask,gate)]=int(changes.get(Vector2i(mask,gate),0))+1
				# Other direction already checked, unchanged masks need one physical sweep.
				if src>dest or (mask==3 and gate!=3):continue
				var cells:=Chart.voyage(Vector2i(Harbors.berth(src)),dest,mask)
				check(cells.size()==now+1 and cells.front()==Vector2i(Harbors.berth(src)) and cells.back()==Vector2i(Harbors.berth(dest)),["endpoints",src,dest,mask])
				var previous:Vector2i=cells[0]
				var visited:=0
				for i in range(1,cells.size()):
					var point:=cells[i]
					var dx:=absi(point.x-previous.x)
					if mini(dx,W-dx)+absi(point.y-previous.y)!=1 or not seas[mask].is_water(point):
						check(false,["stuck",src,dest,mask,i,point])
						break
					if point==Vector2i(378,423):visited|=1
					if point==Vector2i(1824,600):visited|=2
					previous=point
				check(visited==gate,["lock crossing",src,dest,mask,visited,gate])
				sailed+=now
			for k in 257:
				var pos:=posmod(dest*317+mask*181+k*3571,N)
				if old[pos]<0 or old[pos]>=UNREACHED:continue
				var gate:=Chart._choice(Chart._shortcuts[pos],mask) if Chart._port==dest else -1
				if gate<0:
					Chart.voyage(Vector2i(pos%W,pos/W),dest,mask)
					gate=Chart._choice(Chart._shortcuts[pos],mask)
				if gate:
					var length:=Chart.voyage(Vector2i(pos%W,pos/W),dest,mask).size()-1
					check(length==current[pos] and length<old[pos],["at sea",pos,dest,mask,length,current[pos],old[pos]])
				seaorders+=1
		if dest%10==0:print("SURVEY ",dest," routes ",checked," cells ",sailed," errors ",errors," ms ",Time.get_ticks_msec()-start)
	print("ALL_LOCKS ",checked," routes, ",sailed," hull steps, ",seaorders," offshore starts, ",redirects," lock orders, ",new_cells," inside, ",redirected_steps," steps, ",changes," local changes ",deviations," errors ",errors)
	quit(1 if errors else 0)
