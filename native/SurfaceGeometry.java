package ir.khatoon.khatoon_table_studio;
import java.util.*;
/** Image-space surface candidates, not calibrated 3D reconstruction. */
final class SurfaceGeometry {
 static final int G=64,N=128;
 static boolean table(int c){return c==15||c==33||c==45||c==56||c==64||c==70||c==73;}
 static boolean ground(int c){return c==3||c==6||c==9||c==11||c==13||c==29||c==46||c==52||c==91||c==94;}
 static boolean match(int c,String t){return t.equals("table")?table(c):t.equals("ground")?ground(c):t.equals("wall")?c==0||c==1:c==2;}
 static int label(int[] a,double x,double y){return x<0||x>=1||y<0||y>=1?-1:a[(int)(y*G)*G+(int)(x*G)];}
 static boolean near(int[] a,String t,double x,double y){
  for(int j=-2;j<=2;j++)for(int i=-2;i<=2;i++)if(match(label(a,x+i/(double)G,y+j/(double)G),t))return true;return false;
 }
 static final class Line{
  final double s,b,lo,hi;
  Line(double s,double b,double lo,double hi){this.s=s;this.b=b;this.lo=lo;this.hi=hi;}
  double y(double x){return s*x+b;}
 }
 static final class Fit{
  final double[] q;final double score,coverage;final boolean edges;
  Fit(double[] q,double s,double c,boolean e){this.q=q;score=s;coverage=c;edges=e;}
 }
 static List<Line> lines(int[] gray,int[] labels,String type){
  int angles=41,bins=3*N;
  double[][] vote=new double[angles][bins];int[][] low=new int[angles][bins],high=new int[angles][bins];
  for(int[] row:low)Arrays.fill(row,N);
  for(int y=2;y<N-2;y++)for(int x=2;x<N-2;x++){
   int i=y*N+x;double gx=gray[i+1]-gray[i-1],gy=gray[i+N]-gray[i-N];
   if(Math.abs(gy)<16||Math.abs(gx)>Math.abs(gy)*1.25||!near(labels,type,x/(double)N,y/(double)N))continue;
   int a=(int)Math.round((-gx/gy+1)*20);
   for(int k=Math.max(0,a-3);k<=Math.min(angles-1,a+3);k++){
    int b=(int)Math.round(y-(k-20)/20.0*x)+N;if(b<0||b>=bins)continue;
    vote[k][b]+=Math.min(80,Math.hypot(gx,gy));low[k][b]=Math.min(low[k][b],x);high[k][b]=Math.max(high[k][b],x);
   }
  }
  ArrayList<Line> out=new ArrayList<>();
  for(int n=0;n<10;n++){
   double best=0;int a=-1,b=-1;
   for(int k=0;k<angles;k++)for(int j=0;j<bins;j++){
    int span=high[k][j]-low[k][j];double w=span>=N*.16?vote[k][j]*Math.min(1,span/(N*.4)):0;
    if(w>best){best=w;a=k;b=j;}
   }
   if(a<0||best<240)break;
   out.add(new Line((a-20)/20.0,(b-N)/(double)N,low[a][b]/(double)N,high[a][b]/(double)N));
   for(int k=Math.max(0,a-3);k<=Math.min(angles-1,a+3);k++)for(int j=Math.max(0,b-4);j<=Math.min(bins-1,b+4);j++)vote[k][j]=0;
  }
  return out;
 }
 static List<Line> sideLines(int[] gray,int[] labels,String type){
  int[] g=new int[N*N],l=new int[G*G];
  for(int y=0;y<N;y++)for(int x=0;x<N;x++)g[x*N+y]=gray[y*N+x];
  for(int y=0;y<G;y++)for(int x=0;x<G;x++)l[x*G+y]=labels[y*G+x];
  return lines(g,l,type);
 }
 static double[] intersect(Line h,Line v){
  double den=1-h.s*v.s;if(Math.abs(den)<.20)return null;
  double x=(v.s*h.b+v.b)/den,y=h.y(x);
  if(x<h.lo-.05||x>h.hi+.05||y<v.lo-.05||y>v.hi+.05)return null;
  return new double[]{x,y};
 }
 static double[] inset(double[] q,double t){
  double[] r=new double[8];double[][] uv={{t,t},{1-t,t},{1-t,1-t},{t,1-t}};
  for(int i=0;i<4;i++)for(int a=0;a<2;a++)r[i*2+a]=sample(q,uv[i][0],uv[i][1],a);
  return r;
 }
 static boolean valid(double[] q){
  for(double v:q)if(!Double.isFinite(v)||v<.01||v>.99)return false;
  for(int i=0;i<4;i++){int a=i*2,b=((i+1)%4)*2,c=((i+2)%4)*2;if((q[b]-q[a])*(q[c+1]-q[b+1])-(q[b+1]-q[a+1])*(q[c]-q[b])<=.00001)return false;}return true;
 }
 static double sample(double[] q,double u,double v,int a){return (1-v)*((1-u)*q[a]+u*q[2+a])+v*((1-u)*q[6+a]+u*q[4+a]);}
 static double residual(double[] q,float[] depth){
  if(depth==null)return 0;
  double sx=0,sy=0,sxx=0,syy=0,sxy=0,sz=0,sxz=0,syz=0,szz=0;int n=0;
  for(int j=0;j<4;j++)for(int i=0;i<7;i++){
   double x=sample(q,(i+.5)/7,(j+.5)/4,0),y=sample(q,(i+.5)/7,(j+.5)/4,1),z=depth[(int)(y*G)*G+(int)(x*G)];
   if(!Double.isFinite(z))continue;
   sx+=x;sy+=y;sxx+=x*x;syy+=y*y;sxy+=x*y;sz+=z;sxz+=x*z;syz+=y*z;szz+=z*z;n++;
  }
  if(n<8)return 0;
  sxx-=sx*sx/n;syy-=sy*sy/n;sxy-=sx*sy/n;sxz-=sx*sz/n;syz-=sy*sz/n;
  double det=sxx*syy-sxy*sxy;if(det<1e-10)return 0;
  double a=(sxz*syy-syz*sxy)/det,b=(syz*sxx-sxz*sxy)/det;
  return Math.sqrt(Math.max(0,(szz-sz*sz/n-a*sxz-b*syz)/n));
 }
 static Fit evaluate(double[] q,int[] labels,float[] depth,String t,boolean edges,double bonus){
  if(!valid(q))return null;
  int hit=0,person=0;for(int j=0;j<5;j++)for(int i=0;i<11;i++){
   double u=(i+.5)/11,v=(j+.5)/5;int c=label(labels,sample(q,u,v,0),sample(q,u,v,1));if(match(c,t))hit++;if(c==12)person++;
  }
  double coverage=hit/55.0;if(person>2||coverage<(t.equals("table")?.68:.78))return null;
  double w=(q[2]-q[0]+q[4]-q[6])/2,h=(q[7]-q[1]+q[5]-q[3])/2;if(w<.14||h<.032)return null;
  return new Fit(q,coverage*.72+Math.min(.8,w)*.32+Math.min(.2,h)*.55+bonus-.8*residual(q,depth),coverage,edges);
 }
 static Fit better(Fit a,Fit b){return b!=null&&(a==null||b.score>a.score)?b:a;}
 static Fit find(int[] gray,int[] labels,float[] depth,String type,double aspect){
  int count=0;for(int c:labels)if(match(c,type))count++;if(count<18)return null;
  List<Line> lines=lines(gray,labels,type);Fit best=null;
  if(type.equals("table")||type.equals("ground")||type.equals("wall")){
   List<Line> sides=sideLines(gray,labels,type);
   for(Line top:lines)for(Line bottom:lines){
    if(top==bottom||bottom.y(.5)<=top.y(.5)||Math.abs(top.s-bottom.s)>.85)continue;
    for(Line left:sides)for(Line right:sides){
     if(left==right||right.y(.5)<=left.y(.5))continue;
     double[] a=intersect(top,left),b=intersect(top,right),c=intersect(bottom,right),d=intersect(bottom,left);
     if(a==null||b==null||c==null||d==null)continue;
     double[] q={a[0],a[1],b[0],b[1],c[0],c[1],d[0],d[1]};if(!valid(q))continue;
     double w=(b[0]-a[0]+c[0]-d[0])/2,h=(d[1]-a[1]+c[1]-b[1])/2;
     if(w<.18||h<.045||h>.4||h>w*aspect*1.1)continue;
     best=better(best,evaluate(inset(q,.10),labels,depth,type,true,.20));
    }
   }
  }
  for(Line top:lines)for(Line bottom:lines){
   if(top==bottom||Math.abs(top.s-bottom.s)>.55)continue;
   double lo=Math.max(.025,Math.max(top.lo,bottom.lo)-.025),hi=Math.min(.975,Math.min(top.hi,bottom.hi)+.025);
   if(hi-lo<.16)continue;
   for(double w:new double[]{.72,.56,.44,.34,.24,.18})for(double x=lo;x+w<=hi+.0001;x+=.04)for(double taper:new double[]{0,.12,.24,-.12}){
    double l=x+.015,r=x+w-.015,tl=l+Math.max(0,taper*w),tr=r-Math.max(0,taper*w),bl=l+Math.max(0,-taper*w),br=r-Math.max(0,-taper*w);
    double h=bottom.y(x+w/2)-top.y(x+w/2);if(h<.045||h>.32)continue;
    double pad=h*.12;
    best=better(best,evaluate(new double[]{tl,top.y(tl)+pad,tr,top.y(tr)+pad,br,bottom.y(br)-pad,bl,bottom.y(bl)-pad},labels,depth,type,true,.15));
   }
  }
  ArrayList<Double> slopes=new ArrayList<>();
  for(Line l:lines){if(slopes.size()==3)break;if(slopes.stream().noneMatch(v->Math.abs(v-l.s)<.10))slopes.add(l.s);}
  if(slopes.stream().noneMatch(v->Math.abs(v)<.10))slopes.add(0.0);
  for(double slope:slopes)for(double w:new double[]{.68,.54,.43,.33,.24,.18})for(double h:new double[]{.055,.085,.13,.19}){
   if(h>w*aspect*.90||h<w*aspect*.10)continue;
   for(double cy=.06;cy<.96;cy+=.035)for(double cx=w/2+.02;cx<.99-w/2;cx+=.045){
    if(!match(label(labels,cx,cy),type))continue;
    double t=type.equals("table")||type.equals("ground")?w*.12:0,x=cx-w/2,y=cy-h/2,dx=slope*w/2;
    best=better(best,evaluate(new double[]{x+t,y-dx+slope*t,x+w-t,y+dx-slope*t,x+w,y+h+dx,x,y+h-dx},labels,depth,type,false,Math.abs(slope)>.06?.045:0));
   }
  }
  return best;
 }
}
