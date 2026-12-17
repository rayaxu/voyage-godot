const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),vm=require('node:vm')
const read=n=>fs.readFileSync(path.join(__dirname,n),'utf8')
const nodes={mode:{value:'1'},nation:{value:'',innerHTML:''},day:{value:4}}
const document={getElementById:id=>nodes[id]??={}}
const generated=process.argv[2]?JSON.parse(fs.readFileSync(process.argv[2],'utf8')):null
vm.runInNewContext(read('八国船期.html').split('<script>')[1].split('</script>')[0]+`
assert.equal(data.length,4)
if(generated)assert.ok(JSON.stringify(data)===JSON.stringify(generated),'replay differs from engine output')
for(let k=0;k<4;k++){
 const m=data[k]
 assert.equal(m.days.length,90)
 assert.equal(m.ships.length,40)
 assert.equal(m.rows.length,20)
 assert.equal(m.total,m.rows.reduce((sum,r)=>sum+r[3],0))
 assert.equal(m.profit,m.rows.reduce((sum,r)=>sum+r[7],0))
 $('mode').value=k
 for(const row of m.rows){
   $('nation').value=row[1];company=row[0];draw()
   for(const t of [1,4,30,60,90]){
     $('day').value=t;show()
     assert.equal($('name').textContent,row[2]+'商会')
     for(const part of ['ships','rows','log','totals'])assert(!/undefined|NaN/.test($(part).innerHTML))
   }
 }
}
console.log("BOARD_OK 4 scenarios / 20 firms / 5 dates")
`,{document,assert,console,generated})
