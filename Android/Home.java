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
  page.addJavascriptInterface(new Bridge(),"Device");
  setContentView(page);page.loadUrl("file:///android_asset/index.html");
 }
 public void onBackPressed(){page.evaluateJavascript("back()",null);}
 public void onDestroy(){lyra.clear();page.destroy();super.onDestroy();}
 void post(String code){runOnUiThread(()->{if(!isDestroyed())page.evaluateJavascript(code,null);});}
 void notice(String t){runOnUiThread(()->Toast.makeText(this,t,Toast.LENGTH_LONG).show());}
 class Bridge {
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
 int errors,count;
 JSONArray batch;
 void flush(){
  if(batch.length()>0)post("receive("+JSONObject.quote(batch.toString())+",null)");batch=new JSONArray();
 }
 protected void onActivityResult(int mode,int result,Intent data){
  super.onActivityResult(mode,result,data);
  if(result!=RESULT_OK||data==null||importing)return;
  importing=true;post("progress('Préparation…')");
  new Thread(()->{
   count=errors=0;batch=new JSONArray();
   try{
    if(mode==2)folder(data.getData(),DocumentsContract.getTreeDocumentId(data.getData()),"",0);
    else if(data.getClipData()!=null){
     ClipData clips=data.getClipData();
     for(int k=0;k<clips.getItemCount();k++)item(clips.getItemAt(k).getUri(),mode,"","");
    }else item(data.getData(),mode,"","");
   }catch(Exception e){errors++;}
   flush();importing=false;post("progress('')");
   notice(count+" fichiers traités · "+errors+" erreurs de lecture");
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
   if(mode==3){
    ByteArrayOutputStream text=new ByteArrayOutputStream();
    while((n=in.read(buf))!=-1){if(text.size()+n>33554432)throw new IOException();text.write(buf,0,n);}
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
   batch.put(t);count++;if(batch.length()>=40)flush();
  }catch(Exception e){errors++;}finally{if(tmp!=null)tmp.delete();}
 }
}
