. "$PSScriptRoot\..\..\512067049400\scratchpad\mk.ps1"
$content='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\fractured content 2'
$pk="$content\materials\fractured\puke"
Add-Type -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Private.Windows.GdiPlus,System.Runtime,System.Collections -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Puke {
  static double Cl(double x){ return Math.Max(0,Math.Min(1,x)); }
  // the blood picture, yellow: same shape, same see-through, dark where it is thick
  public static Bitmap Yellow(Bitmap src){
    var b=new Bitmap(src.Width,src.Height,PixelFormat.Format32bppArgb);
    for(int y=0;y<src.Height;y++) for(int x=0;x<src.Width;x++){ var c=src.GetPixel(x,y); double t=Cl(c.R/150.0); t=Math.Pow(t,0.8);
      b.SetPixel(x,y,Color.FromArgb(c.A,(int)(138+86*t),(int)(116+84*t),(int)(10+38*t))); }
    return b; }
  // one flat splash with drops round it
  public static Bitmap Floor(int n,int seed){
    var r=new Random(seed); int k=9+r.Next(5), d=16+r.Next(10); double[] X=new double[k+d],Y=new double[k+d],R=new double[k+d];
    for(int i=0;i<k;i++){ double a=r.NextDouble()*6.283, q=n*0.17*Math.Sqrt(r.NextDouble()); X[i]=n/2+Math.Cos(a)*q*1.15; Y[i]=n/2+Math.Sin(a)*q; R[i]=n*(0.055+0.075*r.NextDouble()); }
    for(int i=k;i<k+d;i++){ double a=r.NextDouble()*6.283, q=n*(0.25+0.2*r.NextDouble()); X[i]=n/2+Math.Cos(a)*q; Y[i]=n/2+Math.Sin(a)*q; R[i]=n*(0.006+0.02*Math.Pow(r.NextDouble(),2)); }
    double p1=r.NextDouble()*6,p2=r.NextDouble()*6;
    var b=new Bitmap(n,n,PixelFormat.Format32bppArgb);
    for(int y=0;y<n;y++) for(int x=0;x<n;x++){ double f=0, xx=x+n*0.012*Math.Sin(y*22.0/n+p1), yy=y+n*0.012*Math.Sin(x*19.0/n+p2);
      for(int i=0;i<k+d;i++){ double dx=xx-X[i],dy=yy-Y[i]; double q=(dx*dx+dy*dy)/(R[i]*R[i]); if(q<9) f+=Math.Exp(-q*1.1); }
      double a=Cl((f-0.33)/0.06); double thick=Cl((f-0.36)/0.9);
      b.SetPixel(x,y,Color.FromArgb((int)(215*a),(int)(112+44*thick),(int)(98+38*thick),(int)(24+22*thick))); }
    return b; }
}
"@
$src='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\fractured content\materials\screendamage'
foreach($i in 1..24){ $s=New-Object Drawing.Bitmap "$src\shot$i.png"; $y=[Puke]::Yellow($s); $y.Save("$pk\shot$i.png",[Drawing.Imaging.ImageFormat]::Png); $s.Dispose();$y.Dispose() }
foreach($i in 1..11){ $s=New-Object Drawing.Bitmap "$src\addsplatter$i.png"; $y=[Puke]::Yellow($s); $y.Save("$pk\add$i.png",[Drawing.Imaging.ImageFormat]::Png); $s.Dispose();$y.Dispose() }
$sheet=New-Object Drawing.Bitmap 1500,300; $gr=[Drawing.Graphics]::FromImage($sheet); $gr.Clear([Drawing.Color]::Gray)
foreach($i in 1..3){ $f=[Puke]::Floor(512,40+$i); [Mdl]::Vtf($f,"$pk\floor_yellow$i.vtf",$true)
 [IO.File]::WriteAllText("$pk\floor_yellow$i.vmt","`"LightmappedGeneric`"`n{`n`t`"`$basetexture`" `"fractured/puke/floor_yellow$i`"`n`t`"`$decal`" `"1`"`n`t`"`$translucent`" `"1`"`n`t`"`$decalscale`" `"0.16`"`n`t`"`$vertexcolor`" `"1`"`n`t`"`$vertexalpha`" `"1`"`n}`n")
 $gr.DrawImage($f,($i-1)*300,0,300,300) }
foreach($i in 1,5,6,22,12,14){ $im=[Drawing.Image]::FromFile("$pk\shot$i.png"); $gr.DrawImage($im,900+([array]::IndexOf(@(1,5,6,22,12,14),$i)%3)*150,[math]::Floor([array]::IndexOf(@(1,5,6,22,12,14),$i)/3)*150,150,150); $im.Dispose() }
$sheet.Save("$PSScriptRoot\yel.png")
(gci $pk | measure Length -Sum).Sum/1MB