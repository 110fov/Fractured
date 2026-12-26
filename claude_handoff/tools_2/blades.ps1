# Blade-Sheet tag classes cols w : rest and mid-blow, own eyes and outside (4 pictures each)
function Blade-Sheet($tag,$classes,$cols=4,$w=420,$hit=0.3,$place='850,0,-140',$yaw=180){
Clear-Shots $tag; $i=0
foreach($k in $classes){ $a=$i*4
Invoke-Game sv "local h=CT.Host() h:GodEnable() h:StripWeapons() h:SetPos(Vector($place)) h:SetEyeAngles(Angle(4,$yaw,0)) local w=h:Give('$k') h:SelectWeapon('$k') h.organism.stamina[1]=180" 0.9 | sls ERR
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','0') CT.third=nil CT.at='Spine2' CT.fov=60 CT.Screen(string.format('${tag}_%02d',$($a+1))) timer.Simple(0.15,function() CT.Key('attack',0.06) end) timer.Simple(0.15+$hit,function() CT.Screen(string.format('${tag}_%02d',$($a+2))) end) timer.Simple(0.95,function() RunConsoleCommand('hg_thirdperson','1') CT.third=true end) timer.Simple(1.15,function() CT.Shot(string.format('${tag}_%02d',$($a+3)),LocalPlayer(),60,58,8) end) timer.Simple(1.3,function() CT.Key('attack',0.06) end) timer.Simple(1.3+$hit,function() CT.Shot(string.format('${tag}_%02d',$($a+4)),LocalPlayer(),60,58,8) end)" (1.45+$hit) | sls ERR
$i++ }
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','0') CT.third=nil" 0.02 | Out-Null
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }
