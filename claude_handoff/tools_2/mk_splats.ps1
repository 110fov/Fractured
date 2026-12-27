# Paint / oil that got into a face (lua/homigrad/sh_prop_liquids.lua): splat1..8.png (grey, tinted in
# the game) and shine1..8.png (the light on it). Usage: mk_splats.ps1 <folder>
param([string]$out)
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Threading.Tasks.Parallel -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Threading.Tasks;
public static class Splat {
  const int N = 512;
  static double S(double a,double b,double x){ x=Math.Max(0,Math.Min(1,(x-a)/(b-a))); return x*x*(3-2*x); }
  static double H(int x,int y,int s){ unchecked { uint n=(uint)(x*374761393+y*668265263+s*1274126177); n=(n^(n>>13))*1274126177; return ((n^(n>>16))&0xffff)/65535.0; } }
  static double Noise(double x,double y,int s){ int i=(int)Math.Floor(x),j=(int)Math.Floor(y); double u=S(0,1,x-i),v=S(0,1,y-j);
    double a=H(i,j,s)*(1-u)+H(i+1,j,s)*u, b=H(i,j+1,s)*(1-u)+H(i+1,j+1,s)*u; return a*(1-v)+b*v; }
  static void Save(byte[] p,string f){ var b=new Bitmap(N,N,PixelFormat.Format32bppArgb); var d=b.LockBits(new Rectangle(0,0,N,N),ImageLockMode.WriteOnly,b.PixelFormat); Marshal.Copy(p,0,d.Scan0,p.Length); b.UnlockBits(d); b.Save(f,ImageFormat.Png); b.Dispose(); }
  public static void Make(int seed,string dir){
    var r=new Random(seed*7919+13); var B=new List<double[]>();
    double c=0.5; var L=new List<double[]>();
    for(int i=0;i<13;i++){ double a=r.NextDouble()*6.283,d=0.03+r.NextDouble()*0.125; B.Add(new[]{c+Math.Cos(a)*d,c+Math.Sin(a)*d*0.85,0.045+r.NextDouble()*0.075}); }
    B.Add(new[]{c,c,0.12});
    int rays=11+r.Next(7);
    for(int i=0;i<rays;i++){ double a=(i+r.NextDouble()*0.9)/rays*6.283, far=0.19+Math.Pow(r.NextDouble(),2.6)*0.2, w=0.013+r.NextDouble()*0.02, bend=(r.NextDouble()-0.5)*0.22;
      double px=c+Math.Cos(a)*0.09,py=c+Math.Sin(a)*0.09,pw=w*1.5;
      for(int k=1;k<=4;k++){ double q=k/4.0,d=0.09+(far-0.09)*q,b=a+bend*q*q,ww=w*(k==4?0.5+r.NextDouble()*0.35:1.5-1.25*q); double nx=c+Math.Cos(b)*d,ny=c+Math.Sin(b)*d; L.Add(new[]{px,py,pw,nx,ny,ww}); px=nx;py=ny;pw=ww; }
      for(int k=r.Next(5);k>0;k--){ double d=Math.Min(0.46,far+0.02+r.NextDouble()*0.14),b=a+(r.NextDouble()-0.5)*0.3; double e=0.0025+Math.Pow(r.NextDouble(),2)*0.012; L.Add(new[]{c+Math.Cos(b)*d,c+Math.Sin(b)*d,e,c+Math.Cos(b)*(d+e*1.5),c+Math.Sin(b)*(d+e*1.5),e*0.8}); } }
    // how far inside the edge it is, all parts melted into each other
    var F=new double[N*N];
    Parallel.For(0,N,y=>{ for(int x=0;x<N;x++){ double u=(x+0.5)/N,v=(y+0.5)/N;
      double du=(Noise(u*8,v*8,seed)-0.5)*0.05+(Noise(u*21,v*21,seed+5)-0.5)*0.014, dv=(Noise(u*8+40,v*8,seed)-0.5)*0.05+(Noise(u*21+40,v*21,seed+5)-0.5)*0.014; u+=du; v+=dv;
      double sum=0; const double K=150;
      foreach(var b in B) sum+=Math.Exp(K*(b[2]-Math.Sqrt((u-b[0])*(u-b[0])+(v-b[1])*(v-b[1]))));
      foreach(var s in L){ double ex=s[3]-s[0],ey=s[4]-s[1],k=((u-s[0])*ex+(v-s[1])*ey)/(ex*ex+ey*ey+1e-9); k=Math.Max(0,Math.Min(1,k)); double qx=u-s[0]-ex*k,qy=v-s[1]-ey*k; sum+=Math.Exp(K*(s[2]+(s[5]-s[2])*k-Math.Sqrt(qx*qx+qy*qy))); }
      F[y*N+x]=Math.Log(sum+1e-30)/K; } });
    var T=new double[N*N]; Parallel.For(0,N*N,i=>{ double f=F[i]/0.03; T[i]=f<=0?0:1-Math.Exp(-1.9*Math.Sqrt(f*f*0.3+f*0.7)); });
    var P=new byte[N*N*4]; var Q=new byte[N*N*4];
    Parallel.For(0,N,y=>{ for(int x=0;x<N;x++){ int i=y*N+x; double a=S(-0.0012,0.0022,F[i]); if(a<=0) { P[i*4]=P[i*4+1]=P[i*4+2]=180; Q[i*4]=Q[i*4+1]=Q[i*4+2]=255; continue; }
      int x0=Math.Max(x-2,0),x1=Math.Min(x+2,N-1),y0=Math.Max(y-2,0),y1=Math.Min(y+2,N-1);
      double wav=(Noise(x/38.0,y/38.0,seed+9)-Noise((x+3)/38.0,y/38.0,seed+9))*0.5, wav2=(Noise(x/38.0,y/38.0,seed+9)-Noise(x/38.0,(y+3)/38.0,seed+9))*0.5;
      double nx=-(T[y*N+x1]-T[y*N+x0])*6+wav*3, ny=-(T[y1*N+x]-T[y0*N+x])*6+wav2*3, nz=1, l=Math.Sqrt(nx*nx+ny*ny+1); nx/=l;ny/=l;nz/=l;
      double dif=nx*-0.42+ny*-0.62+nz*0.66; double g=0.66+0.36*dif; g*=0.8+0.2*T[i]; g=Math.Max(0.32,Math.Min(1,g));
      double hz=nx*-0.23+ny*-0.34+nz*0.911; double sp=Math.Pow(Math.Max(0,hz),90)*0.0+Math.Pow(Math.Max(0,nx*-0.46+ny*-0.66+nz*0.59),26);
      byte G=(byte)(g*255); P[i*4]=P[i*4+1]=P[i*4+2]=G; P[i*4+3]=(byte)(a*(0.9+0.1*T[i])*255);
      Q[i*4]=Q[i*4+1]=Q[i*4+2]=255; Q[i*4+3]=(byte)(Math.Min(1,sp)*a*235); } });
    Save(P,System.IO.Path.Combine(dir,"splat"+seed+".png")); Save(Q,System.IO.Path.Combine(dir,"shine"+seed+".png"));
  } }
"@
New-Item -ItemType Directory -Force $out | Out-Null
1..8 | %{ [Splat]::Make($_,$out) }