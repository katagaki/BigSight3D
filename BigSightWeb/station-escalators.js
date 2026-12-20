import * as T from 'three'

const pitch=.4
const clamp=(v,limit)=>Math.max(0,Math.min(v,limit))

function treadSurface(){
 const canvas=document.createElement('canvas')
 canvas.width=1024
 canvas.height=384
 const ctx=canvas.getContext('2d')
 ctx.fillStyle='#24262b'
 ctx.fillRect(0,0,1024,384)
 for(let i=0;i<1024;i+=8){
  ctx.fillStyle='#4f5257'
  ctx.fillRect(i,0,4,384)
  ctx.fillStyle='#7a7d80'
  ctx.fillRect(i,0,1,384)
 }
 ctx.fillStyle='#d19c1f'
 for(const x of [0,1012])ctx.fillRect(x,0,12,384)
 ctx.fillRect(0,377,1024,7)
 const map=new T.CanvasTexture(canvas)
 map.colorSpace=T.SRGBColorSpace
 map.anisotropy=8
 return new T.MeshLambertMaterial({map,side:T.DoubleSide})
}

function guard(run,rise,side,material){
 const path=new T.Shape()
 const profile=(r,back)=>{
  for(let i=0;i<=24;i++){
   const a=Math.PI*(back ? 24-i : i)/24
   const x=run+1.3+r*Math.sin(a),y=rise+.58-r*Math.cos(a)
   if(i===0&&!back)path.moveTo(x,y)
   else path.lineTo(x,y)
  }
  path.lineTo(run,rise+.58+r)
  path.lineTo(0,.58+r)
  for(let i=0;i<=24;i++){
   const a=Math.PI*(back ? 24-i : i)/24
   path.lineTo(-1.3-r*Math.sin(a),.58+r*Math.cos(a))
  }
 }
 profile(.445,false)
 profile(.384,true)
 const panel=new T.Shape()
 panel.moveTo(-1.3,.16)
 panel.lineTo(0,.16)
 panel.lineTo(run,rise+.16)
 panel.lineTo(run+1.3,rise+.16)
 panel.absarc(run+1.3,rise+.58,.395,-Math.PI/2,Math.PI/2,false)
 panel.lineTo(run,rise+.975)
 panel.lineTo(0,.975)
 panel.absarc(-1.3,.58,.395,Math.PI/2,Math.PI*1.5,false)
 const group=new T.Group()
 for(const [shape,width,surface] of [[path,.094,material.rubber],[panel,.036,material.glass]]){
  const geometry=new T.ExtrudeGeometry(shape,{depth:width,bevelEnabled:false})
  geometry.translate(0,0,-width/2)
  geometry.rotateY(-Math.PI/2)
  group.add(new T.Mesh(geometry,surface))
 }
 group.position.x=side
 return group
}

function flight(ramp,lane,material){
 const [ax,az,bx,bz,ya,yb,speed,single]=ramp
 const run=Math.hypot(bx-ax,bz-az),dir=lane===0 ? 1 : -1
 const dx=dir*(bx-ax)/run,dz=dir*(bz-az)/run,rise=dir*(yb-ya)
 const offset=single ? 0 : .665
 const group=new T.Group()
 group.position.set((lane===0?ax:bx)+dz*offset,lane===0?ya:yb,(lane===0?az:bz)-dx*offset)
 group.rotation.y=Math.atan2(dx,dz)
 for(const side of [single ? -.665 : -.606,.665])group.add(guard(run,rise,side,material))
 const depth=Math.abs(rise/run)*pitch+.025
 const steps=new T.InstancedMesh(new T.BoxGeometry(1.05,depth,1),material.tread,Math.ceil(run/pitch)+2)
 steps.instanceMatrix.setUsage(T.DynamicDrawUsage)
 steps.boundingSphere=new T.Sphere(new T.Vector3(0,rise/2,run/2),Math.hypot(rise,run)/2+1)
 group.add(steps)
 const transform=new T.Matrix4()
 const bounds=new T.Box3(new T.Vector3(-.72,Math.min(0,rise),-1.8),new T.Vector3(.72,Math.max(0,rise)+1.1,run+1.8))
 group.updateMatrix()
 bounds.applyMatrix4(group.matrix)
 function advance(elapsed){
  const phase=elapsed*speed%pitch
  steps.count=0
  for(let i=-1;i<=Math.ceil(run/pitch);i++){
   const center=i*pitch+phase
   const a=clamp(center-.5*pitch,run),b=clamp(center+.5*pitch,run)
   if(b<=a)continue
   transform.makeScale(1,1,b-a)
   transform.setPosition(0,.068+clamp(center,run)*rise/run-depth/2,(a+b)/2)
   steps.setMatrixAt(steps.count++,transform)
  }
  steps.instanceMatrix.needsUpdate=true
 }
 return {group,advance,steps,bounds}
}

export function stationEscalators(scene,ramps){
 const material={
  rubber:new T.MeshLambertMaterial({color:0x1c1e22}),
  glass:new T.MeshLambertMaterial({color:0x839697,transparent:true,opacity:.22,depthWrite:false}),
  tread:treadSurface()
 }
 const belts=ramps.map(s=>s[3]).filter(r=>r[6]>0)
 const lanes=belts.flatMap(r=>r[7] ? [flight(r,0,material)] : [flight(r,0,material),flight(r,1,material)])
 for(const lane of lanes)scene.add(lane.group)
 const frustum=new T.Frustum(),projection=new T.Matrix4()
 let elapsed=0
 function update(dt,x,y,z,camera){
  elapsed+=dt
  if(camera){
   camera.updateMatrixWorld()
   frustum.setFromProjectionMatrix(projection.multiplyMatrices(camera.projectionMatrix,camera.matrixWorldInverse))
  }
  let active=false
  for(const lane of lanes){
   lane.group.visible=y<2&&Math.abs(z-lane.group.position.z)<16&&
    x>lane.bounds.min.x-60&&x<lane.bounds.max.x+60&&(!camera||frustum.intersectsBox(lane.bounds))
   if(!lane.group.visible)continue
   lane.advance(elapsed)
   if(y<-.05 || (x>lane.bounds.min.x-5&&x<lane.bounds.max.x+5&&Math.abs(z-lane.group.position.z)<5))active=true
  }
  return active
 }
 function velocity(x,y,z){
  for(const [ax,az,bx,bz,ya,yb,speed,single] of belts){
   const run=Math.hypot(bx-ax,bz-az),dx=(bx-ax)/run,dz=(bz-az)/run
   const along=(x-ax)*dx+(z-az)*dz,lateral=(z-az)*dx-(x-ax)*dz
   if(along<0||along>run||Math.abs(lateral)>(single ? .805 : 1.47))continue
   if(Math.abs(y-ya-(yb-ya)*along/run)>.2)continue
   const v=single||lateral<0 ? speed : -speed
   return [dx*v,dz*v]
  }
 }
 return {lanes,update,velocity}
}
