if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Swiss Army Knife"
SWEP.Instructions = "A pocket knife with a tool for everything.\n\nLMB to attack.\nR + LMB to change between slash and stab.\nRMB to block.\nChange the tool in the radial menu."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/jaanus/swissknife_bigblade.mdl"
SWEP.WorldModelReal = "models/weapons/salat/reanim/c_s&wch0014.mdl"
SWEP.WorldModelExchange = "models/jaanus/swissknife_bigblade.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/swknife.png")
	SWEP.IconOverride = "melgun/swknife.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "idle",
	deploy = "draw",
	attack = "stab",
	attack2 = "midslash1",
}

SWEP.HoldPos = Vector(-4, 0, -2)
SWEP.basebone = 39
SWEP.weaponPos = Vector(-0.5, -0.8, 1)
SWEP.weaponAng = Angle(0, 90, 170)
SWEP.setlh = true
SWEP.weight = 0.3

SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 15
SWEP.DamageSecondary = 13
SWEP.PenetrationPrimary = 5
SWEP.PenetrationSecondary = 3
SWEP.MaxPenLen = 3
SWEP.PenetrationSizePrimary = 1.5
SWEP.PenetrationSizeSecondary = 1
SWEP.BleedMultiplier = 1
SWEP.PainMultiplier = 0.7
SWEP.BreakBoneMul = 0.2
SWEP.StaminaPrimary = 9
SWEP.StaminaSecondary = 11
SWEP.AttackLen1 = 44
SWEP.AttackLen2 = 35

SWEP.DeploySnd = "weapons/knife/knife_deploy1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.1
SWEP.AttackRads = 80
SWEP.AttackRads2 = 55
SWEP.SwingAng = -90
SWEP.SwingAng2 = 0
SWEP.MultiDmg1 = false
SWEP.MultiDmg2 = true

SWEP.CanSuicide = true
SWEP.SuicideAng = Angle(-30, 0, 0)
SWEP.SuicideCutAng = Angle(10, 0, 0)
SWEP.SuicideCutVec = Vector(-1, -5, 1)
SWEP.SuicideNoLH = true
SWEP.SuicidePos = Vector(-6, 2, -9)
SWEP.SuicidePunchAng = Angle(5, -15, 0)
SWEP.SuicideTime = 0.5

SWEP.AnimList.duct_cut = "cut"
SWEP.AnimList.inspect = "inspect"
SWEP.AttackTime = 0.2
SWEP.AnimTime1 = 0.7
SWEP.WaitTime1 = 0.5
SWEP.Attack2Time = 0.1
SWEP.AnimTime2 = 0.5
SWEP.WaitTime2 = 0.4
SWEP.AttackHit = "weapons/knife/knife_hitwall1.wav"
SWEP.Attack2Hit = "snd_jack_hmcd_knifehit.wav"
SWEP.InspectKind = "flip"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 1
SWEP.ChargeCross = true
SWEP.IsSwissKnife = true

local A, B = { Vector(-0.5, -0.8, 1), Angle(0, 90, 170) }, { Vector(-0.2, -0.8, 0.8), Angle(0, -90, 170) }
local function Tool(name, model, at, type, dmg, dmg2, pen, pen2, bleed, pain, bone)
	return { name = name, model = "models/jaanus/swissknife_" .. model .. ".mdl", pos = at[1], ang = at[2], stats = {
		DamageType = type, DamagePrimary = dmg, DamageSecondary = dmg2, PenetrationPrimary = pen, PenetrationSecondary = pen2,
		BleedMultiplier = bleed, PainMultiplier = pain, BreakBoneMul = bone,
	} }
end
SWEP.Tools = {
	Tool("Closed", "closed", A, DMG_CLUB, 6, 5, 1, 1, 0, 0.5, 0.3),
	Tool("Small blade", "smlblade", B, DMG_SLASH, 9, 8, 3, 2, 0.6, 0.5, 0.1),
	Tool("Big blade", "bigblade", A, DMG_SLASH, 15, 13, 5, 3, 1, 0.7, 0.2),
	Tool("Bottle opener", "btlopener", A, DMG_CLUB, 5, 4, 1, 1, 0.15, 0.4, 0.2),
	Tool("Can opener", "canopener", B, DMG_SLASH, 8, 6, 3, 2, 0.5, 0.5, 0.1),
}
SWEP.FirstTool = 3

function SWEP:ThinkAdd()
	local n = self:GetNetVar("tool", self.FirstTool)
	local tool = self.Tools[n]
	if not tool then return end
	if self.shownTool ~= n then
		self.shownTool = n
		for key, value in pairs(tool.stats) do self[key] = value end
		self.weaponPos, self.weaponAng = tool.pos, tool.ang
		self.WorldModelExchange, self.WorldModel = tool.model, tool.model
		if SERVER then self:SetModel(tool.model) end
	end
	if CLIENT and IsValid(self.worldModel2) and self.shownModel ~= tool.model then
		self.shownModel = tool.model
		self.worldModel2:SetModel(tool.model)
	end
end

if SERVER then
	util.AddNetworkString("hg_swissknife")
	net.Receive("hg_swissknife", function(_, ply)
		local n = net.ReadUInt(3)
		local wep = ply:GetActiveWeapon()
		if not ply:Alive() or not IsValid(wep) or not wep.IsSwissKnife or not wep.Tools[n] or wep:GetInAttack() then return end
		if (wep.nextTool or 0) > CurTime() or wep:GetNetVar("tool", wep.FirstTool) == n then return end
		wep.nextTool = CurTime() + 0.4
		wep:SetNetVar("tool", n)
		wep:EmitSound("weapons/knife/knife_deploy1.wav", 50, 135, 0.6)
	end)
else
	local function Menu(wep)
		local options = {}
		for i, tool in ipairs(wep.Tools) do
			options[i] = { function()
				net.Start("hg_swissknife")
				net.WriteUInt(i, 3)
				net.SendToServer()
			end, tool.name }
		end
		hg.CreateRadialMenu(options, false)
	end
	hook.Add("radialOptions", "hg_swissknife", function()
		local ply = LocalPlayer()
		local wep = ply:GetActiveWeapon()
		if not ply:Alive() or not IsValid(wep) or not wep.IsSwissKnife then return end
		hg.radialOptions[#hg.radialOptions + 1] = { function() Menu(wep) return -1 end, "Change the tool" }
	end)
end

function SWEP:Reload()
	if SERVER and self:GetOwner():KeyPressed(IN_ATTACK) then
		self:SetNetVar("mode", not self:GetNetVar("mode"))
		self:GetOwner():ChatPrint("Changed mode to " .. (self:GetNetVar("mode") and "slash." or "stab."))
	end
end

function SWEP:CanPrimaryAttack()
	if self:GetOwner():KeyDown(IN_RELOAD) then return end
	if not self:GetNetVar("mode") then return true end
	self.allowsec = true
	self:SecondaryAttack(true)
	self.allowsec = nil
	return false
end

function SWEP:CanSecondaryAttack()
	return self.allowsec and true or false
end

function SWEP:CustomBlockAnim(pos, ang)
	local wm = self:GetWM()
	if self:GetBlocking() and IsValid(wm) and wm:GetSequenceName(wm:GetSequence()) ~= "cut" then
		pos.z, pos.y = pos.z + 2, pos.y + 3
		ang.r, ang.y = ang.r - 15, ang.y + 8
	end
	return true
end
