-- Resources for the recently ported systems. The models/sounds live in the
-- companion "meleecity fractured content" addon; multiplayer clients still
-- need these files sent explicitly.
local files = {
	"models/fuzyaker/manhunt/kills_anim.mdl",
	"models/fuzyaker/manhunt/kills_anim.vvd",
	"models/fuzyaker/manhunt/kills_anim.dx80.vtx",
	"models/fuzyaker/manhunt/kills_anim.dx90.vtx",
	"models/surrender_anim/f_surrender.mdl",
	"models/surrender_anim/m_surrender.mdl",
	"sound/homigrad/fakekick/fakekick1.mp3",
	"sound/homigrad/fakekick/fakekick2.mp3",
	-- "v golovu" headshot achievement sound and crit sprite.
	"sound/gollavo.wav",
	"materials/effects/crit.vmt",
	"materials/effects/crit.vtf",
	-- Bryant Moreland (Cupcake Connoisseur) body and voice.
	"models/edp/edp_pm.mdl",
	"models/edp/edp_pm.vvd",
	"models/edp/edp_pm.phy",
	"models/edp/edp_pm.dx90.vtx",
	"sound/voicelines/edp1.mp3",
	"sound/voicelines/edp2.mp3",
	"sound/voicelines/edp3.mp3",
	"sound/voicelines/edp4.mp3",
	"sound/voicelines/edp5.mp3",
}

for _, path in ipairs(files) do
	if file.Exists(path, "GAME") then
		resource.AddFile(path)
	end
end

-- Manhunt cloth footsteps / movement cues.
for _, path in ipairs(file.Find("sound/fzk/*.wav", "GAME") or {}) do
	resource.AddFile("sound/fzk/" .. path)
end

-- Overstimulated hallucinations and radio/whisper cues.
for _, path in ipairs(file.Find("sound/hallucination/*", "GAME") or {}) do
	resource.AddFile("sound/hallucination/" .. path)
end
