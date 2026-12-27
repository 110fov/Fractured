using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging; using System.Runtime.InteropServices; using System.Threading.Tasks;
// a pig's head as a distance field, lit from below; open: how far the jaw is down (0..1)
public class PigHead {
 const int SKIN=1, EYE=2, TOOTH=3, TONGUE=4, SPIT=5;
 float open, ca, sa; V3 hinge=new V3(0,-.16f,-.3f);
 struct Peg { public V3 a,b; public float r0,r1; }
 Peg[] up, low, spit;
 static float Cl(float x,float a,float b){ return x<a?a:x>b?b:x; }
 static float SS(float a,float b,float x){ x=Cl((x-a)/(b-a),0,1); return x*x*(3-2*x); }
 static float SMin(float a,float b,float k){ float h=MathF.Max(k-MathF.Abs(a-b),0)/k; return MathF.Min(a,b)-h*h*k*.25f; }
 static float SMax(float a,float b,float k){ return -SMin(-a,-b,k); }
 static float Ell(V3 p,V3 r){ float k0=(p/r).Length(), k1=(p/(r*r)).Length(); return k1<1e-5f?-MathF.Min(r.X,MathF.Min(r.Y,r.Z)):k0*(k0-1)/k1; }
 static float Cap(V3 p,V3 a,V3 b,float ra,float rb){ var ba=b-a; float h=Cl(V3.Dot(p-a,ba)/ba.LengthSquared(),0,1); return (p-a-ba*h).Length()-(ra+(rb-ra)*h); }
 static float Hash(int x,int y,int z){ unchecked{ uint n=(uint)(x*374761393+y*668265263+z*1274126177); n=(n^(n>>13))*1274126177; return ((n^(n>>16))&0xffff)/65535f*2-1; } }
 static float Noise(V3 p){ int x=(int)MathF.Floor(p.X),y=(int)MathF.Floor(p.Y),z=(int)MathF.Floor(p.Z); float u=p.X-x,v=p.Y-y,w=p.Z-z; u=u*u*(3-2*u); v=v*v*(3-2*v); w=w*w*(3-2*w);
  float L(float a,float b,float t){ return a+(b-a)*t; }
  return L(L(L(Hash(x,y,z),Hash(x+1,y,z),u),L(Hash(x,y+1,z),Hash(x+1,y+1,z),u),v),L(L(Hash(x,y,z+1),Hash(x+1,y,z+1),u),L(Hash(x,y+1,z+1),Hash(x+1,y+1,z+1),u),v),w); }
 static float Fbm(V3 p){ return Noise(p)*.55f+Noise(p*2.07f+new V3(3.1f))*.28f+Noise(p*4.3f+new V3(7.7f))*.17f; }
 V3 J(V3 p){ p-=hinge; return new V3(p.X,p.Y*ca-p.Z*sa,p.Y*sa+p.Z*ca)+hinge; } // into the jaw's space
 V3 Jo(V3 p){ p-=hinge; return new V3(p.X,p.Y*ca+p.Z*sa,-p.Y*sa+p.Z*ca)+hinge; } // out of it
 public PigHead(float o){ open=o; float a=.04f+o*.72f; ca=MathF.Cos(a); sa=-MathF.Sin(a); // (jaw turns down)

  var rnd=new Random(5); Func<float,float> R=x=>(float)(rnd.NextDouble()*2-1)*x;
  var U=new System.Collections.Generic.List<Peg>(); var Lw=new System.Collections.Generic.List<Peg>();
  for(int i=0;i<11;i++){ float t=-78+i*15.6f, s=MathF.Sin(t*.01745f), c=MathF.Cos(t*.01745f); bool can=i==2||i==8; var b=new V3(.2f*s,-.235f,.16f+.36f*c); float l=can?.2f:.085f+R(.025f);
   U.Add(new Peg{a=b,b=b+new V3(s*(can?.05f:.012f)+R(.012f),-l,c*.02f+R(.014f)),r0=can?.036f:.031f+R(.005f),r1=can?.007f:.014f+R(.004f)}); }
  for(int i=0;i<10;i++){ float t=-74+i*16.4f, s=MathF.Sin(t*.01745f), c=MathF.Cos(t*.01745f); var b=new V3(.165f*s,-.325f,.12f+.33f*c); if(i==2||i==7) continue; float l=.08f+R(.025f);
   Lw.Add(new Peg{a=b,b=b+new V3(s*.01f+R(.012f),l,c*.015f+R(.012f)),r0=.028f+R(.004f),r1=.012f}); }
  foreach(int sd in new[]{-1,1}){ var b=new V3(.165f*sd,-.33f,.3f); var m=b+new V3(.075f*sd,.13f,.06f); var e=m+new V3(.03f*sd,.16f,-.02f); Lw.Add(new Peg{a=b,b=m,r0=.043f,r1=.032f}); Lw.Add(new Peg{a=m,b=e,r0=.032f,r1=.006f}); }
  up=U.ToArray(); low=Lw.ToArray();
  var S=new System.Collections.Generic.List<Peg>();
  if(o>.2f) foreach(int i in new[]{1,3,4,6,9}){ var p1=up[i].b; var q=low[(i*7)%8].b; q.X=p1.X*.8f; var p2=Jo(q); if(i==4||i==9) p2=V3.Lerp(p1,p2,.45f); var mid=V3.Lerp(p1,p2,.5f); S.Add(new Peg{a=p1,b=mid,r0=.011f,r1=.0035f}); S.Add(new Peg{a=mid,b=p2,r0=.0035f,r1=i==4||i==9?.012f:.009f}); }
  spit=S.ToArray();
 }

 [ThreadStatic] static float inside; [ThreadStatic] static float noseD;
 float Map(V3 p0,out int id,bool fine){
  id=SKIN; float bl=p0.Length(); if(bl>2.1f) return bl-1.85f;
  var p=p0; float wob=Noise(p*1.9f+new V3(11)); p.X+=wob*.022f; p.Y+=Noise(p*2.1f)*.018f;
  var q=new V3(MathF.Abs(p.X),p.Y,p.Z);
  float h=Ell(p-new V3(0,.17f,-.4f),new V3(.58f,.56f,.68f));
  h=SMin(h,Ell(q-new V3(.41f,-.17f,-.3f),new V3(.32f,.4f,.44f)),.25f);
  float ps=p.Z-.05f; var sp=new V3(p.X*.9f,p.Y-.10f*SS(.1f,.7f,p.Z)*.6f,p.Z);
  h=SMin(h,Cap(sp,new V3(0,.0f,-.05f),new V3(0,-.06f,.5f),.36f,.2f),.2f);
  h=SMin(h,Cap(q,new V3(.08f,.3f,.27f),new V3(.5f,.56f,.0f),.105f,.09f),.1f);
  h=SMin(h,Cap(q,new V3(.2f,.1f,.28f),new V3(.5f,.15f,-.04f),.075f,.09f),.12f);
  h=SMax(h,-((q-new V3(.285f,.285f,.29f)).Length()-.15f),.08f);
  // the disc of the nose
  var n=p-new V3(0,-.03f,.56f); n.Z-=n.Y*.22f; float rr=MathF.Sqrt(n.X*n.X/1.42f+n.Y*n.Y/.86f); float d1=rr-.175f, d2=MathF.Abs(n.Z)-.035f; float nose=MathF.Min(MathF.Max(d1,d2),0)+MathF.Sqrt(MathF.Max(d1,0)*MathF.Max(d1,0)+MathF.Max(d2,0)*MathF.Max(d2,0))-.05f;
  noseD=nose-h; h=SMin(h,nose,.06f);
  var ns=new V3(MathF.Abs(n.X)-.09f,n.Y+.005f,n.Z-.1f); float c1=.9f,s1=.42f; ns=new V3(ns.X*c1+ns.Y*s1,-ns.X*s1+ns.Y*c1,ns.Z); h=SMax(h,-Ell(ns,new V3(.042f,.074f,.17f)),.035f);
  // folds: across the snout, between the brows, round the eyes
  float up0=SS(-.25f,.15f,p.Y);
  float w=SS(.12f,.24f,p.Z)*(1-SS(.44f,.5f,p.Z))*up0; h+=w*.0125f*MathF.Sin(p.Z*52+2.2f*MathF.Sin(q.X*6)+wob*3);
  float w2=(1-SS(.05f,.24f,q.X))*SS(.22f,.32f,p.Y)*(1-SS(.55f,.75f,p.Y))*SS(-.1f,.1f,p.Z); h+=w2*.017f*MathF.Sin(q.X*62+p.Y*9+wob*3);
  float er=(q-new V3(.285f,.265f,.2f)).Length(); float w3=SS(.12f,.15f,er)*(1-SS(.2f,.34f,er)); h+=w3*.009f*MathF.Sin(er*120+wob*4+q.X*5);
  // the mouth
  float cav=Ell(p-new V3(0,-.27f,.14f),new V3(.2f,.115f,.5f)); h=SMax(h,-cav,.03f);
  var pj=J(p); var jq=new V3(MathF.Abs(pj.X),pj.Y,pj.Z);
  float jaw=Cap(new V3(pj.X*.86f,pj.Y,pj.Z),new V3(0,-.37f,-.25f),new V3(0,-.415f,.4f),.25f,.15f);
  float cav2=Ell(pj-new V3(0,-.27f,.1f),new V3(.165f,.095f,.42f)); jaw=SMax(jaw,-cav2,.03f);
  float b=SMin(h,jaw,.05f);
  var lc=Jo(new V3(.205f,-.33f,-.06f)); b=SMin(b,Cap(q,new V3(.24f,-.23f,-.05f),lc,.075f,.075f),.09f);
  float th=Ell(p-new V3(0,-.34f,-.2f),new V3(.17f,.13f+.12f*open,.24f)); b=SMax(b,-th,.03f);
  inside=MathF.Min(MathF.Min(cav,cav2),th);
  // ears
  var e=q-new V3(.4f,.56f,-.42f); float cr=.80f,sr=.60f; e=new V3(e.X*cr-e.Y*sr,e.X*sr+e.Y*cr,e.Z); e.Z-=.85f*e.Y*MathF.Abs(e.Y)*.8f; e.Y+=0; float wd=.2f*(1-.55f*Cl(e.Y/.75f,0,1));
  float ear=Ell(e-new V3(0,.32f,0),new V3(wd+.05f,.42f,.085f)); ear=SMax(ear,-Ell(e-new V3(0,.28f,.1f),new V3(wd-.01f,.34f,.085f)),.04f); b=SMin(b,ear*.8f,.07f);
  if(b<.2f){ b-=.016f*Fbm(p*6.5f); if(fine) b-=.0035f*Noise(p*31)+.0022f*Noise(p*67); }
  // lids, half shut and slanting in
  var ld=q-new V3(.285f,.282f,.2f); float lr=ld.Length(); float sl=ld.Y*.94f-ld.X*.34f+wob*.02f; float lid=SMax(lr-.128f,-SMin(MathF.Abs(sl+.012f)-.047f,99,.001f),.018f); lid=MathF.Max(lid,-(lr-.101f)); b=SMin(b,lid,.022f);
  float d=b*.82f;
  float ey=(q-new V3(.285f,.282f,.2f)).Length()-.106f; if(ey<d){ d=ey; id=EYE; }
  if(q.X<.42f&&p.Y<.05f&&p.Z>-.35f){
   float t=9; foreach(var g in up){ float x=Cap(p,g.a,g.b,g.r0,g.r1); if(x<t) t=x; } foreach(var g in low){ float x=Cap(pj,g.a,g.b,g.r0,g.r1); if(x<t) t=x; }
   t-=.002f*Noise(p*40); if(t<d){ d=t; id=TOOTH; }
   var tp=pj-new V3(0,-.3f+.03f*MathF.Sin((pj.Z+.1f)*7),.1f); float to=Ell(tp,new V3(.118f,.045f,.34f)); to+=.012f*(1-SS(0,.03f,MathF.Abs(tp.X)))-.003f*Noise(p*45); if(to<d){ d=to; id=TONGUE; }
   foreach(var g in spit){ float x=Cap(p,g.a,g.b,g.r0,g.r1); if(x<d){ d=x; id=SPIT; } }
  }
  return d; }
 V3 Nrm(V3 p,float e){ int i; float a=Map(p+new V3(e,-e,-e),out i,true),b=Map(p+new V3(-e,-e,e),out i,true),c=Map(p+new V3(-e,e,-e),out i,true),d=Map(p+new V3(e,e,e),out i,true); return V3.Normalize(new V3(a-b-c+d,-a-b+c+d,-a+b-c+d)); }
 float Shadow(V3 o,V3 d,float far){ float r=1,t=.03f; int i; for(int k=0;k<26&&t<far;k++){ float h=Map(o+d*t,out i,false); if(h<.001f) return 0; r=MathF.Min(r,h*9/t); t+=Cl(h,.02f,.16f); } return r; }
 float AO(V3 p,V3 n){ float o=0,s=1; int i; for(int k=1;k<=5;k++){ float h=.028f*k*k*.45f+.012f; o+=(h-Map(p+n*h,out i,false))*s; s*=.72f; } return Cl(1-o*3.1f,0,1); }
 static float Spec(V3 n,V3 l,V3 v,float pw){ var h=V3.Normalize(l+v); return MathF.Pow(MathF.Max(V3.Dot(n,h),0),pw)*(pw+8)/60f; }
 V3 Shade(V3 p,V3 v,int id){
  int ii; Map(p,out ii,true); float ins=inside, nd=noseD; var n=Nrm(p,id==SKIN?.0022f:.0015f); float ao=AO(p,n);
  V3 alb; float gl,pw; float bl=Fbm(p*3.1f+new V3(20)), fi=Fbm(p*12); bool mouth=false; float blood=0;
  if(id==SKIN){
   alb=new V3(.52f,.33f,.275f)*(1+.5f*bl+.38f*fi);
   alb=V3.Lerp(alb,new V3(.24f,.13f,.10f),SS(-.02f,.42f,Fbm(p*2.6f+new V3(4)))*.85f); // dirt
   float er=(new V3(MathF.Abs(p.X),p.Y,p.Z)-new V3(.285f,.265f,.2f)).Length(); alb=V3.Lerp(alb,new V3(.33f,.07f,.06f),(1-SS(.1f,.24f,er))*.8f);
   alb=V3.Lerp(alb,new V3(.60f,.27f,.25f),SS(.02f,-.02f,nd)*.7f);
   gl=.2f+.45f*SS(-.1f,.35f,Fbm(p*5+new V3(33)))+.35f*SS(.02f,-.02f,nd); pw=34;
   mouth=ins<.02f; float near=1-SS(.0f,.16f,ins);
   blood=Cl(near*1.5f-.35f+.9f*Fbm(p*7+new V3(9)),0,1)*(p.Y<.02f?1:0); float drip=SS(.1f,.32f,Noise(new V3(p.X*19,p.Y*2.2f,p.Z*9))+.12f)*SS(-.05f,-.32f,p.Y)*SS(-.3f,.1f,p.Z)*.9f; blood=MathF.Max(blood,drip);
   if(mouth){ alb=new V3(.36f,.05f,.045f)*(1+.4f*fi); gl=.7f; pw=50; blood*=.5f; }
   alb=V3.Lerp(alb,new V3(.20f,.008f,.006f),blood*.92f); gl+=blood*.75f; pw+=blood*60; }
  else if(id==EYE){ var c=new V3(p.X>0?.285f:-.285f,.282f,.2f); var d=V3.Normalize(p-c); var look=V3.Normalize(new V3(-MathF.Sign(p.X)*.12f,-.04f,1)); float a=MathF.Acos(Cl(V3.Dot(d,look),-1,1));
   alb=V3.Lerp(new V3(.62f,.33f,.24f)*(1-.6f*SS(.1f,.4f,MathF.Abs(Noise(d*16)))),new V3(.5f,.07f,.01f),1-SS(.42f,.54f,a)); alb*=.25f+.75f*SS(.2f,.26f,a); if(a<.2f) alb=new V3(.004f); gl=2.6f; pw=420; }
  else if(id==TOOTH){ float root=1-SS(.0f,.1f,MathF.Abs(MathF.Min(ins,.2f))); alb=V3.Lerp(new V3(.72f,.62f,.40f),new V3(.33f,.17f,.06f),Cl(.45f+.9f*Fbm(p*15),0,1)*.8f); alb=V3.Lerp(alb,new V3(.24f,.01f,.008f),Cl(.2f+1.5f*Fbm(p*9+new V3(3)),0,1)*.75f); gl=.9f; pw=90; }
  else if(id==TONGUE){ alb=new V3(.45f,.1f,.1f)*(1+.5f*fi); gl=.9f; pw=60; }
  else { alb=new V3(.5f,.4f,.37f); gl=2.5f; pw=120; }
  V3 col=V3.Zero;
  var L=new[]{ V3.Normalize(new V3(-.45f,-.62f,.95f)), V3.Normalize(new V3(.5f,.95f,.62f)), V3.Normalize(new V3(-1f,.35f,-.62f)), V3.Normalize(new V3(1f,.25f,-.55f)) };
  var C=new[]{ new V3(1.55f,1.38f,1.12f)*1.5f, new V3(.42f,.52f,.62f)*.75f, new V3(2.6f,.32f,.2f)*1.5f, new V3(.45f,.8f,1.5f)*1.2f };
  for(int k=0;k<4;k++){ float nl=V3.Dot(n,L[k]); float sh=k<2?Shadow(p+n*.012f,L[k],1.6f):Shadow(p+n*.012f,L[k],.8f);
   float wrap=.28f; float df=MathF.Max((nl+wrap)/(1+wrap),0), ds=MathF.Max(nl,0);
   var sss=new V3(df*1.0f,df*.42f+ds*.58f,df*.34f+ds*.66f); if(id!=SKIN&&id!=TONGUE) sss=new V3(ds);
   var soft=new V3(MathF.Pow(sh,.72f),sh,sh);
   col+=alb*C[k]*sss*soft*.95f; col+=C[k]*(Spec(n,L[k],v,pw)*gl*.34f*sh*(nl>0?1:0)); }
  float fr=MathF.Pow(1-MathF.Max(V3.Dot(n,v),0),3.2f);
  col+=alb*new V3(.055f,.045f,.05f); col*=.25f+.75f*ao; col+=new V3(.5f,.16f,.12f)*fr*.16f*ao*(id==SKIN?1:.4f);
  if(id==SKIN){ // light through the ears
   if(p.Y>.55f) col+=new V3(.55f,.09f,.05f)*.25f*MathF.Max(-n.Z+.6f,0)*ao; }
  if(id==SKIN&&mouth||id==TONGUE||id==TOOTH||id==SPIT){ float deep=SS(-.35f,.38f,p.Z); col*=.12f+.88f*deep; }
  return col; }
 public Bitmap Render(int size,int aa,float yaw,float pitch,float roll,int hairs){
  int S=size*aa; var buf=new V4[S*S]; var pos=new V3[S*S]; var nor=new V3[S*S]; var ids=new byte[S*S];
  float cy=MathF.Cos(yaw),sy=MathF.Sin(yaw),cp=MathF.Cos(pitch),spp=MathF.Sin(pitch),cz=MathF.Cos(roll),sz=MathF.Sin(roll);
  Func<V3,V3> Rt=a=>{ a=new V3(a.X*cz-a.Y*sz,a.X*sz+a.Y*cz,a.Z); a=new V3(a.X,a.Y*cp-a.Z*spp,a.Y*spp+a.Z*cp); return new V3(a.X*cy+a.Z*sy,a.Y,-a.X*sy+a.Z*cy); };
  var ro=Rt(new V3(0,.02f,2.75f)); float fov=.43f;
  Parallel.For(0,S,y=>{ for(int x=0;x<S;x++){ float u=((x+.5f)/S*2-1)*fov, v=-((y+.5f)/S*2-1)*fov; var rd=V3.Normalize(Rt(new V3(u,v,-1)));
    float t=.7f; int id=0; bool hit=false; for(int k=0;k<120;k++){ float d=Map(ro+rd*t,out id,false); if(d<.0012f){ hit=true; break; } t+=d*.92f; if(t>5) break; }
    if(!hit) continue; var p=ro+rd*t; var c=Shade(p,-rd,id); int i=y*S+x; buf[i]=new V4{X=c.X,Y=c.Y,Z=c.Z,W=1}; pos[i]=p; ids[i]=(byte)id; if((x%aa)==0&&(y%aa)==0&&id==SKIN) nor[i]=Nrm(p,.006f); } });
  var bmp=new Bitmap(size,size,PixelFormat.Format32bppArgb); var bd=bmp.LockBits(new Rectangle(0,0,size,size),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb); var o=new byte[size*size*4];
  for(int y=0;y<size;y++) for(int x=0;x<size;x++){ V4 s=default(V4); for(int j=0;j<aa;j++) for(int i=0;i<aa;i++){ var q=buf[(y*aa+j)*S+x*aa+i]; q.X=MathF.Min(q.X,3); q.Y=MathF.Min(q.Y,3); q.Z=MathF.Min(q.Z,3); s+=q; } s/=aa*aa; float A=s.W; if(A<=0) continue; var c=new V3(s.X,s.Y,s.Z)/A;
   Func<float,float> T=z=>{ z*=.5f; z=(z*(2.51f*z+.03f))/(z*(2.43f*z+.59f)+.14f); return MathF.Pow(Cl(z,0,1),1/2.2f); };
   int k=(y*size+x)*4; o[k]=(byte)(T(c.Z)*255); o[k+1]=(byte)(T(c.Y)*255); o[k+2]=(byte)(T(c.X)*255); o[k+3]=(byte)(A*255); }
  Marshal.Copy(o,0,bd.Scan0,o.Length); bmp.UnlockBits(bd);
  // bristles
  if(hairs>0){ var g=Graphics.FromImage(bmp); g.SmoothingMode=SmoothingMode.AntiAlias; var rnd=new Random(3);
   Func<V3,PointF> Pj=w=>{ var d=w-ro; // back into the camera
     var ax=Rt(new V3(1,0,0)); var ay=Rt(new V3(0,1,0)); var az=Rt(new V3(0,0,1)); float zz=-V3.Dot(d,az); return new PointF((V3.Dot(d,ax)/zz/fov+1)*.5f*size,(1-V3.Dot(d,ay)/zz/fov)*.5f*size); };
   for(int k=0;k<hairs;k++){ int x=rnd.Next(size)*aa,y=rnd.Next(size)*aa; int i=y*S+x; if(ids[i]!=SKIN||nor[i]==V3.Zero) continue; var p=pos[i]; var n=nor[i]; if(p.Z>.6f||p.Y<-.12f&&p.Z>.05f&&MathF.Abs(p.X)<.28f&&rnd.NextDouble()<.8) continue; var er=(new V3(MathF.Abs(p.X),p.Y,p.Z)-new V3(.285f,.265f,.2f)).Length(); if(er<.13f) continue;
     float l=.035f+.05f*(float)rnd.NextDouble(); if(p.Y>.45f) l*=1.5f; var dir=V3.Normalize(n*.55f+new V3(p.X*.7f,.15f+p.Y*.5f,-.75f)+new V3((float)rnd.NextDouble()-.5f,(float)rnd.NextDouble()-.5f,0)*.5f); var a=Pj(p); var b=Pj(p+dir*l*.55f); var c=Pj(p+dir*l-new V3(0,l*.25f,0));
     var q=buf[i]; float lum=MathF.Min((q.X+q.Y+q.Z)/3,1.2f); int v=(int)Cl(60+lum*330,40,255); var col=Color.FromArgb((int)(40+70*rnd.NextDouble()),v,(int)(v*.86f),(int)(v*.74f)); if(rnd.NextDouble()<.35) col=Color.FromArgb(90,20,10,8);
     using(var pen=new Pen(col,size/768f*(.7f+.6f*(float)rnd.NextDouble()))) g.DrawCurve(pen,new[]{a,b,c}); } g.Dispose(); }
  return bmp; }
}

public struct V3 { public float X,Y,Z; public V3(float x,float y,float z){X=x;Y=y;Z=z;} public V3(float a){X=Y=Z=a;} public static readonly V3 Zero=new V3(0);
 public static V3 operator+(V3 a,V3 b){ return new V3(a.X+b.X,a.Y+b.Y,a.Z+b.Z);} public static V3 operator-(V3 a,V3 b){ return new V3(a.X-b.X,a.Y-b.Y,a.Z-b.Z);} public static V3 operator-(V3 a){ return new V3(-a.X,-a.Y,-a.Z);} 
 public static V3 operator*(V3 a,V3 b){ return new V3(a.X*b.X,a.Y*b.Y,a.Z*b.Z);} public static V3 operator*(V3 a,float s){ return new V3(a.X*s,a.Y*s,a.Z*s);} public static V3 operator/(V3 a,V3 b){ return new V3(a.X/b.X,a.Y/b.Y,a.Z/b.Z);} public static V3 operator/(V3 a,float s){ return a*(1/s);} 
 public static bool operator==(V3 a,V3 b){ return a.X==b.X&&a.Y==b.Y&&a.Z==b.Z;} public static bool operator!=(V3 a,V3 b){ return !(a==b);} public override bool Equals(object o){ return o is V3&&this==(V3)o;} public override int GetHashCode(){ return X.GetHashCode();}
 public float Length(){ return MathF.Sqrt(X*X+Y*Y+Z*Z);} public float LengthSquared(){ return X*X+Y*Y+Z*Z;} public static float Dot(V3 a,V3 b){ return a.X*b.X+a.Y*b.Y+a.Z*b.Z;} public static V3 Normalize(V3 a){ return a*(1/MathF.Max(a.Length(),1e-9f));} public static V3 Lerp(V3 a,V3 b,float t){ return a+(b-a)*t;} }
public struct V4 { public float X,Y,Z,W; public static V4 operator+(V4 a,V4 b){ return new V4{X=a.X+b.X,Y=a.Y+b.Y,Z=a.Z+b.Z,W=a.W+b.W};} public static V4 operator/(V4 a,float s){ return new V4{X=a.X/s,Y=a.Y/s,Z=a.Z/s,W=a.W/s};} }