export function noise(i){
 const v=Math.sin(i*73.47+4.135)*43758.545
 return v-Math.floor(v)
}

// How laden shoppers are: nobody carries purchases before the halls open.
export const haul=minute=>Math.min(1,Math.max(0,(minute-645)/135))

export function outfit(seed,winter,load=1){
 const r=k=>noise(seed*37+k)
 const padding=winter?.045+.075*r(23):0
 const width=(.84+.3*r(8))*(1+padding)
 const backpack=r(12)<.72?.72+.58*r(24):0
 function shopping(k){
  const size=.72+.62*r(k),wide=r(k+1)<.34
  return {size,span:wide?1.7+.42*r(k+2):size,wide}
 }
 const right=r(17)<.48*load?shopping(25):null
 const left=r(28)<(right?.36:.17)*load?shopping(29):null
 const radius=.25*width+.12*padding
 return {width,padding,backpack,left,right,radius}
}

export function reach(gear,angle,dx,dz){
 const side=Math.cos(angle)*dx-Math.sin(angle)*dz
 const front=Math.sin(angle)*dx+Math.cos(angle)*dz
 const bag=side>0?gear.right:gear.left
 const body=gear.radius
 const carried=bag?(.3+.078*bag.size)*gear.width*Math.abs(side)+.17*bag.span*Math.abs(front):0
 return Math.max(body,carried,gear.backpack?-front*(.215+.12*gear.backpack):0)
}
