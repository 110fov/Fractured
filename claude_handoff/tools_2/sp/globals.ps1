. "$PSScriptRoot\lj.ps1"
[void][LJ]::LoadG('return zzq','s','S1'); [void][LJ]::LoadG('zzq=1','s','S2')
"scan: "+[LJ]::Run([IO.File]::ReadAllText("$PSScriptRoot\scan.lua"),'scan')
[void][LJ]::Run('GP,SP,GV,SV={}, {}, {}, {} return ""','i')
$n='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\Fractured-main'; $van='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod'
function Scan-Tree($roots,$g,$s){ $q=0; Get-ChildItem $roots -Recurse -Filter *.lua -ErrorAction SilentlyContinue | %{ $p=$_.FullName.Replace('\','/'); $e=[LJ]::LoadG([IO.File]::ReadAllText($_.FullName),$p,'F'); if($e){"LOAD $e"} else { $r=[LJ]::Run("SCAN(F,[[$p]],$g,$s) return ''",'r'); if($r){$q++; if($q -lt 4){$r}} } } }
Scan-Tree @("$n\lua","$n\gamemodes") 'GP' 'SP'
Scan-Tree @("$van\lua","$van\gamemodes\base","$van\gamemodes\sandbox") 'GV' 'SV'
$r=[LJ]::Run(@"
local out={}
for k,fs in pairs(GP) do
  if not SP[k] and not SV[k] and not GV[k] and _G[k]==nil then
    local c=0; for _ in pairs(fs) do c=c+1 end
    if c<=6 then for f,l in pairs(fs) do out[#out+1]=k..'\t'..f:gsub('.*Fractured%-main/','')..':'..l end end
  end end
table.sort(out) return table.concat(out,'\n')
"@,'o')
$r -split "`n" | ?{$_ -cnotmatch 'glide|simfphys|zbase|conv/|arc9|wos/|tfa|vfire|^(ACT|HITGROUP|DMG|FCVAR|MASK|COLLISION|MOVETYPE|SOLID|KEY|MOUSE|IN|FL|EF|TEXT|NOTIFY|RENDER\w*|MAT|CONTENTS|SF|SND|CHAN|USE|FORCE|TYPE|STENCIL|SCHED|NPC|BOX|SURF|BLEND|BLENDFUNC|MATERIAL|PATTACH|GESTURE|OBS|TEAM|D|CAP|PLAYER|LIFE|SIM|HULL|CLASS|WEAPON|BLOOD|DOF|FVPHYSICS|FSOLID|IMAGE|RT|TEXTUREFLAGS|TRACER|TRANSMIT|PLAYERANIMEVENT|BONE|JOYSTICK|BUTTON|SCREENFADE|EFL|NAV|COND|GMOD|kRender\w*)_' }
