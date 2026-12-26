# usage: . boot.ps1 ; loads mock + real Fractured server files
. "$PSScriptRoot\lj.ps1"
$van='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\lua'; $G='C:\Users\Dante\OneDrive\Documents\GitHub'
function Invoke-L($s,$n='r'){ [LJ]::Run($s,$n) }
Invoke-L ([IO.File]::ReadAllText("$PSScriptRoot\gmock1.lua")) 'gmock1'
Invoke-L ([IO.File]::ReadAllText("$PSScriptRoot\gmock2.lua")) 'gmock2'
foreach($e in 'math','table','string','angle','vector'){ $p="$van\includes\extensions\$e.lua"; if(Test-Path $p){ $r=Invoke-L ([IO.File]::ReadAllText($p)) $e; if($r){"ext $e : $r"} } }
$p="$van\includes\extensions\math\ease.lua"; if(Test-Path $p){$r=Invoke-L ([IO.File]::ReadAllText($p)) 'ease'; if($r){$r}}
# all files become functions; include() runs them
[void](Invoke-L 'FN={} FKEYS={} function REL(p) return (p:lower():gsub("\\","/"):gsub("//+","/")) end CURDIR={} function RUNFILE(p) local f=FN[p] if not f then return false end CURDIR[#CURDIR+1]=p:match("^(.*/)") or "" local r={xpcall(f,tb2)} CURDIR[#CURDIR]=nil if not r[1] then ERR("LOAD "..p,r[2]) return end return unpack(r,2) end function include(p) p=REL(p) local d=CURDIR[#CURDIR] or "" if FN[d..p] then return RUNFILE(d..p) elseif FN[p] then return RUNFILE(p) end ERR("include","missing include "..p.." from "..d) end return ""')
function Reg($root,$sub){ Get-ChildItem "$root\$sub" -Recurse -Filter *.lua -ErrorAction SilentlyContinue | %{ $k=$_.FullName.Substring($root.Length+1).Replace('\','/').ToLower(); $c=[IO.File]::ReadAllText($_.FullName); $e=[LJ]::LoadG($c,$k,'F_'); if($e){"COMPILE $e"} else { [void](Invoke-L "FN[ '$k' ]=F_ return ''") } } }
Reg "$G\lua" 'homigrad'; Reg "$G\lua" 'autorun'; Reg "$G\lua" 'entities'; Reg "$G\lua" 'effects'; Reg "$G\lua" 'initpost'; Reg "$G\lua" 'weapons'; Reg "$G\lua" 'wos'; Reg "$G\lua" 'advancedblood'; Reg "$G\lua" 'zcblood'; Reg "$G\lua" 'conv'
[void](Invoke-L 'local dirs={} for k in pairs(FN) do local d,f=k:match("^(.*)/([^/]+)$") if d then dirs[d]=dirs[d] or {f={},d={}} dirs[d].f[f]=true while true do local pd,n=d:match("^(.*)/([^/]+)$") if not pd then break end dirs[pd]=dirs[pd] or {f={},d={}} dirs[pd].d[n]=true d=pd end end end
 file.Find=function(p) p=REL(p) local d,pat=p:match("^(.*)/([^/]*)$") local x=dirs[d] if not x then return {}, {} end local re="^"..pat:gsub("%.","%%."):gsub("%*",".*").."$" local a,b={},{} for f in pairs(x.f) do if f:match(re) then a[#a+1]=f end end for f in pairs(x.d) do if f:match(re) then b[#b+1]=f end end table.sort(a) table.sort(b) return a,b end return ""')