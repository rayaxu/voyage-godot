extends SceneTree
## Build the visual distance-to-land field from the same 2160 x 1080 grid
## as the navigator. No map tiles or gameplay data are modified. Longitude
## wraps in the horizontal pass only. Stored as unsigned bytes, 1/32 cell
## near shore and 1/4 cell past the fourth cell.
const Terrain=preload("res://lisbon_terrain.gd")
const W=2160
const H=1080
const N=W*H
const FAR=99999
func _initialize():run.call_deferred()
func bake(chart:PackedByteArray)->PackedByteArray:
	var along:=PackedInt32Array()
	along.resize(N)
	assert(chart.size()==3*N)
	for row in H:
		var a=row*W
		var last=-FAR
		for x in range(W-1,maxi(-1,W-38),-1):
			if chart[(a+x)*3]>=128:
				last=x-W
				break
		for x in W:
			if chart[(a+x)*3]>=128:last=x
			along[a+x]=mini(37,x-last)
		last=FAR
		for x in 38:
			if chart[(a+x)*3]>=128:
				last=W+x
				break
		for x in range(W-1,-1,-1):
			var i=a+x
			if chart[i*3]>=128:last=x
			var h=mini(along[i],last-x)
			along[i]=h*h
	# Lower envelope of parabolas for the second coordinate.
	var idx:=PackedInt32Array()
	var knots:=PackedFloat64Array()
	idx.resize(H)
	knots.resize(H+1)
	var table=PackedByteArray()
	table.resize(N)
	var codes=PackedByteArray()
	codes.resize(1369+1)
	for r in codes.size():
		var d=sqrt(float(r))
		codes[r]=clampi(roundi(d*32. if d<=4. else 128.+4.*(d-4.)),0,255)
	for x in W:
		var k:=0
		idx[0]=0
		knots[0]=-INF
		knots[1]=INF
		for y in range(1,H):
			var z:=idx[k]
			var b=along[y*W+x]+y*y
			var pos:float=float(b-along[z*W+x]-z*z)/(2.*(y-z))
			while pos<=knots[k]:
				k-=1
				z=idx[k]
				pos=float(b-along[z*W+x]-z*z)/(2.*(y-z))
			k+=1
			idx[k]=y
			knots[k]=pos
			knots[k+1]=INF
		k=0
		for y in H:
			while knots[k+1]<y:k+=1
			var z=idx[k]
			table[y*W+x]=codes[mini(1369,along[z*W+x]+(y-z)*(y-z))]
	return table
func run():
	var terrain=Terrain.new()
	var original=terrain._chart_indices.duplicate()
	for mask in 4:
		terrain.sync_canals(mask)
		var field=bake(terrain._chart_indices)
		var land=0
		for i in N:
			if (field[i]==0)!=(terrain._chart_indices[i*3]>=128):
				push_error("land mismatch %s "%str(i))
				quit(1)
				return
			if field[i]==0:land+=1
		var f=FileAccess.open("res://hd/media/hydro_range_%s.bin"%mask,FileAccess.WRITE)
		if not f:push_error("cannot save");quit(1);return
		f.store_buffer(field)
		f.close()
		print("RANGE ",mask," cells ",field.size()," islands ",land)
	terrain.sync_canals(0)
	if terrain._chart_indices!=original:quit(1);return
	print("RANGE ASSERTIONS ",N*4," FAIL 0")
	quit(0)