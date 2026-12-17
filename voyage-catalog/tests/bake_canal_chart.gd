extends SceneTree
## Offline nautical survey. Run with --headless --script res://tests/bake_canal_chart.gd
## after changing the hull mask, berth positions or navigable cuts.
const Terrain = preload("res://lisbon_terrain.gd")
const Harbors = preload("res://md_harbors.gd")
const W = Terrain.WORLD.x
const H = Terrain.WORLD.y
const N = W*H
const UNREACHED = 100000
const SUEZ = 423*W+378
const PANAMA = 600*W+1824
const DIRECTIONS = [-W, 1, W, -1]
var reached:=0
var queue:=PackedInt32Array()
var blocked:=PackedInt32Array()
var ports:=PackedInt32Array()

func base_chart()->PackedInt32Array:
	var terrain:=Terrain.new()
	var costs:=PackedInt32Array()
	costs.resize(N)
	for y in H:
		for x in W:
			if terrain.is_water(Vector2i(x,y)):
				costs[y*W+x]=UNREACHED
			else:
				costs[y*W+x]=-1
	return costs

func flood(start:int, mask:int)->PackedInt32Array:
	var costs:=blocked.duplicate()
	if mask:
		var terrain:=Terrain.new()
		terrain.sync_canals(mask)
		for cut:Vector2i in Terrain.CanalProjects.water_cells(mask):
			for offset:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.UP,Vector2i(-1,-1)]:
				var cell:=cut+offset
				if terrain.is_water(cell):costs[cell.x+W*cell.y]=UNREACHED
	assert(costs[start]==UNREACHED,str(start))
	costs[start]=0
	queue[0]=start
	var head:=0
	var tail:=1
	while head<tail:
		var p:=queue[head]
		head+=1
		var d:=costs[p]+1
		var x:=p%W
		var left:=p-1 if x>0 else p+W-1
		var right:=p+1 if x<W-1 else p-W+1
		if costs[left]==UNREACHED:
			costs[left]=d
			queue[tail]=left
			tail+=1
		if costs[right]==UNREACHED:
			costs[right]=d
			queue[tail]=right
			tail+=1
		if p>=W and costs[p-W]==UNREACHED:
			costs[p-W]=d
			queue[tail]=p-W
			tail+=1
		if p<N-W and costs[p+W]==UNREACHED:
			costs[p+W]=d
			queue[tail]=p+W
			tail+=1
	reached=tail
	return costs

func encode(raw:PackedByteArray)->String:
	return Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD))

func downhill(costs:PackedInt32Array)->PackedByteArray:
	# The flood queue is in order of increasing distance to the gate.
	# Among shortest paths keep the options with the fewest course changes.
	var field:=PackedByteArray()
	field.resize(N)
	var turns:=PackedInt32Array()
	turns.resize(N)
	for row in reached:
		var p:=queue[row]
		var d:=costs[p]
		if d<1:continue
		var best:=UNREACHED
		for i in 4:
			var q:int=p+DIRECTIONS[i]
			if i==1 and q%W==0:q-=W
			if i==3 and p%W==0:q+=W
			if q<0 or q>=N or costs[q]!=d-1:continue
			var bends:=turns[q]+int(d>1 and not (field[q]&(1<<i)))
			if bends<best:
				best=bends
				field[p]=0
			if bends==best:field[p]|=1<<i
		turns[p]=best
	return field

# A new order issued inside a lock can begin on either lip of its
# entrance, where retracing a single centreline can cause a U-turn.
# Save just these short lists of starting cells, grouped per destination.
func lock_cells()->Array[int]:
	var cells:Array[int]=[]
	var sea:=Terrain.new()
	sea.sync_canals(3)
	for cut:Vector2i in Terrain.CanalProjects.water_cells(3):
		for offset in [Vector2i.ZERO,Vector2i.UP,Vector2i.LEFT,Vector2i(-1,-1)]:
			var at:Vector2i=cut+offset
			var idx:=at.y*W+at.x
			if blocked[idx]<0 and sea.is_water(at) and not cells.has(idx):cells.append(idx)
	cells.sort()
	return cells

func from_lock(dest:int,cells:Array[int])->Array:
	var headings:={}
	for mask in range(1,4):
		var costs:=flood(dest,mask)
		for origin in cells:
			if costs[origin]<0:continue
			assert(costs[origin]<UNREACHED)
			var at:=origin
			var dir:=0
			var course:=PackedByteArray()
			while at!=dest:
				var len_before:=course.size()
				for i in 4:
					var next:int=at+DIRECTIONS[dir]
					if dir==1 and next%W==0:next-=W
					if dir==3 and at%W==0:next+=W
					if next>=0 and next<N and costs[next]==costs[at]-1:
						course.append(48+dir)
						at=next
						break
					dir=(dir+1)%4
				assert(course.size()>len_before)
			headings[str(mask*N+origin)]=course.get_string_from_ascii()
	var bytes:=JSON.stringify(headings).to_utf8_buffer()
	return [bytes.size(),encode(bytes)]

func _initialize():
	var started:=Time.get_ticks_msec()
	queue.resize(N)
	blocked=base_chart()
	for port in Harbors.HARBORS.data:
		assert(ports.size()==int(port.id))
		ports.append(int(port.berth[0])+int(port.berth[1])*W)
	var cells:=lock_cells()
	var suez:=flood(SUEZ,1)
	var suez_flow:=encode(downhill(suez))
	var panama:=flood(PANAMA,2)
	var panama_flow:=encode(downhill(panama))
	var both:=flood(PANAMA,3)
	var between:=both[SUEZ]
	var data:={"ports":Array(ports),"suez":suez_flow,"panama":panama_flow,
		"from_suez":SUEZ,"from_panama":PANAMA,"between":between,
		"s":[],"p":[],"shortcuts":[],"pairs":[],"locks":[], "cells":Array(cells)}
	var through:=PackedInt32Array([SUEZ])
	var flow:=downhill(both)
	var at:=SUEZ
	var heading:=0
	while at!=PANAMA:
		assert(flow[at]!=0)
		while not (flow[at] & (1<<heading)):heading=(heading+1)%4
		at+=DIRECTIONS[heading]
		if heading==1 and at%W==0:at-=W
		if heading==3 and (at+1)%W==0:at+=W
		through.append(at)
	data.connector=Array(through)
	print("GATE DISTANCE ",between," at ",Time.get_ticks_msec()-started)
	var results:={}
	for port in ports.size():
		var dest:=ports[port]
		data.locks.append(from_lock(dest,cells))
		var closed:=flood(dest,0)
		var a:=suez[dest]
		var b:=panama[dest]
		data.s.append(a)
		data.p.append(b)
		var flags:=PackedByteArray()
		flags.resize(N)
		for i in N:
			var direct:=closed[i]
			if direct<0:continue
			var first:=suez[i]+a
			var second:=panama[i]+b
			var best:=mini(first,second)
			var combo1:=suez[i]+between+b
			var combo2:=panama[i]+between+a
			# Available with one lock; preference when both are open.
			var code:=int(first<direct) | (int(second<direct)<<1)
			if mini(combo1,combo2)<mini(best,direct):
				code|=8 if combo1<combo2 else 16
			elif code==3 and second<first:
				code|=4
			flags[i]=code
		data.shortcuts.append(encode(flags))
		var row:=[]
		for j in ports:
			var k:=flags[j]
			results[k]=int(results.get(k,0))+1
			row.append(k)
		data.pairs.append(row)
		if port%10==0:print("BAKED ",port," ms ",Time.get_ticks_msec()-started," bytes ",data.shortcuts[-1].length())
	var output:=FileAccess.open("res://data/canal_chart.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(data))
	output.close()
	print("SURVEY_OK ",results," ms ",Time.get_ticks_msec()-started)
	quit()
