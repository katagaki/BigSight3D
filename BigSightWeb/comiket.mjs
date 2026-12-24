import spaces from './spaces.json' with {type:'json'}
import maps from './c109.json' with {type:'json'}
import {noise} from './outfits.mjs'
import {curve} from './hall-density.mjs'

export {admission,baseline} from './admission.mjs'

export const halls=['E123','E7','W12','S12']
const width=1.8
// Partitions and pillars crossing a table row: axis, row position, start, end.
const obstacles={
 E123:[['x',106.72,262.33,262.54],['x',106.72,316.27,316.48],['x',106.72,402.83,403.21],['x',106.72,419.09,419.3],['x',106.72,447.62,447.83],['x',106.72,495.37,495.75]],
 E7:[],
 W12:[73.68,-57.08].flatMap(x=>[85.3,107.3,151.3].map(z=>['z',x,z-.62,z+.62])),
 S12:[['x',258.58,-19.02,-18.82]]
}
function pack(run,axis,walls){
 const middle=(run[0][axis]+run.at(-1)[axis])/2
 const place=(list,at)=>list.forEach((b,i)=>{b[axis]=at+(i-(list.length-1)/2)*width})
 place(run,middle)
 const half=run.length*width/2
 const wall=walls.find(([,,lo,hi])=>middle-half<hi&&middle+half>lo)
 if(!wall)return
 const [,,lo,hi]=wall,back=middle+half-lo,ahead=hi-middle+half
 if(Math.min(back,ahead)<2){place(run,back<ahead?middle-back:middle+ahead);return}
 const before=run.filter(b=>b[axis]<(lo+hi)/2),after=run.slice(before.length)
 if(before.length)place(before,Math.min((before[0][axis]+before.at(-1)[axis])/2,lo-before.length*width/2))
 if(after.length)place(after,Math.max((after[0][axis]+after.at(-1)[axis])/2,hi+after.length*width/2))
}

export function floorPlan(day,hall){
 const variant=hall==='W12'&&day===2?2:hall.startsWith('E')&&day===3?3:1
 const {tables,marks}=maps[variant+hall]
 function project(u,v){
  switch(hall){
   case 'E123':return [499.78-u*2.256,111.08-v*2.0384]
   case 'E7':return [572.86+u*1.8816,-135.39+v*1.8216]
   case 'W12':return [96.11-u*1.9503,195-v*2]
   case 'S12':return [-82.5+v*2.06,257.5+u*2.16]
  }
 }
 const booths=tables.map(([u,v,block,n,face],i)=>{
  const [mapX,floorZ]=project(u,v)
  const x=hall==='E7'&&block==='A'&&n<19?mapX-1.2:mapX
  const z=hall==='E123'&&face===2&&n!==32?floorZ-1.3:floorZ
  const [a,b]=project(u+(Math.abs(face)===1?face:0),v+(Math.abs(face)===2?face/2:0))
  const dx=Math.sign(a-mapX),dz=Math.sign(b-floorZ)
  const seed=(i*7919+day*371+n*97)%1009
  return {hall,x,z,dx,dz,block,n,seed,ids:spaces[day+hall][i],wall:'アAめあa'.includes(block)}
 })
 const rows=new Map()
 for(const b of booths){
  const axis=b.dx?'z':'x',across=b.dx?b.x:b.z,id=axis+Math.round(across*10)
  if(!rows.has(id))rows.set(id,{axis,across,list:[]})
  rows.get(id).list.push(b)
 }
 for(const {axis,across,list} of rows.values()){
  const walls=obstacles[hall].filter(o=>o[0]===axis&&Math.abs(o[1]-across)<.3)
  list.sort((a,b)=>a[axis]-b[axis])
  for(let start=0,end;start<list.length;start=end){
   end=start+1
   while(end<list.length&&list[end][axis]-list[end-1][axis]<=2.5)end++
   const run=list.slice(start,end)
   if(run.length>3)run[0].end=run.at(-1).end=true
   pack(run,axis,walls)
  }
 }
 return {booths,marks:marks.map(([u,v,label])=>[...project(u,v),label])}
}

export function readCounts(csv){
 const [header,...rows]=csv.trim().split(/\r?\n/)
 if(header.trim().toLowerCase()!=='wcid,count')throw Error('Expected wcid,count as the first row.')
 const known=new Set(Object.values(spaces).flat(2))
 const counts=new Map()
 for(const row of rows){
  const [id,n]=row.split(',').map(Number)
  if(!/^\d+,\d+$/.test(row)||!known.has(id)||!Number.isSafeInteger(n)||counts.has(id))
   throw Error('Use unique C109 IDs and nonnegative integer counts.')
  counts.set(id,n)
 }
 if(!counts.size)throw Error('The file contains no counts.')
 return counts
}

// Queue length through the day. Early entrants go to the walls first and reach the rows later.
const lines={
 wall:[[630,.3],[650,.8],[675,1],[750,.95],[810,.65],[870,.35],[930,.12],[960,0]],
 row:[[640,0],[660,.12],[690,.45],[720,1],[800,1],[840,.7],[870,.45],[930,.12],[960,0]]
}
// People ahead at the busiest point: scale, tail exponent, cap.
const appeal={wall:[4,1.15,400],end:[1.1,.8,40],row:[.25,.8,25]}
const chance=(id,k)=>noise(id%100003+k*1013)

export function popularity(booth,side=0,counts){
 const id=booth.ids?.[side],interest=counts?.get(id)
 if(interest!==undefined)return Math.min(400,interest*.025)
 const [scale,tail,cap]=appeal[booth.wall?'wall':booth.end?'end':'row']
 return Math.min(cap,scale*(1-chance(id??booth.seed,1))**-tail)
}

export function closing(booth,side=0,counts){
 const id=booth.ids?.[side]??booth.seed,r=k=>chance(id,k)
 const hot=popularity(booth,side,counts)>=25
 const sold=r(2)<(hot?.7:.35)?Math.round((hot?700:735)+(hot?160:215)*r(3)):Infinity
 const early=r(4)<.6?840+118*r(5)**.67:Infinity
 return {sold,pack:Math.round(sold<Infinity?Math.max(sold+20,Math.min(early,900+50*r(5))):early)}
}

export function demand(booth,minute,example=0,side=0,counts,pressure=1){
 const id=booth.ids?.[side],interest=counts?.get(id)
 const seed=id??booth.seed
 const seconds=22+seed%34
 if(example)return {count:Math.max(0,Math.floor(example*60/seconds)-1),minutes:example,seconds}
 const peak=popularity(booth,side,counts),{sold,pack}=closing(booth,side,counts)
 if(minute>=Math.min(sold,pack))return {count:0,minutes:0,seconds,interest,peak,sold,pack,shut:true}
 const load=curve(lines[booth.wall?'wall':'row'],minute)*Math.min(1,(sold-minute)/25)
 const count=Math.round(peak*pressure*load*(.8+.2*Math.cos(minute/11+seed)))
 return {count,minutes:Math.ceil((count+1)*seconds/60),seconds,interest,peak,sold,pack}
}
