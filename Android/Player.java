package be.auralis.music;
import android.app.*;
import android.content.*;
import android.media.*;
import android.media.session.*;
import android.os.*;
import java.io.*;
import org.json.*;

public class Player extends android.service.media.MediaBrowserService {
 static volatile Player active;
 static volatile String state="{}",pending;
 JSONArray q;
 int i,repeat,duration,fade;
 boolean mix,resumeAfterFocus;
 MediaPlayer p,tail;
 MediaSession session;
 AudioManager audio;
 AudioFocusRequest focus;
 Handler handler=new Handler(Looper.getMainLooper());
 long deadline,lastSave,lastCount;
 int listenMillis;
 float level=1,previous=1,rate=1,planned=1;
 android.media.audiofx.Equalizer oldEQ;
 void bass(android.media.audiofx.Equalizer e,float cut){
  if(e==null)return;
  try{
   JSONArray a=read("settings").optJSONArray("eq");short[] span=e.getBandLevelRange();
   int low=(a!=null?a.optInt(0):0)*100;
   for(short n=0;n<e.getNumberOfBands();n++){
    if(e.getCenterFreq(n)<300000)e.setBandLevel(n,(short)Math.max(span[0],Math.min(span[1],low-Math.round(1200*cut))));
   }
  }catch(Exception ignored){}
 }
 void speed(float target){
  if(p==null||Math.abs(rate-target)<.0001)return;
  try{p.setPlaybackParams(p.getPlaybackParams().setPitch(1).setSpeed(target));rate=target;}catch(Exception ignored){}
 }
 android.media.audiofx.Equalizer eq;
 SharedPreferences prefs;
 JSONObject history;
 String currentId="";
 JSONObject read(String key){
  try{return new JSONObject(prefs.getString(key,"{}"));}catch(Exception ignore){return new JSONObject();}
 }
 void remember(boolean newTrack){
  if(currentId.isEmpty()||p==null)return;
  try{
   history.put("last",currentId).put("pos",p.getCurrentPosition());
   if(newTrack){
    JSONArray past=history.optJSONArray("recent"),next=new JSONArray().put(currentId);
    if(past!=null)for(int j=0;j<past.length()&&next.length()<100;j++)if(!currentId.equals(past.optString(j)))next.put(past.optString(j));
    history.put("recent",next);
    JSONObject counts=history.optJSONObject("stats");if(counts==null)counts=new JSONObject();
    counts.put(currentId,counts.optInt(currentId)+1);history.put("stats",counts);
   }
   prefs.edit().putString("listening",history.toString()).apply();
   lastSave=SystemClock.elapsedRealtime();
  }catch(Exception ignored){}
 }
 void accumulate(){
  long now=SystemClock.elapsedRealtime();
  listenMillis+=(int)Math.max(0,Math.min(1500,now-lastCount));lastCount=now;
  if(listenMillis>=1000)try{
   JSONObject seconds=history.optJSONObject("seconds");if(seconds==null)seconds=new JSONObject();
   seconds.put(currentId,seconds.optInt(currentId)+listenMillis/1000);history.put("seconds",seconds);listenMillis%=1000;
  }catch(Exception ignored){}
  if(now-lastSave>=4000)remember(false);
 }
 void settings(){
  if(p==null)return;
  JSONObject config=read("settings");
  level=config.optBoolean("normalize",true)?prefs.getFloat("g"+currentId,1f):1f;
  JSONArray gains=config.optJSONArray("eq");
  if(eq!=null&&gains!=null)try{
   short[] span=eq.getBandLevelRange();int boost=0;
   for(short n=0;n<eq.getNumberOfBands();n++){
    int hz=eq.getCenterFreq(n)/1000;
    int db=gains.optInt(hz<300?0:hz<3500?1:2);
    boost=Math.max(boost,db);
    eq.setBandLevel(n,(short)Math.max(span[0],Math.min(span[1],db*100)));
   }
   eq.setEnabled(true);
   level*=Math.pow(10,-boost/20.0);
  }catch(Exception e){try{eq.release();}catch(Exception ignore){}eq=null;}
  if(tail==null)p.setVolume(level,level);
 }
 int transitionMs(){
  JSONObject cur=q.optJSONObject(i),next=q.optJSONObject(i+1);
  if(cur==null||next==null)return 0;
  String id=next.optString("id");
  int fadeMs=cur.optInt("fade",5000);
  int bpm=prefs.getInt("b"+currentId,0),b=prefs.getInt("b"+id,0);
  int max=Math.min(10000,duration/4);
  if(next.optInt("ms")>0)max=Math.min(max,next.optInt("ms")/4);
  if(bpm>=55&&bpm<=190){
   int beat=60000/bpm;
   boolean match=b==0||Math.abs(bpm-b)<b*.12;
   fadeMs=beat*(match&&16*beat<=max?16:8*beat<=max?8:4);
  }
  int x=prefs.getInt("k"+currentId,-1),y=prefs.getInt("k"+id,-1);
  if(x>=0&&y>=0){
    int d=(7*Math.abs((x>=12?(x+3)%12:x)-(y>=12?(y+3)%12:y)))%12;
    if(Math.min(d,12-d)>2)fadeMs=Math.min(2400,fadeMs);
  }
  fadeMs=Math.min(max,fadeMs);planned=1;
  float left=prefs.getFloat("phase"+currentId,-1),right=prefs.getFloat("phase"+id,-1);
  if(fadeMs>=2000&&left>=0&&right>=0&&bpm>0&&b>0){
   double r=(double)bpm/b;
   if(r>1.8)r/=2;else if(r<.56)r*=2;
   if(Math.abs(r-1)<=.055){
    planned=(float)r;
    double period=60000.0/bpm,offset=(left-right/r)*1000;
    fadeMs=(int)Math.round(duration-offset-Math.ceil((duration-fadeMs-offset)/period)*period);
   }
  }
  return Math.max(0,fadeMs);
 }
 JSONArray catalog(){
  try{
   android.util.AtomicFile file=new android.util.AtomicFile(new File(getFilesDir(),"library.json"));
   return new JSONObject(new String(file.readFully(),"UTF-8")).getJSONArray("tracks");
  }catch(Exception e){return new JSONArray();}
 }
 public BrowserRoot onGetRoot(String pkg,int uid,Bundle hints){
  if(uid!=android.os.Process.myUid()&&!pkg.equals("com.google.android.projection.gearhead")&&!pkg.equals("com.google.android.gms")&&!pkg.equals("com.google.android.apps.automotive.templates.host"))return null;
  return new BrowserRoot("root",null);
 }
 public void onLoadChildren(String root,Result<java.util.List<android.media.browse.MediaBrowser.MediaItem>> result){
  java.util.List<android.media.browse.MediaBrowser.MediaItem> items=new java.util.ArrayList<>();
  if(root.equals("root")){
   for(String[] r:new String[][]{{"fav","Favoris"},{"recent","Écoutes récentes"},{"all","Mes morceaux"}})
    items.add(new android.media.browse.MediaBrowser.MediaItem(new MediaDescription.Builder().setMediaId(r[0]).setTitle(r[1]).build(),1));
  }else{
   JSONArray rows=catalog(),recent=history.optJSONArray("recent");
   java.util.Map<String,android.media.browse.MediaBrowser.MediaItem> byId=new java.util.HashMap<>();
   for(int k=0;k<rows.length();k++){
    JSONObject t=rows.optJSONObject(k);if(t==null||!t.has("file")||t.isNull("file")||root.equals("fav")&&!t.optBoolean("favorite"))continue;
    String id=t.optString("id");if(!id.matches("[0-9a-f]{64}"))continue;
    android.media.browse.MediaBrowser.MediaItem item=new android.media.browse.MediaBrowser.MediaItem(new MediaDescription.Builder().setMediaId(id).setTitle(t.optString("title")).setSubtitle(t.optString("artist")).build(),2);
    if(root.equals("recent"))byId.put(id,item);
    else items.add(item);
    if(items.size()>=300)break;
   }
   if(root.equals("recent")&&recent!=null)for(int j=0;j<recent.length();j++)if(byId.containsKey(recent.optString(j)))items.add(byId.get(recent.optString(j)));
  }
  result.sendResult(items);
 }
 void carPlay(String id,String query){
  JSONArray rows=catalog(),items=new JSONArray();
  int match=-1;
  for(int n=0;n<rows.length();n++){
   JSONObject t=rows.optJSONObject(n);if(t==null||!t.has("file")||t.isNull("file")||!t.optString("id").matches("[a-f0-9]{64}"))continue;
   if(match<0&&(id.equals(t.optString("id"))||id.isEmpty()&&(t.optString("title")+" "+t.optString("artist")).toLowerCase(java.util.Locale.ROOT).contains(query.toLowerCase(java.util.Locale.ROOT))))match=items.length();
   items.put(t);
  }
  if(match<0)return;
  pending=items.toString();
  startForegroundService(new Intent(this,Player.class).putExtra("start",match).putExtra("mix",true));
 }

 BroadcastReceiver unplug=new BroadcastReceiver(){public void onReceive(Context c,Intent i){pause();}};
 public void onCreate(){
  super.onCreate();active=this;prefs=getSharedPreferences("studio",0);history=read("listening");deadline=prefs.getLong("end",0);if(deadline<System.currentTimeMillis())deadline=0;
  getSystemService(NotificationManager.class).createNotificationChannel(new NotificationChannel("music","Lecture",NotificationManager.IMPORTANCE_LOW));
  session=new MediaSession(this,"Auralis");
  setSessionToken(session.getSessionToken());
  session.setCallback(new MediaSession.Callback(){
   public void onPlayFromMediaId(String id,Bundle e){if(id!=null)carPlay(id,"");}
   public void onPlayFromSearch(String q,Bundle e){carPlay("",q==null?"":q);}
   public void onPause(){pause();}public void onPlay(){if(p!=null)resume();else carPlay(history.optString("last"),"");}
   public void onSkipToPrevious(){action("prev",0);}public void onSkipToNext(){action("next",0);}
   public void onSeekTo(long t){action("seek",(int)t);}public void onStop(){stopSelf();}
  });
  session.setPlaybackState(new PlaybackState.Builder().setActions(PlaybackState.ACTION_PLAY|PlaybackState.ACTION_PLAY_FROM_MEDIA_ID|PlaybackState.ACTION_PLAY_FROM_SEARCH).setState(PlaybackState.STATE_NONE,0,1).build());
  audio=getSystemService(AudioManager.class);
  focus=new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN).setOnAudioFocusChangeListener(v->{
   if(v<0){resumeAfterFocus=v!=-1&&playing();pause();}
   else if(resumeAfterFocus){resumeAfterFocus=false;resume();}
  }).build();
  if(Build.VERSION.SDK_INT>=33)registerReceiver(unplug,new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY),RECEIVER_NOT_EXPORTED);
  else registerReceiver(unplug,new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY));
 }
 public int onStartCommand(Intent intent,int flags,int id){
  if(pending==null||intent==null)return START_NOT_STICKY;
  notifySong("Auralis","");
  try{q=new JSONArray(pending);pending=null;mix=intent.getBooleanExtra("mix",true);start(intent.getIntExtra("start",0),0);}
  catch(Exception e){stopSelf();}
  handler.removeCallbacks(tick);handler.post(tick);
  return START_NOT_STICKY;
 }
 void notifySong(String title,String artist){
  PendingIntent open=PendingIntent.getActivity(this,0,new Intent(this,Home.class).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE);
  startForeground(1,new Notification.Builder(this,"music").setSmallIcon(android.R.drawable.ic_media_play).setContentTitle(title).setContentText(artist).setContentIntent(open).setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken())).build());
 }
 boolean playing(){return p!=null&&p.isPlaying();}
 void endFade(){
  if(oldEQ!=null){oldEQ.release();oldEQ=null;}
  if(tail!=null){tail.release();tail=null;bass(eq,0);}
  if(p!=null){
   if(rate!=1){boolean paused=!playing();speed(1);if(paused&&playing())p.pause();}
   p.setVolume(level,level);
  }
  rate=1;
 }
 void start(int at,int overlap){
  MediaPlayer next=new MediaPlayer();
  try{
   JSONObject song=q.getJSONObject(at);String id=song.getString("id");
   if(!id.matches("[0-9a-f]{64}"))throw new IOException();
   next.setWakeMode(this,PowerManager.PARTIAL_WAKE_LOCK);
   next.setDataSource(new File(getFilesDir(),id).getPath());next.prepare();endFade();
   previous=level;
   if(overlap>0){oldEQ=eq;eq=null;}
   if(eq!=null){eq.release();eq=null;}
   if(overlap>0){tail=p;next.setVolume(0,0);}else if(p!=null)p.release();
   fade=overlap;p=next;i=at;duration=p.getDuration();
   currentId=id;listenMillis=0;
   try{eq=new android.media.audiofx.Equalizer(0,p.getAudioSessionId());}catch(Exception ignore){eq=null;}
   settings();
   int restart=song.optInt("resume",0);song.remove("resume");
   if(restart>0&&restart<duration)p.seekTo(restart);
   p.setOnCompletionListener(mp->{if(mp==p){if(repeat==2)start(i,0);else if(i+1<q.length()||repeat==1)start((i+1)%q.length(),0);else{p.seekTo(0);pause();}}});
   String title=song.optString("title"),artist=song.optString("artist");
   session.setMetadata(new MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE,title).putString(MediaMetadata.METADATA_KEY_ARTIST,artist).putLong(MediaMetadata.METADATA_KEY_DURATION,duration).build());
   session.setActive(true);notifySong(title,artist);resume();if(playing()){
    if(overlap>0){speed(planned);bass(eq,1);}
    remember(true);
    LyricsCache.get(this).lookup(id,title,artist,duration,false);
   }
  }catch(Exception e){next.release();stopSelf();}
 }
 void resume(){if(p!=null&&audio.requestAudioFocus(focus)==AudioManager.AUDIOFOCUS_REQUEST_GRANTED){lastCount=SystemClock.elapsedRealtime();p.start();update();}}
 void pause(){if(playing())p.pause();remember(false);endFade();update();}
 void update(){
  if(p==null)return;
  session.setPlaybackState(new PlaybackState.Builder().setActions(PlaybackState.ACTION_PLAY_FROM_MEDIA_ID|PlaybackState.ACTION_PLAY_FROM_SEARCH|PlaybackState.ACTION_PLAY|PlaybackState.ACTION_PAUSE|PlaybackState.ACTION_PLAY_PAUSE|PlaybackState.ACTION_SEEK_TO|PlaybackState.ACTION_SKIP_TO_NEXT|PlaybackState.ACTION_SKIP_TO_PREVIOUS|PlaybackState.ACTION_STOP).setState(playing()?3:2,p.getCurrentPosition(),playing()?1:0).build());
  publish();
 }
 void action(String c,int n){
  if(p==null)return;
  if(c.equals("toggle")){if(playing())pause();else resume();}
  if(c.equals("next"))start((i+1)%q.length(),0);
  if(c.equals("prev")){if(p.getCurrentPosition()>4000)action("seek",0);else start((i+q.length()-1)%q.length(),0);}
  if(c.equals("seek")){endFade();p.seekTo(n);update();}
  if(c.equals("mix")){mix=n==1;if(!mix)endFade();}
  if(c.equals("repeat"))repeat=n;
  if(c.equals("index")&&n>=0&&n<q.length())start(n,0);
  if(c.equals("stop"))stopSelf();
 }
 void publish(){if(p!=null)state="{\"id\":\""+q.optJSONObject(i).optString("id")+"\",\"i\":"+i+",\"t\":"+p.getCurrentPosition()+",\"d\":"+duration+",\"on\":"+playing() +",\"eq\":"+(eq!=null)+"}";}
 Runnable tick=new Runnable(){public void run(){
  if(deadline>0&&System.currentTimeMillis()>=deadline){
   deadline=0;resumeAfterFocus=false;prefs.edit().remove("end").apply();pause();
  }
  if(playing()){
   accumulate();
   int pos=p.getCurrentPosition(),left=duration-pos;
   if(tail!=null){
    float f=Math.min(1,pos/(float)fade);
    bass(eq,Math.max(0,1-2*f));bass(oldEQ,Math.min(1,2*f));
    speed(1+(planned-1)*Math.min(1,2*(1-f)));
    if(f>=1||!tail.isPlaying())endFade();else{float old=previous*(float)Math.cos(f*Math.PI/2),fresh=level*(float)Math.sin(f*Math.PI/2);tail.setVolume(old,old);p.setVolume(fresh,fresh);}
   }else if(mix&&repeat!=2&&i+1<q.length()&&left>100&&left<=transitionMs())start(i+1,left);
   publish();
  }
  handler.postDelayed(this,tail!=null||(playing()&&mix&&duration-p.getCurrentPosition()<11000)?35:220);
 }};
 public void onDestroy(){
  remember(false);if(eq!=null)eq.release();if(oldEQ!=null)oldEQ.release();
  handler.removeCallbacks(tick);unregisterReceiver(unplug);audio.abandonAudioFocusRequest(focus);
  if(tail!=null)tail.release();if(p!=null)p.release();session.release();active=null;state="{}";stopForeground(true);super.onDestroy();
 }
}
