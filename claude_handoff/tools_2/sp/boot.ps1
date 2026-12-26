. "$sp\ed4.ps1"; . "$sp\game.ps1"; . "$sp\montage.ps1"
$bootsv = $prep.Replace('p:KillSilent() p:Spawn() p:SetPos','if not p:Alive() or IsValid(p.FakeRagdoll) then p:Spawn() end p:SetPos') + @"

function CT.Down(p) p.hgVoluntaryFakeAt=CurTime() hg.Fake(p) end
CT.Place() for _,b in ipairs(player.GetBots()) do b:GodEnable() end
function CT.Face(d) local h,a=CT.Host(),CT.Bot(1) h:SetPos(Vector(700,0,-140)) if IsValid(a.FakeRagdoll) then a:Spawn() a:GodEnable() end a:SetPos(Vector(700+(d or 45),0,-140)) a:SetEyeAngles(Angle(0,180,0)) h:SetEyeAngles(Angle(8,0,0)) end
CT.Log("ready", tostring(CT.Host():Alive()))
"@
$bootcl = @"
hook.Add("ShouldDrawLocalPlayer","ct",function() if CT.third then return true end end)
function CT.FP(name, n, step) for i=1,n do timer.Simple(i*step, function() CT.Screen(name.."_"..i) end) end end
function CT.P(n) for _,p in ipairs(player.GetAll()) do if p:Nick():find(n) then return IsValid(p.FakeRagdoll) and p.FakeRagdoll or p end end end
function CT.Around(name, ent, n, step, dist, up, yaws) for i=1,n do timer.Simple(i*step, function() CT.Shot(name.."_"..i, isfunction(ent) and ent() or CT.P(ent), yaws[(i-1)%#yaws+1], dist, up) end) end end
function CT.Key(k, len) RunConsoleCommand("+"..k) timer.Simple(len, function() RunConsoleCommand("-"..k) end) end
"@
function Boot([string]$mode='sandbox'){ Start-Gm $mode; Wait-Gm 100; $lim=(Get-Date).AddSeconds(25); do { Start-Sleep -Milliseconds 700; $r=Invoke-Game sv 'CT.Log("H", IsValid(player.GetHumans()[1]) and player.GetHumans()[1]:Alive())' 0.2 } while("$r" -notmatch 'H true' -and (Get-Date) -lt $lim); Invoke-Game sv $bootsv 0.8; Invoke-Game cl $bootcl 0.1 }
function Shots([string]$name,[int]$cols=4,[int]$w=420){ Montage "${name}_*.jpg" "$sp\$name.jpg" $cols $w }
function Clear-Shots([string]$name){ gci "$gd\${name}_*.jpg" | ri }
$bootcl += "`nfor _,p in ipairs(vgui.GetWorldPanel():GetChildren()) do if p:GetName()=='MCityMOTD' then p:Remove() end end gui.EnableScreenClicker(false)"

function Reload-Cl([string[]]$files){ $c=($files | %{ "CT.Reload('$_')" }) -join ' '; Invoke-Game cl "function CT.Reload(f) local s=file.Read('addons/fractured-main/lua/'..f,'MOD') or file.Read('lua/'..f,'GAME') local e=RunString(s,f,false) if e then CT.Log('RELOADERR',e) end end $c" 0.1 }

function Reload-Sv([string[]]$files){ $c=($files | %{ "CT.Reload('$_')" }) -join ' '; Invoke-Game sv "function CT.Reload(f) local s=file.Read('addons/fractured-main/lua/'..f,'MOD') local e=s and RunString(s,f,false) or (not s and 'nofile') if e then CT.Log('RELOADERR',e) end end $c" 0.1 }

Add-Type -AssemblyName System.Drawing
# ordered sheet: files given in order, cropped to the lower middle
function Strip-Sheet([string[]]$files,[string]$out,[int]$cols,[int]$w){ $h=[int]($w*0.62); $rows=[Math]::Ceiling($files.Count/$cols); $b=New-Object Drawing.Bitmap ($cols*$w),($rows*$h); $gr=[Drawing.Graphics]::FromImage($b); $i=0
 foreach($f in $files){ $im=[Drawing.Image]::FromFile($f); $cw=$im.Width*0.74; $ch=$cw*0.62; $sx=$im.Width*0.1; $sy=$im.Height-$ch; if($sy -lt 0){$sy=0}; $gr.DrawImage($im,(New-Object Drawing.Rectangle (($i%$cols)*$w),([int][Math]::Floor($i/$cols)*$h),$w,$h),(New-Object Drawing.Rectangle ([int]$sx),([int]$sy),([int]$cw),([int]$ch)),[Drawing.GraphicsUnit]::Pixel); $im.Dispose(); $i++ }
 $gr.Dispose(); $b.Save($out,[Drawing.Imaging.ImageFormat]::Jpeg); $b.Dispose(); $out }

function Sheet-Range([string]$tag,[int]$from,[int]$to,[string]$out,[int]$w=480,[int]$cols=8){ $f=gci "$gd\${tag}_*.jpg" | ?{ $_.Length -gt 0 -and [int](($_.BaseName -split '_')[1]) -ge $from -and [int](($_.BaseName -split '_')[1]) -le $to } | sort Name | %{ $_.FullName }; Strip-Sheet $f $out $cols $w }

function Full-Sheet([string]$tag,[string]$out,[int]$w,[int]$cols,[double]$x0=0,[double]$x1=1){ $f=gci "$gd\${tag}_*.jpg" | ?{ $_.Length -gt 0 } | sort Name; $im=[Drawing.Image]::FromFile($f[0].FullName); $sw=[int]($im.Width*($x1-$x0)); $h=[int]($w*$im.Height/$sw); $im.Dispose(); $b=New-Object Drawing.Bitmap ($cols*$w),([int][Math]::Ceiling($f.Count/$cols)*$h); $gr=[Drawing.Graphics]::FromImage($b); $i=0
 foreach($q in $f){ $im=[Drawing.Image]::FromFile($q.FullName); $gr.DrawImage($im,(New-Object Drawing.Rectangle (($i%$cols)*$w),([int][Math]::Floor($i/$cols)*$h),$w,$h),(New-Object Drawing.Rectangle ([int]($im.Width*$x0)),0,$sw,$im.Height),[Drawing.GraphicsUnit]::Pixel); $im.Dispose(); $i++ }
 $gr.Dispose(); $b.Save($out,[Drawing.Imaging.ImageFormat]::Jpeg); $b.Dispose(); $out }

function Film([string]$tag,[string[]]$cls,[string]$fr,[int]$lim=45){ Clear-Shots $tag; $c=($cls | %{ '"'+$_+'"' }) -join ','; $n0=@(gc "$gd\out_cl.txt" | sls "FILM DONE").Count; $sw=[Diagnostics.Stopwatch]::StartNew(); $o=Invoke-Game cl "CT.film(`"$tag`",{$c},{$fr})" 0.3; if("$o" -match 'ERR'){ $o; return }; do { Start-Sleep -Milliseconds 500; $t=@(gc "$gd\out_cl.txt" | sls "FILM DONE").Count } while($t -le $n0 -and $sw.Elapsed.TotalSeconds -lt $lim); "film $([int]$sw.Elapsed.TotalSeconds)s, $((gci "$gd\${tag}_*.jpg").Count) pictures" }
# run server code $act (b = bot, h = host), film the bot: n pictures, every step game-seconds, at time scale ts
function Act([string]$tag,[string]$act,[int]$n=16,[double]$step=0.25,[double]$ts=0.4,[int]$yaw=90,[int]$dist=130,[int]$up=20,[int]$cols=8,[int]$w=240,[bool]$crouch=$false,[double]$x0=0.2,[double]$x1=0.8){
 Clear-Shots $tag
 Invoke-Game sv "game.SetTimeScale(1) CT.duck=$("$crouch".ToLower()) local h,b=CT.Host(),CT.Bot(1) hook.Add('StartCommand','ct_b',function(p,c) if p==CT.Bot(1) then c:ClearMovement() c:SetButtons(CT.duck and IN_DUCK or 0) end end) CT.Bot(2):SetPos(Vector(300,900,-140)) if b:Alive() then b:KillSilent() end for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end timer.Simple(0.15,function() b:Spawn() b:GodDisable() b:SetPos(Vector(900,0,-140)) b:SetEyeAngles(Angle(0,180,0)) b:StripWeapons() b:Give('weapon_hands_sh') end) b:GodDisable() h:SetPos(Vector(500,900,-140))" 1.6 | ?{ $_ -match 'ERR' }
 Invoke-Game cl "for i=0,$($n-1) do timer.Simple(0.03+i*$step,function() CT.Shot(string.format('${tag}_%02d',i),CT.P('Tester1'),$yaw,$dist,$up) end) end" 0
 Invoke-Game sv "game.SetTimeScale($ts) local h,b=CT.Host(),CT.Bot(1) $act" ($n*$step/$ts+0.8)
 Full-Sheet $tag "$sp\$tag.jpg" $w $cols $x0 $x1
}


# the same with the host as the one it happens to, really crouching
function ActH([string]$tag,[string]$act,[int]$n=16,[double]$step=0.25,[double]$ts=0.4,[int]$yaw=90,[int]$dist=120,[int]$up=12,[bool]$crouch=$true,[int]$cols=8,[int]$w=240){
 Clear-Shots $tag
 Invoke-Game sv "game.SetTimeScale(1) local h=CT.Host() for i=1,2 do CT.Bot(i):SetPos(Vector(300,900+i*60,-140)) end if h:Alive() then h:KillSilent() end for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end timer.Simple(0.15,function() h:Spawn() h:GodDisable() h.noSound=nil h:StripWeapons() h:Give('weapon_hands_sh') h:SelectWeapon('weapon_hands_sh') h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(0,180,0)) end)" 0.5 | ?{ $_ -match 'ERR' }
 Invoke-Game cl "CT.third=true for _,p in ipairs(vgui.GetWorldPanel():GetChildren()) do p:SetVisible(false) end RunConsoleCommand('$(if($crouch){'+'}else{'-'})duck') timer.Simple(1.4,function() RunConsoleCommand('-duck') end)" 1.1 | ?{ $_ -match 'ERR' }
 Invoke-Game cl "local l=LocalPlayer() for i=0,$($n-1) do timer.Simple(0.03+i*$step,function() CT.Shot(string.format('${tag}_%02d',i),IsValid(l:GetNWEntity('FakeRagdoll')) and l:GetNWEntity('FakeRagdoll') or l,$yaw,$dist,$up) end) end" 0 | ?{ $_ -match 'ERR' }
 Invoke-Game sv "game.SetTimeScale($ts) local b=CT.Host() local h=CT.Bot(1) CT.Log('$tag crouching',b:Crouching()) $act" ($n*$step/$ts+0.5)
 Full-Sheet $tag "$sp\$tag.jpg" $w $cols 0.2 0.8
}

$kf='function CT.KF(tag,n,step) CT.lg={} for i=0,n-1 do timer.Simple(0.02+i*step,function() CT.Screen(string.format("%s_%02d",tag,i)) end) end local base hook.Add("PostRender","ct_vl",function() if CT.shooting then return end local o,a=EyePos(),EyeAngles() local gp=LocalPlayer():GetPos() local bn=LocalPlayer():GetPos() base=base or {o-gp,a,gp} CT.lg[#CT.lg+1]={CurTime(),o-gp-base[1],a.p-base[2].p,a.r,gp-base[3]} end) timer.Simple(n*step,function() hook.Remove("PostRender","ct_vl") local mx,j,pl,pit,rol,prev=0,0,0,0,0 for _,v in ipairs(CT.lg) do mx=math.max(mx,v[2]:Length()) pl=math.max(pl,v[5]:Length()) pit=math.max(pit,math.abs(v[3])) rol=math.max(rol,math.abs(v[4])) if prev then j=math.max(j,(v[2]-prev[2]):Length()/math.max(v[1]-prev[1],0.001)) end prev=v end local e=CT.lg[#CT.lg] CT.Log(tag,"max move",math.Round(mx,1),"pitch",math.Round(pit,1),"roll",math.Round(rol,1),"fastest u/s",math.Round(j),"end off",math.Round(e[2]:Length(),2),"player moved",math.Round(pl,1),"frames",#CT.lg) end) end'
function FP($tag,$style,$wep,$pre,$pitch=5,$post='h:LegAttack()',$n=10,$step=0.12){ Clear-Shots $tag
 Invoke-Game sv "game.SetTimeScale(1) local h=CT.Host() CT.Bot(1):SetPos(Vector(300,900,-140)) CT.Bot(2):SetPos(Vector(300,960,-140)) if not h:Alive() then h:Spawn() end for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end h:GodEnable() h.noSound=nil h:StripWeapons() h:Give('weapon_hands_sh') h:Give('$wep') h:SelectWeapon('$wep') h:SetPos(Vector(900,0,-140)) h:SetEyeAngles(Angle($pitch,180,0))" 2 | sls ERR
 Invoke-Game sv "game.SetTimeScale(0.4) local h=CT.Host() h:SetEyeAngles(Angle($pitch,180,0)) h.InLegKick=nil h.hgLastKickStyle=$style $pre $post" 0 | sls ERR
 Invoke-Game cl "CT.KF('$tag',$n,$step)" ($n*$step/0.4+0.5) | sls 'max|ERR'; Full-Sheet $tag "$sp\$tag.jpg" 380 5 | out-null }

function Crop([string[]]$fs,[double]$x,[double]$y,[double]$w,[double]$h,[string]$out,[int]$pw=520,[int]$cols=0){ if(-not $cols){$cols=$fs.Count}; $im0=[Drawing.Image]::FromFile($fs[0]); $ph=[int]($pw*($im0.Height*$h)/($im0.Width*$w)); $im0.Dispose(); $b=New-Object Drawing.Bitmap ($pw*$cols),([int][Math]::Ceiling($fs.Count/$cols)*$ph); $gr=[Drawing.Graphics]::FromImage($b); $i=0; foreach($f in $fs){ $im=[Drawing.Image]::FromFile($f); $gr.DrawImage($im,(New-Object Drawing.Rectangle (($i%$cols)*$pw),([int][Math]::Floor($i/$cols)*$ph),$pw,$ph),(New-Object Drawing.Rectangle ([int]($im.Width*$x)),([int]($im.Height*$y)),([int]($im.Width*$w)),([int]($im.Height*$h))),[Drawing.GraphicsUnit]::Pixel); $im.Dispose(); $i++ }; $gr.Dispose(); $b.Save($out,[Drawing.Imaging.ImageFormat]::Jpeg); $b.Dispose(); $out }

function Reload-Wep([string]$cls,[string]$side='cl'){ Invoke-Game $side "local s=file.Read('addons/fractured-main/lua/weapons/$cls.lua','MOD') SWEP={Primary={},Secondary={},Folder='weapons/$cls'} local A=AddCSLuaFile AddCSLuaFile=function() end local e=RunString(s,'weapons/$cls.lua',false) AddCSLuaFile=A if e then CT.Log('RELOADERR',e) else weapons.Register(SWEP,'$cls') end SWEP=nil" 0.2 }
function Reload-Ent([string]$cls,[string]$side){ Invoke-Game $side "local s=file.Read('addons/fractured-main/lua/entities/$cls.lua','MOD') ENT={Folder='entities/$cls'} local A=AddCSLuaFile AddCSLuaFile=function() end local e=RunString(s,'entities/$cls.lua',false) AddCSLuaFile=A if e then CT.Log('RELOADERR',e) else scripted_ents.Register(ENT,'$cls') end ENT=nil" 0.2 }
