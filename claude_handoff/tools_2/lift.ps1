# a ledge to pull people up on: Set-Block model ; Lift-Film tag way
function Set-Block($mdl='models/hunter/blocks/cube4x6x2.mdl'){ Invoke-Game sv "if IsValid(CT.block) then CT.block:Remove() end local e=ents.Create('prop_physics') e:SetModel('$mdl') e:SetPos(Vector(560,-300,-143)) e:Spawn() local mn,mx=e:GetModelBounds() e:SetPos(Vector(560,-300,-143-mn.z)) e:SetAngles(Angle(0,0,0)) e:GetPhysicsObject():EnableMotion(false) CT.block=e CT.top=-143+mx.z-mn.z CT.edge=560+mx.x CT.Log('size',mn,mx,'top',CT.top,'edge',CT.edge)" 0.1 | ?{$_ -ne 'ok'} }
# helper = Tester1 on top, victim = Tester2 below it, turned to it. way 0: whatever comes
function Lift-Go($way=0,$hang=$false){ Invoke-Game sv "hook.Remove('StartCommand','ct_lift') HU=hg.HelpUp HU.force=$way>0 and $way or nil local h,v=CT.LH or CT.Bot(1),CT.LV or CT.Bot(2) for _,p in ipairs({h,v}) do if not p:Alive() or p.organism.otrub or (p.organism.blood or 5000)<4500 then p:Spawn() end if IsValid(p.FakeRagdoll) then hg.FakeUp(p,true) end p:SetHealth(100) p.organism.pain=0 p.organism.otrub=false p.organism.stun=0 p:SetVelocity(-p:GetVelocity()) p:StripWeapons() p:Give('weapon_hands_sh') p:SelectWeapon('weapon_hands_sh') p.hgHelpNext=0 end for _,p in ipairs(player.GetAll()) do --[[ct_spare]] if p~=h and p~=v and not CT.keep then p:SetPos(Vector(760,-600,-140)) end end timer.Simple(0.4,function() h:SetPos(Vector(CT.edge-24,-300,CT.top+1)) h:SetEyeAngles(Angle(60,0,0)) v:SetPos(Vector(CT.edge+18,-300,-142)) v:SetEyeAngles(Angle(-20,180,0)) end) hook.Add('StartCommand','ct_lift',function(p,c) if p==h and not p.hgHelp then c:SetViewAngles(Angle(62,0,0)) p:SetEyeAngles(Angle(62,0,0)) elseif p==v and not p.hgHelp and not IsValid(p.FakeRagdoll) then c:SetViewAngles(Angle(-20,180,0)) p:SetEyeAngles(Angle(-20,180,0)) end end)" 1.1 | sls ERR
 Invoke-Game sv "local h,v=CT.LH or CT.Bot(1),CT.LV or CT.Bot(2) HU.last=nil CT.stages={} local ok=HU.Start(h,v) CT.Log('start',ok,'way',h.hgHelp and h.hgHelp.way,'back',h.hgHelp and h.hgHelp.back) hook.Add('Think','ct_st',function() local o=h.hgHelp if o and CT.stages[#CT.stages]~=o.stage then CT.stages[#CT.stages+1]=o.stage end end)" 0.02 | ?{$_ -ne 'ok'} }
function Lift-End { Invoke-Game sv "local h,v=CT.LH or CT.Bot(1),CT.LV or CT.Bot(2) CT.Log('ended',HU.last,'stages',table.concat(CT.stages,' '),'victim up',not IsValid(v.FakeRagdoll),'z over the top',v:GetPos().z-CT.top,'apart',v:GetPos():Distance(h:GetPos()),'hp',v:Health(),h:Health()) hook.Remove('StartCommand','ct_lift')" 0.05 | ?{$_ -ne 'ok'} }
# n pictures, every $step s, from the side
function Lift-Film($tag,$way=0,$yaw=80,$dist=120,$up=30,$n=15,$step=0.36,$cols=5,$w=400){ Clear-Shots $tag
 Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle(0,90,0)) CT.fov=60 CT.at='Spine1'" 0.05 | sls ERR
 Lift-Go $way
 Invoke-Game cl "for i=1,$n do timer.Simple((i-1)*$step+0.05,function() CT.Shot(string.format('${tag}_%02d',i),CT.b1,$yaw,$dist,$up) end) end" ($n*$step+0.5) | sls ERR
 Lift-End
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }


# through the eyes: $who 'LH' the host pulls, 'LV' the host is pulled
function Lift-Eyes($tag,$who='LH',$n=12,$step=0.45,$cols=4,$w=500){ Clear-Shots $tag
 Invoke-Game sv "CT.LH,CT.LV=nil,nil CT.$who=CT.Host() if '$who'=='LV' then CT.LH=CT.Bot(1) else CT.LV=CT.Bot(2) end" 0.05 | sls ERR
 Lift-Go
 Invoke-Game cl "for i=1,$n do timer.Simple((i-1)*$step+0.05,function() CT.Screen(string.format('${tag}_%02d',i)) end) end" ($n*$step+0.5) | sls ERR
 Lift-End; Invoke-Game sv "CT.LH,CT.LV=nil,nil" 0.05 | sls ERR
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }


# the victim hangs off the edge of the block in the air (a ragdoll held there), then the helper takes them
function Lift-Hang { Invoke-Game sv "hook.Remove('StartCommand','ct_lift') HU=hg.HelpUp HU.force=nil local h,v=CT.LH or CT.Bot(1),CT.LV or CT.Bot(2) for _,p in ipairs({h,v}) do if not p:Alive() then p:Spawn() end if IsValid(p.FakeRagdoll) then hg.FakeUp(p,true) end p.organism.pain=0 p:StripWeapons() p:Give('weapon_hands_sh') p:SelectWeapon('weapon_hands_sh') p.hgHelpNext=0 end for _,p in ipairs(player.GetAll()) do if p~=h and p~=v then p:SetPos(Vector(760,-600,-140)) end end timer.Simple(0.4,function() h:SetPos(Vector(CT.edge-24,-300,CT.top+1)) h:SetEyeAngles(Angle(60,0,0)) v:SetPos(Vector(CT.edge+18,-300,CT.top-78)) v:SetVelocity(-v:GetVelocity()) v:SetEyeAngles(Angle(-20,180,0)) end) timer.Simple(0.43,function() v:SetPos(Vector(CT.edge+18,-300,CT.top-78)) CT.air=v:OnGround() CT.ok=HU.Start(h,v) CT.stages={} hook.Add('Think','ct_st',function() local o=h.hgHelp if o and CT.stages[#CT.stages]~=o.stage then CT.stages[#CT.stages+1]=o.stage end end) end) hook.Add('StartCommand','ct_lift',function(p,c) if p==h and not p.hgHelp then c:SetViewAngles(Angle(62,0,0)) p:SetEyeAngles(Angle(62,0,0)) elseif p==v and not p.hgHelp and not IsValid(p.FakeRagdoll) then c:SetViewAngles(Angle(-20,180,0)) p:SetEyeAngles(Angle(-20,180,0)) end end)" 0.48 | sls ERR
 Invoke-Game sv "local h=CT.LH or CT.Bot(1) CT.Log('start',CT.ok,'in the air',not CT.air,'way',h.hgHelp and h.hgHelp.way)" 0.02 | ?{$_ -ne 'ok'} }
