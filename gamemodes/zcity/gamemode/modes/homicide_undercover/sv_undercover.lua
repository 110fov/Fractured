local MODE = MODE

-- Homicide Undercover Cop kits (called through the round type's TraitorLoot /
-- GunManLoot / EveryoneLoot, set up in sh_undercover.lua).

local function Flashlight(ply)
	local inv = ply:GetNetVar("Inventory", {})
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_flashlight"] = true
	ply:SetNetVar("Inventory", inv)
end

-- spare magazines / cylinders for a gun that was just given
local function SpareAmmo(ply, wep, clips)
	if not IsValid(wep) or wep:GetPrimaryAmmoType() < 0 then return end
	local clip = wep:GetMaxClip1()
	if clip and clip > 0 then
		ply:GiveAmmo(clip * clips, wep:GetPrimaryAmmoType(), true)
	end
end

local Kits = {}

function Kits.Cop(ply)
	local p22 = ply:Give("weapon_p22")
	SpareAmmo(ply, p22, 1)
	-- the suppressor goes on once the weapon is fully set up (same as the loadout)
	timer.Simple(0.5, function()
		if not IsValid(ply) or not ply:HasWeapon("weapon_p22") then return end
		if hg.AddAttachmentForce then hg.AddAttachmentForce(ply, ply:GetWeapon("weapon_p22"), "supressor4") end
	end)
	ply:Give("weapon_traitor_ied_shitty")
	ply:Give("weapon_bigbandage_sh")
	ply:Give("weapon_traitor_poison1")
	if ply.organism then
		ply.organism.recoilmul = 1
		if ply.organism.stamina then ply.organism.stamina.max = 220 end
	end
	Flashlight(ply)
end

function Kits.Peacekeeper(ply)
	local rev = ply:Give("weapon_revolver357")
	SpareAmmo(ply, rev, 2)
	ply:Give("weapon_handcuffs")
	ply:Give("weapon_bandage_sh")
	ply:Give("weapon_bigbandage_sh")
	if ply.organism then ply.organism.recoilmul = 1 end
	Flashlight(ply)
end

function Kits.Everyone(ply)
	if not ply:HasWeapon("weapon_pocketknife") then
		ply:Give("weapon_pocketknife")
	end
end

MODE.UndercoverKits = Kits
-- the base mode runs SpawnPlayers with its own table: make the kits reachable there too
if zb.modes and zb.modes.hmcd then zb.modes.hmcd.UndercoverKits = Kits end

-- mid-round respawns get the pocket knife too (not on getting up from a fake)
hook.Add("PlayerSpawn", "HMCD_Undercover_PocketKnife", function(ply)
	if MODE.Type ~= "undercover" then return end
	if OverrideSpawn or ply.hg_fake_exiting then return end
	-- Type stays set on this table after its round: ask the current round as well
	local round = CurrentRound and CurrentRound()
	if not istable(round) or round.name ~= "undercover" then return end
	timer.Simple(0.3, function()
		if IsValid(ply) and ply:Alive() and ply:Team() ~= TEAM_SPECTATOR and MODE.Type == "undercover" then
			Kits.Everyone(ply)
		end
	end)
end)
