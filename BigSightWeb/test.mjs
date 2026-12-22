import {mkdirSync} from "node:fs"
import {gzipSync,gunzipSync} from 'node:zlib'
import {chromium} from 'playwright'
import assert from 'node:assert/strict'
mkdirSync("raw",{recursive:true})
const browser=await chromium.launch({args:['--enable-unsafe-swiftshader']})
try{
const p=await browser.newPage({viewport:{width:900,height:600}})
const errors=[]
p.on('pageerror',e=>errors.push(String(e)))
p.on('response',r=>{if(r.status()>=400)errors.push(r.url())})
p.on('console',m=>{if(m.type()==='error')errors.push(m.text())})
// Two inspection angles without adding debug destinations to the public menu.
await p.route('**/data/world.bin',async route=>{
 const response=await route.fetch()
 const world=JSON.parse(gunzipSync(await response.body()))
 assert.ok(world.station.trees.flat().some(t=>t[12]<-500),'Center Promenade trees are exported')
 world.stops.push(['Platform stair opening',-196,12.52,-175.15,-1.57,-.41,true],
                  ['South glazing from quay',-129.793,3.053,450.34,-.725724,.188222,true])
 await route.fulfill({response,body:gzipSync(JSON.stringify(world))})
})
await p.goto('http://localhost:8787/')
const ready=()=>p.waitForFunction(()=>document.querySelector('#status').textContent==='',null,{timeout:90000})
await ready()
for(const loc of ['Entrance Plaza','Entrance Hall','West Atrium','East Galleria Crosswalk','South Parking Gallery','South glazing from quay','Platform stair opening','TFT East Atrium','TFT Skybridge','TFT Hall 1000','TFT 3F Showroom','TFT 9F Meetings','Center Promenade','Tsudoi Bridge','Rinkai Platform','Tokyo Big Sight Station']){
 await p.selectOption('#place',{label:loc})
 await ready()
 await p.waitForTimeout(900)
 await p.screenshot({path:'raw/'+loc+'.png'})
}
await p.keyboard.press('f')
assert.match(await p.innerText('#mode'),/Fly/)
await p.keyboard.down('w');await p.waitForTimeout(700);await p.keyboard.up('w')
await p.keyboard.press('r')
assert.match(await p.innerText('#mode'),/Walk/)
assert.deepEqual(errors,[])
console.log('Sixteen viewpoints, flight and reset passed')
}finally{await browser.close()}
