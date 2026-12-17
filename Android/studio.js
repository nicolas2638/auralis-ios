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
 <div class="row"><button class="primary" onclick="dj()">DJ personnel</button><button onclick="large()">Grandes commandes</button></div>
 <button class="wide" onclick="kara()">Paroles · Karaoké</button></section>
 <section><b>Égaliseur</b><p>${active.eq===false?'Égaliseur indisponible sur cette sortie.':now?[now.bpm?now.bpm+' BPM':'',toneLabel(now.tone)].filter(Boolean).join(' · '):'Pour les morceaux de cet appareil'}</p>
 ${['Basses','Voix','Aigus'].map((name,i)=>`<label class="row"><small class="fix">${name}</small><input type="range" min="-9" max="9" value="${config.eq[i]}" oninput="band(${i},this)"><small class="fix" id="db${i}">${config.eq[i]} dB</small></label>`).join('')}
 <div class="row"><button class="${config.normalize?'on':''}" onclick="config.normalize=!config.normalize;saveSettings();draw()">Volume équilibré</button><button onclick="config.eq=[0,0,0];saveSettings();draw()">Réinitialiser</button></div></section>
 ${lyricPrefs()}
 <section><b>Minuterie de sommeil</b><div class="row">${[15,30,60].map(n=>`<button onclick="Device.timer(${n});draw()">${n} min</button>`).join('')}</div>
 ${end>Date.now()?`<button class="wide" onclick="Device.timer(0);draw()">Annuler l’arrêt de ${new Date(end).toLocaleTimeString()}</button>`:''}</section>
 <section><b>Transfert Wi-Fi</b>${paired?`<p>${pcTotal} titres sur le PC. Les originaux restent en place.</p>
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
 dialog('<div id="large"><small>GRANDES COMMANDES</small><h2 id="bigTitle"></h2><div class="row"><button onclick="ctrl(\'prev\')">⏮</button><button id="bigPlay" class="primary" onclick="ctrl(\'toggle\')">▶</button><button onclick="ctrl(\'next\')">⏭</button></div></div>');updateStudio();
}
let wordsKey='',wordsData={},wordsLines=[];
function lyricPrefs(){
 const on=Device.autoLyrics?.()??true;
 return `<section><b>Paroles hors ligne</b>
 <p>Pour les titres sans paroles, seuls le titre et l’artiste sont envoyés à LRCLIB. Les textes trouvés restent sur ce téléphone.</p>
 <button class="wide ${on?'on':''}" onclick="Device.toggleLyrics(${!on});draw()">Paroles automatiques · ${on?'Oui':'Non'}</button>
 <button class="wide" onclick="clearWords()">Effacer les textes LRCLIB</button></section>`;
}
function clearWords(){
 dialog('<p>Effacer uniquement les paroles téléchargées sur ce téléphone ? Les fichiers LRC importés resteront disponibles.</p><button onclick="Device.eraseLyrics();closeMenu();draw()">Effacer</button>');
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
 if(!id||db.analysis?.[id]||busySamples.has(id)||!Device.sample)return;
 busySamples.add(id);Device.sample(id)
}
function sampled(id,base){
 const buf=atob(base),pcm=new Int16Array(buf.length/2);
 for(let i=0;i<pcm.length;i++)pcm[i]=buf.charCodeAt(2*i)|buf.charCodeAt(2*i+1)<<8;
 const a=analyzePCM(pcm);
 db.analysis=db.analysis||{};db.analysis[id]=a;Device.sound(id,a.gain,a.bpm,a.tone);
 Device.save(JSON.stringify(db));busySamples.delete(id);
}
