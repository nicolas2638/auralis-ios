package be.auralis.music;

import java.io.*;
import java.util.*;
import java.nio.*;
import java.nio.charset.StandardCharsets;
import java.net.*;
import javax.net.ssl.HttpsURLConnection;
import android.content.*;
import android.graphics.*;
import android.media.*;
import android.net.Uri;
import android.speech.RecognizerIntent;
import android.util.AtomicFile;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import org.json.*;

final class Extras {
 final Home app;
 final File keys;
 volatile String chunk="";
 volatile boolean recording,closed;
 Extras(Home home){app=home; keys=new File(home.getNoBackupFilesDir(),"acoustic5");}
 void send(String name,String s){if(!closed)app.post(name+"("+JSONObject.quote(s)+")");}
 static boolean valid(String id){return id!=null&&id.matches("[0-9a-f]{64}");}
 @JavascriptInterface public void update(){
  new Thread(()->{
   HttpsURLConnection h=null;
   try{
    h=(HttpsURLConnection)new URL("https://raw.githubusercontent.com/nicolas2638/auralis-ios/auralis-5/version.json").openConnection();
    h.setInstanceFollowRedirects(false);h.setUseCaches(false);h.setConnectTimeout(7000);h.setReadTimeout(7000);
    if(h.getResponseCode()!=200)throw new IOException();
    try(InputStream in=h.getInputStream();ByteArrayOutputStream data=new ByteArrayOutputStream()){
     for(int b;(b=in.read())!=-1;){if(data.size()>2048)throw new IOException();data.write(b);}
     JSONObject obj=new JSONObject(data.toString("UTF-8"));
     send("newVersion",obj.getInt("build")>500?obj.getString("version"):"ok");
    }
   }catch(Exception e){send("newVersion","");}finally{if(h!=null)h.disconnect();}
  }).start();
 }
 @JavascriptInterface public void releases(){
  app.runOnUiThread(()->{
   try{app.startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse("https://github.com/nicolas2638/auralis-ios/actions?query=branch%3Aauralis-5")));}
   catch(Exception e){app.notice("Navigateur indisponible.");}
  });
 }
 @JavascriptInterface public void pc(String action,String id,double position){
  Computer pc=app.pc;
  if(pc==null){app.notice("Scanne d’abord le QR code du PC.");return;}
  new Thread(()->{
   try{
    if(!action.matches("prev|next|toggle|pause|read|take|handoff"))throw new IOException();
    if(!action.equals("read")&&!action.equals("take")){
     JSONObject body=new JSONObject().put("cmd",action).put("id",valid(id)?id:"").put("position",position);
     pc.text("control",body.toString());
     Thread.sleep(500);
    }
    String raw=pc.text("control",null);
    if(raw.length()>8192)throw new IOException();
    if(app.pc==pc)app.post("pcAnswer('"+action+"',"+JSONObject.quote(raw)+")");
   }catch(Exception e){app.notice("Vérifie le partage sur Auralis 5 Windows et le réseau Wi-Fi.");}
  }).start();
 }
 @JavascriptInterface public void voice(String language){
  app.runOnUiThread(()->{
   Intent speak=new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
   speak.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
   speak.putExtra(RecognizerIntent.EXTRA_LANGUAGE,language.equals("it-IT")?"it-IT":"fr-FR");
   speak.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE,true);
   speak.putExtra(RecognizerIntent.EXTRA_PROMPT,"Lecture · Pause · Suivant · Précédent · Favori");
   try{app.startActivityForResult(speak,95);}
   catch(Exception e){app.notice("Reconnaissance vocale indisponible sur cet appareil.");}
  });
 }
 @JavascriptInterface public void art(String id){
  if(!valid(id))return;
  app.samples.execute(()->{
   MediaMetadataRetriever m=new MediaMetadataRetriever();
   String data="";
   try{
    m.setDataSource(new File(app.getFilesDir(),id).getPath());
    byte[] cover=m.getEmbeddedPicture();
    if(cover!=null&&cover.length<12000000){
     BitmapFactory.Options opts=new BitmapFactory.Options();opts.inJustDecodeBounds=true;
     BitmapFactory.decodeByteArray(cover,0,cover.length,opts);
     opts.inJustDecodeBounds=false;opts.inSampleSize=Math.max(1,Math.max(opts.outWidth,opts.outHeight)/380);
     Bitmap b=BitmapFactory.decodeByteArray(cover,0,cover.length,opts);
     if(b!=null){
      ByteArrayOutputStream out=new ByteArrayOutputStream();
      b.compress(Bitmap.CompressFormat.JPEG,82,out);b.recycle();
      data="data:image/jpeg;base64,"+Base64.encodeToString(out.toByteArray(),Base64.NO_WRAP);
     }
    }
   }catch(Exception e){}finally{try{m.release();}catch(Exception ignore){}}
   if(!closed)app.post("setArt('"+id+"','"+data+"')");
  });
 }
 @JavascriptInterface public String key(String id){
  if(valid(id))try{return new String(new AtomicFile(new File(keys,id)).readFully(),StandardCharsets.UTF_8);}catch(Exception e){}
  return "";
 }
 @JavascriptInterface public boolean keep(String id,String data){
  chunk="";
  if(!valid(id)||data.length()<90||data.length()>23000)return false;
  keys.mkdirs();
  AtomicFile f=new AtomicFile(new File(keys,id));FileOutputStream stream=null;
  try{
   stream=f.startWrite();stream.write(data.getBytes(StandardCharsets.UTF_8));f.finishWrite(stream);return true;
  }catch(Exception e){if(stream!=null)f.failWrite(stream);return false;}
 }
 @JavascriptInterface public void decode(String id){
  if(!valid(id))return;
  app.samples.execute(()->{
   try{chunk=SoundSample.read(new File(app.getFilesDir(),id),true);}
   catch(Exception e){chunk="";}
   if(!closed)app.post("decodedKey('"+id+"',"+chunk.length()+")");
  });
 }
 @JavascriptInterface public String slice(int start){
  String s=chunk;
  if(start<0||start>=s.length())return "";
  return s.substring(start,Math.min(start+128000,s.length()));
 }
 @JavascriptInterface public void record(){
  app.runOnUiThread(()->{
   if(recording)return;
   if(app.checkSelfPermission(android.Manifest.permission.RECORD_AUDIO)!=0){
    app.requestPermissions(new String[]{android.Manifest.permission.RECORD_AUDIO},96);return;
   }
   if(Player.active!=null&&Player.active.playing())Player.active.pause();
   app.lyra.control("pause");
   recording=true;
   app.post("soundNote('Écoute en cours · 6 s')");
   new Thread(this::capture).start();
  });
 }
 private void capture(){
  AudioRecord r=null;String raw="";
  try{
   int size=AudioRecord.getMinBufferSize(16000,AudioFormat.CHANNEL_IN_MONO,AudioFormat.ENCODING_PCM_16BIT);
   r=new AudioRecord(MediaRecorder.AudioSource.MIC,16000,AudioFormat.CHANNEL_IN_MONO,AudioFormat.ENCODING_PCM_16BIT,Math.max(8192,size*2));
   r.startRecording();
   short[] data=new short[16000*6];
   int n=0;
   while(n<data.length&&!closed&&recording){
    int read=r.read(data,n,Math.min(1600,data.length-n));
    if(read<=0)throw new IOException();
    n+=read;
   }
   if(recording&&n==data.length){
    ByteBuffer mono=ByteBuffer.allocate(data.length/2).order(ByteOrder.LITTLE_ENDIAN);
    for(int i=0;i<n;i+=4)mono.putShort((short)((data[i]+data[i+1]+data[i+2]+data[i+3])/4));
    raw=Base64.encodeToString(mono.array(),Base64.NO_WRAP);
   }
  }catch(Exception ignore){}
  finally{
   if(r!=null){try{r.stop();}catch(Exception e){}r.release();}
   recording=false;send("captured",raw);
  }
 }
}
