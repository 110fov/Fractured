$ErrorActionPreference='Stop'
$bin='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\bin\win64'; $dep='D:\SteamLibrary\steamapps\common\GarrysMod\bin\win64'
if(-not ('LJ' -as [type])){
Add-Type -TypeDefinition @"
using System;using System.Runtime.InteropServices;using System.Text;
public static class LJ{
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)]public static extern bool SetDllDirectory(string p);
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)]public static extern IntPtr LoadLibraryEx(string p,IntPtr h,uint f);
 const string D="lua_shared.dll";
 [DllImport(D,CallingConvention=CallingConvention.Cdecl)]public static extern IntPtr luaL_newstate();
 [DllImport(D,CallingConvention=CallingConvention.Cdecl)]public static extern void luaL_openlibs(IntPtr L);
 [DllImport(D,CallingConvention=CallingConvention.Cdecl)]public static extern int luaL_loadbuffer(IntPtr L,byte[] b,UIntPtr n,string name);
 [DllImport(D,CallingConvention=CallingConvention.Cdecl)]public static extern int lua_pcall(IntPtr L,int a,int r,int e);
 [DllImport(D,CallingConvention=CallingConvention.Cdecl)]public static extern IntPtr lua_tolstring(IntPtr L,int i,out UIntPtr n);
 [DllImport(D,CallingConvention=CallingConvention.Cdecl)]public static extern void lua_settop(IntPtr L,int i);
 public static IntPtr L;
 public static string Pop(){UIntPtr n;IntPtr p=lua_tolstring(L,-1,out n);string s=p==IntPtr.Zero?null:Marshal.PtrToStringUTF8(p,(int)n);lua_settop(L,-2);return s;}
 public static string Load(string c,string name){byte[] b=Encoding.UTF8.GetBytes(c);int r=luaL_loadbuffer(L,b,(UIntPtr)b.Length,"@"+name);if(r!=0)return Pop();lua_settop(L,-2);return null;}
 [DllImport(D,CallingConvention=CallingConvention.Cdecl)]public static extern void lua_setfield(IntPtr L,int i,string k);
 public static string LoadG(string c,string name,string g){byte[] b=Encoding.UTF8.GetBytes(c);int r=luaL_loadbuffer(L,b,(UIntPtr)b.Length,"@"+name);if(r!=0)return Pop();lua_setfield(L,-10002,g);return null;}
 public static string Run(string c,string name){byte[] b=Encoding.UTF8.GetBytes(c);int r=luaL_loadbuffer(L,b,(UIntPtr)b.Length,"@"+name);if(r!=0)return "LOAD "+Pop();r=lua_pcall(L,0,1,0);string s=Pop();return r!=0?"ERR "+s:s;}
}
"@
}
[void][LJ]::SetDllDirectory($dep)
$h=[LJ]::LoadLibraryEx("$bin\lua_shared.dll",[IntPtr]::Zero,8); if($h -eq [IntPtr]::Zero){throw "load failed $([Runtime.InteropServices.Marshal]::GetLastWin32Error())"}
[LJ]::L=[LJ]::luaL_newstate(); [LJ]::luaL_openlibs([LJ]::L)
