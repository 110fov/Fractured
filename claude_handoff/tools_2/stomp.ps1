function Film-Stomp($wep,$style,$tag,$yaw=235){
Invoke-Game sv "game.SetTimeScale(1) CT.Walk=nil CT.Keys=nil hook.Add('StartCommand','ct_keys',function(p,c) if p:IsBot() and not CT.Walk then c:ClearMovement() c:SetButtons(p==CT.Bot(1) and CT.Keys or 0) end end) local b=CT.Bot(1) b:Spawn() b:StripWeapons() b:Give('weapon_hands_sh') b:SetPos(Vector(560,-120,-143)) timer.Simple(0.5,function() b:Give('$wep') b:SelectWeapon('$wep') end) b:SetEyeAngles(Angle(70,-90,0)) CT.Bot(2):SetPos(Vector(900,300,-143)) timer.Simple(1.3,function() game.SetTimeScale(0.3) b:SetEyeAngles(Angle(70,-90,0)) MightyFootEngaged(b) b:SetNWInt('hg_KickStyle',$style) end)" 0.05 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=52 CT.at='ValveBiped.Bip01_Pelvis' CT.Shot('${tag}_warm',CT.Bot(1),$yaw,130,5) for i=0,9 do timer.Simple(1.35+i*0.13,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),$yaw,130,5) end) end" 5.4 | sls ERR
Invoke-Game sv "game.SetTimeScale(1)" 0.1 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 340 6 }


