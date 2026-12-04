-- Tranquilizer gun: the Beretta M9 (model, animations, handling) with a fixed suppressor, firing tranquilizer darts
SWEP.Base = "weapon_m9beretta"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "Tranquilizer gun"
SWEP.Instructions = "A Tranquilizer gun (or tranq gun) is a handheld firearm whose ammunition is non-lethal, and used to knock enemies unconscious."
SWEP.Category = "Weapons - Pistols"

SWEP.WepSelectIcon2 = Material("vgui/inventory/9mmsidearm_5")
SWEP.IconOverride = "vgui/inventory/9mmsidearm_5"

SWEP.weight = 0.7
SWEP.weaponInvCategory = 4
SWEP.punchmul = 0
SWEP.punchspeed = 0

SWEP.Primary.ClipSize = 5
SWEP.Primary.DefaultClip = 5
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "Tranquilizer Darts"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 1
SWEP.Primary.Force = 0
SWEP.Primary.Sound = {"sounds_zcity/fn45/close.wav", 75, 90, 100}
SWEP.Primary.SoundEmpty = {"zcitysnd/sound/weapons/makarov/handling/makarov_empty.wav", 75, 100, 105, CHAN_WEAPON, 2}
SWEP.Primary.Wait = 0.35
SWEP.SupressedSound = {"zcitysnd/sound/weapons/makarov/makarov_suppressed_tp.wav", 65, 110, 100}
SWEP.Penetration = 0

-- suppressor is always on and can't be taken off
SWEP.Supressor = true
SWEP.availableAttachments = {
	barrel = {
		[1] = {"supressor4", Vector(0,0,0), {}},
		["mount"] = Vector(-0.1,0.4,0.03),
		["noblock"] = true,
		["cannotremove"] = true,
	},
}
SWEP.StartAtt = {"supressor4"}
