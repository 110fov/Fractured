--[[
	Burn progression (GoreBox-style) - SERVER
	See sh_burn.lua for the overview.
]]

if not SERVER then return end

hg = hg or {}
hg.Burn = hg.Burn or {}
local Burn = hg.Burn

-- ---------------------------------------------------------------------------
-- Make sure clients download the textures (harmless if the server already ships
-- them through the workshop / FastDL).
-- ---------------------------------------------------------------------------
do
	local files = {}
	for i = 0, 31 do
		files[#files + 1] = "materials/remorse/burn/skin_k" .. i .. ".vtf"
		files[#files + 1] = "materials/remorse/burn/cloth_k" .. i .. ".vtf"
	end
	for _, n in ipairs({ "scorch1", "scorch2", "scorch3", "wound1", "wound2", "char1", "char2" }) do
		files[#files + 1] = "materials/decals/hgburn/" .. n .. ".vtf"
		files[#files + 1] = "materials/decals/hgburn/" .. n .. ".vmt"
		files[#files + 1] = "materials/decals/hgburn/" .. n .. "_model.vmt"
	end
	for _, f in ipairs(files) do resource.AddFile(f) end
end

-- ---------------------------------------------------------------------------
-- Fractured: RemoveAllDecals is networked, so a server-side wipe (the bullet decal
-- guard strips every decal from a body that gets shot) also erases the burn marks.
-- Count the wipes on burnt bodies so cl_burn knows to put its marks back.
-- ---------------------------------------------------------------------------
do
	local meta = FindMetaTable("Entity")
	if meta and meta.RemoveAllDecals and not Burn._decalWrapped then
		local oldRemoveAllDecals = meta.RemoveAllDecals
		meta.RemoveAllDecals = function(self, ...)
			local res = oldRemoveAllDecals(self, ...)
			local marked = IsValid(self) and self.hgBurnMarked
			if not marked and IsValid(self) and self:IsRagdoll() and hg.RagdollOwner then
				local owner = hg.RagdollOwner(self) -- fake ragdoll of a burn-marked player
				marked = IsValid(owner) and owner.hgBurnMarked
			end
			if IsValid(self) and ((self.hgBurnHeat or 0) > 0 or marked) then
				self:SetNW2Int("hg_burn_dw", (self:GetNW2Int("hg_burn_dw", 0) + 1) % 1000)
			end
			return res
		end
		Burn._decalWrapped = true
	end
end

local TICK = 0.2

-- bodies that currently have flames on them (weak keys, so removed ents vanish)
local burning = setmetatable({}, { __mode = "k" })

-- ---------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------

-- The entity that "owns" the burn state of a body:
--   player                            -> the player
--   ragdoll of a LIVING player        -> that player (state is mirrored to the ragdoll)
--   corpse / any other humanoid rag   -> the ragdoll itself
local function resolveOwner(ent)
	if not IsValid(ent) then return nil end

	if ent:IsPlayer() then
		if not ent:Alive() then return nil end
		return ent
	end

	if ent:IsRagdoll() then
		if not ent:LookupBone("ValveBiped.Bip01_Pelvis") then return nil end -- humanoid skeletons only
		local ply = ent.ply
		-- (the body of an earlier life burns on by itself: it does not burn who has spawned since)
		if IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == ent and (ent.hgFakeStartTime or math.huge) >= (ply.hgBurnBorn or 0) then
			return ply
		end
		return ent
	end

	return nil
end

-- 0 when not burning, otherwise ~0.55 (a few small flames) up to ~2.2 (inferno)
local function fireIntensity(ent)
	local n, s = 0, 0
	if ent.fires then
		for fire in pairs(ent.fires) do
			if IsValid(fire) then
				n = n + 1
				s = s + (fire.GetFireState and fire:GetFireState() or 1)
			end
		end
	end
	if n == 0 then return 0 end
	return math.Clamp(0.55 + s / 18, 0.55, 2.2)
end

-- write heat to one entity, only re-networking when it changed enough
local function store(ent, heat, force)
	ent.hgBurnHeat = heat
	local q = math.floor(heat * 10 + 0.5)
	local sent = ent.hgBurnSent
	if force or sent == nil or q == 0 or math.abs(q - sent) >= 2 then
		ent.hgBurnSent = q
		ent:SetNW2Int("hg_burn", q)
	end
end

Burn.Intensity = fireIntensity

local function stamp(owner, value)
	value = value or CurTime()
	owner:SetNW2Float("hg_burn_last", value)
	if owner:IsPlayer() and IsValid(owner.FakeRagdoll) then
		owner.FakeRagdoll:SetNW2Float("hg_burn_last", value)
	end
end

-- ---------------------------------------------------------------------------
-- API
-- ---------------------------------------------------------------------------

function Burn.SetHeat(ent, heat, force)
	if not IsValid(ent) then return end
	heat = math.Clamp(heat or 0, 0, Burn.GetMaxHeat())

	local oldStage = Burn.StageFromHeat(ent.hgBurnHeat or 0)

	store(ent, heat, force)
	if ent:IsPlayer() and IsValid(ent.FakeRagdoll) then
		store(ent.FakeRagdoll, heat, force) -- keep the ragdoll in sync
	end

	local newStage = Burn.StageFromHeat(heat)
	if newStage ~= oldStage then
		hook.Run("HG_BurnStageChanged", ent, newStage, oldStage)
	end
end

function Burn.AddHeat(ent, amount)
	if not IsValid(ent) then return end
	Burn.SetHeat(ent, (ent.hgBurnHeat or 0) + (amount or 0))
end

-- Remove every burn (respawn / full heal).
function Burn.Clear(ent)
	if not IsValid(ent) then return end
	Burn.SetHeat(ent, 0, true)
	stamp(ent, -100000)
end

-- Heal burns. amount = heat to remove; nil = heal everything.
function Burn.Heal(ent, amount)
	if not IsValid(ent) then return end
	local owner = resolveOwner(ent) or ent
	if amount == nil then
		Burn.Clear(owner)
	else
		Burn.SetHeat(owner, (owner.hgBurnHeat or 0) - amount, true)
	end
end

-- Copy the burn state of one body to another (player -> ragdoll, ragdoll -> torso half, ...).
function Burn.CopyState(from, to)
	if not (IsValid(from) and IsValid(to)) or from == to then return end
	local heat = from.hgBurnHeat or 0
	if heat <= 0 then return end
	store(to, heat, true)
	to:SetNW2Float("hg_burn_last", from:GetNW2Float("hg_burn_last", -100000))
end

-- ---------------------------------------------------------------------------
-- Accrual: every second on fire adds heat, scaled by how many / how big the flames are
-- ---------------------------------------------------------------------------

hook.Add("vFireEntityStartedBurning", "hg_burn_started", function(ent)
	if not IsValid(ent) then return end
	if not (ent:IsPlayer() or ent:IsRagdoll()) then return end
	burning[ent] = true
	local owner = resolveOwner(ent)
	if owner then stamp(owner) end
end)

hook.Add("vFireEntityStoppedBurning", "hg_burn_stopped", function(ent)
	if not IsValid(ent) then return end
	burning[ent] = nil
	local owner = resolveOwner(ent)
	if not owner then return end
	local heat = owner.hgBurnHeat or 0
	if heat <= 0 then return end
	Burn.SetHeat(owner, heat, true) -- flush the exact value; the wounds stay
	stamp(owner)                    -- remember when the flames went out (smoke timer)
end)

timer.Create("hg_burn_think", TICK, 0, function()
	if not Burn.cv.enabled:GetBool() then return end
	local speed = Burn.cv.speed:GetFloat()

	-- pick up anything vFire reports that our own hook missed
	if vFireGetBurningEntities then
		for ent in pairs(vFireGetBurningEntities()) do
			if IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll()) then burning[ent] = true end
		end
	end

	for ent in pairs(burning) do
		if not IsValid(ent) then
			burning[ent] = nil
		else
			-- water puts people out
			if ent:WaterLevel() >= 2 and ent:IsOnFire() then
				ent:Extinguish()
			end

			if ent:IsOnFire() then
				local owner = resolveOwner(ent)
				local k = fireIntensity(ent)
				if owner and k > 0 then
					local amount = TICK * k * speed
					local cap
					if owner:IsPlayer() then
						cap = Burn.GetAliveCap()  -- a living player can be put out / revived: never fully black
					else
						cap = Burn.GetMaxHeat()   -- corpses burn on, and faster
						amount = amount * Burn.cv.corpsespeed:GetFloat()
					end
					local cur = owner.hgBurnHeat or 0
					if cur < cap then
						Burn.SetHeat(owner, math.min(cur + amount, cap))
					end
				end
			else
				burning[ent] = nil
			end
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Persistence: ragdolls, corpses, respawn, healing
-- ---------------------------------------------------------------------------

-- A new ragdoll for a player (fake / death ragdoll) inherits the burn state.
hook.Add("Ragdoll_Create", "hg_burn_ragdoll", function(ply, ragdoll)
	Burn.CopyState(ply, ragdoll)
end)

-- Also covers ragdolls made through the appearance copy (torso halves, etc.).
local function wrapAppearanceRagdoll()
	if Burn._wrapped or not isfunction(ApplyAppearanceRagdoll) then return end
	local old = ApplyAppearanceRagdoll
	ApplyAppearanceRagdoll = function(ent, ply, ...)
		local res = old(ent, ply, ...)
		Burn.CopyState(ply, ent)
		return res
	end
	Burn._wrapped = true
end
hook.Add("HomigradRun", "hg_burn_wrap", wrapAppearanceRagdoll)
timer.Simple(0, wrapAppearanceRagdoll)

-- Respawning wipes burns - but NOT when a player just gets up from a ragdoll: hg.FakeUp calls
-- ply:Spawn() with the global OverrideSpawn set, which is not a real respawn.
hook.Add("PlayerSpawn", "hg_burn_reset", function(ply)
	if OverrideSpawn then return end
	burning[ply] = nil
	ply.hgBurnBorn = CurTime()
	if ply:IsOnFire() then ply:Extinguish() end
	-- the player only: Burn.Clear would clean the old body as well
	local oldStage = Burn.StageFromHeat(ply.hgBurnHeat or 0)
	store(ply, 0, true)
	ply:SetNW2Float("hg_burn_last", -100000)
	if oldStage ~= 0 then hook.Run("HG_BurnStageChanged", ply, 0, oldStage) end
end)

-- NOTE: burns are deliberately NOT cleared by "Org Clear": the defibrillator calls it on a revive,
-- and a revived player must keep their burns. A full admin heal does clear them (see below),
-- and medical code can call hg.Burn.Heal(ply [, amount]).

-- Admin "hg_organism_clear [player]" is a full heal: wrap it so it heals burns too.
local function wrapOrganismClearCommand()
	if Burn._cmdWrapped or not concommand.GetTable then return end
	local cmds = concommand.GetTable()
	local orig = cmds and cmds["hg_organism_clear"]
	if not isfunction(orig) then return end

	concommand.Add("hg_organism_clear", function(ply, cmd, args, argStr)
		orig(ply, cmd, args, argStr)
		if not IsValid(ply) or not ply:IsAdmin() then return end
		if not args[1] then
			Burn.Heal(ply)
		elseif player.GetListByName then
			for _, pl in pairs(player.GetListByName(args[1])) do
				Burn.Heal(pl)
			end
		end
	end)
	Burn._cmdWrapped = true
end
hook.Add("HomigradRun", "hg_burn_wrapcmd", wrapOrganismClearCommand)
timer.Simple(1, wrapOrganismClearCommand)

-- ---------------------------------------------------------------------------
-- Admin commands
-- ---------------------------------------------------------------------------

local function findPlayer(str)
	str = string.lower(str or "")
	for _, p in ipairs(player.GetAll()) do
		if string.find(string.lower(p:Nick()), str, 1, true) then return p end
	end
end

local function getTarget(ply, nameArg)
	if nameArg and nameArg ~= "" then return findPlayer(nameArg) end
	if IsValid(ply) then return ply end
end

-- hg_burn_set <0-3> [player]   jump to a stage (for testing)
concommand.Add("hg_burn_set", function(ply, cmd, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local stage = math.Clamp(math.floor(tonumber(args[1]) or 0), 0, 3)
	local target = getTarget(ply, args[2])
	if not IsValid(target) then return end

	local t1, t2, t3 = Burn.GetThresholds()
	local heat = 0
	if stage == 1 then heat = t1 + (t2 - t1) * 0.15
	elseif stage == 2 then heat = t2 + (t3 - t2) * 0.1
	elseif stage == 3 then heat = t3 end

	if stage == 0 then Burn.Clear(target) else Burn.SetHeat(target, heat, true) end
end)

-- hg_burn_heat <heat> [player]   set an exact heat value (watch the transitions by stepping it up)
concommand.Add("hg_burn_heat", function(ply, cmd, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local heat = tonumber(args[1])
	local target = getTarget(ply, args[2])
	if not heat or not IsValid(target) then return end
	if heat <= 0 then Burn.Clear(target) else Burn.SetHeat(target, heat, true) end
end)

-- hg_burn_heal [player]   remove all burns
concommand.Add("hg_burn_heal", function(ply, cmd, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = getTarget(ply, args[1])
	if IsValid(target) then Burn.Heal(target) end
end)
