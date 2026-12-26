# Bot 1 opens the jar and throws it at Bot 2, at 0.4 speed. $yaw: where the camera stands
function Film-Acid($tag,$yaw=215,$from=0,$step=0.07,$n=20,$dist=120,$bot=1,$aim='CT.Bot(2):EyePos()'){
Invoke-Game sv "game.SetTimeScale(1) CT.Walk=nil CT.Keys=nil hook.Add('StartCommand','ct_keys',function(p,c) if p:IsBot() and not CT.Walk then c:ClearMovement() c:SetButtons(p==CT.Bot(1) and CT.Keys or 0) end end) local b,v=CT.Bot(1),CT.Bot(2) v:Spawn() v:StripWeapons() v:Give('weapon_hands_sh') v:SetPos(Vector(560,-300,-140)) v:SetEyeAngles(Angle(0,90,0)) b:Spawn() b:StripWeapons() b:Give('weapon_hands_sh') b:SetPos(Vector(560,-120,-140)) b:Give('weapon_hg_acidjar') b:SelectWeapon('weapon_hg_acidjar') timer.Create('ct_aim',0.05,60,function() b:SetEyeAngles(($aim-b:EyePos()):Angle()) end) timer.Simple(1.2,function() game.SetTimeScale(0.4) CT.Keys=IN_ATTACK timer.Simple(0.1,function() CT.Keys=nil end) end)" 0.05 | sls ERR
Clear-Shots $tag
$secs=[Math]::Round((1.2+($from+$step*$n)/0.4)*1.0,1)+0.7
Invoke-Game cl "CT.fov=46 CT.at='ValveBiped.Bip01_Spine2' CT.Shot('${tag}_warm',CT.Bot($bot),$yaw,$dist,5) for i=0,$($n-1) do timer.Simple(1.2+$from+i*$step,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot($bot),$yaw,$dist,5) end) end" $secs | sls ERR
Invoke-Game sv "game.SetTimeScale(1) local v=CT.Bot(2) print('ACID',v:GetNWBool('hgBlind'),v.hgAcidOut and v.hgAcidOut-CurTime(),v.organism.pain,v:Alive())" 0.1 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 380 5 }
