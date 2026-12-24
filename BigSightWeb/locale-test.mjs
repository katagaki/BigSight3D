import {readFileSync} from 'node:fs'
import {gunzipSync} from 'node:zlib'
import assert from 'node:assert/strict'
import {cameras} from './cameras.mjs'
import {words} from './locale.mjs'
const missing=new Set(),need=(text,where)=>{if(!words[text])missing.add(where+': '+text)}
const world=JSON.parse(gunzipSync(readFileSync('public/data/world.bin')))
for(const [name] of world.stops)need(name,'location')
for(const {name,spot} of cameras){need(name,'camera');need(spot,'camera')}
const html=readFileSync('public/index.html','utf8').replace(/<(script|button id="language").*?<\/\w+>/g,'')
const plain=/^([\d,.:×]+|×|a|b|C109|WASD|Shift|F|Q E|© OpenStreetMap contributors · ODbL)$/
for(const [,text] of html.matchAll(/>([^<]+)</g))if(text.trim()&&!plain.test(text.trim()))need(text.trim(),'page')
for(const [,text] of html.matchAll(/(?:title|aria-label)="([^"]+)"/g))need(text,'page')
for(const file of ['app.js','festival.js','station-map.js','u11-map.js']){
 const source=readFileSync(file,'utf8')
 for(const [call] of source.matchAll(/(?<![\w.$])t\((?:[^()'\n]|'[^'\n]*')*/g))
  for(const [,text] of call.matchAll(/'([^'\n]*[A-Za-z]{2}[^'\n]*)'/g))if(!['walking','leaving','queued'].includes(text))need(text,file)
}
for(const [,text] of readFileSync('comiket.mjs','utf8').matchAll(/throw Error\('([^']+)'\)/g))need(text,'comiket.mjs')
assert.deepEqual([...missing],[])
for(const [en,ja] of Object.entries(words))assert.deepEqual((ja.match(/\{\d\}/g)||[]).sort(),(en.match(/\{\d\}/g)||[]).sort(),en)
console.log(Object.keys(words).length,'strings have Japanese text')
