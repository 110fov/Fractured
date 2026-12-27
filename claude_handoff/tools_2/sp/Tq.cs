using System; using System.Collections.Generic; using System.Numerics;
public static class Tq {
 static void Poly(Mdl m,string mat,double[] xy,double z0,double z1,double bevEdge){ // convex outline, against the clock, extruded
  int n=xy.Length/2; var c=Vector2.Zero; for(int i=0;i<n;i++) c+=new Vector2((float)xy[i*2],(float)xy[i*2+1]); c/=n; var d=new List<double>();
  Action<double,double,double> P=(x,y,z)=>{ d.Add(x);d.Add(y);d.Add(z);d.Add(x*0.14+0.5);d.Add(y*0.14+z*0.3+0.5); };
  for(int i=0;i<n;i++){ int j=(i+1)%n; double ax=xy[i*2],ay=xy[i*2+1],bx=xy[j*2],by=xy[j*2+1];
   P(c.X,c.Y,z1);P(ax,ay,z1);P(bx,by,z1); P(c.X,c.Y,z0);P(bx,by,z0);P(ax,ay,z0);
   P(ax,ay,z0);P(bx,by,z0);P(bx,by,z1); P(ax,ay,z0);P(bx,by,z1);P(ax,ay,z1); }
  m.Tris(mat,d.ToArray()); }
 // half of a pair of bandage shears. pivot in the middle, blades along x, open in the xy plane. s: 1 / -1
 public static Mdl Shears(int s){ var m=new Mdl(); m.Push(); m.Scale(1,s,1); if(s<0) m.Scale(1,1,1);
  double z0=s>0?0.01:-0.13, z1=z0+0.12;
  Poly(m,"shears_steel",new double[]{-0.5,-0.34, 0.55,-0.2, 3.5,0.02, 3.62,0.16, 3.3,0.34, 0.6,0.52, -0.35,0.32},z0,z1,0);
  if(s<0) m.Tube("shears_steel",new double[]{3.45,0.1,z0+0.06, 3.75,0.12,z0+0.06},new double[]{0.17,0.13},8,0.3,true); // the blunt tip
  Poly(m,"shears_steel",new double[]{-1.7,-0.78, -0.4,-0.36, -0.3,0.3, -1.6,-0.36},z0,z1,0);
  // the grip
  var p=new List<double>(); var r=new List<double>(); int N=26; for(int i=0;i<=N+1;i++){ double a=2*Math.PI*i/N; double cx=-3.0,cy=-1.12; double x=Math.Cos(a)*1.42,y=Math.Sin(a)*0.78; double t=-0.18; p.Add(cx+x*Math.Cos(t)-y*Math.Sin(t)); p.Add(cy+x*Math.Sin(t)+y*Math.Cos(t)); p.Add(z0+0.06); r.Add(0.2+0.05*Math.Cos(a-0.3)); }
  m.Tube("shears_grip",p.ToArray(),r.ToArray(),9,0.4,false);
  m.Tube("shears_grip",new double[]{-1.95,-0.82,z0+0.06, -1.35,-0.55,z0+0.06, -0.85,-0.35,z0+0.06},new double[]{0.3,0.24,0.19},9,0.4,true,0,1,0.8);
  if(s>0) m.Lathe("shears_steel",new double[]{0.0,0.19, 0.2,0.19, 0.26,0.17, 0.26,0.13, 0.0,0.13},14,0,0.4,0,0.4);
  m.Pop(); return m; }
 // the rubber band, rolled up. z: along its width
 public static Mdl Roll(){ var m=new Mdl(); int N=150; double turns=6.4,r0=0.42,st=0.142,w=0.62,th=0.105;
  Func<int,double,double,Vector3> At=(i,off,z)=>{ double k=i/(double)N; double a=k*turns*2*Math.PI; double r=r0+st*k*turns+off+0.012*Math.Sin(a*2.3+k*20); if(k>0.94){ double u=(k-0.94)/0.06; r+=0.5*u*u; } double zz=z+0.03*Math.Sin(a*0.7); return new Vector3((float)(Math.Cos(a)*r),(float)(Math.Sin(a)*r),(float)zz); };
  // the section of the band: out, over the edge, in
  double[,] sec={{th/2,-w+0.05},{th/2+0.012,0},{th/2,w-0.05},{th*0.2,w},{-th/2,w-0.05},{-th/2,0},{-th/2,-w+0.05},{th*0.2,-w}};
  int S=8; var g=new Vector3[N+1,S+1]; var t=new Vector2[N+1,S+1]; double[] v={0.04,0.25,0.46,0.5,0.54,0.75,0.96,1.0,1.04}; for(int i=0;i<=N;i++) for(int j=0;j<=S;j++){ g[i,j]=At(i,sec[j%S,0],sec[j%S,1]); t[i,j]=new Vector2((float)(i/(double)N*9),(float)v[j]); }
  m.Closed("rubber_band",g,t);
  // the stud on the loose end
  var e=At(N-3,th/2,0); double ea=Math.Atan2(e.Y,e.X); m.Push(); m.Move(e.X,e.Y,0); m.Rot(0,0,1,ea*180/Math.PI); m.Rot(0,1,0,90); m.Lathe("shears_steel",new double[]{0.0,0.0,0.0,0.17,0.05,0.2,0.12,0.16,0.16,0.0},12,0,0.4,0,0.4); m.Pop();
  return m; }
 // tucked under itself, with the end that was cut: sits on the ring, x out of the limb, z along it, y round it
 public static Mdl Knot(){ var m=new Mdl(); double w=0.62;
  Action<double[],double,int> Strip=(pt,tw,seed)=>{ int n=pt.Length/3; int S=8; double th=0.1; var g=new Vector3[n,S+1]; var t=new Vector2[n,S+1]; double[,] sec={{1,-1},{1.2,0},{1,1},{0.3,1.06},{-1,1},{-1,0},{-1,-1},{0.3,-1.06}}; double[] v={0.04,0.25,0.46,0.5,0.54,0.75,0.96,1.0,1.04};
   for(int i=0;i<n;i++){ var p=new Vector3((float)pt[i*3],(float)pt[i*3+1],(float)pt[i*3+2]); int a=Math.Max(i-1,0),b=Math.Min(i+1,n-1); var d=Vector3.Normalize(new Vector3((float)(pt[b*3]-pt[a*3]),(float)(pt[b*3+1]-pt[a*3+1]),0)); var nr=new Vector3(d.Y,-d.X,0); double k=i/(double)(n-1); double ww=w*(1-tw*k*0.25);
    for(int j=0;j<=S;j++){ double o=sec[j%S,0]*th/2,z=sec[j%S,1]*ww; double cut=i==n-1?0.12*sec[j%S,1]:0; g[i,j]=p+nr*(float)o+d*(float)cut+new Vector3(0,0,(float)z); t[i,j]=new Vector2((float)(k*1.6+seed),(float)v[j]); } }
   m.Closed("rubber_band",g,t); };
  Strip(new double[]{0.02,1.5,0, 0.16,1.0,0, 0.34,0.55,0, 0.4,0.0,0.02, 0.3,-0.5,0.03, 0.12,-1.0,0.02, 0.0,-1.4,0},0,1);
  Strip(new double[]{0.1,0.9,0.1, 0.3,0.6,0.12, 0.52,0.1,0.16, 0.62,-0.5,0.2, 0.74,-1.0,0.26, 1.0,-1.5,0.3, 1.32,-1.95,0.3},0.4,2);
  return m; }
}