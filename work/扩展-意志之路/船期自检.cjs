const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict')
const read=name=>fs.readFileSync(path.join(__dirname,name),'utf8')
const db=JSON.parse(read('八国商会.json')),nodes={mode:{value:'twin'},cargo:{value:'split'},weather:{checked:false},day:{value:17}}
const document={getElementById:id=>nodes[id]??={}}
vm.runInNewContext(read('一季船期.html').split('<script>')[1].split('</script>')[0]+`
let count=0
for(const firm of registry){
 let members=db.officers.filter(p=>p.company===firm.id)
 assert.equal(firm.wage,members.reduce((n,p)=>n+p.wage,0))
 assert(members.some(p=>p.name===firm.skipper))
}
for(const mode of ['out','normal','twin'])for(const plan of ['split','bulk','large'])for(const storm of [true,false]){
 const x=simulate(mode,plan,storm)
 assert.equal(x.timeline.length,90)
 assert.equal(JSON.stringify(x),JSON.stringify(simulate(mode,plan,storm)))
 const seen=new Set()
 for(const f of [...x.firms,x.player]){
  let arrival=0,earned=0,cost=f===x.player?0:f.wage*3
  for(const t of f.legs){
   assert(t.day>=arrival);arrival=t.back
   assert(40+t.load.reduce((n,j)=>n+j.units,0)<=f.hold)
   assert(t.load.length<2||(f===x.player&&mode==='twin'))
   cost+=t.cost
   for(const j of t.load){
    assert(!seen.has(j.id));seen.add(j.id)
    assert.equal(j.assigned,f.name);assert.equal(j.port,t.to)
    assert(t.day>=j.issue&&t.day<=j.expires)
    assert.equal(j.delivered,t.due>90?0:t.due)
    if(j.delivered)earned+=j.fee
   }
  }
  assert.equal(earned,f.earn);assert.equal(cost,f.spend)
  if(f!==x.player)assert.equal(f.cash,3200+earned-cost)
 }
 assert.equal(seen.size,x.bills.filter(j=>j.assigned).length)
 assert.equal(x.player.earn-x.player.spend,mode==='out'?0:plan==='bulk'?810:plan==='large'?(mode==='twin'?810:0):mode==='twin'?1070:400)
 $('mode').value=mode;$('cargo').value=plan;$('weather').checked=storm;draw()
 $('start').onclick();$('next').onclick();$('end').onclick()
 assert.equal(+$('day').value,90)
 for(const id of ['brief','notes','closing','board'])assert(!/undefined|NaN/.test($(id).innerHTML))
 count++
}
$('reset').onclick();assert.equal(+$('day').value,17)
console.log(count,'cases, schedules, cash, cargo and screen data OK')
`,{assert,db,document,console})