package ir.khatoon.khatoon_table_studio;
import android.graphics.*;
import android.text.*;

final class TablePainter {
 static final int GOLD=Color.rgb(255,214,106), GRID=Color.rgb(101,154,158);
 static void draw(Canvas c,TableModel m,double time,int width,int height,boolean guide){
  if(!guide && (time<m.start || time>=m.end))return;
  double entry=guide?1:m.entryProgress(time),exit=guide?1:m.exitProgress(time);
  double alpha=tableAlpha(m.tableEntryAnimation,entry)*tableAlpha(m.tableExitAnimation,exit);if(alpha<=0)return;
  float x=m.x*width,y=m.y*height,w=m.w*width,h=m.h*height;
  TableModel.Design design=m.design();
  int cols=m.headers.size(), n=m.rows.size();float titleH=m.title.isEmpty()||!m.showTitle()?0:h/(n+2), cellH=(h-titleH)/(n+1), cellW=w/cols;
  float radius=(float)(Math.min(w,h)*m.cornerRadius);RectF frame=new RectF(x,y,x+w,y+h);Path clip=new Path();clip.addRoundRect(frame,radius,radius,Path.Direction.CW);
  c.save();c.clipRect(0,0,width,height);
  applyTableMotion(c,width,height,frame,m.tableEntryAnimation,entry);
  applyTableMotion(c,width,height,frame,m.tableExitAnimation,exit);
  boolean layer=alpha<1;if(layer)c.saveLayerAlpha(frame.left-2,frame.top-2,frame.right+2,frame.bottom+2,(int)Math.round(alpha*255));
  c.save();c.clipPath(clip);
  RectF body=new RectF(x,y+titleH+cellH,x+w,y+h);
  Paint p=new Paint(3);p.setColor((m.backgroundColor()&0xffffff)|((int)Math.round(255*m.opacity)<<24));
  if(design.grid.equals("body"))c.drawRoundRect(body,radius,radius,p);
  else c.drawRoundRect(frame,radius,radius,p);
  if(titleH>0)label(c,m.title,x,y,w,titleH,m.headerColor,255,m.headerFontSize,m.headerBold,m.headerShadow,m.headerFontFamily,false);
  for(int r=0;r<=n;r++)for(int col=0;col<cols;col++){
   float l=x+w-(col+1)*cellW,t=y+titleH+r*cellH;
   if(r==0&&!design.grid.equals("none")&&!design.grid.equals("body")){p.setColor((m.tableHeaderBackground()&0xffffff)|((int)Math.round(180*m.opacity)<<24));p.setStyle(Paint.Style.FILL);c.drawRect(l,t,l+cellW,t+cellH,p);}
   p.setColor(m.lineColor());p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(Math.max(1,width*.0014f));
   if(design.grid.equals("full")||(design.grid.equals("body")&&r>0))c.drawRect(l,t,l+cellW,t+cellH,p);
   if(design.grid.equals("inner")&&col>0)c.drawLine(l+cellW,t,l+cellW,t+cellH,p);
   if((design.grid.equals("inner")||design.grid.equals("horizontal"))&&r>0&&col==0)c.drawLine(x,t,x+w,t,p);
   p.setStyle(Paint.Style.FILL);
   if(r==0){reveal(c,m,m.headers.get(col),m.headerTimes.get(col),m.headerClips.get(col),time,l,t,cellW,cellH,guide,true);}else{TableModel.Cell cell=m.rows.get(r-1).get(col);reveal(c,m,cell.text,cell.at,cell.clip,time,l,t,cellW,cellH,guide,false);}
  }
  c.restore();p.setColor(guide?GOLD:m.lineColor());p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(guide?Math.max(2,width*.004f):Math.max(1,width*.0014f));if(guide||design.grid.equals("full")||design.grid.equals("outline"))c.drawRoundRect(frame,radius,radius,p);
  if(layer)c.restore();c.restore();
 }
 static double tableAlpha(String animation,double progress){return animation.equals("fade")||animation.equals("zoom")?progress:1;}
 static void applyTableMotion(Canvas c,int width,int height,RectF frame,String animation,double progress){
  if(progress>=1||animation.equals("none"))return;
  float remaining=(float)(1-progress);
  switch(animation){
   case "zoom":float scale=(float)(.65+.35*progress);c.scale(scale,scale,frame.centerX(),frame.centerY());break;
   case "bottom":c.translate(0,(height-frame.top)*remaining);break;
   case "top":c.translate(0,-frame.bottom*remaining);break;
   case "right":c.translate((width-frame.left)*remaining,0);break;
   case "left":c.translate(-frame.right*remaining,0);break;
   case "wipe":c.clipRect(frame.right-frame.width()*(float)progress,frame.top,frame.right,frame.bottom);break;
  }
 }
 static void reveal(Canvas c,TableModel m,String text,double at,TableModel.TextClip clip,double time,float x,float y,float w,float h,boolean guide,boolean header){
  if(text.isEmpty())return;
  TableModel.ClipWindow window=m.window(at,clip,header);
  if(!guide&&!window.visible(time))return;
  int color=clip.color==null?(header?m.headerColor:m.cellColor):clip.color;
  double font=clip.fontSize==null?(header?m.headerFontSize:m.cellFontSize):clip.fontSize;
  boolean bold=clip.bold==null?(header?m.headerBold:m.cellBold):clip.bold;
  TableModel.ShadowStyle shadow=clip.shadow!=null?clip.shadow:(header?m.headerShadow:m.cellShadow);
  double entry=guide?1:window.entry(time),exit=guide?1:window.exit(time);
  int alpha=(int)Math.round(255*tableAlpha(window.entryAnimation,entry)*tableAlpha(window.exitAnimation,exit));
  if(alpha<=0)return;
  c.save();c.clipRect(x,y,x+w,y+h);
  textMotion(c,x,y,w,h,window.entryAnimation,entry);
  textMotion(c,x,y,w,h,window.exitAnimation,exit);
  label(c,text,x,y,w,h,color,alpha,font,bold,shadow,clip.fontFamily==null?(header?m.headerFontFamily:m.cellFontFamily):clip.fontFamily,clip.fontSize!=null);c.restore();
 }
 static void textMotion(Canvas c,float x,float y,float w,float h,String animation,double progress){
  if(progress>=1||animation.equals("none"))return;
  float e=(float)progress,remaining=1-e;
  switch(animation){
   case "zoom": c.scale(.65f+.35f*e,.65f+.35f*e,x+w/2,y+h/2);break;
   case "up":case "bottom":c.translate(0,h*remaining);break;
   case "top":c.translate(0,-h*remaining);break;
   case "right":c.translate(w*remaining,0);break;
   case "left":c.translate(-w*remaining,0);break;
   case "wipe":c.clipRect(x+w*remaining,y,x+w,y+h);break;
  }
 }
 static void label(Canvas c,String s,float x,float y,float w,float h,int color,int alpha,double font,boolean bold,TableModel.ShadowStyle shadow,String family,boolean independent){
  if(s==null||s.isEmpty()||w<=0||h<=0)return;
  TextPaint p=new TextPaint(3);p.setColor(color);p.setAlpha(alpha);
  p.setTypeface(PersianFonts.get(family,bold));
  float size=(float)Math.max(1,h*(independent?95:font)/100);int maxW=Math.max(1,(int)(w*.94f));StaticLayout layout=null;
  for(int i=0;i<24;i++){
   p.setTextSize(size);
   layout=StaticLayout.Builder.obtain(s,0,s.length(),p,maxW).setAlignment(Layout.Alignment.ALIGN_CENTER).setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_RTL).setIncludePad(false).setMaxLines(2).setEllipsize(TextUtils.TruncateAt.END).build();
   boolean fits=layout.getLineCount()>0&&layout.getLineEnd(layout.getLineCount()-1)>=s.length()&&layout.getEllipsisCount(layout.getLineCount()-1)==0&&layout.getHeight()<=h*.92f;
   if(fits||i==23)break;size*=.88f;
  }
  if(independent){
   size=(float)Math.max(1,size*font/95);
   p.setTextSize(size);
   layout=StaticLayout.Builder.obtain(s,0,s.length(),p,maxW).setAlignment(Layout.Alignment.ALIGN_CENTER).setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_RTL).setIncludePad(false).setMaxLines(2).setEllipsize(TextUtils.TruncateAt.END).build();
  }
  c.save();c.clipRect(x,y,x+w,y+h);c.translate(x+(w-maxW)/2,y+(h-layout.getHeight())/2);
  // Two passes also support a crisp (zero blur) shadow. Both passes
  // use the fitted font size and identical Persian glyph layout.
  if(shadow.enabled&&shadow.opacity>0&&alpha>0){
   int shadowAlpha=(int)Math.round(alpha*shadow.opacity);
   int shadowColor=(shadow.color&0x00ffffff)|(shadowAlpha<<24);
   float unit=size/100f,dx=(float)shadow.dx*unit,dy=(float)shadow.dy*unit;
   float blur=(float)shadow.blur*unit;
   p.setColor(shadowColor);
   if(blur>0){
    // Android export uses a software bitmap canvas; a mask filter blurs
    // only the shadow pass, leaving the foreground glyphs sharp.
    p.setMaskFilter(new BlurMaskFilter(.57735f*blur+.5f,BlurMaskFilter.Blur.NORMAL));
   }
   c.save();c.translate(dx,dy);layout.draw(c);c.restore();
   p.setMaskFilter(null);p.setColor(color);p.setAlpha(alpha);
  }
  layout.draw(c);c.restore();
 }
}
