// Exercise the real UI scripts without launching a browser or contacting Lyra.
import vm from 'node:vm';
import fs from 'node:fs';
import assert from 'node:assert/strict';
import {webcrypto} from 'node:crypto';
const elements=new Map(),commands=[],events={};
function element(id){
 if(!elements.has(id))elements.set(id,{id,style:{setProperty(){}},dataset:{},hidden:false,classList:{toggle(){},add(){},remove(){}},setAttribute(){},addEventListener(){},removeAttribute(){},value:'',scrollTop:0,innerHTML:'',textContent:'',getBoundingClientRect(){return {left:198,right:1000,top:65,bottom:635}}});
 return elements.get(id);
}
const context=vm.createContext({
 document:{getElementById:element,querySelectorAll:()=>[],addEventListener(){}},
 crypto:webcrypto,navigator:{},innerWidth:1000,innerHeight:740,console,
 setTimeout(){return 1},clearTimeout(){},setInterval(){return 1},clearInterval(){},
 ResizeObserver:class{observe(){}},
 addEventListener(){},chrome:{webview:{postMessage(o){commands.push(o)},addEventListener(k,f){events[k]=f}}}
});
context.window=context;
for(const name of ['Automix','Mixes','Library'])vm.runInContext(fs.readFileSync('Auralis/'+name+'.txt','utf8'),context);
const studio=fs.readFileSync('Windows/studio.js','utf8');
const app=fs.readFileSync('Windows/app.js','utf8').replace('/*STUDIO*/',()=>studio).replace("send('ready');","globalThis.t={go,studioAction,studio,exportLists};send('ready');");
vm.runInContext(app,context);
assert.equal(commands.pop().cmd,'ready');
await events.message({data:{type:'start',state:''}});
assert.match(element('page').innerHTML,/Choisir un dossier/);
const song={id:'a'.repeat(64),file:'a'.repeat(64),artist:'Gigi',title:'Italia',aliases:[],favorite:true};
await events.message({data:{type:'library',name:'Mix',tracks:[song]}});
context.t.go('studio');
assert.match(element('page').innerHTML,/Partager en Wi-Fi/);
context.t.studioAction('normal');assert.equal(context.t.studio.normalize,false);
context.t.studioAction('sleep15');assert.match(element('page').innerHTML,/Annuler/);
context.t.studioAction('sleep0');
context.t.studioAction('shareAI');
const request=commands.pop();
assert.equal(request.cmd,'share');assert.equal(request.ai,true);
assert(!JSON.parse(request.data).tracks.some(t=>t.file));
await events.message({data:{type:'sharedLists',data:JSON.stringify({playlists:[{name:'Phone <b>',trackIds:[song.id]}]})}});
assert.equal(JSON.parse(context.t.exportLists()).playlists[0].trackIds[0],song.id);
context.t.go('lists');
assert.match(element('page').innerHTML,/Phone &lt;b&gt;/);
context.t.go('lyra');assert.equal(commands.pop().cmd,'showLyra');
console.log('Windows UI OK · Studio, sleep, sharing, content isolation and Lyra dispatch');
