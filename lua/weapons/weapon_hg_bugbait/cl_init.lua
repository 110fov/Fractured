include("shared.lua")

util.PrecacheSound("poop_equip.mp3")

SWEP.PrintName = "Poop"
SWEP.Instructions = "A warm handful of poop. Throw it at people."
SWEP.Category = "Weapons - Other"
SWEP.WorldModelReal = "models/mmod/weapons/c_bugbait.mdl"
SWEP.WorldModelExchange = false
SWEP.setlh = false
SWEP.WepSelectIcon = Material("entities/zcity/bugbait.png")
SWEP.IconOverride = "entities/zcity/bugbait.png"
SWEP.BounceWeaponIcon = false

local POOP_COLOR = Color(145, 92, 40, 255)

-- Tint the held/dropped poop model brown. The base draws its world model
-- through GetWM(), so setting the color there covers both the hand model and
-- the dropped weapon.
function SWEP:DrawPreWorldModel()
	local wm = self:GetWM()
	if not IsValid(wm) then return end
	-- The base swaps GetWM() to WorldModelReal when it is in a hand. Apply the
	-- tint after that swap so the hand/view model cannot stay the default
	-- material color.
	if self.WorldModelReal and IsValid(self:GetOwner()) and wm:GetModel() ~= self.WorldModelReal
		and file.Exists(self.WorldModelReal, "GAME") then
		wm:SetModel(self.WorldModelReal)
	end
	wm:SetColor(POOP_COLOR)
end

function SWEP:DrawPostWorldModel()
	local base = self.BaseClass and self.BaseClass.DrawPostWorldModel
	if base then base(self) end
	local wm = self:GetWM()
	if IsValid(wm) then wm:SetColor(POOP_COLOR) end
	if IsValid(self.worldModel2) then self.worldModel2:SetColor(POOP_COLOR) end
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