import {overflow} from './wall-queue.mjs'
import {contains,density,activity,visitorTarget,crossings,pace,hallFloors,openAisles} from './hall-density.mjs'
import {chromium} from 'playwright'
import assert from 'node:assert/strict'
import {readCounts,floorPlan,admission,halls,demand,closing,popularity} from './comiket.mjs'
import {mkdirSync,readFileSync} from 'node:fs'
import {gunzipSync} from 'node:zlib'
mkdirSync('raw',{recursive:true})
for(const day of [1,2,3]){
 const plans=halls.map(h=>floorPlan(day,h))
 assert.equal(plans.reduce((n,p)=>n+p.booths.length,0),[0,5601,5549,5513][day])
 for(const {booths} of plans)assert.equal(new Set(booths.map(b=>b.block+b.n)).size,booths.length)
 for(const {booths} of plans)for(const [i,a] of booths.entries())for(const b of booths.slice(i+1)){
  const x=(a.dx?.225:.9)+(b.dx?.225:.9),z=(a.dx?.9:.225)+(b.dx?.9:.225)
  assert.ok(Math.abs(a.x-b.x)>x-.01||Math.abs(a.z-b.z)>z-.01,a.block+a.n+' overlaps '+b.block+b.n)
 }
}
assert.equal(admission('pm',580,'east').east,false)
assert.equal(admission('early',720,'east').east,false)
assert.equal(admission('am',570,'east').east,true)
assert.equal(admission('am',570,'east').entry,712)
assert.equal(admission('am',570,'west').entry,695)
assert.equal(admission('am',530,'east','summer',120000).move,685)
assert.equal(admission('am',530,'east','summer',120000).entry,701)
assert.equal(admission('am',530,'east','summer',130000).entry,704)
assert.ok(admission('am',500,'east','winter',150000,1.15).entry>admission('am',500,'east','winter',150000,.85).entry)
assert.equal(pace(5.5,0),5.5)
assert.ok(pace(5.5,5)<pace(5.5,1))
assert.ok(pace(5.5,5)<1&&pace(5.5,20)>0)
assert.ok(Math.abs(pace(16,4)-pace(5.5,4))<1e-10)
const busyFactor=27/20.5
for(const [hall,rate] of Object.entries({E123:2.05,E7:2,S12:1.4,W12:60/31})){
 assert.ok(Math.abs(density(hall,735,130000)-rate*busyFactor)<1e-8)
}
const world=JSON.parse(gunzipSync(readFileSync('public/data/world.bin')))
const floors=hallFloors(world.areas)
const obstacles=world.solids.filter(([lo,hi,depth])=>hi>.1&&(depth?hi-depth:lo)<1.7).map(s=>s[4])
for(const day of [1,2,3])for(const hall of halls)for(const b of floorPlan(day,hall).booths){
 const nearby=obstacles.filter(p=>p.some((v,i)=>i%2===0&&v<b.x+1)&&p.some((v,i)=>i%2===0&&v>b.x-1)&&p.some((v,i)=>i%2&&v<b.z+1)&&p.some((v,i)=>i%2&&v>b.z-1))
 for(let i=-9;i<=9;i++)for(const f of [-.22,0,.22]){
  const x=b.x+b.dx*f-b.dz*i/10,z=b.z+b.dz*f+b.dx*i/10
  assert.ok(!nearby.some(p=>contains(p,x,z)),b.block+b.n+' is inside a wall')
 }
}
assert.equal(floors.length,8)
const outer=openAisles(floors,floorPlan(1,'E123').booths,361,68,.69)
assert.ok(outer.some(p=>Math.abs(p.x-361)<15&&p.z>22&&p.z<28))
assert.ok(outer.every(p=>p.inside(p.x,p.z)&&p.z>=21.39&&p.z<=115))
const [testFloor]=hallFloors([
 ['East 2','1F',[0,0,10,0,10,10,0,10]],
 ['East 2 Organizer Office','1F',[0,0,3,0,3,3,0,3]]
])
assert.ok(testFloor.inside(5,5))
assert.ok(!testFloor.inside(1,1)&&!testFloor.inside(11,4))
const gaps=crossings(floorPlan(1,'E123').booths)
assert.ok(gaps.some(p=>Math.abs(p.x-361)<1&&Math.abs(p.z-66)<1))
assert.equal(crossings([{x:0,z:0,dx:1},{x:0,z:2,dx:1}]).length,0)
for(const hall of halls){
 const peak=density(hall,735,130000)
 assert.equal(density(hall,620,130000),0)
 assert.equal(density(hall,960,130000),0)
 assert.ok(density(hall,660,130000)<peak*.25&&density(hall,900,130000)<peak/2)
 assert.ok(density(hall,735,150000)>peak)
 const targets=floorPlan(1,hall).booths.map(b=>visitorTarget(b,735,130000))
 assert.ok(Math.min(...targets)<peak&&Math.max(...targets)>peak)
}
const ids=[1,2,3].flatMap(day=>halls.flatMap(h=>floorPlan(day,h).booths.flatMap(b=>b.ids))).filter(Boolean)
assert.equal(ids.length,33014)
assert.equal(new Set(ids).size,33014)
const table=floorPlan(1,'E123').booths.find(b=>b.n===42&&b.block==='ア')
assert.deepEqual(table.ids,[24017555,24014504])
const rows=overflow(table,59,floors,(x,z)=>x>=357&&x<=380&&z>=111)
assert.equal(rows.flat().length,59)
assert.ok(rows.every(row=>row.length<=4&&row.every(p=>p.c>115)))
assert.deepEqual(overflow(table,59,floors,()=>false),[])
const csv='wcid,count\n24017555,0\n24014504,800'
const counts=readCounts(csv)
assert.ok(demand(table,700,0,0,new Map()).count>0)
assert.equal(demand(table,700,0,0,counts).count,0)
assert.ok(demand(table,700,0,1,counts).count>=12)
assert.throws(()=>readCounts(csv+'\n24014504,1'))
assert.throws(()=>readCounts('wcid,count\n99999,50'))
assert.equal(admission('pm',705,'west','summer').entry,765)
assert.equal(admission('pm',705,'east').entry,785)
assert.equal(admission('pm',733,'west').entry,810)
assert.equal(admission('am',570,'east').extrapolated,true)
assert.equal(demand({seed:42},690,50).minutes,50)
for(const season of ['winter','summer'])
for(const ticket of ['early','am','pm'])for(const gate of ['east','west']){
 let last=0
 for(let arrival=360;arrival<=955;arrival++){
  const {entry,open,wait,move}=admission(ticket,arrival,gate,season)
  assert.ok(move>=arrival&&move<entry)
  assert.ok(entry>=last&&entry>=open&&entry===arrival+wait)
  last=entry
 }
}
assert.equal(demand({seed:15,wall:true},960).count,0)
const spaces=halls.flatMap(h=>floorPlan(1,h).booths).flatMap(b=>[0,1].filter(i=>b.ids[i]).map(i=>[b,i]))
const kinds={wall:spaces.filter(([b])=>b.wall),end:spaces.filter(([b])=>b.end&&!b.wall),row:spaces.filter(([b])=>!b.end&&!b.wall)}
const median=list=>list.map(([b,i])=>popularity(b,i)).sort((a,b)=>a-b)[list.length>>1]
assert.ok(median(kinds.wall)>median(kinds.end)&&median(kinds.end)>median(kinds.row))
const hot=kinds.wall.filter(([b,i])=>popularity(b,i)>=100)
assert.ok(hot.length>10&&hot.length<kinds.wall.length*.15)
const waiting=(list,t)=>list.reduce((n,[b,i])=>n+demand(b,t,0,i).count,0)
assert.ok(waiting(kinds.wall,645)>waiting(kinds.wall,690)*.3&&waiting(kinds.row,645)<waiting(kinds.row,735)*.1)
assert.ok(waiting(hot,870)<waiting(hot,690)*.3)
const left=t=>spaces.filter(([b,i])=>closing(b,i).pack<=t).length/spaces.length
assert.ok(left(835)<.01&&left(900)>.1&&left(900)<.3&&left(959)<.75)
for(const [b,i] of spaces){
 const {sold,pack}=closing(b,i)
 assert.ok(sold===Infinity||pack>sold)
 if(sold<960)assert.ok(demand(b,sold,0,i).shut&&demand(b,sold,0,i).count===0)
}
assert.ok(activity(645)<.15&&activity(735)===1)
const browser=await chromium.launch({args:[process.platform==='darwin'?'--use-angle=metal':'--enable-unsafe-swiftshader']})
try{
 const p=await browser.newPage({viewport:{width:960,height:640}})
 const errors=[]
 p.on('pageerror',e=>{console.error(e);errors.push(e)})
 await p.goto(process.env.URL||'http://localhost:8787/')
 const ready=()=>p.waitForFunction(()=>!document.querySelector('#status').textContent,null,{timeout:90000})
 await ready()
 const open=()=>p.click('#comiket')
 await open()
 await p.selectOption('#surge','1')
 assert.equal(await p.inputValue('#packing'),'1.55')
 assert.match(await p.innerText('#line'),/~38 visitors/)
 await p.selectOption('#packing','1')
 assert.match(await p.innerText('#line'),/~2[45] visitors/)
 await p.selectOption('#packing','1.55')
 await p.selectOption('#block','ア')
 await p.selectOption('#table','42')
 assert.match(await p.innerText('#line'),/Simulated popularity · Wall/)
 await p.setInputFiles('#counts',{name:'counts.csv',mimeType:'text/csv',buffer:Buffer.from(csv)})
 await p.getByText(/2 local counts/).waitFor()
 assert.match(await p.innerText('#line'),/0 interest marks/)
 await p.selectOption('#side','1')
 assert.match(await p.innerText('#line'),/800 interest marks/)
 await p.selectOption('#block','イ')
 assert.match(await p.innerText('#line'),/Simulated popularity · (Row end|Interior)/)
 assert.match(await p.innerText('#estimate'),/11:52/)
 await p.selectOption('#season','summer')
 assert.match(await p.innerText('#estimate'),/11:49/)
 await p.selectOption('#example','50')
 assert.match(await p.innerText('#line'),/50 min/)
 await p.selectOption('#example','0')
 await p.selectOption('#season','winter')
 await p.selectOption('#ticket','pm')
 assert.equal(await p.inputValue('#gate'),'west')
 assert.ok(await p.isDisabled('#gate'))
 await p.selectOption('#ticket','am')
 await p.selectOption('#gate','east')
 await p.click('#enter')
 await ready()
 await p.screenshot({path:'raw/wait.png'})
 await open()
 await p.fill('#arrival','14:00')
 await p.click('#enter')
 for(const pace of ['5×','10×']){
  await p.click('#speed')
  assert.equal(await p.innerText('#speed'),pace)
 }
 await p.waitForFunction(()=>document.querySelector('#comiket').textContent>='C109 · 14:04',null,{timeout:60000})
 await open()
 await p.fill('#arrival','09:30')
 await p.click('#cancelEvent')
 for(const hall of halls){
  await open()
  await p.selectOption('#hall',hall)
  await p.selectOption('#block',({E123:'イ',E7:'F',W12:'は',S12:'g'})[hall])
  await p.selectOption('#table','12')
  assert.match(await p.innerText('#line'),hall==='W12'?/pooled fallback/:/C108 photos · (East|South)/)
  await p.click('#visit')
  await ready()
  await p.screenshot({path:'raw/'+hall+'.png'})
  await open()
  await p.click('#visit')
  assert.match(await p.innerText('#line'),/Served/)
  await p.click('#cancelEvent')
 }
 for(const [ticket,arrival,place] of [['pm','12:45','Symbol Promenade Park'],['early','07:33','Entrance Plaza'],['early','08:55','Rooftop Exhibition Area']]){
  await open()
  await p.selectOption('#ticket',ticket)
  await p.fill('#arrival',arrival)
  if(ticket==='early')await p.selectOption('#gate','west')
  await p.click('#enter')
  await ready()
  assert.equal(await p.evaluate(()=>document.querySelector('#place').selectedOptions[0].text),place)
 }
 await p.click('#cameras')
 for(let i=1;i<=8;i++){
  assert.match(await p.innerText('#channel'),new RegExp('^CAM '+i+' '))
  await p.waitForFunction(()=>/^2026\.12\.29 08:5\d:\d\d$/.test(document.querySelector('#stamp').textContent))
  await p.click('#nextCamera')
 }
 assert.match(await p.innerText('#channel'),/^CAM 1 /)
 await p.click('#mode')
 assert.ok(await p.locator('#cctv').isHidden())
 await open()
 await p.click('#leave')
 assert.ok(await p.locator('#cameras').isHidden())
 assert.equal(await p.innerText('#comiket'),'C109')
 await p.setViewportSize({width:390,height:844})
 await open()
 await p.selectOption('#day','3')
 await p.selectOption('#ticket','early')
 await p.selectOption('#gate','west')
 assert.match(await p.innerText('#estimate'),/Rooftop/)
 assert.ok(await p.locator('#event').evaluate(el=>el.scrollWidth<=el.clientWidth))
 await p.screenshot({path:'raw/event-phone.png'})
 await p.click('#cancelEvent')
 assert.deepEqual(errors,[])
}finally{await browser.close()}
