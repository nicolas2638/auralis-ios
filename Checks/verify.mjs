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
const own={auralisVersion:3,automix:false,tracks:[meta],playlists:[{kind:'Perso',id:'u',name:'Test',trackIds:['a']}]};
assert.deepEqual(merge(empty,[],own,own).playlists,own.playlists);
assert(merge(empty,[],{playlists:[{id:'p',name:'Lyra',entries:[{title:'Test',appleMusic:{id:'34567',albumId:'1234'}}]}]}).tracks[0].link.endsWith('1234?i=34567'));

const cluster=JSON.parse(c.duplicateGroups(JSON.stringify({tracks:[{...audio[0],id:'f',title:'Été (1)'},...audio]})));
assert.deepEqual(cluster,[['f','b']]);
const personal=JSON.parse(c.personalDJ(JSON.stringify({db:{tracks:audio},stats:{c:5},analysis:{b:{tone:5},c:{tone:7}}})));
assert.deepEqual(personal.sort(),['b','c']);
assert.equal(c.toneGap(0,7),1);
assert.equal(c.toneGap(0,21),0);
assert(c.transition({tone:0,bpm:120},{tone:6,bpm:120}).seconds<3);
assert.equal(c.timedLyrics('[00:05.00][00:10.50]Ciao')[1].s,10.5);
const pcm=Array.from({length:48000},(_,i)=>Math.round(23000*Math.sin(i*Math.PI*2*440/4000)*(i%2000<300?1:.4)));
const profile=c.analyzePCM(pcm);
assert(profile.gain<1&&profile.gain>0);
assert(Math.abs(profile.bpm-120)<2);
assert(profile.tone>=0);
assert.equal(c.analyzePCM(new Int16Array(20000)).gain,1);
console.log('Studio OK · tempo, tonalité, gain, DJ, doublons, paroles');

let seed=9;
function rand(){seed=(seed*16807)%2147483647;return seed/2147483647}
function tune(){
 let a=[],x=0,y=0,z=0;
 for(let block=0;block<92;block++){
  const p=.25+rand()*.28,q=.6+rand()*.55,r=1.3+rand()*1.1;
  for(let i=0;i<883;i++)a.push(Math.trunc(7000*(Math.sin(x+=p)+Math.sin(y+=q)+Math.sin(z+=r))));
 }
 return a;
}
const original=tune(),key=c.soundKey(original),other=c.soundKey(tune());
const sample=c.soundKey(original.slice(18665,42665).map(n=>n*.75+rand()*2800-1400));
assert(c.soundScore(key,sample)>.4);
assert(c.soundScore(other,sample)<.23);
assert.equal(c.soundScore(key,c.soundKey(new Int16Array(20000))),0);
const first={phase:.2,bpm:120},second={phase:.08,bpm:118};
assert(c.beatRate(first,second)>1);
assert.equal(c.beatRate(first,{phase:0,bpm:90}),1);
assert.equal(c.alignedFade(5,200,first,{}),5);
const mix=c.alignedFade(5,200,first,second);
assert(mix>4.5&&mix<5);
console.log("Empreintes, bruit, silence et calage du mix OK",c.soundScore(key,sample),c.soundScore(other,sample));
