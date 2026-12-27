function Film-Hold($wep,$tag){
Invoke-Game sv "CT.Walk=nil local b=CT.Bot(1) b:Spawn() b:StripWeapons() b:Give('weapon_hands_sh') b:SetPos(Vector(560,-120,-140)) b:Give('$wep') b:SelectWeapon('$wep') b:SetEyeAngles(Angle(0,-90,0))" 0.9 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=40 CT.at='ValveBiped.Bip01_Spine2' CT.Shot('${tag}_warm',CT.Bot(1),180,120,5) CT.Shot('${tag}_00',CT.Bot(1),180,120,5) CT.Shot('${tag}_01',CT.Bot(1),250,120,5)" 0.3 | sls ERR
Invoke-Game sv 'CT.Walk={120,-90}' 0.7 | sls ERR
Invoke-Game cl "for i=2,4 do timer.Simple((i-2)*0.2,function() CT.Shot('${tag}_0'..i,CT.Bot(1),i%2==0 and 180 or 250,120,5) end) end" 0.7 | sls ERR
Invoke-Game sv 'CT.Walk={400,-90}' 0.9 | sls ERR
Invoke-Game cl "for i=5,8 do timer.Simple((i-5)*0.15,function() CT.Shot('${tag}_0'..i,CT.Bot(1),i%2==0 and 180 or 250,130,5) end) end" 0.8 | sls ERR
Invoke-Game sv 'CT.Walk=nil' 0.1 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 480 5 }

function Film-Throw($wep,$keys,$tag,$yaw=180,$pre="IN_ATTACK2"){
Invoke-Game sv "game.SetTimeScale(1) CT.Walk=nil CT.Keys=nil CT.Pre=$pre hook.Add('StartCommand','ct_keys',function(p,c) if p:IsBot() and not CT.Walk then c:ClearMovement() c:SetButtons(p==CT.Bot(1) and CT.Keys or 0) end end) local b=CT.Bot(1) b:Spawn() b:StripWeapons() b:Give('weapon_hands_sh') b:SetPos(Vector(560,-120,-140)) b:Give('$wep') b:SelectWeapon('$wep') b:SetEyeAngles(Angle(0,-90,0)) timer.Simple(1.1,function() CT.Keys=CT.Pre end) timer.Simple(1.7,function() game.SetTimeScale(0.3) timer.Simple(0.06,function() CT.Keys=$keys timer.Simple(0.12,function() CT.Keys=nil end) end) end)" 0.05 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=46 CT.at='ValveBiped.Bip01_Spine1' CT.Shot('${tag}_warm',CT.Bot(1),$yaw,130,5) for i=0,14 do timer.Simple(1.7+0.04+i*0.075,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),$yaw,130,5) end) end" 5.8 | sls ERR
Invoke-Game sv "game.SetTimeScale(1) local e=CT.Bot(1).hgThrownEnt or hg.lastThrowable print('THROWN',e,IsValid(e) and e:GetPos())" 0.1 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 380 5 }

