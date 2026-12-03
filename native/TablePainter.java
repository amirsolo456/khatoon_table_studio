package ir.khatoon.khatoon_table_studio;
import android.graphics.*;
import android.text.*;

final class TablePainter {
 static final int GOLD=Color.rgb(255,214,106), GRID=Color.rgb(101,154,158);
 static void draw(Canvas c,TableModel m,double time,int width,int height,boolean guide){
  if(!guide && (time<m.start || time>m.end))return;
  float x=m.x*width,y=m.y*height,w=m.w*width,h=m.h*height;
  int cols=m.headers.size(), n=m.rows.size();float titleH=m.title.isEmpty()?0:h/(n+2), cellH=(h-titleH)/(n+1), cellW=w/cols;
  Paint p=new Paint(3);p.setColor(Color.argb((int)(255*m.opacity),14,35,41));c.drawRoundRect(x,y,x+w,y+h,width*.014f,width*.014f,p);
  if(titleH>0)label(c,m.title,x,y,w,titleH,GOLD,255);
  for(int r=0;r<=n;r++)for(int col=0;col<cols;col++){
   float l=x+w-(col+1)*cellW,t=y+titleH+r*cellH;
   p.setColor(r==0?Color.argb((int)(180*m.opacity),36,83,89):Color.TRANSPARENT);p.setStyle(Paint.Style.FILL);c.drawRect(l,t,l+cellW,t+cellH,p);
   p.setColor(GRID);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(Math.max(1,width*.0014f));c.drawRect(l,t,l+cellW,t+cellH,p);p.setStyle(Paint.Style.FILL);
   if(r==0)label(c,m.headers.get(col),l,t,cellW,cellH,GOLD,255);else{TableModel.Cell cell=m.rows.get(r-1).get(col);if(time>=cell.at){int a=(int)(255*Math.min(1,Math.max(0,(time-cell.at)/.22+.12)));label(c,cell.text,l,t,cellW,cellH,Color.WHITE,a);}}
  }
  if(guide){p.setColor(GOLD);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(Math.max(2,width*.004f));c.drawRect(x,y,x+w,y+h,p);}
 }
 static void label(Canvas c,String s,float x,float y,float w,float h,int color,int alpha){if(s==null||s.isEmpty()||w<5||h<5)return;TextPaint p=new TextPaint(3);p.setColor(color);p.setAlpha(alpha);p.setTypeface(Typeface.create("sans-serif",Typeface.BOLD));float size=Math.max(6,Math.min(h*.45f,w*.21f));int maxW=Math.max(1,(int)(w*.94f));StaticLayout layout=null;for(int i=0;i<8;i++){p.setTextSize(size);layout=StaticLayout.Builder.obtain(s,0,s.length(),p,maxW).setAlignment(Layout.Alignment.ALIGN_CENTER).setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_RTL).setIncludePad(false).setMaxLines(2).setEllipsize(TextUtils.TruncateAt.END).build();if(layout.getHeight()<=h*.92f)break;size*=.82f;}c.save();c.clipRect(x,y,x+w,y+h);c.translate(x+(w-maxW)/2,y+(h-layout.getHeight())/2);layout.draw(c);c.restore();}
}
