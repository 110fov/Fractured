using System; using System.Numerics; using System.Collections.Generic;
public static class Drop {
 const float PI=(float)Math.PI; static float Sin(float a)=>(float)Math.Sin(a); static float Cos(float a)=>(float)Math.Cos(a);
 static Vector3[] VV(params Vector3[] a)=>a;
 // the canopy: the ropes meet in 0,0,0; twelve gores that bulge between their seams, a vent at the top
 const int G=12, SUB=6, RR=14; const float R=47, H=60;
 static Vector3 Cv(float i,float j){ float a=i/(G*SUB)*2*PI, t=j/RR; float th=0.07f+t*1.47f; float g=Math.Abs(Cos(a*G/2)); float bulge=1+0.075f*(1-(float)Math.Pow(g,2.2))*(float)Math.Pow(t,0.7)-0.02f; float r=R*(float)Math.Pow(Sin(th),0.94)*bulge; float z=H+33*Cos(th)-3.6f*(1-g)*(float)Math.Pow(t,6)*-1; z-=t>0.93f?(t-0.93f)*22:0; return new Vector3(r*Cos(a),r*Sin(a),z); }
 public static Mdl Chute(){ var m=new Mdl(); int N=G*SUB; for(int side=0;side<2;side++){ var p=new Vector3[RR+1,N+1]; var t=new Vector2[RR+1,N+1]; for(int j=0;j<=RR;j++) for(int i=0;i<=N;i++){ var v=Cv(i%N,j); if(side==1) v+=new Vector3(-v.X*0.004f,-v.Y*0.004f,-0.18f); p[j,i]=v; t[j,i]=new Vector2((float)i/N*3,(float)j/RR); } m.Sheet(side==0?"chute_out":"chute_in",p,t,true,side==0); }
  // seams as tapes, the hem
  for(int g=0;g<G;g++){ var pts=new List<double>(); var rad=new List<double>(); for(int j=0;j<=RR;j+=1){ var v=Cv(g*SUB,j); pts.AddRange(new double[]{v.X*1.004,v.Y*1.004,v.Z+0.12}); rad.Add(0.26); } m.Tube("supply_rope",pts.ToArray(),rad.ToArray(),4,0.2,false);
   var e=Cv(g*SUB,RR); float an=(float)g/G*2*PI; var ring=new Vector3(1.6f*Cos(an),1.6f*Sin(an),9); m.Tube("supply_rope",new double[]{ring.X,ring.Y,ring.Z,(ring.X+e.X)*0.5,(ring.Y+e.Y)*0.5,(ring.Z+e.Z)*0.5-0.9,e.X,e.Y,e.Z},new double[]{0.15,0.13,0.15},4,0.2,false); }
  var hem=new List<double>(); var hr=new List<double>(); for(int i=0;i<=N;i++){ var v=Cv(i%N,RR); hem.AddRange(new double[]{v.X,v.Y,v.Z}); hr.Add(0.3); } m.Tube("supply_rope",hem.ToArray(),hr.ToArray(),5,0.2,false);
  // four risers from the crate to the ring of ropes
  for(int k=0;k<4;k++){ float an=PI/4+k*PI/2; m.Tube("ied_strap",new double[]{0.5*Cos(an),0.5*Sin(an),0, 1.1*Cos(an),1.1*Sin(an),5, 1.7*Cos(an),1.7*Sin(an),9.4},new double[]{0.3,0.34,0.3},4,0.4,true); }
  m.Push(); m.Move(0,0,9.2); m.Lathe("steel",new double[]{1.45,-0.35,1.95,-0.35,1.95,0.35,1.45,0.35,1.45,-0.35},14,0,1,0,1); m.Pop();
  return m; }
 // an aerofoil from one chord to the other. le: leading edge, x forward
 static void Wing(Mdl m,string mat,Vector3 a,float ca,float ta,Vector3 b,float cb,float tb,bool vert,int rows,double uv){ int S=18; var p=new Vector3[rows+1,S+1]; var t=new Vector2[rows+1,S+1]; for(int r=0;r<=rows;r++){ float u=(float)r/rows; var o=Vector3.Lerp(a,b,u); float c=ca+(cb-ca)*u, th=ta+(tb-ta)*u; if(r==rows){ th*=0.45f; c*=0.94f; } for(int s=0;s<=S;s++){ float q=(float)s/S*2*PI; float x=0.5f+0.5f*Cos(q); float y=(float)(5*0.6*(0.2969*Math.Sqrt(x)-0.126*x-0.3516*x*x+0.2843*x*x*x-0.1036*x*x*x*x))*(Sin(q)>=0?1:-1); if(s==0||s==S) y=0; var v=o+new Vector3(-x*c,0,0)+(vert?new Vector3(0,y*th,0):new Vector3(0,0,y*th)); p[r,s]=v; t[r,s]=new Vector2((float)(x*c*uv),(float)(u*(b-a).Length()*uv)); } } m.Closed(mat,p,t); }
 public static Mdl Plane(){ var m=new Mdl(); string K="plane_skin",D="plastic_dark";
  // the hull, along x
  m.Push(); m.Rot(0,1,0,90); m.Lathe(K,new double[]{0.01,-84, 1.2,-83, 3.2,-76, 6,-60, 9,-38, 10.6,-15, 11,5, 11,34, 10.4,50, 9,61, 6.4,70, 3.4,75.5, 0.01,77},22,0,3,0,6,60); m.Pop();
  // glass round the nose
  for(int i=-3;i<=3;i++){ float an=i*0.27f; m.Push(); m.Move(61.5,Sin(an)*8.6,5.4+Cos(an)*1.3); m.Rot(0,0,1,an*180/PI*0.9); m.Rot(0,1,0,38); m.Box(D,0.7,2.2,4.2,0.1); m.Pop(); }
  foreach(var s in new[]{-1f,1f}){ for(int i=0;i<7;i++){ m.Push(); m.Move(38-i*9,s*10.75,3); m.Box(D,2.6,0.8,3,0.3); m.Pop(); }
   Wing(m,K,new Vector3(26,s*9,-4),36,5.2f,new Vector3(24,s*42,-2.2f),30,4.4f,false,3,0.02); Wing(m,K,new Vector3(24,s*42,-2.2f),30,4.4f,new Vector3(11,s*122,4.6f),13,1.7f,false,7,0.02);
   // engines
   m.Push(); m.Move(0,s*37,-2.6); m.Rot(0,1,0,90); m.Lathe(K,new double[]{0.01,-16, 2,-12, 4.6,2, 5.4,16, 5.6,27, 5.2,34, 3.9,36.5, 3.6,35, 0.01,34.4},16,0,1.4,0,1.5,50); m.Lathe(D,new double[]{4.0,35.6,3.0,35.2,1.6,35.4,0.01,35.5},14,0,1,0,1); m.Lathe("steel",new double[]{1.5,35.2,1.3,38.4,0.7,40,0.01,40.4},10,0,1,0,1); m.Pop();
   m.Push(); m.Move(38.2,s*37,-2.6); for(int q=0;q<2;q++){ m.Push(); if(q==1) m.Rot(0,0,1,180); m.Tris("plane_prop",new double[]{0,-15,-15,0,1, 0,15,-15,1,1, 0,15,15,1,0, 0,-15,-15,0,1, 0,15,15,1,0, 0,-15,15,0,0}); m.Pop(); } m.Pop();
   Wing(m,K,new Vector3(-62,s*2,3),22,2.6f,new Vector3(-70,s*38,4.5f),10,1.1f,false,4,0.02); }
  Wing(m,K,new Vector3(-50,0,4),30,2.8f,new Vector3(-70,0,36),13,1.1f,true,5,0.02);
  // the open door it comes out of
  m.Push(); m.Move(-22,-10.2,-1); m.Box(D,14,1.2,11,0.4); m.Pop();
  return m; }
 public static float[] FlyBy(double len,double over,double speed,double high){ var o=Snd.Buf(len); var r=new Random(4); int S=Snd.SR; double[] f0={74,76.7}; var ph=new double[2]; double lp=0,lp2=0; for(int i=0;i<o.Length;i++){ double t=(double)i/S-over; double x=t*speed, d=Math.Sqrt(x*x+high*high); double vr=-x*speed/d; double dop=1/(1-vr/13500.0*1.6); double near=high/d; double amp=Math.Pow(near,1.15); double bright=0.35+0.65*near; double y=0; for(int e=0;e<2;e++){ ph[e]+=2*Math.PI*f0[e]*dop/S; for(int k=1;k<=16;k++){ double w=Math.Pow(k,-0.85)*Math.Exp(-k*(1-bright)*0.35)*(k%3==0?1.5:1); y+=w*Math.Sin(ph[e]*k+k*k*0.7+e); } } double n=r.NextDouble()*2-1; lp+=0.09*(n-lp); lp2+=0.02*(n-lp2); y=y*0.16+(lp*1.3+lp2*2.2)*(0.5+0.5*near); double edge=Math.Min(1,Math.Min(i/(0.7*S),(o.Length-i)/(1.6*S))); o[i]=(float)(y*amp*edge); } return o; }
}