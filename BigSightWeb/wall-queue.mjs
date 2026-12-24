export function overflow(b,count,floors,free){
 const {x,z,dx,dz}=b
 const hall=floors.find(f=>f.encloses(x,z))
 if(!hall||count<6)return []
 const inside=(a,c)=>floors.some(f=>f.encloses(a,c))
 let best=[]
 for(let k=0;k<=72;k++){
  const shift=Math.ceil(k/2)*(k%2?1:-1)*.8
  const u=x-dz*shift,v=z+dx*shift
  if(!hall.encloses(u,v))continue
  let d=0
  while(d<=19&&hall.encloses(u-dx*d,v-dz*d))d+=.25
  if(d>19)continue
  const a=u-dx*d,c=v-dz*d
  if(inside(a-dx,c-dz))continue
  let clear=true
  for(let t=-3;t<=3;t+=.25){
   if(!free(a-dx*t,c-dz*t)){clear=false;break}
  }
  if(!clear)continue
  for(const sign of [1,-1]){
   const rows=[]
   for(let i=0;i<60&&rows.length*4<count;i++){
    const row=[]
    for(let j=0;j<Math.min(4,count-rows.length*4);j++){
     const depth=2.1+j*.69,along=sign*i*.76
     const px=a-dx*depth-dz*along,pz=c-dz*depth+dx*along
     if(inside(px,pz)||!free(px,pz))break
     row.push({a:px,c:pz,angle:Math.atan2(dz*sign,-dx*sign)})
    }
    if(row.length!==Math.min(4,count-rows.length*4))break
    rows.push(row)
   }
   if(rows.length>best.length){best=rows;best.gate=[a,c]}
   if(best.length*4>=count)return best
  }
 }
 return best.length>=2?best:[]
}
