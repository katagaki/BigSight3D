// Approximate aisle visitors and facing tables on both sides, excluding sellers.
export const samples={
 E123:[[14,10],[27,10]],
 E7:[[12,6]],
 S12:[[7,5]]
}
function ratio(rows){
 return rows.reduce((n,[people])=>n+people,0)/rows.reduce((n,[,tables])=>n+tables,0)
}
const pooled=ratio(Object.values(samples).flat())
const busy=ratio([samples.E123[1]])/ratio(samples.E123)
export function curve(points,t){
 if(t<=points[0][0])return points[0][1]
 for(let i=1;i<points.length;i++){
  const [x,y]=points[i],[u,v]=points[i-1]
  if(t<=x)return v+(y-v)*(t-u)/(x-u)
 }
 return points.at(-1)[1]
}
// Hall occupancy relative to the photographed busy period.
const day=[[630,0],[660,.18],[690,.45],[720,.9],[735,1],[755,.94],[780,1],[810,.96],[840,.8],[870,.6],[900,.38],[930,.18],[960,0]]
export const activity=minute=>curve(day,minute)
export function activityScale(minute,attendance){
 return activity(minute)*attendance/130000
}
export function density(hall,minute,attendance){
 const base=samples[hall]?ratio(samples[hall]):pooled
 return base*busy*activityScale(minute,attendance)
}

export function visitorTarget(booth,minute,attendance){
 const {hall,x,z}=booth
 const patch=1+.32*Math.sin(x*.24+z*.12)+.22*Math.sin(z*.32-x*.09)
 return density(hall,minute,attendance)*patch
}

export function crossings(booths,spacing=.68){
 const rows=new Map(),lanes=[]
 for(const {x,z,dx} of booths){
  const axis=dx?'x':'z',u=dx?x:z,v=dx?z:x
  const id=axis+u.toFixed(2)
  if(!rows.has(id))rows.set(id,[])
  rows.get(id).push({u,v,axis})
 }
 for(const row of rows.values()){
  row.sort((a,b)=>a.v-b.v)
  for(let i=1;i<row.length;i++){
   const {u,v,axis}=row[i],gap=v-row[i-1].v
   if(gap<3.5||gap>24)continue
   for(let j=0;j<gap-2.35;j+=spacing){
    const along=v-1.35-j
    for(let k=-3;k<=3;k++){
     const across=u+k*spacing
     const [x,z]=axis==='x'?[across,along]:[along,across]
     lanes.push({x,z,dx:axis==='x'?0:1,dz:axis==='x'?1:0})
    }
   }
  }
 }
 return lanes
}

export function pace(speed,nearby){
 if(nearby<=0)return speed
 const free=speed+(Math.min(1.65,speed)-speed)*Math.min(1,nearby*2)
 return Math.max(.35,free/(1+.31*nearby))
}

export function contains(p,x,z){
 let inside=false
 for(let i=0,j=p.length-2;i<p.length;j=i,i+=2){
  const a=p[i],b=p[i+1],c=p[j],d=p[j+1]
  if((b>z)!==(d>z)&&x<a+(c-a)*(z-b)/(d-b))inside=!inside
 }
 return inside
}

export function hallFloors(areas){
 const floors=[]
 for(const [name,level,p] of areas){
  if(level!=='1F'||!/^(East [1237]|West [12]|South [12])$/.test(name))continue
  const xs=p.filter((_,i)=>i%2===0),zs=p.filter((_,i)=>i%2)
  const rooms=areas.filter(([n,f])=>f==='1F'&&n.startsWith(name+' ')&&/Room|Office|Lift|Stairs|Restroom|Loading/.test(n))
  const inside=(x,z)=>contains(p,x,z)&&!rooms.some(([,,r])=>contains(r,x,z))
  floors.push({name,inside,encloses:(x,z)=>contains(p,x,z),p,left:Math.min(...xs),right:Math.max(...xs),top:Math.min(...zs),bottom:Math.max(...zs)})
 }
 return floors
}

export function openAisles(floors,booths,cx,cz,spacing){
 const cells=new Set(),lanes=[]
 const key=(i,j)=>i*10000+j
 for(const {x,z} of booths){
  for(let i=Math.ceil((x-2.45)/spacing);i<=(x+2.45)/spacing;i++){
   for(let j=Math.ceil((z-2.45)/spacing);j<=(z+2.45)/spacing;j++){
    if((x-i*spacing)**2+(z-j*spacing)**2<2.45**2)cells.add(key(i,j))
   }
  }
 }
 for(const {inside,p,left,right,top,bottom} of floors){
  if(cx+68<left||cx-68>right||cz+68<top||cz-68>bottom)continue
  for(let i=Math.ceil(Math.max(cx-68,left)/spacing);i<=Math.min(cx+68,right)/spacing;i++){
   for(let j=Math.ceil(Math.max(cz-68,top)/spacing);j<=Math.min(cz+68,bottom)/spacing;j++){
    const x=i*spacing,z=j*spacing
    if(cells.has(key(i,j))||(x-cx)**2+(z-cz)**2>68**2||!inside(x,z))continue
    let dx=0,dz=1,best=Infinity
    for(let k=0,l=p.length-2;k<p.length;l=k,k+=2){
     const a=p[k],b=p[k+1],u=p[l]-a,v=p[l+1]-b,length=Math.hypot(u,v)
     if(!length)continue
     const t=Math.max(0,Math.min(1,((x-a)*u+(z-b)*v)/(length*length)))
     const dist=(x-a-t*u)**2+(z-b-t*v)**2
     if(dist<best){best=dist;dx=v/length;dz=-u/length}
    }
    lanes.push({x,z,dx,dz,inside})
   }
  }
 }
 return lanes
}
