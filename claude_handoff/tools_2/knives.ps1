# Knife-Sheet tag @(classes) : rest pose of both modes, own eyes (row 1/2) and outside
function Knife-Sheet($tag,$classes,$cols=4,$w=420){
Clear-Shots $tag; $i=0
Invoke-Game sv "local h=CT.Host() h:GodEnable() h:StripWeapons() h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(4,180,0)) local b=CT.Bot(1) if IsValid(b.FakeRagdoll) or not b:Alive() then b:KillSilent() b:Spawn() end b:SetPos(Vector(560,300,-140))" 0.1 | sls ERR
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','0') CT.third=nil CT.at='Spine2' CT.fov=55" 0.02 | sls ERR
foreach($k in $classes){ foreach($m in 'false','true'){ $i++; $n='{0:00}' -f $i
Invoke-Game sv "local h=CT.Host() h:StripWeapons() local w=h:Give('$k') h:SelectWeapon('$k') w:SetNetVar('mode',$m)" 1.15 | sls ERR
Invoke-Game cl "CT.Screen('${tag}_${n}a') timer.Simple(0.15,function() RunConsoleCommand('hg_thirdperson','1') CT.third=true end) timer.Simple(0.4,function() CT.Shot('${tag}_${n}b',LocalPlayer(),40,50,6) end) timer.Simple(0.5,function() RunConsoleCommand('hg_thirdperson','0') CT.third=nil end)" 0.55 | sls ERR } }
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }
# Knife-Hit tag class mode(true=slash) charge? : one blow in fine steps, own eyes then outside
function Knife-Hit($tag,$cls,$mode='false',$charge=$false,$yaw=60,$n=6,$step=0.085,$first=0.04,$dist=62){
Clear-Shots $tag
$hold= if($charge){0.95}else{0.06}; $f0= if($charge){0.3}else{$first}
$times= if($charge){'{0.35,0.9,1.02,1.09,1.18,1.32}'}else{ '{'+((0..($n-1) | %{ [string]($first+$_*$step) }) -join ',')+'}' }
Invoke-Game sv "local h=CT.Host() h:GodEnable() h:StripWeapons() h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(4,180,0)) local w=h:Give('$cls') h:SelectWeapon('$cls') w:SetNetVar('mode',$mode) h.organism.stamina[1]=180" 1.0 | sls ERR
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','0') CT.third=nil CT.at='Spine2' CT.fov=60 timer.Simple(0.05,function() CT.Key('attack',$hold) end) for i,t in ipairs($times) do timer.Simple(0.05+t,function() CT.Screen(string.format('${tag}_%02d',i)) end) end" $(if($charge){1.75}else{1.1}) | sls ERR
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','1') CT.third=true timer.Simple(0.4,function() CT.Key('attack',$hold) end) for i,t in ipairs($times) do timer.Simple(0.4+t,function() CT.Shot(string.format('${tag}_%02d',i+6),LocalPlayer(),$yaw,$dist,8) end) end" $(if($charge){2.1}else{1.4}) | sls ERR
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','0') CT.third=nil" 0.02 | Out-Null
Full-Sheet $tag "$my2\$tag.jpg" 400 6 | Out-Null }
