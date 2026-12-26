const smooth=(a,b,x)=>{
 const u=Math.max(0,Math.min(1,(x-a)/(b-a)))
 return u*u*(3-2*u)
}

export function daylight(minute,winter,day){
 const rise=winter?410:300,set=winter?(day===1?996:997):1111
 const above=Math.min(minute-rise,set-minute)
 const light=smooth(-42,97,above),warm=smooth(-39,3,above)*(1-smooth(3,97,above))
 const morning=minute<(rise+set)/2
 const bearing=((winter?(morning?118.4:241.7):(morning?71.8:287.9))+33.7)*Math.PI/180
 return [light,warm,Math.sin(bearing),-Math.cos(bearing)]
}
