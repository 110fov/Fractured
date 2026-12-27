. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
Add-Type -ReferencedAssemblies System.Drawing,System.Drawing.Common,System.Drawing.Primitives,System.Private.Windows.GdiPlus,System.Private.Windows.Core -IgnoreWarnings -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Gut {
 static double H(int x,int y,int s){ uint h=(uint)(x*374761393+y*668265263+s*1274126177); h=(h^(h>>13))*1274126177; return ((h^(h>>16))&0xffff)/65535.0; }
 static double N(double x,double y,int per,int s){ int xi=(int)Math.Floor(x),yi=(int)Math.Floor(y); double fx=x-xi,fy=y-yi; fx=fx*fx*(3-2*fx); fy=fy*fy*(3-2*fy);
  Func<int,int,double> h=(a,b)=>H(((a%per)+per)%per,((b%per)+per)%per,s);
  return (h(xi,yi)*(1-fx)+h(xi+1,yi)*fx)*(1-fy)+(h(xi,yi+1)*(1-fx)+h(xi+1,yi+1)*fx)*fy; }
 static double F(double u,double v,int per,int s){ return N(u*per,v*per,per,s)*.55+N(u*per*2,v*per*2,per*2,s+1)*.28+N(u*per*4,v*per*4,per*4,s+2)*.17; }
 static double L(double a,double b,double k){ return a+(b-a)*k; }
 static double S(double a,double b,double x){ x=Math.Max(0,Math.Min(1,(x-a)/(b-a))); return x*x*(3-2*x); }
 // kind 0: the tube (folds go round it), 1: the hole
 public static Bitmap Make(int n,int kind){ var b=new Bitmap(n,n,PixelFormat.Format32bppArgb); var d=b.LockBits(new Rectangle(0,0,n,n),ImageLockMode.WriteOnly,b.PixelFormat); var o=new byte[n*n*4];
  for(int y=0;y<n;y++)for(int x=0;x<n;x++){ double u=x/(double)n,v=y/(double)n,r,g,bl,al=1;
   if(kind==0){ double w=(F(u,v,4,11)-.5)*.10; double fold=Math.Pow(.5+.5*Math.Sin((v+w)*Math.PI*2*6+Math.Sin(u*Math.PI*2)*.9),.7);
    double blotch=F(u,v,3,31), fine=F(u,v,16,51);
    r=L(150,214,fold); g=L(70,128,fold); bl=L(68,116,fold);
    double red=S(.45,.7,blotch); r=L(r,168,red*.55); g=L(g,48,red*.6); bl=L(bl,46,red*.55);
    double vein=Math.Abs(F(u,v,5,71)-.5); double ve=1-S(.0,.022,vein); r=L(r,112,ve*.7); g=L(g,22,ve*.75); bl=L(bl,34,ve*.7);
    double fat=S(.70,.80,F(u,v,6,91)); r=L(r,196,fat*.45); g=L(g,138,fat*.45); bl=L(bl,84,fat*.45); double bl2=S(.42,.62,F(u,v,4,131)); r=L(r,96,bl2*.75); g=L(g,8,bl2*.8); bl=L(bl,10,bl2*.8); r*=.74; g*=.62; bl*=.60;
    double wet=.86+.28*fine; r*=wet; g*=wet; bl*=wet; }
   else { double dx=u*2-1,dy=v*2-1,q=Math.Sqrt(dx*dx+dy*dy),a=Math.Atan2(dy,dx);
    double edge=.74+.10*Math.Sin(a*5+1)+.07*Math.Sin(a*9+2.3)+.05*Math.Sin(a*17); double f=F(u,v,8,5);
    double inn=S(.15,.62,q/edge*.8); r=L(26,128,inn*(.6+.5*f)); g=L(3,16,inn*(.6+.5*f)); bl=L(4,16,inn*(.6+.5*f));
    double rim=S(.80,.93,q/edge)*(1-S(.97,1.06,q/edge)); r=L(r,190,rim*.8*f*1.5); g=L(g,92,rim*.8*f*1.5); bl=L(bl,72,rim*.8*f*1.5);
    double outb=1-S(.93,1.02,q/edge); double sm=(1-S(.95,1.32,q/edge))*S(.35,.6,F(u,v,10,77))*.9; al=Math.Max(outb,sm); if(q>.99) al=0;
    if(q/edge>1){ r=L(r,86,.9); g=L(g,5,.9); bl=L(bl,7,.9);} }
   int i=(y*n+x)*4; o[i]=(byte)Math.Max(0,Math.Min(255,bl)); o[i+1]=(byte)Math.Max(0,Math.Min(255,g)); o[i+2]=(byte)Math.Max(0,Math.Min(255,r)); o[i+3]=(byte)(al*255); }
  Marshal.Copy(o,0,d.Scan0,o.Length); b.UnlockBits(d); return b; }
}
"@
$wet="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"34`"`n`t`"`$phongboost`" `"3.2`"`n`t`"`$phongfresnelranges`" `"[0.4 0.8 1]`"`n`t`"`$phongtint`" `"[1 .82 .8]`"`n`t`"`$nocull`" `"1`"`n"
$a=[Gut]::Make(256,0); Save-Mat $a 'gut_rope' $wet $false 2.2
$b=[Gut]::Make(256,1); Save-Mat $b 'gut_hole' ($wet+"`t`"`$translucent`" `"1`"`n") $true 1.5
$x=New-Object Drawing.Bitmap 1024,256; $q=[Drawing.Graphics]::FromImage($x); $q.Clear([Drawing.Color]::Gray); 0..1|%{ $q.DrawImage($a,$_*256,0,256,256) }; $q.DrawImage($b,512,0,256,256); $x.Save("$PSScriptRoot\gut.png")
gc "$content\materials\models\fractured\gut_hole.vmt"

