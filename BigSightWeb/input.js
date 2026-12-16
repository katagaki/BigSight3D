// Each gesture owns a pointer so steering, looking and altitude can be combined.
export function controls(view,look,keys){
 const $=id=>document.getElementById(id)
 const stick=$('stick'),knob=$('knob'),fast=$('fast')
 const input={forward:0,strafe:0,lift:0,fast:false}
 const active=new Map()
 function bind(el,update,stop){
  el.onpointerdown=e=>{
   if(e.button!==0||active.has(el))return
   $('place').blur()
   active.set(el,e.pointerId)
   el.setPointerCapture(e.pointerId)
   update(e,true)
  }
  el.onpointermove=e=>{if(active.get(el)===e.pointerId)update(e,false)}
  el.onlostpointercapture=el.onpointercancel=el.onpointerup=e=>{
   if(active.get(el)!==e.pointerId)return
   active.delete(el)
   stop()
  }
 }
 let lastX,lastY
 bind(view,(e,start)=>{
  if(!start)look(e.clientX-lastX,e.clientY-lastY)
  lastX=e.clientX;lastY=e.clientY
 },()=>{})
 function center(){
  input.forward=input.strafe=0
  knob.style.transform=''
 }
 bind(stick,e=>{
  const b=stick.getBoundingClientRect(),r=b.width*.30
  const dx=e.clientX-b.left-b.width/2,dy=e.clientY-b.top-b.height/2
  const length=Math.hypot(dx,dy)
  if(length<4)return center()
  const amount=Math.min(1,(length-4)/(r-4))/length
  input.forward=-dy*amount;input.strafe=dx*amount
  knob.style.transform='translate('+input.strafe*r+'px,'+(-input.forward*r)+'px)'
 },center)
 function lift(){input.lift=Number(active.has($('up')))-Number(active.has($('down')))}
 for(const id of ['up','down'])bind($(id),lift,lift)
 function speed(on){input.fast=on;fast.setAttribute('aria-pressed',String(on))}
 fast.onclick=()=>speed(!input.fast)
 input.reset=()=>{
  for(const [el,id] of active)if(el.hasPointerCapture(id))el.releasePointerCapture(id)
  active.clear();center();lift();speed(false);keys.clear()
 }
 window.addEventListener('blur',input.reset)
 document.addEventListener('visibilitychange',input.reset)
 window.addEventListener('orientationchange',input.reset)
 window.addEventListener('resize',input.reset)
 return input
}
