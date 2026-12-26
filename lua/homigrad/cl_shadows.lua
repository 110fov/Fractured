-- Shadows that belong to what throws them.
--
-- A weapon somebody carries is drawn as a part of their body, shadow included
-- (hg.renderOverride). The entity itself still threw a shadow of its raw model on top,
-- hung on the player: with bare hands that model is a pair of first-person arms, the two
-- arms that stuck out over everybody's shadow.
--
-- Most maps let shadows fall almost straight down, a blob under the feet that shows
-- nothing of what somebody does. They fall away from the sun of the map now, so arms,
-- swings and weapons can be seen in them. A map without a sun keeps its own setting.
if SERVER then return end

hg = hg or {}
local IsValid = IsValid
local EF_NOSHADOW = EF_NOSHADOW or 16

local cvSun = CreateClientConVar("hg_shadow_sun", "1", true, false, "Shadows fall away from the sun of the map instead of straight down", 0, 1)
local cvDark = CreateClientConVar("hg_shadow_dark", "69", true, false, "How dark shadows are, in percent", 0, 100)
local cvLong = CreateClientConVar("hg_shadow_length", "170", true, false, "How far shadows reach from what throws them", 40, 400)
local cvPeople = CreateClientConVar("hg_shadow_people_dist", "0", true, false, "People further away than this have no shadow at all (0 = no limit)", 0, 6000)
local cvOwn = CreateClientConVar("hg_shadow_own", "1", true, false, "Your own shadow", 0, 1)
local cvDead = CreateClientConVar("hg_shadow_corpses", "1", true, false, "Shadows of bodies on the ground", 0, 1)
local cvThings = CreateClientConVar("hg_shadow_things", "1", true, false, "Shadows of objects and of weapons lying about", 0, 1)
local cvThingsDist = CreateClientConVar("hg_shadow_things_dist", "0", true, false, "Objects further away than this have no shadow (0 = no limit)", 0, 6000)

-- weapons on a body ------------------------------------------------------------------
local quiet = {}

timer.Create("hg_shadows_weapons", 0.2, 0, function()
	for _, ply in player.Iterator() do
		if not ply:IsDormant() then
			for _, wep in ipairs(ply:GetWeapons()) do
				if not wep:IsEffectActive(EF_NOSHADOW) then
					wep:DrawShadow(false)
					quiet[wep] = true
				end
			end
		end
	end
	-- dropped again: it is a thing of its own once more
	for wep in pairs(quiet) do
		if not IsValid(wep) then quiet[wep] = nil
		elseif not IsValid(wep:GetOwner()) then
			quiet[wep] = nil
			wep:DrawShadow(true)
		end
	end
end)

-- the sun ----------------------------------------------------------------------------
local LOW, HIGH = 38, 66 -- degrees above the ground; lower than that they get endless
local applied

local function Dark()
	local c = 255 * (1 - cvDark:GetFloat() / 100)
	local c1 = math.Clamp(math.Round(c - 1), 0, 255)
	render.SetShadowColor(c1, c1, math.min(c1 + 8, 255))
end

local function Apply(force)
	if not cvSun:GetBool() then return end
	local sun = util.GetSunInfo and util.GetSunInfo()
	local dir = sun and sun.direction
	if not dir or dir.z < 0.05 then return end
	local flat = Vector(dir.x, dir.y, 0)
	if flat:LengthSqr() < 0.0004 then return end
	-- every change makes the engine do all its shadows again, so only when it moved
	if not force and applied and applied:Dot(dir) > 0.998 then return end
	applied = Vector(dir)
	local up = math.rad(math.Clamp(math.deg(math.asin(math.min(dir.z, 1))), LOW, HIGH))
	flat:Normalize()
	render.SetShadowDirection(-(flat * math.cos(up) + Vector(0, 0, math.sin(up))))
	render.SetShadowDistance(cvLong:GetFloat())
	Dark()
end

-- the shadow_control of the map has its say when it arrives, this comes after it
local function Later()
	timer.Simple(1.5, function() Apply(true) end)
	timer.Simple(5, function() Apply(true) end)
end
hook.Add("InitPostEntity", "hg_shadows_sun", Later)
hook.Add("PostCleanupMap", "hg_shadows_sun", Later)
timer.Create("hg_shadows_sun", 8, 0, function() Apply() end)
cvars.AddChangeCallback("hg_shadow_sun", function(_, _, new)
	if tobool(new) then Apply(true) else chat.AddText("The map gets its own shadows back after a reconnect.") end
end, "hg_shadows_sun")
-- the slider is dragged: once it rests
local function Again() timer.Create("hg_shadows_again", 0.15, 1, function()
	Apply(true)
	if not cvSun:GetBool() then Dark() render.SetShadowDistance(cvLong:GetFloat()) end
end) end
cvars.AddChangeCallback("hg_shadow_dark", Again, "hg_shadows_sun")
cvars.AddChangeCallback("hg_shadow_length", Again, "hg_shadows_sun")
if IsValid(LocalPlayer()) then Apply(true) end

-- who and what throws one at all -------------------------------------------------------
local off = {}
local function Set(ent, hide)
	if hide then
		if off[ent] then
			if not ent:IsEffectActive(EF_NOSHADOW) then ent:DrawShadow(false) end
		elseif ent.hgShadowByTwin or not ent:IsEffectActive(EF_NOSHADOW) then
			off[ent] = true
			ent.hgShadowOff = true -- (cl_shadow_twin.lua takes its stand-in away)
			if hg.ShadowTwin and hg.ShadowTwin.list[ent] then hg.ShadowTwin.Release(ent, hg.ShadowTwin.list[ent]) end
			ent:DrawShadow(false)
			ent:DestroyShadow() -- what stands still keeps the one it has otherwise
		end
	elseif off[ent] then
		off[ent], ent.hgShadowOff = nil, nil
		ent:DrawShadow(true)
		ent:CreateShadow()
	end
end

timer.Create("hg_shadows_limits", 0.5, 0, function()
	local people, things = cvPeople:GetFloat(), cvThingsDist:GetFloat()
	local own, dead, stuff = cvOwn:GetBool(), cvDead:GetBool(), cvThings:GetBool()
	local plain = people <= 0 and own and dead
	local plain2 = things <= 0 and stuff
	if plain and plain2 and next(off) == nil then return end
	local lp, at = LocalPlayer(), hg.viewAt or EyePos()
	if not IsValid(lp) then return end
	for ent in pairs(off) do if not IsValid(ent) then off[ent] = nil end end
	local function Far(ent, d) return d > 0 and ent:GetPos():DistToSqr(at) > d * d end
	for _, ent in ipairs(ents.GetAll()) do
		if ent:IsPlayer() then
			if ent == lp then Set(ent, not own) else Set(ent, Far(ent, people)) end
		elseif ent:IsRagdoll() then
			local ply = ent:GetNWEntity("ply")
			local alive = IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == ent
			if alive and ply == lp then Set(ent, not own)
			else Set(ent, not alive and not dead or Far(ent, people)) end
		elseif not ent:IsWorld() and not ent:IsNPC() and (off[ent] or ent:GetSolid() ~= SOLID_NONE or ent:IsWeapon()) then
			if not (ent:IsWeapon() and IsValid(ent:GetOwner())) then Set(ent, not stuff or Far(ent, things)) end
		end
	end
end)