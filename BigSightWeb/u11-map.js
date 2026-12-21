export function drawU11(ctx,x,y,z,yaw){
 if(x< -211||x> -127||z< -183.2||z> -165.8||y<4)return false
 const upper=y>=11
 const scale=upper?5.65:4.05
 const X=a=>180+(a+(upper?179.3:169))*scale
 const Z=b=>175+(b+175.15)*scale
 const white='#fff',mint='#64e0cb',yellow='#ffcc54'
 function box(a,b,c,d,color){
  ctx.fillStyle=color
  ctx.fillRect(X(a),Z(b),(c-a)*scale,(d-b)*scale)
 }
 function label(text,a,b,color=white){
  ctx.fillStyle=color
  ctx.fillText(text,a,b)
 }
 ctx.save()
 ctx.textAlign='center'
 ctx.font='600 28px system-ui'
 label(upper?'U11   3F   Platform':'U11   2F   Ticket gates',180,35)
 if(upper){
  box(-207,-178.9,-151.6,-171.4,'#24547b')
  label('1   Toyosu  →',180,100)
  label('←  Shimbashi   2',180,263)
  for(const b of [-178.9,-171.8])box(-207,b,-151.6,b+.4,yellow)
 }else{
  box(-211,-183.2,-127.1,-165.8,'#24547b')
  box(-137.2,-179.4,-136.4,-170.9,white)
  box(-194.4,-183.2,-163.48,-179.25,'#537594')
  label('WC',X(-179),109)
  label('↑  1A / 1B',285,94)
  label('↓  2A / 2B',285,265)
 }
 box(-184.5,-176.45,-181.9,-173.85,mint)
 box(-175.12,-176.62,-163,-173.68,yellow)
 box(upper?-202.8:-199.9,upper?-176.65:-173.45,upper?-190.7:-194.5,upper?-173.65:-170.65,white)
 ctx.font='600 25px system-ui'
 label('Stairs',50,320)
 label('Lift',135,320,mint)
 label('Escalators',261,320,yellow)
 ctx.translate(X(x),Z(z))
 ctx.rotate(-yaw)
 ctx.fillStyle=white
 ctx.strokeStyle='#11263c'
 ctx.lineWidth=2
 const pointer=new Path2D('M0 -16 L11 11 L0 6 L-11 11Z')
 ctx.fill(pointer)
 ctx.stroke(pointer)
 ctx.restore()
 ctx.canvas.setAttribute('aria-label',upper?'3F U11 platform map':'2F U11 ticket gate map')
 return true
}
