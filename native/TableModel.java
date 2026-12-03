package ir.khatoon.khatoon_table_studio;

import org.json.*;
import java.util.*;

final class TableModel {
 boolean tableVisible=true;
 SpatialCaption spatial=new SpatialCaption();
 JSONObject spatialJson=null;
 static final class Cell { String text=""; double at=0; TextClip clip=new TextClip(); Cell(){} Cell(String s,double t){text=s;at=t;} }
 static final class TextClip {
  Double end,entryDuration,fontSize;String entryAnimation,fontFamily,exitAnimation="none";double exitDuration=.4;Integer color;Boolean bold;ShadowStyle shadow;
  static TextClip from(JSONObject j){
   TextClip c=new TextClip();if(j==null)return c;
   if(!j.isNull("end"))c.end=j.optDouble("end",0);
   if(!j.isNull("entryAnimation"))c.entryAnimation=j.optString("entryAnimation");
   if(!j.isNull("entryDuration"))c.entryDuration=j.optDouble("entryDuration",.65);
   c.exitAnimation=j.optString("exitAnimation","none");c.exitDuration=j.optDouble("exitDuration",.4);
   if(!j.isNull("fontSize"))c.fontSize=j.optDouble("fontSize",40);
   if(!j.isNull("color"))c.color=(int)j.optLong("color",0xffffffffL);
   if(!j.isNull("bold"))c.bold=j.optBoolean("bold");if(!j.isNull("fontFamily"))c.fontFamily=j.optString("fontFamily");if(j.optJSONObject("shadow")!=null)c.shadow=ShadowStyle.from(j.optJSONObject("shadow"));
   return c;
  }
  void normalize(double d){
   if(shadow!=null)shadow.normalize();if(!PersianFonts.valid(fontFamily))fontFamily=null;
   if(end!=null)end=clamp(end,0,d);
   if(entryAnimation!=null&&!TABLE_ANIMATIONS.contains(entryAnimation)&&!entryAnimation.equals("up"))entryAnimation=null;
   if(!TABLE_ANIMATIONS.contains(exitAnimation)&&!exitAnimation.equals("up"))exitAnimation="none";
   if(entryDuration!=null)entryDuration=clamp(entryDuration,.1,2.5);
   exitDuration=clamp(exitDuration,.1,2.5);
   if(fontSize!=null)fontSize=clamp(fontSize,15,95);
  }
  JSONObject json()throws JSONException{return new JSONObject().put("end",end==null?JSONObject.NULL:end).put("entryAnimation",entryAnimation==null?JSONObject.NULL:entryAnimation).put("entryDuration",entryDuration==null?JSONObject.NULL:entryDuration).put("exitAnimation",exitAnimation).put("exitDuration",exitDuration).put("fontSize",fontSize==null?JSONObject.NULL:fontSize).put("color",color==null?JSONObject.NULL:Integer.toUnsignedLong(color)).put("bold",bold==null?JSONObject.NULL:bold).put("fontFamily",fontFamily==null?JSONObject.NULL:fontFamily).put("shadow",shadow==null?JSONObject.NULL:shadow.json());}
 }
 static final class ClipWindow {
  final double start,end,entryDuration,exitDuration;final String entryAnimation,exitAnimation;
  ClipWindow(double start,double end,String a,double ad,String b,double bd){
   this.start=start;this.end=end;entryAnimation=a;exitAnimation=b;
   double x=a.equals("none")?0:ad,y=b.equals("none")?0:bd,total=x+y,scale=total<=0?0:clamp((end-start)/total,0,1);
   entryDuration=x*scale;exitDuration=y*scale;
  }
  boolean visible(double time){return time>=start&&time<end;}
  double entry(double time){return entryDuration<=0?1:eased((time-start)/entryDuration);}
  double exit(double time){return exitDuration<=0?1:eased((end-time)/exitDuration);}
  boolean changed(double a,double b){
   if(visible(a)!=visible(b))return true;
   if(!visible(b))return false;
   return (entryDuration>0&&a<start+entryDuration)||(exitDuration>0&&b>=end-exitDuration);
  }
 }
 ClipWindow window(double at,TextClip c,boolean header){
  return new ClipWindow(at,Math.max(at,c.end==null?end:c.end),c.entryAnimation==null?(header?headerAnimation:animation):c.entryAnimation,c.entryDuration==null?(header?headerAnimationDuration:animationDuration):c.entryDuration,c.exitAnimation,c.exitDuration);
 }
 static final class ShadowStyle {
  boolean enabled=false;int color=0xff000000;double opacity=.8,blur=12,dx=0,dy=9;
  void normalize(){
   if(!Arrays.asList(0xff000000,0xffffffff,0xffffd66a,0xff66e6c0,0xff7dd3fc,0xffff8585,0xffffb86b).contains(color))color=0xff000000;
   opacity=clamp(opacity,0,1);blur=clamp(blur,0,40);dx=clamp(dx,-30,30);dy=clamp(dy,-30,30);
  }
  static ShadowStyle from(JSONObject j){ShadowStyle s=new ShadowStyle();if(j!=null){s.enabled=j.optBoolean("enabled",false);s.color=(int)j.optLong("color",0xff000000L);s.opacity=j.optDouble("opacity",.8);s.blur=j.optDouble("blur",12);s.dx=j.optDouble("dx",0);s.dy=j.optDouble("dy",9);}s.normalize();return s;}
  JSONObject json()throws JSONException{return new JSONObject().put("enabled",enabled).put("color",Integer.toUnsignedLong(color)).put("opacity",opacity).put("blur",blur).put("dx",dx).put("dy",dy);}
 }
 ShadowStyle headerShadow=new ShadowStyle(),cellShadow=new ShadowStyle();
 String designId="classic"; Integer backgroundColorOverride,lineColorOverride;
 int backgroundColor(){return backgroundColorOverride==null?design().background:backgroundColorOverride;}
 int tableHeaderBackground(){return backgroundColorOverride==null?design().header:backgroundColorOverride;}
 int lineColor(){return lineColorOverride==null?design().line:lineColorOverride;}
 static Integer readTableColor(JSONObject j,String key){
  Object raw=j.opt(key);
  if(!(raw instanceof Number))return null;
  double value=((Number)raw).doubleValue();
  if(!Double.isFinite(value)||value<0||value>4294967295.0||value!=Math.floor(value))return null;
  return 0xff000000|((int)((long)value)&0xffffff);
 }
 Boolean showTitleOverride; boolean showTitle(){return showTitleOverride==null?design().showTitle:showTitleOverride;}
 static final class Design {
  final int background,header,line;final String grid;final boolean showTitle;
  Design(int b,int h,int l,String g,boolean title){background=b;header=h;line=l;grid=g;showTitle=title;}
 }
 Design design(){switch(designId){
 case "borderless":return new Design(0xff162329,0xff22343d,0xff8da4a9,"inner",false);
 case "floating":return new Design(0xff162329,0xff22343d,0xff8da4a9,"body",false);
 case "minimal":return new Design(0xff162329,0xff22343d,0xff8da4a9,"horizontal",false);
 case "light":return new Design(0xfff5f6f7,0xffdce7eb,0xff9aaab0,"full",false);
 case "gold":return new Design(0xff171717,0xff3d3223,0xffd5aa57,"full",true);
 case "glass":return new Design(0xff142332,0xff314c60,0xffc7e9f4,"outline",false);
 case "text":return new Design(0xff000000,0xff000000,0xff000000,"none",false);
 default:return new Design(0xff0e2329,0xff245359,0xff659a9e,"full",true);
 }}
 String title=""; String reason=""; boolean needed=true;
 String tableEntryAnimation="fade",tableExitAnimation="fade"; double tableEntryDuration=.4,tableExitDuration=.4;
 static final List<String> TABLE_ANIMATIONS=Arrays.asList("none","fade","zoom","bottom","top","right","left","wipe");
 double motionScale(){double total=(tableEntryAnimation.equals("none")?0:tableEntryDuration)+(tableExitAnimation.equals("none")?0:tableExitDuration);return total<=0?1:clamp((end-start)/total,0,1);}
 double effectiveEntryDuration(){return tableEntryAnimation.equals("none")?0:tableEntryDuration*motionScale();}
 double effectiveExitDuration(){return tableExitAnimation.equals("none")?0:tableExitDuration*motionScale();}
 double exitStart(){return end-effectiveExitDuration();}
 static double eased(double n){double p=clamp(n,0,1);return p*p*(3-2*p);}
 double entryProgress(double time){double d=effectiveEntryDuration();return d<=0?1:eased((time-start)/d);}
 double exitProgress(double time){double d=effectiveExitDuration();return d<=0?1:eased((end-time)/d);}
 String headerFontFamily="vazirmatn",cellFontFamily="vazirmatn";
 String headerAnimation="fade",headerSound="none"; double headerAnimationDuration=.65,headerSoundVolume=.4,headerFontSize=48,cellFontSize=40;
 int headerColor=0xffffd66a,cellColor=0xffffffff; boolean headerBold=true,cellBold=true;
 String animation="fade",sound="none"; double animationDuration=.65,cornerRadius=.035,soundVolume=.4;
 double start=0,end=30; float x=.05f,y=.12f,w=.90f,h=.35f, opacity=.82f;
 final ArrayList<String> headers=new ArrayList<>(); final ArrayList<Double> headerTimes=new ArrayList<>(); final ArrayList<TextClip> headerClips=new ArrayList<>(); final ArrayList<ArrayList<Cell>> rows=new ArrayList<>();
 TableModel(){resize(3,3);}
 void resize(int r,int c){r=Math.max(1,Math.min(10,r));c=Math.max(1,Math.min(5,c));while(headers.size()<c){headers.add("");headerTimes.add(start);headerClips.add(new TextClip());}while(headers.size()>c){headers.remove(headers.size()-1);headerTimes.remove(headerTimes.size()-1);headerClips.remove(headerClips.size()-1);}while(rows.size()<r)rows.add(new ArrayList<>());while(rows.size()>r)rows.remove(rows.size()-1);for(ArrayList<Cell> row:rows){while(row.size()<c)row.add(new Cell("",start));while(row.size()>c)row.remove(row.size()-1);}}
 static double clamp(double n,double a,double b){return Double.isFinite(n)?Math.max(a,Math.min(b,n)):a;}
 void normalize(double d){start=clamp(start,0,d);end=clamp(end,start,d);tableEntryDuration=clamp(tableEntryDuration,.1,2.5);tableExitDuration=clamp(tableExitDuration,.1,2.5);if(!TABLE_ANIMATIONS.contains(tableEntryAnimation))tableEntryAnimation="fade";if(!TABLE_ANIMATIONS.contains(tableExitAnimation))tableExitAnimation="fade";w=(float)clamp(w,.15,1);h=(float)clamp(h,.08,1);x=(float)clamp(x,0,1-w);y=(float)clamp(y,0,1-h);opacity=(float)clamp(opacity,0,1);animationDuration=clamp(animationDuration,.1,2.5);cornerRadius=clamp(cornerRadius,0,.45);soundVolume=clamp(soundVolume,0,1);if(!Arrays.asList("none","fade","zoom","up","right","wipe").contains(animation))animation="fade";if(!BundledSounds.valid(sound))sound="none";if(!Arrays.asList("none","fade","zoom","up","right","wipe").contains(headerAnimation))headerAnimation="fade";if(!BundledSounds.valid(headerSound))headerSound="none";headerAnimationDuration=clamp(headerAnimationDuration,.1,2.5);headerSoundVolume=clamp(headerSoundVolume,0,1);headerShadow.normalize();cellShadow.normalize();headerFontFamily=PersianFonts.safe(headerFontFamily);cellFontFamily=PersianFonts.safe(cellFontFamily);headerFontSize=clamp(headerFontSize,15,95);cellFontSize=clamp(cellFontSize,15,95);for(int c=0;c<headerTimes.size();c++){headerTimes.set(c,clamp(headerTimes.get(c),start,d));headerClips.get(c).normalize(d);}for(ArrayList<Cell> row:rows)for(Cell cell:row){cell.at=clamp(cell.at,start,d);cell.clip.normalize(d);}}
 JSONObject json() throws JSONException {JSONObject j=new JSONObject();j.put("tableVisible",tableVisible).put("spatial",spatialJson==null?JSONObject.NULL:spatialJson).put("title",title).put("needed",needed).put("reason",reason).put("start",start).put("end",end).put("x",x).put("y",y).put("w",w).put("h",h).put("opacity",opacity).put("designId",designId).put("backgroundColorOverride",backgroundColorOverride==null?JSONObject.NULL:Integer.toUnsignedLong(backgroundColorOverride)).put("lineColorOverride",lineColorOverride==null?JSONObject.NULL:Integer.toUnsignedLong(lineColorOverride)).put("showTitleOverride",showTitleOverride==null?JSONObject.NULL:showTitleOverride).put("tableEntryAnimation",tableEntryAnimation).put("tableExitAnimation",tableExitAnimation).put("tableEntryDuration",tableEntryDuration).put("tableExitDuration",tableExitDuration).put("animation",animation).put("animationDuration",animationDuration).put("cornerRadius",cornerRadius).put("sound",sound).put("soundVolume",soundVolume).put("headerAnimation",headerAnimation).put("headerAnimationDuration",headerAnimationDuration).put("headerSound",headerSound).put("headerSoundVolume",headerSoundVolume).put("headerFontFamily",headerFontFamily).put("cellFontFamily",cellFontFamily).put("headerFontSize",headerFontSize).put("cellFontSize",cellFontSize).put("headerColor",Integer.toUnsignedLong(headerColor)).put("cellColor",Integer.toUnsignedLong(cellColor)).put("headerBold",headerBold).put("cellBold",cellBold).put("headerShadow",headerShadow.json()).put("cellShadow",cellShadow.json());JSONArray hs=new JSONArray(),rs=new JSONArray();for(String s:headers)hs.put(s);for(ArrayList<Cell> row:rows){JSONArray a=new JSONArray();for(Cell c:row)a.put(new JSONObject().put("text",c.text).put("at",c.at).put("clip",c.clip.json()));rs.put(a);}JSONArray hc=new JSONArray();for(TextClip clip:headerClips)hc.put(clip.json());return j.put("headers",hs).put("headerTimes",new JSONArray(headerTimes)).put("headerClips",hc).put("rows",rs);}
 static TableModel from(JSONObject j,double duration) throws JSONException {TableModel m=new TableModel();m.tableVisible=j.optBoolean("tableVisible",true);m.spatialJson=j.optJSONObject("spatial");m.spatial=SpatialCaption.from(m.spatialJson,duration);m.title=j.optString("title","");m.reason=j.optString("reason","");m.needed=j.optBoolean("needed",true);m.start=j.optDouble("start",0);m.end=j.optDouble("end",duration);m.x=(float)j.optDouble("x",.05);m.y=(float)j.optDouble("y",.12);m.w=(float)j.optDouble("w",.9);m.h=(float)j.optDouble("h",.35);m.opacity=(float)j.optDouble("opacity",.82);m.designId=j.optString("designId","classic");m.backgroundColorOverride=readTableColor(j,"backgroundColorOverride");m.lineColorOverride=readTableColor(j,"lineColorOverride");if(!j.isNull("showTitleOverride"))m.showTitleOverride=j.optBoolean("showTitleOverride");m.tableEntryAnimation=j.optString("tableEntryAnimation","fade");m.tableExitAnimation=j.optString("tableExitAnimation","fade");m.tableEntryDuration=j.optDouble("tableEntryDuration",.4);m.tableExitDuration=j.optDouble("tableExitDuration",.4);m.animation=j.optString("animation","fade");m.animationDuration=j.optDouble("animationDuration",.65);m.cornerRadius=j.optDouble("cornerRadius",.035);m.sound=j.optString("sound","none");m.soundVolume=j.optDouble("soundVolume",.4);m.headerAnimation=j.optString("headerAnimation",m.animation);m.headerAnimationDuration=j.optDouble("headerAnimationDuration",m.animationDuration);m.headerSound=j.optString("headerSound",m.sound);m.headerSoundVolume=j.optDouble("headerSoundVolume",m.soundVolume);m.headerFontFamily=j.optString("headerFontFamily","vazirmatn");m.cellFontFamily=j.optString("cellFontFamily","vazirmatn");m.headerFontSize=j.optDouble("headerFontSize",48);m.cellFontSize=j.optDouble("cellFontSize",40);m.headerColor=(int)j.optLong("headerColor",0xffffd66aL);m.cellColor=(int)j.optLong("cellColor",0xffffffffL);m.headerShadow=ShadowStyle.from(j.optJSONObject("headerShadow"));m.cellShadow=ShadowStyle.from(j.optJSONObject("cellShadow"));m.headerBold=j.optBoolean("headerBold",true);m.cellBold=j.optBoolean("cellBold",true);JSONArray hs=j.optJSONArray("headers"),rs=j.optJSONArray("rows"),ht=j.optJSONArray("headerTimes"),hc=j.optJSONArray("headerClips");m.resize(rs==null?1:rs.length(),hs==null?2:hs.length());for(int c=0;c<m.headers.size();c++){if(hs!=null)m.headers.set(c,hs.optString(c,""));m.headerTimes.set(c,ht==null?m.start:ht.optDouble(c,m.start));if(hc!=null)m.headerClips.set(c,TextClip.from(hc.optJSONObject(c)));}for(int r=0;r<m.rows.size();r++){JSONArray row=rs==null?null:rs.optJSONArray(r);for(int c=0;c<m.headers.size();c++){JSONObject a=row==null?null:row.optJSONObject(c);if(a!=null)m.rows.get(r).set(c,new Cell(a.optString("text",""),a.optBoolean("followsHeader",false)?m.headerTimes.get(c):a.optDouble("at",m.headerTimes.get(c))));else m.rows.get(r).set(c,new Cell("",m.headerTimes.get(c)));if(a!=null)m.rows.get(r).get(c).clip=TextClip.from(a.optJSONObject("clip"));}}m.normalize(duration);return m;}
}
