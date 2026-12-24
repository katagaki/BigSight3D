import {noise} from './outfits.mjs'

export function pedestrian(point,dx,dz,seed,walking,inside,leader){
 const dir=noise(seed+43)<.5?1:-1
 const heading=leader?.heading??Math.atan2(-dz*dir,dx*dir)
 return {point,seed,inside,leader,heading,angle:walking?heading:point[3],phase:seed,
  speed:leader?.speed??(.77+.59*noise(seed+16)),wait:walking?0:1+noise(seed+34)*7,
  patience:0,passing:noise(seed+72)<.5?-1:1,nextStop:5+noise(seed+31)*16,stops:0,walking:false}
}

export function advanceTraffic(m,dt,clear,table,anchor){
 const [x,z,gear]=m.point
 m.walking=false
 if((m.wait-=dt)>0||!dt)return
 let heading=m.heading,speed=m.speed
 if(m.leader){
  const [a,c]=m.leader.point,d=Math.hypot(a-x,c-z)
  if(d>4)m.leader=null
  else{
   if(!m.leader.walking&&d<1.1&&m.leader.wait>0)return
   heading=m.heading=d>1.6?Math.atan2(a-x,c-z):m.leader.heading
   if(d>1.4)speed*=1.2
  }
 }
 if(Math.hypot(x-anchor.x,z-anchor.z)>66)heading=m.heading=Math.atan2(anchor.x-x,anchor.z-z)
 if((m.nextStop-=dt)<=0){
  const b=table(x,z)
  m.nextStop=6+noise(m.seed+ ++m.stops)*18
  if(b){
   m.angle=Math.atan2(b.x-x,b.z-z)
   m.wait=1.2+noise(m.seed-m.stops)*5
   return
  }
 }
 const step=Math.min(.34,dt*speed/(1+gear.padding))
 for(const turn of [0,.62,-.62,1.25,-1.25]){
  const yaw=heading+turn*m.passing
  const d=turn?step*.8:step
  const a=x+Math.sin(yaw)*d,c=z+Math.cos(yaw)*d
  if(!clear(m,a,c,yaw))continue
  if(turn<0)m.passing*=-1
  if(Math.abs(turn)>1&&m.patience>.24)m.heading=yaw
  const delta=yaw-m.angle
  m.angle+=Math.atan2(Math.sin(delta),Math.cos(delta))*Math.min(1,6*dt)
  m.phase+=d*7.5
  m.point[0]=a;m.point[1]=c;m.point[3]=m.angle
  m.walking=true;m.patience=0
  return
 }
 m.patience+=dt
 if(m.patience>.4){
  m.heading+=m.passing*Math.PI/2
  m.patience=0;m.wait=.12+noise(m.seed+Math.floor(m.phase))*.45
 }
}
