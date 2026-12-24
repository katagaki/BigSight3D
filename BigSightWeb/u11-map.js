import {t} from './locale.mjs'
export function drawU11(ctx,x,y,z,yaw){
 if(x< -209||x> -127||z< -183.2||z> -165.8||y<4)return false
 const upper=y>=11
 const scale=upper?5.65:5.6
 const X=a=>180+(a+(upper?177.1:156))*scale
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
 label(upper?'U11   3F   '+t('Platform'):'U11   2F   '+t('Ticket gates'),180,35)
 if(upper){
  box(-204.8,-178.9,-149.4,-171.4,'#24547b')
  label('1   '+t('Toyosu')+'  →',180,100)
  label('←  '+t('Shimbashi')+'   2',180,263)
  for(const b of [-178.9,-171.8])box(-204.8,b,-149.4,b+.4,yellow)
 }else{
  box(-184.6,-183.2,-127.1,-165.8,'#24547b')
  box(-137.2,-179.4,-136.4,-170.9,white)
  box(-169.3,-183.2,-149,-179.25,'#537594')
  box(-173.2,-183.2,-169.3,-176.35,'#537594')
  box(-171,-170.55,-166.4,-165.8,'#537594')
  box(-167.5,-177.1,-162.4,-173.2,'#537594')
  label('WC',X(-160),119)
  label('↑  1A / 1B',285,94)
  label('↓  2A / 2B',285,265)
 }
 box(-180.2,-176.45,-177.6,-173.85,mint)
 box(upper?-167.4:-162.4,-176.62,-154.6,-173.68,yellow)
 box(upper?-190.2:-180.4,upper?-176.65:-173.55,upper?-182.9:-173.9,upper?-173.65:-170.65,white)
 ctx.font='600 25px system-ui'
 label(t('Stairs'),50,320)
 label(t('Lift'),135,320,mint)
 label(t('Escalators'),261,320,yellow)
 ctx.translate(X(x),Z(z))
 ctx.rotate(-yaw)
 ctx.fillStyle=white
 ctx.strokeStyle='#11263c'
 ctx.lineWidth=2
 const pointer=new Path2D('M0 -16 L11 11 L0 6 L-11 11Z')
 ctx.fill(pointer)
 ctx.stroke(pointer)
 ctx.restore()
 ctx.canvas.setAttribute('aria-label',t(upper?'3F U11 platform map':'2F U11 ticket gate map'))
 return true
}
