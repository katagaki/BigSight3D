// Fixed views of every line. The hotel rooms are where attendees film them, the roof is from a committee photo.
export const cameras=[
 ['Ariake Washington Hotel','Entrance plaza',[59.1,42.3,-321],[-10,0,-375],62],
 ['Ariake Washington Hotel','Yagura Bridge',[58,40,-290],[0,2,-170],46],
 ['Daiwa Roynet Hotel Ariake','Entrance plaza',[153,46,-497],[-14,0,-378],30],
 ['TFT Building','Center Promenade',[-258,47,-346],[-430,3,-388],58],
 ['Tokyo Baycourt Club','Yume-no-Ohashi',[-608.7,72,-327.7],[-690,0,-392],62],
 ['South Halls','Rooftop',[-78,34,213],[-46,12,118],58],
 ['East 8 roof','East Parking',[620,30,88],[735,0,-60],62],
 ['East 6 roof','East 3 shutters',[548,26,20],[518,0,62],66]
].map(([spot,name,[x,y,z],[a,b,c],lens])=>({spot,name,x,y:y-1.58,z,yaw:Math.atan2(x-a,z-c),pitch:Math.atan2(b-y,Math.hypot(x-a,z-c)),lens}))
