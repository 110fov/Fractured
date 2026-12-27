# shadow on the ground beside a bot, from above. $weps, $yaw of the camera
function Film-Shadow($tag,$weps,$pre='',$keys='nil'){
$i=0; Clear-Shots $tag
foreach($w in $weps){
Invoke-Game sv "CT.Go=nil CT.Keys=$keys local b=CT.Bot(1) b:KillSilent() for _,e in ipairs(ents.FindByClass('prop_ragdoll')) do e:Remove() end b:Spawn() b:StripWeapons() b:Give('$w') b:SelectWeapon('$w') b:SetPos(Vector(560,-120,-143)) b:SetEyeAngles(Angle(0,-90,0)) CT.Host():SetPos(Vector(560,40,-143)) CT.Host():SetEyeAngles(Angle(25,-90,0)) $pre" 1.6 | sls ERR
Invoke-Game cl "CT.fov=60 CT.at='Pelvis' CT.Shot(string.format('${tag}_%02d',$i),CT.Bot(1),90,110,75)" 0.35 | sls ERR
$i++ }
Full-Sheet $tag "$my2\$tag.jpg" 500 5 | Out-Null }
