package ir.khatoon.khatoon_table_studio;
import android.content.res.AssetManager;
import android.media.*;
import java.io.*;
import java.nio.*;
import java.util.*;

final class BundledSounds {
 private static final Map<String,String> FILES=new HashMap<>();
 static {
  FILES.put("soft_pop","wav");
  FILES.put("bubble_pop","wav");
  FILES.put("camera_snap","wav");
  FILES.put("typewriter","wav");
  FILES.put("air_swipe","wav");
  FILES.put("reverse_swipe","wav");
  FILES.put("bass_hit","wav");
  FILES.put("success_bell","wav");
  FILES.put("price_ping","wav");
  FILES.put("digital_blip","wav");
  FILES.put("soft_tap","wav");
  FILES.put("sparkle","wav");
  FILES.put("kenney_click_001","ogg");
  FILES.put("kenney_click_003","ogg");
  FILES.put("kenney_click_005","ogg");
  FILES.put("kenney_tick_001","ogg");
  FILES.put("kenney_tick_002","ogg");
  FILES.put("kenney_toggle_002","ogg");
  FILES.put("kenney_switch_002","ogg");
  FILES.put("kenney_switch_005","ogg");
  FILES.put("kenney_select_001","ogg");
  FILES.put("kenney_select_004","ogg");
  FILES.put("kenney_select_007","ogg");
  FILES.put("kenney_confirmation_001","ogg");
  FILES.put("kenney_confirmation_002","ogg");
  FILES.put("kenney_confirmation_004","ogg");
  FILES.put("kenney_question_001","ogg");
  FILES.put("kenney_question_003","ogg");
  FILES.put("kenney_glass_001","ogg");
  FILES.put("kenney_glass_004","ogg");
  FILES.put("kenney_pluck_001","ogg");
  FILES.put("kenney_pluck_002","ogg");
  FILES.put("kenney_drop_001","ogg");
  FILES.put("kenney_drop_003","ogg");
  FILES.put("kenney_bong_001","ogg");
  FILES.put("kenney_open_002","ogg");
 }
 private static AssetManager assets;
 private static File cache;
 static void init(AssetManager a,File c){assets=a;cache=c;}
 static boolean isFile(String id){return FILES.containsKey(id);}
 static boolean valid(String id){return isFile(id)||Arrays.asList("none","pop","click","chime","whoosh").contains(id);}
 static File copy(String id)throws IOException{
  if(!isFile(id)||assets==null||cache==null)throw new IOException("Unknown sound asset: "+id);
  File f=File.createTempFile("khatoon-sfx-","."+FILES.get(id),cache);boolean ok=false;
  try(InputStream in=assets.open("flutter_assets/assets/sounds/"+id+"."+FILES.get(id));OutputStream out=new FileOutputStream(f)){
   byte[] b=new byte[8192];int n;while((n=in.read(b))!=-1)out.write(b,0,n);ok=true;
  }finally{if(!ok)f.delete();}
  return f;
 }
 static final class Pcm {
  final short[] samples;final int rate;
  Pcm(short[] s,int r)throws IOException{if(r<8000||r>192000||s.length==0||s.length>r*5)throw new IOException("Invalid bundled sound PCM");samples=s;rate=r;}
  int at(int i,int targetRate,double volume){
   double p=i*(double)rate/targetRate;
   int a=(int)p;if(a>=samples.length)return 0;
   int b=Math.min(a+1,samples.length-1);
   return (int)Math.round((samples[a]+(samples[b]-samples[a])*(p-a))*volume);
  }
 }
 static Pcm decode(String id)throws IOException{
  File f=copy(id);
  try{return "wav".equals(FILES.get(id))?wav(f):ogg(f);}finally{f.delete();}
 }
 // Original WAV assets have a fixed canonical 44-byte PCM header.
 private static Pcm wav(File f)throws IOException{
  try(RandomAccessFile in=new RandomAccessFile(f,"r")){
   if(in.length()<46||in.length()>2000000)throw new IOException("Invalid WAV size");
   byte[] header=new byte[44];in.readFully(header);
   ByteBuffer b=ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN);
   if(b.getShort(20)!=1||b.getShort(22)!=1||b.getShort(34)!=16)throw new IOException("Invalid WAV encoding");
   int bytes=b.getInt(40);if(bytes<2||bytes%2!=0||bytes!=in.length()-44)throw new IOException("Invalid WAV data");
   byte[] data=new byte[bytes];in.readFully(data);short[] s=new short[bytes/2];ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(s);
   return new Pcm(s,b.getInt(24));
  }
 }
 private static Pcm ogg(File f)throws IOException{
  MediaExtractor ex=new MediaExtractor();MediaCodec codec=null;boolean started=false;
  try{
   ex.setDataSource(f.getAbsolutePath());MediaFormat fmt=null;int track=-1;
   for(int i=0;i<ex.getTrackCount();i++){MediaFormat v=ex.getTrackFormat(i);String mime=v.getString(MediaFormat.KEY_MIME);if(mime!=null&&mime.startsWith("audio/")){fmt=v;track=i;break;}}
   if(fmt==null)throw new IOException("No audio track");
   ex.selectTrack(track);
   codec=MediaCodec.createDecoderByType(fmt.getString(MediaFormat.KEY_MIME));
   fmt.setInteger(MediaFormat.KEY_PCM_ENCODING,AudioFormat.ENCODING_PCM_16BIT);
   codec.configure(fmt,null,null,0);codec.start();started=true;
   int rate=fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE),channels=fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT),encoding=AudioFormat.ENCODING_PCM_16BIT;
   boolean inputDone=false,outputDone=false;MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();ByteArrayOutputStream mono=new ByteArrayOutputStream();
   long deadline=android.os.SystemClock.elapsedRealtime()+10000;
   while(!outputDone){
    if(android.os.SystemClock.elapsedRealtime()>deadline)throw new IOException("Sound decode timeout");
    if(!inputDone){int index=codec.dequeueInputBuffer(10000);if(index>=0){ByteBuffer buf=codec.getInputBuffer(index);if(buf==null)throw new IOException("Missing codec input");buf.clear();int count=ex.readSampleData(buf,0);if(count<0){codec.queueInputBuffer(index,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);inputDone=true;}else{codec.queueInputBuffer(index,0,count,ex.getSampleTime(),0);ex.advance();}}}
    int index=codec.dequeueOutputBuffer(info,10000);
    if(index==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED){
     MediaFormat o=codec.getOutputFormat();rate=o.getInteger(MediaFormat.KEY_SAMPLE_RATE);channels=o.getInteger(MediaFormat.KEY_CHANNEL_COUNT);encoding=o.containsKey(MediaFormat.KEY_PCM_ENCODING)?o.getInteger(MediaFormat.KEY_PCM_ENCODING):AudioFormat.ENCODING_PCM_16BIT;
     if(channels<1||channels>8||rate<8000||rate>192000||(encoding!=AudioFormat.ENCODING_PCM_16BIT&&encoding!=AudioFormat.ENCODING_PCM_FLOAT))throw new IOException("Unsupported sound PCM");
    }else if(index>=0){
     ByteBuffer buf=codec.getOutputBuffer(index);
     if(info.size>0&&buf!=null&&(info.flags&MediaCodec.BUFFER_FLAG_CODEC_CONFIG)==0){
      buf.position(info.offset);buf.limit(info.offset+info.size);buf.order(ByteOrder.LITTLE_ENDIAN);
      int size=encoding==AudioFormat.ENCODING_PCM_FLOAT?4:2;
      while(buf.remaining()>=channels*size){int sum=0;for(int c=0;c<channels;c++)sum+=size==4?(int)(Math.max(-1f,Math.min(1f,buf.getFloat()))*32767):buf.getShort();int s=sum/channels;mono.write(s&255);mono.write((s>>>8)&255);}
      if(mono.size()>rate*10)throw new IOException("Sound is too long");
     }
     outputDone=(info.flags&MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0;codec.releaseOutputBuffer(index,false);
    }
   }
   byte[] bytes=mono.toByteArray();short[] s=new short[bytes.length/2];ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(s);return new Pcm(s,rate);
  }catch(RuntimeException e){throw new IOException("Bundled sound decode failed",e);}
  finally{if(codec!=null){if(started)try{codec.stop();}catch(Exception ignored){}codec.release();}ex.release();}
 }
}
