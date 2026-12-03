package ir.khatoon.khatoon_table_studio;

import org.json.*;
import java.util.*;

final class TableModel {
 static final class Cell { String text=""; double at=0; Cell(){} Cell(String s,double t){text=s;at=t;} }
 String title=""; String reason=""; boolean needed=true;
 String animation="fade",sound="none"; double animationDuration=.45,cornerRadius=.035,soundVolume=.4;
 double start=0,end=30; float x=.05f,y=.12f,w=.90f,h=.35f, opacity=.82f;
 final ArrayList<String> headers=new ArrayList<>(); final ArrayList<ArrayList<Cell>> rows=new ArrayList<>();
 TableModel(){resize(3,3);}
 void resize(int r,int c){r=Math.max(1,Math.min(10,r));c=Math.max(1,Math.min(5,c));while(headers.size()<c)headers.add("");while(headers.size()>c)headers.remove(headers.size()-1);while(rows.size()<r)rows.add(new ArrayList<>());while(rows.size()>r)rows.remove(rows.size()-1);for(ArrayList<Cell> row:rows){while(row.size()<c)row.add(new Cell("",start));while(row.size()>c)row.remove(row.size()-1);}}
 static double clamp(double n,double a,double b){return Double.isFinite(n)?Math.max(a,Math.min(b,n)):a;}
 void normalize(double d){start=clamp(start,0,d);end=clamp(end,start,d);w=(float)clamp(w,.15,1);h=(float)clamp(h,.08,1);x=(float)clamp(x,0,1-w);y=(float)clamp(y,0,1-h);opacity=(float)clamp(opacity,.1,1);animationDuration=clamp(animationDuration,.1,1.5);cornerRadius=clamp(cornerRadius,0,.45);soundVolume=clamp(soundVolume,0,1);if(!Arrays.asList("none","fade","zoom","up","right","wipe").contains(animation))animation="fade";if(!Arrays.asList("none","pop","click","chime","whoosh").contains(sound))sound="none";for(ArrayList<Cell> row:rows)for(Cell cell:row)cell.at=clamp(cell.at,start,end);}
 JSONObject json() throws JSONException {JSONObject j=new JSONObject();j.put("title",title).put("needed",needed).put("reason",reason).put("start",start).put("end",end).put("x",x).put("y",y).put("w",w).put("h",h).put("opacity",opacity).put("animation",animation).put("animationDuration",animationDuration).put("cornerRadius",cornerRadius).put("sound",sound).put("soundVolume",soundVolume);JSONArray hs=new JSONArray(),rs=new JSONArray();for(String s:headers)hs.put(s);for(ArrayList<Cell> row:rows){JSONArray a=new JSONArray();for(Cell c:row)a.put(new JSONObject().put("text",c.text).put("at",c.at));rs.put(a);}return j.put("headers",hs).put("rows",rs);}
 static TableModel from(JSONObject j,double duration) throws JSONException {TableModel m=new TableModel();m.title=j.optString("title","");m.reason=j.optString("reason","");m.needed=j.optBoolean("needed",true);m.start=j.optDouble("start",0);m.end=j.optDouble("end",duration);m.x=(float)j.optDouble("x",.05);m.y=(float)j.optDouble("y",.12);m.w=(float)j.optDouble("w",.9);m.h=(float)j.optDouble("h",.35);m.opacity=(float)j.optDouble("opacity",.82);m.animation=j.optString("animation","fade");m.animationDuration=j.optDouble("animationDuration",.45);m.cornerRadius=j.optDouble("cornerRadius",.035);m.sound=j.optString("sound","none");m.soundVolume=j.optDouble("soundVolume",.4);JSONArray hs=j.optJSONArray("headers"),rs=j.optJSONArray("rows");m.resize(rs==null?1:rs.length(),hs==null?2:hs.length());for(int c=0;c<m.headers.size();c++)if(hs!=null)m.headers.set(c,hs.optString(c,""));for(int r=0;r<m.rows.size();r++){JSONArray row=rs==null?null:rs.optJSONArray(r);for(int c=0;c<m.headers.size();c++){JSONObject a=row==null?null:row.optJSONObject(c);if(a!=null)m.rows.get(r).set(c,new Cell(a.optString("text",""),a.optDouble("at",m.start)));}}m.normalize(duration);return m;}
}
