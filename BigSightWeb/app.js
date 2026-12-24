import {festival} from './festival.js'
import {t,localize,onLanguage} from './locale.mjs'
import {drawU11} from './u11-map.js'
import {stationEscalators} from './station-escalators.js'
import {stationMap,compass} from './station-map.js'
import {controls} from './input.js'
import {contains} from './hall-density.mjs'
import * as T from 'three'
const $=id=>document.getElementById(id)
const view=$('view'),place=$('place'),mode=$('mode'),status=$('status'),ctx=$('map').getContext('2d')
const camera=new T.PerspectiveCamera(66,1,.09,1800),scene=new T.Scene()
const keys=new Set(),clamp=(v,a,b)=>Math.min(b,Math.max(a,v))
let eventStop,eventMode,x,y,z,yaw,pitch,fly,vy=0,world,renderer,error=false
const mobile=matchMedia('(pointer: coarse)').matches||navigator.maxTouchPoints>0
document.body.classList.toggle('touch',mobile)
localize($('language'))
const input=controls(view,(dx,dy)=>{
 if(!world)return
 yaw-=dx*.004
 pitch=clamp(pitch-dy*.004,-1.5,1.5)
},keys)
async function read(name){
 const res=await fetch('data/'+name+'.bin')
 if(!res.ok)throw Error(t('{0} failed to load',name))
 return new Response(res.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()
}
function fail(e){console.error(e);error=true;status.textContent=t('{0} · Reload to retry',e.message)}
let dirty=true
const textures=new Map(),loader=new T.TextureLoader()
function material(m){
 const opts={side:T.DoubleSide,transparent:m.alpha<1,opacity:m.alpha,depthWrite:m.alpha>=1}
 if(m.rgb)opts.color=new T.Color().setRGB(...m.rgb,T.SRGBColorSpace)
 if(m.image){
  if(!textures.has(m.image)){
   const tex=loader.load('data/'+m.image,()=>{dirty=true},undefined,()=>fail(Error(t('Missing texture'))))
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
 if(m.blend||m.name==='columnShade'){
  opts.transparent=true;opts.depthWrite=false;opts.alphaTest=0
 }
 if(m.name.endsWith('Halo')){
  opts.blending=T.AdditiveBlending
  opts.transparent=true
  opts.depthWrite=false
  opts.fog=false
 }
 if(['u11Screen','u11ShadePane','pierPane','rinkaiFanlight','rinkaiShopGlass','rinkaiWindow','rinkaiDoorWindow','rinkaiEndWindow','rinkaiCabWindow','tftOfficeGlass','tftCanopyGlass','tftWaterThread'].includes(m.name)){
  // The texture itself carries alpha. Keep sightlines through the interior.
  opts.transparent=true
  opts.alphaTest=0
  opts.depthWrite=false
 }
 if(m.lit){
  opts.metalness=m.metalness
  opts.roughness=m.roughness
  if(m.emission)opts.emissive=new T.Color().setRGB(...m.emission,T.SRGBColorSpace)
  if(m.glow){opts.emissive=0xffffff;opts.emissiveMap=opts.map}
  opts.emissiveIntensity=m.emissionIntensity??1
 }
 const surface=m.lit?new T.MeshStandardMaterial(opts):new T.MeshBasicMaterial(opts)
 const finish=finishes[m.name]
 let shade
 if(m.multiply){
  const key=m.multiply+':'+m.multiplyClamp
  if(!textures.has(key)){
   const tex=loader.load('data/'+m.multiply,()=>{dirty=true},undefined,()=>fail(Error('Missing shade map')))
   tex.colorSpace=T.SRGBColorSpace
   tex.flipY=false
   if(!m.multiplyClamp)tex.wrapS=tex.wrapT=T.RepeatWrapping
   tex.anisotropy=4
   textures.set(key,tex)
  }
  shade=textures.get(key)
  if(m.name==='lotAsphalt')lotShade={tex:shade,uv:m.multiplyUV}
 }
 const town=m.town!=null
 if(finish||shade||town){
  surface.customProgramCacheKey=()=>(finish?m.name:'')+(shade?':shade':'')+(town?':town'+m.town:'')
  surface.onBeforeCompile=shader=>{
   let varying='',vertex='',fragment=''
   if(town){
    varying+='varying vec3 townSite;\n'
    vertex+='townSite=(modelMatrix*vec4(position,1.)).xyz;\n'
    shader.fragmentShader=shader.fragmentShader.replace('#include <emissivemap_fragment>',
     '#include <emissivemap_fragment>\n'+townShader(m.town))
   }
   if(finish){
    varying+='varying vec3 site,axis;\n'
    vertex+='site=position; axis=normal;\n'
    fragment+='{'+finish+'}\n'
   }
   if(shade){
    const [a,b,c,d,x,y]=m.multiplyUV
    shader.uniforms.shadeTransform={value:new T.Matrix3().set(a,c,x,b,d,y,0,0,1)}
    shader.uniforms.shadeMap={value:shade}
    shader.vertexShader='uniform mat3 shadeTransform;\n'+shader.vertexShader
    shader.fragmentShader='uniform sampler2D shadeMap;\n'+shader.fragmentShader
    varying+='varying vec2 shadeUV;\n'
    vertex+='shadeUV=(shadeTransform*vec3(uv,1.)).xy;\n'
    fragment+='outgoingLight*=texture2D(shadeMap,shadeUV).rgb;\n'
   }
   shader.vertexShader=varying+shader.vertexShader.replace('#include <begin_vertex>',
    '#include <begin_vertex>\n'+vertex)
   shader.fragmentShader=varying+shader.fragmentShader.replace('#include <opaque_fragment>',
    fragment+'#include <opaque_fragment>')
  }
 }
 return surface
}
// The interior light is written once, in the Metal dialect of the native scene.
function townShader(polish){
 const body=world.town.replaceAll('TOWN_POLISH',polish.toFixed(2)).replace(/\bfloat([234])\b/g,'vec$1')
  .replaceAll('_surface.emission.rgb','totalEmissiveRadiance').replaceAll('_surface.diffuse.rgb','diffuseColor.rgb')
  .replaceAll('_surface.roughness','roughnessFactor')
 return `{
  vec3 q=townSite,eye=cameraPosition;
  vec3 m=normalize((vec4(normal,0.)*viewMatrix).xyz);
  ${body}
 }`
}
const platformFloor=`
  vec3 ray=normalize(site-cameraPosition);
  float hit=site.z+545.25+3.48*ray.z/max(.06,-ray.y+.005*ray.x);
  float band=abs(abs(hit)-3.84);
  float glow=.24*exp(-band*band*4.)+.055*exp(-abs(hit));
  outgoingLight+=vec3(1.,.98,.91)*glow*smoothstep(.42,1.,abs(ray.x));`
const platformHeight='float h=site.y+8.-(site.x-86.8)*.005;'
const platformSun=`
  vec3 deckHit = site;
  vec2 deckLocal = deckHit.xz+vec2(209.4,175.15);
  vec2 raySlope = vec2(-0.363,0.125);
  vec2 ridgeHit = deckLocal+raySlope*(17.12-deckHit.y);
  float bayCenter = clamp(floor((ridgeHit.x-13.2)/4.4+0.5),0.0,10.0)*4.4+13.2;
  vec2 pane = vec2(ridgeHit.x-bayCenter,abs(ridgeHit.y)-3.25);
  float aperture = 1.0-smoothstep(0.864,0.956,max(abs(pane.x)*1.092,abs(pane.y)));
  vec2 peak = vec2(0.174,-sign(ridgeHit.y)*0.06);
  vec2 spoke = pane-peak;
  vec2 diagonalEnd = sign(spoke)*vec2(0.92,1.0)-peak;
  float diagonal = abs(spoke.x*diagonalEnd.y-spoke.y*diagonalEnd.x)*0.707;
  float glassFrame = smoothstep(0.052,0.126,diagonal)*smoothstep(0.036,0.092,abs(spoke.y));
  vec2 fork = deckLocal+raySlope*(15.96-deckHit.y);
  float braceX = abs(fract(fork.x/4.4+0.5)-0.5)*4.4;
  float postX = 0.92-braceX;
  float braceZ = abs(fork.y)-3.08;
  float brace = min(abs(braceZ+braceX*0.902),abs(braceZ-braceX*1.272));
  float shade = mix(1.0,smoothstep(0.048,0.129,brace),smoothstep(0.20,0.40,postX));
  float head = abs(pane.x+0.04*pane.y);
  float header = smoothstep(0.083,0.168,head);
  float shaft = aperture*glassFrame*header;
  float outside = smoothstep(2.79,3.82,-deckLocal.y);
  shaft *= 1.0-0.58*outside;
  float floorLight = smoothstep(13.0,13.04,deckHit.y)*(1.0-smoothstep(13.1,13.15,deckHit.y));
  float sillLight = smoothstep(4.27,4.35,-deckLocal.y)*(1.0-smoothstep(4.53,4.65,-deckLocal.y));
  float spill = floorLight+0.47*sillLight*smoothstep(13.08,13.18,deckHit.y)*(1.0-smoothstep(13.46,13.64,deckHit.y));
  outgoingLight += vec3(1.19,1.105,1.01)*shaft*shade*spill;`
const screenReflection=`
  vec3 panePoint = site;
  vec3 paneRay = normalize(panePoint-cameraPosition);
  float grazing = 1.0-abs(paneRay.z);
  float clearSide = 1.0-step(-175.15,panePoint.z);
  outgoingLight *= mix(.16,1.,clearSide);
  outgoingLight += vec3(0.191,0.216,0.237)*clearSide;
  vec3 paneHit = panePoint+vec3(paneRay.x,paneRay.y,-paneRay.z)*((16.82-panePoint.y)/max(0.05,paneRay.y));
  float strip = 1.0-smoothstep(0.035,0.16,abs(abs(paneHit.z+175.15)-2.18));
  float joint = abs(fract((paneHit.x+209.69)/2.2)-0.5);
  float glow = strip*(1.0-smoothstep(0.42,0.48,joint))*step(0.05,paneRay.y);
  vec3 mirror = vec3(paneRay.x,paneRay.y,-paneRay.z);
  vec3 opposite = panePoint+mirror*(7.54/max(0.06,abs(mirror.z)));
  float spacing = abs(fract((opposite.x+209.4)/4.4+0.5)-0.5)*4.4;
  float upright = (1.0-smoothstep(0.13,0.22,spacing))*step(13.0,opposite.y)*step(opposite.y,15.4);
  float header = 1.0-smoothstep(0.12,0.19,abs(opposite.y-15.425));
  float extent = step(-204.8,opposite.x)*step(opposite.x,-149.4)*step(0.7,abs(panePoint.z+175.15));
  outgoingLight += (vec3(0.12,0.117,0.107)*upright+vec3(0.014,0.029,0.067)*header)*extent;
  float reflectedBay = abs(fract((opposite.x+201.7)/4.4+0.5)-0.5)*4.4;
  float edge = min(min(reflectedBay,2.2-reflectedBay),abs(reflectedBay-0.87));
  float daylight = smoothstep(0.062,0.135,edge)*smoothstep(13.6,13.74,opposite.y);
  daylight *= 1.0-smoothstep(15.09,15.26,opposite.y);
  float strand = 1.0-smoothstep(0.012,0.045,abs(opposite.y-14.61));
  outgoingLight += (vec3(0.024,0.064,0.071)*daylight+vec3(0.056,0.06,0.061)*strand)*extent*(1.0-clearSide)*grazing;
  outgoingLight += vec3(0.8,0.76,0.68)*glow*grazing;`
const gateFinish=`
  if(abs(site.x+136.8)<1.2 && site.y<6.68){
    outgoingLight*=.29+.33*smoothstep(5.74,6.56,site.y);
  }`
// Same facades as SceneBuilder.
const skyline=body=>`
  float along=dot(site.xz,vec2(axis.z,-axis.x));
  vec3 finish;
`+body+`
  outgoingLight=finish*(outgoingLight/max(diffuseColor.rgb,vec3(.05))+.24);`
const finishes={
 channelTower:skyline(`
  float across = abs(site.z+286.94);
  vec2 local = site.xz-vec2(-596.3,site.z < -286.94 ? -314.6 : -259.0);
  along = dot(local,vec2(axis.z,-axis.x));
  float inner = 1.0-smoothstep(22.0,24.0,across);
  float span = (1.0-step(14.0,across))*step(79.99,site.y);
  float crownHeight = site.z < -286.94 ? 83.37 : 86.30;
  float crown = step(crownHeight,site.y)*(1.0-inner);
  float podium = 1.0-step(19.95,site.y);
  vec2 cell = vec2(along/3.32,(site.y-2.5)/4.02);
  cell.y = mix(cell.y,(site.y-crownHeight-1.1)/7.35,crown);
  vec2 uv = abs(fract(cell)-0.5);
  vec2 aa = clamp(fwidth(cell)*0.43,vec2(0.003),vec2(0.32));
  vec2 opening = mix(vec2(0.286,0.301),vec2(0.328,0.376),crown);
  vec2 inset = 1.0-smoothstep(opening-aa,opening+aa,uv);
  float cap = smoothstep(crownHeight+14.1,crownHeight+15.5,site.y)*crown;
  float pane = inset.x*inset.y*(1.0-cap);
  vec3 limestone = vec3(0.69,0.514,0.382)*(1.0-0.17*podium);
  vec3 recess = vec3(0.034,0.054,0.081);
  vec3 masonry = mix(limestone,recess,pane);
  masonry *= 1.0-0.16*(1.0-inset.x)*inset.y;
  vec2 grid = vec2(mix(along,site.z+286.94,span)/1.59,(site.y-80.0)/4.145);
  vec2 edge = 0.5-abs(fract(grid)-0.5);
  vec2 blur = clamp(fwidth(grid),vec2(0.002),vec2(0.5));
  vec2 mullion = (1.0-smoothstep(vec2(0.0),blur+0.034,edge))*min(vec2(1.0),0.045/blur);
  vec3 curtain = mix(vec3(0.009,0.036,0.072),vec3(0.037,0.119,0.205),smoothstep(11.0,101.0,site.y));
  curtain *= 1.0-0.54*max(mullion.x,mullion.y);
  float glazed = max(span,inner*(1.0-0.82*podium));
  finish = mix(masonry,curtain,glazed);
  if (span>0.5 && site.y<81.4) finish = vec3(0.008,0.013,0.023);`),
 channelOffice:skyline(`
  vec2 unit = vec2(along/1.85,(site.y-3.4)/4.38);
  vec2 uv = abs(fract(unit)-0.5);
  vec2 blur = clamp(0.45*fwidth(unit),vec2(0.005),vec2(0.30));
  vec2 limit = vec2(0.46,0.31);
  vec2 inset = 1.0-smoothstep(limit-blur,limit+blur,uv);
  vec3 stone = vec3(0.65,0.66,0.64);
  vec3 glass = mix(vec3(0.024,0.057,0.086),vec3(0.10,0.20,0.28),smoothstep(0.0,100.0,site.y));
  float pane = inset.x*inset.y;
  finish = mix(stone,glass,pane);`),
 frontierFacade:skyline(`
  float centre = site.z < -268.0 ? -309.0 : -224.0;
  float core = 1.0-smoothstep(4.6,5.0,abs(axis.x)>0.7 ? abs(site.z-centre) : abs(site.x+71.4));
  vec2 cell = vec2(along/1.6,(site.y-1.2)/4.15);
  vec2 blur = clamp(fwidth(cell),vec2(0.002),vec2(0.5));
  float row = fract(cell.y), sky = smoothstep(18.0,110.0,site.y);
  vec3 glass = mix(vec3(0.10,0.25,0.36),vec3(0.27,0.47,0.60),sky);
  float mullion = (1.0-smoothstep(0.03,0.03+blur.x,0.5-abs(fract(cell.x)-0.5)))*(1.0-0.8*smoothstep(0.1,0.4,blur.x));
  glass *= 1.0-0.22*mullion;
  vec3 white = vec3(0.80,0.84,0.86);
  if (site.z < -268.0) {
   float band = smoothstep(0.0,blur.y,row)*(1.0-smoothstep(0.46-blur.y,0.46+blur.y,row));
   band = max(band,smoothstep(108.5,109.0,site.y));
   float seam = 0.88+0.12*smoothstep(0.02,0.05,abs(fract(along/2.4)-0.5));
   finish = mix(glass,white*mix(1.0,seam,core),max(band,core));
  } else {
   float edge = 0.5-abs(fract(cell.y*2.0)-0.5);
   float line = (1.0-smoothstep(0.07,0.07+2.0*blur.y,edge))*mix(1.0,0.42,smoothstep(0.1,0.5,blur.y));
   finish = mix(glass*1.12,white,0.72*line);
   finish = mix(finish,glass*0.42+0.1*line,core);
  }`),
 twinOffice:skyline(`
  bool annex = site.z > -480.0;
  vec2 cell = annex ? vec2(along/3.3,(site.y-2.4)/3.35) : vec2(along/2.4,(site.y-2.4)/4.05);
  vec2 uv = abs(fract(cell)-0.5), aa = clamp(fwidth(cell)*0.5,vec2(0.004),vec2(0.3));
  vec2 limit = annex ? vec2(0.42,0.24) : vec2(0.24,0.16);
  vec2 inset = 1.0-smoothstep(limit-aa,limit+aa,uv);
  float pane = inset.x*inset.y;
  if (!annex) pane *= 0.62;
  pane = max(pane,annex ? 0.0 : inset.x*step(92.2,site.y)*(1.0-step(94.2,site.y)));
  vec3 stone = annex ? vec3(0.67,0.63,0.57) : vec3(0.77,0.80,0.80);
  float joint = max(smoothstep(0.47-aa.x,0.5,uv.x),smoothstep(0.47-aa.y,0.5,uv.y));
  finish = mix(stone*(1.0-0.13*joint),vec3(0.15,0.19,0.22),pane);`),
 skylineOffice:skyline(`
  vec2 cell = vec2(along/1.8,(site.y-1.0)/4.3);
  float blur = clamp(fwidth(cell.y),0.003,0.5);
  float row = fract(cell.y);
  float band = (1.0-smoothstep(0.30-blur,0.30+blur,row))*(abs(axis.z)>0.6 ? 0.85 : 0.35);
  finish = mix(vec3(0.10,0.13,0.17),vec3(0.46,0.48,0.49),band);`),
 skylineTower:skyline(`
  vec2 cell = vec2(along/3.4,(site.y-2.2)/3.3);
  vec2 uv = abs(fract(cell)-0.5), aa = clamp(fwidth(cell)*0.5,vec2(0.004),vec2(0.3));
  vec2 inset = 1.0-smoothstep(vec2(0.31,0.27)-aa,vec2(0.31,0.27)+aa,uv);
  vec3 pale = vec3(0.70,0.70,0.67);
  vec3 stone = pale;
  finish = mix(stone,vec3(0.17,0.20,0.23),0.8*inset.x*inset.y);`),
 skylineBrick:skyline(`
  vec2 cell = vec2(along/3.4,(site.y-2.2)/3.3);
  vec2 uv = abs(fract(cell)-0.5), aa = clamp(fwidth(cell)*0.5,vec2(0.004),vec2(0.3));
  vec2 inset = 1.0-smoothstep(vec2(0.31,0.27)-aa,vec2(0.31,0.27)+aa,uv);
  vec3 pale = vec3(0.70,0.70,0.67);
  vec3 stone = mix(pale,vec3(0.27,0.13,0.125),smoothstep(3.4,3.8,abs(abs(axis.x)>0.7 ? site.z+738.5 : min(abs(site.x+1046.0),abs(site.x+983.0)))));
  finish = mix(stone,vec3(0.17,0.20,0.23),0.8*inset.x*inset.y);`),
 u11Pink:gateFinish,
 u11Blue:gateFinish,
 u11StoreGlass:`
  vec3 view=normalize(site-cameraPosition);
  vec3 aim=vec3(view.x,view.y,-view.z);
  vec3 hit=site+aim*((9.14-site.y)/max(.035,aim.y));
  float slot=1.-smoothstep(.03,.115,abs(abs(hit.z+175.15)-4.21));
  vec2 cove=abs(hit.xz+vec2(137.5,175.55))-vec2(4.2,1.86);
  float panel=1.-smoothstep(-.08,.08,max(cove.x,cove.y));
  float ceiling=step(.035,aim.y)*smoothstep(-162.,-159.,hit.x);
  outgoingLight+=vec3(.41,.45,.52)*(slot+.59*panel)*ceiling;`,
 u11GateBlack:`outgoingLight*=.18;`,
 u11GateSteel:`
  float base=smoothstep(5.66,6.43,site.y);
  float glint=1.-smoothstep(.02,.25,abs(site.y-6.38));
  outgoingLight*=vec3(1.,.93,.84)*(.43+.49*base+.36*glint);`,
 u11BinLid:`
  float wing = step(site.z,-175.15);
  float band = abs(fract((site.x+151.79)/0.42+0.5)-0.5);
  float sheen = smoothstep(0.08,0.48,band)*wing*(1.0-abs(normalize(cameraPosition-site).z));
  outgoingLight *= mix(vec3(0.17,0.18,0.19),vec3(0.52,0.6,0.65),wing);
  outgoingLight += mix(vec3(0.029,0.032,0.033),vec3(0.062,0.076,0.082),wing);
  outgoingLight += vec3(0.035,0.049,0.059)*sheen;`,
 u11BenchCap:`
  float end = abs(fract((site.x+153.0)/0.59+0.5)-0.5);
  float ridge = 1.0-smoothstep(0.003,0.022,abs(abs(site.z+175.15)-0.085));
  outgoingLight *= (1.0-0.52*smoothstep(0.39,0.49,end))*(0.55+0.45*ridge);`,
 u11Bench:`
  float rim = smoothstep(0.40,0.49,abs(fract((site.x+153.0)/0.59+0.5)-0.5));
  float nose = smoothstep(0.49,0.63,abs(site.z+175.15));
  outgoingLight *= (0.44+0.36*rim+0.26*nose)*mix(0.53,1.24,step(site.z,-175.15));`,
 u11Screen:screenReflection,
 u11ShadePane:screenReflection,
 u11Sash:platformSun,
 u11Underside:`outgoingLight*=.54;`,
 u11Step:`
  float edge=abs(abs(site.z+175.1)-21.6);
  float slot=1.-smoothstep(.015,.12,abs(edge-.745));
  outgoingLight*=.37+.41*slot+.48*smoothstep(.83,1.08,edge);`,
 u11Pavers:`
  float shade=smoothstep(-146.,-145.65,site.x)*(1.-smoothstep(1.99,2.11,abs(abs(site.z+175.1)-22.53)));
  outgoingLight*=vec3(1.55,1.51,1.47)*(1.-.87*shade);`,
 u11Skylight:`
  float skylightTop = smoothstep(-0.15,0.15,normalize(cameraPosition-site).y);
  outgoingLight *= mix(vec3(1.0),vec3(0.17,0.19,0.21),skylightTop);`,
 u11Studs:`
  outgoingLight *= mix(vec3(1.0),vec3(0.57,0.54,0.75),smoothstep(13.0,13.04,site.y));
  ${platformSun}`,
 platformTile:`
  vec3 tilePoint = site;
  vec3 tileRay = tilePoint-cameraPosition;
  vec2 aislePos = tilePoint.xz+vec2(209.4,175.15);
  float lateral = abs(aislePos.y);
  float bay = abs(fract(aislePos.x/4.4+0.5)-0.5)*4.4;
  float post = length(vec2(bay,lateral-3.08));
  float foot = smoothstep(0.16,0.54,post);
  float edgeShade = smoothstep(2.81,4.45,lateral);
  vec2 seatDist = abs(aislePos-vec2(56.4,0.0))-vec2(0.96,0.62);
  vec2 binDist = abs(aislePos-vec2(58.03,0.0))-vec2(0.63,0.29);
  vec2 guardDist = abs(aislePos-vec2(45.8,0.0))-vec2(3.8,1.5);
  float plinth = min(length(max(binDist,vec2(0.0))),length(max(guardDist,vec2(0.0))));
  float contact = smoothstep(0.0,0.67,plinth);
  float bounce = smoothstep(0.17,1.55,lateral)*smoothstep(-0.7,2.8,aislePos.y);
  float seatShade = 1.0-smoothstep(-0.15,0.56,max(seatDist.x,seatDist.y));
  float grain = sin(dot(floor(tilePoint.xz/0.4),vec2(31.91,77.73)));
  outgoingLight *= (0.78+0.088*grain)*(0.26+0.74*foot)*(1.0-0.59*edgeShade)*(1.0-0.79*seatShade);
  outgoingLight *= (0.21+0.79*contact)*mix(vec3(1.03,0.99,0.94),vec3(0.83,0.97,1.24),bounce);
  float exitDistance = (aislePos.y+4.46)/max(0.05,-tileRay.z);
  float windowHeight = -tileRay.y*exitDistance;
  float windowX = aislePos.x+tileRay.x*exitDistance;
  float opening = smoothstep(0.28,0.86,windowHeight)*(1.0-smoothstep(1.7,2.58,windowHeight));
  float frame = abs(fract((windowX-7.7)/4.4+0.5)-0.5)*4.4;
  float mullion = min(abs(frame-0.81),min(frame,2.2-frame));
  float lightBand = smoothstep(0.0,0.31,mullion)*opening*step(0.05,-tileRay.z);
  float daylight = lightBand*foot*contact*(1.0-seatShade)*smoothstep(-0.1,1.5,-aislePos.y);
  outgoingLight += vec3(0.023,0.026,0.032)*daylight;
  vec2 mirror = aislePos+tileRay.xz*(4.12/max(0.1,-tileRay.y));
  float roofGlow = 1.0-smoothstep(0.35,1.48,abs(abs(mirror.y)-3.25));
  float roofBay = clamp(floor((mirror.x-13.2)/4.4+0.5),0.0,10.0)*4.4+13.2;
  float endFade = 1.0-smoothstep(0.54,1.86,abs(mirror.x-roofBay));
  outgoingLight += vec3(0.026,0.028,0.032)*roofGlow*endFade*foot*contact*(1.0-seatShade);
  ${platformSun}`,
 u11CabGlass:`
  vec3 ray=reflect(normalize(site-cameraPosition),normalize(axis));
  float sky=smoothstep(-.25,.54,ray.y);
  float shade=smoothstep(.08,.38,ray.y)*smoothstep(.28,.64,abs(ray.z));
  float backing=smoothstep(.9,.98,abs(normalize(axis).z))*step(site.z,-170.0);
  float line=1.-smoothstep(.012,.036,abs(site.y-14.875+ray.y*.39));
  outgoingLight*=1.-.52*backing;
  outgoingLight+=mix(vec3(.009,.014,.016),vec3(.049,.098,.124),sky)*(1.-.7*shade)*(1.-.78*backing);
  outgoingLight+=vec3(.16,.155,.135)*line*backing;`,
 u11Ceiling:`outgoingLight*=.31+.69*smoothstep(-148.,-141.,site.x);`,
 u11Stone:`
  float wash=smoothstep(7.7,9.1,site.y);
  float cove=smoothstep(0.,.4,-179.23-site.z);
  float passage=smoothstep(-166.,-159.,site.x);
  outgoingLight*=.61-.34*passage;
  outgoingLight+=vec3(.135,.107,.08)*(wash+cove*.52)*(1.-.72*passage);`,
 u11Floor:`
  vec3 ray=site-cameraPosition;
  vec2 local=site.xz+vec2(136.8,175.15);
  vec2 slope=ray.xz/max(.2,-ray.y);
  vec2 edge=abs(local+slope*3.83-vec2(.3,-.4))-vec2(3.1,1.86);
  vec2 falloff=(local-vec2(4.23,-.4))/vec2(1.96,1.68);
  float spill=1.-smoothstep(.12,1.24,length(falloff));
  float lightwell=1.-smoothstep(-.7,1.1,max(edge.x,edge.y));
  vec2 panel=local+slope*.62;
  float z=abs(panel.y);
  float gap=min(abs(z-4.11),abs(z-clamp(floor(z/1.12),0.,2.)*1.12-.56));
  float gate=(1.-smoothstep(.05,.34,gap))*(1.-smoothstep(.8,1.42,abs(panel.x)));
  vec3 tint=mix(vec3(.035,.001,.009),vec3(.001,.005,.033),smoothstep(1.82,2.89,z));
  float aisle=smoothstep(0.,1.6,abs(local.x));
  outgoingLight*=(.36+.22*aisle)*(1.-.42*smoothstep(3.,4.3,abs(local.y)));
  outgoingLight+=gate*tint+vec3(.19,.176,.153)*(lightwell*aisle+spill);
  float fleck=smoothstep(.082,.43,diffuseColor.r);
  outgoingLight+=vec3(.098,.094,.091)*fleck;
  float along=smoothstep(-144.,-135.8,site.x);
  float across=1.-smoothstep(3.1,4.4,abs(local.y));
  outgoingLight*=mix(1.,(.32+.39*along)*(.64+.36*across),smoothstep(-161.5,-155.5,site.x));`,
 towerSkin:`
  vec2 p=abs(site.xz-vec2(.8,0.));
  float along=min(p.x,p.y);
  float inset=max(0.,31.2+.6245*(site.y-27.3)-max(p.x,p.y));
  float high=smoothstep(.4,8.1,(site.y-27.3)*8.5/25.3);
  float outer=smoothstep(10.,47.,along);
  float bounce=(.14+.84*high+.34*outer)*exp(-.7*inset);
  outgoingLight=outgoingLight*.78+diffuseColor.rgb*vec3(.77,.74,.68)*bounce;`,
 hallStone:`
  vec2 hallUV = site.xz - vec2(58.3,-4.15);
  float crossBand = abs(fract(hallUV.x/4.4+0.5)-0.5)*4.4;
  float bay = abs(fract(hallUV.x/8.8+0.5)-0.5)*8.8;
  float stripe = abs(abs(hallUV.y)-6.05);
  float diamond = stripe+bay;
  vec3 pinkStone = vec3(0.74,0.50,0.365);
  vec3 blackStone = vec3(0.115,0.13,0.14);
  vec3 whiteStone = vec3(0.95,0.91,0.84);
  float aa = clamp(fwidth(hallUV.x)+fwidth(hallUV.y),0.006,0.22);
  vec3 stone = mix(blackStone,pinkStone,smoothstep(0.23-aa,0.23+aa,crossBand));
  stone = mix(whiteStone,stone,smoothstep(0.28-aa,0.28+aa,stripe));
  float border = abs(bay-0.99)-0.18;
  stone = mix(stone,whiteStone,1.0-smoothstep(0.9-aa,0.9+aa,bay));
  stone = mix(stone,blackStone,1.0-smoothstep(-aa,aa,min(border,diamond-1.92)));
  stone = mix(stone,whiteStone,1.0-smoothstep(1.15-aa,1.15+aa,diamond));
  stone = mix(stone,blackStone,1.0-smoothstep(0.31-aa,0.31+aa,diamond));
  if (site.x>=56.1 && site.x<=62.7 && site.z < -12.4) {
      float lane = abs(fract((site.x-56.1)/1.1+0.25)-0.5);
      float edge = smoothstep(0.25-aa,0.25+aa,lane);
      stone = mix(vec3(0.87,0.68,0.425),vec3(0.056,0.107,0.083),edge);
  }
  float pillar = length(vec2(bay,abs(hallUV.y)-11.65));
  vec2 deskDelta = site.xz-vec2(60.0,-14.65);
  float counter = max(0.0,length(deskDelta)-1.78);
  float rackGap = length(max(abs(site.xz-vec2(57.13,-13.65))-vec2(0.355,0.26),vec2(0.0)));
  float kioskGap = length(max(abs(site.xz-vec2(57.82,-13.49))-vec2(0.265,0.275),vec2(0.0)));
  float gap = min(counter,min(rackGap,kioskGap));
  float contact = exp(-gap*gap*92.0);
  stone *= (1.0-0.46*exp(-pillar*pillar))*(1.0-0.34*exp(-gap*gap*4.0)-0.52*contact);
  vec2 slab = floor(hallUV/0.55);
  float grain = fract(sin(dot(slab,vec2(21.55,11.73)))*153.45);
  outgoingLight *= vec3(.65,.79,.94)*stone*(0.94+0.095*grain);
  vec2 mirror = hallUV+(site.xz-cameraPosition.xz)*(16.53-site.y)/max(0.25,cameraPosition.y-site.y);
  float pitch = mirror.x<0.0 ? 4.15 : (mirror.x<79.2 ? 4.4 : 2.2);
  float station = mirror.x<79.2 ? mirror.x : mirror.x-79.2;
  float dx = (fract(station/pitch)-0.5)*pitch;
  float dz = abs(mirror.y)-4.08;
  float footprint = clamp(length(fwidth(mirror)),0.01,1.8);
  float variance = 0.046+footprint*footprint*0.22;
  float core = exp(-pow(abs(abs(dx)-0.32),2.0)/variance-dz*dz/variance)*0.046/variance;
  float halo = exp(-1.85*dx*dx-3.1*dz*dz);
  float run = smoothstep(-8.3,-7.9,mirror.x)*(1.0-smoothstep(83.2,83.6,mirror.x));
  float facing = abs(normalize(cameraPosition-site).y);
  float polish = 0.22+0.78*pow(1.0-facing,3.0);
  outgoingLight += vec3(0.92,0.96,1.0)*(core*0.84+halo*0.14)*run*polish;
  vec2 slope = (site.xz-cameraPosition.xz)/max(0.25,cameraPosition.y-site.y);
  vec2 invSlope = mix(vec2(-1.0),vec2(1.0),step(vec2(0.0),slope))/max(abs(slope),vec2(0.001));
  vec2 limit = (mix(vec2(50.0,-15.8),vec2(141.9,7.5),step(vec2(0.0),slope))-site.xz)*invSlope;
  float edgeH = min(limit.x,limit.y);
  vec2 edgeP = site.xz+slope*edgeH;
  float edgeBlur = 0.07+0.054*max(0.0,edgeH);
  vec3 lightReturn = vec3(0.106,0.093,0.082);
  if (edgeH>0.0 && edgeH<13.9) {
      if (limit.y<limit.x) {
          float post = abs(fract((edgeP.x-58.3)/8.8+0.5)-0.5)*8.8;
          float across = post*abs(slope.y)/max(0.01,length(slope));
          float shaft = 1.0-smoothstep(0.32,0.47+edgeBlur,across);
          float lower = 1.0-smoothstep(3.47-edgeBlur,3.58+edgeBlur,edgeH);
          float lamps = 1.0-smoothstep(0.06,0.28+edgeBlur,abs(edgeH-3.51));
          float fascia = 1.0-smoothstep(0.31,0.62+edgeBlur,abs(edgeH-4.72));
          lightReturn = mix(vec3(0.042,0.05,0.06),vec3(0.61,0.52,0.405),lower);
          lightReturn += vec3(0.34,0.32,0.30)*fascia+vec3(0.39,0.36,0.29)*lamps;
          lightReturn = mix(lightReturn,vec3(0.085,0.083,0.08),shaft);
      } else {
          float mullion = abs(fract((edgeP.y+4.15)/1.165+0.5)-0.5);
          float opening = smoothstep(0.0,0.21,mullion)*(1.0-smoothstep(6.4,10.0,edgeH));
          lightReturn = vec3(0.18,0.2,0.22)+vec3(0.38,0.42,0.46)*opening;
      }
  }
  float sheen=smoothstep(0.,.5,cameraPosition.y-site.y)*(.14+.32*pow(1.-facing,2.1));
  outgoingLight=mix(outgoingLight,lightReturn*(1.-.78*contact),sheen);`,
 rinkaiShell:platformHeight+`
  float wash=smoothstep(1.16,2.04,h);
  float lip=smoothstep(1.94,2.02,h)*(1.-smoothstep(2.16,2.21,h));
  vec3 steel=mix(vec3(.34,.31,.29),vec3(.78,.74,.68),wash);
  outgoingLight=mix(outgoingLight,steel,.82)+vec3(.26,.27,.28)*lip;`,
 rinkaiBand:platformHeight+`
  vec3 paint=mix(vec3(.145,.28,.57),vec3(.119,.38,1.08),step(1.,h));
  outgoingLight=mix(outgoingLight,paint,.94);`,
 rinkaiBarrier:platformHeight+`
  vec3 enamel=mix(vec3(.69,.64,.54),vec3(.89,.85,.81),smoothstep(.08,1.32,h));
  outgoingLight=mix(outgoingLight,enamel,.86);`,
 rinkaiTile:platformFloor,
 rinkaiAccent:platformFloor,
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
const platformMarkings=new Map()
function tileMaterial(key,id){
 const m=world.mats[id]
 if(/^-3_-[34]~?$/.test(key)&&['safetyYellow','u11Studs'].includes(m.name)){
  if(!platformMarkings.has(id)){
   const surface=material(m)
   surface.polygonOffset=true
   surface.polygonOffsetFactor=m.name==='u11Studs'?-1.2:-1
   surface.polygonOffsetUnits=m.name==='u11Studs'?-10:-8
   platformMarkings.set(id,surface)
  }
  return platformMarkings.get(id)
 }
 return materials[id]??=material(m)
}
let busy=0
async function load(key){
 busy++
 tiles.set(key,null)
 try{
  const buf=await read(key),view=new DataView(buf),bytes=new Uint8Array(buf),group=new T.Group()
  const addMesh=(id,g)=>{
   const mat=tileMaterial(key,id)
   if(key==='promenade'){
    const trees=world.station.trees[world.mats[id].variant]
    const rows=new Map()
    for(const t of trees){
     const row=Math.floor(t[12]/64)+','+Math.floor(t[14]/64)
     if(!rows.has(row))rows.set(row,[])
     rows.get(row).push(t)
    }
    for(const row of rows.values()){
     const mesh=new T.InstancedMesh(g,mat,row.length)
     row.forEach((t,j)=>mesh.setMatrixAt(j,new T.Matrix4().fromArray(t)))
     group.add(mesh)
    }
   }else group.add(new T.Mesh(g,mat))
  }
  if(view.getUint32(0,true)===0x32545342){
   const chunks=view.getUint32(4,true)
   let off=8
   const unpackSplit=(n,out,base,scale)=>{
    let p=0
    for(let k=0;k<n;k++){p=(p+bytes[off+k]+(bytes[off+n+k]<<8))&0xffff;out[k]=base+p*scale}
    off+=n*2
   }
   for(let c=0;c<chunks;c++){
    const id=view.getUint32(off,true),vc=view.getUint32(off+4,true),ic=view.getUint32(off+8,true),flags=view.getUint32(off+12,true)
    off+=16
    const pos=new Float32Array(vc*3)
    if(flags&1){
     const x0=view.getFloat32(off,true),y0=view.getFloat32(off+4,true),z0=view.getFloat32(off+8,true)
     const sx=view.getFloat32(off+12,true)/65535,sy=view.getFloat32(off+16,true)/65535,sz=view.getFloat32(off+20,true)/65535
     off+=24
     const xs=new Float32Array(vc),ys=new Float32Array(vc),zs=new Float32Array(vc)
     unpackSplit(vc,xs,x0,sx);unpackSplit(vc,ys,y0,sy);unpackSplit(vc,zs,z0,sz)
     for(let k=0;k<vc;k++){pos[k*3]=xs[k];pos[k*3+1]=ys[k];pos[k*3+2]=zs[k]}
    }else{
     for(let a=0;a<3;a++){for(let k=0;k<vc;k++)pos[k*3+a]=view.getFloat32(off+k*4,true);off+=vc*4}
    }
    const norm=new Int8Array(vc*3)
    for(let a=0;a<3;a++){for(let k=0;k<vc;k++)norm[k*3+a]=view.getInt8(off+k);off+=vc}
    const uv=new Float32Array(vc*2)
    if(flags&2){
     const u0=view.getFloat32(off,true),v0=view.getFloat32(off+4,true)
     const su=view.getFloat32(off+8,true)/65535,sv=view.getFloat32(off+12,true)/65535
     off+=16
     const us=new Float32Array(vc),vs=new Float32Array(vc)
     unpackSplit(vc,us,u0,su);unpackSplit(vc,vs,v0,sv)
     for(let k=0;k<vc;k++){uv[k*2]=us[k];uv[k*2+1]=vs[k]}
    }else{
     for(let a=0;a<2;a++){for(let k=0;k<vc;k++)uv[k*2+a]=view.getFloat32(off+k*4,true);off+=vc*4}
    }
    const idx=new Uint16Array(ic)
    let pi=0
    for(let k=0;k<ic;k++){pi=(pi+bytes[off+k]+(bytes[off+ic+k]<<8))&0xffff;idx[k]=pi}
    off+=ic*2
    const g=new T.BufferGeometry()
    g.setAttribute('position',new T.BufferAttribute(pos,3))
    g.setAttribute('normal',new T.BufferAttribute(norm,3,true))
    g.setAttribute('uv',new T.BufferAttribute(uv,2))
    g.setIndex(new T.BufferAttribute(idx,1))
    addMesh(id,g)
   }
  }else{
   const data=new Uint32Array(buf)
   for(let i=0;i<data.length;){
    const id=data[i++],v=data[i++],n=data[i++]
    const inter=new T.InterleavedBuffer(new Float32Array(buf,i*4,v*8),8)
    i+=v*8
    const g=new T.BufferGeometry()
    for(const [attr,size,offset] of [['position',3,0],['normal',3,3],['uv',2,6]])
     g.setAttribute(attr,new T.InterleavedBufferAttribute(inter,size,offset))
    g.setIndex(new T.BufferAttribute(new Uint32Array(buf,i*4,n),1));i+=n
    addMesh(id,g)
   }
  }
  if(vacant)park(group)
  dirty=true;scene.add(group);tiles.set(key,group)
 }catch(e){fail(e)}finally{busy--;if(world)stream()}
}
const distance=key=>{
 if(key==='base')return -1
 if(key==='promenade')return Math.min(
  Math.hypot(Math.max(0,Math.abs(x)-43),Math.max(0,-520-z,z+275)),
  Math.hypot(Math.max(0,-545-x,x+36),Math.max(0,-430-z,z+339)))
 const [a,b]=key.replace('~','').split('_').map(Number)
 return Math.hypot(x-64*a-32,z-64*b-32)
}
function stream(){
 const radius=k=>k==='promenade'?(mobile?90:160):k.endsWith("~")?(mobile?76:100):(mobile?(fly?245:185):(fly?365:260))
 const nearby=world.tiles.filter(k=>distance(k)<radius(k)).sort((a,b)=>distance(a)-distance(b))
 for(const [key,g] of tiles)if(g&&distance(key)>radius(key)+28){
  dirty=true;scene.remove(g);for(const mesh of g.children){mesh.geometry.dispose();if(mesh.isInstancedMesh)mesh.dispose()}
  tiles.delete(key)
 }
 for(const key of nearby)if(busy<12&&!tiles.has(key))load(key)
 const trees=tiles.get('promenade')
 if(trees)trees.visible=y>=-1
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
 if(!error)status.textContent=busy?t('Loading nearby halls…'):''
}
let drawStation,escalators
const b1Ramps=[]
let u11
// The lots are emptied for the event. Cars are merged into the tiles, so hide triangles by footprint.
let vacant=false,cars=[],lotShade
function park(group){
 for(const {geometry:g} of group.children){
  if(!g.userData.full){
   g.computeBoundingBox()
   const {min,max}=g.boundingBox
   const near=cars.filter(c=>c.x>min.x-3&&c.x<max.x+3&&c.z>min.z-3&&c.z<max.z+3)
   const pos=g.attributes.position,full=g.index,kept=[]
   if(near.length)for(let i=0;i<full.count;i+=3){
    const ids=[0,1,2].map(k=>full.getX(i+k)),mean=f=>ids.reduce((n,id)=>n+f(id),0)/3
    const a=mean(id=>pos.getX(id)),b=mean(id=>pos.getZ(id)),h=mean(id=>pos.getY(id)),paint=h<.115&&ids.every(id=>Math.abs(pos.getY(id)-h)<.002)
    if(paint||h>2.2||!near.some(c=>Math.abs((a-c.x)*c.u+(b-c.z)*c.v)<c.l&&Math.abs((b-c.z)*c.u-(a-c.x)*c.v)<c.w))kept.push(...ids)
   }
   g.userData={full,empty:near.length&&kept.length<full.count?new T.BufferAttribute(new Uint32Array(kept),1):full}
  }
  g.setIndex(vacant?g.userData.empty:g.userData.full)
 }
}
// Their shadows are baked into the ground's shade map.
function clearShadows(on){
 const {tex,uv:[a,,,d,x,y]}=lotShade,image=tex.userData.full??=tex.image
 if(!tex.userData.empty){
  const canvas=document.createElement('canvas'),w=canvas.width=image.width,h=canvas.height=image.height,c=canvas.getContext('2d')
  c.drawImage(image,0,0)
  c.fillStyle='#fff'
  for(const car of cars)for(let k=-.2;k<=1.2;k+=.2){
   c.beginPath()
   for(const [i,j] of [[1,1],[1,-1],[-1,-1],[-1,1]]){
    const f=i*(car.l+.3),s=j*(car.w+.3)
    c.lineTo((a*(car.x+car.u*f-car.v*s-1.45*k)+x)*w,(d*(car.z+car.v*f+car.u*s-1.9*k)+y)*h)
   }
   c.fill()
  }
  tex.userData.empty=canvas
 }
 tex.image=on?tex.userData.empty:image
 tex.needsUpdate=dirty=true;lotShade.vacant=on
}
function clearLots(on){
 if(lotShade?.tex.image&&!!lotShade.vacant!==on)clearShadows(on)
 if(vacant===on)return
 vacant=on;dirty=true
 for(const group of tiles.values())if(group)park(group)
}
const grid=new Map(),cell=v=>Math.floor(v/8)
function index(){
 const lots=world.areas.filter(([name])=>name.endsWith('Parking'))
 for(const s of world.solids){
  const [lo,hi,,,p]=s
  if(p.length!==8||Math.abs(hi-lo-1.37)>.03)continue
  const x=(p[0]+p[4])/2,z=(p[1]+p[5])/2
  if(!lots.some(([,,q])=>contains(q,x,z)))continue
  const a=Math.hypot(p[2]-p[0],p[3]-p[1])/2,b=Math.hypot(p[4]-p[2],p[5]-p[3])/2
  cars.push({x,z,u:(p[2]-p[0])/a/2,v:(p[3]-p[1])/a/2,l:a+.2,w:b+.2});s[5]=true
 }
 for(const s of world.solids){
  if(s[3].length && s[3][1]< -530 && s[0]< -7 && s[1]===0)b1Ramps.push(s)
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
function ground(a,b,blocking,yLevel=y,venueOnly=false,radius=.12){
 if(blocking&&!venueOnly&&eventMode?.blocked(a,b,yLevel))return true
 let best=-1000
 for(const [lo,hi,depth,r,p,car] of grid.get(cell(a)+','+cell(b))||[]){
  if(car&&vacant)continue
  let top=hi
  if(r.length){
   const dx=r[2]-r[0],dz=r[3]-r[1]
   top=r[4]+(r[5]-r[4])*clamp(((a-r[0])*dx+(b-r[1])*dz)/(dx*dx+dz*dz),0,1)
  }
  if(blocking){
   if(top>yLevel+.5&&(depth?top-depth:lo)<yLevel+1.7&&touches(p,a,b,.34))return true
  }else if(top>best&&top<=yLevel+.51&&touches(p,a,b,radius))best=top
 }
 return blocking?false:best
}
function stationFlaps({size,hinge,faces,edge,pairs}){
 const panel=new T.BoxGeometry(...size),blue=material(edge)
 const surfaces=faces.map(face=>[blue,blue,blue,blue,material(face),blue])
 const gates=pairs.map(([cx,cy,cz,side])=>{
  const pair=new T.Group()
  pair.position.set(cx,cy,cz)
  pair.rotation.y=side>0?0:Math.PI
  for(const direction of [-1,1]){
   const pivot=new T.Group(),leaf=new T.Mesh(panel,surfaces[direction<0?0:1])
   pivot.position.x=direction*hinge
   leaf.position.x=-direction*size[0]/2
   pivot.add(leaf)
   pair.add(pivot)
  }
  scene.add(pair)
  return pair
 })
 return ()=>{
  for(const pair of gates){
   const p=pair.position
   const t=Math.abs(y+1.58-p.y)<1.8?clamp(Math.min((1.58-Math.abs(z-p.z))/.8,(.57-Math.abs(x-p.x))/.23),0,1):0
   const angle=t*t*(3-2*t)*Math.PI/2
   pair.children[0].rotation.y=angle
   pair.children[1].rotation.y=-angle
  }
 }
}
function liftAssembly(parts){
 const group=new T.Group()
 for(const part of parts){
  const mesh=new T.Mesh(new T.BoxGeometry(...part.size),material(part))
  mesh.applyMatrix4(new T.Matrix4().fromArray(part.matrix))
  group.add(mesh)
 }
 scene.add(group)
 return group
}
function syncLift(lift){
 const {height,stops,car,barriers,cabin,doors}=lift
 cabin.position.y=height-stops[0]
 world.solids[car][0]=height-.25
 world.solids[car][1]=height+.02
 for(const [i,index] of barriers.entries()){
  const closed=height!==stops[i]||lift.moving
  doors[i].visible=closed
  world.solids[index][0]=closed?stops[i]:-60
  world.solids[index][1]=closed?stops[i]+(lift.doorHeight??2.13):-59
 }
 dirty=true
}
function updateLifts(dt){
 let riding=false
 for(const lift of world.lifts){
  const [a,b]=lift.center
  const inside=!fly&&Math.max(Math.abs(x-a),Math.abs(z-b))<lift.half*.8&&Math.abs(y-lift.height)<.6
  if(!inside){lift.dwell=0;lift.arrived=false}
  if(!lift.moving){
   if(fly||Math.hypot(x-a,z-b)>lift.half+3.5)continue
   const landing=lift.stops.findIndex(v=>Math.abs(v-y)<1)
   if(inside&&!lift.arrived){
    lift.dwell+=dt
    if(lift.dwell<1)continue
    lift.target=1-lift.target
   }else if(!inside&&landing>=0&&landing!==lift.target)lift.target=landing
   else continue
   lift.moving=true
  }
  const destination=lift.stops[lift.target]
  lift.height+=clamp(destination-lift.height,-6*dt,6*dt)
  if(Math.abs(lift.height-destination)<.0001){
   lift.height=destination
   lift.moving=false
   lift.arrived=inside
   lift.dwell=0
  }
  syncLift(lift)
  if(inside){y=lift.height+.02;vy=0;riding=true}
 }
 return riding
}
function toggle(f){
 input.reset()
 $('up').hidden=$('down').hidden=!f
 fly=f;vy=0;mode.classList.toggle('fly',fly);mode.querySelector('span').textContent=t(fly?'Fly':'Walk')}
// Fixed cameras have their own lens and cannot move, only turn.
let fixed=false
function zoom(lens){
 fixed=!!lens;camera.fov=lens||66;camera.updateProjectionMatrix()
 document.body.classList.toggle('cctv',fixed)
}
function jump(){
 const stop=place.value==='c109'?eventStop:world.stops[place.selectedIndex]
 ;[,x,y,z,yaw,pitch]=stop
 if(place.value==="Entrance Plaza")pitch=.38
 dirty=true;toggle(stop[6]);zoom(stop[7]);keys.clear();place.blur();stream();map()
}
function move(dt){
 const k=name=>+keys.has(name)
 yaw+=(k('ArrowLeft')-k('ArrowRight'))*dt*1.8
 pitch=clamp(pitch+(k('ArrowUp')-k('ArrowDown'))*dt*1.2,-1.5,1.5)
 const f=input.forward+k('KeyW')-k('KeyS'),s=input.strafe+k('KeyD')-k('KeyA'),run=input.fast||k('ShiftLeft')||k('ShiftRight')
 const d=fixed?0:dt*(fly?(run?85:23):eventMode.walkSpeed(x,y,z,run?16:5.5))/Math.max(1,Math.hypot(f,s)),h=fly?Math.cos(pitch):1
 const dx=(s*Math.cos(yaw)-h*f*Math.sin(yaw))*d,dz=(-s*Math.sin(yaw)-h*f*Math.cos(yaw))*d
 const riding=updateLifts(dt)
 if(fly){x+=dx;z+=dz;y+=(input.lift+k('KeyE')-k('KeyQ')+f*Math.sin(pitch))*d}
 else if(!riding){
  const belt=u11.velocity(x,y,z)||escalators.velocity(x,y,z)
  const radius=belt ? .001 : .12
  if(belt){
   const a=x+belt[0]*dt,b=z+belt[1]*dt
   const floor=ground(a,b,false,y,false,radius)
   if(Math.abs(floor-y)<.2&&!ground(a,b,true)){x=a;z=b;y=floor}
  }
  const n=Math.max(1,Math.ceil(d/.14))
  if(f||s)for(let i=0;i<n;i++){
   if(!ground(x+dx/n,z,true))x+=dx/n
   if(!ground(x,z+dz/n,true))z+=dz/n
   y=Math.max(y,ground(x,z,false,y,false,radius))
  }
  vy-=19*dt
  const floor=ground(x,z,false,y,false,radius)
  y=Math.max(floor,y+vy*dt)
  if(y===floor)vy=0
  if(y< -18)jump()
 }
 camera.position.set(x,y+1.58,z);camera.rotation.set(pitch,yaw,0,'YXZ')
}
function map(){
 ctx.clearRect(0,0,360,360)
 if(!fly&&drawU11(ctx,x,y,z,yaw))return
 // TFT and the underground station use different levels from the exhibition halls.
 const inTFT=x>=-255&&x<=-134&&z>=-338&&z<=-221
 const onPlatform=x>=-204.8&&x<=-149.4&&z>=-178.9&&z<=-171.4&&y>=11
 const level=onPlatform?'3F':y< -4&&z< -530?'B1':inTFT&&y>30?'9F':inTFT&&y>=11?'3F':y<4?'1F':y<12?'2F':'4F'
 if(!fly&&drawStation(ctx,x,z,yaw,level))return
 ctx.save();ctx.translate(180,180)
 ctx.strokeStyle='#78a9ffcc';ctx.lineWidth=2;ctx.fillStyle='#4589ff33'
 function polygon(p){
  ctx.beginPath()
  for(let i=0;i<p.length;i+=2)ctx.lineTo(p[i]-x,p[i+1]-z)
  ctx.closePath();ctx.fill();ctx.stroke()
 }
 for(const [,floor,p] of world.areas){
  if(fly||floor===level)polygon(p)
 }
 ctx.rotate(-yaw);ctx.fillStyle='#ffffff';ctx.fill(new Path2D('M0 -18 L12 12 L0 7 L-12 12Z'));ctx.restore()
 ctx.fillStyle='#fff';const size=mobile?Math.round(3600/($('map').clientWidth||112)):22
 ctx.font='600 '+size+'px system-ui, -apple-system, Arial, sans-serif'
 compass(ctx,329,31,size)
 ctx.fillText(Math.round(y)+' m',16,342)
 $('map').setAttribute('aria-label',t('Venue floor map'))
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
 renderer.toneMapping=T.ACESFilmicToneMapping
 renderer.toneMappingExposure=Math.pow(2,-.35)
 scene.fog=new T.Fog(0xb8cce6,700,3500)
 const sun=new T.DirectionalLight(new T.Color().setRGB(1,.95,.88,T.SRGBColorSpace),2.4)
 sun.position.set(.50,.56,.66)
 scene.add(sun)
 world=JSON.parse(new TextDecoder().decode(await read('world')))
 const [sky,probe]=await Promise.all([world.env.sky,world.env.probe].map(file=>loader.loadAsync('data/'+file)))
 for(const tex of [sky,probe]){
  tex.colorSpace=T.SRGBColorSpace
  tex.mapping=T.EquirectangularReflectionMapping
 }
 // WebGPU centres -Z at u=.75, Three.js at u=.25.
 scene.backgroundRotation.y=scene.environmentRotation.y=Math.PI
 scene.background=sky
 const pmrem=new T.PMREMGenerator(renderer)
 scene.environment=pmrem.fromEquirectangular(probe).texture
 scene.environmentIntensity=.85
 pmrem.dispose()
 probe.dispose()
 index()
 const stationRamps=world.solids.filter(([, , ,r])=>r[6]>0&&r[0]>=-164&&r[0]<=-140&&r[1]>-200&&r[1]<-149)
 u11=stationEscalators(scene,stationRamps,true)
 const syncFlaps=stationFlaps(world.station.flaps)
 drawStation=stationMap(world,b1Ramps)
 escalators=stationEscalators(scene,b1Ramps)
 for(const lift of world.lifts){
  lift.cabin=liftAssembly(lift.cabin)
  lift.doors=lift.doors.map(liftAssembly)
  lift.height=lift.stops[0]
  lift.target=0
  lift.dwell=0
  syncLift(lift)
 }
 for(const [label] of world.stops)place.add(new Option(t(label),label))
 place.value='Entrance Plaza';place.onchange=jump;$('reset').onclick=jump;mode.onclick=()=>{toggle(!fly);zoom()}
 eventMode=festival(scene,world,(a,h,c,angle,tilt,label,view)=>{
  place.querySelector('[value="c109"]')?.remove()
  if(a===undefined){place.value='Entrance Plaza';jump();return}
  eventStop=[typeof label==='function'?label:()=>t(label),a,h,c,angle,tilt,!!view,view]
  place.add(new Option(eventStop[0](),'c109'))
  place.value='c109';jump()
 },(a,c,h)=>ground(a,c,true,h,true),(a,c,h=0)=>Math.abs(ground(a,c,false,h,true)-h)<.25)
 jump()
 onLanguage(()=>{
  for(const option of place.options)option.text=option.value==='c109'?eventStop[0]():t(option.value)
  mode.querySelector('span').textContent=t(fly?'Fly':'Walk')
 })
 onkeydown=e=>{
  if($('event').open||e.target===place||e.metaKey||e.ctrlKey)return
  if(!e.repeat&&e.code==='KeyF')mode.onclick()
  if(!e.repeat&&e.code==='KeyR')jump()
  keys.add(e.code)
 }
 onkeyup=e=>keys.delete(e.code)
 let last=performance.now(),tick=0,lastRender=0,previous=""
 function frame(now){
  if($('event').open){last=now;keys.clear();requestAnimationFrame(frame);return}
  const dt=Math.min(.08,(now-last)/1000)
  move(dt);last=now
  syncFlaps()
  clearLots(eventMode.running())
  if(eventMode.frame(now,x,y,z))dirty=true
  if(escalators.update(dt,x,y,z,camera))dirty=true
  if(u11.update(dt,x,y,z,camera))dirty=true
  if(now>tick){stream();map();tick=now+140}
  const state=[x,y,z,yaw,pitch].join()
  if((dirty||state!==previous)&&(!busy||now-lastRender>400)){renderer.render(scene,camera);previous=state;dirty=false;lastRender=now}
  requestAnimationFrame(frame)
 }
 requestAnimationFrame(frame)
}
start().catch(fail)
