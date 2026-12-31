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
-- The PFM-1: three of them, laid one at a time: down on one knee, set in the grass with two fingers, the
-- fuse turned until it clicks, and the hands go off it slowly (homigrad/sh_frac_mines.lua)
SWEP.PrintName = "PFM-1 Mine"
SWEP.Instructions = "LMB: lay one in front of you. It takes what touches it, not much more: a foot, a hand, an arm, a head. Three in the bag. Nobody can disarm it: shoot it, or walk around it."
SWEP.WorldModel = "models/fractured/pfm1.mdl"
SWEP.FallSnd = "physics/plastic/plastic_box_impact_soft2.wav"
SWEP.modeNames = { [1] = "mines" }
SWEP.modeValuesdef = { [1] = { 3, true } }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_pfm1.png")
	SWEP.IconOverride = "vgui/icons/ico_pfm1.png"
	SWEP.BounceWeaponIcon = false
end
-- it lies there, the fingers have the fuse, it has clicked, the hands are off it
local DOWN, GRIP, CLICK, OFF, LEN = 0.8, 1.12, 1.45, 1.95, 2.35
local LIFT = 0.55 -- half as thick as it is

function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 3 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "PutAt")
	self:NetworkVar("Float", 2, "PutYaw")
	self:NetworkVar("Int", 1, "Left")
	self:NetworkVar("Vector", 1, "Spot")
	self:NetworkVar("Vector", 2, "SpotUp")
	if SERVER then self:SetLeft(3) end
end
function SWEP:Ground()
	local ply = self:GetOwner()
	local f = Angle(0, ply:EyeAngles().y, 0):Forward()
	local at = ply:GetPos() + f * 20 + vector_up * 24
	local tr = util.TraceLine({ start = at, endpos = at - vector_up * 40, filter = ply, mask = MASK_SOLID })
	if not tr.Hit or tr.StartSolid or not tr.HitWorld or tr.HitNormal.z < 0.8 then return end
	if util.TraceLine({ start = ply:GetPos() + vector_up * 24, endpos = at, filter = ply, mask = MASK_SOLID }).Hit then return end
	return tr.HitPos, tr.HitNormal
end
function SWEP:PrimaryAttack()
	local ply = self:GetOwner()
	if CLIENT or self:GetPutAt() > 0 or self:GetLeft() <= 0 or not ply:IsOnGround() or not hg.CanUseRightHand(ply) then return end
	local at, n = self:Ground()
	if not at then return end
	self:SetSpot(at)
	self:SetSpotUp(n)
	self:SetPutYaw(ply:EyeAngles().y + 90 + math.random(-50, 50))
	self:SetPutAt(CurTime())
	self.step, self.put = 0, nil
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 48, 115)
end

local function Busy(ply)
	local w = ply:GetActiveWeapon()
	local at = IsValid(w) and w:GetClass() == "weapon_hg_pfm1" and w.GetPutAt and w:GetPutAt() or 0
	return at > 0 and CurTime() - at
end
hook.Add("SetupMove", "hg_pfm1", function(ply, mv)
	if Busy(ply) then mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1) end
end)
hook.Add("StartCommand", "hg_pfm1", function(ply, cmd)
	local t = Busy(ply)
	if t and t < LEN - 0.35 then cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK)) end
end)

if SERVER then
	local STEPS = {
		{ DOWN - 0.05, "physics/plastic/plastic_box_impact_soft2.wav", 52, 140, 0.5 },
		{ GRIP + 0.12, "physics/plastic/plastic_box_strain1.wav", 48, 170, 0.35 },
		{ CLICK - 0.02, "buttons/lever7.wav", 52, 175, 0.55 },
	}
	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, at = self:GetOwner(), self:GetPutAt()
		self:NextThink(CurTime())
		if at <= 0 or not IsValid(ply) then return true end
		local t = CurTime() - at
		if not ply:Alive() or IsValid(ply.FakeRagdoll) or ply.organism and ply.organism.otrub or ply:GetPos():Distance(self:GetSpot()) > 44 then self:Rest(ply) return true end
		local s = STEPS[(self.step or 0) + 1]
		if s and t > s[1] then
			self.step = (self.step or 0) + 1
			sound.Play(s[2], self:GetSpot(), s[3], s[4], s[5])
		end
		if t > CLICK and not self.put then
			self.put = true
			local m = ents.Create("ent_frac_mine")
			if IsValid(m) then
				local pos, ang = hg.Mines.Lay(self:GetSpot(), self:GetSpotUp(), self:GetPutYaw(), -LIFT)
				m:SetPfm(true)
				m:SetPos(pos) m:SetAngles(ang)
				m.by = ply
				m:Spawn()
				if CPPI and m.CPPISetOwner then m:CPPISetOwner(ply) end
			end
			self:SetLeft(self:GetLeft() - 1)
			self.modeValues[1] = self:GetLeft()
		end
		if t > LEN then self:Rest(ply) end
		return true
	end
	-- up again: the next one, or empty hands
	function SWEP:Rest(ply)
		self:SetPutAt(0)
		self.put = nil
		if self:GetLeft() > 0 then return end
		self:Remove()
		if IsValid(ply) and ply:HasWeapon("weapon_hands_sh") then ply:SelectWeapon("weapon_hands_sh") end
	end
	function SWEP:Holster(w)
		if self:GetPutAt() > 0 then
			self:SetPutAt(0)
			if self:GetLeft() <= 0 then timer.Simple(0, function() if IsValid(self) then self:Remove() end end) end
		end
		return self.BaseClass.Holster(self, w)
	end
	function SWEP:OnDrop() self:SetPutAt(0) if self:GetLeft() <= 0 then self:Remove() end end
	function SWEP:SetInfo(info) self.modeValues = info self:SetLeft(istable(info) and tonumber(info[1]) or 3) end
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD()
	local K = hg.Kit
	if not K or self:GetPutAt() > 0 then return end
	local at = self:Ground()
	self.hudA = Lerp(FrameTime() * 9, self.hudA or 0, at and 1 or 0)
	if self.hudA > 0.02 then K.Text("Lay it here", "FracK_Small", ScrW() / 2, ScrH() / 2 + K.U(92), Color(232, 224, 210, 255 * self.hudA), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, true) end
end

local sin = math.sin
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
	local f, r, z = fr.fwd, fr.right, fr.up
	local t = self:GetPutAt() > 0 and now - self:GetPutAt() or -1
	local w = E(st.w)
	-- flat on the open hand, looked at now and then
	local at = fr.mid + f * 12.5 + r * 5 - z * (7.5 + 0.15 * sin(now * 1.4))
	local fing, palm = f * 0.9 - r * 0.35, z
	local curl = 1
	self.hgKneel = 0
	st.k, st.lay, st.shown, st.twist, st.back = 0, 0, self:GetLeft() > 0, 0, 0
	local left = 0
	if t >= 0 then
		local spot, up = self:GetSpot(), self:GetSpotUp()
		local k = E(t / 0.32) * (1 - E((t - LEN + 0.42) / 0.4))
		st.k, self.hgKneel = k, k
		if k > 0 then fr = hg.Mines.Bent(ply, fr) end
		local over, down = E((t - 0.2) / 0.32), E((t - 0.45) / (DOWN - 0.45))
		local off = E((t - CLICK - 0.05) / (OFF - CLICK - 0.05))
		local home = E((t - OFF) / (LEN - OFF))
		local turn = E((t - GRIP) / (CLICK - GRIP))
		-- turned over on the way: from the flat hand to between the fingers, held from above
		local hold = spot + up * (LIFT + 7 * (1 - down) + 1.3) + r * 0.8
		local work = LerpVector(over, at, hold)
		-- the fuse: pinched and turned, the wrist goes with it
		st.twist = turn * (1 - off)
		work = work + VectorRand(-0.05, 0.05) * (turn > 0 and off < 1 and 1 or 0)
		-- and off it: straight up, slower than anything else today
		work = work + (up * 5.5 + r * 3 - f * 3) * off
		at = LerpVector(home, work, at)
		local g = over * (1 - home)
		local a = 0.9 * turn * (1 - off)
		fing = LerpVector(g, fing, f * (0.62 - 0.2 * a) - r * (0.25 + 0.5 * a) - z * 0.72)
		palm = LerpVector(g, palm, -r * 0.55 - f * (0.35 - 0.5 * a) - z * 0.45)
		curl = Lerp(g, 1, 2.1 - 1.6 * off)
		st.lay = E((t - 0.5) / (DOWN - 0.5))
		if t > CLICK + 0.1 then st.shown = home > 0.55 and self:GetLeft() > 0 st.lay = 0 end
		st.back = off * (1 - home)
		-- the other hand parts the grass, then keeps the wing still while the fuse is turned
		left = E((t - 0.15) / 0.3) * (1 - home)
		if left > 0 and hg.CanUseLeftHand(ply) then
			local part = 1 - E((t - 0.6) / 0.25)
			local p = LerpVector(part, spot - r * 3.4 + f * 0.6 + up * 1.7, spot - r * (3 + 2.6 * sin(t * 10)) + f * 1.5 + up * 2.4)
			p = p + (up * 5 - r * 4 - f * 3) * off
			local la = H.PalmAngle(f * 0.7 + r * 0.45 - z * 0.45, r * 0.3 - z * 0.85)
			ply.lerp_lh = 1
			H.ElbowOut(ply, fr, "L", 9, 7, 1)
			H.Place(ply, self, "L", H.Reach(fr, "L", H.WristFor(p, la), 24.8), la, left)
			H.Fingers(ply, "L", { -10, -16, -10, w = left, spread = { 5, 2, -3, -7 } })
		end
	end
	local ang = H.PalmAngle(fing:GetNormalized(), palm:GetNormalized())
	H.ElbowOut(ply, fr, "R", 8, 9, 1)
	H.Place(ply, self, "R", H.Reach(fr, "R", H.WristFor(at, ang), 24.8), ang, w)
	H.Fingers(ply, "R", { -8 * curl, -16 * curl, -12 * curl, w = st.w })
end

-- lean, twist, knees, roll, step, nod
function SWEP:FracBody()
	local st = self.hgT
	if not st then return end
	local k, b = st.k or 0, st.back or 0
	return 3 * st.w + (46 - 12 * b) * k, (-6 + 5 * (st.twist or 0)) * k, 0.4 * st.w + 9 * k, 3 * (st.twist or 0) * k, -3 * k, 3 * st.w + (3 - 12 * b + 1.5 * sin(CurTime() * 1.6)) * k
end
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
	local pos, ang = m:GetTranslation() + a:Forward() * 4 + up * 1.7, a:Up():AngleEx(up)
	if (st.lay or 0) > 0 then
		local p, n = hg.Mines.Lay(self:GetSpot(), self:GetSpotUp(), self:GetPutYaw(), -LIFT)
		pos, ang = LerpVector(st.lay, pos, p), LerpAngle(st.lay, ang, n)
	end
	self.mdl:SetPos(pos) self.mdl:SetAngles(ang)
	self.mdl:SetupBones() self.mdl:DrawModel()
end
function SWEP:OnRemove() if IsValid(self.mdl) then self.mdl:Remove() end end