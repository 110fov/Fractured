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
-- The landmine: knees down, the ground opened, the mine pressed in and earth brushed over it
-- (homigrad/sh_frac_mines.lua, entities/ent_frac_mine.lua)
SWEP.PrintName = "Landmine"
SWEP.Instructions = "LMB: bury it in front of you. Whoever steps on it hears a click, and lives for as long as they stand still. Scissors cut the fuse."
SWEP.WorldModel = "models/fractured/landmine.mdl"
SWEP.FallSnd = "physics/metal/metal_grenade_impact_hard2.wav"
SWEP.modeNames = { [1] = "mine" }
SWEP.modeValuesdef = { [1] = { 1, true } }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_landmine.png")
	SWEP.IconOverride = "vgui/icons/ico_landmine.png"
	SWEP.BounceWeaponIcon = false
end
local LEN, DOWN = 3.4, 1.7
function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 1 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "PutAt")
	self:NetworkVar("Vector", 1, "Spot")
end

function SWEP:Ground()
	local ply = self:GetOwner()
	local f = Angle(0, ply:EyeAngles().y, 0):Forward()
	local at = ply:GetPos() + f * 23 + vector_up * 24
	local tr = util.TraceLine({ start = at, endpos = at - vector_up * 40, filter = ply, mask = MASK_SOLID })
	if not tr.Hit or tr.StartSolid or not tr.HitWorld or tr.HitNormal.z < 0.8 then return end
	if util.TraceLine({ start = ply:GetPos() + vector_up * 24, endpos = at, filter = ply, mask = MASK_SOLID }).Hit then return end
	return tr.HitPos, tr.HitNormal
end

function SWEP:PrimaryAttack()
	local ply = self:GetOwner()
	if CLIENT or self:GetPutAt() > 0 or not ply:IsOnGround() then return end
	local at, n = self:Ground()
	if not at then return end
	self.up = n
	self:SetSpot(at)
	self:SetPutAt(CurTime())
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55, 95)
end

hook.Add("SetupMove", "hg_landmine", function(ply, mv)
	local w = ply:GetActiveWeapon()
	if IsValid(w) and w:GetClass() == "weapon_hg_landmine" and w.GetPutAt and w:GetPutAt() > 0 then mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1) end
end)
hook.Add("StartCommand", "hg_landmine", function(ply, cmd)
	local w = ply:GetActiveWeapon()
	if IsValid(w) and w:GetClass() == "weapon_hg_landmine" and w.GetPutAt and w:GetPutAt() > 0 and CurTime() - w:GetPutAt() < LEN - 0.35 then cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK)) end
end)

if SERVER then
	local DIG = { 0.35, 0.7, 1.05, 2.0, 2.35, 2.7 }
	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, at = self:GetOwner(), self:GetPutAt()
		self:NextThink(CurTime())
		if at <= 0 or not IsValid(ply) then return true end
		local t = CurTime() - at
		if not ply:Alive() or IsValid(ply.FakeRagdoll) or ply.organism and ply.organism.otrub or ply:GetPos():Distance(self:GetSpot()) > 44 then self:SetPutAt(0) self.dug = nil return true end
		self.dug = self.dug or 0
		if DIG[self.dug + 1] and t > DIG[self.dug + 1] then
			self.dug = self.dug + 1
			sound.Play("player/footsteps/dirt" .. math.random(4) .. ".wav", self:GetSpot(), 58, math.random(80, 100))
			local e = EffectData() e:SetOrigin(self:GetSpot()) e:SetScale(14) util.Effect("ThumperDust", e)
		end
		if t > DOWN and not self.put then
			self.put = true
			local m = ents.Create("ent_frac_mine")
			if IsValid(m) then
				local ang = self.up:Angle()
				ang:RotateAroundAxis(ang:Right(), -90)
				ang:RotateAroundAxis(ang:Up(), math.random(360))
				m:SetPfm(false)
				m:SetPos(self:GetSpot() - self.up * 1.75) m:SetAngles(ang)
				m.by = ply
				m:Spawn()
				if CPPI and m.CPPISetOwner then m:CPPISetOwner(ply) end
			end
		end
		if t > LEN then
			self:Remove()
			ply:SelectWeapon("weapon_hands_sh")
		end
		return true
	end
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD()
	local K = hg.Kit
	if not K or self:GetPutAt() > 0 then return end
	local at = self:Ground()
	self.hudA = Lerp(FrameTime() * 9, self.hudA or 0, at and 1 or 0)
	if self.hudA > 0.02 then K.Text("Bury it here", "FracK_Small", ScrW() / 2, ScrH() / 2 + K.U(92), Color(232, 224, 210, 255 * self.hudA), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, true) end
end

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) or not hg.CanUseLeftHand(ply) then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT or { at = now, w = 0 }
	self.hgT = st
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.w = now, math.Approach(st.w, 1, dt / 0.35)
	local f, r, z = fr.fwd, fr.right, fr.up
	local t = self:GetPutAt() > 0 and now - self:GetPutAt() or -1
	local c, spread, w = fr.mid + f * 13 - z * 9 + z * (0.15 * math.sin(now * 1.5)), 3.5, E(st.w)
	local digL, digR = vector_origin, vector_origin
	st.gone, st.k = false, 0
	local flat = 0
	if t >= 0 then
		local spot = self:GetSpot()
		local k = E(t / 0.35) * (1 - E((t - LEN + 0.45) / 0.4))
		st.k = k
		-- the right hand scrapes a hole while the left one keeps it, then both press it in, then earth over it
		local dig = E((t - 0.3) / 0.15) * (1 - E((t - 1.15) / 0.2))
		local down = E((t - 1.15) / 0.4)
		local cover = E((t - DOWN - 0.1) / 0.2)
		st.gone = t > DOWN
		local aside = spot - r * 7 * (1 - down) + z * (3.5 * (1 - down) + 0.6)
		c = LerpVector(k, c, aside)
		digR = (spot + r * (1.5 + 3 * math.sin(t * 9)) - f * 2 + z * (1.6 + 1.1 * math.cos(t * 9)) - (c + r * spread)) * dig * k
		local s = math.sin(t * 8.6)
		digR = digR + (r * (s * 3.4 - 0.5) + f * 1.5 + z * 1.6) * cover * k
		digL = digL + (r * (s * 3.4 + 0.5) - f * 1.5 + z * 1.6) * cover * k
		flat = math.max(dig * 0.8, cover)
	end
	st.c = c
	local ra = H.PalmAngle(LerpVector(flat, f * 0.85 - z * 0.4 - r * 0.25, f * 0.8 - z * 0.45 - r * 0.45), LerpVector(flat, -r * 0.8 + z * 0.55, -z))
	local la = H.PalmAngle(LerpVector(flat, f * 0.85 - z * 0.4 + r * 0.25, f * 0.8 - z * 0.45 + r * 0.45), LerpVector(flat, r * 0.8 + z * 0.55, -z))
	ply.lerp_lh = 1
	H.ElbowOut(ply, fr, "R", 9, 7, 1)
	H.Place(ply, self, "R", H.Reach(fr, "R", H.WristFor(c + r * spread + digR, ra), 24.8), ra, w)
	H.ElbowOut(ply, fr, "L", 9, 7, 1)
	H.Place(ply, self, "L", H.Reach(fr, "L", H.WristFor(c - r * spread + digL, la), 24.8), la, w)
	local curl = { -16, -24, -18, w = w }
	H.Fingers(ply, "R", curl) H.Fingers(ply, "L", curl)
end
function SWEP:FracBody()
	local k = self.hgT and self.hgT.k or 0
	return 24 * k, 0, 2 * k, 0, 0, 12 * k
end
function SWEP:DrawWorldModel() if not IsValid(self:GetOwner()) then self:DrawModel() end end
function SWEP:DrawWorldModel2(hidden)
	local st, ply = self.hgT, self:GetOwner()
	if hidden or not IsValid(ply) or not st or not st.c or st.gone or st.at < CurTime() - 0.2 then return end
	if not IsValid(self.mdl) then self.mdl = ClientsideModel(self.WorldModel) self.mdl:SetNoDraw(true) end
	-- where the hands really are
	local a, b = ply:LookupBone("ValveBiped.Bip01_R_Hand"), ply:LookupBone("ValveBiped.Bip01_L_Hand")
	local at = st.c
	if st.k <= 0 and a and b then
		local ma, mb = ply:GetBoneMatrix(a), ply:GetBoneMatrix(b)
		if ma and mb then at = (ma:GetTranslation() + ma:GetAngles():Forward() * 3.6 + mb:GetTranslation() + mb:GetAngles():Forward() * 3.6) / 2 end
	end
	self.mdl:SetPos(at - vector_up * 0.9) self.mdl:SetAngles(Angle(0, ply:EyeAngles().y + 90, 0))
	self.mdl:SetupBones() self.mdl:DrawModel()
end
function SWEP:OnRemove() if IsValid(self.mdl) then self.mdl:Remove() end end