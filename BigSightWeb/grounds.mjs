import layout from '../BigSightEvent/Sources/BigSightEvent/Resources/grounds.json' with {type:'json'}
import {noise,outfit,haul} from './outfits.mjs'

const paint=[0x204f9e,0xad3766,0x087c79,0xe5752c,0x6344a1,0x2577ba,0x3f8041,0xb54137]
const pale=[0xc1e5ff,0xffbace,0xa2ebdb,0xffda8d,0xe4d0ff,0xb8e6fa,0xdeeb9d,0xffcc9e]
const paper=0xf6f3eb,ink=0x222a38,frame=0x707885
const cell=(x,z)=>Math.floor(x/8)*10000+Math.floor(z/8)
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v))
export const endOfDay=day=>day===3?960:1020
export const photoClose=day=>day===3?960:990
const rad=Math.PI/180
const categories=new Map(Object.entries(layout.categories).flatMap(([name,ids])=>ids.map(id=>[id,name])))

const spacing=.81
function exitOffset(t,side){
 return [side*Math.min(1,t*1.12),Math.max(0,t-.72)*.97]
}

export function advanceCounter(p,minute,speed,winter){
 const q=p.counter
 if(!q)return
 const clock=minute*60+q.offset,cycle=Math.floor(clock/q.period)
 const t=(clock-cycle*q.period)/Math.min(speed,q.period/2.85)
 p.visible=q.row>=0||t<2.53
 if(!p.visible)return
 const seed=q.key+cycle+q.row
 if(seed!==p.seed){p.seed=seed;p.gear=outfit(seed,winter,haul(minute))}
 let a=0,b=0
 if(q.row<0){
  ;[a,b]=exitOffset(t,q.side)
  p.angle=q.yaw+q.side*(Math.PI-Math.min(1,t/.32)*Math.PI/2-Math.PI/2*clamp((t-.6)/.48,0,1))
  p.phase=t*7.8
  p.walking=true
 }else{
  const f=clamp((t-.51-.092*q.row)/.88,0,1)
  const ease=f*f*(3-2*f)
  b=spacing*(1+q.row-ease)
  p.phase=ease*2*Math.PI
  p.walking=f>0&&f<1
  p.angle=q.yaw+Math.PI
 }
 p.x=q.x+a*q.cos+b*q.sin
 p.z=q.z-a*q.sin+b*q.cos
}

export function grounds(day){
 const close=endOfDay(day)
 const sites=layout.booths.map(([id,x,z,width,depth,turn])=>({id,x,y:15,z,width,depth,angle:turn*90,kind:'booth',label:String(id),start:630,end:close}))
 for(const [i,s] of layout.sites.entries()){
  if(day>s.days)continue
  sites.push({...s,id:4000+i,end:Math.min(close,s.end)})
 }
 const cells=new Map()
 for(const s of sites){
  s.yaw=s.angle*rad;s.sin=Math.sin(s.yaw);s.cos=Math.cos(s.yaw)
  const w=.31+(Math.abs(s.cos)*s.width+Math.abs(s.sin)*s.depth)/2
  const d=.31+(Math.abs(s.cos)*s.depth+Math.abs(s.sin)*s.width)/2
  for(let i=Math.floor((s.x-w)/8);i<=Math.floor((s.x+w)/8);i++)
   for(let j=Math.floor((s.z-d)/8);j<=Math.floor((s.z+d)/8);j++){
    const key=i*10000+j
    if(!cells.has(key))cells.set(key,[])
    cells.get(key).push(s)
   }
 }
 function present(s,m){
  if(s.kind==='booth'||s.kind==='work'||s.kind==='desk')return true
  return m>=s.start-30&&(s.end===close||m<s.end+15)
 }
 function blocked(x,z,y,minute){
  const list=cells.get(cell(x,z))
  if(!list)return false
  for(const s of list){
   if(Math.abs(s.y-y)>1||!present(s,minute))continue
   const a=x-s.x,c=z-s.z
   if(Math.abs(a*s.cos-c*s.sin)<s.width/2+.3&&Math.abs(a*s.sin+c*s.cos)<s.depth/2+.3)return true
  }
  return false
 }
 function prepare(view,minute,participants,winter,box,plate,open,wheel=box,print=()=>{},shadow=()=>{}){
  const people=[],load=clamp(participants/130000,.3,1.8)
  const occupied=new Map(),lanes=[]
  function available(x,y,z,skip){
   if(blocked(x,z,y,minute)||!open(x,z,y))return false
   const key=Math.floor(x)*10000+Math.floor(z)
   for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++)
    if(occupied.get(key+i*10000+j)?.some(p=>p!==skip&&Math.abs(p.y-y)<1&&(p.x-x)**2+(p.z-z)**2<.4))return false
   return true
  }
  function reserve(p){
   const key=Math.floor(p.x)*10000+Math.floor(p.z)
   if(!occupied.has(key))occupied.set(key,[])
   occupied.get(key).push(p)
  }
  function guest(x,y,z,angle,seed,role,vest,cap,staff=false){
   if(!staff&&!available(x,y,z))return false
   const gear=outfit(seed,winter,role?0:haul(minute))
   if(role)Object.assign(gear,{role,vest,cap,backpack:role==='camera'?gear.backpack:0})
   const p={x,y,z,angle,seed,gear}
   people.push(p)
   if(!staff)reserve(p)
   return true
  }
  for(const s of sites){
   const {x,y,z,width:w,depth:d,sin,cos,yaw,kind,id,start,end}=s
   const range=Math.hypot(view.x-x,view.z-z)
   if(range>(kind==='booth'?108:410)||!present(s,minute))continue
   const far=range>49,live=minute>=start&&minute<end,front=d/2
   const index=kind==='booth'?(id+Math.floor(id/10)*3+Math.floor(id/100))%8:id%8
   const color=paint[index],light=pale[index],seed=1500000+id*100
   const label=day===3&&minute>=810&&kind==='van'&&x===400?'年越しそば':s.label
   const part=(a,b,c,u,v,t,m)=>box(x+a*cos+c*sin,y+b,z-a*sin+c*cos,u,v,t,m,yaw)
   const sign=(text,a,b,c,width,mat,turn=0)=>range<92&&plate(text,x+a*cos+c*sin,y+b,z-a*sin+c*cos,width,mat,yaw+turn)
   const poster=(i,a,b,c,width,turn=0)=>print((id*13+i*5)%24,x+a*cos+c*sin,y+b,z-a*sin+c*cos,width,yaw+turn)
   const person=(u,v,n,role,uniform,hat,staff=false)=>guest(x+u*cos+v*sin,y+(kind==='van'&&staff?.41:0),z-u*sin+v*cos,yaw+(staff?0:Math.PI),seed+n,role,uniform,hat,staff)
   if(kind==='work'){
    for(const a of [-w*.44,0,w*.44])part(a,.55,0,.09,1.1,.43,frame)
    for(const h of [.38,.88])part(0,h,0,w,.18,.08,0xf3ba2c)
    for(let i=-5;i<=5;i++)part(.53*i,.88,.05,.22,.18,.02,ink)
    part(0,1.29,0,2.25,.78,.07,paper)
    sign(label,0,1.29,.043,2.19,0x963c31)
    continue
   }
   if(kind==='wc'){
    part(0,1.12,0,w,2.24,d,0x467c89)
    part(0,2.32,0,w+.12,.17,d+.1,paper)
    for(let i=-2;i<=2;i++){
     part(i*1.2,1.11,front,.97,2.09,.052,0x71a6b5)
     part(i*1.2,1.82,front+.03,.43,.24,.03,paper)
     if(!far)part(i*1.2+.35,1.04,front+.07,.05,.22,.075,ink)
    }
    sign(label,0,2.62,front,1.68,0x1e6276)
    part(0,2.56,front-.055,1.73,.74,.08,paper)
    continue
   }
   if(kind==='booth'){
    const small=w<2,tall=w>=6||d>7,H=small?2.38:tall?4.1+.35*(id%3):3.16
    const lip=small?.41:.85,topic=categories.get(id)??'展示・物販'
    const high=small?1.02:1.42
    part(0,.048,0,w,.096,d,id%2?0x525562:0x393c4a)
    part(0,H*.46,-front+.12,w-.1,H*.92,.18,color)
    part(0,H-.11,0,w,.22,d,ink)
    part(0,H-.234,0,w-.25,.039,d-.32,light)
    part(0,H-.49,-front+.084,w-.15,.71,.172,color)
    if(!far){
     sign(label,0,H-.49,-front-.025,Math.min(1.75,w*.8),color,Math.PI)
     const panels=clamp(Math.round(w/2.4),1,5)
     for(let j=0;j<panels;j++){
      const u=w*((j+.5)/panels-.5),b=w*.77/panels,k=(index+j+1)%8
      part(u,high,-front+.014,b,high*1.21,.042,pale[k])
      poster(j,u,high,-front-.022,Math.min(b*.92,high*.86),Math.PI)
      if(!j&&!small&&range<30)sign(topic,u,high*.236,-front-.029,Math.min(b*.85,1.02),color,Math.PI)
     }
    }
    if(tall){
     const u=w*.5-.64,base=H+.88
     part(u,base,-.03,1.21,1.86,.24,color)
     part(u,H+.11,-.03,1.26,.22,.28,light)
     part(u,H+1.76,-.03,1.25,.12,.28,light)
     sign(label,u,base+.24,.11,1.17,color)
     sign(label,u,base+.24,-.17,1.17,color,Math.PI)
     sign('C109',u,base-.32,.11,.87,ink)
     sign('C109',u,base-.32,-.17,.87,ink,Math.PI)
    }
    for(const t of [-1,1]){
     part(t*(w*.5-.08),H*.47,front-.18,.13,H*.94,.16,frame)
     part(t*(w*.5-.075),H*.45,-d*.19,.15,H*.90,d*.62,id%2?paper:light)
     part(t*(w*.5-.078),H-.49,0,.172,.68,d,color)
     if(!far){
      const slots=clamp(Math.round(d/2.25),1,5)
      for(let j=0;j<slots;j++){
       const v=d*((j+.5)/slots*.59-.49),side=w*.5,k=(index+j+2)%8,b=d*.51/slots
       part(t*(side+.014),high,v,.028,high*1.21,b,pale[k])
       poster(j+6,t*(side+.038),high,v,Math.min(b*.91,high*.86),t*Math.PI/2)
       if(!j&&!small&&range<30)sign(topic,t*(side+.043),high*.236,v,Math.min(b*.85,1.02),color,t*Math.PI/2)
      }
      sign(label,t*(w*.5+.043),H-.49,0,Math.min(1.76,d*.86),color,t*Math.PI/2)
     }
    }
    part(0,H-lip/2-.065,front-.13,w-.025,lip,.27,color)
    part(0,H-lip-.095,front-.08,w,.06,.23,light)
    const tag=Math.min(w*.85,lip*2.82)
    sign(label,0,H-lip/2-.06,front+.018,tag,color)
    const span=w*(small?.88:.78)
    part(0,.53,front-.32,span,.88,.56,paper)
    part(0,.46,front-.027,span,.46,.036,color)
    part(0,1,front-.32,span+.07,.09,.63,ink)
    if(!far){
     const n=clamp(Math.floor(w/1.4),1,7)
     for(let i=0;i<n;i++){
      const a=((i+.5)/n-.5)*w*.86,k=(id+i)%8,b=w*.72/n
      part(a,1.7,-front+.2,b,2.12,.055,pale[k])
      poster(i+3,a,1.7,-front+.238,Math.min(b*.91,1.47))
      if(!live)continue
      part(a*.84,1.12,front-.27,.28,.15,.3,pale[k])
      part(a*.84,1.2,front-.27,.29,.022,.31,paint[k])
      if(!small){
       part(a*.84+.29,1.24,front-.29,.21,.38,.08,light)
       if(range<24)poster(i+3,a*.84+.29,1.26,front-.242,.205)
      }
     }
     if(tall){
      part(0,2.26,-front+.38,w*.76,1.9,.21,ink)
      part(0,2.26,-front+.5,w*.73,1.71,.04,light)
      part(0,2.26,-front+.53,w*.65,.87,.025,color)
      sign(topic,0,2.26,-front+.55,2.47,color)
     }
     if(live){
      const width=Math.min(span*.77,1.12)
      sign(topic,0,.47,front+.015,width,color)
      if(!small){
       part(span*.39,1.28,front-.48,.048,.5,.05,frame)
       part(span*.39,1.56,front-.48,.79,.58,.06,paper)
       sign('お品書き',span*.39,1.67,front-.437,.74,ink)
       for(let j=0;j<3;j++)part(span*.39,1.49-.072*j,front-.444,.61,.029,.018,frame)
      }
     }
     if(!live)sign(minute<start?'準備中':'本日終了',0,.49,front+.01,Math.min(1.2,w*.7),ink)
    }
   }else if(kind==='van'){
    const contact=(a,c,width,depth)=>shadow(x+a*cos+c*sin,y+.105,z-a*sin+c*cos,width,1,depth,0xffffff,yaw)
    contact(0,0,w*1.45,d*1.85)
    part(0,.53,0,w,.36,d,ink)
    part(.65,.835,0,w-1.32,.61,d,paper)
    part(.65,2.425,0,w-1.32,.45,d,paper)
    part(.65,1.68,-front+.06,w-1.32,1.08,.12,paper)
    for(const side of [-1,1])part(.65+side*1.77,1.68,0,.24,1.08,d,paper)
    part(-1.89,1.28,0,1.28,1.51,d-.1,color)
    part(-1.9,1.78,0,1.31,.7,d-.06,0x36495d)
    part(-1.89,2.18,0,1.32,.14,d,paper)
    for(const a of [-1.72,1.58])for(const t of [-1,1]){
     contact(a,t*(front-.07),1.04,.78)
     const tire=(v,r,b,m)=>wheel(x+a*cos+t*v*sin,y+.37,z-a*sin+t*v*cos,r,r,b,m,yaw)
     tire(front-.07,.74,.23,ink)
     tire(front+.06,.40,.06,frame)
     tire(front+.096,.19,.04,paper)
    }
    part(.66,2.71,0,3.94,.18,d+.1,color)
    if(!live)part(.65,1.71,front,3.25,1.12,.045,frame)
    part(.65,1.11,front+.15,3.58,.10,.46,color)
    if(live){
     part(.65,2.31,front+.36,3.6,.09,.82,paper)
     for(let j=-5;j<=5;j++)part(.65+.32*j,2.24,front+.76,.32,.14,.06,j%2?paper:color)
     for(let j=0;j<5;j++)part(1.08+j*.23,1.3,front+.15,.13,.29,.13,pale[(j+id)%8])
    }
    part(.65,3.12,front-.1,2.42,.86,.11,color)
    sign(label,.65,3.12,front-.034,2.38,color)
    part(-1.89,1.24,front-.036,1.18,.53,.04,color)
    part(-1.55,1.42,front+.015,.20,.055,.06,frame)
    part(-1.99,1.83,front-.014,.065,.68,.06,paper)
    for(const side of [-1,1]){
     part(-2.52,.81,side*(front-.16),.18,.26,.34,0xffdf93)
     part(2.55,.57,side*(front-.2),.04,.14,.28,0xc5382a)
     if(!far){
      part(-2.36,1.99,side*(front+.056),.06,.047,.23,ink)
      part(-2.36,1.87,side*(front+.16),.1,.31,.19,ink)
      part(-2.30,1.87,side*(front+.16),.025,.26,.15,frame)
     }
    }
    part(-2.5,.55,0,.19,.19,d+.04,frame)
    if(!far){
     part(-2.54,1.07,0,.055,.54,1.25,ink)
     for(let j=0;j<4;j++)part(-2.57,.86+j*.13,0,.027,.035,1.21,frame)
     part(-2.61,.58,0,.04,.19,.38,paper)
     part(-.5,2.91,-.25,.84,.23,1.16,paper)
     part(-.5,3.03,-.25,.66,.025,.91,frame)
    }
    for(const edge of [-1.14,2.43])part(edge,1.75,front,.076,1.74,.06,frame)
    if(live){
     part(-.61,1.43,front+.11,.6,.54,.07,ink)
     for(let j=0;j<3;j++)part(-.61,1.55-.11*j,front+.16,.4,.05,.02,paper)
    }
   }else{
    const h=kind==='tent'?2.65:2.32
    part(0,h,0,w,.26,d,paper)
    part(0,h+.19,0,w*.93,.13,d*.67,paper)
    part(0,h+.31,0,w*.87,.12,d*.33,paper)
    part(0,h-.19,front-.07,w,.23,.15,color)
    for(const a of [-1,1])for(const c of [-1,1])part(a*(w*.5-.1),h/2,c*(front-.1),.065,h,.065,frame)
    part(0,.48,front-.43,w*.84,.94,.61,0xdbdfe5)
    part(0,.98,front-.43,w*.86,.08,.66,color)
    sign(label,0,h-.04,front+.048,2.36,color)
    part(0,h-.04,front,2.41,.84,.064,paper)
    if(label==='宅配便')for(let j=0;j<7;j++){
     const c=j%3-1,h=.26+Math.floor(j/3)*.51
     part(c*.65,h,-.92,.62,.5,.56,0xc2905f)
     part(c*.65,h,-.635,.075,.51,.02,0xe2bd8c)
    }
   }
   if(minute<start-25||minute>=end+10||range>82)continue
   const n=kind==='van'?1:clamp(Math.floor(w/2.45),1,4)
   for(let j=0;j<n;j++)person(((j+.5)/n-.5)*w*.76,kind==='van'?front-.53:front-.97,j,'staff',kind==='booth'?color:0x276097,kind==='booth'?undefined:0xef9f99,true)
   if(!live)continue
   const scale=kind==='booth'?clamp((minute-start+10)/32,.25,1)*clamp((end-minute)/62,.12,1):1
   const size=kind==='van'?4+5*noise(seed):kind==='booth'?1.4+.65*w+5*noise(seed):4
   const count=Math.round(size*load*scale)
   for(let lane=0;lane<n;lane++){
    const u=(kind==='van'?.52:((lane+.5)/n-.5)*w*.74)+.16*(noise(seed+lane)-.5)
    const line=[]
    for(let j=lane;j<count;j+=n){
     if(!person(u,front+.68+line.length*spacing,10+j))break
     line.push(people.at(-1))
    }
    if(line.length>1)lanes.push({line,s,lane})
   }
  }
  for(const [i,[x,y,z,angle,start,count]] of layout.photos.entries()){
   if(minute<start||minute>=photoClose(day)||Math.hypot(x-view.x,z-view.z)>90)continue
   const yaw=angle*rad,seed=2200000+i*97,index=i%8
   const n=clamp(Math.round(count*load),1,6)
   let group
   for(const [u,v] of [[0,0],[1.6,0],[-1.6,0],[0,-2.2],[0,2.2],[3.2,0],[-3.2,0],[2.4,-2.4],[-2.4,-2.4]]){
    const a=x+u*Math.cos(yaw)+v*Math.sin(yaw),b=z-u*Math.sin(yaw)+v*Math.cos(yaw)
    if(!available(a,y,b))continue
    const cameras=[]
    for(let j=0;j<n;j++){
     const t=yaw+(j-(n-1)/2)*.32,d=3.15+noise(seed+j)*1.2
     const px=a+Math.sin(t)*d,pz=b+Math.cos(t)*d
     if(available(px,y,pz))cameras.push([px,pz,t+Math.PI,seed+j+1])
    }
    if(cameras.length>(group?.cameras.length??0))group={a,b,cameras}
    if(cameras.length===n)break
   }
   if(!group)continue
   guest(group.a,y,group.b,yaw,seed,'costume',paint[index],pale[(i+3)%8])
   for(const [a,b,t,id] of group.cameras)guest(a,y,b,t,id,'camera')
  }
  for(const {line,s,lane} of lanes){
   const {x,y,z}=line[0],{yaw,sin,cos}=s,key=8000000+s.id*16384+lane*4096
   const period=(s.kind==='van'?29:17)+13*noise(key+1),offset=noise(key+2)*period
   const first=noise(key)<.5?-1:1
   for(const side of [first,-first]){
    const path=[]
    for(let j=1;j<=12;j++){
     const [a,b]=exitOffset(j*.212,side),u=x+a*cos+b*sin,v=z-a*sin+b*cos
     if(!available(u,y,v,line[0]))break
     path.push({x:u,y,z:v})
    }
    if(path.length<12)continue
    path.forEach(reserve)
    for(let j=0;j<line.length;j++){
     const row=j===line.length-1?-1:j
     line[j].counter={row,x,z,sin,cos,yaw,side,period,offset,key}
    }
    break
   }
  }
  for(const p of people)advanceCounter(p,minute,1,winter)
  return people
 }
 return {sites,blocked,prepare,close}
}
