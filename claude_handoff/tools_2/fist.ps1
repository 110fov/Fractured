# own first person at several pitches; also as others see it
function Film-Fists($tag,$pitches=@(-40,0,20,40,60,75,89),$w=600,$cols=4){
Invoke-Game sv "for _,e in ipairs(ents.FindByClass('prop_physics')) do e:Remove() end local h=CT.Host() h:StripWeapons() h:Give('weapon_hands_sh') h:SelectWeapon('weapon_hands_sh') timer.Create('ct_up',0.2,0,function() local w=h:GetActiveWeapon() if IsValid(w) and w.SetFists then w:SetFists(true) w:SetNextDown(CurTime()+5) end end) h:SetPos(Vector(560,-120,-143)) h:SetEyeAngles(Angle(0,-90,0)) CT.Bot(1):SetPos(Vector(1100,700,-143))" 0.6 | sls ERR
Clear-Shots $tag; $t=0.2; $l=''; $i=0; foreach($p in $pitches){ $l+="timer.Simple($t,function() LocalPlayer():SetEyeAngles(Angle($p,-90,0)) end) timer.Simple($($t+0.55),function() CT.Screen('${tag}_0$i') end) "; $t+=0.65; $i++ }
Invoke-Game cl "CT.third=nil local w=LocalPlayer():GetActiveWeapon() print('FI',w.GetFists and w:GetFists(),w.fistState~=nil) $l" ($t+0.3) | Out-Null
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }

# one blow, own view, slowed down. $kind: 1..4 punch, hook, upper, push
function Film-Blow($tag,$kind,$n=10,$gap=0.05,$w=480,$pitch=5){
Clear-Shots $tag
$set= switch($kind){ 'hook' {'w.upAt=t w.upKind=0'} 'upper' {'w.upAt=t w.upKind=1'} 'push' {'w.pushAt=t'} default {"w.jabAt=t w.jabKind=$kind w.jabRight=$(if($kind -in 2,4){'true'}else{'false'})"} }
Invoke-Game sv "game.SetTimeScale(0.25)" 0.1 | sls ERR
Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle($pitch,-90,0)) timer.Simple(0.05,function() local w=LocalPlayer():GetActiveWeapon() local t=CurTime() $set for i=0,$($n-1) do timer.Simple(i*$gap+0.01,function() CT.Screen(string.format('${tag}_%02d',i)) end) end end)" $(0.6+$n*$gap*5) | sls ERR
Invoke-Game sv "game.SetTimeScale(1)" 0.1 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" $w $n | Out-Null }
function Film-FistOut($tag,$kind,$yaw=235,$n=8,$gap=0.05,$dist=85,$pitch=0){
$set= switch($kind){ 'idle' {''} 'hook' {'w.upAt=t w.upKind=0'} 'upper' {'w.upAt=t w.upKind=1'} 'push' {'w.pushAt=t'} default {"w.jabAt=t w.jabKind=$kind w.jabRight=$(if($kind -in 2,4){'true'}else{'false'})"} }
Invoke-Game sv "CT.Go=nil CT.Keys=nil timer.Remove('ct_up') local b=CT.Bot(1) if not b:Alive() or not IsValid(b:GetActiveWeapon()) or b:GetActiveWeapon():GetClass()~='weapon_hands_sh' then b:KillSilent() b:Spawn() b:StripWeapons() b:Give('weapon_hands_sh') b:SelectWeapon('weapon_hands_sh') end b:SetPos(Vector(560,-120,-143)) b:SetEyeAngles(Angle($pitch,-90,0)) timer.Create('ct_upb',0.2,0,function() local w=b:GetActiveWeapon() if IsValid(w) and w.SetFists then w:SetFists(true) w:SetNextDown(CurTime()+5) end end) CT.Host():SetPos(Vector(760,-330,-143)) CT.Host():SetEyeAngles(Angle(10,135,0)) game.SetTimeScale(1)" 0.9 | sls ERR
Clear-Shots $tag; Invoke-Game sv "game.SetTimeScale(0.3)" 0.05 | sls ERR
Invoke-Game cl "CT.fov=52 CT.at='Spine1' local w=CT.Bot(1):GetActiveWeapon() local t=CurTime() $set for i=0,$($n-1) do timer.Simple(i*$gap+0.01,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),$yaw,$dist,12) end) end" $(0.6+$n*$gap*4) | sls ERR
Invoke-Game sv "game.SetTimeScale(1)" 0.05 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 400 $n | Out-Null }
