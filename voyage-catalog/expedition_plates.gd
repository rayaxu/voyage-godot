extends RefCounted
## Original 32-pixel plates. Use nearest filtering and keep one palette
## per plate. The Amazon bore uses the existing river finding's picture.
const ART = preload("res://data/expedition_plates.json")
const TITLES := {300:"建筑",301:"珍禽",302:"建筑"}
const RECORDS := {"baoen_pagoda":300, "watertight_bulkheads":301, "houzhu_settlement":301,
	"luoyang_bridge":302, "haoge":302, "pororoca":303, "amazon_riverbank":303}
static var cache := {}

static func icon(site:int)->Texture2D:
	if site==303:
		if not cache.has(site):
			var same=AtlasTexture.new()
			same.atlas=preload("res://art/discoveries/177.png")
			same.region=Rect2(Vector2.ZERO,same.atlas.get_size())
			same.filter_clip=true
			same.set_meta("hd_subject","discoveries/303")
			cache[site]=same
		return cache[site]
	if not ART.data.has(str(site)):return null
	if not cache.has(site):
		var entry:Dictionary=ART.data[str(site)]
		var inks:={}
		for color in entry.palette:inks[color]=Color.from_string(entry.palette[color],Color.BLACK)
		var plate:=Image.create(32,32,false,Image.FORMAT_RGB8)
		for y in 32:
			var ink:String=entry.rows[y]
			for x in 32:plate.set_pixel(x,y,inks[ink[x]])
		cache[site]=ImageTexture.create_from_image(plate)
		cache[site].set_meta("hd_subject","discoveries/"+str(site))
	return cache[site]
