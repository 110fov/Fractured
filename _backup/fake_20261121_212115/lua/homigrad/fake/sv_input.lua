
local vecZero = Vector(0, 0, 0)
local vectorUp = Vector(0, 0, 1)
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

--[[
local ent = hg.GetCurrentCharacter(Entity(1))
for i = 0,ent:GetBoneCount()-1 do
	print(i,ent:GetBoneName(i),ent:TranslateBoneToPhysBone(i))
end

for i = 0,ent:GetPhysicsObjectCount()-1 do
	print(i,ent:GetBoneName(ent:TranslatePhysBoneToBone(i)),i)
end
--]]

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

local releaseShadowParams = {}
function hg.ReleaseFakeRagdollControl(ragdoll)
	if not IsValid(ragdoll) then return end

	-- automatic fall grab: weld + the invisible prop it was welded to
	for _, key in ipairs({"envConsLH_auto", "envConsRH_auto"}) do
		local cons = ragdoll[key]
		if IsValid(cons) then cons:Remove() end
		ragdoll[key] = nil
	end
	for _, key in ipairs({"envAnchorLH", "envAnchorRH"}) do
		local anchor = ragdoll[key]
		if IsValid(anchor) then anchor:Remove() end
		ragdoll[key] = nil
	end
	ragdoll.envGrabEndTime = 0
	ragdoll.envGrabCooldown = 0
	ragdoll.grabActive = false

	-- stop the reaction animation ghost
	if hg.animator and hg.animator.Stop then hg.animator.Stop(ragdoll) end

	-- release any lingering shadow controller so the body goes limp
	-- we set the target to current pos/ang with 0 speed so the controller
	-- stops applying force without snapping the limb.
	for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
		local phys = ragdoll:GetPhysicsObjectNum(i)
		if IsValid(phys) and phys:IsMotionEnabled() then
			releaseShadowParams.secondstoarrive = 0.01
			releaseShadowParams.pos = phys:GetPos()
			releaseShadowParams.angle = phys:GetAngles()
			releaseShadowParams.maxspeed = 0
			releaseShadowParams.maxspeeddamp = 0
			releaseShadowParams.maxangular = 0
			releaseShadowParams.maxangulardamp = 0
			releaseShadowParams.dampfactor = 0
			releaseShadowParams.teleportdistance = 0
			phys:ComputeShadowControl(releaseShadowParams)
			phys:Wake()
		end
	end
end

-- Undoes the both-legs ice-slick friction. Called whenever control is lost
-- (kick keys released, stun, getup, death) so a ragdoll never keeps the
-- "ice" materials once the player is no longer controlling it.
function hg.RestoreLegsSlick(ragdoll)
	if not IsValid(ragdoll) or not ragdoll.hgLegsSlick then return end
	ragdoll.hgLegsSlick = false
	ragdoll.hgLeftLegOut = false
	ragdoll.hgRightLegOut = false

	-- Materials are stored per physics object index: two bone entries can
	-- resolve to the same phys object on models that miss a bone (realPhysNum
	-- falls back to phys 0), and an index-by-list-position table then
	-- "remembered" ice as the original material, leaving the body permanently
	-- slippery. Keying by the phys object index dedupes them properly.
	local mats = ragdoll.hgLegsSlickMats
	if mats then
		for physIndex, mat in pairs(mats) do
			local phys = ragdoll:GetPhysicsObjectNum(physIndex)

			if IsValid(phys) then
				-- Empty/"default" materials make the engine use its hard
				-- plastic/concrete scrape sounds; restore a body surface instead.
				if mat == nil or mat == "" or mat == "default" or mat == "ice" then mat = "flesh" end
				phys:SetMaterial(mat)
				phys:Wake()
			end
		end
	end

	ragdoll.hgLegsSlickMats = nil
end

-- Trace down from the pelvis to find real floor contact. The old
-- GetFrictionSnapshot version reported the ragdoll's own limbs as "other"
-- contacts (and the PhysObj `Other` API is not reliable across builds), so an
-- airborne body could look grounded. That re-enabled the crouch thigh anchor
-- and the both-legs ice slick midair and made the fake body hang/float.
-- Also reject a fast-falling or rising pelvis so a body passing a ledge does
-- not count as standing.
local function fakeLegsGrounded(ragdoll, ply)
	local now = CurTime()
	if ragdoll.hgLegsGroundCheck == now then return ragdoll.hgLegsGrounded == true end
	ragdoll.hgLegsGroundCheck = now

	local pelvis = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 0))
	if not IsValid(pelvis) then
		ragdoll.hgLegsGrounded = false
		return false
	end

	local pelvisPos = pelvis:GetPos()
	local pelvisVel = pelvis:GetVelocity()
	if pelvisVel.z > 55 or pelvisVel.z < -180 then
		ragdoll.hgLegsGrounded = false
		return false
	end

	local tr = util.TraceLine({
		start = pelvisPos,
		endpos = pelvisPos - vector_up * 96,
		filter = {ragdoll, ply},
		mask = MASK_SOLID,
	})

	local grounded = tr.Hit and not tr.HitSky and (pelvisPos.z - tr.HitPos.z) <= 54
	ragdoll.hgLegsGrounded = grounded
	return grounded
end

local oldtime
function hg.ShadowControl(ragdoll, physNumber, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp)
	-- Skip head control if neck is broken
	if ragdoll.brokenNeck and realPhysNum(ragdoll, physNumber) == realPhysNum(ragdoll, 10) then
		return -- Don't apply shadow control to head when neck is broken
	end
	
	physNumber = realPhysNum(ragdoll, physNumber) or 0
	physNumber = ragdoll:GetPhysicsObjectNum(physNumber)
	shadowparams.secondstoarrive = ss
	shadowparams.angle = ang
	shadowparams.maxangular = maxang and maxang * (ragdoll.power or 1)
	shadowparams.maxangulardamp = maxangdamp
	shadowparams.pos = pos
	shadowparams.maxspeed = maxspeed and maxspeed * (ragdoll.power or 1)
	shadowparams.maxspeeddamp = maxspeeddamp
	shadowparams.dampfactor = 0.9
	physNumber:Wake()
	physNumber:ComputeShadowControl(shadowparams)
end

local shadowControl = hg.ShadowControl

hook.Add("Fake", "Contorl", function(ply, ragdoll)
	if IsValid(ragdoll) then
		-- Ragdoll limbs must never stretch; keep the solver from separating joints.
		-- The flag mirrors the save value so the Think loop can hand the stretch
		-- back while a stun/taser owns the body (see the CanControlFake branch).
		ragdoll.hgStretchDisabled = true
		pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
	end
	ragdoll.cooldownLH = 0
	ragdoll.cooldownRH = 0
	ragdoll.cooldownLK = 0 -- Left kick cooldown
	ragdoll.cooldownRK = 0 -- Right kick cooldown
	ragdoll.leftKickStartTime = 0 -- Track when left kick started
	ragdoll.rightKickStartTime = 0 -- Track when right kick started
	ragdoll.leftKickDamageDealt = false -- Track if left kick damage was dealt
	ragdoll.rightKickDamageDealt = false -- Track if right kick damage was dealt
	ragdoll.kickCooldownEnd = 0 -- Track when kick cooldown ends
	ragdoll.hgLeftLegOut = false -- True only while the left leg is actually extended
	ragdoll.hgRightLegOut = false -- True only while the right leg is actually extended
end)

--local ragdollFake = hg.ragdollFake or {}
local att, trace, ent
local tr = {
	filter = {}
}

local util_TraceLine, util_TraceHull = util.TraceLine, util.TraceHull
local game_GetWorld = game.GetWorld
local ang, ang2, ang3 = Angle(0, 0, 0), Angle(0, 0, 0),  Angle(0, 0, 0)
local angZero = Angle(0, 0, 0)
local vecZero = Vector(0, 0, 0)
local hullVec = Vector(3, 3, 6)
local vecAimHands = Vector(0, 0, -4.5)
local spine, time, rhand, lhand
--local Organism = hg.organism
local height = Vector(0, 0, 72) --28 eye level if crouched
local util_PointContents, bit_band, hook_Run = util.PointContents, bit.band, hook.Run
local forceArm = 600
local forceArm_dump = 450
local forceArmForward = 120
local forceArmForward_dump = 105
local forceArmWater = 5
local forceArmWater_dump = 0
local forceArmGun = 9000
local forceArmGun_dump = 1000
local fakeshockFall = 0.1
-- Kick force constants
local forceKick = 900
local forceKick_dump = 600
local kickDamage = 12
local kickCooldown = 1.2
local allowFakeKick = true

-- quiet but noticeable leg-extension sounds (provided by the server owner)
local fakeKickSounds = {
	[true]  = "homigrad/fakekick/fakekick1.mp3", -- left leg
	[false] = "homigrad/fakekick/fakekick2.mp3", -- right leg
}
local function playFakeKickSound(ragdoll, isLeft)
	if not IsValid(ragdoll) then return end
	ragdoll:EmitSound(fakeKickSounds[isLeft] or fakeKickSounds[true], 52, math.random(96, 104), 0.55)
end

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
local hook_Run = hook.Run
local hg_shadow_enable = ConVarExists("hg_shadow_enable") and GetConVar("hg_shadow_enable") or CreateConVar("hg_shadow_enable", 0, FCVAR_SERVER_CAN_EXECUTE, "exact shadown control 1/0", 0, 1)
local hg_cshs_fake = ConVarExists("hg_cshs_fake") and GetConVar("hg_cshs_fake") or CreateConVar("hg_cshs_fake", 0, FCVAR_NONE, "fake from cshs", 0, 1)
local vector_zero = Vector(0,0,0)

--[[
	ValveBiped.Bip01_L_Thigh
	ValveBiped.Bip01_L_Calf
	ValveBiped.Bip01_L_Foot
	ValveBiped.Bip01_L_Toe0
]]

--[[local mainbones = {
	["ValveBiped.Bip01_Pelvis"] = true,
	["ValveBiped.Bip01_Spine2"] = true,
	["ValveBiped.Bip01_Head1"] = true,
}--]]

local hg_ragdollcombat = ConVarExists("hg_ragdollcombat") and GetConVar("hg_ragdollcombat") or CreateConVar("hg_ragdollcombat", 0, FCVAR_REPLICATED, "ragdoll combat", 0, 1)
local hg_fake_hand_checks = ConVarExists("hg_fake_hand_checks") and GetConVar("hg_fake_hand_checks") or CreateConVar("hg_fake_hand_checks", 1, FCVAR_SERVER_CAN_EXECUTE, "enable hand strength and velocity checks", 0, 1)

local speedupbones = {
	["ValveBiped.Bip01_L_Foot"] = true,
	["ValveBiped.Bip01_R_Foot"] = true,
}

local vecfive = Vector(5,5,5)

local player_GetHumans = player.GetHumans

hook.Add("Think", "Fake", function()
	hg.humans_cached = player_GetHumans()

	for ply, ragdoll in pairs(hg.ragdollFake) do
		if not IsValid(ragdoll) then
			hg.ragdollFake[ply] = nil
			continue
		end

		local torso = ragdoll:LookupBone("ValveBiped.Bip01_Spine4")
		if torso then
			local torsopos, ang = ragdoll:GetBonePosition(torso)

			if IsValid(ragdoll.bull) then
				--ragdoll.bull:SetPos(torsopos + (math.random(2) == 1 and ang:Right() or math.random(2) == 1 and ang:Up() or ang:Forward()) * (math.random(2) == 1 and -1 or 1) * 15)
				--ragdoll.bull:SetPos(torsopos + ang:Right() * -15)
				ragdoll.bull:SetPos(torsopos + VectorRand(-15,15))
			end
		end

		if hook_Run("CanControlFake",ply,ragdoll) ~= nil then
			-- The overlays outside this loop (wound clutch) have to know that
			-- somebody else owns the body this tick.
			ragdoll.hgNoControl = true

			-- Stun / taser / strangle / writhe: control is gone for a while and
			-- this loop will skip the ragdoll, so put its friction back now.
			-- Also drop any fall grab: while the loop is skipped nothing would
			-- remove the weld and the hand would stay caught in the air.
			hg.RestoreLegsSlick(ragdoll)
			if hg.ClearFakeHandGrabs then hg.ClearFakeHandGrabs(ragdoll) end

			-- The rigid fake body (m_ragdoll.allowStretch = false, set when
			-- entering fake) is only meant for voluntary control. Involuntary
			-- physics - the taser convulsion rotates every limb in place with
			-- zero linear speed - has nowhere to go on a joint that cannot give,
			-- so the solver launches the whole body across the map. Give the
			-- joints their stretch back while somebody else owns the ragdoll.
			if ragdoll.hgStretchDisabled then
				ragdoll.hgStretchDisabled = nil
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", true) end)
			end

			ply.lastFake = 0
			ply:SetNetVar("lastFake",0)
			continue
		end

		ragdoll.hgNoControl = nil

		-- Control is back: the fake body must be rigid again (arms and legs are
		-- driven by shadow control, a stretchy ragdoll would lag behind).
		if not ragdoll.hgStretchDisabled then
			ragdoll.hgStretchDisabled = true
			pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
		end

		ragdoll.dtime = SysTime() - (ragdoll.lastCallTime or SysTime())
		ragdoll.lastCallTime = SysTime()

		local org = ply.organism
		local wep = ply:GetActiveWeapon()
		
		-- Process Reactions (Neurological, Injured, etc.)
		local reactionResult = hg.ProcessReactions and hg.ProcessReactions(ragdoll, ply, org) or {}
		
		-- Brain-damage posturing removed: fake players always keep voluntary limb control.
		local hasActivePosturing = false

		local tr = {}
		tr.start = ply:GetPos()
		tr.endpos = ply:GetPos() - vector_up * 10
		tr.filter = {ply,ragdoll}
		local tracehuy = util.TraceLine(tr)
		
        local power = org.pain and ((org.pain > 50 or org.blood < 2900 or org.o2[1] < 5) and 0.3) or ((org.pain > 20 or org.blood < 4200 or org.o2[1] < 10) and 0.5) or 1
        -- keep corpse stiffness strong
        ragdoll.power = org.alive and power or 1



		local inmove = false
		-- Only use the invisible player's bone skeleton when free-move is
		-- actually active (vehicle / getting up). The old `tracehuy.Hit`
		-- trigger was true almost every tick because the player origin sits
		-- on the floor, so normal fake control shadow-controlled every bone
		-- to the standing player pose and the body hovered upright.
		local freemoving = (ply.lastFake or 0) > CurTime()

		if (org.lightstun < CurTime()) and (freemoving or ply.FakeRagdoll ~= ragdoll) and org.spine1 < hg.organism.fake_spine1 and org.canmove then
			local power = 1
			inmove = true
			
			local ragbonecount = ragdoll:GetPhysicsObjectCount()
			for i = 0, ragbonecount - 1 do
				if reactionResult.legs and (i == realPhysNum(ragdoll, 13) or i == realPhysNum(ragdoll, 14) or i == realPhysNum(ragdoll, 11) or i == realPhysNum(ragdoll, 12)) then continue end
				if reactionResult.arms and (i == realPhysNum(ragdoll, 5) or i == realPhysNum(ragdoll, 7) or i == realPhysNum(ragdoll, 4) or i == realPhysNum(ragdoll, 6)) then continue end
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
						p.maxangular = 250 * (hg_ragdollcombat:GetBool() and 1 or 0.25) * mass * power * amt_impulse
						p.maxangulardamp = 100 * (hg_ragdollcombat:GetBool() and 1 or 0.75) * mass * power * amt_impulse
						p.maxspeed = 250 * (hg_ragdollcombat:GetBool() and 1 or 0.25) * mass * power * amt_impulse
						p.maxspeeddamp = 100 * (hg_ragdollcombat:GetBool() and 1 or 0.75) * mass * amt_impulse
						p.teleportdistance = 0

						physobj:Wake()
						physobj:ComputeShadowControl(p)
					end
				end
			end

			if ply.FakeRagdoll ~= ragdoll then continue end
		else
			hg.SetFreemove(ply,false)

			-- Follow the ragdoll head, but respect the body's motion: hard-
			-- snapping the player onto a fast flying/falling ragdoll used to
			-- stick them midair and then yank them back. While the body moves
			-- fast, track it smoothly instead, and snap once it settles.
			local headBone = ragdoll:LookupBone("ValveBiped.Bip01_Head1")
			local headMatrix = headBone and ragdoll:GetBoneMatrix(headBone) or nil
			if headMatrix and not ply:InVehicle() then
				local pos = headMatrix:GetTranslation()
				local delta = pos - ply:GetPos()

				if delta:Length() < 50 then
					ply:SetPos(pos)
				else
					local ragPhys = ragdoll:GetPhysicsObject()
					local ragSpeed = IsValid(ragPhys) and ragPhys:GetVelocity():Length() or 0
					local step = math.min(delta:Length(), (ragSpeed + 200) * FrameTime() * 2)
					ply:SetPos(ply:GetPos() + delta:GetNormalized() * step)
				end
			elseif ply:InVehicle() then
				ply:SetPos(ply:GetVehicle():GetPassengerSeatPoint(0))
				//local ent = ents.Create("prop_physics")
				//ent:SetModel("models/props_interiors/pot01a.mdl")
				//ent:SetPos(ply:GetPos())
				//ent:Spawn()
				//ent:SetMoveType(MOVETYPE_NONE)
				//ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
			end
		end

		local angles = ply:EyeAngles()
		local att = ragdoll:GetAttachment(ragdoll:LookupAttachment("eyes"))
		-- Custom player models (Ghostface, some addon models) can be missing
		-- the "eyes" attachment. The old code then indexed att.Ang and the
		-- whole fake Think errored every tick, leaving the body unresponsive.
		if not att then
			local headBone = ragdoll:LookupBone("ValveBiped.Bip01_Head1")
			local headPos, headAng
			if headBone then headPos, headAng = ragdoll:GetBonePosition(headBone) end
			att = {
				Pos = headPos or ragdoll:GetPos(),
				Ang = headAng or ragdoll:GetAngles(),
			}
		end
		pcall(ragdoll.SetFlexWeight, ragdoll, 9, 0)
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

		-- Allow head and body control both in and out of vehicles when pressing E or weapon controls
		-- DISABLED during neurological posturing to prevent overriding posturing effects
        if not hasActivePosturing and (ply:KeyDown(IN_USE) || (ishgweapon(wep) and ply:KeyDown(IN_ATTACK2))) then
			if org.canmove and (not ply:KeyDown(IN_MOVELEFT) and not ply:KeyDown(IN_MOVERIGHT) or ply:InVehicle()) then
				local angl = angZero
				angl:Set(ang)
				--angl:RotateAroundAxis(angl:Right(), -90)
				angl:RotateAroundAxis(angl:Forward(), 90)
				angl:RotateAroundAxis(angl:Up(), 90)
				angl:RotateAroundAxis(angl:Forward(), ishgweapon(wep) and not wep:IsPistolHoldType() and 120 or 180)
				angl:RotateAroundAxis(angl:Up(), -0)
				shadowControl(ragdoll, 1, 0.1, angl, 120, 20)
			end

			-- Allow head control in vehicles too - important for proper head positioning
            if org.canmovehead and not ragdoll.brokenNeck then
                local angl = angZero
                angl:Set(ang)
                angl:RotateAroundAxis(angl:Forward(), 90)
                angl:RotateAroundAxis(angl:Up(), 90)
                shadowControl(ragdoll, 10, 0.02, angl, 1800, 40)
            end
        end

        if ply:InVehicle() and not hasActivePosturing then
            local headAng = angZero
            headAng:Set(ang)
            headAng:RotateAroundAxis(headAng:Forward(), 90)
            headAng:RotateAroundAxis(headAng:Up(), 90)
            if org.canmovehead and not ragdoll.brokenNeck then
                shadowControl(ragdoll, 10, 0.02, headAng, 2000, 60)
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
		local rulesEnabled = hg_fake_hand_checks:GetBool()
		local mainPhys = ragdoll:GetPhysicsObject()
		local mainVelLen = IsValid(mainPhys) and mainPhys:GetVelocity():Length() or 0
		local pelvisObj = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 0))
		local pelvisPos = IsValid(pelvisObj) and pelvisObj:GetPos() or ragdoll:GetPos()
		local pelvisVel = IsValid(pelvisObj) and pelvisObj:GetVelocity() or vector_zero
		local verticalVel = pelvisVel.z or 0
		local horizVel = Vector(pelvisVel.x or 0, pelvisVel.y or 0, 0)
		-- The grab targets where the player LOOKS, not where the ragdoll is
		-- moving: the flattened eye-aim direction drives the hand traces/reach,
		-- so the left hand grabs the aimed body part instead of a random limb
		-- in the movement path.
		local aimVec = ply:GetAimVector()
		local horizAim = Vector(aimVec.x or 0, aimVec.y or 0, 0)
		local horizDir = horizAim:LengthSqr() > 0.0001 and horizAim:GetNormalized() or angles:Forward()

		-- Optimization: Rate limit ground trace (every 0.15s instead of every tick)
		if not ragdoll.nextGroundTrace or ragdoll.nextGroundTrace < time then
			local gtr = {}
			gtr.start = pelvisPos
			gtr.endpos = pelvisPos - vector_up * 2048
			gtr.filter = {ply,ragdoll}
			local gtrace = util.TraceLine(gtr)
			ragdoll.groundDist = gtrace.Hit and math.max(pelvisPos.z - gtrace.HitPos.z, 0) or 0
			ragdoll.nextGroundTrace = time + 0.15
		end

		local isFalling = verticalVel < -250 and (ragdoll.groundDist or 0) > 60
		local canAutoGrab = org and org.canmove and not ply:InVehicle() and (ragdoll.envGrabCooldown or 0) < time
		local inGrabWindow = ragdoll.grabActive and time < (ragdoll.grabWindowEndTime or 0)

		if inGrabWindow and (ragdoll.grabAttemptNextTime or 0) <= time then
			ragdoll.grabAttemptNextTime = time + 0.08
			local function reachTowards(handPhysIndex)
				local handPhys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, handPhysIndex))
				if not IsValid(handPhys) then return end
				local pos = handPhys:GetPos()
				local target = pos + horizDir * 36 + vector_up * 10
				shadowControl(ragdoll, handPhysIndex, 0.001, nil, nil, nil, target, 220, 140)
			end
			reachTowards(5)
			reachTowards(7)
		end
		if (isFalling or inGrabWindow) and canAutoGrab then
			local function tryHandGrab(handPhysIndex, consKey)
				local handPhys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, handPhysIndex))
				if not IsValid(handPhys) then return false end
				if consKey == "LH" and (IsValid(ragdoll.ConsLH) or IsValid(ragdoll.envConsLH_auto)) then return false end
				if consKey == "RH" and (IsValid(ragdoll.ConsRH) or IsValid(ragdoll.envConsRH_auto)) then return false end
				local startPos = handPhys:GetPos()
				local hit
				for i=1,4 do
					local off
					if i==1 then off = vector_origin elseif i==2 then off = (horizDir:Cross(vector_up))*10 elseif i==3 then off = (horizDir:Cross(vector_up))*-10 else off = vector_up*6 end
					local trh = {}
					trh.start = startPos
					trh.endpos = startPos + horizDir * 96 + vector_up * 16 + off
					trh.filter = {ragdoll, ply}
					trh.mins = Vector(-5,-5,-5)
					trh.maxs = Vector(5,5,5)
					trh.mask = MASK_SOLID
					hit = util.TraceHull(trh)
					if hit.Hit and not hit.HitSky then break end
				end
				if not hit.Hit or hit.HitSky then return false end
				local targetEnt = hit.Entity
				local anchor
				local hasPhys = IsValid(targetEnt) and targetEnt:GetPhysicsObjectCount() > 0
				if not IsValid(targetEnt) or targetEnt == game_GetWorld() or not hasPhys then
					anchor = ents.Create("prop_physics")
					anchor:SetModel("models/hunter/plates/plate.mdl")
					anchor:SetPos(hit.HitPos)
					anchor:SetAngles(Angle(0,0,0))
					-- the anchor is only a weld target: keep it invisible and
					-- non-solid so no visible box spawns and limbs cannot get
					-- caught on it (the weld holds without solidity)
					anchor:SetNoDraw(true)
					anchor:SetNotSolid(true)
					anchor:Spawn()
					local aphys = anchor:GetPhysicsObject()
					if IsValid(aphys) then aphys:EnableMotion(false) end
					anchor:SetCollisionGroup(COLLISION_GROUP_WORLD)
					targetEnt = anchor
				end
				local targetBone = 0
				if IsValid(targetEnt) then
					if targetEnt:GetPhysicsObjectCount() > 0 then
						targetBone = hit.PhysicsBone or 0
					else
						targetBone = 0
					end
				end
				local cons = constraint.Weld(ragdoll, targetEnt, realPhysNum(ragdoll, handPhysIndex), targetBone, 0, false, false)
				if IsValid(cons) then
					if consKey == "LH" then
						ragdoll.envConsLH_auto = cons
						ragdoll.envAnchorLH = anchor
					else
						ragdoll.envConsRH_auto = cons
						ragdoll.envAnchorRH = anchor
					end
					ragdoll.envGrabEndTime = math.min((ragdoll.grabWindowEndTime or time) + 0.1, time + 1.6)
					ragdoll.envGrabCooldown = time + 2.0
					if IsValid(pelvisObj) then
						-- Kill most of the pelvis velocity when the hand catches
						-- something, but never add an upward impulse: the old
						-- +320 up force lifted the whole faked body off the floor.
						pelvisObj:SetVelocity(pelvisVel * 0.3)
					end
					return true
				end
				if IsValid(anchor) then anchor:Remove() end
				return false
			end
			local grabbed = tryHandGrab(5, "LH") or tryHandGrab(7, "RH")
			if grabbed then
				local holdForce = 120
				local holdDamping = 80
				if IsValid(lhand) then shadowControl(ragdoll, 5, 0.001, nil, nil, nil, lhand:GetPos() + horizDir * 8, holdForce, holdDamping) end
				if IsValid(rhand) then shadowControl(ragdoll, 7, 0.001, nil, nil, nil, rhand:GetPos() + horizDir * 8, holdForce, holdDamping) end
			end
		end
		if ragdoll.grabActive and time >= (ragdoll.grabWindowEndTime or 0) then
			ragdoll.grabActive = false
		end
		if (ragdoll.envGrabEndTime or 0) > 0 and time > ragdoll.envGrabEndTime then
			if IsValid(ragdoll.envConsLH_auto) then ragdoll.envConsLH_auto:Remove() ragdoll.envConsLH_auto = nil end
			if IsValid(ragdoll.envConsRH_auto) then ragdoll.envConsRH_auto:Remove() ragdoll.envConsRH_auto = nil end
			if IsValid(ragdoll.envAnchorLH) then ragdoll.envAnchorLH:Remove() ragdoll.envAnchorLH = nil end
			if IsValid(ragdoll.envAnchorRH) then ragdoll.envAnchorRH:Remove() ragdoll.envAnchorRH = nil end
			ragdoll.envGrabEndTime = 0
		end
		
		local spineBroken = (org.spine1 >= hg.organism.fake_spine1) or (org.spine2 >= hg.organism.fake_spine2) or (org.spine3 >= hg.organism.fake_spine3)
		local canHold = (org.canmove or IsValid(ply.FakeRagdoll)) and not spineBroken and not org.paralyzed
		local hasReaction = (ply.fakecd and (ply.fakecd + 4) > CurTime()) or (org.woundReactionTime and org.woundReactionTime > CurTime())
		local shouldHoldWounds = ply.organism and ply.organism.wounds and not table.IsEmpty(ply.organism.wounds) and canHold and hasReaction
			and not ragdoll.hgWoundClutchActive
		
		-- The wound hold shadow-controls both hands (plus the spine and upper
		-- arms) every tick while active. ComputeShadowControl persists on the
		-- physics objects, so when the hold stops (the entry window expires,
		-- the clutch takes over, or the body becomes uncontrollable) the last
		-- targets keep pulling the limbs - release them so the hands go free
		-- instead of staying pinned to a stale wound spot.
		if ragdoll.hgWoundHoldActive and not shouldHoldWounds then
			local release = {}
			release.secondstoarrive = 0.01
			release.maxangular = 0
			release.maxangulardamp = 0
			release.maxspeed = 0
			release.maxspeeddamp = 0
			release.teleportdistance = 0
			for _, num in ipairs({1, 2, 3, 5, 7, 10}) do
				local phys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, num))
				if IsValid(phys) then
					release.pos = phys:GetPos()
					release.angle = phys:GetAngles()
					phys:ComputeShadowControl(release)
					phys:Wake()
				end
			end
		end
		ragdoll.hgWoundHoldActive = shouldHoldWounds
		
		if shouldHoldWounds then
			local tr = {}
			tr.start = ragdoll:GetPos()
			tr.endpos = ragdoll:GetPos() - vector_up * 60
			tr.filter = {ply,ragdoll}
			local tracehuy = util.TraceLine(tr)

			if tracehuy.Hit then
				local wounds = ply.organism.wounds
				-- Find the most severe wound for more realistic reactions
				local mostSevereWound = wounds[1] -- wounds are sorted by severity
				if mostSevereWound then
					-- use bone pos/ang for proper transform
					local boneId = isnumber(mostSevereWound[4]) and mostSevereWound[4] or ragdoll:LookupBone(tostring(mostSevereWound[4]))
					local bonePos, boneAng
					if boneId then
						bonePos, boneAng = ragdoll:GetBonePosition(boneId)
					end
					local pos, ang
					if bonePos and boneAng then
						pos, ang = LocalToWorld(mostSevereWound[2], mostSevereWound[3], bonePos, boneAng)
					end
					
					-- Enhanced wound holding with pain-based intensity
					local painIntensity = math.Clamp(org.pain / 50, 0.5, 2) -- Scale based on pain level
					local woundSeverity = math.Clamp(mostSevereWound[1] / 20, 0.5, 1.5) -- Scale based on wound severity
					local holdForce = 80 * painIntensity * woundSeverity
					local holdDamping = 60 * painIntensity
					
					-- Both hands try to reach the wound, with slight variation for realism
					if pos then -- skip if bone invalid
						if not ply:KeyDown(IN_ATTACK) then
							local leftOffset = pos - (pos - lhand:GetPos()):GetNormalized() * (2 + math.sin(CurTime() * 2) * 0.5)
							shadowControl(ragdoll, 5, 0.001, nil, nil, nil, leftOffset, holdForce, holdDamping)
						end

						if not ply:KeyDown(IN_ATTACK2) then
							local rightOffset = pos - (pos - rhand:GetPos()):GetNormalized() * (2 + math.cos(CurTime() * 1.8) * 0.5)
							shadowControl(ragdoll, 7, 0.001, nil, nil, nil, rightOffset, holdForce, holdDamping)
						end
					end

					-- Body positioning for pain reaction. The tension anchors
					-- the spine and shoulders to the pelvis (the torso root),
					-- never to a live leg bone: driving the head/spine/arms to
					-- the right thigh welded the whole upper body to the legs,
					-- so every kick or pedalling motion dragged the head with
					-- it. The head itself is left to the neck joint - no more
					-- head-to-leg connection.
					if not ply:KeyDown(IN_USE) and not hasActivePosturing then
						local bodyTension = 15 * painIntensity
						local pelvis = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,0))
						if IsValid(pelvis) then
							local pelvisPos = pelvis:GetPos()
							shadowControl(ragdoll, 1, 0.001, nil, nil, nil, pelvisPos, bodyTension, 10)
							shadowControl(ragdoll, 2, 0.001, nil, nil, nil, pelvisPos, bodyTension * 1.5, 10)
							shadowControl(ragdoll, 3, 0.001, nil, nil, nil, pelvisPos, bodyTension * 1.5, 10)
						end
						-- no leg pulls here: dragging both thighs to a point in
						-- front of the spine kept the legs stretched out 24/7
						-- (and fought the crouch tuck, the kicks and the
						-- both-legs extension) whenever the body had a wound.
						-- Legs stay under the crouch/kick control below.
					end
				end
			end
		end
		
		if not wep.RagdollFunc and not reactionResult.arms then
			local force = math.max(1 - org.larm / 1.3, 0)
			if ((ply:KeyDown(IN_ATTACK) and !ishgweapon(wep)) or (ishgweapon(wep) and (not hasActivePosturing and ply:KeyDown(IN_USE) or ply:KeyDown(IN_ATTACK2)))) and !ply:KeyDown(IN_DUCK) then// || ply:InVehicle() then
				if org.canmove then
					//if !ply:InVehicle() then
						ang2:Set(angles)
						local lower = (ishgweapon(wep) and (not hasActivePosturing and ply:KeyDown(IN_USE) or ply:KeyDown(IN_ATTACK2)))
						ang2:RotateAroundAxis(angles:Right(), lower and -20 or 0)
						ang2:RotateAroundAxis(angles:Up(), lower and 20 or 10)
						ang2:RotateAroundAxis(angles:Forward(), -45)
						

						shadowControl(ragdoll, 3, 0.002, ang2, forceArm * force, forceArm_dump)
						shadowControl(ragdoll, 4, 0.002, ang2, forceArm * force, forceArm_dump)
						ang2:RotateAroundAxis(ang2:Forward(), 135)
						ang2:RotateAroundAxis(ang2:Up(), 20)
						shadowControl(ragdoll, 5, 0.001, ang2, forceArm * 2, forceArm_dump, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,5)):GetPos() + ang2:Forward() * 15 + ((ragdoll:GetPhysicsObject():GetVelocity():Length() > 150 and ragdoll:GetPhysicsObject():GetVelocity() / 224) or vector_zero), 500, 50)
						if ply:WaterLevel() == 1 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,5)):GetPos(), forceArmWater, forceArmWater_dump) end
					/*else
						ang2:Set(angles)
						ang2:RotateAroundAxis(angles:Up(), 0)
						ang2:RotateAroundAxis(angles:Right(), 0)
						ang2:RotateAroundAxis(angles:Forward(), -0)
						shadowControl(ragdoll, 5, 0.001, ang2, forceArm * 2, forceArm_dump * 2, ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_L_Hand")):GetTranslation() + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Up() * 4 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Forward() * -3 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Right() * 5 + ragdoll:GetVelocity() / 20, 5550, 1550)
					end*/
				end
			end

			if forward and IsValid(ragdoll.ConsLH) and ragdoll.ConsLH.Ent2:GetVelocity():LengthSqr() < 200 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,5)):GetPos(), forceArmForward * math.max(force, 0.8) * (IsValid(ragdoll.ConsRH) and 1 or 1), forceArmForward_dump) end
			if back and IsValid(ragdoll.ConsLH) and ragdoll.ConsLH.Ent2:GetVelocity():LengthSqr() < 200 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,0)):GetPos(), forceArmForward * math.max(force, 0.8) * (IsValid(ragdoll.ConsRH) and 1 or 1), forceArmForward_dump) end

			local force = math.max(1 - org.rarm / 1.3, 0)

			if (ply:KeyDown(IN_ATTACK2) or (ishgweapon(wep) and not hasActivePosturing and ply:KeyDown(IN_USE))) and !ply:KeyDown(IN_DUCK) then// || ply:InVehicle() then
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
						shadowControl(ragdoll, 7, 0.001, ang2, forceArm * 2, forceArm_dump, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,7)):GetPos() + ang2:Forward() * 15 + ((ragdoll:GetPhysicsObject():GetVelocity():Length() > 150 and ragdoll:GetPhysicsObject():GetVelocity() / 224) or vector_zero), ishgweapon(wep) and 500 or 500, ishgweapon(wep) and 50 or 50)
						if ply:WaterLevel() == 1 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(7):GetPos(), forceArmWater, forceArmWater_dump) end
					/*else
						ang2:Set(angles)
						ang2:RotateAroundAxis(angles:Up(), 0)
						ang2:RotateAroundAxis(angles:Right(), 0)
						ang2:RotateAroundAxis(angles:Forward(), 180)
						shadowControl(ragdoll, 7, 0.001, ang2, forceArm * 2, forceArm_dump * 2, ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetTranslation() + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Up() * 5 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Forward() * -1 + ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_R_Hand")):GetAngles():Right() * 2 + ragdoll:GetVelocity() / 20, 5550, 1550)
					end*/
				end
			end
			
			if forward and IsValid(ragdoll.ConsRH) and ragdoll.ConsRH.Ent2:GetVelocity():LengthSqr() < 200 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,7)):GetPos(), forceArmForward * math.max(force, 0.8) * (IsValid(ragdoll.ConsLH) and 1 or 1), forceArmForward_dump) end
			if back and IsValid(ragdoll.ConsRH) and ragdoll.ConsRH.Ent2:GetVelocity():LengthSqr() < 200 then shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,0)):GetPos(), forceArmForward * math.max(force, 0.8) * (IsValid(ragdoll.ConsLH) and 1 or 1), forceArmForward_dump) end

			local choking = (IsValid(ragdoll.ConsRH) and IsValid(ragdoll.ConsRH.choking) and ragdoll.ConsRH.choking) or (IsValid(ragdoll.ConsLH) and IsValid(ragdoll.ConsLH.choking) and ragdoll.ConsLH.choking)
			local chokinghead = false

			if ply:KeyDown(IN_SPEED) and ply:KeyDown(IN_WALK) then
				local trace
				tr.start = lhand:GetPos() + lhand:GetAngles():Forward() * 5
				tr.endpos = rhand:GetPos() + lhand:GetAngles():Forward() * 5
				tr.filter = ragdoll
				trace = util_TraceLine(tr)
	
				ent = trace.Entity
				
				--if IsValid(ent) and ent:IsRagdoll() and trace.PhysicsBone == realPhysNum(ent, 10) then -- Отрубил чтобы ошибок не было пока...
				--	choking = ent
				--	local head = ent:GetPhysicsObjectNum(realPhysNum(ent, 10))
				--	chokinghead = head
--
				--	if IsValid(ragdoll.ConsRH) and not IsValid(ragdoll.ConsRH.choking) then
				--		rhand:SetPos(head:GetPos())
				--		ragdoll.cooldownLH = nil
				--		ragdoll.ConsRH:Remove()
				--		ragdoll.ConsRH = nil
				--	end
	--
				--	if IsValid(ragdoll.ConsLH) and not IsValid(ragdoll.ConsLH.choking) then
				--		lhand:SetPos(head:GetPos())
				--		ragdoll.cooldownRH = nil
				--		ragdoll.ConsLH:Remove()
				--		ragdoll.ConsLH = nil
				--	end
				--end
			end

			if ply:KeyDown(IN_SPEED) and org.canmove then
				--and org.shock < fakeshockFall
				phys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 5))
				if (ragdoll.cooldownLH or 0) < time and not IsValid(ragdoll.ConsLH) then
					
					local trace
					for i = 1,3 do
						if trace and trace.Hit and not trace.HitSky then continue end
						tr.start = phys:GetPos()
						tr.endpos = phys:GetPos() + phys:GetAngles():Right() * 6 + phys:GetAngles():Up() * (i - 2) * 3
						tr.filter = ragdoll
						trace = util_TraceLine(tr)
					end
					
					if IsValid(choking) or (trace.Hit and not trace.HitSky) then
						ent = IsValid(choking) and choking or trace.Entity

						if IsValid(choking) then
							lhand:SetPos(chokinghead:GetPos())
						end

						local cons
						if not (rulesEnabled and mainVelLen > 250) then
							cons = constraint.Weld(ragdoll, ent, realPhysNum(ragdoll, 5), IsValid(choking) and realPhysNum(choking, 10) or trace.PhysicsBone, 0, false, false)
						end
						if IsValid(cons) then
							ragdoll.cooldownLH = time + 0.5
							ragdoll.ConsLH = cons
							ragdoll.LHHoldStart = time
							cons.choking = choking
							-- Dry hand-on-body thud: the old flesh1-10 sounds were wet
							-- meat squelches, which did not fit grabbing clothes/a body.
							ragdoll:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 50, math.random(108, 124), 0.65)
							for i = 1, 4 do
								if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
								ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, -45, 0))
							end
							--pedor ny norm
						end

						local useent = ent.Use and ent or false 
						if useent and not useent:IsVehicle() then useent:Use(ply) end
						--DA NORM SAM PEDOR!!!!
						local wep = ent:IsWeapon() and ent or false
						ply.force_pickup = true
						if IsValid(wep) and hook.Run("PlayerCanPickupWeapon", ply, wep) then ply:PickupWeapon(wep) end
						ply.force_pickup = nil
					end
				end
			else
				if IsValid(ragdoll.ConsLH) then
					ragdoll.ConsLH:Remove()
					ragdoll.ConsLH = nil
					ragdoll.LHHoldStart = nil
					for i = 1, 4 do
						if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
						ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
					end
				end
			end

			if ply:KeyDown(IN_WALK) and org.canmove and !ishgweapon(wep) then
				--and org.shock < fakeshockFall
				phys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 7))
				if (ragdoll.cooldownRH or 0) < time and not IsValid(ragdoll.ConsRH) then
					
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

						if IsValid(choking) then
							rhand:SetPos(chokinghead:GetPos())
						end
						
						local cons
						if not (rulesEnabled and mainVelLen > 250) then
							cons = constraint.Weld(ragdoll, ent, realPhysNum(ragdoll, 7), IsValid(choking) and realPhysNum(choking, 10) or trace.PhysicsBone, 0, false, false)
						end
						if IsValid(cons) then
							ragdoll.cooldownRH = time + 0.5
							ragdoll.ConsRH = cons
							ragdoll.RHHoldStart = time
							cons.choking = choking
							-- Same dry grab thud as the left hand (no wet squelch).
							ragdoll:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 55, math.random(108, 124), 0.65)
							for i = 1, 4 do
								if not ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1") then continue end
								ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1"), Angle(0, -45, 0))
							end
						end

						local useent = ent.Use and ent or false 
						if useent and not useent:IsVehicle() then useent:Use(ply) end

						local wep = ent:IsWeapon() and ent or false
						ply.force_pickup = true
						if IsValid(wep) and hook.Run("PlayerCanPickupWeapon", ply, wep) then ply:PickupWeapon(wep) end
						ply.force_pickup = nil
					end
				end
			else
				if IsValid(ragdoll.ConsRH) then
					ragdoll.ConsRH:Remove()
					ragdoll.ConsRH = nil
					ragdoll.RHHoldStart = nil
					for i = 1, 4 do
						if not ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1") then continue end
						ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
					end
				end
			end
		else
			if ply:KeyDown(IN_ATTACK2) and org.canmove then
				if wep.RagdollFunc then
					wep:RagdollFunc(ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,7)):GetPos() + angles:Forward() * 15 + ((ragdoll:GetPhysicsObject():GetVelocity():Length() > 150 and ragdoll:GetPhysicsObject():GetVelocity() / 224) or vector_zero), angles, ragdoll)
				end
			end
		end

		-- Swing a door open away from the kicking body. Plain Fire("open") has
		-- no activator, so a prop_door_rotating can swing into the kicker's
		-- face; openawayfrom (named-entity trick, same as the legkick anim)
		-- always opens it the correct way. Brush doors only understand Open.
		local function openDoorFromKick(door, kicker)
			if not IsValid(door) then return end

			local class = door:GetClass()

			if (class == "prop_door_rotating" or class == "func_door_rotating") and IsValid(kicker) then
				local oldname = kicker:GetName()
				kicker:SetName((oldname or "") .. kicker:EntIndex())
				door:Fire(class == "prop_door_rotating" and "openawayfrom" or "open", kicker:GetName(), 0, kicker, kicker)
				kicker:SetName(oldname)
			else
				door:Fire("open", "", 0)
			end
		end

		-- Kick damage function
		local function doKickDamage(ragdoll, footBone, ply, kickForce)
			local foot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, footBone))
			if not IsValid(foot) then return end
			
			local footPos = foot:GetPos()
			local footAng = foot:GetAngles()
			
			-- Trace from foot forward to detect hits
			local tr = {}
			tr.start = footPos
			tr.endpos = footPos + footAng:Forward() * 25 + footAng:Up() * 10
			tr.filter = {ragdoll, ply}
			tr.mins = Vector(-3, -3, -3)
			tr.maxs = Vector(3, 3, 3)
			local trace = util.TraceHull(tr)
			
			if trace.Hit and IsValid(trace.Entity) then
				local ent = trace.Entity

				-- Doors: the trace reaches past the foot, so the ragdoll often
				-- never physically touches the door and Ragdoll Collide never
				-- fires. Open it straight from the kick, with the wood impact
				-- sound instead of the bone crunch.
				if hgIsDoor(ent) then
					if (ent.hgKickOpenCd or 0) < time then
						ent.hgKickOpenCd = time + 1
						openDoorFromKick(ent, ragdoll)

						local surf = util.GetSurfaceData(trace.SurfaceProps or 0)
						local impact = surf and (surf.impactHardSound or surf.impactSoftSound)
						if impact and impact != "" then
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

				local harm = dmginfo:GetDamage() / 100
				local hitgroup = (footBone == 13) and HITGROUP_LEFTLEG or HITGROUP_RIGHTLEG
				hook.Run("HomigradDamage", ent, dmginfo, hitgroup, ent, harm)
				
				-- Set 2-second cooldown after successful damage
				ragdoll.kickCooldownEnd = time + 2
				
				-- Play the kick impact: a dry body thud on people. For props and
				-- the world use that surface's own impact sound, so a kick never
				-- plays the bone-break crunch (bones/bone1-8.mp3).
				if ent:IsPlayer() or ent:IsRagdoll() or ent:IsNPC() then
					ragdoll:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 70, math.random(92, 108))
				else
					local surf = util.GetSurfaceData(trace.SurfaceProps or 0)
					local impact = surf and (surf.impactHardSound or surf.impactSoftSound)
					if impact and impact != "" then
						sound.Play(impact, trace.HitPos, 65, math.random(95, 110), 0.8)
					end
				end
				
				-- Add some visual feedback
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

		--\\ Both legs actually extended + a movement key = the dash/slide: the
		-- body lies flat and loses most (not all) of its friction against the
		-- floor - ice-like contact on the pelvis and both legs so momentum
		-- carries the body naturally. No force, no boost.
		-- The slick is driven by the actual leg-out flags set by the kick code
		-- below, not by the held keys alone: a kick on cooldown, a broken leg,
		-- a reaction or a stun clears the flags, so the body can never stay icy
		-- while the legs are not really extending. It also only runs while the
		-- ragdoll has real floor contact: the slick is a floor-slide effect, and
		-- applying it midair would leave the pelvis/legs icy when the body should
		-- simply fall. Runs BEFORE the kick blocks, so it reads the flags from
		-- the previous tick. Only the pelvis and the two legs are made slippery;
		-- extending the arms (punching, aiming) never changes the body friction.
		do
			local moveHeld = ply:KeyDown(IN_FORWARD) or ply:KeyDown(IN_BACK)
				or ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT)

			local bothOut = allowFakeKick
				and ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_DUCK)
				and moveHeld
				and org.canmove and not inmove and not ply:InVehicle()
				and not reactionResult.legs
				and ragdoll.hgLeftLegOut == true and ragdoll.hgRightLegOut == true
				and fakeLegsGrounded(ragdoll, ply)
				and (org.lleg or 0) < 1 and not org.llegdislocation and not org.llegamputated
				and (org.rleg or 0) < 1 and not org.rlegdislocation and not org.rlegamputated

			if bothOut then
				if not ragdoll.hgLegsSlick then
					ragdoll.hgLegsSlick = true
					ragdoll.hgLegsSlickMats = {}

					for _, bonePhys in ipairs({0, 8, 9, 11, 12, 13, 14}) do
						local physIndex = realPhysNum(ragdoll, bonePhys)
						local phys = ragdoll:GetPhysicsObjectNum(physIndex)

						-- Dedupe by physics object index and never remember "ice"
						-- as the original material (protects models with missing bones).
						if IsValid(phys) and ragdoll.hgLegsSlickMats[physIndex] == nil then
							local mat = phys:GetMaterial()
							if mat == nil or mat == "" or mat == "default" or mat == "ice" then mat = "flesh" end

							ragdoll.hgLegsSlickMats[physIndex] = mat
							phys:SetMaterial("ice")
							phys:Wake()
						end
					end
				end
			elseif ragdoll.hgLegsSlick then
				hg.RestoreLegsSlick(ragdoll)
			end
		end

		-- Left leg kick system (LMB + Duck, with or without a weapon)
		local leftKickHeld = allowFakeKick and ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_DUCK)
			and org.canmove and not inmove and !ply:InVehicle()
			and (org.lleg or 0) < 1 and not org.llegdislocation

        if leftKickHeld and (ragdoll.kickCooldownEnd or 0) <= time then
			-- Track when kick started
			if ragdoll.leftKickStartTime == 0 then
				ragdoll.leftKickStartTime = time
				ragdoll.leftKickDamageDealt = false -- Reset damage flag for new kick
				playFakeKickSound(ragdoll, true)
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end
			
			-- Extend left leg for kick - stays extended while keys are held
			local lthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 11))
			local lcalf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 12))
			local lfoot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 13))
			ragdoll.hgLeftLegOut = false
			
			if IsValid(lthigh) and IsValid(lcalf) and IsValid(lfoot) then
				ragdoll.hgLeftLegOut = true
				-- Kick animation angles - adjusted for more natural forward kick
				local kickAng1 = Angle(0, 0, 0)
				local kickAng2 = Angle(0, 0, 0)
				local kickAng3 = Angle(0, 0, 0)
				
				kickAng1:Set(angles)
				kickAng1:RotateAroundAxis(angles:Right(), 8) -- Further reduced thigh lift for lower extension
				kickAng1:RotateAroundAxis(angles:Up(), 3) -- Counter rightward bend with slight left rotation
				
				kickAng2:Set(angles)
				kickAng2:RotateAroundAxis(angles:Right(), 25) -- Reduced calf extension for lower positioning
				kickAng2:RotateAroundAxis(angles:Up(), 2) -- Counter rightward bend
				
				kickAng3:Set(angles)
				kickAng3:RotateAroundAxis(angles:Right(), 18) -- Reduced foot angle for lower kick
				kickAng3:RotateAroundAxis(angles:Up(), 1) -- Slight counter to rightward bend
				
				-- Apply kick forces continuously while keys are held
				shadowControl(ragdoll, 11, 0.001, kickAng1, forceKick, forceKick_dump)
				shadowControl(ragdoll, 12, 0.001, kickAng2, forceKick * 1.2, forceKick_dump)
				shadowControl(ragdoll, 13, 0.001, kickAng3, forceKick * 0.8, forceKick_dump)
				
				-- Timed damage system: damage only once between 0.15s and 0.25s after starting
				local holdTime = time - ragdoll.leftKickStartTime
				if holdTime >= 0.15 and holdTime <= 0.25 and not ragdoll.leftKickDamageDealt then
					doKickDamage(ragdoll, 13, ply, forceKick)
					ragdoll.leftKickDamageDealt = true -- Mark damage as dealt
				end
			end
		else
			-- Reset kick start time and damage flag when keys are released
			-- (or while the kick is on cooldown: the rest of the hook keeps running)
			ragdoll.leftKickStartTime = 0
			ragdoll.leftKickDamageDealt = false
			ragdoll.hgLeftLegOut = false
		end

		-- Right leg kick system (RMB + Duck when not holding weapon)
		local rightKickHeld = allowFakeKick and ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_DUCK)
			and org.canmove and not inmove and !ply:InVehicle()
			and not reactionResult.legs and (org.rleg or 0) < 1 and not org.rlegdislocation

        if rightKickHeld and (ragdoll.kickCooldownEnd or 0) <= time then
			-- Track when kick started
			if ragdoll.rightKickStartTime == 0 then
				ragdoll.rightKickStartTime = time
				ragdoll.rightKickDamageDealt = false -- Reset damage flag for new kick
				playFakeKickSound(ragdoll, false)
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end
			
			-- Extend right leg for kick - stays extended while keys are held
			local rthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 8))
			local rcalf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 9))
			local rfoot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 14))
			ragdoll.hgRightLegOut = false
			
			if IsValid(rthigh) and IsValid(rcalf) and IsValid(rfoot) then
				ragdoll.hgRightLegOut = true
				-- Kick animation angles - adjusted for more natural forward kick
				local kickAng1 = Angle(0, 0, 0)
				local kickAng2 = Angle(0, 0, 0)
				local kickAng3 = Angle(0, 0, 0)
				
				kickAng1:Set(angles)
				kickAng1:RotateAroundAxis(angles:Right(), 8) -- Further reduced thigh lift for lower extension
				kickAng1:RotateAroundAxis(angles:Up(), -3) -- Counter rightward bend with slight left rotation
				
				kickAng2:Set(angles)
				kickAng2:RotateAroundAxis(angles:Right(), 25) -- Reduced calf extension for lower positioning
				kickAng2:RotateAroundAxis(angles:Up(), -2) -- Counter rightward bend
				
				kickAng3:Set(angles)
				kickAng3:RotateAroundAxis(angles:Right(), 18) -- Reduced foot angle for lower kick
				kickAng3:RotateAroundAxis(angles:Up(), -1) -- Slight counter to rightward bend
				
				-- Apply kick forces continuously while keys are held
				shadowControl(ragdoll, 8, 0.001, kickAng1, forceKick, forceKick_dump)
				shadowControl(ragdoll, 9, 0.001, kickAng2, forceKick * 1.2, forceKick_dump)
				shadowControl(ragdoll, 14, 0.001, kickAng3, forceKick * 0.8, forceKick_dump)
				
				-- Timed damage system: damage only once between 0.15s and 0.25s after starting
				local holdTime = time - ragdoll.rightKickStartTime
				if holdTime >= 0.15 and holdTime <= 0.25 and not ragdoll.rightKickDamageDealt then
					doKickDamage(ragdoll, 14, ply, forceKick)
					ragdoll.rightKickDamageDealt = true -- Mark damage as dealt
				end
			end
		else
			-- Reset kick start time and damage flag when keys are released
			-- (or while the kick is on cooldown: the rest of the hook keeps running)
			ragdoll.rightKickStartTime = 0
			ragdoll.rightKickDamageDealt = false
			ragdoll.hgRightLegOut = false
		end

		-- Zavtra yje
		if IsValid(ragdoll.ConsLH) and IsValid(ragdoll.ConsRH) and IsValid(ragdoll.ConsLH.choking) and ragdoll.ConsLH.choking == ragdoll.ConsRH.choking then
			local choking1 = ragdoll.ConsLH.choking	
			local head = choking1:GetPhysicsObjectNum(realPhysNum(choking1, 10))
			lhand:SetPos(head:GetPos())
			rhand:SetPos(head:GetPos())

			--print("huy")
		end

		-- Stamina loss for climbing/crawling while holding onto objects
		local isMoving = (ply:KeyDown(IN_FORWARD) or ply:KeyDown(IN_BACK) or ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT)) and not inmove and not ply:InVehicle()
		local hasLeftHand = IsValid(ragdoll.ConsLH)
		local hasRightHand = IsValid(ragdoll.ConsRH)
		local hasBothHands = hasLeftHand and hasRightHand
		
		-- Initialize stamina loss cooldown if not exists
		ragdoll.staminaLossCooldown = ragdoll.staminaLossCooldown or 0
		
		if isMoving and (hasLeftHand or hasRightHand) and org.canmove and ragdoll.staminaLossCooldown < time then
			local staminaLoss = 0
			
			if hasBothHands then
				staminaLoss = 8 -- Both hands holding while moving
			elseif hasLeftHand or hasRightHand then
				staminaLoss = 4 -- One hand holding while moving
			end
			
			if staminaLoss > 0 and org.stamina and org.stamina[1] then
				org.stamina[1] = math.max(org.stamina[1] - staminaLoss, 0)
				ragdoll.staminaLossCooldown = time + 0.25 -- Cooldown to prevent spam (4 times per second max)
			end
		end

		if rulesEnabled then
			if IsValid(ragdoll.ConsLH) then
				if mainVelLen > 250 then
					ragdoll.ConsLH:Remove()
					ragdoll.ConsLH = nil
					ragdoll.LHHoldStart = nil
					for i = 1, 4 do
						if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
						ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
					end
				else
                    if ragdoll.groundDist and ragdoll.groundDist > 5 then
                        ragdoll.LHHoldStart = ragdoll.LHHoldStart or time
                        if (time - ragdoll.LHHoldStart) > 7 then
                            ragdoll.ConsLH:Remove()
                            ragdoll.ConsLH = nil
                            ragdoll.LHHoldStart = nil
                            for i = 1, 4 do
                                if not ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1") then continue end
                                ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_L_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
                            end
                        end
                    else
                        ragdoll.LHHoldStart = nil
                    end
				end
			end

			if IsValid(ragdoll.ConsRH) then
				if mainVelLen > 250 then
					ragdoll.ConsRH:Remove()
					ragdoll.ConsRH = nil
					ragdoll.RHHoldStart = nil
					for i = 1, 4 do
						if not ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1") then continue end
						ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
					end
				else
                    if ragdoll.groundDist and ragdoll.groundDist > 5 then
                        ragdoll.RHHoldStart = ragdoll.RHHoldStart or time
                        if (time - ragdoll.RHHoldStart) > 7 then
                            ragdoll.ConsRH:Remove()
                            ragdoll.ConsRH = nil
                            ragdoll.RHHoldStart = nil
                            for i = 1, 4 do
                                if not ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1") then continue end
                                ragdoll:ManipulateBoneAngles(ragdoll:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1"), Angle(0, 0, 0))
                            end
                        end
                    else
                        ragdoll.RHHoldStart = nil
                    end
				end
			end
		end

		if ply:KeyDown(IN_MOVELEFT) and not inmove and !ply:InVehicle() then
			if org.canmove then
				local angle = spine:GetAngles()
				angle[3] = angle[3] - 20 * (ragdoll:IsOnFire() and 1.5 or 1)
				--ragdoll, physNumber, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp
				shadowControl(ragdoll, 1, 0.001, angle, 490, 1000)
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

		if ply:KeyDown(IN_MOVERIGHT) and not inmove and !ply:InVehicle() then
			if org.canmove and not org.otrub then
				local angle = spine:GetAngles()
				angle[3] = angle[3] + 20 * (ragdoll:IsOnFire() and 1.5 or 1)
				shadowControl(ragdoll, 1, 0.001, angle, 490, 90)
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

		-- Simple leg control system - переделываю ебучий подкат
		if not inmove and org.canmove and ply.FakeRagdoll == ragdoll then
			-- Crouch pose must not fight an active kick.
			if ply:KeyDown(IN_DUCK) and not ply:KeyDown(IN_ATTACK) and not ply:KeyDown(IN_ATTACK2) then
				-- Body-relative crouch: knees come up toward the chest, heels fold
				-- back under the hips. Only the player's yaw is used, so looking up
				-- or down cannot rotate the pose (the old eye-angle version did).
				local bodyForward = Angle(0, ply:EyeAngles().y, 0):Forward()
				local bodyRight = bodyForward:Cross(vector_up)

				-- Position targets instead of angle targets. An angle target on a
				-- ragdoll leg leaves the hip/knee locked: the leg shoots out straight
				-- and stays stiff even after Ctrl is released. A position pull lets
				-- the joints fold along their own limits and clears that lock.
				local function TuckLeg(thighLogical, calfLogical, footLogical, side)
					local thigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, thighLogical))
					local calf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, calfLogical))
					local foot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, footLogical))
					if not (IsValid(thigh) and IsValid(calf) and IsValid(foot)) then return end

					local hipPos = thigh:GetPos()
					local kneeNow = calf:GetPos()
					local thighLen = hipPos:Distance(kneeNow)
					local calfLen = kneeNow:Distance(foot:GetPos())
					if thighLen < 1 or calfLen < 1 then return end

					local kneeDir = (bodyForward * 0.80 + vector_up * 0.60 + bodyRight * (side * 0.12)):GetNormalized()

					-- No thigh position hold. A position target on the thigh sits at
					-- the thigh's current world position, so it anchors the limb
					-- (and the body hanging from it) and made a faked body slowly
					-- float while Ctrl was held. Folding only the knee keeps the
					-- crouch pose while leaving the body free to fall.
					--
					-- No foot hold either. The foot target sat below the knee, so
					-- driving the foot there pressed it into the ground every tick;
					-- once the knee reached its fold limit the reaction pushed the
					-- whole body up through the leg joints and the body hovered on
					-- its tucked legs (plus the two servos fighting through the knee
					-- joint made the legs jitter). The feet stay free: the knees
					-- fold, the heels drop under the hips on their own and the
					-- body's weight simply sits it down on the ground.
					shadowControl(ragdoll, calfLogical, 0.13, nil, nil, nil, hipPos + kneeDir * thighLen, 380, 230)
				end

				-- Each leg is only driven while it is intact and still attached.
				if (org.lleg or 0) < 1 and not org.llegdislocation and not org.llegamputated then
					TuckLeg(11, 12, 13, -1)
				end
				if (org.rleg or 0) < 1 and not org.rlegdislocation and not org.rlegamputated then
					TuckLeg(8, 9, 14, 1)
				end
			end
		end
	end
	-- Passive choke struggle overlay: runs after all normal fake bone control
	-- so the pedalling legs and neck-prying hands win over the standing pose.
	if hg.ChokeStruggle then
		for ply, ragdoll in pairs(hg.ragdollFake) do
			if IsValid(ragdoll) then
				hg.ChokeStruggle(ragdoll, ply)
			end
		end
	end

	-- Conscious wound clutching: also after the standing pose, so the hand can
	-- stay on the wound, and after the choke overlay so a strangled player
	-- still pries at the strangler (the clutch skips strangled bodies).
	if hg.WoundClutch then
		for ply, ragdoll in pairs(hg.ragdollFake) do
			if IsValid(ragdoll) then
				hg.WoundClutch(ragdoll, ply)
			end
		end
	end
end)

--[[ The automatic fall grab welds a ragdoll hand to whatever is in front of
	it (usually a ledge or a railing) and only drops that weld again after up
	to 1.6s, from inside the fake Think loop. If the ragdoll stops being
	controlled before that (the player dies, gets stunned, or gets up) the
	loop never reaches its cleanup and the hand stays welded in midair on the
	corpse forever. The auto grab also creates an invisible, non-solid plate
	to weld to, and that plate is not removed along with the ragdoll.

	Drop every grip and its anchor here so the arm just goes limp instead of
	staying caught in the air. ]]
function hg.ClearFakeHandGrabs(ragdoll)
	if not IsValid(ragdoll) then return end

	for _, key in ipairs({"ConsLH", "ConsRH", "envConsLH_auto", "envConsRH_auto"}) do
		local cons = ragdoll[key]
		if IsValid(cons) then cons:Remove() end
		ragdoll[key] = nil
	end

	for _, key in ipairs({"envAnchorLH", "envAnchorRH"}) do
		local anchor = ragdoll[key]
		if IsValid(anchor) then anchor:Remove() end
		ragdoll[key] = nil
	end

	ragdoll.grabActive = false
	ragdoll.envGrabEndTime = 0
end

hook.Add("PlayerDeath", "homigrad-fake-control", function(ply)
	local ragdoll = ply.FakeRagdoll
	if not IsValid(ragdoll) then return end

	local hadGrip = IsValid(ragdoll.ConsLH) or IsValid(ragdoll.ConsRH)
	hg.ClearFakeHandGrabs(ragdoll)

	if hadGrip then
		for _, side in ipairs({"L", "R"}) do
			for i = 1, 4 do
				local id = ragdoll:LookupBone("ValveBiped.Bip01_" .. side .. "_Finger" .. tostring(i) .. "1")
				if id then ragdoll:ManipulateBoneAngles(id, Angle(0, 0, 0)) end
			end
		end
	end
end)

-- getting up hands control back before the ragdoll is removed: clear the grab
-- now so the falling body is not still welded to a ledge in its last second
hook.Add("Fake Up", "homigrad-fake-control", function(ply, ragdoll)
	hg.ClearFakeHandGrabs(ragdoll)
end)
