using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Wood {
  static float N(double x,double y,double z,int s)=>Mdl.N3((float)x,(float)y,(float)z,s);
  static float F(double x,double y,double z,int s)=>N(x,y,z,s)*0.55f+N(x*2.1,y*2.1,z*2.1,s+1)*0.28f+N(x*4.3,y*4.3,z*4.3,s+2)*0.17f;
  static Bitmap Make(int w,int h,Func<double,double,(double,double,double)> f){ var b=new Bitmap(w,h,PixelFormat.Format32bppArgb); var d=b.LockBits(new Rectangle(0,0,w,h),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb); var o=new byte[w*h*4]; for(int y=0;y<h;y++) for(int x=0;x<w;x++){ var c=f((x+.5)/w,(y+.5)/h); int i=(y*w+x)*4; o[i]=B(c.Item3);o[i+1]=B(c.Item2);o[i+2]=B(c.Item1);o[i+3]=255; } Marshal.Copy(o,0,d.Scan0,o.Length); b.UnlockBits(d); return b; }
  static byte B(double v)=>(byte)Math.Max(0,Math.Min(255,v));
  static (double,double,double) Mix((double,double,double) a,(double,double,double) b,double t){ t=Math.Max(0,Math.Min(1,t)); return (a.Item1+(b.Item1-a.Item1)*t,a.Item2+(b.Item2-a.Item2)*t,a.Item3+(b.Item3-a.Item3)*t); }
  // bark: long plates between deep cracks, running along the log. Closes round the log (u)
  public static Bitmap Bark(int w,int h,int s)=>Make(w,h,(u,v)=>{ double a=u*Math.PI*2,R=2.6; double wx=0.35*N(Math.Cos(a)*1.3,Math.Sin(a)*1.3,v*5,s+40); double cx=Math.Cos(a+wx*0.5)*R,sx=Math.Sin(a+wx*0.5)*R;
    double r1=1-Math.Abs(N(cx,sx,v*3.2,s)),r2=1-Math.Abs(N(cx*2.3,sx*2.3,v*8,s+7)); double crack=Math.Max(Math.Pow(r1,7),0.75*Math.Pow(r2,9));
    double cross=Math.Pow(1-Math.Abs(N(cx*1.2,sx*1.2,v*22,s+13)),16)*0.55; crack=Math.Max(crack,cross);
    double fib=N(cx*9,sx*9,v*14,s+21)*0.5+N(cx*19,sx*19,v*40,s+23)*0.5; double tone=F(cx*.8,sx*.8,v*5,s+31);
    var c=Mix((104,80,57),(141,121,97),0.45+tone*0.8+fib*0.35); c=Mix(c,(82,56,36),Math.Max(0,-tone)*0.9); c=Mix(c,(26,18,12),Math.Min(1,crack*1.15)); double lich=N(cx*.7,sx*.7,v*4+9,s+51); if(lich>0.45) c=Mix(c,(118,122,88),(lich-0.45)*1.1*(1-crack)); return c; });
  // the sawn end of a branch: rings, rays, a dark rim of bark
  public static Bitmap End(int w,int s)=>Make(w,w,(u,v)=>{ double x=u-.5,y=v-.5,r=Math.Sqrt(x*x+y*y)*2,a=Math.Atan2(y,x); double wob=r+0.05*N(Math.Cos(a)*1.5,Math.Sin(a)*1.5,r*2,s); double ring=0.5+0.5*Math.Sin(wob*58+N(x*6,y*6,0,s+3)*1.5); double ray=Math.Pow(1-Math.Abs(N(Math.Cos(a)*7,Math.Sin(a)*7,r*.4,s+5)),14)*Math.Min(1,r*3);
    var c=Mix((205,170,122),(166,124,80),ring*0.75); c=Mix(c,(120,82,50),ray*0.7); c=Mix(c,(138,92,54),Math.Max(0,1-r*4.5)*0.7); c=Mix(c,(70,50,34),(wob-0.86)*12); double g=F(x*40,y*40,1,s+8); return (c.Item1*(1+g*.1),c.Item2*(1+g*.1),c.Item3*(1+g*.1)); });
  // wood torn open: pale fibres along v
  public static Bitmap Split(int w,int h,int s)=>Make(w,h,(u,v)=>{ double a=u*Math.PI*2,cx=Math.Cos(a)*3,sx=Math.Sin(a)*3; double f1=N(cx*3,sx*3,v*2.2,s),f2=N(cx*9,sx*9,v*5,s+3),f3=N(cx*22,sx*22,v*11,s+5); var c=Mix((214,178,126),(172,128,80),0.5+f1*.6+f2*.4); double gap=Math.Pow(1-Math.Abs(f2),10); c=Mix(c,(96,62,36),gap*.75+Math.Max(0,f3)*.18); return c; });
}
