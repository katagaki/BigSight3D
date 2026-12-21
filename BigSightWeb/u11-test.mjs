import assert from 'node:assert/strict'
import {readFileSync,mkdirSync} from 'node:fs'
import {build} from 'esbuild'
import {chromium} from 'playwright'

const bundle=await build({stdin:{resolveDir:process.cwd(),contents:readFileSync('app.js','utf8')+`
 window.u11Check=()=>{
  function check(ok,name){if(!ok)throw Error(name+' at '+[x,y,z])}
  function stand(a,h,b){
   x=a;y=h;z=b;vy=0;fly=false;keys.clear()
   move(0);map()
  }
  function walk(a,b,blocked=false){
   keys.add('KeyW')
   for(let i=0;i<2400&&Math.hypot(a-x,b-z)>.18;i++){
    yaw=Math.atan2(x-a,z-b)
    move(1/60)
    check(keys.has('KeyW')&&!fly,'Unexpected reset')
   }
   keys.clear()
   check((Math.hypot(a-x,b-z)>.18)===blocked,'Walk to '+[a,b])
  }
  function height(h){check(Math.abs(y-h)<.12,'Expected height '+h)}
  check(u11.lanes.length===4,'Escalator count')
  for(const lane of u11.lanes){
   const start=lane.group.localToWorld(new T.Vector3(0,0,.25))
   const end=lane.group.localToWorld(new T.Vector3(0,0,1.25))
   const v=u11.velocity(start.x,start.y+(end.y-start.y)*.25,start.z)
   check(v&&v[0]*(end.x-start.x)>.74,'Direction')
   const rubber=lane.group.children[0].children[0].geometry
   const vertices=rubber.attributes.position,tri=new T.Triangle()
   let area=0
   for(let i=0;i<vertices.count;i+=3){
    tri.a.fromBufferAttribute(vertices,i)
    tri.b.fromBufferAttribute(vertices,i+1)
    tri.c.fromBufferAttribute(vertices,i+2)
    if(tri.a.x>0&&tri.b.x>0&&tri.c.x>0)area+=tri.getArea()
   }
   const size=new T.Box3().setFromBufferAttribute(vertices).getSize(new T.Vector3())
   const length=size.z-.89+Math.PI*.829
   check(Math.abs(area-.061*length)<.003,'Handrail profile crosses glazing')
   u11.update(.1,start.x,start.y,start.z)
   check(lane.group.visible&&lane.steps.count>20,'Missing steps')
  }
  for(const b of [-151.4,-198.8]){
   stand(-141.8,.043,b)
   for(let i=0;i<1100;i++)move(1/60)
   height(5.6)
   walk(-127.3,b)
  }
  stand(-129.5,5.6,-175.15)
  walk(-149.4,-175.15)
  walk(-152.4,-175.15,true)
  stand(-148.4,5.6,-175.15)
  walk(-149.7,-174.48)
  walk(-154,-174.48)
  walk(-170,-174.48)
  height(13)
  walk(-170,-175.82)
  walk(-150,-175.82)
  height(5.6)
  for(const side of [-1,1]){
   for(const [lane,center] of [-178.525,-177.36,-176.285,-175.13,-174.03,-172.935,-171.635].entries()){
    stand(-136.8+side*2.35,5.6,center)
    walk(-136.8-side*2.35,center,[0,1,2,4].includes(lane))
    height(5.6)
   }
  }
  stand(-161.76,5.6,-171.5)
  walk(-161.76,-167.3)
  walk(-161.76,-166.1,true)
  stand(-139.5,5.6,-172.65)
  walk(-170,-172.65)
  height(5.6)
  stand(-168.7,13,-177.52)
  walk(-168.7,-180,true)
  stand(-191.6,13,-175.15)
  walk(-181.6,-175.15)
  walk(-181.6,-172.1)
  walk(-172,-172.1)
  height(5.6)
  const lift=world.lifts.find(l=>Math.abs(l.center[0]+178.9)<.01)
  check(lift?.cabin.children.length&&lift.doors.length===2,'Missing lift')
  check(lift.doorHeight===2.13&&lift.doors.every(d=>d.children.filter(n=>n.material.transparent).length===2),'Missing lift windows')
  stand(-173.5,5.6,-175.15)
  for(const stop of [13,5.6]){
   walk(-178.9,-175.15)
   for(let i=0;i<210;i++){
    move(1/60)
    if(lift.moving)check(lift.doors.every(d=>d.visible),'Open lift landing')
   }
   height(stop)
   walk(-173.5,-175.15)
  }
  stand(-156,0,-194.35)
  walk(-150.91,-194.35)
  walk(-140,-194.35)
  height(0)
  stand(-128.5,5.6,-175)
  walk(-123.5,-175)
  walk(-123.5,-197.4)
  walk(-85.2,-197.4)
  walk(-85.2,-205.5)
  height(5.6)
  walk(-85.2,-209,true)
  walk(-85.2,-197.4)
  walk(-123.5,-197.4)
  walk(-123.5,-173.5)
  walk(-121.05,-173.5)
  walk(-119,-173.5,true)
  const terminal=world.lifts.find(l=>Math.abs(l.center[0]+46.1)<.01)
  check(terminal?.cabin.children.length&&terminal.doors.length===2,'Missing terminal lift')
  function ride(a,b,h){
   walk(a,b)
   for(let i=0;i<210;i++)move(1/60)
   height(h)
  }
  const route=[[-42.84,-117.8],[-42.84,-100],[-46.8,-99.5],[-97.6,-152.5],[-123.5,-152.5],
   [-123.5,-175],[-127.85,-175],[-129.5,-171.69],[-138.7,-171.69],[-139.5,-172.65],[-170,-172.65],[-170,-175.15]]
  stand(-42.84,.24,-114.92)
  walk(-42.84,-117.8)
  ride(-46.1,-117.8,5.6)
  for(const [a,b] of route){walk(a,b);height(5.6)}
  ride(-178.9,-175.15,13)
  walk(-173.5,-175.15)
  ride(-178.9,-175.15,5.6)
  for(const [a,b] of route.reverse()){walk(a,b);height(5.6)}
  ride(-46.1,-117.8,.24)
  walk(-42.84,-117.8)
  stand(-127.9,5.6,-176.1)
  return ctx.canvas.getAttribute('aria-label')
 }
 window.u11View=([a,h,b,angle,tilt,fov])=>{
  x=a;y=h-1.58;z=b;yaw=angle;pitch=tilt;vy=0;fly=false
  camera.fov=fov;camera.updateProjectionMatrix()
  dirty=true;move(0);stream();map()
 }
 window.u11Glass=()=>['u11Screen','u11ShadePane'].every(name=>{
  const pane=materials[world.mats.findIndex(m=>m.name===name)]
  return pane?.map?.image&&pane.transparent&&!pane.depthWrite&&pane.alphaTest===0
 })
 window.u11Ready=()=>{
  stream()
  return !error&&!busy&&[...textures.values()].every(t=>t.image)
 }
`},bundle:true,write:false})
const browser=await chromium.launch({args:['--enable-unsafe-swiftshader']})
try{
 const phone=process.argv.includes('--phone')
 const page=await browser.newPage(phone?{viewport:{width:390,height:844},hasTouch:true,isMobile:true}:{viewport:{width:960,height:600}})
 page.setDefaultTimeout(90000)
 const errors=[]
 page.on('pageerror',e=>errors.push(String(e)))
 page.on('console',m=>{if(m.type()==='error'){console.error(m.text().slice(0,400));errors.push(m.text())}})
 await page.route('http://localhost/**',route=>{
  const path=new URL(route.request().url()).pathname
  if(path==='/app.js')return route.fulfill({contentType:'text/javascript',body:bundle.outputFiles[0].text})
  return route.fulfill({path:'public'+path})
 })
 await page.goto('http://localhost/index.html')
 await page.waitForFunction(()=>document.querySelector('#place').options.length)
 mkdirSync('raw',{recursive:true})
 await page.selectOption('#place',{label:'Tokyo Big Sight Station'})
 await page.waitForFunction(()=>document.querySelector('#map').getAttribute('aria-label').startsWith('3F U11'))
 if(phone){
  for(const visible of [false,true]){
   await page.tap('#showMap')
   assert.equal(await page.locator('#map').isVisible(),visible)
  }
 }
 await page.locator('#map').screenshot({path:'raw/u11-platform-map.png'})
 assert.match(await page.evaluate(()=>window.u11Check()),/^2F U11/)
 console.log('Passed U11 1B bridge, gates, stairs, two-lift round trip, four escalator lanes and screen wall')
 await page.locator('#map').screenshot({path:'raw/u11-gate-map.png'})
 for(const [name,pose] of Object.entries({
  toyosu:[-173.08,14.58,-177.34,1.57,.229,phone?73:29],
  shimbashi:[-173.08,14.58,-172.96,1.57,.229,phone?73:29],
  bridge:[-124,7.21,-197.3,-1.57,.07,58],
  guide:[-124.2,7.21,-173.5,-1.57,-.09,58],
  reader:[-133.8,7.11,-175.3,1.55,-.27,phone?72:56],
  lockers:[-156.2,7.1,-172.6,2.45,-.12,phone?78:59],
  gates:[-127.9,7.17,-176.1,1.639,-.044,52],
  roof:phone?[-176.4,55,-174.65,1.571,-1.56,93]:[-176.4,55,-174.65,0,-1.56,64],
  island:[-149.76,14.48,-175.15,1.552,-.015,phone?85:51.938],
  platform:[-154.45,14.62,-175.7,0,.165,54],
  seat:[-149.82,14.62,-173.79,1.07,-.34,phone?88:76],
  glass:[-153.33,14.62,-177.53,0,-.17,55],
  aisle:[-155.4,14.63,-175.15,1.57,0,58],
  landing:[-171.2,14.63,-175.15,-1.571,-.34,65],
  lift:[-171,14.62,-175.15,1.571,.19,67],
  waterfront:[-151.28,1.58,-195.48,-3.04,-.035,phone?78:71],
  entrance:phone?[-155,1.61,-197.63,-1.571,.14,67]:[-156.454,1.641,-196,-1.7882,.2261,54.573],
  reverse:phone?[-155,1.61,-152.57,-1.571,.14,67]:[-154.25,1.61,-156.65,-1.55,.236,57]
 })){
  await page.evaluate(p=>window.u11View(p),pose)
  await page.waitForFunction(()=>window.u11Ready(),null,{timeout:90000})
  await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve()))))
  if(name==='glass')assert.ok(await page.evaluate(()=>window.u11Glass()),'Platform glass must transmit both views')
  const frame=await page.screenshot({path:'raw/u11-'+(phone?'phone-':'')+name+'.png',style:'body > :not(#view){visibility:hidden}'})
  if(name==='entrance'||name==='reverse'||name==='glass'){
   const visible=await page.evaluate(async ({png,phone,name})=>{
    const image=await createImageBitmap(await (await fetch('data:image/png;base64,'+png)).blob())
    const ctx=new OffscreenCanvas(image.width,image.height).getContext('2d')
    ctx.drawImage(image,0,0)
    if(name==='glass'){
     const pixels=ctx.getImageData(0,0,image.width,image.height).data
     let red=0
     for(let i=0;i<pixels.length;i+=4){
      if(pixels[i]>110&&pixels[i]-pixels[i+1]>55&&pixels[i]-pixels[i+2]>55)red++
     }
     return {warning:red>20}
    }
    const y=Math.floor(image.height*(phone ? .72 : .89))
    const pixels=ctx.getImageData(0,y,image.width,image.height-y).data
    let yellow=0
    for(let i=0;i<pixels.length;i+=4){
     const r=pixels[i],g=pixels[i+1],b=pixels[i+2]
     if(r>145&&r-b>68&&g-b>38&&g>99)yellow++
    }
    const tower=ctx.getImageData(0,0,Math.floor(image.width*.1),Math.floor(image.height*.32)).data
    let blue=0
    for(let i=0;i<tower.length;i+=4){
     if(tower[i+2]-tower[i]>45&&tower[i+1]>tower[i])blue++
    }
    return {tactile:yellow>image.width*.4,glazing:blue>tower.length/8}
   },{png:frame.toString('base64'),phone,name})
   if(name==='glass')assert.ok(visible.warning,'Missing platform door warning')
   else assert.ok(visible.tactile,'Missing tactile approach at '+name)
   if(name==='entrance')assert.ok(visible.glazing,'Missing Ariake Frontier glazing behind 1A')
  }
  console.log('Rendered',name)
 }
 assert.deepEqual(errors,[])
}finally{await browser.close()}
