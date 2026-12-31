if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.Primary.Automatic = false
SWEP.HoldType = "normal" -- (the same as empty hands, or the body jumps when the packet is put away)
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
-- A packet of cigarettes. Attack: it is opened and lifted to the mouth, the lips take one out of it, the
-- packet is put away, the lighter comes up under it. From then on it burns by itself in a hand that is
-- free (homigrad/sh_smoke.lua, which moves the arms here as well)
SWEP.PrintName = "Cigarettes"
SWEP.Instructions = "LMB: light one. It calms you down and steadies the hands. It stays in your left hand while you hold a pistol. With empty hands: R flicks it away, and so does raising your fists. One after the other makes you cough."
SWEP.WorldModel = "models/weapons/stalker/cigarette/w_cigarettestandalone.mdl"
SWEP.FallSnd = "physics/cardboard/cardboard_box_impact_soft1.wav"
SWEP.modeNames = { [1] = "cigarettes" }
SWEP.modeValuesdef = { [1] = { 6, true } }
SWEP.LIT, SWEP.LEN = 5.4, 6.67 -- when it burns, when the hands are done with the packet
if CLIENT then
	SWEP.WepSelectIcon = Material("entities/stalker_cigarettestandalone_consumable.png")
	SWEP.IconOverride = "entities/stalker_cigarettestandalone_consumable.png"
	SWEP.BounceWeaponIcon = false
end
local CIG = "weapons/stalker/cigstandalone/ciga0"
function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 6 } end
function SWEP:SetupDataTablesAdd() self:NetworkVar("Float", 1, "LightAt") end
function SWEP:Think() self:SetHold(self.HoldType) end

if SERVER then
	function SWEP:Quiet()
		if self:GetLightAt() > 0 and CurTime() - self:GetLightAt() < self.LEN then
			for i = 1, 2 do self:StopSound(CIG .. i .. ".ogg") end
		end
		self:SetLightAt(0)
	end
	function SWEP:PrimaryAttack()
		local ply, now = self:GetOwner(), CurTime()
		if not IsValid(ply) or not ply:IsPlayer() or now < (self.nextUse or 0) then return end
		local org = ply.organism
		if not org or org.otrub or org.rarmamputated or ply:WaterLevel() > 2 then return end
		self.nextUse = now + 0.8
		if hg.Smoke.Of(ply) then hg.Smoke.Flick(ply) return end
		if (self.modeValues[1] or 0) <= 0 then return end
		self.nextUse = now + self.LEN + 0.4
		self:SetLightAt(now)
		local function At(t, fn)
			timer.Simple(t, function()
				if IsValid(self) and IsValid(ply) and ply:Alive() and ply:GetActiveWeapon() == self and math.abs(self:GetLightAt() - now) < 0.05 then fn() end
			end)
		end
		self:EmitSound(CIG .. "1.ogg", 58, 140, 1)
		At(3.25, function() self:EmitSound("zippoopen.mp3", 52, 100, 0.45) end)
		At(4.167, function() self:EmitSound(CIG .. "2.ogg", 56, 100, 0.8) end)
		At(5.95, function() self:EmitSound("zippoclose.mp3", 52, 100, 0.4) end)
		At(self.LIT, function()
			self.modeValues[1] = self.modeValues[1] - 1
			self:SetNetVar("modeValues", self.modeValues)
			hg.Smoke.Light(ply, self)
		end)
		At(self.LEN, function()
			-- the packet is in the pocket, the hands are free for the cigarette
			ply:SelectWeapon("weapon_hands_sh")
			if self.modeValues[1] <= 0 then self:SpawnGarbage(self.WorldModel) self:Remove() end
		end)
	end
	function SWEP:Holster(w) self:Quiet() return baseclass.Get("weapon_bandage_sh").Holster(self, w) end
	function SWEP:OnDrop() self:Quiet() end
	return
end

-- what the two hands do, on one clock (seconds since the click). The left one brings the packet up, the
-- thumb pushes it open, a jerk of the wrist and one of them stands out; the lips take it. The packet goes
-- away on the left while the lighter comes up on the right, and the left hand is back in time to
-- shield the flame. (S.Pose, S.Track: homigrad/sh_smoke.lua. Forward, out, up)
local LIGHTER, LP, LA = "models/weapons/w_zippolg.mdl", Vector(3.016, -1.69, -0.004), Angle(1.546, 46.261, 157.28) -- (how the fist has it)
local lighter, L, R, B, IDLE_L, IDLE_R
local ELBOW = { -0.2, 0.4, -0.95 }
local function Paths()
	local S = hg.Smoke
	local P, O = S.Pose, S.Off
	local held = P({ 10.2, 3.6, -8 }, { 0.84, -0.42, 0.34 }, { -0.36, -0.82, 0.12 }, ELBOW)
	local open = P({ 10.6, 1.9, -6.4 }, { 0.84, -0.38, 0.4 }, { -0.5, -0.5, 0.7 }, ELBOW)
	local lips = P({ 3.59, 5.08, -0.69 }, { -0.06, -0.8, 0.6 }, { -0.31, -0.55, -0.77 }, { 0.05, 0.5, -0.88 }, 1)
	local cup = P({ 4, 3.61, -2.04 }, { -0.03, -0.83, 0.56 }, { -0.4, -0.51, -0.76 }, { 0.05, 0.5, -0.88 }, 1)
	-- (the hand turns over in front of the ribs, not all at once)
	local over = P({ 7.8, 8.6, -9.2 }, { 0.62, -0.66, -0.22 }, { -0.62, -0.72, -0.25 }, { -0.35, 0.5, -0.8 })
	local pocket = P({ 0.6, 8.8, -18 }, { 0.12, -0.2, -1 }, { -0.1, -1, 0.1 }, { -1, 0.55, -0.1 })
	local fire = P({ 3.55, 2.9, -4.18 }, { 0.42, -0.87, 0.26 }, { -0.89, -0.35, 0.29 }, { 0.05, 0.6, -0.85 }, 1)
	local flip = P({ 9.4, 6.2, -7 }, { 0.72, -0.5, 0.48 }, { -0.5, -0.75, 0.1 }, ELBOW)
	IDLE_L = S.Track({ { 0, held }, { 1, held } })
	IDLE_R = S.Track({ { 0, S.BELOW }, { 1, S.BELOW } })
	L = S.Track({ { 0, held }, { 0.12, held }, { 0.62, open }, { 1.12, O(open, 0.2, -0.1, 0.4) },
		{ 1.3, O(open, 0, 0, -0.7, nil, { 0.05, 0, -0.12 }) }, { 1.42, O(open, 0.1, 0, 1.2, nil, { -0.08, 0, 0.14 }) }, { 1.66, O(open, 0.1, 0, 0.5) }, { 1.9, O(open, 0, 0.1, 0.6) },
		{ 2.55, lips }, { 2.92, O(lips, 0.1, 0, -0.05) }, { 3.12, O(lips, 1.6, 0.9, -0.9) }, { 3.48, over }, { 3.86, pocket }, { 3.96, O(pocket, 0, 0, -0.3) },
		{ 4.34, over }, { 4.78, cup }, { 5.2, O(cup, 0, 0.05, 0.12) }, { 5.78, cup },
		{ 6.12, P({ 8.6, 7.6, -7.4 }, { 0.7, -0.3, 0.4 }, { -0.3, -0.85, -0.3 }, { -0.2, 0.55, -0.85 }) }, { 6.6, S.BELOW } })
	R = S.Track({ { 0, S.BELOW }, { 1.95, S.BELOW }, { 2.35, O(pocket, 0.2, 0.3, 1.6) }, { 2.55, pocket }, { 2.7, O(pocket, 0, 0, -0.2) },
		{ 3.12, O(flip, -0.6, 1.2, -1.2) }, { 3.27, O(flip, 0.6, 0.2, 1, nil, { -0.1, 0.45, 0.2 }) }, { 3.5, flip }, { 3.62, O(flip, 0, -0.1, 0.1) },
		{ 4.15, fire }, { 4.9, O(fire, 0, -0.05, 0.1) }, { 5.78, fire }, { 5.94, O(flip, 0.2, 0, 0.6) }, { 6.02, O(flip, 0.2, 0.3, -0.2, nil, { 0.1, 0.35, -0.2 }) }, { 6.5, pocket }, { 6.7, S.BELOW } })
	-- lean, twist, drop, roll, nod
	B = S.Track({ { 0, { 0, 0, 0, 0, 0 } }, { 0.6, { 2.5, 3.5, 0.3, 0.5, 9 } }, { 1.36, { 2.2, 3, 0.3, 0.4, 9.5 } }, { 1.9, { 2, 2, 0.3, 0.2, 7 } }, { 2.55, { 4.5, -2, 0.5, -0.4, 7 } }, { 2.92, { 2.6, -1.4, 0.3, -0.2, 1 } },
		{ 3.5, { 1.2, -4, 0.3, -0.8, 5 } }, { 4.6, { 6.5, -1, 0.9, 0, 10 } }, { 5.3, { 6.8, -1, 0.9, 0, 10.5 } }, { 5.8, { 2, 0, 0.3, 0, 1 } }, { 6.3, { -1.6, 1.4, 0, 0.3, -3 } }, { 6.7, { -0.6, 1, 0, 0.2, -1 } } }, 5)
end

function SWEP:Clock()
	local at = self:GetLightAt()
	local t = at > 0 and CurTime() - at or -1
	-- (gone from the hands until the server has taken it out of them)
	return t >= 0 and t < self.LEN + 0.6 and t or nil
end
function SWEP:Busy() return self:Clock() ~= nil end
function SWEP:FracHold(ply, ent) if ent == ply then self.hgHeld = FrameNumber() end end
function SWEP:PackArms(side)
	if not L then Paths() end
	local t = self:Clock()
	if side == "L" then return t and L or IDLE_L, t or 0 end
	return t and R or IDLE_R, t or 0
end
function SWEP:PackBody()
	local t = self:Clock()
	if t then return B, t end
end

local function Mix(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	local o = {}
	for i = 0, 4 do o[i] = {} for j = 1, 3 do if a[i][j] and b[i][j] then o[i][j] = LerpAngle(k, a[i][j], b[i][j]) end end end
	return o
end
local F
function SWEP:PackFingers(ent, st)
	local S, E = hg.Smoke, hg.FracHands.Ease
	if not F then
		F = {}
		for k, q in pairs({ shut = { 28, "L" }, open = { 90, "L" }, lips = { 112, "L" }, cup = { 205, "L" }, fist = { 205, "R" } }) do
			local o = S.Read(q[1])
			if not o then F = nil return end
			F[k] = o[q[2]].f
		end
	end
	local t = self:Clock() or 0
	if hg.CanUseLeftHand(st.fr and self:GetOwner()) then
		local f = Mix(E((t - 0.3) / 0.3), F.shut, F.open)
		f = Mix(E((t - 2) / 0.5), f, F.lips)
		f = Mix(E((t - 3.95) / 0.7), f, F.cup)
		S.Fingers(ent, "L", f, 1 - E((t - 5.85) / 0.5))
	end
	if t > 2.28 and hg.CanUseRightHand(self:GetOwner()) then S.Fingers(ent, "R", F.fist, E((t - 2.3) / 0.42) * (1 - E((t - 6.35) / 0.3))) end
end

local GLOW = Material("sprites/light_glow02_add")
local function Hand(ply, side) local m = hg.FracHands.BoneMat(ply, "ValveBiped.Bip01_" .. side .. "_Hand") if m then return m:GetTranslation(), m:GetAngles() end end
-- how the packet lies in the hand, how the lid hangs on it, where the cigarette is in it
local PACK_P, PACK_A, LID_P, CIG_P, CIG_A = Vector(3.98, -1.38, -0.37), nil, Vector(-0.01, 1.83, -0.33), Vector(0.88, 0.54, 0.12), nil
function SWEP:DrawWorldModel2(nodraw)
	local ply = self:GetOwner()
	local st = IsValid(ply) and ply.hgSmoke
	if not st or st.at ~= CurTime() or self.hgHeld ~= FrameNumber() then return baseclass.Get("weapon_bandage_sh").DrawWorldModel2(self, nodraw) end
	if nodraw or hg.Give and hg.Give.Draws and hg.Give.Draws(ply) then return end
	local S, E = hg.Smoke, hg.FracHands.Ease
	local t = self:Clock()
	if not PACK_A then
		local o = S.Read(28)
		if not o then return end
		PACK_A = select(2, WorldToLocal(o.pack[1], o.pack[2], o.L[1], o.L[2]))
		CIG_A = select(2, WorldToLocal(o.cig[1], o.cig[2], o.pack[1], o.pack[2]))
	end
	local lp, la = Hand(ply, "L")
	local T = t or 0
	if T < 3.88 and lp and hg.CanUseLeftHand(ply) then
		local p, a = LocalToWorld(PACK_P, PACK_A, lp, la)
		-- the lid goes over with the thumb and shuts again on the way to the pocket
		local open = E((T - 0.38) / 0.24) * (1 - E((T - 3.2) / 0.22))
		local q, b = LocalToWorld(LID_P, Angle(Lerp(open, 93, -56 + 6 * math.sin(T * 9) * (T > 1.2 and T < 1.7 and 1 or 0)), -90, -90), p, a)
		S.DrawPack({ p, a }, { q, b })
		if T > 0.4 and T < 2.75 then
			-- one of them stands out after the jerk
			local out = E((T - 1.33) / 0.12)
			local cp, ca = LocalToWorld(CIG_P + Vector(0, 1.42 * out, 0), CIG_A, p, a)
			self.hgCigP, self.hgCigA = cp, ca
			S.DrawCig(cp, ca, 0, 0)
		end
	end
	if not t then return end
	if T >= 2.75 and not S.Of(ply) then
		-- the lips have it
		local p, a = S.AtLips(ply)
		if p then
			local k = E((T - 2.75) / 0.12)
			if k < 1 and self.hgCigP then p, a = LerpVector(k, self.hgCigP, p), S.MixA(k, self.hgCigA, a) end
			S.DrawCig(p, a, 0, E((T - 5.25) / 0.25))
		end
	end
	if T < 2.62 or T > 6.48 then return end
	local rp, ra = Hand(ply, "R")
	if not rp then return end
	if not IsValid(lighter) then
		lighter = ClientsideModel(LIGHTER, RENDERGROUP_OTHER)
		if not IsValid(lighter) then return end
		lighter:SetNoDraw(true)
		lighter:SetModelScale(0.8)
	end
	local p, a = LocalToWorld(LP, LA, rp, ra)
	lighter:SetPos(p) lighter:SetAngles(a)
	lighter:SetupBones()
	lighter:DrawModel()
	local wick = p + a:Up() * 1.35
	-- it does not catch at once
	if (T > 4.27 and T < 4.37) or (T > 4.77 and T < 4.87) then
		render.SetMaterial(GLOW)
		render.DrawSprite(wick, 2.6, 2.6, Color(255, 220, 170, 230))
	end
	local on = E((T - 5.07) / 0.1) * (1 - E((T - 5.76) / 0.1))
	if on < 0.02 then return end
	local now = CurTime()
	-- drawn into the cigarette each time they pull
	local pull = 0.5 + 0.5 * math.sin((T - 5.07) * 16.5)
	local flick = 0.09 * math.sin(now * 41) + 0.06 * math.sin(now * 67)
	local high = (1.5 - 0.45 * pull + flick) * on
	render.SetMaterial(GLOW)
	render.DrawSprite(wick + vector_up * 0.8, 9 * on, 9 * on, Color(255, 140, 50, 130))
	for i = 0, 5 do
		local k = i / 5
		local wide = (0.55 * math.sin(math.pi * (0.18 + 0.75 * k)) + 0.06) * on
		render.DrawSprite(wick + vector_up * (high * k), wide * 2, wide * 2.8, k < 0.25 and Color(90, 120, 255, 150) or Color(255, 205 - 60 * k, 110 - 60 * k, 235))
	end
	local l = DynamicLight(self:EntIndex() + 3000)
	if l then l.pos = wick + ply:EyeAngles():Forward() * 2 l.r, l.g, l.b, l.brightness, l.size, l.decay, l.dietime = 255, 150, 70, (1.2 + 3 * flick) * on, 85, 900, now + 0.1 end
end
