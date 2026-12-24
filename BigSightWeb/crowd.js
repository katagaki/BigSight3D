import {noise,outfit} from './outfits.mjs'
export {noise}
import * as T from 'three'
import {mergeGeometries} from 'three/examples/jsm/utils/BufferGeometryUtils.js'

const coats=[0x15161a,0x1a1b20,0x1c1d22,0x202126,0x17191f,0x24252a,0x1c232c,0x263449,0x2b303b,0x33353a,0x3a3c34,0x454153,0x4a4037,0x6f5c48,0x8d8d8c,0xb79e81,0xdacfc0,0x7b393d,0x31616a]
const scarves=[0x974344,0xbd8948,0x345876,0x667365,0xd2bfb0,0x44434a]
const hair=[0x231c20,0x362725,0x46322c,0x19191e,0x60433c,0x282328]
const skins=[0xeac1a1,0xc99070,0xdba887,0xf0cdb1,0x996950]
const legs=[0x1b1c21,0x252631,0x22242b,0x344359,0x2d3a4d,0x4d4542,0x303036]
const shirts=[0xf1efea,0xe9e6dc,0x26282e,0x1c1f26,0x8fa9bd,0xb9c7b0,0xd8b9a6,0x3f5872,0xc9c9cc,0x7d3c42,0xe3cf9b,0x5b6b63]
const light=[0x3b4a63,0x9a8f7c,0x2b2d34,0x6d7580]
const profile=new T.LatheGeometry([[0,-.5],[.34,-.49],[.44,-.39],[.5,.24],[.46,.4],[.32,.48],[0,.5]].map(([x,y])=>new T.Vector2(x,y)),10)
const distant=new T.CylinderGeometry(.44,.5,1,6)
const shoe=new T.BoxGeometry()
const paint=new T.MeshLambertMaterial()
const patch=new T.CircleGeometry(.45,12).rotateX(-Math.PI/2)
const shade=new T.MeshBasicMaterial({color:0x17151a,transparent:true,opacity:.19,depthWrite:false})

export function crowd(group,size,winter=true,low=false){
 const make=(shape,n,material=paint)=>{
  const mesh=new T.InstancedMesh(shape,material,n)
  mesh.frustumCulled=false
  mesh.count=0
  group.add(mesh)
  return mesh
 }
 const far=make(distant,size*8),soft=make(profile,Math.min(size,low?1:1800)*36),hard=make(shoe,Math.min(size,low?1:1800)*16),shadows=make(patch,low?1:size,shade)
 const obj=new T.Object3D(),color=new T.Color()
 function person(x,y,z,angle,seed,phase=0,pose='stand',detail=true,time=0,gear=outfit(seed,winter)){
  if(soft.count+36>soft.instanceMatrix.count||hard.count+16>hard.instanceMatrix.count)detail=false
  const r=k=>noise(seed*37+k)
  const pick=(list,k)=>list[Math.floor(r(k)*list.length)]
  const coat=gear.vest??pick(winter?coats:shirts,1),trousers=pick(winter?legs:light,2),skin=pick(skins,3),locks=gear.cap??pick(hair,4),accent=pick(scarves,5)
  const {width,padding,backpack,left,right}=gear
  const shorts=!winter&&r(18)<.38
  const ground=pose==='ground',seated=pose==='sit'||ground,walking=pose==='walk',phone=!walking&&(ground?r(6)<.62:!seated&&r(6)<.38&&!left&&!right)
  const height=seated?1:.88+.2*r(7)
  const stride=walking?Math.sin(phase)*.235:0
  const sway=walking?.018*Math.abs(Math.cos(phase)):.008*Math.sin(time*2+seed)
  const sin=Math.sin(angle),cos=Math.cos(angle)
  function part(a,b,c,w,h,d,tint,pitch=0,turn=0,m=detail?soft:far){
   const u=a*width
   obj.position.set(x+u*cos+c*sin,y+b*height,z-u*sin+c*cos)
   obj.rotation.set(pitch,angle+turn,0,'YXZ')
   obj.scale.set(w*width,h*height,d)
   obj.updateMatrix()
   m.setMatrixAt(m.count,obj.matrix)
   m.setColorAt(m.count++,color.setHex(tint))
  }
  if(!seated)for(const side of [-1,1]){
   const bag=side>0?right:left
   if(!bag)continue
   const {size,span}=bag,c=.075-side*stride*.83
   const color=pick([0xe4d7be,0x76465e,0xd1e5ee,0xe2bd82,0x466489,0xf1efdf],33+side)
   const y=.69-.16*size
   part(.30*side,y,c,.156*size,.32*size,.34*span,color,0,0,detail?hard:far)
   if(detail){
    for(const s of [-1,1])part(.285*side,.77,c+s*.053,.015,.20,.015,0x776251,-s*.58)
    part(side*(.302+.078*size),y,c,.008,.15*size,.26*span,accent,0,0,hard)
   }
  }
  if(!detail){
   const level=ground?-.63:seated?-.36:0
   part(0,1.09+level,0,.49+padding*.4,.71,.34+padding,coat)
   part(0,1.54+level,.02,.22,.26,.23,skin)
   part(0,1.62+level,-.01,.24,.18,.25,locks)
   if(!seated&&backpack)part(0,1.1,-.22,.35*backpack,.47*backpack,.21*backpack,0x242833)
   if(!seated)for(const s of [-1,1])part(.1*s,.43,s*stride,.164,.85,.19,trousers,-s*stride)
   if(ground){
    part(0,.24,.27,.4,.44,.42,trousers)
    if(backpack)part(0,.22,-.31,.35*backpack,.42*backpack,.2*backpack,0x242833)
   }
   return
  }
  if(!seated||ground)part(0,.018,ground?.12:0,.82,1,1,0xffffff,0,0,shadows)
  const hip=ground?.2:seated?.53:.89+sway,shoulder=hip+.49
  const long=winter&&r(9)<.36&&!seated
  part(0,hip+.21-(long?.1:0),0,.423,long?.85:.63,.325+padding*.65,coat)
  if(winter){
   part(0,shoulder+.045,0,.32,.16,.31,accent)
   if(padding>.074)for(let i=0;i<4;i++)part(0,hip+.005+i*.14,0,.46,.18,.415,coat)
  }
  const head=shoulder+.2,tilt=phone?(ground?.42:.27):.02,turn=(r(10)-.5)*.78+.12*Math.sin(time*.9+seed)
  part(0,head,.035,.205,.268,.227,skin,tilt,turn)
  part(0,head+.074,.005,.238,.188,.26,locks,tilt,turn)
  part(0,head-.005,-.052,.218,r(11)<.3?.36:.2,.142,locks)
  const pack=backpack&&!seated
  if(backpack&&ground)part(.02,.24*backpack,-.33,.35*backpack,.47*backpack,.21*backpack,0x242833,-.12)
  if(pack)part(0,hip+.21,-.215-padding*.3,.346*backpack,.475*backpack,.217*backpack,0x242833)
  for(const side of [-1,1]){
   const a=side*.102,step=side*stride
   const lift=walking?Math.max(0,-side*Math.cos(phase))*.095:0
   const foot=ground?.46:seated?.39:step+(r(13+side)-.5)*.09
   const knee=ground?.25:seated?.39:step*.5+.035+lift
   const mid=ground?.47:seated?.49:.46+lift*.42
   part(a,(hip+mid)/2,knee/2,.174,Math.hypot(hip-mid,knee)+.115,.19,trousers,-Math.atan2(knee,hip-mid))
   part(a,(mid+lift+.08)/2,(knee+foot)/2,.143,mid-lift+.015,.143,shorts?skin:trousers,Math.atan2(knee-foot,mid-lift-.08))
   part(a,.065+lift,foot+.048,.145,.122,.274,0x292930)
   const arm=side*((side>0?right:left)&&!seated?.265:.205),bend=phone||seated
   const elbow=bend?.04:-step*.38,hand=bend?.29:.075-step*.83
   const handY=shoulder-(phone?.16:seated?.27:.53)
   part(arm,shoulder-.12,elbow/2,.133+padding*.35,.38,.157+padding*.5,coat,-Math.atan2(elbow,.26))
   part(phone?side*.19:arm,(shoulder-.27+handY)/2,(elbow+hand)/2,.125+padding*.32,.32,.14+padding*.5,winter?coat:skin,Math.atan2(elbow-hand,shoulder-.27-handY))
   part(phone?side*.16:arm,handY,hand,.088,.122,.09,skin)
   part(a,.024+lift,foot+.05,.14,.033,.264,0xb3aba1,0,0,hard)
   if(pack)part(side*.125,shoulder-.125,.105+padding*.45,.051,.33,.06,0x292d38,-.12)
   if(!phone&&r(14)<.45)part(side*.055+.085*Math.sin(turn),head+.006,.131,.066,.029,.017,0x544b48,0,turn,hard)
   else part(side*.045+.084*Math.sin(turn),head+.009,.143,.016,.012,.013,locks)
  }
  if(winter)part(0,hip+.19,padding>.074?.21:.17,.012,.45,.01,0xaaa6a0,0,0,hard)
  if(winter&&r(15)<.32){
   part(0,head+.132,.009,.27,.193,.29,accent,tilt,turn)
   part(0,head+.074,.009,.285,.09,.302,accent,tilt,turn)
  }else if(!winter&&r(15)<.24){
   part(0,head+.125,.005,.262,.15,.28,accent,tilt,turn)
   part(.13*Math.sin(turn),head+.085,.17,.2,.025,.17,accent,.12,turn)
  }
  if(r(16)<.42)part(.022*Math.sin(turn),head-.046,.122,.182,.104,.075,0xe5e4de,.13,turn)
  if(pack){
   part(0,hip+.14,-.215-padding*.3-.09*backpack,.286*backpack,.232*backpack,.085,0x343946)
   part(.062,hip+.18,-.258-padding*.3-.09*backpack,.058,.032,.008,accent,0,0,hard)
  }
  if(phone){
   part(.128,shoulder-.112,.305,.09,.163,.018,0x202029,-.38,0,hard)
  }

 }
 return {person,reset(){far.count=soft.count=hard.count=shadows.count=0},flush(){
  for(const m of [far,soft,hard,shadows]){
   m.instanceMatrix.needsUpdate=true
   if(m.instanceColor)m.instanceColor.needsUpdate=true
  }
 }}
}

// Anyone too far off to see walking is one instance of each part, sharing a single matrix.
const block=(w,h,d,y,z=0,x=0,cap=true)=>{
 const side=new T.CylinderGeometry(.44,.5,1,5,1,true)
 const g=cap?mergeGeometries([side,new T.CircleGeometry(.44,5).rotateX(-Math.PI/2).rotateY(.31).translate(0,.5,0)]):side
 return g.scale(w,h,d).translate(x,y,z)
}
const shapes={
 stand:[block(.52,.71,.37,1.09),block(.22,.26,.23,1.54,.02,0,false),block(.24,.18,.25,1.62,-.01),mergeGeometries([-.1,.1].map(x=>block(.164,.85,.19,.43,0,x,false))),block(.35,.47,.21,1.1,-.22)],
 ground:[block(.52,.71,.37,.46),block(.22,.26,.23,.91,.05,0,false),block(.24,.18,.25,.99,.02),block(.4,.44,.42,.24,.27),block(.35,.42,.2,.22,-.31)]
}
const packs=new T.MeshLambertMaterial({color:0x242833})
const swatch=list=>list.map(c=>new T.Color(c))
const swatches=[[coats,legs],[shirts,light]].map(l=>l.map(swatch)),faces=swatch(skins),locks=swatch(hair)
export function look(seed,winter){
 const r=k=>noise(seed*37+k),pick=(list,k)=>list[Math.floor(r(k)*list.length)],[tops,bottoms]=swatches[winter?0:1]
 const {width,backpack}=outfit(seed,winter,0)
 return {width,backpack,height:.88+.2*r(7),tints:[pick(tops,1),pick(faces,3),pick(locks,4),pick(bottoms,2)]}
}
export function mass(group,size){
 const poses={}
 for(const [pose,parts] of Object.entries(shapes)){
  const matrix=new T.InstancedBufferAttribute(new Float32Array(size*16),16)
  const meshes=parts.map((shape,i)=>{
   const m=new T.InstancedMesh(shape,i<4?paint:packs,0)
   m.instanceMatrix=i<4?matrix:new T.InstancedBufferAttribute(new Float32Array(size*16),16)
   if(i<4)m.instanceColor=new T.InstancedBufferAttribute(new Float32Array(size*3),3)
   m.frustumCulled=false;group.add(m)
   return m
  })
  poses[pose]={meshes,matrix,n:0,packed:0}
 }
 function put(x,y,z,angle,{width,height,backpack,tints},ground=false){
  const {meshes,matrix,n,packed}=poses[ground?'ground':'stand']
  if(n>=size)return
  const sin=Math.sin(angle)*width,cos=Math.cos(angle)*width,h=ground?1:height
  const write=(a,i)=>{
   a[i]=cos;a[i+2]=-sin;a[i+5]=h;a[i+8]=sin;a[i+10]=cos;a[i+12]=x;a[i+13]=y;a[i+14]=z;a[i+15]=1
  }
  write(matrix.array,n*16)
  for(let i=0;i<4;i++)tints[i].toArray(meshes[i].instanceColor.array,n*3)
  if(backpack)write(meshes[4].instanceMatrix.array,poses[ground?'ground':'stand'].packed++*16)
  poses[ground?'ground':'stand'].n++
 }
 return {put,
  reset(){for(const p of Object.values(poses))p.n=p.packed=0},
  bound(x,z,r,y=0){
   for(const {meshes} of Object.values(poses))for(const m of meshes){m.frustumCulled=true;m.boundingSphere=new T.Sphere(new T.Vector3(x,y+1,z),r)}
  },
  flush(){for(const {meshes,n,packed} of Object.values(poses))for(const [i,m] of meshes.entries()){
   m.count=i<4?n:packed;m.visible=m.count>0
   if(!m.count)continue
   for(const a of [m.instanceMatrix,m.instanceColor])if(a){a.clearUpdateRanges();a.addUpdateRange(0,m.count*a.itemSize);a.needsUpdate=true}
  }}
 }
}
