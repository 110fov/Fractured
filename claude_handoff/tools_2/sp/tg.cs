using System;using System.Drawing;using System.Drawing.Imaging;
public static class TG{ static Random R=new Random(7);
 static float SS(float x){x=Math.Max(0,Math.Min(1,x));return x*x*x*(x*(x*6-15)+10);}
 static void Save(Func<int,int,float> f,int w,int h,string p){using(var b=new Bitmap(w,h,PixelFormat.Format32bppArgb)){for(int y=0;y<h;y++)for(int x=0;x<w;x++){int a=(int)(Math.Max(0,Math.Min(1,f(x,y)))*255+.5f);b.SetPixel(x,y,Color.FromArgb(a,255,255,255));}b.Save(p,ImageFormat.Png);}}
 static float[] N(int n,int cells,bool wrap){var c=new float[cells+1];for(int i=0;i<=cells;i++)c[i]=(float)R.NextDouble();if(wrap)c[cells]=c[0];var o=new float[n];for(int i=0;i<n;i++){float t=(float)i/n*cells;int k=(int)t;float f=t-k;f=f*f*(3-2*f);o[i]=c[k]*(1-f)+c[k+1]*f;}return o;}
 public static void Go(string d){
  Save((x,y)=>SS(1-(y+.5f)/256),8,256,d+"\\v.png");Save((x,y)=>SS((y+.5f)/256),8,256,d+"\\d.png");Save((x,y)=>SS(1-(x+.5f)/256),256,8,d+"\\l.png");Save((x,y)=>SS((x+.5f)/256),256,8,d+"\\r.png");Save((x,y)=>SS(1-Math.Abs((x+.5f)/128-1)),256,8,d+"\\c.png");
  Save((x,y)=>{float dx=(x+.5f)/64-1,dy=(y+.5f)/64-1;return SS(1-(float)Math.Sqrt(dx*dx+dy*dy));},128,128,d+"\\glow.png");
  Save((x,y)=>(float)Math.Round(R.NextDouble()*15)/15,128,128,d+"\\grain.png");
  Save((x,y)=>{float t=Math.Abs((y+.5f)/8-1);return 1-Math.Max(0,Math.Min(1,(t-.38f)/.30f));},8,16,d+"\\line.png");
  // brush stroke: dry bristles, ragged ends
  int W=512,H=64;var top=N(W,14,false);var bot=N(W,11,false);var topF=N(W,90,false);var botF=N(W,80,false);var st=new float[H];var en=new float[H];var br=new float[H][];var dens=N(H,16,false);for(int y=0;y<H;y++){st[y]=(float)(R.NextDouble()*18);en[y]=W-(float)Math.Pow(R.NextDouble(),1.6)*190*(0.35f+dens[y]);br[y]=N(W,40,false);}
  Save((x,y)=>{float t=3+top[x]*7+topF[x]*3,b=H-3-bot[x]*8-botF[x]*3;float a=Math.Min(1,Math.Max(0,(y-t)/1.5f))*Math.Min(1,Math.Max(0,(b-y)/1.5f));a*=Math.Min(1,Math.Max(0,(x-st[y])/5))*Math.Min(1,Math.Max(0,(en[y]-x)/12));float dry=(float)x/W;float br0=br[y][x]*.6f+dens[y]*.4f;float gap=Math.Max(0,Math.Min(1,(br0-(.02f+.42f*dry*dry))*6+.35f));a*=.55f+.45f*gap;if(dry>.55f)a*=Math.Max(0,Math.Min(1,(br0-(dry-.55f)*.95f)*5+.5f));return (float)Math.Round(a*24)/24;},W,H,d+"\\stroke.png");
  // torn edge, repeats sideways: solid below
  var e1=N(W,9,true);var e2=N(W,37,true);var e3=N(W,170,true);
  Save((x,y)=>{float e=6+e1[x]*16+e2[x]*9+e3[x]*4;return Math.Max(0,Math.Min(1,(y-e)/1.4f));},W,48,d+"\\tear.png");
 }}
