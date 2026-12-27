# Film-Ied tag class yaw n gap start call pitch dist
function Film-Ied($tag,$wep,$yaw=235,$n=12,$gap=0.45,$start=0,$call='w:SecondaryAttack()',$pitch=25,$dist=85,$extra='',$pos='560,-120,-143'){
Invoke-Game sv "game.SetTimeScale(1) CT.Go=nil CT.Keys=nil for _,e in ipairs(ents.FindByClass('prop_physics')) do e:Remove() end local b=CT.Bot(1) b:KillSilent() b:Spawn() b:StripWeapons() b:Give('$wep') b:SelectWeapon('$wep') b:SetPos(Vector($pos)) b:SetEyeAngles(Angle($pitch,-90,0)) $extra CT.Host():SetPos(b:GetPos()+Vector(200,-210,0)) CT.Host():SetEyeAngles(Angle(10,135,0)) timer.Simple(1.5,function() local w=b:GetActiveWeapon() CT.W=w $call print('IEDT',w:GetClass(),w:GetNW2Float('iedAt'),w.iedJob and w.iedJob.pos) end)" 0.05 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=58 CT.at='Spine1' for i=0,$($n-1) do timer.Simple(1.55+$start+i*$gap,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),$yaw,$dist,12) end) end" $(2.0+$start+$n*$gap) | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 420 6 | Out-Null }
function Film-IedOwn($tag,$wep,$n=12,$gap=0.45,$pitch=25,$call='w:SecondaryAttack()',$pos='560,-120,-143',$yaw=-90){
Invoke-Game sv "for _,e in ipairs(ents.FindByClass('prop_physics')) do e:Remove() end local h=CT.Host() h:StripWeapons() h:Give('$wep') h:SelectWeapon('$wep') h:SetPos(Vector($pos)) h:SetEyeAngles(Angle($pitch,$yaw,0)) CT.Bot(1):SetPos(Vector(1100,700,-143)) timer.Simple(1.5,function() local w=h:GetActiveWeapon() CT.W=w $call end)" 0.05 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.third=nil for i=0,$($n-1) do timer.Simple(1.5+i*$gap,function() CT.Screen(string.format('${tag}_%02d',i)) end) end" $(2+$n*$gap) | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 500 6 | Out-Null }
