-- Pain voice cleanup + faceposing trigger.
--
-- PM pain/grunt samples are one-shots but can outlive the state that caused
-- them (the player goes unconscious or dies while the clip is still playing).
-- Stop them immediately on those transitions, reject new pain sounds from a
-- downed/dead body, and network a short "pain face" window so the client can
-- move the jaw instead of showing a deadpan model.

hg = hg or {}

local function IsPainSound(name)
	if not name then return false end
	local s = string.lower(tostring(name))
	return s:find("pain", 1, true)
		or s:find("mygut", 1, true)
		or s:find("myarm", 1, true)
		or s:find("myleg", 1, true)
		or s:find("hurt", 1, true)
end

local function PainOwner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if hg.RagdollOwner then
		local owner = hg.RagdollOwner(ent)
		if IsValid(owner) and owner:IsPlayer() then return owner end
	end
end

hook.Add("EntityEmitSound", "HG_PainVoice", function(data)
	local ent = data.Entity
	if not IsValid(ent) or not IsPainSound(data.SoundName) then return end

	local ply = PainOwner(ent)
	if not IsValid(ply) then return end

	local org = ply.organism
	if not ply:Alive() or (org and (org.otrub or org.incapacitated or org.alive == false)) then
		-- Do not let a dead/unconscious body start another pain line.
		return false
	end

	local duration = 0.8
	if SoundDuration then
		local d = SoundDuration(data.SoundName)
		if d and d > 0.05 then duration = math.Clamp(d, 0.25, 3.5) end
	end

	local amount = 0.7
	if org then
		amount = math.Clamp(0.45 + (org.pain or 0) / 180, 0.45, 1)
	end

	ply:SetNWFloat("HG_PainFaceUntil", CurTime() + duration)
	ply:SetNWFloat("HG_PainFaceAmount", amount)
end)

local function StopPain(ply)
	if not IsValid(ply) then return end

	-- Stop the current voice/pain channel and make sure no stale face remains.
	pcall(function() ply:StopSounds() end)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) and ply.GetNWEntity then rag = ply:GetNWEntity("FakeRagdoll") end
	if IsValid(rag) then pcall(function() rag:StopSounds() end) end
	ply:SetNWFloat("HG_PainFaceUntil", 0)
	ply:SetNWFloat("HG_PainFaceAmount", 0)
end

hook.Add("PlayerDeath", "HG_PainVoiceStop", function(ply)
	StopPain(ply)
end)

hook.Add("HG_OnOtrub", "HG_PainVoiceStop", function(ply)
	StopPain(ply)
end)

hook.Add("HG_SeizureStart", "HG_PainVoiceStop", function(ply)
	StopPain(ply)
end)

hook.Add("PlayerSpawn", "HG_PainVoiceStop", function(ply)
	if IsValid(ply) then
		ply.hgInjuryThoughtNext = 0
		ply:SetNWFloat("HG_PainFaceUntil", 0)
		ply:SetNWFloat("HG_PainFaceAmount", 0)
	end
end)
