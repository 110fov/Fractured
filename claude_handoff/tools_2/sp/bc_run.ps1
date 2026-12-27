# briefcase: -mode carry|over|under ; bot stands in front
param([string]$tag='bc',[string]$mode='over',[int]$cnt=24,[double]$step=0.07,[double]$from=0,[int]$third=0,[int]$yaw=200,[int]$dist=70,[int]$up=10,[int]$cols=8,[int]$w=300,[int]$far=300,[string]$sv='',[string]$who='LocalPlayer()',[string]$cl='')
. "$PSScriptRoot\boot.ps1"; $n0=(gc "$gd\out_sv.txt").Count; $c0=(gc "$gd\out_cl.txt").Count; Clear-Shots $tag
Invoke-Game sv "local h,b=CT.Host(),CT.Bot(1) timer.Remove('ct_out') for _,p in ipairs({h,b}) do p:GodDisable() p:KillSilent() end for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end for _,r in ipairs(ents.FindByClass('ent_hg_briefcase')) do r:Remove() end timer.Simple(0.1,function() for _,p in ipairs({h,b}) do p:Spawn() p:SetMoveType(MOVETYPE_WALK) p:StripWeapons() p:Give('weapon_hands_sh') end h:Give('weapon_hg_briefcase') h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(1,180,0)) b:SetPos(Vector(850-$far,0,-140)) b:SetEyeAngles(Angle(0,0,0)) timer.Simple(0.1,function() h:SetActiveWeapon(h:GetWeapon('weapon_hg_briefcase')) end) end)" 1.3 | sls ERR
$act= switch($mode){ 'carry' {''} 'over' {'CT.Key("attack2",1.2) timer.Simple(1.0,function() CT.Key("attack",0.1) end)'} 'under' {'timer.Simple(1.0,function() CT.Key("attack",0.1) end)'} 'aim' {'CT.Key("attack2",3)'} }
$cam= if($third){"CT.Shot(string.format('${tag}_%02d',i),$who,$yaw,$dist,$up)"}else{"CT.Screen(string.format('${tag}_%02d',i))"}
Invoke-Game cl "CT.third=$(if($third){'true'}else{'nil'}) $act $cl for i=0,$($cnt-1) do timer.Simple($from+0.02+i*$step,function() $cam end) end" 0 | sls ERR
Invoke-Game sv "local h,b=CT.Host(),CT.Bot(1) $sv" 0 | sls ERR
Start-Sleep -Milliseconds ([int](1000*($from+$cnt*$step+0.8)))
gc "$gd\out_sv.txt" | select -Skip $n0 | sls '^L |rror|^X' | %{$_.Line}
gc "$gd\out_cl.txt" | select -Skip $c0 | sls 'rror|^X|^L |ERR' | %{$_.Line}
Full-Sheet $tag "$PSScriptRoot\$tag.jpg" $w $cols 0 1