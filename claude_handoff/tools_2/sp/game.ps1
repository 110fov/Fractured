$gd='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\data\claude_test'
function Invoke-Game([string]$realm,[string]$code,[double]$wait=1.5){ $o="$gd\out_$realm.txt"; $n=@(gc $o -ErrorAction SilentlyContinue).Count; [IO.File]::WriteAllText("$gd\cmd_$realm.txt",$code+"`n--END"); $t=Get-Date; while((Test-Path "$gd\cmd_$realm.txt") -and ((Get-Date)-$t).TotalSeconds -lt 20){ Start-Sleep -Milliseconds 100 }; Start-Sleep -Milliseconds ($wait*1000); @(gc $o) | select -Skip $n }
function Film([string]$name,[string]$who,[double]$secs,[double]$step,[int]$yaw=90,[int]$dist=130,[int]$up=10){ gci "$gd\${name}_*.jpg" | ri; Invoke-Game cl @"
local name, who, secs, step, yaw, dist, up = "$name", "$who", $secs, $step, $yaw, $dist, $up
local n, t0, nxt = 0, CurTime(), 0
hook.Add("Think", "ct_film_"..name, function()
	if CurTime() > t0 + 14 then hook.Remove("Think", "ct_film_"..name) return end
	local p for _,v in ipairs(player.GetAll()) do if v:Nick():find(who,1,true) then p = v end end
	local r = IsValid(p) and (IsValid(p.FakeRagdoll) and p.FakeRagdoll or IsValid(p:GetNWEntity("FakeRagdoll")) and p:GetNWEntity("FakeRagdoll"))
	if not CT.filmgo and not IsValid(r) then return end
	if not started then started = CurTime() end
	if CurTime() < nxt then return end
	nxt = CurTime() + step
	if n * step > secs then hook.Remove("Think", "ct_film_"..name) CT.Log("film done", name, n) started = nil return end
	n = n + 1
	CT.Shot(name.."_"..n, IsValid(r) and r or p, yaw, dist, up)
end)
"@ 0.05 | ?{ $_ -match 'ERR|COMP' } }
function Start-Gm([string]$mode='zcity',[string]$map='gm_construct'){ ri "$gd\out_*.txt","$gd\cmd_*.txt" -ErrorAction SilentlyContinue; Start-Process 'C:\Program Files (x86)\Steam\steam.exe' -ArgumentList '-applaunch','4000','-console','-condebug','-windowed','-noborder','-disableluarefresh','-w','1280','-h','720','-novid','+maxplayers','6','+sv_lan','1','+gamemode',$mode,'+map',$map }
function Stop-Gm { Get-Process gmod_win64 -ErrorAction SilentlyContinue | ?{$_.Path -like 'D:\SteamLibrary*'} | Stop-Process -Force }
function Wait-Gm([int]$s=45){ $lim=(Get-Date).AddSeconds($s); while((Get-Date) -lt $lim -and -not (Test-Path "$gd\out_cl.txt")){ Start-Sleep -Milliseconds 400 }; Test-Path "$gd\out_cl.txt" }
$prep=@"
RunConsoleCommand("hg_stumble_debug","1") RunConsoleCommand("bot_zombie","1")
for i=1,2 do player.CreateNextBot("Tester"..i) end
if not CT.oprint then CT.oprint = print
print = function(...) CT.oprint(...) local s="" for i=1,select("#",...) do s=s..tostring((select(i,...))).." " end if s:find("stumble") or s:find("Getup") or s:find("neck") then CT.Log("PRINT",s) end end end
function CT.Bot(i) for _,p in ipairs(player.GetBots()) do if p:Nick():find("Tester"..i) then return p end end end
function CT.Host() return player.GetHumans()[1] end
function CT.Place() local h=CT.Host() if not h:Alive() then h:Spawn() end h:SetPos(Vector(700,0,-140)) h:SetEyeAngles(Angle(0,0,0)) h:GodEnable() for i=1,2 do local p=CT.Bot(i) p:KillSilent() p:Spawn() p:SetPos(Vector(850,i*130-200,-140)) p:SetEyeAngles(Angle(0,0,0)) end end
"@
