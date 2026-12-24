import {curve} from './hall-density.mjs'
import {lanes,sit,stand,trace,ahead,skirt,waitingLine} from './waiting-line.mjs'

const F=5.6
const foot=[.8,-255]
// Tsudoi Bridge rises from the promenade and falls again to the west.
const arch=x=>11-1.525e-4*(x+832)**2
const yume=x=>x<-1160?0:x<-1004?arch(-1004)*(x+1160)/156:x<-618?arch(x):x<-558?arch(-618)*(-558-x)/60:0
const rise=x=>x>-284?0:x<-546?yume(x):x<-482?5.1*(x+546)/64:x<-380?5.1:5.1*(-284-x)/96
const ground=(x,z)=>z<-346?rise(x):0
// Nobody waits on the roads that cross the promenade.
const roads=[[-566,-543],[-284,-255],[-128,-105]]
const onRoad=x=>roads.some(([a,b])=>x>a&&x<b)

const street=[-262,-290],aisle=-404.4,north=[-262,-423,8]
const [top,low]=[-413.5,-353]
// People from the promenade move up into the western part of the plaza as it empties.
const inside=[[-35.3,low,4],[-25,low,4],[-25,top,4],[-15,top,4],[-15,-346,5],[.8,-346,8],foot]
const south=[[-377,-349.9,6],[-41.5,-349.9,5],[-41.5,top,3],[-35.3,top,3],...inside]
const lawn=[street,[-262,aisle,5],[-338,aisle,5]]
// The plaza fills from the west, then beside the canopy, and in the centre last. Once the early line has
// gone the two western columns move up to the stairs. Read from fixed-camera footage of C108.
const plaza=[
 {x:-41.5,from:385,to:408,front:[4.5,-343]},{x:-35.7,from:400,to:424,front:[-2.9,-349]},
 {x:-25,from:416,to:440,spread:1.5},{x:-15,from:432,to:455,spread:1.5},
 {x:-5.9,from:478,to:500,spread:1.12},{x:0,from:495,to:517,spread:1.12},{x:5.9,from:512,to:535,spread:1.12},
 {x:15,from:438,to:458,spread:1.5},{x:24.7,from:448,to:470,spread:1.5}
].map(({x,front,...c})=>({...c,x,head:-354,tail:-417,stand:front?522:615,path:[street,north,[x,-423,5],
 ...front?[[x,front[1],5],[front[0],front[1],5],[front[0],-273,6],[.8,-263,6]]:Math.abs(x)<7?[[x,-346,6],[.8,-322,8]]:[[x,-346,6],[.8,-346,8]],foot]}))
const walks=[
 {tail:-368,path:[...lawn,[-338,-391,5],[-377,-391,5],...south]},
 {tail:-334,path:[street,[-262,aisle,5],[-341,aisle,5],[-341,-423,5],[-35.3,-423,5],...inside]},
 {tail:-252,path:[street,[-262,-429.8,5],[-35.3,-429.8,5],...inside]}
]
const decks=[-388.6,-382.2].map(z=>({tail:-480,head:-376,path:[...lawn,[-338,-390.8,3],[-379,-390.8,4],[-391,-395.2,4],[-488,-395.2,3],[-488,z,3],[-377,z,3],[-377,-349.9,4],...south.slice(1)]}))
const areas=[...plaza,...[...walks,...decks].map(c=>({head:-47,release:663,...c}))]
const filling=[[0,500],[.45,548],[.75,590],[1,632]]

const columns=areas.map(({x:column,head=-36,tail=-416,path,...rest},k)=>{
 const track=trace(path),out={},length=track.at(-1)[2],seats=[]
 for(let d=0;d<length;d+=.1){
  ahead(track,d,0,out)
  const {along:x,across:z}=out,waits=column===undefined?out.u>.99&&x<head&&x>tail&&!onRoad(x):Math.abs(x-column)<.1&&z<head&&z>tail
  if(waits&&(!seats.length||d>=seats.at(-1)+.8))seats.push(d)
 }
 return {...rest,k,ticket:'am',track,length,seats,stands:seats.map((_,r)=>(rest.stand===522?15:seats[0])+r*stand)}
})
const total=columns.reduce((n,c)=>n+c.seats.length,0),packed=columns.slice(0,plaza.length).reduce((n,c)=>n+c.seats.length,0)

// Up either side of the stairs handrail and over the bridge, then along the west deck to the corporate booths on 4F.
const steps=[[-251,0],[-246.2,1.87],[-244.3,1.87],[-239.6,3.73],[-237.7,3.73],[-233,F]]
export const climbs=[[-1,-2.6,-5.5,-1.3],[2.6,4.4,7.4,2.3]].map(([a,x,b,c])=>[[a,-255,0,1.5],...steps.map(([z,y])=>[x,z,y,2.2]),[x,-150,F,2.2],[b,-122,F,2],[b,-104,F,2],[c,-90,F,1.4],[c,-52,F,1.4]])
export const deck=[[-1.3,-27,F,1.4],[-10,-13,F,2],[-24.8,-.8,F,3],[-102,0,F],[-105.8,71,F],[-105.8,192,F],[-103.5,212,F],[-90,219.8,F],[-75.5,221.5,F],[-74.5,226.9,F,1.4],[-84.1,236.4,15,1.4],[-86,239,15],[-86,243,15]]

// One long line in blocks. Blocks that form after it starts moving catch up with its tail.
export function procession({track,ticket,people,filling,release,head=0,lead=70,clear=()=>true}){
 const rows=Math.round(people/lanes/.96),out={},list=[],block=88
 for(let k=0,r=0,d=head;r<rows;k++,r+=block){
  const depth=Math.min(block,rows-r),from=curve(filling,r/rows),to=curve(filling,(r+depth)/rows),seats=[]
  while(seats.length<depth){
   ahead(track,d,0,out)
   const good=clear(out.along,out.across)
   if(good)seats.push(d)
   d+=good?sit:.1
  }
  d+=3
  list.push({k,ticket,track,seats,stands:seats.map((_,i)=>seats[0]+i*stand),from,to,stand:release-3,release,fences:[],begin:seats.at(-1)+lead,follows:to>release})
 }
 return list
}
// Blocks sit wider apart than they walk.
export const along=(open,level)=>{
 const widen=({spread=1,seats},d)=>1+(spread-1)*Math.max(0,Math.min(1,(d-seats[0]+9)/7,(seats.at(-1)+9-d)/7))
 const walk=(c,d,o,out)=>ahead(c.track,d,skirt(c.track,open,level)(d,o)*widen(c,d),out)
 return {pose:walk,come:(c,s,o,out)=>walk(c,c.begin-s,o,out),coming:(c,r)=>c.begin-c.seats[r]}
}
export const direct=(x,z)=>[x,z]

const pace=5.6
export const cleared=(participants,surge=1)=>656+total*Math.max(.3,Math.min(1,participants/150000))*lanes*.96*surge/pace/60
export function promenade(open,participants=130000,surge=1,player){
 const share=Math.max(.3,Math.min(1,participants/150000)),list=[]
 let left=Math.round(total*share)
 const rest=Math.max(1,left-packed)
 for(const c of columns){
  const n=Math.min(left,c.seats.length)
  if(!n)break
  const done=rest-left
  left-=n
  list.push({...c,begin:c.length,fences:c.spread>1.2?[]:[[2.7],[-2.7]],seats:c.seats.slice(0,n),stands:c.stands.slice(0,n),
   from:c.from??curve(filling,done/rest),to:c.to??curve(filling,(done+n)/rest),stand:c.stand??615,release:c.release??620})
 }
 const rates={am:pace/surge}
 return waitingLine({place:direct,heading:Math.atan2,seed:1700000,columns:list,rates,push:1.12,opens:{am:656},serving:83,seated:.35,post:150,level:ground,
  near:(x,z)=>Math.hypot(x+190,z+330)<400,...along(open,ground)},open,player)
}

// The afternoon line folds back and forth over Yume-no-Ohashi clear of its lamps and planters, then through
// the plaza once the morning line has gone.
const [west,east]=[-1027,-571]
const folds=[[east,-367.5],[west,-367.5,2],[west,-378.7,3.1],[east,-378.7,3.1],[east,-385,3.1],[west,-385,3.1],[west,-391.3,3.1],[east,-391.3,3.1]]
const turns=[-41.5,-35.3,-5.6,.8,15,24.7].flatMap((x,i)=>i%2?[[x,top,3.1],[x,i<5?low:-345,i<5?4:5]]:[[x,i?low:-349.9,i?4:5],[x,top,3.1]])
const route=trace([...folds,[-377,-388.6,4],[-377,-349.9,6],...turns,[.8,-345,7],foot])
const deckEnd=route.findLast(([x,z])=>x>-484&&z<-380),queued=deckEnd[2]+deckEnd[0]+484
// Fitted to reported waits. Smaller days had about half the line of C107.
const joining=[[0,540],[.02,560],[.11,605],[.22,660],[.34,690],[.47,720],[.65,750],[.87,780],[1,815]]

export function afternoon(open,participants=130000,surge=1,player){
 const people=31000*Math.max(.35,Math.min(1,1-(150000-participants)/40000)),rate=pace/surge
 const columns=procession({track:route,ticket:'pm',people,filling:joining,release:Math.min(720,cleared(participants,surge)-5),head:queued,clear:x=>!onRoad(x)})
 return waitingLine({place:direct,heading:Math.atan2,seed:3000000,columns,rates:{pm:rate},push:1.12,opens:{pm:750},serving:83,seated:.3,post:150,staffed:690,level:ground,
  near:(x,z)=>x<170&&x>-1200&&Math.abs(z+390)<260,...along(open,ground)},open,player)
}
