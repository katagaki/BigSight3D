import streets from '../BigSightEvent/Sources/BigSightEvent/Resources/traffic.json' with {type:'json'}
import {noise} from './outfits.mjs'

const paint=[0xf2f0ea,0x273448,0x384b62,0xf4f5f5,0xa8b0b9,0x3b4048,0x941f23,0x1f232a,0xc4c9d0,0x29565b]
const tire=0x191f23,glass=0x31485b,trim=0xdbdedf
function route({points,type,speed,spacing}){
 const nodes=[]
 let length=0
 for(const [x,z] of points){
  const p=nodes.at(-1)
  if(p)length+=Math.hypot(x-p.x,z-p.z)
  nodes.push({x,z,s:length})
 }
 function at(s){
  let lo=0,hi=nodes.length-1
  while(hi-lo>1){
   const k=(lo+hi)>>1
   if(nodes[k].s<s)lo=k
   else hi=k
  }
  const a=nodes[lo],b=nodes[hi],t=(s-a.s)/(b.s-a.s)
  return [a.x+(b.x-a.x)*t,a.z+(b.z-a.z)*t]
 }
 const local=type==='local',signals=[]
 if(local)for(let i=1;i<nodes.length;i++){
  const a=nodes[i-1],b=nodes[i]
  if((a.x<618)!==(b.x<618)&&a.z> -200&&b.z> -200)signals.push(a.s+(b.s-a.s)*(618-a.x)/(b.x-a.x))
 }
 return {at,length,speed,spacing,signals,local}
}
const routes=streets.map(route)
function pose(r,v){
 const [x,z]=r.at(v.s),a=r.at(v.s-1.7),b=r.at(v.s+1.7)
 const angle=Math.atan2(b[0]-a[0],b[1]-a[1])
 v.x=x;v.z=z;v.angle=angle;v.sin=Math.sin(angle);v.cos=Math.cos(angle)
}

export function roadTraffic(){
 const lanes=routes.map((r,i)=>{
  const number=Math.floor(r.length/r.spacing)
  const cars=Array.from({length:number},(_,j)=>{
   const seed=i*1000+j+3542,p=noise(seed)
   const kind=p<.11?'truck':p<.34?'van':r.local&&p<.49?'taxi':'car'
   const span=kind==='truck'?7.6:kind==='van'?4.94:4.46
   const s=(j+.18+.64*noise(seed+2))*r.length/number
   const car={kind,span,s,speed:r.speed,color:kind==='taxi'?0x181d23:kind==='van'&&noise(seed+4)<.7?0xe8edef:paint[Math.floor(noise(seed+1)*paint.length)]}
   for(const stop of r.signals)if(Math.abs(car.s-stop)<11)car.s=stop-12
   pose(r,car)
   return car
  })
  return {r,cars}
 })
 let clock=0,walk=false,green=false
 function tick(dt,view,walkers){
  clock=(clock+dt)%64
  const atCrossing=p=>p.y<1&&p.y> -1&&Math.abs(p.x-618)<5&&p.z> -187&&p.z< -160
  const occupied=atCrossing(view)||walkers.some(atCrossing)
  const local=lanes[0]
  const clearing=local.cars.some(c=>Math.abs(c.x-618)<5+c.span*.5&&c.z> -186&&c.z< -159)
  green=clock<20&&!occupied
  walk=clock>=23&&clock<34&&!clearing
  for(const {r,cars} of lanes)for(let i=0;i<cars.length;i++){
   const v=cars[i],lead=cars[(i+1)%cars.length]
   let limit=r.speed
   if(r.local){
    if(v.z>631)limit=Math.min(limit,4.25+Math.max(0,655-v.z)*.23)
    if(v.x<273&&v.x>195&&v.z< -108)limit=Math.min(limit,5.6)
   }
   let gap=(lead.s-v.s+r.length)%r.length-(v.span+lead.span)/2-2.25
   if(!green)for(const s of r.signals){
    const d=s-v.s
    if(d>5+v.span/2)gap=Math.min(gap,d-5.2-v.span/2)
   }
   if(view.y> -1&&view.y<2.4){
    const u=view.x-v.x,w=view.z-v.z,ahead=v.sin*u+v.cos*w
    if(ahead>0&&Math.abs(v.cos*u-v.sin*w)<1.85)gap=Math.min(gap,ahead-v.span/2-1.7)
   }
   limit=Math.min(limit,Math.sqrt(6*Math.max(0,gap)))
   v.braking=limit<v.speed-.2||limit<1
   v.speed=Math.min(limit,v.speed+dt*1.85)
   v.s=(v.s+Math.min(v.speed*dt,Math.max(0,gap)))%r.length
   pose(r,v)
  }
 }
 const approaching=p=>Math.abs(p.x-618)<17&&Math.abs(p.z+191)<8&&Math.abs(p.y)<1
 const waiting=p=>!walk&&p.y<1&&p.y> -1&&Math.abs(p.x-618)<4&&p.z> -189.1&&p.z<=-187&&p.v>.3
 function draw(view,box,wheel=box){
  if(view.y< -2)return
  if(Math.hypot(view.x-618,view.z+173)<210){
   const amber=clock>=20&&clock<23
   const lights=[green?0x34ffb2:0x193938,amber?0xffbb13:0x412f18,green||amber?0x451d1a:0xff2416]
   for(const x of [613.5,622.5])for(const d of [-1,1]){
    const z=d>0?-188:-158
    for(let i=0;i<3;i++)box(x,5.59,z+d*(2.25+.37*(i-1)),.295,.292,.292,lights[i],0)
    box(x,2.68,z+.222*d,.26,.24,.026,walk?0x412120:0xff3524,0)
    box(x,2.306,z+.222*d,.26,.24,.026,walk?0x33ffb0:0x103533,0)
   }
  }
  for(const {cars} of lanes)for(const v of cars){
   const dist=Math.hypot(v.x-view.x,v.z-view.z)
   if(dist>470)continue
   const {x,z,angle,sin,cos,kind,color,span}=v
   const truck=kind==='truck',van=kind==='van',d=span/2,w=truck?2.21:van?1.85:1.79
   const h=truck?2.66:van?2.05:1.49,base=truck?1.28:van?1.12:.94
   const cab=truck?d-1.1:van?0:-.14,window=truck?1.95:van?4.46:2.94
   function part(a,b,c,l,m,n,col){box(x+cos*a+sin*c,b,z-sin*a+cos*c,l,m,n,col,angle)}
   part(0,.097,0,w+.1,.022,span+.08,0x313337)
   part(0,(base+.27)/2,0,w,base-.27,span,color)
   part(0,(base+h-.11)/2,cab,w-.09,h-.11-base,window,glass)
   part(0,h-.055,cab,w-.13,.11,window,color)
   if(kind==='taxi')part(0,h+.091,0,.43,.18,.22,0xf9d52e)
   if(truck)part(0,2.27,-1.05,2.28,2.43,5.49,0xe2e4df)
   if(dist>155){part(0,.17,0,w-.13,.28,span-.63,tire);continue}
   for(const s of [-1,1]){
    if(kind==='taxi')part(s*w/2,.817,0,.02,.064,3.85,0xd0ad5e)
    part(s*(w/2-.048),base+(h-base)/2,cab,.086,h-base,.14,color)
    part(s*w*.355,base-.14,d+.014,w*.2,.17,.041,0xfff0c7)
    part(s*w*.355,.73,-d-.019,w*.2,.18,.046,v.braking?0xff3826:0x9d2825)
    for(const t of [-1,1]){
     const u=s*w/2,r=truck?.81:.664,k=truck?(t>0?2.71:-2.23):t*d*.63
     const disk=(a,l,b,col)=>wheel(x+cos*a+sin*k,.051+r/2,z-sin*a+cos*k,l,l,b,col,angle+Math.PI/2)
     disk(u*.933,r,.245,tire)
     if(dist<65)disk(u+s*.057,r*.59,.036,trim)
    }
   }
   if(dist<75){
    part(0,.56,d+.025,.94,.2,.051,tire)
    part(0,.58,-d-.026,.38,.19,.064,0xf2f1dc)
    if(truck){
     part(0,2.24,-d-.012,.058,2.28,.04,0x7e898d)
     part(0,1.12,-d-.022,2.13,.16,.05,0xd6b435)
    }
   }
  }
 }
 return {lanes,tick,waiting,approaching,draw,get walk(){return walk},get green(){return green}}
}
