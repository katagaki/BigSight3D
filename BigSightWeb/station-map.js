import {t} from './locale.mjs'
const blue='#a6c8ff',mint='#64e0cb',yellow='#ffcc54',ink='#121820'
const arrow=new Path2D('M0 -18 L12 12 L0 7 L-12 12Z')

export function compass(ctx,u,v,size){
 ctx.save()
 ctx.fillStyle='#ddd'
 ctx.textAlign='right'
 ctx.textBaseline='middle'
 ctx.font='600 '+size+'px system-ui, sans-serif'
 ctx.fillText('N',u-21,v)
 ctx.translate(u,v)
 // The site grid is rotated 33.7° relative to projected north.
 ctx.rotate(33.7*Math.PI/180)
 ctx.fill(arrow)
 ctx.restore()
}

export function stationMap(world,ramps){
 const {front,exits,posts,gateZ,wideGate,approach,exitBGuide}=world.station
 const halls=world.areas.filter(([name])=>name==='Kokusai-Tenjijo Station').map(a=>a[2])
 const hall=halls.find(p=>Math.abs(p[5]-front)<.01)
 const island=world.areas.find(([name])=>name==='Rinkai Line Platform')[2]
 const [liftX,liftZ]=world.lifts.find(l=>l.stops[0]<0).center
 const xs=island.filter((_,i)=>i%2===0),start=Math.min(...xs),end=Math.max(...xs)
 const overview=a=>18+324*(a-start)/(end-start)
 const landings=ramps.map(([,,,r])=>{
  const i=r[4]<r[5]?0:2
  return {bottom:r.slice(i,i+2),top:r.slice(2-i,4-i)}
 })
 return function draw(ctx,x,z,yaw,level){
  const b1=level==='B1'
  if(b1){
   if(x<start-2||x>end+2||Math.abs(z-liftZ)>10)return false
  }else if(level!=='1F'||x<35||x>151||z<front-37||z>front+19)return false
  const scale=b1?8:2.8
  const X=a=>180+scale*(a-(b1?x:93))
  const Z=b=>b1?159+scale*(b-liftZ):201+scale*(b-front)
  const size=Math.min(36,Math.max(23,Math.round(3600/(ctx.canvas.clientWidth||112))))
  ctx.save()
  ctx.textBaseline='middle'
  function text(str,u,v,color='#fff',align='left',font=size){
   ctx.textAlign=align
   ctx.fillStyle=color
   ctx.font='600 '+font+'px system-ui, sans-serif'
   ctx.fillText(str,u,v)
  }
  function path(points,color,width,fill){
   ctx.beginPath()
   for(let i=0;i<points.length;i+=2)ctx.lineTo(X(points[i]),Z(points[i+1]))
   if(fill){ctx.closePath();ctx.fillStyle=fill;ctx.fill()}
   ctx.lineWidth=width;ctx.strokeStyle=color;ctx.stroke()
  }
  function pin(u,v,r,color){
   ctx.beginPath();ctx.arc(u,v,r,0,Math.PI*2)
   ctx.fillStyle=color;ctx.fill()
   ctx.strokeStyle=ink;ctx.lineWidth=2;ctx.stroke()
  }
  text('R03   '+level,16,31)
  compass(ctx,329,31,size)
  if(b1){
   text('2   '+t('Shin-kiba')+' →',16,82,blue)
   text('1  ← '+t('Ōsaki'),16,237,mint,'left',Math.min(size,31))
   path(island,'#78a9ff',2,'#29384e')
   for(const [,,,,p] of ramps)path(p,'#c89939',1,'#805d27')
   for(const {bottom:[a,b]} of landings)pin(X(a),Z(b),7,yellow)
   ctx.fillStyle=mint;ctx.fillRect(X(liftX)-10,Z(liftZ)-10,20,20)
   ctx.fillStyle='#42526a';ctx.fillRect(18,300,324,22)
   const left=Math.max(18,overview(x-180/scale)),right=Math.min(342,overview(x+180/scale))
   ctx.strokeStyle='#fff';ctx.lineWidth=3;ctx.strokeRect(left,292,right-left,38)
   for(const {bottom:[a]} of landings)pin(overview(a),311,6,yellow)
   ctx.fillStyle=mint;ctx.fillRect(overview(liftX)-7,304,14,14)
   pin(overview(x),311,7,'#fff')
   const distance=Math.round(Math.abs(x-liftX))
   text(distance<2?t('Lift'):(x>liftX?'← '+t('Lift'):t('Lift')+' →')+'  '+distance+' m',344,237,mint,'right',Math.min(size,27))
  }else{
   for(const p of halls)path(p,'#78a9ff',2,'#29384e')
   path([hall[0],gateZ,posts[0],gateZ],'#99adcb',3)
   path([posts.at(-1),gateZ,hall[2],gateZ],'#99adcb',3)
   ctx.fillStyle='#fff'
   for(const a of posts)ctx.fillRect(X(a)-1,Z(gateZ)-6,2,12)
   path([liftX,liftZ,liftX+2,liftZ,liftX+2,gateZ-2.25,wideGate,gateZ-2.25,wideGate,front-2.7,exitBGuide,front-2.7,exitBGuide,front+6],mint,3)
   for(const {top:[a,b]} of landings)pin(X(a),Z(b),6,yellow)
   ctx.fillStyle=mint;ctx.fillRect(X(liftX)-8,Z(liftZ)-8,16,16)
   ctx.save()
   ctx.beginPath();ctx.rect(0,0,360,247);ctx.clip()
   path(approach,yellow,4)
   ctx.restore()
   for(const [name,a,w] of exits){
    const u=X(name==='B'?exitBGuide:a)
    ctx.fillStyle=yellow;ctx.fillRect(X(a)-w*scale/2,Z(front)-3,w*scale,6)
    ctx.fillRect(u-1,Z(front),2,57)
    ctx.fillRect(u-21,258,42,42)
    text(name,u,280,ink,'center',32)
   }
   text('← '+t('Tokyo Big Sight'),180,330,yellow,'center')
   const mid=(posts[0]+posts.at(-1))/2
   path([liftX,liftZ-4,liftX,front-44],mint,2)
   path([mid,gateZ-4,mid,front-44],'#fff',2)
   text(t('Lift'),X(liftX)-7,76,mint,'right')
   text(t('Gates'),X(mid)+7,76)
  }
  ctx.translate(X(x),Z(z));ctx.rotate(-yaw)
  ctx.strokeStyle=ink;ctx.lineWidth=5;ctx.lineJoin='round';ctx.stroke(arrow)
  ctx.fillStyle='#fff';ctx.fill(arrow)
  ctx.restore()
  ctx.canvas.setAttribute('aria-label',t(b1?'B1 R03 platform map, track 2 to Shin-kiba, track 1 to Ōsaki, lift and platform landings':'1F R03 concourse map, lift, gates, exits C, B for Tokyo Big Sight and A'))
  return true
 }
}
