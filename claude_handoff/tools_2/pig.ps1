Add-Type -TypeDefinition @"
using System; using System.IO;
public static class Pig {
 public static void Make(string path){
  int sr=44100; double len=3.0; int n=(int)(sr*len); var o=new double[n]; var rnd=new Random(7);
  // start, length, f0 points, loudness, roughness
  double[][] cries={ new double[]{0.00,1.35, 620,1750,1980,1500, 1.0,0.35}, new double[]{1.42,0.52, 900,2150,1900,1250,0.95,0.6}, new double[]{2.0,0.95, 760,2050,1650,620, 1.0,0.8} };
  double[] F={1250,2900,4700,7600}, B={420,700,1100,1800}, G={1.0,0.95,0.55,0.28};
  foreach(var c in cries){
   int s0=(int)(c[0]*sr), m=(int)(c[1]*sr); double ph=0, ph2=0, jit=0, jslow=0, nz=0, nz2=0; double sub=0;
   for(int i=0;i<m && s0+i<n;i++){
    double x=(double)i/m, t=(double)i/sr;
    double u=x*3; int k=Math.Min(2,(int)u); double f=u-k; f=f*f*(3-2*f);
    double f0=c[2+k]*(1-f)+c[3+k]*f;
    jit=jit*0.985+(rnd.NextDouble()-0.5)*0.05; jslow=jslow*0.9995+(rnd.NextDouble()-0.5)*0.006;
    double rough=c[7]*(0.4+0.6*Math.Max(0,Math.Sin(t*7.3+c[0]*5)))*Math.Min(1,x*4);
    f0*=1+0.018*Math.Sin(2*Math.PI*11.5*t)+jit*(0.12+0.25*rough)+jslow*0.25;
    ph+=f0/sr; ph2+=f0*0.5037/sr; sub+=(68+20*x)/sr;
    double v=0; double max=sr*0.42/f0;
    for(int h=1;h<=16&&h<max;h++){ double fr=h*f0, a=0; for(int q=0;q<4;q++){ double d=(fr-F[q])/B[q]; a+=G[q]/(1+d*d);} v+=(a+0.05)/Math.Sqrt(h)*Math.Sin(2*Math.PI*(h*ph)+h*h*0.37); }
    // the voice breaking: a second one half as high, and a rattle
    v*=1+rough*0.9*Math.Sin(2*Math.PI*ph2); v+=rough*0.7*Math.Sin(2*Math.PI*ph2*3)*0.6;
    v*=1-0.45*rough*(0.5+0.5*Math.Sin(2*Math.PI*sub));
    double w=rnd.NextDouble()*2-1; nz=nz*0.55+w*0.45; nz2=nz2*0.93+nz*0.07; double breath=(nz-nz2)*(0.35+0.9*rough);
    double env=Math.Min(1,t/0.018)*Math.Min(1,(c[1]-t)/0.09); env*=0.82+0.18*Math.Sin(x*Math.PI);
    o[s0+i]+=Math.Tanh((v*1.5+breath)*1.6)*env*c[6];
   } }
  // a small hard room
  int[] D={1187,1733,2411,3307}; double[] g={0.28,0.22,0.17,0.12}; var r=(double[])o.Clone();
  for(int q=0;q<4;q++) for(int i=D[q];i<n;i++) r[i]+=o[i-D[q]]*g[q];
  double pk=0; foreach(var v in r) pk=Math.Max(pk,Math.Abs(v));
  using(var w=new BinaryWriter(File.Create(path))){ int by=n*2; w.Write(new char[]{'R','I','F','F'}); w.Write(36+by); w.Write("WAVEfmt ".ToCharArray()); w.Write(16); w.Write((short)1); w.Write((short)1); w.Write(sr); w.Write(sr*2); w.Write((short)2); w.Write((short)16); w.Write("data".ToCharArray()); w.Write(by); foreach(var v in r) w.Write((short)(v/pk*31500)); }
 } }
"@
[Pig]::Make('D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\fractured content 2\sound\fractured\pig_scream.wav')
