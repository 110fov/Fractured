# films an item in my own hands: -wep, -cl what I do (client lua), -sv what happens (server lua, h = me, b = bot)
param([string]$wep,[int]$cnt=24,[double]$step=0.15,[string]$tag='it',[int]$cols=8,[int]$w=300,[string]$cl='',[string]$sv='',[int]$third=0,[int]$yaw=200,[int]$dist=60,[int]$up=20,[string]$log='')
. "$PSScriptRoot\boot.ps1"; $n0=(gc "$gd\out_sv.txt").Count; $c0=(gc "$gd\out_cl.txt").Count; Clear-Shots $tag
Invoke-Game sv "local h,b=CT.Host(),CT.Bot(1) h:KillSilent() for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end timer.Simple(0.1,function() h:Spawn() h:SetMoveType(MOVETYPE_WALK) h:StripWeapons() h:Give('weapon_hands_sh') h:Give('$wep') h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(5,180,0)) timer.Simple(0.1,function() h:SetActiveWeapon(h:GetWeapon('$wep')) end) end)" 1.2 | sls ERR
$t=if($third){'true'}else{'nil'}
Invoke-Game cl "CT.third=$t $cl for i=0,$($cnt-1) do timer.Simple(0.05+i*$step,function() if $third==1 then CT.Shot(string.format('${tag}_%02d',i),LocalPlayer(),$yaw,$dist,$up) else CT.Screen(string.format('${tag}_%02d',i)) end end) end" 0 | sls ERR
Invoke-Game sv "local h,b=CT.Host(),CT.Bot(1) $sv for i=0,$($cnt-1) do timer.Simple(i*$step,function() $log end) end" 0 | sls ERR
Start-Sleep -Milliseconds ([int](1000*($cnt*$step+0.8)))
gc "$gd\out_sv.txt" | select -Skip $n0 | sls '^L |rror|^X' | %{$_.Line}
gc "$gd\out_cl.txt" | select -Skip $c0 | sls 'rror|^X|^L ' | %{$_.Line}
Full-Sheet $tag "$sp\$tag.jpg" $w $cols 0 1