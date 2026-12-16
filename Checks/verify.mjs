import vm from 'node:vm';
import fs from 'node:fs';
import assert from 'node:assert/strict';
const c=vm.createContext({});
for(const file of ['Automix','Mixes','Library']) vm.runInContext(fs.readFileSync('Auralis/'+file+'.txt','utf8'),c);
const empty={tracks:[],playlists:[],automix:false};
const meta={id:'a',title:'Été',artist:'Gigi',year:1999,duration:190,genre:'Dance',favorite:true,aliases:[]};
const audio=[{...meta,id:'b',title:'Ete',favorite:false,file:'b.mp3',group:'Danse'}, {...meta,id:'c',year:2020,artist:'Jul',genre:'Rap',file:'c.mp3'}];
const state={tracks:[{...meta,file:'../../x'}],playlists:[{id:'p',name:'P',trackIds:['a']},{source:'lyra',id:'l',name:'L',entries:[{title:'Absent',artist:'X'},{localTrackId:'a'}]}],settings:{automix:true}};
const custom={playlists:[{id:'u',name:'U',tracks:[{provider:'library',id:'a'},{provider:'youtube',id:'abcdefghijk',title:'Test'}]}]};
const merge=(db,a=[],...files)=>JSON.parse(c.merge(JSON.stringify({db,audio:a,exports:files.map(x=>JSON.stringify(x))})));
for(const db of [merge(merge(empty,audio),[],state,custom),merge(merge(empty,[],custom,state),audio),merge(merge(empty,[],state),audio,custom)]){
 assert.equal(db.tracks.length,4);assert.equal(db.playlists.length,4);assert(db.automix);
 assert(!db.tracks.some(t=>t.file?.includes('..')));
 assert(db.tracks.find(t=>t.id==='b').favorite);
 assert.deepEqual(db.playlists.find(t=>t.name==='L').trackIds.slice(-1),['b']);
 assert.deepEqual(db.playlists.find(t=>t.name==='U').trackIds,['b','youtube:abcdefghijk']);
 assert.equal(merge(db,audio,state,custom).tracks.length,4);
 assert(JSON.parse(c.discover(JSON.stringify(db))).length>=2);
 const ask=query=>JSON.parse(c.recommend(JSON.stringify({db,query})));
 assert.deepEqual(ask('Musica italiana anni 90 per una festa'),['b']);
 assert.deepEqual(ask('1 titre de rap français sans Gigi'),['c']);
 assert.deepEqual(ask('Mes favoris de Jul'),['c']);
}
assert.throws(()=>merge(empty,[],{}));
assert.equal(c.AuralisAutomix.plan({duration:100,bpm:120},{duration:160,bpm:120}).seconds,8);
assert(c.AuralisAutomix.plan({duration:4},{}).seconds<=1);
console.log('OK · Import audio / state / perso / Lyra, doublons, liens, mixes, FR-IT et Automix');
