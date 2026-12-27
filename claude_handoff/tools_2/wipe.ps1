function Film-Wipe($tag){
Clear-Shots $tag
$q=Invoke-Game cl "input.SelectWeapon(LocalPlayer():GetWeapon('weapon_hands_sh')) LocalPlayer():SetEyeAngles(Angle(5,-60,0)) hg.ScreenBlood(1,3) hg.ScreenBlood(1,2) hg.ScreenBlood(1,1)" 0.9
$q=Invoke-Game sv "CT.Host():SetNWFloat('hg_facewipe_at',CurTime()+0.3)" 0.05
$q=Invoke-Game cl "for i=0,9 do timer.Simple(0.3+i*0.17,function() CT.Screen('${tag}_1'..i) end) end" 2.6
$q=Invoke-Game sv "CT.Bot(1):SelectWeapon('weapon_hands_sh')" 0.8
$q=Invoke-Game sv "CT.Bot(1):SetNWFloat('hg_facewipe_at',CurTime()+0.3)" 0.05
$q=Invoke-Game cl "for i=0,9 do timer.Simple(0.3+i*0.17,function() CT.fov=30 CT.at='Head1' CT.Shot('${tag}_2'..i,CT.Bot(1),-25,85,4) end) end" 2.6
Full-Sheet $tag "$my2\$tag.jpg" 480 5 | Out-Null }
