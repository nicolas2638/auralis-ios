package be.auralis.music;

import org.json.*;
import java.util.*;
import java.net.*;
import javax.net.ssl.*;
import java.io.*;
import java.security.*;
import java.security.cert.X509Certificate;
import java.security.cert.CertificateException;
import android.net.Uri;
import java.nio.charset.StandardCharsets;

final class Computer {
 final String ip,host,token;
 final SSLSocketFactory factory;
 JSONArray entries;

 Computer(String raw)throws Exception{
  Uri u=Uri.parse(raw);
  host=u.getQueryParameter("host");token=u.getQueryParameter("token");
  String pin=u.getQueryParameter("pin");
  if(!"auralis".equals(u.getScheme())||!"pair".equals(u.getHost())||!host.matches("[0-9.]+:[0-9]{1,5}")||!token.matches("[a-f0-9]{64}")||!pin.matches("[a-f0-9]{64}"))throw new IOException();
  ip=host.split(":")[0];
  InetAddress addr=InetAddress.getByName(ip);
  if(!addr.isSiteLocalAddress()||!ip.equals(addr.getHostAddress())||Integer.parseInt(host.split(":")[1])>65535)throw new IOException();
  SSLContext context=SSLContext.getInstance("TLS");
  context.init(null,new TrustManager[]{new X509TrustManager(){
   public void checkClientTrusted(X509Certificate[] c,String a)throws CertificateException{throw new CertificateException();}
   public void checkServerTrusted(X509Certificate[] chain,String a)throws CertificateException{
    try{
     if(chain==null||chain.length<1||!pin.equals(hex(MessageDigest.getInstance("SHA-256").digest(chain[0].getEncoded()))))throw new CertificateException();
     chain[0].checkValidity();
    }catch(Exception e){throw new CertificateException(e);}
   }
   public X509Certificate[] getAcceptedIssuers(){return new X509Certificate[0];}
  }},null);
  factory=context.getSocketFactory();
 }
 static String hex(byte[] b){return String.format(Locale.ROOT,"%064x",new java.math.BigInteger(1,b));}
 HttpsURLConnection connect(String path,String payload)throws Exception{
  HttpsURLConnection h=(HttpsURLConnection)new URL("https://"+host+"/"+path).openConnection(Proxy.NO_PROXY);
  h.setSSLSocketFactory(factory);h.setHostnameVerifier((s,session)->ip.equals(s));
  h.setConnectTimeout(12000);h.setReadTimeout(65000);h.setUseCaches(false);
  h.setInstanceFollowRedirects(false);
  h.setRequestProperty("Authorization","Bearer "+token);
  if(payload!=null){
   h.setRequestMethod("POST");h.setDoOutput(true);
   byte[] b=payload.getBytes(StandardCharsets.UTF_8);h.setFixedLengthStreamingMode(b.length);
   try(OutputStream out=h.getOutputStream()){out.write(b);}
  }
  if(h.getResponseCode()!=200){h.disconnect();throw new IOException();}
  return h;
 }
 String text(String path,String body)throws Exception{
  HttpsURLConnection h=connect(path,body);
  try(InputStream in=h.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){
   byte[] b=new byte[65536];int n;
   while((n=in.read(b))!=-1){if(out.size()+n>33554432)throw new IOException();out.write(b,0,n);}
   return out.toString("UTF-8");
  }finally{h.disconnect();}
 }
 void load()throws Exception{entries=new JSONArray(text("list",null));}
 void sync(Home a,boolean audio)throws Exception{
  JSONArray exports=new JSONArray(text("exports",null));
  for(int j=0;j<exports.length();j++){
   String name=exports.getString(j);
   if(name.equals("state.json")||name.equals("custom-playlists.json"))
    a.post("receive('[]',"+JSONObject.quote(text("exports/"+name,null))+")");
  }
  if(!audio)return;
  for(int i=0;i<entries.length()&&!a.cancelSync&&!a.isDestroyed();i++){
   JSONObject e=entries.getJSONObject(i);
   String hash=e.getString("Hash"),name=e.getString("Name");
   if(!hash.matches("[a-f0-9]{64}")||!name.matches("(?i).+\\.(mp3|wav|flac|m4a|aac|ogg|opus)"))continue;
   File target=new File(a.getFilesDir(),hash);
   if(target.exists()&&a.existing.contains(hash))continue;
   long size=e.getLong("Size");
   if(size<1||size>a.getFilesDir().getUsableSpace()/2-12000000)throw new IOException();
   a.post("progress('Wi-Fi · "+(i+1)+" / "+entries.length()+"')");
   File tmp=File.createTempFile("sync",".part",a.getCacheDir());
   try{
    HttpsURLConnection h=connect("file/"+e.getInt("ID"),null);
    try(InputStream in=h.getInputStream();OutputStream out=new FileOutputStream(tmp)){
     MessageDigest sha=MessageDigest.getInstance("SHA-256");
     byte[] b=new byte[65536];int n;long written=0;
     while((n=in.read(b))!=-1){
      if(a.cancelSync||a.isDestroyed())return;
      if((written+=n)>size)throw new IOException();
      sha.update(b,0,n);out.write(b,0,n);
     }
     if(written!=size||!hash.equals(hex(sha.digest())))throw new IOException();
    }finally{h.disconnect();}
    a.item(Uri.fromFile(tmp),1,name,e.optString("Group"));
   }finally{tmp.delete();}
  }
 }
}
