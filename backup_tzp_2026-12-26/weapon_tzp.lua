if SERVER then AddCSLuaFile() end
-- A can of TZP: hold the attack key, it is shaken, goes to the mouth and is breathed in for as
-- long as the key is down. What it does to them: homigrad/sh_tzp.lua
SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "TZP-Inhalant"
SWEP.Instructions = "A can of something nobody signed for. Hold LMB to breathe it in: you get lighter, faster and your voice goes up. The label says no more than 10 seconds, and the label is right."
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.Primary.Automatic = true
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/fractured/tzp.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_tzp.png")
	SWEP.IconOverride = "vgui/icons/ico_tzp.png"
	SWEP.BounceWeaponIcon = false
end
SWEP.Slot = 5
SWEP.SlotPos = 1
SWEP.WorkWithFake = true
SWEP.offsetVec = Vector(3.5, -1.5, 0)
SWEP.offsetAng = Angle(0, 0, 180)
SWEP.modeNames = { [1] = "gas" }
SWEP.modeValuesdef = { [1] = { 22, true } }
SWEP.showstats = false
SWEP.DeploySnd = "fractured/tzp/shake2.wav"
SWEP.HolsterSnd = ""
SWEP.FallSnd = "physics/metal/soda_can_impact_soft2.wav"
SWEP.ShouldDeleteOnFullUse = false

local SHAKE, RAISE = 0.72, 0.38 -- seconds

function SWEP:InitializeAdd()
	self:SetHold(self.HoldType)
	self.modeValues = { [1] = 22 }
end

function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "HuffAt")  -- when the key went down, 0 = not at it
	self:NetworkVar("Float", 2, "GasAt")   -- when the gas comes
	self:NetworkVar("Float", 3, "OutAt")   -- when it was let go of
	self:NetworkVar("Float", 4, "Left")    -- seconds in the can
	if SERVER then self:SetLeft(22) end
end

function SWEP:Animation() end
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:Heal() end

if SERVER then
	local function Voice(ply, name, vol, lo, hi)
		local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		ent:EmitSound("fractured/tzp/" .. name .. ".wav", 62, math.random(lo or 97, hi or 104), vol or 0.8, CHAN_AUTO)
	end

	function SWEP:Stop(ply)
		if self:GetHuffAt() <= 0 then return end
		local had = self.gas
		self:SetHuffAt(0)
		self:SetOutAt(CurTime())
		self.gas = nil
		if self.hiss then self.hiss:Stop() self.hiss = nil end
		if not IsValid(ply) then return end
		if had then
			Voice(ply, "release", 0.7)
			timer.Simple(0.3, function()
				if not IsValid(ply) or not ply:Alive() then return end
				Voice(ply, "exhale", 0.8)
				local dose = hg.TZP.on[ply] and hg.TZP.on[ply].dose or 0
				if math.random() < 0.12 + dose * 0.05 then
					local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
					ent:EmitSound("ambient/voices/cough" .. math.random(4) .. ".wav", 62, math.random(98, 108), 0.7)
				end
			end)
		end
		self.lastHuff = CurTime()
	end

	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply = self:GetOwner()
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local org = ply.organism
		local now = CurTime()
		local can = org and not org.otrub and self:GetLeft() > 0 and ply:KeyDown(IN_ATTACK) and not org.rarmamputated and not ply:GetNWBool("BeingChoked", false)
			and not IsValid(ply:GetNetVar("carryent"))
		if not can then
			if self:GetLeft() <= 0 and ply:KeyPressed(IN_ATTACK) and (self.empty or 0) < now then
				self.empty = now + 0.4
				Voice(ply, "press", 0.35, 80, 86)
			end
			self:Stop(ply)
			return
		end
		if self:GetHuffAt() <= 0 then
			if now - self:GetOutAt() < 0.35 then return end
			-- shaken again only if it has been standing
			local shake = now - (self.lastHuff or -99) > 6
			self:SetHuffAt(now)
			self:SetGasAt(now + (shake and SHAKE or 0) + RAISE)
			self.nextShake = shake and now + 0.06 or now + 99
			self.shakes = 0
		end
		if now >= (self.nextShake or 0) and self.shakes < 4 then
			self.shakes = self.shakes + 1
			self.nextShake = now + 0.165
			Voice(ply, "shake" .. math.random(4), 0.75, 94, 108)
		end
		if now >= self:GetGasAt() then
			if not self.gas then
				self.gas = now
				Voice(ply, "press", 0.8)
				self.breath = now
				self.hiss = CreateSound(self, "fractured/tzp/hiss.wav")
				self.hiss:SetSoundLevel(60)
				self.hiss:PlayEx(0.7, 100)
			end
			if now >= self.breath then
				self.breath = now + 1.75
				Voice(ply, "inhale", 0.85, 96, 106)
			end
			local dt = math.min(now - (self.tick or now), 0.1)
			self:SetLeft(math.max(self:GetLeft() - dt, 0))
			self.modeValues[1] = self:GetLeft()
			if self.hiss then self.hiss:ChangePitch(100 + math.Clamp(6 - self:GetLeft(), 0, 6) * 5, 0.2) end
			hg.TZP.Inhale(ply, dt)
			if self.poisoned2 then org.poison4 = CurTime() self.poisoned2 = nil end
			if self:GetLeft() <= 0 and ply.Notify then ply:Notify("The can is empty.", 2, "tzp_empty", 0) end
		end
		self.tick = now
		self:NextThink(now)
		return true
	end

	function SWEP:Holster(wep) self:Stop(self:GetOwner()) return self.BaseClass.Holster(self, wep) end
	function SWEP:OnRemove() if self.hiss then self.hiss:Stop() self.hiss = nil end end
	function SWEP:OnDrop() self:Stop() end
	function SWEP:OwnerChanged() self:Stop() end
	-- how much is left goes with it into a pocket or a box
	function SWEP:SetInfo(info)
		self.modeValues = info
		self:SetLeft(istable(info) and info[1] or 22)
	end
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD() end

---------------------------------------------------------------------------
-- the hand (called from hg.MainTPIKFunction in cl_tpik.lua)
---------------------------------------------------------------------------
local sin, cos, clamp, pi = math.sin, math.cos, math.Clamp, math.pi

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local now = CurTime()
	local st = self.hgT
	if not st then st = { at = now, up = 0, press = 0, w = 0 } self.hgT = st end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	st.w = math.Approach(st.w, 1, dt / 0.35)

	local began, gas = self:GetHuffAt(), self:GetGasAt()
	local on = began > 0
	local shaking = on and clamp((gas - RAISE - began), 0, 1) or 0
	local t = now - began
	local toMouth = on and now >= gas - RAISE
	st.up = math.Approach(st.up, toMouth and 1 or 0, dt / (toMouth and RAISE or 0.5))
	st.press = math.Approach(st.press, on and now >= gas and 1 or 0, dt / 0.09)
	local up = H.Ease(st.up)

	-- at rest: low in front, turned over now and then to read it, or tossed round once
	local seed = self:EntIndex() * 1.7
	local cyc = (now + seed) % 11
	local idle = 1 - H.Ease(clamp(on and t / 0.2 or 1 - (now - self:GetOutAt()) / 0.7, 0, 1))
	local read = H.Ease(cyc / 0.7) * (1 - H.Ease((cyc - 2.6) / 0.8)) * idle
	local toss = clamp((cyc - 6) / 0.62, 0, 1)
	local air = toss > 0 and toss < 1 and sin(toss * pi) * idle or 0
	local breath = sin(now * 1.5 + seed)

	-- shaking: from the wrist, hard
	local sh = 0
	if shaking > 0 and t < shaking + 0.1 then
		sh = math.min(t / 0.08, 1) * (1 - H.Ease((t - shaking + 0.08) / 0.16))
	end
	local wave = sin(t * pi * 2 * 6.06)

	local fwd, right, z = fr.fwd, fr.right, fr.up
	local eye = ply:EyeAngles()
	local head = H.BoneMat(ply, "ValveBiped.Bip01_Head1")
	local mouth = head and head:GetTranslation() + eye:Forward() * 5.6 + eye:Up() * 0.6 or fr.mid + fwd * 7 + z * 9

	-- which way the can stands (up) and its mouthpiece looks (nose)
	local cup = (z + right * (0.16 + 0.1 * breath * 0.2) - fwd * (0.1 - 0.35 * read) - right * 0.5 * read):GetNormalized()
	local nose = (-right - fwd * (0.25 + 0.5 * read)):GetNormalized()
	if sh > 0 then
		cup = (cup + fwd * (0.42 * wave * sh) + right * (0.12 * sh)):GetNormalized()
	end
	if up > 0 then
		local mu = (eye:Up() + eye:Forward() * 0.24):GetNormalized()
		cup = LerpVector(up, cup, mu):GetNormalized()
		nose = LerpVector(up, nose, -eye:Forward()):GetNormalized()
	end
	nose = (nose - cup * nose:Dot(cup)):GetNormalized()

	local rest = fr.mid + fwd * (13.5 - 1.5 * read) + right * (5.6 - 2.6 * read) - z * (6.4 - 3.2 * read) + z * (0.18 * breath) + z * (0.9 * air)
	rest = rest + z * (2.4 * sh * wave) + fwd * (1.2 * sh) - right * (1.6 * sh) + z * (2.6 * sh)
	-- the fist round the can so that the mouthpiece is at the lips
	local there = mouth - nose * 2.1 - cup * 3.0 - eye:Up() * (0.12 * st.press * (1 + sin(now * 2.2)))
	local arc = sin(up * pi)
	local grip = LerpVector(up, rest, there) + fwd * (2.5 * arc)

	-- fingers go round it from the far side: the palm looks where the mouthpiece does
	local ang = H.PalmAngle(nose:Cross(cup), nose)
	local wrist = grip - ang:Forward() * 3.5 - ang:Right() * 1.5
	H.ElbowOut(ply, fr, "R", 7 - 1.5 * up, 11 - 4 * up, 3)
	H.Place(ply, self, "R", H.Reach(fr, "R", wrist, 23), ang, H.Ease(st.w))
	local open = air
	H.Fingers(ply, "R", { -34 + 24 * open, -44 + 26 * open, -30 + 16 * open, w = st.w, amp = 0.03, rate = 3, at = grip + cup * (3.62 - 0.26 * st.press), atw = (1 - open) * math.max(up, on and 1 or 0.35) })

	-- the can in the hand
	local spin = toss > 0 and toss < 1 and 360 * H.Ease(toss) * (idle > 0.5 and 1 or 0) or 0
	self.offsetVec = Vector(3.5 + 0.6 * air, -1.5 - 0.4 * air, -2.6 * air)
	local a = Angle(0, 0, 180) -- the mouthpiece looks where the palm does
	a:RotateAroundAxis(Vector(0, 0, 1), spin)
	self.offsetAng = a
	self.hgPress = st.press

	-- breath and a little of the gas
	if ply == LocalPlayer() or EyePos():DistToSqr(ply:GetPos()) < 700 * 700 then
		local out = self:GetOutAt()
		if out > 0 and now - out > 0.3 and now - out < 1.1 and out ~= st.puffed and gas < out and (st.puff or 0) < now then
			st.puff = now + 0.05
			if now - out > 1 then st.puffed = out end
			local em = st.em or ParticleEmitter(mouth)
			st.em = em
			local p = em and em:Add("particle/smokesprites_000" .. math.random(9), mouth + eye:Forward() * 1.5)
			if p then
				p:SetVelocity(eye:Forward() * math.Rand(26, 46) + VectorRand(-5, 5) + ply:GetVelocity())
				p:SetDieTime(math.Rand(0.7, 1.3))
				p:SetStartAlpha(26) p:SetEndAlpha(0)
				p:SetStartSize(1) p:SetEndSize(math.Rand(7, 11))
				p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-1, 1))
				p:SetAirResistance(90)
				p:SetColor(206, 192, 226)
			end
		elseif st.em and now - out > 3 then
			st.em:Finish()
			st.em = nil
		end
	end
end

-- the button goes down with the thumb
function SWEP:AfterDrawModel(model)
	model:ManipulateBonePosition(1, Vector(0, 0, -0.26 * (IsValid(self:GetOwner()) and self.hgPress or 0)))
	model:SetupBones()
end