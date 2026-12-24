import {contains,hallFloors} from './hall-density.mjs'
import {doors} from './doors.mjs'
import {noise} from './outfits.mjs'

export function navigation(areas,clear){
 const floors=hallFloors(areas)
 const links=areas.filter(([name,f])=>f==='1F'&&['East Galleria','Link Space','West 1–2 Shared Passage','South Passage','Atrium'].includes(name))
 const allowed=(x,z)=>floors.some(f=>x>=f.left&&x<=f.right&&z>=f.top&&z<=f.bottom&&f.inside(x,z))||
  links.some(([, ,p])=>contains(p,x,z))||(z>=229&&z<=255&&x>=-54&&x<=2)
 const step=1024,size=step*576,edges=new Uint8Array(size),valid=new Uint8Array(size)
 const key=(x,z)=>(z+150)*step+x+128
 const point=id=>({x:id%step-128,z:Math.floor(id/step)-150})
 const free=(x,z)=>allowed(x,z)&&clear(x,z)
 function open(id){
  if(!valid[id]){
   const {x,z}=point(id)
   valid[id]=free(x,z)?1:2
  }
  return valid[id]===1
 }
 function segment(a,b){
  const n=Math.ceil(Math.hypot(b.x-a.x,b.z-a.z)*4)
  for(let i=1;i<=n;i++)if(!free(a.x+(b.x-a.x)*i/n,a.z+(b.z-a.z)*i/n))return false
  return true
 }
 function nearest(p){
  const x=Math.round(p.x),z=Math.round(p.z)
  let best=Infinity,result
  for(let i=x-1;i<=x+1;i++)for(let j=z-1;j<=z+1;j++){
   const d=(i-p.x)**2+(j-p.z)**2,id=key(i,j)
   if(d<best&&open(id)&&segment(p,{x:i,z:j})){best=d;result=id}
  }
  return result
 }
 const directions=[1,-1,step,-step]
 function neighbors(id){
  if(!edges[id]){
   let mask=16
   const p=point(id)
   for(let i=0;i<4;i++){
    const next=id+directions[i]
    if(open(next)&&segment(p,point(next)))mask|=1<<i
   }
   edges[id]=mask
  }
  return edges[id]
 }
 const seen=new Uint32Array(size),cost=new Uint32Array(size),parent=new Int32Array(size)
 let generation=0
 function* route(start,end){
  if(!free(start.x,start.z)||!free(end.x,end.z))return null
  const from=nearest(start),goal=nearest(end)
  if(from===undefined||goal===undefined)return null
  const tag=++generation,queue=[]
  function push(id,g,prev){
   seen[id]=tag;cost[id]=g;parent[id]=prev
   const {x,z}=point(id)
   const item={id,g,rank:g+1.15*(Math.abs(x-end.x)+Math.abs(z-end.z))}
   let i=queue.length
   while(i&&queue[(i-1)>>1].rank>item.rank){
    queue[i]=queue[(i-1)>>1];i=(i-1)>>1
   }
   queue[i]=item
  }
  push(from,0,-1)
  let expanded=0
  while(queue.length&&expanded<14000){
   const {id,g}=queue[0],last=queue.pop()
   if(queue.length){
    let i=0
    while(2*i+1<queue.length){
     let k=2*i+1
     if(k+1<queue.length&&queue[k+1].rank<queue[k].rank)k++
     if(queue[k].rank>=last.rank)break
     queue[i]=queue[k];i=k
    }
    queue[i]=last
   }
   if(g!==cost[id])continue
   if(id===goal){
    const path=[end]
    for(let k=id;k!==-1;k=parent[k])path.push(point(k))
    return path.reverse()
   }
   const mask=neighbors(id)
   for(let i=0;i<4;i++)if(mask&(1<<i)){
    const next=id+directions[i]
    if(seen[next]!==tag||cost[next]>g+1)push(next,g+1,id)
   }
   if(++expanded%64===0)yield
  }
  return null
 }
 let steps,entrance
 function flood(){
  steps=new Uint16Array(size);entrance=new Uint8Array(size)
  const indoors=(x,z)=>floors.some(f=>x>=f.left&&x<=f.right&&z>=f.top&&z<=f.bottom&&f.encloses(x,z))
  let queue=[]
  for(const [i,d] of doors.entries())for(let s=-d.width/2;s<=d.width/2;s++){
   const id=key(Math.round(d.x-d.u*1.6+d.v*s),Math.round(d.z-d.v*1.6+d.u*s))
   if(!open(id)||steps[id])continue
   steps[id]=1;entrance[id]=i;queue.push(id)
  }
  while(queue.length){
   const next=[]
   for(const id of queue){
    const mask=neighbors(id)
    for(let i=0;i<4;i++){
     const to=id+directions[i],p=point(to)
     if(!(mask&(1<<i))||steps[to]||!indoors(p.x,p.z))continue
     steps[to]=steps[id]+1;entrance[to]=entrance[id];next.push(to)
    }
   }
   queue=next
  }
 }
 function doorstep(p){
  if(!steps)flood()
  const direct=nearest(p)
  if(steps[direct])return direct
  const x=Math.round(p.x),z=Math.round(p.z)
  let best=Infinity,result
  for(let i=x-1;i<=x+1;i++)for(let j=z-1;j<=z+1;j++){
   const d=(i-p.x)**2+(j-p.z)**2,id=key(i,j)
   if(d<best&&steps[id]){best=d;result=id}
  }
  return result
 }
 function exit(p,seed,entering=false){
  let id=doorstep(p)
  if(id===undefined)return null
  const path=[];let last
  while(steps[id]>1){
   const choices=directions.filter((d,i)=>steps[id+d]===steps[id]-1&&neighbors(id)&(1<<i))
   const way=choices.includes(last)&&noise(seed+id)>.12?last:choices[Math.floor(noise(seed-id)*choices.length)]
   if(way!==last)path.push(point(id))
   last=way;id+=way
  }
  const d=doors[entrance[id]],{x,z}=point(id),near=(z-d.z)*d.u-(x-d.x)*d.v
  const at=(t,s)=>({x:d.x+d.u*t-d.v*s,z:d.z+d.v*t+d.u*s})
  const limit=d.width/2-.6
  let s=noise(seed+5)*limit*(entering?1:-1)
  if(!segment(path.at(-1)||p,at(-1.6,s)))path.push({x,z})
  for(let i=0;i<4&&!segment(path.at(-1)||p,at(-1.6,s));i++)s=i<3?(s+near)/2:near
  path.push(at(-1.6,s),at(d.out,s))
  return path
 }
 function reachable(p){
  return doorstep(p)!==undefined
 }
 return {route,free,segment,exit,reachable}
}

export function bridgePath(fromEast){
 const east=[[269,1.95,0],[267.332,1.95,0],[256.395,1.95],[255,2],[237,-20],[174,-62],[170,-62],[169,-62],[118,-46],[101,-26],[93,-23],[78,-13],[77,10],[59,15],[58,23],[32,68]]
 const west=fromEast?[[31,75],[29.681,76.27],[22.362,83.589,0],[21,85,0]]:[[27.333,73.923],[20.014,81.241,0],[17,85,0]]
 const path=east.concat(west).map(([x,z,y=5.6])=>({x,z,y,bridge:true}))
 return fromEast?path:path.reverse()
}

export function* journey(nav,start,end,fromEast){
 const bridge=bridgePath(fromEast)
 const first=yield* nav.route(start,bridge[0])
 if(!first)return null
 let last=yield* nav.route(bridge.at(-1),end)
 if(!last)last=(yield* nav.route(end,bridge.at(-1)))?.reverse()
 return last?first.concat(bridge.slice(1),last):null
}
