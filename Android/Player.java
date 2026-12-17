package be.auralis.music;
import android.app.*;
import android.content.*;
import android.media.*;
import android.media.session.*;
import android.os.*;
import java.io.*;
import org.json.*;

public class Player extends Service {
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
 public IBinder onBind(Intent intent){return null;}
 BroadcastReceiver unplug=new BroadcastReceiver(){public void onReceive(Context c,Intent i){pause();}};
 public void onCreate(){
  super.onCreate();active=this;
  getSystemService(NotificationManager.class).createNotificationChannel(new NotificationChannel("music","Lecture",NotificationManager.IMPORTANCE_LOW));
  session=new MediaSession(this,"Auralis");
  session.setCallback(new MediaSession.Callback(){
   public void onPause(){pause();}public void onPlay(){resume();}
   public void onSkipToPrevious(){action("prev",0);}public void onSkipToNext(){action("next",0);}
   public void onSeekTo(long t){action("seek",(int)t);}public void onStop(){stopSelf();}
  });
  audio=getSystemService(AudioManager.class);
  focus=new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN).setOnAudioFocusChangeListener(v->{
   if(v<0){resumeAfterFocus=v!=-1&&playing();pause();}
   else if(resumeAfterFocus){resumeAfterFocus=false;resume();}
  }).build();
  if(Build.VERSION.SDK_INT>=33)registerReceiver(unplug,new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY),RECEIVER_NOT_EXPORTED);
  else registerReceiver(unplug,new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY));
 }
 public int onStartCommand(Intent intent,int flags,int id){
  notifySong("Auralis","");
  try{q=new JSONArray(pending);mix=intent.getBooleanExtra("mix",true);start(intent.getIntExtra("start",0),0);}
  catch(Exception e){stopSelf();}
  handler.removeCallbacks(tick);handler.post(tick);
  return START_NOT_STICKY;
 }
 void notifySong(String title,String artist){
  PendingIntent open=PendingIntent.getActivity(this,0,new Intent(this,Home.class).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE);
  startForeground(1,new Notification.Builder(this,"music").setSmallIcon(android.R.drawable.ic_media_play).setContentTitle(title).setContentText(artist).setContentIntent(open).setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken())).build());
 }
 boolean playing(){return p!=null&&p.isPlaying();}
 void endFade(){if(tail!=null){tail.release();tail=null;}if(p!=null)p.setVolume(1,1);}
 void start(int at,int overlap){
  MediaPlayer next=new MediaPlayer();
  try{
   JSONObject song=q.getJSONObject(at);String id=song.getString("id");
   if(!id.matches("[0-9a-f]{64}"))throw new IOException();
   next.setWakeMode(this,PowerManager.PARTIAL_WAKE_LOCK);
   next.setDataSource(new File(getFilesDir(),id).getPath());next.prepare();endFade();
   if(overlap>0){tail=p;next.setVolume(0,0);}else if(p!=null)p.release();
   fade=overlap;p=next;i=at;duration=p.getDuration();
   p.setOnCompletionListener(mp->{if(mp==p){if(repeat==2)start(i,0);else if(i+1<q.length()||repeat==1)start((i+1)%q.length(),0);else{p.seekTo(0);pause();}}});
   String title=song.optString("title"),artist=song.optString("artist");
   session.setMetadata(new MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE,title).putString(MediaMetadata.METADATA_KEY_ARTIST,artist).putLong(MediaMetadata.METADATA_KEY_DURATION,duration).build());
   session.setActive(true);notifySong(title,artist);resume();
  }catch(Exception e){next.release();stopSelf();}
 }
 void resume(){if(p!=null&&audio.requestAudioFocus(focus)==AudioManager.AUDIOFOCUS_REQUEST_GRANTED){p.start();update();}}
 void pause(){if(playing())p.pause();endFade();update();}
 void update(){
  if(p==null)return;
  session.setPlaybackState(new PlaybackState.Builder().setActions(PlaybackState.ACTION_PLAY|PlaybackState.ACTION_PAUSE|PlaybackState.ACTION_PLAY_PAUSE|PlaybackState.ACTION_SEEK_TO|PlaybackState.ACTION_SKIP_TO_NEXT|PlaybackState.ACTION_SKIP_TO_PREVIOUS|PlaybackState.ACTION_STOP).setState(playing()?3:2,p.getCurrentPosition(),playing()?1:0).build());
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
 void publish(){if(p!=null)state="{\"id\":\""+q.optJSONObject(i).optString("id")+"\",\"i\":"+i+",\"t\":"+p.getCurrentPosition()+",\"d\":"+duration+",\"on\":"+playing()+"}";}
 Runnable tick=new Runnable(){public void run(){
  if(playing()){
   int pos=p.getCurrentPosition(),left=duration-pos;
   if(tail!=null){
    float f=Math.min(1,pos/(float)fade);
    if(f>=1||!tail.isPlaying())endFade();else{tail.setVolume(1-f,1-f);p.setVolume(f,f);}
   }else if(mix&&repeat!=2&&i+1<q.length()&&left>100&&left<=q.optJSONObject(i).optInt("fade"))start(i+1,left);
   publish();
  }
  handler.postDelayed(this,tail!=null?45:220);
 }};
 public void onDestroy(){
  handler.removeCallbacks(tick);unregisterReceiver(unplug);audio.abandonAudioFocusRequest(focus);
  if(tail!=null)tail.release();if(p!=null)p.release();session.release();active=null;state="{}";stopForeground(true);super.onDestroy();
 }
}
