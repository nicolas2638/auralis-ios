let studio={autoWords:true,eq:[0,0,0],normalize:true,stats:{},seconds:{},analysis:{},recent:[],lyrics:{},last:'',position:0};
let shareCode='',ollamaBusy=false,deadline=0,sleepHandle,lyricsFor='',ctx,bands,preamp,lastTick=0,lastSave=0;
function studioTab(){
  const similar=JSON.parse(duplicateGroups(JSON.stringify(db))).flat().map(i=>songs.get(i)).filter(Boolean);
  const recent=studio.recent.map(i=>songs.get(i)).filter(t=>t?.file);
  const sums=new Map();
  for(const [id,n] of Object.entries(studio.seconds)){
    const k=songs.get(id)?.artist||'Artiste inconnu';sums.set(k,(sums.get(k)||0)+n);
  }
  const total=Object.values(studio.seconds).reduce((a,b)=>a+b,0);
  const plays=Object.values(studio.stats).reduce((a,b)=>a+b,0);
  const summary=Array.from(sums).sort((a,b)=>b[1]-a[1]).slice(0,5).map(([k,v])=>`<div class="row"><span class="ell">${encode(k)}</span> <b>${duration(v)}</b></div>`).join('');
  const resume=resumeButton();
  const panel=`<div class="box">
    <div class="eyebrow">${svg('wave')}ÉCOUTE LOCALE</div>
    <div class="actions" style="margin-top:16px">${btn('dj','spark','DJ personnel','primary')}${resume}${btn('large','external','Mode voiture')}${btn('kara','note','Paroles · Karaoké')}</div>
    <p id="tone" style="margin-bottom:0">${encode(profileLine())}</p></div>`;
  const sound=bar('Son et sommeil',btn('flat','reload','Réinitialiser le son','chip'))+
    `<div class="box">
    <div class="eqgrid">${['Basses','Voix','Aigus'].map((name,i)=>`<label class="eq">${name} <span id="db${i}">${studio.eq[i]} dB</span><input type="range" min="-9" max="9" value="${studio.eq[i]}" step="1" data-band="${i}"></label>`).join('')}</div>
    <div class="actions">${btn('normal','wave',studio.normalize?'Volume équilibré':'Équilibrer le volume',studio.normalize?'chip on':'chip')}
    <small>Arrêt automatique</small>${[15,30,60].map(n=>btn('sleep'+n,'time',n+' min','chip')).join('')}
    ${deadline?btn('sleep0','x','Annuler · '+new Date(deadline).toLocaleTimeString('fr',{hour:'2-digit',minute:'2-digit'}),'chip on'):''}</div></div>`;
  const wifi=bar('Transfert Wi-Fi')+`<div class="setting row"><div>
    <h3>${shareCode?'Scanner depuis le téléphone':'Musique, favoris et playlists'}</h3>
    <p>${shareCode==='waiting'?'Lecture du dossier en cours…':shareCode?'Les téléphones associés peuvent piloter la lecture. Garde ce QR code privé. Le partage s’arrête dans une heure au plus tard. Relance-le après avoir modifié tes listes.':'Active le partage sur ton réseau privé puis scanne le QR code dans Auralis sur ton téléphone.'}</p>
    <div class="actions" style="margin-top:14px">${shareCode?btn('stopShare','x','Arrêter le partage'):btn('share','globe','Partager en Wi-Fi','primary')+btn('shareAI','spark','Avec Ollama')}</div>
    </div>${shareCode&&shareCode!=='waiting'?'<img alt="Code d’association privé" width="246" src="data:image/png;base64,'+encode(shareCode)+'">':''}</div>`;
  const stats=bar('Statistiques',btn('forget','x','Effacer les écoutes','chip'))+`<div class="box"><h2>${plays} lectures · ${Math.floor(total/3600)} h ${Math.floor(total/60)%60} min ${Math.floor(total%60)} s</h2><p>Artistes les plus écoutés</p>${summary}</div>`;
  const matches=bar('Doublons possibles')+(similar.length?`<div class="box"><p>Même titre et même artiste. Compare les enregistrements avant de trier tes fichiers. Les copies identiques sont déjà regroupées.</p>${btn('dupes','lists','Comparer '+count(similar.length))}</div>`:'<p>Les copies identiques sont regroupées. Aucun autre doublon repéré.</p>');
  const captions=bar('Paroles hors ligne')+`<div class="setting">
    <p>Pour les morceaux sans paroles, Auralis envoie le titre et l’artiste à LRCLIB. Les paroles trouvées restent sur ce PC.</p>
    <div class="actions" style="margin-top:14px">${btn('autoWords','note',studio.autoWords?'Paroles automatiques · Oui':'Paroles automatiques · Non',studio.autoWords?'chip on':'chip')}${btn('clearWords','x','Effacer les téléchargements','chip')}</div></div>`;
  return panel+sound+studioTools()+captions+wifi+stats+matches+bar('Écoutes récentes')+(recent.length?table(recent):'<p>Ton historique apparaîtra ici.</p>');
}
function resumeButton(){
  return studio.position>1&&songs.get(studio.last)?.file&&current()?.id!==studio.last?btn('resumeTrack','play','Reprendre à '+duration(studio.position)):'';
}
function profileLine(){
  const t=current();if(!t)return 'Le DJ utilise tes favoris, tes écoutes récentes et les rythmes disponibles.';
  const a=studio.analysis[t.id]||{};
  return [t.title,t.bpm||a.bpm?(t.bpm||a.bpm)+' BPM':'',toneLabel(a.tone)].filter(Boolean).join(' · ');
}
function applyBands(){
  if(!bands)return;
  bands.forEach((v,i)=>v.gain.setTargetAtTime(studio.eq[i],ctx.currentTime,.025));
  preamp.gain.setTargetAtTime(10**(-Math.max(0,...studio.eq)/20),ctx.currentTime,.025);
  if(active)applyLevel(active);
}
function connectSound(o){
  if(!ctx){
    ctx=new AudioContext();
    bands=['lowshelf','peaking','highshelf'].map((type,i)=>{const b=ctx.createBiquadFilter();b.type=type;b.frequency.value=[110,1200,6500][i];b.Q.value=.8;return b});
    preamp=ctx.createGain();
    bands[0].connect(bands[1]).connect(bands[2]).connect(preamp).connect(ctx.destination);applyBands();
  }
  if(ctx.state==='suspended')ctx.resume().catch(()=>{});
  o.node=ctx.createMediaElementSource(o.audio);o.level=ctx.createGain();
  o.low=ctx.createBiquadFilter();o.low.type='lowshelf';o.low.frequency.value=170;
  o.node.connect(o.low).connect(o.level).connect(bands[0]);applyLevel(o);
}
function applyLevel(o){
  if(o?.level)o.level.gain.setTargetAtTime(studio.normalize?studio.analysis[o.track.id]?.gain||1:1,ctx.currentTime,.2);
}
async function analyzeBlob(t,blob){
  if(!t?.file||studio.analysis[t.id]?.phase!=null||!ctx)return;
  try{
    const audio=await ctx.decodeAudioData(await blob.slice(0,10*1024*1024).arrayBuffer());
    const ch=audio.getChannelData(0),rate=audio.sampleRate;
    const start=Math.floor(Math.min(18,Math.max(0,audio.duration-13))*rate);
    const length=Math.floor(Math.min(13,audio.duration)*4000);
    const data=new Int16Array(length);
    for(let i=0;i<length;i++){
      const lo=start+Math.floor(i*rate/4000),hi=Math.min(ch.length,start+Math.floor((i+1)*rate/4000));
      let sum=0;for(let j=lo;j<hi;j++)sum+=ch[j];
      data[i]=Math.max(-32767,Math.min(32767,32767*sum/(hi-lo)));
    }
    studio.analysis[t.id]=analyzePCM(data,start/rate);
    applyLevel(active);if($('tone'))$('tone').textContent=profileLine();persist();
  }catch{}
}
async function preAnalyze(){
  const t=songs.get(queue[forward()]);
  if(!t?.file||studio.analysis[t.id]?.phase!=null||t.id===current()?.id)return;
  try{const r=await fetch('/audio/'+t.file);if(r.ok)await analyzeBlob(t,await r.blob())}catch{}
}
function enrich(t){return {...t,...studio.analysis[t?.id],bpm:t?.bpm||studio.analysis[t?.id]?.bpm}}
function mark(){
  if(!active)return;
  studio.last=current().id;studio.position=active.audio.currentTime||0;
}
function record(){
  stateToPhone();
  const now=performance.now();
  if(!active||active.audio.paused){lastTick=now;return}
  if(deadline && Date.now()>=deadline){endSleep();return}
  const id=current().id;
  if(lastTick)studio.seconds[id]=(studio.seconds[id]||0)+Math.max(0,Math.min(2,(now-lastTick)/1000));
  lastTick=now;
  mark();
  if(now-lastSave>4500){lastSave=now;persist()}
  if($('lyricLine'))karaLine();
}
function endSleep(){
  deadline=0;clearTimeout(sleepHandle);
  if(active&&!online)pause();
  if(tab==='studio')render();
  notify('Minuterie terminée.');
}
function played(t){
  lastTick=performance.now();
  studio.stats[t.id]=(studio.stats[t.id]||0)+1;
  studio.recent=[t.id,...studio.recent.filter(x=>x!==t.id)].slice(0,100);
  mark();persist();if($('tone'))$('tone').textContent=profileLine();
  askWords(t);
  if($('lyricLine'))showKara();
}
let storedWords={};
function askWords(t,force=false){
  if(!t?.file||online||studio.lyrics[t.id]?.length)return;
  storedWords={file:t.file,busy:true,status:studio.autoWords||force?'Recherche des paroles…':'Lecture hors ligne…'};
  const d=active?.audio.duration;
  send('words',{data:t.file,online:!!studio.autoWords||force,force,seconds:Number.isFinite(d)?d:0});
  karaLine();
}
function receivedWords(m){
  if(!m.file||m.file!==current()?.file||online||studio.lyrics[current().id]?.length)return;
  storedWords={file:m.file,text:m.text||'',lines:timedLyrics(m.text||''),status:m.status};
  karaLine();
}
function showKara(){
  if(!current()||online)return notify('Lance un fichier local avant le karaoké.');
  lyricsFor=current().id;
  $('large').classList.add('lyrics');
  $('driver').innerHTML=`<small>${encode(current().title)}</small><small id="wordsStatus" aria-live="polite"></small><h2 id="lyricLine"></h2><p id="afterLine"></p><div id="plainWords" hidden tabindex="0"></div><div class="actions">${btn('retryWords','globe','Rechercher sur LRCLIB','chip')}${btn('importLRC','up','Choisir un fichier .lrc','chip')}</div>`;
  if(storedWords.file!==current().file)askWords(current());
  karaLine();if(!$('large').open)$('large').showModal();
}
function karaLine(){
  if(!$('lyricLine')||!current()||lyricsFor!==current().id)return;
  const manual=studio.lyrics[lyricsFor];
  const found=storedWords.file===current().file?storedWords:{};
  const lines=manual?.length?manual:(found.lines||[]);
  const plain=lines.length?'':(found.text||'');
  const sec=active?.audio.currentTime||0;
  let i=0;while(i<lines.length&&lines[i].s<=sec)i++;
  const message=manual?.length?'Ton fichier LRC':(found.status||'');
  $('wordsStatus').textContent=message+(lines.length?' · Synchronisées':plain?' · Texte simple':'');
  $('lyricLine').textContent=lines[i-1]?.words||(lines.length?'♪':'');
  $('afterLine').textContent=lines[i]?.words||'';
  if($('plainWords').textContent!==plain){$('plainWords').textContent=plain;$('plainWords').scrollTop=0}
  $('plainWords').hidden=!plain;
  document.querySelector('[data-a="retryWords"]').hidden=!!(lines.length||plain||found.busy);
}
$('lrc').onchange=async e=>{
  const id=lyricsFor,f=e.target.files[0];e.target.value='';if(!f)return;
  try{
    if(f.size>250000)throw Error();
    const lines=timedLyrics(await f.text());if(!lines.length)throw Error();
    studio.lyrics[id]=lines;persist();karaLine();
  }catch{$('lyricLine').textContent='Fichier .lrc illisible ou sans repères de temps.'}
};
$('large').onclose=()=>{$('driver').innerHTML='';$('large').classList.remove('lyrics')};
function driverUpdate(){
  if(!$('lyricLine')&&$('large').open)carView();
  $('bigplay').innerHTML=svg(active&&!active.audio.paused?'pause':'play');
}
function studioAction(a){
  action5(a);
  switch(a){
   case 'dj':{
    const ids=JSON.parse(personalDJ(JSON.stringify({db,stats:studio.stats,recent:studio.recent,analysis:studio.analysis})));
    if(!ids.length)return notify('Ajoute tes morceaux à la bibliothèque.');
    shuffle=false;start(ids.map(id=>songs.get(id)));break}
   case 'resumeTrack':{
     const id=studio.last,at=studio.position;
     queue=library.map(t=>t.id);loadAt(queue.indexOf(id),0,at);break}
   case 'dupes':go('lists',{kind:'Suggestion',name:'Doublons possibles',trackIds:JSON.parse(duplicateGroups(JSON.stringify(db))).flat()});break;
   case 'forget':modal('Effacer les écoutes ?','<p>Les MP3 et les playlists seront conservés.</p>',()=>{studio.stats={};studio.seconds={};studio.recent=[];studio.last='';persist();render()},'Effacer');break;
   case 'normal':studio.normalize=!studio.normalize;applyBands();persist();render();break;
   case 'flat':studio.eq=[0,0,0];applyBands();persist();render();break;
   case 'kara':showKara();break;
   case 'autoWords':
    studio.autoWords=!studio.autoWords;persist();render();
    if(!studio.autoWords)send('cancelWords');
    if(current()&&!online)askWords(current());break;
   case 'clearWords':
    modal('Effacer les paroles téléchargées ?','<p>Les fichiers LRC que tu as importés seront conservés.</p>',()=>{if(operation==='paroles')action5('stopTask');send('forgetWords')},'Effacer');break;
   case 'retryWords':if(!storedWords.busy)askWords(current(),true);break;
   case 'importLRC':$('lrc').click();break;
   case 'large':$('large').showModal();driverUpdate();break;
   case 'leave':$('large').close();break;
   case 'share':case 'shareAI':if(!library.length)return notify('Choisis d’abord le dossier de musique.');send('share',{ai:a==='shareAI',data:exportLists()});break;
   case 'stopShare':send('stopShare');break;
   case 'ai':{
     const q=$('query').value.trim();if(!q||ollamaBusy)return notify('Saisis une demande ou attends la fin de la précédente.');
     ollamaBusy=true;send('ollama',{data:q});notify('Demande envoyée à Ollama sur ce PC…');break}
   case 'sleep0':case 'sleep15':case 'sleep30':case 'sleep60':{
     clearTimeout(sleepHandle);const n=Number(a.slice(5));deadline=n?Date.now()+n*60000:0;
     if(n)sleepHandle=setTimeout(endSleep,n*60000);render();break}
  }
}
document.addEventListener('input',e=>{
  if(e.target.dataset.band===undefined)return;
  const i=+e.target.dataset.band;studio.eq[i]=+e.target.value;$('db'+i).textContent=studio.eq[i]+' dB';applyBands();
});
document.addEventListener('change',e=>{if(e.target.dataset.band!==undefined)persist()});
window.addEventListener('pagehide',()=>{mark();persist()});

// Studio 5. All host operations have a bounded lifetime and a request ID.
let commandNumber=0,taskNumber=0,operation='',v5status='',statusAt=0,checking=false,recognizing=false;
const waitingForNative=new Map();
const yieldUI=ms=>new Promise(resolve=>setTimeout(resolve,ms));
function callNative(cmd,data='',value=''){
 const ticket=++commandNumber;
 return new Promise((resolve,reject)=>{
  const timer=setTimeout(()=>{waitingForNative.delete(ticket);reject(Error('Délai dépassé'))},42000);
  waitingForNative.set(ticket,m=>{clearTimeout(timer);waitingForNative.delete(ticket);m.ok?resolve(m.value):reject(Error('Indisponible'))});
  send(cmd,{ticket,data,value});
 });
}
function studioTools(){
 const pres=['Basses','Voix','Concert','Douceur'];
 const extra=bar('Réglages du son et couleurs')+`<div class="box v5">
 <div class="actions">${pres.map((s,i)=>btn('curve'+i,'',s,'chip')).join('')}
 ${btn('storeCurve','plus','Mémoriser') }${studio.myCurve?btn('curve4','wave','Ma courbe','chip'):''}</div>
 <div class="actions"><small>Couleurs</small>${['Pochette','Menthe','Ambre','Lavande'].map((s,i)=>btn('tint'+i,'',s,'chip '+((studio.theme||0)===i?'on':''))).join('')}</div>
 </div>`;
 return extra+bar('Retrouver un titre',btn('version','reload','Vérifier la version · 5.0.0','chip'))+
 `<div class="box v5"><div class="actions">${btn('fragment','search','Par les paroles','primary')}${btn('indexKeys','wave','Analyser mes morceaux')}${btn('around','note','Écouter 6 secondes')}</div>
 <p>Pour reconnaître un morceau à proximité, analyse tes fichiers une fois. Le micro compare l’extrait aux dix premières minutes de chaque titre analysé sur ce PC.</p>
 <div class="actions">${btn('batchAll','lists','Préparer mes paroles')}${btn('stopTask','x','Arrêter','chip')}</div>
 <div id="v5status" role="status">${encode(v5status)}</div></div>`;
}
function status5(s){
 v5status=s;
 if($('v5status'))$('v5status').textContent=s;
}
function stateToPhone(force=false){
 if(!shareCode||shareCode==='waiting')return;
 const now=Date.now();if(!force&&now-statusAt<750)return;statusAt=now;
 const t=!online&&current()?.file?current():null;
 send('pcState',{data:JSON.stringify({id:t?.file||'',position:t?active.audio.currentTime||0:0,
 title:(t?.title||'').slice(0,200),artist:(t?.artist||'').slice(0,200),playing:!!t&&!active.audio.paused})});
}
async function fromPhone(m){
 if(!shareCode||shareCode==='waiting'||online)return;
 if(m.cmd==='handoff'){
  if(!Number.isFinite(m.position)||m.position<0)return;
  const i=library.findIndex(t=>t.file===m.id);if(i<0)return;
  queue=library.map(t=>t.id);await loadAt(i,0,m.position);
 }else if(m.cmd==='pause'&&current()?.file===m.id)pause();
 else if(m.cmd==='toggle')toggle();
 else if(m.cmd==='next')next();
 else if(m.cmd==='prev')prev();
 stateToPhone(true);
}
function remoteVoice(value){
 if($('voiceStatus'))$('voiceStatus').textContent=({play:'Lecture',pause:'Pause',next:'Suivant',prev:'Précédent',fav:'Favori',install:'Vérifie le micro et les langues vocales installées dans Windows.'})[value]||'Commande non reconnue';
 if(online)return;
 if(value==='play'&&(!active||active.audio.paused))toggle();
 if(value==='pause'&&active)pause();
 if(value==='next')next();
 if(value==='prev')prev();
 if(value==='fav'&&current()&&!current().favorite)favorite(current());
}
function carView(){
 const t=current();
 $('driver').innerHTML=`<div class="carNow">${art(t)}<div><div class="carName">${encode(t?.title||'Auralis')}</div><p>${encode(t?.artist||'Lecture locale')}</p>
 <div class="actions">${btn('voiceFR','wave','Parler · FR','primary')}${btn('voiceIT','wave','Parla · IT')}</div>
 <p id="voiceStatus">Lecture · Pause · Suivant · Précédent · Favori</p></div></div>`;
}
let lastColor='';
function updateColors(){
 const t=current(),mode=studio.theme||0;
 const ident=mode+'|'+(t?.file||'');
 if(ident===lastColor)return;
 lastColor=ident;
 if(!document.documentElement)return;
 const paint=c=>document.documentElement.style.setProperty('--mint',c);
 paint(['#7af4c5','#7af4c5','#ffbd76','#cab3ff'][mode]||'#7af4c5');
 if(mode||!t?.artwork||!/^[a-f0-9]{64}$/.test(t.file))return;
 const image=new Image();
 image.onload=()=>{
   if(ident!==lastColor)return;
   try{
    const c=document.createElement('canvas');c.width=c.height=1;
    const g=c.getContext('2d');g.drawImage(image,0,0,1,1);
    const rgb=Array.from(g.getImageData(0,0,1,1).data).slice(0,3),lo=Math.min(...rgb),d=Math.max(...rgb)-lo;
    if(d>6)paint('rgb('+rgb.map(v=>Math.round(115+140*(v-lo)/d)).join(',')+')')
   }catch{}
 };
 image.src='/art/'+t.file;
}
function startWords(items){
 const local=items.filter(t=>t?.file);if(!local.length)return notify('Ajoute des fichiers locaux.');
 modal('Préparer les paroles',`<p>${local.length} titres. Les artistes et titres sans paroles seront recherchés sur LRCLIB. Les textes seront conservés sur ce PC.</p>`,()=>{
  go('studio');longTask('paroles',local);
 },'Commencer')
}
function launchSearch(){
 modal('Retrouver un refrain','<input id="name" class="field" placeholder="Quelques mots des paroles" minlength="2" required><p>Recherche dans les fichiers LRC et les textes enregistrés sur ce PC.</p>',()=>{
  const text=normalizeText($('name').value);if(text.length<2)return false;
  longTask('recherche',library.slice(),text);
 },'Rechercher')
}
function decimate(buffer){
 const length=Math.floor(Math.min(buffer.duration,600)*4000);
 const data=new Int16Array(length),rate=buffer.sampleRate/4000;
 const l=buffer.getChannelData(0),r=buffer.numberOfChannels>1?buffer.getChannelData(1):l;
 for(let i=0;i<length;i++){
  const a=Math.floor(i*rate),end=Math.min(l.length,Math.floor((i+1)*rate));
  let sum=0;for(let j=a;j<end;j++)sum+=l[j]+r[j];
  data[i]=Math.round(Math.max(-32767,Math.min(32767,16383.5*sum/Math.max(1,end-a))));
 }
 return data;
}
async function buildKey(t,decoder,ticket){
 if(await callNative('keyLoad',t.file))return true;
 const r=await fetch('/audio/'+t.file);if(!r.ok)return false;
 const bytes=await r.arrayBuffer();if(bytes.byteLength>180*1024*1024)return false;
 const pcm=decimate(await decoder.decodeAudioData(bytes));
 let key='';
 for(let i=0;i<pcm.length;i+=80000){
  if(ticket!==taskNumber)return false;
  key+=soundKey(pcm.subarray(i,i+80192));await yieldUI(5);
 }
 if(key.length<90)return false;
 return (await callNative('keySave',t.file,key))==='ok'
}
async function longTask(kind,tracks,q=''){
 if(operation)return notify('Une tâche est déjà en cours. Tu peux l’arrêter dans Studio.');
 const token=++taskNumber;
 operation=kind;
 let ok=0,i=0,hits=[],decoder;
 try{
  if(kind==='analyse')decoder=new OfflineAudioContext(1,1,16000);
  for(const t of tracks){
   if(token!==taskNumber)return;
   status5(kind+' · '+(++i)+' / '+tracks.length);
   try{
    if(kind==='analyse'){if(await buildKey(t,decoder,token))ok++;continue}
    const manual=studio.lyrics[t.id]?.map(l=>l.words).join(' ');
    if(kind==='recherche'){
     const text=manual||await callNative('readLyrics',t.file);
     if(normalizeText(text.replace(/\[[^\]\n]{1,32}\]/g,' ')).includes(q))hits.push(t.id);
    }else if(manual||await callNative('batchLyrics',t.file))ok++;
   }catch{}
  }
  if(token!==taskNumber)return;
  if(kind==='recherche'){
   if(hits.length)go('lists',{kind:'Suggestion',name:'Paroles · '+q,detail:'Sur cet ordinateur',trackIds:hits});
   else notify('Aucune correspondance dans les paroles enregistrées.');
   status5(hits.length+' titres trouvés');
  }else{
   status5((kind==='analyse'?'Empreintes':'Paroles disponibles')+' · '+ok+' sur '+tracks.length);notify(v5status)
  }
 }catch{status5('Opération interrompue. Vérifie les fichiers.')}
 finally{if(token===taskNumber)operation=''}
}
async function listenHere(){
 if(recognizing||operation||online)return notify('Termine la tâche ou la lecture en ligne avant l’écoute.');
 recognizing=true;
 let stream,context,source,proc;
 try{
  if(active&&!active.audio.paused)pause();
  stream=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:false,noiseSuppression:false,autoGainControl:false},video:false});
  context=new AudioContext();await context.resume();
  const recording=context.createBuffer(1,context.sampleRate*6,context.sampleRate),channel=recording.getChannelData(0);
  let at=0;
  source=context.createMediaStreamSource(stream);proc=context.createScriptProcessor(4096,1,1);
  proc.onaudioprocess=e=>{
    const a=e.inputBuffer.getChannelData(0);
    const n=Math.min(a.length,channel.length-at);
    if(n){channel.set(a.subarray(0,n),at);at+=n}
  };
  source.connect(proc);proc.connect(context.destination);
  status5('Écoute en cours · 6 secondes');
  await yieldUI(6150);
  stream.getTracks().forEach(x=>x.stop());
  proc.disconnect();source.disconnect();
  if(at<channel.length*.85)throw Error();
  const sample=soundKey(decimate(recording));
  let best=0,nextBest=0,t,n=0;
  for(const row of library){
   const key=await callNative('keyLoad',row.file);if(!key)continue;
   const score=soundScore(key,sample);n++;
   if(score>best){nextBest=best;best=score;t=row}
   else nextBest=Math.max(nextBest,score)
  }
  if(best>.29&&best-nextBest>.055){
   status5('Morceau retrouvé · '+t.title);
   modal('Morceau retrouvé','<h2>'+encode(t.title)+'</h2><p>'+encode(t.artist)+'</p>',()=>start([t]),'Écouter');
  }else status5(n?'Aucune correspondance fiable. Essaie un autre passage.':'Analyse tes morceaux dans Studio avant la première écoute.');
 }catch{status5('Vérifie le micro et les autorisations Windows, puis réessaie.')}
 finally{
  if(stream)stream.getTracks().forEach(x=>x.stop());
  if(context)context.close().catch(()=>{});
  recognizing=false;
 }
}
async function checkVersion(){
 if(checking)return;
 checking=true;
 try{
  const result=await callNative('checkVersion');
  if(result==='ok')notify('Auralis 5.0.0 est à jour.');
  else modal('Nouvelle version disponible','<p>Auralis '+encode(result)+' est disponible sur GitHub.</p>',()=>send('openUpdates'),'Voir sur GitHub');
 }catch{notify('Impossible de joindre GitHub. Vérifie Internet.')}
 finally{checking=false}
}
function action5(a){
 if(/^curve[0-4]$/.test(a)){
  const gain=[[6,-1,2],[-3,5,2],[3,1,4],[2,0,-3],studio.myCurve][+a.slice(-1)];
  if(gain){studio.eq=gain.slice();applyBands();persist();render()}
 }else if(a==='storeCurve'){studio.myCurve=studio.eq.slice();persist();render();notify('Ta courbe est enregistrée.')}
 else if(/^tint[0-3]$/.test(a)){studio.theme=+a.slice(-1);updateColors();persist();render()}
 else if(a==='batchList')startWords(selected?.trackIds.map(id=>songs.get(id))||[]);
 else if(a==='batchAll')startWords(library);
 else if(a==='fragment')launchSearch();
 else if(a==='stopTask'){
  if(operation){if(operation==='paroles')send('cancelWords');operation='';taskNumber++;status5('Tâche arrêtée.')}
 }else if(a==='indexKeys')longTask('analyse',library.slice());
 else if(a==='around')listenHere();
 else if(a==='version')checkVersion();
 else if(a==='voiceFR'||a==='voiceIT'){
  if($('voiceStatus'))$('voiceStatus').textContent='Parle maintenant…';
  send('voice',{data:a==='voiceFR'?'fr':'it'})
 }
}
