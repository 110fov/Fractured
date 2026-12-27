-- Shared settings for the stuck-weapon pull minigame.
-- The minigame freezes the weapon's normal attack animation on one frame; it
-- does not add a pull animation. The weapon frame and the body gesture frame
-- are separate: the weapon uses its own damage frame, while the body freezes
-- at the same time offset into the gesture that it was at when the hit landed.
if SERVER then AddCSLuaFile() end

hg = hg or {}

local cvPullFrame, cvWeaponFrame
if SERVER then
	cvPullFrame = CreateConVar("hg_stuckmelee_pull_frame", "-1",
		FCVAR_ARCHIVE + FCVAR_REPLICATED,
		"Override the body attack frame held by the pull (0 = start, 1 = end). -1 = automatic contact frame.",
		-1, 1)
	cvWeaponFrame = CreateConVar("hg_stuckmelee_pull_weapon_frame", "-1",
		FCVAR_ARCHIVE + FCVAR_REPLICATED,
		"Override the weapon attack frame held by the pull (0 = start, 1 = end). -1 = automatic damage frame.",
		-1, 1)
else
	-- Created by the server and replicated to the client.
	cvPullFrame = GetConVar("hg_stuckmelee_pull_frame")
	cvWeaponFrame = GetConVar("hg_stuckmelee_pull_weapon_frame")
end

-- The weapon's own attack clip is frozen where its damage lands.
function hg.StuckPullWeaponCycle(wpn)
	local override = cvWeaponFrame and cvWeaponFrame:GetFloat() or -1
	if override >= 0 then return override end
	return wpn and wpn.GetPullBaseCycle and wpn:GetPullBaseCycle() or 0.3
end

-- The body gesture is frozen at the same point in time as that hit: use the
-- gesture's real layer duration instead of guessing a cycle. This is what
-- keeps the pose on the contact frame rather than the wind-up or recovery.
function hg.StuckPullBodyCycle(ply, wpn)
	local override = cvPullFrame and cvPullFrame:GetFloat() or -1
	if override >= 0 then return override end

	local contactTime = tonumber(wpn and wpn.AttackTime) or 0.2
	local duration = ply and ply.GetLayerDuration
		and ply:GetLayerDuration(GESTURE_SLOT_ATTACK_AND_RELOAD) or 0

	if duration and duration > 0.05 then
		-- Keep the automatic frame off the wind-up: on models whose gesture
		-- layer reports a long blend duration the raw ratio can sit too early.
		return math.Clamp(contactTime / duration, 0.4, 0.7)
	end

	-- Missing/just-restarted layers fall back to the strike portion.
	return 0.45
end
