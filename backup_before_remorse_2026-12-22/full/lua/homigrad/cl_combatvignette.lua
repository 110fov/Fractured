--[[
	Combat vignette
	Fades in a subtle dark vignette while in combat, fades out once things are calm again.

	Client-side combat signals:
	- Hearing weapon fire (CHAN_WEAPON, PVS already limits it to audible range)
	- Taking damage (pain rising quickly on the local organism)
	- Swinging a melee weapon
]]

hg = hg or {}
hg.CombatVignette = hg.CombatVignette or {}

--// ConVars
local hg_combatvignette = CreateClientConVar("hg_combatvignette", "1", true, false, "Toggle combat vignette", 0, 1)
local hg_combatvignette_intensity = CreateClientConVar("hg_combatvignette_intensity", "1", true, false, "Combat vignette intensity multiplier", 0, 3)

--// Materials
local vignetteMat = Material("effects/shaders/zb_vignette")

--// Tuning
local GUNFIRE_RANGE = 1536          -- how close a shooter must be for their gunfire to count
local FADE_IN_LERP = 0.04           -- fade-in speed (LerpFT)
local FADE_OUT_LERP = 0.008         -- fade-out speed (LerpFT), slower = calms down gently
local MAX_ALPHA = 0.35              -- max vignette strength, kept subtle
local PAIN_WINDOW = 0.5             -- seconds to watch pain for a spike
local PAIN_SPIKE = 3                -- pain gain inside the window that counts as "just got hurt"

--// State
local combatUntil = 0               -- CurTime() until which we consider ourselves in combat
local strength = 0                  -- current lerped vignette strength 0..1
local painSample = 0                -- pain PAIN_WINDOW ago
local painSampleTime = 0

local function NowInCombat(duration)
	combatUntil = math.max(combatUntil, CurTime() + duration)
end

--// Signal: hearing weapon fire nearby
hook.Add("EntityEmitSound", "CombatVignette_Gunfire", function(data)
	if not hg_combatvignette:GetBool() then return end
	if data.Channel != CHAN_WEAPON then return end

	-- HG weapons play fire sounds through the global EmitSound at a position with a
	-- remapped entity index, so the entity is often NULL; the PVS then already
	-- guarantees the shot was close enough to hear.
	local ent = data.Entity
	if IsValid(ent) then
		local owner = ent.GetOwner and ent:GetOwner() or nil
		local pos = IsValid(owner) and owner:GetPos() or ent:GetPos()
		if pos:DistToSqr(EyePos()) > GUNFIRE_RANGE * GUNFIRE_RANGE then return end

		-- Own gunfire keeps combat alive briefly, others' gunfire longer (under fire)
		local own = ent == lply or owner == lply or ent == lply:GetActiveWeapon()
		NowInCombat(own and 1.5 or 3)
	else
		NowInCombat(3)
	end
end)

--// Signal: taking damage + melee swings
hook.Add("Post Post Processing", "CombatVignette_Update", function()
	if not hg_combatvignette:GetBool() then strength = 0 return end
	if not IsValid(lply) then return end

	local alive = lply.Alive and lply:Alive()

	if alive then
		local org = lply.new_organism or lply.organism
		if org then
			-- Pain rising sharply within the window == just took a hit
			local time = CurTime()
			local pain = org.pain or 0
			if time - painSampleTime > PAIN_WINDOW then
				if pain - painSample > PAIN_SPIKE then
					NowInCombat(4)
				end
				painSample = pain
				painSampleTime = time
			end
		end

		-- Swinging a melee weapon (fists included, they set ismelee too)
		local wep = lply.GetActiveWeapon and lply:GetActiveWeapon()
		if IsValid(wep) and (wep.ismelee or wep.ismelee2 or wep.Base == "weapon_melee") and lply:KeyDown(IN_ATTACK) then
			NowInCombat(1.5)
		end
	else
		combatUntil = 0
	end

	-- Fade toward target
	local LerpFT = LerpFT or Lerp
	local inCombat = combatUntil > CurTime()
	strength = LerpFT(inCombat and FADE_IN_LERP or FADE_OUT_LERP, strength, inCombat and 1 or 0)

	if strength <= 0.001 then return end

	render.UpdateScreenEffectTexture()

	local intensity = MAX_ALPHA * strength * hg_combatvignette_intensity:GetFloat()

	vignetteMat:SetFloat("$c2_x", CurTime() + 10000)    -- time
	vignetteMat:SetFloat("$c0_z", intensity * 0.5)      -- color intensity
	vignetteMat:SetFloat("$c1_y", intensity * 3)        -- vignette falloff

	render.SetMaterial(vignetteMat)
	render.DrawScreenQuad()
end)

hook.Add("Player_Death", "CombatVignette_Reset", function(ply)
	if ply != lply then return end
	combatUntil = 0
	strength = 0
	painSample = 0
end)

hook.Add("Player Spawn", "CombatVignette_ResetSpawn", function(ply)
	if ply != lply then return end
	combatUntil = 0
	strength = 0
	painSample = 0
end)
