if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.Category = "ZCity Other"
SWEP.Spawnable = true
SWEP.Primary.Automatic = false
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.Slot = 4
SWEP.SlotPos = 4
SWEP.WorkWithFake = false
SWEP.offsetVec = Vector(3.5, -1.5, 0)
SWEP.offsetAng = Angle(0, 0, 180)
SWEP.showstats = false
SWEP.DeploySnd = ""
SWEP.HolsterSnd = ""
SWEP.ShouldDeleteOnFullUse = false
function SWEP:Animation() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:Heal() end
-- The PFM-1: three of them, thrown one at a time (homigrad/sh_frac_mines.lua)
SWEP.PrintName = "PFM-1 Mine"
SWEP.Instructions = "LMB: throw one. It spins down, hops once and lies in the grass. It takes the foot that finds it, not much more. Three in the bag. Nobody can disarm it: shoot it, or walk around it."
SWEP.WorldModel = "models/fractured/pfm1.mdl"
SWEP.FallSnd = "physics/plastic/plastic_box_impact_soft2.wav"
SWEP.modeNames = { [1] = "mines" }
SWEP.modeValuesdef = { [1] = { 3, true } }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_pfm1.png")
	SWEP.IconOverride = "vgui/icons/ico_pfm1.png"
	SWEP.BounceWeaponIcon = false
end
local GO, LEN = 0.34, 0.95
function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 3 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "TossAt")
	self:NetworkVar("Int", 1, "Left")
	if SERVER then self:SetLeft(3) end
end
function SWEP:PrimaryAttack()
	local ply = self:GetOwner()
	if CLIENT or self:GetTossAt() > 0 or self:GetLeft() <= 0 or not hg.CanUseRightHand(ply) then return end
	self:SetTossAt(CurTime())
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 48, 115)
end
if SERVER then
	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, at = self:GetOwner(), self:GetTossAt()
		self:NextThink(CurTime())
		if at <= 0 or not IsValid(ply) then return true end
		local t = CurTime() - at
		if t > GO and not self.out then
			self.out = true
			local dir = ply:GetAimVector()
			local m = ents.Create("ent_frac_mine")
			if IsValid(m) then
				m:SetPfm(true)
				m:SetPos(ply:GetShootPos() + dir * 16 + ply:EyeAngles():Right() * 4)
				m:SetAngles(Angle(math.random(-15, 15), math.random(360), math.random(-15, 15)))
				m.by = ply
				m:SetOwner(ply)
				m:Spawn()
				local o = m:GetPhysicsObject()
				if IsValid(o) then o:SetVelocity(ply:GetVelocity() * 0.5 + dir * 330 + vector_up * 120) o:AddAngleVelocity(Vector(0, 0, 700)) end
				timer.Simple(1, function() if IsValid(m) then m:SetOwner(NULL) end end)
			end
			ply:EmitSound("weapons/slam/throw.wav", 52, 125, 0.6)
			self:SetLeft(self:GetLeft() - 1)
			self.modeValues[1] = self:GetLeft()
		end
		if t > LEN then
			self:SetTossAt(0)
			self.out = nil
			if self:GetLeft() <= 0 then self:Remove() ply:SelectWeapon("weapon_hands_sh") end
		end
		return true
	end
	function SWEP:SetInfo(info) self.modeValues = info self:SetLeft(istable(info) and tonumber(info[1]) or 3) end
	return
end
function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD() end
function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT or { at = now, w = 0 }
	self.hgT = st
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.w = now, math.Approach(st.w, 1, dt / 0.35)
	local f, r, z, e = fr.fwd, fr.right, fr.up, ply:EyeAngles()
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local eye, look = own and EyePos() or ply:EyePos(), e:Forward()
	local t = self:GetTossAt() > 0 and now - self:GetTossAt() or 99
	-- flat on the open hand; swung from the hip, out of the wrist, like a card
	local at = fr.mid + f * 12.5 + r * 5 - z * (7.5 + 0.15 * math.sin(now * 1.4))
	local fingers, palm = f * 0.9 - r * 0.35, z
	st.lean, st.twist = 0, 0
	local shown = self:GetLeft() > 0
	if t < LEN then
		local back, go, home = E(t / 0.22), E((t - 0.22) / 0.16), E((t - 0.6) / 0.33)
		local rear, front = fr.mid - f * 1 + r * 15 - z * 9, eye + look * 20 + e:Right() * 6 - e:Up() * 5
		at = LerpVector(home, LerpVector(go, LerpVector(back, at, rear), front), at)
		local k = back * (1 - home)
		fingers = LerpVector(k, fingers, LerpVector(go, r * 0.6 + f * 0.5, look * 0.95 + e:Right() * 0.2))
		palm = LerpVector(k, palm, z * 0.9 - r * 0.3)
		st.lean, st.twist = (-3 * back + 12 * go) * (1 - home), (-24 * back + 40 * go) * (1 - home)
		shown = t < GO or t > 0.75 and self:GetLeft() > 0
	end
	local ang = H.PalmAngle(fingers:GetNormalized(), palm:GetNormalized())
	H.ElbowOut(ply, fr, "R", 8, 9, 1)
	H.Place(ply, self, "R", H.Reach(fr, "R", H.WristFor(at, ang), 24.5), ang, E(st.w))
	H.Fingers(ply, "R", { -8, -16, -12, w = st.w })
	st.shown = shown
end
function SWEP:FracBody() local st = self.hgT if st then return st.lean or 0, st.twist or 0, 0, 0, 0, 0 end end
function SWEP:DrawWorldModel() if not IsValid(self:GetOwner()) then self:DrawModel() end end
function SWEP:DrawWorldModel2(hidden)
	local st, ply = self.hgT, self:GetOwner()
	if hidden or not IsValid(ply) or not st or not st.shown or st.at < CurTime() - 0.2 then return end
	local b = ply:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = b and ply:GetBoneMatrix(b)
	if not m then return end
	if not IsValid(self.mdl) then self.mdl = ClientsideModel(self.WorldModel) self.mdl:SetNoDraw(true) end
	local a = m:GetAngles()
	local up = a:Right()
	self.mdl:SetPos(m:GetTranslation() + a:Forward() * 4 + up * 1.7)
	self.mdl:SetAngles(a:Up():AngleEx(up))
	self.mdl:SetupBones() self.mdl:DrawModel()
end
function SWEP:OnRemove() if IsValid(self.mdl) then self.mdl:Remove() end end