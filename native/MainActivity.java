package ir.khatoon.khatoon_table_studio;

import android.content.ContentValues;
import android.net.Uri;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.provider.MediaStore;
import android.view.WindowManager;
import androidx.annotation.NonNull;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.util.Size;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.effect.BitmapOverlay;
import androidx.media3.effect.OverlayEffect;
import androidx.media3.transformer.*;
import com.google.common.collect.ImmutableList;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.io.*;
import java.util.Collections;
import java.util.List;
import java.util.ArrayList;
import org.json.JSONArray;
import org.json.JSONObject;

@UnstableApi
public class MainActivity extends FlutterActivity {
 private Transformer transformer;
 private MethodChannel.Result pending;
 private File temp, soundBed;
 private boolean saving;
 private boolean visionRunning=false;
 private SoundEffects.PreviewPlayer previewPlayer;
 @Override public void configureFlutterEngine(@NonNull FlutterEngine engine){
  super.configureFlutterEngine(engine);
  PersianFonts.init(getAssets());
  BundledSounds.init(getAssets(),getCacheDir());
  previewPlayer=new SoundEffects.PreviewPlayer(getCacheDir());previewPlayer.preload();
  new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),"ir.khatoon/table").setMethodCallHandler((call,result)->{
   try {
    switch(call.method){
     case "bridgeInfo": result.success("0.5.8");break;
     case "previewSound": {String sound=call.argument("sound");Number volume=call.argument("volume");previewPlayer.request(sound,volume.doubleValue(),result);break;}
     case "projectDirectory": {File dir=new File(getFilesDir(),"editing-project");if(!dir.exists()&&!dir.mkdirs())throw new IOException("Cannot create project directory");result.success(dir.getAbsolutePath());break;}
     case "offlineModelDir": {File storage=getExternalFilesDir(null);if(storage==null)throw new IOException("Model storage unavailable");File dir=new File(storage,"models");if(!dir.exists()&&!dir.mkdirs())throw new IOException("Cannot create model directory");result.success(dir.getAbsolutePath());break;}
     case "sceneStatus": result.success(visionRunning?SceneVision.stage:"idle");break;
     case "sceneCancel": SceneVision.cancel();result.success(null);break;
     case "sceneRelease": SceneVision.release();result.success(null);break;
     case "sceneInspect": {
      if(visionRunning){result.error("VISION_BUSY","تحلیل قبلی هنوز در حال آزادسازی است",null);break;}
      String path=call.argument("path");Number seconds=call.argument("time");
      boolean analyze=Boolean.TRUE.equals(call.argument("analyze")),detailed=Boolean.TRUE.equals(call.argument("detailed"));
      File storage=getExternalFilesDir(null);if(storage==null)throw new IOException("Model storage unavailable");
      File dir=new File(storage,"models");visionRunning=true;SceneVision.begin();
      new Thread(()->{
       try{
        java.util.Map<String,Object> data=SceneVision.inspect(path,seconds.doubleValue(),dir,analyze,detailed);
        runOnUiThread(()->{visionRunning=false;result.success(data);});
       }catch(OutOfMemoryError e){runOnUiThread(()->{visionRunning=false;result.error("VISION_MEMORY","حافظه کافی برای تحلیل فریم وجود ندارد",null);});}
       catch(Exception|LinkageError e){runOnUiThread(()->{visionRunning=false;result.error("VISION",e.getMessage()==null?e.getClass().getSimpleName():e.getMessage(),null);});}
      },"KhatoonVision").start();break;
     }
     case "offlineAudio": {String path=call.argument("path");new Thread(()->{try{Uri uri=Uri.fromFile(new File(path));double offset=AiEngine.audioOffset(getApplicationContext(),uri);File file=AiEngine.audio(getApplicationContext(),uri);java.util.Map<String,Object> data=new java.util.HashMap<>();data.put("path",file.getAbsolutePath());data.put("offset",offset);runOnUiThread(()->result.success(data));}catch(Exception e){runOnUiThread(()->result.error("AUDIO",message(e),null));}}).start();break;}
     case "suggest": {String path=call.argument("path"),key=call.argument("key");Number dur=call.argument("duration");new Thread(()->{try{String json=AiEngine.suggest(getApplicationContext(),Uri.fromFile(new File(path)),key,dur.doubleValue()).toString();runOnUiThread(()->result.success(json));}catch(Exception e){runOnUiThread(()->result.error("AI",message(e),null));}}).start();break;}
     case "export": {if(pending!=null){result.error("BUSY","خروجی دیگری در حال اجرا است",null);break;}String path=call.argument("path"),json=call.argument("table");Number dur=call.argument("duration");JSONObject project=new JSONObject(json);TableModel model=TableModel.from(project,dur.doubleValue());List<TableModel> tables=new ArrayList<>();JSONArray array=project.optJSONArray("tables");if(array!=null)for(int i=0;i<array.length();i++)tables.add(TableModel.from(array.getJSONObject(i),dur.doubleValue()));if(tables.isEmpty())tables.add(model);startExport(path,model,tables,result);break;}
     case "progress": {if(saving){result.success(100);break;}ProgressHolder holder=new ProgressHolder();result.success(transformer!=null&&transformer.getProgress(holder)==Transformer.PROGRESS_STATE_AVAILABLE?holder.progress:-1);break;}
     case "cancel": {if(saving){result.error("SAVING","در حال ذخیره نهایی در گالری",null);break;}if(transformer!=null){transformer.cancel();finish(null,"خروجی لغو شد");}result.success(null);break;}
     default: result.notImplemented();
    }
   }catch(Exception e){if(pending==result)finish(null,message(e));else result.error("NATIVE",message(e),null);}
  });
 }
 private static String message(Exception e){return e.getMessage()==null?e.getClass().getSimpleName():e.getMessage();}
 private void startExport(String path,TableModel model,List<TableModel> tables,MethodChannel.Result result)throws Exception{
  for(TableModel table:tables)if(table.tableVisible&&table.end<=table.start)throw new IOException("بازه زمانی نامعتبر است");
  pending=result;temp=File.createTempFile("khatoon-", ".mp4",getCacheDir());temp.delete();getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  BitmapOverlay overlay=new BitmapOverlay(){Bitmap[] images;int index;double previous=-100;
   @Override public void configure(Size size){images=new Bitmap[]{Bitmap.createBitmap(size.getWidth(),size.getHeight(),Bitmap.Config.ARGB_8888),Bitmap.createBitmap(size.getWidth(),size.getHeight(),Bitmap.Config.ARGB_8888)};index=0;previous=-100;}
   @Override public Bitmap getBitmap(long us){double t=us/1000000.0;if(previous<0||model.spatial.changed(previous,t)||tablesChanged(previous,t,tables)){index=1-index;Bitmap b=images[index];b.eraseColor(Color.TRANSPARENT);Canvas canvas=new Canvas(b);for(TableModel table:tables)if(table.tableVisible)TablePainter.draw(canvas,table,t,b.getWidth(),b.getHeight(),false);model.spatial.draw(canvas,t,b.getWidth(),b.getHeight());previous=t;}return images[index];}
  };
  Effects effects=new Effects(Collections.emptyList(),Collections.singletonList(new OverlayEffect(ImmutableList.of(overlay))));
  EditedMediaItem item=new EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(new File(path)))).setEffects(effects).build();
  transformer=new Transformer.Builder(this).setVideoMimeType(MimeTypes.VIDEO_H264).setAudioMimeType(MimeTypes.AUDIO_AAC).addListener(new Transformer.Listener(){
   @Override public void onCompleted(Composition c,ExportResult r){saving=true;File output=temp;new Thread(()->{try{String location=saveGallery(output);runOnUiThread(()->finish(location,null));}catch(Exception e){runOnUiThread(()->finish(null,message(e)));}}).start();}
   @Override public void onError(Composition c,ExportResult r,ExportException e){finish(null,message(e));}
  }).build();
  if(SoundEffects.hasEvents(tables)){
   soundBed=SoundEffects.createBed(getCacheDir(),path,tables);
   EditedMediaItem soundItem=new EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(soundBed))).build();
   EditedMediaItemSequence videoSequence=new EditedMediaItemSequence(ImmutableList.of(item));
   EditedMediaItemSequence soundSequence=new EditedMediaItemSequence(ImmutableList.of(soundItem));
   Composition composition=new Composition.Builder(ImmutableList.of(videoSequence,soundSequence)).build();
   transformer.start(composition,temp.getAbsolutePath());
  }else transformer.start(item,temp.getAbsolutePath());
 }
 static boolean tablesChanged(double a,double b,List<TableModel> tables){for(TableModel table:tables)if(changed(a,b,table))return true;return false;}
 static boolean revealChanged(double a,double b,TableModel.ClipWindow window){return window.changed(a,b);}
 static boolean changed(double a,double b,TableModel m){
  if(m.spatial.changed(a,b))return true;
  if(!m.tableVisible)return false;
  if(b<a||(a<m.start)!=(b<m.start)||(a>=m.end)!=(b>=m.end))return true;
  if(b<m.start||b>=m.end)return false;
  if(m.effectiveEntryDuration()>0&&a<m.start+m.effectiveEntryDuration()&&b>=m.start)return true;
  if(m.effectiveExitDuration()>0&&b>=m.exitStart())return true;
  for(int i=0;i<m.headers.size();i++)if(!m.headers.get(i).trim().isEmpty()&&revealChanged(a,b,m.window(m.headerTimes.get(i),m.headerClips.get(i),true)))return true;
  for(java.util.ArrayList<TableModel.Cell> row:m.rows)for(TableModel.Cell cell:row)if(!cell.text.trim().isEmpty()&&revealChanged(a,b,m.window(cell.at,cell.clip,false)))return true;
  return false;
 }
 private String saveGallery(File file)throws IOException{ContentValues v=new ContentValues();String name="Khatoon-"+System.currentTimeMillis()+".mp4";v.put(MediaStore.Video.Media.DISPLAY_NAME,name);v.put(MediaStore.Video.Media.MIME_TYPE,"video/mp4");v.put(MediaStore.Video.Media.RELATIVE_PATH,"Movies/Khatoon");v.put(MediaStore.Video.Media.IS_PENDING,1);Uri uri=getContentResolver().insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI,v);if(uri==null)throw new IOException("گالری در دسترس نیست");try{try(InputStream in=new FileInputStream(file);OutputStream out=getContentResolver().openOutputStream(uri)){if(out==null)throw new IOException("خطای ذخیره فایل");byte[] b=new byte[65536];int n;while((n=in.read(b))!=-1)out.write(b,0,n);}v.clear();v.put(MediaStore.Video.Media.IS_PENDING,0);getContentResolver().update(uri,v,null,null);return "Movies/Khatoon/"+name;}catch(IOException|RuntimeException e){getContentResolver().delete(uri,null,null);throw e;}}
 private void finish(String location,String error){MethodChannel.Result r=pending;pending=null;transformer=null;saving=false;if(temp!=null)temp.delete();temp=null;if(soundBed!=null)soundBed.delete();soundBed=null;getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);if(r!=null){if(error==null)r.success(location);else r.error("EXPORT",error,null);}}
 @Override protected void onDestroy(){if(previewPlayer!=null){previewPlayer.close();previewPlayer=null;}if(transformer!=null&&!saving){transformer.cancel();finish(null,"Activity closed");}super.onDestroy();}
}
