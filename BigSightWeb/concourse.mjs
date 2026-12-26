import {curve} from './hall-density.mjs'
import streets from '../BigSightEvent/Sources/BigSightEvent/Resources/routes.json' with {type:'json'}
import {noise,outfit,reach,haul} from './outfits.mjs'
import {marches} from './lot.mjs'
import {climbs,deck} from './promenade.mjs'
import {descents,shutters,crossing,cafe} from './rooftop.mjs'

const F=5.6
const plaza=[[.8,-200,F],[.8,-105,F],[3,-27,F],[13.5,-14.4,F,2],[38,-14.4,F],[46,-9.5,F],[62,-8,F],[78,-10,F]]
// People leaving use the doors south of the tower and walk back outside the bridge handrail.
const station=[[78,-10,F],[62,.5,F],[40,2.4,F],[31,2.4,F],[24,4,F],[13.5,9.8,F],[-1,11,F],[-11.5,6,F],[-12.5,-8,F],[-13,-27,F],[-17.5,-52,F],[-17.5,-88,F],[-7.6,-112,F],[-7.6,-200,F]]
const bridge=[[78,-10,F],[103,-12.5,F],[107,-18,F],[109,-30,F],[118,-46,F],[165.8,-59.3,F],[172.5,-61.5,F],[179.3,-61.5,F],[243.8,-16.5,F],[247,-9,F],[256,-3.8,F]]
const hub=[[61,23,F],[50,36.5,F],[41.5,47,F],[33,66,F]]
const back=path=>path.toReversed()
// Escalators follow the venue model: down to each East hall, then up from its other doorway.
const eastDown=[
 [[299,-3.8,F],[299,3.5,F],[302,3.5,F],[313.1,3.5,0],[314.3,3.5,0],[314.3,-.8,0],[305,-.8,0],[285.4,5.3,0],[285.4,24.5,0]],
 [[391.6,-3.8,F],[391.6,3.5,F],[394.7,3.5,F],[405.6,3.5,0],[406.8,3.5,0],[406.8,-.8,0],[397.5,-.8,0],[379,4.5,0],[378.2,6.8,0],[378.2,24.5,0]],
 [[485.7,-3.8,F],[485.7,3.5,F],[488.8,3.5,F],[499.7,3.5,0],[501,3.5,0],[501,-.8,0],[492,-.8,0],[471.8,4.5,0],[470.3,6.8,0],[471.5,24.5,0]]
]
const eastUp=[
 [[266.6,24.5,0],[266.6,14,0],[285.4,10.5,0],[285.8,4.5,0],[307.5,-.8,0],[315,-.8,0],[327.8,3.5,0],[329,3.5,0],[342.6,3.5,F],[345.6,3.5,F],[345.6,-3.8,F]],
 [[359.2,24.5,0],[359.2,5.3,0],[361,3.8,0],[401,-.8,0],[408,-.8,0],[420,3.5,0],[421.5,3.5,0],[435.2,3.5,F],[438.2,3.5,F],[438.2,-3.8,F]],
 [[452.5,24.5,0],[452.5,4.5,0],[495.8,-.8,0],[501.8,-.8,0],[510,3.5,0],[511.4,3.5,0],[525.1,3.5,F],[528.5,2,F],[528.5,-3.8,F]]
]
const westDown=[
 [[31.3,72.4,F,.8],[31,74.4,F,.5],[29.7,76.3,F],[22.4,83.6,0],[21,85,0,.35],[20.8,87,0,1],[22.5,90,0],[34.5,90,0],[40.5,85.4,0],[51.8,85.4,0]],
 [[30.6,72.2,F,.7],[29.4,74.1,F,.35],[28.5,75.1,F],[21.2,82.4,0],[19.8,83.8,0,.35],[18,87,0],[-16.5,89.3,0],[-25.5,85.4,0],[-35,85.4,0]]
]
const westUp=[
 [[51.8,85.4,0],[40.5,85.4,0],[34,92,0],[19,92,0],[17,85,0],[20,81.2,0],[27.3,73.9,F],[28.9,72.5,F,.4],[30.4,70.8,F,.8]],
 [[-35,85.4,0],[-25.5,85.4,0],[-17,92,0],[12,92,0],[17,85,0],[20,81.2,0],[27.3,73.9,F],[28.9,72.5,F,.4],[30.4,70.8,F,.8]]
]
const passage=[[8.3,100,0],[8.3,197,0],[8.3,209,0]]
const south=[[34.8,75.4,F],[31,79.3,2.8],[29.8,80.5,2.8],[26,84.2,0],[20,92,0],...passage,[-23.3,228,0],[-23.3,258,0]]
const north=[[-56.6,258,0],[-56.6,228,0],[-30,211,0],[2,209,0],[8.3,209,0],[8.3,197,0],[8.3,142,0],[10.7,139.4,0],[12.4,139.4,0],[16.6,139.4,2.8],[18.4,139.4,2.8],[23,139.4,F],[25,141.6,F],[43,141.6,F],[45.3,136,F],[46,75,F],[42,72.5,F],[38,69.5,F],[32,68,F]]

// People per second at 130,000 participants.
const flows={
 east:[[630,0],[640,.12],[720,.2],[748,.3],[752,0],[842,0],[850,.45],[900,.15],[945,0]],
 west:[[842,0],[850,.4],[900,.12],[945,0]],
 across:[[660,0],[690,.3],[730,.9],[780,1],[840,.85],[900,.45],[940,.1],[955,0]],
 home:[[680,0],[720,.08],[780,.25],[840,.6],[900,1],[960,1]]
}
// The two sides of the stairs keep to their own doors: the west side turns for the West halls, the east side can carry on to the East halls.
const outer=[[-.8,-34,F,1.4],[-1.2,-25,F,1.4],[12,-10,F,1.3],[26,-5.6,F,1],[33,-5.6,F,.8],[46,-5,F,1.4],[60.2,5,F,1.3],[61.5,23,F,1.5],[50,36.5,F,1.4],[41.5,47,F,1.4],[33.5,65,F,1.6]]
const inner=[[2.6,-34,F,1.4],[3.4,-25,F,1.4],[14,-14.3,F,1.2],[31,-14.3,F,.8],[34.5,-15.6,F,.7],[39.5,-15.2,F,1],[45,-12,F,1.4]]
const inward=[...inner,[60,-6,F,1.4],[63.8,5,F,1.3],[65.5,23,F,1.5],[60,31,F,1.4],[53,37.5,F,1.3],[46.7,44.5,F,1.3],[46.3,52,F,1.3],[37.5,66,F,1.6]]
const eastward=eastDown.map(end=>[...inner,[62,-8,F,1.4],...bridge,...end])
const direct=back(bridge).slice(0,-1)
const routes=[
 ...eastDown.map(end=>[.5,'east',[...plaza,...bridge.slice(1),...end]]),
 ...eastUp.map(start=>[.5,'home',[...start,...direct,...station]]),
 ...westDown.map(end=>[.45,'west',[...plaza,...hub,...end]]),
 ...westUp.map(start=>[.35,'home',[...start,...back(hub),...station]]),
 [.5,'west',[...plaza,...hub,...south]],
 [.45,'home',[...north,[58,23,F],...station]],
 ...[0,1].map(i=>[.3,'across',[...westUp[i],...back(hub),...bridge,...eastDown[i*2]]]),
 [.3,'across',[...eastUp[0],...direct,[78,-10,F],...hub,...westDown[1]]],
 [.3,'across',[...eastUp[1],...direct,[78,-10,F],...hub,...south]],
 ...marches.map(path=>[0,'lot',path]),
 ...[deck,[...outer,...westDown[1]]].map(end=>[0,'promenade',[...climbs[0],...end]]),
 ...[...westDown,south].map(end=>[0,'promenade',[...climbs[1],...inward,...end]]),
 ...[deck,...westDown.map(end=>[...outer,...end])].map(end=>[0,'afternoon',[...climbs[0],...end]]),
 ...[[...inward,...south],...eastward].map(end=>[0,'afternoon',[...climbs[1],...end]]),
 ...descents.flatMap(path=>[...westDown,south].map(end=>[0,'circles',[...path,...end]])),
 ...shutters.map(path=>[0,'westCorporate',path]),
 [0,'southCorporate',crossing],
 [0,'bands',cafe]
]

// The venue floor data has a half-metre seam across the North Concourse.
const seam=(x,z,y)=>y===F&&x>162&&x<179&&Math.abs(x+z-107.5)<.8

function lay(points,open,margin=0){
 const line=[]
 for(let i=1;i<points.length;i++){
  const a=points[i-1],b=points[i],n=Math.max(1,Math.round(Math.hypot(b[0]-a[0],b[1]-a[1])))
  for(let k=0;k<n;k++)line.push([0,1,2].map(j=>a[j]+(b[j]-a[j])*k/n).concat(a[2]!==b[2]&&!a[3],a[3]||0))
 }
 line.push([...points.at(-1).slice(0,3),false,margin?points.at(-1)[3]:0])
 const near=(i,r,f)=>line.slice(Math.max(0,i-r),i+r+1).map(f)
 const mean=list=>list.reduce((n,v)=>n+v,0)/list.length
 const flat=(i,r)=>near(i,r,p=>p[3]).every(s=>!s)
 const path=line.map(([x,z,y,slope,wide],i)=>{
  if(i<3||i>line.length-4||!flat(i,3))return {x,z,y,slope,wide,climb:wide&&y!==line[i+1]?.[2]}
  const a=mean(near(i,3,p=>p[0])),c=mean(near(i,3,p=>p[1]))
  return open(a,c,y)?{x:a,z:c,y,slope,wide}:{x,z,y,slope,wide}
 })
 for(const [i,p] of path.entries()){
  const a=path[Math.max(0,i-1)],b=path[Math.min(path.length-1,i+1)],d=Math.hypot(b.x-a.x,b.z-a.z)||1
  p.u=(b.x-a.x)/d;p.v=(b.z-a.z)/d
  const side=sign=>{
   const at=w=>open(p.x+sign*p.v*w,p.z-sign*p.u*w,p.y)
   let from=0
   while(from<1.5&&!at(from))from+=.25
   let to=from
   while(to<4&&at(to+.25))to+=.25
   return [from,to]
  }
  const [start,left]=side(1),[skip,right]=side(-1)
  p.lo=start?start+.1:p.slope?-Math.min(.42,right):p.wide?-Math.min(p.wide,right):left<1.4?-(skip?0:Math.min(.35,right)):.35
  p.hi=p.slope?Math.min(.42,left):p.wide?Math.min(p.wide,left):left
 }
 return path.map((p,i)=>({...p,
  lo:Math.max(...path.slice(Math.max(0,i-1),i+2).map(q=>q.lo<0?Math.min(0,q.lo+margin):q.lo)),
  hi:Math.min(...path.slice(Math.max(0,i-1),i+2).map(q=>Math.max(0,q.hi-margin)))
 }))
}

const trails=streets.trails.flatMap(t=>t.both?[t,{...t,points:t.points.toReversed()}]:[t])
const paths=new WeakMap()
export function concourse(ground,participants=130000,winter=true,grounds){
 const open=(x,z,y)=>seam(x,z,y)||ground(x,z,y)
 const close=grounds?.close??960
 const walkable=(x,z,y)=>!grounds?.blocked(x,z,y,810)&&open(x,z,y)
 const cached=paths.get(ground)
 const base=cached?.base??routes.map(([,,points])=>lay(points,walkable))
 const extra=grounds&&(cached?.extra??trails.map(t=>lay(t.points,walkable,.17)))
 if(!cached||extra&&!cached.extra)paths.set(ground,{base,extra})
 const lanes=routes.map(([rate,flow],i)=>({rate:rate*participants/130000,flow,path:base[i],due:0}))
 if(extra)for(const [i,trail] of trails.entries()){
  const {rate,profile:flow}=trail
  const pulse=flow==='eastIn'||flow==='westIn'
  lanes.push({rate:rate*participants/130000,flow,trail,pulse,path:extra[i],due:0})
 }
 const passage=new Map()
 const sector=(x,z)=>Math.floor(x/5)*10000+Math.floor(z/5)
 for(const {trail,path} of lanes)if(trail)for(const p of path){
  const cell=sector(p.x,p.z)
  if(!passage.has(cell))passage.set(cell,[])
  passage.get(cell).push(p)
 }
 function reserved(x,z,y){
  const cell=sector(x,z)
  for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++){
   const steps=passage.get(cell+i*10000+j)
   if(!steps)continue
   for(const p of steps){
    if(Math.abs(p.y-y)>=1)continue
    const dx=x-p.x,dz=z-p.z,off=dx*p.v-dz*p.u
    if(Math.abs(dx*p.u+dz*p.v)<.87&&off>=p.lo-.58&&off<=p.hi+.58)return true
   }
  }
  return false
 }
 const people=[]
 let born=0,clock=-1,late=0,cells=new Map()
 const key=(x,z)=>Math.floor(x)*10000+Math.floor(z)
 function file(p){
  const id=key(p.x,p.z)
  if(!cells.has(id))cells.set(id,[])
  cells.get(id).push(p)
 }
 function around(x,z,y,each){
  for(let i=Math.floor(x-1);i<=Math.floor(x+1);i++)for(let j=Math.floor(z-1);j<=Math.floor(z+1);j++){
   for(const p of cells.get(i*10000+j)||[])if(Math.abs(p.y-y)<1&&each(p))return true
  }
  return false
 }
 function pose(p){
  const {path}=p.lane,i=Math.min(path.length-2,Math.floor(p.s)),t=Math.min(1,p.s-i),a=path[i],b=path[i+1]
  const mix=k=>a[k]+(b[k]-a[k])*t
  const u=mix('u'),v=mix('v'),d=Math.hypot(u,v)||1,lo=mix('lo'),off=lo+(Math.max(lo,mix('hi'))-lo)*p.lateral
  p.x=mix('x')+v/d*off;p.z=mix('z')-u/d*off;p.y=mix('y')
  p.u=u/d;p.v=v/d;p.slope=a.slope
 }
 function add(lane,s,seed=900000+born,lateral=noise(seed+5),gear=outfit(seed,winter,lane.flow==='home'||lane.flow==='across'||lane.trail&&!lane.pulse?haul(clock):0)){
  const p={lane,s,seed,gear,speed:1.05+.4*noise(seed+3),lateral,aim:noise(seed+5),phase:seed,held:0,squeeze:0,moving:true}
  pose(p);p.angle=Math.atan2(p.u,p.v)
  born++
  if(around(p.x,p.z,p.y,q=>Math.hypot(q.x-p.x,q.z-p.z)<.5))return false
  people.push(p);file(p)
  return p
 }
 function index(others=[]){
  cells=new Map()
  people.forEach(file)
  others.forEach(file)
 }
 function rate(lane,minute){
  if(lane.trail){
   if(minute>=close&&lane.flow!=='railOut'&&lane.flow!=='walk')return 0
   const tide=lane.pulse?.48+1.65*Math.max(0,Math.sin((minute+lane.path.length*.006)*Math.PI*.4)):1
   return lane.rate*curve(streets.profiles[lane.flow],minute)*tide*(minute>=close?Math.exp(-late/72):1)
  }
  if(minute<630||!flows[lane.flow])return 0
  return lane.rate*curve(flows[lane.flow],minute)*(minute>=960?Math.exp(-((minute-960)*60+late)/90):1)
 }
 function fill(minute){
  people.length=0;for(const g of Object.values(gates))g.files.length=0
  cells=new Map();late=0
  for(const lane of lanes){
   lane.due=0
   if(minute>=close&&lane.flow!=='railOut'&&lane.flow!=='walk'&&lane.flow!=='home')continue
   if(!lane.trail&&(minute<630||!lane.rate))continue
   for(let s=noise(born+lane.path.length)*4;s<lane.path.length-1;){
    // Nobody can have walked further than the time since doors opened allows.
    const r=rate(lane,minute-s/72)
    if(r<.02){s+=5;continue}
    const gap=1.2/r*(.4+1.2*noise(born+77))
    if(add(lane,s))s+=gap
    else s+=.4
   }
  }
 }
 function tick(minute,dt,view,traffic=()=>false,others=[],arrive=()=>{},roads){
  const jumped=clock<0||Math.abs(minute-clock)>2
  clock=minute
  if(jumped)fill(minute)
  if(minute>=close)late+=dt
  index(others)
  for(const lane of lanes){
   lane.due+=dt*rate(lane,minute)
   while(lane.due>=1){lane.due--;add(lane,0)}
  }
  for(const p of people){
   const {path}=p.lane,near=Math.hypot(p.x-view.x,p.z-view.z)<72,{leader}=p
   let step=dt*(p.slope?.55:p.speed)
   p.moving=true
   if(leader&&(leader.gone||leader.lane!==p.lane&&leader.s>p.fork))p.leader=null
   if(roads?.waiting(p))p.moving=false
   else if(p.leader){
    step=Math.max(0,Math.min(step,leader.s-p.s-.8));p.moving=step>.001
   }else if((near||roads?.approaching(p))&&(p.squeeze-=dt)<=0){
    const ahead=q=>{
     if(q===p)return false
     const dx=q.x-p.x,dz=q.z-p.z,d=Math.hypot(dx,dz)
     return d<.56&&dx*p.u+dz*p.v>.35*d
    }
    if(around(p.x,p.z,p.y,ahead)||p.y<.1&&traffic(p.x+p.u*.2,p.z+p.v*.2,p.gear,p.angle)){
     p.moving=false;p.held+=dt
     if(p.held>.35)p.aim=noise(p.seed+Math.floor(p.s*3)+Math.floor(p.held*2))
     if(p.held>2.5&&!roads?.approaching(p)){p.squeeze=.8;p.held=0}
    }else p.held=Math.max(0,p.held-dt)
   }
   if(p.moving)p.s+=path[Math.floor(p.s)].climb?step*.78:step
   const drift=Math.max(-.35*dt,Math.min(.35*dt,p.aim-p.lateral))
   if(!p.slope)p.lateral+=drift
   if(p.s>=path.length-1){p.gone=true;if(!p.lane.trail)arrive(p);continue}
   pose(p)
   const turn=Math.atan2(p.u,p.v)-p.angle
   p.angle+=Math.atan2(Math.sin(turn),Math.cos(turn))*Math.min(1,6*dt)
   if(p.slope)p.moving=false
   else if(p.moving)p.phase+=step*7
  }
  for(let i=people.length-1;i>=0;i--)if(people[i].gone)people.splice(i,1)
 }
 // Past the wristband check the rows loosen into files, each person following the one ahead.
 function gate(flow,fork,groups,pick,wide=8){
  const files=[],routed=lanes.filter(l=>l.flow===flow)
  const total=groups.at(-1)[1]
  const spot=k=>{const [a,b]=groups.find(g=>k<g[1]);return (k-a+.5)/(b-a)}
  const settle=(p,k)=>{p.leader=files[k];files[k]=p;p.fork=fork;p.aim=spot(k)+.05*(noise(p.seed+8)-.5);p.speed=1.28+.15*noise(p.seed+3)}
  function prime(rate,minutes,more=true){
   if(!more)return
   files.length=0
   for(let i=0,s=Math.min(Math.max(...routed.map(l=>l.path.length))-3,minutes*76);s>2;i++,s-=1.3/rate){
    const k=i*(total>4?3:1)%total,seed=900000+born,lane=routed[pick(k,seed)]
    if(s>lane.path.length-3){born++;continue}
    const p=add(lane,s,seed,spot(k))
    if(p)settle(p,k)
   }
  }
  function enter(x,z,seed,side){
   const [start,end]=groups.find(g=>(side+.5)*total/wide<g[1]),p=routed[pick(start,seed)].path[1],lateral=((x-p.x)*p.v-(z-p.z)*p.u-p.lo)/(p.hi-p.lo)
   let best=-1,closest=Infinity
   for(let k=start;k<end;k++){
    const last=files[k],d=Math.abs(spot(k)-lateral)
    if(d<closest&&!(last&&!last.gone&&last.s<1.8)){closest=d;best=k}
   }
   if(best<0)return false
   const m=merge(routed[pick(best,seed)],1,x,z,seed,undefined,false)
   if(m)settle(m,best)
   return m
  }
  return {files,prime,enter}
 }
 const gates={
  // Six files turn into East 3 and spread over East 1-3. Two carry on to East 7.
  lot:gate('lot',60,[[0,6],[6,8]],(k,seed)=>k>5?3:noise(seed+21)<.45?0:noise(seed+22)<.55?1:2),
  // Four files climb each side of the stairs, then head for the corporate booths, West 1-2 or the South halls.
  promenade:gate('promenade',224,[[0,4],[4,8]],(k,seed)=>k<4?+(noise(seed+21)>.8):2+[.4,.6,1].findIndex(v=>noise(seed+21)<v)),
  // In the afternoon the West side is the only way in, so many carry on over the bridge to the East halls.
  afternoon:gate('afternoon',224,[[0,4],[4,8]],(k,seed)=>(k>3?3:0)+(k>3?[.25,.5,.75,1]:[.38,.69,1]).findIndex(v=>noise(seed+21)<v)),
  circles:gate('circles',62,[[0,2],[2,4],[4,6]],(k,seed)=>(k>>1)*3+[.35,.65,1].findIndex(v=>noise(seed+21)<v),4),
  westCorporate:gate('westCorporate',99,[[0,2],[2,4]],k=>k>>1,4),
  southCorporate:gate('southCorporate',99,[[0,4]],()=>0,4),
  bands:gate('bands',99,[[0,4]],()=>0)
 }
 // Someone who has just walked out of a hall carries on towards the station.
 function join(x,z,seed,gear){
  let best=5,at
  for(const lane of lanes)if(lane.flow==='home')for(let s=2;s<Math.min(130,lane.path.length);s++){
   const p=lane.path[s],d=p.y<.1?Math.hypot(p.x-x,p.z-z):9
   if(d<best){best=d;at=[lane,s]}
  }
  return at?merge(...at,x,z,seed,gear):false
 }
 function merge(lane,s,x,z,seed,gear,shift=true){
  const p=lane.path[s],off=(x-p.x)*p.v-(z-p.z)*p.u
  const lateral=Math.max(0,Math.min(1,(off-p.lo)/Math.max(.1,p.hi-p.lo)))
  for(const step of shift?[0,.6,-.6,1.2]:[0]){
   const p=add(lane,s+step,seed,lateral,gear)
   if(p)return p
  }
  return false
 }
 function crowding(x,z,y){
  let sum=0
  around(x,z,y,p=>{
   const d=Math.hypot(p.x-x,p.z-z)||.001
   sum+=Math.max(0,1-d/(1.35+reach(p.gear,p.angle,(x-p.x)/d,(z-p.z)/d)))
  })
  return sum
 }
 return {tick,people,lanes,join,gates,crowding,reserved}
}
