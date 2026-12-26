import {curve} from './hall-density.mjs'
import {trace,ahead,waitingLine} from './waiting-line.mjs'
import {procession,along,direct} from './promenade.mjs'

const F=5.6,roof=15
// Wristbands are handed out beside the cafe on the Event Plaza. The line for them runs back over Yagura Bridge and
// along the south side of the plaza.
const reception=trace([[-150,-347],[-7.9,-347,6],[-7.9,-262,5],[-1.6,-254,3],[-1.6,-140,8],[.6,-90,20],[.6,-11.5,8],[-34,-11.5,8],[-52,1]])
const slope=(x,z)=>z>-233?F:z<-251?0:curve([[-251,0],[-246.2,1.87],[-244.3,1.87],[-239.6,3.73],[-237.7,3.73],[-233,F]],z)
const joining=[[0,385],[.08,420],[.25,450],[.6,480],[.9,515],[.96,540],[1,592]]

// Three lines wait on the roof, from the left at the top of the stairs: circles, West corporate and South corporate.
const stairs=[-34.8,66.4],gate=[-26.6,137.8]
const inward=[[-22.5,80.5,4],[21.2,80.5,4],[31.2,70.5,3],[37.2,65.2,3],[40,61]]
const circles=[
 ...[-19,-22.1,-25.2,-28.3].map(x=>({x,near:85,far:128,path:[stairs,[-34.8,69.5,2],[-31.6,71.5,2],[-31.6,130.4,1.4],[x,130.4,1.4],[x,80.5,3],...inward.slice(1)]})),
 ...[-47,-50.1,-53.2,-56.3,-59.4,-62.5,-69,-72.1,-75.2].map(x=>({x,near:76,far:134,path:[stairs,[-34.8,69.5,2],[-43.6,69.5,3],[-43.6,136,1.4],[x,136,1.4],[x,71.3,3],[-31.7,71.3,3],...inward]}))
]
const corporate=[
 [-47,-50.1,-53.2,-56.3,-59.4,-62.5].map(x=>({x,near:143,far:189,path:[stairs,[-34.8,69.5,2],[-43.6,69.5,3],[-43.6,191.5,1.4],[x,191.5,1.4],[x,138.8,3],[-29,138.8]]})),
 [-69,-72.1,-75.2].map(x=>({x,near:190,far:140,path:[stairs,[-34.8,69.5,2],[-65.8,69.5,3],[-65.8,137.4,1.2],[x,137.4,1.2],[x,197.5,1.5],[-65.8,197.5,1.5],[-65.8,212]]}))
]
const rows=areas=>areas.map(({x:column,near,far,path},k)=>{
 const track=trace(path),out={},length=track.at(-1)[2],seats=[]
 for(let d=0;d<length;d+=.05){
  ahead(track,d,0,out)
  if(Math.abs(out.along-column)<.05&&(out.across-near)*(out.across-far)<=0&&(!seats.length||d>=seats.at(-1)+.75))seats.push(d)
 }
 return {k,ticket:'early',track,length,begin:length,seats,stands:seats.map((_,r)=>seats[0]+r*.64),fences:[]}
})
const lines=[
 {name:'circles',title:'サークル',columns:rows(circles),opens:630,release:584,rate:3.2},
 {name:'westCorporate',title:'西企業',columns:rows(corporate[0]),opens:630,release:626,rate:2.1},
 {name:'southCorporate',title:'南企業',columns:rows(corporate[1]),opens:630,release:626,rate:1.2}
]
const size=lines.map(l=>l.columns.reduce((n,c)=>n+c.seats.length*4,0)),everyone=size.reduce((a,b)=>a+b)
const settling=[[0,484],[.3,497],[.6,515],[.86,540],[.95,575],[1,600]]
const share=participants=>Math.max(.3,Math.min(1,participants/150000))
// The doors are two narrow openings either side of a post.
const passage=trace([[-30,80.5],...inward.slice(1)]),post={}
let door=0
while(ahead(passage,door,0,post),post.along>23.85)door+=.05

export function bands(open,participants=130000,surge=1,player){
 const rate=1.55/surge
 const columns=procession({track:reception,ticket:'early',people:everyone*share(participants),filling:joining,release:480,lead:30})
 return waitingLine({place:direct,heading:Math.atan2,seed:4000000,columns,rates:{early:rate},push:1.12,opens:{early:480},serving:90,seated:0,post:0,level:slope,
  near:(x,z)=>x>-280&&x<170&&z<90&&z>-520,...along(open,slope)},open,player)
}
export const rooftop=lines.map(({name,title,columns,opens,release,rate},i)=>({name,title,make(open,participants=130000,surge=1,player){
 const total=columns.reduce((n,c)=>n+c.seats.length,0),list=[]
 let left=Math.round(total*share(participants)),done=0
 const all=left
 for(const c of columns){
  const n=Math.min(left,c.seats.length)
  if(!n)break
  left-=n
  const from=curve(settling,done/all);done+=n
  list.push({...c,seats:c.seats.slice(0,n),stands:c.stands.slice(0,n),from,to:curve(settling,done/all),stand:578,release,name:c.k?undefined:title+' 列'})
 }
 const split=(d,o)=>{const near=i?0:Math.max(0,1-Math.abs(d-door)/3);return o+(Math.sign(o)*(.8+Math.abs(o)*.4)-o)*near}
 return waitingLine({place:direct,heading:Math.atan2,seed:4100000+i*20000,columns:list,wide:4,rates:{early:rate/surge},push:1.2,opens:{early:opens},serving:90,seated:.8,post:0,staffed:480,level:()=>roof,
  near:(x,z)=>x>-140&&x<90&&z>-20&&z<270,coming:(c,r)=>c.begin-c.seats[r],
  pose:(c,d,o,out)=>ahead(c.track,d,split(d,o),out),
  // The stair head is narrow, so people come out of it close together and then spread out.
  come:(c,s,o,out)=>ahead(c.track,c.begin-s,o*Math.max(.25,Math.min(1,s/9)),out)},open,player)
}}))

// Down the escalators from 4F, through the shutters into West 4, and over the link to South 3.
export const descents=[[41.1,56.1,54.4,42.8],[42.3,57.3,55.6,44],[43.5,58.5,56.8,45.2]].map(([a,b,c,d])=>[[40,61,roof,1.2],[a-1.4,b+1.4,roof,.35],[a,b,roof],[c,d,F,.35],[c+1.6,d-1.6,F,.35],[55.4,40.2,F,.8],[52.5,39.3,F,1.4],[45,40.2,F,1.6],[36.5,45.5,F,1.6],[31.2,54,F,1.6],[29.2,60,F,1.5],[30.5,66,F,1.6]])
export const shutters=[[-26.3,140.3],[-24.88,138.88]].map(([x,z],i)=>[[-29,138.8,roof,1.2],[x-.7,z-.7,roof,.35],[x,z,roof,.35],[x+.7,z+.7,roof,.35],[-20.5-i,144.2-i*1.4,roof,.8],[-13,144.5,roof,1],[-13.4,150,roof,1.1],[-13.4,158,roof,1.5],[-12,166,roof,1.45],[-12,172.7,roof,1.3],[3,173.6,roof,1.1]])
export const crossing=[[-65.8,212,roof,1.3],[-65.8,222,roof,1.2],[-66.2,225.8,roof,1],[-69.6,227.2,roof,.6],[-70.4,230,roof,.4],[-70.7,232,roof,.7],[-72.2,234,roof,1],[-75,237.3,roof,1.2],[-79,240,roof,1.4],[-86,242,roof,1.4]]
export const cafe=[[-52,1,F,1.5],[-44,7,F,1.8],[-40.5,13,F,1.8],[-37,26,F,2],[-36,40,F,2],[-8,42,F,2],[-1,50,F,2],[-10,60,F,2],[-25,65.5,F,1]]
