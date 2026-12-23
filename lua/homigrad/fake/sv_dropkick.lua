-- Dropkick attempt bookkeeping (missed-kick stamina cost and hit tracking).
-- The leg controls are in sv_ragdoll_kicks.lua; the collision damage,
-- damage tiers and selftest in sv_ragdoll_kick_damage.lua.

hg = hg or {}
hg.Dropkick = hg.Dropkick or {}

-- Stamina cost when an extended-leg kick/flopped dropkick connects with
-- nothing. A grounded fake kick is a small effort; an airborne kick is much
-- more expensive.
local MISS_STAMINA_LOSS = 35
local GROUND_MISS_STAMINA_LOSS = 5
local MISS_MIN_HOLD = 0.15

-- A lying body rarely reports IsOnGround(), so look at the floor under it.
function hg.Dropkick.Grounded(ragdoll)
	if not IsValid(ragdoll) then return false end
	if ragdoll:IsOnGround() then return true end

	local center = ragdoll:WorldSpaceCenter()
	local filter = { ragdoll }
	local owner = hg.RagdollOwner(ragdoll)
	if IsValid(owner) then filter[2] = owner end

	local tr = util.TraceLine({
		start = center + vector_up * 4,
		endpos = center - vector_up * 96,
		filter = filter,
		mask = MASK_SOLID,
	})
	return tr.Hit and (center.z - tr.HitPos.z) <= 50
end

function hg.Dropkick.Reset(ragdoll)
	if not IsValid(ragdoll) then return end
	ragdoll.leftKickAttempt = false
	ragdoll.rightKickAttempt = false
	ragdoll.leftKickHit = false
	ragdoll.rightKickHit = false
	ragdoll.leftKickAir = false
	ragdoll.rightKickAir = false
end

function hg.Dropkick.Begin(ragdoll, side)
	if not IsValid(ragdoll) then return end
	ragdoll[side .. "KickAttempt"] = true
	ragdoll[side .. "KickHit"] = false

	-- Remember whether this attempt started as an air kick. The body may land
	-- before the keys are released, but the cost should still reflect the kick
	-- that was actually attempted.
	ragdoll[side .. "KickAir"] = not hg.Dropkick.Grounded(ragdoll)
end

function hg.Dropkick.Hit(ragdoll, side)
	if not IsValid(ragdoll) then return end
	ragdoll[side .. "KickHit"] = true
end

-- One connected leg means the dropkick landed; both sides count as hit.
function hg.Dropkick.Landed(ragdoll)
	if not IsValid(ragdoll) then return end
	ragdoll.leftKickHit = true
	ragdoll.rightKickHit = true
end

-- Called when a kick attempt ends (keys released, control lost, cooldown).
function hg.Dropkick.Resolve(ragdoll, org, side, time)
	local attemptKey = side .. "KickAttempt"
	local hitKey = side .. "KickHit"
	local startKey = side .. "KickStartTime"

	if not ragdoll[attemptKey] then return end

	if not ragdoll[hitKey]
		and (ragdoll[startKey] or 0) > 0
		and (time - ragdoll[startKey]) >= MISS_MIN_HOLD
		and org and org.stamina and org.stamina[1] then
		local loss = ragdoll[side .. "KickAir"] and MISS_STAMINA_LOSS or GROUND_MISS_STAMINA_LOSS
		org.stamina[1] = math.max(org.stamina[1] - loss, 0)
	end

	ragdoll[attemptKey] = nil
	ragdoll[hitKey] = nil
	ragdoll[side .. "KickAir"] = nil
end
