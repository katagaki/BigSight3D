import * as T from 'three'

export const daylightUniform={value:new T.Vector4(1,0,0,0)}

export function eventLighting(scene,sun,sky){
 const lamp=new T.AmbientLight(0xd3e1ff,0)
 const clock=daylightUniform.value
 const background=new T.Mesh(new T.SphereGeometry(1,48,24),new T.ShaderMaterial({
  uniforms:{skyMap:{value:sky},clock:daylightUniform},side:T.BackSide,depthWrite:false,depthTest:false,
  vertexShader:`
   varying vec3 ray;
   void main(){
    ray=position;
    gl_Position=(projectionMatrix*vec4(mat3(viewMatrix)*position,1.)).xyww;
   }`,
  fragmentShader:`
   #include <common>
   uniform sampler2D skyMap;
   uniform vec4 clock;
   varying vec3 ray;
   void main(){
    vec3 d=normalize(ray);
    vec3 base=texture2D(skyMap,equirectUv(vec3(-d.x,d.y,-d.z))).rgb;
    float rim=exp(-4.6*abs(d.y)),toward=max(0.,dot(d.xz,clock.zw));
    float dusk=clock.y*rim*(.21+.79*pow(toward,4.));
    vec3 tint=mix(vec3(.018,.034,.085),vec3(1.),clock.x);
    vec3 color=base*tint+vec3(.8,.28,.082)*dusk*(.46+.54*base.r);
    gl_FragColor=vec4(color,1.);
    #include <tonemapping_fragment>
    #include <colorspace_fragment>
   }`
 }))
 background.frustumCulled=false
 background.renderOrder=-1000000
 background.visible=false
 scene.add(lamp,background)
 const direct=sun.color.clone(),haze=scene.fog.color.clone(),blue=new T.Color(0x2e456f),gold=new T.Color(0xffbc82)
 const normal=[1,0,0,0]
 return (phase=normal)=>{
  const [light,warm]=phase
  if(clock.x===light&&clock.y===warm&&clock.z===phase[2])return
  clock.fromArray(phase)
  background.visible=light<1
  scene.background=background.visible?null:sky
  sun.color.copy(direct).lerp(gold,warm*.85)
  sun.intensity=2.4*(.045+.955*light)
  lamp.intensity=.38*(1-light)
  scene.environmentIntensity=.85*(.26+.74*light)
  scene.fog.color.copy(blue).lerp(haze,light).lerp(gold,warm*.27)
 }
}
