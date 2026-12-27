-- A short steel chain: the cheap version of weapon_fiberwire. It strangles, but it rattles, the links
-- let some air through, it slips now and then, and it never cuts into the neck.
-- (weapon_fiberwire.lua is run here again instead of being the base: its methods call self.BaseClass,
-- which would go round in circles from a child)
if SERVER then AddCSLuaFile() end
SWEP.hgChain = true
include("weapons/weapon_fiberwire.lua")
SWEP.hgChain = true
SWEP.PrintName = "Chain"
SWEP.Instructions = "A steel chain, as long as two forearms.\n\nLMB from behind: round the neck and pull. LMB again lets go.\nLouder and slower than a wire, they can wriggle out of it, and it does not cut."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true

-- R: the chain is snapped tight between the fists. Taken out it pours into the hands
local oldReload, oldDeploy = SWEP.Reload, SWEP.Deploy
function SWEP:Reload()
	if CLIENT or self:GetStrangling() then return oldReload and oldReload(self) end
	if (self.hgSnapNext or 0) > CurTime() then return end
	self.hgSnapNext = CurTime() + 1.1
	self:SetNWFloat("hgSnap", CurTime())
	self:EmitSound("physics/metal/chain_impact_soft" .. math.random(3) .. ".wav", 66, 120, 0.6)
	timer.Simple(0.3, function()
		if IsValid(self) then self:EmitSound("physics/metal/chain_impact_hard" .. math.random(2) .. ".wav", 76, math.random(112, 124), 0.9, CHAN_ITEM) end
	end)
end
function SWEP:Deploy(...)
	if SERVER then
		for i = 0, 2 do timer.Simple(i * 0.13, function() if IsValid(self) then self:EmitSound("physics/metal/chain_impact_soft" .. math.random(3) .. ".wav", 64, 96 + i * 9, 0.6 - i * 0.12) end end) end
		self:SetNWFloat("hgSnap", CurTime())
	end
	if oldDeploy then return oldDeploy(self, ...) end
	return true
end

if SERVER then
	local function Rattle(self, loud)
		self:EmitSound("physics/metal/chain_impact_soft" .. math.random(3) .. ".wav", loud and 80 or 72, math.random(92, 112), loud and 1 or 0.7, CHAN_ITEM)
	end
	function SWEP:ChainStart()
		self:EmitSound("physics/metal/chain_impact_hard" .. math.random(2) .. ".wav", 82, math.random(95, 105), 1, CHAN_ITEM)
		self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 70, 90, 0.8, CHAN_BODY)
		self.hgChainAt = CurTime()
		-- the whole body hangs on it (gib/sh_neck_rip.lua)
		local ply, name = self:GetOwner(), "hg_chain_pull" .. self:EntIndex()
		ply:SetNWBool("hgNeckPull", true)
		timer.Create(name, 0.1, 0, function()
			if IsValid(self) and IsValid(ply) and ply:Alive() and self:GetStrangling() and ply:GetActiveWeapon() == self then return end
			timer.Remove(name)
			if IsValid(ply) then ply:SetNWBool("hgNeckPull", false) end
			if IsValid(self) then self:EmitSound("physics/metal/chain_impact_soft" .. math.random(3) .. ".wav", 72, 84, 0.9) end
		end)		self.hgSlipAt = CurTime() + math.Rand(6, 9)
	end
	-- every tick of the choke. True: it is over
	function SWEP:ChainThink()
		local now, rag = CurTime(), self.StrangleRag
		if now > (self.hgRattle or 0) then
			self.hgRattle = now + math.Rand(0.35, 0.9)
			Rattle(self)
			-- the links bite tighter
			if math.random(3) == 1 then self:EmitSound("ambient/materials/metal_stress" .. math.random(5) .. ".wav", 62, math.random(150, 175), 0.35, CHAN_BODY) end
		end
		local who = IsValid(rag) and hg.RagdollOwner(rag)
		local org = IsValid(who) and who:IsPlayer() and who:Alive() and who.organism
		if org and not org.otrub and now > (self.hgSlipAt or 0) then
			self.hgSlipAt = now + math.Rand(1.6, 2.6)
			if math.random(7) == 1 then
				Rattle(self, true)
				self:GetOwner():Notify("It slipped!", true, "hgchain", 2)
				self:ForceStopStrangle()
				return true
			end
		end
	end
	return
end

-- the wire's own model says where the hands go and how it lies round the neck; links are drawn along it
local LINE = { "Wire005", "Wire007", "Wire008", "Wire009", "Wire", "Wire001", "Wire002", "Wire004", "Wire003" }
local STEP = 0.92
local link
local function Links(pts, n)
	if not IsValid(link) then link = ClientsideModel("models/fractured/chainlink.mdl") link:SetNoDraw(true) end
	local i, off, odd, count = 1, 0, false, 0
	while i < n and count < 60 do
		local a, b = pts[i], pts[i + 1]
		local d = b - a
		local len = d:Length()
		if len < 0.01 then i = i + 1 continue end
		d:Div(len)
		local ang = d:Angle()
		while off <= len and count < 60 do
			local turned = Angle(ang)
			turned:RotateAroundAxis(d, odd and 90 or 0)
			turned:RotateAroundAxis(turned:Up(), 90)
			link:SetPos(a + d * off) link:SetAngles(turned)
			link:SetupBones() link:DrawModel()
			odd, count, off = not odd, count + 1, off + STEP
		end
		off, i = off - len, i + 1
	end
end

function SWEP:DrawWorldModel2(...)
	if IsValid(self.worldModel) and self.worldModel:GetMaterial() ~= "models/effects/vol_light001" then self.worldModel:SetMaterial("models/effects/vol_light001") end
	return self.BaseClass.DrawWorldModel2(self, ...)
end

-- the fists come together, tear apart, and the back and the head go with it
function hg.ChainPose(ent, ply, wep)
	local T = hg.PoseTools
	local t = CurTime() - wep:GetNWFloat("hgSnap", 0)
	if ent ~= ply or t > 0.95 or t < 0 or not T or not hg.ReachLimb then return end
	local function E(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end
	local near, out = E(t / 0.24) * (1 - E((t - 0.24) / 0.09)), E((t - 0.24) / 0.09) * (1 - E((t - 0.5) / 0.45))
	local B, flat = "ValveBiped.Bip01_", Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	if not (ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()) then
		for _, b in ipairs({ "Spine", "Spine2", "Neck1" }) do
			local at = T.PosOf(ent, B .. b)
			if at then T.TurnBone(ent, B .. b, at, r, -4 * near + 4.5 * out, 0, vector_origin, false, f, 0) end
		end
	end
	for _, n in ipairs({ "L", "R" }) do
		local s, hand = n == "R" and 1 or -1, T.PosOf(ent, B .. n .. "_Hand")
		if hand then hg.ReachLimb(ent, B .. n .. "_UpperArm", B .. n .. "_Forearm", B .. n .. "_Hand", hand + r * (s * (5 * out - 2.5 * near)) + vector_up * (2.5 * out + near) + f * (1.5 * out), r * (0.7 * s) - vector_up * 0.7) end
	end
end

local pts = {}
function SWEP:DrawPostWorldModel()
	local owner = self:GetOwner()
	if not IsValid(owner) then
		local c, a = self:WorldSpaceCenter(), self:GetAngles()
		for i = 0, 22 do
			local k = i / 22 * math.pi * 4.4
			pts[i + 1] = c + a:Forward() * (math.cos(k) * (2.6 + i * 0.05)) + a:Right() * (math.sin(k) * (2 + i * 0.05)) - vector_up * 0.6
		end
		return Links(pts, 23)
	end
	local ent, wm = hg.GetCurrentCharacter(owner), self.worldModel
	if not IsValid(ent) then return end
	local function Hand(side)
		local b = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
		local m = b and ent:GetBoneMatrix(b)
		return m and m:GetTranslation() + m:GetAngles():Forward() * 3.4 + m:GetAngles():Right() * 1.2, m
	end
	local L, lm = Hand("L")
	local R, rm = Hand("R")
	if not L or not R then return end
	local n = 0
	local function Add(p) n = n + 1 pts[n] = p end
	-- a tail out of each fist
	local sway = math.sin(CurTime() * 2.2) * 0.4
	Add(R - vector_up * 3.6 + rm:GetAngles():Forward() * sway)
	Add(R)
	local got = {}
	if IsValid(wm) and self:GetStrangling() then
		for _, name in ipairs(LINE) do
			local b = wm:LookupBone(name)
			local m = b and wm:GetBoneMatrix(b)
			local p = m and m:GetTranslation()
			if p and p:DistToSqr(R) < 60 * 60 then got[#got + 1] = p end
		end
	end
	if #got > 3 then
		-- whichever way round it runs
		if got[1]:DistToSqr(R) > got[#got]:DistToSqr(R) then for i = #got, 1, -1 do Add(got[i]) end else for i = 1, #got do Add(got[i]) end end
	else
		local far = L:Distance(R)
		local slack = math.Clamp((26 - far) * 0.42, 0.4, 11)
		for i = 1, 9 do
			local t = i / 10
			local p = LerpVector(t, R, L)
			p.z = p.z - slack * 4 * t * (1 - t)
			Add(p)
		end
	end
	Add(L)
	Add(L - vector_up * 3.6 + lm:GetAngles():Forward() * sway)
	Links(pts, n)
end
SWEP.WepSelectIcon = Material("vgui/icons/ico_chain.png")
SWEP.IconOverride = "vgui/icons/ico_chain.png"