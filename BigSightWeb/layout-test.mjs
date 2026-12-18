import {mkdirSync} from "node:fs"
mkdirSync("raw",{recursive:true})
import {chromium} from 'playwright'
import assert from 'node:assert/strict'
const browser=await chromium.launch({args:['--enable-unsafe-swiftshader']})
const p=await browser.newPage()
await p.route('**/world.bin',()=>{})
for(const [width,height] of [[1280,720],[390,844],[820,570],[320,560]]){
 await p.setViewportSize({width,height})
 await p.goto('http://localhost:8787/')
 await p.evaluate(async()=>{document.querySelector('#place').add(new Option('Entrance Plaza'));document.querySelector('#status').textContent='';await document.fonts.ready})
 await p.click('#showMap');assert(await p.isHidden('#map'));await p.click('#showMap')
 if(await p.isHidden('#guide'))await p.click('#help')
 const map=await p.locator("#map").boundingBox(),guide=await p.locator("#guide").boundingBox()
 assert(map.y+map.height<=guide.y||guide.x+guide.width<=map.x,JSON.stringify({width,height,map,guide}))
 await p.screenshot({path:'raw/layout'+width+'.png'})
 await p.click('#dismiss');assert(await p.isHidden('#guide'))
}
await browser.close()
