if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.Primary.Automatic = true
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.Slot = 5
SWEP.SlotPos = 1
SWEP.WorkWithFake = true
SWEP.offsetVec = Vector(3.5, -1.5, 0)
SWEP.offsetAng = Angle(0, 0, 180)
SWEP.showstats = false
SWEP.DeploySnd = ""
SWEP.HolsterSnd = ""
SWEP.ShouldDeleteOnFullUse = false
function SWEP:Animation() end
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:Heal() end
-- Pepper spray: hold attack, the arm goes out and a cone of it comes. In the face it blinds
-- (homigrad/sh_eyes_hurt.lua: stumbling, hands over the eyes, coughing)
SWEP.PrintName = "Pepper Spray"
SWEP.Instructions = "Hold LMB and point it at the face. They can't see or fight for a while. Masks stop it. Empty: hold RMB to aim at a head, LMB throws the can."
SWEP.Category = "ZCity Other"
SWEP.WorldModel = "models/fractured/pepperspray.mdl"
SWEP.FallSnd = "physics/metal/soda_can_impact_soft2.wav"
SWEP.modeNames = { [1] = "spray" }
SWEP.modeValuesdef = { [1] = { 6, true } }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_pepperspray.png")
	SWEP.IconOverride = "vgui/icons/ico_pepperspray.png"
	SWEP.BounceWeaponIcon = false
end
local RAISE, FAR = 0.28, 190
function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 6 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "SprayAt")
	self:NetworkVar("Float", 2, "Left")
	hg.CanThrow.Vars(self, 3)
	if SERVER then self:SetLeft(6) end
end
if SERVER then
	function SWEP:Stop()
		if self:GetSprayAt() > 0 then self:SetSprayAt(0) end
		if self.hiss then self.hiss:Stop() self.hiss = nil end
	end
	local function Face(p)
		local b = hg.GetCurrentCharacter(p)
		local id = IsValid(b) and b:LookupBone("ValveBiped.Bip01_Head1")
		local m = id and b:GetBoneMatrix(id)
		if not m then return p:EyePos(), p:GetAimVector() end
		return m:GetTranslation() + m:GetAngles():Right() * 3, b == p and p:GetAimVector() or m:GetAngles():Right()
	end
	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, now = self:GetOwner(), CurTime()
		self:NextThink(now)
		if not IsValid(ply) or not ply:IsPlayer() then return true end
		if self:GetLeft() <= 0 and hg.CanThrow.Think(self, ply) then self:Stop() return true end
		local dt = math.min(now - (self.tick or now), 0.1)
		self.tick = now
		local org = ply.organism
		if not org or org.otrub or org.rarmamputated or not ply:KeyDown(IN_ATTACK) or self:GetLeft() <= 0 then self:Stop() return true end
		if self:GetSprayAt() <= 0 then self:SetSprayAt(now) end
		if now < self:GetSprayAt() + RAISE then return true end
		if not self.hiss then self.hiss = CreateSound(self, "fractured/tzp/hiss.wav") self.hiss:SetSoundLevel(68) self.hiss:PlayEx(1, 78) end
		self:SetLeft(math.max(self:GetLeft() - dt, 0))
		self.modeValues[1] = self:GetLeft()
		if self:GetLeft() <= 0 and ply.Notify then ply:Notify("The can is empty.", 2, "pepper_empty", 0) end
		if now < (self.hitNext or 0) then return true end
		self.hitNext = now + 0.1
		local dir = ply:GetAimVector()
		local src = ply:GetShootPos() + dir * 14 - Vector(0, 0, 4)
		for _, v in player.Iterator() do
			if v == ply or not v:Alive() or not v.organism then continue end
			local eye, look = Face(v)
			local to = eye - src
			local d = to:Length()
			if d > FAR or to:Dot(dir) < 0 or (to - dir * to:Dot(dir)):Length() > 7 + d * 0.13 or look:Dot(dir) > 0.25 then continue end
			if util.TraceLine({ start = src, endpos = eye, mask = MASK_SOLID_BRUSHONLY }).Hit or hg.EyesHurt.Protected(v) then continue end
			v.hgPepper = (now - (v.hgPepperAt or 0) > 4 and 0 or v.hgPepper or 0) + 0.1 * (1.6 - d / FAR)
			v.hgPepperAt = now
			if v.hgPepper > 0.15 and (v.hgPepperNext or 0) < now then
				v.hgPepperNext = now + 0.8
				local k = math.Clamp(0.55 + v.hgPepper * 0.6, 0, 1)
				v.organism.painadd = (v.organism.painadd or 0) + 9 * k
				hg.HurtEyes(v, hg.EyesHurt.GAS, k, 8 + 9 * k)
				local dmg = DamageInfo()
				dmg:SetAttacker(ply) dmg:SetInflictor(self) dmg:SetDamageType(DMG_NERVEGAS)
				hook.Run("HomigradDamage", v, dmg, HITGROUP_HEAD, hg.GetCurrentCharacter(v), 0.6)
			end
		end
		return true
	end
	function SWEP:Holster(w)
		if self:GetThrowAt() > 0 and not self:GetGone() then return false end
		self:Stop()
		hg.CanThrow.Reset(self)
		return self.BaseClass.Holster(self, w)
	end
	function SWEP:OnRemove() self:Stop() end
	function SWEP:OnDrop() self:Stop() if self:GetGone() then self:Remove() else hg.CanThrow.Reset(self) end end
	SWEP.OwnerChanged = SWEP.OnDrop
	function SWEP:SetInfo(info) self.modeValues = info self:SetLeft(istable(info) and tonumber(info[1]) or 6) end
	return
end
function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD() hg.CanThrow.HUD(self) end
function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT or { at = now, w = 0, up = 0 }
	self.hgT = st
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.w = now, math.Approach(st.w, 1, dt / 0.35)
	local on = self:GetSprayAt() > 0
	st.up = math.Approach(st.up, on and 1 or 0, dt / (on and RAISE or 0.4))
	local up = E(st.up)
	local spray = on and now > self:GetSprayAt() + RAISE and self:GetLeft() > 0
	local f, r, z, e = fr.fwd, fr.right, fr.up, ply:EyeAngles()
	local look = e:Forward()
	-- its nozzle looks away from the palm's thumb side: straight ahead
	local cup = LerpVector(up, z - f * 0.1 + r * 0.12, e:Up() * 0.98 + look * 0.06):GetNormalized()
	local nose = LerpVector(up, -r, -e:Right())
	nose = (nose - cup * nose:Dot(cup)):GetNormalized()
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local eye = own and EyePos() or ply:EyePos()
	local grip = LerpVector(up, fr.mid + f * 12.5 + r * 6.5 - z * 7.5, eye + look * (own and 21 or 23) + e:Right() * 3 - e:Up() * 5.5) + (spray and VectorRand(-0.06, 0.06) or vector_origin)
	local ang = H.PalmAngle(nose:Cross(cup), nose)
	H.ElbowOut(ply, fr, "R", 7 - 2 * up, 11 - 2 * up, 3 + 4 * up)
	H.Place(ply, self, "R", H.Reach(fr, "R", grip - ang:Forward() * 3.5 - ang:Right() * 1.1, 24.5), ang, E(st.w))
	self.hgPress = math.Approach(self.hgPress or 0, spray and 1 or 0, dt / 0.08)
	H.Fingers(ply, "R", { -36, -46, -32, w = st.w, at = grip + cup * (3.75 - 0.2 * self.hgPress), atw = 1 })
	-- the other hand up between them and you
	if up > 0 and hg.CanUseLeftHand(ply) then
		local la = H.PalmAngle(z * 0.85 + r * 0.3 + look * 0.15, look)
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 9, 8, 1)
		H.Place(ply, self, "L", H.Reach(fr, "L", fr.mid + f * 12 - r * 7.5 - z * 1, 21), la, up)
		H.Fingers(ply, "L", { -4, -8, -6, w = up, spread = { 7, 2, -4, -9 } })
	end
	st.b = up
	if spray and (st.next or 0) < now and EyePos():DistToSqr(grip) < 1500 * 1500 then
		st.next = now + 0.012
		st.em = st.em or ParticleEmitter(grip)
		for _ = 1, 2 do
			local p = st.em and st.em:Add("particle/smokesprites_000" .. math.random(9), grip + cup * 3 + look * 1.5)
			if p then
				p:SetVelocity((look + VectorRand(-0.075, 0.075)) * math.Rand(330, 520) + ply:GetVelocity()) p:SetAirResistance(115) p:SetGravity(Vector(0, 0, -26))
				p:SetDieTime(math.Rand(0.4, 0.75)) p:SetStartAlpha(105) p:SetEndAlpha(0) p:SetStartSize(0.5) p:SetEndSize(math.Rand(7, 15)) p:SetRoll(math.Rand(0, 360)) p:SetColor(222, 122, 54)
			end
		end
	elseif not spray and st.em and (st.next or 0) < now - 2 then st.em:Finish() st.em = nil end
end
function SWEP:FracBody()
	local k = self.hgT and self.hgT.b or 0
	-- leaning away from it, the face turned off
	return -7 * k, -9 * k, 1.2 * k, 3 * k, -2 * k, 4 * k
end
function SWEP:AfterDrawModel(m) m:ManipulateBonePosition(1, Vector(0, 0, -0.18 * (IsValid(self:GetOwner()) and self.hgPress or 0))) m:SetupBones() end

-- an empty one can be thrown (homigrad/sh_empty_throw.lua)
local OwnHold, OwnBody = SWEP.FracHold, SWEP.FracBody
function SWEP:FracHold(ply, ent)
	OwnHold(self, ply, ent)
	if ent == ply and self:GetLeft() <= 0 then hg.CanThrow.Hold(self, ply) end
end
function SWEP:FracBody() return hg.CanThrow.Body(self, OwnBody(self)) end
function SWEP:DrawWorldModel2(nodraw) return self.BaseClass.DrawWorldModel2(self, nodraw or self:GetGone()) end