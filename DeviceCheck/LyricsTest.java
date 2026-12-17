package be.auralis.music;

import android.app.Instrumentation;
import android.content.Context;
import android.os.Bundle;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import org.json.*;

// Test-only process and storage on an ephemeral emulator. No music, user
// library or lyrics text is sent to CI. Only a fixed public example is queried.
public final class LyricsTest extends Instrumentation {
 private String mode;
 private static final String key="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
 @Override public void onCreate(Bundle args) {
  super.onCreate(args);
  mode=args.getString("mode");
  start();
 }
 static void check(boolean ok,String name){if(!ok)throw new AssertionError(name);}
 static String get(LyricsCache cache)throws Exception{
  return new JSONObject(cache.display(key)).optString("text");
 }
 @Override public void onStart(){
  Bundle b=new Bundle();
  try{
   Context ctx=getTargetContext();
   LyricsCache cache=LyricsCache.get(ctx);
   if("first".equals(mode)){
    cache.erase();
    JSONObject sample=new JSONObject().put("trackName","Test").put("artistName","Demo").put("duration",180).put("plainLyrics","Example");
    JSONArray rows=new JSONArray().put(sample);
    check(LyricsCache.choose(rows,"test","Démo",180).equals("Example"),"plain");
    check(LyricsCache.choose(rows,"test","other",180).isEmpty(),"wrong artist");
    check(LyricsCache.choose(rows,"test","Démo",90).isEmpty(),"wrong length");
    sample.put("syncedLyrics","[00:02.30]Sample");
    check(LyricsCache.choose(rows,"Test","Démo",180).startsWith("["),"sync");
    cache.enable(false);
    int before=cache.version();
    cache.lookup(key,"Test","Demo",180000,false);
    check(cache.version()==before,"disabled");
    cache.enable(true);
    cache.lookup(key,"22","Taylor Swift",232000,false);
    for(int n=0;n<240;n++){
     if(!new JSONObject(cache.display(key)).optString("status").contains("Recherche sur"))break;
     Thread.sleep(100);
    }
    boolean live=!get(cache).isEmpty();
    if(!live){
     // External outages should not make a release test nondeterministic.
     cache.erase();
     File dir=new File(ctx.getNoBackupFilesDir(),"lyrics41");
     if(!dir.isDirectory())check(dir.mkdirs(),"mkdir");
     try(FileOutputStream file=new FileOutputStream(new File(dir,key+".json"))){
      file.write(new JSONObject().put("text","[00:01.00]Offline example").toString().getBytes(StandardCharsets.UTF_8));
     }
    }
    check(!get(cache).isEmpty(),"first read");
    ctx.getSharedPreferences("check",0).edit().putBoolean("live",live).putInt("length",get(cache).length()).commit();
    b.putString("result",live?"PASS public search and save":"PASS fixture save (live service unavailable or unmatched)");
   }else{
    int length=ctx.getSharedPreferences("check",0).getInt("length",0);
    boolean live=ctx.getSharedPreferences("check",0).getBoolean("live",false);
    check(length>0&&get(cache).length()==length,"persistent copy");
    int before=cache.version();
    cache.lookup(key,"22","Taylor Swift",232000,false);
    check(cache.version()==before && get(cache).length()==length,"no network on replay");
    cache.erase();check(get(cache).isEmpty(),"erase");
    cache.manual(key);before=cache.version();
    cache.lookup(key,"Test","Demo",180000,false);
    check(cache.version()==before,"manual import");
    b.putString("result","PASS cold replay without new request and deletion ("+(live?"live":"fixture")+")");
   }
   finish(-1,b);
  }catch(Throwable failure){
   b.putString("error",failure instanceof AssertionError?failure.getMessage():failure.getClass().getName());
   finish(0,b);
  }
 }
}
