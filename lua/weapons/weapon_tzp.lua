if SERVER then AddCSLuaFile() end
-- A can of TZP: hold the attack key, it is shaken, goes to the mouth and is breathed in for as
-- long as the key is down. What it does to them: homigrad/sh_tzp.lua
SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "TZP-Inhalant"
SWEP.Instructions = "A can of something nobody signed for. Hold LMB to breathe it in: you get lighter, faster and your voice goes up. Hold RMB behind somebody to force it on them. The label says no more than 10 seconds, and the label is right. Empty: hold RMB to aim at a head, LMB throws the can."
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
local PRESS = 0.2 -- an empty one: from the click until the thumb is down

function SWEP:InitializeAdd()
	self:SetHold(self.HoldType)
	self.modeValues = { [1] = 22 }
end

function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "HuffAt")  -- when the key went down, 0 = not at it
	self:NetworkVar("Float", 2, "GasAt")   -- when the gas comes
	self:NetworkVar("Float", 3, "OutAt")   -- when it was let go of
	self:NetworkVar("Float", 4, "Left")    -- seconds in the can
	self:NetworkVar("Float", 5, "EmptyAt") -- when the button of an empty one was pressed
	hg.CanThrow.Vars(self, 6)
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
		if self:GetLeft() <= 0 and hg.CanThrow.Think(self, ply) then self:Stop(ply) return end
		local can = org and not org.otrub and self:GetLeft() > 0 and ply:KeyDown(IN_ATTACK) and not org.rarmamputated and not ply:GetNWBool("BeingChoked", false)
			and ply:GetNWFloat("hgTF", 0) <= 0 and ply:GetNWFloat("hgTFAt", 0) <= 0 -- (sh_tzp_force.lua)
			and not IsValid(ply:GetNetVar("carryent"))
		if not can then
			if self:GetLeft() <= 0 and ply:KeyPressed(IN_ATTACK) and (self.empty or 0) < now then
				self.empty = now + 0.8
				self:SetEmptyAt(now)
				-- (once the thumb is down)
				timer.Simple(PRESS, function()
					if not IsValid(self) or not IsValid(ply) or self:GetOwner() ~= ply then return end
					Voice(ply, "press", 0.6, 84, 90)
					Voice(ply, "release", 0.3, 128, 140)
				end)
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

	function SWEP:Holster(wep)
		if self:GetThrowAt() > 0 and not self:GetGone() then return false end
		hg.CanThrow.Reset(self)
		self:Stop(self:GetOwner())
		return self.BaseClass.Holster(self, wep)
	end
	function SWEP:OnRemove() if self.hiss then self.hiss:Stop() self.hiss = nil end end
	function SWEP:OnDrop() self:Stop() if self:GetGone() then self:Remove() else hg.CanThrow.Reset(self) end end
	SWEP.OwnerChanged = SWEP.OnDrop
	-- how much is left goes with it into a pocket or a box
	function SWEP:SetInfo(info)
		self.modeValues = info
		self:SetLeft(istable(info) and info[1] or 22)
	end
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD() hg.CanThrow.HUD(self) end

---------------------------------------------------------------------------
-- the hand (called from hg.MainTPIKFunction in cl_tpik.lua)
---------------------------------------------------------------------------
local sin, cos, clamp, pi = math.sin, math.cos, math.Clamp, math.pi

-- 0, up to 1 at `top`, back to 0 at `len`
local function H_Bump(t, top, len)
	local E = hg.FracHands.Ease
	return E(t / top) * (1 - E((t - top) / (len - top)))
end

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

	-- at rest: held low in front with the thumb on the button. Now and then it is brought up
	-- and tilted to look at the label, and later weighed in the hand: is there still some in it
	local seed = self:EntIndex() * 1.7
	local cyc = (now + seed) % 15
	local idle = 1 - H.Ease(clamp(on and t / 0.2 or 1 - (now - self:GetOutAt()) / 0.7, 0, 1))
	-- an empty one: up a little, the thumb goes down, a puff
	local et = now - self:GetEmptyAt()
	local dry = et < 1.2 and H.Ease(et / (PRESS * 0.85)) * (1 - H.Ease((et - 0.6) / 0.55)) or 0
	st.dry = dry
	idle = idle * (1 - dry)
	if dry > 0 then
		st.press = math.max(st.press, H.Ease((et - PRESS * 0.6) / (PRESS * 0.4)) * (1 - H.Ease((et - PRESS - 0.16) / 0.16)))
	end
	local read = H.Ease((cyc - 1) / 1.1) * (1 - H.Ease((cyc - 4.4) / 1.2)) * idle
	local weigh = H.Ease((cyc - 8.4) / 0.5) * (1 - H.Ease((cyc - 10) / 0.7)) * idle
	local heft = sin((cyc - 8.4) * pi * 2 * 1.35) * weigh
	local drift = sin(now * 0.63 + seed * 2.3) * idle
	local breath = sin(now * 1.5 + seed)
	st.body = { read = read, weigh = weigh, heft = heft, breath = breath, up = up, on = on, sh = 0 }

	-- shaking: from the wrist, hard
	local sh = 0
	if shaking > 0 and t < shaking + 0.1 then
		sh = math.min(t / 0.08, 1) * (1 - H.Ease((t - shaking + 0.08) / 0.16))
	end
	local wave = sin(t * pi * 2 * 6.06)

	local fwd, right, z = fr.fwd, fr.right, fr.up
	local eye = ply:EyeAngles()
	local head = H.BoneMat(ply, "ValveBiped.Bip01_Head1")
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local mouth
	-- (in ones own eyes it is a little lower and further off than it is: the thumb is seen)
	if own then
		local cam = EyePos()
		if cam:DistToSqr(ply:EyePos()) > 40 * 40 then cam = ply:EyePos() end
		mouth = cam + eye:Forward() * 5.4 - eye:Up() * 4.4
	elseif head then mouth = head:GetTranslation() + head:GetAngles():Right() * 5.4 + head:GetAngles():Forward() * 0.9
	else mouth = fr.mid + fwd * 7 + z * 9 end

	-- which way the can stands (up) and its mouthpiece looks (nose)
	local cup = (z + right * (0.16 + 0.04 * drift - 0.42 * read + 0.1 * heft) - fwd * (0.1 + 0.02 * breath - 0.3 * read - 0.16 * heft - 0.12 * dry)):GetNormalized()
	local nose = (-right - fwd * (0.25 + 0.06 * drift + 0.45 * read - 0.7 * dry)):GetNormalized()
	st.body.sh = sh * wave
	if sh > 0 then
		cup = (cup + fwd * (0.42 * wave * sh) + right * (0.12 * sh)):GetNormalized()
	end
	if up > 0 then
		local mu = (eye:Up() - eye:Forward() * (own and 0.3 or 0.12)):GetNormalized()
		cup = LerpVector(up, cup, mu):GetNormalized()
		nose = LerpVector(up, nose, -eye:Forward()):GetNormalized()
	end
	nose = (nose - cup * nose:Dot(cup)):GetNormalized()

	local rest = fr.mid + fwd * (13 + 3.4 * read + 4 * dry + 2.6 * weigh + 2 * sh) + right * (6.6 + 0.35 * drift - 3 * read - 1.6 * dry - 0.6 * weigh)
		- z * (6 - 7 * read - 4.6 * dry - 4.4 * weigh - 1.5 * sh) + z * (0.2 * breath + 0.75 * heft)
	rest = rest + z * (2.4 * sh * wave) + fwd * (1.2 * sh) - right * (1.6 * sh) + z * (2.6 * sh)
	-- the fist round the can so that the mouthpiece is at the lips
	-- (a finger's breadth of air between them: the gas is seen going over)
	local there = mouth - nose * 3.3 - cup * 2.62 - eye:Up() * (0.1 * st.press * (1 + sin(now * 2.2))) + VectorRand(-0.025, 0.025) * st.press
	local arc = sin(up * pi)
	local grip = LerpVector(up, rest, there) + fwd * (2.5 * arc)

	-- fingers go round it from the far side: the palm looks where the mouthpiece does
	local ang = H.PalmAngle(nose:Cross(cup), nose)
	local wrist = grip - ang:Forward() * 3.5 - ang:Right() * 1.5
	H.ElbowOut(ply, fr, "R", 7 - 1.5 * up, 11 - 4 * up, 3)
	H.Place(ply, self, "R", H.Reach(fr, "R", wrist, 23), ang, H.Ease(st.w))
	-- the thumb comes up over the button before it goes down on it
	local over = (up * (1 - st.press) * 0.42 + 0.1 * (1 - st.press)) * (on and 1 or 0.4)
	-- (the fingers take a new hold of it while it is weighed)
	H.Fingers(ply, "R", { -34 + 5 * weigh, -44 + 6 * weigh, -30 + 3 * weigh, w = st.w, amp = 0.03 + 0.05 * weigh, rate = 3, at = grip + cup * (3.84 + over - 0.34 * st.press) - nose * 0.12, atw = math.max(up, dry, on and 1 or 0.8) })

	-- the can in the hand
	self.offsetVec = Vector(3.5, -1.5, 0)
	self.offsetAng = Angle(0, 0, 180) -- the mouthpiece looks where the palm does
	self.hgPress = st.press

	-- the other hand goes flat on the chest while it fills, and slides off with the breath
	local out = now - self:GetOutAt()
	st.chest = math.Approach(st.chest or 0, toMouth and 1 or 0, dt / (toMouth and 0.45 or 0.8))
	if st.chest > 0.01 and hg.CanUseLeftHand(ply) then
		local c = H.Ease(st.chest)
		local fill = on and now >= gas and 0.5 - 0.5 * cos(clamp((now - gas) % 1.75 / 1.75, 0, 1) * pi * 2) or 0
		local palm = fr.mid + fwd * (6.4 + 0.9 * fill) - z * (6.6 + 5 * (1 - c)) - right * (0.4 + 3 * (1 - c)) + z * (0.5 * fill)
		local a, w, pole = H.PalmAngle(right + z * 0.32 - fwd * 0.12, -fwd), nil, nil
		w, a, pole = H.Settle(ply, fr, "L", palm, a, 21)
		H.Pole(ply, "L", pole, c)
		H.Place(ply, self, "L", w, a, c)
		H.Fingers(ply, "L", { -10 - 6 * fill, -16, -12, w = c, amp = 0.06, rate = 2, spread = { 5, 1, -3, -7 } })
	end

	-- the gas: out of the nozzle, over the gap and in between the teeth (drawn below)
	if on and now >= gas and st.press > 0.8 then
		st.from, st.to, st.cup = grip + nose * 2.1 + cup * 2.62, mouth + nose * 0.9, cup
		st.spray = now
		hg.TZP.gas[self] = st
	end

	-- what was left in an empty one: a little puff
	local pressed = self:GetEmptyAt()
	if pressed > 0 and et > PRESS and et < 0.6 and st.dried ~= pressed then
		st.dried = pressed
		local from = grip + cup * 3 + nose * 2.2
		local em = ParticleEmitter(from)
		for i = 1, em and 12 or 0 do
			local p = em:Add("particle/smokesprites_000" .. math.random(9), from + nose * (i * 0.25))
			if p then
				p:SetVelocity(nose * math.Rand(14, 34) + z * math.Rand(1, 7) + VectorRand(-4, 4) + ply:GetVelocity())
				p:SetDieTime(math.Rand(0.45, 0.95))
				p:SetStartAlpha(170) p:SetEndAlpha(0)
				p:SetStartSize(math.Rand(0.5, 1)) p:SetEndSize(math.Rand(3, 5.5))
				p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-1.5, 1.5))
				p:SetAirResistance(140)
				p:SetColor(236, 230, 246)
			end
		end
		if em then em:Finish() end
	end

	-- breath and a little of the gas
	if ply == LocalPlayer() or EyePos():DistToSqr(ply:GetPos()) < 700 * 700 then
		local out = self:GetOutAt()
		if out > 0 and now - out > 0.3 and now - out < 1.1 and out ~= st.puffed and gas < out and (st.puff or 0) < now then
			st.puff = now + 0.05
			if now - out > 1 then st.puffed = out end
			local em = st.em or ParticleEmitter(mouth)
			st.em = em
			local k = 1 - clamp((now - out - 0.3) / 0.8, 0, 1)
			local p = em and em:Add("particle/smokesprites_000" .. math.random(9), mouth + eye:Forward() * 1.5)
			if p then
				p:SetVelocity(eye:Forward() * math.Rand(20, 30 + 34 * k) + VectorRand(-6, 6) + ply:GetVelocity())
				p:SetGravity(Vector(0, 0, 9))
				p:SetDieTime(math.Rand(0.9, 1.7))
				p:SetStartAlpha(60 + 75 * k) p:SetEndAlpha(0)
				p:SetStartSize(1.2) p:SetEndSize(math.Rand(11, 21))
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

-- the rest of the body goes along (hg.BodyDip in cl_item_hands.lua): lean, twist, knees
function SWEP:FracBody()
	local who = self:GetOwner()
	if IsValid(who) and who.hgTFSt and hg.TZP.Force then -- it is being forced on somebody
		local l, tw, d, ro, sf, nod = hg.TZP.Force.Body(who)
		if l then return l, tw, d, ro, sf, nod end
	end
	local st = self.hgT
	local b = st and st.body
	if not b then return end
	local now, w = CurTime(), st.w
	local out = now - self:GetOutAt()
	-- (the stance of the hold itself stands bent over: straightened)
	local lean = -8 + 0.9 * b.breath + 5 * b.read + 1.5 * b.weigh
	local twist = -4 * b.read + 2 * b.heft + 3.5 * b.sh
	local drop = 0.25 + 0.2 * b.breath + 0.5 * b.weigh + 0.6 * math.abs(b.sh)
	-- the chest fills with every breath of it, the back goes hollow
	if b.on and b.up > 0 then
		local huff = 0.5 - 0.5 * cos(clamp((now - self:GetGasAt()) % 1.75 / 1.75, 0, 1) * pi * 2)
		lean = Lerp(b.up, lean, -10 - 6 * huff)
		twist = twist - 3 * b.up
	elseif self:GetOutAt() > 0 and out < 1.6 then
		-- and it comes out again, bent over it a little
		local k = H_Bump(out, 0.35, 1.6)
		lean, drop = lean + 9 * k, drop + 1.6 * k
	end
	local dry = st.dry or 0
	lean, twist = lean + 2.5 * dry, twist - 2.5 * dry
	-- the head goes back for it, and is shaken once it is out: that went right to the top
	local roll, step, nod = 0, 0, 0
	if b.on and b.up > 0 then
		local gone = now - self:GetGasAt()
		nod = -9 * b.up - (gone > 0 and 3 * sin(clamp(gone % 1.75 / 1.75, 0, 1) * pi) or 0)
		step = -1.6 * b.up
		if gone > 0 then -- it hits: a shudder that goes through all of them
			local jolt = math.exp(-gone * 4)
			roll = sin(gone * 34) * 2.4 * jolt
			lean = lean - 5 * jolt
			drop = drop + 0.8 * jolt
		end
	elseif self:GetOutAt() > 0 and out < 2.4 and self:GetGasAt() < self:GetOutAt() then
		local k = H_Bump(out, 0.4, 1.5)
		nod = 13 * k
		local s = H_Bump(out - 1, 0.25, 1.3)
		if out > 1 then
			twist = twist + sin((out - 1) * 19) * 6 * s
			roll = sin((out - 1) * 19 + 0.8) * 3.5 * s
			nod = nod - 5 * s
		end
	end
	-- and as long as it is in them they do not stand still: it all sways
	local ply = self:GetOwner()
	local hi = IsValid(ply) and hg.TZP.High(ply) or 0
	if hi > 0.05 then
		roll = roll + sin(now * 1.3) * 3 * hi
		twist = twist + sin(now * 0.83 + 1) * 4 * hi
		nod = nod + sin(now * 1.7) * 3 * hi
		drop = drop + (0.5 + 0.5 * sin(now * 2.6)) * 0.7 * hi
	end
	return lean * w, twist * w, drop * w, roll * w, step * w, nod * w
end

---------------------------------------------------------------------------
-- the gas between the can and the mouth. It is drawn where both of them are now, so it goes
-- with the head: a hard thin jet, and what goes wide of it, hangs there and is sucked in after
---------------------------------------------------------------------------
hg.TZP.gas = hg.TZP.gas or {}
local PUFF = {}
for i = 1, 6 do PUFF[i] = Material("particle/smokesprites_000" .. i) end
local JET = Material("particle/smokesprites_0010")
hook.Add("PostDrawTranslucentRenderables", "hg_tzp_gas", function(depth, sky, sky3)
	local all = hg.TZP.gas
	if sky or sky3 or next(all) == nil then return end
	local now, dt = CurTime(), clamp(FrameTime(), 0, 0.05)
	for wep, st in pairs(all) do
		local bits = st.bits or {}
		st.bits = bits
		if not IsValid(wep) or not IsValid(wep:GetOwner()) or now - st.spray > 1 then all[wep] = nil st.bits = nil continue end
		local from, to, cup = st.from, st.to, st.cup
		if EyePos():DistToSqr(from) > 700 * 700 then continue end
		local spraying = now - st.spray < 0.06
		if st.lit ~= FrameNumber() then
			st.lit = FrameNumber()
			local l = render.ComputeLighting(from, vector_up) + render.GetLightColor(from)
			st.l = clamp((l.x + l.y + l.z) / 3 * 0.8 + 0.22, 0.22, 1)
			st.owe = math.min((st.owe or 0) + (spraying and dt * 62 or 0), 4)
			while st.owe >= 1 and #bits < 44 do
				st.owe = st.owe - 1
				local wide = math.random() < 0.42
				local a = math.Rand(0, pi * 2)
				bits[#bits + 1] = { at = now, len = wide and math.Rand(0.5, 0.95) or math.Rand(0.14, 0.24), wide = wide, x = cos(a), y = sin(a), r = wide and math.Rand(0.9, 2.6) or math.Rand(0.05, 0.3), rot = math.Rand(0, 360), spin = math.Rand(-160, 160), m = math.random(6) }
			end
		end
		local go = to - from
		local along = go:GetNormalized()
		local side = along:Cross(cup):GetNormalized()
		local top = side:Cross(along)
		local c = st.l
		if spraying then
			render.SetMaterial(JET)
			for i = 1, 5 do
				local k = (i - 0.5) / 5
				local s = 0.42 + 0.75 * k
				render.DrawSprite(from + go * k + VectorRand(-0.05, 0.05) * (1 + 2 * k), s, s, Color(246 * c, 240 * c, 255 * c, 150 - 60 * k))
			end
		end
		for i = #bits, 1, -1 do
			local b = bits[i]
			local k = (now - b.at) / b.len
			if k >= 1 then table.remove(bits, i) continue end
			local pos, size, al
			if b.wide then
				-- out, hangs, and then the breath takes it
				local e = 1 - (1 - math.min(k * 2.4, 1)) ^ 2
				local s = clamp((k - 0.42) / 0.58, 0, 1) ^ 2.2
				pos = from + go * (0.55 * e) + (side * b.x + top * (b.y + 0.35)) * (b.r * e)
				pos = LerpVector(s, pos, to)
				size = (0.6 + 2.7 * e) * (1 - 0.85 * s)
				al = 92 * math.min(k * 6, 1) * (1 - 0.6 * s)
			else
				pos = from + go * k + (side * b.x + top * b.y) * (b.r * sin(k * pi) * 2)
				size = 0.4 + 1.1 * sin(k * pi)
				al = 190 * (1 - k * 0.6)
			end
			local rot = math.rad(b.rot + b.spin * (now - b.at))
			render.SetMaterial(PUFF[b.m])
			local col = Color(238 * c, 228 * c, 250 * c, al)
			local n = (EyePos() - pos):GetNormalized()
			render.DrawQuadEasy(pos, n, size, size, col, math.deg(rot))
		end
	end
end)

-- what the face does (autorun/client/hg_pain_face_cl.lua)
function hg.TZP.Face(ply)
	if ply.hgTFVicSt and hg.TZP.Force then return hg.TZP.Force.Face(ply) end
	local hi = hg.TZP.High(ply)
	local wep = ply:GetActiveWeapon()
	local st = IsValid(wep) and wep:GetClass() == "weapon_tzp" and wep.hgT
	local list, jaw, shut = {}, 0, 0
	if st then
		local now = CurTime()
		if wep:GetHuffAt() > 0 then
			local u = clamp(st.up, 0, 1)
			jaw = 0.42 * u
			list.breath = 0.8 * u
			if now >= wep:GetGasAt() then
				local jolt = math.exp(-(now - wep:GetGasAt()) * 2.2)
				list.grimace = 0.7 * jolt
				shut = math.max(0.55, jolt)
			end
		else
			local out = now - wep:GetOutAt()
			if out < 2.4 and wep:GetGasAt() < wep:GetOutAt() then
				jaw = 0.5 * H_Bump(out, 0.4, 1.4)
				list.moan = 0.7 * H_Bump(out, 0.4, 1.4)
				if out > 1 then shut, list.squint = H_Bump(out - 1, 0.2, 1), H_Bump(out - 1, 0.2, 1.3) end
			end
		end
	end
	if hi > 0.1 and not (st and wep:GetHuffAt() > 0) then list.startle = 0.35 * hi end
	-- what somebody who is high makes of everybody else (homigrad/cl_tzp_faces.lua)
	local goofy = hg.TZP.Goofy and hg.TZP.Goofy(ply) or 0
	if goofy > 0.02 then
		list.goofy = goofy
		jaw = math.max(jaw, (0.2 + 0.07 * sin(CurTime() * 2.3 + ply:EntIndex())) * goofy)
		shut = shut * (1 - goofy)
	end
	if next(list) == nil and jaw <= 0 then return end
	return list, jaw, shut
end

-- the button goes down with the thumb
function SWEP:AfterDrawModel(model)
	model:ManipulateBonePosition(1, Vector(0, 0, -0.34 * (IsValid(self:GetOwner()) and self.hgPress or 0)))
	model:SetupBones()
end

-- an empty one can be thrown (homigrad/sh_empty_throw.lua)
local OwnHold, OwnBody = SWEP.FracHold, SWEP.FracBody
function SWEP:FracHold(ply, ent)
	OwnHold(self, ply, ent)
	if ent == ply and self:GetLeft() <= 0 then hg.CanThrow.Hold(self, ply) end
end
function SWEP:FracBody() return hg.CanThrow.Body(self, OwnBody(self)) end
function SWEP:DrawWorldModel2(nodraw) return self.BaseClass.DrawWorldModel2(self, nodraw or self:GetGone()) end