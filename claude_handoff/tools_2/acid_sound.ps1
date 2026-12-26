. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
Add-Type -TypeDefinition @"
using System;
public static class AcidS { public static float[] Make(double len){ int SR=44100,n=(int)(len*SR); var o=new float[n]; var r=new Random(5); double a=0,b=0,c=0,x1=0; double[] f={3150,4720,6280};
 for(int i=0;i<n;i++){ double t=i/(double)SR, u=i/(double)n*6.283185; double w=r.NextDouble()*2-1; a+=0.012*(w-a); b+=0.004*(a-b); double hp=w-x1; x1=w;
  double roar=b*46*(0.75+0.25*Math.Sin(u*3)); double hiss=hp*0.075*(0.6+0.4*Math.Sin(u*5+1)); c*=0.985; if(r.NextDouble()<0.0011) c=r.NextDouble()*0.9; double crack=c*w*0.55;
  double ring=0; for(int k=0;k<3;k++){ double q=Math.Round(f[k]*len)/len; ring+=Math.Sin(6.283185*q*t)*(0.11-0.025*k)*(0.7+0.3*Math.Sin(u*(2+k)+k)); }
  o[i]=(float)Math.Tanh(roar+hiss+crack+ring); }
 int m=SR/4; var z=new float[n-m]; for(int i=0;i<z.Length;i++) z[i]=o[i]; for(int i=0;i<m;i++){ float k=i/(float)m; z[i]=(float)(o[i]*Math.Sqrt(k)+o[n-m+i]*Math.Sqrt(1-k)); } return z; } }
"@
[Snd]::Save([AcidS]::Make(8.25),"$content\sound\fractured\acid\inside.wav",0.85,$true)
