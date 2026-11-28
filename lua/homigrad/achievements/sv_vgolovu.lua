-- "v golovu" achievement: crime level 50 OR 3333 headshots.
-- Stored through the normal hg_achievements SQL table, so it is permanent.
hg = hg or {}
hg.achievements = hg.achievements or {}

local KEY = "vgolovu"
local REQUIRED = 3333
local SOUND = "gollavo.wav"

util.AddNetworkString("hg_vgolovu_headshot")
util.AddNetworkString("hg_vgolovu_play_sound")
util.PrecacheSound(SOUND)

hg.achievements.CreateAchievementType(
	KEY, REQUIRED, 0,
	"Reach level 50 or land 3333 headshots.",
	"v golovu", nil, true
)

local function valueOf(ply)
	local ach = hg.achievements.GetPlayerAchievement(ply, KEY)
	return ach and ach.value or 0
end

local function checkLevel(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if valueOf(ply) >= REQUIRED then return end
	if not CRIMXP or not CRIMXP.GetData or not CRIMXP.LevelForXP then return end

	local data = CRIMXP.GetData(ply)
	if CRIMXP.LevelForXP(data and data.xp or 0) >= 50 then
		hg.achievements.SetPlayerAchievement(ply, KEY, REQUIRED)
	end
end

local function headPosition(ent)
	if not IsValid(ent) then return end

	local bone = ent.LookupBone and ent:LookupBone("ValveBiped.Bip01_Head1")
	local matrix = bone and ent:GetBoneMatrix(bone)
	if matrix then return matrix:GetTranslation() end
	if ent.EyePos then return ent:EyePos() end

	return ent:GetPos()
end

local function setting(ply, name, default)
	if ply.GetInfoNum then return ply:GetInfoNum(name, default) end
	return default
end

local function addHeadshot(attacker, bullet, headPos)
	local value = valueOf(attacker)

	if value < REQUIRED then
		value = math.min(value + 1, REQUIRED)
		hg.achievements.SetPlayerAchievement(attacker, KEY, value)
	end

	-- Bullet headshots celebrate once the achievement is unlocked. Same as the
	-- reference: one crit sprite + spatial sound per second per attacker.
	if bullet and value >= REQUIRED and (attacker.VGolovuEffectNext or 0) <= CurTime() and headPos then
		attacker.VGolovuEffectNext = CurTime() + 1

		if setting(attacker, "hg_vgolovu_effect", 1) == 0 then return end

		local clientside = setting(attacker, "hg_vgolovu_clientside", 0) ~= 0
		local iconOnly = setting(attacker, "hg_vgolovu_icon_only", 0) ~= 0

		net.Start("hg_vgolovu_headshot")
			net.WriteVector(headPos)
		if clientside then net.Send(attacker) else net.Broadcast() end

		if not iconOnly then
			if clientside then
				net.Start("hg_vgolovu_play_sound")
				net.Send(attacker)
			else
				sound.Play(SOUND, headPos, 70, 100, 1)
			end
		end
	end
end

hook.Add("HG_CrimXPGained", "hg_vgolovu_level", checkLevel)
hook.Add("PlayerSpawn", "hg_vgolovu_level", checkLevel)
hook.Add("PlayerInitialSpawn", "hg_vgolovu_level", function(ply)
	-- The achievement row comes back from SQL asynchronously; check again later.
	timer.Simple(3, function()
		if IsValid(ply) then checkLevel(ply) end
	end)
end)

hook.Add("HomigradDamage", "hg_vgolovu_headshot", function(ply, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_HEAD then return end

	local victim = ply
	if IsValid(victim) and not victim:IsPlayer() then
		victim = hg.RagdollOwner(victim) or victim
	end
	if not IsValid(victim) or not victim:IsPlayer() then return end

	local attacker = dmgInfo:GetAttacker()
	if IsValid(attacker) and not attacker:IsPlayer() then
		attacker = hg.RagdollOwner(attacker) or attacker
	end
	if not IsValid(attacker) or not attacker:IsPlayer() then return end
	if attacker == victim then return end

	local bullet = dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT)
	if not bullet then
		-- Two-handed melee headshots count only while the victim is alive.
		local wep = dmgInfo:GetInflictor()
		local twoHanded = IsValid(wep) and wep:IsWeapon()
			and (wep.TwoHanded or (wep.weight or 0) >= 1.4)

		if not twoHanded or not victim:Alive() then return end
	end

	local headPos = headPosition(hg.GetCurrentCharacter(ply) or victim)
	addHeadshot(attacker, bullet, headPos)
end)
