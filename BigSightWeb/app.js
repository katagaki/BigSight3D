import {controls} from './input.js'
import * as T from 'three'
const $=id=>document.getElementById(id)
const view=$('view'),place=$('place'),mode=$('mode'),status=$('status'),ctx=$('map').getContext('2d')
const camera=new T.PerspectiveCamera(66,1,.09,1800),scene=new T.Scene()
const keys=new Set(),clamp=(v,a,b)=>Math.min(b,Math.max(a,v))
let x,y,z,yaw,pitch,fly,vy=0,world,renderer,error=false
const mobile=matchMedia('(pointer: coarse)').matches||navigator.maxTouchPoints>0
document.body.classList.toggle('touch',mobile)
const input=controls(view,(dx,dy)=>{
 if(!world)return
 yaw-=dx*.004
 pitch=clamp(pitch-dy*.004,-1.5,1.5)
},keys)
async function read(name){
 const res=await fetch('data/'+name+'.bin')
 if(!res.ok)throw Error(name+' failed to load')
 return new Response(res.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()
}
function fail(e){console.error(e);error=true;status.textContent=e.message+' · Reload to retry'}
let dirty=true
const textures=new Map(),loader=new T.TextureLoader()
function material(m){
 const opts={side:T.DoubleSide,transparent:m.alpha<1,opacity:m.alpha,depthWrite:m.alpha>=1}
 if(m.rgb)opts.color=new T.Color().setRGB(...m.rgb,T.SRGBColorSpace)
 if(m.image){
  if(!textures.has(m.image)){
   const tex=loader.load('data/'+m.image,()=>{dirty=true},undefined,()=>fail(Error('Missing texture')))
   tex.colorSpace=T.SRGBColorSpace
   if(m.name!=='sign'){
    tex.wrapS=tex.wrapT=T.RepeatWrapping
    tex.flipY=false
    tex.repeat.set(...m.uv)
    tex.offset.set(m.uv[2],m.uv[3])
   }
   textures.set(m.image,tex)
  }
  opts.map=textures.get(m.image)
  opts.alphaTest=.25
 }
 // Native halo textures store added light on black, without an alpha mask.
 if(m.name.endsWith('Halo')){
  opts.blending=T.AdditiveBlending
  opts.transparent=true
  opts.depthWrite=false
  opts.fog=false
 }
 if(m.name==='pierPane'){
  // The texture itself carries alpha. Keep sightlines through the interior.
  opts.transparent=true
  opts.depthWrite=false
 }
 const surface=m.lit?new T.MeshLambertMaterial(opts):new T.MeshBasicMaterial(opts)
 const finish=finishes[m.name]
 if(finish){
  surface.customProgramCacheKey=()=>m.name
  surface.onBeforeCompile=shader=>{
   // Tile vertices are already in site coordinates. Keep these effects
   // independent of the native renderer's shadow maps and environment.
   const vary='varying vec3 site,axis;\n'
   shader.vertexShader=vary+shader.vertexShader.replace('#include <begin_vertex>',
    '#include <begin_vertex>\nsite=position; axis=normal;')
   shader.fragmentShader=vary+shader.fragmentShader.replace('#include <opaque_fragment>',
    '{'+finish+'}\n#include <opaque_fragment>')
  }
 }
 return surface
}
const finishes={
 galleryAisle:`
  if(site.x>264. && site.x<490. && abs(site.z+3.825)<1.61){
   vec3 ray=normalize(site-cameraPosition);
   float curb=1.61-abs(site.z+3.825);
   float sheen=pow(1.-abs(ray.y),4.);
   outgoingLight*=.76-.21*exp(-6.*curb)-.075*exp(-1.85*curb);
   outgoingLight+=vec3(.14,.14,.13)*sheen*pow(abs(ray.x),12.);
  }`,
 pierPane:`
  if(site.z>=229. && site.z<407.23 && site.x> -103.4 && site.x< -101.5 && cameraPosition.x<site.x){
   vec3 ray=normalize(site-cameraPosition);
   float high=step(14.9,site.y);
   float gap=mix(9.,20.32,high)-site.y-mix(1.4,1.6,high)*max(0.,ray.y/max(.001,ray.x));
   float sky=smoothstep(-.18,.2,gap);
   float haze=smoothstep(.85,.99,abs(ray.z));
   outgoingLight=mix(outgoingLight,vec3(.025,.15,.41)+haze*vec3(.19,.12,.08),.2+.8*sky);
   diffuseColor.a=.66+.22*sky;
  }`,
 portalRod:`
  if(site.x< -13.55 && site.x> -14.62 && site.z>85. && site.z<129.2 && site.y>19.95 && site.y<23.24){
   vec3 n=normalize(axis);
   outgoingLight*=mix(.34,.84,smoothstep(-.28,.28,n.y*n.z));
  }`,
 westTerraceSlope:`
  if(cameraPosition.y<25.6 && cameraPosition.x> -14.8 && abs(axis.x)>abs(axis.z)){
   vec3 r=reflect(normalize(site-cameraPosition),normalize(axis));
   outgoingLight=vec3(.8,.82,.94);
   if(r.x>.01){
    vec3 hit=site+r*((30.-site.x)/r.x);
    float web=abs(hit.y-20.17-5.66*abs(fract((hit.z-84.)*9./44.)-.5));
    outgoingLight*=.81+.19*smoothstep(0.,.42,min(web,abs(hit.y-20.17)));
   }
  }`
}
const tiles=new Map(),materials=[]
let busy=0
async function load(key){
 busy++
 tiles.set(key,null)
 try{
  const buf=await read(key),data=new Uint32Array(buf),group=new T.Group()
  for(let i=0;i<data.length;){
   const id=data[i++],v=data[i++],n=data[i++]
   const inter=new T.InterleavedBuffer(new Float32Array(buf,i*4,v*8),8)
   i+=v*8
   const g=new T.BufferGeometry()
   for(const [attr,size,offset] of [['position',3,0],['normal',3,3],['uv',2,6]])
    g.setAttribute(attr,new T.InterleavedBufferAttribute(inter,size,offset))
   g.setIndex(new T.BufferAttribute(new Uint32Array(buf,i*4,n),1));i+=n
   const mesh=new T.Mesh(g,materials[id]??=material(world.mats[id]))
   group.add(mesh)
  }
  dirty=true;scene.add(group);tiles.set(key,group)
 }catch(e){fail(e)}finally{busy--}
}
const distance=key=>{
 if(key==='base')return -1
 const [a,b]=key.replace('~','').split('_').map(Number)
 return Math.hypot(x-64*a-32,z-64*b-32)
}
function stream(){
 const radius=k=>k.endsWith("~")?(mobile?76:100):(mobile?(fly?245:185):(fly?365:260))
 const nearby=world.tiles.filter(k=>distance(k)<radius(k)).sort((a,b)=>distance(a)-distance(b))
 for(const [key,g] of tiles)if(g&&distance(key)>radius(key)+28){
  dirty=true;scene.remove(g);for(const mesh of g.children)mesh.geometry.dispose()
  tiles.delete(key)
 }
 for(const key of nearby)if(busy<5&&!tiles.has(key))load(key)
 for(const s of world.signs){
  const d=Math.hypot(x-s.matrix[12],y-s.matrix[13],z-s.matrix[14])
  const visible=d<clamp(Math.max(...s.size)*14,26,145)
  if(!s.obj&&visible){
   s.obj=new T.Mesh(new T.PlaneGeometry(...s.size),material(s))
   s.obj.applyMatrix4(new T.Matrix4().fromArray(s.matrix))
   dirty=true;scene.add(s.obj)
  }
  if(s.obj)s.obj.visible=visible
 }
 if(!error)status.textContent=busy?'Loading nearby halls…':''
}
const grid=new Map(),cell=v=>Math.floor(v/8)
function index(){
 for(const s of world.solids){
  const xs=s[4].filter((_,i)=>!(i%2)),zs=s[4].filter((_,i)=>i%2)
  for(let a=cell(Math.min(...xs)-.4);a<=cell(Math.max(...xs)+.4);a++)
   for(let b=cell(Math.min(...zs)-.4);b<=cell(Math.max(...zs)+.4);b++){
    const key=a+','+b
    if(!grid.has(key))grid.set(key,[])
    grid.get(key).push(s)
   }
 }
}
function touches(p,a,b,r){
 let inside=false
 for(let i=0,j=p.length-2;i<p.length;j=i,i+=2){
  const u=p[j],v=p[j+1],dx=p[i]-u,dz=p[i+1]-v
  if((v>b)!=(p[i+1]>b)&&a<u+dx*(b-v)/dz)inside=!inside
  const t=clamp(((a-u)*dx+(b-v)*dz)/(dx*dx+dz*dz||1),0,1)
  if((a-u-dx*t)**2+(b-v-dz*t)**2<r*r)return true
 }
 return inside
}
function ground(a,b,blocking){
 let best=-1000
 for(const [lo,hi,depth,r,p] of grid.get(cell(a)+','+cell(b))||[]){
  let top=hi
  if(r.length){
   const dx=r[2]-r[0],dz=r[3]-r[1]
   top=r[4]+(r[5]-r[4])*clamp(((a-r[0])*dx+(b-r[1])*dz)/(dx*dx+dz*dz),0,1)
  }
  if(blocking){
   if(top>y+.5&&(depth?top-depth:lo)<y+1.7&&touches(p,a,b,.34))return true
  }else if(top>best&&top<=y+.51&&touches(p,a,b,.12))best=top
 }
 return blocking?false:best
}
function toggle(f){
 input.reset()
 $('up').hidden=$('down').hidden=!f
 fly=f;vy=0;mode.classList.toggle('fly',fly);mode.querySelector('span').textContent=fly?'Fly':'Walk' ;mode.title='Switch travel mode (F)'}
function jump(){
 const stop=world.stops[place.selectedIndex]
 ;[,x,y,z,yaw,pitch]=stop
 if(place.value==="Entrance Plaza")pitch=.38
 dirty=true;toggle(stop[6]);keys.clear();place.blur();stream();map()
}
function move(dt){
 const k=name=>+keys.has(name)
 yaw+=(k('ArrowLeft')-k('ArrowRight'))*dt*1.8
 pitch=clamp(pitch+(k('ArrowUp')-k('ArrowDown'))*dt*1.2,-1.5,1.5)
 const f=input.forward+k('KeyW')-k('KeyS'),s=input.strafe+k('KeyD')-k('KeyA'),run=input.fast||k('ShiftLeft')||k('ShiftRight')
 const d=dt*(fly?(run?85:23):(run?16:5.5))/Math.max(1,Math.hypot(f,s)),h=fly?Math.cos(pitch):1
 const dx=(s*Math.cos(yaw)-h*f*Math.sin(yaw))*d,dz=(-s*Math.sin(yaw)-h*f*Math.cos(yaw))*d
 if(fly){x+=dx;z+=dz;y+=(input.lift+k('KeyE')-k('KeyQ')+f*Math.sin(pitch))*d}
 else{
  const n=Math.max(1,Math.ceil(d/.14))
  if(f||s)for(let i=0;i<n;i++){
   if(!ground(x+dx/n,z,true))x+=dx/n
   if(!ground(x,z+dz/n,true))z+=dz/n
   y=Math.max(y,ground(x,z,false))
  }
  vy-=19*dt
  const floor=ground(x,z,false)
  y=Math.max(floor,y+vy*dt)
  if(y===floor)vy=0
  if(y< -18)jump()
 }
 camera.position.set(x,y+1.58,z);camera.rotation.set(pitch,yaw,0,'YXZ')
}
function map(){
 ctx.clearRect(0,0,360,360)
 ctx.save();ctx.translate(180,180)
 ctx.strokeStyle='#78a9ffcc';ctx.lineWidth=2;ctx.fillStyle='#4589ff33'
 // TFT and the underground station use different levels from the exhibition halls.
 const inTFT=x>=-255&&x<=-134&&z>=-338&&z<=-221
 const level=y< -4&&z< -530?'B1':inTFT&&y>30?'9F':inTFT&&y>=11?'3F':y<4?'1F':y<12?'2F':'4F'
 for(const [,floor,p] of world.areas){
  if(!fly&&floor!==level)continue
  ctx.beginPath()
  for(let i=0;i<p.length;i+=2)ctx.lineTo(p[i]-x,p[i+1]-z)
  ctx.closePath();ctx.fill();ctx.stroke()
 }
 ctx.rotate(-yaw);ctx.fillStyle='#ffffff';ctx.fill(new Path2D('M0 -18 L12 12 L0 7 L-12 12Z'));ctx.restore()
 ctx.fillStyle='#fff';const size=mobile?Math.round(3600/($('map').clientWidth||112)):22
 ctx.font='600 '+size+'px system-ui, -apple-system, Arial, sans-serif'
 ctx.fillText('N ↑',16,size+10);ctx.fillText(Math.round(y)+' m',16,342)
}
function panel(button,visible){
 const target=$(button.getAttribute('aria-controls'))
 target.hidden=!visible
 button.setAttribute('aria-pressed',String(visible))
 $('map').classList.toggle('solo',$('guide').hidden)
}
for(const button of [$('help'),$('showMap')]){
 button.onclick=()=>panel(button,button.getAttribute('aria-pressed')!=='true')
}
$('dismiss').onclick=()=>{panel($('help'),false);$('help').focus()}
if(mobile||matchMedia('(max-width:690px), (max-height:440px)').matches)panel($('help'),false)
async function start(){
 renderer=new T.WebGLRenderer({canvas:view,antialias:!mobile})
 function resize(){dirty=true;renderer.setPixelRatio(Math.min(mobile?1.25:1.5,devicePixelRatio));renderer.setSize(innerWidth,innerHeight);camera.aspect=innerWidth/innerHeight;camera.updateProjectionMatrix()}
 onresize=resize;resize()
 scene.background=new T.Color(0xb9d9f4);scene.fog=new T.FogExp2(0xcbdff0,.0048)
 scene.add(new T.HemisphereLight(0xfffaff,0xcacbd1,2.3))
 const sun=new T.DirectionalLight(0xfff2d9,1.75);sun.position.set(-5,8,3);scene.add(sun)
 world=JSON.parse(new TextDecoder().decode(await read('world')))
 index()
 for(const [label] of world.stops)place.add(new Option(label,label))
 place.value='Entrance Plaza';place.onchange=jump;$('reset').onclick=jump;mode.onclick=()=>toggle(!fly)
 jump()
 onkeydown=e=>{
  if(e.target===place||e.metaKey||e.ctrlKey)return
  if(!e.repeat&&e.code==='KeyF')toggle(!fly)
  if(!e.repeat&&e.code==='KeyR')jump()
  keys.add(e.code)
 }
 onkeyup=e=>keys.delete(e.code)
 let last=performance.now(),tick=0,previous=""
 function frame(now){
  move(Math.min(.08,(now-last)/1000));last=now
  if(now>tick){stream();map();tick=now+140}
  const state=[x,y,z,yaw,pitch].join()
  if(dirty||state!==previous){renderer.render(scene,camera);previous=state;dirty=false}
  requestAnimationFrame(frame)
 }
 requestAnimationFrame(frame)
}
start().catch(fail)
