-- Respiratory audio for surviving headshots.
-- (The female-only "asthma" wheeze on a punctured lung was removed.)

local agonalSounds = {
	"agonal/agonal.mp3",
}

for _, snd in ipairs(agonalSounds) do util.PrecacheSound(snd) end
if SERVER and resource and resource.AddSingleFile then
	resource.AddSingleFile("sound/agonal/agonal.mp3")
end

local agonalUsed = {}

-- checked 4x a second, not every tick
local nextCheck = 0
hook.Add("Think", "HG_RespiratoryAudio", function()
	local now = CurTime()
	if now < nextCheck then return end
	nextCheck = now + 0.25

	for _, ply in player.Iterator() do
		if not IsValid(ply) or not ply:Alive() then continue end
		local org = ply.organism
		if not org then continue end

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
	agonalUsed[ply] = nil
end)
