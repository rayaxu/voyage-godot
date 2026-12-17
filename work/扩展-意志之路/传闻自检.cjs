const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path')
const nodes={}
function widget(){return {value:'',items:[],replaceChildren(){this.items=[]},append(item){this.items.push(item)},prepend(item){this.items.unshift(item)}}}
const document={getElementById(id){return nodes[id]??=widget()},createElement:widget}
function Option(label,value){return {label,value}}
function run(name,code){
 const body=fs.readFileSync(path.join(__dirname,name+'.html'),'utf8').split('<script>')[1].split('</script>')[0]
 vm.runInNewContext(body+code,{document,Option,console,assert})
}
run('海上传闻',`
let paths=0, stages=new Set()
for(const event of pool){
 loadCase(event.id);choose(-1);assert.equal($('result').textContent,event.pass);paths++
 stages.add(event.title)
 for(let a=0;a<2;a++){
  show();$('actions').items[a].onclick()
  assert.equal($('result').textContent,event.options[a].result)
  if(!event.days){paths++;continue}
  $('actions').items[0].onclick()
  assert.equal($('title').textContent,event.follow[a].title)
  stages.add(event.follow[a].title)
  for(let b=0;b<2;b++){
   show(a);$('actions').items[b].onclick()
   assert.equal($('result').textContent,event.follow[a].options[b].result)
   paths++
  }
 }
}
assert.equal(paths,64);assert.equal(stages.size,32)
for(const region of ['',...new Set(pool.map(x=>x.area))]){
 $('area').value=region;changeArea()
 const found=new Set([e.id])
 for(let i=1;i<list().length;i++){draw();found.add(e.id);assert.ok(!region||e.area===region)}
 assert.equal(found.size,list().length)
}
console.log(paths,'paths;',stages.size,'scenes; draw and filters OK')
`)
for(const [k,v] of Object.entries({balance:'5000000',type:'32000,42',days:'30',right:'0'})) document.getElementById(k).value=v
run('自治港议事厅',`
 for(let i=0;i<2;i++){$('right').value=i;update();assert.ok($('value').textContent.length>25)}
 console.log('privileges OK')
 function $(id){return document.getElementById(id)}
`)
