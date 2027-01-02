extends RefCounted
const Art=preload("res://hd/bank.gd")
const Assets=preload("res://hd/artbook.json")
const Emblems=preload("res://hd/ledger_emblems.gd")

static func sample(k:String):
	var idx=Assets.data
	var id=idx.alias.get(k,k)
	if Emblems.MARKS.has(id): return Emblems.sample(id)
	if Art.on and Art.paint_finds and id.begins_with("discoveries/"):
		var sheet=Art.journal(id)
		if sheet!=null:return sheet
	if not idx.models.has(id):return null
	var pair=idx.models[id]
	return Art.atlas(pair[0],pair[1],idx.page[pair[0]])

static func printed(k:String,alternate:Texture2D):
	if Art.on:
		var plate=sample(k)
		if plate!=null:return plate
	return alternate

static func sight(id:int):
	if id==303 and not Assets.data.models.has("discoveries/303"):id=177
	return sample("discoveries/"+str(id))
