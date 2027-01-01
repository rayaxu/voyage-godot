extends RefCounted
# Only numeric edits in a compiled catalogue may cross the save/pack boundary.
const Book = preload("res://data/rule_fields.json")
const DIRECTORY := "user://VoyageRules"
const FORMAT := "voyage-rules-1"
static var active := {}
static var chosen := {}
static var fields := {}
static var warnings := ""
static var sources := {}
static var quotes := {}
static var loaded := false

static func integer(key:String, fallback:int) -> int:
	return int(active.get(key,fallback))

static func catalog() -> Dictionary:
	if fields.is_empty():
		for tab in Book.data:
			for obj in Book.data[tab]:
				for f in obj[4]:
					fields[tab+"/"+obj[0]+"/"+f[0]]=f
	return fields

static func validate(values:Variant) -> String:
	if not values is Dictionary:return "参数格式不正确"
	if values.is_empty():return ""
	var index:=catalog()
	if values.size()>index.size():return "超出登记项目数"
	for k in values:
		if not index.has(k):return "未登记的项目 "+str(k).left(46)
		var f:Array=index[k]
		var v:Variant=values[k]
		if not (v is int or v is float) or not is_finite(v) or v!=int(v) or v<f[4] or v>f[5]:
			return f[1]+" 允许 %d 至 %d 的整数"%[f[4],f[5]]
	var occupied:={}
	for group in Book.data["商会"]:
		if group[0]!="headports":continue
		for row in group[4]:
			var port:=int(values.get("商会/headports/"+row[0],row[2]))
			var allowed:=false
			for opt in row[7]:
				if int(opt[0])==port:
					allowed=true
					break
			if not allowed:return row[1]+" 无法从这座港口开航"
			if occupied.has(port):return occupied[port]+" 与 "+row[1]+" 共用本港"
			occupied[port]=row[1]
	for o in Book.data["舰船"]:
		var p:String="舰船/"+o[0]+"/"
		var prof:={}
		for f in o[4]:prof[f[0]]=int(values.get(p+f[0],f[2]))
		if prof.get("minimum_crew",prof.get("min_crew",0))>prof.crew:return o[1]+" 最少水手超过上限"
	return ""

static func decode(path:String) -> Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>2097152:return {"error":"无法打开或超过 2 MB"}
	var data:Variant=JSON.parse_string(file.get_as_text())
	if not data is Dictionary:return {"error":"文件不是航海典册"}
	if data.get("format")==FORMAT:
		var err:=validate(data.get("changes"))
		if not err.is_empty():return {"error":err}
		for k in data.changes:data.changes[k]=int(data.changes[k])
		return {"values":data.changes}
	if data.get("format")=="voyage-preview-only-1" and data.get("changes") is Array:
		var result:={}
		for item in data.changes:
			if not item is Dictionary or not item.get("key") is String or result.has(item.key):return {"error":"草稿行错误或重复"}
			if not catalog().has(item.key) or catalog()[item.key][2]!=item.get("base") or item.key.begins_with("物价/"):return {"error":"基准已改变，请核对 "+item.key}
			result[item.key]=item.get("new_value")
		var message:=validate(result)
		if message=="":
			for k in result:result[k]=int(result[k])
		return {"error":message} if message!="" else {"values":result}
	return {"error":"不支持的规则包版本"}

static func store(path:String,values:Dictionary) -> String:
	var err:=validate(values)
	if err!="":return err
	if DirAccess.make_dir_recursive_absolute(DIRECTORY)!=OK:return "无法建立规则目录"
	var tmp:=path+".writing"
	var file:=FileAccess.open(tmp,FileAccess.WRITE)
	if file==null:return "无法写入"
	file.store_string(JSON.stringify({"format":FORMAT,"changes":values},"\t",true))
	file.flush()
	file.close()
	var checked:=decode(tmp)
	if checked.has("error"):return checked.error
	if JSON.stringify(checked.values)!=JSON.stringify(values):return "写入校验失败"
	if DirAccess.rename_absolute(tmp,path)!=OK:return "无法保存规则包"
	return ""

static func select(values:Dictionary) -> String:
	var err:=store(DIRECTORY+"/active.json",values)
	if err!="":return err
	chosen=values.duplicate()
	loaded=true
	warnings=""
	apply_values(chosen)
	return ""

static func begin() -> void:
	if not loaded:
		loaded=true
		var path:=DIRECTORY+"/active.json"
		if FileAccess.file_exists(path):
			var file:=decode(path)
			if file.has("values"):chosen=file.values
			else:warnings="配置未启用　"+file.error
	apply_values(chosen)

static func apply_values(values:Variant) -> bool:
	if not values is Dictionary:return false
	if active==values:return true
	if validate(values)!="":return false
	if sources.is_empty():
		sources={
			"md_economy":preload("res://data/md_economy.json"),
			"overseas":preload("res://data/overseas.json"),
			"regional_hulls":preload("res://data/regional_hulls.json"),
			"native_shipyard":preload("res://data/native_shipyard.json"),
			"merchant_companies":preload("res://data/merchant_companies.json"),
			"native_outfitter":preload("res://data/native_outfitter.json"),
			"recruit_candidates":preload("res://data/recruit_candidates.json")}
	var touched:=active.duplicate()
	touched.merge(values,true)
	var ships:={}
	var rebuild:=false
	var market:=false
	quotes.clear()
	for k in touched:
		var f:Array=fields[k]
		var path:Array=f[6]
		if path.is_empty():continue
		if path[0]=="market":
			market=true
			if values.has(k):
				var key:=int(path[1])*256+int(path[3])*2+int(path[2]=="buy")
				quotes[key]=int(values[k])
			continue
		var dest:Variant=sources[path[0]].data
		for n in range(1,path.size()-1):dest=dest[path[n] if path[n] is String else int(path[n])]
		var field:Variant=path[-1] if path[-1] is String else int(path[-1])
		dest[field]=int(values.get(k,f[2]))
		if k.begins_with("舰船/"):
			rebuild=true
			if field in ["crew","hold","guns"]:
				ships[dest.id]=dest
		if path[0]=="overseas":market=true
	active=values.duplicate()
	if rebuild:
		for h in ships.values():
			var change:=int(h.hold+h.crew+h.guns-h.volume)
			h.volume+=change
			if h.has("gross_volume"):h.gross_volume+=change
			if h.has("base_volume"):h.base_volume+=change
		var regional=load("res://regional_ships.gd")
		regional.entries=regional._index()
		var yard=load("res://shipyard.gd")
		yard._native=sources.native_shipyard.data
		yard._campaign_models=yard._read_campaign_models()
	if market:
		var registry=load("res://overseas_registry.gd")
		registry.rules.data=registry._rules().data
		registry.markets.data=registry._markets().data
		for key in quotes:
			var p:=int(key)>>8
			var g:=(int(key)>>1)&127
			var buying:=bool(int(key)&1)
			var row:Dictionary=registry.markets.data.ports[p]
			row["buy" if buying else "sell"][g]=floori(quotes[key]*1.2) if buying else quotes[key]
	return true
