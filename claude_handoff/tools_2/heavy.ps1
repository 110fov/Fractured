# all the big weapons one after the other in the host's hands: a picture and the numbers
function Heavy-Rest($tag,$yaw,$dist,$up){ Clear-Shots $tag
 Invoke-Game cl "CT.HL={'weapon_hg_sledgehammer','weapon_hg_pickaxe','weapon_hg_fubar','weapon_hg_crowbar','weapon_hg_crovel','weapon_hg_shovel','weapon_bat','weapon_batmetal','weapon_hg_axe','weapon_hg_fireaxe','weapon_hg_mace'} CT.HM={} CT.at='Spine2' CT.fov=60 local n=0 timer.Create('ct_hm',0.02,900,function() local w=LocalPlayer():GetActiveWeapon() if not IsValid(w) or CT.HM[w:GetClass()] or not w.hgSeen then if IsValid(w) and not w.hgSeen then w.hgSeen=CurTime() end return end if CurTime()-w.hgSeen<0.75 then return end local m=hg.MeleeInspect.Measure(w) if not m then return end CT.HM[w:GetClass()]=m local H=hg.FracHands local r,l=H.BoneMat(LocalPlayer(),'ValveBiped.Bip01_R_Hand'),H.BoneMat(LocalPlayer(),'ValveBiped.Bip01_L_Hand') local lp=l:GetTranslation()+l:GetAngles():Forward()*3.4+l:GetAngles():Right()*0.9 m.lp=WorldToLocal(lp,angle_zero,r:GetTranslation(),r:GetAngles()) n=n+1 CT.Shot(string.format('${tag}_%02d',n),LocalPlayer(),$yaw,$dist,$up) end)" 0.05 | sls ERR
 Invoke-Game sv "CT.HL={'weapon_hg_sledgehammer','weapon_hg_pickaxe','weapon_hg_fubar','weapon_hg_crowbar','weapon_hg_crovel','weapon_hg_shovel','weapon_bat','weapon_batmetal','weapon_hg_axe','weapon_hg_fireaxe','weapon_hg_mace'} local h=CT.Host() local i=0 timer.Create('ct_hs',1.15,#CT.HL,function() i=i+1 h:StripWeapons() h:Give(CT.HL[i]) h:SelectWeapon(CT.HL[i]) end)" 14.2 | sls ERR
 Invoke-Game cl "for _,c in ipairs(CT.HL) do local m=CT.HM[c] if m then CT.Log(string.format('%s axis %.2f %.2f %.2f len %.1f back %.1f line %.1f %.1f %.1f left palm at %.1f off %.1f',c,m.axis.x,m.axis.y,m.axis.z,m.len,m.back,m.line.x,m.line.y,m.line.z,(m.lp-m.grip):Dot(m.axis),((m.lp-m.line)-m.axis*(m.lp-m.line):Dot(m.axis)):Length())) else CT.Log(c,'none') end end" 0.1
 Full-Sheet $tag "$my2\$tag.jpg" 460 4 | Out-Null }

# held moments of a swing on the host: $kind full|short, $dirs, $times
function Heavy-Poses($tag,$wep,$kind='full',$dirs="'right','left','over','low'",$times='0,0.45,0.8,1,1.13,1.34',$yaw=-60,$dist=100,$up=10,$w=330){ Clear-Shots $tag
 Invoke-Game sv "local h=CT.Host() if not h:Alive() then h:Spawn() end if IsValid(h.FakeRagdoll) then hg.FakeUp(h,true) end h:SetPos(Vector(560,-120,-143)) h:SetEyeAngles(Angle(0,-90,0)) if not h:HasWeapon('$wep') then h:StripWeapons() h:Give('$wep') end h:SelectWeapon('$wep')" 0.05 | sls ERR
 $n=($dirs -split ',').Count*($times -split ',').Count; $cols=($times -split ',').Count
 $wait=if($script:lastHeavy -eq $wep){0.3}else{1.5}; $script:lastHeavy=$wep
 Invoke-Game cl "RunConsoleCommand('hg_thirdperson','1') CT.at='Spine2' CT.fov=65 local n=0 for _,d in ipairs({$dirs}) do for _,t in ipairs({$times}) do local i=n n=n+1 timer.Simple($wait+i*0.3,function() RunConsoleCommand('heavy_pose_test',d,tostring(t),'$kind') end) timer.Simple($wait+i*0.3+0.25,function() CT.Shot(string.format('${tag}_%02d',i+1),LocalPlayer(),$yaw,$dist,$up) end) end end timer.Simple($wait+n*0.3+0.1,function() RunConsoleCommand('heavy_pose_test','off') end)" ($wait+$n*0.3+0.4) | sls ERR
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }

# a real swing in the host's own eyes (or third person): $key '' | moveright | moveleft | back, $hold seconds the button is held
function Heavy-Live($tag,$wep,$key='',$hold=0.05,$n=10,$step=0.09,$third=0,$cols=5,$w=400,$from=0,$yaw=-60,$dist=100,$up=10){ Clear-Shots $tag
 Invoke-Game sv "local h=CT.Host() if not h:Alive() then h:Spawn() end if IsValid(h.FakeRagdoll) then hg.FakeUp(h,true) end h:SetPos(Vector(560,-120,-143)) h:SetEyeAngles(Angle(0,-90,0)) if h.organism and h.organism.stamina then h.organism.stamina[1]=h.organism.stamina.max or 180 end if not h:HasWeapon('$wep') then h:StripWeapons() h:Give('$wep') end h:SelectWeapon('$wep')" 0.05 | sls ERR
 $wait=if($script:lastHeavy -eq $wep){0.4}else{1.7}; $script:lastHeavy=$wep
 $kd=if($key){"timer.Simple($(if($hold -gt 0.5){0.35}else{0}),function() CT.Key('$key',0.12) end)"}else{''}
 $shot=if($third){"CT.Shot(string.format('${tag}_%02d',i),LocalPlayer(),$yaw,$dist,$up)"}else{"CT.Screen(string.format('${tag}_%02d',i))"}
 Invoke-Game cl "RunConsoleCommand('hg_thirdperson','$third') RunConsoleCommand('heavy_pose_test','off') CT.at='Spine2' CT.fov=65 timer.Simple($wait,function() $kd timer.Simple(0.05,function() CT.Key('attack',$hold) end) end) for i=1,$n do timer.Simple($wait+0.05+$from+i*$step,function() $shot end) end" ($wait+$from+$n*$step+0.5) | sls ERR
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }

function Heavy-Hit($tag,$wep,$key='',$hold=1.4,$film=$false,$dist=46){
 Invoke-Game sv "if not CT.HeavySet then RunString(file.Read('claude_test/heavyhit.txt','DATA'),'heavyhit') end CT.HeavySet('$wep',$dist)" 0.05 | sls ERR
 $wait=if($script:lastHeavy -eq $wep){0.35}else{1.5}; $script:lastHeavy=$wep
 $kd=if($key){"timer.Simple($(if($hold -gt 0.4){0.35}else{0}),function() CT.Key('$key',0.12) end)"}else{''}
 if($film){ Clear-Shots $tag }
 $f=if($film){"for i=1,12 do timer.Simple($wait+$hold-0.1+i*0.1,function() CT.Shot(string.format('${tag}_%02d',i),LocalPlayer(),110,170,24) end) end"}else{''}
 Invoke-Game cl "RunConsoleCommand('hg_thirdperson','$(if($film){1}else{0})') CT.at=nil CT.fov=75 timer.Simple($wait,function() $kd timer.Simple(0.03,function() CT.Key('attack',$hold) end) end) $f" ($wait+$hold+1.3) | sls ERR
 Invoke-Game sv "CT.HeavySay('$tag $wep')" 0.03 | ?{$_ -ne 'ok'}
 if($film){ Full-Sheet $tag "$my2\$tag.jpg" 400 4 | Out-Null } }

# another player does it (bot 1), seen by the host. $keys: IN_ flags held with the button for the first 0.3 s
function Heavy-Bot($tag,$wep,$flag='0',$hold=1.2,$n=15,$step=0.12,$from=1.0,$w=400,$cols=5){ Clear-Shots $tag
 Invoke-Game sv "CT.bk=nil local M=FindMetaTable('Player') CT.isb=CT.isb or M.IsBot M.IsBot=function(p) if CT.bk and p==CT.Bot(1) then return false end return CT.isb(p) end local b=CT.Bot(1) if IsValid(b.FakeRagdoll) or not b:Alive() then if b:Alive() then b:KillSilent() end end b:Spawn() b:StripWeapons() b:Give('$wep') b:SelectWeapon('$wep') b:SetPos(Vector(560,-120,-143)) b:SetEyeAngles(Angle(0,-90,0)) CT.Host():SetPos(Vector(660,-400,-143)) CT.Host():SetEyeAngles((Vector(560,-120,-100)-Vector(660,-400,-80)):Angle()) CT.bk=nil hook.Add('StartCommand','ct_bk',function(p,c) if p~=CT.Bot(1) then return end c:ClearButtons() c:ClearMovement() c:SetViewAngles(Angle(0,-90,0)) local k=CT.bk if k then local t=CurTime()-k.t if t<k.hold then c:AddKey(IN_ATTACK) end if t>0.2 and t<0.4 then c:AddKey(k.flag) end end end) timer.Simple(0.3,function() if not b:HasWeapon('$wep') then b:Give('$wep') end b:SelectWeapon('$wep') end) timer.Simple(1.9,function() CT.bk={t=CurTime(),hold=$hold,flag=$flag} end)" 0.05 | sls ERR
 Know-Bots
 Invoke-Game cl "CT.at='Spine2' CT.fov=65 for i=1,$n do timer.Simple(1.85+$from+i*$step,function() CT.Shot(string.format('${tag}_%02d',i),CT.b1,-60,105,10) end) end" (1.9+$from+$n*$step+0.3) | sls ERR
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }

# short swings one after another: clicks every $gap seconds
function Heavy-Clicks($tag,$wep,$clicks=4,$gap=1.3,$n=20,$step=0.2,$third=1,$w=400,$cols=5){ Clear-Shots $tag
 Invoke-Game sv "local h=CT.Host() if not h:Alive() then h:Spawn() end h:SetPos(Vector(560,-120,-143)) h:SetEyeAngles(Angle(0,-90,0)) CT.Bot(1):SetPos(Vector(1000,-420,-140)) if h.organism and h.organism.stamina then h.organism.stamina[1]=h.organism.stamina.max or 180 end if not h:HasWeapon('$wep') then h:StripWeapons() h:Give('$wep') end h:SelectWeapon('$wep')" 0.05 | sls ERR
 $wait=if($script:lastHeavy -eq $wep){0.4}else{1.7}; $script:lastHeavy=$wep
 $shot=if($third){"CT.Shot(string.format('${tag}_%02d',i),LocalPlayer(),-60,105,10)"}else{"CT.Screen(string.format('${tag}_%02d',i))"}
 Invoke-Game cl "RunConsoleCommand('hg_thirdperson','$third') CT.at='Spine2' CT.fov=65 for i=0,$($clicks-1) do timer.Simple($wait+i*$gap,function() CT.Key('attack',0.05) end) end for i=1,$n do timer.Simple($wait+i*$step,function() $shot end) end" ($wait+$n*$step+0.4) | sls ERR
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }