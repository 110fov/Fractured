-- Female falling scream.
-- Plays while a female character is actually falling, at a controlled volume,
-- and stops the moment she lands, dies, or goes unconscious. The high-fall
-- ragdoll path is handled too: the sound follows the fake body down and stops
-- when the body hits the floor.

local SOUND = "female_falling.mp3"
local FALL_SPEED = -250
local MIN_AIR_TIME = 0.25
local CHECK_RATE = 0.1
local REPLAY_TIME = 1.8

if SERVER then
	resource.AddFile("sound/" .. SOUND)
	util.PrecacheSound(SOUND)
end

local cvEnabled = CreateConVar("hg_female_fall_sound", "1", FCVAR_ARCHIVE, "Play the female falling scream", 0, 1)
local cvVolume = CreateConVar("hg_female_fall_volume", "0.35", FCVAR_ARCHIVE, "Female falling scream volume", 0.1, 1)

local function IsFemale(ply)
	if not IsValid(ply) then return false end
	if ThatPlyIsFemale then
		local ok, res = pcall(ThatPlyIsFemale, ply)
		if ok and res == true then return true end
	end
	return string.find(string.lower(ply:GetModel() or ""), "female", 1, true) ~= nil
end

local function IsUnconscious(ply)
	local org = ply.organism
	if not org then return false end
	return org.otrub == true
		or org.incapacitated == true
		or org.canmove == false
		or org.alive == false
end

local function Stop(ply)
	if not IsValid(ply) then return end
	if ply.hgFemaleFallActive then
		ply:StopSound(SOUND)
		ply.hgFemaleFallActive = nil
	end
	ply.hgFemaleFallAir = nil
	ply.hgFemaleFallNext = nil
end

local function Play(ply, volume)
	ply:EmitSound(SOUND, 65, math.random(96, 104), math.min(volume, 0.4), CHAN_AUTO)
end

local function BodyGrounded(ply)
	-- While faked the player entity is parked at the ragdoll's head; its own
	-- IsOnGround is not a reliable indicator of the body hitting the floor.
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then return ply:IsOnGround() end

	if rag.IsOnGround and rag:IsOnGround() then return true end

	local phys = rag:GetPhysicsObject()
	if not IsValid(phys) then return false end
	local tr = util.TraceLine({
		start = phys:GetPos(),
		endpos = phys:GetPos() - Vector(0, 0, 12),
		filter = { rag, ply },
		mask = MASK_SOLID,
	})
	return tr.Hit
end

local function BodyVelocity(ply)
	if IsValid(ply.FakeRagdoll) then
		local phys = ply.FakeRagdoll:GetPhysicsObject()
		if IsValid(phys) then return phys:GetVelocity() end
	end
	return ply:GetVelocity()
end

timer.Create("HG_FemaleFallSound", CHECK_RATE, 0, function()
	if not cvEnabled:GetBool() then
		for _, ply in ipairs(player.GetAll()) do Stop(ply) end
		return
	end

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) then continue end

		if not ply:Alive()
			or IsUnconscious(ply)
			or ply:InVehicle()
			or ply:GetMoveType() == MOVETYPE_NOCLIP
			or ply:WaterLevel() >= 2
			or BodyGrounded(ply) then
			Stop(ply)
			continue
		end

		-- A getup physically lifts/drags the body. That is not a fall and must
		-- not trigger the scream.
		local rag = ply.FakeRagdoll
		if IsValid(rag) and (IsValid(rag.AnimModule) or IsValid(ply.GetupAnim)
			or (ply.GetNWFloat and ply:GetNWFloat("InGetup", 0) > CurTime())) then
			Stop(ply)
			continue
		end

		local vel = BodyVelocity(ply)
		if not isvector(vel) or vel.z > FALL_SPEED then
			ply.hgFemaleFallAir = nil
			Stop(ply)
			continue
		end

		ply.hgFemaleFallAir = ply.hgFemaleFallAir or CurTime()
		if CurTime() - ply.hgFemaleFallAir < MIN_AIR_TIME then continue end
		if not IsFemale(ply) then continue end

		local now = CurTime()
		if not ply.hgFemaleFallActive then
			ply.hgFemaleFallActive = true
			ply.hgFemaleFallNext = now + REPLAY_TIME
			Play(ply, cvVolume:GetFloat())
		elseif now >= (ply.hgFemaleFallNext or 0) then
			ply.hgFemaleFallNext = now + REPLAY_TIME
			Play(ply, cvVolume:GetFloat())
		end
	end
end)

hook.Add("PlayerDeath", "HG_FemaleFallSoundStop", function(ply)
	Stop(ply)
end)

hook.Add("PlayerSpawn", "HG_FemaleFallSoundReset", function(ply)
	Stop(ply)
end)

hook.Add("OnPlayerHitGround", "HG_FemaleFallSoundGround", function(ply)
	-- A faked body can trigger this on the player's parked head hull while the
	-- ragdoll is still in the air; let the ragdoll ground trace stop it.
	if IsValid(ply.FakeRagdoll) then return end
	Stop(ply)
end)

concommand.Add("female_fall_test", function(ply)
	if not IsValid(ply) then return end
	Play(ply, 0.8)
	ply:ChatPrint("[fall] female fall sound test")
end)

print("[fall] female falling sound v2 loaded")
