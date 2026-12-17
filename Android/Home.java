package be.auralis.music;

import java.io.*;
import java.util.*;
import java.security.*;
import org.json.*;
import android.app.*;
import android.content.*;
import android.database.Cursor;
import android.media.*;
import android.net.Uri;
import android.os.*;
import android.provider.*;
import android.webkit.*;
import android.widget.Toast;

public class Home extends Activity {
 WebView page;
 Extras extra;
 Lyra lyra;
 android.util.AtomicFile db;
 volatile boolean importing;
 public void onCreate(Bundle b){
  super.onCreate(b);lyra=new Lyra(this);
  db=new android.util.AtomicFile(new File(getFilesDir(),"library.json"));
  getWindow().setStatusBarColor(0xff0c0e12);getWindow().setNavigationBarColor(0xff0c0e12);
  page=new WebView(this);page.setBackgroundColor(0xff0c0e12);
  page.getSettings().setJavaScriptEnabled(true);
  page.getSettings().setAllowFileAccess(false);page.getSettings().setAllowContentAccess(false);
  page.setWebViewClient(new WebViewClient(){
   public boolean shouldOverrideUrlLoading(WebView w,WebResourceRequest r){return true;}
  });
  extra=new Extras(this);page.addJavascriptInterface(extra,"Plus");
  page.addJavascriptInterface(new Bridge(),"Device");
  setContentView(page);page.loadUrl("file:///android_asset/index.html");
 }
 public void onBackPressed(){page.evaluateJavascript("back()",null);}
 public void onStop(){super.onStop();if(extra!=null)extra.recording=false;}
 public void onDestroy(){extra.closed=true;samples.shutdownNow();cancelSync=true;lyra.clear();page.destroy();super.onDestroy();}
 void post(String code){runOnUiThread(()->{if(!isDestroyed())page.evaluateJavascript(code,null);});}
 void notice(String t){runOnUiThread(()->Toast.makeText(this,t,Toast.LENGTH_LONG).show());}
 volatile Computer pc;
 volatile boolean cancelSync;
 final Set<String> existing=new HashSet<>();
 final java.util.concurrent.ExecutorService samples=java.util.concurrent.Executors.newSingleThreadExecutor();
 void scanPC(){
  if(checkSelfPermission(android.Manifest.permission.CAMERA)!=0)requestPermissions(new String[]{android.Manifest.permission.CAMERA},88);
  else startActivityForResult(new Intent(this,PairCamera.class),88);
 }
 public void onRequestPermissionsResult(int code,String[] perms,int[] result){
  super.onRequestPermissionsResult(code,perms,result);
  if(code==96){
   if(result.length>0&&result[0]==0)extra.record();else notice("Autorise le micro pour identifier un morceau.");
   return;
  }
  if(code==88&&result.length>0&&result[0]==0)scanPC();
 }
 class Bridge {
  @JavascriptInterface public boolean autoLyrics(){return LyricsCache.get(Home.this).enabled();}
  @JavascriptInterface public void toggleLyrics(boolean value){LyricsCache.get(Home.this).enable(value);}
  @JavascriptInterface public void eraseLyrics(){LyricsCache.get(Home.this).erase();}
  @JavascriptInterface public String cachedLyrics(String id){return LyricsCache.get(Home.this).display(id);}
  @JavascriptInterface public int lyricsVersion(){return LyricsCache.get(Home.this).version();}
  @JavascriptInterface public void manualLyrics(String id){LyricsCache.get(Home.this).manual(id);}
  @JavascriptInterface public void tryLyrics(String id,String title,String artist,int duration){
   LyricsCache.get(Home.this).lookup(id,title,artist,duration,true);
  }
  @JavascriptInterface public String journal(){return getSharedPreferences("studio",0).getString("listening","{}");}
  @JavascriptInterface public void forget(){runOnUiThread(()->{
   if(Player.active!=null)Player.active.history=new JSONObject();
   getSharedPreferences("studio",0).edit().remove("listening").apply();
  });}
  @JavascriptInterface public void configure(String settings){
   if(settings.length()>4096)return;
   getSharedPreferences("studio",0).edit().putString("settings",settings).apply();
   runOnUiThread(()->{if(Player.active!=null)Player.active.settings();});
  }
  @JavascriptInterface public String config(){return getSharedPreferences("studio",0).getString("settings","{}");}
  @JavascriptInterface public void sound(String id,double gain,int bpm,int key,double phase){
   if(!id.matches("[0-9a-f]{64}"))return;
   getSharedPreferences("studio",0).edit().putFloat("g"+id,(float)Math.max(.2,Math.min(1,gain))).putInt("b"+id,bpm).putInt("k"+id,key).putFloat("phase"+id,(float)phase).apply();
   runOnUiThread(()->{if(Player.active!=null)Player.active.settings();});
  }
  @JavascriptInterface public void sample(String id){
   if(!id.matches("[a-f0-9]{64}"))return;
   samples.execute(()->{
    try{String data=SoundSample.read(new File(getFilesDir(),id));post("sampled('"+id+"','"+data+"')");}catch(Exception ignore){}
   });
  }
  @JavascriptInterface public void timer(int min){
   long end=min>0?System.currentTimeMillis()+Math.min(120,min)*60000L:0;
   getSharedPreferences("studio",0).edit().putLong("end",end).apply();
   runOnUiThread(()->{if(Player.active!=null)Player.active.deadline=end;});
  }
  @JavascriptInterface public long deadline(){return getSharedPreferences("studio",0).getLong("end",0);}
  @JavascriptInterface public void scan(){runOnUiThread(()->scanPC());}
  @JavascriptInterface public void sync(String mode,String value){
   if(mode.equals("stop")){cancelSync=true;pc=null;post("pcState(0,false)");return;}
   Computer linked=pc;
   if(linked==null){notice("Scanne le QR code du PC dans Studio.");return;}
   if(importing){notice("Un transfert est déjà en cours.");return;}
   importing=true;cancelSync=false;
   new Thread(()->{
    try{
     if(mode.equals("send")){
      linked.text("share",value);notice("Confirme la réception sur le PC.");
     }else if(mode.equals("ask")){
      post("suggest("+JSONObject.quote(value)+","+JSONObject.quote(linked.text("mix",value))+")");
     }else{
      errors=count=0;batch=new JSONArray();existing.clear();
      JSONArray ids=new JSONArray(value);
      for(int i=0;i<ids.length();i++)existing.add(ids.optString(i));
      try{linked.sync(Home.this,mode.equals("audio"));}finally{flush();}
      notice(cancelSync?"Transfert interrompu.":count+" morceaux copiés · "+errors+" erreurs");
     }
    }catch(Exception e){
     if(mode.equals("ask")){post("suggest("+JSONObject.quote(value)+",'')");notice("Ollama indisponible. Recherche locale utilisée.");}
     else notice("Vérifie le partage Wi-Fi et l’espace disponible.");
    }finally{importing=false;post("progress('')");}
   }).start();
  }

  @JavascriptInterface public void searchLyra(String q){runOnUiThread(()->lyra.search(q));}
  @JavascriptInterface public void lyraControl(String code){runOnUiThread(()->lyra.control(code));}
  @JavascriptInterface public void exit(){runOnUiThread(()->moveTaskToBack(true));}
  @JavascriptInterface public String read(){
   try{return new String(db.readFully(),"UTF-8");}catch(Exception e){return "{\"tracks\":[],\"playlists\":[],\"automix\":true}";}
  }
  @JavascriptInterface public void save(String value){
   FileOutputStream out=null;
   try{out=db.startWrite();out.write(value.getBytes("UTF-8"));db.finishWrite(out);}
   catch(Exception e){if(out!=null)db.failWrite(out);notice("Erreur de sauvegarde. Vérifie l’espace libre.");}
  }
  @JavascriptInterface public void choose(int mode){
   if(importing)return;
   runOnUiThread(()->{
    Intent i=new Intent(mode==2?Intent.ACTION_OPEN_DOCUMENT_TREE:Intent.ACTION_OPEN_DOCUMENT);
    if(mode!=2)i.addCategory(Intent.CATEGORY_OPENABLE).setType(mode==1?"audio/*":"*/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE,true);
    try{startActivityForResult(i,mode);}catch(Exception e){notice("Sélecteur de fichiers indisponible.");}
   });
  }
  @JavascriptInterface public void play(String queue,int index,boolean mix){
   runOnUiThread(()->{lyra.control("pause");lyra.clear();post("lyraInfo(\"\",false)");Player.pending=queue;startForegroundService(new Intent(Home.this,Player.class).putExtra("start",index).putExtra("mix",mix));});
  }
  @JavascriptInterface public void control(String code,int n){
   runOnUiThread(()->{if(Player.active!=null)Player.active.action(code,n);});
  }
  @JavascriptInterface public String status(){return Player.state;}
  @JavascriptInterface public void link(String url){
   if(url.matches("https://([a-z0-9-]+\\.)*(youtube\\.com|youtu\\.be|music\\.apple\\.com|spotify\\.com|soundcloud\\.com|audius\\.co|jamendo\\.com|wikimedia\\.org)/.*"))
    runOnUiThread(()->{try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)));}catch(Exception e){notice("Aucune application disponible.");}});
  }
 }
 int errors,count,duplicates;
 JSONArray batch;
 void flush(){
  if(batch.length()>0)post("receive("+JSONObject.quote(batch.toString())+",null)");batch=new JSONArray();
 }
 protected void onActivityResult(int mode,int result,Intent data){
  super.onActivityResult(mode,result,data);
  if(mode==95){
   if(result==RESULT_OK&&data!=null){
    ArrayList<String> values=data.getStringArrayListExtra(android.speech.RecognizerIntent.EXTRA_RESULTS);
    if(values!=null&&!values.isEmpty())post("voiceResult("+JSONObject.quote(values.get(0))+")");
   }
   return;
  }
  if(result!=RESULT_OK||data==null||importing)return;
  if(mode==88){
   new Thread(()->{
    try{
     final Computer link=new Computer(data.getStringExtra("code"));link.load();
     pc=link;post("pcState("+link.entries.length()+",true)");
    }catch(Exception e){notice("Impossible de joindre ce PC. Vérifie le réseau privé et le QR code.");}
   }).start();return;
  }
  importing=true;post("progress('Préparation…')");
  new Thread(()->{
   count=errors=duplicates=0;batch=new JSONArray();
   try{
    if(mode==2)folder(data.getData(),DocumentsContract.getTreeDocumentId(data.getData()),"",0);
    else if(data.getClipData()!=null){
     ClipData clips=data.getClipData();
     for(int k=0;k<clips.getItemCount();k++)item(clips.getItemAt(k).getUri(),mode,"","");
    }else item(data.getData(),mode,"","");
   }catch(Exception e){errors++;}
   flush();importing=false;post("progress('')");
   notice(count+" fichiers traités · "+duplicates+" copies identiques ignorées · "+errors+" erreurs de lecture");
  }).start();
 }
 void folder(Uri root,String id,String group,int depth)throws Exception{
  if(depth>32)return;
  try(Cursor c=getContentResolver().query(DocumentsContract.buildChildDocumentsUriUsingTree(root,id),new String[]{"document_id","_display_name","mime_type"},null,null,null)){
   while(c!=null&&c.moveToNext()){
    String child=c.getString(0),name=c.getString(1);
    if(DocumentsContract.Document.MIME_TYPE_DIR.equals(c.getString(2)))folder(root,child,group.isEmpty()?name:group+"/"+name,depth+1);
    else if(name.matches("(?i).+\\.(mp3|m4a|aac|ogg|flac|wav|opus)"))item(DocumentsContract.buildDocumentUriUsingTree(root,child),1,name,group);
   }
  }
 }
 void item(Uri uri,int mode,String name,String group){
  File tmp=null;
  try(InputStream in=getContentResolver().openInputStream(uri)){
   byte[] buf=new byte[65536];int n;
   if(mode==3||mode==4){
    ByteArrayOutputStream text=new ByteArrayOutputStream();
    while((n=in.read(buf))!=-1){if(text.size()+n>(mode==4?250000:33554432))throw new IOException();text.write(buf,0,n);}
    if(mode==4){post("lyricsLoaded("+JSONObject.quote(text.toString("UTF-8"))+")");count++;return;}
    post("receive('[]',"+JSONObject.quote(text.toString("UTF-8"))+")");count++;return;
   }
   if(name.isEmpty())try(Cursor c=getContentResolver().query(uri,new String[]{"_display_name"},null,null,null)){
    if(c!=null&&c.moveToFirst())name=c.getString(0);
   }
   post("progress('Copie · "+(count+1)+"')");
   tmp=File.createTempFile("audio",".part",getFilesDir());MessageDigest sha=MessageDigest.getInstance("SHA-256");
   try(FileOutputStream file=new FileOutputStream(tmp)){
    while((n=in.read(buf))!=-1){sha.update(buf,0,n);file.write(buf,0,n);}
   }
   String id=String.format(Locale.ROOT,"%064x",new java.math.BigInteger(1,sha.digest()));
   File target=new File(getFilesDir(),id);
   MediaMetadataRetriever m=new MediaMetadataRetriever();
   JSONObject t=new JSONObject();
   try{
    m.setDataSource(tmp.getPath());
    String title=m.extractMetadata(7),artist=m.extractMetadata(2);
    String[] parts=name.replaceFirst("\\.[^.]+$","").split(" - ",2);
    t.put("id",id).put("file",id).put("group",group).put("title",title==null?parts[parts.length-1]:title)
     .put("artist",artist==null?(parts.length==2?parts[0]:""):artist)
     .put("album",m.extractMetadata(1)).put("year",m.extractMetadata(8)).put("genre",m.extractMetadata(6))
     .put("duration",Long.parseLong(m.extractMetadata(9))/1000.0).put("aliases",new JSONArray());
   }finally{m.release();}
   if(!target.exists()&&!tmp.renameTo(target))throw new IOException();
   else if(target.exists()&&tmp.exists())duplicates++;

   batch.put(t);count++;if(batch.length()>=40)flush();
  }catch(Exception e){errors++;}finally{if(tmp!=null)tmp.delete();}
 }
}
