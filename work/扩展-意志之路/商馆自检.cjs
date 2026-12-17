const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict')
const page=fs.readFileSync(path.join(__dirname,'马德拉商馆.html'),'utf8')
const els={},tag=()=>({children:[],append(x){this.children.push(x)},replaceChildren(){this.children=[]},click(){if(!this.disabled)this.onclick()}})
const document={getElementById(id){return els[id]??=tag()},createElement:tag,addEventListener(k,fn){this[k]=fn}}
vm.runInNewContext(page.split('<script>')[1].split('</script>')[0]+`
const options=['build','sail',1,2,3,'skip'],tally=[0,0,0,0],ships=[0,0,0],noSeat=[0,0,0]
let n=0,max=0,wins=[0,0,0,0]
for(const demand of [0,2,3])for(const a of options)for(const b of options)for(const c of options){
 const plan=[a,b,c]
 if(plan.filter(x=>x==='build').length>1)continue
 const s=plan.reduce(month,fresh(demand))
 assert.equal(s.phase,'offer')
 assert.equal(month(s,'sail'),s)
 assert.ok(s.cash.every(x=>x>=0))
 assert.ok(Math.abs(names.reduce((acc,_,i)=>acc+pct(s,i),0)-100)<1e-8)
 tally[s.chief]++;if(!s.chief)wins[demand]++
 const peace=respond(s,0,'pass')
 for(let i=0;i<3;i++)if(license(peace,i)){ships[i]++;if(s.chief!==0)noSeat[i]++}
 for(const [j,side] of [[0,'war'],[1,'war'],[2,'war'],[1,'aid'],[0,'pass']]){
  const end=respond(s,j,side)
  assert.equal(end.phase,'end')
  assert.equal(end.war.score,side==='pass'?0:pts[j][0])
  assert.equal(respond(end,j,side),end)
  assert.deepEqual(end.p,s.p)
  assert.equal(end.chief,s.chief)
  paint(end)
  max=Math.max(max,builds.filter((_,i)=>license(end,i)).length)
  n++
 }
}
assert.ok(noSeat.every(x=>x>0))
assert.equal(n,3000)
assert.ok(tally.every(x=>x>0))
const idle=Array(3).fill('skip').reduce(month,fresh())
assert.equal(idle.p[0],19)
assert.ok(idle.p.slice(1).every((x,i)=>x>fresh().p[i+1]))
assert.ok(!license(idle,0))
const once=month(fresh(),'build')
assert.equal(month(once,'build'),once)
paint(state)
for(const key of ['1','4','2','5']) document.keydown({key})
assert.equal(state.war.side,'pass')
assert.ok(license(state,1))
assert.equal(state.chief,0)
document.keydown({key:'r'})
assert.equal(state.t,0)
for(const d of [0,2,3]){
 assert.ok(wins[d]>0)
 assert.equal(Array(3).fill('skip').reduce(month,fresh(d)).chief,d||1)
}
assert.ok(max<=3)
assert.ok(![0,2,3].some(d=>[0,1,2].some(i=>license(['build','skip','skip'].reduce(month,fresh(d)),i))))
console.log({wins,quarterPlans:n/5,paths:n,tally,ships,noSeat,max,idle:idle.p})
`,{assert,document,console})
