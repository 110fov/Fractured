-- Respiratory audio for irreversible lung injury and surviving headshots.

local asthmaSound = "asthma/wheeze_cut3s.mp3"
local agonalSounds = {
	"agonal/agonal.mp3",
}

for _, snd in ipairs(agonalSounds) do util.PrecacheSound(snd) end
util.PrecacheSound(asthmaSound)
if SERVER and resource and resource.AddSingleFile then
	resource.AddSingleFile("sound/agonal/agonal.mp3")
	resource.AddSingleFile("sound/asthma/wheeze_cut3s.mp3")
end

local nextAsthma = {}
local agonalUsed = {}

hook.Add("Think", "HG_RespiratoryAudio", function()
	local now = CurTime()
	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:Alive() then continue end
		local org = ply.organism
		if not org then continue end

		-- Asthma wheeze: only female characters, only after a lung is
		-- permanently damaged, and only once oxygen is low enough that they
		-- are beginning to pass out.
		if ThatPlyIsFemale(ply) and not org.otrub then
			local lungDamage = math.max(tonumber(org.lungsL and org.lungsL[1]) or 0,
				tonumber(org.lungsR and org.lungsR[1]) or 0)
			local passingOut = (org.o2 and org.o2[1] and org.o2[1] < 18)
				or org.incapacitated or (org.consciousness or 1) < 0.55
			if lungDamage >= 0.6 and passingOut and (nextAsthma[ply] or 0) < now then
				nextAsthma[ply] = now + 18
				ply:EmitSound(asthmaSound, 62, math.random(96, 104), 0.85, CHAN_VOICE)
			end
		end

		-- Agonal breathing: a 30% one-time roll when someone survives a
		-- serious head hit and is down on the floor.
		if not agonalUsed[ply] and IsValid(ply.FakeRagdoll)
			and not org.headArteryPopped
			and (org.skull or 0) >= 0.6 and org.alive
			and ((org.consciousness or 1) < 0.5 or org.otrub or org.incapacitated) then
			agonalUsed[ply] = true
			if math.random() <= 0.30 then
				local snd = agonalSounds[math.random(#agonalSounds)]
				ply.FakeRagdoll:EmitSound(snd, 60, math.random(94, 102), 0.8, CHAN_VOICE)
			end
		end
	end
end)

hook.Add("PlayerSpawn", "HG_RespiratoryAudioReset", function(ply)
	nextAsthma[ply] = nil
	agonalUsed[ply] = nil
end)
