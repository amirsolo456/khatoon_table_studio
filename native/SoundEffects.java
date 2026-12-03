package ir.khatoon.khatoon_table_studio;

import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMetadataRetriever;
import android.os.Handler;
import android.os.Looper;
import java.io.*;
import java.util.*;

final class SoundEffects {
 private static final double LENGTH=.22;
 private static final int RATE=44100;
 static boolean hasEvents(TableModel m){return !events(m).isEmpty();}
 static List<Double> events(TableModel m){
  TreeSet<Double> times=new TreeSet<>();
  for(int c=0;c<m.headers.size();c++){double at=m.headerTimes.get(c);if(!m.headers.get(c).trim().isEmpty()&&at>=m.start&&at<=m.end)times.add(at);}
  for(ArrayList<TableModel.Cell> row:m.rows)for(TableModel.Cell c:row)
   if(!c.text.trim().isEmpty()&&c.at>=m.start&&c.at<=m.end)times.add(c.at);
  ArrayList<Double> out=new ArrayList<>();
  for(double t:times)if(out.isEmpty()||t-out.get(out.size()-1)>=.025)out.add(t);
  return out;
 }
 // Original synthesized, short sounds; no external samples or network.
 static short sample(String kind,int i,int rate,double volume){
  double t=i/(double)rate;if(t<0||t>=LENGTH)return 0;
  double env=Math.min(1,t/.004)*Math.max(0,Math.min(1,(LENGTH-t)/.025));
  double x;
  switch(kind){
   case "pop": x=Math.sin(2*Math.PI*(720*t-1250*t*t))*Math.exp(-t*24);break;
   case "click": x=(Math.sin(2*Math.PI*1800*t)*.65+Math.sin(2*Math.PI*2900*t)*.35)*Math.exp(-t*65);break;
   case "chime": x=(Math.sin(2*Math.PI*880*t)*.65+Math.sin(2*Math.PI*1320*t)*.35)*Math.exp(-t*12);break;
   case "whoosh": long n=(i*1103515245L+12345L)&0x7fffffffL; double noise=n/1073741824.0-1; x=(noise*.55+Math.sin(2*Math.PI*(250*t+2200*t*t))*.45)*Math.sin(Math.PI*t/LENGTH);break;
   default:return 0;
  }
  return (short)Math.round(32767*.36*volume*env*x);
 }
 static void preview(String kind,double volume){
  if("none".equals(kind)||volume<=0)return;
  short[] pcm=new short[(int)(RATE*LENGTH)];
  for(int i=0;i<pcm.length;i++)pcm[i]=sample(kind,i,RATE,volume);
  AudioTrack track=new AudioTrack.Builder().setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).setAudioFormat(new AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(RATE).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build()).setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(pcm.length*2).build();
  try{track.write(pcm,0,pcm.length);track.play();new Handler(Looper.getMainLooper()).postDelayed(()->{try{track.stop();}catch(Exception ignored){}track.release();},400);}
  catch(RuntimeException e){track.release();throw e;}
 }
 static File createBed(File cache,String input,TableModel m)throws IOException{
  int rate=RATE,channels=2;long durationMs=0;
  MediaMetadataRetriever metadata=new MediaMetadataRetriever();
  try{metadata.setDataSource(input);String value=metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION);if(value!=null)durationMs=Long.parseLong(value);}
  finally{try{metadata.release();}catch(Exception ignored){}}
  MediaExtractor extractor=new MediaExtractor();
  try{extractor.setDataSource(input);for(int i=0;i<extractor.getTrackCount();i++){MediaFormat f=extractor.getTrackFormat(i);String mime=f.getString(MediaFormat.KEY_MIME);if(mime!=null&&mime.startsWith("audio/")){if(f.containsKey(MediaFormat.KEY_SAMPLE_RATE))rate=f.getInteger(MediaFormat.KEY_SAMPLE_RATE);if(f.containsKey(MediaFormat.KEY_CHANNEL_COUNT))channels=f.getInteger(MediaFormat.KEY_CHANNEL_COUNT);break;}}}
  finally{extractor.release();}
  if(channels<1||channels>2)throw new IOException("افکت صوتی فعلاً برای صدای مونو و استریو پشتیبانی می‌شود.");
  if(rate<8000||rate>192000||durationMs<=0)throw new IOException("فرمت صدا یا مدت فیلم نامعتبر است.");
  long frames=durationMs*rate/1000, bytes=frames*channels*2;
  if(bytes>512L*1024*1024)throw new IOException("فیلم برای افکت صوتی این نسخه بیش از حد طولانی است.");
  File file=File.createTempFile("khatoon-effects-",".wav",cache);
  boolean success=false;
  try(RandomAccessFile out=new RandomAccessFile(file,"rw")){
   out.writeBytes("RIFF");le32(out,36+bytes);out.writeBytes("WAVEfmt ");le32(out,16);le16(out,1);le16(out,channels);le32(out,rate);le32(out,(long)rate*channels*2);le16(out,channels*2);le16(out,16);out.writeBytes("data");le32(out,bytes);
   // Explicitly write silence, then mix events into the short affected regions.
   byte[] zero=new byte[65536];for(long left=bytes;left>0;){int n=(int)Math.min(left,zero.length);out.write(zero,0,n);left-=n;}
   for(double event:events(m)){
    long start=Math.round(event*rate);int count=(int)Math.min((long)(LENGTH*rate),frames-start);if(count<=0)continue;
    byte[] data=new byte[count*channels*2];long offset=44+start*channels*2;out.seek(offset);out.readFully(data);
    for(int i=0;i<count;i++){int v=sample(m.sound,i,rate,m.soundVolume);for(int ch=0;ch<channels;ch++){int off=(i*channels+ch)*2;int old=(short)((data[off]&255)|(data[off+1]<<8));int mix=Math.max(-32768,Math.min(32767,old+v));data[off]=(byte)mix;data[off+1]=(byte)(mix>>8);}}
    out.seek(offset);out.write(data);
   }
   success=true;
  }finally{if(!success)file.delete();}
  return file;
 }
 static void le16(RandomAccessFile out,int n)throws IOException{out.write(n&255);out.write((n>>>8)&255);}
 static void le32(RandomAccessFile out,long n)throws IOException{for(int i=0;i<4;i++)out.write((int)((n>>>(8*i))&255));}
}
