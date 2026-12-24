import {noise,outfit,reach,haul} from './outfits.mjs'
import {hallFloors,activity} from './hall-density.mjs'
import {navigation,journey} from './navigation.mjs'
import {demand} from './comiket.mjs'

export function visitors(plans,areas,clear,counts,pressure,winter,limit=480,left=()=>{}){
 const nav=navigation(areas,clear)
 const booths=plans.flatMap(p=>p.booths.filter(b=>b.ids[0]))
 const floors=hallFloors(areas)
 for(const b of booths)b.zone=floors.findIndex(f=>f.encloses(b.x,b.z))
 const queues=new Map(),people=[],pending=[]
 const stats={served:0,transfers:0,crossings:0,joins:0,missed:0}
 let task,working,clock=-1
 function spot(b,index,rank){
  const s=(index?1:-1)*(.44+.76*rank)
  return {x:b.x+b.dx-b.dz*s,z:b.z+b.dz+b.dx*s}
 }
 function enqueue(person){
  person.state='choosing';person.path=null
  pending.push(person)
 }
 let born=0,present=0
 function spawn(number,walkIn){
  const attempts=number*4,target=people.length+number
  for(let j=0;j<attempts&&people.length<target;j++){
   const seed=800000+born
   const b=booths[Math.floor(noise(seed+j*791)*booths.length)]
   const p=spot(b,seed%2,0)
   if(!nav.free(p.x,p.z))continue
   const person={...p,y:0,seed,angle:Math.atan2(-b.dx,-b.dz),phase:0,home:b,turn:0,visits:0,load:walkIn?0:haul(clock),gear:null}
   person.gear=outfit(seed,winter,person.load)
   if(walkIn){
    const path=nav.exit(p,seed,true)
    if(!path)continue
    path.reverse().push({x:p.x,z:p.z})
    Object.assign(person,path[0],{path,at:1,state:'entering'})
   }else enqueue(person)
   people.push(person);born++;present++
  }
 }
 function leave(p){
  if(p.state==='leaving'||p.y>0)return
  const path=nav.exit(p,p.seed)
  present--
  if(path)Object.assign(p,{path,at:0,state:'leaving'})
  else p.gone=true
 }
 function close(){
  if(task){task=null;enqueue(working)}
  pending.length=0
  for(const {members} of queues.values())members.length=0
  queues.clear()
  people.forEach(leave)
 }
 function choose(p,minute){
  const seed=p.seed+10007*p.turn++
  const travel=noise(seed+1)<.29
  const east=p.home.hall.startsWith("E"),cross=minute<925&&noise(seed+2)<.07
  let best,score=-Infinity
  for(let k=0;k<32;k++){
   const r=seed*41+k
   const b=booths[Math.floor(noise(r)*booths.length)]
   if(b===p.home||(b.hall.startsWith('E')!==east)!==cross)continue
   const index=noise(r+501)<.5?0:1,id=b.ids[index]
   if(!id)continue
   const d=Math.hypot(b.x-p.x,b.z-p.z)
   const info=demand(b,minute,0,index,counts,pressure)
   const q=queues.get(id)
   if(info.shut)continue
   const interest=Math.log1p(info.peak)*.3
   const different=b.zone!==p.home.zone
   const value=noise(r+711)*1.8+interest+(travel&&different?3:0)-d/(travel||cross?150:40)-(info.minutes+(q?.members.length||0))*(.025+.07*noise(p.seed))
   if(value>score){
    score=value;best={b,index,id,info}
   }
  }
  if(!best)return
  const {b,index,id,info}=best
  const rank=Math.min(17,info.count+(queues.get(id)?.members.length||0))
  for(let i=rank;i>=0;i--){
   const end=spot(b,index,i)
   if(!nav.free(end.x,end.z)||!nav.segment(end,spot(b,index,0)))continue
   p.target={...best,capacity:i}
   return cross?journey(nav,p,end,east):nav.route(p,end)
  }
 }
 function plan(minute,budget){
  while(budget-->0&&(task||pending.length)){
   if(!task){
    working=pending.shift()
    task=choose(working,minute)
    if(!task){enqueue(working);continue}
   }
   const result=task.next()
   if(!result.done)continue
   task=null
   if(!result.value){enqueue(working);continue}
   working.path=result.value;working.at=0;working.state='walking'
  }
 }
 function join(p,minute){
  const {id,b,index}=p.target
  const info=demand(b,minute,0,index,counts,pressure)
  if(info.shut){p.home=b;enqueue(p);return}
  if(!queues.has(id))queues.set(id,{members:[],shut:Math.min(info.sold,info.pack),ahead:info.count,next:minute+info.seconds/60,seconds:info.seconds,b,index})
  const q=queues.get(id)
  q.members.push(p)
  if(b.zone!==p.home.zone)stats.transfers++
  if(b.hall.startsWith('E')!==p.home.hall.startsWith('E'))stats.crossings++
  stats.joins++
  p.rank=q.ahead+q.members.length-1;p.state='queued';p.home=b;p.path=null
 }
 function advance(p,to,step){
  const dx=to.x-p.x,dz=to.z-p.z,dy=(to.y||0)-p.y,d=Math.hypot(dx,dz,dy)
  if(d<.001)return 0
  p.angle=Math.atan2(dx,dz)
  const move=Math.min(step,d)
  p.y+=dy*move/d;p.x+=dx*move/d;p.z+=dz*move/d;p.phase+=move*7
  p.moving=true
  return move
 }
 function tick(minute,dt,budget=16,traffic=()=>false){
  const jumped=clock<0?minute>635:minute-clock>2
  clock=minute
  if(minute<630)return
  if(jumped&&minute>=960){people.length=pending.length=present=0;queues.clear();task=null;return}
  const wanted=Math.round(limit*activity(minute))
  if(minute>=960)close()
  else if(present<wanted)spawn(jumped?wanted-present:1,!jumped)
  for(const p of people)p.moving=false
  for(const [id,q] of queues){
   if(minute>=q.shut){
    stats.missed+=q.members.length
    q.members.forEach(enqueue);queues.delete(id)
    continue
   }
   while(q.next<=minute&&q.members.length){
    if(q.ahead)q.ahead--
    else{
     const head=q.members[0],front=spot(q.b,q.index,0)
     if(Math.hypot(head.x-front.x,head.z-front.z)>.15){q.next=minute;break}
     const p=q.members.shift()
     p.visits++;stats.served++
     p.load=Math.min(1,p.load+.3);p.gear=outfit(p.seed,winter,p.load)
     if(present>wanted)leave(p)
     else enqueue(p)
    }
    q.next+=q.seconds/60
   }
   if(!q.members.length){queues.delete(id);continue}
   q.members.forEach((p,i)=>{
    const rank=q.ahead+i
    p.rank=rank
    const dest=spot(q.b,q.index,Math.min(rank,p.target.capacity))
    if(Math.hypot(dest.x-p.x,dest.z-p.z)>.01&&nav.segment(p,dest))advance(p,dest,dt*1.15)
    else p.angle=Math.atan2(-q.b.dx,-q.b.dz)
   })
  }
  if(minute<960)plan(minute,budget)
  const cells=new Map()
  for(const p of people){
   const id=Math.floor(p.x/2)*1000+Math.floor(p.z/2)
   if(!cells.has(id))cells.set(id,[])
   cells.get(id).push(p)
  }
  function obstructed(p,x,z,angle){
   if(p.y<.4&&traffic(x,z,p.gear,angle))return true
   for(let i=Math.floor((x-1.2)/2);i<=Math.floor((x+1.2)/2);i++){
    for(let j=Math.floor((z-1.2)/2);j<=Math.floor((z+1.2)/2);j++){
     for(const other of cells.get(i*1000+j)||[]){
      if(other===p||Math.abs(other.y-p.y)>1)continue
      const dx=other.x-x,dz=other.z-z,d=Math.hypot(dx,dz)||.001
      if(d>1.2||d>Math.hypot(other.x-p.x,other.z-p.z))continue
      if(d<reach(p.gear,angle,dx/d,dz/d)+reach(other.gear,other.angle,-dx/d,-dz/d))return true
     }
    }
   }
   return false
  }
  for(const p of people){
   if(!p.path)continue
   let remaining=dt*(.93+.52*noise(p.seed))/(1+p.gear.padding+((p.gear.left?.size||0)+(p.gear.right?.size||0))*.06)
   while(remaining>0&&p.at<p.path.length){
    const dest=p.path[p.at]
    const angle=Math.atan2(dest.x-p.x,dest.z-p.z)
    const u=Math.sin(angle),v=Math.cos(angle)
    if(obstructed(p,p.x+u*remaining,p.z+v*remaining,angle)){
     p.delay=(p.delay||0)+dt
     const side=p.seed%2?1:-1
     let diverted=false
     if(!dest.bridge&&p.y===0&&p.delay<1)for(const sign of [side,-side]){
      const next={x:p.x+remaining*(u*.5+v*sign*.8),z:p.z+remaining*(v*.5-u*sign*.8)}
      if(!obstructed(p,next.x,next.z,angle)&&nav.segment(p,next)&&nav.segment(next,dest)){
       advance(p,next,remaining);diverted=true;break
      }
     }
     if(diverted||p.delay<.45)break
     remaining*=.45
    }else p.delay=0
    remaining-=advance(p,dest,remaining)
    if(Math.hypot(p.x-dest.x,p.z-dest.z)<.001){p.y=dest.y||0;p.at++}
    else break
   }
   if(p.at<p.path.length)continue
   if(p.state==='leaving'){p.gone=true;left(p)}
   else if(minute>=960)leave(p)
   else if(p.state==='entering')enqueue(p)
   else join(p,minute)
  }
  for(let i=people.length-1;i>=0;i--)if(people[i].gone)people.splice(i,1)
 }
 return {tick,people,queues,stats,exit:nav.exit,route:nav.route,segment:nav.segment,reachable:nav.reachable}
}
