function Film-Gait($tag,$run=0,$keys='0',$wep='weapon_hands_sh',$yaw=180,$n=8,$gap=0.08,$wait=1.2,$dir='IN_FORWARD'){
$sp2= if($run){ 'IN_SPEED' } else { '0' }
Invoke-Game sv "CT.Go=nil CT.Walk=nil CT.Keys=nil hook.Add('StartCommand','ct_keys',function(p,c) if not p:IsBot() then return end c:ClearMovement() if p==CT.Bot(1) and CT.Go then local d=CT.Go c:SetForwardMove(d.dir==IN_FORWARD and 1000 or d.dir==IN_BACK and -1000 or 0) c:SetSideMove(CT.Diag or d.dir==IN_MOVERIGHT and 1000 or d.dir==IN_MOVELEFT and -1000 or 0) c:SetButtons(bit.bor(d.dir,d.keys)) else c:SetButtons(p==CT.Bot(1) and CT.Keys or 0) end end) local b=CT.Bot(1) if not b:Alive() or not IsValid(b:GetActiveWeapon()) or b:GetActiveWeapon():GetClass()~='$wep' then b:KillSilent() b:Spawn() b:StripWeapons() b:Give('$wep') b:SelectWeapon('$wep') end b:SetVelocity(-b:GetVelocity()) b:SetPos(Vector(560,300,-143)) b:SetEyeAngles(Angle(0,-90,0)) CT.Bot(2):SetPos(Vector(1100,700,-143)) CT.Host():SetPos(Vector(1000,60,-143)) CT.Host():SetEyeAngles(Angle(0,180,0)) timer.Simple(0.3,function() CT.Go={dir=$dir,keys=bit.bor($sp2,$keys)} end)" 0.1 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=58 CT.at='ValveBiped.Bip01_Pelvis' CT.Shot('${tag}_z',CT.Bot(1),$yaw,120,5) for i=0,$($n-1) do timer.Simple(0.3+$wait+i*$gap,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),$yaw,120,5) if i==3 then print('GAIT','$tag',CT.Bot(1):GetVelocity():Length2D(),CT.Bot(1):GetSequenceName(CT.Bot(1):GetSequence())) end end) end" $(0.5+$wait+$n*$gap) | sls ERR
Invoke-Game sv "CT.Go=nil" 0.05 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 260 10 | Out-Null }
function Stack($names,$out){ Add-Type -AssemblyName System.Drawing; $fs=$names|%{ [Drawing.Image]::FromFile("$my2\$_.jpg") }; $h=($fs|measure Height -Sum).Sum; $y=0; $o2=New-Object Drawing.Bitmap $fs[0].Width,$h; $q=[Drawing.Graphics]::FromImage($o2); foreach($i in $fs){ $q.DrawImage($i,0,$y,$i.Width,$i.Height); $y+=$i.Height; $i.Dispose() }; $o2.Save("$my2\$out.jpg",[Drawing.Imaging.ImageFormat]::Jpeg); $o2.Dispose() }
function Film-Turn($tag,$wep='weapon_hands_sh',$rate=160){
Invoke-Game sv "CT.Go=nil local b=CT.Bot(1) if b:GetActiveWeapon():GetClass()~='$wep' then b:KillSilent() b:Spawn() b:StripWeapons() b:Give('$wep') b:SelectWeapon('$wep') end b:SetVelocity(-b:GetVelocity()) b:SetPos(Vector(560,300,-143)) b:SetEyeAngles(Angle(0,-90,0)) local t0=CurTime()+1 timer.Create('ct_turn',0,0,function() local t=CurTime()-t0 if t>2 then timer.Remove('ct_turn') elseif t>0 then b:SetEyeAngles(Angle(0,-90+math.min(t,1.1)*$rate,0)) end end)" 0.1 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=58 CT.at='ValveBiped.Bip01_Pelvis' CT.Shot('${tag}_09',CT.Bot(1),250,120,5) for i=0,8 do timer.Simple(1.05+i*0.14,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),250,120,5) end) end" 2.8 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 260 10 | Out-Null }
function Film-Jump($tag,$run=0,$wep='weapon_hands_sh'){
$mv= if($run){ "CT.Go={dir=IN_FORWARD,keys=IN_SPEED}" } else { "CT.Keys=0" }; $mv2= if($run){ "CT.Go={dir=IN_FORWARD,keys=IN_SPEED+IN_JUMP}" } else { "CT.Keys=IN_JUMP" }
Invoke-Game sv "CT.Go=nil CT.Keys=nil local b=CT.Bot(1) if b:GetActiveWeapon():GetClass()~='$wep' then b:KillSilent() b:Spawn() b:StripWeapons() b:Give('$wep') b:SelectWeapon('$wep') end b:SetVelocity(-b:GetVelocity()) b:SetPos(Vector(560,300,-143)) b:SetEyeAngles(Angle(0,-90,0)) CT.Host():SetPos(Vector(1000,60,-143)) CT.Host():SetEyeAngles(Angle(0,170,0)) timer.Simple(0.4,function() $mv end) timer.Simple(1.2,function() $mv2 timer.Simple(0.12,function() $mv end) end)" 0.1 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=64 CT.at='ValveBiped.Bip01_Pelvis' CT.Shot('${tag}_09',CT.Bot(1),200,120,5) for i=0,8 do timer.Simple(1.22+i*0.095,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),200,120,5) if i==3 then print('GAIT','$tag',CT.Bot(1):GetSequenceName(CT.Bot(1):GetSequence())) end end) end" 2.5 | sls ERR
Invoke-Game sv "CT.Go=nil CT.Keys=nil" 0.05 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 260 10 | Out-Null }



function Film-Sweep($tag,$call,$wep='weapon_hands_sh',$yaw=235,$n=10,$gap=0.1,$dist=110){
Invoke-Game sv "game.SetTimeScale(1) CT.Go=nil CT.Keys=IN_DUCK local b=CT.Bot(1) b:KillSilent() b:Spawn() b:StripWeapons() b:Give('$wep') b:SelectWeapon('$wep') b:SetPos(Vector(560,-120,-143)) b:SetEyeAngles(Angle(5,-90,0)) b.InLegKick=nil CT.Host():SetPos(Vector(760,-330,-143)) CT.Host():SetEyeAngles(Angle(10,135,0)) timer.Simple(1.5,function() game.SetTimeScale(0.4) $call end)" 0.05 | sls ERR
Clear-Shots $tag; Invoke-Game cl "CT.fov=60 CT.at='ValveBiped.Bip01_Pelvis' for i=0,$($n-1) do timer.Simple(1.52+i*$gap,function() CT.Shot(string.format('${tag}_%02d',i),CT.Bot(1),$yaw,$dist,25) if i==4 then print('SW',CT.Bot(1):GetNWString('hg_CustomAnim'),CT.Bot(1):GetNWInt('hg_KickStyle')) end end) end" $(2.2+$n*$gap*2.5) | sls ERR
Invoke-Game sv "game.SetTimeScale(1) CT.Keys=nil" 0.05 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 510 5 | Out-Null }
function Film-SweepOwn($tag){
Invoke-Game sv "local h=CT.Host() h:StripWeapons() h:Give('weapon_hands_sh') h:SelectWeapon('weapon_hands_sh') h:SetPos(Vector(560,-120,-143)) h:SetEyeAngles(Angle(12,-90,0)) h.InLegKick=nil timer.Simple(1.5,function() game.SetTimeScale(0.4) h:LegSweep() end)" 0.05 | Out-Null
Clear-Shots $tag; Invoke-Game cl "CT.third=nil RunConsoleCommand('+duck') for i=0,9 do timer.Simple(1.52+i*0.1,function() CT.Screen(string.format('${tag}_%02d',i)) end) end timer.Simple(3,function() RunConsoleCommand('-duck') end)" 5 | Out-Null
Invoke-Game sv "game.SetTimeScale(1)" 0.05 | Out-Null
Full-Sheet $tag "$my2\$tag.jpg" 510 5 | Out-Null }
function Film-Hat($tag,$hat,$models,$dist=26,$i=0){
foreach($md in $models){
Invoke-Game sv "local b=CT.Bot(1) b:SetPos(Vector(560,-120,-143)) b:SetEyeAngles(Angle(0,-90,0)) b:StripWeapons() b:SetModel('$md') CT.Host():SetPos(Vector(560,-300,-143)) CT.Host():SetEyeAngles(Angle(0,90,0)) b:SetNetVar('Accessories',{'$hat'})" 0.05 | sls ERR
Invoke-Game cl "CT.fov=50 CT.at='Head1' local b=CT.Bot(1) for i,y in ipairs({180,270,225,0}) do timer.Simple(0.5+i*0.12,function() CT.Shot('${tag}_${i}'..i,b,y,$dist,4) end) end" 1.3 | sls ERR
$i++ } }

function Gait-Rows($list,$out,$n=10,$gap=0.075){ $rows=@(); $k=0
foreach($a in $list){ $k++; $tg="g$k"; $wp= if($a.Count -gt 4){$a[4]}else{'weapon_hands_sh'}; Film-Gait $tg $a[0] $a[1] $wp $a[3] $n $gap 1.2 $a[2]; Remove-Item "$gd\${tg}_z.jpg" -ErrorAction SilentlyContinue; Full-Sheet $tg "$my2\$tg.jpg" 230 $n 0.3 0.7 | Out-Null; $rows+=$tg }
Stack $rows $out }

