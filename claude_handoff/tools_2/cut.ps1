function Know-Bots { Invoke-Game cl "for _,p in player.Iterator() do if p:Nick()=='Tester1' then CT.b1=p elseif p:Nick()=='Tester2' then CT.b2=p end end" 0.05 | sls ERR }
# a blow of a blade on somebody: bot, weapon class, bone, where on it, which way it goes, damage
function Cut-Bot($i,$cls,$bone,$off='Vector(8,0,2)',$dir='Vector(-1,0.6,-0.3)',$dmg=38){ Invoke-Game sv "local b=CT.Bot($i) local w=ents.Create('$cls') w:SetPos(b:GetPos()+Vector(0,0,300)) w:Spawn() w:SetNoDraw(true) local d=DamageInfo() d:SetDamage($dmg) d:SetDamageType(DMG_SLASH) d:SetAttacker(CT.Host()) d:SetInflictor(w) local e=IsValid(b.FakeRagdoll) and b.FakeRagdoll or b local p=e:GetBonePosition(e:LookupBone('ValveBiped.Bip01_$bone'))+$off d:SetDamagePosition(p) local dir=($dir):GetNormalized() d:SetDamageForce(dir*300) local tr=util.TraceLine({start=p-dir*14,endpos=p+dir*14,mask=MASK_SHOT,filter=CT.Host()}) if tr.Entity~=e then CT.Log('MISS',tr.Entity) end e:DispatchTraceAttack(d,tr,dir) SafeRemoveEntityDelayed(w,0.2)" 0.1 | sls 'MISS|ERR' | %{$_.Line} }
function Stand-Bots { Invoke-Game sv "for i=1,2 do local b=CT.Bot(i) b:Spawn() b:SetPos(Vector(800,i==1 and -60 or 90,-140)) b:SetEyeAngles(Angle(0,0,0)) end CT.Host():SetPos(Vector(1000,-260,-140))" 0.8 | sls ERR; Know-Bots }

# across the face / a bare place of somebody: up (along the bone), out (to the front), side, how slanted
function Cut-At($i,$cls,$bone,$up,$side,$front='rt',$slant='0.9',$dmg=30){ Invoke-Game sv "local b=CT.Bot($i) local w=ents.Create('$cls') w:SetPos(b:GetPos()+Vector(0,0,300)) w:Spawn() w:SetNoDraw(true) local e=IsValid(b.FakeRagdoll) and b.FakeRagdoll or b local m=e:GetBoneMatrix(e:LookupBone('ValveBiped.Bip01_$bone')) local a=m:GetAngles() local fw,rt,up=a:Forward(),a:Right(),a:Up() local out=$front local p=m:GetTranslation()+fw*$up+up*$side local dir=(-out+out:Cross(fw)*$slant+fw*-0.35):GetNormalized() local tr=util.TraceLine({start=p+out*9,endpos=p,mask=MASK_SHOT,filter=CT.Host()}) if tr.Entity~=e then CT.Log('MISS',tr.Entity) end local d=DamageInfo() d:SetDamage($dmg) d:SetDamageType(DMG_SLASH) d:SetAttacker(CT.Host()) d:SetInflictor(w) d:SetDamagePosition(tr.HitPos) d:SetDamageForce(dir*300) e:DispatchTraceAttack(d,tr,dir) SafeRemoveEntityDelayed(w,0.2)" 0.06 | sls 'MISS|ERR' | %{$_.Line} }

# a set of big cuts on two unconscious bodies: face, chest, forearm, belly, back of the hand
function Film-Cuts($tag){
. "$my2\foam.ps1" *>$null
Invoke-Game cl "RunConsoleCommand('hg_blood_quality','2') CompileString(file.Read('claude_test/wound.txt','DATA'),'wound')()" 0.3 | sls ERR
Invoke-Game sv "for i=1,2 do local b=CT.Bot(i) if IsValid(b.FakeRagdoll) then hg.FakeUp(b,true) end b:Spawn() b:SetNetVar('Accessories',{}) end" 0.4 | sls ERR
Know-Bots
Lay-Back 1 '760,-420,-140'; Lay-Back 2 '860,-420,-140'
Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle(0,90,0))" 0.05 | sls ERR
Clear-Shots $tag
Cut-At 1 'weapon_hg_machete' 'Head1' 3 1 'rt' 0.9 18
Cut-At 2 'weapon_hg_katana' 'Head1' 5 -1 'rt' -0.9 18
Start-Sleep -Milliseconds 250
Cut-At 1 'weapon_hg_katana' 'Spine2' 2 1 '-rt' 0.9 38
Cut-At 2 'weapon_hg_zweihander' 'Spine2' 0 0 '-rt' -0.6 38
Start-Sleep -Milliseconds 250
Cut-At 1 'weapon_hg_machete' 'R_Forearm' 4 0 'Vector(0,0,1)' 0.9 30
Cut-At 2 'weapon_hg_fireaxe' 'L_Thigh' 8 0 'Vector(0,0,1)' 0.9 30
Invoke-Game cl "timer.Simple(0.2,function() for i=0,5 do CT.Wound('${tag}_0'..(i+1),i,i>=4 and 18 or 24,34) end end) timer.Simple(5,function() for i=0,5 do CT.Wound('${tag}_1'..(i+1),i,i>=4 and 18 or 24,34) end end)" 5.6
if(gci "$gd\${tag}_*.jpg" -ea 0){ Full-Sheet $tag "$my2\$tag.jpg" 660 3 | Out-Null } }


# Throw-Bottle: the host throws one at a bot's bone / a place. $at = Lua giving the place
function Throw-Bottle($at,$from='Vector(960,-60,-140)',$cls='weapon_hg_bottle'){ Invoke-Game sv "local h=CT.Host() if IsValid(h.FakeRagdoll) then hg.FakeUp(h,true) end h:SetPos($from) h:StripWeapons() h:Give('weapon_hands_sh') local w=h:Give('$cls') h:SelectWeapon('$cls') timer.Simple(0.15,function() local at=$at local e=select(1,hg.eye(h,60,hg.GetCurrentCharacter(h))) h:SetEyeAngles((at-e):Angle()) timer.Simple(0.05,function() hg.lastThrowable=nil w:CustomAttack2() local o=hg.lastThrowable if IsValid(o) then local p=o:GetPhysicsObject() p:SetVelocity((at-o:GetPos()):GetNormalized()*1300+Vector(0,0,30)) end end) end)" 0.1 | sls ERR | %{$_.Line} }
function Org-Of($i){ Invoke-Game sv "local b=CT.Bot($i) local o=b.organism local n=0 for _,e in ipairs(o.LodgedEntities or {}) do if e.GlassShard then n=n+1 CT.Log('  shard in',e.LodgedBone) end end CT.Log('bot$i wounds',#(o.wounds or {}),'bleed',math.Round(o.bleed or 0,2),'pain',math.Round(o.pain or 0,1),'shards',n,'blood',math.Round(o.blood),'fake',IsValid(b.FakeRagdoll),'alive',b:Alive(),'hp',b:Health(),'seiz',o.seizureActive)" 0.05 | ?{$_ -ne 'ok'} }

# Face-Film tag: both bots' faces from the front and both sides (follows the head)
function Face-Film($tag,$dist=26){ Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle(0,90,0)) CT.at='Head1' CT.fov=26 for i=1,6 do timer.Simple(i*0.2,function() local e=hg.GetCurrentCharacter(i<4 and CT.b1 or CT.b2) local m=e:GetBoneMatrix(e:LookupBone('ValveBiped.Bip01_Head1')) CT.Shot('${tag}_0'..i,e,m:GetRight():Angle().y+({0,45,-45})[(i-1)%3+1],$dist,5) end) end" 1.6 | sls ERR }

# Tase-Bot i bone: the host shoots the taser at a bone of bot i
function Tase-Bot($i,$bone,$from){ Invoke-Game sv "local h=CT.Host() if IsValid(h.FakeRagdoll) then hg.FakeUp(h,true) end h:SetPos($from) h:StripWeapons() h:Give('weapon_hands_sh') h:Give('weapon_taser') h:SelectWeapon('weapon_taser')" 1.3 | sls ERR
 Invoke-Game sv "local h=CT.Host() local b=hg.GetCurrentCharacter(CT.Bot($i)) local p=b:GetBonePosition(b:LookupBone('ValveBiped.Bip01_$bone'))+Vector(0,0,'$bone'=='Head1' and 3 or 0) local e=select(1,hg.eye(h,60,hg.GetCurrentCharacter(h))) h:SetEyeAngles((p-e):Angle())" 0.35 | sls ERR
 Invoke-Game cl "CT.Key('attack',0.15)" 0.25 | sls ERR }
function Fit-Of($i){ Invoke-Game sv "local b=CT.Bot($i) local o=b.organism local r=b.FakeRagdoll local m=IsValid(r) and hg.Motor and hg.Motor.Get(r) CT.Log('bot$i seizure',o.seizureActive,'motor',m and m.name,'fake',IsValid(r),'alive',b:Alive(),'otrub',o.otrub,'brain',o.brain,'hp',b:Health())" 0.05 | ?{$_ -ne 'ok'} }

function Tase-Bot($i,$bone,$from){ Invoke-Game sv "local h=CT.Host() if IsValid(h.FakeRagdoll) then hg.FakeUp(h,true) end h:SetPos($from) h:StripWeapons() h:Give('weapon_hands_sh') h:Give('weapon_taser') h:SelectWeapon('weapon_taser') local n=0 timer.Create('ct_aim',0.12,16,function() local w=h:GetActiveWeapon() local b=hg.GetCurrentCharacter(CT.Bot($i)) if not w.GetTrace then return end local p=b:GetBonePosition(b:LookupBone('ValveBiped.Bip01_$bone'))+Vector(0,0,'$bone'=='Head1' and 3 or 0) n=n+1 local _,pos,ang=w:GetTrace(true) if n<8 then local e=select(1,hg.eye(h,60,hg.GetCurrentCharacter(h))) h:SetEyeAngles((p-e):Angle()) return end local want=(p-pos):Angle() local e=h:EyeAngles() e.p=e.p+math.AngleDifference(want.p,ang.p)*0.6 e.y=e.y+math.AngleDifference(want.y,ang.y)*0.6 h:SetEyeAngles(e) local t=util.TraceLine({start=pos,endpos=pos+ang:Forward()*220,filter={w},mask=MASK_SHOT}) CT.aimed=tostring(t.Entity)..' group '..t.HitGroup end)" 2.1 | sls ERR
 Invoke-Game cl "CT.Key('attack',0.15)" 0.2 | sls ERR; Invoke-Game sv "CT.Log(CT.aimed)" 0.05 | ?{$_ -ne 'ok'} }
