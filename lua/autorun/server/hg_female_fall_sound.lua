-- Falling screams (Fractured rewrite of the female-only falling scream).
--
-- Why the old one cut off:
--   * one tick (0.1 s) of the body not falling fast enough stopped it dead, and
--     a tumbling ragdoll's speed dips constantly
--   * it restarted female_falling.mp3 (3.16 s) every 1.8 s on CHAN_AUTO, so the
--     voice limiter (hg_voice_cutoff.lua) blocked some restarts and let others
--     overlap the line still playing
--   * landing hard-stopped it mid-word
--   * men never screamed at all
--
-- Now: one line at a time on a sound patch. The next line starts only after
-- the current one has finished (never stacked, never repeating the same line
-- back to back). It keeps going through short speed dips and only stops when
-- the body lands (quick fade), has stopped falling for 0.4 s (soft fade), or
-- the player dies / passes out / has their throat cut (instant). While
-- screaming, other pain sounds wait (hgVoiceBusy), and the landing pain sound
-- gets through right away.
--
-- cvars: hg_fall_scream 0/1, hg_fall_scream_volume 0.1-1 (default 0.6)
-- test:  fall_scream_test [female|male]

local FALL_SPEED = -250
local MIN_AIR_TIME = 0.25
local CHECK_RATE = 0.1
local GRACE = 0.4      -- seconds of not falling before it gives up
local GAP = 0.12       -- breath between lines

-- screams only, nobody shouts words on the way down
-- duration in seconds (SoundDuration is wrong for mp3s)
local LINES = {
	female = {
		{ "female_falling.mp3", 3.16 },
		{ "zcitysnd/female/burn/death_burn9.mp3", 4.4 },
		{ "zcitysnd/female/burn/death_burn10.mp3", 4.4 },
	},
	male = {
		{ "zcitysnd/male/burn/death_burn5.mp3", 5.4 },
		{ "zcitysnd/male/burn/death_burn7.mp3", 5.4 },
		{ "zcitysnd/male/burn/death_burn8.mp3", 5.4 },
	},
}

resource.AddFile("sound/female_falling.mp3")
for _, set in pairs(LINES) do
	for _, l in ipairs(set) do
		util.PrecacheSound(l[1])
		if not l[2] then l[2] = SoundDuration(l[1]) end
		if not l[2] or l[2] <= 0 then l[2] = 2 end
	end
end

local cvEnabled = CreateConVar("hg_fall_scream", "1", FCVAR_ARCHIVE, "Players scream while falling", 0, 1)
local cvVolume = CreateConVar("hg_fall_scream_volume", "0.6", FCVAR_ARCHIVE, "Falling scream volume", 0.1, 1)

local function IsFemale(ply)
	if ThatPlyIsFemale then
		local ok, res = pcall(ThatPlyIsFemale, ply)
		if ok and res ~= nil then return res == true end
	end
	return string.find(string.lower(ply:GetModel() or ""), "female", 1, true) ~= nil
end

local function Silenced(ply)
	if not ply:Alive() then return true end
	local org = ply.organism
	if org and (org.otrub or org.incapacitated or org.canmove == false or org.alive == false
		or org.hgNeckSlashActive) then return true end
	return ply.ZC_Neck or ply:GetNWBool("ZC_NeckActive", false)
end

local function BodyGrounded(ply)
	-- while faked the player entity is parked at the ragdoll's head, so its own
	-- IsOnGround says nothing about the body
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then return ply:IsOnGround() end
	local phys = rag:GetPhysicsObject()
	if not IsValid(phys) then return false end
	local pos = phys:GetPos()
	return util.TraceLine({ start = pos, endpos = pos - Vector(0, 0, 14), filter = { rag, ply }, mask = MASK_SOLID }).Hit
end

local function BodyVelocity(ply)
	local rag = ply.FakeRagdoll
	if IsValid(rag) then
		local phys = rag:GetPhysicsObject()
		if IsValid(phys) then return phys:GetVelocity() end
	end
	return ply:GetVelocity()
end

local function GettingUp(ply)
	local rag = ply.FakeRagdoll
	return IsValid(rag) and (IsValid(rag.AnimModule) or IsValid(ply.GetupAnim)
		or ply:GetNWFloat("InGetup", 0) > CurTime())
end

local function Stop(ply, fade)
	local p = ply.hgFallScream
	if p then
		if fade and fade > 0 and p:IsPlaying() then p:FadeOut(fade) else p:Stop() end
		ply.hgFallScream = nil
		-- let the landing pain sound through right away
		if (ply.hgVoiceBusy or 0) > CurTime() and ply.hgFallScreamBusy then ply.hgVoiceBusy = CurTime() end
	end
	ply.hgFallScreamBusy = nil
	ply.hgFallScreamEnd = nil
end

local function Reset(ply)
	Stop(ply)
	ply.hgFallAir = nil
	ply.hgFallCalm = nil
end

local function NextLine(ply, female)
	local set = female and LINES.female or LINES.male
	local i = math.random(#set)
	if #set > 1 and i == ply.hgFallScreamLast then i = i % #set + 1 end
	ply.hgFallScreamLast = i
	return set[i]
end

local function StartLine(ply)
	local line = NextLine(ply, IsFemale(ply))
	local pitch = math.random(96, 104)
	local p = CreateSound(ply, line[1])
	p:SetSoundLevel(75)
	p:PlayEx(cvVolume:GetFloat(), pitch)
	ply.hgFallScream = p
	ply.hgFallScreamEnd = CurTime() + line[2] * 100 / pitch
end

timer.Create("HG_FemaleFallSound", CHECK_RATE, 0, function()
	local on = cvEnabled:GetBool()
	local now = CurTime()

	for _, ply in player.Iterator() do
		if not on or Silenced(ply) or (hg.IsBurnScreaming and hg.IsBurnScreaming(ply)) then
			if ply.hgFallScream or ply.hgFallAir then Reset(ply) end
			continue
		end

		if ply:InVehicle() or (ply:GetMoveType() == MOVETYPE_NOCLIP and not IsValid(ply.FakeRagdoll)) or ply:WaterLevel() >= 2 or GettingUp(ply) then
			if ply.hgFallScream or ply.hgFallAir then
				Stop(ply, 0.3)
				ply.hgFallAir, ply.hgFallCalm = nil, nil
			end
			continue
		end

		if BodyGrounded(ply) then
			-- landed: a quick fade instead of cutting off mid-word
			if ply.hgFallScream then Stop(ply, 0.12) end
			ply.hgFallAir, ply.hgFallCalm = nil, nil
			continue
		end

		local vel = BodyVelocity(ply)
		-- (off a ledge they know it before they are fast: homigrad/fake/sv_fall_anim.lua)
		local over = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll.hgFalling
		local falling = over or isvector(vel) and vel.z <= FALL_SPEED

		if not falling then
			if ply.hgFallScream then
				-- tumbling slows the body for a moment: keep screaming through it
				ply.hgFallCalm = ply.hgFallCalm or now
				if now - ply.hgFallCalm >= GRACE then
					Stop(ply, 0.4)
					ply.hgFallAir, ply.hgFallCalm = nil, nil
				end
			else
				ply.hgFallAir = nil
			end
			continue
		end
		ply.hgFallCalm = nil

		ply.hgFallAir = ply.hgFallAir or now
		if now - ply.hgFallAir < (over and 0.05 or MIN_AIR_TIME) then continue end

		-- one line at a time: the next only after this one has finished
		if not ply.hgFallScream or now >= (ply.hgFallScreamEnd or 0) + GAP then
			if ply.hgFallScream then ply.hgFallScream:Stop() end
			-- drop our own hold first, in case the voice limiter sees this sound
			if ply.hgFallScreamBusy then ply.hgVoiceBusy = now end
			StartLine(ply)
		end

		-- hold other pain sounds back while screaming
		ply.hgVoiceBusy = math.max(ply.hgVoiceBusy or 0, now + CHECK_RATE * 3)
		ply.hgFallScreamBusy = true
	end
end)

hook.Add("PlayerDeath", "HG_FemaleFallSoundStop", Reset)
hook.Add("HG_OnOtrub", "HG_FallScreamStop", Reset)
hook.Add("PlayerSpawn", "HG_FemaleFallSoundReset", Reset)
hook.Add("PlayerDisconnected", "HG_FallScreamStop", Reset)

hook.Add("OnPlayerHitGround", "HG_FemaleFallSoundGround", function(ply)
	-- a faked body's parked player hull can "land" while the ragdoll is still
	-- falling; the ragdoll ground trace handles that case
	if IsValid(ply.FakeRagdoll) then return end
	if ply.hgFallScream then Stop(ply, 0.12) end
	ply.hgFallAir, ply.hgFallCalm = nil, nil
end)

concommand.Add("fall_scream_test", function(ply, _, args)
	if not IsValid(ply) then return end
	if not game.SinglePlayer() and not ply:IsAdmin() then return end
	Stop(ply)
	local line = NextLine(ply, (args[1] == "female") or (args[1] ~= "male" and IsFemale(ply)))
	local p = CreateSound(ply, line[1])
	p:SetSoundLevel(75)
	p:PlayEx(cvVolume:GetFloat(), 100)
	ply.hgFallScream = p
	ply.hgFallScreamEnd = CurTime() + line[2]
	ply:ChatPrint("[fall] " .. line[1])
end)
