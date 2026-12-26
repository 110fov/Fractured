using System;using System.Collections.Generic;using System.Linq;using System.Numerics;
// the five neck stumps, all made from the old one (its torn skin is kept, bent about)
public static class Stump {
 static float S(double x){ x=Math.Clamp(x,0,1); return (float)(x*x*(3-2*x)); }
 static float Plane(float y)=>4.26f+0.547f*(y+0.1f);
 class K { public float rough=1, tilt=0, tiltDir=0, gouge=0, gougeDir=0, flap=1, open=0, spine=0.3f, pipe=0.28f, up=0; public int seed=1; }
 static K[] kinds={ null,
  new K{rough=0.45f,flap=0.5f,open=0.1f,spine=0.22f,pipe=0.4f,seed=11},
  new K{rough=1f,flap=0.85f,open=0.55f,spine=0.5f,seed=23,up=0.15f},
  new K{rough=0.9f,flap=0.7f,open=0.35f,seed=37,tilt=0.25f,tiltDir=-1.57f},
  new K{rough=1.5f,flap=1.25f,open=0.9f,gouge=1.35f,gougeDir=0.5f,seed=41,tilt=0.35f,tiltDir=0.5f,pipe=0.45f},
  new K{rough=1.7f,flap=1.1f,open=1.25f,seed=53,up=-0.35f,spine=0.6f} };
 static float H(K k,float x,float y){ float r2=(x*x+(y+0.1f)*(y+0.1f))/7f; float edge=S((1-Math.Sqrt(r2))/0.25);
  float h=0.36f*(1-r2)+edge*k.rough*(0.2f*Mdl.N3(x*1.1f,y*1.1f,0,k.seed)+0.13f*Mdl.N3(x*2.6f,y*2.6f,3,k.seed)+0.06f*Mdl.N3(x*6,y*6,5,k.seed));
  float d=(float)Math.Sqrt((x-0.2)*(x-0.2)+(y+1.38)*(y+1.38)); h+=k.pipe*(float)Math.Exp(-Math.Pow((d-0.66)/0.17,2)); h-=1.5f*S((0.52-d)/0.2);
  float e=(float)Math.Sqrt(Math.Pow((x-0.15)/1.3,2)+Math.Pow((y-1.12)/0.72,2)); h+=k.spine*S((1-e)/0.3)*(1+0.5f*Mdl.N3(x*4,y*4,9,k.seed)); float c=(float)Math.Sqrt(Math.Pow((x-0.15)/0.3,2)+Math.Pow((y-1.02)/0.2,2)); h-=0.55f*S((1-c)/0.5);
  foreach(var v in new[]{(0.87,0.31),(-0.4,0.31)}){ double q=Math.Sqrt(Math.Pow(x-v.Item1,2)+Math.Pow(y-v.Item2,2)); h+=0.12f*(float)Math.Exp(-Math.Pow((q-0.24)/0.08,2)); h-=0.4f*S((0.17-q)/0.1); }
  h+=Shift(k,x,y); return h; }
 static float Shift(K k,float x,float y){ float u=(float)(Math.Cos(k.tiltDir)*x+Math.Sin(k.tiltDir)*y); float g=(float)(Math.Cos(k.gougeDir)*x+Math.Sin(k.gougeDir)*y); return k.up-k.tilt*u*0.5f-k.gouge*S((g-0.5)/1.9); }
 static Vector3 At(K k,float x,float y,float over=0)=>new Vector3(x,y,Plane(y)+H(k,x,y)+over);
 static double[] D(params Vector3[] p)=>p.SelectMany(v=>new double[]{v.X,v.Y,v.Z}).ToArray();
 // a shred: starts somewhere, goes out over the edge and hangs down
 static void Shred(Mdl m,Vector3 a,Vector3 dir,float len,float r,int seed,string mat="stump_meat",float droop=1){ var p=new List<Vector3>(); var rr=new List<double>(); var v=Vector3.Normalize(dir); var q=a; int n=9; for(int i=0;i<n;i++){ p.Add(q); float u=i/(n-1f); rr.Add(r*(1.25f-0.8f*u)*(1+0.55f*Mdl.N3(i*1.3f,seed,0,seed))); v=Vector3.Normalize(v+new Vector3(0.35f*Mdl.N3(i*0.7f,1,seed,3),0.35f*Mdl.N3(i*0.7f,5,seed,3),-0.62f*droop*(0.25f+u))); q+=v*len/(n-1); } m.Tube(mat,D(p.ToArray()),rr.ToArray(),8,0.5,true,0.45,seed,mat=="stump_meat"?0.42:1); }
 static void Vertebra(Mdl m,Vector3 at,float ax,float ay,float size,bool broken,int seed,float spike=1){ m.Push(); m.Move(at.X,at.Y,at.Z); m.Rot(1,0,0,ax); m.Rot(0,1,0,ay); m.Scale(size,size,size);
  m.Push(); m.Scale(1.18,0.92,1); m.Lathe("stump_bone",new double[]{0,0,0.55,0,0.66,0.06,0.6,0.2,0.54,0.34,0.6,0.5,0.66,0.62,broken?0.4:0.55,broken?0.78:0.68,0,broken?0.55:0.66},16,0,2,0,1,50); m.Pop();
  // the arch, with a wing on both sides and the spike at the back
  foreach(int s in new[]{-1,1}){ m.Tube("stump_bone",new double[]{s*0.5,0.35,0.42,s*0.78,0.62,0.4,s*0.66,0.98,0.36,0,1.22,0.32},new double[]{0.2,0.22,0.2,0.2},8,0.6,true,0.15,seed+s); if(!(broken&&s>0)) m.Tube("stump_bone",new double[]{s*0.7,0.5,0.4,s*1.12,0.6,0.44,s*1.42,0.72,0.36},new double[]{0.19,0.15,0.11},7,0.6,true,0.2,seed+5+s); }
  m.Tube("stump_bone",new double[]{0,1.15,0.32,0,1.15+0.45*spike,0.32-0.16*spike,0,1.15+0.8*spike,0.32-0.32*spike},new double[]{0.21,0.15,0.16},7,0.6,true,0.2,seed+9);
  m.Pop(); }
 public static Mdl Make(int kind,float[] sleeve){ var k=kinds[kind]; var m=new Mdl(); var rnd=new Random(k.seed);
  // the old torn skin
  var o=(float[])sleeve.Clone(); for(int i=0;i<o.Length;i+=8){ var p=new Vector3(o[i],o[i+1],o[i+2]); float s=p.Z-Plane(p.Y); float an=(float)Math.Atan2(p.Y,p.X); var rad=new Vector3((float)Math.Cos(an),(float)Math.Sin(an),0); float up=S(s/1.3f+0.25f); float near=S((s+1.6)/1.6);
    float nz=Mdl.N3((float)Math.Cos(an)*1.6f,(float)Math.Sin(an)*1.6f,k.seed,7), nz2=Mdl.N3((float)Math.Cos(an)*4f,(float)Math.Sin(an)*4f,k.seed,8);
    if(s>0) p.Z=Plane(p.Y)+s*(k.flap*(1+0.45f*nz+0.25f*nz2)); float op=Math.Max(0,k.open*(0.45f+0.9f*nz+0.4f*nz2)); p+=rad*(op*up*up*1.5f); p.Z-=op*up*up*0.75f; p+=rad*(0.12f*nz2*k.rough*near); p.Z+=Shift(k,p.X,p.Y)*near;
    o[i]=p.X;o[i+1]=p.Y;o[i+2]=p.Z; }
  // (its normals point as before, near enough)
  m.Raw("meatcapgore01",o);
  // what is inside, now with a real shape
  int R=20,A=40; var g=new Vector3[R+1,A+1]; var t=new Vector2[R+1,A+1]; for(int i=0;i<=R;i++) for(int j=0;j<=A;j++){ double an=2*Math.PI*(j%A)/A; float r=(float)Math.Pow(i/(double)R,0.85); float x=(float)Math.Cos(an)*2.5f*r,y=-0.1f+(float)Math.Sin(an)*2.72f*r; g[i,j]=At(k,x,y); if(i==R) g[i,j].Z-=0.25f; float U=(0.77f-0.0768f*x-0.5f)*2,Vv=((y+2.84f)*0.0834f+0.532f-0.5f)*2; t[i,j]=new Vector2(U,Vv); } m.Sheet("stump_cap",g,t,true);
  // the inside of the windpipe
  { int n=16; var q=new Vector3[4,n+1]; var w=new Vector2[4,n+1]; for(int i=0;i<4;i++) for(int j=0;j<=n;j++){ double an=2*Math.PI*(j%n)/n; float r=new[]{0.56f,0.6f,0.52f,0.46f}[i]; float x=0.2f+(float)Math.Cos(an)*r,y=-1.38f+(float)Math.Sin(an)*r; float z=Plane(-1.38f)+k.pipe+0.42f+Shift(k,0.2f,-1.38f)+(y+1.38f)*0.5f; z+=i==0?-0.05f:i==1?0.12f+0.1f*Mdl.N3(j%n*0.8f,k.seed,0,4)*k.rough:i==2?0.02f:-1.2f; if(i==0){ x=0.2f+(float)Math.Cos(an)*0.74f; y=-1.38f+(float)Math.Sin(an)*0.74f; z-=0.35f; } q[i,j]=new Vector3(x,y,z); w[i,j]=new Vector2(j/8f,i*0.3f); } m.Sheet("stump_pipe",q,w,true,true,true); }
  // small vessels standing out
  int nv=kind==1?3:6; for(int i=0;i<nv;i++){ double an=rnd.NextDouble()*6.28; float r=0.9f+1.1f*(float)rnd.NextDouble(); float x=(float)Math.Cos(an)*r,y=(float)Math.Sin(an)*r*1.05f-0.1f; if(Math.Pow(x-0.2,2)+Math.Pow(y+1.38,2)<0.8) continue; Shred(m,At(k,x,y,-0.1f),new Vector3(x*0.25f,y*0.25f,1),0.45f+0.5f*(float)rnd.NextDouble(),0.09f,k.seed+i,i%2==0?"stump_pipe":"stump_meat",1.6f); }
  // shreds of muscle over the edge
  int ns=new[]{0,3,8,6,13,11}[kind]; for(int i=0;i<ns;i++){ double an=i*6.283/ns+rnd.NextDouble()*0.5; float ca=(float)Math.Cos(an),sa=(float)Math.Sin(an); float len=(float)(kind==4?1.6+2.2*rnd.NextDouble():0.9+1.4*rnd.NextDouble()); Shred(m,At(k,ca*2.05f,sa*2.25f-0.1f,-0.15f),new Vector3(ca+0.7f*((float)rnd.NextDouble()-0.5f),sa+0.7f*((float)rnd.NextDouble()-0.5f),0.55f),len*0.8f,0.16f+0.16f*(float)rnd.NextDouble(),k.seed*3+i,"stump_meat",1.5f); }
  if(kind==1){ m.Push(); var a=At(k,0.15f,1.1f); m.Move(a.X,a.Y-0.1,a.Z-0.42); m.Rot(1,0,0,28.7); m.Scale(0.92,0.92,1); Flat(m); m.Pop(); }
  if(kind==2){ // the neck bones pulled out of it
   var a=At(k,0.15f,0.8f); Vertebra(m,new Vector3(a.X,a.Y,a.Z-0.4f),-16,3,1.0f,false,3,0.12f); m.Tube("stump_meat",new double[]{a.X,a.Y,a.Z+0.18,a.X-0.05,a.Y+0.02,a.Z+0.55},new double[]{0.62,0.58},12,0.5,true,0.12,4); Vertebra(m,new Vector3(a.X-0.06f,a.Y+0.05f,a.Z+0.45f),-7,-7,0.97f,false,6,0.55f); m.Tube("stump_meat",new double[]{a.X-0.1,a.Y+0.08,a.Z+0.9,a.X-0.2,a.Y+0.12,a.Z+1.32},new double[]{0.56,0.5},12,0.5,true,0.15,8); Vertebra(m,new Vector3(a.X-0.22f,a.Y+0.12f,a.Z+1.25f),10,-14,0.92f,true,9);
   // the cord hanging out, muscle still on the sides
   Shred(m,new Vector3(a.X-0.35f,a.Y+0.65f,a.Z+1.5f),new Vector3(-0.5f,0.5f,0.8f),2.2f,0.13f,77,"stump_pipe",1.8f); for(int i=0;i<6;i++){ int s=i%2*2-1; Shred(m,new Vector3(a.X+s*(0.75f+0.2f*(i/2)),a.Y+0.2f*(i/2),a.Z-0.2f),new Vector3(s*0.15f,0.05f,1),1.1f+0.35f*(i/2),0.17f,90+i,"stump_meat",0.7f); } }
  if(kind==3) Jaw(m,k);
  if(kind==4){ // strips of skin hanging down outside
   for(int i=0;i<4;i++){ double an=0.5+(i-1.5)*0.62; float ca=(float)Math.Cos(an),sa=(float)Math.Sin(an); int n=9; var q=new Vector3[n,5]; var w=new Vector2[n,5]; float L=2.2f+1.5f*(float)rnd.NextDouble(); for(int a=0;a<n;a++) for(int b=0;b<5;b++){ float u=a/(n-1f),v=b/4f-0.5f; float wd=(1.25f-0.75f*u*u)*(1+0.45f*Mdl.N3(a*1.1f,b*2f,i,k.seed)); double outw=2.35+0.8*Math.Sin(Math.Min(u*3.1,2.3)); float z=Plane(sa*2.5f)+Shift(k,ca*2.4f,sa*2.4f)*0.7f+0.35f*(float)Math.Sin(u*3.0)-L*(u*u+0.22f*u*Mdl.N3(b*1.3f,i*3,2,k.seed)*(u>0.7f?1:0)); q[a,b]=new Vector3((float)(ca*outw-sa*v*wd*1.5),(float)(sa*outw*1.05+ca*v*wd*1.5),z+0.18f*Mdl.N3(a*0.7f,b*0.7f,i*5,k.seed)); w[a,b]=new Vector2(v+0.5f,u*1.6f); } m.Sheet("stump_meat",q,w,false,false,true); } }
  if(kind==5) Skull(m,k,rnd);
  return m; }
 // the two ends of somebody torn in half at the waist. x forward, y left, z up; up: the end of the legs' half
 public static Mdl Waist(bool lower){ var m=new Mdl(); int sd=lower?61:83; var rnd=new Random(sd); float RX=4.15f,RY=6.1f; float dir=lower?1:-1;
  Func<float,float,float> H2=(x,y)=>{ float r2=x*x/(RX*RX)+y*y/(RY*RY); float edge=S((1-Math.Sqrt(r2))/0.2); return 0.9f*(1-r2)+edge*(0.75f*Mdl.N3(x*0.42f,y*0.42f,0,sd)+0.4f*Mdl.N3(x*1.1f,y*1.1f,3,sd)+0.16f*Mdl.N3(x*2.7f,y*2.7f,5,sd))+0.9f*Mdl.N3(x*0.2f+4,y*0.2f,9,sd)*(float)Math.Sqrt(r2); };
  m.Push(); m.Scale(1,1,dir);
  { int R=22,A=52; var g=new Vector3[R+1,A+1]; var t=new Vector2[R+1,A+1]; for(int i=0;i<=R;i++) for(int j=0;j<=A;j++){ double an=2*Math.PI*(j%A)/A; float r=(float)Math.Pow(i/(double)R,0.85); float x=(float)Math.Cos(an)*RX*r,y=(float)Math.Sin(an)*RY*r; g[i,j]=new Vector3(x,y,H2(x,y)-(i==R?0.7f:0)); t[i,j]=new Vector2(x*0.11f,y*0.11f); } m.Sheet("stump_meat",g,t,true); }
  // the skin, torn off all round
  { int R=8,A=52; var g=new Vector3[R+1,A+1]; var t=new Vector2[R+1,A+1]; for(int i=0;i<=R;i++) for(int j=0;j<=A;j++){ double an=2*Math.PI*(j%A)/A; float u=i/(float)R; float ca=(float)Math.Cos(an),sa=(float)Math.Sin(an); float n=Mdl.N3(ca*1.7f,sa*1.7f,1,sd),n2=Mdl.N3(ca*4.2f,sa*4.2f,2,sd); float z=-4.4f+(6.1f+1.5f*n+0.6f*n2)*u; float open=S((u-0.62)/0.38)*(1.1f+1.3f*n+0.5f*n2); if(open<-0.3f) open=-0.3f; float rad=1.05f+0.02f*n2; g[i,j]=new Vector3(ca*(RX*rad+open),sa*(RY*rad+open),z-Math.Max(open,0)*0.55f); t[i,j]=new Vector2(j/(float)A*3,0.02f+0.47f*u); } m.Sheet("meatcapgore01",g,t,true,false,true); }
  // muscle standing up at the back and the sides, in shreds
  for(int i=0;i<16;i++){ double an=i*0.3927+rnd.NextDouble()*0.3; float ca=(float)Math.Cos(an),sa=(float)Math.Sin(an); Shred(m,new Vector3(ca*RX*0.85f,sa*RY*0.88f,H2(ca*RX*0.85f,sa*RY*0.88f)-0.3f),new Vector3(ca*0.8f,sa*0.8f,0.9f),1.6f+2.2f*(float)rnd.NextDouble(),0.3f+0.25f*(float)rnd.NextDouble(),sd*3+i,"stump_meat",lower?1.5f:-0.4f); }
  m.Pop();
  // the backbone
  m.Push(); if(!lower) m.Rot(0,1,0,180); { int n=lower?2:3; float z=-0.7f; for(int i=0;i<n;i++){ float s=1.75f; float bx=lower?-1.9f:1.9f; m.Push(); m.Move(bx+0.12f*i*(lower?1:-1),0.12f*i,z); m.Rot(0,0,1,lower?90:-90); Vertebra(m,Vector3.Zero,-3+5*i,3*i,s,i==n-1,sd+i,0.35f); m.Pop(); z+=1.65f; if(i<n-1) m.Tube("stump_meat",new double[]{bx,0.1*i,z-0.45,bx+0.05,0.12*i,z+0.15},new double[]{1.02,0.95},14,0.5,true,0.1,i+3); } float bx2=lower?-1.9f:1.9f; m.Pop(); Shred(m,new Vector3(-1.7f,0.35f,dir*(z+0.2f)),new Vector3(-0.4f,0.3f,dir),3.2f,0.2f,99,"stump_pipe",1.4f); }
  // guts
  int ng=lower?5:7; for(int k=0;k<ng;k++){ double an=(k/(double)ng-0.5)*3.6+rnd.NextDouble()*0.4; float ca=(float)Math.Cos(an),sa=(float)Math.Sin(an); var p=new List<Vector3>(); var rr=new List<double>(); float r=0.4f+0.16f*(float)rnd.NextDouble();
   if(lower){ int n=22; double a0=an-1.4,len=2.6+rnd.NextDouble(); for(int i=0;i<n;i++){ float u=i/(n-1f); double a=a0+len*u+0.5*Math.Sin(u*9+k); float q=0.35f+0.33f*(float)Math.Sin(u*7+k*2)+0.12f*k/ng; float x=(float)Math.Cos(a)*RX*q+0.7f,y=(float)Math.Sin(a)*RY*q; float z=H2(x,y)+0.35f+0.3f*k*0.5f+0.3f*(float)Math.Sin(u*11+k); if(k>=ng-2&&u>0.6f){ float o=(u-0.6f)/0.4f; x=(float)Math.Cos(an)*(RX*(0.75f+0.55f*o)); y=(float)Math.Sin(an)*(RY*(0.6f+0.5f*o)); z=2.0f+1.2f*(float)Math.Sin(o*2.2f)-6.5f*o*o; } p.Add(new Vector3(x,y,z)); rr.Add(r*(1+0.14f*Mdl.N3(i*0.9f,k,1,sd))); } }
   else { int n=20; float L=5+9*(float)rnd.NextDouble(); bool loop=k%2==0; float sx=ca*RX*0.42f+0.5f,sy=sa*RY*0.42f; for(int i=0;i<n;i++){ float u=i/(n-1f); float down=loop?(float)Math.Sin(u*Math.PI)*L:u*L; float side=loop?(u-0.5f)*2.4f:0; p.Add(new Vector3(sx+0.6f*(float)Math.Sin(u*6+k)+(loop?0.3f*side:0),sy+0.6f*(float)Math.Cos(u*5+k*2)*u+side,0.6f-down)); rr.Add(r*(1+0.16f*Mdl.N3(i*0.8f,k,1,sd))*(loop||u<0.9f?1:0.75f)); } }
   m.Tube("stump_gut",D(p.ToArray()),rr.ToArray(),9,0.35,true,0.07,sd+k); }
  return m; }
 static void Flat(Mdl m){ // the bone cut straight through
  m.Push(); m.Scale(1.3,0.95,1); m.Lathe("stump_bone",new double[]{0,0,0.62,0,0.66,0.3,0.64,0.62,0.58,0.67,0.5,0.6,0.3,0.57,0,0.6},18,0,2,0,1,40); m.Pop(); foreach(int s in new[]{-1,1}) m.Tube("stump_bone",new double[]{s*0.7,0.3,0.4,s*1.15,0.45,0.42},new double[]{0.24,0.2},8,0.6,true,0.15,5+s); }
 static void Jaw(Mdl m,K k){ // the lower jaw is still there
  int n=21; Func<float,Vector3> P=u=>{ double a=(u-0.5)*2; double w=Math.Abs(a); double x=2.35*Math.Sin(Math.Min(w,1)*1.5708*0.98)*Math.Sign(a); double y=-4.25+3.9*Math.Pow(w,2.1); return new Vector3((float)x,(float)y,(float)(3.35+0.55*w*w+(w>0.86?(w-0.86)*7.5:0))); };
  // bone
  var q=new Vector3[n,11]; var t=new Vector2[n,11]; for(int i=0;i<n;i++){ float u=i/(n-1f); var c=P(u); var d=Vector3.Normalize(P(Math.Min(u+0.02f,1))-P(Math.Max(u-0.02f,0))); var o=Vector3.Normalize(new Vector3(d.Y,-d.X,0)); if(o.Y>0&&Math.Abs(u-0.5f)<0.2f) o=-o; if(Math.Sign(o.X)!=Math.Sign(c.X)&&Math.Abs(c.X)>0.4f) o=-o; float end=u<0.03f||u>0.97f?0.55f:1; for(int j=0;j<11;j++){ double a=2*Math.PI*(j%10)/10; float hh=(0.55f+0.1f*Math.Abs(u-0.5f))*end*(1+0.12f*Mdl.N3(i*0.6f,j%10*0.9f,2,k.seed)); q[i,j]=c+o*(float)(Math.Cos(a)*0.27*end)+new Vector3(0,0,(float)Math.Sin(a)*hh); t[i,j]=new Vector2(u*5,j/10f*1.4f); } } m.Closed("stump_bone",q,t);
  // teeth, some of them gone
  var gone=new HashSet<int>{3,8,9}; for(int i=0;i<14;i++){ if(gone.Contains(i)) continue; float u=0.13f+0.74f*i/13f; var c=P(u)+new Vector3(0,0,0.5f); bool back=i<4||i>9; float w=back?0.2f:0.13f,h=back?0.3f:0.38f; float lean=0.08f*Mdl.N3(i*3,1,1,k.seed); m.Tube("stump_tooth",new double[]{c.X,c.Y,c.Z-0.1,c.X,c.Y,c.Z+h*0.55,c.X+lean,c.Y+lean,c.Z+h},new double[]{w*0.85,w,w*0.6},8,0.9,true,0.08,i); }
  // gums and what is left of the skin under the chin
  var gp=new List<Vector3>(); var gr=new List<double>(); for(int i=0;i<15;i++){ float u=0.1f+0.8f*i/14f; gp.Add(P(u)+new Vector3(0,0,0.42f)); gr.Add(0.27+0.05*Mdl.N3(i,2,2,k.seed)); } m.Tube("stump_meat",D(gp.ToArray()),gr.ToArray(),8,0.6,true,0.2,6);
  int A=17,B=8; var f=new Vector3[A,B]; var ft=new Vector2[A,B]; var fl=new Vector3[A,B]; for(int i=0;i<A;i++){ float u=0.04f+0.92f*i/(A-1f); var top=P(u); double an=Math.Atan2(-0.35-Math.Abs(Math.Cos(Math.PI*i/(A-1)))*-0.9-1.2*Math.Sin(Math.PI*i/(A-1)),Math.Cos(Math.PI*(1-i/(A-1.0)))); var neck=new Vector3((float)Math.Cos(an)*2.3f,(float)Math.Sin(an)*2.5f,0); neck.Z=Plane(neck.Y)-0.9f; for(int j=0;j<B;j++){ float v=j/(B-1f); var a=top+new Vector3(0,0,0.25f-0.9f*S(v*2.2)); a+=Vector3.Normalize(new Vector3(top.X,top.Y,0))*(0.33f*(1-v)); var z=Vector3.Lerp(a,neck,S(Math.Max(0,(v-0.18)/0.82))); z+=new Vector3(0,0,-0.45f*(float)Math.Sin(v*Math.PI)*0.6f)+0.16f*new Vector3(Mdl.N3(i*0.6f,j*0.7f,0,9),Mdl.N3(i*0.6f,j*0.7f,4,9),Mdl.N3(i*0.6f,j*0.7f,8,9)); f[i,j]=z; ft[i,j]=new Vector2(i*0.25f,v*1.4f);
     var inn=Vector3.Lerp(top+new Vector3(0,0,0.2f),new Vector3(neck.X*0.55f,neck.Y*0.45f-0.2f,Plane(neck.Y*0.45f)+0.25f),v); fl[i,j]=inn+new Vector3(0,0,-0.35f*(float)Math.Sin(v*Math.PI)+0.1f*Mdl.N3(i*0.8f,j*0.8f,3,k.seed)); } } m.Sheet("stump_meat",f,ft,false,false,true); m.Sheet("stump_meat",fl,ft,false,false,true);
  // the tongue
  { int a=12,b=11; var q2=new Vector3[a,b]; var t2=new Vector2[a,b]; for(int i=0;i<a;i++){ float u=i/(a-1f); var c=new Vector3(0.1f+0.55f*u*u,-0.9f-3.0f*u,4.35f+0.75f*(float)Math.Sin(u*2.4)-0.45f*u*u); float w=0.95f*(float)Math.Pow(Math.Max(0.02,1-Math.Pow(u,4)),0.5),h=0.42f*(float)Math.Pow(Math.Max(0.02,1-Math.Pow(u,5)),0.5)*(1-0.35f*u); for(int j=0;j<b;j++){ double an=2*Math.PI*(j%(b-1))/(b-1); q2[i,j]=c+new Vector3((float)Math.Cos(an)*w,0,(float)Math.Sin(an)*h-(Math.Sin(an)>0?0.13f*(float)Math.Exp(-Math.Pow(Math.Cos(an)*4,2)):0)); t2[i,j]=new Vector2(j/(b-1f),u); } } m.Closed("stump_tongue",q2,t2); }
 }
 static void Skull(Mdl m,K k,Random rnd){ // the back of the skull, broken off
  var c=new Vector3(0,0.55f,6.6f); int A=25,B=11; var o=new Vector3[A,B]; var n=new Vector3[A,B]; var t=new Vector2[A,B]; for(int i=0;i<A;i++){ double az=Math.PI/2+(i/(A-1.0)-0.5)*2.75; double top=-0.05+0.42*Mdl.N3(i*0.55f,3,3,k.seed)+0.2*Mdl.N3(i*1.7f,3,6,k.seed)-0.5*Math.Pow(Math.Abs(i/(A-1.0)-0.5)*2,3); for(int j=0;j<B;j++){ double v=j/(B-1.0); double el=-1.12+(top+1.12)*v; var d=new Vector3((float)(Math.Cos(az)*Math.Cos(el)),(float)(Math.Sin(az)*Math.Cos(el)),(float)Math.Sin(el)); float nn=0.06f*Mdl.N3(i*0.5f,j*0.5f,1,k.seed); o[i,j]=c+new Vector3(d.X*(2.95f+nn),d.Y*(3.3f+nn),d.Z*(3.0f+nn)); n[i,j]=c+new Vector3(d.X*2.66f,d.Y*3.0f,d.Z*2.7f); t[i,j]=new Vector2(i*0.22f,(float)v*1.3f); } } m.Sheet("stump_scalp",o,t,false,false,false); m.Sheet("stump_bone",n,t,false,true,false); // (which way round is seen to by Tri)
  // the broken edge between them
  var e=new Vector3[2,A+2*B-2]; var et=new Vector2[2,A+2*B-2]; int z=0; for(int j=0;j<B;j++){ e[0,z]=o[0,j];e[1,z]=n[0,j]; et[0,z]=new Vector2(z*0.2f,0);et[1,z]=new Vector2(z*0.2f,0.12f); z++; } for(int i=1;i<A;i++){ e[0,z]=o[i,B-1];e[1,z]=n[i,B-1]; et[0,z]=new Vector2(z*0.2f,0);et[1,z]=new Vector2(z*0.2f,0.12f); z++; } for(int j=B-2;j>=0;j--){ e[0,z]=o[A-1,j];e[1,z]=n[A-1,j]; et[0,z]=new Vector2(z*0.2f,0);et[1,z]=new Vector2(z*0.2f,0.12f); z++; } m.Sheet("stump_bone",e,et,false,false,true);
  // what is left inside
  for(int i=0;i<9;i++){ double az=1.57+(rnd.NextDouble()-0.5)*2.1; double el=-0.95+0.75*rnd.NextDouble(); double r=0.68+0.12*rnd.NextDouble(); Lump(m,c+new Vector3((float)(Math.Cos(az)*Math.Cos(el)*2.7*r),(float)(Math.Sin(az)*Math.Cos(el)*3*r),(float)(Math.Sin(el)*2.75*r)),0.5f+0.35f*(float)rnd.NextDouble(),k.seed+i,i%3==0?"stump_meat":"stump_brain"); }
  // splinters
  for(int i=0;i<6;i++){ double an=rnd.NextDouble()*6.28; float x=(float)Math.Cos(an)*1.9f,y=(float)Math.Sin(an)*1.9f-0.1f; var a=At(k,x,y,-0.15f); var d=Vector3.Normalize(new Vector3(x*0.35f,y*0.35f,1)); m.Tube("stump_bone",D(a,a+d*0.45f,a+d*(0.8f+0.4f*(float)rnd.NextDouble())),new double[]{0.2,0.15,0.02},5,0.6,true,0.35,i+40,0.5); } }
 static void Lump(Mdl m,Vector3 at,float r,int seed,string mat){ int A=11,B=15; var p=new Vector3[A,B]; var t=new Vector2[A,B]; for(int i=0;i<A;i++) for(int j=0;j<B;j++){ double el=Math.PI*(i/(A-1.0)-0.5),az=2*Math.PI*(j%(B-1))/(B-1); var d=new Vector3((float)(Math.Cos(el)*Math.Cos(az)),(float)(Math.Cos(el)*Math.Sin(az)),(float)Math.Sin(el)); p[i,j]=at+d*(r*(1+0.3f*Mdl.N3(d.X*1.7f+seed,d.Y*1.7f,d.Z*1.7f,seed)+0.14f*Mdl.N3(d.X*4+seed,d.Y*4,d.Z*4,seed+1))); t[i,j]=new Vector2(j/(B-1f)*1.5f,i/(A-1f)); } m.Closed(mat,p,t); }
}