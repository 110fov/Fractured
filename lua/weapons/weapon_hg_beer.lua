if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.Primary.Automatic = true
SWEP.HoldType = "normal" -- (the hands are put where they belong below: with "slam" the body snapped on a change)
SWEP.ViewModel = ""
SWEP.Slot = 5
SWEP.SlotPos = 1
SWEP.WorkWithFake = true
SWEP.showstats = false
SWEP.DeploySnd = ""
SWEP.HolsterSnd = ""
SWEP.ShouldDeleteOnFullUse = false
function SWEP:Animation() end
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:Heal() end
-- A bottle to drink from. Attack: the left hand takes the top off and flicks it away, then for as
-- long as the key is down the neck is at the lips and the bottom goes up, further the emptier it is,
-- with a swallow every so often. After a long one they breathe out and wipe the mouth.
-- The empty bottle stays in the hand, as the one you can hit people with.
-- What it does to them: homigrad/sh_alcohol.lua. The others: weapon_hg_wine, weapon_hg_whiskey
SWEP.PrintName = "Beer"
SWEP.Instructions = "Hold LMB: open it, then drink. Takes the edge off pain and fear. One is fine. After two you are drunk: you stumble about, and friends can take you by the arm. The empty bottle is a weapon."
SWEP.WorldModel = "models/fractured/drink_beer.mdl"
SWEP.FallSnd = "physics/glass/glass_bottle_impact_hard1.wav"
SWEP.modeNames = { [1] = "beer" }
SWEP.modeValuesdef = { [1] = { 1, true } }
-- strength: against a bottle of beer. whole: seconds to empty it. rad: how thick where it is held.
-- top, grip: along the model. turn: the label away from the palm.
-- cap: the model of the top, how far its middle sits under the rim, how high it is, what it sounds like
SWEP.Bottle = { strength = 1, whole = 8, rad = 1.42, top = 5.3, grip = -1.2, turn = -60, fizz = true, twist = true,
	cap = { "models/fractured/drink_beer_cap.mdl", 0.06, 0.3, "metal" }, empty = "weapon_hg_beer_empty" }
SWEP.offsetVec, SWEP.offsetAng = Vector(3, -2, -1.2), Angle(0, 0, 180)
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_beer.png")
	SWEP.IconOverride = "vgui/icons/drink_beer.png"
	SWEP.BounceWeaponIcon = false
end
local POP, LEN, RAISE, GULP = 1.55, 2.25, 0.8, 0.78 -- the top comes off, free to drink, up to the mouth, between two swallows

function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 1 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "OpenAt")
	self:NetworkVar("Float", 2, "DrinkAt")
	self:NetworkVar("Float", 3, "OutAt")
	self:NetworkVar("Float", 4, "Left")
	self:NetworkVar("Bool", 1, "Long") -- the last one was a long one
	if SERVER then self:SetLeft(1) end
end

if SERVER then
	local FIZZ = "ambient/gas/cannister_loop.wav"
	local function Body(ply) local b = hg.GetCurrentCharacter(ply) return IsValid(b) and b or ply end
	function SWEP:Stop()
		if self:GetDrinkAt() <= 0 then return end
		local ply, long = self:GetOwner(), CurTime() - self:GetDrinkAt() > RAISE + 2.2
		self:SetLong(long)
		self:SetDrinkAt(0)
		self:SetOutAt(CurTime())
		if not long or not IsValid(ply) or not ply:IsPlayer() then return end
		timer.Simple(0.3, function()
			if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.organism.otrub then return end
			local f = ThatPlyIsFemale and ThatPlyIsFemale(ply)
			Body(ply):EmitSound("breathing/exhale/" .. (f and "female" or "male") .. "/exhale_0" .. math.random(5) .. ".wav", 62, math.random(96, 102), 0.8)
			if self and IsValid(self) and self.Bottle.fizz and math.random(3) == 1 then
				timer.Simple(1.5, function() if IsValid(ply) and ply:Alive() then Body(ply):EmitSound("snd_jack_hmcd_burp.wav", 60, math.random(94, 108) + (f and 14 or 0), 0.5) end end)
			end
		end)
	end
	function SWEP:Open(now)
		local B = self.Bottle
		self:SetOpenAt(now)
		local function At(t, fn) timer.Simple(t, function() if IsValid(self) and IsValid(self:GetOwner()) and self:GetOwner():GetActiveWeapon() == self then fn() end end) end
		if B.twist then
			for _, t in ipairs({ 0.42, 0.95 }) do At(t, function() self:EmitSound("weapons/nmrih/items/phalanx/pills_lid_twist_open_01.wav", 54, math.random(98, 108), 0.7) end) end
		else
			At(0.55, function() self:EmitSound("physics/wood/wood_strain2.wav", 48, 190, 0.25) end)
		end
		At(POP, function()
			self:EmitSound("weapons/nmrih/items/genetherapy/genetherapy_cap_remove_01.wav", 62, B.fizz and 112 or 88, 0.9)
			if not B.fizz then return end
			local s = CreateSound(self, FIZZ)
			s:SetSoundLevel(52)
			s:PlayEx(0.22, 190)
			s:FadeOut(1.3)
			self.fizz = s
		end)
	end
	-- nothing left: it is a glass bottle in the hand now
	function SWEP:Empty(ply)
		if ply:GetActiveWeapon() ~= self then return end
		local e = self.Bottle.empty
		if e and not ply:HasWeapon(e) and weapons.GetStored(e) then
			local new = ply:Give(e)
			if IsValid(new) and new:GetOwner() == ply then
				ply:SelectWeapon(e)
				self:Remove()
				return
			end
		end
		local swep = e and weapons.GetStored(e)
		self:SpawnGarbage(swep and swep.WorldModel or self.WorldModel)
		ply:SelectWeapon("weapon_hands_sh")
		self:Remove()
	end
	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, now = self:GetOwner(), CurTime()
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local org = ply.organism
		local dt = math.min(now - (self.tick or now), 0.1)
		self.tick = now
		self:NextThink(now)
		local can = org and not org.otrub and not org.rarmamputated and self:GetLeft() > 0 and ply:KeyDown(IN_ATTACK) and ply:WaterLevel() < 3 and not ply:GetNWBool("BeingChoked", false)
		local open = self:GetOpenAt()
		if open <= 0 then
			if can then self:Open(now) end
			return true
		end
		if now < open + LEN then return true end
		if not can then self:Stop() return true end
		if self:GetDrinkAt() <= 0 then
			if now - self:GetOutAt() < 0.7 then return true end
			self:SetDrinkAt(now)
			self.gulp = now + RAISE + 0.15
		end
		if now < self:GetDrinkAt() + RAISE then return true end
		local part = math.min(dt / self.Bottle.whole, self:GetLeft())
		self:SetLeft(self:GetLeft() - part)
		self.modeValues[1] = self:GetLeft()
		hg.Booze.Swallow(ply, part * self.Bottle.strength)
		hg.Drugs.Pass(self, ply, part)
		if now >= self.gulp then
			self.gulp = self.gulp + GULP
			local f = ThatPlyIsFemale and ThatPlyIsFemale(ply)
			Body(ply):EmitSound("weapons/nmrih/items/phalanx/gulp_0" .. math.random(2) .. ".wav", 60, math.random(94, 104) + (f and 8 or 0), 0.8)
			-- (what is left of it runs back into the neck)
			if math.random(2) == 1 then self:EmitSound("player/footsteps/slosh" .. math.random(4) .. ".wav", 46, math.random(150, 175), 0.14) end
		end
		if self:GetLeft() <= 0 then
			self:Stop()
			timer.Simple(1.6, function() if IsValid(self) and IsValid(ply) and self:GetOwner() == ply then self:Empty(ply) end end)
		end
		return true
	end
	local function Away(self)
		if self.fizz then self.fizz:Stop() self.fizz = nil end
		self:Stop()
		-- (put away with the top half off: it is on again)
		if self:GetOpenAt() > 0 and CurTime() < self:GetOpenAt() + POP then self:SetOpenAt(0) end
	end
	function SWEP:Holster(w) Away(self) return baseclass.Get("weapon_bandage_sh").Holster(self, w) end
	function SWEP:OnDrop() Away(self) end
	function SWEP:OwnerChanged() Away(self) end
	function SWEP:SetInfo(info)
		self.modeValues = info
		self:SetLeft(istable(info) and tonumber(info[1]) or 1)
		if self:GetLeft() < 1 then self:SetOpenAt(1) end
	end
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD() end
local sin, cos, clamp, rad = math.sin, math.cos, math.Clamp, math.rad
local function Turn(v, axis, deg) local a = v:Angle() a:RotateAroundAxis(axis, deg) return a:Forward() end

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H, B = hg.FracHands, self.Bottle
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT
	if not st or now - st.at > 0.5 then st = { at = now, up = 0, w = 0, long = 0 } self.hgT = st end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at, st.w = now, math.Approach(st.w, 1, dt / 0.35)
	local open, drink, t = self:GetOpenAt(), self:GetDrinkAt(), now - self:GetOpenAt()
	local work = open > 0 and E(t / 0.35) * (1 - E((t - POP - 0.05) / 0.6)) or 0
	st.up = math.Approach(st.up, drink > 0 and 1 or 0, dt / RAISE)
	-- the neck finds the lips first and then the bottom goes up. On the way back the bottom comes down first
	local lift, tip = E(st.up / 0.72), E((st.up - 0.45) / 0.55)
	local f, r, z, eye = fr.fwd, fr.right, fr.up, ply:EyeAngles()
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local head, mouth = H.BoneMat(ply, "ValveBiped.Bip01_Head1"), nil
	if own then mouth = EyePos() + eye:Forward() * 5.6 - eye:Up() * 3.4
	elseif head then mouth = head:GetTranslation() + head:GetAngles():Right() * 5.4 + head:GetAngles():Forward() * 0.9
	else mouth = fr.mid + f * 7 + z * 9 end
	local face = Angle(clamp(eye.p, -30, 30), eye.y, 0)
	local F, U = face:Forward(), face:Up()

	-- each swallow: the bottle comes down a hair and the head nods with it
	local since = drink > 0 and now - drink - RAISE - 0.15 or -1
	local gulp = since > 0 and sin(clamp((since % GULP) / 0.42, 0, 1) * math.pi) * tip or 0
	local left = self:GetLeft()
	st.left = Lerp(1 - math.exp(-dt * 5), st.left or left, left)
	local drunk = hg.Drunk and hg.Drunk(ply) or 0
	local sway = 0.05 + 0.16 * drunk
	local wx, wy = sin(now * 1.3) * sway, sin(now * 0.9 + 1) * sway
	-- how far it is over, from standing up towards the face. Emptier: further
	local over = Lerp(tip, Lerp(lift, -7, 48), 103 + 40 * (1 - st.left) - 3.5 * gulp)
	local side = Lerp(work, 0.08 + wx, -0.16) * (1 - 0.8 * lift)
	local a = rad(over)
	local C = (LerpVector(lift, z, U) * cos(a) - LerpVector(lift, f, F) * sin(a) + r * side + f * (wy * (1 - lift)))
	C:Normalize()
	-- the palm on its right side; the higher the hand, the more it comes from above
	local phi = rad(24 * lift)
	local n = -r * cos(phi) - z * sin(phi) + f * (0.25 * (1 - lift))
	n = n - C * n:Dot(C)
	n:Normalize()
	local fd = n:Cross(C)
	-- low at the side; in front of the chest while the top comes off; then the neck leads it to the lips
	local low = fr.mid + f * (14.5 - 0.5 * work) + r * (7.5 - 5 * work) - z * (7.5 - 0.5 * work + 0.35 * sin(now * 1.5))
	local lips = mouth + F * 0.35 - C * B.top + U * (0.25 * gulp)
	local G = LerpVector(lift, low, lips + C * B.grip) + F * (3.5 * sin(lift * math.pi)) - z * (1.5 * sin(lift * math.pi))
	-- the hand that is opened against gives a little with every turn
	local tw1, tw2 = E((t - 0.4) / 0.3) * (1 - E((t - 0.72) / 0.2)), E((t - 0.92) / 0.32)
	local twist = work > 0 and B.twist and (tw1 + tw2) or 0
	local tug = work > 0 and not B.twist and E((t - 0.45) / 0.9) * (1 - E((t - POP) / 0.08)) or 0
	if work > 0 and t < POP then G = G - C * (0.35 * tug) + r * (0.15 * twist) end
	local ang = H.PalmAngle(fd, n)
	local wrist = H.Reach(fr, "R", G - n * (B.rad + 0.55) - fd * 3.1, 24)
	H.Pole(ply, "R", H.ElbowFor(fr, "R", wrist, ang), st.w)
	H.Place(ply, self, "R", wrist, ang, E(st.w))
	local thick = clamp((B.rad - 1.8) / 0.9, -0.5, 1)
	H.Fingers(ply, "R", { Lerp(thick, -38, -26), Lerp(thick, -50, -40), Lerp(thick, -30, -24), w = st.w, at = G - fd * (B.rad + 0.7) + n * (B.rad * 0.5) + C * 1.4, atw = 0.8 })
	-- where the bottle is in that hand
	-- (up along the neck, the label away from the palm)
	local ba = Turn(n, C, B.turn):AngleEx(C)
	local at = wrist + n * (B.rad + 0.55) + fd * 3.1
	st.bp, st.ba = WorldToLocal(at - C * B.grip, ba, wrist, ang)
	st.n, st.own = FrameNumber(), own

	-- the left hand takes the top off and flicks it away
	st.capw = nil
	local top = at + C * (B.top - B.grip)
	if hg.CanUseLeftHand(ply) then
		if work > 0.005 then
			local off = E((t - POP + 0.03) / 0.16)
			local throw = E((t - POP - 0.1) / 0.3)
			local d = Turn(r * 0.8 + f * 0.6, C, 34 - 62 * (tw1 + tw2) + 10 * tug)
			local lp = -C
			-- (the wrist turns over as it lets go)
			d = LerpVector(throw, d, -r * 0.5 + f * 0.9 + z * 0.3):GetNormalized()
			lp = LerpVector(throw, lp, r * 0.6 - z * 0.7):GetNormalized()
			local la = H.PalmAngle(d, lp)
			local pinch = top + C * (0.1 + 2.2 * off) + (-r * 7 + f * 3 - z * 1) * throw
			local lw = H.Reach(fr, "L", pinch - la:Forward() * 4.1 - la:Right() * 2.1, 22)
			ply.lerp_lh = 1
			H.ElbowOut(ply, fr, "L", 7, 9, 3, work)
			H.Place(ply, self, "L", lw, la, work)
			H.Fingers(ply, "L", { Lerp(throw, -34, -10), Lerp(throw, -46, -16), Lerp(throw, -24, -10), w = work, at = pinch - la:Forward() * 0.5, atw = 1 - throw })
			if t > POP - 0.03 and t < POP + 0.24 then st.cap, st.capa, st.capv = pinch - C * (0.1 + B.cap[2]), C, -r * 95 + f * 60 + z * 85 end
		elseif self:GetLong() and drink <= 0 and not ply.hgSmoke then
			-- wiping the mouth with the back of the hand
			local o = now - self:GetOutAt()
			local w = E((o - 0.55) / 0.35) * (1 - E((o - 1.3) / 0.4))
			if w > 0.005 then
				local go = E((o - 0.85) / 0.45)
				local d = (r * 0.85 + z * 0.35 - f * 0.1):GetNormalized()
				local la = H.PalmAngle(d, F - U * 0.3)
				local lw = H.Reach(fr, "L", mouth + F * 1.5 - d * 1.5 - r * (4.2 * go - 0.6) - U * (0.8 * go), 22)
				ply.lerp_lh = 1
				H.ElbowOut(ply, fr, "L", 9, 5, 7, w)
				H.Place(ply, self, "L", lw, la, w)
				H.Fingers(ply, "L", { -30, -38, -24, w = w, tuck = 0.5 })
				st.wipe = w
			else st.wipe = 0 end
		end
	end
	st.spin = B.twist and 62 * (tw1 + tw2) or 0
	st.body = { up = tip, lift = lift, back = 1 - st.left * 0.7, gulp = gulp, work = work, twist = twist, tug = tug, wipe = drink <= 0 and st.wipe or 0 }

	if open > 1 and t > POP + 0.24 and t < POP + 1 and not st.flew and st.cap then
		st.flew = true
		self:Toss(st.cap, st.capv + ply:GetVelocity(), st.capa)
	end
	-- a little of it comes over the edge
	if B.fizz and open > 1 and t > POP and t < POP + 0.9 and (st.f or 0) < now then
		st.f = now + 0.03
		st.em = st.em or ParticleEmitter(top)
		local p = st.em and st.em:Add("particle/smokesprites_000" .. math.random(6), top + VectorRand(-0.25, 0.25))
		if p then
			p:SetVelocity(C * math.Rand(1, 9) + VectorRand(-3, 3)) p:SetGravity(Vector(0, 0, -45)) p:SetDieTime(math.Rand(0.3, 0.6)) p:SetAirResistance(70)
			p:SetStartAlpha(170) p:SetEndAlpha(0) p:SetStartSize(math.Rand(0.2, 0.4)) p:SetEndSize(0.15) p:SetRoll(math.Rand(0, 360)) p:SetLighting(true) p:SetColor(250, 244, 224)
		end
	elseif st.em and t > POP + 2 then st.em:Finish() st.em = nil end
end

function SWEP:FracBody()
	local st = self.hgT
	local b = st and st.body
	if not b or CurTime() - st.at > 0.2 then return end
	if b.lift < 0.004 and b.work < 0.004 and b.wipe < 0.004 then return end
	-- the back goes hollow and the head over with it, more for the last of it; bent over the top while it is stuck
	local lean = -(3 + 6 * b.back) * b.up + 1.5 * b.lift * (1 - b.up) + 6 * b.work + 2 * b.wipe
	local turn = 3 * b.up - 5 * b.work + 3.5 * b.twist * b.work - 4 * b.wipe
	local nod = -(7 + 17 * b.back) * b.up + 2.5 * b.gulp + 4 * (b.lift - b.up) + 13 * b.work - 4 * b.tug + 7 * b.wipe
	return lean, turn, 0.3 * b.up + 0.7 * b.work, -1.5 * b.up, -1 * b.up, nod
end

---------------------------------------------------------------------------
-- the bottle and its top
---------------------------------------------------------------------------
local models = {}
local function Mdl(name)
	local m = models[name]
	if not IsValid(m) then
		m = ClientsideModel(name, RENDERGROUP_OTHER)
		if not IsValid(m) then return end
		m:SetNoDraw(true)
		models[name] = m
	end
	return m
end
-- the top, its own up along `up`
local function Lid(c, pos, up, spin)
	local m = Mdl(c[1])
	if not m then return end
	local ang = up:Angle()
	ang:RotateAroundAxis(ang:Right(), -90)
	if spin then ang:RotateAroundAxis(ang:Up(), spin) end
	m:SetPos(pos)
	m:SetAngles(ang)
	m:SetupBones()
	m:DrawModel()
end
local LANDS = {
	metal = { "physics/metal/metal_solid_impact_soft%d.wav", 190, 0.2 },
	plastic = { "physics/plastic/plastic_box_impact_soft%d.wav", 170, 0.22 },
	cork = { "physics/wood/wood_plank_impact_soft%d.wav", 200, 0.12 },
}

local flying = {}
function SWEP:Toss(pos, vel, up)
	local c = self.Bottle.cap
	flying[#flying + 1] = { p = Vector(pos), v = vel, u = Vector(up), c = c, till = CurTime() + 12, at = CurTime(), s = math.Rand(500, 900) }
end
hook.Add("PostDrawOpaqueRenderables", "hg_bottle_caps", function(depth, sky)
	if depth or sky or #flying == 0 then return end
	local now = CurTime()
	for i = #flying, 1, -1 do
		local o = flying[i]
		if now > o.till then table.remove(flying, i) continue end
		local dt = clamp(now - o.at, 0, 0.15)
		o.at = now
		if not o.lies and dt > 0 then
			o.v.z = o.v.z - 600 * dt
			local to = o.p + o.v * dt
			local tr = util.TraceLine({ start = o.p, endpos = to, mask = MASK_SOLID_BRUSHONLY })
			if tr.Hit then
				o.p = tr.HitPos + tr.HitNormal * (o.c[3] / 2)
				local hard, snd = -o.v:Dot(tr.HitNormal), LANDS[o.c[4]]
				if hard > 45 then sound.Play(string.format(snd[1], math.random(3)), o.p, 45, snd[2] + math.random(0, 40), snd[3]) end
				o.v = (o.v + tr.HitNormal * (1.42 * hard)) * 0.6
				o.s = o.s * 0.5
				if tr.HitNormal.z > 0.6 and hard < 40 then
					o.lies = true
					-- (a cork lies on its side, a cap flat)
					if o.c[4] == "cork" then
						local a = o.u:Angle()
						o.u = Angle(0, a.y, 0):Forward()
						o.p = tr.HitPos + tr.HitNormal * 0.42
					else o.u = tr.HitNormal end
				end
			else o.p = to end
			if not o.lies then
				local a = o.u:Angle() a:RotateAroundAxis(a:Right(), o.s * dt) o.u = a:Forward()
			end
		end
		Lid(o.c, o.p, o.u)
	end
end)

function SWEP:DrawWorldModel2(nodraw)
	local st, ply = self.hgT, self:GetOwner()
	local B = self.Bottle
	local m = IsValid(ply) and st and st.n == FrameNumber() and st.bp and hg.FracHands.BoneMat(ply, "ValveBiped.Bip01_R_Hand")
	local open = self:GetOpenAt()
	if not m then
		baseclass.Get("weapon_bandage_sh").DrawWorldModel2(self, nodraw)
		-- (on the ground, not opened yet)
		if not nodraw and not IsValid(ply) and open <= 0 then
			local up = self:GetUp()
			Lid(B.cap, self:GetPos() + up * (B.top - B.cap[2]), up)
		end
		return
	end
	if nodraw or hg.Give and hg.Give.Draws and hg.Give.Draws(ply) then return end
	local mdl = Mdl(self.WorldModel)
	if not mdl then return end
	local p, a = LocalToWorld(st.bp, st.ba, m:GetTranslation(), m:GetAngles())
	mdl:SetPos(p) mdl:SetAngles(a)
	mdl:SetupBones()
	mdl:DrawModel()
	local t, up = CurTime() - open, a:Up()
	if open <= 0 or t < POP - 0.03 then Lid(B.cap, p + up * (B.top - B.cap[2]), up, open > 0 and st.spin)
	elseif t < POP + 0.24 and st.cap then Lid(B.cap, st.cap, st.capa, st.spin) end
end