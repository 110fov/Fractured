Dropkick = Dropkick or {}
_G.Dropkick = Dropkick

local function GetHG()
	local h = rawget(_G, "hg")
	if h and not h.Dropkick then h.Dropkick = Dropkick end
	return h
end

local trackedPlayers = {}
local trackedRagdolls = {}
local fieldTracked = {}

Dropkick._trackedPlayers = trackedPlayers
Dropkick._trackedRagdolls = trackedRagdolls

local function IsPlayerEnt(ent)
	return IsValid(ent) and ent:IsPlayer() and ent or nil
end

local function IsRagdollEnt(ent)
	return IsValid(ent) and ent:IsRagdoll() and ent or nil
end

local function ExplicitFakeRagdoll(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return nil end

	local rag = ply.FakeRagdoll
	if IsRagdollEnt(rag) then return rag end

	if ply.GetNWEntity then
		rag = ply:GetNWEntity("FakeRagdoll")
		if IsRagdollEnt(rag) then return rag end
	end

	if ply.GetFakeRagdoll then
		local ok, r = pcall(ply.GetFakeRagdoll, ply)
		if ok and IsRagdollEnt(r) then return r end
	end

	return nil
end

function Dropkick.GetFakeRagdoll(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return nil end

	local rag = ExplicitFakeRagdoll(ply)
	if not rag and SERVER then
		local h = GetHG()
		local map = h and h.ragdollFake
		if type(map) == "table" then rag = IsRagdollEnt(map[ply]) end
	end
	if rag then
		if SERVER and trackedPlayers[ply] ~= rag then
			trackedPlayers[ply] = rag
			trackedRagdolls[rag] = ply
			fieldTracked[ply] = ExplicitFakeRagdoll(ply) == rag
		end
		return rag
	end

	if SERVER then
		local tracked = trackedPlayers[ply]
		if IsRagdollEnt(tracked) then
			if fieldTracked[ply] then
				trackedPlayers[ply] = nil
				trackedRagdolls[tracked] = nil
				fieldTracked[ply] = nil
			else
				return tracked
			end
		else
			trackedPlayers[ply] = nil
			if tracked then trackedRagdolls[tracked] = nil end
			fieldTracked[ply] = nil
		end
	end

	local h = GetHG()
	if h and h.GetCurrentCharacter then
		local ok, r = pcall(h.GetCurrentCharacter, ply)
		if ok and IsRagdollEnt(r) then return r end
	end

	return nil
end

function Dropkick.RegisterFake(ply, rag)
	if not IsPlayerEnt(ply) or not IsRagdollEnt(rag) then return false end

	trackedPlayers[ply] = rag
	trackedRagdolls[rag] = ply
	if ExplicitFakeRagdoll(ply) == rag then fieldTracked[ply] = true end

	return true
end

function Dropkick.UnregisterFake(ply, rag)
	if IsValid(ply) then
		local r = trackedPlayers[ply]
		if r and (not rag or rag == r) then
			trackedRagdolls[r] = nil
			trackedPlayers[ply] = nil
			fieldTracked[ply] = nil
		end
	end

	if IsValid(rag) then
		local p = trackedRagdolls[rag]
		if p then
			trackedRagdolls[rag] = nil
			if trackedPlayers[p] == rag then
				trackedPlayers[p] = nil
				fieldTracked[p] = nil
			end
		end
	end
end

function Dropkick.GetOwner(rag)
	rag = IsRagdollEnt(rag)
	if not rag then return nil end

	local ply = IsPlayerEnt(trackedRagdolls[rag])
	if ply then return ply end

	ply = IsPlayerEnt(rag.ply)
	if ply then return ply end

	if rag.GetNWEntity then
		for _, key in ipairs({ "ply", "owner", "FakeRagdollOwner" }) do
			ply = IsPlayerEnt(rag:GetNWEntity(key))
			if ply then return ply end
		end
	end

	if type(rag.organism) == "table" then
		ply = IsPlayerEnt(rag.organism.owner)
		if ply then return ply end
	end

	local h = GetHG()
	if h and h.RagdollOwner then
		local ok, r = pcall(h.RagdollOwner, rag)
		ply = ok and IsPlayerEnt(r) or nil
		if ply then return ply end
	end

	if SERVER then
		for _, p in ipairs(player.GetAll()) do
			if Dropkick.GetFakeRagdoll(p) == rag then return p end
		end
	end

	return nil
end

function Dropkick.GetOrganism(ply, rag)
	local viaHook = hook.Run("DropkickGetOrganism", ply, rag)
	if type(viaHook) == "table" then return viaHook end

	if IsValid(ply) then
		if type(ply.organism) == "table" then return ply.organism end
		if ply.GetOrganism then
			local ok, org = pcall(ply.GetOrganism, ply)
			if ok and type(org) == "table" then return org end
		end
	end

	if IsValid(rag) and type(rag.organism) == "table" then return rag.organism end

	return nil
end

if not SERVER then
	local vignette = Material("vgui/gradient-u")
	local vignetteL = Material("vgui/gradient-l")
	local shown, lastFired, firedAt, firedPow = 0, 0, -10, 0

	concommand.Add("frac_kick_check", function()
		local lply = LocalPlayer()
		print("model:", lply:GetModel())
		for _, s in ipairs({ "kick_pistol_base", "kick_pistol_base_crouch", "kick_pistol_25_base", "kick_pistol_45_base", "curbstomp_base" }) do
			local id, dur = lply:LookupSequence(s)
			print(string.format("  %-26s seq %d  len %.2fs", s, id or -1, dur or 0))
		end
	end)

	hook.Add("HUDPaint", "DropkickChargeCue", function()
		local lply = LocalPlayer()
		local rag = nil
		if IsValid(lply) and lply:Alive() then
			rag = Dropkick.GetFakeRagdoll(lply)
		end

		local charge = IsValid(rag) and rag:GetNWFloat("FracKickCharge", 0) or 0
		shown = Lerp(math.min(FrameTime() * 12, 1), shown, charge)

		if IsValid(rag) then
			local f = rag:GetNWFloat("FracKickFired", 0)
			if f ~= lastFired then
				if lastFired ~= 0 or f > CurTime() - 1 then
					firedAt, firedPow = RealTime(), rag:GetNWFloat("FracKickFiredPow", 0)
				end
				lastFired = f
			end
		end

		local sw, sh = ScrW(), ScrH()
		if shown > 0.01 then
			local pulse = shown >= 0.97 and (0.5 + 0.5 * math.sin(RealTime() * 14)) or 0
			local a = (60 + 90 * shown + 40 * pulse)
			local depth = sh * (0.08 + 0.14 * shown)
			surface.SetMaterial(vignette)
			surface.SetDrawColor(0, 0, 0, a)
			surface.DrawTexturedRect(0, 0, sw, depth)
			surface.DrawTexturedRectUV(0, sh - depth, sw, depth, 0, 1, 1, 0)
			surface.SetMaterial(vignetteL)
			surface.DrawTexturedRect(0, 0, depth, sh)
			surface.DrawTexturedRectUV(sw - depth, 0, depth, sh, 1, 0, 0, 1)

			draw.NoTexture()
			local cx, cy, r = sw / 2, sh / 2 + sh * 0.06, math.floor(sh * 0.018)
			local segs = 24
			for i = 0, segs - 1 do
				local on = (i + 1) / segs <= shown + 0.001
				local ang = math.rad(-90 + i / segs * 360)
				surface.SetDrawColor(255, 255, 255, on and (190 + 65 * pulse) or 28)
				surface.DrawRect(cx + math.cos(ang) * r - 1, cy + math.sin(ang) * r - 1, 3, 3)
			end
		end

		local t = RealTime() - firedAt
		if t < 0.35 then
			local k = 1 - t / 0.35
			surface.SetDrawColor(255, 255, 255, 22 * k * (0.4 + firedPow))
			surface.DrawRect(0, 0, sw, sh)
			local cx, cy = sw / 2, sh / 2 + sh * 0.06
			local r = sh * (0.018 + 0.05 * (1 - k))
			draw.NoTexture()
			for i = 0, 31 do
				local ang = math.rad(i / 32 * 360)
				surface.SetDrawColor(255, 255, 255, 200 * k)
				surface.DrawRect(cx + math.cos(ang) * r - 1, cy + math.sin(ang) * r - 1, 2, 2)
			end
		end
	end)

	return
end

GetHG()

local function PrintLine(msg)
	if PrintMessage then
		PrintMessage(HUD_PRINTTALK, msg)
	end
	print(msg)
end

local KICK_SPEED_THRESHOLD = 500
local MAX_KICK_DAMAGE = 5
local KICK_DAMAGE_MULTIPLIER = 0.008
local KICK_DAMAGE_COOLDOWN = 0.8

local AIR_KICK_SPEED_THRESHOLD = 300
local AIR_KICK_MIN_DAMAGE = 22
local AIR_KICK_DAMAGE_MULTIPLIER = 0.08
local AIR_KICK_SPEED_REF = 450
local AIR_KICK_MAX_EXTEND_TIME = 0.15
local AIR_KICK_KNOCKBACK = 900
local AIR_KICK_MAX_KNOCKBACK = 320
local AIR_KICK_FORCE_MULTIPLIER = 40
local AIR_KICK_FORCE_DAMAGE_CAP = 45
local LIMB_PUSH_MULTIPLIER = 4.0
local AIR_KICK_SPINE_CAP = 0.2
Dropkick.SPINE_CAP = AIR_KICK_SPINE_CAP

local FORCE_KICK = 800
local FORCE_KICK_DUMP = 600
local KICK_DAMAGE = 12
local KICK_COOLDOWN = 2.0
local ALLOW_FAKE_KICK = true

local KC_DEFAULT = { MIN = 0.08, MAX = 1.0, FIRE = 0.35, DMG = 1.5, PUSH = 1.2 }

local KICKED_RAGDOLL_MAX_SPEED = 1400
local KICKED_RAGDOLL_MAX_ANGULAR = 1400
local kickedRagdollClampUntil = {}

local DROPKICK_LAUNCH_TIMEOUT = 4
local pendingDropkickLaunch = {}

local MISS_STAMINA_LOSS = 35
local GROUND_MISS_STAMINA_LOSS = 5
local MISS_MIN_HOLD = 0.15

local function ResetKickTrack(ragdoll)
	if not IsValid(ragdoll) then return end
	ragdoll.leftKickAttempt = false
	ragdoll.rightKickAttempt = false
	ragdoll.leftKickHit = false
	ragdoll.rightKickHit = false
	ragdoll.leftKickAir = false
	ragdoll.rightKickAir = false
end

local function BeginKickTrack(ragdoll, side)
	if not IsValid(ragdoll) then return end
	ragdoll[side .. "KickAttempt"] = true
	ragdoll[side .. "KickHit"] = false

	local grounded = ragdoll:IsOnGround()
		or (tonumber(ragdoll.groundDist) and ragdoll.groundDist <= 28)
	ragdoll[side .. "KickAir"] = not grounded
end

local function MarkKickHit(ragdoll, side)
	if not IsValid(ragdoll) then return end
	ragdoll[side .. "KickHit"] = true
end

local function MarkKickLanded(ragdoll)
	if not IsValid(ragdoll) then return end
	ragdoll.leftKickHit = true
	ragdoll.rightKickHit = true
end

local function ResolveKickTrack(ragdoll, org, side, time, ply)
	if not IsValid(ragdoll) then return end

	local attemptKey = side .. "KickAttempt"
	local hitKey = side .. "KickHit"
	local startKey = side .. "KickStartTime"

	if not ragdoll[attemptKey] then return end

	if not ragdoll[hitKey]
		and (ragdoll[startKey] or 0) > 0
		and (time - ragdoll[startKey]) >= MISS_MIN_HOLD then
		local loss = ragdoll[side .. "KickAir"] and MISS_STAMINA_LOSS or GROUND_MISS_STAMINA_LOSS
		local applied = false

		if Dropkick.ApplyMissPenalty then
			Dropkick.ApplyMissPenalty(ply, ragdoll, org, side, loss)
			applied = true
		elseif type(org) == "table" then
			local stamina = org.stamina
			if type(stamina) == "table" and type(stamina[1]) == "number" then
				stamina[1] = math.max(stamina[1] - loss, 0)
				applied = true
			end
		end

		if not applied then
			hook.Run("DropkickMissed", IsValid(ply) and ply or Dropkick.GetOwner(ragdoll), ragdoll, org, side, loss)
		end
	end

	ragdoll[attemptKey] = nil
	ragdoll[hitKey] = nil
	ragdoll[side .. "KickAir"] = nil
end

Dropkick.Reset = ResetKickTrack
Dropkick.Begin = BeginKickTrack
Dropkick.Hit = MarkKickHit
Dropkick.Landed = MarkKickLanded
Dropkick.Resolve = ResolveKickTrack

local BONE_PELVIS = "ValveBiped.Bip01_Pelvis"
local BONE_HEAD = "ValveBiped.Bip01_Head1"
local BONE_L_THIGH = "ValveBiped.Bip01_L_Thigh"
local BONE_L_CALF = "ValveBiped.Bip01_L_Calf"
local BONE_L_FOOT = "ValveBiped.Bip01_L_Foot"
local BONE_R_THIGH = "ValveBiped.Bip01_R_Thigh"
local BONE_R_CALF = "ValveBiped.Bip01_R_Calf"
local BONE_R_FOOT = "ValveBiped.Bip01_R_Foot"

local LEFT_LEG_BONES = { BONE_L_THIGH, BONE_L_CALF, BONE_L_FOOT }
local RIGHT_LEG_BONES = { BONE_R_THIGH, BONE_R_CALF, BONE_R_FOOT }
local SLICK_BONES = { BONE_PELVIS, BONE_R_THIGH, BONE_R_CALF, BONE_L_THIGH, BONE_L_CALF, BONE_L_FOOT, BONE_R_FOOT }

local function NormBone(name)
	if not name then return nil end
	return string.lower(name)
end

local KICK_BONES = {}
local LEG_BONES = {}
local LEFT_LEG_SET = {}
local RIGHT_LEG_SET = {}
local KICK_AREA_NAMES = {}
local BODY_AREA_NAMES = {}

local function AddSet(set, ...)
	for _, name in ipairs({ ... }) do set[NormBone(name)] = true end
end

AddSet(KICK_BONES,
	"ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_R_Thigh",
	"ValveBiped.Bip01_Head1")

AddSet(LEG_BONES,
	"ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_R_Thigh")

AddSet(LEFT_LEG_SET, "ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot")
AddSet(RIGHT_LEG_SET, "ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot")

for _, pair in ipairs({
	{ "ValveBiped.Bip01_L_Thigh", "left thigh" },
	{ "ValveBiped.Bip01_L_Calf", "left calf" },
	{ "ValveBiped.Bip01_L_Foot", "left foot" },
	{ "ValveBiped.Bip01_R_Thigh", "right thigh" },
	{ "ValveBiped.Bip01_R_Calf", "right calf" },
	{ "ValveBiped.Bip01_R_Foot", "right foot" },
	{ "ValveBiped.Bip01_Head1", "head" },
}) do
	KICK_AREA_NAMES[NormBone(pair[1])] = pair[2]
end

for _, pair in ipairs({
	{ "ValveBiped.Bip01_Head1", "head" },
	{ "ValveBiped.Bip01_Neck1", "neck" },
	{ "ValveBiped.Bip01_Spine4", "upper chest" },
	{ "ValveBiped.Bip01_Spine2", "chest" },
	{ "ValveBiped.Bip01_Spine1", "torso" },
	{ "ValveBiped.Bip01_Spine", "stomach" },
	{ "ValveBiped.Bip01_Pelvis", "pelvis" },
	{ "ValveBiped.Bip01_L_Clavicle", "left shoulder" },
	{ "ValveBiped.Bip01_R_Clavicle", "right shoulder" },
	{ "ValveBiped.Bip01_L_UpperArm", "left upper arm" },
	{ "ValveBiped.Bip01_R_UpperArm", "right upper arm" },
	{ "ValveBiped.Bip01_L_Forearm", "left forearm" },
	{ "ValveBiped.Bip01_R_Forearm", "right forearm" },
	{ "ValveBiped.Bip01_L_Hand", "left hand" },
	{ "ValveBiped.Bip01_R_Hand", "right hand" },
	{ "ValveBiped.Bip01_L_Thigh", "left thigh" },
	{ "ValveBiped.Bip01_R_Thigh", "right thigh" },
	{ "ValveBiped.Bip01_L_Calf", "left calf" },
	{ "ValveBiped.Bip01_R_Calf", "right calf" },
	{ "ValveBiped.Bip01_L_Foot", "left foot" },
	{ "ValveBiped.Bip01_R_Foot", "right foot" },
}) do
	BODY_AREA_NAMES[NormBone(pair[1])] = pair[2]
end

local physMapCache = {}

local function BuildPhysMap(ragdoll)
	local map = {}
	for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
		local bone = ragdoll:TranslatePhysBoneToBone(i)
		if bone and bone >= 0 then
			local name = ragdoll:GetBoneName(bone)
			if name then map[NormBone(name)] = i end
		end
	end
	return map
end

local function PhysIndexForBone(ragdoll, boneName)
	if not IsValid(ragdoll) or not boneName then return nil end

	if ragdoll.LookupBone and ragdoll.TranslateBoneToPhysBone then
		local bone = ragdoll:LookupBone(boneName)
		if bone then
			local idx = ragdoll:TranslateBoneToPhysBone(bone)
			if idx and idx >= 0 then return idx end
		end
	end

	local model = ragdoll:GetModel() or ""
	local map = physMapCache[model]
	if not map then
		map = BuildPhysMap(ragdoll)
		physMapCache[model] = map
	end
	return map[NormBone(boneName)]
end

local function PhysObjectForBone(ragdoll, boneName)
	local idx = PhysIndexForBone(ragdoll, boneName)
	if not idx then return nil end
	local phys = ragdoll:GetPhysicsObjectNum(idx)
	return IsValid(phys) and phys or nil
end

local function BoneNameFromPhysBone(ragdoll, physBone)
	local bone = ragdoll:TranslatePhysBoneToBone(physBone)
	if not bone or bone < 0 then return nil end
	return ragdoll:GetBoneName(bone)
end

local shadowparams = {}

local LOGICAL_PHYS = {
	[NormBone(BONE_HEAD)] = 10,
	[NormBone(BONE_L_THIGH)] = 11,
	[NormBone(BONE_L_CALF)] = 12,
	[NormBone(BONE_L_FOOT)] = 13,
	[NormBone(BONE_R_THIGH)] = 8,
	[NormBone(BONE_R_CALF)] = 9,
	[NormBone(BONE_R_FOOT)] = 14,
}

local function ShadowControlBone(ragdoll, boneName, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp)
	if not IsValid(ragdoll) then return false end
	if ragdoll.brokenNeck and NormBone(boneName) == NormBone(BONE_HEAD) then return false end

	-- Use Fractured's logical bone mapping when available (same path as the
	-- rest of fake control) instead of maintaining a second bone lookup.
	local h = GetHG()
	local logical = LOGICAL_PHYS[NormBone(boneName)]
	if h and h.ShadowControl and logical then
		h.ShadowControl(ragdoll, logical, ss, ang, maxang, maxangdamp, pos, maxspeed, maxspeeddamp)
		return true
	end

	local idx = PhysIndexForBone(ragdoll, boneName)
	if not idx then return false end
	local phys = ragdoll:GetPhysicsObjectNum(idx)
	if not IsValid(phys) then return false end

	shadowparams.secondstoarrive = ss
	shadowparams.angle = ang
	shadowparams.maxangular = maxang and maxang * (ragdoll.power or 1) or nil
	shadowparams.maxangulardamp = maxangdamp
	shadowparams.pos = pos
	shadowparams.maxspeed = maxspeed and maxspeed * (ragdoll.power or 1) or nil
	shadowparams.maxspeeddamp = maxspeeddamp
	shadowparams.dampfactor = 0.9

	phys:Wake()
	phys:ComputeShadowControl(shadowparams)
	return true
end

function Dropkick.RestoreLegsSlick(ragdoll)
	if not IsValid(ragdoll) or not ragdoll.hgLegsSlick then return end
	ragdoll.hgLegsSlick = false

	for i, boneName in ipairs(SLICK_BONES) do
		local phys = PhysObjectForBone(ragdoll, boneName)
		if IsValid(phys) then
			phys:SetMaterial(ragdoll.hgLegsSlickMats and ragdoll.hgLegsSlickMats[i] or "flesh")
			phys:Wake()
		end
	end

	ragdoll.hgLegsSlickMats = nil
end

function Dropkick.IsDoor(ent)
	if not IsValid(ent) then return false end
	local fn = rawget(_G, "hgIsDoor")
	if fn then
		local ok, res = pcall(fn, ent)
		if ok then return res and true or false end
	end
	local class = ent:GetClass()
	return class == "prop_door" or class == "prop_door_rotating"
		or class == "func_door" or class == "func_door_rotating"
end

function Dropkick.BlastDoor(ent, vel)
	if not IsValid(ent) then return end
	local fn = rawget(_G, "hgBlastThatDoor")
	if fn then
		local ok = pcall(fn, ent, vel)
		if ok then return end
	end

	local model, pos, ang = ent:GetModel(), ent:GetPos(), ent:GetAngles()
	local material, skin = ent:GetMaterial(), ent:GetSkin()
	sound.Play("Wood_Crate.Break", pos, 60, 100)
	sound.Play("Wood_Furniture.Break", pos, 60, 100)
	ent:Fire("unlock", "", 0)
	ent:Fire("open", "", 0)
	ent:SetNoDraw(true)
	ent:SetNotSolid(true)

	for _, portal in ipairs(ents.FindByClass("func_areaportal")) do
		if portal:GetInternalVariable("target") == ent:GetName() then
			portal:Fire("Open")
			portal:SetSaveValue("target", "")
		end
	end

	if model and pos and ang then
		local replacement = ents.Create("prop_physics")
		if IsValid(replacement) then
			replacement:SetModel(model)
			replacement:SetPos(pos + Vector(0, 0, 1))
			replacement:SetAngles(ang)
			if material then replacement:SetMaterial(material) end
			if skin then replacement:SetSkin(skin) end
			replacement:SetModelScale(0.9, 0)
			replacement:Spawn()
			replacement:Activate()

			if vel and IsValid(replacement:GetPhysicsObject()) then
				replacement:GetPhysicsObject():SetVelocity(vel)
				timer.Simple(0, function()
					if IsValid(replacement) and IsValid(replacement:GetPhysicsObject()) then
						replacement:GetPhysicsObject():ApplyForceCenter(vel * 100)
					end
				end)
			end

			timer.Simple(5, function()
				if IsValid(replacement) then
					replacement:SetCollisionGroup(COLLISION_GROUP_WEAPON)
				end
			end)
		end
	end
end

local function OpenAwayFrom(door, ragdoll)
	if not IsValid(door) then return end
	if door:GetClass() == "prop_door_rotating" and IsValid(ragdoll) then
		local oldname = ragdoll:GetName()
		ragdoll:SetName((oldname or "") .. ragdoll:EntIndex())
		door:Fire("openawayfrom", ragdoll:GetName(), 0, ragdoll, ragdoll)
		ragdoll:SetName(oldname)
	else
		door:Fire("open", "", 0)
	end
end

local function OpenDoorFaster(door, ragdoll)
	if not IsValid(door) then return end
	sound.Play("Wood_Crate.Break", door:GetPos(), 60, 100)
	sound.Play("Wood_Furniture.Break", door:GetPos(), 60, 100)
	door:SetKeyValue("speed", "400")
	OpenAwayFrom(door, ragdoll)
	timer.Simple(2, function()
		if IsValid(door) then door:SetKeyValue("speed", "100") end
	end)
end

local function OpenDoorGently(door, ragdoll)
	if not IsValid(door) then return end
	door:SetKeyValue("speed", "400")
	OpenAwayFrom(door, ragdoll)
	timer.Simple(2, function()
		if IsValid(door) then door:SetKeyValue("speed", "100") end
	end)
end

local function ApplyInjuriesToRagdoll(ragdoll)
	local owner = Dropkick.GetOwner(ragdoll)
	local org = Dropkick.GetOrganism(owner, ragdoll)
	if not IsValid(owner) or type(org) ~= "table" then return end

	org.bleed = (tonumber(org.bleed) or 0) + math.random(15, 25)

	local dislocations = {
		"llegdislocation",
		"rlegdislocation",
		"larmdislocation",
		"rarmdislocation",
		"jawdislocation",
	}
	org[dislocations[math.random(1, #dislocations)]] = true

	local dev = GetConVar("developer")
	if dev and dev:GetInt() == 1 then
		print(string.format("[DROP KICK DOOR] %s suffered %d bleeding from door impact",
			owner:GetName(), org.bleed))
	end
end

local INJURY_LIMBS = {
	{ key = "lleg", label = "left leg" },
	{ key = "rleg", label = "right leg" },
	{ key = "larm", label = "left arm" },
	{ key = "rarm", label = "right arm" },
}

local function CaptureInjuries(org)
	if type(org) ~= "table" then return nil end

	local h = GetHG()
	local hgOrg = h and h.organism
	local state = {
		ribs = org.brokenribs or 0,
		jaw = org.jawdislocation == true,
		neck = (org.spine3 or 0) >= ((hgOrg and hgOrg.fake_spine3) or 0.5),
		spine = (org.spine1 or 0) >= ((hgOrg and hgOrg.fake_spine1) or 1)
			or (org.spine2 or 0) >= ((hgOrg and hgOrg.fake_spine2) or 1),
		shock = org.shock or 0,
		pain = org.pain or 0,
		painadd = org.painadd or 0,
	}

	for _, limb in ipairs(INJURY_LIMBS) do
		state[limb.key] = (org[limb.key] == 1)
		state[limb.key .. "dislocation"] = org[limb.key .. "dislocation"] == true
	end

	return state
end

local function DescribeNewInjuries(before, after)
	if not before or not after then return "unknown" end
	local parts = {}

	for _, limb in ipairs(INJURY_LIMBS) do
		if after[limb.key] and not before[limb.key] then
			parts[#parts + 1] = limb.label .. " broken"
		end
		if after[limb.key .. "dislocation"] and not before[limb.key .. "dislocation"] then
			parts[#parts + 1] = limb.label .. " dislocated"
		end
	end

	if after.jaw and not before.jaw then
		parts[#parts + 1] = "jaw dislocated"
	end

	local ribsGained = (after.ribs or 0) - (before.ribs or 0)
	if ribsGained > 0 then
		parts[#parts + 1] = string.format("%d rib%s broken (%d total)",
			ribsGained, ribsGained == 1 and "" or "s", after.ribs or 0)
	end
	if after.neck and not before.neck then parts[#parts + 1] = "neck broken" end
	if after.spine and not before.spine then parts[#parts + 1] = "spine broken" end

	if #parts == 0 then return "no new dislocations or broken bones" end
	return table.concat(parts, ", ")
end

local KICK_SOUNDS = {
	flesh = {
		"weapons/melee/blunt_light1.wav", "weapons/melee/blunt_light2.wav",
		"weapons/melee/blunt_light3.wav", "weapons/melee/blunt_light4.wav",
		"weapons/melee/blunt_light5.wav", "weapons/melee/blunt_light6.wav",
		"weapons/melee/blunt_light7.wav", "weapons/melee/blunt_light8.wav",
	},
	body = {
		"weapons/melee/blunt_light1.wav", "weapons/melee/blunt_light2.wav",
		"weapons/melee/blunt_light3.wav", "weapons/melee/blunt_light4.wav",
		"weapons/melee/blunt_light5.wav", "weapons/melee/blunt_light6.wav",
		"weapons/melee/blunt_light7.wav", "weapons/melee/blunt_light8.wav",
	},
	generic = "physics/concrete/concrete_impact_hard3.wav",
}

local function KeepExistingSounds(list)
	local out = {}
	for _, path in ipairs(list) do
		if file.Exists("sound/" .. path, "GAME") then out[#out + 1] = path end
	end
	return #out > 0 and out or list
end

KICK_SOUNDS.flesh = KeepExistingSounds(KICK_SOUNDS.flesh)
KICK_SOUNDS.body = KeepExistingSounds(KICK_SOUNDS.body)

local FAKE_KICK_SOUNDS = {
	"homigrad/fakekick/fakekick1.mp3",
	"homigrad/fakekick/fakekick2.mp3",
}

local function PlayFakeKickSound(ragdoll)
	if not IsValid(ragdoll) then return end
	ragdoll:EmitSound(FAKE_KICK_SOUNDS[math.random(#FAKE_KICK_SOUNDS)], 52, math.random(96, 104), 0.55)
end

local function GetKickSound(target)
	if target:IsPlayer() then
		return table.Random(KICK_SOUNDS.flesh)
	elseif target:IsRagdoll() then
		return table.Random(KICK_SOUNDS.body)
	end
	return KICK_SOUNDS.generic
end

local cvDropkickDebug = GetConVar("hg_dropkick_debug")
	or CreateConVar("hg_dropkick_debug", "0", FCVAR_ARCHIVE,
		"Print dropkick hit area, damage and timing to chat")

local function KickSpeedScale(speed)
	-- Dropkick launch/damage reference speed is the selftest default (450 u/s).
	return math.Clamp((tonumber(speed) or AIR_KICK_SPEED_REF) / AIR_KICK_SPEED_REF, 0.35, 2.4)
end

local function LaunchNewRagdoll(ply, dir, speed)
	local rag = Dropkick.GetFakeRagdoll(ply)
	if not IsValid(rag) or not rag:IsRagdoll() then return false end

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:SetVelocity(phys:GetVelocity() + dir * speed)
		end
	end

	kickedRagdollClampUntil[rag] = CurTime() + 1
	return true
end

function Dropkick.ForceFake(ply)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
	if IsValid(Dropkick.GetFakeRagdoll(ply)) then return false end

	if hook.Run("DropkickForceFake", ply) == true then return true end
	if Dropkick.FakePlayer then
		local ok, res = pcall(Dropkick.FakePlayer, ply)
		return ok and res ~= false
	end

	local h = GetHG()
	if h and h.Fake then
		local ok, res = pcall(h.Fake, ply)
		return ok and res ~= false
	end

	return false
end

local function ApplyKickDamage(attacker, target, damage, hitPos, force, physBone, knockback, victimPhys, speed)
	if damage <= 0 then return end

	sound.Play(GetKickSound(target), hitPos, 75, math.random(95, 105), 0.40)

	local dmginfo = DamageInfo()
	dmginfo:SetAttacker(attacker)
	dmginfo:SetInflictor(Dropkick.GetFakeRagdoll(attacker) or attacker)
	dmginfo:SetDamage(damage)
	dmginfo:SetDamageForce(force)
	dmginfo:SetDamageType(DMG_CLUB)
	dmginfo:SetDamagePosition(hitPos)

	if knockback then
		attacker.DropkickSpineCap = AIR_KICK_SPINE_CAP
	end

	local targetPlayer = nil
	if target:IsPlayer() then
		targetPlayer = target
	elseif target:IsRagdoll() then
		targetPlayer = Dropkick.GetOwner(target)
	end

	local wasStanding = target:IsPlayer()
		and IsValid(targetPlayer) and targetPlayer:IsPlayer()
		and targetPlayer:Alive()
		and not IsValid(Dropkick.GetFakeRagdoll(targetPlayer))
		and attacker ~= targetPlayer

	target:TakeDamageInfo(dmginfo)

	if knockback then
		attacker.DropkickSpineCap = nil
	end

	if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
		local forceDir = force:GetNormalized()
		local rollDir = (math.random(2) == 1) and 1 or -1
		targetPlayer:ViewPunch(Angle(damage * 0.3, 0, math.Clamp(damage * 0.04, 0, 3) * rollDir))
		util.ScreenShake(hitPos, math.Clamp(damage * 0.06, 0.6, 3), 1.5, 0.35, 150)

		local kbSpeed = (knockback or 800) * 0.4
		local speedScale = KickSpeedScale(speed)

		if knockback then
			if wasStanding then
				local kbDir = Vector(forceDir.x, forceDir.y, 0)
				if kbDir:LengthSqr() < 0.0001 then
					kbDir = Vector(0, 0, 1)
				else
					kbDir:Normalize()
				end
				kbSpeed = math.min(kbSpeed, AIR_KICK_MAX_KNOCKBACK) * speedScale

				if IsValid(Dropkick.GetFakeRagdoll(targetPlayer)) then
					LaunchNewRagdoll(targetPlayer, kbDir, kbSpeed)
				else
					pendingDropkickLaunch[targetPlayer] = {
						dir = kbDir,
						speed = kbSpeed,
						expire = CurTime() + DROPKICK_LAUNCH_TIMEOUT,
					}
				end
			end
		else
			targetPlayer:SetVelocity(forceDir * kbSpeed * speedScale)
		end
	end

	if target:IsRagdoll() and not knockback then
		local phys = IsValid(victimPhys) and victimPhys or target:GetPhysicsObject()
		if IsValid(phys) then
			phys:ApplyForceOffset(force * LIMB_PUSH_MULTIPLIER, hitPos)
		end
		kickedRagdollClampUntil[target] = CurTime() + 1
	end

	local attOrg = Dropkick.GetOrganism(attacker, Dropkick.GetFakeRagdoll(attacker))
	if IsValid(attacker) and type(attOrg) == "table" and type(attOrg.adrenalineAdd) == "number" then
		local gain = math.Clamp(damage * 0.005, 0.02, 0.1)
		attOrg.adrenalineAdd = math.min(attOrg.adrenalineAdd + gain, 4)
	end
end

local function CalculateKickDamage(speed)
	if speed < KICK_SPEED_THRESHOLD then return 0 end
	return math.min((speed - KICK_SPEED_THRESHOLD) * KICK_DAMAGE_MULTIPLIER, MAX_KICK_DAMAGE)
end

local function CalculateAirKickDamage(speed)
	if speed < AIR_KICK_SPEED_THRESHOLD then return 0 end
	return AIR_KICK_MIN_DAMAGE + (speed - AIR_KICK_SPEED_THRESHOLD) * AIR_KICK_DAMAGE_MULTIPLIER
end

local kickHitTracker = {}

local function GetHitKey(attacker, target)
	local attackerID = IsValid(attacker) and attacker:SteamID() or "unknown"
	local targetID
	if target:IsPlayer() then
		targetID = target:SteamID()
	elseif target:IsRagdoll() then
		local owner = Dropkick.GetOwner(target)
		targetID = IsValid(owner) and owner:SteamID() or tostring(target:EntIndex())
	else
		targetID = tostring(target:EntIndex())
	end
	return attackerID .. "_" .. targetID
end

local function IsKickOnCooldown(attacker, target)
	local last = kickHitTracker[GetHitKey(attacker, target)]
	return last and (CurTime() - last) < KICK_DAMAGE_COOLDOWN or false
end

local function RecordKickHit(attacker, target)
	kickHitTracker[GetHitKey(attacker, target)] = CurTime()
end

local function CleanupHitTracker()
	local now = CurTime()
	for key, last in pairs(kickHitTracker) do
		if (now - last) > KICK_DAMAGE_COOLDOWN * 2 then kickHitTracker[key] = nil end
	end
end

local function CanTakeKickDamage(ent)
	if not IsValid(ent) then return false end
	if ent:IsPlayer() then return true end
	if ent:IsRagdoll() then
		local owner = Dropkick.GetOwner(ent)
		return IsValid(owner) and owner:IsPlayer()
	end
	return false
end

local function RagdollGrounded(ragdoll)
	if not IsValid(ragdoll) then return false end
	if ragdoll:IsOnGround() then return true end
	if ragdoll.groundHit == true and (tonumber(ragdoll.groundDist) or 999) <= 40 then return true end

	local center = ragdoll:WorldSpaceCenter()
	local tr = util.TraceLine({
		start = center + Vector(0, 0, 4),
		endpos = center - Vector(0, 0, 96),
		filter = { ragdoll },
		mask = MASK_SOLID,
	})
	return tr.Hit and (center.z - tr.HitPos.z) <= 50
end

function Dropkick.IsExtendedKick(ragdoll, boneName, now)
	if not IsValid(ragdoll) or not boneName then return false, "invalid ragdoll or bone" end
	local key = NormBone(boneName)
	local leftStart = ragdoll.leftKickStartTime or 0
	local rightStart = ragdoll.rightKickStartTime or 0

	if LEFT_LEG_SET[key] then
		if leftStart <= 0 then
			if rightStart > 0 then return false, "hit with the left leg but extended the right" end
			return false, "left leg was not extended"
		end
		local held = now - leftStart
		if held > AIR_KICK_MAX_EXTEND_TIME then
			return false, string.format("left leg extended too early: %.2fs before hit (max %.2fs)", held, AIR_KICK_MAX_EXTEND_TIME)
		end
		return true
	end

	if RIGHT_LEG_SET[key] then
		if rightStart <= 0 then
			if leftStart > 0 then return false, "hit with the right leg but extended the left" end
			return false, "right leg was not extended"
		end
		local held = now - rightStart
		if held > AIR_KICK_MAX_EXTEND_TIME then
			return false, string.format("right leg extended too early: %.2fs before hit (max %.2fs)", held, AIR_KICK_MAX_EXTEND_TIME)
		end
		return true
	end

	return false, "hit with a non-extended bone (" .. tostring(boneName) .. ")"
end

hook.Add("Ragdoll Collide", "Dropkick_RagdollCollide", function(ragdoll, data)
	if not IsValid(ragdoll) or not ragdoll:IsRagdoll() then return end
	local hitEnt = data.HitEntity
	if not IsValid(hitEnt) or hitEnt == ragdoll then return end
	if data.DeltaTime and data.DeltaTime < 0.25 then return end
	if hitEnt:IsPlayerHolding() then return end

	local anim = ragdoll.AnimModule
	if IsValid(anim) and anim.Seq and tostring(anim.Seq):find("wos_mma_", 1, true) then return end
	if ragdoll.hgPoopSeizure then return end

	if Dropkick.IsDoor(hitEnt) then
		if data.Speed > 700 then
			sound.Play("Wood_Crate.Break", hitEnt:GetPos(), 60, 100)
			sound.Play("Wood_Furniture.Break", hitEnt:GetPos(), 60, 100)
			Dropkick.BlastDoor(hitEnt, data.HitNormal * -200)
			ApplyInjuriesToRagdoll(ragdoll)
		elseif data.Speed > 400 then
			OpenDoorFaster(hitEnt, ragdoll)
		else
			local legsOut = (ragdoll.leftKickStartTime or 0) > 0
				or (ragdoll.rightKickStartTime or 0) > 0
				or ragdoll.hgLegsSlick == true

			if legsOut and data.HitBone then
				local boneName = BoneNameFromPhysBone(ragdoll, data.HitBone)
				if boneName and LEG_BONES[NormBone(boneName)] then
					local now = CurTime()
					if (hitEnt.hgLegOpenCd or 0) < now then
						hitEnt.hgLegOpenCd = now + 1.5
						OpenDoorGently(hitEnt, ragdoll)
					end
				end
			end
		end
		return
	end

	local attacker = Dropkick.GetOwner(ragdoll)
	if not IsValid(attacker) or not attacker:IsPlayer() then return end

	local target = hitEnt
	if not CanTakeKickDamage(target) then return end

	local targetPlayer = Dropkick.GetOwner(target) or target
	if attacker == targetPlayer then return end

	local physBone = nil
	for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
		local phys = ragdoll:GetPhysicsObjectNum(i)
		if phys == data.PhysObject then
			physBone = i
			break
		end
	end
	if not physBone then return end

	local boneName = BoneNameFromPhysBone(ragdoll, physBone)
	if not boneName or not KICK_BONES[NormBone(boneName)] then return end

	local speed = data.OurOldVelocity and data.OurOldVelocity:Length() or 0
	local now = CurTime()

	local extendTime = 0
	if LEFT_LEG_SET[NormBone(boneName)] and (ragdoll.leftKickStartTime or 0) > 0 then
		extendTime = now - ragdoll.leftKickStartTime
	elseif RIGHT_LEG_SET[NormBone(boneName)] and (ragdoll.rightKickStartTime or 0) > 0 then
		extendTime = now - ragdoll.rightKickStartTime
	end

	local airKick, flopReason = false, nil
	if RagdollGrounded(ragdoll) then
		flopReason = "ragdoll was on the ground"
	else
		airKick, flopReason = Dropkick.IsExtendedKick(ragdoll, boneName, now)
	end

	local damage
	if airKick then
		damage = CalculateAirKickDamage(speed)
	else
		damage = CalculateKickDamage(speed)
	end
	if damage <= 0 then return end
	if IsKickOnCooldown(attacker, target) then return end

	local forceDir = data.OurOldVelocity and data.OurOldVelocity:GetNormalized() or Vector(0, 0, 1)
	local forceMul = airKick and AIR_KICK_FORCE_MULTIPLIER or 150
	local forceDamage = airKick and math.min(damage, AIR_KICK_FORCE_DAMAGE_CAP) or damage
	local force = forceDir * forceDamage * forceMul

	if airKick and force.z < 0 then
		local horizontal = Vector(force.x, force.y, 0)
		if horizontal:LengthSqr() < 1 then
			horizontal = Vector(0, 0, forceDamage * forceMul)
		end
		force = horizontal
	end

	local victimPhys, victimBoneName = nil, nil
	if target:IsRagdoll() and IsValid(data.HitObject) then
		for i = 0, target:GetPhysicsObjectCount() - 1 do
			if target:GetPhysicsObjectNum(i) == data.HitObject then
				victimPhys = data.HitObject
				local bone = target:TranslatePhysBoneToBone(i)
				if bone and bone >= 0 then victimBoneName = target:GetBoneName(bone) end
				break
			end
		end
	end

	local targetOrg = Dropkick.GetOrganism(IsValid(targetPlayer) and targetPlayer or nil, target)
	local injuriesBefore = cvDropkickDebug:GetBool() and CaptureInjuries(targetOrg) or nil

	ApplyKickDamage(attacker, target, damage, data.HitPos, force, physBone,
		airKick and AIR_KICK_KNOCKBACK or nil, victimPhys, speed)

	RecordKickHit(attacker, target)

	if airKick then
		MarkKickLanded(ragdoll)
	end

	if cvDropkickDebug:GetBool() then
		local victimPlayer = Dropkick.GetOwner(target) or target
		local attackerName = IsValid(attacker) and attacker:Nick() or "?"
		local victimName = IsValid(victimPlayer) and victimPlayer:IsPlayer() and victimPlayer:Nick()
			or (IsValid(target) and target:GetClass() or "?")

		local kickLimbName = KICK_AREA_NAMES[NormBone(boneName)] or boneName
		local victimAreaName = BODY_AREA_NAMES[NormBone(victimBoneName)] or victimBoneName or "body"
		local ragdollAge = (ragdoll.hgFakeStartTime and (now - ragdoll.hgFakeStartTime)) or -1
		local kickLabel = airKick and "AIR KICK" or ("flop: " .. (flopReason or "unknown reason"))

		local hpText = ""
		if IsValid(victimPlayer) and victimPlayer:IsPlayer() then
			hpText = string.format(", victim hp %d", victimPlayer:Health())
		end

		local injuriesAfter = CaptureInjuries(targetOrg)
		local injuryText = DescribeNewInjuries(injuriesBefore, injuriesAfter)

		local shock, shockGain, pain, painGain = 0, 0, 0, 0
		if injuriesAfter then
			shock = injuriesAfter.shock or 0
			pain = injuriesAfter.pain or 0
		end
		if injuriesBefore and injuriesAfter then
			shockGain = (injuriesAfter.shock or 0) - (injuriesBefore.shock or 0)
			painGain = (injuriesAfter.painadd or 0) - (injuriesBefore.painadd or 0)
		end

		local msg = string.format(
			"[DROP KICK] %s hit %s's %s with %s for %.1f blunt%s | shock %.1f (+%.1f), pain %.1f (+%.1f pending) | legs out %.2fs before hit, ragdoll age %.2fs, %.0f u/s, %s | injuries: %s",
			attackerName, victimName, victimAreaName, kickLimbName, damage, hpText,
			shock, shockGain, pain, painGain,
			extendTime, ragdollAge, speed, kickLabel, injuryText)
		PrintLine(msg)
	end
end)

local FakeRagdollGrounded = RagdollGrounded

local function KickLegPose(ctx, bones, up, force, pull, extra)
	if not IsValid(ctx.ragdoll) then return end
	local angles = ctx.angles
	local a1, a2, a3 = Angle(0, 0, 0), Angle(0, 0, 0), Angle(0, 0, 0)
	a1:Set(angles); a2:Set(angles); a3:Set(angles)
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

	ShadowControlBone(ctx.ragdoll, bones[1], 0.001, a1, force, FORCE_KICK_DUMP)
	ShadowControlBone(ctx.ragdoll, bones[2], 0.001, a2, force * 1.2, FORCE_KICK_DUMP)
	ShadowControlBone(ctx.ragdoll, bones[3], 0.001, a3, force * 0.8, FORCE_KICK_DUMP)
end

local function GroundKickHit(ctx, footBoneName, kickForce, dmgMul, side)
	local ragdoll, ply, angles = ctx.ragdoll, ctx.ply, ctx.angles
	if not FakeRagdollGrounded(ragdoll) then return false end

	local foot = PhysObjectForBone(ragdoll, footBoneName)
	if not IsValid(foot) then return false end

	local footPos = foot:GetPos()
	local footAng = foot:GetAngles()

	local aim = ply.GetAimVector and ply:GetAimVector() or angles:Forward()
	aim = Vector(aim.x or 0, aim.y or 0, 0)
	if aim:LengthSqr() < 0.0001 then
		aim = footAng:Forward()
		aim = Vector(aim.x, aim.y, 0)
	end
	if aim:LengthSqr() < 0.0001 then aim = Vector(1, 0, 0) end
	aim:Normalize()

	local center = ragdoll:WorldSpaceCenter()
	local trace = util.TraceHull({
		start = center + aim * 8 + Vector(0, 0, 4),
		endpos = center + aim * 60 + Vector(0, 0, 8),
		filter = { ragdoll, ply },
		mins = Vector(-4, -4, -4),
		maxs = Vector(4, 4, 4),
	})

	if not trace.Hit then
		local start = footPos + Vector(0, 0, 4)
		trace = util.TraceHull({
			start = start,
			endpos = start + aim * 48 + Vector(0, 0, 8),
			filter = { ragdoll, ply },
			mins = Vector(-4, -4, -4),
			maxs = Vector(4, 4, 4),
		})
	end

	if not trace.Hit or not IsValid(trace.Entity) then return false end

	local ent = trace.Entity
	local dmginfo = DamageInfo()
	dmginfo:SetDamage(KICK_DAMAGE * (dmgMul or 1))
	dmginfo:SetAttacker(ply)
	dmginfo:SetInflictor(ragdoll)
	dmginfo:SetDamageType(DMG_CLUB)
	dmginfo:SetDamageForce(aim * kickForce * 15)
	dmginfo:SetDamagePosition(trace.HitPos)

	ent:TakeDamageInfo(dmginfo)

	if ent:IsRagdoll() then
		local hitPhysBone = trace.PhysicsBone
		local hitPhys = (type(hitPhysBone) == "number" and hitPhysBone >= 0) and ent:GetPhysicsObjectNum(hitPhysBone) or nil
		if not IsValid(hitPhys) then hitPhys = ent:GetPhysicsObject() end
		if IsValid(hitPhys) then
			hitPhys:ApplyForceOffset(aim * kickForce * 8, trace.HitPos)
		end
	end

	local victim = ent:IsPlayer() and ent or (ent:IsRagdoll() and Dropkick.GetOwner(ent)) or nil
	if IsValid(victim) and victim:IsPlayer() and victim:Alive()
		and not IsValid(Dropkick.GetFakeRagdoll(victim)) and math.random() < 0.8 then
		Dropkick.ForceFake(victim)
	end

	hook.Run("DropkickGroundHit", ent, dmginfo, side, ply, trace)

	ragdoll.kickCooldownEnd = CurTime() + KICK_COOLDOWN
	ragdoll:EmitSound("weapons/melee/blunt_light" .. math.random(1, 8) .. ".wav", 70, math.random(90, 110), 0.50)

	if ent:IsPlayer() or ent:IsNPC() then
		local fx = EffectData()
		fx:SetOrigin(trace.HitPos)
		fx:SetNormal(trace.HitNormal)
		util.Effect("BloodImpact", fx)
	end

	return true
end

local function KickCharge(ctx, side, bones, up)
	local ragdoll, time = ctx.ragdoll, ctx.time
	local key = side .. "KickCharge"
	ragdoll[key] = ragdoll[key] or time
	ragdoll[side .. "KickFireEnd"] = nil

	local h = GetHG()
	local KC = (h and h.FakeKickCharge) or KC_DEFAULT
	local held = time - ragdoll[key]
	local pull = math.min(held / 0.35, 1)
	pull = 1 - (1 - pull) ^ 3

	local c = math.Clamp((held - KC.MIN) / (KC.MAX - KC.MIN), 0, 1)
	local tension = math.Clamp((held - 0.35) / math.max(KC.MAX - 0.35, 0.01), 0, 1)
	local tremble = tension > 0.6 and math.sin(time * 38) * 2.5 * (tension - 0.6) / 0.4 or 0
	KickLegPose(ctx, bones, up, FORCE_KICK * (1 + 0.3 * tension), pull, 14 * tension + tremble)

	if math.abs((ragdoll.fracKickChargeSent or 0) - c) >= 0.05 or (c >= 1 and ragdoll.fracKickChargeSent ~= 1) then
		ragdoll.fracKickChargeSent = c
		ragdoll:SetNWFloat("FracKickCharge", c)
	end
end

local function KickRelease(ctx, side, bones, up, footBoneName, canAct)
	local ragdoll, time = ctx.ragdoll, ctx.time
	local h = GetHG()
	local KC = (h and h.FakeKickCharge) or KC_DEFAULT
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
			PlayFakeKickSound(ragdoll)
			ragdoll:SetNWFloat("FracKickFired", CurTime() + c * 0.001)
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
	local since = time - (fireEnd - KC.FIRE)
	local snap = since < 0.08 and (1 - since / 0.08) or 0
	KickLegPose(ctx, bones, up, FORCE_KICK * (1 + 1.4 * c + 0.8 * snap * c), nil, 12 * snap * c)

	if not ragdoll[side .. "KickDamageDealt"] and time >= fireEnd - KC.FIRE + 0.05
		and (ragdoll.kickCooldownEnd or 0) <= time then
		if GroundKickHit(ctx, footBoneName, FORCE_KICK * (1 + KC.PUSH * c), 1 + KC.DMG * c, side) then
			MarkKickLanded(ragdoll)
			ragdoll[side .. "KickDamageDealt"] = true
		end
	end

	return true
end

local function InitRagdollState(ragdoll)
	if not IsValid(ragdoll) then return end
	if ragdoll._dropkickInit then return end
	ragdoll._dropkickInit = true
	ragdoll.leftKickStartTime = ragdoll.leftKickStartTime or 0
	ragdoll.rightKickStartTime = ragdoll.rightKickStartTime or 0
	ragdoll.leftKickDamageDealt = ragdoll.leftKickDamageDealt or false
	ragdoll.rightKickDamageDealt = ragdoll.rightKickDamageDealt or false
	ragdoll.kickCooldownEnd = ragdoll.kickCooldownEnd or 0
	ragdoll.hgFakeStartTime = ragdoll.hgFakeStartTime or CurTime()
	ResetKickTrack(ragdoll)
	pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
end

local function LegsBroken(org, side)
	if type(org) ~= "table" then return false end
	if side == "left" then
		return (org.lleg or 0) >= 1 or org.llegdislocation == true or org.llegamputated == true
	end
	return (org.rleg or 0) >= 1 or org.rlegdislocation == true or org.rlegamputated == true
end

local function ProcessFakeRagdoll(ply, ragdoll, time)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	if not IsValid(ragdoll) or not ragdoll:IsRagdoll() then return end
	InitRagdollState(ragdoll)

	local org = Dropkick.GetOrganism(ply, ragdoll)

	if hook.Run("CanControlFake", ply, ragdoll) ~= nil
		or IsValid(ragdoll.AnimModule) or IsValid(ply.GetupAnim)
		or (ply.WWE_HoldDownUntil or 0) > time then
		Dropkick.RestoreLegsSlick(ragdoll)
		return
	end

	local canmove = not (type(org) == "table" and org.canmove == false)
	local inMove = false
	if canmove and type(org) == "table" then
		local lightstun = tonumber(org.lightstun) or 0
		local spine1 = tonumber(org.spine1) or 0
		local h = GetHG()
		local spineCap = (h and h.organism and tonumber(h.organism.fake_spine1)) or 1
		local fieldRag = ply.FakeRagdoll
		local fieldMismatch = fieldRag ~= ragdoll
		if lightstun < time and spine1 < spineCap and org.canmove and not ply.jumpedfake then
			local tr = {
				start = ply:GetPos(),
				endpos = ply:GetPos() - Vector(0, 0, 10),
				filter = { ply, ragdoll },
			}
			local floorHit = util.TraceLine(tr).Hit
			if (floorHit or fieldMismatch)
				and ((tonumber(ply.lastFake) or 0) > time or fieldMismatch) then
				inMove = true
			end
		end
	end

	ply.lastDropkickThink = time

	local ctx = {
		ply = ply,
		ragdoll = ragdoll,
		org = org,
		time = time,
		angles = ply:EyeAngles(),
	}

	local controlHeld = ALLOW_FAKE_KICK
		and ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_DUCK)
		and canmove and not inMove and not ply:InVehicle()

	-- Extending the legs must never turn the body frictionless: ice material
	-- made ragdolls slowly slide away and gain speed. Restore any old slick state.
	if ragdoll.hgLegsSlick then
		Dropkick.RestoreLegsSlick(ragdoll)
	end

	local bothLegsHeld = ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_ATTACK2)
	local function BothLegsDrive(held)
		if not bothLegsHeld or held < 0.35 then return 0.001, FORCE_KICK, FORCE_KICK_DUMP end
		local k = 1 - math.Clamp((held - 0.35) / 0.25, 0, 1) * 0.75
		return 0.001 + (1 - k) * 0.25, FORCE_KICK * k, FORCE_KICK_DUMP * k
	end

	local legsBlocked = hook.Run("DropkickLegsBlocked", ply, ragdoll, org) == true
	local baseCanAct = ALLOW_FAKE_KICK and canmove and not inMove and not ply:InVehicle()

	local function SideAllowed(side)
		if Dropkick.CanKick and Dropkick.CanKick(ply, ragdoll, org, side) == false then return false end
		return hook.Run("DropkickCanKick", ply, ragdoll, org, side) ~= false
	end

	local leftAllowed = baseCanAct and not LegsBroken(org, "left") and SideAllowed("left")
	if leftAllowed and ply:KeyDown(IN_ATTACK) and ply:KeyDown(IN_DUCK) then
		if (ragdoll.kickCooldownEnd or 0) > time then
			ResolveKickTrack(ragdoll, org, "left", time, ply)
			ragdoll.leftKickStartTime = 0
			ragdoll.leftKickCharge = nil
			if ragdoll.fracKickChargeSent then
				ragdoll.fracKickChargeSent = nil
				ragdoll:SetNWFloat("FracKickCharge", 0)
			end
		else
			local chargeL = not ply:KeyDown(IN_ATTACK2) and FakeRagdollGrounded(ragdoll)
			if ragdoll.leftKickStartTime == 0 then
				ragdoll.leftKickStartTime = time
				ragdoll.leftKickDamageDealt = false
				BeginKickTrack(ragdoll, "left")
				if not chargeL then PlayFakeKickSound(ragdoll) end
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end
			if not chargeL then
				ragdoll.leftKickCharge = nil
				if ragdoll.fracKickChargeSent then
					ragdoll.fracKickChargeSent = nil
					ragdoll:SetNWFloat("FracKickCharge", 0)
				end
			end

			local lthigh = PhysObjectForBone(ragdoll, BONE_L_THIGH)
			local lcalf = PhysObjectForBone(ragdoll, BONE_L_CALF)
			local lfoot = PhysObjectForBone(ragdoll, BONE_L_FOOT)

			if chargeL and IsValid(lthigh) and IsValid(lcalf) and IsValid(lfoot) then
				KickCharge(ctx, "left", LEFT_LEG_BONES, 1)
			elseif IsValid(lthigh) and IsValid(lcalf) and IsValid(lfoot) then
				local kickAng1, kickAng2, kickAng3 = Angle(0, 0, 0), Angle(0, 0, 0), Angle(0, 0, 0)
				kickAng1:Set(ctx.angles); kickAng1:RotateAroundAxis(ctx.angles:Right(), 8); kickAng1:RotateAroundAxis(ctx.angles:Up(), 3)
				kickAng2:Set(ctx.angles); kickAng2:RotateAroundAxis(ctx.angles:Right(), 25); kickAng2:RotateAroundAxis(ctx.angles:Up(), 2)
				kickAng3:Set(ctx.angles); kickAng3:RotateAroundAxis(ctx.angles:Right(), 18); kickAng3:RotateAroundAxis(ctx.angles:Up(), 1)

				local ss, fk, fd = BothLegsDrive(time - ragdoll.leftKickStartTime)
				ShadowControlBone(ragdoll, BONE_L_THIGH, ss, kickAng1, fk, fd)
				ShadowControlBone(ragdoll, BONE_L_CALF, ss, kickAng2, fk * 1.2, fd)
				ShadowControlBone(ragdoll, BONE_L_FOOT, ss, kickAng3, fk * 0.8, fd)

				local holdTime = time - ragdoll.leftKickStartTime
				if holdTime >= 0.12 and not ragdoll.leftKickDamageDealt then
					if GroundKickHit(ctx, BONE_L_FOOT, FORCE_KICK, nil, "left") then
						MarkKickLanded(ragdoll)
						ragdoll.leftKickDamageDealt = true
					end
				end
			end
		end
	else
		local canActL = baseCanAct and not LegsBroken(org, "left") and SideAllowed("left")
		if not KickRelease(ctx, "left", LEFT_LEG_BONES, 1, BONE_L_FOOT, canActL) then
			ResolveKickTrack(ragdoll, org, "left", time, ply)
			ragdoll.leftKickStartTime = 0
			ragdoll.leftKickDamageDealt = false
		end
	end

	local rightAllowed = baseCanAct and not LegsBroken(org, "right") and not legsBlocked and SideAllowed("right")
	if rightAllowed and ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_DUCK) then
		if (ragdoll.kickCooldownEnd or 0) > time then
			ResolveKickTrack(ragdoll, org, "right", time, ply)
			ragdoll.rightKickStartTime = 0
			ragdoll.rightKickCharge = nil
			if ragdoll.fracKickChargeSent then
				ragdoll.fracKickChargeSent = nil
				ragdoll:SetNWFloat("FracKickCharge", 0)
			end
		else
			local chargeR = not ply:KeyDown(IN_ATTACK) and FakeRagdollGrounded(ragdoll)
			if ragdoll.rightKickStartTime == 0 then
				ragdoll.rightKickStartTime = time
				ragdoll.rightKickDamageDealt = false
				BeginKickTrack(ragdoll, "right")
				if not chargeR then PlayFakeKickSound(ragdoll) end
				pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
			end
			if not chargeR then
				ragdoll.rightKickCharge = nil
				if ragdoll.fracKickChargeSent then
					ragdoll.fracKickChargeSent = nil
					ragdoll:SetNWFloat("FracKickCharge", 0)
				end
			end

			local rthigh = PhysObjectForBone(ragdoll, BONE_R_THIGH)
			local rcalf = PhysObjectForBone(ragdoll, BONE_R_CALF)
			local rfoot = PhysObjectForBone(ragdoll, BONE_R_FOOT)

			if chargeR and IsValid(rthigh) and IsValid(rcalf) and IsValid(rfoot) then
				KickCharge(ctx, "right", RIGHT_LEG_BONES, -1)
			elseif IsValid(rthigh) and IsValid(rcalf) and IsValid(rfoot) then
				local kickAng1, kickAng2, kickAng3 = Angle(0, 0, 0), Angle(0, 0, 0), Angle(0, 0, 0)
				kickAng1:Set(ctx.angles); kickAng1:RotateAroundAxis(ctx.angles:Right(), 8); kickAng1:RotateAroundAxis(ctx.angles:Up(), -3)
				kickAng2:Set(ctx.angles); kickAng2:RotateAroundAxis(ctx.angles:Right(), 25); kickAng2:RotateAroundAxis(ctx.angles:Up(), -2)
				kickAng3:Set(ctx.angles); kickAng3:RotateAroundAxis(ctx.angles:Right(), 18); kickAng3:RotateAroundAxis(ctx.angles:Up(), -1)

				local ss, fk, fd = BothLegsDrive(time - ragdoll.rightKickStartTime)
				ShadowControlBone(ragdoll, BONE_R_THIGH, ss, kickAng1, fk, fd)
				ShadowControlBone(ragdoll, BONE_R_CALF, ss, kickAng2, fk * 1.2, fd)
				ShadowControlBone(ragdoll, BONE_R_FOOT, ss, kickAng3, fk * 0.8, fd)

				local holdTime = time - ragdoll.rightKickStartTime
				if holdTime >= 0.12 and not ragdoll.rightKickDamageDealt then
					if GroundKickHit(ctx, BONE_R_FOOT, FORCE_KICK, nil, "right") then
						MarkKickLanded(ragdoll)
						ragdoll.rightKickDamageDealt = true
					end
				end
			end
		end
	else
		local canActR = baseCanAct and not LegsBroken(org, "right") and not legsBlocked and SideAllowed("right")
		if not KickRelease(ctx, "right", RIGHT_LEG_BONES, -1, BONE_R_FOOT, canActR) then
			ResolveKickTrack(ragdoll, org, "right", time, ply)
			ragdoll.rightKickStartTime = 0
			ragdoll.rightKickDamageDealt = false
		end
	end

	if (ragdoll.leftKickStartTime or 0) > 0 or (ragdoll.rightKickStartTime or 0) > 0
		or (ragdoll.leftKickFireEnd or 0) > time or (ragdoll.rightKickFireEnd or 0) > time then
		ply:SetNWFloat("InDropkick", time + 0.25)
	end
end

hook.Add("Think", "Dropkick_Think", function()
	local now = CurTime()

	for ply, info in pairs(pendingDropkickLaunch) do
		local rag = IsValid(ply) and ply:IsPlayer() and Dropkick.GetFakeRagdoll(ply) or nil
		if IsValid(rag) then
			pendingDropkickLaunch[ply] = nil
			LaunchNewRagdoll(ply, info.dir, info.speed)
		elseif not IsValid(ply) or not ply:IsPlayer() or now > info.expire then
			pendingDropkickLaunch[ply] = nil
		end
	end

	for rag, untilTime in pairs(kickedRagdollClampUntil) do
		if not IsValid(rag) or now > untilTime then
			kickedRagdollClampUntil[rag] = nil
		else
			for i = 0, rag:GetPhysicsObjectCount() - 1 do
				local phys = rag:GetPhysicsObjectNum(i)
				if IsValid(phys) then
					local v = phys:GetVelocity()
					if v:LengthSqr() > KICKED_RAGDOLL_MAX_SPEED * KICKED_RAGDOLL_MAX_SPEED then
						phys:SetVelocity(v:GetNormalized() * KICKED_RAGDOLL_MAX_SPEED)
					end
					local a = phys:GetAngleVelocity()
					if a:LengthSqr() > KICKED_RAGDOLL_MAX_ANGULAR * KICKED_RAGDOLL_MAX_ANGULAR then
						phys:SetAngleVelocity(a:GetNormalized() * KICKED_RAGDOLL_MAX_ANGULAR)
					end
				end
			end
		end
	end

	for _, ply in ipairs(player.GetAll()) do
		local rag = (ply:Alive() and Dropkick.GetFakeRagdoll(ply)) or nil
		if IsValid(rag) then
			ProcessFakeRagdoll(ply, rag, now)
		else
			local tracked = trackedPlayers[ply]
			if tracked then
				if IsValid(tracked) then Dropkick.RestoreLegsSlick(tracked) end
				Dropkick.UnregisterFake(ply, tracked)
			end
		end
	end
end)

local function OnFakeGone(ply, rag)
	local r = rag or trackedPlayers[ply]
	if IsValid(r) then Dropkick.RestoreLegsSlick(r) end
	Dropkick.UnregisterFake(ply, r)
end

hook.Add("Fake", "Dropkick_TrackFake", function(ply, ragdoll)
	if Dropkick.RegisterFake(ply, ragdoll) then
		InitRagdollState(ragdoll)
	end
end)

hook.Add("Fake Up", "Dropkick_FakeUp", function(ply, ragdoll)
	OnFakeGone(ply, ragdoll)
end)

hook.Add("FakeUp", "Dropkick_FakeUpClientStyle", function(ply, ragdoll)
	OnFakeGone(ply, ragdoll)
end)

hook.Add("PlayerDeath", "Dropkick_Cleanup", function(ply)
	OnFakeGone(ply)
end)

hook.Add("PlayerSpawn", "Dropkick_Cleanup", function(ply)
	OnFakeGone(ply)
end)

hook.Add("PlayerDisconnected", "Dropkick_Cleanup", function(ply)
	OnFakeGone(ply)
end)

timer.Create("Dropkick_HitCleanup", KICK_DAMAGE_COOLDOWN * 2, 0, function()
	CleanupHitTracker()
end)

local SELFTEST_DEFAULT_SPEED = 450

local cvSelftestSpeed = GetConVar("hg_dropkick_selftest_speed")
	or CreateConVar("hg_dropkick_selftest_speed", tostring(SELFTEST_DEFAULT_SPEED),
		FCVAR_ARCHIVE, "Impact speed in u/s used by dropkick_selftest when no speed argument is given")

local SELFTEST_LIMBS = {
	leftleg = { bone = "ValveBiped.Bip01_L_Calf", label = "left leg" },
	rightleg = { bone = "ValveBiped.Bip01_R_Calf", label = "right leg" },
	leftarm = { bone = "ValveBiped.Bip01_L_Forearm", label = "left arm" },
	rightarm = { bone = "ValveBiped.Bip01_R_Forearm", label = "right arm" },
	chest = { bone = "ValveBiped.Bip01_Spine2", label = "chest" },
	stomach = { bone = "ValveBiped.Bip01_Spine", label = "stomach" },
	head = { bone = "ValveBiped.Bip01_Head1", label = "head" },
}

local SELFTEST_ALIASES = {
	lleg = "leftleg",
	rleg = "rightleg",
	larm = "leftarm",
	rarm = "rightarm",
	torso = "chest",
	ribs = "chest",
	gut = "stomach",
	abdomen = "stomach",
}

local function SelftestIsAdmin(ply)
	if not IsValid(ply) then return false end
	if ply.IsSuperAdmin and ply:IsSuperAdmin() then return true end
	if ply.IsAdmin and ply:IsAdmin() then return true end
	if ply.IsListenServerHost and ply:IsListenServerHost() then return true end
	return false
end

concommand.Add("dropkick_selftest", function(ply, cmd, args)
	if not IsValid(ply) then
		print("[DROP KICK SELFTEST] Run this from your client console as a player.")
		return
	end
	if not SelftestIsAdmin(ply) then
		ply:ChatPrint("[DROP KICK SELFTEST] Admin only.")
		return
	end
	if not ply:Alive() then
		ply:ChatPrint("[DROP KICK SELFTEST] You must be alive.")
		return
	end

	local key = string.lower(args[1] or ""):gsub("[%s_%-]", "")
	key = SELFTEST_ALIASES[key] or key
	local info = SELFTEST_LIMBS[key]
	if not info then
		ply:ChatPrint("[DROP KICK SELFTEST] usage: dropkick_selftest <leftleg|rightleg|leftarm|rightarm|chest|stomach|head> [u/s]")
		ply:ChatPrint("[DROP KICK SELFTEST] default u/s is hg_dropkick_selftest_speed (" .. tostring(SELFTEST_DEFAULT_SPEED) .. ")")
		return
	end

	local speed = math.max(tonumber(args[2]) or cvSelftestSpeed:GetFloat(), 0)
	local damage = CalculateAirKickDamage(speed)
	if damage <= 0 then
		ply:ChatPrint("[DROP KICK SELFTEST] Speed too low for a dropkick.")
		return
	end

	local boneIdx = ply:LookupBone(info.bone)
	local hitPos = boneIdx and ply:GetBonePosition(boneIdx) or ply:WorldSpaceCenter()
	local forceDir = ply:GetAimVector()
	local forceDamage = math.min(damage, AIR_KICK_FORCE_DAMAGE_CAP)
	local force = forceDir * forceDamage * AIR_KICK_FORCE_MULTIPLIER

	local org = Dropkick.GetOrganism(ply, Dropkick.GetFakeRagdoll(ply))
	local injuriesBefore = CaptureInjuries(org)

	ApplyKickDamage(ply, ply, damage, hitPos, force, nil, AIR_KICK_KNOCKBACK, nil, speed)

	local injuriesAfter = CaptureInjuries(org)
	local injuryText = DescribeNewInjuries(injuriesBefore, injuriesAfter)

	local shock, shockGain, pain, painGain = 0, 0, 0, 0
	if injuriesAfter then
		shock = injuriesAfter.shock or 0
		pain = injuriesAfter.pain or 0
	end
	if injuriesBefore and injuriesAfter then
		shockGain = (injuriesAfter.shock or 0) - (injuriesBefore.shock or 0)
		painGain = (injuriesAfter.painadd or 0) - (injuriesBefore.painadd or 0)
	end

	local msg = string.format(
		"[DROP KICK SELFTEST] dropkicked own %s for %.1f blunt at %.0f u/s, hp %d | shock %.1f (+%.1f), pain %.1f (+%.1f pending) | injuries: %s",
		info.label, damage, speed, ply:Health(), shock, shockGain, pain, painGain, injuryText)
	PrintLine(msg)
end, function(cmd, args)
	if #args <= 1 then
		return { "leftleg", "rightleg", "leftarm", "rightarm", "chest", "stomach", "head" }
	end
end)

print("[DROPKICK] standalone dropkick system loaded")
