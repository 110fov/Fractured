-- ============================================================================
-- Fractured: prosthetic limbs.
-- A pipe, stick or bat + duct tape -> a prosthetic (weapon_hg_prosthetic),
-- crafted from the radial menu by an Engineer (tier 1+) or a Builder (tier 2+).
-- It goes on an amputated limb that has a tourniquet: left click on yourself,
-- right click on the person in front of you. The limb then shows the weapon it
-- was made from, starting at the stump, with tape around the join. A
-- prosthetic leg lets the player stand up again.
-- Data: org.<limb>prosthetic = true (server), NetVar "Prosthetics" = { [limb] = baseClass }
-- on the player and on their fake / death ragdoll (for drawing).
-- ============================================================================

hg.Prosthetics = hg.Prosthetics or {}
local P = hg.Prosthetics

-- what can be turned into a prosthetic (pipes, sticks, bats)
P.Bases = {
	weapon_leadpipe = "lead pipe",
	weapon_bat = "baseball bat",
	weapon_batmetal = "metal bat",
	weapon_gymnasticstick = "stick",
	weapon_chair_leg = "chair leg",
	weapon_table_leg = "table leg",
	weapon_hg_cuestick = "cue stick",
}
P.BaseOrder = { "weapon_bat", "weapon_batmetal", "weapon_leadpipe", "weapon_gymnasticstick", "weapon_hg_cuestick", "weapon_table_leg", "weapon_chair_leg" }

-- the model's taped (handle) end: false = its smallest coordinate along the
-- long axis, true = the largest. Tweak per model if one shows upside down.
P.HandleAtMax = {
	weapon_bat = false,
	weapon_batmetal = false,
}

P.Limbs = { "lleg", "rleg", "larm", "rarm" }
P.LimbNames = { lleg = "left leg", rleg = "right leg", larm = "left arm", rarm = "right arm" }
-- the bone that is removed (the stump is where it starts) and the bones a tourniquet can be on
P.StumpBone = {
	lleg = "ValveBiped.Bip01_L_Calf", rleg = "ValveBiped.Bip01_R_Calf",
	larm = "ValveBiped.Bip01_L_Forearm", rarm = "ValveBiped.Bip01_R_Forearm",
}
P.LimbBones = {
	lleg = { ["ValveBiped.Bip01_L_Thigh"] = true, ["ValveBiped.Bip01_L_Calf"] = true, ["ValveBiped.Bip01_L_Foot"] = true },
	rleg = { ["ValveBiped.Bip01_R_Thigh"] = true, ["ValveBiped.Bip01_R_Calf"] = true, ["ValveBiped.Bip01_R_Foot"] = true },
	larm = { ["ValveBiped.Bip01_L_UpperArm"] = true, ["ValveBiped.Bip01_L_Forearm"] = true, ["ValveBiped.Bip01_L_Hand"] = true },
	rarm = { ["ValveBiped.Bip01_R_UpperArm"] = true, ["ValveBiped.Bip01_R_Forearm"] = true, ["ValveBiped.Bip01_R_Hand"] = true },
}

function P.CanCraft(ply)
	local o = hg.occs
	if not IsValid(ply) or not o or not o.Tier then return false end
	return o.Tier(ply, "engineer") >= 1 or o.Tier(ply, "builder") >= 2
end

-- first base weapon the player carries
function P.FindBase(ply)
	for _, class in ipairs(P.BaseOrder) do
		if ply:HasWeapon(class) then return class end
	end
end

function P.WorldModelOf(class)
	-- melee weapons draw WorldModelExchange in the world (WorldModel is often a
	-- stand-in, e.g. the chair leg's is a hatchet)
	local stored = weapons.GetStored(class)
	if not stored then return "models/weapons/tfa_nmrih/w_me_bat_wood.mdl" end
	return isstring(stored.WorldModelExchange) and stored.WorldModelExchange or stored.WorldModel
end

if SERVER then
	-- ------------------------------------------------------------------------
	-- eligibility / applying
	-- ------------------------------------------------------------------------
	local function HasTourniquet(ply, limb)
		local bones, stump = P.LimbBones[limb], P.StumpBone[limb]
		for _, t in ipairs(ply.tourniquets or {}) do
			if bones[t[3]] then return true end
			if isstring(t[4]) and string.find(t[4], stump, 1, true) then return true end
		end
		return false
	end
	P.HasTourniquet = HasTourniquet

	-- nil + reason, or true
	function P.CanApply(target, limb)
		local org = IsValid(target) and target.organism
		if not org then return nil, "That won't work." end
		if org.torsoamputated and limb:find("leg", 1, true) then return nil, "There is nothing left to fit it to." end
	if not org[limb .. "amputated"] then return nil, "Their " .. P.LimbNames[limb] .. " isn't missing." end
		if org[limb .. "prosthetic"] then return nil, "That " .. P.LimbNames[limb] .. " already has a prosthetic." end
		if not HasTourniquet(target, limb) then return nil, "The " .. P.LimbNames[limb] .. " needs a tourniquet first." end
		return true
	end

	-- the limb to fit: closest eligible stump to pos, or legs first
	function P.PickLimb(target, pos)
		local best, bestDist, why
		for _, limb in ipairs(P.Limbs) do
			local ok, reason = P.CanApply(target, limb)
			if ok then
				local d = 0
				if pos then
					local ent = hg.GetCurrentCharacter and hg.GetCurrentCharacter(target) or target
					local b = IsValid(ent) and ent:LookupBone(P.StumpBone[limb])
					local bp = b and ent:GetBonePosition(b)
					d = bp and bp:DistToSqr(pos) or 1e9
				end
				if not best or d < bestDist then best, bestDist = limb, d end
			elseif target.organism and target.organism[limb .. "amputated"] then
				why = why or reason
			end
		end
		return best, why or "There's no tourniqueted stump to fit it on."
	end

	local function Sync(target)
		local data = target.hgProsthetics or {}
		target:SetNetVar("Prosthetics", data)
		local char = hg.GetCurrentCharacter and hg.GetCurrentCharacter(target)
		if IsValid(char) and char ~= target then char:SetNetVar("Prosthetics", data) end
	end
	P.Sync = Sync

	function P.Attach(target, limb, baseClass)
		target.hgProsthetics = target.hgProsthetics or {}
		target.hgProsthetics[limb] = baseClass
		if target.organism then target.organism[limb .. "prosthetic"] = true end
		Sync(target)
		target:EmitSound("snd_jack_hmcd_bandage.wav", 65, math.random(85, 95))
	end

	local function Clear(ply)
		ply.hgProsthetics = {}
		if ply.organism then
			for _, limb in ipairs(P.Limbs) do ply.organism[limb .. "prosthetic"] = nil end
		end
		ply:SetNetVar("Prosthetics", {})
	end

	hook.Add("Player Spawn", "HG_Prosthetics_Reset", function(ply)
		if OverrideSpawn then return end
		Clear(ply)
	end)

	-- the fake / death body shows them too
	hook.Add("Fake", "HG_Prosthetics_Fake", function(ply, ragdoll)
		if IsValid(ragdoll) then ragdoll:SetNetVar("Prosthetics", ply.hgProsthetics or {}) end
	end)
	hook.Add("Player_Death", "HG_Prosthetics_Death", function(ply)
		local data = ply.hgProsthetics or {}
		if IsValid(ply.FakeRagdoll) then ply.FakeRagdoll:SetNetVar("Prosthetics", table.Copy(data)) end
		local rd = ply:GetNWEntity("RagdollDeath")
		if IsValid(rd) then rd:SetNetVar("Prosthetics", table.Copy(data)) end
		ply.hgProsthetics = {}
		ply:SetNetVar("Prosthetics", {})
	end)

	-- ------------------------------------------------------------------------
	-- crafting
	-- ------------------------------------------------------------------------
	concommand.Add("hg_craft_prosthetic", function(ply)
		if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.organism.otrub then return end
		if not P.CanCraft(ply) then return end
		if (ply.hgProsCraftNext or 0) > CurTime() then return end
		ply.hgProsCraftNext = CurTime() + 1
		if ply:HasWeapon("weapon_hg_prosthetic") then
			if ply.Notify then ply:Notify("I'm already carrying a prosthetic.", 3) end
			return
		end

		local tape = ply:GetWeapon("weapon_ducttape")
		local base = P.FindBase(ply)
		if not IsValid(tape) or not base then return end

		-- a good length of tape: 40 of the roll's 100
		local cut
		local last = (tape.TapeAmount or 100) <= 40
		local ok = hg.Craft.Make(ply, "prosthetic", {
			take = last and { base, "weapon_ducttape" } or { base },
			info = base,
			give = function(p)
				local wep = hg.Craft.Give(p, "weapon_hg_prosthetic")
				if IsValid(wep) then wep:SetProsBase(base) end
				if p.Notify then p:Notify("I taped up a prosthetic from the " .. P.Bases[base] .. ".", 3) end
			end,
			off = function() if cut and IsValid(tape) then tape.TapeAmount = tape.TapeAmount + 40 end end,
		})
		if ok and not last then tape.TapeAmount, cut = (tape.TapeAmount or 100) - 40, true end
	end)

	-- console test (admin): amputate + tourniquet-free fit, to look at the model
	concommand.Add("prosthetic_test", function(ply, _, args)
		if not IsValid(ply) or not (ply:IsAdmin() or game.SinglePlayer()) then return end
		local limb = args[1] or "lleg"
		local base = args[2] or "weapon_bat"
		if not P.StumpBone[limb] or not P.Bases[base] then
			ply:ChatPrint("prosthetic_test <lleg|rleg|larm|rarm> <" .. table.concat(P.BaseOrder, "|") .. ">")
			return
		end
		local org = ply.organism
		if not org then return end
		if not org[limb .. "amputated"] and hg.organism.AmputateLimb then hg.organism.AmputateLimb(org, limb) end
		-- stop that stump's bleeding for the test
		local keep = {}
		for _, w in ipairs(org.arterialwounds or {}) do
			if not (isstring(w[7]) and string.find(w[7], P.StumpBone[limb], 1, true)) then keep[#keep + 1] = w end
		end
		org.arterialwounds = keep
		ply:SetNetVar("arterialwounds", keep)
		P.Attach(ply, limb, base)
		ply:ChatPrint("Prosthetic (" .. base .. ") fitted to your " .. P.LimbNames[limb] .. ".")
	end)

	return
end

-- ============================================================================
-- client: radial craft entry
-- ============================================================================

hook.Add("radialOptions", "HG_ProstheticCraft", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() or (ply.organism and ply.organism.otrub) then return end
	if not P.CanCraft(ply) then return end

	local base = P.FindBase(ply)
	if base and ply:HasWeapon("weapon_ducttape") and not ply:HasWeapon("weapon_hg_prosthetic") then
		hg.radialOptions[#hg.radialOptions + 1] = { function() RunConsoleCommand("hg_craft_prosthetic") end, "Craft prosthetic (" .. P.Bases[base] .. ")" }
	elseif hg.occs.Tier(ply, "engineer") >= 3 then
		hg.radialOptions[#hg.radialOptions + 1] = { function() end, "Prosthetic: needs duct tape + a pipe, stick or bat" }
	end
end)

-- ============================================================================
-- client: drawing
-- ============================================================================

local LIMB_LEN = { lleg = 21, rleg = 21, larm = 15, rarm = 15 } -- knee to floor / elbow to fingertips
local HAND_BONE = { larm = "ValveBiped.Bip01_L_Hand", rarm = "ValveBiped.Bip01_R_Hand" }

-- long axis of a model's bounds, handle point (local) and length
local axisCache = {}
local function ModelAxis(mdl, ent, handleAtMax)
	local key = mdl .. (handleAtMax and "+" or "-")
	local c = axisCache[key]
	if c then return c end
	local mins, maxs = ent:GetModelBounds()
	local size = maxs - mins
	local axis = 1
	if size.y > size[axis] then axis = 2 end
	if size.z > size[axis] then axis = 3 end
	local handle = (mins + maxs) * 0.5
	handle[axis] = handleAtMax and maxs[axis] or mins[axis]
	-- The box round a pipe with a bend, or a leg that is not straight, has its middle beside
	-- the end that is taped on, and some boxes are simply wrong: the end of the mesh is asked
	local meshes = util.GetModelMeshes(mdl)
	if meshes then
		local lo, hi = Vector(1e9, 1e9, 1e9), Vector(-1e9, -1e9, -1e9)
		for _, m in ipairs(meshes) do
			for _, v in ipairs(m.triangles or {}) do
				local p = v.pos
				for i = 1, 3 do lo[i], hi[i] = math.min(lo[i], p[i]), math.max(hi[i], p[i]) end
			end
		end
		if hi.x > lo.x then
			local s = hi - lo
			axis = 1
			if s.y > s[axis] then axis = 2 end
			if s.z > s[axis] then axis = 3 end
			mins, maxs, size = lo, hi, s
			local from = handleAtMax and hi[axis] or lo[axis]
			local a, b = Vector(1e9, 1e9, 1e9), Vector(-1e9, -1e9, -1e9)
			for _, m in ipairs(meshes) do
				for _, v in ipairs(m.triangles or {}) do
					local p = v.pos
					if math.abs(p[axis] - from) < s[axis] * 0.12 then
						for i = 1, 3 do a[i], b[i] = math.min(a[i], p[i]), math.max(b[i], p[i]) end
					end
				end
			end
			handle = (a + b) * 0.5
			handle[axis] = from
		end
	end
	c = { axis = axis, handle = handle, len = math.max(size[axis], 1), mins = mins, maxs = maxs }
	axisCache[key] = c
	return c
end
P.ModelAxis = ModelAxis

-- angle that points the model's long axis along fwd (handle first), with up as the roll reference
local function AxisAngle(axis, fwd, up)
	up = (up - fwd * up:Dot(fwd)):GetNormalized()
	local x, y, z
	if axis == 1 then
		x, z = fwd, up
		y = z:Cross(x)
	elseif axis == 2 then
		y, z = fwd, up
		x = y:Cross(z)
	else
		z, x = fwd, up
		y = z:Cross(x)
	end
	local m = Matrix()
	m:SetForward(x)
	m:SetRight(-y)
	m:SetUp(z)
	return m:GetAngles()
end
P.AxisAngle = AxisAngle

-- draw a base model with its handle at pos, extending along fwd, and a tape wrap there
function P.DrawPiece(csent, baseClass, pos, fwd, up, wantLen)
	local mdl = P.WorldModelOf(baseClass)
	if csent:GetModel() ~= mdl then csent:SetModel(mdl) end
	local handleAtMax = P.HandleAtMax[baseClass] == true
	local info = ModelAxis(mdl, csent, handleAtMax)
	local dir = handleAtMax and -fwd or fwd -- the model runs from the handle toward the other end
	local ang = AxisAngle(info.axis, dir, up)
	local s = wantLen and math.Clamp(wantLen / info.len, 0.3, 1.6) or 1
	-- fractured: only the length follows the limb; the thickness stays near
	-- real size (a uniform scale shrank arm prosthetics into a thin twig)
	local thick = math.Clamp(math.max(s, 0.85), 0.85, 1.1)
	local sv = Vector(thick, thick, thick)
	sv[info.axis] = s

	local h = info.handle
	local offset = LocalToWorld(Vector(h.x * sv.x, h.y * sv.y, h.z * sv.z), angle_zero, vector_origin, ang)
	csent:SetRenderOrigin(pos - offset)
	csent:SetRenderAngles(ang)
	local m = Matrix()
	m:Scale(sv)
	csent:EnableMatrix("RenderMultiply", m)
	csent:SetupBones()
	csent:DrawModel()
	-- (the gray "tape" boxes that were drawn at the join are gone)
end

local function Models(ent)
	ent.hgProsModels = ent.hgProsModels or {}
	return ent.hgProsModels
end

local function RemoveModels(ent)
	if not ent.hgProsModels then return end
	for k, m in pairs(ent.hgProsModels) do
		if IsValid(m) then m:Remove() end
		ent.hgProsModels[k] = nil
	end
end

hook.Add("OnNetVarSet", "HG_Prosthetics", function(index, key, var)
	if key ~= "Prosthetics" then return end
	local ent = Entity(index)
	if not IsValid(ent) then return end
	RemoveModels(ent)
	ent:CallOnRemove("HG_ProstheticModels", RemoveModels)
end)

-- called from the body render pass (fake/sh_render.lua), on the player or their ragdoll
function hg.RenderProsthetics(ent, ply)
	local data = ent:GetNetVar("Prosthetics")
	if (not data or not next(data)) and IsValid(ply) and ply ~= ent then data = ply:GetNetVar("Prosthetics") end
	if not data or not next(data) then return end

	local models = Models(ent)
	for limb, baseClass in pairs(data) do
		-- only a hand or a foot is missing: it goes on at the wrist or the ankle
		local cut = hg.LimbCut(ent, ply, limb)
		-- (nothing to strap it to)
		if hg.LimbHigh(ent, ply, limb) then continue end
		local bone = P.StumpBone[limb] and ent:LookupBone(cut and hg.LimbEndBone[limb] or P.StumpBone[limb])
		local mat = bone and ent:GetBoneMatrix(bone)
		if not mat then continue end
		local cs = models[limb]
		if not IsValid(cs) then
			cs = ClientsideModel(P.WorldModelOf(baseClass), RENDERGROUP_OPAQUE)
			if not IsValid(cs) then continue end
			cs:SetNoDraw(true)
			models[limb] = cs
		end
		local ang = mat:GetAngles()
		local pos = mat:GetTranslation()
		-- ValveBiped limb bones point along their +X, down the limb
		local fwd, up = ang:Forward(), ang:Up()
		-- arms: the stump bone is shrunk to nothing, so its angle is unreliable
		-- once the arm is posed (fists up). Aim from the elbow toward where the
		-- pose put the hand instead, when it is far enough away to tell.
		local above = cut and ent:GetBoneMatrix(ent:GetBoneParent(bone))
		if above then
			fwd = (pos - above:GetTranslation()):GetNormalized()
			up = above:GetAngles():Up()
			pos = pos - fwd * 0.6
		end
		-- To everybody else it is strapped onto the stump: it goes on in the line of the upper
		-- arm, bent forward a little, whatever the hand that is not there would be doing (it
		-- pointed at that, and stood off into the air beside the stump)
		local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
		local arm = not cut and HAND_BONE[limb]
		if arm and not own then
			local ub = ent:LookupBone(limb == "larm" and "ValveBiped.Bip01_L_UpperArm" or "ValveBiped.Bip01_R_UpperArm")
			local um = ub and ent:GetBoneMatrix(ub)
			local line = um and pos - um:GetTranslation()
			if line and line:LengthSqr() > 9 then
				line:Normalize()
				local chest = ent:LookupBone("ValveBiped.Bip01_Spine2")
				local cm = chest and ent:GetBoneMatrix(chest)
				local front = cm and cm:GetAngles():Right() or Angle(0, ply:EyeAngles().y, 0):Forward()
				local side = line:Cross(front)
				fwd = line
				if side:LengthSqr() > 0.05 then
					fwd = line + side:Cross(line):GetNormalized() * 0.2
					fwd:Normalize()
					up = side
				else up = um:GetAngles():Up() end
				pos = pos - line * 2.2
			end
			arm = nil
		end
		local hb = arm and ent:LookupBone(arm)
		local hm = hb and ent:GetBoneMatrix(hb)
		if hm then
			local toHand = hm:GetTranslation() - pos
			if toHand:LengthSqr() > 16 then
				fwd = toHand:GetNormalized()
				up = (up - fwd * up:Dot(fwd))
				if up:LengthSqr() < 0.01 then up = ang:Right() end
				up:Normalize()
			end
		end
		P.DrawPiece(cs, baseClass, pos, fwd, up, cut and (HAND_BONE[limb] and 9 or 8.5) or LIMB_LEN[limb])
	end
end
