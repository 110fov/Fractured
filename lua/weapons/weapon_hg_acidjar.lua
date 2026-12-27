-- A jar of sulfuric acid. LMB: the left hand twists the cap off and lets it fall, then the
-- jar is thrown (keep LMB down to wait with it open). What it does: homigrad/sh_acid.lua,
-- the flying jar: ent_hg_acidjar.
if SERVER then AddCSLuaFile() end
SWEP.PrintName = "Sulfuric Acid Jar"
SWEP.Category = "ZCity Other"
SWEP.Instructions = "LMB: twist the cap off and throw it. Hold LMB to keep it ready.\nWhoever gets it in the face will not see anything again. It splashes, keep your distance."
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"
SWEP.HoldType = "normal"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/fractured/acid_jar.mdl"
SWEP.ScrappersSlot = "Other"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/fractured/acid_jar.png")
	SWEP.IconOverride = "vgui/fractured/acid_jar.png"
	SWEP.BounceWeaponIcon = false
end
SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 4
SWEP.SlotPos = 1
SWEP.NoTrap = true

-- how long the cap takes, and when it is off
local OPEN, OFF = 1.35, 1.02
local CAP = "models/fractured/acid_cap.mdl"

function SWEP:SetupDataTables()
	self:NetworkVar("Float", 0, "OpenAt") -- 0: the cap is on
end

function SWEP:SetHold(value)
	self:SetWeaponHoldType(value)
	self:SetHoldType(value)
	self.holdtype = value
end
function SWEP:Initialize()
	self:SetHold(self.HoldType)
	hg.weapons2 = hg.weapons2 or {}
	hg.weapons2[self] = true
	self.count = 1
end
function SWEP:Animation() self:SetHold(self.HoldType) end
function SWEP:GetEyeTrace() return hg.eyeTrace(self:GetOwner()) end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end

local function Able(ply)
	local org = ply.organism
	return ply:Alive() and not IsValid(ply.FakeRagdoll) and not (org and (org.otrub or org.rarmamputated or org.larmamputated))
end

function SWEP:PrimaryAttack()
	if CLIENT then return end
	local ply = self:GetOwner()
	if not IsValid(ply) or self.hgThrowing then return end
	if not ply:IsPlayer() then self:ReleaseThrow(ply) return end
	if not Able(ply) then
		local org = ply.organism
		if org and (org.larmamputated or org.rarmamputated) and ply.Notify then ply:Notify("I need both hands to open it.", 4, "acid_hands", 0) end
		return
	end
	self.hgWant = true
	if self:GetOpenAt() == 0 then
		self:SetOpenAt(CurTime())
		self.hgTurns = 0
	end
end

function SWEP:Think()
	if CLIENT then return end
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local at = self:GetOpenAt()
	if at == 0 then return end
	local t = CurTime() - at
	if t < OPEN and not Able(ply) then
		-- the hands were needed elsewhere. The cap is still on, or it is gone
		self.hgWant = nil
		if t < OFF then self:SetOpenAt(0) end
		return
	end
	-- the thread grinds, twice
	if self.hgTurns and self.hgTurns < 2 and t > 0.3 + 0.36 * self.hgTurns then
		self.hgTurns = self.hgTurns + 1
		self:EmitSound("physics/plastic/plastic_box_scrape_smooth_loop1.wav", 48, 170, 0.18, CHAN_ITEM)
		timer.Simple(0.16, function() if IsValid(self) then self:StopSound("physics/plastic/plastic_box_scrape_smooth_loop1.wav") end end)
	end
	if self.hgTurns == 2 and t > OFF then
		self.hgTurns = 3
		self:EmitSound("physics/plastic/plastic_box_impact_soft" .. math.random(4) .. ".wav", 52, 150, 0.4)
		self:EmitSound("ambient/levels/canals/toxic_slime_sizzle" .. math.random(2, 4) .. ".wav", 50, 130, 0.3)
	end
	if self.hgWant and t > OPEN and not ply:KeyDown(IN_ATTACK) then self:Throw(ply) end
end

function SWEP:Throw(ply)
	if self.hgThrowing or not Able(ply) then return end
	self.hgThrowing, self.hgWant = true, nil
	hg.WeaponToss(ply, self, 1)
	timer.Simple(hg.TOSS_WINDUP, function()
		if not IsValid(self) then return end
		self.hgThrowing = nil
		if not IsValid(ply) or not ply:Alive() or self:GetOwner() ~= ply or ply:GetActiveWeapon() ~= self then return end
		local kind = self.fracToss
		local jar = self:ReleaseThrow(ply)
		hg.ThrownFromHand(ply, self, jar, kind)
		ply:ViewPunch(Angle(2.4, 0.8, -3))
	end)
end

function SWEP:ReleaseThrow(ply)
	local jar = ents.Create("ent_hg_acidjar")
	if not IsValid(jar) then return end
	jar:SetPos(ply:GetShootPos() + ply:GetAimVector() * 8)
	jar:SetAngles(Angle(0, ply:EyeAngles().y, 0))
	jar.owner = ply
	jar.thrown = true
	jar:Spawn()
	local phys = jar:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity((ply:GetAimVector() + Vector(0, 0, 0.09)):GetNormalized() * 980 + ply:GetVelocity() * 0.5)
		phys:SetAngleVelocity(VectorRand() * 160 + Vector(0, 420, 0))
	end
	ply:EmitSound("weapons/slam/throw.wav", 55, math.random(92, 100), 0.6)
	if ply:IsPlayer() then ply:SelectWeapon("weapon_hands_sh") end
	self:Remove()
	return jar
end

if SERVER then return end

local function MakeModel(self, key, path)
	if not IsValid(self[key]) then
		self[key] = ClientsideModel(path)
		if IsValid(self[key]) then self[key]:SetNoDraw(true) end
	end
	return self[key]
end

-- where it sits in the right hand: the palm round it, standing the way the thumb points
local GRIP_POS, GRIP_ANG = Vector(3.3, -2.35, 3.1), Angle(0, 0, 180)

function SWEP:DrawWorldModel()
	local owner = self:GetOwner()
	if not IsValid(owner) or not owner:IsPlayer() then self:DrawWorldModel2() end
end
function SWEP:DrawWorldModel2()
	local mdl, cap = MakeModel(self, "model", self.WorldModel), MakeModel(self, "capModel", CAP)
	if not IsValid(mdl) or not IsValid(cap) then return end
	local owner = self:GetOwner()
	local pos, ang = self:GetPos(), self:GetAngles()
	if IsValid(owner) then
		local body = owner:IsPlayer() and hg.GetCurrentCharacter(owner) or owner
		local b = body:LookupBone("ValveBiped.Bip01_R_Hand")
		local m = b and body:GetBoneMatrix(b)
		if not m then return end
		pos, ang = LocalToWorld(GRIP_POS, GRIP_ANG, m:GetTranslation(), m:GetAngles())
	end
	mdl:SetPos(pos) mdl:SetAngles(ang) mdl:SetupBones()
	local t = self:GetOpenAt() > 0 and CurTime() - self:GetOpenAt() or 0
	if t < OPEN and not (self.hgCapGone and t > OFF) then
		local cp, ca = LocalToWorld(Vector(0, 0, 5.95 + 0.3 * math.Clamp((t - 0.3) / 0.6, 0, 1)), Angle(0, self.hgCapTurn or 0, 0), pos, ang)
		-- off it goes, in the left hand
		if self.hgCapHand and t > 0.86 then
			local k = math.Clamp((t - 0.86) / 0.12, 0, 1)
			local lb = owner:LookupBone("ValveBiped.Bip01_L_Hand")
			local lm = lb and owner:GetBoneMatrix(lb)
			if lm then
				local hp, ha = LocalToWorld(Vector(3.6, -1.7, 0), Angle(0, 0, -90), lm:GetTranslation(), lm:GetAngles())
				cp, ca = LerpVector(k, cp, hp), LerpAngle(k, ca, ha)
			end
		end
		cap:SetPos(cp) cap:SetAngles(ca) cap:SetupBones() cap:DrawModel()
		self.hgCapPos, self.hgCapAng = cp, ca
	end
	mdl:DrawModel()
end
function SWEP:OnRemove()
	if IsValid(self.model) then self.model:Remove() end
	if IsValid(self.capModel) then self.capModel:Remove() end
end

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	-- the throw takes the arm over from here (cl_item_hands.lua)
	local toss = ply.fracItem
	if toss and toss.toss and CurTime() - toss.at > 0.14 then self.hgHeldW = 0 return end
	local now = CurTime()
	local dt = math.Clamp(now - (self.hgHeldAt or now), 0, 0.1)
	self.hgHeldAt = now
	self.hgHeldW = math.Approach(self.hgHeldW or 0, 1, dt / 0.3)
	local speed = ply:GetVelocity():Length2D()
	self.hgRun = Lerp(1 - math.exp(-dt * 7), self.hgRun or 0, math.Clamp((speed - 90) / 160, 0, 1))
	self.hgStep = (self.hgStep or 0) + dt * (3.2 + speed * 0.036)
	local run, s = self.hgRun, math.sin(self.hgStep)
	local c = math.cos(self.hgStep * 2)
	local breath = math.sin(now * 1.5 + ply:EntIndex())
	local f, r, z = fr.fwd, fr.right, fr.up
	local openAt = self:GetOpenAt()
	local t = openAt > 0 and now - openAt or 0
	-- up in front of the chest to open it, carefully
	local up = openAt > 0 and H.Ease(t / 0.28) or 0
	-- open: held away from the body
	local ready = openAt > 0 and H.Ease((t - OPEN) / 0.35) or 0
	local twist = 0
	for i = 0, 1 do twist = twist + H.Ease((t - 0.3 - 0.36 * i) / 0.17) end
	local at = fr.mid + f * (Lerp(up, Lerp(run, 11.5, 9.5), 11) + 1.5 * ready + 2.5 * s * run)
		+ r * (Lerp(up, Lerp(run, 6.5, 8), 1.6) + 4.6 * ready)
		+ z * (Lerp(up, Lerp(run, -8.5, -9), -9.4) + 1.8 * ready + 0.2 * breath + 0.5 * c * math.min(speed / 90, 1))
	local tilt = 0.12 * up * math.sin((t - 0.3) / 0.36 * math.pi * 2)
	local fingers = f * 0.86 - r * (0.42 + 0.25 * up * (1 - ready)) + z * (0.08 + tilt)
	local ang = H.PalmAngle(fingers, -r * 0.86 - f * 0.45 + z * 0.02)
	H.ElbowOut(ply, fr, "R", 7, 12, -2)
	H.Place(ply, self, "R", H.Reach(fr, "R", H.WristFor(at, ang), 22), ang, H.Ease(self.hgHeldW))
	H.Fingers(ply, "R", { -24, -34, -22, w = self.hgHeldW, at = at - f * 1.5 - r * 1.3 + z * 0.8, atw = 1 })

	-- the left hand: over the cap, a turn, back, another turn, off with it and let go
	local away = H.Ease((t - 0.94) / 0.3)
	local w = openAt > 0 and H.Ease(t / 0.24) * (1 - H.Ease((t - 1.12) / 0.26)) or 0
	self.hgCapHand = w > 0.05
	if w <= 0.01 or not hg.CanUseLeftHand(ply) then
		if openAt == 0 then self.hgCapGone, self.hgCapTurn = nil, 0 end
	else
		local back = H.Ease((t - 0.49) / 0.15)
		local turned = 62 * twist - 62 * back
		self.hgCapTurn = 62 * twist
		-- (the jar stands on the palm side of the right hand)
		local jar = at + z * 5.7 + f * 0.4
		local spot = jar + z * (0.6 * twist / 2 + 3 * H.Ease((t - 0.86) / 0.12)) - r * (11 * away) - z * (6.5 * away) + f * (2 * away)
		local deg = math.rad(25 - turned)
		local dir = f * math.cos(deg) + r * math.sin(deg)
		local lang = H.PalmAngle((dir * 0.9 - z * 0.42):GetNormalized(), -z * 0.9 - dir * 0.42)
		ply.hgHemAt = FrameNumber()
		H.ElbowOut(ply, fr, "L", 12, 13, -4)
		H.Place(ply, self, "L", H.Reach(fr, "L", H.WristFor(spot, lang), 22), lang, w)
		local loose = math.max(back * (1 - H.Ease((t - 0.62) / 0.06)), H.Ease((t - 1.06) / 0.1))
		H.Fingers(ply, "L", { Lerp(loose, -30, -8), Lerp(loose, -40, -12), Lerp(loose, -24, -8), w = w, pinch = 1.5, pinchw = 0.25 * (1 - loose) })
	end
	-- the cap falls
	if openAt > 0 and t > 1.08 and not self.hgCapGone then
		self.hgCapGone = true
		if self.hgCapPos and t < 1.6 and hg.Acid and hg.Acid.Litter then
			local cpos, cang = self.hgCapPos, self.hgCapAng
			timer.Simple(0, function() hg.Acid.Litter(CAP, cpos, cang, -r * 45 + z * 15 + ply:GetVelocity(), 25) end)
		end
	end
end