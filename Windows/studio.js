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
    <div class="actions" style="margin-top:16px">${btn('dj','spark','DJ personnel','primary')}${resume}${btn('large','external','Grandes commandes')}${btn('kara','note','Paroles · Karaoké')}</div>
    <p id="tone" style="margin-bottom:0">${encode(profileLine())}</p></div>`;
  const sound=bar('Son et sommeil',btn('flat','reload','Réinitialiser le son','chip'))+
    `<div class="box">
    <div class="eqgrid">${['Basses','Voix','Aigus'].map((name,i)=>`<label class="eq">${name} <span id="db${i}">${studio.eq[i]} dB</span><input type="range" min="-9" max="9" value="${studio.eq[i]}" step="1" data-band="${i}"></label>`).join('')}</div>
    <div class="actions">${btn('normal','wave',studio.normalize?'Volume équilibré':'Équilibrer le volume',studio.normalize?'chip on':'chip')}
    <small>Arrêt automatique</small>${[15,30,60].map(n=>btn('sleep'+n,'time',n+' min','chip')).join('')}
    ${deadline?btn('sleep0','x','Annuler · '+new Date(deadline).toLocaleTimeString('fr',{hour:'2-digit',minute:'2-digit'}),'chip on'):''}</div></div>`;
  const wifi=bar('Transfert Wi-Fi')+`<div class="setting row"><div>
    <h3>${shareCode?'Scanner depuis le téléphone':'Musique, favoris et playlists'}</h3>
    <p>${shareCode==='waiting'?'Lecture du dossier en cours…':shareCode?'Garde ce QR code privé. Le partage s’arrête dans une heure au plus tard. Relance-le après avoir modifié tes listes.':'Active le partage sur ton réseau privé puis scanne le QR code dans Auralis sur ton téléphone.'}</p>
    <div class="actions" style="margin-top:14px">${shareCode?btn('stopShare','x','Arrêter le partage'):btn('share','globe','Partager en Wi-Fi','primary')+btn('shareAI','spark','Avec Ollama')}</div>
    </div>${shareCode&&shareCode!=='waiting'?'<img alt="Code d’association privé" width="246" src="data:image/png;base64,'+encode(shareCode)+'">':''}</div>`;
  const stats=bar('Statistiques',btn('forget','x','Effacer les écoutes','chip'))+`<div class="box"><h2>${plays} lectures · ${Math.floor(total/3600)} h ${Math.floor(total/60)%60} min ${Math.floor(total%60)} s</h2><p>Artistes les plus écoutés</p>${summary}</div>`;
  const matches=bar('Doublons possibles')+(similar.length?`<div class="box"><p>Même titre et même artiste. Compare les enregistrements avant de trier tes fichiers. Les copies identiques sont déjà regroupées.</p>${btn('dupes','lists','Comparer '+count(similar.length))}</div>`:'<p>Les copies identiques sont regroupées. Aucun autre doublon repéré.</p>');
  const captions=bar('Paroles hors ligne')+`<div class="setting">
    <p>Pour les morceaux sans paroles, Auralis envoie le titre et l’artiste à LRCLIB. Les paroles trouvées restent sur ce PC.</p>
    <div class="actions" style="margin-top:14px">${btn('autoWords','note',studio.autoWords?'Paroles automatiques · Oui':'Paroles automatiques · Non',studio.autoWords?'chip on':'chip')}${btn('clearWords','x','Effacer les téléchargements','chip')}</div></div>`;
  return panel+sound+captions+wifi+stats+matches+bar('Écoutes récentes')+(recent.length?table(recent):'<p>Ton historique apparaîtra ici.</p>');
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
  o.node.connect(o.level).connect(bands[0]);applyLevel(o);
}
function applyLevel(o){
  if(o?.level)o.level.gain.setTargetAtTime(studio.normalize?studio.analysis[o.track.id]?.gain||1:1,ctx.currentTime,.2);
}
async function analyzeBlob(t,blob){
  if(!t?.file||studio.analysis[t.id]||!ctx)return;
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
    studio.analysis[t.id]=analyzePCM(data);
    applyLevel(active);if($('tone'))$('tone').textContent=profileLine();persist();
  }catch{}
}
async function preAnalyze(){
  const t=songs.get(queue[forward()]);
  if(!t?.file||studio.analysis[t.id]||t.id===current()?.id)return;
  try{const r=await fetch('/audio/'+t.file);if(r.ok)await analyzeBlob(t,await r.blob())}catch{}
}
function enrich(t){return {...t,...studio.analysis[t?.id],bpm:t?.bpm||studio.analysis[t?.id]?.bpm}}
function mark(){
  if(!active)return;
  studio.last=current().id;studio.position=active.audio.currentTime||0;
}
function record(){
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
  if(!$('lyricLine'))$('driver').textContent=current()?.title||'Auralis';
  $('bigplay').innerHTML=svg(active&&!active.audio.paused?'pause':'play');
}
function studioAction(a){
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
    modal('Effacer les paroles téléchargées ?','<p>Les fichiers LRC que tu as importés seront conservés.</p>',()=>send('forgetWords'),'Effacer');break;
   case 'retryWords':if(!storedWords.busy)askWords(current(),true);break;
   case 'importLRC':$('lrc').click();break;
   case 'large':driverUpdate();$('large').showModal();break;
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
