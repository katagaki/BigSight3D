import {contains} from './hall-density.mjs'

const clamp=(v,a,b)=>Math.max(a,Math.min(b,v))
const cell=v=>Math.floor(v/8)
function touches(p,a,b,r){
 let inside=false
 for(let i=0,j=p.length-2;i<p.length;j=i,i+=2){
  const u=p[j],v=p[j+1],dx=p[i]-u,dz=p[i+1]-v
  if((v>b)!=(p[i+1]>b)&&a<u+dx*(b-v)/dz)inside=!inside
  const t=clamp(((a-u)*dx+(b-v)*dz)/(dx*dx+dz*dz||1),0,1)
  if((a-u-dx*t)**2+(b-v-dz*t)**2<r*r)return true
 }
 return inside
}

export function venue(world){
 const grid=new Map(),cars=[],b1Ramps=[]
 const lots=world.areas.filter(([name])=>name.endsWith('Parking'))
 for(const s of world.solids){
  const [lo,hi,,,p]=s
  if(p.length!==8||Math.abs(hi-lo-1.37)>.03)continue
  const x=(p[0]+p[4])/2,z=(p[1]+p[5])/2
  if(!lots.some(([,,q])=>contains(q,x,z)))continue
  const a=Math.hypot(p[2]-p[0],p[3]-p[1])/2,b=Math.hypot(p[4]-p[2],p[5]-p[3])/2
  cars.push({x,z,u:(p[2]-p[0])/a/2,v:(p[3]-p[1])/a/2,l:a+.2,w:b+.2});s[5]=true
 }
 for(const s of world.solids){
  if(s[3].length && s[3][1]< -530 && s[0]< -7 && s[1]===0)b1Ramps.push(s)
  const xs=s[4].filter((_,i)=>!(i%2)),zs=s[4].filter((_,i)=>i%2)
  for(let a=cell(Math.min(...xs)-.4);a<=cell(Math.max(...xs)+.4);a++)
   for(let b=cell(Math.min(...zs)-.4);b<=cell(Math.max(...zs)+.4);b++){
    const key=a+','+b
    if(!grid.has(key))grid.set(key,[])
    grid.get(key).push(s)
   }
 }
 function ground(a,b,blocking,yLevel,vacant,radius=.12){
  let best=-1000
  for(const [lo,hi,depth,r,p,car] of grid.get(cell(a)+','+cell(b))||[]){
   if(car&&vacant)continue
   let top=hi
   if(r.length){
    const dx=r[2]-r[0],dz=r[3]-r[1]
    top=r[4]+(r[5]-r[4])*clamp(((a-r[0])*dx+(b-r[1])*dz)/(dx*dx+dz*dz),0,1)
   }
   if(blocking){
    if(top>yLevel+.5&&(depth?top-depth:lo)<yLevel+1.7&&touches(p,a,b,.34))return true
   }else if(top>best&&top<=yLevel+.51&&touches(p,a,b,radius))best=top
  }
  return blocking?false:best
 }
 return {cars,b1Ramps,ground}
}
