package be.auralis.music;
import android.media.*;
import java.nio.*;
import java.io.*;
import java.util.*;

final class SoundSample {
 static String read(File file)throws Exception{return read(file,false);}
 static String read(File file,boolean full)throws Exception{
  MediaExtractor ex=new MediaExtractor();
  MediaCodec codec=null;
  try{
   ex.setDataSource(file.getAbsolutePath());
   MediaFormat fmt=null;
   for(int i=0;i<ex.getTrackCount();i++){
    MediaFormat f=ex.getTrackFormat(i);
    if(f.getString(MediaFormat.KEY_MIME).startsWith("audio/")){fmt=f;ex.selectTrack(i);break;}
   }
   if(fmt==null)throw new IOException();
   int rate=fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE),channels=fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
   if(!full&&fmt.containsKey("durationUs")&&fmt.getLong("durationUs")>32000000)ex.seekTo(18000000,MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
   codec=MediaCodec.createDecoderByType(fmt.getString(MediaFormat.KEY_MIME));codec.configure(fmt,null,null,0);codec.start();
   MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
   boolean noMore=false,floating=false;
   ByteBuffer mono=ByteBuffer.allocate((full?2400000:52000)*2).order(ByteOrder.LITTLE_ENDIAN);
   int pos=0,number=0;double sum=0;
   long until=android.os.SystemClock.elapsedRealtime()+(full?120000:8000);
   while(!Thread.currentThread().isInterrupted()&&mono.hasRemaining()&&android.os.SystemClock.elapsedRealtime()<until){
    int slot=noMore?-1:codec.dequeueInputBuffer(3000);
    if(slot>=0){
     ByteBuffer b=codec.getInputBuffer(slot);b.clear();int n=ex.readSampleData(b,0);
     if(n<0){noMore=true;codec.queueInputBuffer(slot,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);}
     else{codec.queueInputBuffer(slot,0,n,ex.getSampleTime(),0);ex.advance();}
    }
    int out=codec.dequeueOutputBuffer(info,3000);
    if(out==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED){
     MediaFormat f=codec.getOutputFormat();
     rate=f.getInteger("sample-rate");channels=f.getInteger("channel-count");
     floating=f.containsKey("pcm-encoding")&&f.getInteger("pcm-encoding")==AudioFormat.ENCODING_PCM_FLOAT;
    }
    if(out<0)continue;
    ByteBuffer b=codec.getOutputBuffer(out).order(ByteOrder.nativeOrder());
    int step=(floating?4:2)*channels;
    if(step<=0||rate<4000)throw new IOException();
    for(int k=info.offset;k+step<=info.offset+info.size&&mono.hasRemaining();k+=step){
     double value=floating?b.getFloat(k)*32767:b.getShort(k);
     if(full&&channels>1)value=(value+(floating?b.getFloat(k+4)*32767:b.getShort(k+2)))*.5;
     sum+=value;number++;pos+=4000;
     if(pos>=rate){
      mono.putShort((short)Math.round(Math.max(-32767,Math.min(32767,sum/number))));
      pos-=rate;number=0;sum=0;
     }
    }
    codec.releaseOutputBuffer(out,false);
    if((info.flags&MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0)break;
   }
   return android.util.Base64.encodeToString(mono.array(),0,mono.position(),android.util.Base64.NO_WRAP);
  }finally{if(codec!=null)codec.release();ex.release();}
 }
}
