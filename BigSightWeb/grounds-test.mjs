import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {gunzipSync} from 'node:zlib'
import {grounds,advanceCounter} from './grounds.mjs'
import {concourse} from './concourse.mjs'
import {venue} from './venue.mjs'
import {contains} from './hall-density.mjs'
import {daylight} from './daylight.mjs'
import district from '../BigSightEvent/Sources/BigSightEvent/Resources/district.json' with {type:'json'}

const dawn=daylight(410,true,1),evening=daylight(996,true,1)
assert.equal(daylight(360,true,1)[0],0)
assert.equal(daylight(720,true,1)[0],1)
assert.equal(evening[0],dawn[0])
assert(dawn[1]>.95&&dawn[2]>0&&evening[2]<0)
assert(daylight(360,false,1)[0]>dawn[0])
assert(daylight(1020,false,1)[0]>.99)

const world=JSON.parse(gunzipSync(readFileSync(new URL('public/data/world.bin',import.meta.url))))
const {ground}=venue(world)
const clear=(x,z,y,vacant=true)=>!ground(x,z,true,y,vacant)&&Math.abs(ground(x,z,false,y,vacant)-y)<.25
const shortcuts=district.around.concat(district.event)
assert.equal(new Set(shortcuts).size,shortcuts.length)
for(const name of shortcuts)assert.equal(world.stops.filter(s=>s[0]===name).length,1,name)
for(const layer of [district.yards,district.city.asphalt,district.city.blocks,district.city.rail]){
 assert(layer.length&&layer.every(p=>p.length>=4&&p.length%2===0&&p.every(Number.isFinite)))
}
assert(contains(district.water[0],-780,-385))
assert(!contains(district.water[0],-680,-510))
assert(contains(district.water[0],-1100,53)&&contains(district.water[0],-305,53))
assert(!contains(district.water[0],-745,53))
assert(district.city.blocks.some(p=>contains(p,-498,-272)))
for(const {name,outline,height=0,parent} of district.places){
 const [,x,y,z]=world.stops.find(s=>s[0]===name)
 assert(contains(outline,x,z)&&y===height,name)
 if(parent)assert(world.areas.some(([n,,p])=>n===parent&&contains(p,x,z)),name)
}
for(const [x,z] of [[53.17,-496],[-80.5,-436],[137.15,-474.2]])assert(!clear(x,z,0),'Forecourt obstruction at '+x)
for(const [x,z] of [[48,-490],[-80.5,-429.5]])assert(clear(x,z,0),'Public footway at '+x)
const times=[385,570,688,785,930,990]
const stops=['East 2 Loading Yard','East 7 Antenna Area','East 8 Photo Area','West 4B Truck Yard',
 'Restaurant Avenue Garden','Tokyo Rinkai Disaster Prevention Park','Ariake East Quay','Sona Area Tokyo','Toyota Arena Tokyo','Aomi Bridge Landing']
const g=grounds(1),flow=concourse(clear,130000,true,g)
const unreserved=(x,z,y)=>clear(x,z,y)&&!flow.reserved(x,z,y)
for(const day of [1,2,3]){
 const g=grounds(day),booths=g.sites.filter(s=>s.kind==='booth')
 assert.equal(g.close,day===3?960:1020)
 assert.equal(new Set(booths.map(s=>s.id)).size,127)
 assert.equal(booths.filter(s=>s.width<2).length,22)
 for(const s of booths){
  assert(g.blocked(s.x,s.z,s.y,810))
  assert(!g.blocked(s.x,s.z,0,810))
  for(const u of [-.49,.49])for(const v of [-.49,.49]){
   const a=s.x+s.width*u*s.cos+s.depth*v*s.sin,b=s.z-s.width*u*s.sin+s.depth*v*s.cos
   assert(Math.abs(ground(a,b,false,15,true)-15)<.25,'Floor at '+s.id)
   assert(g.blocked(a,b,15,810))
  }
 }
 for(const name of stops){
  const [,x,y,z]=world.stops.find(([label])=>name===label)
  assert(clear(x,z,y,false),name+' outside event')
  for(const t of times)assert(clear(x,z,y)&&!g.blocked(x,z,y,t),name+' at '+t)
 }
 const serving=(start,end,x1,x2)=>g.sites.filter(s=>s.kind==='van'&&s.start<=start&&s.end>end&&s.x>=x1&&s.x<=x2).length
 assert.equal(serving(360,659,800,840),4)
 assert.equal(serving(780,959,590,620),day===3?1:4)
 assert.equal(serving(980,1000,30,45),day===3?0:1)
 assert(!g.blocked(820.5,-245.12,0,675))
 assert(g.blocked(597,-155.2,0,810))
 function crowd(x,z,t){
  const labels=new Set(),shadows=[]
  const people=g.prepare({x,z},t,130000,true,()=>{},label=>labels.add(label),unreserved,undefined,undefined,
   (...args)=>shadows.push(args))
  return {people,labels,shadows}
 }
 assert(crowd(562,57,750).people.some(p=>p.gear.role==='costume'))
 assert(!crowd(562,57,day===3?960:990).people.some(p=>p.gear.role==='costume'))
 const {people,labels,shadows}=crowd(397,136,810)
 assert.equal(labels.has('年越しそば'),day===3)
 assert.equal(shadows.filter(([x,,z])=>Math.abs(x-400)<3&&Math.abs(z-146)<2).length,5)
 assert(shadows.some(([x,,z,w])=>x===400&&z===146&&w>5))
 const first=people.find(p=>p.counter?.row===0),q=first.counter
 const exit=people.find(p=>p.counter?.key===q.key&&p.counter.row===-1)
 const boundary=(Math.ceil((810*60+q.offset)/q.period)*q.period-q.offset)/60
 advanceCounter(first,boundary-.001,1,true)
 const served=first.seed
 advanceCounter(first,boundary+.016,1,true)
 advanceCounter(exit,boundary+.016,1,true)
 assert(exit.visible&&exit.walking&&first.walking)
 assert.equal(exit.seed,served)
 assert.notEqual(first.seed,served)
 advanceCounter(exit,boundary+.05,1,true)
 assert.equal(exit.visible,false)
 if(day===1)for(const [x,z] of [[397,136],[-44,100],[59,86],[-27,274],[-56,346],[570,49],[817,-238],[598,-155]]){
  const {people}=crowd(x,z,810)
  for(const p of people)if(p.visible!==false&&p.gear.role!=='staff')assert(!flow.reserved(p.x,p.z,p.y),'Waiting inside a route')
  for(let i=0;i<400;i++){
   const t=810+i/600
   for(const p of people){
    if(!p.counter)continue
    advanceCounter(p,t,1,true)
    if(p.visible&&p.walking)assert(clear(p.x,p.z,p.y)&&!g.blocked(p.x,p.z,p.y,t),'Queue at '+[p.x,p.y,p.z])
   }
  }
 }
}
const routes=flow.lanes.filter(l=>l.trail)
assert.equal(new Set(routes.map(l=>l.trail.name)).size,33)
assert.equal(routes.length,60)
for(const {path,trail} of routes){
 for(let i=0;i<path.length-1;i++){
  const a=path[i],b=path[i+1]
  assert(a.lo<=a.hi,trail.name)
  for(let t=0;t<1;t+=.25){
   const value=k=>a[k]+(b[k]-a[k])*t
   const dx=value('u'),dz=value('v'),d=Math.hypot(dx,dz)||1,y=value('y')
   for(const s of [0,.25,.5,.75,1]){
    const off=value('lo')+(value('hi')-value('lo'))*s
    const x=value('x')+dz/d*off,z=value('z')-dx/d*off
    assert(clear(x,z,y)&&!g.blocked(x,z,y,810),trail.name+' at '+[x,z,y])
   }
  }
 }
}
for(const t of times){
 flow.tick(t,0,{x:0,z:0})
 const moving=flow.people.filter(p=>p.lane.trail)
 assert(moving.length>0)
 for(const p of moving)assert(clear(p.x,p.z,p.y)&&!g.blocked(p.x,p.z,p.y,t),p.lane.trail.name+' at '+t)
}
console.log('Grounds, service hours and lines, destinations and all 60 directed paths passed')

const {roadTraffic}=await import('./road-traffic.mjs')
const roads=roadTraffic(),local=roads.lanes[0],watch={x:618,y:0,z:-165}
assert.equal(roads.lanes.length,5)
assert.equal(local.r.signals.length,2)
assert.equal(roads.lanes.flatMap(l=>l.cars).length,125)
for(const {r} of roads.lanes)for(let s=0;s<r.length;s+=.5){
 const [x,z]=r.at(s)
 assert(!ground(x,z,true,0,true),'Road blocked at '+[x,z])
}
let restart=false,braking=false,walk=false
for(let i=0;i<1400;i++){
 const stand=i<180
 watch.z=stand?-165:-196
 roads.tick(.1,watch,[])
 if(stand)assert(!roads.green)
 walk||=roads.walk
 braking||=local.cars.some(c=>c.braking&&c.speed<.1)
 restart||=braking&&roads.green&&local.cars.some(c=>Math.abs(c.x-618)<3&&c.z< -157&&c.z> -186)
 for(const [j,v] of local.cars.entries()){
  const lead=local.cars[(j+1)%local.cars.length]
  const gap=(lead.s-v.s+local.r.length)%local.r.length
  assert(gap-(v.span+lead.span)/2>2.2)
  if(roads.walk||stand)for(const stop of local.r.signals)assert(Math.abs(stop-v.s)>3+v.span/2)
 }
}
assert(walk&&braking&&restart)
const signal=roadTraffic(),commuters=concourse(clear,130000,true,g)
commuters.tick(570,0,watch)
const line=commuters.people.filter(p=>p.lane.trail?.name==='Rinkai to East'&&p.x>530&&p.z<=-190)
commuters.people.splice(0,commuters.people.length,...line)
for(const lane of commuters.lanes)lane.rate=0
const waited=new Set(),crossed=new Set(),passed=new Set()
for(let i=0;i<1400;i++){
 signal.tick(.1,watch,commuters.people)
 commuters.tick(570+i/600,.1,watch,undefined,undefined,undefined,signal)
 for(const p of commuters.people){
  if(signal.waiting(p)&&!p.moving)waited.add(p)
  if(waited.has(p)&&p.z> -187&&!crossed.has(p)){
   assert(signal.walk)
   crossed.add(p)
  }
  if(crossed.has(p)&&p.z> -159)passed.add(p)
  if(p.z> -186&&p.z< -160&&Math.abs(p.x-618)<4){
   assert(!signal.green)
   for(const v of signal.lanes[0].cars)assert(Math.abs(p.x-v.x)>v.span*.5+.2||Math.abs(p.z-v.z)>1.15)
  }
 }
}
assert(waited.size>10)
assert.equal(passed.size,waited.size)
for(const day of [1,3]){
 const g=grounds(day),exits=concourse(clear,130000,true,g)
 exits.tick(g.close,0,watch)
 assert(exits.people.some(p=>p.lane.flow==='railOut'))
 assert(exits.people.every(p=>['walk','railOut','home'].includes(p.lane.flow)))
}
console.log('Street clearance, signals, braking, following distance and closing crowds passed')
