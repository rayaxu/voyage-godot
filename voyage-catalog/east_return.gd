extends RefCounted
## The Lisbon contract is choice 9. Keep the ally profiles out of the permanent fleet.
var partner: int

func _init(choice:int)->void:
	partner=choice

func second()->String:
	return "燕子号" if partner==0 else "圣玛尔塔号"

func allies()->Array:
	return [{"id":"east-heron","name":"信风号","type":"caravel","cell":[12,14],"hull":74,"crew":55,"movement":3},
		{"id":"east-consort","name":second(),"type":"caravel" if partner==0 else "carrack",
		"cell":[18,13],"hull":62 if partner==0 else 97,"crew":50 if partner==0 else 84,"movement":3 if partner==0 else 2}]

func log_line(step:int)->String:
	if step==10:return "与信风号、%s约定在马六甲船厂会合。"%second()
	return "马六甲一战，椎名宗景身亡。信风号、%s已履约。"%second()
