extends SceneTree
const AI=preload("res://uw2_core/fleet_ai.gd")
const State=preload("res://uw2_core/world_state.gd")
const Catalog=preload("res://uw2_core/catalog.gd")
const Route=preload("res://fleet_route.gd")
const Yard=preload("res://shipyard.gd")
const CourtModel=preload("res://court.gd")
const Markets=preload("res://market_rates.gd")
const SAMPLES=[0,1,2,16,29,42,44,69,85,92,86,94,98,99,122]
const LANES=[[94,99],[99,98],[95,94],[98,94],[95,86],[99,96],[85,92],[81,85],[82,92],[44,48],[49,44],[44,50],[122,120],[122,51]]
func relay(start,target):
 var berth=AI._berth(start)
 var f={"position":[berth.x,berth.y]}
 if not AI._set_course(f,target):return []
 var track=[]
 for node in f.route: track.append(Vector2(Route.node_cell(node)))
 track.append(Vector2(AI._berth(target)))
 return track

func coastal():
 var tours=[]
 for pair in LANES:
  var a=relay(pair[0],pair[1])
  var b=relay(pair[1],pair[0])
  if a.is_empty() or b.is_empty():
   print("closed ",pair);continue
  var empty=[]
  empty.resize(9)
  tours.append(a+empty+b+empty)
  print(pair," ",a.size(),"/",b.size())
 return tours
func _init():
 var tours=coastal()
 var plus={}
 var more=0
 for p in SAMPLES:plus[p]=0
 var metrics={}
 var sums=0
 var n=0
 for p in SAMPLES: metrics[p]=[0,0,0]
 for scenario in 6:
  var w=State.new()
  w.seed_streams(1001+scenario)
  AI.initialize(w)
  if scenario==0: print("slots ",w.ai_fleets.size()," commanders ",Catalog.COMMANDERS.data.size())
  var rng = RandomNumberGenerator.new()
  rng.seed=9000+scenario
  var offsets=[]
  for lane in tours: offsets.append(rng.randi_range(0,lane.size()-1))
  for day in range(1,181):
   w.elapsed_days=day
   AI.advance_day(w)
   n+=1
   for p in SAMPLES: metrics[p][2]=0
   for fleet in w.ai_fleets.values():
    if not fleet.encounterable:continue
    sums+=1
    for p in SAMPLES:
     if AI._delta(Vector2(AI._berth(p)), Vector2(fleet.position[0],fleet.position[1])).length()<=48.0:
      metrics[p][2]+=1
   for p in SAMPLES:
    metrics[p][0]+=metrics[p][2]
    metrics[p][1]+=int(metrics[p][2]>0)
   for i in tours.size():
    var loc=tours[i][(day+offsets[i])%tours[i].size()]
    if loc==null:continue
    more+=1
    for p in SAMPLES:
     if AI._delta(Vector2(AI._berth(p)),loc).length()<=48:metrics[p][2]+=1
   for p in SAMPLES:
    if metrics[p][2]: plus[p]+=1
 print("added ",tours.size()," mean ",float(more)/n)
 print("days ",n," samples ",sums," mean sea ",float(sums)/n)
 for p in SAMPLES:print(p," ",Catalog.PORTS.data[p].name," ",metrics[p][0]," ",metrics[p][1]," ",snappedf(metrics[p][1]*100.0/n,0.1),"% -> ",plus[p]," ",snappedf(plus[p]*100.0/n,0.1),"%")
 var m=Markets.new()
 for p in [0,2,16,94,99]:
  var c=int(Catalog.ECONOMY.data[p].commerce)
  var i=int(Catalog.ECONOMY.data[p].industry)
  var good=int([16,37,36,17,32][[0,2,16,94,99].find(p)])
  var types=Yard.campaign_models(p,i)
  print(p," tax ",m.price(p,good,true,c,false)," / ",m.price(p,good,true,c,true)," industry ",i," models ",types)
  if not types.is_empty():
   var q=Yard.campaign_quote(p,types[-1],i)
   print(types[-1]," ",q.get("price",0)," ",q.days)
 print("permits: ",CourtModel.tax_permit_cost(0,0,0)," ",CourtModel.tax_permit_cost(0,1,0))
 quit()
