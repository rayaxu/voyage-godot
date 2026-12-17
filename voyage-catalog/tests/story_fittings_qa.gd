extends SceneTree
## These are the story hulls used in work/md-diff/jp_chart_regression.gd.
## Fixtures cover the shipyard menu, its server-side quote and the profile
## sent to battle. The continuous tests check the natural acquisitions.
const Game=preload("res://joao_opening.gd")
var failures:=0
var checks:=0

func verify(ok:bool,tag:String):
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",tag)

func _initialize():
	for type in ["bacchus","rebellion"]:
		var g=Game.new()
		g.location="square"
		g.seville_tick=16
		g._commissioned=true
		g._ship=true
		g._enrico=true
		g._visited_mother=true
		g._tavern_gift=true
		g._sailors=120
		g.balance=80000
		verify(g.configure_campaign_flagship(type),type+" setup")
		verify(g.act("yard"),type+" enter")
		var qty=g._flagship_guns()
		var row=g.fleet_yard_roster()[0]
		var current=g._shipyard_refits(row,{})[1].current
		verify(row.installed_gun_kind=="culverin" and current=="culverin",type+" menu "+str(current))
		verify(g.campaign_flagship_profile().gun_kind==current,type+" battle")
		var load_before=g._sailing_load_percent(0,{"berth_capacity":550})
		var before=g.balance
		verify(g.fleet_yard_quote("flagship","arm",qty,0,"culverin").is_empty(),type+" duplicate quote")
		verify(not g.fleet_yard_service("flagship","arm",qty,0,"culverin") and g.balance==before,type+" duplicate charge")
		verify(g._sailing_load_percent(0,{"berth_capacity":550})==load_before,type+" unchanged load")
		verify(g.fleet_yard_service("flagship","arm",qty,0,"cannon"),type+" refit")
		var fitted=g.fleet_yard_roster()[0]
		verify(fitted.installed_gun_kind=="cannon" and g.campaign_flagship_profile().gun_kind=="cannon",type+" override")
		verify(g.balance==before-qty*Game.FleetYard.CANNONS.cannon.price,type+" once")
		verify(g._sailing_load_percent(0,{"berth_capacity":550})!=load_before,type+" updated load")
		verify(not g.fleet_yard_service("flagship","arm",qty,0,"cannon"),type+" duplicate refit")
	print("STORY_FITTINGS ",checks," checks ",failures," failures")
	quit(1 if failures else 0)
