-- Fractured bunnyhop (Source-style) features.
--
-- A bhop is a jump made shortly after landing while still moving
-- (no crouch requirement, no exact speed-loss check; half of run speed is the floor). A successful
-- bhop:
--   * costs no stamina
--   * drives client motion blur and looping speed-scaled music (max 30%)
--   * lets fast headshots earn the "He's doing it sideways!" achievement
--   * ragdolls the player if they hit a wall/prop while faster than run speed
--     (natural ragdoll collision/fall damage only; no scripted damage)
--
-- cvars: hg_bhop_enable, hg_bhop_window, hg_bhop_minspeed,
--        hg_bhop_gain, hg_bhop_maxspeed, hg_bhop_blur, hg_bhop_sound,
--        hg_bhop_volume, hg_bhop_collision_ragdoll, hg_bhop_debug
-- test:  bhop_test (client: prints live bhop/speed state)

hg = hg or {}

local cvEnable = CreateConVar("hg_bhop_enable", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Enable bunnyhop features", 0, 1)
local cvWindow = CreateConVar("hg_bhop_window", "0.18", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Seconds after landing a jump counts as a bhop", 0.02, 0.5)
local cvMinSpeed = CreateConVar("hg_bhop_minspeed", "0.5", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Minimum horizontal speed for a bhop as a fraction of run speed", 0, 1)
local cvBlur = CreateConVar("hg_bhop_blur", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Motion blur while bhopping fast", 0, 1)
local cvSound = CreateConVar("hg_bhop_sound", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Play bhop music while bhopping fast", 0, 1)
local cvVolume = CreateConVar("hg_bhop_volume", "0.3", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Bhop music volume (hard capped at 30%)", 0, 0.3)
local cvCollide = CreateConVar("hg_bhop_collision_ragdoll", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Ragdoll a player who hits a wall or prop above run speed while bhopping", 0, 1)
local cvGain = CreateConVar("hg_bhop_gain", "35", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Horizontal speed (u/s) added on each successful bhop", 0, 200)
local cvMaxSpeed = CreateConVar("hg_bhop_maxspeed", "1.8", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Bhop speed gain cap as a multiple of run speed", 1, 5)
local cvDebug = CreateConVar("hg_bhop_debug", "0", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Print bhop detection and collision events", 0, 1)

local vecZero = Vector(0, 0, 0)
local FAST_HEADSHOT_MUL = 1.3 -- 0.3x faster than normal run speed

local function RunSpeed(ply)
	return math.max(ply.GetRunSpeed and tonumber(ply:GetRunSpeed()) or 280, 1)
end

local function DebugBhop(ply, msg)
	if not cvDebug:GetBool() then return end
	local name = IsValid(ply) and ply.Nick and ply:Nick() or "?"
	print("[bhop] " .. name .. ": " .. msg)
	if IsValid(ply) and ply.IsPlayer and ply:IsPlayer() then
		ply:ChatPrint("[bhop] " .. msg)
	end
end

local function ClearBhopState(ply)
	if not IsValid(ply) then return end
	ply.hgBhopLandAt = nil
	ply.hgBhopChain = false
	ply.hgBhopLastJump = nil
	ply.hgBhopJumps = 0
	ply.hgBhopPrevSpeed = nil
	ply.hgBhopCheckedAt = nil
	ply.hgBhopOnGround = nil
end

-- Shared/predicted: add a little horizontal speed on each correct bhop so
-- speed builds reliably even though sh_inertia overrides normal air strafing.
-- Both client prediction and the server run this hook, so they stay in sync.
hook.Add("SetupMove", "hg_bhop_speedgain", function(ply, mv, cmd)
	if not IsValid(ply) or not ply:IsPlayer() or not cvEnable:GetBool() then return end
	if not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle()
		or ply:WaterLevel() >= 2 or ply:GetMoveType() ~= MOVETYPE_WALK then
		ply.hgBhopBoostGround = nil
		ply.hgBhopBoostLandAt = nil
		return
	end

	local gain = cvGain:GetFloat()
	local onGround = ply:OnGround()
	if onGround and ply.hgBhopBoostGround == false then
		ply.hgBhopBoostLandAt = CurTime()
	end
	ply.hgBhopBoostGround = onGround

	if gain <= 0 or not onGround then return end

	local jumpHeld = mv:KeyDown(IN_JUMP) or ply:KeyDown(IN_JUMP)
	if not jumpHeld then return end

	local now = CurTime()
	local landAt = ply.hgBhopBoostLandAt
	if not landAt or (now - landAt) < 0 or (now - landAt) > cvWindow:GetFloat() then return end

	local vel = mv:GetVelocity()
	local flat = Vector(vel.x or 0, vel.y or 0, 0)
	local speed = flat:Length()
	local run = RunSpeed(ply)
	if speed < run * cvMinSpeed:GetFloat() then return end
	ply.hgBhopBoostLandAt = nil

	local dir = flat
	if speed > 0.01 then
		dir:Normalize()
	else
		dir = Vector(ply:GetAimVector().x, ply:GetAimVector().y, 0)
		if dir:LengthSqr() > 0.01 then dir:Normalize() else dir = Vector(1, 0, 0) end
	end

	local cap = run * math.max(cvMaxSpeed:GetFloat(), 1)
	local newSpeed = math.min(speed + gain, cap)
	if newSpeed <= speed then return end
	local add = newSpeed - speed
	vel.x = vel.x + dir.x * add
	vel.y = vel.y + dir.y * add
	mv:SetVelocity(vel)
end)

for _, event in ipairs({ "PlayerSpawn", "PlayerDeath", "PlayerDisconnected" }) do
	hook.Add(event, "hg_bhop_boost_clear", function(ply)
		if not IsValid(ply) then return end
		ply.hgBhopBoostGround = nil
		ply.hgBhopBoostLandAt = nil
	end)
end

if SERVER then
	-- Called from sv_stamina.lua on every FinishMove. Returns the multiplier
	-- for this jump's stamina cost (0.5 on a bhop, 1 otherwise). Cached per tick
	-- because FinishMove can be observed by multiple hooks.
	function hg.BhopDetect(ply, move)
		if not IsValid(ply) or not ply:IsPlayer() or not cvEnable:GetBool() then return 1 end
		local now = CurTime()
		if ply.hgBhopCheckedAt == now then return ply.hgBhopCostMul or 1 end
		ply.hgBhopCheckedAt = now
		ply.hgBhopCostMul = 1

		if not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle()
			or ply:WaterLevel() >= 2 or ply:GetMoveType() ~= MOVETYPE_WALK then
			ClearBhopState(ply)
			return 1
		end

		local jumped = move and move.GetFinalJumpVelocity and move:GetFinalJumpVelocity() ~= vecZero
		local run = RunSpeed(ply)
		local speed = ply:GetVelocity():Length2D()

		local onGround = ply:OnGround()
		if onGround and ply.hgBhopOnGround == false then
			ply.hgBhopLandAt = now
		end
		ply.hgBhopOnGround = onGround

		if jumped then
			local landAt = ply.hgBhopLandAt
			local bhop = landAt ~= nil
				and (now - landAt) >= 0 and (now - landAt) <= cvWindow:GetFloat()
				and speed >= run * cvMinSpeed:GetFloat()

			if bhop then
				ply.hgBhopLandAt = nil
				ply.hgBhopChain = true
				ply.hgBhopLastJump = now
				ply.hgBhopJumps = (ply.hgBhopJumps or 0) + 1
				ply.hgBhopSeq = (ply.hgBhopSeq or 0) + 1
				ply:SetNWInt("hgBhopSeq", ply.hgBhopSeq)
				ply:SetNWFloat("hgBhopSpeed", speed)
				ply.hgBhopCostMul = 0
				DebugBhop(ply, string.format("bhop #%d at %.0f u/s (run %.0f)", ply.hgBhopJumps, speed, run))
			else
				ply.hgBhopChain = false
			end
		elseif ply:OnGround() and ply.hgBhopChain and ply.hgBhopLandAt
			and (now - ply.hgBhopLandAt) > cvWindow:GetFloat() then
			ply.hgBhopChain = false
		end

		return ply.hgBhopCostMul
	end

	hook.Add("OnPlayerHitGround", "hg_bhop_land", function(ply, inWater, onFloater, fallSpeed)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if inWater or onFloater then return end
		if ply.hgBhopOnGround == true then return end
		ply.hgBhopOnGround = true
		ply.hgBhopLandAt = CurTime()
	end)

	for _, event in ipairs({ "PlayerDeath", "PlayerSpawn", "PlayerDisconnected" }) do
		hook.Add(event, "hg_bhop_clear", function(ply)
			ClearBhopState(ply)
		end)
	end

	-- Fast bhop headshot -> "He's doing it sideways!" (registered in
	-- achievements/sv_achievements_more.lua).
	hook.Add("HomigradDamage", "hg_bhop_sideways", function(ply, dmgInfo, hitgroup)
		if hitgroup ~= HITGROUP_HEAD or not dmgInfo then return end

		local victim = ply
		if IsValid(victim) and not victim:IsPlayer() then
			victim = hg.RagdollOwner and hg.RagdollOwner(victim) or victim
		end

		local attacker = dmgInfo:GetAttacker()
		if IsValid(attacker) and not attacker:IsPlayer() then
			attacker = hg.RagdollOwner and hg.RagdollOwner(attacker) or attacker
		end
		if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim then return end
		if not attacker.hgBhopChain then return end

		local run = RunSpeed(attacker)
		local speed = attacker:GetVelocity():Length2D()
		if speed < run * FAST_HEADSHOT_MUL then return end
		if not (hg.achievements and hg.achievements.SetPlayerAchievement) then return end

		hg.achievements.SetPlayerAchievement(attacker, "sideways", 1)
		DebugBhop(attacker, string.format("fast bhop headshot at %.0f u/s (run %.0f)", speed, run))
	end)

	-- Fast bhop into a wall/prop: let the real fake-ragdoll/physics damage
	-- systems handle the collision; no damage is hardcoded here.
	hook.Add("Think", "hg_bhop_collision", function()
		if not cvEnable:GetBool() then return end

		for _, ply in ipairs(player.GetAll()) do
			if IsValid(ply) and ply:IsPlayer() then
				if not ply:Alive() or IsValid(ply.FakeRagdoll) then
					ply.hgBhopPrevSpeed = nil
				else
					local vel = ply:GetVelocity()
					local speed = vel:Length2D()
					local run = RunSpeed(ply)
					local prevSpeed = ply.hgBhopPrevSpeed or speed
					ply.hgBhopPrevSpeed = speed

					if cvCollide:GetBool() and ply.hgBhopChain and speed > run
						and ply:GetMoveType() == MOVETYPE_WALK and not ply:InVehicle()
						and ply:WaterLevel() < 2 then
						local hit = false

						if not ply:OnGround() then
							-- sudden horizontal speed loss in one tick = something stopped us
							if prevSpeed > run and speed < prevSpeed * 0.72 then
								hit = true
							end

							if not hit then
								local dir = Vector(vel.x, vel.y, 0)
								if dir:LengthSqr() > 1 then
									dir:Normalize()
									local dist = math.Clamp(speed * FrameTime() * 2 + 14, 14, 64)
									local start = ply:GetPos() + Vector(0, 0, 4)
									local tr = util.TraceHull({
										start = start,
										endpos = start + dir * dist,
										filter = { ply },
										mask = MASK_PLAYERSOLID,
										mins = Vector(-12, -12, 0),
										maxs = Vector(12, 12, 52),
									})
									if tr.Hit and tr.HitNormal:Dot(dir) < -0.25 then
										hit = true
									end
								end
							end
						end

						if hit then
							ply.hgBhopChain = false
							ply.hgBhopPrevSpeed = nil
							if hg.BhopCollision then hg.BhopCollision(ply, speed, run) end
							DebugBhop(ply, string.format("fast bhop collision at %.0f u/s -> ragdoll", speed))
							if hg.Fake then hg.Fake(ply) end
						end
					end
				end
			end
		end
	end)
end

if CLIENT then
	local BHOP_ACTIVE_TIME = 1.0
	local lastPlayer
	local lastSeq = 0
	local bhopUntil = 0

	local chan
	local chanLoading = false
	local chanFailed = false
	local chanPlaying = false
	local curVolume = 0
	local bhopAudioPos = 0
	local lastRoundState
	local lastRoundStart

	-- True during the short window after a successful bhop (and while chaining).
	-- Other client effects (e.g. cl_eyes wind squint) use this to stay off.
	function hg.BhopActive(ply)
		if RealTime() >= bhopUntil then return false end
		return not IsValid(ply) or ply == LocalPlayer()
	end

	local function LocalState()
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) then return nil, 0, 1 end
		local run = RunSpeed(ply)
		local ratio = ply:GetVelocity():Length2D() / run
		return ply, ratio, run
	end

	-- Bhop blur: Simple Custom Shaders (betterblur) radial blur, centered on
	-- screen, only while bhopping fast. Assets live in addons/betterblur.
	local blurMat, blurReady
	local BLUR_MAX_WIDTH = 0.12 -- merc radial blur strength; default slider 0.1

	local function GetBhopBlur()
		if blurMat then return blurMat end
		if not file.Exists("materials/effects/shaders/merc_radialblur.vmt", "GAME") then return nil end
		blurMat = Material("effects/shaders/merc_radialblur")
		blurReady = blurMat ~= nil
		return blurMat
	end

	hook.Add("RenderScreenspaceEffects", "hg_bhop_blur", function()
		if not cvEnable:GetBool() or not cvBlur:GetBool() then return end
		if RealTime() >= bhopUntil then return end
		local ply, ratio = LocalState()
		if not IsValid(ply) then return end
		local k = math.Clamp((ratio - 0.7) / 0.8, 0, 1)
		if k <= 0.01 then return end
		local mat = GetBhopBlur()
		if not mat then return end

		render.UpdateScreenEffectTexture()
		mat:SetFloat("$c0_x", 0.5)
		mat:SetFloat("$c0_y", 0.5)
		mat:SetFloat("$c0_z", BLUR_MAX_WIDTH * k)
		render.SetMaterial(mat)
		render.DrawScreenQuad()
	end)

	hook.Add("Think", "hg_bhop_client_think", function()
		-- a new round resets the bhop track to the beginning
		if zb then
			local roundState, roundStart = zb.ROUND_STATE, zb.ROUND_START
			local newRound = (roundState == 1 and lastRoundState ~= 1 and lastRoundState ~= nil)
				or (roundStart and lastRoundStart and roundStart ~= lastRoundStart)
			if newRound then
				bhopAudioPos = 0
				if IsValid(chan) then chan:SetTime(0) end
			end
			lastRoundState, lastRoundStart = roundState, roundStart
		end

		local ply = LocalPlayer()
		if IsValid(ply) then
			if ply ~= lastPlayer then
				lastPlayer = ply
				lastSeq = ply:GetNWInt("hgBhopSeq", 0)
				bhopUntil = 0
			end
			local seq = ply:GetNWInt("hgBhopSeq", 0)
			if seq ~= lastSeq then
				lastSeq = seq
				bhopUntil = RealTime() + BHOP_ACTIVE_TIME
			end
		end

		local lp, ratio = LocalState()
		local active = IsValid(lp) and RealTime() < bhopUntil
		local targetVol = 0
		if active and cvEnable:GetBool() and cvSound:GetBool() then
			targetVol = math.min(math.Clamp((ratio - 0.7) / 0.8, 0, 1) * math.Clamp(cvVolume:GetFloat(), 0, 0.3), 0.3)
		end

		curVolume = LerpFT(0.12, curVolume, targetVol)
		curVolume = math.min(curVolume, 0.3) -- hard cap: never above 30%
		if curVolume < 0.002 then curVolume = 0 end

		if curVolume > 0 then
			if not IsValid(chan) then
				chan = nil
				if not chanLoading and not chanFailed then
					chanLoading = true
					sound.PlayFile("sound/fractured/bhop.mp3", "noplay noblock", function(ch, errID, errStr)
						chanLoading = false
						if not IsValid(ch) then
							chanFailed = true
							print("[bhop] could not load sound/fractured/bhop.mp3: " .. tostring(errStr or errID))
							return
						end
						ch:SetVolume(0)
						ch:EnableLooping(false) -- pause/resume position is tracked here; restart once the track is over
						chan = ch
					end)
				end
			else
				local vol = math.min(curVolume, 0.3)
				chan:SetVolume(vol)
				if not chanPlaying then
					local len = chan:GetLength() or 0
					local pos = bhopAudioPos or 0
					if pos < 0 or (len > 0 and pos >= len - 0.05) then pos = 0 end
					chan:SetTime(pos)
					chan:Play()
					chanPlaying = true
				elseif chan.GetState and chan:GetState() == GMOD_CHANNEL_STOPPED then
					-- the mp3 finished while bhopping: start it over
					bhopAudioPos = 0
					chan:SetTime(0)
					chan:Play()
				end
			end
		elseif IsValid(chan) then
			if chanPlaying then
				local state = chan.GetState and chan:GetState() or nil
				if state == GMOD_CHANNEL_STOPPED then
					bhopAudioPos = 0 -- music is over: next bhop restarts it from the top
				else
					local t = chan:GetTime()
					local len = chan:GetLength() or 0
					if t and len > 0 and t >= len - 0.05 then
						bhopAudioPos = 0
					elseif t and t > 0 then
						bhopAudioPos = t
					end
				end
				chan:Pause()
				chanPlaying = false
			end
		elseif not IsValid(chan) then
			chanPlaying = false
		end
	end)

	concommand.Add("bhop_test", function()
		local ply, ratio, run = LocalState()
		if not IsValid(ply) then
			print("[bhop] no local alive player")
			return
		end
		local speed = ply:GetVelocity():Length2D()
		local active = RealTime() < bhopUntil
		local blur = math.Clamp((ratio - 0.7) / 0.8, 0, 1) * math.Clamp(cvBlur:GetFloat(), 0, 1)
		local vol = math.min(math.Clamp((ratio - 0.7) / 0.8, 0, 1) * math.Clamp(cvVolume:GetFloat(), 0, 0.3), 0.3)
		print(string.format("[bhop] speed %.0f / run %.0f (%.2fx) | active=%s | blur=%.2f | blurmat=%s | vol=%.2f | seq=%d | gain=%.0f/s cap=%.1fx | window=%.2fs",
			speed, run, ratio, tostring(active), blur, tostring(blurReady), vol, lastSeq, cvGain:GetFloat(), cvMaxSpeed:GetFloat(), cvWindow:GetFloat()))
	end)
end
