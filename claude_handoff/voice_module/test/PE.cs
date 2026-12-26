using System; using System.IO; using System.Collections.Generic; using System.Text;
public class PE {
 public byte[] d; public bool x64; public ulong ib; public List<uint[]> sec=new List<uint[]>(); public List<string> names=new List<string>(); public List<uint[]> fn=new List<uint[]>();
 public PE(string f){ d=File.ReadAllBytes(f); int p=I(0x3c); int n=U16(p+6), o=U16(p+20); int op=p+24; x64=U16(op)==0x20b; ib=x64?BitConverter.ToUInt64(d,op+24):U(op+28);
  int s=op+o; for(int i=0;i<n;i++){ names.Add(Encoding.ASCII.GetString(d,s,8).TrimEnd('\0')); sec.Add(new uint[]{U(s+12),U(s+8),U(s+20),U(s+16)}); s+=40; }
  if(x64){ int dd=op+112+3*8; uint rva=U(dd),sz=U(dd+4); int q=Off(rva); for(int i=0;i<sz/12;i++) fn.Add(new uint[]{U(q+i*12),U(q+i*12+4)}); } }
 public int I(int o){return BitConverter.ToInt32(d,o);} public uint U(int o){return BitConverter.ToUInt32(d,o);} public int U16(int o){return BitConverter.ToUInt16(d,o);}
 public int Off(uint rva){ foreach(var s in sec) if(rva>=s[0]&&rva<s[0]+Math.Max(s[1],s[3])) return (int)(rva-s[0]+s[2]); return -1; }
 public uint Rva(int off){ foreach(var s in sec) if(off>=s[2]&&off<s[2]+s[3]) return (uint)(off-s[2]+s[0]); return 0; }
 public List<uint> Str(string t){ var r=new List<uint>(); byte[] b=Encoding.ASCII.GetBytes("\0"+t+"\0"); for(int i=0;i+b.Length<d.Length;i++){ int j=0; while(j<b.Length&&d[i+j]==b[j]) j++; if(j==b.Length) r.Add(Rva(i+1)); } return r; }
 // every place in .text whose rip-relative 32 bit displacement points at rva (extra = bytes of immediate after it)
 public List<string> Refs(uint rva,int max){ var r=new List<string>(); var s=sec[0]; for(uint i=0;i+4<s[3];i++){ int o=(int)(s[2]+i); if(x64){ for(int e=0;e<=4;e++){ if(e==2||e==3) continue; if((uint)(s[0]+i+4+e+I(o))==rva){ r.Add((s[0]+i).ToString("X")+"+"+e+" fn "+Fn(s[0]+i).ToString("X")+" bytes "+BitConverter.ToString(d,o-3,12)); } } } else if(U(o)==(uint)ib+rva) r.Add((s[0]+i).ToString("X")+" bytes "+BitConverter.ToString(d,o-3,12)); if(r.Count>=max) break; } return r; }
 public uint Fn(uint rva){ foreach(var f in fn) if(rva>=f[0]&&rva<f[1]) return f[0]; return 0; }
 public string Hex(uint rva,int n){ return BitConverter.ToString(d,Off(rva),n).Replace("-"," "); }
}
