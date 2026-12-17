package be.auralis.music;
import android.content.*;
import android.content.pm.*;
import android.media.*;
import android.media.browse.MediaBrowser;
import android.media.session.*;
import android.os.*;
import java.util.*;
import org.json.JSONObject;

// Use the public Android media client contract only. Never launch an Activity.
final class Lyra {
 static final String PKG="com.musicapp.lyra";
 final Home home;
 final Handler timer=new Handler(Looper.getMainLooper());
 MediaBrowser browser;
 MediaController controller;
 MediaController.Callback callback;
 final List<ComponentName> services=new ArrayList<>();
 int gen;
 String last="";
 boolean changed,started,wasPlaying;
 Lyra(Home owner){home=owner;}
 void show(String status,boolean controls){
  home.post("lyraInfo("+JSONObject.quote(status)+","+controls+")");
 }
 void clear(){
  gen++;timer.removeCallbacksAndMessages(null);
  if(controller!=null&&callback!=null)controller.unregisterCallback(callback);
  if(browser!=null)browser.disconnect();
  controller=null;browser=null;callback=null;
 }
 void search(String q){
  clear();services.clear();changed=started=false;
  if(q.trim().isEmpty())return;
  try{
   PackageManager pm=home.getPackageManager();
   pm.getApplicationInfo(PKG,0);
   for(String action:new String[]{"android.media.browse.MediaBrowserService","androidx.media3.session.MediaLibraryService"}){
    for(ResolveInfo r:pm.queryIntentServices(new Intent(action).setPackage(PKG),0)){
     ServiceInfo s=r.serviceInfo;
     if(s==null||!PKG.equals(s.packageName)||!s.exported)continue;
     ComponentName c=new ComponentName(s.packageName,s.name);if(!services.contains(c))services.add(c);
    }
   }
   show("Recherche dans Lyra…",false);connect(q);
  }catch(PackageManager.NameNotFoundException e){show("Lyra Music n’est pas installée sur ce téléphone. Tes listes importées restent accessibles.",false);}
  catch(Exception e){clear();show("Lyra ne permet pas cette connexion.",false);}
 }
 void connect(String q){
  clear();
  if(services.isEmpty()){show("Lyra ne propose pas de commande compatible à Auralis. Recherche disponible dans les listes importées.",false);return;}
  final int attempt=gen;
  try{
   browser=new MediaBrowser(home,services.remove(0),new MediaBrowser.ConnectionCallback(){
    public void onConnectionFailed(){if(attempt==gen)connect(q);}
    public void onConnectionSuspended(){if(attempt==gen){clear();show("Connexion à Lyra interrompue.",false);}}
    public void onConnected(){
     if(attempt!=gen)return;
     timer.removeCallbacksAndMessages(null);
     try{
      controller=new MediaController(home,browser.getSessionToken());
      if(!PKG.equals(controller.getPackageName())){clear();show("Service Lyra non reconnu.",false);return;}
      PlaybackState before=controller.getPlaybackState();
      wasPlaying=before!=null&&before.getState()==PlaybackState.STATE_PLAYING;
      last=title();
      callback=new MediaController.Callback(){
       public void onPlaybackStateChanged(PlaybackState s){if(gen==attempt)check();}
       public void onMetadataChanged(MediaMetadata m){if(gen==attempt)check();}
       public void onSessionDestroyed(){if(gen==attempt){clear();show("Session Lyra fermée.",false);}}
      };
      controller.registerCallback(callback,timer);
      controller.getTransportControls().playFromSearch(q,new Bundle());
      timer.postDelayed(()->{
       if(gen==attempt&&!started){check();if(!started){clear();show("Aucune lecture confirmée par Lyra. Essaie un titre et un artiste, ou un fichier importé.",false);}}
      },12000);
     }catch(Exception e){clear();show("Commande refusée par Lyra.",false);}
    }
   },null);
   timer.postDelayed(()->{if(gen==attempt&&controller==null)connect(q);},5500);
   browser.connect();
  }catch(Exception e){connect(q);}
 }
 String title(){
  MediaMetadata m=controller.getMetadata();
  if(m==null)return "";
  MediaDescription d=m.getDescription();
  return (d.getTitle()==null?"":d.getTitle().toString())+(d.getSubtitle()==null?"":" · "+d.getSubtitle());
 }
 void check(){
  try{
   PlaybackState s=controller.getPlaybackState();if(s==null)return;
   boolean playing=s.getState()==PlaybackState.STATE_PLAYING;
   if(!playing)changed=true;
   String name=title();
   if(playing&&(!wasPlaying||changed||(!name.isEmpty()&&!last.equals(name)))){
    if(!started&&Player.active!=null)Player.active.action("stop",0);
    started=true;
   }
   if(started)show((playing?"Lyra en lecture":"Lyra en pause")+(name.isEmpty()?"":" · "+name),true);
  }catch(Exception e){clear();show("Lyra indisponible.",false);}
 }
 void control(String what){
  if(controller==null||!started)return;
  try{
   MediaController.TransportControls c=controller.getTransportControls();
   if(what.equals("pause"))c.pause();
   if(what.equals("play"))c.play();
   if(what.equals("next"))c.skipToNext();
  }catch(Exception ignored){}
 }
}
