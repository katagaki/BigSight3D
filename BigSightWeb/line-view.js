import {look,mass} from './crowd.js'
import * as T from 'three'

const paint=new T.MeshLambertMaterial(),cube=new T.BoxGeometry()
const cone=new T.CylinderGeometry(.03,.17,.68,8).translate(0,.38,0)
const vest=new T.Color(0xf2c230),cap=new T.Color(0xf08cae)

export function lineView(scene,park,winter){
 const group=new T.Group()
 scene.add(group)
 const parts=park.cohorts.map(c=>{
  const [[a,b],[x,z,,y],[u,v]]=[0,c.depth>>1,c.depth-1].map(r=>park.mark(c,c.seats[r],0)),models=mass(group,c.depth*8+8)
  models.bound(x,z,Math.max(Math.hypot(a-x,b-z),Math.hypot(u-x,v-z))+9,y)
  return {c,x,z,models,stamp:-1}
 })
 const stream=mass(group,Math.max(12000,Math.min(26000,park.rows*park.wide)))
 function fixtures(){
  const cones=[],bars=[]
  for(const c of park.cohorts)for(const [side,full] of c.fences){
   const step=full?4:8,at=c.seats.filter((_,i)=>i%step===0).map(d=>d-.8)
   for(const [i,d] of at.entries()){
    cones.push(park.mark(c,d,side))
    const long=at[i+1]-d
    if(full&&long<5)for(let j=0;j<9;j++)bars.push([...park.mark(c,d+long*(j+.5)/9,side),long/9,j%2])
   }
  }
  const make=(shape,list,each)=>{
   if(!list.length)return
   const m=new T.InstancedMesh(shape,paint,list.length),o=new T.Object3D(),c=new T.Color()
   list.forEach((v,i)=>{c.setHex(each(o,v));o.updateMatrix();m.setMatrixAt(i,o.matrix);m.setColorAt(i,c)})
   m.frustumCulled=false;group.add(m)
  }
  make(cone,cones,(o,[x,z,,y])=>{o.position.set(x,y,z);return 0xe0321f})
  make(cube,cones,(o,[x,z,a,y])=>{o.position.set(x,y+.025,z);o.scale.set(.38,.05,.38);o.rotation.y=a;return 0xe0321f})
  make(cube,bars,(o,[x,z,a,y,l,dark])=>{o.position.set(x,y+.66,z);o.scale.set(.035,.035,l);o.rotation.y=a;return dark?0x1b1b1b:0xf0b323})
 }
 fixtures()
 let turn=0,lastX,lastZ
 function draw(minute,x,z,walkers,person,step){
  const moved=Math.hypot(x-lastX,z-lastZ)>.5||lastX===undefined
  if(moved){lastX=x;lastZ=z}
  // Also refresh one column per tick so people sit down and stand up.
  turn=(turn+1)%parts.length
  const show=(m,models)=>{
   const d=Math.hypot(m.x-lastX,m.z-lastZ)
   if(d<16){if(models===stream)person(m,'stand');return}
   if(m.walking&&d<55)step(m)
   else{m.look??=look(m.seed,winter);models.put(m.x,m.y,m.z,m.angle,m.look,park.resting(m,minute))}
  }
  stream.reset()
  for(const part of parts){
   const {c,models}=part,near=Math.hypot(part.x-lastX,part.z-lastZ)<60
   const mine=f=>{for(const row of c.rows)if(row.s===undefined)for(const m of row.people)f(m)}
   if(c.live){
    if(part.stamp!==null){models.reset();models.flush();part.stamp=null}
    for(const row of c.rows)for(const m of row.people){
     if(park.resting(m,minute)&&Math.hypot(m.x-lastX,m.z-lastZ)<16)person(m,'ground')
     else show(m,stream)
    }
    continue
   }
   if(part.stamp!==c.stamp||part===parts[turn]||near&&moved){
    models.reset();mine(m=>show(m,models));models.flush();part.stamp=c.stamp
   }
   if(near)mine(m=>{if(Math.hypot(m.x-lastX,m.z-lastZ)<16)person(m,park.resting(m,minute)?'ground':'stand')})
  }
  for(const m of park.staff(minute)){
   if(Math.hypot(m.x-lastX,m.z-lastZ)<16){person({...m,phase:0,staff:true},'stand');continue}
   const l=look(m.seed,winter)
   stream.put(m.x,m.y,m.z,m.angle,{...l,backpack:0,tints:[vest,l.tints[1],cap,l.tints[3]]})
  }
  for(const w of walkers){
   w.look??=look(w.seed,winter)
   stream.put(w.x,w.y,w.z,w.angle,w.look)
  }
  stream.flush()
 }
 return {group,draw,dispose(){
  for(const m of group.children)if(m.isInstancedMesh)m.dispose()
  scene.remove(group)
 }}
}
