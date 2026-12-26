include("shared.lua")

util.PrecacheSound("poop_equip.mp3")

SWEP.PrintName = "Poop"
SWEP.Instructions = "A warm handful of poop. Throw it at people."
SWEP.Category = "Weapons - Other"
SWEP.WorldModelReal = "models/mmod/weapons/c_bugbait.mdl"
SWEP.setlh = false
-- (its own picture; the old one was the bugbait it is made from)
SWEP.WepSelectIcon = Material("entities/zcity/poop.png")
SWEP.IconOverride = "entities/zcity/poop.png"
SWEP.BounceWeaponIcon = false

-- The bugbait only lends its hand bone (39); what is drawn is a brown lump
SWEP.WorldModelExchange = SWEP.WorldModel
SWEP.basebone = 39
SWEP.weaponPos = Vector(0, -0.5, 0)
SWEP.modelscale = 0.55

local function PaintPoop(ent)
	if IsValid(ent) and ent:GetMaterial() ~= "zcity/poop_lump" then ent:SetMaterial("zcity/poop_lump") end
end

function SWEP:DrawPreWorldModel()
	PaintPoop(self.worldModel2)
end

function SWEP:DrawPostWorldModel()
	local base = self.BaseClass and self.BaseClass.DrawPostWorldModel
	if base then base(self) end
	PaintPoop(self.worldModel2)
end
SWEP.AnimsEvents = {
	["draw"] = {
		[0.1] = function(self)
			self:EmitSound("snd_jack_hmcd_fart.wav", 50, math.random(96, 114))
		end,
	},
	["drawback"] = {
		[0.1] = function(self)
			self:EmitSound("snd_jack_hmcd_fart.wav", 48, math.random(96, 114))
		end,
	}
}

function SWEP:Reload()
	local time = CurTime()
	if self.SqueezeCD > time then return end

	self:PlayAnim("special", 0.6)
	self:EmitSound("snd_jack_hmcd_fart.wav", 75, math.random(82, 102))
	self.SqueezeCD = time + 2
end