import {mkdirSync} from "node:fs"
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
await p.goto('http://localhost:8787/')
const ready=()=>p.waitForFunction(()=>document.querySelector('#status').textContent==='',null,{timeout:90000})
await ready()
for(const loc of ['Entrance Plaza','Entrance Hall','West Atrium']){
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
console.log('Three viewpoints, flight and reset passed')
}finally{await browser.close()}
