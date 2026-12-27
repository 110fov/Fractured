if SERVER then AddCSLuaFile() end
-- A briefcase. RMB marks the head of whoever is aimed at (a ring closes round it), LMB throws:
-- marked, the case goes after that head (entities/ent_hg_briefcase.lua). Then it lies there until
-- somebody fetches it.
SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "Briefcase"
SWEP.Instructions = "Nobody looks twice at a briefcase. Hold RMB on somebody until the ring closes round their head, then LMB: the case finds that head by itself. Without a mark it flies where you threw it. You have to fetch it again."
SWEP.Category = "ZCity Other"
SWEP.Spawnable = true
SWEP.Primary.Automatic = false
SWEP.Secondary.Automatic = false
SWEP.HoldType = "normal"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/fractured/briefcase.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_briefcase.png")
	SWEP.IconOverride = "vgui/icons/ico_briefcase.png"
	SWEP.BounceWeaponIcon = false
end
SWEP.Slot = 2
SWEP.SlotPos = 1
SWEP.WorkWithFake = false
SWEP.offsetVec = Vector(11.2, -1.2, 0)
SWEP.offsetAng = Angle(-90, 0, 0)
SWEP.modeNames = { [1] = "case" }
SWEP.modeValuesdef = { [1] = { 1, true } }
SWEP.showstats = false
SWEP.DeploySnd = "fractured/briefcase/draw.wav"
SWEP.HolsterSnd = ""
SWEP.FallSnd = "fractured/briefcase/land1.wav"
SWEP.ShouldDeleteOnFullUse = false

local LOCK = 0.42 -- the ring round a head closes
local RAISE = 0.3
local HIGH, LOW = 0.29, 0.33 -- let go of: over the shoulder (aimed) / from below
local DONE = 0.72
local RANGE = 1900

function SWEP:InitializeAdd()
	self:SetHold(self.HoldType)
	self.modeValues = { [1] = 1 }
end

function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "AimAt")   -- RMB went down, 0 = not aiming
	self:NetworkVar("Float", 2, "MarkAt")  -- this head was found
	self:NetworkVar("Float", 3, "ThrowAt") -- 0 = not thrown
	self:NetworkVar("Bool", 0, "Over")     -- thrown over the shoulder
	self:NetworkVar("Bool", 1, "Gone")     -- out of the hand
	self:NetworkVar("Entity", 0, "Mark")
end

function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:Heal() end

-- the head as it is drawn / as the server has it
local function Head(who)
	local body = hg.GetCurrentCharacter(who)
	if not IsValid(body) then body = who end
	local id = body:LookupBone("ValveBiped.Bip01_Head1")
	if not id then return end
	local pos, ang
	local m = CLIENT and body:GetBoneMatrix(id)
	if m then pos, ang = m:GetTranslation(), m:GetAngles() else pos, ang = body:GetBonePosition(id) end
	if pos then return pos + ang:Forward() * 3, body end
end

if SERVER then
	local function Sees(ply, eye, who)
		local head, body = Head(who)
		if not head then return end
		local tr = util.TraceLine({ start = eye, endpos = head, mask = MASK_SHOT, filter = { ply, who, body } })
		if tr.Hit and tr.Fraction < 0.98 then return end
		return head
	end

	-- the head nearest to where they look; the one marked already is kept a little longer
	function SWEP:FindMark(ply)
		local eye, aim = ply:EyePos(), ply:GetAimVector()
		local best, bestOff
		local old = self:GetMark()
		local function Try(who)
			local d = who:WorldSpaceCenter() - eye
			local len = d:Length()
			if len > RANGE or d:Dot(aim) < 0 then return end
			local head = Head(who)
			if not head then return end
			d = head - eye
			len = d:Length()
			local off = math.deg(math.acos(math.Clamp(d:Dot(aim) / len, -1, 1)))
			local room = math.max(5, math.deg(math.atan(20 / len)))
			if who == old then off, room = off * 0.6, room * 1.2 end
			if off < room and (not best or off < bestOff) and Sees(ply, eye, who) then best, bestOff = who, off end
		end
		for _, who in player.Iterator() do
			if who ~= ply and who:Alive() and (not who:GetNoDraw() or IsValid(who.FakeRagdoll)) and who:GetObserverMode() == OBS_MODE_NONE then Try(who) end
		end
		for _, who in ipairs(ents.FindInCone(eye, aim, RANGE, 0.97)) do
			if who:IsNPC() and who:Health() > 0 then Try(who) end
		end
		return best
	end

	local function Fit(self, ply)
		local org = ply.organism
		return ply:Alive() and not IsValid(ply.FakeRagdoll) and org and not org.otrub and not org.rarmamputated
			and not ply:GetNWBool("BeingChoked", false) and not IsValid(ply:GetNetVar("carryent"))
	end

	function SWEP:PrimaryAttack()
		local ply = self:GetOwner()
		if not IsValid(ply) or not ply:IsPlayer() or self:GetThrowAt() > 0 or not Fit(self, ply) then return end
		local now = CurTime()
		local over = self:GetAimAt() > 0 and now - self:GetAimAt() > RAISE * 0.6
		self:SetOver(over)
		self:SetThrowAt(now)
		ply:ViewPunch(over and Angle(-2.2, 1.6, 1.2) or Angle(1.2, 1, 0.6))
	end

	function SWEP:LetGo(ply)
		local mark = self:GetMark()
		local locked = IsValid(mark) and self:GetAimAt() > 0 and CurTime() - self:GetMarkAt() >= LOCK
		self:SetGone(true)
		local eye, aim = ply:EyePos(), ply:GetAimVector()
		local right = aim:Cross(vector_up):GetNormalized()
		local over = self:GetOver()
		local from = eye + aim * 14 + right * 7 + Vector(0, 0, over and 1 or -15)
		local tr = util.TraceHull({ start = eye, endpos = from, mins = Vector(-5, -5, -5), maxs = Vector(5, 5, 5), filter = { ply }, mask = MASK_SHOT })
		if tr.Hit then from = tr.HitPos end

		local case = ents.Create("ent_hg_briefcase")
		if not IsValid(case) then return end
		case:SetPos(from)
		case:SetAngles(Angle(0, aim:Angle().y, 0))
		case:Spawn()
		local org = ply.organism
		local arm = org and math.Clamp(1 - (org.rarm or 0) * 0.35, 0.5, 1) or 1
		if locked then
			-- it swings out before it comes in
			local wide = math.Clamp(mark:WorldSpaceCenter():Distance(eye) / 600, 0.1, 1)
			case:Launch(ply, (aim + right * 0.2 * wide + Vector(0, 0, 0.16 * wide)):GetNormalized(), 1020, mark)
		else
			local at = util.TraceLine({ start = eye, endpos = eye + aim * 4000, filter = ply, mask = MASK_SHOT }).HitPos
			case:Launch(ply, ((at - from):GetNormalized() + Vector(0, 0, 0.05)):GetNormalized(), (over and 960 or 760) * arm + math.max(ply:GetVelocity():Dot(aim), 0))
		end
		ply:EmitSound("fractured/briefcase/throw.wav", 66, math.random(95, 105), 0.9, CHAN_AUTO)
		ply:ViewPunch(over and Angle(5, -3.4, -2.4) or Angle(-3, -2, -1))
		if org and org.stamina and org.stamina.subadd then org.stamina.subadd = org.stamina.subadd + 8 end
	end

	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply = self:GetOwner()
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local now = CurTime()
		local at = self:GetThrowAt()
		if at > 0 then
			if not self:GetGone() and now - at >= (self:GetOver() and HIGH or LOW) then self:LetGo(ply) end
			if now - at >= DONE then
				if ply:HasWeapon("weapon_hands_sh") then ply:SelectWeapon("weapon_hands_sh") end
				self:Remove()
				return
			end
		elseif Fit(self, ply) and ply:KeyDown(IN_ATTACK2) then
			if self:GetAimAt() <= 0 then self:SetAimAt(now) end
			if (self.nextLook or 0) <= now then
				self.nextLook = now + 0.05
				local who = self:FindMark(ply)
				if who ~= (IsValid(self:GetMark()) and self:GetMark() or nil) then
					self:SetMark(who or NULL)
					self:SetMarkAt(now)
				end
			end
		elseif self:GetAimAt() > 0 then
			self:SetAimAt(0)
			self:SetMark(NULL)
		end
		self:NextThink(now)
		return true
	end

	function SWEP:Holster(wep)
		if self:GetThrowAt() > 0 and not self:GetGone() then return false end
		self:SetAimAt(0)
		self:SetMark(NULL)
		return self.BaseClass.Holster(self, wep)
	end

	-- hurt or knocked down with an empty hand: there is nothing left to drop
	function SWEP:OnDrop()
		if self:GetGone() then self:Remove() return end
		self:SetAimAt(0)
		self:SetThrowAt(0)
		self:SetMark(NULL)
	end
	SWEP.OwnerChanged = SWEP.OnDrop
else
	function SWEP:PrimaryAttack() end
	function SWEP:Think() self:SetHold(self.HoldType) end
end

---------------------------------------------------------------------------
-- the body: turned away to throw, thrown round with it
---------------------------------------------------------------------------
local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

function SWEP:Animation()
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local now, at = CurTime(), self:GetThrowAt()
	local twist, bend = 0, 0
	if at > 0 then
		local t, r = now - at, self:GetOver() and HIGH or LOW
		if t < r * 0.5 then
			local k = Ease(t / (r * 0.5))
			twist, bend = 24 * k, (self:GetOver() and -7 or 4) * k
		elseif t < r + 0.1 then
			local k = Ease((t - r * 0.5) / (r * 0.5 + 0.1))
			twist, bend = Lerp(k, 24, -26), Lerp(k, self:GetOver() and -7 or 4, self:GetOver() and 14 or -4)
		else
			local k = 1 - Ease((t - r - 0.1) / (DONE - r - 0.1))
			twist, bend = -26 * k, (self:GetOver() and 14 or -4) * k
		end
	elseif self:GetAimAt() > 0 then
		local k = Ease((now - self:GetAimAt()) / RAISE)
		twist, bend = 15 * k, -3 * k
	end
	self:BoneSet("spine1", vector_origin, Angle(0, bend * 0.5, twist * 0.5))
	self:BoneSet("spine2", vector_origin, Angle(0, bend * 0.5, twist * 0.5))
end

if SERVER then return end

---------------------------------------------------------------------------
-- the arms (called from hg.MainTPIKFunction in cl_tpik.lua)
---------------------------------------------------------------------------
-- t, forward, right and up of the shoulder, where the case points (0 ahead, 90 up, 180 back),
-- and how far the palm has turned from the leg to the throwing side
local KEYS = {
	over = {
		{ 0, -3, 6, 6, 152, 0.8 },
		{ 0.13, -9, 6, 6.5, 188, 0.9 },
		{ 0.215, 5, 5, 13.5, 100, 0.9 },
		{ HIGH, 18, 1.5, 7, 14, 0.8 },
		{ 0.4, 17, -7, -4, -38, 0.6 },
		{ 0.52, 10, -8, -13, -66, 0.4 },
		{ DONE, 4, 3, -20, -82, 0 },
	},
	under = {
		{ 0, 3, 5.5, -21, -86, 0 },
		{ 0.17, -13, 5, -16, -134, 0 },
		{ 0.25, 0, 5, -21, -84, 0 },
		{ LOW, 17, 2, -9, -18, 0 },
		{ 0.43, 17, -3, 4, 38, 0 },
		{ 0.55, 12, 0, -6, -20, 0 },
		{ DONE, 4, 3, -20, -82, 0 },
	},
}

local pose = { 0, 0, 0, 0, 0 }
local function Along(keys, t)
	local n = #keys
	local i = 1
	while i < n - 1 and t > keys[i + 1][1] do i = i + 1 end
	local a, b = keys[i], keys[i + 1]
	local p, q = keys[math.max(i - 1, 1)], keys[math.min(i + 2, n)]
	local d = b[1] - a[1]
	local u = math.Clamp((t - a[1]) / d, 0, 1)
	local u2, u3 = u * u, u * u * u
	for c = 1, 5 do
		local x0, x1 = a[c + 1], b[c + 1]
		local m0 = i > 1 and (x1 - p[c + 1]) / (b[1] - p[1]) * d or 0
		local m1 = i < n - 1 and (q[c + 1] - x0) / (q[1] - a[1]) * d or 0
		pose[c] = (2 * u3 - 3 * u2 + 1) * x0 + (u3 - 2 * u2 + u) * m0 + (3 * u2 - 2 * u3) * x1 + (u3 - u2) * m1
	end
	return pose
end

local sin, clamp, pi = math.sin, math.Clamp, math.pi

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local now = CurTime()
	local st = self.hgC
	if not st or now - st.at > 0.5 then
		st = { at = now, w = 0, aim = 0, sway = 0, swayV = 0, step = 0, born = now }
		self.hgC = st
	end
	local dt = clamp(now - st.at, 0, 0.05)
	st.at = now
	st.w = math.Approach(st.w, 1, dt / 0.3)
	local throwAt, over = self:GetThrowAt(), self:GetOver()
	local t = now - throwAt
	local throwing = throwAt > 0
	st.aim = math.Approach(st.aim, (self:GetAimAt() > 0 or throwing and over) and 1 or 0, dt / (self:GetAimAt() > 0 and RAISE or 0.4))
	local aim = H.Ease(st.aim)
	local own = ply == LocalPlayer() and GetViewEntity() == ply

	local eye = ply:EyeAngles()
	-- a throw goes where they look, the case at rest hangs straight down
	local look = eye:Forward()
	local lift = throwing and 0.85 or 0.7 * aim
	local F = LerpVector(lift, fr.fwd, look):GetNormalized()
	local R = fr.right
	local U = R:Cross(F):GetNormalized()

	-- walking: a slow swing, half a beat behind the legs
	local vel = ply:GetVelocity()
	local speed = vel:Length2D()
	local run = clamp(speed / 260, 0, 1)
	st.step = st.step + dt * (speed > 12 and 3.4 + speed / 62 or 0)
	local swing = sin(st.step) * run
	local breath = sin(now * 1.4 + self:EntIndex())

	-- the hand
	local f, r, u, th, k
	if throwing then
		local p = Along(over and KEYS.over or KEYS.under, t)
		f, r, u, th, k = p[1], p[2], p[3], p[4], p[5]
	else
		f = 2.6 + (own and 2 or 0) + 3.4 * swing
		r = 5.6 + 0.25 * breath
		u = -21 + 0.2 * breath + 0.9 * math.abs(swing)
		th = -86 + 7 * swing
		k = 0
		-- now and then it is hitched up a little, or knocks against the leg
		local cyc = (now + self:EntIndex() * 2.3) % 9
		local hitch = cyc < 0.9 and sin(cyc / 0.9 * pi) ^ 2 or 0
		u = u + 2.4 * hitch
		r = r + 0.8 * hitch
		th = th + 5 * sin(clamp((cyc - 0.4) / 1.4, 0, 1) * pi * 3) * (1 - clamp((cyc - 0.4) / 1.4, 0, 1))
		if aim > 0 then
			local a = KEYS.over[1]
			local shake = 0.12 * sin(now * 7.3) + 0.1 * sin(now * 4.1)
			-- up past the hip in an arc, not through the ribs
			f = Lerp(aim, f, a[2]) + 7 * sin(aim * pi) * 0.6
			r = Lerp(aim, r, a[3]) + 5 * sin(aim * pi)
			u = Lerp(aim, u, a[4]) + shake
			th = Lerp(aim, th, th < -90 and -208 or a[5])
			k = a[6] * aim
			th = Lerp(aim, -86, a[5]) + shake * 4
		end
	end

	-- through their own eyes it has to be seen: out in front and to the side
	if own then
		local e = throwing and (over and math.Clamp(1 - (t - HIGH) / 0.2, 0, 1) or 0) or aim
		f, r, u = f + 8 * e * (throwing and math.Clamp(1 - t / 0.2, 0, 1) or 1), r + 3.5 * e, u - 1 * e
	end
	local wrist = fr.R + F * f + R * r + U * u
	local rad = math.rad(th)
	local fingers = F * math.cos(rad) + U * sin(rad)
	local flat = F * sin(rad) - U * math.cos(rad) -- the palm when it is thrown: 180 back = up
	local palm = LerpVector(k, -R, flat):GetNormalized()
	local ang = H.PalmAngle(fingers, palm)
	local reach = H.Reach(fr, "R", wrist, 24.4)
	if throwing or aim > 0.02 then
		local e = math.max(aim, throwing and 1 or 0)
		H.ElbowOut(ply, fr, "R", 5 + 7 * e * (over and 1 or 0.3), 12 - 12 * e * (throwing and not over and 0 or 1), -7 + 9 * e, 1)
	else
		H.ElbowOut(ply, fr, "R", 7, 11, -7, 1)
	end
	H.Place(ply, self, "R", reach, ang, H.Ease(st.w))
	local gone = self:GetGone()
	st.open = math.Approach(st.open or 0, gone and 1 or 0, dt / 0.06)
	local shut = 1 - st.open * (1 - clamp((t - 0.45) / 0.25, 0, 1) * 0.6)
	H.Fingers(ply, "R", { -14 - 52 * shut, -16 - 62 * shut, -10 - 40 * shut, w = st.w, tuck = shut })

	-- the case turns a little round its handle, sideways: it hangs, it is not glued on
	local hang = throwing and 0 or 1 - aim
	local side = vel:Dot(R)
	st.swayV = st.swayV + ((-side * 0.05 + sin(st.step * 0.5) * 3 * run) * hang - st.sway) * dt * 70 - st.swayV * dt * 7
	st.sway = clamp(st.sway + st.swayV * dt, -16, 10)
	local lean = math.rad(st.sway * hang)
	local len = 7.7
	self.offsetVec = Vector(3.5 + math.cos(lean) * len, -1.3 + sin(lean) * len, 0)
	local a = Angle(-90, 0, 0)
	a:RotateAroundAxis(Vector(0, 0, 1), math.deg(lean))
	self.offsetAng = a

	-- the other hand: out at whoever it is for, pulled in as the case goes
	local lw = throwing and (over and 1 or 0.75) * (1 - H.Ease((t - 0.45) / (DONE - 0.45))) or aim
	st.lw = math.Approach(st.lw or 0, lw, dt / 0.16)
	if st.lw > 0.01 and hg.CanUseLeftHand and hg.CanUseLeftHand(ply) then
		local pull = throwing and H.Ease((t - 0.1) / 0.2) or 0
		local p = fr.L + F * Lerp(pull, 17, 6) + R * Lerp(pull, 2.5, -5) + U * Lerp(pull, -2.5 + 0.3 * breath, -11)
		local fing = (F * Lerp(pull, 1, 0.8) + R * Lerp(pull, 0.18, 0.5) + U * Lerp(pull, 0.22, 0.3)):GetNormalized()
		local pn = LerpVector(pull, (R * 0.5 - U):GetNormalized(), R)
		H.ElbowOut(ply, fr, "L", 9 - 4 * pull, 12, 2 - 7 * pull, H.Ease(st.lw))
		H.Place(ply, self, "L", H.Reach(fr, "L", p, 23), H.PalmAngle(fing, pn), H.Ease(st.lw))
		H.Fingers(ply, "L", { -8 - 30 * pull, -14 - 34 * pull, -10 - 20 * pull, w = st.lw, amp = 0.05, rate = 2 })
	end
end

function SWEP:DrawWorldModel2(nodraw)
	return self.BaseClass.DrawWorldModel2(self, nodraw or self:GetGone())
end

---------------------------------------------------------------------------
-- the ring round the head
---------------------------------------------------------------------------
local function Arc(cx, cy, r, th, from, to, col)
	surface.SetDrawColor(col)
	draw.NoTexture()
	local n = math.max(math.ceil((to - from) / 9), 1)
	local out = r + th
	local s0, c0 = sin(math.rad(from)), math.cos(math.rad(from))
	for i = 1, n do
		local a = math.rad(Lerp(i / n, from, to))
		local s1, c1 = sin(a), math.cos(a)
		surface.DrawPoly({
			{ x = cx + c0 * r, y = cy + s0 * r }, { x = cx + c0 * out, y = cy + s0 * out },
			{ x = cx + c1 * out, y = cy + s1 * out }, { x = cx + c1 * r, y = cy + s1 * r },
		})
		s0, c0 = s1, c1
	end
end

local shade, ink = Color(0, 0, 0, 120), Color(236, 231, 220)
local function Ring(cx, cy, r, th, from, to, a, red)
	shade.a = 130 * a
	ink.r, ink.g, ink.b, ink.a = 236, Lerp(red, 231, 62), Lerp(red, 220, 48), 255 * a
	Arc(cx + 1, cy + 2, r, th, from, to, shade)
	Arc(cx, cy, r, th, from, to, ink)
end

function SWEP:DrawHUD()
	local K = hg.Kit
	if not K then return end
	local now = CurTime()
	local st = self.hgRing
	if not st then st = { a = 0, seek = 0 } self.hgRing = st end
	local ft = FrameTime()
	local aiming = self:GetAimAt() > 0 and self:GetThrowAt() <= 0
	local U = K.U
	local mark = self:GetMark()
	local head = aiming and IsValid(mark) and Head(mark)
	if head then
		if st.who ~= mark then st.who, st.from, st.locked = mark, st.x and st.a > 0.2 and { st.x, st.y } or { ScrW() / 2, ScrH() / 2 }, false end
		st.pos = head
	end
	st.a = math.Approach(st.a, head and 1 or 0, ft / (head and 0.12 or 0.18))
	st.seek = math.Approach(st.seek, aiming and not head and 1 or 0, ft / 0.18)

	-- nobody yet: a thin open ring where they look
	if st.seek > 0.01 then
		local x, y, r = ScrW() / 2, ScrH() / 2, U(20)
		local turn = now * 40
		for i = 0, 2 do Ring(x, y, r, U(1.6), turn + i * 120, turn + i * 120 + 46, 0.6 * st.seek, 0) end
	end
	if st.a <= 0.01 or not st.pos then return end

	local at = st.pos:ToScreen()
	if not at.visible then return end
	local dist = EyePos():Distance(st.pos)
	local edge = (st.pos + EyeAngles():Right() * 7.4):ToScreen()
	local size = math.max(math.sqrt((edge.x - at.x) ^ 2 + (edge.y - at.y) ^ 2), U(13))
	local age = now - self:GetMarkAt()
	local k = head and clamp(age / LOCK, 0, 1) or (st.locked and 1 or st.k or 0)
	st.k = k
	local e = 1 - (1 - k) ^ 3
	local go = K.Out and 1 - (1 - clamp(age / 0.16, 0, 1)) ^ 3 or 1
	local x, y = Lerp(go, st.from[1], at.x), Lerp(go, st.from[2], at.y)
	st.x, st.y = x, y

	-- four pieces come in, turn, and meet
	local r = size * Lerp(e, 2.7, 1)
	local piece = Lerp(e, 26, 90.6)
	local turn = (1 - e) * 160 + 45
	local th = math.max(U(2.6), size * 0.07)
	local locked = k >= 1
	if locked and not st.locked and head then
		st.locked, st.lockedAt = true, now
		surface.PlaySound("fractured/briefcase/lock.wav")
	end
	local red = locked and 1 or 0
	for i = 0, 3 do Ring(x, y, r, th, turn + i * 90 - piece / 2, turn + i * 90 + piece / 2, st.a, red) end
	if locked then
		local since = now - (st.lockedAt or now)
		-- one ring runs outwards, then four short marks breathe
		local w = clamp(since / 0.35, 0, 1)
		if w < 1 then Ring(x, y, size * (1 + 0.9 * w), th * (1 - w) + 1, 0, 360, (1 - w) * 0.8 * st.a, 1) end
		local far = size * (1.22 + 0.04 * sin(now * 6)) + (1 - Ease(since / 0.2)) * U(14)
		for i = 0, 3 do
			local a = math.rad(i * 90)
			local dx, dy = math.cos(a), sin(a)
			surface.SetDrawColor(236, 62, 48, 235 * st.a)
			local w2, h2 = math.abs(dx) * U(9) + U(2), math.abs(dy) * U(9) + U(2)
			surface.DrawRect(x + dx * (far + U(4)) - w2 / 2, y + dy * (far + U(4)) - h2 / 2, w2, h2)
		end
		local col = Color(236, 231, 220, 235 * st.a)
		K.Text(K.Say("case_mark", "MARKED", 0), "FracK_Sub", x + size * 1.5 + U(14), y - U(9), col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		K.Text(math.Round(dist * 0.01905) .. " m", "FracK_Text", x + size * 1.5 + U(14), y + U(12), Color(200, 196, 186, 200 * st.a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end