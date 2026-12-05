package ir.khatoon.khatoon_table_studio;

import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.SoundPool;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMetadataRetriever;
import io.flutter.plugin.common.MethodChannel;
import java.io.*;
import java.util.*;

final class SoundEffects {
 private static final double LENGTH=.22;
 private static final int RATE=44100;
 static boolean hasEvents(TableModel m){return hasEvents(Collections.singletonList(m));}
 static boolean hasEvents(List<TableModel> tables){return !events(tables).isEmpty();}
 static final class Event {
  final double at;final String kind;double volume;
  Event(double at,String kind,double volume){this.at=at;this.kind=kind;this.volume=volume;}
 }
 static void addEvent(List<Event> events,TableModel m,double at,String kind,double volume){
  if(at>=m.start&&at<m.end&&!kind.equals("none")&&volume>0)events.add(new Event(at,kind,volume));
 }
 static List<Event> events(TableModel m){return events(Collections.singletonList(m));}
 static List<Event> events(List<TableModel> tables){
  ArrayList<Event> raw=new ArrayList<>();
  for(TableModel m:tables){if(!m.tableVisible)continue;
  for(int c=0;c<m.headers.size();c++)if(!m.headers.get(c).trim().isEmpty()&&m.window(m.headerTimes.get(c),m.headerClips.get(c),true).visible(m.headerTimes.get(c)))addEvent(raw,m,m.headerTimes.get(c),m.headerSound,m.headerSoundVolume);
  for(ArrayList<TableModel.Cell> row:m.rows)for(TableModel.Cell c:row)if(!c.text.trim().isEmpty()&&m.window(c.at,c.clip,false).visible(c.at))addEvent(raw,m,c.at,m.sound,m.soundVolume);
  }
  raw.sort(Comparator.comparingDouble(e->e.at));
  ArrayList<Event> out=new ArrayList<>();Map<String,Event> last=new HashMap<>();
  for(Event e:raw){Event previous=last.get(e.kind);if(previous!=null&&e.at-previous.at<.025){previous.volume=Math.max(previous.volume,e.volume);}else{out.add(e);last.put(e.kind,e);}}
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
  return (short)Math.round(32767*.60*volume*env*x);
 }
 // SoundPool preloads real PCM WAV files, so repeated timeline cues have low latency.
 static final class PreviewPlayer {
  private final SoundPool pool;
  private final File cache;
  private final Map<String,Integer> ids=new HashMap<>();
  private final Set<Integer> ready=new HashSet<>();
  private final Map<Integer,ArrayList<Request>> waiting=new HashMap<>();
  private final ArrayList<File> files=new ArrayList<>();
  private boolean closed;
  private static final class Request {
   final float volume; final MethodChannel.Result result;
   Request(double v,MethodChannel.Result r){volume=(float)TableModel.clamp(v,0,1);result=r;}
  }
  PreviewPlayer(File cache){
   this.cache=cache;
   pool=new SoundPool.Builder().setMaxStreams(4).setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()).build();
   pool.setOnLoadCompleteListener((sp,id,status)->{
    if(closed)return;
    ArrayList<Request> requests=waiting.remove(id);
    if(status==0)ready.add(id);
    else ids.values().remove(id);
    if(requests!=null)for(Request request:requests){
     if(status==0)play(id,request);
     else request.result.error("SOUND_LOAD","SoundPool load status "+status,null);
    }
   });
  }
  private int load(String kind)throws IOException{
   if(BundledSounds.isFile(kind)){
    File file=BundledSounds.copy(kind);
    files.add(file);
    int id;
    try(FileInputStream in=new FileInputStream(file)){id=pool.load(in.getFD(),0,file.length(),1);}
    if(id==0)throw new IOException("SoundPool refused bundled sound");
    ids.put(kind,id);return id;
   }
   File file=File.createTempFile("khatoon-preview-",".wav",cache);
   files.add(file);
   int frames=(int)(RATE*LENGTH),bytes=frames*2;
   try(RandomAccessFile out=new RandomAccessFile(file,"rw")){
    out.writeBytes("RIFF");le32(out,36+bytes);out.writeBytes("WAVEfmt ");le32(out,16);
    le16(out,1);le16(out,1);le32(out,RATE);le32(out,RATE*2);le16(out,2);le16(out,16);out.writeBytes("data");le32(out,bytes);
    for(int i=0;i<frames;i++)le16(out,sample(kind,i,RATE,1));
   }
   int id;
   try(FileInputStream in=new FileInputStream(file)){id=pool.load(in.getFD(),0,file.length(),1);}
   if(id==0)throw new IOException("SoundPool refused WAV sample");
   ids.put(kind,id);return id;
  }
  void preload(){
   for(String kind:Arrays.asList("pop","click","chime","whoosh")){
    try{if(!ids.containsKey(kind))load(kind);}catch(Exception e){android.util.Log.w("KhatoonSound","Preload "+kind,e);}
   }
  }
  void request(String kind,double volume,MethodChannel.Result result){
   if(closed){result.error("SOUND_CLOSED","Sound player is closed",null);return;}
   if(!BundledSounds.valid(kind)||"none".equals(kind)||volume<=0){result.error("SOUND_DISABLED","Choose an effect and increase media volume",null);return;}
   try{
    Integer id=ids.get(kind);if(id==null)id=load(kind);
    Request request=new Request(volume,result);
    if(ready.contains(id))play(id,request);
    else waiting.computeIfAbsent(id,k->new ArrayList<>()).add(request);
   }catch(Exception e){result.error("SOUND_LOAD",e.getMessage(),null);}
  }
  private void play(int id,Request request){
   try{
    int stream=pool.play(id,request.volume,request.volume,1,0,1f);
    if(stream==0)request.result.error("SOUND_PLAY","SoundPool returned stream ID 0",null);
    else request.result.success(null);
   }catch(RuntimeException e){request.result.error("SOUND_PLAY",e.getMessage(),null);}
  }
  void close(){
   closed=true;
   for(ArrayList<Request> requests:waiting.values())for(Request r:requests)r.result.error("SOUND_CLOSED","Sound player closed",null);
   waiting.clear();pool.release();for(File file:files)file.delete();files.clear();
  }
 }
 static File createBed(File cache,String input,TableModel m)throws IOException{return createBed(cache,input,Collections.singletonList(m));}
 static File createBed(File cache,String input,List<TableModel> tables)throws IOException{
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
   Map<String,BundledSounds.Pcm> decoded=new HashMap<>();
   for(Event event:events(tables)){
    BundledSounds.Pcm pcm=null;
    if(BundledSounds.isFile(event.kind)){
     pcm=decoded.get(event.kind);
     if(pcm==null){pcm=BundledSounds.decode(event.kind);decoded.put(event.kind,pcm);}
    }
    double length=pcm==null?LENGTH:pcm.samples.length/(double)pcm.rate;
    long start=Math.round(event.at*rate);int count=(int)Math.min((long)Math.ceil(length*rate),frames-start);if(count<=0)continue;
    byte[] data=new byte[count*channels*2];long offset=44+start*channels*2;out.seek(offset);out.readFully(data);
    for(int i=0;i<count;i++){int v=pcm==null?sample(event.kind,i,rate,event.volume):pcm.at(i,rate,event.volume);for(int ch=0;ch<channels;ch++){int off=(i*channels+ch)*2;int old=(short)((data[off]&255)|(data[off+1]<<8));int mix=Math.max(-32768,Math.min(32767,old+v));data[off]=(byte)mix;data[off+1]=(byte)(mix>>8);}}
    out.seek(offset);out.write(data);
   }
   success=true;
  }finally{if(!success)file.delete();}
  return file;
 }
 static void le16(RandomAccessFile out,int n)throws IOException{out.write(n&255);out.write((n>>>8)&255);}
 static void le32(RandomAccessFile out,long n)throws IOException{for(int i=0;i<4;i++)out.write((int)((n>>>(8*i))&255));}
}
