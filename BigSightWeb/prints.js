import * as T from 'three'

export function printShop(){
 const texture=new T.TextureLoader().load('prints.png')
 texture.colorSpace=T.SRGBColorSpace
 texture.anisotropy=4
 const paper=new T.MeshBasicMaterial({map:texture})
 const tiles=Array.from({length:24},(_,id)=>{
  const plane=new T.PlaneGeometry(1,4/3)
  const {uv}=plane.attributes
  for(let i=0;i<uv.count;i++){
   const x=(id%8+.012+.976*uv.getX(i))/8
   const y=(2-Math.floor(id/8)+.009+.982*uv.getY(i))/3
   uv.setXY(i,x,y)
  }
  return {plane,items:[]}
 })
 const pose=new T.Object3D()
 function put(id,x,y,z,w,yaw,flat=false){
  pose.position.set(x,y,z)
  pose.rotation.set(flat?-Math.PI/2:0,yaw,0,'YXZ')
  pose.scale.set(w,w,1)
  pose.updateMatrix()
  tiles[id].items.push(pose.matrix.clone())
 }
 function finish(group){
  for(const {plane,items} of tiles){
   if(!items.length)continue
   const mesh=new T.InstancedMesh(plane,paper,items.length)
   items.forEach((p,i)=>mesh.setMatrixAt(i,p))
   group.add(mesh)
   items.length=0
  }
 }
 return {put,finish}
}
