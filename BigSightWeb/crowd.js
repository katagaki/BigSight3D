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

export function crowd(group,size,winter=true,low=false,day=1){
 const band=[0xe85881,0x35c7b2,0xf0b541][day-1]
 const make=(shape,n,material=paint)=>{
  const mesh=new T.InstancedMesh(shape,material,n)
  mesh.frustumCulled=false
  mesh.count=0
  group.add(mesh)
  return mesh
 }
 const far=make(distant,size*8),soft=make(profile,Math.min(size,low?1:1800)*48),hard=make(shoe,Math.min(size,low?1:1800)*20),shadows=make(patch,low?1:size,shade)
 const obj=new T.Object3D(),color=new T.Color()
 function person(x,y,z,angle,seed,phase=0,pose='stand',detail=true,time=0,gear=outfit(seed,winter)){
  if(soft.count+48>soft.instanceMatrix.count||hard.count+20>hard.instanceMatrix.count)detail=false
  const r=k=>noise(seed*37+k)
  const pick=(list,k)=>list[Math.floor(r(k)*list.length)]
  const coat=gear.vest??pick(winter?coats:shirts,1),trousers=pick(winter?legs:light,2),skin=pick(skins,3),locks=gear.role==='costume'?gear.cap:pick(hair,4),accent=pick(scarves,5)
  const {width,padding,backpack,left,right}=gear
  const costume=gear.role==='costume',camera=gear.role==='camera',staff=gear.role==='staff'
  const aim=camera?.5+.5*Math.tanh(4*Math.sin(time*1.2+seed)):0
  const shorts=!winter&&!costume&&r(18)<.38
  const ground=pose==='ground',seated=pose==='sit'||ground,walking=pose==='walk',phone=!gear.role&&!walking&&(ground?r(6)<.62:!seated&&r(6)<.38&&!left&&!right)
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
  if(!seated||ground)part(0,.116,ground?.12:0,.82,1,1,0xffffff,0,0,shadows)
  const hip=ground?.2:seated?.53:.89+sway,shoulder=hip+.49
  const long=winter&&!costume&&r(9)<.36&&!seated
  part(0,hip+.21-(long?.1:0),0,.423,long?.85:.63,.325+padding*.65,coat)
  if(winter&&!costume){
   part(0,shoulder+.045,0,.32,.16,.31,accent)
   if(padding>.074)for(let i=0;i<4;i++)part(0,hip+.005+i*.14,0,.46,.18,.415,coat)
  }
  const head=shoulder+.2,tilt=phone?(ground?.42:.27):.02,turn=camera?0:(r(10)-.5)*.78+.12*Math.sin(time*.9+seed)
  const st=Math.sin(tilt),ct=Math.cos(tilt),sn=Math.sin(turn),cs=Math.cos(turn)
  function face(a,b,c,w,h,d,tint,pitch=0,m=soft){
   const depth=b*st+c*ct
   part(a*cs+depth*sn,head+b*ct-c*st,.035+depth*cs-a*sn,w,h,d,tint,tilt+pitch,turn,m)
  }
  face(0,0,0,.205,.268,.227,skin)
  face(0,.081,-.031,.238,.178,.26,locks)
  const style=r(11)
  face(0,-.005,-.088,.218,style<.28?.36:.2,.142,locks)
  if(!costume&&style<.28){
   for(const s of [-1,1])face(s*.097,-.046,-.025,.058,.263,.142,locks,.08)
  }else if(!costume&&style<.42){
   face(0,.006,-.156,.084,.072,.075,accent)
   face(0,-.08,-.188,.101,.237,.107,locks,.29+.07*Math.cos(phase))
  }else if(style>.58)face(.044,.069,.066,.146,.08,.089,locks,-.12)
  const glasses=!phone&&r(14)<.45
  if(glasses)face(0,.009,.116,.05,.01,.012,0x383333,0,hard)
  if(!costume&&r(16)<.42)face(0,-.046,.094,.182,.104,.075,0xe5e4de,.13)
  else{
   face(0,-.025,.109,.029,.039,.026,skin)
   face(0,-.063,.096,.046,.008,.014,0x985f55)
  }
  function cuff(x,y,z,dy,dz){
   const pitch=Math.atan2(dz,dy)
   part(x,y+.063*Math.cos(pitch),z+.063*Math.sin(pitch),.15+padding*.35,.045,.169+padding*.49,band,pitch)
  }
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
   if(camera||staff&&side===1||costume&&side===(seed%2?1:-1)){
    const rise=costume?.3+.05*Math.sin(time*2+seed):camera?-.23+.395*aim:-.15+.055*Math.sin(time*2+seed)
    const eh=costume?.06:camera?-.25+.16*aim:-.25,ec=costume?.15:camera?.17+.095*aim:.11
    const reach=camera?.35:costume?.24:.39
    part(arm,shoulder+eh/2,ec/2,.127,Math.hypot(eh,ec)+.1,.14,coat,-Math.atan2(ec,-eh))
    part(camera?side*.16:arm,shoulder+(eh+rise)/2,(ec+reach)/2,.114,Math.hypot(rise-eh,reach-ec)+.07,.13,coat,-Math.atan2(reach-ec,eh-rise))
    part(camera?side*.108:arm,shoulder+rise,reach,.09,.105,.093,skin)
    if(!staff&&side===1)cuff(camera?.145:arm,shoulder+rise,reach,eh-rise,ec-reach)
   }else{
    part(arm,shoulder-.12,elbow/2,.133+padding*.35,.38,.157+padding*.5,coat,-Math.atan2(elbow,.26))
    part(phone?side*.19:arm,(shoulder-.27+handY)/2,(elbow+hand)/2,.125+padding*.32,.32,.14+padding*.5,winter?coat:skin,Math.atan2(elbow-hand,shoulder-.27-handY))
    part(phone?side*.16:arm,handY,hand,.088,.122,.09,skin)
    if(!staff&&side===1&&pose!=='sit')cuff(phone?.19:arm,handY,hand,shoulder-.27-handY,elbow-hand)
   }
   part(a,.024+lift,foot+.05,.14,.033,.264,0xb3aba1,0,0,hard)
   if(pack)part(side*.125,shoulder-.125,.105+padding*.45,.051,.33,.06,0x292d38,-.12)
   if(glasses)face(side*.052,.008,.111,.073,.035,.016,0x484244,0,hard)
   else face(side*.042,.009,.102,.016,.018,.015,0x312831)
  }
  if(costume){
   const trim=seed%3===0?0xffca66:0xfff6e9
   part(0,hip+.12,0,.46,.08,.36,trim)
   part(0,hip+.12,.185,.104,.112,.025,0xb77b36,0,0,hard)
   part(0,hip+.39,.167,.23,.12,.075,trim)
   part(0,hip+.404,.213,.068,.075,.032,locks)
   if(seed%2){
    part(0,hip-.03,0,.56,.31,.44,coat)
    part(0,hip-.138,0,.596,.09,.46,trim)
    for(const s of [-1,1]){
     part(.129*s,head+.02,-.046,.12,.155,.133,locks)
     part(.169*s,head-.19,-.118,.14,.46,.136,locks,.24)
     part(.155*s,head-.005,-.086,.14,.053,.132,trim)
    }
   }else{
    part(0,hip+.04,-.25,.53,.93,.105,coat,.16,0,hard)
    part(0,hip-.397,-.325,.55,.07,.118,trim,.16,0,hard)
    for(const s of [-1,1])part(s*.19,shoulder-.035,0,.19,.144,.334,trim)
    part(0,head+.139,0,.303,.092,.324,coat)
    part(0,head+.192,0,.255,.114,.265,trim)
   }
  }
  if(camera){
   const h=shoulder-.226+.395*aim
   part(0,h,.326,.205,.148,.106,0x161822,0,0,hard)
   part(.023,h,.447,.116,.112,.205,0x252b31,0,0,hard)
   part(.023,h,.55,.097,.094,.025,0x496173,0,0,hard)
   part(-.037,h+.09,.326,.092,.045,.091,0x343945,0,0,hard)
  }
  if(staff){
   part(0,hip+.16,.212,.115,.162,.012,0xfeffff,0,0,hard)
   part(0,hip+.18,.22,.111,.041,.009,0x3069a3,0,0,hard)
   part(0,hip+.34,.185,.018,.205,.015,0x303954,-.22,0,hard)
  }
  if(winter&&!costume)part(0,hip+.19,padding>.074?.21:.17,.012,.45,.01,0xaaa6a0,0,0,hard)
  if(winter&&!gear.role&&r(15)<.32){
   part(0,head+.132,.009,.27,.193,.29,accent,tilt,turn)
   part(0,head+.074,.009,.285,.09,.302,accent,tilt,turn)
  }else if(!costume&&(!winter&&r(15)<.24||gear.cap)){
   part(0,head+.125,.005,.262,.15,.28,gear.cap??accent,tilt,turn)
   part(.13*Math.sin(turn),head+.085,.17,.2,.025,.17,gear.cap??accent,.12,turn)
  }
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
   if(!m.count)continue
   for(const attr of [m.instanceMatrix,m.instanceColor])if(attr){
    attr.clearUpdateRanges()
    attr.addUpdateRange(0,m.count*attr.itemSize)
    attr.needsUpdate=true
   }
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
