using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Gash {
	static uint H(int x,int y,int s){ unchecked{ uint h=(uint)(x*374761393+y*668265263+s*2147483647); h=(h^(h>>13))*1274126177; return h^(h>>16);} }
	static double R(int x,int y,int s){ return (H(x,y,s)&0xffffff)/16777216.0; }
	static double S(double t){ return t*t*(3-2*t); }
	static double N(double x,double y,int s){ int xi=(int)Math.Floor(x), yi=(int)Math.Floor(y); double fx=S(x-xi), fy=S(y-yi);
		double a=R(xi,yi,s),b=R(xi+1,yi,s),c=R(xi,yi+1,s),d=R(xi+1,yi+1,s); return (a+(b-a)*fx)*(1-fy)+(c+(d-c)*fx)*fy; }
	static double F(double x,double y,int s){ return 0.53*N(x,y,s)+0.29*N(x*2.03,y*2.03,s+1)+0.18*N(x*4.1,y*4.1,s+2); }
	static double Sm(double a,double b,double v){ double t=(v-a)/(b-a); if(t<0)t=0; if(t>1)t=1; return t*t*(3-2*t); }
	static double C(double v){ return v<0?0:v>1?1:v; }
	class P { public double r,g,b,a; public void Over(double R_,double G_,double B_,double A_){ if(A_<=0)return; if(A_>1)A_=1; double na=A_+a*(1-A_); if(na<=0)return; r=(R_*A_+r*a*(1-A_))/na; g=(G_*A_+g*a*(1-A_))/na; b=(B_*A_+b*a*(1-A_))/na; a=na; } }
	// kind 0 skin, 1 cloth. returns colour and gloss
	public static Bitmap[] Make(int W,int Ht,int seed,int kind){
		var col=new Bitmap(W,Ht,PixelFormat.Format32bppArgb); var glo=new Bitmap(W,Ht,PixelFormat.Format32bppArgb);
		var cd=new byte[W*Ht*4]; var gd=new byte[W*Ht*4];
		var rnd=new Random(seed*77+5); bool cloth=kind==1;
		double s0=0.05+0.02*rnd.NextDouble(), s1=0.80+0.05*rnd.NextDouble(), W0=cloth?0.27:0.31, bow=(rnd.NextDouble()-0.5)*0.5, tilt=(rnd.NextDouble()-0.5)*0.16;
		int nb=cloth?9:4+rnd.Next(3); var bx=new double[nb]; var bs=new double[nb]; var bw=new double[nb];
		for(int i=0;i<nb;i++){ double q=rnd.NextDouble(); q=(i%2==0)?0.06+0.3*q:0.62+0.32*q; if(cloth)q=0.05+0.9*rnd.NextDouble(); bx[i]=s0+(s1-s0)*q; bs[i]=(rnd.NextDouble()-0.5)*0.9; bw[i]=cloth?0.010+0.012*rnd.NextDouble():0.016+0.03*rnd.NextDouble(); }
		int nn=2+rnd.Next(2); var nx=new double[nn]; var ny=new double[nn]; var nl=new double[nn]; var nw=new double[nn]; var nt=new double[nn];
		for(int i=0;i<nn;i++){ nx[i]=0.15+0.55*rnd.NextDouble(); ny[i]=(i%2==0?1:-1)*(0.44+0.16*rnd.NextDouble()); nl[i]=0.10+0.17*rnd.NextDouble(); nw[i]=0.035+0.035*rnd.NextDouble(); nt[i]=(rnd.NextDouble()-0.5)*0.5; }
		int nv=5+rnd.Next(4); var vx=new double[nv]; var vs=new double[nv]; var vh=new double[nv]; var vw=new double[nv]; for(int i=0;i<nv;i++){ vx[i]=s0+(s1-s0)*(0.08+0.84*rnd.NextDouble()); vs[i]=rnd.Next(2)==0?-1:1; vh[i]=0.05+0.13*rnd.NextDouble(); vw[i]=0.006+0.010*rnd.NextDouble(); }
		var bt=new double[nb]; for(int i=0;i<nb;i++) bt[i]=rnd.Next(3)==0?1:(rnd.NextDouble()*1.6-0.8);
		for(int px=0;px<W;px++){ double x=(px+0.5)/W, X=x*8;
			double p=(x-s0)/(s1-s0); double taper=(p<=0||p>=1)?0:Math.Pow(Math.Sin(Math.PI*Math.Pow(p,0.72)),0.62);
			double cen=bow*((x-0.5)*(x-0.5)*4-0.4)*0.35+tilt*(x-0.5)*2+0.10*(N(X*0.55,3.3,seed)-0.5)+0.035*(N(X*1.9,9.1,seed)-0.5);
			double jf=cloth?16:7;
			double wu=W0*taper*(0.62+0.7*N(X*0.9,1.7,seed+11))+(cloth?0.05:0.045)*Math.Sqrt(taper)*(N(X*jf,2.2,seed+12)-0.35)+0.03*taper*(N(X*2.7,4.4,seed+13)-0.5);
			double wl=W0*taper*(0.62+0.7*N(X*0.9,5.7,seed+21))+(cloth?0.05:0.045)*Math.Sqrt(taper)*(N(X*jf,6.2,seed+22)-0.35)+0.03*taper*(N(X*2.7,8.4,seed+23)-0.5);
			for(int i=0;i<nv;i++){ double q=(x-vx[i])/vw[i]; q=q>0?q*0.45:q; double z=1-Math.Abs(q); if(z>0){ z=Math.Pow(z,1.5)*vh[i]*Math.Min(1,taper*1.4); if(vs[i]<0)wu+=z; else wl+=z; } }
			if(taper<=0){wu=0;wl=0;} wu=Math.Max(wu,0); wl=Math.Max(wl,0);
			double q2=(x-s1)/(0.955-s1); // the tail where the edge ran out
			for(int py=0;py<Ht;py++){ double y=(py+0.5)/Ht*2-1; double dy=y-cen; double w=dy<0?wu:wl; double o=Math.Abs(dy)-w; var c=new P(); double gl=0, fr=0;
				double win=Sm(0,0.05,x)*Sm(1,0.93,x)*Sm(1.0,0.80,Math.Abs(y));
				double ends=Sm(s0-0.045,s0+0.06,x)*Sm(0.985,s1-0.05,x);
				// around it: reddened skin, a thin smear in blotches
				double n1=F(X*1.7,y*3.4,seed+31), n2=F(X*5,y*8,seed+41);
				if(!cloth){ c.Over(168,52,44,0.34*Math.Exp(-Math.Max(o,0)*5.5)*win*ends);
					double sm=Sm(0.50,0.68,n1+0.18*Math.Exp(-Math.Max(o,0)*4))*Math.Exp(-Math.Max(o,0)*2.6)*0.72;
					c.Over(118+22*n2,10+8*n2,11,sm*win*ends); gl+=0.10*sm*win*ends*Sm(0.55,0.75,n2); }
				else { double sm=Sm(0.42,0.62,n1+0.25*Math.Exp(-Math.Max(o,0)*5))*Math.Exp(-Math.Max(o,0)*3.4)*0.8; c.Over(72+20*n2,5,7,sm*win*ends); }
				// shallow slices beside it
				for(int i=0;i<nn;i++){ double t=(x-nx[i])/nl[i]; if(t<=0||t>=1)continue; double yc=cen+ny[i]+nt[i]*(t-0.5)*0.4+0.02*(N(X*3,i*7.7,seed+51)-0.5); double ww=nw[i]*Math.Pow(Math.Sin(Math.PI*Math.Pow(t,0.7)),0.8)*(0.7+0.6*N(X*6,i*3.1,seed+52)); double od=Math.Abs(y-yc)-ww; double te=Sm(0,0.10,t)*Sm(1,0.86,t);
					c.Over(140,26,22,te*0.75*Math.Exp(-Math.Max(od,0)*26)); c.Over(70,4,7,te*0.95*Sm(0.012,-0.012,od)); if(y>yc) c.Over(cloth?120:176,cloth?24:58,cloth?22:48,te*0.5*Sm(0.0,-0.012,od)*Sm(0.3,0.9,(y-yc)/Math.Max(ww,0.001))); }
				if(cloth&&w>0.03&&o<0.02){ double el=(-o); double tl=0.17*N(X*30,dy<0?2.5:7.5,seed+110)*N(X*7,dy<0?1.5:6.5,seed+111)*2; fr=Sm(tl,tl*0.5,el)*Sm(0.62,0.80,N(X*78+dy*40,dy<0?3.5:9.5,seed+112)); }
				// the tail
				if(q2>-0.06&&q2<1){ double tw=0.030*(1-Math.Max(q2,0))*(0.6+0.9*N(X*5,0.5,seed+61)); double od=Math.Abs(dy)-tw; double br=Sm(0.28,0.42,N(X*3.3,1.5,seed+62)+0.35*(1-Math.Max(q2,0))); c.Over(132,24,20,0.7*br*Math.Exp(-Math.Max(od,0)*24)); c.Over(78,5,8,0.95*br*Sm(0.012,-0.01,od)); }
				if(w>0.004){
					// the edge
					double lipW=cloth?0.05:0.035; double e=Math.Exp(-Math.Max(o,0)/lipW); c.Over(cloth?44:104,cloth?6:16,cloth?8:15,0.92*e*(o>0?1:1));
					double ins=Sm(0.012,-0.012,o);
					if(ins>0){ double d=C(Math.Abs(dy)/w), sd=dy<0?-d:d; double wide=Sm(0.05,0.2,w);
						double cl=N(X*1.6,dy*9,seed+75); double fib=N(X*2.2+dy*7,(dy*30)+1.5*N(X*1.3,dy*4,seed+70),seed+71)*0.6+N(X*5+dy*9,dy*64,seed+72)*0.4;
						fib=C((fib-0.5)*1.7+0.5)*(0.6+0.8*cl); double r=70+112*fib, gg=4+40*fib*fib, b=7+32*fib*fib;
						double dc=1-C(Math.Abs(sd-0.10-0.18*(N(X*1.1,7.7,seed+73)-0.5))/0.62); double dark=1-0.82*Sm(0.05,0.85,dc)*(0.55+0.45*wide); r*=dark; gg*=dark*dark; b*=dark;
						double wall=dy<0?0.70:1.10; r*=wall; gg*=wall; b*=wall;
						if(!cloth){ // fat, in lumps under the skin
							double lump=N(X*7,dy*26,seed+80); double fm=Sm(0.60,0.74,d+0.12*(lump-0.5))*Sm(0.95,0.86,d)*wide*Sm(0.32,0.52,F(X*2.3,dy*3,seed+81)); double fl=(dy<0?0.72:1.0)*(0.7+0.5*lump); r+=(188*fl-r)*fm*0.82; gg+=(112*fl-gg)*fm*0.82; b+=(62*fl-b)*fm*0.82;
							// the cut skin itself, a thin pale line, bloody in places
							double dm=Sm(0.86,0.93,d)*Sm(0.30,0.55,N(X*3.1,dy>0?1.5:8.5,seed+82)+0.12); double dl=dy<0?0.66:1.0; r+=(196*dl-r)*dm*0.75; gg+=(96*dl-gg)*dm*0.75; b+=(82*dl-b)*dm*0.75; }
						else { double sh=Sm(-0.2,-1,sd); r*=1-0.65*sh; gg*=1-0.65*sh; b*=1-0.65*sh; r*=0.8; gg*=0.8; b*=0.8; }
						c.Over(r,gg,b,ins);
						double g1=Math.Pow(N(X*4,dy*22,seed+90),5)*1.6+Sm(0.55,0.9,N(X*1.7,2.2,seed+91))*Math.Exp(-Math.Pow((sd-0.36)/0.10,2))*0.75+0.35*Math.Pow(N(X*9,dy*40,seed+92),6); gl+=g1*ins*(0.3+0.7*wide)*(cloth?0.6:1);
					}
					if(fr>0){ double fs=dy<0?0.8:1.0; c.Over(74*fs,34*fs,34*fs,fr*0.8); }
					// strands that still hold the two sides (cloth: threads)
					for(int i=0;i<nb;i++){ double sp=(dy/Math.Max(w,0.01)); if(bt[i]<1&&sp>bt[i])continue; double lx=bx[i]+bs[i]*dy/8+0.016*(N(dy*8,i*5.5,seed+95)-0.5)+0.006*(N(dy*25,i*3.5,seed+96)-0.5); double dd=Math.Abs(x-lx)*8; double tk=bw[i]*(0.45+0.75*sp*sp)*(0.7+0.6*N(dy*14,i*9.5,seed+97))*(bt[i]<1?Sm(bt[i]+0.02,bt[i]-0.5,sp):1); if(o<0.015&&dd<tk*2.2){ double sA=Sm(tk*2.2,tk*0.9,dd)*0.5; c.Over(24,0,2,sA*(x>lx?1:0.2)); double aa=Sm(tk,tk*0.55,dd); double hl=x<lx?1.0:0.68; if(cloth) c.Over(92*hl,30*hl,30*hl,aa*0.95); else c.Over(158*hl,44*hl,38*hl,aa*0.95); gl+=aa*0.35*(x<lx?1:0); } }
				}
				int k=(py*W+px)*4; double A=C(c.a); cd[k]=(byte)(Math.Min(255,Math.Max(0,c.b))); cd[k+1]=(byte)(Math.Min(255,Math.Max(0,c.g))); cd[k+2]=(byte)(Math.Min(255,Math.Max(0,c.r))); cd[k+3]=(byte)(A*255);
				byte gb=(byte)(C(gl*win)*255); gd[k]=gb; gd[k+1]=gb; gd[k+2]=gb; gd[k+3]=255; } }
		// (what cannot be seen has the colour of blood: no dark seam where the picture is filtered)
		for(int i=0;i<W*Ht;i++) if(cd[i*4+3]<3){ cd[i*4]=11; cd[i*4+1]=12; cd[i*4+2]=120; }
		Put(col,cd); Put(glo,gd); return new[]{col,glo}; }
	static void Put(Bitmap b,byte[] d){ var l=b.LockBits(new Rectangle(0,0,b.Width,b.Height),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb); Marshal.Copy(d,0,l.Scan0,d.Length); b.UnlockBits(l); }
}
