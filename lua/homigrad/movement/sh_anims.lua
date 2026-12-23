local Angle, Vector, AngleRand, VectorRand, math, hook, util, game = Angle, Vector, AngleRand, VectorRand, math, hook, util, game
--\\ Dead Realm alt-walk
	-- Everything uses the regular ZCity animations, except walking while
	-- holding the alt-walk key (IN_WALK, ZCity's slow walk), which plays the
	-- dr_walk_all 9-way blend from the patched slot 039 model.
	--
	-- Model notes (models/fractured/deadrealm/*_anm_slot_039.mdl):
	--  * sequences have unique dr_* labels and NO activities, so the engine's
	--    activity selection can never pick them; only this file plays them;
	--  * all of its animations are renamed (drwalkN, dridle, ...). The original
	--    a_walk* / a_idle names collide with m_anm's own clips, and the merged
	--    model then silently plays ZCity's clips instead of Dead Realm's;
	--  * with activities still present (old model loaded), ZCity's normal walk
	--    could randomly pick dr_walk_all; a full game restart is needed after
	--    any model change, since GMod caches models;
	--  * the clips have no root motion (ground speed 0), so the engine can't
	--    drive move_x/move_y or the playback rate; we do both here.
	local hg_deadrealm_movement = CreateConVar("hg_deadrealm_movement", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Play the Dead Realm walk animation while alt-walking (unarmed)")
	local hg_creep_walk = CreateConVar("hg_creep_walk", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Creep while alt-walking, also with something in your hands", 0, 1)
	-- Older builds referenced this global name.
	hg_deadrealm_anims = hg_deadrealm_movement

	local cvarFlags = {FCVAR_ARCHIVE, FCVAR_REPLICATED}
	local hg_deadrealm_speed_walk = CreateConVar("hg_deadrealm_speed_walk", "90", cvarFlags, "Speed (u/s) at which the alt-walk cycle plays at 1x", 1, 1000)
	local hg_deadrealm_minrate = CreateConVar("hg_deadrealm_minrate", "0.35", cvarFlags, "Lowest playback rate of the alt-walk cycle", 0.05, 1)
	local hg_deadrealm_maxrate = CreateConVar("hg_deadrealm_maxrate", "1.8", cvarFlags, "Highest playback rate of the alt-walk cycle", 1, 4)

	local WALK_SEQUENCE = "dr_walk_all"
	local STAND_SPEED = 8

	local function getWalkSequence(ply)
		local model = ply:GetModel()
		if ply._DeadRealmWalkModel ~= model or ply._DeadRealmWalkSeq == nil then
			ply._DeadRealmWalkModel = model
			ply._DeadRealmWalkSeq = ply:LookupSequence(WALK_SEQUENCE) or -1
		end
		if ply._DeadRealmWalkSeq >= 0 then return ply._DeadRealmWalkSeq end
	end

	-- DynaBase can rebuild the include list after a live reload.
	hook.Add("PostMountAnimation", "DeadRealmClearSequenceCache", function()
		for _, ply in ipairs(player.GetAll()) do
			ply._DeadRealmWalkModel = nil
			ply._DeadRealmWalkSeq = nil
		end
	end)

	local UNARMED_CLASSES = {
		weapon_hands_sh = true,
		weapon_hands = true,
		weapon_fists = true,
		weapon_hg_coolhands = true,
	}

	local function activeWeapon(ply)
		local wep = ply.GetActiveWeapon and ply:GetActiveWeapon() or nil
		if IsValid(wep) and wep:IsWeapon() then return wep end
	end

	-- Unarmed only: held weapons need ZCity's aim pose parameters, which the
	-- walk blend doesn't have. Raised fists and carrying keep ZCity's poses.
	local function isPlainUnarmed(ply)
		local wep = activeWeapon(ply)
		if not wep then return true end
		local unarmed = UNARMED_CLASSES[wep:GetClass()] or wep.GetFists or wep:GetHoldType() == "fist"
		if not unarmed then return false end

		if wep.GetFists then
			local ok, on = pcall(wep.GetFists, wep)
			if ok and on == true then return false end
		end
		for _, getter in ipairs({"GetCarrying", "GetIsCarrying"}) do
			if wep[getter] then
				local ok, on = pcall(wep[getter], wep)
				if ok and on then return false end
			end
		end
		if wep.CarryEnt then return false end
		return true
	end

	-- The slow walk is a crouched creep now (cl_walk_pose.lua), whatever is held in the hands:
	-- the ordinary walk of that weapon, with the back, hips and legs bent on top of it.
	-- hg_creep_walk 0 brings the walk above back.
	function hg.WalkCreeps(ply, speed)
		return hg_creep_walk:GetBool() and (speed or ply:GetVelocity():Length2D()) > STAND_SPEED
			and hg.KeyDown(ply, IN_WALK) and not hg.KeyDown(ply, IN_SPEED)
			and ply:IsOnGround() and not ply:Crouching()
			and ply.PlayerClassName ~= "furry" and ply.PlayerClassName ~= "headcrabzombie"
	end

	-- True while the Dead Realm alt-walk should drive the player this frame.
	-- Computed directly (not cached) so every hook that asks agrees.
	local function isDeadRealmAltWalking(ply, vel)
		if not hg_deadrealm_movement:GetBool() or hg_creep_walk:GetBool() then return false end
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
		-- Sprint wins over alt-walk in sh_inertia, so sprinting with alt held
		-- keeps ZCity's run animation.
		if not hg.KeyDown(ply, IN_WALK) or hg.KeyDown(ply, IN_SPEED) then return false end
		if not ply:IsOnGround() or ply:IsFlagSet(FL_ANIMDUCKING) or ply:Crouching() then return false end
		if ply:GetMoveType() ~= MOVETYPE_WALK or ply:WaterLevel() >= 2 then return false end
		if ply:InVehicle() or ply:IsOnFire() then return false end
		if ply.PlayerClassName == "furry" or ply.PlayerClassName == "headcrabzombie" then return false end
		if ply.GlideGetVehicle and IsValid(ply:GlideGetVehicle()) then return false end
		if ply.IsBerserk and ply:IsBerserk() and ply.organism and (ply.organism.llegamputated or ply.organism.rlegamputated) then return false end
		if ply.zmanipstart or ply.SWARM_KnockoutEnd then return false end
		if CLIENT and ply == LocalPlayer() and SWARM_KnockoutEnd then return false end
		if ply.IsPlayingTaunt and ply:IsPlayingTaunt() then return false end
		if ply:GetNWString("hg_CustomAnim", "") ~= "" then return false end
		if (vel or ply:GetVelocity()):Length2D() <= STAND_SPEED then return false end
		if not isPlainUnarmed(ply) then return false end
		return getWalkSequence(ply) ~= nil
	end

	-- sh_animbase.lua (hg_ixanims) stands aside only while this is true.
	hg.DeadRealmPlayerAnimations = function(ply) return isDeadRealmAltWalking(ply) end
	hg.DeadRealmCanUseMovement = hg.DeadRealmPlayerAnimations

	-- Sets the 9-way blend direction and the playback rate for the alt-walk.
	local function applyAltWalkPose(ply, vel)
		local speed = vel:Length2D()

		-- Movement direction relative to where the player faces, smoothed as an
		-- angle so turning rotates around the edge of the blend grid instead of
		-- cutting through the idle centre.
		local targetYaw = math.NormalizeAngle(vel:Angle().y - ply:EyeAngles().y)
		local yaw = ply._DeadRealmMoveYaw
		if yaw == nil or (ply._DeadRealmLastWalk or 0) < CurTime() - 0.2 then
			yaw = targetYaw
		else
			yaw = math.ApproachAngle(yaw, targetYaw, FrameTime() * 540)
		end
		ply._DeadRealmMoveYaw = yaw
		ply._DeadRealmLastWalk = CurTime()

		-- Push the direction out to the edge of the square grid so diagonals
		-- use the diagonal clip fully and the centre clip never mixes in.
		local rad = math.rad(yaw)
		local x, y = math.cos(rad), -math.sin(rad)
		local scale = 1 / math.max(math.abs(x), math.abs(y), 0.001)
		x, y = math.Clamp(x * scale, -1, 1), math.Clamp(y * scale, -1, 1)
		ply._DeadRealmMoveX, ply._DeadRealmMoveY = x, y

		ply:SetPoseParameter("move_x", x)
		ply:SetPoseParameter("move_y", y)
		-- Feet speed follows the real speed (slow walk 40 -> ~0.45x).
		ply:SetPlaybackRate(math.Clamp(speed / hg_deadrealm_speed_walk:GetFloat(), hg_deadrealm_minrate:GetFloat(), hg_deadrealm_maxrate:GetFloat()))
	end
--//

--\\ Custom running anim rate
	hook.Add("UpdateAnimation", "NormAnimki", function(ply, vel, maxSeqGroundSpeed)
		if not IsValid(ply) or not ply:Alive() then return end

		-- Alt-walk owns the rate and blend. Returning a value skips
		-- GM:UpdateAnimation (its speed / groundspeed rate would be 2x for these
		-- motionless clips), so run its ear/mouth parts here instead.
		if ply._DeadRealmAltWalk and isDeadRealmAltWalking(ply, vel) then
			applyAltWalkPose(ply, vel)
			if CLIENT then
				GAMEMODE:GrabEarAnimation(ply)
				GAMEMODE:MouthMoveAnimation(ply)
			end
			return true
		end

		if not ply:OnGround() then return end

		if vel:LengthSqr() >= 77000 and vel:LengthSqr() < 110000 then
			ply:SetPlaybackRate(1.2)
			return ply, vel, maxSeqGroundSpeed
		end

		if vel:LengthSqr() >= 77000 then
			ply:SetPlaybackRate(1.4)
			return ply, vel, maxSeqGroundSpeed
		end
	end)
--//

--\\ Custom running anim activity
	local runHoldTypes = {
		["normal"] = true,
		["slam"] = true,
		["grenade"] = true
	}

	hook.Add( "CalcMainActivity", "RunningAnim", function(ply, vel)
		-- Dead Realm alt-walk: force the walk blend by sequence (ACT_INVALID +
		-- sequence, like the other sequence overrides in this gamemode).
		if isDeadRealmAltWalking(ply, vel) then
			ply._DeadRealmAltWalk = true
			return ACT_INVALID, getWalkSequence(ply)
		end
		ply._DeadRealmAltWalk = nil

		local wep = IsValid(ply:GetActiveWeapon()) and ply:GetActiveWeapon()
		local isAmputated = ply:IsBerserk() and ply.organism and (ply.organism.llegamputated or ply.organism.rlegamputated)
		if (not ply:InVehicle()) and ply:IsOnGround() and vel:Length() > 250 and wep and runHoldTypes[wep:GetHoldType()] and not isAmputated then
			local isFurry = ply.PlayerClassName == "furry"
			local anim = ACT_HL2MP_RUN_FAST
			if ply:IsOnFire() then
				anim = ACT_HL2MP_RUN_PANICKED
			elseif isFurry then
				if hg.KeyDown(ply, IN_WALK) and not hg.KeyDown(ply, IN_BACK) then
					anim = ACT_HL2MP_RUN_ZOMBIE_FAST
				else
					anim = ACT_HL2MP_RUN_FAST
				end
			else
				anim = ACT_HL2MP_RUN_FAST
			end

			return anim, -1
		end

		if (not ply:InVehicle()) and ply:IsOnGround() and isAmputated then
			local anim = ACT_HL2MP_WALK_ZOMBIE_06
			if vel:Length() > 250 then
				anim = ACT_HL2MP_RUN_ZOMBIE_FAST
			end
			return anim, -1
		end
	end)
--//

--\\ Dead Realm blend re-apply
	-- The engine's own move_x/move_y (speed / groundspeed, ~0 for these clips)
	-- can be computed after UpdateAnimation. Re-apply ours right before the
	-- bones are set up for drawing.
	if CLIENT then
		hook.Add("PrePlayerDraw", "DeadRealmPoseParams", function(ply)
			if not ply._DeadRealmAltWalk or not ply._DeadRealmMoveX then return end
			ply:SetPoseParameter("move_x", ply._DeadRealmMoveX)
			ply:SetPoseParameter("move_y", ply._DeadRealmMoveY)
		end)
	end
--//

--\\ Dead Realm debug helper
	if CLIENT then
		concommand.Add("hg_deadrealm_debug", function()
			local ply = LocalPlayer()
			if not IsValid(ply) then return end
			local seq = getWalkSequence(ply)
			print("[DeadRealm] enabled=" .. tostring(hg_deadrealm_movement:GetBool())
				.. " model=" .. tostring(ply:GetModel())
				.. " walkSeq=" .. tostring(seq))
			print("[DeadRealm] altWalkKey=" .. tostring(hg.KeyDown(ply, IN_WALK))
				.. " unarmed=" .. tostring(isPlainUnarmed(ply))
				.. " altWalking=" .. tostring(isDeadRealmAltWalking(ply)))
			print(string.format("[DeadRealm] speed=%.1f currentSeq=%d (%s) rate=%.2f",
				ply:GetVelocity():Length2D(), ply:GetSequence(), tostring(ply:GetSequenceName(ply:GetSequence())),
				ply:GetPlaybackRate()))
			if seq then
				local info = ply:GetSequenceInfo(seq) or {}
				local anims = {}
				for _, animIndex in ipairs(info.anims or {}) do
					local ai = ply:GetAnimInfo(animIndex)
					anims[#anims + 1] = ai and tostring(ai.label) or tostring(animIndex)
				end
				print("[DeadRealm] walk clips: " .. table.concat(anims, " "))
			end
		end)
	end
--//
