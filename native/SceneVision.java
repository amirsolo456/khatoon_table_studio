package ir.khatoon.khatoon_table_studio;

import android.graphics.*;
import android.media.MediaMetadataRetriever;
import ai.onnxruntime.*;
import java.io.*;
import java.nio.*;
import java.util.*;
import java.util.concurrent.*;
import android.util.Log;

final class SceneVision {
 static final String SEG="pp-mobileseg-base.onnx",DEPTH="depth-anything-v2-small-q8.onnx";
 static final int GRID=64;
 static Bitmap frame(String path,double seconds)throws IOException{
  try(MediaMetadataRetriever r=new MediaMetadataRetriever()){
   r.setDataSource(path);
   Bitmap b=r.getScaledFrameAtTime(Math.max(0,Math.round(seconds*1e6)),MediaMetadataRetriever.OPTION_CLOSEST,720,720);
   if(b==null)throw new IOException("Cannot read video frame");
   // Check displayed orientation. Retriever implementations may already rotate.
   String rot=r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION);
   String sw=r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH),sh=r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT);
   if(("90".equals(rot)||"270".equals(rot))&&sw!=null&&sh!=null){
    int w=Integer.parseInt(sw),h=Integer.parseInt(sh);
    if(w!=h&&((b.getWidth()>b.getHeight())==(w>h))){
     Matrix m=new Matrix();m.postRotate(Integer.parseInt(rot));Bitmap rotated=Bitmap.createBitmap(b,0,0,b.getWidth(),b.getHeight(),m,true);if(rotated!=b)b.recycle();b=rotated;
    }
   }
   return b;
  }catch(RuntimeException e){throw new IOException("Video frame unavailable",e);}
 }
 static Map<String,Object> inspect(String path,double seconds,File dir,boolean analyze,boolean detailed)throws Exception{
  Bitmap b=frame(path,seconds);
  try{
   ByteArrayOutputStream out=new ByteArrayOutputStream();b.compress(Bitmap.CompressFormat.JPEG,82,out);
   Map<String,Object> result=new HashMap<>();
   result.put("frame",out.toByteArray());result.put("aspect",b.getWidth()/(double)b.getHeight());
   result.put("candidates",new ArrayList<Map<String,Object>>());
   if(!analyze)return result;
   File seg=new File(dir,SEG),depth=new File(dir,DEPTH);
   if(!seg.isFile()||seg.length()!=24139151L)throw new IOException("مدل تشخیص محیط نصب نیست؛ install-vision-models.ps1 را اجرا کنید.");
   if(detailed&&(!depth.isFile()||depth.length()<26000000L))throw new IOException("مدل عمق نصب نیست؛ install-vision-models.ps1 را اجرا کنید.");
   checkCancelled();stage="segmentation";Log.i("KhatoonVision","Segmentation start");
   int[] labels=segment(b,seg);
   checkCancelled();Log.i("KhatoonVision","Segmentation done");
   float[] distances=null;
   if(detailed){stage="depth";Log.i("KhatoonVision","Depth start");distances=depth(b,depth);Log.i("KhatoonVision","Depth done");}
   checkCancelled();stage="geometry";
   result.put("candidates",suggest(b,labels,distances));checkCancelled();
   int sky=0,indoor=0,ground=0,table=0;
   for(int label:labels){if(label==2)sky++;if(label==3||label==5)indoor++;if(SurfaceGeometry.table(label))table++;if(isGround(label))ground++;}
   result.put("tablePixels",table);result.put("maskPixels",GRID*GRID);
   result.put("scene",sky>GRID*GRID*.025?"outdoor":indoor>GRID*GRID*.12?"indoor":ground>GRID*GRID*.20?"outdoor":"unknown");
   return result;
  }finally{b.recycle();}
 }
 private static final class FrameInput {
  final FloatBuffer tensor;final int n,left,top,width,height;
  FrameInput(Bitmap bitmap,int n){
   this.n=n;double scale=Math.min(n/(double)bitmap.getWidth(),n/(double)bitmap.getHeight());
   width=Math.max(1,(int)Math.round(bitmap.getWidth()*scale));height=Math.max(1,(int)Math.round(bitmap.getHeight()*scale));
   left=(n-width)/2;top=(n-height)/2;
   Bitmap image=Bitmap.createBitmap(n,n,Bitmap.Config.ARGB_8888);
   Canvas c=new Canvas(image);c.drawColor(Color.rgb(124,116,104));
   c.drawBitmap(bitmap,null,new Rect(left,top,left+width,top+height),new Paint(Paint.FILTER_BITMAP_FLAG));
   int[] rgb=new int[n*n];image.getPixels(rgb,0,n,0,0,n,n);image.recycle();
   tensor=ByteBuffer.allocateDirect(n*n*3*4).order(ByteOrder.nativeOrder()).asFloatBuffer();
   float[] mean={.485f,.456f,.406f},std={.229f,.224f,.225f};
   for(int channel=0;channel<3;channel++)for(int p:rgb)tensor.put((((p>>(16-8*channel))&255)/255f-mean[channel])/std[channel]);
   tensor.rewind();
  }
  int x(int gx,int output){return Math.max(0,Math.min(output-1,(int)((left+(gx+.5)*width/GRID)*output/n)));}
  int y(int gy,int output){return Math.max(0,Math.min(output-1,(int)((top+(gy+.5)*height/GRID)*output/n)));}
 }
 // Reuse a direct, pinned output buffer for multi-frame segmentation;
 // don't duplicate 150*512*512 logits in the Java heap.
 private static FloatBuffer segmentationScores;
 static void release(){/* No UI-thread lock; retain reusable buffer until process exit. */}
 private static final Object runLock=new Object();
 private static OrtSession.RunOptions activeRun;
 private static volatile boolean cancelled=false;
 static volatile String stage="idle";
 static void begin(){cancelled=false;stage="frame";}
 static void cancel(){synchronized(runLock){cancelled=true;if(activeRun!=null)try{activeRun.setTerminate(true);}catch(Exception ignored){}}}
 static void checkCancelled()throws IOException{if(cancelled)throw new IOException("تحلیل محیط متوقف شد یا مهلت آن پایان یافت");}
 private static final ScheduledExecutorService watchdog=Executors.newSingleThreadScheduledExecutor(r->{Thread t=new Thread(r,"KhatoonVisionTimeout");t.setDaemon(true);return t;});
 private static OrtSession.Result runBounded(OrtSession session,Map<String,OnnxTensor> input,Map<String,OnnxTensor> pinned,int seconds)throws Exception{
  try(OrtSession.RunOptions run=new OrtSession.RunOptions()){
   synchronized(runLock){checkCancelled();activeRun=run;}
   ScheduledFuture<?> timer=watchdog.schedule(()->{synchronized(runLock){if(activeRun==run){cancelled=true;try{run.setTerminate(true);}catch(Exception ignored){}}}},seconds,TimeUnit.SECONDS);
   try{return pinned==null?session.run(input,run):session.run(input,Collections.emptySet(),pinned,run);}
   finally{timer.cancel(false);synchronized(runLock){activeRun=null;}}
  }
 }
 private static OrtSession.SessionOptions options()throws OrtException{
  OrtSession.SessionOptions opts=new OrtSession.SessionOptions();opts.setIntraOpNumThreads(3);opts.setInterOpNumThreads(1);return opts;
 }
 private static synchronized int[] segment(Bitmap b,File file)throws Exception{
  OrtEnvironment env=OrtEnvironment.getEnvironment();int n=512,plane=n*n;
  FrameInput image=new FrameInput(b,n);
  if(segmentationScores==null)segmentationScores=ByteBuffer.allocateDirect(150*plane*4).order(ByteOrder.nativeOrder()).asFloatBuffer();
  FloatBuffer scores=segmentationScores;scores.clear();
  try(OrtSession.SessionOptions opts=options();OrtSession session=env.createSession(file.getAbsolutePath(),opts);
      OnnxTensor input=OnnxTensor.createTensor(env,image.tensor,new long[]{1,3,n,n});
      OnnxTensor output=OnnxTensor.createTensor(env,scores,new long[]{1,150,n,n});
      OrtSession.Result result=runBounded(session,Collections.singletonMap(session.getInputNames().iterator().next(),input),Collections.singletonMap(session.getOutputNames().iterator().next(),output),45)){
   int[] labels=new int[GRID*GRID];Arrays.fill(labels,-1);
   for(int y=0;y<GRID;y++)for(int x=0;x<GRID;x++){
    int p=image.y(y,n)*n+image.x(x,n),best=-1,runner=-1;float top=-Float.MAX_VALUE,second=-Float.MAX_VALUE;
    for(int c=0;c<150;c++){float v=scores.get(c*plane+p);if(v>top){second=top;runner=best;top=v;best=c;}else if(v>second){second=v;runner=c;}}
    boolean sameSurface=SurfaceGeometry.table(best)&&SurfaceGeometry.table(runner)||SurfaceGeometry.ground(best)&&SurfaceGeometry.ground(runner)||(best==0||best==1)&&(runner==0||runner==1);
    if(Float.isFinite(top)&&(top-second>.15f||sameSurface))labels[y*GRID+x]=best;
   }
   return labels;
  }
 }
 private static float[] depth(Bitmap b,File file)throws Exception{
  OrtEnvironment env=OrtEnvironment.getEnvironment();int n=518;FrameInput image=new FrameInput(b,n);
  try(OrtSession.SessionOptions opts=options();OrtSession session=env.createSession(file.getAbsolutePath(),opts);
      OnnxTensor input=OnnxTensor.createTensor(env,image.tensor,new long[]{1,3,n,n});
      OrtSession.Result result=runBounded(session,Collections.singletonMap(session.getInputNames().iterator().next(),input),null,60)){
   OnnxTensor tensor=(OnnxTensor)result.get(0);long[] s=tensor.getInfo().getShape();
   if(s.length!=3&&s.length!=4)throw new IOException("Unexpected depth output");
   int h=(int)s[s.length-2],w=(int)s[s.length-1];
   if(h<1||w<1||h>1024||w>1024)throw new IOException("Invalid depth dimensions");
   FloatBuffer values=tensor.getFloatBuffer();float[] map=new float[GRID*GRID];
   float lo=Float.POSITIVE_INFINITY,hi=Float.NEGATIVE_INFINITY;
   for(int y=0;y<GRID;y++)for(int x=0;x<GRID;x++){float v=values.get(image.y(y,h)*w+image.x(x,w));if(!Float.isFinite(v))throw new IOException("Invalid depth");map[y*GRID+x]=v;lo=Math.min(lo,v);hi=Math.max(hi,v);}
   float range=Math.max(1e-6f,hi-lo);for(int i=0;i<map.length;i++)map[i]=(map[i]-lo)/range;return map;
  }
 }
 static boolean isGround(int label){return SurfaceGeometry.ground(label);}
 static boolean matches(int label,String type){switch(type){case "wall":return label==0||label==1;case "ground":return isGround(label);case "sky":return label==2;case "table":return SurfaceGeometry.table(label);default:return false;}}
 static double clamp(double x,double lo,double hi){return Math.max(lo,Math.min(hi,x));}
 static int count(int[] labels,String type,int x,int y,int w,int h){
  int yes=0;for(int j=y;j<y+h;j++)for(int i=x;i<x+w;i++)if(matches(labels[j*GRID+i],type))yes++;
  return yes;
 }
 // Dominant nonvertical local edge, measured in normalized image coordinates.
 // An edge alone does not establish a calibrated 3D plane.
 static double slope(Bitmap b,int x,int y,int w,int h){
  Bitmap small=Bitmap.createScaledBitmap(b,GRID,GRID,true);int[] p=new int[GRID*GRID];small.getPixels(p,0,GRID,0,0,GRID,GRID);if(small!=b)small.recycle();
  double[] votes=new double[25];
  for(int j=Math.max(1,y);j<Math.min(GRID-1,y+h);j++)for(int i=Math.max(1,x);i<Math.min(GRID-1,x+w);i++){
   int k=j*GRID+i;double gx=gray(p[k+1])-gray(p[k-1]),gy=gray(p[k+GRID])-gray(p[k-GRID]);
   if(Math.abs(gy)<15||Math.abs(gx)>Math.abs(gy)*.65)continue;
   double s=-gx/gy;int bin=(int)Math.round((s+.6)*20);
   if(bin>=0&&bin<votes.length)votes[bin]+=Math.hypot(gx,gy);
  }
  int best=12;for(int i=0;i<votes.length;i++)if(votes[i]>votes[best])best=i;
  return votes[best]<150?0:(best-12)/20.0;
 }
 // Estimate the local sky/ground boundary from the semantic mask. Fit
 // a line only with enough agreeing columns; otherwise use a neutral angle.
 static double boundarySlope(int[] labels,String type,int x,int y,int w,int h){
  ArrayList<double[]> points=new ArrayList<>();
  for(int i=x;i<x+w;i++){
   int edge=-1;
   if(type.equals("sky")){
    for(int j=y+h-1;j<GRID-1;j++){
     if(matches(labels[j*GRID+i],type)&&!matches(labels[(j+1)*GRID+i],type)){edge=j+1;break;}
    }
   }else if(type.equals("ground")){
    for(int j=y;j>0;j--){
     if(matches(labels[j*GRID+i],type)&&!matches(labels[(j-1)*GRID+i],type)){edge=j;break;}
    }
   }
   if(edge>=0)points.add(new double[]{i,edge});
  }
  if(points.size()<Math.max(8,w/2))return 0;
  // Median pairwise slopes reject occluded/jagged columns.
  ArrayList<Double> slopes=new ArrayList<>();
  for(int i=0;i<points.size();i++)for(int j=i+1;j<points.size();j++){
   double[] a=points.get(i),b=points.get(j);if(b[0]-a[0]>=4)slopes.add((b[1]-a[1])/(b[0]-a[0]));
  }
  if(slopes.isEmpty())return 0;Collections.sort(slopes);
  double slope=slopes.get(slopes.size()/2);return Double.isFinite(slope)?clamp(slope,-.25,.25):0;
 }
 static double gray(int p){return .299*((p>>16)&255)+.587*((p>>8)&255)+.114*(p&255);}
 static List<Map<String,Object>> suggest(Bitmap b,int[] labels,float[] depth){
  List<Map<String,Object>> out=new ArrayList<>();
  double aspect=b.getWidth()/(double)b.getHeight();
  Bitmap image=Bitmap.createScaledBitmap(b,SurfaceGeometry.N,SurfaceGeometry.N,true);
  int[] pixels=new int[SurfaceGeometry.N*SurfaceGeometry.N];image.getPixels(pixels,0,SurfaceGeometry.N,0,0,SurfaceGeometry.N,SurfaceGeometry.N);if(image!=b)image.recycle();
  for(int i=0;i<pixels.length;i++)pixels[i]=(int)gray(pixels[i]);
  for(String type:new String[]{"table","wall","ground","sky"}){
   if(cancelled)break;
   if(!type.equals("sky")){
    SurfaceGeometry.Fit fit=SurfaceGeometry.find(pixels,labels,depth,type,aspect);
    if(fit!=null){
     ArrayList<Double> quad=new ArrayList<>();for(double v:fit.q)quad.add(v);
     Map<String,Object> item=new HashMap<>();item.put("type",type);item.put("quad",quad);item.put("score",clamp(fit.coverage,0,1));item.put("edgeFit",fit.edges);
     out.add(item);continue;
    }
    if(type.equals("table"))continue;
   }
   // Find a sufficiently wide, almost entirely target-class region.
   // Candidate sizing respects screen aspect and leaves a safety margin.
   double best=-1;int bx=0,by=0,bw=0,bh=0;
   for(int w:new int[]{44,36,28,22,18}){int h=(int)clamp(Math.round(w*aspect*.34),5,16);
    for(int y=2;y+h<=GRID-2;y+=2)for(int x=2;x+w<=GRID-2;x+=2){
     double coverage=count(labels,type,x,y,w,h)/(double)(w*h);
     if(coverage<.90)continue;
     double avg=0,variance=0;
     for(int j=y;j<y+h;j+=2)for(int i=x;i<x+w;i+=2){double v=depth==null?0:depth[j*GRID+i];avg+=v;variance+=v*v;}
     int samples=((w+1)/2)*((h+1)/2);avg/=samples;variance=Math.max(0,variance/samples-avg*avg);
     double score=coverage+.25*w/GRID-.35*Math.sqrt(variance)-.18*avg;
     if(score>best){best=score;bx=x;by=y;bw=w;bh=h;}
    }
   }
   if(best<0)continue;
   double x=bx/(double)GRID,y=by/(double)GRID,w=bw/(double)GRID,h=bh/(double)GRID;
   double sl=type.equals("wall")?clamp(slope(b,bx,by,bw,bh),-.25,.25):boundarySlope(labels,type,bx,by,bw,bh);
   double shift=clamp(sl*w,-h*.35,h*.35),taper=type.equals("ground")?w*.13:0;
   if(type.equals("wall"))taper=w*.025;
   // Quad remains inside the conservative semantic rectangle.
   double top=y+Math.max(0,-shift),bottom=y+h-Math.max(0,shift);
   List<Double> quad=Arrays.asList(x+taper,top,x+w-taper,top+shift,x+w,bottom+shift,x,bottom);
   Map<String,Object> item=new HashMap<>();item.put("type",type);item.put("quad",quad);item.put("score",clamp(best,0,1));out.add(item);
  }
  return out;
 }
}
