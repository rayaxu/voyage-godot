extends SceneTree
# 在独立目录复制项目 market_rates.gd 以及 data/md_{market_rules,economy}.json 后 headless 运行。
# 每段 30 天，五个六日窗口。只在完整往返可盈利时开航。同一窗口先按队号依次结算。
const Rates = preload("res://market_rates.gd")
const ROUTES = [[0,1,16,42],[16,2,36,37],[94,99,17,32]]
var max_q = 20
var commerce = []
var groups = []
var used = {}
var tariffs = {}
var rates
func _init():
 for port in JSON.parse_string(FileAccess.get_file_as_string("res://data/md_economy.json")):
  commerce.append(int(port.commerce))
 groups = JSON.parse_string(FileAccess.get_file_as_string("res://data/md_market_rules.json")).groups
 var out = FileAccess.open("res://结果.csv",FileAccess.WRITE)
 out.store_line("capacity,route,mode,ships,days,median,low,high,median_trips")
 for size in [12,20,40,80]:
  max_q=size
  bench(out)
 out.close()
 quit()
func bench(out):
 for route in ROUTES:
  for mode in ["manual","old","pooled","half","charter"]:
   for fleet in ([1,2,4] if max_q==20 else [1]):
    var results=[]
    var counts=[]
    for seed_id in range(31):
     var trial = run_trial(route, mode, fleet, seed_id)
     results.append(trial[0])
     counts.append(trial[1])
    results.sort()
    counts.sort()
    var line = "%d,%s,%d,90,%d,%d,%d,%d"%[route[0],mode,fleet,results[15],results[0],results[30],counts[15]]
    if mode=="charter" or (max_q==20 and fleet==1): print(max_q,",",line)
    out.store_line(str(max_q)+","+line)

@warning_ignore("integer_division")
func trade(p,good,buy,q,mode):
 var c=int(commerce[p])
 var original=rates.price(p,good,buy,c,false)
 if original<=0: return null
 var limit=24+int(c/10)
 var key=p*10+int(groups[good])
 var u=int(used.get(key,0))
 var amount=original*q
 var price=original
 if mode!="manual":
  if u+q>limit: return null
  if mode=="old":
   var slip=int(1000*(u+q)/limit)
   price=int((price*(10000+slip)+9999)/10000) if buy else int(price*(10000-slip)/10000)
   amount=q*price
  else:
   # 以当前价对分段费率积分，金额余数按港组累计。实际汇总撮合必须合批，以免分单改变行情冲击。
   var numerator=int(tariffs.get(key,0))+original*q*(2*u+q+1)
   var charge=int(numerator/(20*limit))
   tariffs[key]=numerator%(20*limit)
   amount+=charge if buy else -charge
   price=int(amount/q)
  used[key]=u+q
 rates.record_trade(p,good,buy,q,price,c)
 return -amount if buy else amount

func run_trial(r,mode,n,seed_id):
 rates=Rates.new()
 rates.rng_state=1234567+seed_id*97
 var net=-3*80*n
 var trips=0
 for month in range(3):
  var gross=0
  used.clear()
  tariffs.clear()
  for slot in range(5):
   for ship in range(n):
    var snap=rates.save_state()
    var prev=used.duplicate()
    var rem=tariffs.duplicate()
    var revenue=0
    var q=max_q
    if mode!="manual":
     for p in [r[0],r[1]]:
      for good in [r[2],r[3]]:
       q=mini(q,24+int(commerce[p]/10)-int(used.get(p*10+int(groups[good]),0)))
    if q<=0:continue
    # 大单不划算时改试半舱或常规 20 箱；小单不补贴。
    var sizes=[q]
    if q>20:
     if q>40: sizes.append(int(q/2))
     sizes.append(20)
    for quantity in sizes:
     revenue=0
     var valid=true
     for leg in [[r[0],r[2],true],[r[1],r[2],false],[r[1],r[3],true],[r[0],r[3],false]]:
      var bill=trade(leg[0],leg[1],leg[2],quantity,mode)
      if bill==null:
       valid=false
       break
      revenue+=bill
     if valid and revenue>168:
      trips+=1
      gross+=revenue-168
      break
     rates.restore(snap)
     used=prev.duplicate()
     tariffs=rem.duplicate()
  if mode=="charter":
   net+=mini(gross,160)+int(maxi(gross-160,0)/2)
  elif mode=="half":
   net+=int(gross/2)
  else:
   net+=gross
  rates.settle_month()
 return [net,trips]
