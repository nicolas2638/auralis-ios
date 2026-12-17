package be.auralis.music;

import java.io.*;
import java.util.*;
import java.text.Normalizer;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;
import java.util.regex.Pattern;
import javax.net.ssl.HttpsURLConnection;
import android.content.Context;
import android.content.SharedPreferences;
import android.util.AtomicFile;
import android.net.Uri;
import org.json.*;

final class LyricsCache {
 private static LyricsCache instance;
 static synchronized LyricsCache get(Context context){
  if(instance==null)instance=new LyricsCache(context.getApplicationContext());
  return instance;
 }
 private final File root;
 private final SharedPreferences prefs;
 private final AtomicInteger changed=new AtomicInteger();
 private final ThreadPoolExecutor requests=new ThreadPoolExecutor(1,1,25L,TimeUnit.SECONDS,
  new ArrayBlockingQueue<Runnable>(1),new ThreadPoolExecutor.DiscardOldestPolicy());
 private long nextRequest;
 private int generation;
 private String requested="",message="";
 private static final Pattern IDENTIFIER=Pattern.compile("[0-9a-f]{64}");
 private static final Pattern TIMED=Pattern.compile("\\[\\d{1,3}:[0-5]?\\d");
 private LyricsCache(Context context){
  root=new File(context.getNoBackupFilesDir(),"lyrics41");
  prefs=context.getSharedPreferences("lyrics41",0);
  requests.allowCoreThreadTimeOut(true);
 }
 boolean enabled(){return prefs.getBoolean("auto",true);}
 int version(){return changed.get();}
 synchronized void enable(boolean on){
  prefs.edit().putBoolean("auto",on).apply();
  if(!on)cancel();
  changed.incrementAndGet();
 }
 private void cancel(){
  requests.getQueue().clear();
  requested="";message="";generation++;
 }
 synchronized void manual(String id){
  if(!IDENTIFIER.matcher(id).matches())return;
  prefs.edit().putBoolean("own."+id,true).apply();
  if(requested.equals(id))cancel();
  changed.incrementAndGet();
 }
 synchronized void erase(){
  cancel();
  File[] files=root.listFiles();
  if(files!=null)for(File file:files)file.delete();
  changed.incrementAndGet();
 }
 private AtomicFile storage(String id){return new AtomicFile(new File(root,id+".json"));}
 private JSONObject read(String id){
  if(!IDENTIFIER.matcher(id).matches())return new JSONObject();
  try{return new JSONObject(new String(storage(id).readFully(),StandardCharsets.UTF_8));}
  catch(Exception ignored){return new JSONObject();}
 }
 private void save(String id,String body)throws Exception{
  if(!root.isDirectory()&&!root.mkdirs())throw new IOException();
  JSONObject record=new JSONObject().put("text",body);
  if(body.isEmpty())record.put("retry",System.currentTimeMillis()+86400000L);
  AtomicFile file=storage(id);
  FileOutputStream stream=null;
  try{
   stream=file.startWrite();
   stream.write(record.toString().getBytes(StandardCharsets.UTF_8));
   file.finishWrite(stream);
  }catch(Exception e){if(stream!=null)file.failWrite(stream);throw e;}
 }
 synchronized String display(String id){
  JSONObject record=read(id);
  String status=requested.equals(id)?message:"";
  if(!record.optString("text").isEmpty())status="LRCLIB · Disponible hors ligne";
  else if(status.isEmpty()&&record.optLong("retry")>System.currentTimeMillis())status="Aucune correspondance sûre. Réessaie plus tard.";
  else if(status.isEmpty())status=enabled()?"Aucune parole enregistrée.":"Recherche automatique désactivée.";
  try{record.put("status",status);}catch(Exception ignored){}
  return record.toString();
 }
 private synchronized void status(int token,String id,String value){
  if(token==generation && requested.equals(id)){message=value;changed.incrementAndGet();}
 }
 synchronized void lookup(String id,String title,String artist,int durationMs,boolean explicit){
  if(!IDENTIFIER.matcher(id).matches()||(!explicit&&!enabled())||prefs.getBoolean("own."+id,false))return;
  if(title==null||title.trim().isEmpty()||title.length()>300||artist==null||artist.length()>250)return;
  if(id.equals(requested)&&message.equals("Recherche sur LRCLIB…"))return;
  JSONObject item=read(id);
  if(!item.optString("text").isEmpty()||(!explicit&&item.optLong("retry")>System.currentTimeMillis()))return;
  int token=generation;
  requested=id;status(token,id,"Recherche sur LRCLIB…");
  requests.execute(()->{
   HttpsURLConnection con=null;
   try{
    long delay=nextRequest-android.os.SystemClock.elapsedRealtime();
    if(delay>0)Thread.sleep(Math.min(delay,2000));
    synchronized(this){
     if(token!=generation||prefs.getBoolean("own."+id,false)||!read(id).optString("text").isEmpty())return;
    }
    if(prefs.getLong("backoff",0)>System.currentTimeMillis()){
     status(token,id,"LRCLIB demande une pause. Réessaie plus tard.");return;
    }
    Uri.Builder u=Uri.parse("https://lrclib.net/api/search").buildUpon().appendQueryParameter("track_name",title.trim());
    if(!artist.trim().isEmpty())u.appendQueryParameter("artist_name",artist.trim());
    con=(HttpsURLConnection)new URL(u.build().toString()).openConnection();
    con.setInstanceFollowRedirects(false);con.setConnectTimeout(8000);con.setReadTimeout(12000);
    con.setUseCaches(false);
    con.setRequestProperty("Accept","application/json");
    con.setRequestProperty("User-Agent","Auralis v4.1.0 (https://github.com/nicolas2638/auralis-ios)");
    int code=con.getResponseCode();
    if(code==429||con.getHeaderField("Retry-After")!=null){
     long delayMs=1000L*Math.max(2,con.getHeaderFieldInt("Retry-After",120));
     prefs.edit().putLong("backoff",System.currentTimeMillis()+delayMs+1000+new Random().nextInt(3000)).apply();
     status(token,id,"LRCLIB demande une pause. Réessaie plus tard.");return;
    }
    if(code!=200)throw new IOException();
    String body;
    try(InputStream in=con.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){
     byte[] b=new byte[16384];int n;
     while((n=in.read(b))!=-1){if(out.size()+n>4194304)throw new IOException();out.write(b,0,n);}
     body=choose(new JSONArray(out.toString("UTF-8")),title,artist,durationMs/1000.0);
    }
    synchronized(this){
     if(token!=generation||prefs.getBoolean("own."+id,false))return;
     save(id,body);
     status(token,id,body.isEmpty()?"Pas de correspondance sûre. Importe un fichier LRC.":"LRCLIB · Disponible hors ligne");
     changed.incrementAndGet();
    }
   }catch(Exception e){status(token,id,"Paroles indisponibles. Vérifie la connexion et réessaie.");}
   finally{if(con!=null)con.disconnect();nextRequest=android.os.SystemClock.elapsedRealtime()+1500;}
  });
 }
 static String clean(String s){
  return Normalizer.normalize(s,Normalizer.Form.NFKD).replaceAll("\\p{M}","").toLowerCase(Locale.ROOT).replaceAll("[^\\p{L}\\p{N}]+"," ").trim();
 }
 private static String value(JSONObject obj,String key){return obj.isNull(key)?"":obj.optString(key).trim();}
 static String choose(JSONArray rows,String title,String artist,double duration){
  String t=clean(title),a=clean(artist),best="";
  if(t.isEmpty())return "";
  double score=-1;
  HashSet<String> artists=new HashSet<>();
  for(int i=0;i<rows.length();i++){
   JSONObject x=rows.optJSONObject(i);if(x==null||x.optBoolean("instrumental"))continue;
   String name=value(x,"trackName"),other=clean(value(x,"artistName"));
   if(name.isEmpty())name=value(x,"name");
   if(!clean(name).equals(t)||(!a.isEmpty()&&!a.equals(other)))continue;
   double d=x.optDouble("duration",0);boolean known=duration>0&&d>0;
   double gap=known?Math.abs(duration-d):0;
   if(gap>7||a.isEmpty()&&(!known||gap>2))continue;
   String timed=value(x,"syncedLyrics");boolean sync=TIMED.matcher(timed).find();
   String text=sync?timed:value(x,"plainLyrics");
   if(text.isEmpty()||text.getBytes(StandardCharsets.UTF_8).length>250000)continue;
   artists.add(other);
   double rank=(sync?20:0)+(known?8-gap:0);
   if(rank>score){best=text;score=rank;}
  }
  return a.isEmpty()&&artists.size()!=1?"":best;
 }
}
