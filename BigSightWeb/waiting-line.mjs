import {noise} from './outfits.mjs'

export const lanes=8,sit=.85,stand=.66
const group=13,abreast=.65,walk=1.15,march=1.25,react=.36,apart=5,slack=.35

// Round the corners given a radius and measure back from the end, where the wristband check is.
export function trace(corners){
 const route=[]
 for(const [i,[a,b,r]] of corners.entries()){
  if(!r){route.push([a,b]);continue}
  const to=([u,v])=>{const d=Math.hypot(u-a,v-b);return [(u-a)/d,(v-b)/d]}
  const [u,v]=[to(corners[i-1]),to(corners[i+1])]
  const bend=Math.PI-Math.acos(u[0]*v[0]+u[1]*v[1]),cut=r*Math.tan(bend/2),mid=Math.hypot(u[0]+v[0],u[1]+v[1]),far=r/Math.cos(bend/2)
  const c=[0,1].map(j=>[a,b][j]+(u[j]+v[j])/mid*far)
  const [s,e]=[u,v].map(w=>Math.atan2(b+w[1]*cut-c[1],a+w[0]*cut-c[0]))
  const sweep=Math.atan2(Math.sin(e-s),Math.cos(e-s))
  for(let k=0;k<=12;k++)route.push([c[0]+r*Math.cos(s+sweep*k/12),c[1]+r*Math.sin(s+sweep*k/12)])
 }
 const track=[[...route.at(-1),0]]
 for(let i=route.length-2;i>=0;i--){const [a,b]=route[i],[u,v,d]=track.at(-1);track.push([a,b,d+Math.hypot(a-u,b-v)])}
 return track
}
// Position a distance before the check, with an offset to the right of travel.
export function ahead(track,d,o,out){
 let i=Math.min(track.length-2,out.i||0)
 while(i>0&&track[i][2]>d)i--
 while(i<track.length-2&&track[i+1][2]<d)i++
 out.i=i
 const [a,b,s]=track[i],[u,v,e]=track[i+1],n=e-s,t=(d-s)/n,x=(a-u)/n,y=(b-v)/n
 out.along=a+(u-a)*t+y*o;out.across=b+(v-b)*t-x*o;out.u=x;out.v=y
}

// People step around lamp posts and planters, keeping the order they walk in.
const skirts=new WeakMap(),reach=40,elbow=4
export function skirt(track,open,level){
 if(skirts.has(track))return skirts.get(track)
 const out={},side=o=>(o-(lanes-1)/2)*abreast,n=Math.ceil(track.at(-1)[2]*2)+1,found=[]
 const free=(d,o)=>{ahead(track,d,o,out);return open(out.along,out.across,level(out.along,out.across))}
 for(let i=0;i<n;i++){
  if(Array.from({length:lanes},(_,k)=>k).every(k=>free(i/2,side(k))))continue
  const room=Array.from({length:reach*2+1},(_,j)=>free(i/2,(j-reach)/10)),steps=[]
  let best=room.map(()=>0)
  for(let k=0;k<lanes;k++){
   const from=[],cost=[]
   let low=Infinity,at=-1
   for(let j=0;j<room.length;j++){
    if(!k)low=0
    else if(j>=elbow&&best[j-elbow]<low){low=best[j-elbow];at=j-elbow}
    from.push(at);cost.push(room[j]?low+((j-reach)/10-side(k))**2:Infinity)
   }
   steps.push(from);best=cost
  }
  let j=best.indexOf(Math.min(...best))
  if(best[j]===Infinity)continue
  const move=[]
  for(let k=lanes-1;k>=0;k--){move[k]=(j-reach)/10-side(k);j=steps[k][j]}
  found.push([i,move])
 }
 const wide=Array.from({length:lanes},()=>new Float32Array(n)),even=wide.map(w=>w.slice())
 for(const [i,move] of found)for(let k=0;k<lanes;k++)for(let j=Math.max(0,i-4);j<=Math.min(n-1,i+4);j++)if(Math.abs(move[k])>Math.abs(wide[k][j]))wide[k][j]=move[k]
 for(let k=0;k<lanes;k++)for(let i=0;i<n;i++){
  let sum=0,m=0
  for(let j=Math.max(0,i-3);j<=Math.min(n-1,i+3);j++){sum+=wide[k][j];m++}
  even[k][i]=sum/m
 }
 const beside=(d,o)=>{
  const i=Math.max(0,Math.min(n-1,Math.round(d*2))),k=Math.max(0,Math.min(lanes-1.001,o/abreast+(lanes-1)/2)),f=Math.floor(k)
  return o+even[f][i]*(1-k+f)+even[f+1][i]*(k-f)
 }
 skirts.set(track,beside)
 return beside
}

// seats and stands hold how far each row is from the check before and after it closes up.
export function waitingLine({place,heading,seed,columns,rates,push,opens,serving,seated,post,near,pose:along,come,coming,wide=lanes,level=()=>0,staffed=590},open,player){
 const side=lane=>(lane-(wide-1)/2)*abreast
 const sizes={},cohorts=columns.map(c=>({...c,depth:c.seats.length,rows:[],stamp:0,live:false}))
 for(const c of cohorts){
  c.before=sizes[c.ticket]||0;sizes[c.ticket]=c.before+c.depth
  c.entry=opens[c.ticket]+c.before*wide*.96/rates[c.ticket]/60
  c.rise=c.stand??Math.max(625,c.entry-30)
 }
 const tickets=Object.keys(sizes)
 const own=player&&cohorts.filter(c=>c.ticket===player.ticket).reduce((a,b)=>player.arrival>=b.from&&b.from>=a.from?b:a)
 const place0=own&&Math.max(6,Math.min(own.depth-3,Math.floor(own.depth*(player.arrival-own.from)/(own.to-own.from))))
 const groups=cohorts.flatMap(c=>Array.from({length:Math.ceil(c.depth/group)},(_,g)=>{
  const at=c.from+(c.to-c.from)*Math.min(1,(g+1)*group/c.depth)
  return {c,g,at,enter:at-(c.follows?.5:coming(c,g*group)/walk/60)}
 })).sort((a,b)=>a.enter-b.enter)
 let count=0,next=0,last,tail,quota=0,clock=-1
 const out={}
 function pose(m,row,loose){
  const {c}=row,o=side(m.lane)+m.shift*(1+loose)
  out.i=m.i
  if(row.s!==undefined)come(c,row.s-m.lag*(1+3*loose),o,out)
  else along(c,row.d+m.lag*(1+loose),o,out)
  m.i=out.i;[m.x,m.z]=place(out.along,out.across);m.y=level(m.x,m.z)
  m.angle=heading(out.u,out.v)+(m.walking?0:m.glance)
 }
 function mark(c,d,o){
  out.i=0;along(c,d,o,out)
  const [x,z]=place(out.along,out.across)
  return [x,z,heading(out.u,out.v),level(x,z)]
 }
 function add(c,r,s,d=c.seats[r]){
  const row={c,r,v:0,s,d,since:0,people:[]}
  for(let lane=0;lane<wide;lane++){
   const id=seed+c.k*1000+r*wide+lane
   if(noise(id+7)<.04||c===own&&(r===place0||r===place0+1)&&(lane===(wide>>1)-1||lane===wide>>1))continue
   const lag=.2*noise(id+31),shift=.12*(noise(id)-.5)
   const [x,z,,y]=mark(c,row.d+lag,side(lane)+shift)
   if(!open(x,z,y))continue
   const m={row,lane,seed:id,phase:id,walking:false,lag,shift,glance:(noise(id+2)-.5)*.7,rests:noise(id+13)<seated}
   pose(m,row,0);row.people.push(m)
  }
  count+=row.people.length
  c.rows.push(row);c.stamp++
  return row
 }
 function drop(row){
  row.c.rows.splice(row.c.rows.indexOf(row),1);row.c.stamp++
  for(const m of row.people)m.gone=true
  count-=row.people.length
 }
 function step(row,go,loose){
  for(const m of row.people){m.walking=go>.002;m.phase+=go*7;pose(m,row,loose)}
 }
 function enter(g,minute,late=0,jumped=false){
  const {c}=g,chase=c.follows&&!jumped,start=chase&&Math.max(last?last.d+1.2:0,(tail||0)+40)
  for(let r=g.g*group;r<Math.min(c.depth,(g.g+1)*group);r++){
   const s=late*walk*60-(r-g.g*group)*.95
   const settled=c.follows||s>=coming(c,r)
   const row=add(c,r,settled?undefined:s,chase?start+(r-g.g*group)*1.1:c.follows?Math.min(c.seats[r],c.track.at(-1)[2]):undefined)
   if(settled)row.since=g.at
   else last=row
   if(chase)row.v=march
   if(c.follows)last=row
  }
 }
 function arrive(minute,dt){
  while(next<groups.length&&groups[next].enter<=minute){
   const g=groups[next],stale=minute-g.enter>20
   if(!stale&&last?.s<12&&!last.gone)break
   enter(g,minute,stale?60:0);next++
  }
  for(const c of cohorts)for(const row of c.rows){
   if(row.s===undefined)continue
   const end=coming(c,row.r),go=Math.min(walk*dt,end-row.s)
   row.s+=go
   if(row.s>=end-.001){row.s=undefined;row.since=minute;go&&c.stamp++;step(row,0,0)}
   else step(row,go,Math.min(1,(end-row.s)/12))
  }
 }
 const admitted=(ticket,minute)=>Math.max(0,minute-opens[ticket])*60*rates[ticket],released=(ticket,minute)=>Math.floor(admitted(ticket,minute)/wide/.96)
 const left=c=>c.stands[0]-1
 function depart(minute,dt,pass){
  const first=cohorts.find(c=>c.rows.length)
  // The check pauses now and then, which sends waves of stopping back through the line.
  const on=first&&minute>=opens[first.ticket]&&minute*60%90<serving
  quota=on?Math.min(6,quota+dt*rates[first.ticket]*push):0
  let front,chasing=false
  tail=undefined
  for(const c of cohorts){
   const ready=minute>=c.rise+2.5
   let live=false
   for(const row of c.rows){
    if(row.s!==undefined){live=true;continue}
    if(ready){
     const floor=minute>=c.release?0:c.stands[row.r]
     const stop=Math.max(floor||(on?-1:0),front===undefined||minute<c.release&&!c.follows?-1:front+stand+(row.r&&c.rows[0]!==row?0:apart))
     // People who have stopped set off again only once a gap has opened.
     const v=!row.v&&stop!==floor&&row.d-stop<slack?0:Math.max(0,Math.min(march,(row.d-stop)/react)),go=Math.min(v*dt,Math.max(0,row.d-Math.max(0,stop)))
     if(go>.001||row.v){row.d-=go;row.v=go>.001?v:0;live=true;step(row,go>.001?go:0,row.v/march)}
     if(row.d<.06)for(const m of row.people)if(quota>=1&&pass(m)){m.gone=true;quota--;count--}
     row.people=row.people.some(m=>m.gone)?row.people.filter(m=>!m.gone):row.people
    }
    chasing||=row.d-front>8
    front=row.d
    if(!chasing)tail=front
   }
   if(c.rows.some(r=>!r.people.length)){c.rows=c.rows.filter(r=>r.people.length);c.stamp++}
   live||=minute>=c.release&&c.rows.some(r=>r.d<left(c))
   if(live!==c.live){c.live=live;c.stamp++}
  }
 }
 // Faster clock speeds outrun the check, so shorten the line from the back.
 function trim(minute){
  for(const ticket of tickets){
   if(minute<opens[ticket])continue
   const mine=cohorts.filter(c=>c.ticket===ticket),held=mine.reduce((n,c)=>n+c.rows.length,0)
   let over=Math.min(6,held-sizes[ticket]+released(ticket,minute)-240)
   for(const c of mine.toReversed())while(over>0&&c.rows.length){drop(c.rows.at(-1));over--}
  }
 }
 function fill(minute,prime){
  count=0;next=0;last=undefined;quota=0
  for(const c of cohorts){c.rows=[];c.stamp++;c.live=false}
  while(next<groups.length&&groups[next].enter<=minute){const g=groups[next++];enter(g,minute,minute-g.enter,true)}
  let front
  for(const ticket of tickets){
   let gone=released(ticket,minute)
   if(gone)prime(rates[ticket],minute-opens[ticket],gone<sizes[ticket])
   for(const c of cohorts)if(c.ticket===ticket){
    for(const row of [...c.rows]){
     if(gone>0){gone--;drop(row);continue}
     if(row.s!==undefined||minute<c.rise+2.5)continue
     const home=c.stands[row.r]
     const moved=minute<c.release?home:Math.max(0,home-(minute-c.release)*60*march)
     row.d=Math.min(home,Math.max(moved,front===undefined?0:front+(minute<opens[ticket]?stand:.92)+(row===c.rows[0]?apart:0)))
     front=row.d;step(row,0,0)
    }
   }
  }
 }
 function tick(minute,dt,pass=()=>true,prime=()=>{}){
  if(clock<0||minute<clock||minute-clock>3)fill(minute,prime)
  clock=minute
  arrive(minute,dt);depart(minute,dt,pass);trim(minute)
 }
 const resting=(m,minute)=>m.rests&&m.row.s===undefined&&minute-m.row.since>2&&minute<m.row.c.rise+2.5*noise(m.seed+17)
 const each=f=>{for(const c of cohorts)for(const row of c.rows)for(const m of row.people)f(m)}
 function spot(){
  if(!own)return
  const row=own.rows.find(r=>r.r===place0)
  if(row&&row.s===undefined)return mark(own,row.d,0)
  if(own.follows&&last)return mark(own,last.d+1.5,0)
  for(const c of cohorts.toReversed()){
   if(c.ticket!==own.ticket||c.from>own.from)continue
   const back=c.rows.findLast(r=>r.s===undefined&&r.people.length)
   if(!back)continue
   const p=mark(c,back.d+1.05,0)
   if(open(p[0],p[1],p[3]))return p
  }
  return mark(own,own.seats[place0],0)
 }
 // Where the person holding the tail sign stands.
 function rear(){
  for(const c of cohorts.toSorted((a,b)=>b.from-a.from)){
   const row=c.rows.findLast(r=>r.s===undefined)
   if(row)return mark(c,(c.follows&&tail!==undefined?tail:row.d)+1,0)
  }
 }
 // Staff stand either side of the route and walk ahead of each block.
 function staff(minute){
  const list=[],back=rear()
  if(back&&open(back[0],back[1],back[3]))list.push({x:back[0],y:back[3],z:back[1],seed:seed+282000,angle:back[2]})
  if(minute<staffed||!cohorts.some(c=>c.rows.length))return list
  const at=(c,d,o,id,turn=0)=>{const [x,z,angle,y]=mark(c,d,o);if(open(x,z,y))list.push({x,y,z,seed:id,angle:angle+turn})}
  const end=cohorts.at(-1),beside=side(wide-1)+1.8
  for(let d=6,i=0;d<post;d+=15,i++)at(end,d,i%2?beside:-beside,seed+280000+i,i%2?-Math.PI/2:Math.PI/2)
  for(const c of cohorts){
   const row=c.rows[0]
   if(row&&row.r===0&&row.s===undefined&&minute>=c.rise)at(c,Math.max(-.5,row.d-1.7),(c.k%3-1)*.8,seed+281000+c.k)
  }
  return list
 }
 return {tick,cohorts,resting,each,staff,spot,rear,mark,near,level,wide,rows:tickets.reduce((n,t)=>n+sizes[t],0),get count(){return count}}
}
