. "$sp\boot.ps1"
$ff=@"
function CT.W(who) local p=who=='h' and LocalPlayer() or CT.P('Tester1') return p:GetActiveWeapon(),p end
function CT.Do(who,k) local w=CT.W(who) local t=CurTime()
 if k<=4 then w.jabAt=t w.jabKind=k w.jabRight=k%2==0 elseif k==5 then w.upAt=t w.upKind=0 elseif k==6 then w.upAt=t w.upKind=1 elseif k==7 then w.pushAt=t end end
function CT.FF(tag,who,k,n,step,yaw,dist,up) if k>0 then CT.Do(who,k) end for i=0,n-1 do timer.Simple(0.001+i*step,function() local nm=string.format('%s_%d%02d',tag,k,i) if who=='h' then CT.Screen(nm) else CT.Shot(nm,CT.P('Tester1'),yaw,dist,up) end end) end end
"@
function FFSetup(){ Invoke-Game cl $ff 0.05 | sls 'ERR|COMP'
 Invoke-Game sv "game.SetTimeScale(1) hook.Add('StartCommand','ct_b',function(p,c) if p:IsBot() then c:ClearMovement() c:SetButtons(0) end end) local h=CT.Host() if not h:Alive() then h:Spawn() end h:GodEnable() h:SetPos(Vector(900,0,-140)) h:SetEyeAngles(Angle(0,180,0)) CT.Bot(2):SetPos(Vector(300,900,-140)) local b=CT.Bot(1) b:KillSilent() b:Spawn() b:GodEnable() b:SetPos(Vector(760,0,-140)) b:SetEyeAngles(Angle(0,180,0)) for _,p in ipairs{h,b} do p:StripWeapons() p:Give('weapon_hands_sh') p:SelectWeapon('weapon_hands_sh') p:GetActiveWeapon():SetFists(true) end timer.Create('ct_f',0.5,0,function() for _,p in ipairs{h,b} do local w=IsValid(p) and p:GetActiveWeapon() if IsValid(w) and w.SetFists then w:SetFists(true) w:SetNextDown(CurTime()+99) end end end)" 1 | sls ERR }
# who h/b; kinds 0 idle,1-4 punches,5 hook,6 upper,7 push
function FF([string]$tag,[string]$who,[int[]]$kinds,[int]$n=8,[double]$step=0.045,[int]$w=300,[int]$yaw=130,[int]$dist=75,[int]$up=14,[double]$x0=0.15,[double]$x1=0.85){ Clear-Shots $tag
 Invoke-Game sv "game.SetTimeScale(0.15)" 0.1 | sls ERR
 foreach($k in $kinds){ Invoke-Game cl "CT.FF('$tag','$who',$k,$n,$step,$yaw,$dist,$up)" ($n*$step/0.15+0.15) | sls ERR; if($k -ne $kinds[-1]){ Invoke-Game sv "game.SetTimeScale(1)" 0.6 | sls ERR; Invoke-Game sv "game.SetTimeScale(0.15)" 0.05 | sls ERR } }
 Invoke-Game sv "game.SetTimeScale(1)" 0 | sls ERR
 Full-Sheet $tag "$sp\$tag.jpg" $w $n $x0 $x1 | out-null }
# game reads Fractured-main: put the file there and reload it
function Push-Fist { $s=[IO.File]::ReadAllText("$g\lua\homigrad\cl_fist_pose.lua"); $e=[LJ]::Load($s,'fist'); if($e){"COMPILE $e";return}; Copy-Item "$g\lua\homigrad\cl_fist_pose.lua" "$n\lua\homigrad\cl_fist_pose.lua"; Reload-Cl 'homigrad/cl_fist_pose.lua' | sls ERR }
. "$sp\lj.ps1" | Out-Null
$hand=@"
CT.hm=CT.hm or {} if not CT.oAI2 then CT.oAI2=hg.FracHands.AfterIK hg.FracHands.AfterIK=function(q,e) CT.oAI2(q,e) CT.hm[q]={} for _,s in ipairs{'L','R'} do local m=q:GetBoneMatrix(q:LookupBone('ValveBiped.Bip01_'..s..'_Hand')) CT.hm[q][s]={m:GetTranslation(),m:GetAngles()} end end end
hook.Add('PostRender','ct_hand',function() local l=CT.hq CT.hq=nil if not l then return end for _,q in ipairs(l) do local p=q[2] local h=CT.hm[p] and CT.hm[p][q[3]] if not h then CT.Log('no ik for',p) return end
 CT.shooting=true local ha=h[2] local mid=h[1]+ha:Forward()*2.8 local dir=ha:Forward()*q[4][1]+ha:Right()*q[4][2]+ha:Up()*q[4][3] dir:Normalize()
 render.RenderView({origin=mid+dir*13,angles=(-dir):AngleEx(ha:Forward()),x=0,y=0,w=ScrW(),h=ScrH(),fov=50,znear=1,drawviewmodel=false,drawviewer=true,dopostprocess=false})
 CT.shooting=nil local d=render.Capture({format='jpg',x=ScrW()*0.2,y=0,w=ScrW()*0.6,h=ScrH(),quality=85}) if d then file.Write('claude_test/'..q[1]..'.jpg',d) end end end)
function CT.Hands(b) CT.hq={{'hz_0',b,'R',{0,1,0}},{'hz_1',b,'R',{0,0,-1}},{'hz_2',b,'R',{0.2,-1,0}},{'hz_3',b,'R',{0,0.7,-0.7}},{'hz_4',b,'L',{0,1,0}},{'hz_5',b,'L',{0,0,1}},{'hz_6',b,'L',{0.8,0.5,0.3}},{'hz_7',b,'R',{0.9,0,0.1}}} end
"@
function Hands($who='LocalPlayer()'){ Clear-Shots hz; Invoke-Game cl $hand 0.2 | sls 'ERR|no ik'; Invoke-Game cl "CT.Hands($who)" 0.7 | sls 'ERR|no ik'; Full-Sheet hz "$sp\hz.jpg" 360 4 | out-null }

function Put-Text($a,$b){ $a=$a.Replace("`r","").Replace("`n",$script:nl); $b=$b.Replace("`r","").Replace("`n",$script:nl); $c=$script:s.Split([string[]]@($a),'None').Count-1; if($c -ne 1){ $script:miss+="$c x $a" } else { $script:s=$script:s.Replace($a,$b) } }
function Open-Fist { $script:s=[IO.File]::ReadAllText("$g\lua\homigrad\cl_fist_pose.lua"); $script:miss=@(); $script:nl=if($script:s.Contains("`r`n")){"`r`n"}else{"`n"} }
function Save-Fist { if($script:miss.Count){ "MISS $($script:miss)" } else { [IO.File]::WriteAllText("$g\lua\homigrad\cl_fist_pose.lua",$script:s); Push-Fist } }

function Open-Lua($f) { $script:luaf=$f; $script:s=[IO.File]::ReadAllText("$g\$f"); $script:miss=@(); $script:nl=if($script:s.Contains("`r`n")){"`r`n"}else{"`n"} }
function Save-Lua { if($script:miss.Count){ "MISS $($script:miss)"; return }; $e=[LJ]::Load($script:s,'x'); if($e){"COMPILE $e";return}; [IO.File]::WriteAllText("$g\$luaf",$script:s); Copy-Item "$g\$luaf" "$n\$luaf"; Reload-Cl ($luaf.Substring(4).Replace('\','/')) | sls ERR }

# stomps: who h/b, styles; n pictures each over 2.3 kick-times
function ST([string]$tag,[string]$who,[int[]]$styles,[int]$n=9,[double]$step=0.07,[int]$w=210,[string]$wep='weapon_hands_sh',[string]$fists='false',[int]$pitch=68,[int]$yaw=125){ Clear-Shots $tag
 $ent= if($who -eq 'h'){'CT.Host()'}else{'CT.Bot(1)'}
 Invoke-Game sv "timer.Remove('ct_f') game.SetTimeScale(1) local h=$ent if not h:Alive() or IsValid(h.FakeRagdoll) then h:Spawn() end h:GodEnable() h.noSound=nil h:StripWeapons() h:Give('weapon_hands_sh') h:Give('$wep') h:SelectWeapon('$wep') h:SetEyeAngles(Angle($pitch,180,0)) timer.Simple(0.3,function() local w=h:GetActiveWeapon() if w.SetFists then w:SetFists($fists) w:SetNextDown(CurTime()+99) end end)" 1.3 | sls ERR
 foreach($k in $styles){
 Invoke-Game sv "game.SetTimeScale(0.25) local h=$ent h:SetEyeAngles(Angle($pitch,180,0)) h.InLegKick=nil h:LegAttack() h:SetNWInt('hg_KickStyle',$k) CT.Log('anim',h:GetNWString('hg_CustomAnim'),h:GetNWFloat('hg_CustomAnimDelay'))" 0 | sls 'ERR|anim'
 $c= if($who -eq 'h'){"CT.Screen(nm)"}else{"CT.Shot(nm,CT.P('Tester1'),$yaw,105,24)"}
 Invoke-Game cl "for i=0,$($n-1) do timer.Simple(0.05+i*$step,function() local nm=string.format('${tag}_%d%02d',$k,i) $c end) end" ($n*$step/0.25+0.4) | sls ERR
 Invoke-Game sv "game.SetTimeScale(1)" 0.8 | sls ERR }
 Full-Sheet $tag "$sp\$tag.jpg" $w $n 0.18 0.82 | out-null }

$probe2='if not CT.GapOn2 then CT.GapOn2=true CT.Meas=function(p,s) local hb=p:GetBoneMatrix(p:LookupBone("ValveBiped.Bip01_R_Hand")) local m=s.worldModel m:SetupBones() local wb=m:LookupBone("ValveBiped.Bip01_R_Hand") local mm=wb and m:GetBoneMatrix(wb) local st=p:GetNWFloat("hg_CustomAnimStartTime",0) if hb and mm and CurTime()-st<1.9 then local l=(hb:GetTranslation()-mm:GetTranslation()):Length() if l>(CT.GMax or 0) then CT.GMax=l CT.GAt=CurTime()-st end CT.GSum=CT.GSum+l CT.GN=CT.GN+1 end end end local w=CT.P("Tester1"):GetActiveWeapon() if not w.ctg then w.ctg=true local o=w.DrawWorldModel2 w.DrawWorldModel2=function(s,...) local r=o(s,...) CT.Meas(CT.P("Tester1"),s) return r end end CT.GMax=0 CT.GSum=0 CT.GN=0'
function Test-Gap2($label,$who='weapon_sogknife'){
 Invoke-Game sv "for _,p in ipairs(player.GetAll()) do local o=p.organism if o and o.stamina then o.stamina[1]=180 o.stamina.subadd=0 end end CT.Bot(1):SelectWeapon('$who')" 0.8 | sls ERR
 foreach($k in 2,3,8,4){ $p= if($k -eq 4){68}else{5}
 Invoke-Game sv "local h=CT.Bot(1) h:SetEyeAngles(Angle($p,180,0))" 0.5 | sls ERR
 Invoke-Game cl $probe2 0 | sls ERR
 Invoke-Game sv "local h=CT.Bot(1) h.InLegKick=nil h:LegAttack() h:SetNWInt('hg_KickStyle',$k)" 1.9 | sls ERR
 Invoke-Game cl "CT.Log('$label',$k,'max',math.Round(CT.GMax,1),'at',math.Round(CT.GAt or 0,2),'mean',math.Round(CT.GSum/math.max(CT.GN,1),2))" 0.05 | sls $label } }

function HostShot([string]$tag,[string[]]$mdls,[int[]]$yaws=@(180,90,270)){ Clear-Shots $tag; $i=0
 foreach($m in $mdls){ Invoke-Game sv "local h=CT.Host() h:SetModel('$m') h:SetPos(Vector(900,0,-140)) h:SetEyeAngles(Angle(0,180,0)) for i=0,20 do h:SetSubMaterial(i,'') end local f=h:GetModel():find('/f/') and 'female' or 'male' for k,v in ipairs(h:GetMaterials()) do if v:find('players_sheet') or v:find('gloves/pants') then h:SetSubMaterial(k-1,'models/humans/'..f..'/group01/formal') end end" 0.9 | sls ERR
 $j=0; foreach($y in $yaws){ Invoke-Game cl "CT.Shot('${tag}_$i$j',LocalPlayer(),$y,75,14)" 0.15 | sls ERR; $j++ }; $i++ }
 Start-Sleep -Milliseconds 300; Full-Sheet $tag "$sp\$tag.jpg" 330 ($yaws.Count*2) 0.2 0.8 | out-null }

function CamRun([string]$tag,[string]$mdl,[string]$sex,[object[]]$shots){ Clear-Shots $tag
 Invoke-Game sv "local h=CT.Host() h:SetModel('$mdl') h:SetPos(Vector(900,0,-140)) h:SetEyeAngles(Angle(0,180,0)) for i=0,20 do h:SetSubMaterial(i,'') end for k,v in ipairs(h:GetMaterials()) do if v:find('players_sheet') or v:find('gloves/pants') then h:SetSubMaterial(k-1,'models/humans/$sex/group01/formal') end end if IsValid(CT.cam) then CT.cam:Remove() end local c=ents.Create('gmod_cameraprop') CT.cam=c c:SetPos(h:GetPos()+Vector(-75,0,58)) c:Spawn() h:SetViewEntity(c)" 0.8 | sls ERR
 $i=10; foreach($s in $shots){ $yaw=$s[0]; Invoke-Game sv "local h=CT.Host() local a=Angle(4,$yaw,0) CT.cam:SetPos(h:GetPos()+Vector(0,0,58)-a:Forward()*75) CT.cam:SetAngles(a)" 0.35 | sls ERR; Invoke-Game cl "$($s[1]) timer.Simple($($s[2]),function() CT.Screen('${tag}_$i') end)" ([double]$s[2]+0.35) | sls ERR; $i++ }
 Invoke-Game sv "local h=CT.Host() h:SetViewEntity(h) CT.cam:Remove()" 0.4 | sls ERR
 Full-Sheet $tag "$sp\$tag.jpg" 380 5 0.2 0.8 | out-null }

function Clean-Hud { Invoke-Game cl 'for _,p in ipairs(vgui.GetWorldPanel():GetChildren()) do p:SetVisible(false) end gui.EnableScreenClicker(false)' 0.05 | sls ERR }
function Ff2 { Invoke-Game cl @'
function CT.VP(k) local r=k%2==0 and 1 or -1 if k==3 then ViewPunch(Angle(-0.4,3,-3.4)) elseif k==4 then ViewPunch(Angle(2.4,-1.8,3.4)) elseif k==1 then ViewPunch(Angle(-0.9,1.6,-2)) elseif k==2 then ViewPunch(Angle(-0.9,-1.6,3.2)) elseif k==5 then ViewPunch(Angle(0.6,6,3.2)) elseif k==6 then ViewPunch(Angle(2.8,0.8,1)) timer.Simple(0.1,function() ViewPunch(Angle(-6,1.5,2.6)) end) end end
local old=CT.Do function CT.Do(who,k) old(who,k) if who=='h' then CT.VP(k) end end
'@ 0.1 | sls ERR }
function Scene([string]$w){ $x = switch($w){
 'person' { "h:SetPos(Vector(900,0,-140)) b:SetPos(Vector(862,0,-140)) b:SetEyeAngles(Angle(0,0,0))" }
 'guard' { "h:SetPos(Vector(900,0,-140)) b:SetPos(Vector(862,0,-140)) b:SetEyeAngles(Angle(0,0,0)) hook.Add('StartCommand','ct_g',function(p,c) if p==b then c:SetButtons(IN_ATTACK2) end end)" }
 'wall' { "local t=util.TraceLine({start=Vector(900,0,-80),endpos=Vector(-9000,0,-80),mask=MASK_SOLID_BRUSHONLY}) h:SetPos(Vector(t.HitPos.x+30,0,t.HitPos.z-62)) CT.Log('wall',t.HitPos,t.HitNormal)" }
 'crate' { "h:SetPos(Vector(900,0,-140)) local c=ents.Create('prop_physics') c:SetModel('models/props_junk/wood_crate001a.mdl') c:SetPos(Vector(850,0,-82)) c:Spawn() c:GetPhysicsObject():EnableMotion(false) CT.crate=c" }
 default { "h:SetPos(Vector(900,0,-140))" } }
 Invoke-Game sv "game.SetTimeScale(1) hook.Remove('StartCommand','ct_g') if IsValid(CT.crate) then CT.crate:Remove() end local h,b=CT.Host(),CT.Bot(1) b:SetPos(Vector(300,-900,-140)) h:SetEyeAngles(Angle(0,180,0)) $x" 0.5 | sls 'ERR|wall' | %{$_.Line} }
function Scene-Wall([int]$gap){ Invoke-Game sv "game.SetTimeScale(1) if IsValid(CT.crate) then CT.crate:Remove() end local h=CT.Host() local best for _,o in ipairs{Vector(900,0,-80),Vector(300,-900,-80),Vector(300,900,-80),Vector(-1500,-1500,-80)} do for y=0,345,15 do local t=util.TraceLine({start=o,endpos=o+Angle(0,y,0):Forward()*4000,mask=MASK_SOLID_BRUSHONLY}) if t.HitWorld and not t.HitSky and math.abs(t.HitNormal.z)<0.05 and (not best or t.Fraction<best.Fraction) then best=t end end end local p=best.HitPos+best.HitNormal*$gap local d=util.TraceLine({start=p,endpos=p-Vector(0,0,300),mask=MASK_SOLID_BRUSHONLY}) h:SetPos(d.HitPos+Vector(0,0,2)) h:SetEyeAngles(Angle(0,(-best.HitNormal):Angle().y,0)) CT.Log('wall',best.HitPos,best.HitNormal)" 0.6 | sls 'ERR|wall' | %{$_.Line} }
# bot 1 punches (at bot 2, 'air'): seen from outside
function Out([string]$tag,[int[]]$kinds,[bool]$target,[int]$yaw,[int]$n=8,[double]$step=0.05,[int]$w=230){
 $t= if($target){'CT.Bot(2):SetPos(Vector(722,0,-140)) CT.Bot(2):SetEyeAngles(Angle(0,0,0))'}else{'CT.Bot(2):SetPos(Vector(300,900,-140))'}
 Invoke-Game sv "game.SetTimeScale(1) local b=CT.Bot(1) b:SetPos(Vector(760,0,-140)) b:SetEyeAngles(Angle(0,180,0)) CT.Host():SetPos(Vector(740,230,-140)) CT.Host():SetEyeAngles(Angle(0,-90,0)) $t" 0.5 | sls ERR
 FF $tag b $kinds $n $step $w $yaw 95 10 0.15 0.85 }
