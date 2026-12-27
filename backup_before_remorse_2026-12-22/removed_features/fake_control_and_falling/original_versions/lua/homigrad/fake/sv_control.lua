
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

-- Undoes the both-legs ice-slick friction. Called whenever control is lost
-- (kick keys released, stun, getup, death) so a ragdoll never keeps the
-- "ice" materials once the player is no longer controlling it.
function hg.RestoreLegsSlick(ragdoll)
	if not IsValid(ragdoll) or not ragdoll.hgLegsSlick then return end
	ragdoll.hgLegsSlick = false

	for i, bonePhys in ipairs({0, 8, 9, 11, 12, 13, 14}) do
		local phys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, bonePhys))

		if IsValid(phys) then
			phys:SetMaterial(ragdoll.hgLegsSlickMats and ragdoll.hgLegsSlickMats[i] or "flesh")
			phys:Wake()
		end
	end

	ragdoll.hgLegsSlickMats = nil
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
	if hg.Dropkick then hg.Dropkick.Reset(ragdoll) end
	ragdoll.kickCooldownEnd = 0 -- Track when kick cooldown ends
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
local forceKick = 800
local forceKick_dump = 600
local kickDamage = 12
local kickCooldown = 1.2
local allowFakeKick = true

-- The kick whoosh/effort sound. This is intentionally NOT an impact sound;
-- the actual hit uses the regular leg-kick impact set in
-- sv_ragdoll_kick_damage.lua.
-- either of the two plays for either leg (was: one fixed sound per leg)
local fakeKickSounds = {
	"homigrad/fakekick/fakekick1.mp3",
	"homigrad/fakekick/fakekick2.mp3",
}
local function playFakeKickSound(ragdoll, isLeft)
	if not IsValid(ragdoll) then return end
	ragdoll:EmitSound(fakeKickSounds[math.random(#fakeKickSounds)], 52, math.random(96, 104), 0.55)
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

-- Every fake-hand weld that lands on another ragdoll goes through here.
-- Anything that is currently standing up gets its getup cancelled, just like
-- taking a shot mid-animation.
local function OnGrabWeld(ply, target, physBone, cons)
	if not IsValid(target) or not target:IsRagdoll() then return end
	local owner = hg.RagdollOwner and hg.RagdollOwner(target)
	if not IsValid(owner) then return end
	if (IsValid(owner.GetupAnim) or owner.GetupRaising) and hg.CancelGetup then
		hg.CancelGetup(owner)
	end
end

local player_GetHumans = player.GetHumans

hook.Add("Think", "Fake", function()
	hg.humans_cached = player_GetHumans()

	-- Defensive: if the fake module failed to load, this hook used to throw
	-- "pairs(table expected, got nil" thousands of times per second. It should
	-- simply do nothing until the table exists.
	hg.ragdollFake = hg.ragdollFake or {}
	hg.FakeLoopRanAt = CurTime() -- heartbeat for the wound clutch log
	for ply, ragdoll in pairs(hg.ragdollFake) do
		if not IsValid(ragdoll) then
			hg.ragdollFake[ply] = nil
			continue
		end

		if hg.WoundClutchLog and IsValid(ply) and (ply.hgWCLoopLogT or 0) < CurTime() then
			ply.hgWCLoopLogT = CurTime() + 5
			local o = ply.organism
			hg.WoundClutchLog(string.format("[fakeloop] %s faked, otrub=%s wounds=%d arterial=%d stun=%.1f",
				ply:Nick(), tostring(o and o.otrub), #(o and o.wounds or {}), #(o and o.arterialwounds or {}),
				o and o.stun and (o.stun - CurTime()) or 0))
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
			ply.lastFake = 0
			ply:SetNetVar("lastFake",0)
			-- a brief stun only pauses the wound clutch (the grip stays on);
			-- anything else that takes control away resets it
			local org = ply.organism
			local stunLeft = org and (org.stun or 0) - CurTime() or 0
			if stunLeft > 0 and stunLeft <= 1.5 and hg.PauseWoundClutch then
				hg.PauseWoundClutch(ragdoll)
				if hg.WoundClutchDebug then hg.WoundClutchDebug(ply, "short stun: grip paused, not released") end
			else
				if hg.ResetWoundClutch then hg.ResetWoundClutch(ragdoll) end
				if hg.WoundClutchDebug then hg.WoundClutchDebug(ply, "control blocked by a CanControlFake hook (stun, neck/leg artery, euphoria, choke...)") end
			end
			continue
		end

		-- A stand-up (sv_getup.lua) or WWE animation owns the ragdoll bones.
		-- Do not fight it with fake control, and release the both-legs kick
		-- slick. The short "raise torso" phase before a back stand-up is NOT
		-- blocked: it works by holding +use through this normal control.
		if IsValid(ragdoll.AnimModule)
			or IsValid(ply.GetupAnim)
			or (ply.WWE_HoldDownUntil or 0) > CurTime() then
			if hg.RestoreLegsSlick then hg.RestoreLegsSlick(ragdoll) end
			if hg.ResetWoundClutch then hg.ResetWoundClutch(ragdoll) end
			if hg.WoundClutchDebug then hg.WoundClutchDebug(ply, "getup / WWE animation owns the body") end
			ragdoll.lastCallTime = SysTime()
			continue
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

        -- hg_stiffening_test: an unconscious body barely answers the control
        -- loop, so it holds its pose like a statue. Postures still apply, just
        -- very slowly, and this is read every tick by hg.ShadowControl.
        local neckCutOwns = org.hgNeckSlashActive
            or (org.hgNeckSlashAt and (CurTime() - org.hgNeckSlashAt) < 3)
        if org.otrub and not neckCutOwns and hg.StiffeningEnabled and hg.StiffeningEnabled() then
            ragdoll.power = 0.15
        end


		local inmove = false
		
		if (org.lightstun < CurTime()) and (tracehuy.Hit or ply.FakeRagdoll ~= ragdoll) and org.spine1 < hg.organism.fake_spine1 and org.canmove and ((ply.lastFake and (ply.lastFake) > CurTime()) or ply.FakeRagdoll ~= ragdoll) then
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
						-- Limb damage writes HitBones under the limb's name, and the
						-- shared `bonename` lookup above applied that impulse to the
						-- head too. Only head/neck damage may loosen the head.
						if name == "ValveBiped.Bip01_Head1" then
							bone_impulse = ply.HitBones and ply.HitBones[name] or CurTime()
						end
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

			if ply.FakeRagdoll ~= ragdoll then
				if hg.ResetWoundClutch then hg.ResetWoundClutch(ragdoll) end
				if hg.WoundClutchDebug then hg.WoundClutchDebug(ply, "ragdoll is not the player's current fake body") end
				continue
			end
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
			ragdoll.groundHit = gtrace.Hit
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
					if IsValid(targetEnt) and targetEnt:IsRagdoll() then
						OnGrabWeld(ply, targetEnt, targetBone, cons)
					end
					if IsValid(pelvisObj) then
						pelvisObj:SetVelocity(pelvisVel * 0.3)
						pelvisObj:ApplyForceCenter(vector_up * 320)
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
		-- Legacy two-hand wound pose. It ignored arterial wounds, pulled the
		-- torso toward the thigh, and fought the dedicated shadow-control
		-- clutch in sv_wound_clutch.lua. The clutch is now the single writer
		-- to the arm chain, so keep this disabled.
		local shouldHoldWounds = false
		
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

					-- Body positioning for pain reaction
					if not ply:KeyDown(IN_USE) and not hasActivePosturing then
						local bodyTension = 15 * painIntensity
						-- Do not drag the head (phys 10) toward the right thigh:
						-- that physically tied the head to the leg and twisted the
						-- neck into a broken look. Z-City has this line disabled.
						shadowControl(ragdoll, 1, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,8)):GetPos(), bodyTension, 10)
						shadowControl(ragdoll, 2, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,8)):GetPos(), bodyTension * 1.5, 10)
						shadowControl(ragdoll, 3, 0.001, nil, nil, nil, ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll,8)):GetPos(), bodyTension * 1.5, 10)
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
			-- Fractured: choking someone with Alt+E while faked (weapon_hands_sh
			-- ChokeHoldFaked) drives both ragdoll hands, so the Shift / Alt hand
			-- grabs below must not weld them to something mid-choke
			-- (inlined below, not a local: this function is near Lua's local limit)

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

			if ply:KeyDown(IN_SPEED) and org.canmove and not (IsValid(wep) and wep.GetIsChoking and wep:GetIsChoking()) then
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
							if IsValid(ent) and ent:IsRagdoll() then
								OnGrabWeld(ply, ent, IsValid(choking) and realPhysNum(choking, 10) or (trace and trace.PhysicsBone) or 0, cons)
							end
							-- Ragdoll impact audio removed.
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

			if ply:KeyDown(IN_WALK) and org.canmove and !ishgweapon(wep) and not (IsValid(wep) and wep.GetIsChoking and wep:GetIsChoking()) then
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
							local grabTarget = IsValid(choking) and choking or ent
							if IsValid(grabTarget) and grabTarget:IsRagdoll() then
								OnGrabWeld(ply, grabTarget, IsValid(choking) and realPhysNum(choking, 10) or (trace and trace.PhysicsBone) or 0, cons)
							end
							-- Ragdoll impact audio removed.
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

		-- Kick damage function
		local function FakeRagdollGrounded(ragdoll)
			if not IsValid(ragdoll) then return false end
			if ragdoll:IsOnGround() then return true end

			if ragdoll.groundHit == true and (tonumber(ragdoll.groundDist) or 999) <= 40 then
				return true
			end

			-- The cached ground trace can be stale/negative while the body is
			-- still resting on a prop. Re-check from the body centre before
			-- deciding a kick is airborne.
			local center = ragdoll:WorldSpaceCenter()
			local tr = util.TraceLine({
				start = center + vector_up * 4,
				endpos = center - vector_up * 96,
				filter = {ragdoll},
				mask = MASK_SOLID,
			})
			return tr.Hit and (center.z - tr.HitPos.z) <= 50
		end

		local function doKickDamage(ragdoll, footBone, ply, kickForce, dmgMul)
			-- Airborne leg extensions are handled by sv_ragdoll_kick_damage
			-- with the heavy dropkick formula. Applying the old 12-damage
			-- ground kick here as well would double-dip and break that formula.
			if not FakeRagdollGrounded(ragdoll) and hg.Dropkick then return false end
			local foot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, footBone))
			if not IsValid(foot) then return end
			
			local footPos = foot:GetPos()
			local footAng = foot:GetAngles()

			-- Ground kicks extend the leg toward the crosshair, not wherever
			-- the prone foot happens to point. Torso/feet orientation after a
			-- flop is extremely variable; a short foot-forward trace missed
			-- most grounded targets.
			local aim = ply.GetAimVector and ply:GetAimVector() or footAng:Forward()
			aim = Vector(aim.x or 0, aim.y or 0, 0)
			if aim:LengthSqr() < 0.0001 then
				aim = footAng:Forward()
				aim = Vector(aim.x, aim.y, 0)
			end
			if aim:LengthSqr() < 0.0001 then aim = Vector(1, 0, 0) end
			aim:Normalize()
			
			-- The leg itself has to touch them: along the shin to just past the
			-- sole, then the way the foot came since the last tick.
			local calf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, footBone == 13 and 12 or 9))
			local shin = IsValid(calf) and calf:GetPos() or footPos - aim * 14
			local along = footPos - shin
			if along:LengthSqr() < 1 then along = Vector(aim.x, aim.y, 0) end
			along:Normalize()
			local reach = {
				start = shin,
				endpos = footPos + along * 9,
				filter = {ragdoll, ply},
				mins = Vector(-4, -4, -4),
				maxs = Vector(4, 4, 4),
				mask = MASK_SHOT, -- hitboxes, not the big box around a player
			}
			local trace = util.TraceHull(reach)
			if not IsValid(trace.Entity) then
				reach.start = footPos - foot:GetVelocity() * engine.TickInterval() * 1.5
				reach.endpos = footPos + along * 5
				trace = util.TraceHull(reach)
			end

			if trace.Hit and IsValid(trace.Entity) then
				local ent = trace.Entity
				local dmginfo = DamageInfo()
				dmginfo:SetDamage(kickDamage * (dmgMul or 1))
				dmginfo:SetAttacker(ply)
				dmginfo:SetInflictor(ragdoll)
				dmginfo:SetDamageType(DMG_CLUB)
				dmginfo:SetDamageForce(aim * kickForce * 15)
				dmginfo:SetDamagePosition(trace.HitPos)
				
				ent:TakeDamageInfo(dmginfo)

				-- Make the ragdoll react at the limb that was actually hit instead of
				-- always shoving the torso.
				if ent:IsRagdoll() then
					local hitPhysBone = trace.PhysicsBone
					local hitPhys = (type(hitPhysBone) == "number" and hitPhysBone >= 0) and ent:GetPhysicsObjectNum(hitPhysBone) or nil
					if not IsValid(hitPhys) then hitPhys = ent:GetPhysicsObject() end
					if IsValid(hitPhys) then
						hitPhys:ApplyForceOffset(aim * kickForce * 8, trace.HitPos)
					end
				end

				-- 80% chance to force whoever is being kicked into the ragdoll/fake state.
				local victim = ent:IsPlayer() and ent or (ent:IsRagdoll() and hg.RagdollOwner(ent)) or nil
				if IsValid(victim) and victim:IsPlayer() and victim:Alive() and not IsValid(victim.FakeRagdoll) and math.random() < 0.8 then
					hg.Fake(victim)
				end

				-- the kicker sees and hears that it landed (cl_frac_kick_charge.lua)
				if (IsValid(victim) and victim:IsPlayer()) or ent:IsNPC() or ent:IsRagdoll() then
					ply:SetNWFloat("FracKickHitPow", math.Clamp((dmgMul or 1) / 2.5, 0.3, 1))
					ply:SetNWFloat("FracKickHitAt", CurTime())
				end

				local harm = dmginfo:GetDamage() / 100
				local hitgroup = (footBone == 13) and HITGROUP_LEFTLEG or HITGROUP_RIGHTLEG
				hook.Run("HomigradDamage", ent, dmginfo, hitgroup, ent, harm)
				
				-- Set 2-second cooldown after successful damage
				ragdoll.kickCooldownEnd = time + 2
				
				-- Play kick sound
				ragdoll:EmitSound("weapons/melee/blunt_light" .. math.random(1, 8) .. ".wav", 70, math.random(90, 110), 0.50)
				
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

		--\\ Charged ground kicks (one leg, on the ground): holding pulls the leg
		-- in, releasing fires it. Power grows with the hold up to CHARGE_MAX:
		-- damage 12 -> 30 (x1 .. x2.5), push x1 .. x2.2. Airborne kicks
		-- (dropkicks) and both-legs (slide) keep the old instant extension.
		local KC = hg.FakeKickCharge
		if not KC then
			KC = { MIN = 0.08, MAX = 1.0, FIRE = 0.35, DMG = 1.5, PUSH = 1.2 }
			hg.FakeKickCharge = KC
		end

		-- bones = {thigh, calf, foot} phys numbers; up = +1 left leg, -1 right leg
		-- pull 0..1 = chambered (knee to chest, shin folded back), nil = extended
		-- extra: degrees added to the thigh (higher chamber / higher snap)
		local function KickLegPose(bones, up, force, pull, extra)
			local a1, a2, a3 = Angle(0, 0, 0), Angle(0, 0, 0), Angle(0, 0, 0)
			a1:Set(angles) a2:Set(angles) a3:Set(angles)
			local r = angles:Right()
			local u = angles:Up()
			extra = extra or 0
			if pull then
				a1:RotateAroundAxis(r, 8 + 52 * pull + extra)
				a2:RotateAroundAxis(r, 25 - 120 * pull)
				a3:RotateAroundAxis(r, 18 - 100 * pull)
			else
				a1:RotateAroundAxis(r, 8 + extra)
				a2:RotateAroundAxis(r, 25 - extra * 0.5)
				a3:RotateAroundAxis(r, 18 - extra * 0.3)
			end
			a1:RotateAroundAxis(u, 3 * up)
			a2:RotateAroundAxis(u, 2 * up)
			a3:RotateAroundAxis(u, 1 * up)
			shadowControl(ragdoll, bones[1], 0.001, a1, force, forceKick_dump)
			shadowControl(ragdoll, bones[2], 0.001, a2, force * 1.2, forceKick_dump)
			shadowControl(ragdoll, bones[3], 0.001, a3, force * 0.8, forceKick_dump)
		end

		-- called every tick the kick key is held on the ground with one leg
		local function KickCharge(side, bones, up)
			local key = side .. "KickCharge"
			ragdoll[key] = ragdoll[key] or time
			ragdoll[side .. "KickFireEnd"] = nil
			local held = time - ragdoll[key]
			local pull = math.min(held / 0.35, 1)
			pull = 1 - (1 - pull) ^ 3
			-- after the leg is chambered it keeps winding up until full
			-- power: the knee comes higher and, near full, the leg trembles
			local c = math.Clamp((held - KC.MIN) / (KC.MAX - KC.MIN), 0, 1)
			local tension = math.Clamp((held - 0.35) / math.max(KC.MAX - 0.35, 0.01), 0, 1)
			local tremble = tension > 0.6 and math.sin(time * 38) * 2.5 * (tension - 0.6) / 0.4 or 0
			KickLegPose(bones, up, forceKick * (1 + 0.3 * tension), pull, 14 * tension + tremble)
			-- the owner's screen shows the charge (throttled: only real changes go out)
			if math.abs((ragdoll.fracKickChargeSent or 0) - c) >= 0.05 or (c >= 1 and ragdoll.fracKickChargeSent ~= 1) then
				ragdoll.fracKickChargeSent = c
				ragdoll:SetNWFloat("FracKickCharge", c)
			end
		end

		-- called every tick the kick key is NOT held. Fires a charged kick on
		-- release and keeps driving it; returns true while that kick runs so
		-- the caller doesn't reset the attempt yet.
		local function KickRelease(side, bones, up, footBone, canAct)
			local ck, fk = side .. "KickCharge", side .. "KickFireEnd"
			if ragdoll[ck] then
				local held = time - ragdoll[ck]
				ragdoll[ck] = nil
				if ragdoll.fracKickChargeSent and ragdoll.fracKickChargeSent ~= 0 then
					ragdoll.fracKickChargeSent = 0
					ragdoll:SetNWFloat("FracKickCharge", 0)
				end
				if canAct and held >= KC.MIN then
					local c = math.Clamp((held - KC.MIN) / (KC.MAX - KC.MIN), 0, 1)
					ragdoll[side .. "KickPower"] = c
					ragdoll[fk] = time + KC.FIRE
					ragdoll[side .. "KickDamageDealt"] = false
					playFakeKickSound(ragdoll, side == "left")
					ragdoll:SetNWFloat("FracKickFired", CurTime() + c * 0.001) -- changes even on a repeat
					ragdoll:SetNWFloat("FracKickFiredPow", c)
				end
			end
			local fireEnd = ragdoll[fk]
			if not fireEnd then return false end
			if time >= fireEnd or not canAct then
				ragdoll[fk] = nil
				return false
			end
			local c = ragdoll[side .. "KickPower"] or 0
			-- snap: the first 0.08s overshoots higher with extra force, then
			-- the leg settles into the held extension
			local since = time - (fireEnd - KC.FIRE)
			local snap = since < 0.08 and (1 - since / 0.08) or 0
			KickLegPose(bones, up, forceKick * (1 + 1.4 * c + 0.8 * snap * c), nil, 12 * snap * c)
			if not ragdoll[side .. "KickDamageDealt"] and time >= fireEnd - KC.FIRE + 0.05
				and (ragdoll.kickCooldownEnd or 0) <= time then
				if doKickDamage(ragdoll, footBone, ply, forceKick * (1 + KC.PUSH * c), 1 + KC.DMG * c) then
					if hg.Dropkick then hg.Dropkick.Landed(ragdoll) end
					ragdoll[side .. "KickDamageDealt"] = true
				end
			end
			return true
		end

		--\\ Both legs extended (LMB + RMB while ducking): the body lies flat and
		-- loses most (not all) of its friction against the floor - ice-like
		-- contact on the pelvis and legs so momentum carries the body naturally.
		-- No force, no boost. Runs BEFORE the kick blocks: those `return` out of
		-- the hook while a kick cooldown is active, which would skip everything
		-- after them.
		-- The slick ONLY applies while control is actively being held: the kick
		-- key combos and control flags are re-checked here every tick instead of
		-- trusting the kick start times alone, so the friction returns to normal
		-- the moment control is lost.
		do
			local controlHeld = allowFakeKick
				and ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_DUCK)
				and org.canmove and not inmove and not ply:InVehicle()

			local leftLegOut = (ragdoll.leftKickStartTime or 0) > 0
			local rightLegOut = (ragdoll.rightKickStartTime or 0) > 0
			local bothOut = controlHeld and leftLegOut and rightLegOut

			if bothOut and not ragdoll.hgLegsSlick then
				ragdoll.hgLegsSlick = true
				ragdoll.hgLegsSlickMats = {}

				for i, bonePhys in ipairs({0, 8, 9, 11, 12, 13, 14}) do
					local phys = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, bonePhys))

					if IsValid(phys) then
						ragdoll.hgLegsSlickMats[i] = phys:GetMaterial()
						phys:SetMaterial("ice")
						phys:Wake()
					end
				end
			elseif not bothOut and ragdoll.hgLegsSlick then
				hg.RestoreLegsSlick(ragdoll)
			end
		end

		-- Leg drive for an extended (uncharged) kick. One leg, or the first
		-- 0.35s of both: the full snap. Both legs held longer: eased over 0.25s
		-- to a loose hold (~25% force, slower arrival) so the body can still
		-- roll, slide and be pushed instead of going rigid.
		local bothLegsHeld = ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_ATTACK2)

		-- attack keys already held when the body went down (crouch-shooting,
		-- punching) must not start a kick and its charge cue: kicks arm only
		-- once both attack keys have been let go inside the ragdoll
		if ragdoll.fracKickArmed == nil then
			ragdoll.fracKickArmed = not ply:KeyDown(IN_ATTACK) and not ply:KeyDown(IN_ATTACK2)
		elseif not ragdoll.fracKickArmed and not ply:KeyDown(IN_ATTACK) and not ply:KeyDown(IN_ATTACK2) then
			ragdoll.fracKickArmed = true
		end

		local function BothLegsDrive(held)
			if not bothLegsHeld or held < 0.35 then return 0.001, forceKick, forceKick_dump end
			local k = 1 - math.Clamp((held - 0.35) / 0.25, 0, 1) * 0.75
			return 0.001 + (1 - k) * 0.25, forceKick * k, forceKick_dump * k
		end

		-- Left leg kick system (LMB + Duck, with or without a weapon)
        if allowFakeKick and ragdoll.fracKickArmed and ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_DUCK) and org.canmove and not inmove and !ply:InVehicle() and (org.lleg or 0) < 1 and not org.llegdislocation then
			-- Check if kick cooldown is active
			if ragdoll.kickCooldownEnd > time then
				-- Reset kick start time during cooldown
				if hg.Dropkick then hg.Dropkick.Resolve(ragdoll, org, "left", time) end
				ragdoll.leftKickStartTime = 0
				ragdoll.leftKickCharge = nil if ragdoll.fracKickChargeSent then ragdoll.fracKickChargeSent = nil ragdoll:SetNWFloat("FracKickCharge", 0) end
				-- (this used to `return`, which ended the whole Think for every
				-- ragdolled player after this one; now only this kick is skipped)
			else
			-- one leg on the ground charges; airborne / both legs extend at once
			local chargeL = not ply:KeyDown(IN_ATTACK2) and FakeRagdollGrounded(ragdoll)
			-- pressed again while a charged kick is still out: that kick ends,
			-- a new charge starts (KickCharge clears the fire window)
			-- Track when kick started
			if ragdoll.leftKickStartTime == 0 then
				ragdoll.leftKickStartTime = time
				ragdoll.leftKickDamageDealt = false -- Reset damage flag for new kick
				if hg.Dropkick then hg.Dropkick.Begin(ragdoll, "left") end
				if not chargeL then playFakeKickSound(ragdoll, true) end -- charged: on release
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end
			if not chargeL then ragdoll.leftKickCharge = nil if ragdoll.fracKickChargeSent then ragdoll.fracKickChargeSent = nil ragdoll:SetNWFloat("FracKickCharge", 0) end end

			-- Extend left leg for kick - stays extended while keys are held
			local lthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 11))
			local lcalf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 12))
			local lfoot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 13))

			if chargeL and IsValid(lthigh) and IsValid(lcalf) and IsValid(lfoot) then
				KickCharge("left", { 11, 12, 13 }, 1)
			elseif IsValid(lthigh) and IsValid(lcalf) and IsValid(lfoot) then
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
				
				-- Apply kick forces continuously while keys are held. Both legs
				-- out (the slide) snaps out, then relaxes to a loose hold so the
				-- body is not locked rigid to the aim
				local ss, fk, fd = BothLegsDrive(time - ragdoll.leftKickStartTime)
				shadowControl(ragdoll, 11, ss, kickAng1, fk, fd)
				shadowControl(ragdoll, 12, ss, kickAng2, fk * 1.2, fd)
				shadowControl(ragdoll, 13, ss, kickAng3, fk * 0.8, fd)
				
				-- Timed damage system: try from shortly after the extension
				-- starts. If the target is not in range yet, keep trying until
				-- the kick ends; the successful hit sets its own cooldown.
				local holdTime = time - ragdoll.leftKickStartTime
				if holdTime >= 0.12 and not ragdoll.leftKickDamageDealt then
					local hit = doKickDamage(ragdoll, 13, ply, forceKick)
					if hit then
						if hg.Dropkick then hg.Dropkick.Landed(ragdoll) end
						ragdoll.leftKickDamageDealt = true
					end
				end
			end
			end -- cooldown else
		else
			-- a charged kick fires on release and runs for KC.FIRE; the attempt
			-- (dropkick stamina, start time) resolves once it's over
			local canActL = allowFakeKick and org.canmove and not inmove and not ply:InVehicle()
				and (org.lleg or 0) < 1 and not org.llegdislocation
			if not KickRelease("left", { 11, 12, 13 }, 1, 13, canActL) then
				-- Reset kick start time and damage flag when keys are released
				if hg.Dropkick then hg.Dropkick.Resolve(ragdoll, org, "left", time) end
				ragdoll.leftKickStartTime = 0
				ragdoll.leftKickDamageDealt = false
			end
		end

		-- Right leg kick system (RMB + Duck when not holding weapon)
        if allowFakeKick and ragdoll.fracKickArmed and ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_DUCK) and org.canmove and not inmove and !ply:InVehicle() and not reactionResult.legs and (org.rleg or 0) < 1 and not org.rlegdislocation then
			-- Check if kick cooldown is active
			if ragdoll.kickCooldownEnd > time then
				-- Reset kick start time during cooldown
				if hg.Dropkick then hg.Dropkick.Resolve(ragdoll, org, "right", time) end
				ragdoll.rightKickStartTime = 0
				ragdoll.rightKickCharge = nil if ragdoll.fracKickChargeSent then ragdoll.fracKickChargeSent = nil ragdoll:SetNWFloat("FracKickCharge", 0) end
				-- (used to `return` - see the left leg)
			else
			-- one leg on the ground charges; airborne / both legs extend at once
			local chargeR = not ply:KeyDown(IN_ATTACK) and FakeRagdollGrounded(ragdoll)
			-- Track when kick started
			if ragdoll.rightKickStartTime == 0 then
				ragdoll.rightKickStartTime = time
				ragdoll.rightKickDamageDealt = false -- Reset damage flag for new kick
				if hg.Dropkick then hg.Dropkick.Begin(ragdoll, "right") end
				if not chargeR then playFakeKickSound(ragdoll, false) end -- charged: on release
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end
			if not chargeR then ragdoll.rightKickCharge = nil if ragdoll.fracKickChargeSent then ragdoll.fracKickChargeSent = nil ragdoll:SetNWFloat("FracKickCharge", 0) end end

			-- Extend right leg for kick - stays extended while keys are held
			local rthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 8))
			local rcalf = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 9))
			local rfoot = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 14))

			if chargeR and IsValid(rthigh) and IsValid(rcalf) and IsValid(rfoot) then
				KickCharge("right", { 8, 9, 14 }, -1)
			elseif IsValid(rthigh) and IsValid(rcalf) and IsValid(rfoot) then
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
				
				-- Apply kick forces continuously while keys are held (see left)
				local ss, fk, fd = BothLegsDrive(time - ragdoll.rightKickStartTime)
				shadowControl(ragdoll, 8, ss, kickAng1, fk, fd)
				shadowControl(ragdoll, 9, ss, kickAng2, fk * 1.2, fd)
				shadowControl(ragdoll, 14, ss, kickAng3, fk * 0.8, fd)
				
				-- Timed damage system: try from shortly after the extension
				-- starts. If the target is not in range yet, keep trying until
				-- the kick ends; the successful hit sets its own cooldown.
				local holdTime = time - ragdoll.rightKickStartTime
				if holdTime >= 0.12 and not ragdoll.rightKickDamageDealt then
					local hit = doKickDamage(ragdoll, 14, ply, forceKick)
					if hit then
						if hg.Dropkick then hg.Dropkick.Landed(ragdoll) end
						ragdoll.rightKickDamageDealt = true
					end
				end
			end
			end -- cooldown else
		else
			local canActR = allowFakeKick and org.canmove and not inmove and not ply:InVehicle()
				and not reactionResult.legs and (org.rleg or 0) < 1 and not org.rlegdislocation
			if not KickRelease("right", { 8, 9, 14 }, -1, 14, canActR) then
				-- Reset kick start time and damage flag when keys are released
				if hg.Dropkick then hg.Dropkick.Resolve(ragdoll, org, "right", time) end
				ragdoll.rightKickStartTime = 0
				ragdoll.rightKickDamageDealt = false
			end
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
			-- Crouch pose must not fight an active kick, and must never drive a
			-- broken or dislocated leg (that is what made the leg stretch).
			if ply:KeyDown(IN_DUCK) and not ply:KeyDown(IN_ATTACK) and not ply:KeyDown(IN_ATTACK2) and (org.lleg or 0) < 1 and (org.rleg or 0) < 1 and not org.llegdislocation and not org.rlegdislocation
				and not ragdoll.leftKickFireEnd and not ragdoll.rightKickFireEnd then -- a released charged kick owns the legs
				local lthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 11))
				local rthigh = ragdoll:GetPhysicsObjectNum(realPhysNum(ragdoll, 8))

				if lthigh and rthigh then

					local legAng1 = Angle(0, 0, 0)
					local legAng2 = Angle(0, 0, 0)
					local spinaept = Angle(0, 0, 0) -- спина хуево работает, а pelvis не дает ноге вперед перекинуться, оставлю углы но передвижение уберу нахуй (я это написал для владика или других кто в код полезет)

					--сочные бедра
					legAng1:Set(angles)

					legAng1:RotateAroundAxis(angles:Right(), 80)
					legAng1:RotateAroundAxis(angles:Forward(), -40)
					legAng1:RotateAroundAxis(angles:Up(), -70)

					legAng2:Set(angles)

					legAng2:RotateAroundAxis(angles:Right(), 60)
					legAng2:RotateAroundAxis(angles:Forward(), -40)
					legAng2:RotateAroundAxis(angles:Up(), -70)

					--spine228 или pelvis upd:оказалось хуйнёй
					spinaept:Set(angles)

					spinaept:RotateAroundAxis(angles:Right(), 0)
					spinaept:RotateAroundAxis(angles:Forward(), 0)
					spinaept:RotateAroundAxis(angles:Up(), 0)



					--shadowControl(ragdoll, 0, 0.001, spinaept, 1000, 200) --хуета, раньше лучше работало upd: я ебланил, и теперь более менее норм upd2: эта хуета
					shadowControl(ragdoll, 11, 0.001, legAng1, 200, 10)
					shadowControl(ragdoll, 8, 0.001, legAng2, 200, 10)


					local calfAng1 = Angle(0, 0, 0)
					local calfAng2 = Angle(0, 0, 0)

					--нажки (удалили ступни чтобы не выглядело херово и топорно)
					calfAng1:Set(legAng1)

					calfAng1:RotateAroundAxis(angles:Right(), -90)
					calfAng1:RotateAroundAxis(angles:Forward(), 0)
					calfAng1:RotateAroundAxis(angles:Up(), 0)

					calfAng2:Set(legAng2)

					calfAng2:RotateAroundAxis(angles:Right(), -90)
					calfAng2:RotateAroundAxis(angles:Forward(), 0)
					calfAng2:RotateAroundAxis(angles:Up(), 0)

					shadowControl(ragdoll, 12, 0.001, calfAng1, 150, 10)
					shadowControl(ragdoll, 9, 0.001, calfAng2, 150, 10)
				 --владик, я не думаю что код на тот подкат подойдет, как только будет время сделай сюды новый, я углы поменяю потом и сделаю дропкик upd: мне лень, идите нахуй
				end
			end
		end

		-- Last writer to the arm chain: the clutching shadow controls must
		-- override the normal standing/weapon arm pose, not fight it.
		if hg.WoundClutch then
			-- Errors are reported (throttled), never swallowed: a silent pcall
			-- here hid every clutch failure.
			local ok, err = pcall(hg.WoundClutch, ragdoll, ply)
			if not ok and (hg.WoundClutchErrT or 0) < CurTime() then
				hg.WoundClutchErrT = CurTime() + 5
				ErrorNoHalt("[WoundClutch] " .. tostring(err) .. "\n")
				if hg.WoundClutchLog then hg.WoundClutchLog("[woundclutch] ERROR: " .. tostring(err)) end
			end
		end
	end
end)

hook.Add("PlayerDeath", "homigrad-fake-control", function(ply)
	local ragdoll = ply.FakeRagdoll
	if not IsValid(ragdoll) then return end
	if hg.RestoreLegsSlick then hg.RestoreLegsSlick(ragdoll) end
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

