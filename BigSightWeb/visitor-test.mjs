import {pedestrian,advanceTraffic} from './traffic.mjs'
import {doors} from './doors.mjs'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {gunzipSync} from 'node:zlib'
import {outfit,reach,haul} from './outfits.mjs'
import {navigation,journey} from './navigation.mjs'
import {visitors} from './visitors.mjs'
import {floorPlan,halls} from './comiket.mjs'
import {concourse} from './concourse.mjs'
import {lot,place} from './lot.mjs'
import {cameras} from './cameras.mjs'
import {promenade,afternoon,cleared} from './promenade.mjs'
import {bands,rooftop} from './rooftop.mjs'
import {lanes,skirt,trace,ahead} from './waiting-line.mjs'

const winter=Array.from({length:500},(_,i)=>outfit(i,true))
const summer=winter.map((_,i)=>outfit(i,false))
for(const group of [winter,summer]){
 assert.ok(group.some(g=>g.left&&g.right))
 assert.ok(group.some(g=>!g.left&&!g.right))
 const wide=group.find(g=>g.right?.wide&&!g.left)
 assert.ok(reach(wide,0,.707,.707)>reach(wide,0,-.707,.707))
}
for(const [i,g] of winter.entries()){
 assert.ok(g.radius>summer[i].radius)
 assert.deepEqual(g.left,summer[i].left)
}

const world=JSON.parse(gunzipSync(readFileSync('public/data/world.bin')))
const plans=halls.map(h=>floorPlan(1,h))
const barrier=(x,z)=>Math.abs(x-361)>.3||z>75
const nav=navigation(world.areas,barrier)
const search=nav.route({x:357,z:66},{x:366,z:66})
let step
do{step=search.next()}while(!step.done)
assert.ok(step.value.some(p=>p.z>75))
const open=navigation(world.areas,()=>true)
for(const east of [true,false]){
 const a={x:361,z:66},b={x:-50,z:283}
 const trip=journey(open,east?a:b,east?b:a,east)
 do{step=trip.next()}while(!step.done)
 assert.ok(step.value.some(p=>p.bridge&&p.y===5.6))
 assert.deepEqual(step.value.at(-1),east?b:a)
}
assert.ok(doors.length>20)
for(const [i,spot] of [{x:361,z:66},{x:600,z:-60},{x:60,z:100},{x:-50,z:283}].entries())for(const entering of [true,false]){
 const path=open.exit(spot,i,entering),end=path.at(-1)
 const d=doors.find(d=>Math.abs((end.x-d.x)*d.u+(end.z-d.z)*d.v-d.out)<.01&&Math.abs((end.z-d.z)*d.u-(end.x-d.x)*d.v)<d.width/2)
 assert.ok(d,'route ends beyond a doorway')
 for(const [k,p] of path.entries())if(k<path.length-2)assert.ok(open.segment(k?path[k-1]:spot,p))
}
assert.equal(open.exit({x:0,z:-100},1),null)
const shift=visitors(plans,world.areas,()=>true,new Map(),1,true,40)
for(let i=0;i<400;i++){
 const before=new Set(shift.people)
 shift.tick(628+i*.02,.12)
 for(const p of shift.people)if(!before.has(p))assert.ok(p.state==='entering'&&doors.some(d=>Math.hypot(p.x-d.x,p.z-d.z)<d.out+d.width))
}
assert.ok(shift.people.length>0&&shift.people.length<6)
shift.tick(958,.1)
for(let i=0;i<6000&&shift.people.length;i++){
 const before=[...shift.people]
 shift.tick(Math.min(960,958+i*.02),.3)
 for(const p of before)if(p.gone)assert.ok(doors.some(d=>Math.hypot(p.x-d.x,p.z-d.z)<d.out+d.width))
}
assert.equal(shift.people.length,0)
const sim=visitors(plans,world.areas,barrier,new Map(),1,true,96)
sim.tick(620,0)
assert.equal(sim.people.length,0)
for(let i=0;i<900;i++){
 sim.tick(710+i/24,.25)
 for(const p of sim.people){
  assert.ok(barrier(p.x,p.z))
  if(p.state==='queued'){
   const q=sim.queues.get(p.target.id)
   assert.equal(p.rank,q.ahead+q.members.indexOf(p))
  }
 }
}
assert.ok(sim.stats.joins>0&&sim.stats.served>0&&sim.stats.transfers>0)
assert.equal(sim.stats.joins-sim.stats.served-sim.stats.missed,sim.people.filter(p=>p.state==='queued').length)
assert.ok(sim.people.some(p=>p.visits>=2))
sim.tick(960,.1)
assert.equal(sim.queues.size+sim.people.length,0)

const flow=concourse(()=>true)
const watch={x:200,z:-45}
flow.tick(629,.1,watch)
assert.equal(flow.people.length,0)
flow.tick(640,.1,watch)
const quiet=flow.people.length
flow.tick(860,.1,watch)
assert.ok(quiet>0&&flow.people.length>quiet*3)
const before=new Map(flow.people.map(p=>[p,[p.x,p.z]]))
for(let i=0;i<300;i++)flow.tick(860+i/600,.1,watch)
for(const [p,[x,z]] of before)assert.ok(p.gone||Math.hypot(p.x-x,p.z-z)<45)
for(const lane of flow.lanes)for(const [i,p] of lane.path.entries())if(i)assert.ok(Math.abs(p.y-lane.path[i-1].y)<1)
assert.ok(flow.crowding(watch.x,watch.z,0)===0)
const home=flow.join(361,2.4,12345)
assert.equal(home.seed,12345)
assert.ok(home.lane.flow==='home'&&Math.hypot(home.x-361,home.z-2.4)<5)
assert.equal(flow.join(0,-300,1),false)
flow.tick(959,0,watch)
for(let i=0;i<12000&&flow.people.length;i++)flow.tick(960,.2,watch)
assert.equal(flow.people.length,0)

assert.ok(winter.every((_,i)=>{const g=outfit(i,true,0);return !g.left&&!g.right}))
assert.ok(haul(630)===0&&haul(700)>0&&haul(800)===1)
const guest={ticket:'am',arrival:570,entry:712},park=lot(()=>true,150000,1,guest)
park.tick(400,.15)
const first=park.count
park.tick(620,.15)
assert.ok(first>200&&park.count>30000&&park.count<40000)
const seats=[],mine=park.spot();park.each(m=>{if(m.row.s===undefined)seats.push(m)})
assert.ok(seats.every(m=>Math.hypot(m.x-mine[0],m.z-mine[1])>.4))
assert.ok(seats.filter(m=>Math.cos(m.angle-mine[2])>.9).length>seats.length*.9)
assert.ok(park.cohorts.every((c,i)=>!i||place(c.centre,0)[1]<place(park.cohorts[i-1].centre,0)[1]))
const resting=minute=>{let n=0;park.each(m=>{n+=park.resting(m,minute)});return n}
assert.ok(resting(580)>park.count*.7&&resting(600.1)<resting(599))
// Nobody passes the check before opening. Columns then leave in order, each behind the last.
const line=lot(()=>true,150000),through=[]
line.tick(604,.15)
const heads=line.cohorts.map(c=>c.rows[0]?.d)
for(let m=604;m<629.9;m+=.0025)line.tick(m,.15,m=>through.push(m))
assert.equal(through.length,0)
const [one,,,four,five,six]=line.cohorts
assert.ok(one.rows[0].d<.1&&four.rows[0].d<heads[3]-60&&five.rows[0].d<heads[4]-60)
for(let m=629.9;m<650;m+=.0025){
 line.tick(m,.15,m=>through.push(m))
 let front=-Infinity
 for(const c of line.cohorts)if(m>640||c.ticket==='early')for(const row of c.rows)if(row.d<c.join){assert.ok(row.d>=front+.5);front=row.d}
}
assert.ok(through.length>2800&&through.every((m,i)=>!i||m.row.c.k>=through[i-1].row.c.k))
line.each(m=>assert.ok(!m.gone&&m.row.people.includes(m)))
// A pause at the check travels back through a moving line.
const waves=new Set()
for(let m=665;m<669;m+=.0025){line.tick(m,.15);for(const row of line.cohorts.flatMap(c=>c.rows))if(row.d>20&&row.d<200)waves.add(row.v===0)}
assert.equal(waves.size,2)
park.tick(735,.15)
assert.equal(park.count,0)
assert.ok(lot(()=>true,130000).rows<park.rows)
const exit=concourse(()=>true),path=exit.lanes.filter(l=>l.flow==='lot').at(-1).path
exit.tick(700,.1,watch)
const entrant=exit.gates.lot.enter(path[1].x,path[1].z,7,7)
assert.ok(entrant.lane.flow==='lot'&&!entrant.gear.left&&!entrant.gear.right)
const turned=[0,3,5,6,7].map(side=>concourse(()=>true).gates.lot.enter(path[1].x,path[1].z,7,side).lane.path.at(-1))
assert.ok(turned.every((p,i)=>i<3?p.x<500&&p.z>0:p.x>590&&p.z<0))
exit.gates.lot.prime(7.7,20)
const files=exit.people.filter(p=>p.lane.flow==='lot')
assert.ok(files.length>200)
for(let i=0;i<200;i++)exit.tick(700+i/600,.1,watch)
for(const p of files)if(p.leader&&!p.leader.gone&&!p.gone)assert.ok(p.leader.s-p.s>.7)

// The West line stays off the roads and empties up the bridge stairs in order.
const west=promenade(()=>true,150000),climbing=concourse(()=>true),passed=[]
// The plaza fills as filmed at C108: west and canopy sides by 07:47, then the centre, while the first blocks move up.
const standing=(line,minute,x0,x1,z0,z1)=>{let n=0;line.tick(minute,.15);line.each(m=>{n+=m.row.s===undefined&&m.x>x0&&m.x<x1&&m.z>z0&&m.z<z1});return n}
assert.ok(standing(west,467,-46,-10,-420,-350)>1800&&standing(west,467,10,30,-420,-350)>900)
assert.equal(standing(west,467,-9,9,-420,-262),0)
for(let m=519;m<539;m+=.0025)west.tick(m,.15)
assert.ok(standing(west,539,-9,9,-420,-350)>1600&&standing(west,539,-6,8,-330,-270)>1000)
assert.equal(standing(west,539,-46,-32,-420,-350),0)
west.tick(610,.15)
west.each(m=>assert.ok(m.row.s!==undefined||!(m.x>-125&&m.x<-108||m.x>-281&&m.x<-258)&&m.z<-268))
west.tick(650,.15)
assert.ok(west.count>13000&&west.count<16000)
west.each(m=>assert.ok(m.x>-370?m.y<4.7:m.y>4.5))
for(let m=650;m<666;m+=.0025){
 climbing.tick(m,.15,watch)
 west.tick(m,.15,p=>{const q=climbing.gates.promenade.enter(p.x,p.z,p.seed,p.lane);if(q)passed.push([p,q]);return q})
}
assert.ok(passed.length>2000&&passed.every(([p],i)=>!i||p.row.c.k>=passed[i-1][0].row.c.k))
assert.ok(passed.every(([p,q])=>q.lane.flow==='promenade'&&(q.lane.path[4].x<.8)===(p.lane<4)))
assert.ok(new Set(passed.map(([,q])=>q.lane)).size===5&&climbing.people.some(p=>p.y>1&&p.y<5&&p.moving))
west.tick(730,.15)
assert.equal(west.count,0)

const run=(line,from,to,each=()=>{})=>{
 const out=[]
 for(let m=from;m<to;m+=.0025){line.tick(m,.15,p=>out.push([p.row.c.k,m]));each(m)}
 return out
}
const apart=line=>{
 let front=-Infinity
 for(const c of line.cohorts)for(const row of c.rows)if(row.s===undefined){assert.ok(row.d>front+.4);front=row.d}
}
// The afternoon line folds beyond the bridge, moves up through the plaza after the morning line, and latecomers join its tail without overtaking.
const pm=afternoon(()=>true,150000)
pm.tick(660,.15)
assert.ok(pm.count>6000&&pm.count<8000)
pm.each(m=>assert.ok(m.row.s!==undefined||m.x<-484&&!(m.x>-565&&m.x<-544)))
assert.ok(cleared(150000)>690&&cleared(130000)<cleared(150000))
assert.equal(run(pm,660,749.9,m=>m>700&&apart(pm)).length,0)
assert.ok(pm.count>19000&&standing(pm,749.9,-46,30,-420,-340)>4000)
const entered=run(pm,749.9,846,()=>apart(pm))
assert.ok(entered.length>28000&&pm.count===0&&entered.every(([k],i)=>!i||k>=entered[i-1][0]))
const first13=entered.find(([k])=>pm.cohorts[k].from>=780)[1]
assert.ok(first13>820&&first13<845)
assert.ok(afternoon(()=>true,120000).rows<pm.rows/2)
const late=afternoon(()=>true,150000,1,{ticket:'pm',arrival:765})
late.tick(765,0)
assert.ok(late.spot()[0]<-377&&late.rear())

// Early West entrants take wristbands by the cafe, then stand on the roof in three lines.
const reception=bands(()=>true,150000)
reception.tick(479,.15)
assert.ok(reception.count>3000)
reception.each(m=>assert.ok(m.row.s!==undefined||m.y>=0&&m.y<=5.6))
assert.ok(run(reception,479,540).length>5000)
const roof=rooftop.map(l=>l.make(()=>true,150000))
for(const [i,l] of roof.entries()){
 l.tick(629,.15)
 l.each(m=>assert.equal(m.y,15))
 assert.ok(Math.abs(l.count-[3487,1347,731][i])<40)
 const out=run(l,629,655)
 assert.ok(out.every(([,m])=>m>=630)&&l.count===0)
 assert.ok(out.at(-1)[1]>637&&out.at(-1)[1]<653)
}
for(const [name,lanes] of [['afternoon',7],['circles',9],['westCorporate',2],['southCorporate',1],['bands',1]]){
 const routes=climbing.lanes.filter(l=>l.flow===name)
 assert.equal(routes.length,lanes)
 for(const {path} of routes)for(const [i,p] of path.entries())if(i)assert.ok(Math.abs(p.y-path[i-1].y)<1.2)
}
// People part around a post in the middle of the line and close up again.
const way=trace([[0,0],[60,0]]),post=(x,z)=>Math.abs(x-30)>.4||Math.abs(z)>.5,beside=skirt(way,post,()=>0),at={}
for(let d=0;d<60;d+=.25){
 const files=Array.from({length:lanes},(_,k)=>beside(d,(k-3.5)*.65))
 assert.ok(files.every((o,k)=>(ahead(way,d,o,at),post(at.along,at.across))&&(!k||o>files[k-1]+.3)))
 if(d<20||d>40)assert.ok(files.every((o,k)=>Math.abs(o-(k-3.5)*.65)<1e-6))
}

assert.equal(cameras.length,8)
for(const c of cameras)assert.ok(c.y>20&&c.pitch<0&&c.lens<75)

const makeWalker=(walk=true,leader=null)=>pedestrian([0,0,winter[0],0],1,0,4,walk,null,leader)
const walker=makeWalker()
const browser=makeWalker(false)
const partner=makeWalker(true,walker)
const stepTraffic=(m,free=()=>true,table=()=>null)=>advanceTraffic(m,.1,free,table,{x:0,z:0})
assert.equal(partner.speed,walker.speed)
stepTraffic(browser)
assert.equal(browser.walking,false)
for(let i=0;i<120;i++){stepTraffic(walker);stepTraffic(browser)}
assert.ok(Math.abs(walker.point[1])>5)
assert.ok(browser.walking)
const passing=makeWalker()
stepTraffic(passing,(_,x)=>Math.abs(x)>.01)
assert.ok(Math.abs(passing.point[0])>.01)
const stopped=makeWalker()
for(let i=0;i<12;i++)stepTraffic(stopped,()=>false)
assert.ok(!stopped.walking&&stopped.point[0]===0&&stopped.point[1]===0)
walker.nextStop=0
stepTraffic(walker,()=>true,()=>({x:1,z:walker.point[1]}))
assert.ok(!walker.walking&&walker.wait>0)
