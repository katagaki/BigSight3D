import {curve} from './hall-density.mjs'
import {lanes,sit,stand,trace,ahead,waitingLine} from './waiting-line.mjs'

// Metres along the lot (towards East 8) and across it (towards the sea).
const origin=[685.6,-3],p=-.52,q=.854
export const place=(along,across)=>[origin[0]+p*along+q*across,origin[1]+q*along-p*across]
const heading=(a,b)=>Math.atan2(p*a+q*b,q*a-p*b)

const zone=8,early=8
const centre=k=>121-k*6.4-Math.floor(k/zone)*2

const from=(x,z)=>[p*(x-origin[0])+q*(z-origin[1]),q*(x-origin[0])-p*(z-origin[1])]
// Out along the seawall, round the south end of East 8, then up the road between the old and new halls.
const corners=[[-330,90],[48,90,12],[147,30,10],[...from(556,92),10],[...from(529,86),10],from(526.5,62)]
const trunk=trace(corners)
// Each column walks towards the sea and turns into the route, which bends with the seawall further south.
const tail=-3,shore=corners[0][1],bend=corners[1][0],slope=(shore-corners[2][1])/(corners[2][0]-bend)
const join=a=>{
 const south=a>bend-8,angle=south?Math.PI/2+Math.atan(slope):Math.PI/2,r=south?5:7,cut=r*Math.tan(angle/2)
 const meet=south?shore-(a-bend)*slope:shore,u=Math.sin(angle),v=Math.cos(angle)
 const at=[a+u*cut,meet+v*cut],i=trunk.reduce((b,t,j)=>Math.hypot(t[0]-at[0],t[1]-at[1])<Math.hypot(trunk[b][0]-at[0],trunk[b][1]-at[1])?j:b,0)
 const along=[i-1,i].filter(j=>trunk[j]&&trunk[j+1]).map(j=>{
  const [x,y,d]=trunk[j],[w,z,e]=trunk[j+1],n=e-d,t=Math.max(0,Math.min(1,((at[0]-x)*(w-x)+(at[1]-y)*(z-y))/n/n))
  return [Math.hypot(x+(w-x)*t-at[0],y+(z-y)*t-at[1]),d+n*t]
 }).sort((a,b)=>a[0]-b[0])[0]
 const edge=meet-cut,head=edge-(south?5:7),depth=Math.floor((head-tail)/sit)
 return {join:along[1],edge,angle,r,head,depth,lead:edge-head+r*angle}
}

// Past the check most people turn into East 3 through its side shutters. The rest carry on to the link with East 7.
const shutter=[[525.8,63.2,0,1.95],[525.4,56,0,2],[522.5,48.5,0,2.1],[516,43.5,0,2.2],[508,41.8,0,2.2],[498,41.4,0,2.1],[495.6,38,0,2],[495.2,33,0,2],[492,28.2,0,2],[471.5,27.6,0,2]]
const link=[[528.4,63.2,0,.65],[529.4,54,0,.8],[534,37,0,1],[545,25.6,0,1],[550.2,21.6,0,.6],[550.6,16.5,0,.8],[551.4,9.5,0,.8],[553.4,3,0,1],[563,-2.2,0,1.6],[575,-5,0,1.6],[584.2,-18.7,0,1],[597.7,-27.7,0]]
export const marches=[shutter,[...shutter,[378,27.6,0,2]],[...shutter,[378,27.6,0,2],[285.5,27.6,0,2]],link]

function leaving(c,d,o,out){
 const e=d-c.join,arc=c.r*c.angle
 if(e<=0)return ahead(trunk,d,o,out)
 if(e>arc){out.along=c.centre+o;out.across=c.edge-e+arc;out.u=0;out.v=1;return}
 const t=(arc-e)/c.r
 out.along=c.centre+c.r-(c.r-o)*Math.cos(t);out.across=c.edge+(c.r-o)*Math.sin(t);out.u=Math.sin(t);out.v=Math.cos(t)
}
const start=-345,aisle=-19,swing=6
const coming=(c,row)=>c.centre-swing-start+swing*Math.PI/2+c.head-row*sit-aisle-swing
function arriving(c,s,o,out){
 const straight=c.centre-swing-start,arc=swing*Math.PI/2
 if(s<=straight){out.along=start+s;out.across=aisle-o;out.u=1;out.v=0;return}
 if(s>=straight+arc){out.along=c.centre+o;out.across=aisle+swing+s-straight-arc;out.u=0;out.v=1;return}
 const t=(s-straight)/swing
 out.along=c.centre-swing+(swing+o)*Math.sin(t);out.across=aisle+swing-(swing+o)*Math.cos(t);out.u=Math.cos(t);out.v=Math.sin(t)
}

// Minute each column is filled, as columns completed so far.
const filling={early:[[0,450],[2,485],[3,502],[4,518],[5,532],[8,605]],am:[[0,365],[11,405],[21,450],[27,490],[36,545],[48,645]]}

export function lot(open,participants=130000,surge=1,player){
 const morning=Math.max(zone,Math.min(48,Math.round(48*participants/150000)))
 const filled=(ticket,n)=>curve(filling[ticket],ticket==='am'?n*48/morning:n)
 const columns=Array.from({length:early+morning},(_,k)=>{
  const ticket=k<early?'early':'am',i=k<early?k:k-early,column=centre(k),line=join(column),base=line.join+line.lead
  const spaced=gap=>Array.from({length:line.depth},(_,r)=>base+r*gap)
  return {k,ticket,centre:column,...line,seats:spaced(sit),stands:spaced(stand),from:filled(ticket,i),to:filled(ticket,i+1),
   stand:ticket==='early'?600:undefined,release:ticket==='early'?(k<4?605:627):640,fences:[[3.2,k%zone===0],...k%zone===zone-1||k===early+morning-1?[[-3.2,true]]:[]],name:(Math.floor(k/zone)+1)+'の'+(k%zone+1)+' 列'}
 })
 // People per second past the wristband check.
 const rates={early:7.7/surge,am:7.7/surge}
 return waitingLine({place,heading,seed:700000,columns,rates,push:1.49,opens:{early:630,am:660},serving:83,seated:.88,post:columns.at(-1).join,
  near:(x,z)=>Math.hypot(x-735,z+70)<300,pose:leaving,come:arriving,coming},open,player)
}
