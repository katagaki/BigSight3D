import fs from 'node:fs'
import {gzipSync} from 'node:zlib'
const world=JSON.parse(fs.readFileSync('raw/world.json')), tiles=new Map()
function save(name,b){
 const bytes=gzipSync(b,{level:6})
 if(bytes.length>25*1024**2) throw Error(name+' exceeds Workers limit')
 fs.writeFileSync('public/data/'+name+'.bin',bytes)
}
let total=0
for(let m=0;m<world.mats.length;m++){
 const buf=fs.readFileSync('raw/'+m),n=buf.readUInt32LE(0)
 const a=new Float32Array(buf.buffer,buf.byteOffset+4,n*8)
 const idx=new Uint32Array(buf.buffer,buf.byteOffset+4+n*32,(buf.length-4-n*32)/4)
 total+=idx.length/3
 const groups=new Map()
 const detail=world.mats[m].name!=='rinkaiLetter'
 for(let i=0;i<idx.length;i+=3){
  const p=idx[i]*3,q=idx[i+1]*3,r=idx[i+2]*3
  const x=a[p],z=a[p+2]
  let key=Math.max(Math.abs(x-a[q]),Math.abs(x-a[r]),Math.abs(z-a[q+2]),Math.abs(z-a[r+2]))>48?'base':Math.floor(x/64)+'_'+Math.floor(z/64)
  // Defer fine surface detail and fittings until the visitor is nearby.
  const u=a[q]-x,v=a[q+1]-a[p+1],w=a[q+2]-z
  const l=a[r]-x,h=a[r+1]-a[p+1],d=a[r+2]-z
  if(detail && key!=='base' && (v*d-w*h)**2+(w*l-u*d)**2+(u*h-v*l)**2<0.36)
   key+='~'
  if(world.mats[m].name==="promenadeTree")key="promenade"
  if(!groups.has(key))groups.set(key,[])
  groups.get(key).push(idx[i],idx[i+1],idx[i+2])
 }
 for(const [key,ids] of groups){
  if(!tiles.has(key))tiles.set(key,[])
  const map=new Map(),indices=Uint32Array.from(ids,i=>{
   if(!map.has(i))map.set(i,map.size)
   return map.get(i)
  })
  const verts=new Float32Array(map.size*8)
  for(const [i,j] of map){
   for(let k=0;k<3;k++){
    verts[j*8+k]=a[i*3+k]
    verts[j*8+k+3]=a[n*3+i*3+k]
   }
   verts[j*8+6]=a[n*6+i*2]
   verts[j*8+7]=a[n*6+i*2+1]
  }
  tiles.get(key).push(Buffer.from(new Uint32Array([m,map.size,indices.length]).buffer),Buffer.from(verts.buffer),Buffer.from(indices.buffer))
 }
}
for(const [key,pieces] of tiles)save(key,Buffer.concat(pieces))
world.tiles=[...tiles.keys()]
save('world',JSON.stringify(world))
console.log(total,'triangles',tiles.size,'tiles',world.stops.length,'locations')
