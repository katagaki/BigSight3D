import fs from 'node:fs'
const files=fs.readdirSync('public',{recursive:true}).map(f=>[fs.statSync('public/'+f),f]).filter(([s])=>s.isFile()).sort(([a],[b])=>b.size-a.size)
const mib=n=>(n/1048576).toFixed(2)+' MiB'
console.log(files.length,'files,',mib(files.reduce((n,[s])=>n+s.size,0)),'total, largest',files[0][1],mib(files[0][0].size))
if(files.length>20000||files[0][0].size>25*1048576||!fs.existsSync('public/data/world.bin'))process.exit(1)
