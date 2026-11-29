if not SERVER then return end

hg = hg or {}

AddCSLuaFile("autorun/client/cl_brokenlimbs.lua")

-- ============================================================================
-- Z-City broken limbs (ported from the standalone "ZCITY Broken limbs" addon)
--
-- Broken limbs on a fake ragdoll get a wide, floppy phys_ragdollconstraint
-- instead of the rigid engine joint, and their loose physics objects are kept
-- out of the fake-control / animation shadow-control loop so they dangle.
-- Standing players get a visual elbow/knee bend on the client.
-- ============================================================================

local FLEX_AXIS = 3
local FLEX_MIN, FLEX_MAX = -120, 120
local TWIST_AXIS = 1
local SIDE_LIMIT = 20
local TWIST_LIMIT = 3
-- Dislocations already have their own organ system; only fully broken limbs
-- (organ value 1) are loosened here by default.
local INCLUDE_DISLOCATION = false

local LIMBS = {
	lleg = { parent = "ValveBiped.Bip01_L_Thigh",    child = "ValveBiped.Bip01_L_Calf",    chain = { "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot" } },
	rleg = { parent = "ValveBiped.Bip01_R_Thigh",    child = "ValveBiped.Bip01_R_Calf",    chain = { "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot" } },
	larm = { parent = "ValveBiped.Bip01_L_UpperArm", child = "ValveBiped.Bip01_L_Forearm", chain = { "ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand" } },
	rarm = { parent = "ValveBiped.Bip01_R_UpperArm", child = "ValveBiped.Bip01_R_Forearm", chain = { "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand" } },
}

hg.BrokenLimbControlMap = {
	[4] = "larm", [5] = "larm",
	[6] = "rarm", [7] = "rarm",
	[12] = "lleg", [13] = "lleg",
	[9]  = "rleg", [14] = "rleg",
}

hg.BrokenLimbBones = {
	["ValveBiped.Bip01_L_Calf"] = "lleg", ["ValveBiped.Bip01_L_Foot"] = "lleg",
	["ValveBiped.Bip01_R_Calf"] = "rleg", ["ValveBiped.Bip01_R_Foot"] = "rleg",
	["ValveBiped.Bip01_L_Forearm"] = "larm", ["ValveBiped.Bip01_L_Hand"] = "larm",
	["ValveBiped.Bip01_R_Forearm"] = "rarm", ["ValveBiped.Bip01_R_Hand"] = "rarm",
}

hg.BL_skip_calls, hg.BL_skipped = 0, 0
function hg.BrokenLimbSkip(rag, boneName)
	hg.BL_skip_calls = hg.BL_skip_calls + 1
	local key = hg.BrokenLimbBones[boneName]
	local skip = key ~= nil and rag.BL_joints ~= nil and IsValid(rag.BL_joints[key])
	if skip then hg.BL_skipped = hg.BL_skipped + 1 end
	return skip
end

hg.BL_calls, hg.BL_blocked = 0, 0
function hg.BrokenLimbLoose(rag, key)
	hg.BL_calls = hg.BL_calls + 1
	local loose = rag.BL_joints ~= nil and IsValid(rag.BL_joints[key])
	if loose then hg.BL_blocked = hg.BL_blocked + 1 end
	return loose
end

local PHYS = FindMetaTable("PhysObj")
hg.BL_origCSC = hg.BL_origCSC or PHYS.ComputeShadowControl
local origCSC = hg.BL_origCSC
hg.BL_csc_blocked = 0

-- A loose limb must not be moved back onto its rigid pose by fake control,
-- the getup animator or a WWE move. This check is object identity, so it also
-- covers both bones in the loose chain.
function PHYS:ComputeShadowControl(params)
	local ent = self:GetEntity()
	local list = ent and ent.BL_looseObjs
	if list then
		for i = 1, #list do
			if list[i] == self then
				hg.BL_csc_blocked = hg.BL_csc_blocked + 1
				return
			end
		end
	end
	return origCSC(self, params)
end

local function GetPhys(rag, boneName)
	local b = rag:LookupBone(boneName)
	if not b or b < 0 then return end
	local n = rag:TranslateBoneToPhysBone(b)
	if not n or n < 0 then return end
	local phys = rag:GetPhysicsObjectNum(n)
	if IsValid(phys) then return n, phys end
end

local function GetAxes()
	local twist = TWIST_AXIS
	if twist == FLEX_AXIS then twist = FLEX_AXIS % 3 + 1 end
	return FLEX_AXIS, twist, 6 - FLEX_AXIS - twist
end

local function RebuildLoose(rag)
	local list = {}
	for key, joint in pairs(rag.BL_joints or {}) do
		if IsValid(joint) and LIMBS[key] then
			for _, boneName in ipairs(LIMBS[key].chain) do
				local _, ph = GetPhys(rag, boneName)
				if ph then list[#list + 1] = ph end
			end
		end
	end
	rag.BL_looseObjs = list
end

-- Rebuild a normal-ish joint when the limb heals / respawns. Prefer the
-- organism's own restore helper (it knows the bind pose and stores healed
-- constraints); only fall back to a local ballsocket if it is unavailable.
local function RebuildJoint(rag, key)
	local cfg = LIMBS[key]
	local pn, pphys = GetPhys(rag, cfg.parent)
	local cn, cphys = GetPhys(rag, cfg.child)
	if not (IsValid(pphys) and IsValid(cphys)) then return end

	local childBone = rag:LookupBone(cfg.child)
	local parentBone = rag:LookupBone(cfg.parent)
	local mChild = childBone and childBone >= 0 and rag:GetBoneMatrix(childBone)
	local mParent = parentBone and parentBone >= 0 and rag:GetBoneMatrix(parentBone)
	if not (mChild and mParent) then return end

	local lpos = WorldToLocal(mChild:GetTranslation(), Angle(0, 0, 0), mParent:GetTranslation(), mParent:GetAngles())
	local c = constraint.AdvBallsocket(rag, rag, pphys, cphys, lpos, nil,
		0, 0, -55, -90, -50, 55, 35, 50, 0, 0, 0, 0, 0)
	if IsValid(c) then
		rag.healedConstraints = rag.healedConstraints or {}
		table.insert(rag.healedConstraints, c)
		rag:DeleteOnRemove(c)
	end
end

local function Apply(rag, key)
	local cfg = LIMBS[key]
	if not cfg then return false end

	local pn, pphys = GetPhys(rag, cfg.parent)
	local cn, cphys = GetPhys(rag, cfg.child)
	if not (pn and cn and IsValid(pphys) and IsValid(cphys)) then return false end

	rag.BL_joints = rag.BL_joints or {}
	rag.BL_released = rag.BL_released or {}
	if IsValid(rag.BL_joints[key]) then return true end

	local flex, twist, side = GetAxes()
	local lo, hi = {}, {}
	lo[twist], hi[twist] = -TWIST_LIMIT, TWIST_LIMIT
	lo[side], hi[side] = -SIDE_LIMIT, SIDE_LIMIT
	lo[flex], hi[flex] = FLEX_MIN, FLEX_MAX

	local c = ents.Create("phys_ragdollconstraint")
	if not IsValid(c) then return false end

	c:SetPos(cphys:GetPos())
	c:SetAngles(cphys:GetAngles())
	c:SetKeyValue("xmin", lo[1]) c:SetKeyValue("xmax", hi[1])
	c:SetKeyValue("ymin", lo[2]) c:SetKeyValue("ymax", hi[2])
	c:SetKeyValue("zmin", lo[3]) c:SetKeyValue("zmax", hi[3])
	c:SetKeyValue("xfriction", 0) c:SetKeyValue("yfriction", 0) c:SetKeyValue("zfriction", 0)
	c:SetKeyValue("spawnflags", 1)
	c:SetPhysConstraintObjects(pphys, cphys)
	c:Spawn()
	c:Activate()
	rag:DeleteOnRemove(c)

	-- Create the replacement first so a failed constraint can never leave the
	-- limb detached from the body.
	if not rag.BL_released[key] then
		pcall(function() rag:RemoveInternalConstraint(cn) end)
		rag.BL_released[key] = true
	end

	rag.BL_joints[key] = c
	-- The organism restore helper looks for this table when the limb heals.
	rag.floppyLimbs = rag.floppyLimbs or {}
	rag.floppyLimbs[key] = {
		segment = 2,
		bone1 = cfg.child,
		bone2 = cfg.parent,
		constraint = c,
	}
	RebuildLoose(rag)
	return true
end

local function Restore(rag, key, amputated)
	local c = rag.BL_joints and rag.BL_joints[key]
	if IsValid(c) then c:Remove() end
	if rag.BL_joints then rag.BL_joints[key] = nil end
	RebuildLoose(rag)

	if amputated then
		if rag.floppyLimbs then rag.floppyLimbs[key] = nil end
		return
	end

	local floppy = rag.floppyLimbs and rag.floppyLimbs[key]
	if hg.RestoreLimbConstraints and floppy then
		pcall(hg.RestoreLimbConstraints, rag, key)
	else
		if floppy then rag.floppyLimbs[key] = nil end
		RebuildJoint(rag, key)
	end
end

local function ShouldLoosen(org, key)
	if not org or org[key .. "amputated"] then return false end
	return org[key] == 1 or (INCLUDE_DISLOCATION and org[key .. "dislocation"])
end

local function Process(ply)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) or not ply.organism then return end

	rag.BL_joints = rag.BL_joints or {}
	rag.BL_released = rag.BL_released or {}

	for key in pairs(LIMBS) do
		local joint = rag.BL_joints[key]
		local loosen = ShouldLoosen(ply.organism, key)
		if loosen and not IsValid(joint) then
			Apply(rag, key)
		elseif not loosen and IsValid(joint) then
			Restore(rag, key, ply.organism[key .. "amputated"])
		end
	end
end

timer.Create("BrokenLimbs_Check", 0.2, 0, function()
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and ply:Alive() then Process(ply) end
	end
end)

-- Wipe the loose state when the fake body goes away so a new ragdoll starts
-- with normal joints.
hook.Add("PlayerDeath", "BrokenLimbs_Cleanup", function(ply)
	if IsValid(ply.FakeRagdoll) then
		ply.FakeRagdoll.BL_joints = nil
		ply.FakeRagdoll.BL_released = nil
		ply.FakeRagdoll.BL_looseObjs = nil
	end
end)

local function OwnRag(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local rag = IsValid(ply) and ply.FakeRagdoll
	if IsValid(rag) then return rag end
end

concommand.Add("bl_loosen", function(ply)
	local rag = OwnRag(ply)
	if not rag then return end
	for key in pairs(LIMBS) do Apply(rag, key) end
	if IsValid(ply) then ply:ChatPrint("[BrokenLimbs] all limb joints loosened") end
end)

concommand.Add("bl_axis", function(ply, _, args)
	local rag = OwnRag(ply)
	if not rag then return end
	local a = tonumber(args[1])
	if not a or a < 1 or a > 3 then
		if IsValid(ply) then ply:ChatPrint("Usage: bl_axis 1|2|3 (currently " .. FLEX_AXIS .. ")") end
		return
	end
	FLEX_AXIS = math.floor(a)
	for key in pairs(LIMBS) do Apply(rag, key) end
	if IsValid(ply) then ply:ChatPrint("[BrokenLimbs] flex axis: " .. FLEX_AXIS) end
end)

concommand.Add("bl_swap", function(ply)
	local rag = OwnRag(ply)
	if not rag then return end
	local _, _, side = GetAxes()
	TWIST_AXIS = side
	for key in pairs(LIMBS) do Apply(rag, key) end
	local flex, twist, side2 = GetAxes()
	if IsValid(ply) then
		ply:ChatPrint("[BrokenLimbs] flex: " .. flex .. ", twist: " .. twist .. ", side: " .. side2)
	end
end)

concommand.Add("bl_debug", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end

	local function say(t)
		if IsValid(ply) then
			ply:PrintMessage(HUD_PRINTCONSOLE, "[BrokenLimbs] " .. t)
		else
			print("[BrokenLimbs] " .. t)
		end
	end

	if args[1] == "reset" then
		hg.BL_calls, hg.BL_blocked = 0, 0
		hg.BL_skip_calls, hg.BL_skipped = 0, 0
		hg.BL_csc_blocked = 0
		say("counters reset")
		return
	end

	say("ComputeShadowControl wrapper installed: " .. tostring(PHYS.ComputeShadowControl ~= origCSC))
	say("shadow-control checks: " .. hg.BL_calls .. ", blocked: " .. hg.BL_blocked)
	say("Think joint checks: " .. hg.BL_skip_calls .. ", skipped bones: " .. hg.BL_skipped)
	say("ComputeShadowControl calls intercepted: " .. hg.BL_csc_blocked)

	local rag = IsValid(ply) and ply.FakeRagdoll
	if not IsValid(rag) then
		say("you have no fake ragdoll (you are standing)")
		return
	end
	local org = rag.organism
	for key in pairs(LIMBS) do
		local joint = rag.BL_joints and rag.BL_joints[key]
		say(key .. ": joint=" .. tostring(IsValid(joint)) .. ", org=" .. tostring(org and org[key]))
	end
end)

print("[brokenlimbs] server v1 loaded")
