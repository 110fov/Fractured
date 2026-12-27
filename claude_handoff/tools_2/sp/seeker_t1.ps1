$me='seeker'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
Enter-Game 1700
if(!(Test-Lock)){ return }
$t0=Get-Date
New-Item -ItemType Directory -Force "$ctaddon\models\miaushow\manhunt_weapons" | Out-Null
gci "C:\Users\Dante\Downloads\bsmod_manhunt_2_executions_3845442251\models\miaushow\manhunt_weapons" | ? Name -match '^mh_w_(shard|crowbar|bat|cleaver|bj|hammer|sledgehammer|razor|mace|katana|fireaxe|sickle)\.' | Copy-Item -Destination "$ctaddon\models\miaushow\manhunt_weapons"
Boot zcity | select -Last 3
$r=Invoke-Game cl ([IO.File]::ReadAllText("$sp\seeker_an2.lua")) 1; $r | sls 'ERR|COMP'
Invoke-Game sv 'for i=1,3 do RunConsoleCommand("bot") end hook.Add("StartCommand","sk_b",function(p,c) if p:IsBot() then c:ClearMovement() c:ClearButtons() end end) SKI=SKI or zb.modes.hideandseek.Intermission function SKGO(host) zb.modes.hideandseek.Intermission=function(s) local mr=math.random math.random=function(a,b) if a and not b then return host=="lead" and a or 1 end return mr(a,b) end local ok,e=pcall(SKI,s) math.random=mr if not ok then CT.Log("ERR",e) end end zb.nextround="hideandseek" RunConsoleCommand("zb_forcemode","hideandseek") zb.ROUND_STATE=3 zb.END_TIME=CurTime()-1 end' 2 | sls 'ERR'
# hiders: the intro
Clear-Shots a; Invoke-Game cl 'hook.Add("Think","sk_w",function() if zb.ROUND_STATE==0 and not SKT then SKT=CurTime() for i,t in ipairs{1.5,2.6,3.4,4.4,6,8.6,10} do timer.Simple(t,function() CT.Screen("a_"..i) end) end end end)' 0.05 | sls ERR
Invoke-Game sv 'SKGO("hider")' 13 | sls ERR
Invoke-Game sv 'for _,p in player.Iterator() do CT.Log(p:Nick(),p:Team(),p.hnsLead,p:Alive()) end CT.Log("state",zb.ROUND_STATE,zb.CROUND)' 0.3
# lead: loadout, release, prompt
Clear-Shots b; Invoke-Game sv 'SKGO("lead")' 11 | sls ERR
Invoke-Game cl 'CT.Screen("b_1")' 1 | sls ERR
Invoke-Game sv 'local h=CT.Host() h:ConCommand("hns_release_now") timer.Simple(1.5,function() SKV={} for _,p in player.Iterator() do if p~=h and not p.hnsSeeker then SKV[#SKV+1]=p end end CT.Log("host",h:Alive(),h.hnsLead,h:GetNWBool("hns_lead"),"hiders",#SKV) for _,w in ipairs(h:GetWeapons()) do CT.Log(w:GetClass()) end h:SetPos(Vector(700,0,-140)) h:SetEyeAngles(Angle(0,0,0)) for i,p in ipairs(SKV) do p:SetPos(Vector(i==1 and 760 or 200,i==1 and 0 or i*90-900,-140)) p:SetEyeAngles(Angle(0,180,0)) p:GodDisable() end h:Give("weapon_bat") h:SelectWeapon("weapon_bat") end)' 4
Invoke-Game cl 'CT.Screen("b_2")' 0.8 | sls ERR
Invoke-Game sv 'SKV[1]:SetEyeAngles(Angle(0,0,0)) local h=CT.Host() timer.Simple(1.2,function() CT.Log("exec",tostring(h:GetNWEntity("hns_exec")),h:GetNWString("hns_exec_name"),h.hnsPlan) end)' 1.8
Invoke-Game cl 'CT.Screen("b_3")' 0.8 | sls ERR
Get-Errors
"used $([int]((Get-Date)-$t0).TotalSeconds) s"
