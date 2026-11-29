-- Random cut-open sound for any artery. Played once when the arterial wound is
-- created, not on every blood tick.
hg = hg or {}
hg.ArteryCutSounds = hg.ArteryCutSounds or {
	"armartery/cut1.mp3",
	"armartery/cut2.mp3",
	"armartery/cut3.mp3",
}

if CLIENT then
	for _, snd in ipairs(hg.ArteryCutSounds) do
		util.PrecacheSound(snd)
	end
end

if SERVER then
	for _, snd in ipairs(hg.ArteryCutSounds) do
		util.PrecacheSound(snd)
		-- Dedicated-server clients need the files in their download list too.
		if resource and resource.AddFile then resource.AddFile("sound/" .. snd) end
	end

	function hg.PlayArteryCutSound(ent, pos)
		if #hg.ArteryCutSounds == 0 then return end

		if not isvector(pos) then
			local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ent) or ent
			if IsValid(body) then
				pos = body:GetPos()
			elseif IsValid(ent) then
				pos = ent:GetPos()
			else
				pos = vector_origin
			end
		end

		local snd = hg.ArteryCutSounds[math.random(#hg.ArteryCutSounds)]
		local pitch = math.random(95, 105)

		-- EmitSound broadcasts from the world position on the server. sound.Play
		-- silently did nothing in some dedicated/listen-server cases.
		EmitSound(snd, pos, 0, CHAN_AUTO, 1, 80, 0, pitch)
	end
end
