-- Special spawns: Bryant Moreland (Cupcake Connoisseur) and the named easter
-- eggs (Niko / Polaa / Big Floppa), which are also an assignable occupation.
hg = hg or {}

local CUPCAKE_PROFESSION = "cupcake"
local EGG_PROFESSION = "niko"
local CUPCAKE_CHANCE = 0.025 -- 2.5%, only below 30 karma
local EGG_CHANCE = 0.025 -- 2.5%, below EGG_KARMA_MAX karma
local EGG_KARMA_MAX = 50
local CUPCAKE_NAME = "Bryant Moreland"
local CUPCAKE_MODEL = "models/edp/edp_pm.mdl"
local EGG_NAMES = { "Niko", "Polaa", "Big Floppa" }

local EDP_SOUNDS = {
	"voicelines/edp1.mp3",
	"voicelines/edp2.mp3",
	"voicelines/edp3.mp3",
	"voicelines/edp4.mp3",
	"voicelines/edp5.mp3",
}

util.PrecacheModel(CUPCAKE_MODEL)
for _, snd in ipairs(EDP_SOUNDS) do util.PrecacheSound(snd) end

-- Bryant uses the EDP voice lines instead of the normal random phrases.
hook.Add("HG_ReplacePhrase", "hg_cupcake_edp_voice", function(ply, phrase, muffed, pitch)
	if not IsValid(ply) or ply.Profession ~= CUPCAKE_PROFESSION then return end

	return ply, EDP_SOUNDS[math.random(#EDP_SOUNDS)], muffed, pitch
end)

local function applyIdentity(ply, name, model)
	-- Run after the default appearance timer (same tick) so it cannot overwrite
	-- us, and once more in case a late appearance response arrives. Each pass
	-- stops as soon as this identity is no longer the active one.
	for _, delay in ipairs({ 0.2, 1.2 }) do
		timer.Simple(delay, function()
			if not IsValid(ply) or not ply:Alive() then return end
			if ply.Profession ~= CUPCAKE_PROFESSION and ply.hgEggName ~= name then return end

			if model then ply:SetModel(model) end
			ply:SetNWString("PlayerName", name)
		end)
	end
end

-- The handle, name and model are only for the active special spawn. When it
-- ends, put the player's normal appearance back so nothing sticks around.
local function restoreIdentity(ply)
	local app = ply.CachedAppearance
	if not app or not hg.Appearance or not hg.Appearance.AppearanceValidater
	or not hg.Appearance.AppearanceValidater(app) then
		app = hg.Appearance and hg.Appearance.GetRandomAppearance and hg.Appearance.GetRandomAppearance()
	end

	if app then hg.Appearance.ForceApplyAppearance(ply, app) end
end

local function applyEgg(ply)
	ply.Profession = EGG_PROFESSION

	if not ply.hgEggName then
		ply.hgEggName = EGG_NAMES[math.random(#EGG_NAMES)]
	end

	-- No karma is lost for hurting these players (checked in sv_guilt.lua).
	ply.hgNoKarma = true
	applyIdentity(ply, ply.hgEggName)

	timer.Simple(0.2, function()
		if IsValid(ply) and ply:Alive() and ply.organism and ply.hgEggName then
			ply.organism.brain = math.Rand(0.01, 0.02)
		end
	end)
end

-- Used by the admin tab menu when an occupation is set mid-round.
function hg.ApplyCupcakeIdentity(ply)
	if not IsValid(ply) then return end

	ply.Profession = CUPCAKE_PROFESSION
	ply.hgCupcake = true
	applyIdentity(ply, CUPCAKE_NAME, CUPCAKE_MODEL)
end

function hg.ClearCupcakeIdentity(ply)
	if not IsValid(ply) then return end

	ply.hgCupcake = nil
	if ply.Profession == CUPCAKE_PROFESSION then ply.Profession = nil end
	restoreIdentity(ply)
end

function hg.ApplyEggIdentity(ply)
	if not IsValid(ply) then return end

	applyEgg(ply)
end

function hg.ClearEggIdentity(ply)
	if not IsValid(ply) then return end

	ply.hgEggName = nil
	ply.hgNoKarma = nil
	if ply.Profession == EGG_PROFESSION then ply.Profession = nil end
	restoreIdentity(ply)
end

hook.Add("ZB_EndRound", "hg_special_spawns_reset", function()
	for _, ply in player.Iterator() do
		local wasSpecial = ply.hgCupcake or ply.hgEggName

		ply.hgCupcake = nil
		ply.hgEggName = nil
		ply.hgNoKarma = nil
		if ply.Profession == CUPCAKE_PROFESSION or ply.Profession == EGG_PROFESSION then
			ply.Profession = nil
		end

		if wasSpecial and IsValid(ply) then restoreIdentity(ply) end
	end
end)

hook.Add("PlayerSpawn", "hg_special_spawns", function(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if ply:Team() == TEAM_SPECTATOR then return end

	if ply.Profession == CUPCAKE_PROFESSION then
		ply.hgCupcake = true
		applyIdentity(ply, CUPCAKE_NAME, CUPCAKE_MODEL)
		return
	end

	if ply.Profession == EGG_PROFESSION then
		applyEgg(ply)
		return
	end

	if ply.Profession then return end

	local karma = ply.Karma or ply:GetNWFloat("Karma", 100)
	if karma < 30 and math.random() < CUPCAKE_CHANCE then
		ply.Profession = CUPCAKE_PROFESSION
		ply.hgCupcake = true
		applyIdentity(ply, CUPCAKE_NAME, CUPCAKE_MODEL)
		return
	end

	if karma < EGG_KARMA_MAX and math.random() < EGG_CHANCE then
		applyEgg(ply)
	end
end)
