
local vecZero = Vector(0, 0, 0)
local vector_up = Vector(0, 0, 1)
local angZero = Angle(0, 0, 0)
local shadowparams = {}

--[[
local ply = Entity(1)
local tbl = {}
for i = 0,ply:GetBoneCount()-1 do
	local physbone = ply:TranslateBoneToPhysBone(i)
	if physbone != -1 and not tbl[physbone] then
		tbl[physbone] = ply:GetBoneName(i)
	end
end
for i,bon in ipairs(tbl) do
	print("["..i.."] = "..'"'..bon..'"'..",")
end
]]

local defaultBones = {
	[0] = "ValveBiped.Bip01_Pelvis",
	[1] = "ValveBiped.Bip01_Spine2",
	[2] = "ValveBiped.Bip01_R_UpperArm",
	[3] = "ValveBiped.Bip01_L_UpperArm",
	[4] = "ValveBiped.Bip01_L_Forearm",
	[5] = "ValveBiped.Bip01_L_Hand",
	[6] = "ValveBiped.Bip01_R_Forearm",
	[7] = "ValveBiped.Bip01_R_Hand",
	[8] = "ValveBiped.Bip01_R_Thigh",
	[9] = "ValveBiped.Bip01_R_Calf",
	[10] = "ValveBiped.Bip01_Head1",
	[11] = "ValveBiped.Bip01_L_Thigh",
	[12] = "ValveBiped.Bip01_L_Calf",
	[13] = "ValveBiped.Bip01_L_Foot",
	[14] = "ValveBiped.Bip01_R_Foot",
}

local right_arm = {
	["ValveBiped.Bip01_R_UpperArm"] = true,
	["ValveBiped.Bip01_R_Forearm"] = true,
	["ValveBiped.Bip01_R_Hand"] = true,
}

local left_arm = {
	["ValveBiped.Bip01_L_UpperArm"] = true,
	["ValveBiped.Bip01_L_Forearm"] = true,
	["ValveBiped.Bip01_L_Hand"] = true,
}

hg.cachedmodels = hg.cachedmodels or {}

local function realPhysNum(ragdoll, physNumber)
	local bone = defaultBones[physNumber]
	local model = ragdoll:GetModel()
	
	if hg.cachedmodels[model] and hg.cachedmodels[model][bone] then
		return hg.cachedmodels[model][bone]
	else
		hg.cacheModel(ragdoll)
		
		return hg.cachedmodels[model] and hg.cachedmodels[model][bone] or 0
	end
end


hg.realPhysNum = realPhysNum
local oldtime
function hg.ShadowControl(ragdoll, physNumber, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp)
	physNumber = realPhysNum(ragdoll, physNumber) or 0
	local phys = ragdoll:GetPhysicsObjectNum(physNumber)

	shadowparams.secondstoarrive = ss
	shadowparams.angle = ang
	shadowparams.maxangular = maxang and maxang * (ragdoll.power or 1)-- * (hg.IdealMassPlayer[physNumber] and hg.IdealMassPlayer[physNumber] / phys:GetMass() or 0)
	shadowparams.maxangulardamp = maxangdamp
	shadowparams.pos = pos
	shadowparams.maxspeed = maxspeed and maxspeed * (ragdoll.power or 1)
	shadowparams.maxspeeddamp = maxspeeddamp
	shadowparams.dampfactor = 0.9

	phys:Wake()
	phys:ComputeShadowControl(shadowparams)
end

local shadowControl = hg.ShadowControl

-- Clear the arm shadow controls when the leg-control (Ctrl) mode starts. The
-- arm controllers persist their last target, so merely not calling them would
-- leave the arms stretched toward the old aim point.
local function ReleaseFakeArms(rag)
	if not IsValid(rag) then return end
	local release = {
		secondstoarrive = 0.01,
		maxangular = 0,
		maxangulardamp = 0,
		maxspeed = 0,
		maxspeeddamp = 0,
		teleportdistance = 0,
	}
	for _, n in ipairs({ 2, 3, 4, 5, 6, 7 }) do
		local phys = rag:GetPhysicsObjectNum(realPhysNum(rag, n))
		if IsValid(phys) then
			release.pos = phys:GetPos()
			release.angle = phys:GetAngles()
			phys:ComputeShadowControl(release)
			phys:Wake()
		end
	end
end

hook.Add("Fake", "Contorl", function(ply, ragdoll)
	ragdoll.cooldownLH = 0
	ragdoll.cooldownRH = 0
	-- leg kick state
	ragdoll.leftKickStartTime = 0
	ragdoll.rightKickStartTime = 0
	ragdoll.leftKickDamageDealt = false
	ragdoll.rightKickDamageDealt = false
	ragdoll.kickCooldownEnd = 0
	ragdoll.hgLeftLegOut = false
	ragdoll.hgRightLegOut = false
end)

local att, trace, ent

local tr = {
	filter = {}
}

local hg_fake_stamina = CreateConVar("hg_fake_stamina", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Enables stamina when ragdolled", 0, 1)

local util_TraceLine, util_TraceHull = util.TraceLine, util.TraceHull
local game_GetWorld = game.GetWorld
local ang, ang2, ang3 = Angle(0, 0, 0), Angle(0, 0, 0),  Angle(0, 0, 0)
local spine, time, rhand, lhand

local height = Vector(0, 0, 72) --28 eye level if crouched
local util_PointContents, bit_band, hook_Run = util.PointContents, bit.band, hook.Run
local forceArm = 600
local forceArm_dump = 450

local models_female = {
	["models/player/group01/female_01.mdl"] = true,
	["models/player/group01/female_02.mdl"] = true,
	["models/player/group01/female_03.mdl"] = true,
	["models/player/group01/female_04.mdl"] = true,
	["models/player/group01/female_05.mdl"] = true,
	["models/player/group01/female_06.mdl"] = true,
	["models/player/group03/female_01.mdl"] = true,
	["models/player/group03/female_02.mdl"] = true,
	["models/player/group03/female_03.mdl"] = true,
	["models/player/group03/female_04.mdl"] = true,
	["models/player/group03/female_05.mdl"] = true,
	["models/player/group03/police_fem.mdl"] = true
}

local vector_zero = Vector(0,0,0)
local vector_usehull = Vector(6, 6, 6)

local hg_shitty_fake = CreateConVar("hg_shitty_fake", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY, "enable shitty fake", 0, 1)

local speedupbones = {
	["ValveBiped.Bip01_L_Foot"] = true,
	["ValveBiped.Bip01_R_Foot"] = true,
}

local vecfive = Vector(5,5,5)

--\\ Ragdoll leg kicks (ported from the old meleecity controller)
-- LMB + Ctrl kicks with the left leg, RMB + Ctrl with the right one. The leg
-- is held extended while the keys are held, deals damage once per kick on a
-- short window, and the ragdoll cannot kick again until the cooldown ends.
local forceKick = 900
local forceKick_dump = 600
local kickDamage = 12
local allowFakeKick = true

local fakeKickSounds = {
	"homigrad/fakekick/fakekick1.mp3",
	"homigrad/fakekick/fakekick2.mp3",
}

local function playFakeKickSound(ragdoll, isLeft)
	if not IsValid(ragdoll) then return end
	local snd = fakeKickSounds[math.random(#fakeKickSounds)]
	ragdoll:EmitSound(snd, 52, math.random(96, 104), 0.55)
end

-- Swing a door open away from the kicking body. Plain Fire("open") has no
-- activator, so a prop_door_rotating can swing into the kicker's face;
-- openawayfrom (named-entity trick) always opens it the correct way.
local function openDoorFromKick(door, referenceEnt)
	if not IsValid(door) then return end

	local class = door:GetClass()

	if class == "prop_door_rotating" and IsValid(referenceEnt) then
		-- Use a temporary marker at the kicker's body position. The
		-- openawayfrom input opens the door away from that marker, so the
		-- door swings forward instead of back into the player. Do not rename
		-- the ragdoll/player: the old name trick could leave the reference
		-- on the wrong side and the door came back into the kicker.
		local marker = ents.Create("info_target")
		if IsValid(marker) then
			marker:SetPos(referenceEnt:GetPos())
			marker:Spawn()
			marker:SetName("hg_kickdoor" .. marker:EntIndex())
			door:Fire("openawayfrom", marker:GetName(), 0, marker, marker)
			timer.Simple(0.2, function()
				if IsValid(marker) then marker:Remove() end
			end)
		else
			door:Fire("open", "", 0)
		end
	else
		door:Fire("open", "", 0)
	end
end

local function findKickTarget(ragdoll, ply, startPos, dir)
	-- The foot trace can miss a player whose animated leg has already clipped
	-- through them, or when only the calf (not the foot physics object) makes
	-- contact. Find the closest standing/faked body in a short capsule in
	-- front of the foot as a fallback.
	local best, bestDist
	for _, ent in ipairs(player.GetAll()) do
		if not IsValid(ent) or ent == ply or not ent:Alive() then continue end
		local body = ent
		if IsValid(ent.FakeRagdoll) then body = ent.FakeRagdoll end
		local center = body:WorldSpaceCenter()
		local to = center - startPos
		local along = to:Dot(dir)
		if along < -8 or along > 62 then continue end
		local closest = startPos + dir * math.max(along, 0)
		local d = closest:DistToSqr(center)
		if d > 34 * 34 then continue end
		if not bestDist or d < bestDist then
			best, bestDist = ent, d
		end
	end
	return best
end

local function doKickDamage(ragdoll, footBone, ply, kickForce)
	local foot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, footBone))
	if not IsValid(foot) then return end

	local footPos = foot:GetPos()
	local footAng = foot:GetAngles()
	local dir = footAng:Forward()

	local tr = {}
	tr.start = footPos
	tr.endpos = footPos + dir * 25 + footAng:Up() * 10
	tr.filter = {ragdoll, ply}
	tr.mins = Vector(-3, -3, -3)
	tr.maxs = Vector(3, 3, 3)
	local trace = util.TraceHull(tr)

	-- If the hull trace did not hit a living body, use the capsule fallback.
	if not (trace.Hit and IsValid(trace.Entity)
		and (trace.Entity:IsPlayer() or trace.Entity:IsRagdoll() or trace.Entity:IsNPC())) then
		local target = findKickTarget(ragdoll, ply, footPos, dir)
		if IsValid(target) then
			trace.Hit = true
			trace.Entity = target
			trace.HitPos = target:WorldSpaceCenter()
			trace.HitNormal = -dir
			trace.PhysicsBone = -1
		end
	end

	if trace.Hit and IsValid(trace.Entity) then
		local ent = trace.Entity

		-- Doors: the trace reaches past the foot, so the ragdoll often never
		-- physically touches the door. Open it straight from the kick.
		if hgIsDoor(ent) then
			if (ent.hgKickOpenCd or 0) < time then
				ent.hgKickOpenCd = time + 1
				openDoorFromKick(ent, ply or ragdoll)

				local surf = util.GetSurfaceData(trace.SurfaceProps or 0)
				local impact = surf and (surf.impactHardSound or surf.impactSoftSound)
				if impact and impact ~= "" then
					sound.Play(impact, trace.HitPos, 70, math.random(95, 110), 0.9)
				end
			end

			ragdoll.kickCooldownEnd = time + 1

			return true
		end

		local dmginfo = DamageInfo()
		dmginfo:SetDamage(kickDamage)
		dmginfo:SetAttacker(ply)
		dmginfo:SetInflictor(ragdoll)
		dmginfo:SetDamageType(DMG_CLUB)
		dmginfo:SetDamageForce(footAng:Forward() * kickForce * 15)
		dmginfo:SetDamagePosition(trace.HitPos)

		ent:TakeDamageInfo(dmginfo)

		-- Make the ragdoll react at the limb that was actually hit instead of
		-- always shoving the torso.
		if ent:IsRagdoll() then
			local hitPhysBone = trace.PhysicsBone
			local hitPhys = (type(hitPhysBone) == "number" and hitPhysBone >= 0) and ent:GetPhysicsObjectNum(hitPhysBone) or nil
			if not IsValid(hitPhys) then hitPhys = ent:GetPhysicsObject() end
			if IsValid(hitPhys) then
				hitPhys:ApplyForceOffset(footAng:Forward() * kickForce * 2, trace.HitPos)
			end
		end

		-- 90% chance to force whoever is being kicked into the ragdoll/fake state.
		local victim = ent:IsPlayer() and ent or (ent:IsRagdoll() and hg.RagdollOwner(ent)) or nil
		if IsValid(victim) and victim:IsPlayer() and victim:Alive() and not IsValid(victim.FakeRagdoll) and math.random() < 0.9 then
			hg.Fake(victim)
		end

		-- Air kicks carry the attacker's momentum into the victim. Apply a
		-- real launch after the body has been faked so the legs no longer
		-- just phase through and leave them standing.
		local airKick = not ragdoll:IsOnGround()
		local momentum = math.max(ply and ply:GetVelocity():Length() or 0, ragdoll:GetVelocity():Length())
		local launchMul = (airKick and (1.8 + math.Clamp(momentum / 300, 0, 1.4)) or 1.25)
		if IsValid(victim) and victim:IsPlayer() and victim:Alive() then
			if IsValid(victim.FakeRagdoll) then
				local launchDir = (dir + vector_up * (airKick and 0.22 or 0.05)):GetNormalized()
				local vphys = victim.FakeRagdoll:GetPhysicsObject()
				if IsValid(vphys) then
					vphys:ApplyForceCenter(launchDir * vphys:GetMass() * 520 * launchMul)
					vphys:SetVelocity(vphys:GetVelocity() + launchDir * 180 * launchMul)
				end
			else
				hg.AddForceRag(victim, 0, (dir + vector_up * 0.12):GetNormalized() * 2400 * launchMul, 0.35)
			end
		end

		local harm = dmginfo:GetDamage() / 100
		local hitgroup = (footBone == 13) and HITGROUP_LEFTLEG or HITGROUP_RIGHTLEG
		hook.Run("HomigradDamage", ent, dmginfo, hitgroup, ent, harm)

		ragdoll.kickCooldownEnd = time + 2

		if ent:IsPlayer() or ent:IsRagdoll() or ent:IsNPC() then
			ragdoll:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 70, math.random(92, 108))
		else
			local surf = util.GetSurfaceData(trace.SurfaceProps or 0)
			local impact = surf and (surf.impactHardSound or surf.impactSoftSound)
			if impact and impact ~= "" then
				sound.Play(impact, trace.HitPos, 65, math.random(95, 110), 0.8)
			end
		end

		if ent:IsPlayer() or ent:IsNPC() then
			local effectdata = EffectData()
			effectdata:SetOrigin(trace.HitPos)
			effectdata:SetNormal(trace.HitNormal)
			util.Effect("BloodImpact", effectdata)
		end

		return true
	end
	return false
end
--//

local player_GetHumans = player.GetHumans

hook.Add("Think", "Fake", function()
	hg.humans_cached = player_GetHumans()

	//for ply, ragdoll in pairs(hg.ragdollFake) do
	for i, ply in player.Iterator() do
		local ragdoll = hg.ragdollFake[ply]//ply.FakeRagdoll
		if not IsValid(ragdoll) then
			//hg.ragdollFake[ply] = nil
			continue
		end

		local torso = ragdoll:LookupBone("ValveBiped.Bip01_Spine2")
		if torso then
			local torsopos, ang = ragdoll:GetBonePosition(torso)

			if IsValid(ragdoll.bull) and (ragdoll.bull.lastposset or 0) < CurTime() then
				ragdoll.bull.lastposset = CurTime() + 0.5
				
				ragdoll.bull:SetPos(torsopos + vector_up * 5)
				--ragdoll.bull:Remove()
				--if ply.FakeRagdoll == ragdoll then ply:SetPos(ragdoll:GetPos()) end
			end
		end

		-- The getup / WWE animation modules own the ragdoll's bones. Keep this
		-- guard before CanControlFake: leg-artery/choke hooks can return false
		-- and would otherwise skip the pin/clocks too.
		if IsValid(ragdoll.AnimModule) or (ply.WWE_HoldDownUntil or 0) > CurTime() then
			-- Keep the fake-control clock fresh: a multi-second getup must not
			-- produce one huge dtime spike when normal fake control resumes
			-- after a failed getup.
			ragdoll.lastCallTime = SysTime()
			ragdoll.dtime = 0.015
			if ragdoll == ply.FakeRagdoll then hg.SetFreemove(ply, false) end
			local headBone = ragdoll:LookupBone("ValveBiped.Bip01_Head1")
			local headMatrix = headBone and ragdoll:GetBoneMatrix(headBone)
			if headMatrix and not ply:InVehicle() then
				ply:SetPos(headMatrix:GetTranslation())
				ply:SetVelocity(Vector(0, 0, 0))
			end
			continue
		end

		if hook_Run("CanControlFake", ply, ragdoll) ~= nil then
			ply.lastFake = 0
			//ply:SetNetVar("lastFake",0)
			continue
		end

		ragdoll.dtime = (SysTime() - (ragdoll.lastCallTime or SysTime())) * game.GetTimeScale()
		ragdoll.lastCallTime = SysTime()

		local vellen = ragdoll:GetPhysicsObject():GetVelocity():Length()

		local org = ply.organism
		local wep = ply:GetActiveWeapon()
		local legControl = ply:KeyDown(IN_DUCK)

		-- Ctrl = fake leg control/kicks. Release and stop driving the arms:
		-- otherwise the arm shadow targets keep the arms stretched out.
		if legControl then
			if not ragdoll.hgCtrlArmsReleased then
				ragdoll.hgCtrlArmsReleased = true
				ReleaseFakeArms(ragdoll)
			end
		else
			ragdoll.hgCtrlArmsReleased = nil
		end

		-- Decapitated fake bodies must not keep being posed to the standing
		-- player bones; that is what made the headless body levitate. Let the
		-- ragdoll physics take over and leave the corpse to the head-amp
		-- convulsion.
		if org and org.headamputated then
			continue
		end

		local tr = {}
		tr.start = ply:GetPos()
		tr.endpos = ply:GetPos() - vector_up * 10
		tr.filter = {ply,ragdoll}
		local tracehuy = util.TraceLine(tr)
		
		local power = org.pain and ((org.pain > 50 or org.blood < 2900 or org.o2[1] < 5) and 0.3) or ((org.pain > 20 or org.blood < 4200 or org.o2[1] < 10) and 0.5) or 1
		power = power * org.consciousness
		ragdoll.power = power

		local inmove = false
		
		local ragdollcombat = hg.RagdollCombatInUse(ply)
		if !ragdollcombat and ragdoll == ply.FakeRagdoll then
			hg.SetFreemove(ply, false)
		end

		if ((org.lightstun or 0) < CurTime()) and (tracehuy.Hit or ply.FakeRagdoll ~= ragdoll) and (tonumber(org.spine1) or 0) < (hg.organism.fake_spine1 or 1) and org.canmove and ((ply.lastFake and (ply.lastFake) > CurTime()) or ply.FakeRagdoll ~= ragdoll) and !ply.jumpedfake then
			local power = 1
			inmove = true
			
			local ragbonecount = ragdoll:GetPhysicsObjectCount()
			for i = 0, ragbonecount - 1 do
				local bone = ragdoll:TranslatePhysBoneToBone(i)
				local bonepos, boneang = ply:GetBonePosition(bone)
				if bonepos and boneang then
					local physobj = ragdoll:GetPhysicsObjectNum(i)
					local mass = physobj:GetMass() / 5
					
					local name = ragdoll:GetBoneName(bone)

					if IsValid(physobj) then
						local bone_impulse = ply.HitBones and ply.HitBones[bonename] or CurTime()
						local amt_impulse = (2 - math.Clamp(bone_impulse - CurTime(),0,2)) / 2
						
						local p = {}
						p.secondstoarrive = 0.01
						p.pos = bonepos
						p.angle = boneang
						p.maxangular = 250 * (ragdollcombat and 1 or 0.25) * mass * power * amt_impulse
						p.maxangulardamp = 100 * (ragdollcombat and 1 or 0.75) * mass * power * amt_impulse
						p.maxspeed = 250 * (ragdollcombat and 1 or 0.25) * mass * power * amt_impulse
						p.maxspeeddamp = 100 * (ragdollcombat and 1 or 0.75) * mass * amt_impulse
						p.teleportdistance = 0

						physobj:Wake()
						
						if hg.RagdollCombatInUse(ply) and ply:KeyDown(IN_JUMP) then
							if !ply.jumpedfake then
								ply.jumpedfake = true

								physobj:ApplyForceCenter(vector_up * 15000)
							end
						else
							ply.jumpedfake = nil
							physobj:ComputeShadowControl(p)
						end
					end
				end
			end

			if ply.FakeRagdoll ~= ragdoll then continue end
		elseif ply:Alive() then			
			local pos = ragdoll:GetBoneMatrix(ragdoll:LookupBone("ValveBiped.Bip01_Head1")):GetTranslation()		
			
			if !ply:KeyDown(IN_JUMP) then
				ply.jumpedfake = nil
			end

			if ragdollcombat then
				hg.SetFreemove(ply, true)
			end

			if ply:InVehicle() then
				ply:SetPos(vector_origin)
			else
				ply:SetPos(pos)
				--ply:SetVelocity(vector_origin)
			end
		end

		local angles = ply:EyeAngles()
		local att = ragdoll:GetAttachment(ragdoll:LookupAttachment("eyes"))
		--ragdoll:SetFlexWeight(9, 0)
		local vecpos = angles:Forward() * 10000
		local dist = (angles:Forward() * 10000):Distance(vecpos)
		local distmod = math.Clamp(1 - (dist / 20000), 0.35, 1)
		local lookat = LerpVector(distmod, att.Ang:Forward() * 10000, vecpos)
		local LocalPos, LocalAng = WorldToLocal(lookat, angles, att.Pos, att.Ang)
		LocalAng[1] = math.Clamp(LocalAng[1], -30, 30)
		LocalAng[2] = math.Clamp(LocalAng[2], -30, 30)
		
		if ragdoll.organism and not ragdoll.organism.otrub then
			ragdoll.LastAng = LocalAng
		else
			LocalAng = ragdoll.LastAng or LocalAng
		end

		ragdoll:SetEyeTarget(LocalAng:Forward() * 10000)

		local model = ragdoll:GetModel()
		ang:Set(angles)
		
		if ishgweapon(wep) and !wep:IsPistolHoldType() then
			ang:RotateAroundAxis(ang:Up(), 30)
		end

		if (!ply:InVehicle() && (ply:KeyDown(IN_USE) || ((ishgweapon(wep)) && (ply:KeyDown(IN_ATTACK2) || (wep.IsResting and wep:IsResting()))) || (wep.ismelee && (ply:KeyDown(IN_ATTACK2) || ply:KeyDown(IN_ATTACK))))) || (ply:InVehicle() && not ply:KeyDown(IN_USE)) or ragdollcombat then
			if org.canmove and (!((ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT)) and ragdoll:IsOnFire()) or ply:InVehicle()) then
				local angl = angZero
				angl:Set(ang)
				if ply:KeyDown(IN_DUCK) then
					angl:RotateAroundAxis(angl:Right(), ishgweapon(wep) and 30 or 30)
				end
				--angl:RotateAroundAxis(angl:Right(), -90)
				angl:RotateAroundAxis(angl:Forward(), 90)
				angl:RotateAroundAxis(angl:Up(), 90)
				angl:RotateAroundAxis(angl:Forward(), ishgweapon(wep) and not wep:IsPistolHoldType() and 120 or 180)
				angl:RotateAroundAxis(angl:Up(), ishgweapon(wep) and wep:IsResting() and 50 - ply:EyeAngles().p or 0)
				shadowControl(ragdoll, 1, 0.1, angl, 80, 20)
			end

			if org.canmovehead then
				--ang2 = Angle(-90,ang[2] - 90,0)
				local angl = angZero
				angl:Set(ang)
				if ply:KeyDown(IN_DUCK) then
					angl:RotateAroundAxis(angl:Right(), -90)
				end
				angl:RotateAroundAxis(angl:Forward(), 90)
				angl:RotateAroundAxis(angl:Up(), 90)
				shadowControl(ragdoll, 10, 0.1, angl, 100, 60) --,Vector(0,0,0),1000,1000)	
			end
		end

		spine = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,1))
		rhand = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,7))
		lhand = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,5))
		ang = spine:GetAngles()

		local angles2 = -(-angles)
		angles2:RotateAroundAxis(angles2:Right(),30)

		local forward = ply:KeyDown(IN_FORWARD)
		local back = ply:KeyDown(IN_BACK)
		time = CurTime()
		
		-- Wound grabbing while faked removed on request: the fake body no
		-- longer reaches for / clamps onto the last wound on its own. The
		-- manual hand grab (ConsLH/ConsRH) is still the default behaviour.
		
		if not wep.RagdollFunc then
			local force = math.max(1 - org.larm / 1.3, 0)
			if not legControl and (!IsValid(ragdoll.ConsLH) and (ply:KeyDown(IN_ATTACK) and !ishgweapon(wep)) or (((ishgweapon(wep) and (!wep:IsResting() or ply:KeyDown(IN_FORWARD) or ply:KeyDown(IN_BACK))) or wep.ismelee2) and (ply:KeyDown(IN_USE) or ply:KeyDown(IN_ATTACK2)))) then// || ply:InVehicle() then
				if org.canmove then
					//if !ply:InVehicle() then
						ang2:Set(angles)
						local lower = (ishgweapon(wep) and (ply:KeyDown(IN_USE) or ply:KeyDown(IN_ATTACK2)))
						ang2:RotateAroundAxis(angles:Right(), lower and -20 or 0)
						ang2:RotateAroundAxis(angles:Up(), lower and 20 or 10)
						ang2:RotateAroundAxis(angles:Forward(), -45)
						

						shadowControl(ragdoll, 3, 0.002, ang2, forceArm * force, forceArm_dump)
						shadowControl(ragdoll, 4, 0.002, ang2, forceArm * force, forceArm_dump)
						ang2:RotateAroundAxis(ang2:Forward(), 135)
						ang2:RotateAroundAxis(ang2:Up(), 20)
						shadowControl(ragdoll, 5, 0.001, ang2, forceArm * 2, forceArm_dump, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,5)):GetPos() + ang2:Forward() * 15 + ((vellen > 150 and ragdoll:GetPhysicsObject():GetVelocity() / 224) or vector_zero), 500, 50)
						if ply:WaterLevel() == 1 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,5)):GetPos(), 5, 0) end
					/*else
						ang2:Set(angles)
						ang2:RotateAroundAxis(angles:Up(), 0)
						ang2:RotateAroundAxis(angles:Right(), 0)
						ang2:RotateAroundAxis(angles:Forward(), -0)
						shadowControl(ragdoll, 5, 0.001, ang2, forceArm * 2, forceArm_dump * 2, ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_L_Hand")):GetTranslation() + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Up() * 4 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Forward() * -3 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Right() * 5 + ragdoll:GetVelocity() / 20, 5550, 1550)
					end*/
				end
			end

			local on_ground = util.TraceLine({
					start = spine:GetPos(),
					endpos = spine:GetPos() - vector_up * 58,
					filter = {ply, ragdoll},
					mask = MASK_SOLID,
				}).Hit
			
			if forward then
				if IsValid(ragdoll.ConsRH) then
					local hand = ragdoll:GetPhysicsObjectNum(ragdoll.ConsRH.Bone1)
					local torso = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 1))

					local force = angles2:Forward()
					force:Normalize()
					force = force * 2000 * math.max((hand:GetPos() - torso:GetPos()):GetNormalized():Dot(angles2:Forward()) + 0.1, 0) * ragdoll.dtime / 0.015 * ragdoll.power
					
					force = force * 1 / math.max(torso:GetVelocity():Dot(angles2:Forward()) / 25, 1)

					hand:ApplyForceCenter(-force)
					torso:ApplyForceCenter(force)

					if org.rarm == 1 or org.rarmdislocation then
						org.painadd = org.painadd + ragdoll.dtime * 5
					end

					if hg_fake_stamina:GetBool() then
						org.stamina.subadd = org.stamina.subadd + 0.05 * (ragdoll.staminaRightModifyer or 0.5) * (on_ground and 0.25 or 1)
					end
				end

				if IsValid(ragdoll.ConsLH) then
					local hand = ragdoll:GetPhysicsObjectNum(ragdoll.ConsLH.Bone1)
					local torso = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 1))

					local force = angles2:Forward()
					force:Normalize()
					force = force * 2000 * math.max((hand:GetPos() - torso:GetPos()):GetNormalized():Dot(angles2:Forward()) + 0.1, 0) * ragdoll.dtime / 0.015 * ragdoll.power
					
					force = force * 1 / math.max(torso:GetVelocity():Dot(angles2:Forward()) / 25, 1)

					hand:ApplyForceCenter(-force)
					torso:ApplyForceCenter(force)

					if org.larm == 1 or org.larmdislocation then
						org.painadd = org.painadd + ragdoll.dtime * 5
					end

					if hg_fake_stamina:GetBool() then
						org.stamina.subadd = org.stamina.subadd + 0.05 * (ragdoll.staminaLeftModifyer or 0.5) * (on_ground and 0.25 or 1)
					end
				end
			end

			if back then
				if IsValid(ragdoll.ConsRH) then
					local hand = ragdoll:GetPhysicsObjectNum(ragdoll.ConsRH.Bone1)
					local torso = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 1))

					local force = angles2:Forward()
					force:Normalize()
					force = -force * 1200 * math.min(10 / (hand:GetPos() - torso:GetPos()):Length(), 1) * ragdoll.dtime / 0.015 * ragdoll.power

					hand:ApplyForceCenter(-force)
					torso:ApplyForceCenter(force)

					if org.rarm == 1 or org.rarmdislocation then
						org.painadd = org.painadd + ragdoll.dtime * 5
					end
				end

				if IsValid(ragdoll.ConsLH) then
					local hand = ragdoll:GetPhysicsObjectNum(ragdoll.ConsLH.Bone1)
					local torso = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 1))

					local force = angles2:Forward()
					force:Normalize()
					force = -force * 1200 * math.min(10 / (hand:GetPos() - torso:GetPos()):Length(), 1) * ragdoll.dtime / 0.015 * ragdoll.power
					
					hand:ApplyForceCenter(-force)
					torso:ApplyForceCenter(force)

					if org.larm == 1 or org.larmdislocation then
						org.painadd = org.painadd + ragdoll.dtime * 5
					end
				end
			end

			local force = math.max(1 - org.rarm / 1.3, 0)

			if not legControl and (!IsValid(ragdoll.ConsRH) and ply:KeyDown(IN_ATTACK2) or ((ishgweapon(wep) or wep.ismelee2) and ply:KeyDown(IN_USE))) then// || ply:InVehicle() then
				if org.canmove then
					--if org.shock > 1 and not ply:KeyDown(IN_ATTACK2) then angles = spine:GetAngles() end
					//if !ply:InVehicle() then
						ang2:Set(angles)
						ang2:RotateAroundAxis(angles:Up(), ishgweapon(wep) and -10 or 0)
						ang2:RotateAroundAxis(angles:Right(), ishgweapon(wep) and 10 or 0)
						ang2:RotateAroundAxis(angles:Forward(), -90)

						//if !ishgweapon(wep) then
							shadowControl(ragdoll, 2, 0.001, ang2, forceArm * force, forceArm_dump)
							shadowControl(ragdoll, 6, 0.001, ang2, forceArm * force, forceArm_dump)
						//end

						ang2:RotateAroundAxis(ang2:Forward(), 135)
						ang2:RotateAroundAxis(ang2:Up(), ishgweapon(wep) and 1 or 20)
						ang2:RotateAroundAxis(ang2:Forward(), ishgweapon(wep) and 120 or 0)
						shadowControl(ragdoll, 7, 0.001, ang2, forceArm * 2, forceArm_dump, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,7)):GetPos() + ang2:Forward() * 15 + ((vellen > 150 and ragdoll:GetPhysicsObject():GetVelocity() / 224) or vector_zero), ishgweapon(wep) and 500 or 500, ishgweapon(wep) and 50 or 50)
						if ply:WaterLevel() == 1 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(7):GetPos(), 5, 0) end
					/*else
						ang2:Set(angles)
						ang2:RotateAroundAxis(angles:Up(), 0)
						ang2:RotateAroundAxis(angles:Right(), 0)
						ang2:RotateAroundAxis(angles:Forward(), 180)
						shadowControl(ragdoll, 7, 0.001, ang2, forceArm * 2, forceArm_dump * 2, ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetTranslation() + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Up() * 5 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Forward() * -1 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Right() * 2 + ragdoll:GetVelocity() / 20, 5550, 1550)
					end*/
				end
			end
			
			local choking = (IsValid(ragdoll.ConsRH) and IsValid(ragdoll.ConsRH.choking) and ragdoll.ConsRH.choking) or (IsValid(ragdoll.ConsLH) and IsValid(ragdoll.ConsLH.choking) and ragdoll.ConsLH.choking)
			local chokinghead = false

			if ply:KeyDown(IN_SPEED) and ply:KeyDown(IN_WALK) then
				local trace
				tr.start = lhand:GetPos() + lhand:GetAngles():Forward() * 5
				tr.endpos = rhand:GetPos() + lhand:GetAngles():Forward() * 5
				tr.filter = ragdoll
				trace = util_TraceLine(tr)
	
				ent = trace.Entity
				
				if IsValid(ent) and ent:IsRagdoll() and trace.PhysicsBone == realPhysNum(ent, 10) then -- Отрубил чтобы ошибок не было пока...
					choking = ent
					local head = ent:GetPhysicsObjectNum(realPhysNum(ent, 10))
					chokinghead = head

					if IsValid(ragdoll.ConsRH) and not IsValid(ragdoll.ConsRH.choking) then
						rhand:SetPos(head:GetPos())
						ragdoll.cooldownLH = nil
						ragdoll.ConsRH:Remove()
						ragdoll.ConsRH = nil
					end
	
					if IsValid(ragdoll.ConsLH) and not IsValid(ragdoll.ConsLH.choking) then
						lhand:SetPos(head:GetPos())
						ragdoll.cooldownRH = nil
						ragdoll.ConsLH:Remove()
						ragdoll.ConsLH = nil
					end
				end
			end

			if org.stamina[1] < 2 then
				ply.HandsStun = CurTime() + 2
				--ply:Notify(math.random(1,2) == 1 and "SHIT!" or "OH NOO!", 2, "ragdoll_fall", 0, nil, Color(255, 0, 0))
			end

			if org.stamina[1] < 50 and (IsValid(ragdoll.ConsRH) or IsValid(ragdoll.ConsLH)) then
				ply:Notify( math.random(1,2) == 1 and "I'm at my limits here!" or "I can't hold much longer...", 25, "ragdoll_almostfall", 0, nil, Color(200, 55, 55))
			end

			if not legControl and ply:KeyDown(IN_SPEED) and org.canmove and !org.larmamputated and (!ply.HandsStun or ply.HandsStun < CurTime()) then
				if IsValid(ragdoll.ConsLH) then
					if hg_fake_stamina:GetBool() then
						org.stamina.subadd = org.stamina.subadd + 0.06 * (ragdoll.staminaLeftModifyer or 0.5) * ( IsValid(ragdoll.ConsRH) and 0.35 or 1.25) * (on_ground and 0.25 or 1)
					end
					
					local ent2 = ragdoll.ConsLH.Ent2
					local ply2 = hg.RagdollOwner(ent2) or ent2

					if ply.PlayerClassName == "furry" and ply2.PlayerClassName != "furry" and IsValid(ent2) and ent2.organism then
						ent2.organism.assimilated = math.Approach(ent2.organism.assimilated, 1, ragdoll.dtime / 6)
						ent2.organism.lightstun = CurTime() + 1
					end
				end

				local wepinreload = wep and wep.reload
				phys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 5))
				if (ragdoll.cooldownLH or 0) < time and not IsValid(ragdoll.ConsLH) and not wepinreload then

					--\\ Find Use Entity in ragdoll
						local usetrace = util_TraceHull({
							start = phys:GetPos(),
							endpos = phys:GetPos(),
							maxs = vector_usehull,
							mins = -vector_usehull,
							filter = {ragdoll, game.GetWorld()},
							mask = MASK_SOLID
						})

						local useent = (IsValid(usetrace.Entity) and usetrace.Entity) or false
						if useent and not useent:IsVehicle() and hook.Run("PlayerUse", ply, useent) then useent:Use(ply) end
						local wep = useent and useent:IsWeapon() and useent or false
						ply.force_pickup = true
						if IsValid(wep) and hook.Run("PlayerCanPickupWeapon", ply, wep) then ply:PickupWeapon(wep) end
						ply.force_pickup = nil
					--//

					local trace
					for i = 1,3 do
						if trace and trace.Hit and not trace.HitSky then continue end
						tr.start = phys:GetPos()
						tr.endpos = phys:GetPos() + phys:GetAngles():Right() * 6 + phys:GetAngles():Up() * (i - 2) * 3
						tr.filter = ragdoll
						tr.mask = MASK_SOLID
						trace = util_TraceLine(tr)
					end

					if IsValid(choking) or (trace.Hit and not trace.HitSky) then
						ent = IsValid(choking) and choking or trace.Entity
						ragdoll.staminaLeftModifyer = 1.5 - trace.HitNormal.z

						if IsValid(choking) and chokinghead then
							lhand:SetPos(chokinghead:GetPos(), true)
						end

						local cons = constraint.Weld(ragdoll, ent, realPhysNum(ragdoll, 5), IsValid(choking) and realPhysNum(choking, 10) or trace.PhysicsBone, ent:IsWorld() and 10000 or 0, false, false)
						if IsValid(cons) then
							ragdoll.cooldownLH = time + 0.5
							ragdoll.ConsLH = cons

							cons:CallOnRemove("fingersback", function()
								for i = 1, 4 do
									if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
									ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
								end
							end)

							cons.choking = choking

							ragdoll:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 50, math.random(95, 105))
							
							for i = 1, 4 do
								if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
								ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, -45, 0))
							end
						end
					end
				end
			else
				if IsValid(ragdoll.ConsLH) then
					ragdoll.ConsLH:Remove()
					ragdoll.ConsLH = nil
					for i = 1, 4 do
						if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
						ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
					end
				end
			end

			if not legControl and ply:KeyDown(IN_WALK) and org.canmove and !(ishgweapon(wep) or wep.ismelee2) and !org.rarmamputated and (!ply.HandsStun or ply.HandsStun < CurTime()) then
				if IsValid(ragdoll.ConsRH) then
					if hg_fake_stamina:GetBool() then
						org.stamina.subadd = org.stamina.subadd + 0.06 * (ragdoll.staminaRightModifyer or 1) * ( IsValid(ragdoll.ConsLH) and 0.35 or 1.25) * (on_ground and 0.25 or 1)
					end
					
					local ent2 = ragdoll.ConsRH.Ent2
					local ply2 = hg.RagdollOwner(ent2) or ent2

					if ply.PlayerClassName == "furry" and ply2.PlayerClassName != "furry" and IsValid(ent2) and ent2.organism then
						ent2.organism.assimilated = math.Approach(ent2.organism.assimilated, 1, ragdoll.dtime / 6)
						ent2.organism.lightstun = CurTime() + 1
					end
				end

				phys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 7))

				if (ragdoll.cooldownRH or 0) < time and not IsValid(ragdoll.ConsRH) then
					
					--\\ Find Use Entity in ragdoll
						local usetrace = util_TraceHull({
							start = phys:GetPos(),
							endpos = phys:GetPos(),
							maxs = vector_usehull,
							mins = -vector_usehull,
							filter = {ragdoll, game.GetWorld()},
							mask = MASK_SOLID
						})

						local useent = (IsValid(usetrace.Entity) and usetrace.Entity) or false
						if useent and not useent:IsVehicle() and hook.Run("PlayerUse", ply, useent) then useent:Use(ply) end
						local wep = useent and useent:IsWeapon() and useent or false
						ply.force_pickup = true
						if IsValid(wep) and hook.Run("PlayerCanPickupWeapon", ply, wep) then ply:PickupWeapon(wep) end
						ply.force_pickup = nil
					--//

					local trace
					for i = 1,3 do
						if trace and trace.Hit and not trace.HitSky then continue end
						tr.start = phys:GetPos()
						tr.endpos = phys:GetPos() + phys:GetAngles():Right() * 6 + phys:GetAngles():Up() * (i - 2) * 3
						tr.filter = ragdoll
						trace = util_TraceLine(tr)
					end
					
					if IsValid(choking) or (trace.Hit and not trace.HitSky) then
						ent = trace.Entity
						ragdoll.staminaRightModifyer = 1.5 - trace.HitNormal.z
						
						if IsValid(choking) and chokinghead then
							rhand:SetPos(chokinghead:GetPos(), true)
						end
						
						local cons = constraint.Weld(ragdoll, ent, realPhysNum(ragdoll, 7), IsValid(choking) and realPhysNum(choking, 10) or trace.PhysicsBone, ent:IsWorld() and 10000 or 0, false, false)
						if IsValid(cons) then
							ragdoll.cooldownRH = time + 0.5
							ragdoll.ConsRH = cons

							cons:CallOnRemove("fingersback", function()
								for i = 1, 4 do
									if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
									ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
								end
							end)

							cons.choking = choking

							ragdoll:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 55, math.random(95, 105))
							
							for i = 1, 4 do
								if not ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1") then continue end
								ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1"), Angle(0, -45, 0))
							end
						end
					end
				end
			else
				if IsValid(ragdoll.ConsRH) then
					ragdoll.ConsRH:Remove()
					ragdoll.ConsRH = nil
					for i = 1, 4 do
						if not ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1") then continue end
						ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
					end
				end
			end
		else
			if ply:KeyDown(IN_ATTACK2) and org.canmove then
				if wep.RagdollFunc then
					wep:RagdollFunc(ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,7)):GetPos() + angles:Forward() * 15 + ((vellen > 150 and ragdoll:GetPhysicsObject():GetVelocity() / 224) or vector_zero), angles, ragdoll)
				end
			end
		end
		-- Zavtra yje
		if IsValid(ragdoll.ConsLH) and IsValid(ragdoll.ConsRH) and IsValid(ragdoll.ConsLH.choking) and ragdoll.ConsLH.choking == ragdoll.ConsRH.choking then
			local choking1 = ragdoll.ConsLH.choking
			local head = choking1:GetPhysicsObjectNum(realPhysNum(choking1, 10))
			--lhand:SetPos(head:GetPos())
			--rhand:SetPos(head:GetPos())
			if not ragdoll.chokingSound then
				ragdoll:EmitSound("physics/flesh/flesh_impact_hard"..math.random(3, 6)..".wav", 65, math.random(95, 105), 0.7)
				ragdoll.chokingSound = true
			end
			local org = choking1.organism
			if org then
				org.choking = true
				if zb then
					local dmgInfo = DamageInfo()
					dmgInfo:SetAttacker(ply)
					hook.Run("HomigradDamage", org.owner, dmgInfo, HITGROUP_RIGHTARM, hg.GetCurrentCharacter(org.owner), ragdoll.dtime * ((zb.MaximumHarm or 10) / 50) )
				end

				if org.otrub then
					ply:Notify("They seem unresponsive.", 60, "choked"..(org.owner:EntIndex()))
				end
			end
			--print("huy")
		else
			ragdoll.chokingSound = false
		end

		if ply:KeyDown(IN_MOVELEFT) and ragdoll:IsOnFire() and not inmove and !ply:InVehicle() then
			if org.canmove then
				local angle = spine:GetAngles()
				angle[3] = angle[3] - 20 * (ragdoll:IsOnFire() and 1.5 or 1)
				--ragdoll, physNumber, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp
				shadowControl(ragdoll, 1, 0.001, angle, 490, 90)
				local head = ragdoll:GetPhysicsObject(ragdoll:TranslateBoneToPhysBone(ragdoll:LookupBone("ValveBiped.Bip01_Head1")))

				if math.random(100) == 1 and ragdoll:IsOnFire() then
					local key, fire = next(ragdoll.fires)

					if ragdoll:IsOnFire() then
						shadowControl(ragdoll, 5, 0.001, angle, 0, 0, head:GetPos() - head:GetAngles():Right() * 10, 5050, 100)
						shadowControl(ragdoll, 7, 0.001, angle, 0, 0, head:GetPos() - head:GetAngles():Right() * 10, 5050, 100)
					end

					if key then 
						ragdoll.fires[key] = nil

						if IsValid(key) then
							key:Remove()
						end
					end
				end
			end
		end

		if ply:KeyDown(IN_MOVERIGHT) and ragdoll:IsOnFire() and not inmove and !ply:InVehicle() then
			if org.canmove and not org.otrub then
				local angle = spine:GetAngles()
				angle[3] = angle[3] + 20 * (ragdoll:IsOnFire() and 1.5 or 1)
				shadowControl(ragdoll, 1, 0.001, angle, 490, 90)
				local head = ragdoll:GetPhysicsObject(ragdoll:TranslateBoneToPhysBone(ragdoll:LookupBone("ValveBiped.Bip01_Head1")))

				if ragdoll:IsOnFire() then
					shadowControl(ragdoll, 5, 0.001, angle, 0, 0, head:GetPos() - head:GetAngles():Right() * 10, 5050, 100)
					shadowControl(ragdoll, 7, 0.001, angle, 0, 0, head:GetPos() - head:GetAngles():Right() * 10, 5050, 100)
				end

				if math.random(100) == 1 and ragdoll:IsOnFire() then
					local key, fire = next(ragdoll.fires)
					
					if key then 
						ragdoll.fires[key] = nil

						if IsValid(key) then
							key:Remove()
						end
					end
				end
			end
		end

		--\\ Leg kicks: LMB + Ctrl kicks with the left leg, RMB + Ctrl with the
		-- right one. Kept in the same Think as the rest of the control so the
		-- leg pose below cannot fight an active kick.
		local leftKickHeld = allowFakeKick and ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_DUCK)
			and org.canmove and not inmove and not ply:InVehicle()
			and (org.lleg or 0) < 1 and not org.llegdislocation

		if leftKickHeld and (ragdoll.kickCooldownEnd or 0) <= time then
			if ragdoll.leftKickStartTime == 0 then
				ragdoll.leftKickStartTime = time
				ragdoll.leftKickDamageDealt = false
				playFakeKickSound(ragdoll, true)
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end

			local lthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 11))
			local lcalf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 12))
			local lfoot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 13))
			ragdoll.hgLeftLegOut = false

			if IsValid(lthigh) and IsValid(lcalf) and IsValid(lfoot) then
				ragdoll.hgLeftLegOut = true

				local kickAng1 = Angle(0, 0, 0)
				local kickAng2 = Angle(0, 0, 0)
				local kickAng3 = Angle(0, 0, 0)

				kickAng1:Set(angles)
				kickAng1:RotateAroundAxis(angles:Right(), 8)
				kickAng1:RotateAroundAxis(angles:Up(), 3)

				kickAng2:Set(angles)
				kickAng2:RotateAroundAxis(angles:Right(), 25)
				kickAng2:RotateAroundAxis(angles:Up(), 2)

				kickAng3:Set(angles)
				kickAng3:RotateAroundAxis(angles:Right(), 18)
				kickAng3:RotateAroundAxis(angles:Up(), 1)

				shadowControl(ragdoll, 11, 0.001, kickAng1, forceKick, forceKick_dump)
				shadowControl(ragdoll, 12, 0.001, kickAng2, forceKick * 1.2, forceKick_dump)
				shadowControl(ragdoll, 13, 0.001, kickAng3, forceKick * 0.8, forceKick_dump)

				local holdTime = time - ragdoll.leftKickStartTime
				if holdTime >= 0.15 and holdTime <= 0.25 and not ragdoll.leftKickDamageDealt then
					doKickDamage(ragdoll, 13, ply, forceKick)
					ragdoll.leftKickDamageDealt = true
				end
			end
		else
			ragdoll.leftKickStartTime = 0
			ragdoll.leftKickDamageDealt = false
			ragdoll.hgLeftLegOut = false
		end

		local rightKickHeld = allowFakeKick and ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_DUCK)
			and org.canmove and not inmove and not ply:InVehicle()
			and (org.rleg or 0) < 1 and not org.rlegdislocation

		if rightKickHeld and (ragdoll.kickCooldownEnd or 0) <= time then
			if ragdoll.rightKickStartTime == 0 then
				ragdoll.rightKickStartTime = time
				ragdoll.rightKickDamageDealt = false
				playFakeKickSound(ragdoll, false)
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end

			local rthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 8))
			local rcalf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 9))
			local rfoot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 14))
			ragdoll.hgRightLegOut = false

			if IsValid(rthigh) and IsValid(rcalf) and IsValid(rfoot) then
				ragdoll.hgRightLegOut = true

				local kickAng1 = Angle(0, 0, 0)
				local kickAng2 = Angle(0, 0, 0)
				local kickAng3 = Angle(0, 0, 0)

				kickAng1:Set(angles)
				kickAng1:RotateAroundAxis(angles:Right(), 8)
				kickAng1:RotateAroundAxis(angles:Up(), -3)

				kickAng2:Set(angles)
				kickAng2:RotateAroundAxis(angles:Right(), 25)
				kickAng2:RotateAroundAxis(angles:Up(), -2)

				kickAng3:Set(angles)
				kickAng3:RotateAroundAxis(angles:Right(), 18)
				kickAng3:RotateAroundAxis(angles:Up(), -1)

				shadowControl(ragdoll, 8, 0.001, kickAng1, forceKick, forceKick_dump)
				shadowControl(ragdoll, 9, 0.001, kickAng2, forceKick * 1.2, forceKick_dump)
				shadowControl(ragdoll, 14, 0.001, kickAng3, forceKick * 0.8, forceKick_dump)

				local holdTime = time - ragdoll.rightKickStartTime
				if holdTime >= 0.15 and holdTime <= 0.25 and not ragdoll.rightKickDamageDealt then
					doKickDamage(ragdoll, 14, ply, forceKick)
					ragdoll.rightKickDamageDealt = true
				end
			end
		else
			ragdoll.rightKickStartTime = 0
			ragdoll.rightKickDamageDealt = false
			ragdoll.hgRightLegOut = false
		end
		--//

		-- The crouch/leg controls below would fight an active kick, so skip
		-- them while a kick key is held.
		if ply:KeyDown(IN_DUCK) and !ply:InVehicle() and !ply:KeyDown(IN_ATTACK) and !ply:KeyDown(IN_ATTACK2) then
			-- Leg posing must not stretch the joints. Without this the arms
			-- (and legs) can be pulled apart while the leg control is held.
			pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			if org.canmove and (tonumber(org.spine1) or 0) < (hg.organism.fake_spine1 or 1) then
				local head = ragdoll:GetPhysicsObject(ragdoll:TranslateBoneToPhysBone(ragdoll:LookupBone("ValveBiped.Bip01_Head1")))
				local angle = -(-angles2)
				angle:RotateAroundAxis(angle:Forward(), -90)

				if ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), -angle.p - 30)
				end

				if ply:KeyDown(IN_ATTACK2) and !ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), 30)
				end

				angle:RotateAroundAxis(angle:Right(), -15)
				shadowControl(ragdoll, 8, 0.001, angle, 120, 30)

				if ply:KeyDown(IN_ATTACK2) and !ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), -30)
				end

				if ply:KeyDown(IN_ATTACK) and !ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), 30)
				end

				angle:RotateAroundAxis(angle:Right(), 30)
				shadowControl(ragdoll, 11, 0.001, angle, 120, 30) -- ragdoll, physNumber, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp

				if ply:KeyDown(IN_ATTACK) and !ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), -30)
				end

				//if vellen < 200 then
				if !ply:KeyDown(IN_ATTACK2) or ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), 90)
				end
				shadowControl(ragdoll, 9, 0.001, angle, 120, 30)
				if !ply:KeyDown(IN_ATTACK2) or ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), -90)
				end
				if !ply:KeyDown(IN_ATTACK) or ishgweapon(wep) then
					angle:RotateAroundAxis(angle:Up(), 90)
				end
				shadowControl(ragdoll, 12, 0.001, angle, 120, 30)

				local rleg = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 13))
				local lleg = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 14))

				local force = angles2:Forward()
				force:Normalize()
				force = force * 100 * ragdoll.dtime / 0.015 * ragdoll.power

				if org.lleg >= 1 or org.rleg >= 1 then
					org.painadd = org.painadd + ragdoll.dtime * 2 * (org.lleg + org.rleg)
				end
				//rleg:ApplyForceCenter(force)
				//lleg:ApplyForceCenter(force)
			end
		end
		local vel = ragdoll:GetVelocity()
		local vellen = vel:Length()
		if org.canmove and vellen > 350 and !ply:InVehicle() then
			--[[
			
				local defaultBones = {
					[0] = "ValveBiped.Bip01_Pelvis",
					[1] = "ValveBiped.Bip01_Spine2",
					[2] = "ValveBiped.Bip01_R_UpperArm",
					[3] = "ValveBiped.Bip01_L_UpperArm",
					[4] = "ValveBiped.Bip01_L_Forearm",
					[5] = "ValveBiped.Bip01_L_Hand",
					[6] = "ValveBiped.Bip01_R_Forearm",
					[7] = "ValveBiped.Bip01_R_Hand",
					[8] = "ValveBiped.Bip01_R_Thigh",
					[9] = "ValveBiped.Bip01_R_Calf",
					[10] = "ValveBiped.Bip01_Head1",
					[11] = "ValveBiped.Bip01_L_Thigh",
					[12] = "ValveBiped.Bip01_L_Calf",
					[13] = "ValveBiped.Bip01_L_Foot",
					[14] = "ValveBiped.Bip01_R_Foot",
				}

				(ragdoll, physNumber, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp)
			--]]
			local mul = (vellen - 350) / 750
			local maxangdamp = 500 * mul
			local maxangspeed = 950 *  mul
			local rand = 360 * mul
			shadowControl(ragdoll, 2, 0.001, AngleRand(-rand,rand), maxangspeed, maxangdamp)
			shadowControl(ragdoll, 3, 0.001, AngleRand(-rand,rand), maxangspeed, maxangdamp)
			shadowControl(ragdoll, 4, 0.001, AngleRand(-rand,rand), maxangspeed * 2, maxangdamp)
			shadowControl(ragdoll, 5, 0.001, AngleRand(-rand,rand), maxangspeed * 2, maxangdamp)
			shadowControl(ragdoll, 6, 0.001, AngleRand(-rand,rand), maxangspeed * 2, maxangdamp)
			shadowControl(ragdoll, 7, 0.001, AngleRand(-rand,rand), maxangspeed * 2, maxangdamp)
			shadowControl(ragdoll, 8, 0.001, AngleRand(-rand,rand), maxangspeed, maxangdamp)
			shadowControl(ragdoll, 9, 0.001, AngleRand(-rand,rand), maxangspeed, maxangdamp)
			shadowControl(ragdoll, 10, 0.001, AngleRand(-rand,rand), maxangspeed / 4, maxangdamp)
			shadowControl(ragdoll, 11, 0.001, AngleRand(-rand,rand), maxangspeed, maxangdamp)
			shadowControl(ragdoll, 12, 0.001, AngleRand(-rand,rand), maxangspeed, maxangdamp)
		end

		/*if ply:KeyDown(IN_DUCK) and !ply:InVehicle() then
			if org.canmove then
				local head = ragdoll:GetPhysicsObject(ragdoll:TranslateBoneToPhysBone(ragdoll:LookupBone("ValveBiped.Bip01_Head1")))
				local angle = spine:GetAngles()

				//shadowControl(ragdoll, 13, 0.001, angle, 0, 0, spine:GetPos() + head:GetAngles():Forward() * 10, 5050, 100)
				//shadowControl(ragdoll, 14, 0.001, angle, 0, 0, spine:GetPos() + head:GetAngles():Forward() * 10, 5050, 100)

				local rleg = ragdoll:GetPhysicsObject(realPhysNum(ragdoll, 13))
				local lleg = ragdoll:GetPhysicsObject(realPhysNum(ragdoll, 14))

				local force = angles2:Forward()
				force:Normalize()
				force = force * 1200 * ragdoll.dtime / 0.015 * ragdoll.power

				rleg:ApplyForceCenter(force)
				lleg:ApplyForceCenter(force)
			end
		end*/
	end
end)

hook.Add("PlayerDeath", "homigrad-fake-control", function(ply)
	local ragdoll = ply.FakeRagdoll
	if not IsValid(ragdoll) then return end
	if IsValid(ragdoll.ConsLH) then
		ragdoll.ConsLH:Remove()
		ragdoll.ConsLH = nil
		for i = 1, 4 do
			ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
		end
	end

	if IsValid(ragdoll.ConsRH) then
		ragdoll.ConsRH:Remove()
		ragdoll.ConsRH = nil
		for i = 1, 4 do
			ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
		end
	end
end)