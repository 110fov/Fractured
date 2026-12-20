-- Chemist traitor skillset (ply.SubRole "traitor_chemist"): immune to every
-- poison and to cyanide.
--
-- Each poison is a timestamp on the organism that its own "Org Think" hook
-- turns into symptoms 4-30 seconds later (weapon_traitor_poison1..4.lua,
-- weapon_traitor_poison_consumable.lua):
--   poison1 / poison2 / poison4  injected, contact and blade poisons
--   poison3                      cyanide gas (canister)
--   Poison_KCN                   potassium cyanide in food / drink / meds
-- Clearing them from a chemist every think means they never get that far,
-- whatever put them there (weapons, traps, laced items, gas).

hg = hg or {}

function hg.IsChemist(ply)
	return IsValid(ply) and ply:IsPlayer() and ply.SubRole == "traitor_chemist"
end

hook.Add("Org Think", "FracChemistImmunity", function(owner, org)
	if not org then return end
	local ply = org.owner
	if not hg.IsChemist(ply) then return end
	if not (org.poison1 or org.poison2 or org.poison3 or org.poison4 or org.Poison_KCN) then return end
	org.poison1, org.poison1notificate = nil, nil
	org.poison2, org.poison2notificate = nil, nil
	org.poison3, org.poison3notificate = nil, nil
	org.poison4, org.poison4notificate = nil, nil
	org.Poison_KCN = nil
end)
