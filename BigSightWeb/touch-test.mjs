import {chromium} from 'playwright'
import assert from 'node:assert/strict'
import {mkdirSync} from 'node:fs'
mkdirSync('raw',{recursive:true})
const browser=await chromium.launch({args:['--enable-unsafe-swiftshader']})
try{
 const p=await browser.newPage({hasTouch:true,isMobile:true,viewport:{width:390,height:844}})
 const c=await p.context().newCDPSession(p)
 const errors=[]
 p.on('pageerror',e=>errors.push(String(e)))
 p.on('response',r=>{if(r.status()>=400)errors.push(r.url())})
 const touch=(type,...touchPoints)=>c.send('Input.dispatchTouchEvent',{type:'touch'+type,touchPoints})
 const center=async(id,n=1)=>{
  const b=await p.locator('#'+id).boundingBox()
  return {x:b.x+b.width/2,y:b.y+b.height/2,id:n}
 }
 const map=()=>p.evaluate(()=>document.getElementById('map').toDataURL())
 await p.goto('http://localhost:8787/')
 await p.waitForFunction(()=>document.querySelector('#status').textContent==='',null,{timeout:90000})
 await p.screenshot({path:'raw/mobile.png'})
 assert(await p.isVisible('#stick'))
 const stick=await center('stick'),forward={...stick,y:stick.y-34}
 const waitMap=(expected,equal,timeout=10000)=>p.waitForFunction(
  ([exp,eq])=>(document.getElementById('map').toDataURL()===exp)===eq,
  [expected,equal],
  {timeout}
 )
 const initial=await map()
 await touch('Start',stick)
 await touch('Move',forward)
 await waitMap(initial,false)
 const eye={id:2,x:300,y:470}
 await touch('Start',forward,eye)
 await touch('Move',forward,{...eye,x:190})
 assert(await p.locator('#knob').evaluate(el=>!!el.style.transform))
 await touch('Cancel')
 await p.waitForFunction(()=>document.getElementById('knob').style.transform==='',null,{timeout:5000})
 await p.waitForTimeout(500)
 const stopped=await map()
 await p.waitForTimeout(450)
 assert.equal(await map(),stopped,'cancel should stop walking')
 await p.tap('#reset')
 await waitMap(initial,true)
 await touch('Start',eye)
 await touch('Move',{...eye,x:125})
 await touch('End')
 await waitMap(initial,false)
 await p.tap('#reset')
 await waitMap(initial,true)
 await p.tap('#mode')
 await p.tap('#fast')
 assert.equal(await p.getAttribute('#fast','aria-pressed'),'true')
 await touch('Start',await center('up'))
 await waitMap(initial,false)
 await touch('End')
 await touch('Start',await center('down'))
 await p.waitForTimeout(300)
 await touch('End')
 await touch('Start',forward)
 await p.setViewportSize({width:844,height:390})
 await p.waitForFunction(()=>document.getElementById('knob').style.transform==='',null,{timeout:5000})
 await touch('End')
 await p.screenshot({path:'raw/landscape.png'})
 await p.tap('#help')
 assert(await p.isVisible('#guide p'))
 await p.tap('#dismiss')
 await p.tap('#reset')
 assert(await p.isHidden('#up'))
 const floor=p.locator('#map')
 if(!await floor.isVisible())await p.tap('#showMap')
 for(const [width,height,size] of [[844,390,88],[390,844,112]]){
  await p.setViewportSize({width,height})
  for(const [place,level] of [['Rinkai Ticket Gates','1F'],['Rinkai Platform','B1']]){
   await p.selectOption('#place',{label:place})
   await p.waitForFunction(level=>document.querySelector('#map').getAttribute('aria-label').startsWith(level+' R03'),level)
   assert.equal((await floor.boundingBox()).width,size)
   await floor.screenshot({path:'raw/rinkai-'+level.toLowerCase()+'-'+width+'-map.png'})
  }
 }
 assert.deepEqual(errors,[])
 console.log('Touch navigation, interruption, flight, rotation, guide and reset passed')
}finally{await browser.close()}
