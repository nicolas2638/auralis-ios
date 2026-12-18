(()=>{
'use strict';
const $=id=>document.getElementById(id);
const send=(cmd,props={})=>window.chrome.webview.postMessage({cmd,...props});
const encode=v=>String(v??'').replace(/[<>"'&]/g,c=>({'<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;','&':'&amp;'}[c]));
const glyphs={
 library:'M4 4v16 M9 4v16 M14 5l5 15',
 heart:'M20 5.5C17.9 3.3 14.2 4 12 6.7 9.8 4 6.1 3.3 4 5.5c-4.9 5.1 1.4 10.1 8 15 6.6-4.9 12.9-9.9 8-15Z',
 spark:'M10 3c1.3 6.3 2 7 8 8-6 1.2-6.7 2-8 9-1.2-7-2-7.8-8-9 6-1 6.8-1.7 8-8Zm9-1v5m-2.5-2.5h5M19 16v5m-2.5-2.5h5',
 globe:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M2 12h20M12 2c-6 5-6 15 0 20 6-5 6-15 0-20Z',
 lists:'M3 5h16M3 10h10M3 15h6m10-5v8a3 2.5 0 1 1-3-2.5h3m0-5.5 3 1',
 folder:'M3 19V5a1 1 0 0 1 1-1h5l2 3h9a1 1 0 0 1 1 1v11a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1ZM3 10h18',
 gear:'M4 6h3m4 0h9M4 12h9m4 0h3M4 18h3m4 0h9M11 6a2 2 0 1 1-4 0 2 2 0 1 1 4 0m6 6a2 2 0 1 1-4 0 2 2 0 1 1 4 0m-6 6a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
 search:'M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0ZM16 16l5 5',
 plus:'M12 4v16M4 12h16',x:'M5 5l14 14m0-14L5 19',
 reload:'M20 10a8.4 8.4 0 1 0 0 5m0-11v6h-6',
 external:'M14 4h6v6M20 4l-9 9M9 5H5a1 1 0 0 0-1 1v13a1 1 0 0 0 1 1h13a1 1 0 0 0 1-1v-5',
 store:'M4 8h16l1 13H3L4 8Zm4 2V7a4 4 0 0 1 8 0v3',
 prev:'M5 4h2v16H5zM19 4v16L8 12Z',next:'M17 4h2v16h-2zM5 4v16l11-8Z',play:'M6 4v16l14-8Z',pause:'M6 4h4v16H6zM14 4h4v16h-4z',
 repeat:'M20 10V8c0-2-1-3-3-3H4m3-3L4 5l3 3m-3 6v2c0 2 1 3 3 3h13m-3-3 3 3-3 3',
 shuffle:'M3 6h2c5 0 7 12 12 12h4m-3-3 3 3-3 3M3 18h2c2 0 3-2 4-3m5-6c1-2 2-3 4-3h3m-3-3 3 3-3 3',
 wave:'M3 10v4m4-8v12m5-15v18m5-14v10m4-7v4',
 sound:'M3 9h4l5-4v14l-5-4H3ZM16 8q3 4 0 8m3-11q6 7 0 14',
 mute:'M3 9h4l5-4v14l-5-4H3ZM16 9l6 6m0-6-6 6',
 note:'M9 17V6l11-3v12M9 17a3.5 3 0 1 1-7 0 3.5 3 0 1 1 7 0Zm11-2a3.5 3 0 1 1-7 0 3.5 3 0 1 1 7 0Z',
 right:'M9 5l7 7-7 7',time:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 6v6l4 2',
 save:'M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4',up:'M12 15V3m-5 5 5-5 5 5M4 16v4h16v-4',
 minus:'M5 12h14',edit:'M4 16v4h4L21 7l-4-4L4 16ZM14 6l4 4'
};
const svg=n=>`<svg class="i-${n}" viewBox="0 0 24 24" fill="${['play','pause','next','prev'].includes(n)?'currentColor':'none'}" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${glyphs[n]}"/></svg>`;
document.querySelectorAll('[data-i]').forEach(x=>x.insertAdjacentHTML('afterbegin',svg(x.dataset.i)));
const tool=(a,icon,title,i='',cls='')=>`<button data-a="${a}" data-id="${encode(i)}" title="${encode(title)}" aria-label="${encode(title)}" class="icon ${cls}">${svg(icon)}</button>`;
const btn=(a,icon,text,style='secondary')=>`<button class="${style}" data-a="${a}">${icon?svg(icon):''}${encode(text)}</button>`;
const colors=['','purple','blue','rose','sand'];
const tile=(icon,color)=>`<span class="tile ${color}">${svg(icon)}</span>`;
const card=(a,icon,color,title,desc,i='')=>`<button class="card" data-a="${a}" data-id="${encode(i)}">${tile(icon,color)}<div class="info"><strong>${encode(title)}</strong><small>${encode(desc)}</small></div>${svg('right')}</button>`;
const bar=(text,buttons='')=>`<div class="row bar"><h2>${encode(text)}</h2><div class="actions">${buttons}</div></div>`;
const empty=(icon,title,desc,buttons='')=>`<div class="empty">${tile(icon,'')}<h2>${encode(title)}</h2><p>${encode(desc)}</p>${buttons}</div>`;
const count=n=>n+' titre'+(n>1?'s':'');
const duration=sec=>Number.isFinite(+sec)?Math.floor(sec/60)+':'+String(Math.floor(sec%60)).padStart(2,'0'):'0:00';
const art=t=>`<div class="artwork ${t?colors[parseInt(t.file?.[0]||0,16)%5]:''}">${svg(t?'note':'wave')}${t?.artwork&&/^[a-f0-9]{64}$/.test(t.file)?'<img alt="" loading="lazy" src="/art/'+t.file+'">':''}</div>`;
const waves=`<svg aria-hidden="true" class="art" viewBox="0 0 720 320" preserveAspectRatio="none">
<defs><linearGradient id="tint" x1="0" x2="1" y1="0" y2=".6"><stop stop-color="#35aa9d"/><stop offset=".46" stop-color="#c5ffcf"/><stop offset="1" stop-color="#48dbe6"/></linearGradient></defs>
<circle cx="540" cy="147" r="127" fill="none" stroke="#9bffff" stroke-opacity=".14"/>
<circle cx="540" cy="147" r="104" fill="none" stroke="#9bffff" stroke-opacity=".1"/>
${Array.from({length:60},(_,n)=>`<path d="M-25 ${240-n*.7} C115 ${30+n*1.6} 218 ${420-n*5} 365 ${193-n*1.65} S530 ${14+n*6.4} 765 ${125-n*2.35}" stroke="url(#tint)" stroke-width="1.15" stroke-opacity="${.42+n/145}" fill="none"/>`).join('')}</svg>`;
const hero=(label,title,detail,buttons,compact=false)=>`<div class="hero ${compact?'compact':''}">${waves}<div class="eyebrow">${svg('wave')}${encode(label)}</div><h1 class="cut">${encode(title)}</h1>${detail?'<p>'+encode(detail)+'</p>':''}<div class="actions">${buttons}</div></div>`;

let db={tracks:[],playlists:[],automix:true},songs=new Map(),library=[],view=[],mixes=[],selected=null,idea=null;
let tab='library',directory='',filter='',scanText='',offline=false,query='',limit=100,testing=false,online=false;
let queue=[],position=-1,shuffle=false,repeat=false,active=null,outgoing=null,pending=0,volume=.8,previousVolume=.8,fadeTimer;
const current=()=>active?.track;
let noticeTimer;
function notify(msg){
  clearTimeout(noticeTimer);
  if(tab==='lyra') {
    $('bread').textContent=msg;
    $('bread').style.cssText="font-size:13px;max-width:44%";
    noticeTimer=setTimeout(()=>{$('bread').textContent=labels[tab];$('bread').style.cssText=''},6500);
  } else {
    $('toast').textContent=msg;$('toast').hidden=false;
    noticeTimer=setTimeout(()=>$('toast').hidden=true,4200);
  }
}
function persist(){
  send('save',{data:JSON.stringify({db,volume,shuffle,repeat,studio})});
}
function rebuild(){
  songs=new Map(db.tracks.map(t=>[t.id,t]));
  library=offline?[]:db.tracks.filter(t=>t.file).sort((a,b)=>a.title.localeCompare(b.title,'fr',{numeric:true}));
  if(active&&songs.has(current().id)) active.track=songs.get(current().id);
  if(selected?.kind!=='Suggestion')selected=db.playlists.find(p=>p.id===selected?.id)||null;
  mixes=library.length?JSON.parse(discover(JSON.stringify(db))):[];
  updatePlayer();
}
function indexTracks(tracks) {
  // Keep the user's collections when switching disks. Only the current scan grants playback.
  const earlier=db.tracks.filter(t=>!t.file||t.favorite||db.playlists.some(p=>p.kind!=='Dossier'&&p.trackIds.includes(t.id)));
  for(const t of earlier){delete t.file;delete t.artwork}
  const base={tracks:earlier,playlists:db.playlists.filter(p=>p.kind!=='Dossier'),automix:db.automix};
  db=JSON.parse(merge(JSON.stringify({db:base,audio:tracks,exports:[]})));
  const matches=new Map(tracks.map(t=>[t.file,t]));
  for(const t of db.tracks)if(t.file){const info=matches.get(t.file);if(info){t.artwork=info.artwork;t.group=info.group}}
  offline=false;rebuild();persist();
}
function exportLists(){
  const tracks=db.tracks.map(({file,artwork,cover,lyrics,group,media,...t})=>t);
  return JSON.stringify({auralisVersion:3,tracks,playlists:db.playlists,automix:db.automix},null,2);
}
/*STUDIO*/

const catalogPreviewRows=[["Around the World","Daft Punk","Spotify"],["One More Time","Daft Punk","Lyra"],["Harder, Better, Faster, Stronger","Daft Punk","Spotify"],["Instant Crush","Daft Punk","Lyra"],["Midnight City","M83","Spotify"],["Intro","The xx","Lyra"]];
const catalogPreviewFold=s=>String(s).normalize('NFD').replace(/[\u0300-\u036f]/g,'').trim().toLowerCase();
function catalogPreviewMarkup(){
 return '<section aria-label="Recherche en ligne de démonstration"><h2>Rechercher un morceau</h2><p>Démo : exemples, pas de requête à Spotify ou Lyra.</p><form id="catalog-preview-form"><input id="catalog-preview-q" type="search" maxlength="120" placeholder="Titre ou artiste" aria-label="Titre ou artiste" required> <button type="submit" class="primary">Rechercher</button></form><p id="catalog-preview-status" role="status">Essaie Daft Punk.</p><ul id="catalog-preview-results"></ul></section>';
}
function attachCatalogPreview(){
 const form=document.getElementById('catalog-preview-form');
 if(!form)return;
 form.addEventListener('submit',e=>{
  e.preventDefault();
  const terms=catalogPreviewFold(document.getElementById('catalog-preview-q').value).split(/\s+/).filter(Boolean);
  if(!terms.length)return;
  const rows=catalogPreviewRows.filter(([t,a])=>terms.every(x=>catalogPreviewFold(t+' '+a).includes(x)));
  const results=document.getElementById('catalog-preview-results');
  results.replaceChildren();
  for(const [t,a,source] of rows){
   const el=document.createElement('li');el.textContent=t+' · '+a+' · '+source+' (exemple)';results.append(el);
  }
  document.getElementById('catalog-preview-status').textContent=rows.length?rows.length+' résultat(s) de démo':'Aucun résultat dans les exemples.';
 });
}

const labels={catalogPreview:'Recherche en ligne · Démo',studio:'Studio',library:'Bibliothèque',fav:'Favoris',mix:'Pour toi',lists:'Mes playlists',lyra:'Lyra',manage:'Réglages'};
const openFolder=()=>btn('folder','folder','Choisir un dossier','primary');
const importBtn=()=>btn('import','up','Importer un fichier');
const find=q=>{const tokens=normalizeText(q).split(' ').filter(Boolean);return t=>{const k=normalizeText([t.title,t.artist,t.album,t.group,t.genre].join(' '));return tokens.every(w=>k.includes(w))}};
function go(next,playlist=null){
  if(tab==='lyra'&&next!=='lyra') send('hideLyra');
  $('toast').hidden=true;clearTimeout(noticeTimer);
  tab=next;selected=playlist;filter='';$('filter').value='';limit=100;
  render();$('page').scrollTop=0;
  if(tab==='lyra'){layout();send('showLyra')}
}
function sidebar(){
  document.querySelectorAll('[data-tab]').forEach(b=>b.classList.toggle('selected',b.dataset.tab===tab&&!selected));
  $('shortcuts').innerHTML=db.playlists.slice().sort((a,b)=>(a.kind==='Dossier')-(b.kind==='Dossier')).slice(0,40).map((p,i)=>`<button data-a="playlist" data-id="${encode(p.id)}" class="${selected?.id===p.id?'selected':''}"><span class="mini tile ${colors[i%5]}">${encode(p.name.slice(0,1).toUpperCase())}</span><span class="ell">${encode(p.name)}</span></button>`).join('');
}
function table(tracks){
  view=tracks;
  if(!tracks.length)return empty('search','Aucun titre trouvé','Essaie un autre mot ou sélectionne ton dossier de musique.',openFolder());
  const editable=!filter&&selected&&selected.kind==='Perso';
  return `<div class="headrow"><span style="text-align:center">#</span><span>TITRE</span><span>ALBUM</span><span>${svg('time')}</span></div>`+
    tracks.slice(0,limit).map((t,i)=>{
      const playable=t.file&&!offline;
      return `<div class="song ${current()?.id===t.id?'current':''}" data-row="${i}">
      <button class="order icon" data-a="track" data-id="${i}" title="Écouter"><span>${i+1}</span>${svg('play')}</button>
      <div class="meta">${art(t)}<button data-a="track" data-id="${i}"><strong class="ell">${encode(t.title||'Titre à retrouver')}</strong><small class="ell">${encode(playable?t.artist||'Artiste inconnu':'Fichier manquant'+(t.artist?' · '+t.artist:''))}</small></button></div>
      <div class="album">${encode(t.album||t.group||'—')}</div><time>${t.duration?duration(t.duration):'—'}</time>
      ${tool('fav','heart',t.favorite?'Retirer des favoris':'Ajouter aux favoris',i,t.favorite?'on':'')}
      ${editable?tool('remove','minus','Retirer de la playlist',i):tool('add','plus','Ajouter à une playlist',i)}</div>`
    }).join('')+(limit<tracks.length?`<div style="text-align:center;margin-top:12px">${btn('more','','Afficher la suite')}</div>`:'');
}
function actions(tracks){return tracks.some(t=>t.file)&&!offline?btn('all','play','Écouter','primary')+btn('random','shuffle','Aléatoire'):''}
function startPage(){
  if(scanText)return empty('wave','Analyse de la musique',scanText);
  if(offline)return empty('folder','Dossier inaccessible','Reconnecte le disque, puis actualise la bibliothèque.',btn('refresh','reload','Réessayer','primary')+' '+openFolder());
  if(!library.length)return hero('SUR CET ORDINATEUR','Ta musique, ici.',directory?'Aucun fichier audio trouvé dans ce dossier. Choisis un autre emplacement.':'Choisis ton dossier de musique pour écouter tes morceaux hors ligne, sans compte.',openFolder())+
    bar('Pour commencer')+'<div class="cards two">'+card('lyra','globe','purple','Écouter sur Lyra','Ouvre le lecteur en ligne ou connecte ton compte.')+card('import','lists','blue','Retrouver tes playlists','Importe un fichier JSON d’Auralis ou de Lyra.')+'</div>';
  return hero('MA MUSIQUE  ·  '+count(library.length).toUpperCase(),directory||'Mes titres','',actions(library)+resumeButton(),true)+
    bar('Tous les titres',tool('refresh','reload','Actualiser le dossier')+btn('folder','folder','Changer de dossier'))+table(library);
}
function details(p){
  const tracks=p.trackIds.map(id=>songs.get(id)).filter(Boolean);
  return hero(p.kind+'  ·  '+count(tracks.length),p.name,p.detail||'',actions(tracks)+btn('batchList','note','Préparer les paroles','chip'),true)+
    bar('Titres',p.kind==='Perso'?btn('rename','edit','Renommer')+tool('delete','x','Supprimer la playlist'):btn('copy','plus','Enregistrer une copie'))+
    (tracks.length?table(tracks):empty('plus','Playlist vide','Utilise le bouton + à côté d’un titre de ta bibliothèque.',btn('library','library','Mes morceaux')));
}
function suggestions(){
  const tips=['Mes favoris','Rap français','Musica italiana','Pour le sport'];
  const prompt=`<div class="box"><div class="eyebrow">${svg('spark')}SÉLECTION LOCALE · FR / IT</div>
    <h2 style="margin-top:12px">Envie de quoi ?</h2><p>Décris une ambiance, un artiste ou une époque. Auralis cherche dans les noms et les tags de tes morceaux.</p>
    <form class="actions" id="ask"><input required maxlength="200" class="field" placeholder="Par exemple, 15 titres pour une soirée" value="${encode(query)}" id="query">${btn('ask','spark','Créer un mix','primary')}</form>
    <div style="margin-top:12px"><button type="button" class="chip" data-a="ai">Avec Ollama sur ce PC</button> <button class="chip" data-a="dj">DJ personnel</button></div>
    <div class="actions" style="margin-top:12px">${tips.map((t,i)=>`<button class="chip" data-a="tip" data-id="${i}">${t}</button>`).join('')}</div></div>`;
  if(!library.length)return prompt+empty('folder','Ajoute ta musique','La sélection fonctionne hors ligne avec tes fichiers.',openFolder());
  if(idea){
    const tracks=idea.trackIds.map(id=>songs.get(id)).filter(Boolean);
    return prompt+bar(count(tracks.length),actions(tracks)+(tracks.length?btn('keep','plus','Enregistrer'):'')+tool('reset','x','Fermer le mix'))+(tracks.length?table(tracks):empty('search','Aucune correspondance','Essaie un autre artiste ou une ambiance plus large.'));
  }
  return prompt+bar('Mix à écouter')+'<div class="cards">'+mixes.map((m,i)=>card('mix','wave',colors[(i+1)%5],m.name,count(m.trackIds.length),i)).join('')+'</div>';
}
function settings(){
  const setting=(name,text,button)=>`<div class="setting row"><div><h3>${encode(name)}</h3><p>${encode(text)}</p></div>${button}</div>`;
  return bar('Sur cet ordinateur')+
    setting(directory||'Dossier de musique','MP3, M4A, FLAC, WAV et OGG selon les codecs Windows. Les originaux restent à leur place.',btn('folder','folder','Choisir'))+
    setting('Importer des listes','Exports JSON Auralis, Lyra ou fichiers de l’ancien site.',importBtn())+
    setting('Exporter tes playlists et favoris','Les fichiers audio restent sur le PC. Tu peux importer ce JSON avec les mêmes morceaux sur ton iPhone.',btn('export','save','Exporter'))+
    setting('Automix','Le fondu s’ajuste à la durée des titres et au tempo disponible.',btn('auto','wave',db.automix?'Activé':'Désactivé',db.automix?'primary':'secondary'))+
    bar('Lyra')+setting('Compte Lyra','Connecte-toi dans le lecteur en ligne. Si le service réclame une fenêtre externe, utilise l’application officielle.',btn('store','store','Lyra pour PC'))+
    '<p style="margin-top:22px;font-size:12px">Auralis 5.0.0 · Windows x64 · Les MP3 locaux et les listes Auralis restent sur ce PC.</p>';
}
function render(){
  const scroll=$('page').scrollTop;
  sidebar();view=[];
  $('bread').textContent=labels[tab];$('bread').style.cssText='';
  $('web').hidden=tab!=='lyra';$('page').hidden=tab==='lyra';$('webtools').hidden=tab!=='lyra';$('searchbar').hidden=tab==='lyra'||tab==='catalogPreview';
  if(tab==='lyra')return;
  let html='';
  if(tab==='catalogPreview'){html=catalogPreviewMarkup();}
  else if(filter){
    const found=library.filter(find(filter));
    html=bar('Résultats · '+count(found.length),actions(found))+table(found);
  } else if(selected)html=details(selected);
  else if(tab==='library')html=startPage();
  else if(tab==='fav'){
    const tracks=db.tracks.filter(t=>t.favorite);
    html=tracks.length?bar(count(tracks.length),actions(tracks))+table(tracks):empty('heart','Garde tes coups de cœur','Clique sur le cœur à côté d’un titre pour le retrouver ici.',btn('library','library','Ma bibliothèque'));
  }else if(tab==='lists')html=bar('Tes collections',importBtn()+btn('new','plus','Nouvelle playlist','primary'))+(db.playlists.length?'<div class="cards">'+db.playlists.map((p,i)=>card('playlist',p.kind==='Dossier'?'folder':'lists',colors[i%5],p.name,p.kind+' · '+count(p.trackIds.length),p.id)).join('')+'</div>':empty('lists','Tes playlists apparaîtront ici','Crée une liste ou importe un fichier JSON.'));
  else if(tab==='mix')html=suggestions();
  else if(tab==='manage')html=settings();else if(tab==='studio')html=studioTab();
  $('page').innerHTML=html;$('page').scrollTop=scroll;
  if(tab==='catalogPreview')attachCatalogPreview();
  $('ask')?.addEventListener('submit',e=>{e.preventDefault();makeMix($('query').value)});
}
function makeMix(q,hints=''){
  query=q.trim();if(!query)return;
  idea={name:query,kind:'Suggestion',trackIds:JSON.parse(recommend(JSON.stringify({db,query,hints})))};
  limit=100;render();
}
function layout(){
  if(tab!=='lyra')return;
  const r=$('web').getBoundingClientRect();
  send('layout',{left:r.left/innerWidth,top:r.top/innerHeight,right:r.right/innerWidth,bottom:r.bottom/innerHeight});
}
new ResizeObserver(layout).observe($('web'));
window.addEventListener('resize',layout);
$('filter').oninput=e=>{filter=e.target.value.trim();limit=100;render();$('page').scrollTop=0};

function tint(input){
  input.style.setProperty('--progress',input.value/input.max*100+'%');
}
function clock(){
  const a=active?.audio;
  $('elapsed').textContent=duration(a?.currentTime||0);
  $('duration').textContent=duration(a?.duration||0);
  $('seek').value=a?.duration?1000*a.currentTime/a.duration:0;
  $('seek').disabled=!a?.duration;tint($('seek'));
}
function updatePlayer(){
  updateColors();stateToPhone(true);
  driverUpdate();
  const t=current();
  $('cover').innerHTML=art(t);
  $('artist').textContent=online?'En ligne · Retour au lecteur':t?.artist|| (t?'Artiste inconnu':'Aucun titre en cours');
  $('trackTitle').textContent=online?'Lyra':t?.title||'Auralis';
  $('nowfav').hidden=!t||online;
  $('nowfav').classList.toggle('on',!!t?.favorite);
  $('toggle').innerHTML=svg(online?'globe':active&&!active.audio.paused?'pause':'play');
  $('toggle').title=online?'Retour à Lyra':'Lecture ou pause';
  $('lyralight').classList.toggle('active',online);
  for(const [id,value] of Object.entries({auto:db.automix,repeat,shuffle})){
    $(id).classList.toggle('on',!!value);$(id).setAttribute('aria-pressed',String(!!value));
  }
  $('volume').value=volume;tint($('volume'));$('sound').innerHTML=svg(volume?'sound':'mute');
  document.querySelectorAll('[data-row]').forEach(x=>x.classList.toggle('current',t?.id===view[+x.dataset.row]?.id));
  if('mediaSession' in navigator&&t&&!online){
    navigator.mediaSession.metadata=new MediaMetadata({title:t.title,artist:t.artist,album:t.album});
  }
  clock();
}
function release(obj){
  if(!obj)return;
  obj.node?.disconnect();obj.low?.disconnect();obj.level?.disconnect();obj.audio.pause();obj.audio.removeAttribute('src');obj.audio.load();URL.revokeObjectURL(obj.url);
}
function cancelFade(){
  clearInterval(fadeTimer);
  if(outgoing){release(outgoing);outgoing=null}
  if(active){
    active.audio.volume=volume;active.audio.playbackRate=1;
    if(active.low)active.low.gain.value=0;
  }
}
function stop(){
  ++pending;loading=false;cancelFade();const old=active;active=null;release(old);
  queue=[];position=-1;updatePlayer();
}
function pause(){
  mark();persist();++pending;loading=false;cancelFade();active?.audio.pause();updatePlayer();
}
function forward(){
  if(!queue.length)return -1;
  if(position+1<queue.length)return position+1;
  return repeat?0:-1;
}
let loading=false;
async function loadAt(idx,fade=0,resumeAt=0){
  if(idx<0||idx>=queue.length)return;
  const t=songs.get(queue[idx]);
  if(!t?.file||offline){notify('Ce morceau est absent du dossier.');return}
  const ticket=++pending;
  loading=true;
  let obj;
  try{
    const res=await fetch('/audio/'+t.file,{cache:'no-store'});
    if(!res.ok)throw Error('missing');
    const blob=await res.blob();
    if(ticket!==pending)return;
    const url=URL.createObjectURL(blob);
    const a=new Audio();
    obj={track:t,audio:a,url,tried:false};
    a.src=url;
    try{connectSound(obj)}catch{notify('Égaliseur indisponible sur cet appareil.')}
    if(resumeAt>0)a.currentTime=resumeAt;
    a.volume=fade&&active&&!active.audio.paused?0:volume;
    send('playLocal');
    await a.play();
    if(ticket!==pending){release(obj);return}
    cancelFade();
    const old=active;
    active=obj;position=idx;online=false;
    played(t);
    analyzeBlob(t,blob).then(()=>{if(active===obj&&db.automix)preAnalyze()});
    if(fade&&old&&!old.audio.paused){
      outgoing=old;
      const rate=beatRate(enrich(old.track),enrich(t));
      a.preservesPitch=true;
      a.playbackRate=rate;
      if(obj.low)obj.low.gain.value=-12;
      const start=performance.now();
      const ms=Math.max(150,Math.min(fade,old.audio.duration-old.audio.currentTime)*1000);
      fadeTimer=setInterval(()=>{
        const f=Math.min(1,(performance.now()-start)/ms);
        a.volume=volume*Math.sin(Math.PI*f/2);
        if(obj.low)obj.low.gain.value=-12*Math.max(0,1-2*f);
        if(old.low)old.low.gain.value=-12*Math.min(1,2*f);
        if(rate!==1)a.playbackRate=1+(rate-1)*Math.min(1,2*(1-f));
        old.audio.volume=volume*Math.cos(Math.PI*f/2);
        if(f>=1)cancelFade();
      },30);
    }else{release(old);a.volume=volume}
    if(Number.isFinite(a.duration))t.duration=a.duration;
    a.ontimeupdate=()=>{
      if(active!==obj)return;
      record();clock();
      const next=forward();
      if(!db.automix||a.paused||a.duration<8||loading||next<0||next===position||obj.tried)return;
      const src={...enrich(t),duration:a.duration},dest=enrich(songs.get(queue[next]));
      const seconds=alignedFade(transition(src,dest).seconds,a.duration,src,dest);
      const left=a.duration-a.currentTime;
      if(left<=seconds+.32&&seconds>0&&!outgoing){
        obj.tried=true;
        const launch=()=>{
          if(active!==obj||a.paused||!db.automix||loading||next!==forward())return;
          if(a.duration-a.currentTime>seconds+.1){obj.tried=false;return}
          loadAt(next,seconds)
        };
        if(left>seconds)setTimeout(launch,(left-seconds)*1000);else launch()
      }
    };
    a.onended=()=>{
      if(active!==obj||loading)return;
      const next=forward();if(next>=0)loadAt(next);else updatePlayer();
    };
    a.onpause=a.onplaying=()=>{if(active===obj)updatePlayer()};
    a.onerror=()=>{if(active===obj){notify('Ce fichier ne peut pas être lu sur ce PC.');updatePlayer()}};
    updatePlayer();
  }catch(err){
    if(obj&&obj!==active)release(obj);
    if(ticket===pending){notify('Lecture impossible. Vérifie le fichier et son format.');updatePlayer()}
  }finally{if(ticket===pending)loading=false}
}
function shuffled(ids){
  const copy=ids.slice();
  for(let i=copy.length-1;i>0;i--){const j=Math.floor(Math.random()*(i+1));[copy[i],copy[j]]=[copy[j],copy[i]]}
  return copy;
}
function start(tracks,index=0,random=false){
  if(offline){notify('Reconnecte le disque de musique.');return}
  const list=tracks.filter(t=>t.file);
  if(!list.length){go('library');return}
  const id=tracks[index]?.file?tracks[index].id:list[0].id;
  queue=list.map(t=>t.id);
  if(random){shuffle=true;queue=shuffled(queue)}
  else if(shuffle)queue=[id,...shuffled(queue.filter(t=>t!==id))];
  loadAt(random?0:queue.indexOf(id));
}
window.auralisMiniState=()=>({title:!online?(current()?.title||'Aucun titre local'):'Lecture en ligne · commandes locales désactivées',live:!online&&!!active,playing:!online&&!!active&&!active.audio.paused});
window.auralisMiniCommand=cmd=>{if(online||!active)return;if(cmd==='prev')prev();else if(cmd==='toggle')toggle();else if(cmd==='next')next();};
$('native-mini-toggle').onclick=()=>send('mini');
function toggle(){
  if(online){go('lyra');return}
  if(!active){start(view.length?view:library);return}
  if(!active.audio.paused){pause();return}
  send('playLocal');active.tried=false;
  active.audio.play().catch(()=>notify('Lecture indisponible.'));
}
function prev(){
  if(!active)return;
  if(position===0||active.audio.currentTime>4){cancelFade();active.audio.currentTime=0;active.tried=false;return}
  loadAt(position-1);
}
function next(){if(!active)return;const i=forward();if(i>=0)loadAt(i);else notify('Fin de la file de lecture.')}
$('seek').oninput=e=>{
  if(!active?.audio.duration)return;
  cancelFade();active.tried=false;active.audio.currentTime=active.audio.duration*e.target.value/1000;clock();
};
function setVolume(value){volume=value;if(value)previousVolume=value;if(!outgoing&&active)active.audio.volume=volume;updatePlayer()}
$('volume').oninput=e=>setVolume(+e.target.value);
$('volume').onchange=persist;
$('artist').onclick=$('trackTitle').onclick=()=>{if(online)go('lyra')};
if('mediaSession' in navigator)for(const [a,fn] of Object.entries({play:()=>{if(active?.audio.paused)toggle()},pause,previoustrack:prev,nexttrack:next})){
  try{navigator.mediaSession.setActionHandler(a,fn)}catch{}
}
function favorite(t){
  if(!t)return;
  t.favorite=!t.favorite;persist();render();updatePlayer();
}
function modal(title,html,done,confirm='Enregistrer'){
  $('modalTitle').textContent=title;$('fields').innerHTML=html;$('submit').textContent=confirm;
  $('form').onsubmit=e=>{e.preventDefault();if(done()!==false)$('modal').close()};
  $('modal').showModal();$('name')?.select();
}
function create(name,ids){
  const p={id:'user/'+crypto.randomUUID(),name,trackIds:[...new Set(ids)],kind:'Perso'};
  db.playlists.unshift(p);persist();go('lists',p);
}
function edit(initial='',ids=[],renaming=false){
  if(tab==='lyra')go('lists');
  modal(renaming?'Renommer la playlist':'Nouvelle playlist',`<input class="field" placeholder="Nom de la playlist" required id="name" maxlength="90" value="${encode(initial.slice(0,90))}">`,()=>{
    const name=$('name').value.trim();if(!name)return false;
    if(renaming){selected.name=name;persist();render()}else create(name,ids);
  });
}
function addTo(t){
  const options=db.playlists.filter(p=>p.kind==='Perso');
  if(!options.length){edit('',[t.id]);return}
  modal('Ajouter à une playlist','<select id="target">'+options.map((p,i)=>`<option value="${i}">${encode(p.name)}</option>`).join('')+'<option value="new">+ Nouvelle playlist</option></select><input id="name" class="field" style="margin-top:12px" maxlength="90" hidden placeholder="Nom de la playlist">',()=>{
    const p=options[$('target').value];
    if(!p){const n=$('name').value.trim();if(!n)return false;create(n,[t.id]);return}
    if(!p.trackIds.includes(t.id)){p.trackIds.push(t.id);persist();notify('Ajouté à « '+p.name+' ».')}
    else notify('Ce morceau est déjà dans la playlist.');
  },'Ajouter');
  $('target').onchange=()=>{$('name').hidden=$('target').value!=='new';if(!$('name').hidden)$('name').focus()};
}
$('import').onchange=async e=>{
  const files=Array.from(e.target.files);e.target.value='';
  if(!files.length)return;
  try{
    if(files.reduce((n,f)=>n+f.size,0)>16000000)throw Error('large');
    const exports=await Promise.all(files.map(f=>f.text()));
    const next=JSON.parse(merge(JSON.stringify({db,audio:[],exports})));
    if(JSON.stringify(next).length>22000000)throw Error('large');
    db=next;rebuild();persist();go('lists');notify('Import terminé. Les titres absents restent indiqués dans tes playlists.');
  }catch(err){notify(err.message==='large'?'Export trop volumineux. Importe des fichiers plus petits.':'Fichier illisible. Choisis un export JSON Auralis ou Lyra.')}
};
document.addEventListener('click',e=>{
  const b=e.target.closest('button');
  if(!b||b.disabled)return;
  if(b.dataset.tab){go(b.dataset.tab);return}
  const a=b.dataset.a,id=b.dataset.id,t=view[+id];
  if(!a)return;
  studioAction(a);
  switch(a){
    case 'folder':case 'refresh':if(tab==='lyra')go('library');send(a);break;
    case 'showLyra':case 'reloadLyra':case 'store':case 'browser':send(a);break;
    case 'closeLyra':send(a);go('library');break;
    case 'library':case 'lyra':go(a);break;
    case 'import':$('import').click();break;
    case 'export':send('export',{data:exportLists()});break;
    case 'toggle':toggle();break;
    case 'prev':prev();break;
    case 'next':next();break;
    case 'all':start(view);break;
    case 'random':start(view,0,true);break;
    case 'track':if(t.file&&!offline)start(view,+id);else notify('Ajoute le fichier audio correspondant au dossier de musique.');break;
    case 'fav':favorite(t);break;
    case 'favNow':favorite(current());break;
    case 'auto':db.automix=!db.automix;if(!db.automix)cancelFade();persist();updatePlayer();if(tab==='manage')render();break;
    case 'shuffle':
      shuffle=!shuffle;
      if(active){
        if(shuffle)queue=[current().id,...shuffled(queue.filter(k=>k!==current().id))];
        else queue.sort((a,b)=>(songs.get(a)?.title||'').localeCompare(songs.get(b)?.title||''));
        position=queue.indexOf(current().id);
      }
      persist();updatePlayer();break;
    case 'repeat':repeat=!repeat;persist();updatePlayer();break;
    case 'mute':setVolume(volume?0:previousVolume);persist();break;
    case 'more':limit+=100;render();break;
    case 'new':edit();break;
    case 'add':addTo(t);break;
    case 'remove':selected.trackIds=selected.trackIds.filter(k=>k!==t.id);persist();render();break;
    case 'playlist':go('lists',db.playlists.find(p=>p.id===id));break;
    case 'rename':edit(selected.name,[],true);break;
    case 'copy':edit(selected.name,selected.trackIds);break;
    case 'delete':modal('Supprimer la playlist ?','<p>Les fichiers audio restent sur ton PC.</p>',()=>{db.playlists=db.playlists.filter(p=>p!==selected);persist();go('lists')},'Supprimer');break;
    case 'cancel':$('modal').close();break;
    case 'tip':makeMix(b.textContent);break;
    case 'keep':edit(idea.name,idea.trackIds);break;
    case 'reset':idea=null;query='';render();break;
    case 'mix':go('mix',{...mixes[+id],kind:'Suggestion'});break;
  }
});
document.addEventListener('keydown',e=>{
  if($('modal').open)return;
  if(e.ctrlKey&&e.key.toLowerCase()==='k'){e.preventDefault();if(tab==='lyra')go('library');$('filter').focus();return}
  if(e.target.matches('input,button,select'))return;
  if(e.code==='Space'){e.preventDefault();toggle()}
});
async function selftest(){
  try{
    const wav=library.find(t=>t.title==='Piano calme'),mp3=library.find(t=>t.title==='Été en Italie');
    if(library.length!==2||wav?.artist!=='Auralis'||!mp3||document.querySelectorAll('.song').length!==2)throw Error('index');
    const audio=new OfflineAudioContext(1,16000,8000);
    async function decode(t){
      const res=await fetch('/audio/'+t.file);
      if(!res.ok)throw Error('stream');
      return audio.decodeAudioData(await res.arrayBuffer());
    }
    const decoded=await decode(wav);
    if(decoded.duration!==2||!decoded.getChannelData(0).some(x=>x>0))throw Error('WAV');
    const silent=await decode(mp3);
    if(silent.duration<1||silent.duration>2)throw Error('MP3');
    if((await fetch('/audio/unknown')).status!==404)throw Error('unknown file');
    favorite(wav);go('fav');if(view.length!==1)throw Error('favorite');
    go('mix');makeMix('Musica calma piano');if(!view.length)throw Error('query');
    create('Essai',[wav.id]);const b=unpack(exportLists());
    if(!b.tracks.find(t=>t.id===wav.id)?.favorite||b.playlists[0].trackIds[0]!==wav.id)throw Error('backup');
    go('studio');
    if(!document.querySelectorAll('[data-band]').length)throw Error('Studio');
    studioAction('normal');studioAction('sleep15');if(!deadline)throw Error('Sleep');studioAction('sleep0');
    if(!$('page').querySelector('[data-a="autoWords"]'))throw Error('Missing lyrics controls');
    active={track:wav,audio:{currentTime:1,paused:true,duration:2}};
    receivedWords({file:wav.file,text:'[00:00.01]Vérification',status:'Test local'});
    showKara();
    if($('lyricLine').textContent!=='Vérification')throw Error('LRC display');
    receivedWords({file:wav.file,text:'Essai <b> texte',status:'Test local'});
    if($('plainWords').textContent!=='Essai <b> texte'||$('plainWords').children.length)throw Error('Plain lyrics');
    receivedWords({file:mp3.file,text:'Wrong track',status:''});
    if($('plainWords').textContent!=='Essai <b> texte')throw Error('Stale lyrics');
    $('large').close();active=null;
    if(!$('page').querySelector('[data-a="around"]'))throw Error('Studio 5 unavailable');
    action5('curve0');if(studio.eq[0]!==6)throw Error('Bass preset');
    action5('storeCurve');action5('curve2');action5('curve4');if(studio.eq[0]!==6)throw Error('Saved preset');
    action5('tint2');
    if((await callNative('checkVersion'))!=='ok')throw Error('Update bridge');
    const k=await callNative('keySave',wav.file,'a'.repeat(96));
    if(k!=='ok'||(await callNative('keyLoad',wav.file)).length!==96)throw Error('Index persistence');
    if(!navigator.mediaDevices?.getUserMedia)throw Error('No microphone access API');
    if(!decimate(decoded).length)throw Error('PCM conversion');
    const checkAudio=new Audio();checkAudio.muted=true;
    const check={audio:checkAudio};connectSound(check);applyBands();
    if(bands.length!==3||!check.node)throw Error('EQ');
    check.node.disconnect();check.level.disconnect();
    go('lyra');
  }catch(err){send('test',{data:String(err)+' '+err.stack})}
}
window.chrome.webview.addEventListener('message',async event=>{
  const m=event.data;
  try{
    if(m.type==='start'){
      testing=m.test;
      if(m.state){
        const state=JSON.parse(m.state);if(state.studio)studio={...studio,...state.studio};db=state.db;volume=state.volume??.8;shuffle=!!state.shuffle;repeat=!!state.repeat;
        offline=true;
      }
      rebuild();render();
    }else if(m.type==='isolationPassed'&&testing){
      send('closeLyra');go('catalogPreview');
      $('catalog-preview-q').value='Daft Punk';
      $('catalog-preview-form').dispatchEvent(new Event('submit',{cancelable:true}));
      if($('catalog-preview-results').children.length!==4)throw new Error('Catalog preview did not return the expected demo results');
      go('library');send('test',{data:'PASS'});
    }else if(m.type==='v5'){waitingForNative.get(m.ticket)?.(m);
    }else if(m.type==='remote'){await fromPhone(JSON.parse(m.data));
    }else if(m.type==='voice'){remoteVoice(m.value);
    }else if(m.type==='words'){
      receivedWords(m);
    }else if(m.type==='erasedWords'){
      storedWords={file:current()?.file,status:'Paroles téléchargées effacées.'};
      karaLine();notify('Paroles téléchargées effacées. Tes fichiers LRC sont conservés.');
    }else if(m.type==='sharing'){
      shareCode=m.qr;stateToPhone(true);if(tab==='studio'){render();if(shareCode&&shareCode!=='waiting')document.querySelector('.setting img')?.scrollIntoView({block:'center'})}
    }else if(m.type==='sharedLists'){
      db=JSON.parse(merge(JSON.stringify({db,audio:[],exports:[m.data]})));rebuild();persist();render();notify('Listes fusionnées. Relance le partage pour diffuser les changements.');
    }else if(m.type==='hints'){
      ollamaBusy=false;if(tab==='mix'&&$('query')?.value.trim()===m.query)makeMix(m.query,m.data||'');
      notify(m.data?'Suggestions de Qwen reçues.':'Ollama indisponible. Recherche locale utilisée.');
    }else if(m.type==='scanning'){
      scanText=m.count?m.count+' titres analysés…':'Recherche des fichiers audio…';
      if(tab==='library'&&!selected)render();
    }else if(m.type==='library'){
      scanText='';directory=m.name;idea=null;
      if(active&&!m.tracks.some(t=>t.file===current().file))stop();
      indexTracks(m.tracks);render();
      if(m.skipped)notify(m.skipped+' élément(s) inaccessible(s) ou vide(s).');
      if(testing)await selftest();
    }else if(m.type==='unavailable'){
      scanText='';if(!directory)offline=true;
      render();notify('Dossier introuvable ou inaccessible.');
    }else if(m.type==='notice')notify(m.text);
    else if(m.type==='online'){
      online=m.playing;
      if(online)pause();
      updatePlayer();
    }else if(m.type==='externalLogin')notify('Connexion externe demandée. Utilise Lyra pour PC ou le navigateur.');
  }catch(err){
    if(testing)send('test',{data:err.stack});
    else notify('Action impossible. Vérifie les fichiers de ta bibliothèque.');
  }
});
if(!window.chrome?.webview)throw Error('WebView2 required');
send('ready');
})();
