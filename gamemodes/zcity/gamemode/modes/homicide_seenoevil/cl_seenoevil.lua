local MODE = MODE

-- round title / intro / role text for the base homicide intro screen
local base = zb.modes and zb.modes.hmcd
if base then
	if base.TypeNames then base.TypeNames.seenoevil = "See No Evil" end
	if base.TypeSounds then base.TypeSounds.seenoevil = {"snd_jack_hmcd_psycho.mp3", "snd_jack_hmcd_shining.mp3"} end

	base.TypeObjectives = base.TypeObjectives or {}
	base.TypeObjectives.seenoevil = {
		traitor = {
			objective = "Everyone wears your face and your name. Nobody can speak. Kill them all.",
			name = "a Murderer",
			color1 = Color(190, 0, 0),
			color2 = Color(190, 0, 0),
		},
		gunner = {
			objective = "Everyone looks the same and nobody can speak. Watch what people do, then stop the murderer.",
			name = "the Hero",
			color1 = Color(0, 120, 190),
			color2 = Color(158, 0, 190),
		},
		innocent = {
			objective = "Everyone looks the same and nobody can speak. One of them is a murderer.",
			name = "a Bystander",
			color1 = Color(0, 120, 190),
		},
	}
end
