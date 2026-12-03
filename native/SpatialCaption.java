package ir.khatoon.khatoon_table_studio;

import android.graphics.*;
import android.text.*;
import org.json.*;
import java.util.*;

final class SpatialCaption {
 static final float[] DEFAULT={.14f,.72f,.86f,.72f,.86f,.83f,.14f,.83f};
 static final class Cue{
  String text;double start,end;float[] quad;
  Cue(String t,double a,double b,float[] q){text=t;start=a;end=b;quad=q;}
 }
 static final class Region{
  double start,end;float[] quad;String style,font;Integer color;Double opacity;
  Region(double a,double b){start=a;end=b;}
 }
 final ArrayList<Region> regions=new ArrayList<>();
 final ArrayList<Cue> cues=new ArrayList<>();
 float[] quad=DEFAULT.clone();String style="spray",font="vazirmatn";int color=0xfff5f5f5;double opacity=.88;boolean enabled=true;
 static float[] quad(JSONObject j,float[] fallback){
  if(j==null)return fallback;
  JSONArray a=j.optJSONArray("quad");if(a==null||a.length()!=8)return fallback;
  float[] q=new float[8];for(int i=0;i<8;i++){double v=a.optDouble(i,Double.NaN);if(!Double.isFinite(v)||v<0||v>1)return fallback;q[i]=(float)v;}
  for(int i=0;i<4;i++){int p=i*2,b=((i+1)%4)*2,c=((i+2)%4)*2;if((q[b]-q[p])*(q[c+1]-q[b+1])-(q[b+1]-q[p+1])*(q[c]-q[b])<=.00001)return fallback;}
  return q;
 }
 static SpatialCaption from(JSONObject j,double duration){
  SpatialCaption track=new SpatialCaption();if(j==null)return track;
  track.quad=quad(j.optJSONObject("placement"),DEFAULT.clone());
  track.style=j.optString("style","spray");if(!Arrays.asList("clean","spray","paint","chalk","shadow").contains(track.style))track.style="spray";
  track.font=PersianFonts.safe(j.optString("font","vazirmatn"));track.color=0xff000000|((int)j.optLong("color",0xfff5f5f5L)&0xffffff);
  track.opacity=TableModel.clamp(j.optDouble("opacity",.88),0,1);track.enabled=j.optBoolean("enabled",true);
  JSONArray list=j.optJSONArray("cues");if(list!=null)for(int i=0;i<Math.min(300,list.length());i++){
   JSONObject c=list.optJSONObject(i);if(c==null)continue;String text=c.optString("text","").trim();double a=c.optDouble("start",-1),b=c.optDouble("end",-1);
   if(!text.isEmpty()&&Double.isFinite(a)&&Double.isFinite(b)&&a>=0&&b>a&&b<=duration)track.cues.add(new Cue(text,a,b,quad(c.optJSONObject("placement"),null)));
  }
  track.cues.sort(Comparator.comparingDouble(c->c.start));
  JSONArray zones=j.optJSONArray("regions");if(zones!=null)for(int i=0;i<Math.min(301,zones.length());i++){
   JSONObject z=zones.optJSONObject(i);if(z==null)continue;double a=z.optDouble("start",-1),b=z.optDouble("end",-1);
   if(!Double.isFinite(a)||!Double.isFinite(b)||a<0||b<=a||b>duration)continue;
   Region r=new Region(a,b);r.quad=quad(z.optJSONObject("placement"),null);
   String st=z.optString("style","");if(Arrays.asList("clean","spray","paint","chalk","shadow").contains(st))r.style=st;
   if(!z.isNull("font"))r.font=PersianFonts.safe(z.optString("font","vazirmatn"));
   if(!z.isNull("color"))r.color=0xff000000|((int)z.optLong("color",0xfff5f5f5L)&0xffffff);
   if(!z.isNull("opacity"))r.opacity=TableModel.clamp(z.optDouble("opacity",.88),0,1);
   track.regions.add(r);
  }
  track.regions.sort(Comparator.comparingDouble(r->r.start));return track;
 }
 Cue at(double t){if(!enabled)return null;for(Cue c:cues)if(t>=c.start&&t<c.end)return c;return null;}
 Region regionAt(double t){for(Region r:regions)if(t>=r.start&&t<r.end)return r;return null;}
 boolean changed(double a,double b){return at(a)!=at(b)||regionAt(a)!=regionAt(b);}
 static double dist(float[] q,int a,int b){return Math.hypot(q[a]-q[b],q[a+1]-q[b+1]);}
 void draw(Canvas canvas,double time,int width,int height){
  Cue cue=at(time);if(cue==null)return;
  Region r=regionAt(time);
  double opacity=r!=null&&r.opacity!=null?r.opacity:this.opacity;if(opacity<=0)return;
  String style=r!=null&&r.style!=null?r.style:this.style,font=r!=null&&r.font!=null?r.font:this.font;
  int color=r!=null&&r.color!=null?r.color:this.color;
  float[] q=(r!=null&&r.quad!=null?r.quad:cue.quad==null?quad:cue.quad).clone();for(int i=0;i<8;i++)q[i]*=i%2==0?width:height;
  float w=(float)Math.max(1,(dist(q,0,2)+dist(q,6,4))/2),h=(float)Math.max(1,(dist(q,0,6)+dist(q,2,4))/2);
  Matrix matrix=new Matrix();if(!matrix.setPolyToPoly(new float[]{0,0,w,0,w,h,0,h},0,q,0,4))return;
  canvas.save();canvas.clipRect(0,0,width,height);canvas.concat(matrix);canvas.clipRect(0,0,w,h);
  boolean texture=style.equals("spray")||style.equals("chalk");
  int alpha=(int)Math.round(255*opacity*(style.equals("spray")?.84:style.equals("chalk")?.88:1));
  TextPaint p=new TextPaint(3);p.setColor(color);p.setAlpha(alpha);p.setTypeface(PersianFonts.get(font,true));
  float size=h*.68f;int maxWidth=Math.max(1,(int)(w*.94f));StaticLayout layout=null;
  for(int i=0;i<24;i++){
   p.setTextSize(size);
   layout=StaticLayout.Builder.obtain(cue.text,0,cue.text.length(),p,maxWidth).setAlignment(Layout.Alignment.ALIGN_CENTER).setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_RTL).setIncludePad(false).setMaxLines(2).setEllipsize(TextUtils.TruncateAt.END).build();
   if((layout.getLineCount()>0&&layout.getLineEnd(layout.getLineCount()-1)>=cue.text.length()&&layout.getEllipsisCount(layout.getLineCount()-1)==0&&layout.getHeight()<=h*.95)||i==23)break;
   size*=.88f;
  }
  if(style.equals("shadow")||style.equals("clean"))p.setShadowLayer(size*.08f,0,size*.035f,((int)Math.round(alpha*.65))<<24);
  if(texture)canvas.saveLayer(0,0,w,h,null);
  canvas.save();canvas.translate((w-maxWidth)/2,(h-layout.getHeight())/2);layout.draw(canvas);canvas.restore();
  if(texture){
   Paint erase=new Paint(3);erase.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.DST_OUT));erase.setColor((style.equals("spray")?95:75)<<24);
   int seed=342,count=style.equals("spray")?180:100;
   for(int i=0;i<count;i++){
    seed=1664525*seed+1013904223;float x=(float)((seed&0xffffffffL)/4294967296.0*w);
    seed=1664525*seed+1013904223;float y=(float)((seed&0xffffffffL)/4294967296.0*h);
    seed=1664525*seed+1013904223;float radius=(float)Math.max(.15,h*(.003+(seed&0xffffffffL)/4294967296.0*.009));
    canvas.drawCircle(x,y,radius,erase);
   }
   canvas.restore();
  }
  canvas.restore();
 }
}
