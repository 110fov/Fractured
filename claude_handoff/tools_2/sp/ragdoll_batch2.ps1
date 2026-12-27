$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; $me='ragdoll'; . "$sp\swarm.ps1"
Enter-Game 1700; if(-not (Test-Lock)){ 'no lock'; return }
Boot | select -Last 1
foreach($f in 'ragdoll_sv','ragdoll_neck','ragdoll_ser','ragdoll_t789'){ Invoke-Game sv ([IO.File]::ReadAllText("$sp\$f.lua")) 0.2 | sls 'ERR|COMP' }
Clean-Hud | Out-Null
$c=@(gc "$gd\out_sv.txt").Count
Invoke-Game sv "for i=0,4 do timer.Simple(i*4.5,function() RT.Side(CT.Bot(1),'s'..(i+1)) end) end" 23 | Out-Null
$arms=@(@('R34','34','wos_mma_standup_back01'),@('L34','-34','wos_mma_standup_back01'))
foreach($x in $arms){ Invoke-Game sv "RT.Arm(CT.Bot(1),'$($x[0]) new',Vector(0,$($x[1]),0),'$($x[2])')" 9 | Out-Null }
Invoke-Game sv "RT.old=scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact=function() end" 0.1 | Out-Null
foreach($x in $arms){ Invoke-Game sv "RT.Arm(CT.Bot(1),'$($x[0]) old',Vector(0,$($x[1]),0),'$($x[2])')" 9 | Out-Null }
Invoke-Game sv "scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact=RT.old" 0.1 | Out-Null
# 6: which drive turns the body
$iso=@"
local bots={CT.Bot(1),CT.Bot(2)}
for i,b in ipairs(bots) do RT.Reset(b,i==2 and Vector(300,900,-140) or nil) b.hg_no_fake_until=nil hg.Fake(b,nil,nil,true) end
timer.Simple(1.5,function() for _,b in ipairs(bots) do RunConsoleCommand('hg_posture_test','decerebrate',b:Nick()) end end)
timer.Simple(5.5,function()
 for _,b in ipairs(bots) do local r=b.FakeRagdoll if IsValid(r) and r.hgTonic then r.hgTonic.ends=CurTime()+90 hg.Euphoria.Stiffen(r,90,0,hg.Tonic.LockBones(b.organism,true)) CT.Log('I',b:Nick(),'phase',r.hgTonic.phase,'euphoria drive',tostring(hg.Euphoria.Get(r)),'motor',hg.Motor.Get(r) and hg.Motor.Get(r).name or 'none') end end
 local think=hook.GetTable().Think local motor,fake=think['hg_body_motor'],think['Fake']
 local steps={{'base'},{'no motor',function() hook.Remove('Think','hg_body_motor') end,function() hook.Add('Think','hg_body_motor',motor) end},{'base'},{'no fake control',function() if fake then hook.Remove('Think','Fake') end end,function() if fake then hook.Add('Think','Fake',fake) end end},{'base'},{'player far',function() RT.fol=hook.GetTable().Think['Fake'] end}}
 local function yaw(r) return (r:GetPhysicsObjectNum(hg.realPhysNum(r,10)):GetPos()-r:GetPhysicsObjectNum(0):GetPos()):Angle().y end
 for n,s in ipairs(steps) do timer.Simple(1+(n-1)*5,function() if s[2] then s[2]() end local was={} timer.Simple(1,function() for i,b in ipairs(bots) do if IsValid(b.FakeRagdoll) then was[i]=yaw(b.FakeRagdoll) end end end)
  timer.Simple(4.8,function() for i,b in ipairs(bots) do if was[i] and IsValid(b.FakeRagdoll) then CT.Log('I',s[1],i,math.Round(math.AngleDifference(yaw(b.FakeRagdoll),was[i])/3.8,2),b.FakeRagdoll.hgTonic and b.FakeRagdoll.hgTonic.phase or 'none') end end if s[3] then s[3]() end end) end) end
 CT.Log('I hooks',motor~=nil,fake~=nil) end)
"@
Invoke-Game sv $iso 37 | sls 'ERR|COMP'
gc "$gd\out_sv.txt" | select -Skip $c | Out-String -Width 400 | Set-Content "$sp\ragdoll_batch2_out.txt"
# films, small
Act rside "RT.Side(b,'film')" 8 0.35 1 40 130 40 | Out-Null; Full-Sheet rside "$sp\ragdoll_side.jpg" 240 8 | Out-Null
Act rarm "RT.Arm(b,'film',Vector(0,34,0),'wos_mma_standup_back01')" 8 0.6 1 40 130 40 | Out-Null; Full-Sheet rarm "$sp\ragdoll_arm.jpg" 240 8 | Out-Null
'errors:'; Get-Errors | sls -NotMatch 'blocked|ARC9' | select -Last 4
gc "$sp\ragdoll_batch2_out.txt" | sls '^(V.* (0.5|3) |R |I)'
Leave-Game | select -Last 1
