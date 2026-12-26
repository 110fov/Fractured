using System; using System.Text;
public static class Sp { // energy in bands, dB against the loudest band of the original
 public static double[] Bands(short[] s,double[] ed){ int N=1024; var e=new double[ed.Length-1]; for(int o=0;o+N<=s.Length;o+=N){ var re=new double[N]; var im=new double[N]; for(int i=0;i<N;i++) re[i]=s[o+i]*(0.5-0.5*Math.Cos(2*Math.PI*i/N)); Fft(re,im); for(int k=1;k<N/2;k++){ double f=k*24000.0/N, p=re[k]*re[k]+im[k]*im[k]; for(int b=0;b<e.Length;b++) if(f>=ed[b]&&f<ed[b+1]) e[b]+=p; } } return e; }
 static void Fft(double[] a,double[] b){ int n=a.Length; for(int i=1,j=0;i<n;i++){ int t=n>>1; for(;(j&t)!=0;t>>=1) j^=t; j^=t; if(i<j){ var x=a[i];a[i]=a[j];a[j]=x;x=b[i];b[i]=b[j];b[j]=x; } } for(int l=2;l<=n;l<<=1){ double w=-2*Math.PI/l; for(int i=0;i<n;i+=l) for(int k=0;k<l/2;k++){ double c=Math.Cos(w*k),s=Math.Sin(w*k); int u=i+k,v=u+l/2; double x=a[v]*c-b[v]*s,y=a[v]*s+b[v]*c; a[v]=a[u]-x;b[v]=b[u]-y;a[u]+=x;b[u]+=y; } } }
 public static string Line(short[] s,double refe){ var ed=new double[]{80,300,800,1500,2500,3500,6000,11900}; var e=Bands(s,ed); var t=new StringBuilder(); for(int i=0;i<e.Length;i++) t.AppendFormat("{0,7:0.0}",10*Math.Log10(e[i]/refe+1e-9)); return t.ToString(); }
 public static double Ref(short[] s){ var e=Bands(s,new double[]{80,300,800,1500,2500,3500,6000,11900}); double m=0; foreach(var x in e) m=Math.Max(m,x); return m; }
 // how much the loudness jumps about from 10 ms to 10 ms, against the original
 public static double Flutter(short[] s,short[] o){ int H=240; double a=0;int n=0; for(int i=0;i+2*H<Math.Min(s.Length,o.Length);i+=H){ double x=R(s,i,H)/(R(o,i,H)+60), y=R(s,i+H,H)/(R(o,i+H,H)+60); if(R(o,i,H)>400){ a+=Math.Abs(20*Math.Log10((x+0.01)/(y+0.01))); n++; } } return a/Math.Max(1,n); }
 static double R(short[] s,int o,int n){ double e=0; for(int i=0;i<n;i++) e+=(double)s[o+i]*s[o+i]; return Math.Sqrt(e/n); }
 public static int Peak(short[] s){ int m=0; foreach(var x in s) m=Math.Max(m,Math.Abs((int)x)); return m; }
}
