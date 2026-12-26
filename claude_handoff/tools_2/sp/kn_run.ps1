param([string]$wep='weapon_kitchenknife',[string]$tag='in',[int]$cnt=24,[double]$step=0.25,[int]$third=0,[string]$act="CT.Key(`"attack`",0.05) timer.Simple(1.2,function() CT.Key(`"reload`",0.35) timer.Simple(0.12,function() CT.Key(`"attack`",0.1) end) end) timer.Simple(2.7,function() CT.Key(`"attack`",0.05) end)",[int]$yaw=30,[int]$dist=45,[int]$up=52,[int]$cols=6,[int]$w=420)
. "$PSScriptRoot\boot.ps1"; $c0=(gc "$gd\out_cl.txt").Count; Clear-Shots $tag
Invoke-Game sv "local h=CT.Host() if not h:Alive() or IsValid(h.FakeRagdoll) then h:KillSilent() h:Spawn() end h:GodEnable() h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(4,180,0)) CT.Bot(1):SetPos(Vector(300,900,-140)) CT.Bot(2):SetPos(Vector(300,800,-140)) for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end h:StripWeapons() h:Give('weapon_hands_sh') h:Give('$wep') timer.Simple(0.1,function() h:SetActiveWeapon(h:GetWeapon('$wep')) end)" 1.6 | sls ERR
$tp= if($third){"true"}else{"nil"}
Invoke-Game cl "CT.third=$tp $act" 0.05 | sls ERR
if($third){ Invoke-Game cl "for i=0,$($cnt-1) do timer.Simple(0.05+i*$step,function() CT.Shot(string.format('${tag}_%02d',i),LocalPlayer(),$yaw,$dist,$up) end) end" 0 | sls ERR }
else { Invoke-Game cl "for i=0,$($cnt-1) do timer.Simple(0.05+i*$step,function() CT.Screen(string.format('${tag}_%02d',i)) end) end" 0 | sls ERR }
Start-Sleep -Milliseconds ([int](1000*($cnt*$step+0.8)))
gc "$gd\out_cl.txt" | select -Skip $c0 | sls 'rror|ERR|^X' | %{$_.Line}
Full-Sheet $tag "$sp\$tag.jpg" $w $cols 0.1 0.9