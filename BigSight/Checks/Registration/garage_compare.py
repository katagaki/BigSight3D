"""Fit a zero-roll camera to photo-south-parking.jpg. Only standard library."""
from math import *
# Label, 3D point, reference pixel, weight. Image 1280x960, origin top left.
data=[
 ('corner',(-92.76,25.77,429.76),(888,228),8),
 ('right',(-5,25.77,429.76),(1243,486),1.5),
 ('left',(-92.36,25.77,397),(588,354),1.2),
 ('post 1',(-92.76,25.77,420.3),(797,266),0.15),
 ('post 2',(-92.76,25.77,411.6),(688,313),0.2),
 ('plant 2',(-92.76,5.15,429.76),(902,621),3),
 ('plant 5',(-92.76,14.55,429.76),(896,444),1.5),
 ('plant 7',(-92.76,20.82,429.76),(891,328),1.5),
 ('return',(-92.76,5.15,411.6),(689,632),2),
 ('skyline',(-103.54,27,407.35),(518,330),0.2),
 ('canopy',(-105.62,23.12,407.6),(515,365),1.5),
 ('glass',(-103.60,9.42,407),(499,564),1.2),
 ('link',(-103,5.6,407),(496,636),1.5),

]
def project(s,p):
 x,y,z,a,b,f=s
 X,Y,Z=p[0]-x,p[1]-y,p[2]-z
 r=cos(a)*X-sin(a)*Z
 t=-sin(a)*X-cos(a)*Z
 d=t*cos(b)+Y*sin(b)
 return 640+f*r/d,480-f*(Y*cos(b)-t*sin(b))/d
def score(s):
 if s[5]<300 or s[1]<1.5 or s[2]<446 or s[0]>-106:return 1e10
 # Extrapolate the visible canopy line to the left margin.
 x,y=project(s,(-105.62,23.12,407.6))
 l,r=project(s,(-105.62,23.12,228.4))
 margin=y-x*(r-y)/(l-x)
 return 2*(margin-585)**2+sum(w*dist(project(s,p),q)**2 for _,p,q,w in data)
def step(a,b,s):return [i+(j-i)*s for i,j in zip(a,b)]
def run(state):
 n=len(state)
 pts=[state]+[[a+(v if i==j else 0) for j,a in enumerate(state)] for i,v in enumerate([6,2,6,.1,.07,100])]
 for _ in range(1200):
  pts.sort(key=score)
  c=[sum(x)/n for x in zip(*pts[:-1])]
  q=step(c,pts[-1],-1)
  if score(q)<score(pts[0]):
   q=min(q,step(c,q,2),key=score)
  elif score(q)>score(pts[-2]):
   q=step(c,min(q,pts[-1],key=score),.5)
   if score(q)>=score(pts[-1]):
    pts=[step(pts[0],u,.5) for u in pts]
    continue
  pts[-1]=q
 return min(pts,key=score)
if __name__=='__main__':
 s=run([-122,2,460,-.57,.20,850])
 print('xyz yaw pitch focal',s,'FOVs',*[degrees(2*atan(h/2/s[-1])) for h in [960,800]])
 for name,p,q,w in data:
  a=project(s,p)
  print(name,tuple(round(i) for i in a),q,round(dist(q,a)))
