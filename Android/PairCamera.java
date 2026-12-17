package be.auralis.music;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.view.*;
import android.widget.Toast;
import android.hardware.Camera;
import com.google.zxing.*;
import com.google.zxing.qrcode.QRCodeReader;

@SuppressWarnings("deprecation")
public class PairCamera extends Activity implements SurfaceHolder.Callback, Camera.PreviewCallback {
 private Camera camera;
 private long last;
 private boolean done;
 public void onCreate(Bundle b){
  super.onCreate(b);
  getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  SurfaceView s=new SurfaceView(this);
  s.getHolder().addCallback(this);setContentView(s);
  Toast.makeText(this,"Centre le QR code d’Auralis sur l’écran",Toast.LENGTH_LONG).show();
 }
 public void surfaceCreated(SurfaceHolder h){
  try{
   camera=Camera.open();
   Camera.Parameters p=camera.getParameters();
   if(p.getSupportedFocusModes().contains("continuous-picture"))p.setFocusMode("continuous-picture");
   camera.setParameters(p);
   camera.setDisplayOrientation(90);
   camera.setPreviewDisplay(h);camera.setPreviewCallback(this);camera.startPreview();
  }catch(Exception e){Toast.makeText(this,"Caméra indisponible.",Toast.LENGTH_LONG).show();finish();}
 }
 public void surfaceChanged(SurfaceHolder h,int f,int w,int d){}
 public void surfaceDestroyed(SurfaceHolder h){release();}
 public void onPause(){super.onPause();release();if(!done)finish();}
 private void release(){if(camera!=null){camera.setPreviewCallback(null);camera.stopPreview();camera.release();camera=null;}}
 public void onPreviewFrame(byte[] frame,Camera c){
  if(done||camera==null||System.currentTimeMillis()-last<220)return;
  last=System.currentTimeMillis();
  try{
   Camera.Size size=c.getParameters().getPreviewSize();
   PlanarYUVLuminanceSource image=new PlanarYUVLuminanceSource(frame,size.width,size.height,0,0,size.width,size.height,false);
   String code=new QRCodeReader().decode(new BinaryBitmap(new com.google.zxing.common.HybridBinarizer(image))).getText();
   if(!code.startsWith("auralis://pair?"))return;
   done=true;setResult(RESULT_OK,new Intent().putExtra("code",code));finish();
  }catch(Exception ignore){}
 }
}
