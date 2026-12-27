local MODE = MODE

-- round title / intro / role text for the base homicide intro screen
local base = zb.modes and zb.modes.hmcd
if base then
	if base.TypeNames then base.TypeNames.undercover = "Undercover Cop" end
	if base.TypeSounds then base.TypeSounds.undercover = {"snd_jack_hmcd_psycho.mp3", "snd_jack_hmcd_shining.mp3"} end

	-- the round start screen only draws its text for round types listed here
	base.TypeObjectives = base.TypeObjectives or {}
	base.TypeObjectives.undercover = {
		traitor = {
			objective = "You're an undercover cop gone bad. A suppressed P22, a spare magazine, a shitty IED, a big bandage and a tetrodotoxin syringe. Kill everyone here.",
			name = "an Undercover Cop",
			color1 = Color(190, 0, 0),
			color2 = Color(190, 0, 0),
		},
		gunner = {
			objective = "You are the Peacekeeper. A revolver with two spare cylinders and a pair of handcuffs. Find the undercover cops and stop them.",
			name = "the Peacekeeper",
			color1 = Color(0, 120, 190),
			color2 = Color(158, 0, 190),
		},
		innocent = {
			objective = "Someone here is a cop who isn't on your side. All you have is a pocket knife.",
			name = "a Bystander",
			color1 = Color(0, 120, 190),
		},
	}
end
