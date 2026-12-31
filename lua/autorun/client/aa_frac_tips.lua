-- Fractured: which tips and prompts are shown (Settings > Tips). Everything that only tells you what a key does
-- or what you are looking at asks here first. The keys themselves work all the same.
--   hg.Tip("doors")   is that group shown?
-- "Show tips" (hg_hints) is over all of them, only the names of people have a switch of their own.
hg = hg or {}
local all = CreateClientConVar("hg_hints", "1", true, false, "Show tips and prompts", 0, 1)

local GROUPS = {
	{ "names", "Names of people", "The name of whoever you look at. Not touched by the switch above." },
	{ "people", "Prompts on people", "Help up, sneak attacks, force something into their mouth: what comes up when you look at somebody." },
	{ "doors", "Doors", "How a door stands and which key does what to it." },
	{ "items", "Things you look at", "The note under things that can be used or picked up." },
	{ "pickup", "Pick up key", "The key under the info box of a weapon on the floor. The box itself has a switch of its own." },
	{ "poison", "Poisoning", "What you can poison and how much is left, while you hold a poison." },
	{ "weapon", "Weapon keys", "What the mouse buttons do with a gun held by its barrel, a wire or a head in your hands." },
	{ "dual", "Second weapon", "The question whether you want to hold both or change." },
	{ "struggle", "Struggles", "The keys while you pull something out, are thrown, or fight somebody off. How far it is stays visible." },
	{ "medical", "Injections", "The keys while you inject. How much is in stays visible." },
	{ "mines", "Landmines", "What can be done about a landmine in front of you." },
	{ "kick", "Charged kicks", "The name and the bar of a kick you hold back." },
}
local cv = {}
for i, o in ipairs(GROUPS) do cv[o[1]] = CreateClientConVar("hg_tip_" .. o[1], "1", true, false, o[3], 0, 1) end
hg.TipGroups = GROUPS

function hg.Tip(group)
	local c = cv[group]
	if c and not c:GetBool() then return false end
	return group == "names" or all:GetBool()
end