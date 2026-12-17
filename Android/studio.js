let config={eq:[0,0,0],normalize:true,...JSON.parse(Device.config?.()||'{}')};
let paired=false,pcTotal=0,lyricsId='',busySamples=new Set();
function journal(){return JSON.parse(Device.journal?.()||'{}')}
function saveSettings(){Device.configure(JSON.stringify(config))}
function band(i,el){config.eq[i]=+el.value;$('db'+i).textContent=el.value+' dB';saveSettings()}
function journalResume(){
 const h=journal(),song=lookup.get(h.last);
 if(h.pos<1000||!song?.file||h.last===active.id)return '';
 return `<button class="wide resume" onclick="resumeOne()">▶ Reprendre · ${esc(song.title)} · ${time(h.pos)}</button>`;
}
function resumeOne(){
 const h=journal();selection=all;const n=all.findIndex(t=>t.id===h.last);
 if(n<0)return;
 play(n,h.pos);go(4);
}
function copies(){
 const groups=JSON.parse(duplicateGroups(JSON.stringify(db)));
 return groups.flat();
}
function studioView(){
 const h=journal(),plays=Object.values(h.stats||{}).reduce((a,b)=>a+b,0);
 const total=Object.values(h.seconds||{}).reduce((a,b)=>a+b,0);
 const artists=new Map();
 for(const [id,n] of Object.entries(h.seconds||{})){
  const name=lookup.get(id)?.artist||'Artiste inconnu';artists.set(name,(artists.get(name)||0)+n);
 }
 const topArtists=Array.from(artists).sort((a,b)=>b[1]-a[1]).slice(0,5).map(([k,v])=>`<p>${esc(k)} · ${time(v*1000)}</p>`).join('');
 const dup=copies().length;
 const end=Number(Device.deadline?.()||0);
 const now=db.analysis?.[active.id];
 return `<div class="row"><button onclick="go(0)">‹ Retour</button><h2>Studio</h2></div>
 ${journalResume()}
 <section><b>Écoute locale</b>
 <p>Le DJ utilise ton historique, tes favoris et les rythmes disponibles.</p>
 <div class="row"><button class="primary" onclick="dj()">DJ personnel</button><button onclick="large()">Mode voiture</button></div>
 <button class="wide" onclick="kara()">Paroles · Karaoké</button></section>
 <section><b>Égaliseur</b><p>${active.eq===false?'Égaliseur indisponible sur cette sortie.':now?[now.bpm?now.bpm+' BPM':'',toneLabel(now.tone)].filter(Boolean).join(' · '):'Pour les morceaux de cet appareil'}</p>
 ${['Basses','Voix','Aigus'].map((name,i)=>`<label class="row"><small class="fix">${name}</small><input type="range" min="-9" max="9" value="${config.eq[i]}" oninput="band(${i},this)"><small class="fix" id="db${i}">${config.eq[i]} dB</small></label>`).join('')}
 <div class="row"><button class="${config.normalize?'on':''}" onclick="config.normalize=!config.normalize;saveSettings();draw()">Volume équilibré</button><button onclick="config.eq=[0,0,0];saveSettings();draw()">Réinitialiser</button></div></section>
 <section><b>Studio 5</b>
 <div class="v5grid"><button onclick="audioMenu()">Préréglages EQ</button><button onclick="themes()">Couleurs</button><button onclick="recognition()">Reconnaître</button><button onclick="findWords()">Paroles du refrain</button></div>
 <button class="wide" onclick="Plus.update();this.textContent='Vérification…'">Mises à jour · 5.0.0</button></section>
 ${lyricPrefs()}
 <section><b>Minuterie de sommeil</b><div class="row">${[15,30,60].map(n=>`<button onclick="Device.timer(${n});draw()">${n} min</button>`).join('')}</div>
 ${end>Date.now()?`<button class="wide" onclick="Device.timer(0);draw()">Annuler l’arrêt de ${new Date(end).toLocaleTimeString()}</button>`:''}</section>
 <section><b>Transfert Wi-Fi</b>${paired?`<p>${pcTotal} titres sur le PC. Les originaux restent en place.</p>
 <button class="wide" onclick="remotePC()">Télécommande et reprise PC</button>
 <button class="wide primary" onclick="syncPC(true)">Copier les nouveautés et les listes</button>
 <button class="wide" onclick="syncPC(false)">Importer uniquement les listes</button>
 <button class="wide" onclick="pushLists()">Proposer mes listes au PC</button>
 <button class="wide" onclick="Device.sync('stop','')">Déconnecter</button>`:`<p>Sur le PC, ouvre Studio puis Partager en Wi-Fi. Reste sur le même réseau.</p>
 <button class="wide primary" onclick="Device.scan()">Scanner le QR code du PC</button>`}</section>
 <section><b>${plays} lectures · ${time(total*1000)}</b>${topArtists}
 <button class="wide" onclick="recentList()">Écoutes récentes</button>
 <button class="wide" onclick="forgetList()">Effacer l’historique et les statistiques</button></section>
 <section><b>Doublons possibles · ${dup}</b><p>Les copies identiques sont regroupées. Les autres enregistrements du même titre peuvent être comparés sans les effacer.</p>${dup?'<button onclick="checkCopies()">Comparer</button>':''}</section>`;
}
function forgetList(){dialog('<p>Effacer l’historique et les statistiques de cet appareil ?</p><button onclick="Device.forget();closeMenu();setTimeout(draw,250)">Effacer</button>')}
function recentList(){go(6,{name:'Écoutes récentes',detail:'Historique local',trackIds:journal().recent||[]})}
function checkCopies(){go(6,{name:'Versions à comparer',detail:'Même titre et artiste',trackIds:copies()})}
function dj(){
 const h=journal();
 const ids=JSON.parse(personalDJ(JSON.stringify({db,stats:h.stats||{},recent:h.recent||[],analysis:db.analysis||{}})));
 if(!ids.length)return dialog('Ajoute tes morceaux à la bibliothèque.');
 go(2,{name:'DJ personnel',detail:'D’après tes goûts',trackIds:ids});play(-1)
}
function large(){
 if(!active.id&&all.length){selection=all;play(0)}
 dialog(`<div id="large"><small>MODE VOITURE · GRANDES COMMANDES</small><img id="bigCover" alt="" hidden><h2 id="bigTitle"></h2>
 <div class="row"><button onclick="ctrl('prev')" aria-label="Précédent">⏮</button><button id="bigPlay" class="primary" onclick="ctrl('toggle')">▶</button><button onclick="ctrl('next')" aria-label="Suivant">⏭</button></div>
 <div class="row"><button class="voice" onclick="Plus.voice('fr-FR')">Parler · FR</button><button class="voice" onclick="Plus.voice('it-IT')">Parla · IT</button></div>
 <p id="spoken">Lecture, pause, suivant, précédent, favori. Utilise le service vocal du téléphone.</p></div>`);palette();updateStudio();
}
let wordsKey='',wordsData={},wordsLines=[];
function lyricPrefs(){
 const on=Device.autoLyrics?.()??true;
 return `<section><b>Paroles hors ligne</b>
 <p>Pour les titres sans paroles, seuls le titre et l’artiste sont envoyés à LRCLIB. Les textes trouvés restent sur ce téléphone.</p>
 <button class="wide ${on?'on':''}" onclick="Device.toggleLyrics(${!on});draw()">Paroles automatiques · ${on?'Oui':'Non'}</button>
 <button class="wide" onclick="prepareWords(true)">Préparer les paroles de mes titres</button>
 <p class="v5status" id="batchMsg">${esc(batchText)}</p>
 <button class="wide" onclick="clearWords()">Effacer les textes LRCLIB</button></section>`;
}
function clearWords(){
 dialog('<p>Effacer uniquement les paroles téléchargées sur ce téléphone ? Les fichiers LRC importés resteront disponibles.</p><button onclick="batchNo++;batchText=\'\';Device.eraseLyrics();closeMenu();draw()">Effacer</button>');
}
function retryWords(){
 const t=lookup.get(active.id);
 if(!t)return;
 Device.tryLyrics(t.id,t.title||'',t.artist||'',Math.round(active.d||t.duration*1000||0));wordsKey='';updateStudio();
}
function karaokeControls(){
 return `<button id="tryWords" class="wide primary" onclick="retryWords()">Rechercher sur LRCLIB</button>
 <button class="wide" onclick="lyricsId=active.id;Device.choose(4)">Importer un fichier .lrc</button>`;
}
function kara(){
 if(!active.id)return dialog('Lance un fichier audio avant d’afficher les paroles.');
 wordsKey='';
 dialog('<small id="lyricTitle"></small><small id="wordsStatus"></small><h2 id="lyricLine"></h2><p id="afterLine"></p><div id="plainWords" hidden></div>'+karaokeControls());updateStudio()
}
function lyricsLoaded(raw){
 const lines=timedLyrics(raw);
 if(!lines.length)return dialog('Pas de repères de temps dans ce fichier.');
 db.lrc=db.lrc||{};db.lrc[lyricsId]=lines;save();Device.manualLyrics(lyricsId);kara();
}
function updateStudio(){
 if($('bigTitle')){$('bigTitle').textContent=lookup.get(active.id)?.title||'Sélectionne un titre';$('bigPlay').textContent=active.on?'Ⅱ':'▶'}
 if($('lyricLine')&&$('menu').style.display==='flex'){
  const id=active.id,key=id+'|'+Device.lyricsVersion();
  if(key!==wordsKey){
   wordsKey=key;
   const own=db.lrc?.[id];
   wordsData=own?.length?{status:'Fichier LRC personnel · Hors ligne'}:JSON.parse(Device.cachedLyrics(id));
   wordsLines=own?.length?own:timedLyrics(wordsData.text||'');
   $('lyricTitle').textContent=lookup.get(id)?.title||'';
   $('wordsStatus').textContent=wordsData.status||'';
   const plain=!wordsLines.length&&!!wordsData.text;
   $('plainWords').hidden=!plain;
   $('plainWords').textContent=plain?wordsData.text:'';
   $('plainWords').scrollTop=0;
   $('tryWords').hidden=!!(wordsData.text||own?.length);
   $('tryWords').disabled=(wordsData.status||'').includes('Recherche sur');
   $('lyricLine').hidden=$('afterLine').hidden=plain||!wordsLines.length;
  }
  let i=0;while(i<wordsLines.length&&wordsLines[i].s<=active.t/1000)i++;
  $('lyricLine').textContent=wordsLines[i-1]?.words||'♪';
  $('afterLine').textContent=wordsLines[i]?.words||'';
 }
}

function pcState(total,on){pcTotal=total;paired=on;go(6)}
function syncPC(audio){Device.sync(audio?'audio':'lists',JSON.stringify(all.map(t=>t.id)))}
function pushLists(){
 const tracks=db.tracks.map(({file,artwork,cover,lyrics,group,media,...t})=>t);
 Device.sync('send',JSON.stringify({auralisVersion:3,tracks,playlists:db.playlists,automix:db.automix}));
}
function suggest(q,hints){
 const ids=JSON.parse(recommend(JSON.stringify({db,query:q,hints})));
 if(!ids.length)return dialog('Aucun morceau correspondant.');
 go(2,{name:q,detail:hints?'Sélection avec Ollama':'Sélection locale',trackIds:ids})
}
function requestSample(id){
 if(!id||db.analysis?.[id]?.phase!=null||busySamples.has(id)||!Device.sample)return;
 busySamples.add(id);Device.sample(id)
}
function sampled(id,base){
 const buf=atob(base),pcm=new Int16Array(buf.length/2);
 for(let i=0;i<pcm.length;i++)pcm[i]=buf.charCodeAt(2*i)|buf.charCodeAt(2*i+1)<<8;
 const a=analyzePCM(pcm,lookup.get(id)?.duration>32?18:0);
 db.analysis=db.analysis||{};db.analysis[id]=a;Device.sound(id,a.gain,a.bpm,a.tone,a.phase??-1);
 Device.save(JSON.stringify(db));busySamples.delete(id);
}

let artData='',artColor='',batchNo=0,batchText='',fingerQueue=null,hitId='';
const waitFor=ms=>new Promise(resolve=>setTimeout(resolve,ms));
function newVersion(v){
 if(page===6)draw();
 if(v==='ok')return dialog('<h3>Auralis 5.0.0 est à jour</h3>');
 dialog(v?'<h3>Version '+esc(v)+' disponible</h3><button onclick="Plus.releases()">Voir sur GitHub</button>':'<p>Vérification impossible. Réessaie avec Internet.</p>');
}
function audioMenu(){
 dialog('<h3>Préréglages</h3><div class="v5grid">'+['Basses profondes','Voix claires','Concert','Douceur','Neutre',...(config.mine?['Ma courbe']:[])].map((s,i)=>'<button onclick="preset('+i+')">'+s+'</button>').join('')+'</div><button class="wide" onclick="config.mine=config.eq.slice();saveSettings();closeMenu()">Mémoriser mes réglages</button>')
}
function preset(i){
 config.eq=[[6,-1,2],[-3,5,2],[3,1,4],[2,0,-3],[0,0,0],config.mine][i].slice();saveSettings();closeMenu();draw()
}
function themes(){
 dialog('<h3>Couleurs</h3><div class="v5grid">'+['Pochette','Menthe','Ambre','Lavande'].map((s,i)=>'<button onclick="config.theme='+i+';palette();saveSettings();closeMenu()">'+s+'</button>').join('')+'</div>')
}
function palette(){
 const color=[artColor||'#68efc7','#68efc7','#ffbe70','#cfadff'][config.theme||0];
 document.body.style.setProperty('--m',color);
 if($('bigCover')){$('bigCover').hidden=!artData;if(artData)$('bigCover').src=artData}
}
function setArt(id,data){
 if(id!==active.id)return;
 artData=data;artColor='';palette();if(!data)return;
 const image=new Image();
 image.onload=()=>{
  if(active.id!==id)return;
  const c=document.createElement('canvas');c.width=c.height=1;
  const g=c.getContext('2d');g.drawImage(image,0,0,1,1);
  const a=Array.from(g.getImageData(0,0,1,1).data).slice(0,3),lo=Math.min(...a),d=Math.max(...a)-lo;
  if(d>6)artColor='rgb('+a.map(v=>Math.round(115+140*(v-lo)/d)).join(',')+')';
  palette()
 };image.src=data;
}
function voiceResult(value){
 const q=normalizeText(value);
 let ok=true;
 if(/suivant|prossim|avanti/.test(q))ctrl('next');
 else if(/preced|indietro/.test(q)){ctrl('seek',0);ctrl('prev')}
 else if(/pause|pausa|stop/.test(q)){if(active.on)ctrl('toggle')}
 else if(/lecture|joue|reprend|riprendi|riproduci/.test(q)){if(!active.on)ctrl('toggle')}
 else if(/favori|preferit/.test(q)){const t=lookup.get(active.id);if(t){t.favorite=true;save()}}
 else ok=false;
 if($('spoken'))$('spoken').textContent=ok?value:'Commande non reconnue';
}
function findWords(){
 dialog('<h3>Retrouver un refrain</h3><input id="fragment" placeholder="Quelques mots des paroles"><button class="primary wide" onclick="matchWords()">Chercher sur ce téléphone</button><p id="matchesNote"></p>')
}
async function matchWords(){
 const q=normalizeText($('fragment').value);if(q.length<2)return;
 let ids=[],n=0;
 for(const t of all){
  if(!$('fragment')||$('menu').style.display!=='flex')return;
  const source=db.lrc?.[t.id]?.map(l=>l.words).join(' ')||JSON.parse(Device.cachedLyrics(t.id)).text||'';
  if(normalizeText(source.replace(/\[[^\]\n]{1,32}\]/g,' ')).includes(q))ids.push(t.id);
  if(++n%20===0){$('matchesNote').textContent=n+' titres parcourus';await waitFor(8)}
 }
 if(ids.length){closeMenu();go(2,{name:'Paroles · '+q,detail:'Titres trouvés hors ligne',trackIds:ids})}
 else if($('matchesNote'))$('matchesNote').textContent='Aucun résultat dans les paroles enregistrées.'
}
function prepareWords(every=false){
 if(batchText.startsWith('Préparation'))return dialog('<p>'+esc(batchText)+'</p><button onclick="batchNo++;batchText=\'Arrêt demandé\';closeMenu();draw()">Arrêter</button>');
 const count=(every?all:selection).filter(t=>t.file).length;
 if(!count)return dialog('Ajoute un fichier local.');
 dialog('<h3>Préparer les paroles</h3><p>'+count+' titres. Seuls les artistes et titres manquants seront envoyés à LRCLIB. Garde Auralis ouvert.</p><button class="primary" onclick="startBatch('+(every?'all':'selection')+')">Commencer</button>')
}
function showBatch(){
 for(const id of ['batchMsg','batchSheet'])if($(id))$(id).textContent=batchText
}
async function startBatch(items){
 const batch=++batchNo,local=items.filter(t=>t.file);
 dialog('<p id="batchSheet"></p><button onclick="batchNo++;batchText=\'Préparation arrêtée\';showBatch();closeMenu()">Arrêter</button>');
 let n=0,ok=0;
 for(const t of local){
  if(batch!==batchNo)return;
  batchText='Préparation · '+(++n)+' / '+local.length;showBatch();
  if(db.lrc?.[t.id]?.length){ok++;continue}
  let x=JSON.parse(Device.cachedLyrics(t.id));
  if(!x.text&&!(x.retry>Date.now())){
   Device.tryLyrics(t.id,t.title||'',t.artist||'',Math.round(1000*t.duration)||0);
   for(let j=0;j<90;j++){
    await waitFor(300);
    if(batch!==batchNo)return;
    x=JSON.parse(Device.cachedLyrics(t.id));
    if(!x.status?.includes('Recherche sur'))break
   }
   if(x.status?.includes('demande une pause'))break;
   await waitFor(1700)
  }
  if(x.text)ok++;
  if(n%20===0)await waitFor(10)
 }
 if(batch===batchNo){
  batchText='Paroles disponibles · '+ok+' sur '+local.length;
  if($('batchSheet'))$('sheet').innerHTML='<p id="batchSheet"></p><button onclick="closeMenu()">Fermer</button>';
  showBatch()
 }
}
function recognition(){
 dialog(`<h3>Reconnaissance locale</h3><p>Prépare tes MP3 une seule fois. L’appli reconnaît les dix premières minutes de chaque titre. Garde-la ouverte.</p>
 <button class="wide" id="makeKeys" onclick="makeKeys()">${fingerQueue?'Arrêter l’analyse':'Analyser mes fichiers'}</button>
 <button class="wide primary" onclick="if(!fingerQueue)Plus.record()">Écouter 6 secondes</button>
 <p id="soundNote">L’écoute met la musique en pause et reste sur ce téléphone.</p><div id="soundHit"></div>`);
}
function soundNote(s){if($('soundNote'))$('soundNote').textContent=s}
function makeKeys(){
 if(fingerQueue){fingerQueue.cancel=true;return}
 fingerQueue={items:all.slice(),i:0,ok:0};$('makeKeys').textContent='Arrêter l’analyse';nextKey()
}
function nextKey(){
 const f=fingerQueue;if(!f)return;
 if(f.cancel||f.i>=f.items.length){
  soundNote(f.ok+' sur '+f.items.length+' fichiers prêts');
  fingerQueue=null;if($('makeKeys'))$('makeKeys').textContent='Analyser mes fichiers';return
 }
 const id=f.items[f.i++].id;
 soundNote('Analyse · '+f.i+' / '+f.items.length);
 if(Plus.key(id)){f.ok++;setTimeout(nextKey,5)}else Plus.decode(id)
}
function asPCM(s){
 const raw=atob(s),x=new Int16Array(raw.length/2);
 for(let i=0;i<x.length;i++)x[i]=raw.charCodeAt(2*i)|raw.charCodeAt(2*i+1)<<8;
 return x
}
async function decodedKey(id,len){
 let data='',left=new Int16Array(0);
 try{
  for(let i=0;i<len;i+=128000){
   if(fingerQueue.cancel)break;
   const part=asPCM(Plus.slice(i)),both=new Int16Array(left.length+part.length);
   both.set(left);both.set(part,left.length);
   const v=soundKey(both);data+=v;left=both.slice(v.length/3*320);await waitFor(4)
  }
  if(Plus.keep(id,fingerQueue.cancel?'':data))fingerQueue.ok++;
 }finally{setTimeout(nextKey,5)}
}
async function captured(raw){
 if(!raw)return soundNote('Écoute interrompue ou micro indisponible.');
 const sample=soundKey(asPCM(raw));let first=0,second=0,n=0,hit;
 if($('soundHit'))$('soundHit').innerHTML='';
 for(const t of all){
  const key=Plus.key(t.id);if(!key)continue;
  const score=soundScore(key,sample);
  if(score>first){second=first;first=score;hit=t}else if(score>second)second=score;
  if(++n%7===0){soundNote('Comparaison · '+n);await waitFor(5)}
 }
 if(first<.29||first-second<.055)return soundNote(n?'Aucune correspondance fiable. Essaie un autre passage.':'Analyse tes morceaux avant la première écoute.');
 hitId=hit.id;soundNote('Morceau retrouvé');
 if($('soundHit'))$('soundHit').innerHTML='<button class="wide" onclick="launchHit()">▶ '+esc(hit.title)+' · '+esc(hit.artist)+'</button>';
}
function launchHit(){const t=lookup.get(hitId);if(t){closeMenu();selection=[t];play(0);go(4)}}
function remotePC(){
 dialog(`<h3>Télécommande PC</h3><p id="pcNow"></p><div class="row"><button onclick="remote('prev')">⏮</button><button class="primary" onclick="remote('toggle')">Lecture / pause</button><button onclick="remote('next')">⏭</button></div>
 <button class="wide" onclick="remote('take')">Continuer sur ce téléphone</button>
 <button class="wide" onclick="remote('handoff')">Continuer sur le PC</button>
 <button class="wide" onclick="remote('read')">Actualiser</button>`);remote('read')
}
function remote(action){
 if(action==='handoff'&&!active.id)return $('pcNow').textContent='Lance un fichier sur le téléphone.';
 Plus.pc(action,active.id||'',(active.t||0)/1000);
}
function pcAnswer(action,json){
 const state=JSON.parse(json);
 if($('pcNow'))$('pcNow').textContent=state.title?state.title+' · '+time(1000*state.position):'Aucune lecture sur le PC.';
 if(action==='handoff'){
  if(state.playing&&state.id===active.id){if(active.on)ctrl('toggle')}
  else if($('pcNow'))$('pcNow').textContent='Lecture non confirmée. Vérifie que le même MP3 est sur le PC.';
 }
 if(action==='take'){
  const pos=all.findIndex(t=>t.id===state.id);
  if(pos<0){if($('pcNow'))$('pcNow').textContent='Copie d’abord le morceau sur ce téléphone.';return}
  const before=selection;selection=all;play(pos,Math.round(1000*state.position));selection=before;
  setTimeout(()=>{if(active.id===state.id&&active.on)Plus.pc('pause',state.id,0)},1100)
 }
}
