-- ============================================================================
-- Screen blood: server compatibility
--
-- Screen blood is driven entirely by the client-side ZCBlood particle code:
-- a droplet must be falling onto the local player's face/head before it draws.
-- There are no proximity broadcasts and no self-vomit/neck-slash shortcuts.
-- ============================================================================

util.AddNetworkString("HG_BloodScreen")

for _, f in ipairs(file.Find("materials/screendamage/*.png", "GAME") or {}) do
    resource.AddFile("materials/screendamage/" .. f)
end

-- Kept as a compatibility API for external addons. Nothing in Fractured calls
-- this for ordinary damage; the client contact check is the only normal path.
function hg.SendBloodScreen(ply, severity)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    severity = math.Clamp(tonumber(severity) or 0.5, 0, 1)
    net.Start("HG_BloodScreen")
        net.WriteUInt(math.floor(severity * 255 + 0.5), 8)
    net.Send(ply)
end

-- The standalone Screen Blood Remaster workshop addon hooks these same events
-- and sends "DamageScreen"; its client then draws the old full-screen splatter
-- DPanels. We use the same supplied textures with the curated shot/droplet draw,
-- so remove the duplicate server hooks after all addons have loaded.
local function DisableLegacyScreenBlood()
	hook.Remove("PlayerHurt", "screendmg")
	hook.Remove("EntityTakeDamage", "BloodScreenNPC")
end

hook.Add("InitPostEntity", "HG_DisableLegacyScreenBlood", DisableLegacyScreenBlood)

-- ----------------------------------------------------------------------------
-- Extra triggers: a very hard hit to your own head, and someone being shot at
-- point-blank range right next to you.
-- ----------------------------------------------------------------------------
local HEAD_HIT_MIN_DAMAGE = 25   -- head damage needed to splash your own screen
local POINT_BLANK_RANGE   = 110  -- shooter-to-victim distance counted as point blank
local SPLASH_RADIUS       = 120  -- players this close to the wound get blood
local COOLDOWN            = 0.35

local nextSplash = setmetatable({}, { __mode = "k" })

local function Splash(ply, severity)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	local now = CurTime()
	if (nextSplash[ply] or 0) > now then return end
	nextSplash[ply] = now + COOLDOWN
	hg.SendBloodScreen(ply, severity)
end

local function OwnerOf(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end
	if hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
	return nil
end

hook.Add("HomigradDamage", "HG_ScreenBlood_HeadHit", function(victim, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_HEAD or not dmgInfo then return end
	-- the skull soaks up nearly all the damage left in dmgInfo: ask for what the
	-- hit came in with
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage() or 0
	if dmg < HEAD_HIT_MIN_DAMAGE then return end
	local ply = OwnerOf(victim)
	if not ply then return end
	Splash(ply, math.Clamp(0.45 + (dmg - HEAD_HIT_MIN_DAMAGE) / 60, 0.45, 1))
end)

local function PointBlank(target, dmgInfo)
	if not IsValid(target) or not dmgInfo:IsBulletDamage() then return end
	if not (target:IsPlayer() or target:IsNPC() or target:IsNextBot() or target:IsRagdoll()) then return end

	local attacker = dmgInfo:GetAttacker()
	if not IsValid(attacker) then return end

	local hitPos = dmgInfo:GetDamagePosition()
	if not hitPos or hitPos:IsZero() then hitPos = target:WorldSpaceCenter() end

	local shooterPos = attacker.GetShootPos and attacker:GetShootPos() or attacker:WorldSpaceCenter()
	if shooterPos:DistToSqr(hitPos) > POINT_BLANK_RANGE * POINT_BLANK_RANGE then return end

	local victimPly = OwnerOf(target)
	local r2 = SPLASH_RADIUS * SPLASH_RADIUS
	for _, ply in player.Iterator() do
		if ply ~= victimPly and ply:Alive() then
			local d2 = ply:EyePos():DistToSqr(hitPos)
			if d2 <= r2 then
				Splash(ply, math.Clamp(0.9 - math.sqrt(d2) / SPLASH_RADIUS * 0.5, 0.4, 0.9))
			end
		end
	end
end

-- The organism's own damage hook can end the EntityTakeDamage chain before it
-- gets here, so people are also caught through HomigradDamage. The cooldown in
-- Splash keeps one shot from counting twice.
hook.Add("EntityTakeDamage", "HG_ScreenBlood_PointBlank", PointBlank)
hook.Add("HomigradDamage", "HG_ScreenBlood_PointBlank", function(victim, dmgInfo, hitgroup, ent)
	if dmgInfo then PointBlank(IsValid(ent) and ent or victim, dmgInfo) end
end)
timer.Simple(1, DisableLegacyScreenBlood)
