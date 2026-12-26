using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices; using System.Collections.Generic;
public static class Puke {
 static double S(double a,double b,double x){ x=Math.Clamp((x-a)/(b-a),0,1); return x*x*(3-2*x); }
 static double[] Mix(double[] a,double[] b,double t){ return new[]{a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t}; }
 // kind 0 food, 1 blood and food, 2 bile. screen: hit a face, runs down
 public static Bitmap Make(int w,int seed,int kind,bool screen){
  int ss=2,W=w*ss; var r=new Random(seed*7919+kind*101+(screen?13:0));
  var h=new float[W*W]; // thickness
  var blobs=new List<double[]>();
  int main=screen?1+r.Next(2):7+r.Next(4);
  for(int i=0;i<main;i++){ double a=r.NextDouble()*6.283,d=r.NextDouble()*(screen?0.05:0.21); blobs.Add(new[]{0.5+Math.Cos(a)*d,(screen?0.36:0.5)+Math.Sin(a)*d*0.8,(screen?0.12:0.13)+r.NextDouble()*0.06}); }
  int drops=screen?16:34; for(int i=0;i<drops;i++){ double a=r.NextDouble()*6.283,d=0.18+0.26*Math.Pow(r.NextDouble(),0.8); double rr=0.006+0.026*Math.Pow(r.NextDouble(),2.6); blobs.Add(new[]{0.5+Math.Cos(a)*d,(screen?0.38:0.5)+Math.Sin(a)*d*0.85,rr}); }
  if(screen) for(int k=0;k<3+r.Next(3);k++){ double x=0.38+r.NextDouble()*0.24,l=0.16+r.NextDouble()*0.32,rr=0.010+r.NextDouble()*0.012; for(int i=0;i<40;i++){ double u=i/39.0; blobs.Add(new[]{x+0.008*Math.Sin(u*9+k),0.38+l*u,rr*(1-0.45*u)+(i>35?0.010:0)}); } }
  var n1=Mdl.Clouds(W,W,7,5,seed+3); var n2=Mdl.Clouds(W,W,26,4,seed+40); var n3=Mdl.Clouds(W,W,4,4,seed+77);
  for(int y=0;y<W;y++) for(int x=0;x<W;x++){ double u=(x+0.5)/W+(n1[y*W+x]-0.5)*0.10,v=(y+0.5)/W+(n1[((y+W/3)%W)*W+x]-0.5)*0.10; double s=0; foreach(var b in blobs){ double dx=u-b[0],dy=v-b[1],q=(dx*dx+dy*dy)/(b[2]*b[2]); if(q<6) s+=Math.Exp(-q*1.3); }
    double e=Math.Min(Math.Min(x,W-1-x),Math.Min(y,W-1-y))/(double)W; h[y*W+x]=(float)(s*S(0.0,0.05,e)); }
  // bits in it
  int bits=kind==2?0:(screen?10:26); var bit=new int[W*W]; var bh=new float[W*W]; var cols=new List<double[]>();
  double[][] food={new double[]{186,112,52},new double[]{186,172,98},new double[]{146,96,58},new double[]{92,102,52},new double[]{206,186,142},new double[]{146,78,54}};
  for(int i=0;i<bits;i++){ double cx=0,cy=0; bool ok=false; for(int t=0;t<30&&!ok;t++){ cx=0.2+0.6*r.NextDouble(); cy=0.15+0.65*r.NextDouble(); ok=h[(int)(cy*W)*W+(int)(cx*W)]>0.55; } if(!ok) continue;
    double ra=0.010+0.018*r.NextDouble(),st=1+2.2*r.NextDouble()*r.NextDouble(),an=r.NextDouble()*3.14; cols.Add(food[r.Next(food.Length)]); int id=cols.Count; int R=(int)(ra*st*1.6*W)+2; double p1=r.NextDouble()*6,p2=r.NextDouble()*6;
    for(int y=-R;y<=R;y++) for(int x=-R;x<=R;x++){ int px=(int)(cx*W)+x,py=(int)(cy*W)+y; if(px<0||py<0||px>=W||py>=W) continue; double X=(x*Math.Cos(an)+y*Math.Sin(an))/(ra*st*W),Y=(-x*Math.Sin(an)+y*Math.Cos(an))/(ra*W); double th=Math.Atan2(Y,X); double q=Math.Sqrt(X*X+Y*Y)/(1+0.16*Math.Sin(3*th+p1)+0.10*Math.Sin(5*th+p2)); if(q<1){ bit[py*W+px]=id; bh[py*W+px]=(float)(0.35*Math.Sqrt(1-q*q)); } } }
  var hh=new float[W*W]; for(int i=0;i<hh.Length;i++){ double t=S(0.34,1.1,h[i]); hh[i]=(float)(t*(0.55+0.5*n2[i])+bh[i]*S(0.4,0.7,h[i])); }
  double[] thin,thick,dark; if(kind==0){ thin=new double[]{146,122,72}; thick=new double[]{172,152,108}; dark=new double[]{94,74,42}; } else if(kind==1){ thin=new double[]{98,22,14}; thick=new double[]{122,54,34}; dark=new double[]{48,8,6}; } else { thin=new double[]{142,138,74}; thick=new double[]{164,160,104}; dark=new double[]{98,94,46}; }
  var acc=new double[w*w*4];
  for(int y=0;y<W;y++) for(int x=0;x<W;x++){ int i=y*W+x; double t=S(0.34,0.44,h[i]); if(t<=0) continue; double d=S(0.4,1.5,h[i]);
    var c=Mix(thin,thick,Math.Clamp(d*0.8+(n2[i]-0.5)*0.9,0,1)); c=Mix(c,dark,S(0.56,0.8,n1[i])*0.55); if(kind==1){ c=Mix(c,new double[]{176,132,74},S(0.55,0.72,n3[i])*0.55*d); c=Mix(c,new double[]{110,6,6},S(0.5,0.66,1-n1[i])*0.7); }
    double cov=t; if(bit[i]>0&&h[i]>0.44){ var f=cols[bit[i]-1]; double k=kind==1?0.55:0.8; c=Mix(c,f,k); }
    // rim: it gathers at the edge
    double rim=S(0.34,0.46,h[i])*(1-S(0.46,0.7,h[i])); c=Mix(c,dark,rim*0.5);
    int xm=Math.Max(x-1,0),xp=Math.Min(x+1,W-1),ym=Math.Max(y-1,0),yp=Math.Min(y+1,W-1); double gx=(hh[y*W+xp]-hh[y*W+xm])*W*0.011,gy=(hh[yp*W+x]-hh[ym*W+x])*W*0.011; double nl=1/Math.Sqrt(gx*gx+gy*gy+1); double lit=(gx*0.42+gy*0.62+0.72)*nl; // light from the upper left
    double L=0.55+0.62*Math.Clamp(lit,0,1.2); double sp=Math.Pow(Math.Clamp((gx*0.36+gy*0.5+0.86)*nl,0,1),30)*(screen?0.34:0.16);
    double al=cov*(kind==2?0.42+0.4*d:0.72+0.28*d); int o=((y/ss)*w+x/ss)*4; for(int k=0;k<3;k++) acc[o+k]+=Math.Clamp(c[k]*L+255*sp,0,255)*al; acc[o+3]+=al; }
  var bmp=new Bitmap(w,w,PixelFormat.Format32bppArgb); var bd=bmp.LockBits(new Rectangle(0,0,w,w),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb); var by=new byte[w*w*4]; double nn=ss*ss; double[] f0=thin;
  for(int i=0;i<w*w;i++){ double a=acc[i*4+3]; by[i*4+3]=(byte)Math.Clamp(a/nn*255,0,255); for(int k=0;k<3;k++) by[i*4+2-k]=(byte)Math.Clamp(a>0.001?acc[i*4+k]/a:f0[k]*0.7,0,255); }
  Marshal.Copy(by,0,bd.Scan0,by.Length); bmp.UnlockBits(bd); return bmp; }
 public static Bitmap Blob(int w,int seed){ var n=Mdl.Clouds(w,w,3,3,seed); var b=new Bitmap(w,w,PixelFormat.Format32bppArgb); for(int y=0;y<w;y++) for(int x=0;x<w;x++){ double u=(x+0.5)/w*2-1,v=(y+0.5)/w*2-1; double q=Math.Sqrt(u*u+v*v)*(1+0.55*(n[y*w+x]-0.5)); double a=1-S(0.5,0.86,q); double z=Math.Sqrt(Math.Max(0,1-q*q)); double L=0.52+0.5*Math.Clamp(-u*0.35-v*0.55+z*0.6,0,1); int g=(int)Math.Clamp(255*L,0,255); b.SetPixel(x,y,Color.FromArgb((int)(255*a),g,g,g)); } return b; }
}

