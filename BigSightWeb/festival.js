import {daylight} from './daylight.mjs'
import {pedestrian,advanceTraffic} from './traffic.mjs'
import {visitors} from './visitors.mjs'
import {concourse} from './concourse.mjs'
import {printShop} from './prints.js'
import {roadTraffic} from './road-traffic.mjs'
import {lot} from './lot.mjs'
import {grounds,advanceCounter} from './grounds.mjs'
import {t,onLanguage} from './locale.mjs'
import {promenade,afternoon} from './promenade.mjs'
import {bands,rooftop} from './rooftop.mjs'
import {lineView} from './line-view.js'
import {outfit,reach,haul} from './outfits.mjs'
import {cameras} from './cameras.mjs'
import {overflow} from './wall-queue.mjs'
import {visitorTarget,density,crossings,activityScale,pace,hallFloors,openAisles} from './hall-density.mjs'
import {crowd,noise,look,mass} from './crowd.js'
import * as T from 'three'
import {baseline,readCounts,admission,demand,closing,floorPlan,halls} from './comiket.mjs'

const $=id=>document.getElementById(id)
const clock=m=>[Math.floor(m/60),Math.floor(m%60)].map(n=>String(n).padStart(2,'0')).join(':')
const covers=[0xfeaecc,0x5fcace,0x747ecc,0xf79a62,0xede1c5]
const key=(x,z)=>Math.floor(x/4)*10000+Math.floor(z/4)

export function festival(scene,world,go,solid,onGround=()=>true){
 const dialog=$('event'),button=$('comiket'),pacer=$('speed'),eyes=$('cameras')
 let watching=0,imported=()=>t('Missing counts use a simulated popularity based on placement. Optional CSV columns are wcid,count.')
 const group=new T.Group(),cube=new T.BoxGeometry(),paint=new T.MeshLambertMaterial()
 scene.add(group)
 const rim=new T.CylinderGeometry(.5,.5,1,14).rotateX(Math.PI/2)
 const contact=new T.CircleGeometry(.45,24).rotateX(-Math.PI/2)
 const colors=new T.BufferAttribute(new Float32Array(contact.attributes.position.count*4),4)
 for(let i=0;i<colors.count;i++)colors.setXYZW(i,1,1,1,i===0?1:0)
 contact.setAttribute('color',colors)
 const shade=new T.MeshBasicMaterial({color:0x17151a,vertexColors:true,transparent:true,opacity:.52,depthWrite:false})
 const transform=new T.Object3D(),tint=new T.Color()
 let active=false,waiting=false,day,minute,entry,example,selected,paid,anchor,previous=0
 const roll=()=>1+.15*(Math.random()-Math.random())
 let packing=1.55,participants=150000,variation=roll(),pressure=1,side=0,counts=new Map(),runCounts,revision=0
 let speed=1,flow,roads,vehicles,wheels,prints,parks=[],site,past={},eventGrounds,exhibitors=[]
 // A refresh covers five event minutes, so its changes are spread over that long.
 const spread=()=>300/speed-2
 let servedAt,plans=[],grid=new Map(),moving=[],batch,actors,origin,chosen
 const labels=new Map(),visibleLabels=new Set(),panel=new T.PlaneGeometry()
 function plate(label,x,y,z,width,color='#135a4b',yaw){
  const fixed=yaw!==undefined,id=String(fixed)+color+label
  visibleLabels.add(id)
  if(!labels.has(id)){
   const canvas=document.createElement('canvas')
   canvas.width=384;canvas.height=128
   const c=canvas.getContext('2d')
   c.fillStyle=typeof color==='number'?'#'+color.toString(16).padStart(6,'0'):color;c.fillRect(0,0,384,128)
   c.fillStyle='white';c.textAlign='center';c.font='bold 86px sans-serif'
   c.fillText(label,192,96,366)
   const map=new T.CanvasTexture(canvas);map.colorSpace=T.SRGBColorSpace
   labels.set(id,fixed?new T.MeshBasicMaterial({map}):new T.SpriteMaterial({map}))
  }
  const sign=fixed?new T.Mesh(panel,labels.get(id)):new T.Sprite(labels.get(id))
  if(fixed)sign.rotation.y=yaw
  sign.scale.set(width,width/3,1);sign.position.set(x,y,z);group.add(sign)
  return sign
 }
 function mesh(n,shape=cube,material=paint){
  const m=new T.InstancedMesh(shape,material,n)
  m.count=0;m.frustumCulled=false;group.add(m)
  return m
 }
 function box(x,y,z,w,h,d,color,angle=0){
  if(batch.count===batch.instanceMatrix.count)batch=mesh(4096)
  instance(batch,x,y,z,w,h,d,color,angle)
 }
 function instance(batch,x,y,z,w,h,d,color,angle){
  transform.position.set(x,y,z);transform.scale.set(w,h,d);transform.rotation.y=angle
  transform.updateMatrix()
  batch.setMatrixAt(batch.count,transform.matrix)
  batch.setColorAt(batch.count++,tint.setHex(color))
 }
 let simulation,tracked,tracking=false,pin,winter=true,guests=[]
 let vendors,passersby,lines=[]
 function blockLabel(b,index){return b.block+String(b.n).padStart(2,'0')+'ab'[index]}
 function line(b,count,seconds,index){
  const {x,z,dx,dz,seed}=b
  const sign=index?1:-1,slots=[],label=blockLabel(b,index)
  const held=[label,...[0,1,2,3].map(j=>label+j)].reduce((n,id)=>n+(past.live&&past.lines.get(id)?.members.length||0),0)
  const size=Math.max(count,held),split=b.wall&&size>=18
  const beside={x:x-dz*1.8*sign,z:z+dx*1.8*sign}
  const corner=b.end&&!grid.get(key(beside.x,beside.z))?.some(o=>Math.hypot(o.x-beside.x,o.z-beside.z)<.4)
  const turn=seed%2?1:-1
  let distance=.44
  function extend(limit){
   for(let i=slots.length;i<limit;i++){
    const offset=.92+.16*noise(seed+i),bent=corner&&distance>2.1
    const f=bent?offset+turn*(distance-2.1):offset,along=(bent?2.1+.16*noise(seed+i):distance)*sign
    const a=x+dx*f-dz*along,c=z+dz*f+dx*along
    if(blocked(a,c,0)||solid(a,c,0)||occupied(a,c))break
    slots.push({a,c,angle:!i?Math.atan2(-dx,-dz):bent?Math.atan2(-turn*dx,-turn*dz):Math.atan2(dz*sign,-dx*sign)})
    distance+=.68+.16*noise(seed-i)
   }
  }
  extend(split?6:size)
  const rows=split?overflow(b,size-slots.length,floors,(a,c)=>!solid(a,c,0)&&!blocked(a,c,0)&&onGround(a,c)&&!occupied(a,c)):[]
  if(split&&!rows.length)extend(size)
  if(!slots.length)return 0
  const tail=slots.at(-1)
  const marker=rows.length?plate('列途中',tail.a,2.08,tail.c,.95,'#98373d'):slots.length>=4?plate('最後尾',tail.a,2.08,tail.c,.89,'#98373d'):null
  const inner={slots,marker,seed,seconds,space:b.ids[index],id:label,want:count}
  add(inner)
  if(rows.length){
   const tail=rows.at(-1).at(-1),[u,v]=rows.gate
   const marker=plate(label+' 最後尾',tail.a,2.35,tail.c,2.1,'#98373d')
   inner.gate=[{x:u-dx*1.3,z:v-dz*1.3},{x:u+dx*1.6,z:v+dz*1.6}]
   inner.outer=[]
   for(let j=0;j<4;j++){
    const lane=rows.map(row=>row[j]).filter(Boolean)
    if(!lane.length)continue
    const l={gate:inner.gate,slots:lane,marker:lane.at(-1)===tail?marker:null,seed:seed+j*137,seconds:seconds*4,outdoor:b,index,id:label+j,want:Math.ceil((count-slots.length-j)/4)}
    inner.outer.push(l);add(l)
   }
  }
  return slots.length
 }
 const taken=new Map()
 function add(l){
  lines.push(l)
  for(const p of l.slots){
   const id=cellKey(p.a,p.c)
   if(!taken.has(id))taken.set(id,[])
   taken.get(id).push(p)
  }
 }
 function occupied(x,z){
  for(let i=-1;i<2;i++)for(let j=-1;j<2;j++){
   if(taken.get(cellKey(x+i,z+j))?.some(p=>(p.a-x)**2+(p.c-z)**2<.4))return true
  }
  return false
 }
 function clear(){
  for(const obj of group.children)if(obj.isInstancedMesh)obj.dispose()
  group.clear();taken.clear();distant=[];guests=[];positions.clear();visibleLabels.clear();moving=[];lines=[];anchor=null;actors=null
 }
 function releaseLabels(){
  for(const [id,material] of labels)if(!visibleLabels.has(id)){
   material.map.dispose();material.dispose();labels.delete(id)
  }
 }
 function blocked(x,z,y){
  if(!active)return false
  if(eventGrounds.blocked(x,z,y,minute))return true
  if(y>1||y< -1)return false
  for(const b of grid.get(key(x,z))||[]){
   const a=x-b.x,c=z-b.z,f=a*b.dx+c*b.dz
   if(f> -1.32&&f<.68&&Math.abs(a*b.dz-c*b.dx)<1.14)return true
  }
  return false
 }
 function furnish(b){
  const {x,z,dx,dz,seed,block,n}=b
  function part(f,s,y,w,h,d,color){
   box(x+dx*f-dz*s,y,z+dz*f+dx*s,dx?d:w,h,dx?w:d,color)
  }
  const focus=b===selected,range=Math.hypot(x-anchor.x,z-anchor.z),yaw=Math.atan2(dx,dz)
  const shops=[0,1].map(i=>{
   if(focus&&side===i&&example)return {}
   const {sold,pack}=closing(b,i,runCounts)
   return {sold:minute>=sold,packed:minute>=pack}
  })
  b.packed=shops.every(s=>s.packed)
  part(0,0,.675,1.8,.05,.45,0xe0c9a6)
  if(!b.packed){
   part(.215,0,.416,1.78,.57,.04,covers[seed%5])
   if(range<19){
    part(0,0,.707,1.78,.016,.45,covers[seed%5])
    part(.239,0,.205,1.78,.031,.012,0xf2ede9)
    part(-.24,0,.158,.49,.31,.37,0xb68a61)
    part(-.24,0,.315,.082,.009,.37,0xe3c59a)
   }
  }
  for(const side of [-1,1]){
   const {sold,packed}=shops[side>0?1:0]
   part(0,.73*side,.325,.055,.65,.39,0x66666a)
   if(packed)part(0,.44*side,.73,.43,.06,.43,0x466487)
   else if(!solid(x-dx*.8-dz*.44*side,z-dz*.8+dx*.44*side,0)){
    part(-.72,.44*side,.44,.43,.06,.43,0x466487)
    part(-.93,.44*side,.68,.43,.39,.055,0x466487)
    for(const leg of [-1,1])part(-.72,.44*side+.18*leg,.22,.03,.44,.36,0x636769)
   }
   if(packed)continue
   const u=side*.44
   if(range<14||focus){
    part(.217,u,.794,.31,.145,.026,0xfffbef)
    const price=['¥500','¥700','¥800','¥1000'][(seed+(side>0?1:0))%4]
    plate(sold?'完売':price,x+dx*.234-dz*u,.797,z+dz*.234+dx*u,.3,sold?'#98373d':'#28384d',yaw)
   }
   for(let i=0;i<(sold?1:2);i++){
    const a=side*(.26+i*.34),h=sold?.016:.043+.134*noise(seed+side+i*7),color=covers[(seed+i+(side>0?2:4))%5]
    part(-.015,a,.72+h/2,.23,h,.31,range<20?0xf5eddb:color)
    if(range>=20)continue
    part(-.015,a,.725+h,.236,.009,.315,color)
    part(-.015,a+.109,.72+h/2,.019,h,.314,color)
    const print=Math.floor(noise(seed*41+side*17+i)*24)
    prints.put(print,x-dx*.015-dz*a,.732+h,z-dz*.015+dx*a,.227,yaw,true)
   }
  }
  if((seed%3===0||focus)&&!b.packed){
   const along=focus?(side?-.62:.62):0
   part(-.157,along,1.05,.43,.68,.041,covers[(seed+1)%5])
   if(range<21){
    part(-.132,along,1.083,.38,.55,.012,0xfff4e8)
    const art=Math.floor(noise(seed*41+(focus&&side?17:-17))*24)
    prints.put(art,x-dx*.118-dz*along,1.084,z-dz*.118+dx*along,.365,yaw)
    plate('新刊',x-dx*.116-dz*along,1.344,z-dz*.116+dx*along,.225,0x98373d,yaw)
   }
  }
  if(minute>=450&&b.ids[0])for(const sign of [-1,1]){
   const a=x-dx*.7-dz*.44*sign,c=z-dz*.7+dx*.44*sign
   if(!shops[sign>0?1:0].packed&&(noise(seed*3+sign)<.85||focus)&&!solid(a,c,0)){
    vendors.person(a,0,c,Math.atan2(dx,dz),seed*3+sign,0,'sit',Math.hypot(x-anchor.x,z-anchor.z)<12)
   }
  }
  if((focus||seed%11===0)&&!b.packed){
   const u=focus?(side?-.63:.63):.59
   part(-.142,u,1.174,.021,.94,.021,0x535869)
   plate(block+' '+String(n).padStart(2,'0')+(focus?'ab'[side]:''),x-dx*.12-dz*u,1.65,z-dz*.12+dx*u,.52,focus?'#0f62fe':'#272b39',yaw)
  }
  if(minute<630||minute>=960||!b.ids[0])return 0
  let queued=0
  for(const index of [0,1]){
   const chosenSide=focus&&side===index
   const {count,seconds,interest}=demand(b,minute,chosenSide?example:0,index,runCounts,pressure)
   if(count&&(chosenSide||interest!==undefined||b.wall||count>1)){
    queued+=line(b,count,seconds,index)
   }
  }
  return queued
 }
 const floors=hallFloors(world.areas)
 const indoors=(x,z)=>floors.some(f=>x>=f.left&&x<=f.right&&z>=f.top&&z<=f.bottom&&f.inside(x,z))
 const positions=new Map()
 const cellKey=(x,z)=>Math.floor(x)*10000+Math.floor(z)
 let distant=[],turn=0,rebuilt=0
 function walkSpeed(x,y,z,speed){
  if(!active)return speed
  if(y< -1)return speed
  let nearby=0
  for(const p of exhibitors)if(p.visible!==false&&Math.abs(p.y-y)<1&&Math.abs(p.x-x)<1.7)nearby+=Math.max(0,1-Math.hypot(p.x-x,p.z-z)/1.6)
  if(y>1)return pace(speed,nearby+flow.crowding(x,z,y))
  for(let i=Math.floor(x-1.6);i<=Math.floor(x+1.6);i++){
   for(let j=Math.floor(z-1.6);j<=Math.floor(z+1.6);j++){
    for(const [a,c,gear,angle] of positions.get(i*10000+j)||[]){
     const d=Math.hypot(a-x,c-z)||.001
     const size=gear?reach(gear,angle,(x-a)/d,(z-c)/d):.25
     nearby+=Math.max(0,1-d/(1.35+size))
    }
   }
  }
  return pace(speed,nearby)
 }
 function file(point){
  const id=cellKey(...point)
  if(!positions.has(id))positions.set(id,[])
  positions.get(id).push(point)
 }
 function unfile(point){
  const cell=positions.get(cellKey(...point))
  cell.splice(cell.indexOf(point),1)
 }
 function reserve(a,c,gear,angle){
  const point=[a,c,gear,angle]
  file(point)
  return point
 }
 function overlaps(a,c,gear,angle,walking=false,from){
  const gap=walking?-.095:packing>1?-.035:.055
  for(let i=Math.floor(a-1.2);i<=Math.floor(a+1.2);i++){
   for(let j=Math.floor(c-1.2);j<=Math.floor(c+1.2);j++){
    for(const [x,z,other,facing] of positions.get(i*10000+j)||[]){
     const dx=x-a,dz=z-c,d2=dx*dx+dz*dz
     if(d2>1.44||from&&d2>(x-from[0])**2+(z-from[1])**2)continue
     if(d2<.16)return true
     const d=Math.sqrt(d2),u=dx/d,v=dz/d
     if(d<reach(gear,angle,u,v)+(other?reach(other,facing,-u,-v):.28)+gap)return true
    }
   }
  }
  return false
 }
 const spot=(id,a,c)=>id+'/'+Math.round(a*100)+'/'+Math.round(c*100)
 function staff(l,earlier){
  const {slots,seed}=l,last=earlier.live&&earlier.lines.get(l.id)
  const known=earlier.live&&Math.hypot(slots[0].a-earlier.anchor.x,slots[0].c-earlier.anchor.z)<66
  l.members=last?last.members:known?[]:slots.map((p,i)=>({point:[p.a,p.c,outfit(seed+i,winter,haul(minute)),p.angle],seed:seed+i,phase:0}))
  l.due=last?last.due:minute+l.seconds/60*noise(seed+3)
  l.members.forEach(m=>file(m.point))
 }
 function settle(l){
  while(l.members.length>l.slots.length){
   const m=l.members.pop(),lane=l.outer?.reduce((a,b)=>b.members.length<a.members.length?b:a)
   if(lane&&lane.members.length<lane.slots.length){
    m.via=walk(m.point,l.gate[1]).concat(l.gate[0]);lane.members.push(m)
   }else if(l.outdoor)disperse(m,l)
   else stroll(m)
  }
 }
 function walk([x,z],to){
  const from={x,z}
  if(simulation.segment(from,to))return [to]
  const search=simulation.route(from,to)
  let step
  do step=search.next();while(!step.done)
  return step.value||[to]
 }
 function stroll(head){
  const m=pedestrian(head.point,1,0,head.seed,true,indoors)
  m.angle=head.point[3];m.phase=head.phase;m.leaving=noise(head.seed+minute)<.3;m.delay=0
  moving.push(m)
 }
 function disperse(head,l){
  const m=pedestrian(head.point,1,0,head.seed,true),{angle}=l.slots[0]
  m.angle=head.point[3];m.phase=head.phase;m.leaving=true;m.delay=0;m.at=0
  m.path=[{x:m.point[0]-30*Math.sin(angle),z:m.point[1]-30*Math.cos(angle)}]
  moving.push(m)
 }
 function serve(l){
  const head=l.members.shift()
  if(l.outdoor)disperse(head,l)
  else stroll(head)
 }
 function recruit(l){
  const {a,c,angle}=l.slots[l.members.length]
  const lane=l.outer?.filter(o=>o.members.length&&!o.members[0].via).reduce((a,b)=>!a||b.members.length>a.members.length?b:a,null)
  if(lane){
   const m=lane.members.shift()
   m.via=[...l.gate,...walk([l.gate[1].x,l.gate[1].z],{x:a,z:c})]
   l.members.push(m)
   return
  }
  const source=l.outdoor?l.gate[1]:{x:a,z:c}
  let from=moving,best,closest=l.outdoor?100:49
  for(const list of [moving,...distant.map(d=>d.people)])for(const m of list){
   if(m.path||m.leaving||m.hidden)continue
   const d=(m.point[0]-source.x)**2+(m.point[1]-source.z)**2
   if(d<closest&&simulation.segment({x:m.point[0],z:m.point[1]},source)){closest=d;best=m;from=list}
  }
  if(best)from.splice(from.indexOf(best),1)
  else if(!l.outdoor)return
  const seed=l.seed+Math.floor(minute*60)
  const route=best?[]:simulation.exit(source,seed,true)?.reverse()||[]
  while(route.length>1&&Math.hypot(route[1].x-anchor.x,route[1].z-anchor.z)>68)route.shift()
  const start=route.shift()||source
  const m=best?{point:best.point,seed:best.seed,phase:best.phase}:{point:[start.x,start.z,outfit(seed,winter,haul(minute)),angle],seed,phase:0}
  if(!best)file(m.point)
  if(l.outdoor){
   // Out through the shutter, round the front of the line and along its open side to the tail.
   const [out,inside]=l.gate,d=Math.hypot(out.x-inside.x,out.z-inside.z),u=(out.x-inside.x)/d,v=(out.z-inside.z)/d
   const ahead=1.3,x=out.x+ahead*Math.sin(angle),z=out.z+ahead*Math.cos(angle)
   const depth=(a-out.x)*u+(c-out.z)*v
   const via=[inside,out,{x,z},{x:x+u*4.2,z:z+v*4.2},{x:a+u*(4.2-depth),z:c+v*(4.2-depth)}]
   m.via=route.concat(via.filter((p,i)=>i<2||!solid(p.x,p.z,0)&&onGround(p.x,p.z)))
  }
  l.members.push(m)
 }
 function turnTo(point,angle,dt){
  const delta=angle-point[3]
  point[3]+=Math.atan2(Math.sin(delta),Math.cos(delta))*Math.min(1,7*dt)
 }
 function work(l,dt){
  const {members,slots,space,seconds}=l,queue=space&&simulation?.queues.get(space)
  const want=minute>=960?0:Math.min(slots.length,queue?queue.ahead:l.want)
  if(minute>=960||queue&&members.length>want)while(members.length>want)serve(l)
  else if(!l.outdoor&&minute>=l.due){
   if(members.length)serve(l)
   l.due=minute+seconds/60
  }
  l.rest=(l.rest||0)-dt
  if(!queue&&members.length<want&&l.rest<=0){recruit(l);l.rest=1.2/Math.min(4,speed)}
  for(const [i,m] of members.entries()){
   const slot=slots[Math.min(i,slots.length-1)],{angle}=slot,p=m.point
   const to=m.via?{a:m.via[0].x,c:m.via[0].z}:slot
   const dx=to.a-p[0],dz=to.c-p[1],d=Math.hypot(dx,dz)
   if(m.via&&d<.25){
    m.via.shift()
    if(!m.via.length)m.via=null
    continue
   }
   m.walking=d>.04
   if(!m.walking){turnTo(p,angle,dt);continue}
   const step=Math.min(d,dt*1.15)
   unfile(p)
   p[0]+=dx/d*step;p[1]+=dz/d*step;m.phase+=step*7.5
   file(p);turnTo(p,d>.5?Math.atan2(dx,dz):angle,dt)
  }
 }
 // Someone arriving along the concourse takes the place of the next person due through that door.
 function arrive(p){
  if(p.y>.1||!simulation||Math.hypot(p.x-anchor?.x,p.z-anchor?.z)>66)return
  for(const list of [moving,...distant.map(d=>d.people)])for(const m of list){
   if(!m.hidden)continue
   const goal={x:m.point[0],z:m.point[1]}
   m.route??=simulation.exit(goal,m.seed,true)||[]
   const door=m.route.at(-2)
   if(!door||Math.hypot(door.x-p.x,door.z-p.z)>7)continue
   m.path=m.route.slice(0,-2).reverse().concat(goal)
   m.hidden=false;m.at=m.delay=0;m.seed=p.seed;m.angle=p.angle
   Object.assign(m.point,[p.x,p.z,p.gear,p.angle])
   file(m.point)
   return
  }
 }
 function commute(m,dt){
  const p=m.point
  m.walking=false
  if(m.hidden){
   if((m.delay-=dt)>0)return
   const goal={x:p[0],z:p[1]},path=simulation.exit(goal,m.seed,true)
   m.hidden=false;m.delay=0
   if(path){
    path.reverse().push(goal)
    while(path.length>2&&Math.hypot(path[1].x-anchor.x,path[1].z-anchor.z)>68)path.shift()
    p[0]=path[0].x;p[1]=path[0].z;m.path=path;m.at=1
   }
   file(p)
   if(!path)return
  }
  if(!m.path){
   if((m.delay-=dt)>0)return false
   m.path=simulation.exit({x:p[0],z:p[1]},m.seed);m.at=0;m.delay=0
   if(!m.path){m.delay=2;return false}
  }
  const to=m.path[m.at],dx=to.x-p[0],dz=to.z-p[1],d=Math.hypot(dx,dz)
  const last=m.at===m.path.length-1
  const next=m.path[m.at+1]
  if(d<(last&&m.leaving?.6:m.careful?.12:.3)||next&&!m.careful&&d<1.8&&simulation.segment({x:p[0],z:p[1]},next)){
   if(!last)m.at++
   else if(m.leaving){m.gone=true;flow.join(p[0],p[1],m.seed,p[2])}
   else{m.path=null;m.delay=0;m.wait=0;m.heading=p[3]}
   return
  }
  const free=(a,c)=>!blocked(a,c,0)&&!solid(a,c,0),heading=Math.atan2(dx,dz)
  const step=Math.min(d,dt*m.speed*1.1/(1+p[2].padding))
  const squeeze=m.delay>.5
  for(const turn of [0,.6,-.6,1.2,-1.2]){
   const yaw=heading+turn*m.passing,far=step*(squeeze ? .7 : turn ? .8 : 1)
   const a=p[0]+Math.sin(yaw)*far,c=p[1]+Math.cos(yaw)*far
   if(!free(a,c)||!squeeze&&overlaps(a,c,p[2],yaw,true,p))continue
   unfile(p);p[0]=a;p[1]=c;file(p)
   turnTo(p,yaw,dt);m.angle=p[3];m.phase+=far*7.5;m.walking=true
   m.delay=turn||squeeze?m.delay+dt*.25:Math.max(0,m.delay-dt)
   break
  }
  if(!m.walking)m.delay+=dt
  m.stuck=m.walking?0:(m.stuck||0)+dt
  if(m.stuck<3)return
  m.stuck=m.delay=0;m.careful=true
  m.tries=(m.tries||0)+1
  if(m.leaving&&(m.tries>8||last&&!indoors(p[0],p[1])))m.gone=true
  else if(m.leaving&&indoors(p[0],p[1])){m.path=null;m.delay=1.5}
  else if(indoors(p[0],p[1])){m.path=null;m.wait=0}
  else m.at=Math.min(m.at+1,m.path.length-1)
 }
 function populate(near,queued,earlier){
  for(const l of lines)staff(l,earlier)
  lines.forEach(settle)
  if(earlier.live)for(const [id,l] of earlier.lines)if(!lines.some(o=>o.id===id)){
   for(const m of l.members){
    if(Math.hypot(m.point[0]-anchor.x,m.point[1]-anchor.z)>66)continue
    file(m.point)
    if(l.outdoor)disperse(m,l)
    else stroll(m)
   }
  }
  const tables=near.filter(b=>b.ids[0])
  const targets=tables.map(b=>visitorTarget(b,minute,participants)*packing*(b.packed?.4:1))
  const total=targets.reduce((sum,n)=>sum+n,0)
  const scale=total?Math.max(0,1-queued/total):0
  const lanes=total?plans.flatMap(p=>p.lanes.filter(l=>Math.hypot(l.x-anchor.x,l.z-anchor.z)<68)):[]
  const outer=total?openAisles(floors,near,anchor.x,anchor.z,packing>1?.69:.83):[]
  turn=0
  distant=Array.from({length:5},()=>({people:[],elapsed:0}))
  const kept=new Map(),claimed=new Set()
  const within=([a,c])=>Math.hypot(a-anchor.x,c-anchor.z)<68
  const departing=[]
  for(const m of earlier.live?earlier.people:[]){
   if(!within(m.point))continue
   if(!m.hidden)file(m.point)
   if(m.leaving||!m.spawn)departing.push(m)
   else kept.set(m.spawn,m)
  }
  let leader
  function assign(m){
   if(Math.hypot(m.point[0]-anchor.x,m.point[1]-anchor.z)<22)moving.push(m)
   else distant[turn++%distant.length].people.push(m)
   claimed.add(m)
  }
  function place(a,c,dx,dz,id,walk,inside){
   const spawn=spot(id,a,c)
   if(kept.has(spawn)){assign(kept.get(spawn));return true}
   const gear=outfit(id,winter,haul(minute)),dir=noise(id+43)<.5?1:-1
   const angle=walk?Math.atan2(-dz*dir,dx*dir):Math.atan2(-dx,-dz)
   if(blocked(a,c,0)||solid(a,c,0)||overlaps(a,c,gear,angle,packing>1)||!simulation.reachable({x:a,z:c}))return false
   if(Math.hypot(a-anchor.x,c-anchor.z)<.49&&Math.abs(anchor.y)<1)return false
   const point=[a,c,gear,angle]
   const arriving=earlier.live&&Math.hypot(a-earlier.anchor.x,c-earlier.anchor.z)<66
   const pair=walk&&!arriving&&leader&&Math.hypot(leader.point[0]-a,leader.point[1]-c)<1.65&&noise(id+87)<.35
   const m=pedestrian(point,dx,dz,id,walk,inside,pair?leader:null)
   m.spawn=spawn
   m.home=[a,c]
   if(arriving){
    m.hidden=true;m.delay=noise(id+59)*spread()
   }else{
    file(point)
    if(walk)leader=pair?null:m
   }
   assign(m)
   return true
  }

  let cumulative=0,placed=0
  for(const [i,b] of tables.entries()){
   const {x,z,dx,dz,seed}=b
   cumulative+=targets[i]*scale
   const options=[]
   for(let k=0;k<32;k++){
    const id=seed*31+k,walk=k%2===0
    const front=walk?1.34+noise(id)*.99:.76+noise(id)*.42,side=(noise(id+17)-.5)*1.88
    const a=x+dx*front-dz*side,c=z+dz*front+dx*side
    const option=[a,c,dx,dz,id,walk]
    if(kept.has(spot(id,a,c)))options.unshift(option)
    else options.push(option)
   }
   for(const option of options){
    if(placed>=Math.round(cumulative))break
    if(place(...option,indoors))placed++
   }
  }
  const flow=activityScale(minute,participants)
  for(const {x,z,dx,dz,inside} of lanes.concat(outer)){
   const id=Math.round(x*100)*100000+Math.round(z*100)
   const fill=inside?.62+.21*Math.sin(x*.25-z*.31):.84+.17*Math.sin(x*.42+z*.16)
   if(noise(id)>flow*fill)continue
   const a=x+.17*(noise(id+1)-.5),c=z+.17*(noise(id+2)-.5)
   if(!inside||inside(a,c))place(a,c,dx,dz,id,true,inside||indoors)
  }
  for(const m of kept.values())if(!claimed.has(m)){
   if(m.hidden)continue
   if(within(m.home))departing.push(m)
   else unfile(m.point)
  }
  for(const m of departing){
   if(!m.leaving){
    m.leaving=true;m.delay=0
    if(m.path&&!indoors(...m.point)){m.path=m.path.slice(0,m.at).reverse();m.at=0}
    else{m.path=null;m.delay=noise(m.seed+59)*spread()}
   }
   assign(m)
  }
  for(const m of claimed)if(m.leader&&!claimed.has(m.leader))m.leader=null
  for(const batch of distant)batch.models=crowd(group,batch.people.length+1,winter,true)

 }
 function rebuild(x,y,z){
  const earlier={people:moving.concat(...distant.map(d=>d.people)),lines:new Map(lines.map(l=>[l.id,l])),anchor,time:rebuilt}
  earlier.live=anchor&&minute-rebuilt<6&&Math.hypot(anchor.x-x,anchor.z-z)<20
  rebuilt=minute;past=earlier
  clear();anchor={x,y,z,minute:Math.floor(minute/5)}
  vehicles=mesh(3072);wheels=mesh(1024,rim)
  const near=plans.flatMap(p=>p.booths.filter(b=>Math.hypot(x-b.x,z-b.z)<68))
  batch=mesh(near.length*19+1500)
  vendors=crowd(group,near.length*2+1,winter)
  let queued=near.includes(selected)?furnish(selected):0
  for(const b of near)if(b!==selected)queued+=furnish(b)
  passersby=mass(group,4096)
  let cartWheels,cartShadows
  const vans=eventGrounds.sites.filter(s=>s.kind==='van').length
  const wheel=(...args)=>instance(cartWheels??=mesh(vans*12,rim),...args)
  const shadow=(...args)=>instance(cartShadows??=mesh(vans*5,contact,shade),...args)
  exhibitors=eventGrounds.prepare(anchor,minute,participants,winter,box,plate,(a,c,h)=>!solid(a,c,h)&&onGround(a,c,h)&&!blocked(a,c,h)&&!flow.reserved(a,c,h),wheel,prints.put,shadow)
  prints.finish(group)
  populate(near,queued,earlier)
  for(const p of plans)for(const [a,c,label] of p.marks){
   if(Math.hypot(a-x,c-z)>65)continue
   box(a,1.32,c,.036,2.64,.036,0x555555)
   plate(label,a,2.65,c,1.65)
  }
  for(const [name,label] of [
   ['Entrance Plaza','西南 受付'],
   ['East Outdoor Parking',minute<720?'東 受付':'東７・８ ←'],
   ['Symbol Promenade Park','西南 待機列'],
   ['Rooftop Exhibition Area',minute<720?'西南 早期入場':minute<Math.min(990,eventGrounds.close)?'コスプレエリア':'西４ 南３・４'],
   ['West Atrium','西１・２'],
   ['East Galleria Crosswalk','東１〜３'],
   ['South Concourse','南１・２']
  ]){
   const [,a,h,c,r]=world.stops.find(stop=>stop[0]===name)
   if(Math.hypot(a-x,c-z)>55)continue
   const u=a-7*Math.sin(r)+3.6,c2=c-7*Math.cos(r)
   box(u,h+1.25,c2,.06,2.5,.06,0x444444)
   plate(label,u,h+2.65,c2,2.25,'#003a6d')
  }
  for(const p of parks){
   p.tail=null
   if(!p.line.near(x,z))continue
   p.tail=plate(p.label,x,-9,z,p.label.length>3?2.1:.95,'#98373d')
   for(const c of p.line.cohorts){
    const [u,v,,h]=p.line.mark(c,c.seats[0]-1.6,3.2)
    if(c.name&&Math.hypot(u-x,v-z)<60)plate(c.name,u,h+1.55,v,.9,'#8a6d1c')
   }
  }
  if(!waiting&&!selected&&minute<entry+15)plate('入場開始',origin[0]+origin[3]*6,origin[1]+3,origin[2]+origin[4]*6,3.4,'#003a6d')
  pin=tracking&&tracked?plate('V'+(tracked.seed-799999),tracked.x,tracked.y+2.2,tracked.z,.82,'#006c67'):null
  releaseLabels()
  actors=crowd(group,exhibitors.length+moving.length+(parks.some(p=>p.line.near(x,z))?3000:1000)+lines.reduce((n,l)=>n+2*Math.max(l.slots.length,l.members.length)+4,1)+(simulation?.people.length||0),winter,false,day)
 }
 const advanceLine=({line,gate},dt)=>line.tick(minute,dt,m=>gate.enter(m.x,m.z,m.seed,m.lane),gate.prime)
 let lastX,lastZ,forwardX=0,forwardZ=1
 function frame(now,x,y,z){
  if(!active||dialog.open||now-previous<66)return false
  guests.forEach(unfile)
  guests=[]
  if(simulation&&!waiting)simulation.tick(minute,previous?Math.min(.35,(now-previous)/1000):0,16,
   (a,c,gear,angle)=>Math.hypot(a-x,c-z)<20&&overlaps(a,c,gear,angle))
  const dt=previous?Math.min(.16,(now-previous)/1000):0
  roads.tick(dt,{x,y,z},flow.people)
  flow.tick(minute,dt,{x,z},(a,c,gear,angle)=>Math.hypot(a-x,c-z)<20&&overlaps(a,c,gear,angle),
   simulation.people.filter(p=>p.y>.01),arrive,roads)
  for(const p of parks){
   p.view.group.visible=p.line.near(x,z)
   advanceLine(p,dt)
  }
  if(previous)minute=Math.min(waiting?entry:eventGrounds.close,minute+(now-previous)*speed/60000)
  previous=now
  if(waiting&&minute>=entry){waiting=false;anchor=null}
  if(!anchor||Math.abs(anchor.y-y)>2||Math.hypot(anchor.x-x,anchor.z-z)>7||anchor.minute!==Math.floor(minute/5))rebuild(x,y,z)
  vehicles.count=wheels.count=0
  roads.draw({x,y,z},(...args)=>instance(vehicles,...args),(...args)=>instance(wheels,...args))
  for(const mesh of [vehicles,wheels])if(mesh.count)for(const a of [mesh.instanceMatrix,mesh.instanceColor]){
   a.clearUpdateRanges();a.addUpdateRange(0,mesh.count*a.itemSize);a.needsUpdate=true
  }
  actors.reset()
  const time=now/1000,close=(a,c)=>Math.hypot(a-x,c-z)<12
  const travel=Math.hypot(x-lastX,z-lastZ)
  if(travel>.001&&travel<1){
   forwardX=(x-lastX)/travel;forwardZ=(z-lastZ)/travel
  }
  lastX=x;lastZ=z
  const looking=selected&&Math.abs(y)<1&&Math.hypot(x-selected.x,z-selected.z)<1.85
  function visitor(a,c,angle,id,phase,pose,h=0,gear=outfit(id,winter,haul(minute))){
   if(looking&&Math.abs(h)<1){
    const {dx,dz}=selected,f=(a-selected.x)*dx+(c-selected.z)*dz,u=(c-selected.z)*dx-(a-selected.x)*dz-(side?.44:-.44)
    if(f>.18&&f<1.79&&Math.abs(u)<.51)return
   }
   const dist=Math.hypot(a-x,c-z)
   const room=dist<1?.22+reach(gear,angle,(x-a)/(dist||1),(z-c)/(dist||1)):.46
   if(Math.abs(y-h)<1&&dist<room){
    const along=(a-x)*forwardX+(c-z)*forwardZ
    const side=Math.sign((a-x)*forwardZ-(c-z)*forwardX)||1
    const offset=Math.sqrt(Math.max(0,room**2-along**2))*side
    for(const shift of [offset,-offset]){
     const px=x+forwardX*along+forwardZ*shift,pz=z+forwardZ*along-forwardX*shift
     if(!blocked(px,pz,h)&&!solid(px,pz,h)){a=px;c=pz;break}
    }
   }
   actors.person(a,h,c,angle,id,phase,pose,close(a,c),time,gear)
  }
  for(const p of exhibitors){
   advanceCounter(p,minute,speed,winter)
   if(p.visible===false)continue
   const angle=p.angle+.08*Math.sin(time*.76+p.seed)
   visitor(p.x,p.z,angle,p.seed,p.phase??0,p.walking?'walk':'stand',p.y,p.gear)
  }
  for(const {line,view,name,tail} of parks)if(view.group.visible){
   const empty=m=>m.gear??={...outfit(m.seed,winter,0),...m.staff&&{role:'staff',backpack:0,vest:0xf2c230,cap:0xf08cae}}
   view.draw(minute,x,z,flow.people.filter(p=>p.lane.flow===name&&!p.gone&&Math.hypot(p.x-x,p.z-z)>68),
    (m,pose)=>visitor(m.x,m.z,m.angle,m.seed,m.phase,m.walking?'walk':pose,m.y,empty(m)),
    m=>actors.person(m.x,m.y,m.z,m.angle,m.seed,m.phase,'walk',false,time,empty(m)))
   const end=line.rear()
   if(tail){
    tail.visible=!!end&&Math.hypot(end[0]-x,end[1]-z)<120
    if(end)tail.position.set(end[0],end[3]+2.35,end[1])
   }
  }
  if(pin&&tracked){
   pin.visible=tracking&&!tracked.gone&&Math.hypot(tracked.x-x,tracked.z-z)<68
   pin.position.set(tracked.x,tracked.y+2.2,tracked.z)
  }
  for(const p of simulation?.people||[]){
   if(Math.hypot(p.x-x,p.z-z)>68)continue
   if(p.y>.01){
    actors.person(p.x,p.y,p.z,p.angle,p.seed,p.phase,p.moving?'walk':'stand',close(p.x,p.z),time,p.gear)
    continue
   }
   guests.push(reserve(p.x,p.z,p.gear,p.angle))
   visitor(p.x,p.z,p.angle,p.seed,p.phase,p.moving?'walk':'stand',0,p.gear)
  }
  passersby.reset()
  for(const p of flow.people){
   if(p.gone)continue
   const range=Math.hypot(p.x-x,p.z-z)
   if(range>68){
    if(range<315&&p.lane.trail)passersby.put(p.x,p.y,p.z,p.angle,p.look??=look(p.seed,winter))
    continue
   }
   if(p.y<.1)guests.push(reserve(p.x,p.z,p.gear,p.angle))
   visitor(p.x,p.z,p.angle,p.seed,p.phase,p.moving?'walk':'stand',p.y,p.gear)
  }
  for(const l of lines){
   work(l,dt)
   for(const m of l.members)visitor(m.point[0],m.point[1],m.point[3],m.seed,m.phase,m.walking?'walk':'stand',0,m.point[2])
   if(!l.marker)continue
   const queue=simulation?.queues.get(l.space),tail=l.members.at(-1)?.point,guest=queue?.members.at(-1)
   l.marker.visible=!!(guest||tail)
   if(l.marker.visible)l.marker.position.set(guest?.x??tail[0],2.06+.02*Math.sin(time),guest?.z??tail[1])
  }
  function clearStep(m,a,c,yaw){
   if(Math.abs(y)<1&&Math.hypot(a-x,c-z)<.49)return false
   return !blocked(a,c,0)&&!overlaps(a,c,m.point[2],yaw,true,m.point)&&(!m.inside||m.inside(a,c))&&!solid(a,c,0)
  }
  function nearbyTable(a,c){
   return grid.get(key(a,c))?.find(b=>Math.hypot(b.x-a,b.z-c)<1.55&&b.ids[0])
  }
  function advance(m,delta){
   if(m.path||m.leaving||m.hidden){
    if(commute(m,delta)!==false)return
   }
   unfile(m.point)
   advanceTraffic(m,delta,clearStep,nearbyTable,anchor)
   file(m.point)
  }
  const gone=m=>{if(m.gone)unfile(m.point);return !m.gone}
  for(const m of moving){
   advance(m,dt)
   if(m.hidden||m.gone)continue
   visitor(m.point[0],m.point[1],m.angle,m.seed,m.phase,m.walking?'walk':'stand',0,m.point[2])
  }
  moving=moving.filter(gone)
  turn=(turn+1)%distant.length
  for(const [i,batch] of distant.entries()){
   batch.elapsed+=dt
   if(batch.ready&&i!==turn)continue
   batch.models.reset()
   for(const m of batch.people){
    advance(m,batch.elapsed)
    if(m.hidden||m.gone)continue
    batch.models.person(m.point[0],0,m.point[1],m.angle,m.seed,m.phase,m.walking?'walk':'stand',false,time,m.point[2])
   }
   batch.people=batch.people.filter(gone)
   batch.elapsed=0;batch.ready=true;batch.models.flush()
  }
  actors.flush();passersby.flush()
  button.textContent='C109 · '+clock(minute)
  $('stamp').textContent='2026.12.'+(28+day)+' '+clock(minute)+':'+String(Math.floor(minute%1*60)).padStart(2,'0')
  return true
 }
 function scenario(){
  const arrival=$('arrival').valueAsNumber/60000
  const ticket=$('ticket').value
  const season=$('season').value,participants=+$('participants').value||baseline(season)
  const surge=+$('surge').value||variation
  return {arrival,ticket,participants,surge,...admission(ticket,arrival,$('gate').value,season,participants,surge)}
 }
 const walkable=(a,c,h)=>!solid(a,c,h)&&onGround(a,c,h)
 function configure(){
  clear()
  const s=scenario()
  day=+$('day').value;eventGrounds=grounds(day);entry=s.entry;example=+$('example').value
  packing=+$('packing').value
  participants=s.participants;pressure=s.pressure;runCounts=counts;side=+$('side').value
  minute=s.arrival;previous=0;active=true;paid=null
  button.classList.add('active');pacer.hidden=eyes.hidden=false
  plans=halls.map(h=>floorPlan(day,h))
  for(const p of plans)p.lanes=crossings(p.booths,packing>1?.57:.68)
  grid.clear()
  for(const p of plans)for(const b of p.booths){
   for(const a of [-2,2])for(const c of [-2,2]){
    const k=key(b.x+a,b.z+c)
    if(!grid.has(k))grid.set(k,[])
    grid.get(k).push(b)
   }
  }
  winter=$('season').value==='winter'
  tracked=null;tracking=false
  simulation=visitors(plans,world.areas,(a,c)=>!blocked(a,c,0)&&!solid(a,c,0)&&onGround(a,c),runCounts,pressure,winter,Math.round(480*participants/130000),p=>flow.join(p.x,p.z,p.seed,p.gear))
  prints??=printShop()
  roads=roadTraffic()
  flow=concourse(walkable,participants,winter,eventGrounds)
  for(const p of parks)p.view.dispose()
  const late=s.ticket==='pm'||s.arrival>=720,early=s.ticket==='early'&&!late
  parks=[
   ['lot',lot,'最後尾',s.east],['promenade',promenade,'最後尾',!s.east&&!early&&!late],['afternoon',afternoon,'午後入場 最後尾',late&&{...s,ticket:'pm'}],
   ['bands',bands,'早期入場受付 最後尾',early&&!s.east&&s.arrival<480],...rooftop.map(({name,title,make},i)=>[name,make,title+' 最後尾',!i&&early&&!s.east&&s.arrival>=480])
  ].map(([name,make,label,mine])=>{
   const line=make((a,c,h=0)=>!solid(a,c,h)&&onGround(a,c,h),participants,s.surge,mine===true?s:mine||null)
   return {name,line,label,view:lineView(scene,line,winter),gate:flow.gates[name]}
  })
  flow.tick(minute,0,{x:0,z:0})
  for(const p of parks)advanceLine(p,0)
  const own=parks.map(p=>p.line.spot()).find(Boolean)
  site=parks.find(p=>p.line.spot()).name==='bands'?'Entrance Plaza':s.site
  origin=[own[0],own[3]+.1,own[1],Math.sin(own[2]),Math.cos(own[2])]
  chosen=signature()
 }
 function signature(){return ['day','arrival','ticket','gate','season','example','participants','surge','packing'].map(id=>$(id).value).concat(revision).join('/')}
 function options(id,values){
  const el=$(id),old=el.value
  el.replaceChildren(...values.map(v=>new Option(v,v)))
  if(values.includes(old))el.value=old
 }
 function refresh(){
  const s=scenario()
  $('gate').disabled=s.ticket==='pm'||s.arrival>=720
  if($('gate').disabled)$('gate').value='west'
  const valid=$('arrival').checkValidity()
  const same=active&&signature()===chosen
  const time=same?Math.max(entry,minute):s.entry
  const crowd=t('{0} participants · Gate {1}%',s.participants.toLocaleString('en-US'),Math.round(s.surge*100))
  $('estimate').textContent=valid?[crowd,t(s.east?'East':'West / South')+' · '+t(s.site),t('Opens {0} · Moving ~{1}',clock(s.open),clock(s.move)),t('Entry ~{0} · {1} min wait',clock(s.entry),s.wait),
   t(s.samples===1?'{0} historical example':'{0} historical examples',s.samples)+(s.extrapolated?' · '+t('Extrapolated'):'')].join('\n'):t('Choose an arrival from 06:00 to 15:55.')
  $('importStatus').textContent=imported()
  $('enter').disabled=!valid
  $('enter').textContent=t(same?'Restart at waiting area':'Start at waiting area')
  $('leave').hidden=!active
  const live=same&&!waiting&&minute<960&&simulation.people.length>0
  $('travellers').hidden=$('nextVisitor').hidden=$('inspect').hidden=!live
  $('bridgeVisitor').hidden=true
  if(live){
   const {stats,people}=simulation
   const choices=people.filter(p=>p.target&&(p.state==='walking'||p.state==='queued'))
   const distance=p=>Math.hypot(p.x-(anchor?.x||0),p.z-(anchor?.z||0))
   choices.sort((a,b)=>distance(a)-distance(b))
   if(tracked?.gone)tracked=null
   tracked=tracked||choices[0]
   const crossing=choices.find(p=>p.y>0)||choices.find(p=>p.home.hall.startsWith('E')!==p.target.b.hall.startsWith('E'))
   $('bridgeVisitor').hidden=!crossing
   $('bridgeVisitor').onclick=()=>{
    tracked=crossing;refresh();$('inspect').click()
   }
   $('nextVisitor').disabled=choices.length<2
   $('nextVisitor').onclick=()=>{
    tracked=choices[(choices.indexOf(tracked)+1)%choices.length]
    tracking=false;refresh()
   }
   $('inspect').disabled=!tracked
   $('travellers').textContent=t('{0} hall changes · {1} bridge trips · {2} visits completed',stats.transfers,stats.crossings,stats.served)+(stats.missed?' · '+t('{0} missed a sell-out',stats.missed):'')
   if(tracked){
    const {b,index}=tracked.target
    const state=tracked.state==='queued'?t('In line · {0} ahead',tracked.rank??0):t(tracked.state==='walking'?(tracked.y>0?'Via bridge':'Walking'):tracked.state==='leaving'?'Heading out':'Choosing next circle')
    const bags=[tracked.gear.left,tracked.gear.right].filter(Boolean)
    $('travellers').textContent+='\n'+t('Visitor {0}',tracked.seed-799999)+' · '+t(floors[b.zone]?.name||b.hall)+' '+blockLabel(b,index)+' · '+state+'\n'+t(bags.length===1?'{0} shopping bag':'{0} shopping bags',bags.length)+(bags.some(b=>b.wide)?' · '+t('Wide'):'')+(tracked.gear.backpack?' · '+t('Backpack'):'')
   }
   $('inspect').onclick=()=>{
    if(!tracked)return
    const {x,z,angle}=tracked,number=tracked.seed-799999
    const a=x-2*Math.sin(angle),c=z-2*Math.cos(angle)
    const open=tracked.y===0?!solid(a,c,0)&&!blocked(a,c,0)&&onGround(a,c):tracked.y===5.6&&!solid(a,c,tracked.y)&&onGround(a,c,tracked.y)
    tracking=true;anchor=null
    dialog.close();go(open?a:x,tracked.y,open?c:z,angle+Math.PI,-.2,()=>t('Visitor {0}',number))
   }
  }
  const hall=$('hall').value
  const booths=(same?plans[halls.indexOf(hall)]:floorPlan(+$('day').value,hall)).booths.filter(b=>b.ids[0])
  options('block',[...new Set(booths.map(b=>b.block))].sort())
  const row=booths.filter(b=>b.block===$('block').value).sort((a,b)=>a.n-b.n)
  options('table',row.map(b=>String(b.n).padStart(2,'0')))
  const b=row[$('table').selectedIndex]
  const replay=+$('example').value
  const index=+$('side').value
  const {count,minutes,interest,shut,sold=Infinity}=demand(b,time,replay,index,counts,s.pressure)
  const last=Math.min(960,sold),missed=time+minutes>last
  const fallback=t(b.wall?'Simulated popularity · Wall':b.end?'Simulated popularity · Row end':'Simulated popularity · Interior')
  const basis=replay?t('Historical example'):interest===undefined?fallback:t('{0} interest marks',interest)
  const label=b.block+$('table').value+'ab'[index]+' · #'+b.ids[index]+'\n'+basis
  const outside=time>=960||!same||waiting||side!==index||selected!==b?[]:lines.filter(l=>l.outdoor===b&&l.index===index)
  const tail=outside.find(l=>l.marker)?.slots.at(-1)
  $('tail').hidden=!tail
  $('tail').onclick=()=>{
   if(!tail)return
   const dx=Math.sin(tail.angle),dz=Math.cos(tail.angle)
   for(const offset of [0,2,-2,3,-3]){
    const a=tail.a-3*dx+dz*offset,c=tail.c-3*dz-dx*offset
    if(solid(a,c,0)||blocked(a,c,0)||!onGround(a,c))continue
    dialog.close();go(a,0,c,Math.atan2(a-tail.a,c-tail.c),-.05,()=>blockLabel(b,index)+' · '+t('Outdoor queue'))
    return
   }
   $('tail').textContent=t('No clear viewpoint')
  }
  $('tail').textContent=t('View outdoor tail · {0} outside',outside.reduce((n,l)=>n+l.slots.length,0))
  const here=same&&side===index&&b===selected&&!waiting&&$('place').value==='c109'
  $('line').textContent=!valid?'':label+'\n'+(time>=960?t('Circle sales closed'):here&&paid===b?t('Served at {0}',clock(servedAt)):shut?clock(time)+' · '+(sold<=time?t('Sold out ~{0}',clock(sold)):t('Packed up')):[clock(time),replay?t('Historical example'):t('{0} ahead',count),t('~{0} min',minutes),!missed?t('Finish {0}',clock(time+minutes)):last<960?t('Sells out ~{0} before your turn',clock(last)):t('Past closing')].join(' · '))
  if(valid&&time<960){
   if(b.wall&&count>=18&&!tail)$('line').textContent+='\n'+t(here?'No outdoor segment available':'Visit to check for an outdoor queue')
   const multiplier=+$('packing').value
   const basis={E123:'East 2',E7:'East 7',S12:'South 2',W12:'pooled fallback'}[hall]
   const target=Math.round(10*density(hall,time,s.participants)*multiplier)
   $('line').textContent+='\n'+t('Table rows · ~{0} visitors per 10 tables',target)+'\n'+t('C108 photos · {0}',t(basis))+(multiplier>1?' · '+t('Packed ×{0}',multiplier):'')+'\n'+t('Cross-aisle traffic simulated separately')
  }
  $('visit').disabled=!valid||time>=960||here&&shut
  $('visit').textContent=here&&shut?t('Nothing left to buy'):here&&paid!==b?t('Queue · +{0} min',minutes):t(same&&waiting?'Skip to entry & visit':'Visit table')
  $('visit').onclick=()=>{
   if(!same)configure()
   side=index
   selected=plans[halls.indexOf(hall)].booths.find(o=>o.block===b.block&&o.n===b.n)
   waiting=false;minute=time;paid=null
   if(here){
    minute=Math.min(last,time+minutes);paid=missed?null:selected;servedAt=minute
    anchor=null;refresh();return
   }
   const {x,z,dx,dz}=selected
   const target=index?.44:-.44
   let a=x+dx*1.33,c=z+dz*1.33
   for(const offset of [target,0,-target,1.35,-1.35,2,-2]){
    const u=x+dx*1.33-dz*offset,v=z+dz*1.33+dx*offset
    if(!blocked(u,v,0)&&!solid(u,v,0)){a=u;c=v;break}
   }
   const floor=$('hall').selectedOptions[0],spot=' · '+b.block+' '+$('table').value+'ab'[index]
   anchor=null;dialog.close();go(a,0,c,Math.atan2(a-x+dz*target,c-z-dx*target),-.38,()=>floor.text+spot)
  }
 }
 $('counts').onchange=async()=>{
  const file=$('counts').files[0]
  try{
   counts=file?readCounts(await file.text()):new Map()
   revision++
   const loaded=counts.size
   imported=()=>t('{0} local counts loaded · Missing counts use a simulated popularity',loaded)
  }catch(e){imported=()=>t('{0} Previous counts retained.',t(e.message))}
  refresh()
 }
 $('plan').oninput=refresh
 $('plan').onsubmit=e=>{
  e.preventDefault();if(active&&signature()===chosen)variation=roll()
  configure();waiting=true;selected=null;anchor=null
  const [x,y,z,p,q]=origin
  dialog.close();go(x,y,z,Math.atan2(-p,-q),-.08,site)
 }
 $('leave').onclick=()=>{
  simulation=tracked=null;pacer.hidden=eyes.hidden=true;active=false;variation=roll();for(const p of parks)p.view.dispose();parks=[];clear();releaseLabels();grid.clear();plans=[];selected=null;exhibitors=[];eventGrounds=null
  button.textContent='C109';button.classList.remove('active')
  dialog.close();go()
 }
 pacer.onclick=()=>{
  speed={1:5,5:10,10:1}[speed]
  pacer.textContent=speed+'×';pacer.blur()
 }
 function caption(){
  const {spot,name}=cameras[watching]
  $('channel').textContent='CAM '+(watching+1)+' · '+t(name);$('perch').textContent=t(spot)
 }
 onLanguage(caption)
 function watch(step){
  watching=(watching+step+cameras.length)%cameras.length
  const {x,y,z,yaw,pitch,lens}=cameras[watching],number=watching
  const label=()=>'CAM '+(number+1)+' · '+t(cameras[number].name)
  caption()
  go(x,y,z,yaw,pitch,label,lens)
 }
 eyes.onclick=()=>{watch(0);eyes.blur()}
 for(const [id,step] of [['lastCamera',-1],['nextCamera',1]])$(id).onclick=()=>{watch(step);$(id).blur()}
 $('cancelEvent').onclick=()=>dialog.close()
 dialog.onclose=()=>{previous=0;button.blur()}
 button.onclick=()=>{refresh();dialog.showModal();dialog.scrollTop=0}
 return {frame,blocked,walkSpeed,running:()=>active,light:()=>active?daylight(minute,winter,day):undefined}
}
