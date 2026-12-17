// Exercise the Windows player with a simulated phone and audio element. No files or network required.
import vm from 'node:vm';
import fs from 'node:fs';
import assert from 'node:assert/strict';
import {webcrypto} from 'node:crypto';
const elements=new Map(),commands=[],events={};
function element(id){
 if(!elements.has(id))elements.set(id,{id,style:{setProperty(){}},dataset:{},hidden:false,classList:{toggle(){},add(){},remove(){}},setAttribute(){},addEventListener(){},removeAttribute(){},value:'',scrollTop:0,innerHTML:'',textContent:'',getBoundingClientRect(){return {left:198,right:1000,top:65,bottom:635}}});
 return elements.get(id);
}
class Audio {
 constructor(){this.currentTime=0;this.paused=true;this.duration=240;}
 play(){this.paused=false;return Promise.resolve()}
 pause(){this.paused=true}
 removeAttribute(){} load(){}
}
const context=vm.createContext({
 document:{getElementById:id=>['lyricLine','tone','voiceStatus'].includes(id)?null:element(id),querySelectorAll:()=>[],addEventListener(){}},
 crypto:webcrypto,navigator:{},innerWidth:1000,innerHeight:740,console,Audio,performance,
 fetch:async path=>({ok:true,blob:async()=>new Blob(['sample'])}),URL,
 setTimeout(){return 1},clearTimeout(){},setInterval(){return 1},clearInterval(){},
 ResizeObserver:class{observe(){}},
 addEventListener(){},chrome:{webview:{postMessage(o){commands.push(o)},addEventListener(k,f){events[k]=f}}}
});
context.window=context;
for(const name of ['Automix','Mixes','Library'])vm.runInContext(fs.readFileSync('Auralis/'+name+'.txt','utf8'),context);
const studio=fs.readFileSync('Windows/studio.js','utf8');
const app=fs.readFileSync('Windows/app.js','utf8').replace('/*STUDIO*/',()=>studio);
vm.runInContext(app,context);
const id='c'.repeat(64),song={id,file:id,title:"Title",artist:"Artist",aliases:[],favorite:false};
await events.message({data:{type:'start',state:''}});
await events.message({data:{type:'library',name:'Folder',tracks:[song]}});
await events.message({data:{type:'sharing',qr:'paired'}});
function state(){return JSON.parse(commands.filter(c=>c.cmd==='pcState').at(-1).data)}
const remote=async (cmd,data={})=>events.message({data:{type:'remote',data:JSON.stringify({cmd,...data})}});
await remote('handoff',{id:'a'.repeat(64),position:50.5});
assert.equal(state().playing,false);
await remote('handoff',{id,position:172.5});
assert.equal(state().id,id);
assert.equal(state().position,172.5);
assert.equal(state().playing,true);
await remote('pause',{id:'a'.repeat(64)});
assert.equal(state().playing,true);
await remote('pause',{id});
assert.equal(state().playing,false);
await remote('toggle');assert.equal(state().playing,true);
await events.message({data:{type:'sharing',qr:''}});
await remote('pause',{id});assert.equal(state().playing,true);
console.log("Reprise Windows à 172,5 s, pause conditionnelle et fin de session OK");
