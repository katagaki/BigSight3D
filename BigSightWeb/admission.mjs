// Minutes since midnight. Each row gives queue arrival, entry and optional final movement start.
export const attendance={C105:[150000,150000],C106:[130000,120000],C107:[150000,150000],C108:[130000,130000]}
export const baseline=season=>season==='summer'?130000:150000

const history={
 winter:{
  earlyEast:[[440,630,605],[530,640]],
  earlyWest:[[453,640],[510,630]],
  amEast:[[450,690],[480,698,668],[494,694,670],[545,710,690]],
  amWest:[[490,680,650],[600,700]],
  pmWest:[[540,750],[605,780],[690,785],[720,785],[733,820],[740,800],[750,810],[780,840]]
 },
 summer:{
  earlyEast:[[570,640,625,attendance.C106[0]]],
  earlyWest:[[473,636]],
  amEast:[[530,701,685,attendance.C106[1]]],
  amWest:[[660,720,null,attendance.C106[0]]],
  pmWest:[[550,750],[620,750],[667,755],[680,760,null,attendance.C106[0]],[705,765]]
 }
}

// Pool adjacent reversals so arriving later can't give an earlier entry.
function fit(rows){
 const groups=[]
 for(const [,entry] of rows){
  let sum=entry,n=1
  while(groups.length&&groups.at(-1).mean>sum/n){
   const last=groups.pop()
   sum+=last.sum;n+=last.n
  }
  groups.push({sum,n,mean:sum/n})
 }
 const times=groups.flatMap(g=>Array(g.n).fill(g.mean))
 return rows.map(([arrival],i)=>[arrival,times[i]])
}
function interpolate(points,t){
 if(t<=points[0][0])return points[0][1]
 for(let i=1;i<points.length;i++){
  const [x,y]=points[i],[u,v]=points[i-1]
  if(t<=x)return v+(y-v)*(t-u)/(x-u)
 }
 return points.at(-1)[1]
}

export function admission(ticket,arrival,gate,season='winter',participants=baseline(season),surge=1){
 const east=gate==='east'&&arrival<720&&ticket!=='pm'
 const early=ticket==='early',pm=ticket==='pm'
 const open=early?630:pm?750:660
 const site=east?'East Outdoor Parking':early&&arrival<720?'Rooftop Exhibition Area':'Symbol Promenade Park'
 const rows=history[season][ticket+(east?'East':'West')]
 const typical=baseline(season)
 const pressure=participants/typical*surge
 const adjusted=rows.map(([a,e,m,total=typical])=>[a,open+(e-open)*typical/total,m])
 const points=fit(adjusted)
 const first=points[0][0],last=points.at(-1)[0]
 const extrapolated=arrival<first||arrival>last
 const start=open-(early?150:pm?150:270)
 if(first>start)points.unshift([start,open])
 if(last<open){
  const slope=early ? .08 : pm ? .4 : .24
  const projected=points.at(-1)[1]+slope*(open-last)
  points.push([open,east?Math.min(720,projected):projected])
 }
 const delay=(interpolate(points,arrival)-open)*pressure
 const entry=Math.max(arrival+3,Math.min(east?720:960,open+Math.round(delay)))
 const movement=rows.filter(r=>r[2]!=null).map(([a,e,m,total=typical])=>[a,(e-m)*participants/total*surge])
 const duration=movement.length?interpolate(movement,arrival):entry-open
 const move=Math.max(arrival,Math.min(entry-3,entry-Math.round(duration)))
 return {site,east,open,pressure,entry,wait:entry-arrival,move,extrapolated,samples:rows.length}
}
