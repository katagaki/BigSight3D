import {messages,places} from './japanese.mjs'
export const words={...places,...messages}
const saved=()=>{try{return localStorage.getItem('language')}catch{}}
const pick=v=>v==='ja'||v==='en'?v:(navigator.languages?.[0]||navigator.language||'en').startsWith('ja')?'ja':'en'
let language=typeof document==='undefined'?'en':pick(saved())
const listeners=[],fixed=[]

export function t(text,...values){
 return (language==='ja'&&words[text]||text).replace(/\{(\d)\}/g,(_,i)=>values[i])
}
export const onLanguage=f=>listeners.push(f)

function apply(){
 document.documentElement.lang=language
 for(const write of fixed)write()
}
// Records the English page once so that every later switch starts from it.
export function localize(button){
 const nodes=document.createTreeWalker(document.documentElement,NodeFilter.SHOW_ELEMENT|NodeFilter.SHOW_TEXT)
 for(let node=nodes.nextNode();node;node=nodes.nextNode()){
  const at=node
  if(at.nodeType===Node.TEXT_NODE){
   const text=at.data.trim()
   if(!text||at.parentNode===button||!(text in words))continue
   const [before,after]=at.data.split(text)
   fixed.push(()=>{at.data=before+t(text)+after})
  }else for(const name of ['title','aria-label']){
   const text=at.getAttribute(name)
   if(text in words)fixed.push(()=>at.setAttribute(name,t(text)))
  }
 }
 fixed.push(()=>{
  button.lang=language==='ja'?'en':'ja'
  button.textContent=language==='ja'?'English':'日本語'
 })
 button.onclick=()=>{
  language=language==='ja'?'en':'ja'
  try{localStorage.setItem('language',language)}catch{}
  apply()
  for(const f of listeners)f()
  button.blur()
 }
 apply()
}
