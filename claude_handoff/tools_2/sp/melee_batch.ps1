. "$sp\melee_test.ps1"
# film the host: sv = setup after the spawn, cl/act = what happens, view 3 or 1
function Mf([string]$tag,[string]$cls,[string]$setup,[string]$act,[string]$cl='',[int]$view=3,[int]$n=16,[double]$step=0.08,[double]$ts=0.35,[int]$yaw=60,[int]$dist=100,[int]$up=8,[int]$w=200,[int]$cols=8){ Clear-Shots $tag
 Invoke-Game sv "game.SetTimeScale(1) local h=CT.Host() CT.Bot(1):SetPos(Vector(300,900,-140)) CT.Bot(2):SetPos(Vector(300,960,-140)) if not h:Alive() or IsValid(h.FakeRagdoll) then h:Spawn() end h:GodEnable() h.noSound=nil h:StripWeapons() h:Give('weapon_hands_sh') h:Give('$cls') h:SelectWeapon('$cls') h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(4,180,0)) $setup" 1.7 | sls ERR
 Invoke-Game cl "CT.third=$(if($view -eq 1){'false'}else{'true'})" 0 | sls ERR
 $c= if($view -eq 1){"CT.Screen(nm)"}else{"CT.Shot(nm,LocalPlayer(),$yaw,$dist,$up)"}
 Invoke-Game sv "game.SetTimeScale($ts)" 0 | sls ERR
 if($act){ Invoke-Game sv "local h=CT.Host() local w=h:GetActiveWeapon() local b=CT.Bot(1) $act" 0 | sls 'ERR|LOG' }
 Invoke-Game cl "for i=0,$($n-1) do timer.Simple(0.02+i*$step,function() local nm=string.format('${tag}_%02d',i) $c end) end $cl" ($n*$step/$ts+0.4) | sls ERR
 Invoke-Game sv "game.SetTimeScale(1)" 0 | sls ERR
 $x= if($view -eq 1){0.12,0.88}else{0.25,0.75}
 Full-Sheet $tag "$sp\melee_$tag.jpg" $w $cols $x[0] $x[1] | out-null }
