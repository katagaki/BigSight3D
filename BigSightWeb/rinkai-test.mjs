import assert from 'node:assert/strict'
import {mkdirSync,readFileSync} from 'node:fs'
import {build} from 'esbuild'
import {chromium} from 'playwright'

const approach = [
  [99.3,-542.05],[99.3,-535.7],[99.3,-527.06],[70.5,-526.9],[66.7,-525.1],
  [53.7,-525.1],[44.8,-516.8],[34.2,-517.1],
  [34.2,-398],[34.2,-382],[34.2,-373],[34.24,-367],[34.4,-342.1],[18.75,-325.3],[18.75,-282.2],[9.85,-273],
  [9.85,-267.2],[3,-262],[3,-251],[3,-230],[0,-120]
]
const boarding = [[34.2,-501.9],[48,-501.9],[49.68,-501.9],[48,-501.9],[48,-480.3],[49.68,-480.3],
  [48,-480.3],[48,-458.7],[49.68,-458.7],[34.2,-458.7]]
const viaBusStops = [...approach.slice(0,8),...boarding,...approach.slice(8)]
const square = [...approach.slice(0,7),[44,-516.9],[44,-510],[44,-498.37],[44,-455],[44,-424.2],[5,-424.2],[5,-385],[3,-327],...approach.slice(-4)]
const bundle = await build({
  stdin: {resolveDir:process.cwd(),contents:readFileSync('app.js','utf8')+`
    window.rotaryTrees = (square=false) => {
      const group=tiles.get('promenade')
      if(!group?.visible)return []
      const poses=new Set()
      for(const mesh of group.children){
        if(!mesh.isInstancedMesh)throw Error('Missing tree instances')
        const m=new T.Matrix4()
        for(let i=0;i<mesh.count;i++){
          mesh.getMatrixAt(i,m)
          const a=m.elements[12],b=m.elements[14]
          if(square){
            if(Math.abs(a)<=31&&b>=-428&&b<=-348)poses.add(b*100+Math.round(a))
          }else if(Math.abs(a-39.8)<.01)poses.add(b)
        }
      }
      return [...poses].sort((a,b)=>a-b)
    }
    window.checkBelts = () => {
      const {lanes,update,velocity}=escalators
      if(lanes.length!==6)throw Error('Missing station escalator lanes')
      for(const {group,steps} of lanes){
        const a=group.localToWorld(new T.Vector3(0,0,0))
        const dir=group.localToWorld(new T.Vector3(0,0,1)).sub(a)
        const v=velocity(a.x+dir.x*.1,a.y,a.z+dir.z*.1)
        if(!v||Math.abs(v[0]*dir.x+v[1]*dir.z-.75)>.001)throw Error('Escalator runs backwards')
        const m=new T.Matrix4()
        update(0,a.x,a.y,a.z)
        steps.getMatrixAt(10,m)
        const start=m.elements[14]
        update(.1,a.x,a.y,a.z)
        steps.getMatrixAt(10,m)
        const travel=(m.elements[14]-start+.4)%.4
        if(Math.abs(travel-.075)>.001)throw Error('Station tread speed')
      }
      if(update(0,0,0,0))throw Error('Active belts outside station')
    }
    window.standOnBelt = (seconds=2) => {
      const start=[x,y,z]
      for(let i=0;i<seconds*60;i++){
        const before=y
        move(1/60)
        if(Math.abs(y-before)>.012)throw Error('Uneven escalator landing at '+[x,y,z])
      }
      return {position:[x,y,z],delta:[x-start[0],y-start[1],z-start[2]]}
    }
    window.island = () => { if(b1Ramps.length!==6)throw Error("Expected six platform connections"); return world.areas.find(([name])=>name==="Rinkai Line Platform")[2] }
    window.zoom = degrees => { camera.fov=degrees;camera.updateProjectionMatrix();dirty=true }
    window.look = (angle,tilt) => { yaw=angle;pitch=tilt;dirty=true;move(0);map() }
    window.ride = (a,b,destination) => {
      const lift=world.lifts.find(l=>Math.hypot(l.center[0]-a,l.center[1]-b)<.1)
      if(!lift || !lift.cabin.children.length)throw Error('Missing lift cabin')
      if(Math.abs(a-86.8)<.001){
        const zDoor=b+(destination===0 ? .17 : -.17)
        window.walkTo(88.72,zDoor)
        window.walkTo(87.67,zDoor)
        if(x>=88)throw Error('Blocked at Rinkai lift jamb')
      }
      window.walkTo(a,b)
      let travelled=0
      for(let i=0;i<240;i++){
        const start=y
        move(1/60)
        if(Math.abs(y-start)>.101||Math.hypot(a-x,b-z)>.25||fly)throw Error('Lift ride interrupted')
        if(lift.moving){
          travelled++
          if(lift.doors.some(door=>!door.visible))throw Error('Open landing in transit')
        }
      }
      map()
      if(travelled<50 || Math.abs(y-destination)>.04 || lift.doors[lift.target].visible ||
         Math.abs(lift.cabin.position.y+lift.stops[0]-destination)>.01)
        throw Error('Lift did not reach '+destination+' at '+[x,y,z])
    }
    window.walkTo = (a,b) => {
      keys.add('KeyW')
      for(let i=0; i<6000 && Math.hypot(a-x,b-z)>.24; i++){
        yaw=Math.atan2(x-a,z-b)
        const oldX=x,oldZ=z
        move(1/60)
        if(Math.hypot(x-oldX,z-oldZ)>(5.5+.75)/60+.0001 || !keys.has('KeyW'))throw Error('Unexpected reset')
        if(fly || y< -8.4935+.005*(x+11.9)-.2)throw Error('Left walking route')
      }
      keys.clear()
      stream();map()
      return [x,y,z]
    }
  `},
  bundle:true,write:false
})
const browser = await chromium.launch({args:['--enable-unsafe-swiftshader']})
try {
  const page = await browser.newPage({viewport:{width:900,height:600}})
  const errors=[]
  page.on('pageerror',e=>errors.push(String(e)))
  await page.route('http://localhost/**',route=>{
    const path=new URL(route.request().url()).pathname
    if(path==='/app.js')return route.fulfill({contentType:'text/javascript',body:bundle.outputFiles[0].text})
    return route.fulfill({path:'public'+path})
  })
  await page.goto('http://localhost/index.html')
  await page.waitForFunction(()=>document.querySelector('#place').options.length>0)
  await page.evaluate(()=>window.checkBelts())
  const floorMap=page.locator('#map')
  mkdirSync('raw',{recursive:true})
  async function mapColors(checks){
    const pixels=await floorMap.evaluate((map,checks)=>{
      const ctx=map.getContext('2d')
      return checks.map(([x,y])=>Array.from(ctx.getImageData(x,y,1,1).data.slice(0,3)))
    },checks)
    for(const [i,[x,y,expected]] of checks.entries())assert.deepEqual(pixels[i],expected,'Map at '+[x,y])
  }
  const yellow=[255,204,84],mint=[100,224,203],white=[255,255,255]
  await page.selectOption('#place',{label:'Rinkai Ticket Gates'})
  await page.waitForFunction(()=>document.querySelector('#map').getAttribute('aria-label').startsWith('1F R03'))
  await mapColors([[92,263,yellow],[182,263,yellow],[197,236,yellow],[253,263,yellow],[162,167,mint],[198,194,white]])
  await floorMap.screenshot({path:'raw/rinkai-1f-map.png'})
  const sideExit = x => [[99.3,-535.7],[x,-535.7],[x,-524],[x,-535.7],[90.52,-535.7],[90.52,-538.1],[90.52,-535.7],[99.3,-535.7]]
  const exitA=sideExit(124.6),exitC=sideExit(66.5)
  const lockers = [[108.02,-535.7],[108.02,-534.7],[108.02,-535.7],[117.4,-535.7],[117.4,-534.7],
    [117.4,-535.7],[131,-535.7],[131,-538.4],[131,-535.7],[99.3,-535.7]]
  const shops = [[76.1,-535.7],[79.24,-535.7],[85.48,-535.7],[85.48,-538.05],[90.52,-538.05],
    [90.52,-535.7],[110.2,-535.7],[117.4,-535.7],[124.6,-535.7],[99.3,-535.7]]
  const adjustment = [[99.3,-542.05],[88.85,-542.05],[99.3,-542.05],[99.3,-535.7]]
  for(const points of [viaBusStops,approach.slice(0,-1).reverse(),square,square.slice(0,-1).reverse(),exitA,exitC,shops,lockers,adjustment]){
    for(const [index,[a,b]] of points.entries()){
      const [x,y,z]=await page.evaluate(([a,b])=>window.walkTo(a,b),[a,b])
      assert(Math.hypot(x-a,z-b)<=.24,`Stuck at ${x},${y},${z} heading to ${a},${b}`)
      if(points===square && a===44 && b===-510){
        await signView('bus',Math.PI,-.115)
        assert.deepEqual(await page.evaluate(()=>window.rotaryTrees()),[-509,-500,-492.5,-484.5,-478,-470,-463.5,-455.5,-448])
      }
      if(points===square && a===44 && b===-498.37){
        await page.evaluate(()=>window.zoom(49.2))
        await signView('paving',Math.PI,.048)
        await page.screenshot({path:'raw/rinkai-paving-floor.png',style:'body > :not(#view){visibility:hidden}'})
        console.log('Rotary paving camera',x,y+1.58,z)
        await page.evaluate(()=>window.zoom(66))
      }
      if(points===square && a===44 && b===-455)await signView('walk-return',0,-.075)
      if(a===49.68 && b===-501.9){
        await signView('roof-sign',-.79,.13)
        await page.evaluate(()=>window.zoom(9))
        await signView('roof-detail',-.79,.126)
        await page.evaluate(()=>window.zoom(66))
      }
      if(a===49.68 && b===-480.3){
        await page.evaluate(()=>window.zoom(12))
        await signView('arch',-.79,.104)
        await page.evaluate(()=>window.zoom(66))
      }
      if(b===-382 && points===viaBusStops){
        await signView('welcome',Math.PI,.11)
        const beds=await page.evaluate(()=>window.rotaryTrees(true))
        assert.deepEqual(beds,[-418,-408,-398,-378,-368,-358].flatMap(z=>
          (z===-398||z===-378?[-30,-20,20]:[-30,-20,-10,10,20,29]).map(x=>100*z+x)))
        console.log('Passed six tree rows beside the promenade')
      }
      if(b===-367 && points!==viaBusStops)await signView('welcome-return',0,.12)
      if(index===1 && (points===exitA || points===exitC))
        await signView(points===exitA?'exit-a':'exit-c',Math.PI,points===exitA ? .58 : .41)
      if(b===-120)assert.equal(await floorMap.getAttribute('aria-label'),'Venue floor map')
      if(b===-524)assert.match(await floorMap.getAttribute('aria-label'),/^1F R03/)
      assert(Math.abs(y-(b>=-230?5.6:0))<.2,`Unexpected height ${y} at ${a},${b}`)
    }
    await page.waitForFunction(()=>document.querySelector('#status').textContent==='',null,{timeout:90000})
    console.log('Reached',points.at(-1))
  }
  async function signView(name,angle,tilt){
    await page.evaluate(([angle,tilt])=>window.look(angle,tilt),[angle,tilt])
    await page.waitForFunction(()=>document.querySelector('#status').textContent==='')
    await page.screenshot({path:'raw/rinkai-'+name+'.png'})
  }
  await signView('gate',0,.09)
  for(const x of [96.225,98.775,101.325,103.875]){
    await platformWalk(x,-535.7,0)
    await platformWalk(x,-530.5,0)
    await platformWalk(x,-535.7,0)
  }
  for (const z of [-535.7,-530.5,-535.7]) await platformWalk(104.5,z,0)
  console.log('Passed four Exit B doorways in both directions and the locker-side path')
  await platformWalk(99.3,-535.7,0)
  await platformWalk(99.3,-527.06,0)
  await signView('forecourt',Math.PI/2,-.12)
  await platformWalk(99.3,-522,0)
  await signView('entry',0,.18)
  await signView('canopy',.99,.25)
  await platformWalk(99.3,-505,0)
  await signView('fanlight',0,.25)
  await platformWalk(99.3,-522,0)
  await platformWalk(99.3,-535.7,0)
  await platformWalk(96.45,-535.7,0)
  await platformWalk(96.45,-536.46,0)
  await signView('guide',0,-.56)
  await platformWalk(96.45,-535.7,0)
  for(const [i,x] of [93.6,94.5,95.4,96.45,97.5,98.4,99.3,100.2,101.1,102,102.9,103.8,104.7].entries()){
    const [start,end]=i===10?[-542.05,-537.9]:[-537.9,-542.05]
    if(i===10){
      await platformWalk(99.3,-537.9,0)
      await platformWalk(99.3,start,0)
    }
    await platformWalk(x,start,0)
    await platformWalk(x,end,0)
    if(i!==10){
      await platformWalk(99.3,end,0)
      await platformWalk(99.3,start,0)
    }
  }
  await platformWalk(99.3,-537.9,0)
  await platformWalk(99.3,-542.05,0)
  await platformWalk(94.8,-542.05,0)
  await platformWalk(91.15,-542.05,0)
  await platformWalk(91.15,-544.3,0)
  await signView('office',Math.PI,-.076)
  await platformWalk(91.15,-542.05,0)
  await platformWalk(94.8,-542.05,0)
  await platformWalk(94.8,-545.25,0)
  await signView('lift-board',Math.PI/2,.26)
  for(const [x,z] of [[94.8,-544.5],[96.45,-544.5],[96.45,-546.3]])await platformWalk(x,z,0)
  await signView('paid-guide',Math.PI,-.49)
  for(const [x,z] of [[96.45,-544.5],[110.6,-544.5],[110.6,-545.25],[110.6,-544.5],
      [88.95,-544.5],[88.95,-542.05],[70.6,-542.05],[70.6,-545.25],[70.6,-542.05]])await platformWalk(x,z,0)
  console.log('Passed paid tactile route between escalators')
  await platformWalk(94.8,-542.05,0)
  await platformWalk(106,-542.05,0)
  await platformWalk(106,-545,0)
  await signView('bank',2.48,.08)
  await platformWalk(103.8,-543.05,0)
  await signView('lanes',Math.PI,.29)
  await platformWalk(104.25,-543.75,0)
  await signView('flaps',Math.PI,-.33)
  await platformWalk(104.7,-543.75,0)
  await platformWalk(104.7,-541.72,0)
  await signView('flaps-open',Math.PI,-.83)
  await platformWalk(104.7,-543.75,0)
  await platformWalk(104.25,-543.75,0)
  await signView('flaps-return',Math.PI,-.33)
  await platformWalk(103.8,-543.05,0)
  await platformWalk(106,-545,0)
  await platformWalk(106,-542.05,0)
  await platformWalk(99.3,-542.05,0)
  await platformWalk(99.3,-539.14,0)
  await signView('exits',Math.PI,.36)
  await platformWalk(99.3,-538.8,0)
  await platformWalk(100.05,-538.8,0)
  await signView('directory',Math.PI,.26)
  await platformWalk(99.3,-538.8,0)
  await platformWalk(99.3,-535.7,0)
  console.log('Passed all thirteen fare gate lanes')
  await platformWalk(96.45,-535.7,0)
  await platformWalk(94,-535.7,0)
  await signView('branch',Math.PI/2,-.285)
  await platformWalk(91.45,-535.7,0)
  await platformWalk(91.45,-534.46,0)
  await signView('tactile',Math.PI,-.51)
  await platformWalk(91.45,-535.7,0)
  await platformWalk(90.52,-535.7,0)
  await platformWalk(90.52,-538.1,0)
  await platformWalk(90.52,-535.7,0)
  console.log('Reached tactile map and multifunction ticket machine')
  for(const [name,x,z,angle,tilt] of [['pass-machine',90.52,-536.48,0,-.17],['machine',88,-536.48,0,-.17],['soba',73.5,-533.93,-.71,.04],['coffee',110,-534.47,-.88,.12]]){
    await platformWalk(x,-535.7,0)
    await platformWalk(x,z,0)
    await page.evaluate(([angle,tilt])=>window.look(angle,tilt),[angle,tilt])
    await page.waitForFunction(()=>document.querySelector('#status').textContent==='')
    await page.screenshot({path:'raw/rinkai-'+name+'.png'})
    await platformWalk(x,-535.7,0)
  }
  await platformWalk(99.3,-535.7,0)
  async function platformWalk(a,b,h){
    const [x,y,z]=await page.evaluate(([a,b])=>window.walkTo(a,b),[a,b])
    if(h===-8)h=-8.4935+.005*(x+11.9)
    assert(Math.hypot(x-a,z-b)<=.24 && Math.abs(h-y)<(h<0 ? .003 : .2),`Stuck at ${x},${y},${z} heading to ${a},${b} on ${h}`)
  }
  for(const [a,b] of [[99.3,-542.05],[70.6,-542.05],[70.6,-544.6]])await platformWalk(a,b,0)
  const beltRide=await page.evaluate(()=>{
    window.walkTo(67,-544.6)
    return window.standOnBelt().delta
  })
  assert(Math.abs(beltRide[0]+1.5)<.01 && Math.abs(beltRide[1]+.766)<.01 && Math.abs(beltRide[2])<.001,'Belt displacement '+beltRide)
  const returnRide=await page.evaluate(()=>{
    const [x,y]=window.standOnBelt(20).position
    if(Math.abs(x-53.1)>.02||Math.abs(y+8.1685)>.02)throw Error('Did not reach platform')
    window.walkTo(51.4,-544.6)
    window.walkTo(51.4,-545.915)
    window.walkTo(54.5,-545.915)
    const landing=window.standOnBelt(21).position
    window.walkTo(70.6,-545.915)
    window.walkTo(70.6,-544.6)
    return landing
  })
  assert(Math.abs(returnRide[0]-69.1)<.02&&Math.abs(returnRide[1])<.02,'Up landing '+returnRide)
  console.log('Passed six lane directions, tread travel and standing round trip')
  await platformWalk(51.4,-544.6,-8)
  await platformWalk(51.4,-542.3,-8)
  const island=await page.evaluate(()=>window.island())
  assert.ok(island.length>8)
  function curvedStrip(x,side=1){
    for(let i=0;i<island.length-2;i+=2){
      const [a,z,b,w]=island.slice(i,i+4)
      if((a-b)*side>0 && x>=Math.min(a,b) && x<=Math.max(a,b))return z+(w-z)*(x-a)/(b-a)-side*.71
    }
    assert.fail('No platform at '+x)
  }
  for (const strip of [curvedStrip,x=>curvedStrip(x,-1)]) {
    for (let x=51.4;x> -11;x-=5) await platformWalk(x,strip(x),-8)
    await platformWalk(-11,strip(-11),-8)
    if(strip===curvedStrip){
      await mapColors([[19,311,white],[174,311,mint],[286,311,yellow]])
      await floorMap.screenshot({path:'raw/rinkai-b1-west-map.png'})
    }
    const gateViews=[[16,16,-545.13,2],[47.5,46,-545.25,4],[134,135,-545.25,7],[165,165,-545.13,9]]
    for (let x=-11;x<192.2;x+=5) {
      await platformWalk(x,strip(x),-8)
      if(strip===curvedStrip)for(const [turn,at,z,car] of gateViews){
        if(turn<x || turn>=x+5)continue
        await platformWalk(turn,strip(turn),-8)
        await platformWalk(turn,z,-8)
        if(turn!==at)await platformWalk(at,z,-8)
        await signView('b1-gate-'+car,at<90 ? -Math.PI/2 : Math.PI/2,.21)
        if(turn!==at)await platformWalk(turn,z,-8)
        await platformWalk(turn,strip(turn),-8)
      }
      if(x===164 && strip!==curvedStrip){
        await platformWalk(163.07,strip(163.07),-8)
        await platformWalk(163.07,-548.92,-8)
        await signView('b1-cooling',0,.31)
        await platformWalk(163.07,strip(163.07),-8)
      }
      if(x===94 && strip!==curvedStrip)await signView('b1-collector',0,.59)
    }
    await platformWalk(192.2,strip(192.2),-8)
    if(strip===curvedStrip){
      await mapColors([[341,311,white],[174,311,mint],[73,311,yellow]])
      await floorMap.screenshot({path:'raw/rinkai-b1-east-map.png'})
      await platformWalk(185.4,strip(185.4),-8)
      await platformWalk(185.4,-545.72,-8)
      await signView('b1-strip',1.48,.32)
      await platformWalk(185.4,strip(185.4),-8)
      await platformWalk(181.22,strip(181.22),-8)
      await platformWalk(181.22,-544.17,-8)
      await signView('b1-departure',1.20,.265)
      await platformWalk(181.22,strip(181.22),-8)
      await platformWalk(174.98,strip(174.98),-8)
      await platformWalk(174.98,-544.17,-8)
      await signView('b1-departure-reverse',-1.20,.35)
      await platformWalk(174.98,strip(174.98),-8)
      await platformWalk(172.08,strip(172.08),-8)
      await platformWalk(172.08,-547.64,-8)
      await signView('b1-access',0,.04)
      await platformWalk(172.08,-546.1125,-8)
      await signView('b1-notice',Math.PI/2,-.14)
      await platformWalk(172.08,-547.7,-8)
      await platformWalk(175.6,-547.7,-8)
      await signView('b1-notice-side',Math.PI,-.14)
      await platformWalk(172.08,-547.7,-8)
      await platformWalk(172.08,strip(172.08),-8)
      await platformWalk(178.13,strip(178.13),-8)
      for(const [number,z,yaw] of [[1,-546.52,Math.PI],[2,-546,0]]){
        await platformWalk(178.13,z,-8)
        await page.evaluate(yaw=>window.look(yaw,-.49),yaw)
        await page.waitForFunction(()=>document.querySelector('#status').textContent==='')
        await page.screenshot({path:'raw/rinkai-b1-queue'+number+'.png'})
      }
      await platformWalk(178.13,strip(178.13),-8)
      await platformWalk(192.2,strip(192.2),-8)
    }
    if(strip!==curvedStrip){
      await platformWalk(187.36,strip(187.36),-8)
      await platformWalk(187.36,-546.85,-8)
      await signView('b1-wide',0,-.25)
      await signView('b1-crew',-.57,.04)
      await platformWalk(187.36,strip(187.36),-8)
      await platformWalk(180.25,strip(180.25),-8)
      await platformWalk(180.25,-548.82,-8)
      await signView('b1-shinkiba-board',Math.PI/2,.56)
      await platformWalk(180.25,strip(180.25),-8)
      for(const [x,angle,suffix] of [[181.22,1.89,''],[174.98,-1.89,'-reverse']]){
        await platformWalk(x,strip(x),-8)
        await platformWalk(x,-548.37,-8)
        await signView('b1-departure-two'+suffix,angle,.35)
        await platformWalk(x,strip(x),-8)
      }
      await platformWalk(187.36,strip(187.36),-8)
    }
    for (let x=192.2;x>51.4;x-=5){
      await platformWalk(x,strip(x),-8)
      if(strip!==curvedStrip && x>172 && x<173){
        await platformWalk(171.55,strip(171.55),-8)
        await platformWalk(171.55,-549.02,-8)
        await signView('b1-access-notice',0,-.61)
        await platformWalk(171.55,strip(171.55),-8)
      }
      if(strip!==curvedStrip && x>162 && x<163){
        await platformWalk(160.6,strip(160.6),-8)
        await platformWalk(160.6,-547.66,-8)
        await signView('b1-cabinet',0,-.35)
        await platformWalk(161.22,-549.42,-8)
        await signView('b1-stop',0,-.358)
        await platformWalk(161.22,strip(161.22),-8)
      }
      if(strip!==curvedStrip && x>117 && x<118){
        await platformWalk(117.01,-548.99,-8)
        await signView('b1-operator',0,.02)
        await platformWalk(117.01,strip(117.01),-8)
      }
      if(strip!==curvedStrip && x>102 && x<103){
        await platformWalk(99.797,strip(99.797),-8)
        await platformWalk(99.797,-549.02,-8)
        await signView('b1-warning',0,-.61)
        await platformWalk(99.23,-548.28,-8)
        await signView('b1-boarding',0,-1.055)
        await platformWalk(98.13,strip(98.13),-8)
        await platformWalk(98.13,-547.42,-8)
        await signView('b1-barrier',0,-.24)
        await platformWalk(98.13,strip(98.13),-8)
      }
    }
    await platformWalk(51.4,strip(51.4),-8)
  }
  for(let x=51.4;x<109;x+=5){
    await platformWalk(x,curvedStrip(x),-8)
    if(x>66 && x<67){
      await platformWalk(69.85,curvedStrip(69.85),-8)
      await platformWalk(69.85,-545.25,-8)
      await signView('b1-departure-stairs',-Math.PI/2,.32)
      await platformWalk(69.85,curvedStrip(69.85),-8)
    }
    if(x>96 && x<97){
      await platformWalk(99,curvedStrip(99),-8)
      await platformWalk(99,-545.85,-8)
      await signView('b1-cove',Math.PI/2,.41)
      await platformWalk(99,curvedStrip(99),-8)
    }
  }
  await platformWalk(109,curvedStrip(109),-8)
  await page.waitForFunction(()=>document.querySelector('#status').textContent==='',null,{timeout:90000})
  assert.match(await floorMap.getAttribute('aria-label'),/B1 R03/)
  await page.screenshot({path:'raw/rinkai-b1-reverse.png'})
  for(let x=114;x<160;x+=5)await platformWalk(x,curvedStrip(x),-8)
  await platformWalk(160,curvedStrip(160),-8)
  await platformWalk(160,-545.13,-8)
  for(const [a,b] of [[136.6,-545.13],[136.6,-542.05],[99.3,-542.05],[99.3,-535.7]])await platformWalk(a,b,0)
  assert.match(await floorMap.getAttribute('aria-label'),/^1F R03/)
  await page.selectOption('#place',{label:'Rinkai Platform'})
  await page.waitForFunction(()=>document.querySelector('#map').getAttribute('aria-label').includes('B1')&&document.querySelector('#status').textContent==='',null,{timeout:90000})
  await page.screenshot({path:'raw/rinkai-b1.png'})
  await mapColors([[209,311,white],[174,311,mint],[73,311,yellow],[121,311,yellow],[239,311,yellow],[286,311,yellow]])
  await floorMap.screenshot({path:'raw/rinkai-b1-map.png'})
  const ride=(x,z,destination)=>page.evaluate(args=>window.ride(...args),[x,z,destination])
  await platformWalk(91.5,-543.3,-8)
  await platformWalk(91.5,-545.25,-8)
  await signView('b1-lift',Math.PI/2,0)
  await platformWalk(89.25,-545.25,-8)
  await ride(86.8,-545.25,0)
  assert.match(await floorMap.getAttribute('aria-label'),/^1F R03/)
  const covered=[[96.45,-544.5],[96.45,-535.7],...approach.slice(1,-4)]
  for(const [a,b] of [[88.95,-545.25],[88.95,-544.5],...covered,[9.85,-237.5]])await platformWalk(a,b,0)
  await ride(9.85,-234.5,5.6)
  const deck=[[9.85,-227],[9.85,-217],[0,-217],[0,-120]]
  for(const [a,b] of [...deck,...deck.slice(0,-1).reverse()])await platformWalk(a,b,5.6)
  const stairReturn=[[9.85,-227,5.6],[3,-227,5.6],[3,-230,5.6],[3,-252,0],[3,-262,0],[9.85,-262,0],[9.85,-239.7,0]]
  for(const [a,b,h] of stairReturn)await platformWalk(a,b,h)
  await signView('yagura-call',Math.PI,-.13)
  for(const [a,b,h] of stairReturn.slice(0,-1).reverse())await platformWalk(a,b,h)
  await ride(9.85,-234.5,0)
  for(const [a,b] of [[9.85,-237.5],...covered.reverse(),[88.95,-544.5],[88.95,-545.25]])await platformWalk(a,b,0)
  await ride(86.8,-545.25,-8)
  await platformWalk(89.25,-545.25,-8)
  await platformWalk(89.25,-543.3,-8)
  assert.match(await floorMap.getAttribute('aria-label'),/B1 R03/)
  await platformWalk(82,-543.3,-8)
  await platformWalk(82,-546.4,-8)
  await page.evaluate(()=>window.look(.36,.13))
  await page.waitForFunction(()=>document.querySelector('#status').textContent==='')
  await page.screenshot({path:'raw/rinkai-b1-train.png'})
  await platformWalk(80.6,-546.4,-8)
  await platformWalk(80.6,-548.8,-8)
  await signView('b1-destination',0,.29)
  await platformWalk(80.6,-546.4,-8)
  await platformWalk(78.13,-546.4,-8)
  await platformWalk(78.13,-547.37,-8)
  await page.evaluate(()=>window.look(0,-.035))
  await page.waitForFunction(()=>document.querySelector('#status').textContent==='')
  await page.screenshot({path:'raw/rinkai-b1-doors.png'})
  await platformWalk(78.13,-548.99,-8)
  await platformWalk(75.66,-548.99,-8)
  await page.evaluate(()=>window.look(0,0))
  await page.waitForFunction(()=>document.querySelector('#status').textContent==='')
  await page.screenshot({path:'raw/rinkai-b1-sash.png'})
  await platformWalk(76.31,-548.99,-8)
  await signView('b1-offset',0,0)
  await platformWalk(80.6,-549.35,-8)
  await signView('b1-r03',0,-.038)
  await platformWalk(81.24,-549.35,-8)
  await signView('b1-r03-left',0.136,-.038)
  await platformWalk(79.96,-549.35,-8)
  await signView('b1-r03-right',-0.136,-.038)
  await platformWalk(85.54,-548.99,-8)
  await signView('b1-sash-opposite',0,0)
  await platformWalk(79.96,-549.35,-8)
  await platformWalk(80.3,-544.95,-8)
  await platformWalk(80,-541.45,-8)
  await signView('b1-sign',Math.PI,-.036)
  await platformWalk(80,curvedStrip(80),-8)
  for(const [x,z] of [[76.81,curvedStrip(76.81)],[76.81,-544.23],[76.06,-544.23]])await platformWalk(x,z,-8)
  await signView('b1-sparks',Math.PI+.47,.035)
  for(const [x,z] of [[76.81,-544.23],[76.81,curvedStrip(76.81)],[56.81,curvedStrip(56.81)],[56.81,-542.7]])await platformWalk(x,z,-8)
  await signView('b1-arcs',Math.PI+.47,.035)
  await platformWalk(56.81,curvedStrip(56.81),-8)
  console.log('Passed platform edges, stair return, both lift round trips and minimap transitions')
  assert.deepEqual(errors,[])
} finally { await browser.close() }
