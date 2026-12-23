--[[
	Burn progression (GoreBox-style) - SHARED

	Visual damage that builds up on a body while it is on fire and then STAYS on it
	(after the flames die, after ragdolling, after death) until it is healed or the
	player respawns.

	  Stage 1  Singed     clothes darken / scorch, exposed skin reddens
	  Stage 2  Blistered  raw, blistered, reddened skin; clothes burn through in patches
	  Stage 3  Charred    skin + clothes black and crusted, smoke wisps rise from the body

	The fire itself is vFire (already in the addon). This system only reads it:
	every second a body spends on fire adds "heat" to it, heat decides the stage.

	Heat is networked as NW2 int "hg_burn" (heat * 10) on the player AND on their
	ragdoll / corpse, so every client can render it.

	Server API (hg.Burn):  SetHeat / AddHeat / Clear / Heal / CopyState
	Shared API (hg.Burn):  GetHeat / GetStage / StageFromHeat / GetThresholds
	Hook:                  HG_BurnStageChanged(ent, newStage, oldStage)   (server)
]]

hg = hg or {}
hg.Burn = hg.Burn or {}
local Burn = hg.Burn

local FLAGS = bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY)

Burn.cv = Burn.cv or {}
Burn.cv.enabled   = CreateConVar("hg_burn_enabled",    "1",   FLAGS, "Enable the burn progression system (skin / clothing damage from fire).", 0, 1)
Burn.cv.speed     = CreateConVar("hg_burn_speed",      "1",   FLAGS, "How fast burns progress. 1 = default, 2 = twice as fast.", 0.05, 20)
Burn.cv.stage1    = CreateConVar("hg_burn_stage1",     "6",   FLAGS, "Heat (about seconds on fire) before Stage 1 - Singed is fully established.", 0.1, 600)
Burn.cv.stage2    = CreateConVar("hg_burn_stage2",     "22",  FLAGS, "Heat before Stage 2 - Blistered / Burned is fully established.", 0.2, 600)
Burn.cv.stage3    = CreateConVar("hg_burn_stage3",     "65",  FLAGS, "Heat before Stage 3 - Charred / Blackened (fully black, cracked). Only dead bodies get this far.", 0.3, 600)
Burn.cv.alivecap  = CreateConVar("hg_burn_alive_cap",  "0.1", FLAGS, "How far a LIVING player can burn past blistered (0.1 = badly burned and dried out, but no black crust; 1 = can go fully black). Dead bodies are not limited.", 0, 1)
Burn.cv.corpsespeed = CreateConVar("hg_burn_corpse_speed", "1", FLAGS, "Burn speed multiplier for dead bodies that are on fire.", 0.1, 20)
Burn.cv.smoketime = CreateConVar("hg_burn_smoke_time", "120", FLAGS, "How long (seconds) a charred body keeps smoking after the flames are out. 0 = forever.", 0, 36000)

Burn.StageNames = { [0] = "Unburnt", [1] = "Singed", [2] = "Blistered", [3] = "Charred" }

-- Sanitised, strictly increasing thresholds.
function Burn.GetThresholds()
	local t1 = math.max(Burn.cv.stage1:GetFloat(), 0.1)
	local t2 = math.max(Burn.cv.stage2:GetFloat(), t1 + 0.1)
	local t3 = math.max(Burn.cv.stage3:GetFloat(), t2 + 0.1)
	return t1, t2, t3
end

-- Heat cap. Stage 3 keeps getting darker between t3 and this value.
function Burn.GetMaxHeat()
	local _, _, t3 = Burn.GetThresholds()
	return t3 * 1.5
end

-- heat -> stage (0..3), progress through that stage (0..1)
function Burn.StageFromHeat(heat)
	heat = heat or 0
	local t1, t2, t3 = Burn.GetThresholds()
	if heat < t1 then
		return 0, 0
	elseif heat < t2 then
		return 1, (heat - t1) / (t2 - t1)
	elseif heat < t3 then
		return 2, (heat - t2) / (t3 - t2)
	end
	return 3, math.Clamp((heat - t3) / (t3 * 0.5), 0, 1)
end

function Burn.GetHeat(ent)
	if not IsValid(ent) then return 0 end
	if SERVER and ent.hgBurnHeat then return ent.hgBurnHeat end
	return ent:GetNW2Int("hg_burn", 0) / 10
end

function Burn.GetStage(ent)
	return Burn.StageFromHeat(Burn.GetHeat(ent))
end

function Burn.GetStageName(stage)
	return Burn.StageNames[stage] or "Unburnt"
end


-- ---------------------------------------------------------------------------
-- Continuous visuals (used by the client)
--
-- The look is a smooth function of heat, never a hard switch between stages:
--   * 32 overlay keyframes per material type (remorse/burn/skin_k0..k31, cloth_k0..k31). Each one
--     differs from its neighbour by only a few percent: redness -> raw / blisters that dry out ->
--     leathery brown with hairline cracks -> black crust spreading and cracking.
--   * the tint ($color2) is interpolated continuously between heat anchors.
-- ---------------------------------------------------------------------------

Burn.KEYFRAMES = 32

-- Tint anchors (heat): none, singed, blistered, charred, deepest char.
function Burn.GetAnchors()
	local t1, t2, t3 = Burn.GetThresholds()
	return { 0, t1, t2, t3, Burn.GetMaxHeat() }
end

-- heat -> overall burn progress 0..1 (singed at 0.2, blistered at 0.55, fully charred at 1)
function Burn.Progress(heat)
	local t1, t2, t3 = Burn.GetThresholds()
	if heat <= 0 then return 0 end
	if heat < t1 then return 0.2 * heat / t1 end
	if heat < t2 then return 0.2 + 0.35 * (heat - t1) / (t2 - t1) end
	if heat < t3 then return 0.55 + 0.45 * (heat - t2) / (t3 - t2) end
	return 1
end

-- How hot a LIVING body can get. A burning player can be put out and wake up / be revived,
-- so they only char part of the way; real death lets the body finish charring.
function Burn.GetAliveCap()
	local _, t2, t3 = Burn.GetThresholds()
	return t2 + (t3 - t2) * Burn.cv.alivecap:GetFloat()
end
