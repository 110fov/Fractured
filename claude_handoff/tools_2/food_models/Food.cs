using System; using System.Collections.Generic; using System.Numerics; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Food {
  static bool In(Vector3 p,double[] b,double tooth){
    for(int i=0;i+3<b.Length;i+=4){ double x=p.X-b[i],y=p.Y-b[i+1],z=p.Z-b[i+2]; double r=b[i+3]*(1-tooth*Math.Pow(Math.Abs(Math.Cos(Math.Atan2(y,x)*7)),2)); if(x*x+y*y+z*z<r*r) return true; }
    return false; }
  static float N(Vector3 p,double f,int s)=>Mdl.N3((float)(p.X*f),(float)(p.Y*f),(float)(p.Z*f),s);
  // a solid seen from its middle c: outline(angle) times the profile (r, z from the bottom to the top), with bites
  // (x y z r) taken out of it. rough: how uneven. bend: curvature along x (radius, 0 = none). grid: chocolate squares (size, depth)
  // uv: 0 flat pictures, tile per unit; 1 round it once, up along the profile
  public static void Solid(Mdl m,string outM,string inM,Func<double,double> outline,double[] prof,int seg,int rows,double[] bites,double[] c,double rough=0,double rf=1,double bend=0,double[] grid=null,int uv=0,double uvs=0.25,double tooth=0.07,double inRough=0.05,int seed=3){
    int n=prof.Length/2; var len=new double[n]; double R0=outline(0.4);
    for(int i=1;i<n;i++) len[i]=len[i-1]+Math.Sqrt(Math.Pow((prof[2*i]-prof[2*i-2])*R0,2)+Math.Pow(prof[2*i+1]-prof[2*i-1],2));
    var P=new Vector3[rows+1,seg]; var cut=new bool[rows+1,seg]; var Cc=new Vector3((float)c[0],(float)c[1],(float)c[2]);
    if(In(Cc,bites,0)) return;
    for(int i=0;i<=rows;i++){ double l=len[n-1]*i/rows; int k=1; while(k<n-1&&len[k]<l) k++; double f=len[k]>len[k-1]?(l-len[k-1])/(len[k]-len[k-1]):0; double r=prof[2*k-2]+(prof[2*k]-prof[2*k-2])*f,z=prof[2*k-1]+(prof[2*k+1]-prof[2*k-1])*f;
      for(int j=0;j<seg;j++){ double a=2*Math.PI*j/seg; double R=outline(a)*r; var p=new Vector3((float)(Math.Cos(a)*R),(float)(Math.Sin(a)*R),(float)z);
        if(grid!=null&&z>0&&r<0.97){ double gx=Math.Abs((p.X/grid[0]+100.5)%1-0.5)*2,gy=Math.Abs((p.Y/grid[0]+100.0)%1-0.5)*2; double e=Math.Max(gx,gy); p.Z-=(float)(grid[1]*Math.Clamp((e-0.72)/0.2,0,1)); }
        if(rough>0){ var d=Vector3.Normalize(p-Cc+new Vector3(0,0,1e-4f)); p+=d*(float)(rough*(N(p,rf,seed)*0.7+N(p,rf*2.3,seed+1)*0.3)); }
        var q=p-Cc; float L=q.Length(); if(L>1e-4f){ const int S=48; for(int s=1;s<=S;s++){ if(In(Cc+q*((float)s/S),bites,tooth)){ float lo=(float)(s-1)/S,hi=(float)s/S; for(int t=0;t<12;t++){ float mid=(lo+hi)/2; if(In(Cc+q*mid,bites,tooth)) hi=mid; else lo=mid; } p=Cc+q*lo; cut[i,j]=true; if(inRough>0) p+=Vector3.Normalize(q)*(float)(inRough*(N(p,5,seed+7)-0.4)); break; } } }
        P[i,j]=p; } }
    if(bend!=0) for(int i=0;i<=rows;i++) for(int j=0;j<seg;j++){ var p=P[i,j]; double a=p.Z/bend; double rr=bend-p.X; P[i,j]=new Vector3((float)(bend-rr*Math.Cos(a)),p.Y,(float)(rr*Math.Sin(a))); }
    var no=new Vector3[rows+1,seg]; var ni=new Vector3[rows+1,seg]; var tr=new List<(int[],bool,Vector3)>();
    for(int i=0;i<rows;i++) for(int j=0;j<seg;j++){ int j1=(j+1)%seg; foreach(var q in new[]{new[]{i,j,i,j1,i+1,j1},new[]{i,j,i+1,j1,i+1,j}}){ var a=P[q[0],q[1]];var b=P[q[2],q[3]];var d=P[q[4],q[5]]; var g=Vector3.Cross(b-a,d-a); if(g.LengthSquared()<1e-11f) continue; int cn=(cut[q[0],q[1]]?1:0)+(cut[q[2],q[3]]?1:0)+(cut[q[4],q[5]]?1:0); bool inn=cn>=1; tr.Add((q,inn,g)); for(int k=0;k<3;k++) if(inn) ni[q[2*k],q[2*k+1]]+=g; else no[q[2*k],q[2*k+1]]+=g; } }
    // (all points at a pole are one)
    foreach(int i in new[]{0,rows}){ var a=Vector3.Zero;var b=Vector3.Zero; for(int j=0;j<seg;j++){ a+=no[i,j]; b+=ni[i,j]; } for(int j=0;j<seg;j++){ no[i,j]=a; ni[i,j]=b; } }
    var dO=new List<float>(); var dI=new List<float>();
    foreach(var (q,inn,g) in tr){ var l=inn?dI:dO; int ax=Math.Abs(g.X)>Math.Abs(g.Y)?(Math.Abs(g.X)>Math.Abs(g.Z)?0:2):(Math.Abs(g.Y)>Math.Abs(g.Z)?1:2);
      for(int k=0;k<3;k++){ int i=q[2*k],j=q[2*k+1]; var p=P[i,j]; var nn=inn?ni[i,j]:no[i,j]; if(nn.LengthSquared()<1e-12f) nn=g; nn=Vector3.Normalize(nn); float u,v; if(uv==1&&!inn){ int jj=j; if(j==0&&(q[1]==seg-1||q[3]==seg-1||q[5]==seg-1)) jj=seg; u=(float)jj/seg; v=1-(float)i/rows; } else { u=(float)((ax==0?p.Y:p.X)*uvs); v=(float)((ax==2?p.Y:p.Z)*uvs); }
        l.AddRange(new[]{p.X,p.Y,p.Z,nn.X,nn.Y,nn.Z,u,v}); } }
    if(dO.Count>0) m.Raw(outM,dO.ToArray()); if(dI.Count>0) m.Raw(inM,dI.ToArray()); }
  // superellipse outline: half sizes, exponent (2 round, 6 nearly a box)
  public static Func<double,double> Super(double a,double b,double e)=>t=>Math.Pow(Math.Pow(Math.Abs(Math.Cos(t))/a,e)+Math.Pow(Math.Abs(Math.Sin(t))/b,e),-1/e);
  public static Func<double,double> Round(double r,double wave=0,int k=0,double w2=0)=>t=>r*(1+wave*Math.Sin(t*k)+w2*Math.Sin(t*(k*2+3)+1));
  // half a slice of bread cut from corner to corner: the point to +x. Rounded corners
  public static Func<double,double> Tri(double s,double round)=>t=>{ double best=1e9; for(int i=0;i<3;i++){ double[] A={180,55,-55}; double[] D={0.42,0.5,0.5}; double c=Math.Cos(t-A[i]*Math.PI/180); if(c>0.02) best=Math.Min(best,s*D[i]/c); } double lim=s*(1.02-round); double cap=s*0.93; double x=best; return x<cap*0.8?x:cap*0.8+(cap-cap*0.8)*(1-Math.Exp(-(x-cap*0.8)/(cap-cap*0.8))); };
  public static double[] Dome(double z0,double z1,double pow,int n,double under=0.12){ var o=new List<double>{0,z0,1-under,z0}; for(int i=0;i<=n;i++){ double a=Math.PI/2*i/n; o.Add(Math.Pow(Math.Cos(a),pow)); o.Add(z0+under*0.8+(z1-z0-under*0.8)*Math.Sin(a)); } o[o.Count-2]=0; return o.ToArray(); }
  public static double[] Slab(double z0,double z1,double e)=>new[]{0,z0, 1-e*0.8,z0, 1-e*0.25,z0+(z1-z0)*0.15, 1,z0+(z1-z0)*0.5, 1-e*0.25,z1-(z1-z0)*0.15, 1-e*0.8,z1, 0,z1};
  // colour a to b by repeating noise; lo..hi: where the change happens
  public static Bitmap Tex(int w,int h,int[] a,int[] b,int cells,int oct,int seed,double lo=0.3,double hi=0.7,double grain=0.06){ var n=Mdl.Clouds(w,h,cells,oct,seed); var g=Mdl.Clouds(w,h,Math.Max(8,w/4),2,seed+5); var bm=new Bitmap(w,h,PixelFormat.Format32bppArgb); var o=new byte[w*h*4]; for(int i=0;i<w*h;i++){ double k=Math.Clamp((n[i]-lo)/(hi-lo),0,1),q=1+(g[i]-0.5)*2*grain; for(int c=0;c<3;c++) o[i*4+2-c]=(byte)Math.Clamp((a[c]+(b[c]-a[c])*k)*q,0,255); o[i*4+3]=255; } var d=bm.LockBits(new Rectangle(0,0,w,h),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb); Marshal.Copy(o,0,d.Scan0,o.Length); bm.UnlockBits(d); return bm; }
  static float Fr(float x){ return x-(float)Math.Floor(x); }
  // a picture of it with its textures, to look at
  public static Bitmap Shot(Mdl m,Dictionary<string,Bitmap> tex,int W,double yaw,double pitch,double size,double cz){
    var (ns,f)=m.Dump(); var zb=new float[W*W]; Array.Fill(zb,1e9f); var px=new float[W*W*3]; for(int i=0;i<W*W;i++){ float v=70+40*(i/W)/(float)W; px[i*3]=v;px[i*3+1]=v;px[i*3+2]=v+6; }
    var td=new Dictionary<string,(byte[],int,int)>(); foreach(var k in tex){ var b=k.Value; var d=b.LockBits(new Rectangle(0,0,b.Width,b.Height),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb); var a=new byte[b.Width*b.Height*4]; Marshal.Copy(d.Scan0,a,0,a.Length); b.UnlockBits(d); td[k.Key]=(a,b.Width,b.Height); }
    var rot=Matrix4x4.CreateRotationZ((float)(-yaw*Math.PI/180))*Matrix4x4.CreateRotationY((float)(pitch*Math.PI/180)); var Lg=Vector3.Normalize(new Vector3(0.6f,0.5f,0.75f)); float sc=(float)(W/size);
    for(int pass=0;pass<2;pass++) for(int t=0;t<ns.Length;t++){ bool glass=ns[t].Contains("bottle_pet")||ns[t].Equals("food_water"); if(glass!=(pass==1)) continue; if(!td.TryGetValue(ns[t],out var tx)) continue; var s=new Vector3[3]; var nn=new Vector3[3]; var uv=new Vector2[3];
      for(int k=0;k<3;k++){ int o=t*24+k*8; var p=Vector3.Transform(new Vector3(f[o],f[o+1],f[o+2]-(float)cz),rot); nn[k]=Vector3.TransformNormal(new Vector3(f[o+3],f[o+4],f[o+5]),rot); uv[k]=new Vector2(f[o+6],f[o+7]); s[k]=new Vector3(W/2+p.Y*sc,W/2-p.Z*sc,-p.X); }
      if(!glass&&nn[0].X+nn[1].X+nn[2].X<0) continue; float ar=(s[1].X-s[0].X)*(s[2].Y-s[0].Y)-(s[2].X-s[0].X)*(s[1].Y-s[0].Y); if(Math.Abs(ar)<1e-6f) continue;
      int x0=(int)Math.Max(0,Math.Min(s[0].X,Math.Min(s[1].X,s[2].X))),x1=(int)Math.Min(W-1,Math.Max(s[0].X,Math.Max(s[1].X,s[2].X))+1),y0=(int)Math.Max(0,Math.Min(s[0].Y,Math.Min(s[1].Y,s[2].Y))),y1=(int)Math.Min(W-1,Math.Max(s[0].Y,Math.Max(s[1].Y,s[2].Y))+1);
      for(int y=y0;y<=y1;y++) for(int x=x0;x<=x1;x++){ float a=((s[1].X-x)*(s[2].Y-y)-(s[2].X-x)*(s[1].Y-y))/ar,b=((s[2].X-x)*(s[0].Y-y)-(s[0].X-x)*(s[2].Y-y))/ar,c=1-a-b; if(a<-0.001||b<-0.001||c<-0.001) continue; float z=a*s[0].Z+b*s[1].Z+c*s[2].Z; int q=y*W+x; if(z>=zb[q]) continue; var N0=Vector3.Normalize(nn[0]*a+nn[1]*b+nn[2]*c); if(N0.X<0&&glass==false&&!ns[t].Contains("peel")&&!ns[t].Contains("lettuce")&&N0.X<-0.25f) { }
        var u=uv[0]*a+uv[1]*b+uv[2]*c; int tx0=(int)(Fr(u.X)*tx.Item2)%tx.Item2,ty0=(int)(Fr(u.Y)*tx.Item3)%tx.Item3; int ti=(ty0*tx.Item2+tx0)*4; float l=0.36f+0.72f*Math.Max(0,Vector3.Dot(N0,Lg)); float al=glass?0.35f:1; if(!glass) zb[q]=z; for(int h=0;h<3;h++) px[q*3+h]=px[q*3+h]*(1-al)+al*Math.Min(255,tx.Item1[ti+2-h]*l); } }
    var bm=new Bitmap(W,W,PixelFormat.Format32bppArgb); var bd=bm.LockBits(new Rectangle(0,0,W,W),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb); var ob=new byte[W*W*4]; for(int i=0;i<W*W;i++){ ob[i*4]=(byte)px[i*3+2];ob[i*4+1]=(byte)px[i*3+1];ob[i*4+2]=(byte)px[i*3];ob[i*4+3]=255; } Marshal.Copy(ob,0,bd.Scan0,ob.Length); bm.UnlockBits(bd); return bm; }
}
