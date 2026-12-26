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
local REACH = 170
local applied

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
	render.SetShadowDistance(REACH)
	render.SetShadowColor(78, 78, 86)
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
if IsValid(LocalPlayer()) then Apply(true) end