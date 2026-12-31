-- An empty can (pepper spray, TZP) is still good for one thing: at somebody's head. Hold RMB, the
-- same ring as the briefcase's closes round a head, LMB throws. It hurts next to nothing, they only
-- lose a step (entities/ent_hg_empty_can.lua)
--   used by weapons/weapon_hg_pepperspray.lua and weapons/weapon_tzp.lua: both have GetLeft()
hg = hg or {}
hg.CanThrow = hg.CanThrow or {}
local T = hg.CanThrow

local RAISE, HIGH, DONE, LOCK = 0.26, 0.24, 0.62, 0.42
local function Case() return weapons.GetStored("weapon_hg_briefcase") end

-- first: the first Float the weapon does not use itself
function T.Vars(w, first)
	w:NetworkVar("Float", first, "AimAt")
	w:NetworkVar("Float", first + 1, "MarkAt")
	w:NetworkVar("Float", first + 2, "ThrowAt")
	w:NetworkVar("Bool", 1, "Gone")
	w:NetworkVar("Entity", 0, "Mark")
end

if SERVER then
	util.AddNetworkString("hg_can_hit")

	local function Fit(w, ply)
		local org = ply.organism
		return w:GetLeft() <= 0 and ply:Alive() and not IsValid(ply.FakeRagdoll) and org and not org.otrub and not org.rarmamputated
			and not ply:GetNWBool("BeingChoked", false) and not IsValid(ply:GetNetVar("carryent"))
			and not (hg.EyesHurt and hg.EyesHurt.Holding(ply))
	end

	function T.Reset(w)
		w.hgWant = nil
		if w:GetGone() then return end
		if w:GetAimAt() > 0 then w:SetAimAt(0) end
		if w:GetThrowAt() > 0 then w:SetThrowAt(0) end
		if IsValid(w:GetMark()) then w:SetMark(NULL) end
	end

	function T.LetGo(w, ply)
		local mark = w:GetMark()
		local locked = IsValid(mark) and CurTime() - w:GetMarkAt() >= LOCK
		w:SetGone(true)
		local eye, aim = ply:EyePos(), ply:GetAimVector()
		local right = aim:Cross(vector_up):GetNormalized()
		local from = eye + aim * 13 + right * 6
		local tr = util.TraceHull({ start = eye, endpos = from, mins = Vector(-2, -2, -2), maxs = Vector(2, 2, 2), filter = ply, mask = MASK_SHOT })
		if tr.Hit then from = tr.HitPos end
		local can = ents.Create("ent_hg_empty_can")
		if not IsValid(can) then return end
		can.Model = w.WorldModel
		can:SetPos(from)
		can:SetAngles(Angle(0, aim:Angle().y, 0))
		can:Spawn()
		if locked then
			can:Launch(ply, (aim + Vector(0, 0, 0.08)):GetNormalized(), 1020, mark)
		else
			local at = util.TraceLine({ start = eye, endpos = eye + aim * 4000, filter = ply, mask = MASK_SHOT }).HitPos
			can:Launch(ply, ((at - from):GetNormalized() + Vector(0, 0, 0.05)):GetNormalized(), 900 + math.max(ply:GetVelocity():Dot(aim), 0))
		end
		ply:EmitSound("fractured/briefcase/throw.wav", 60, math.random(122, 132), 0.6, CHAN_AUTO)
		ply:ViewPunch(Angle(3, -2, -1.4))
	end

	-- true: the can is being aimed or thrown, the weapon does nothing else meanwhile
	function T.Think(w, ply)
		local now, at = CurTime(), w:GetThrowAt()
		if at > 0 then
			if not w:GetGone() and now - at >= HIGH then T.LetGo(w, ply) end
			if now - at >= DONE and not w.hgOver then
				w.hgOver = true
				if ply:HasWeapon("weapon_hands_sh") then ply:SelectWeapon("weapon_hands_sh") end
				w:Remove()
			end
			return true
		end
		if not Fit(w, ply) or not ply:KeyDown(IN_ATTACK2) then
			if w:GetAimAt() > 0 then T.Reset(w) end
			return false
		end
		if w:GetAimAt() <= 0 then w:SetAimAt(now) end
		if (w.hgLook or 0) <= now then
			w.hgLook = now + 0.05
			local who = Case().FindMark(w, ply)
			if who ~= (IsValid(w:GetMark()) and w:GetMark() or nil) then
				w:SetMark(who or NULL)
				w:SetMarkAt(now)
			end
		end
		-- (clicked while the arm is still going up: it goes as soon as it is there)
		if ply:KeyPressed(IN_ATTACK) then w.hgWant = true end
		if w.hgWant and now - w:GetAimAt() >= RAISE * 0.8 then
			w.hgWant = nil
			w:SetThrowAt(now)
			ply:ViewPunch(Angle(-1.4, 1, 0.8))
		end
		return true
	end
	return
end

net.Receive("hg_can_hit", function()
	local who, side = net.ReadEntity(), net.ReadBool()
	if IsValid(who) then who.fracStumble = { at = CurTime(), side = side and 1 or -1 } end
end)

function T.HUD(w)
	if w:GetLeft() > 0 then return end
	local K, case = hg.Kit, Case()
	if case and case.DrawHUD then case.DrawHUD(w) end
	if not K then return end
	w.hudA = Lerp(FrameTime() * 9, w.hudA or 0, w:GetThrowAt() <= 0 and w:GetAimAt() <= 0 and 1 or 0)
	if w.hudA > 0.02 then K.Text("Empty. Hold RMB to aim, LMB to throw it", "FracK_Small", ScrW() / 2, ScrH() / 2 + K.U(92), Color(232, 224, 210, 200 * w.hudA), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, true) end
end

-- t, forward, right and up of the shoulder, where the fingers point (0 ahead, 90 up)
local KEYS = {
	{ 0, -2, 6.5, 6.5, 122 }, { 0.1, -7, 6.5, 8, 150 }, { 0.185, 5, 5, 12.5, 96 }, { HIGH, 18, 1.5, 6.5, 18 },
	{ 0.36, 17, -6, -5, -44 }, { DONE, 8, 0, -16, -66 },
}
local pose = {}
local function Along(t)
	local n, i = #KEYS, 1
	while i < n - 1 and t > KEYS[i + 1][1] do i = i + 1 end
	local a, b, p, q = KEYS[i], KEYS[i + 1], KEYS[math.max(i - 1, 1)], KEYS[math.min(i + 2, n)]
	local d = b[1] - a[1]
	local u = math.Clamp((t - a[1]) / d, 0, 1)
	local u2, u3 = u * u, u * u * u
	for c = 1, 4 do
		local x0, x1 = a[c + 1], b[c + 1]
		local m0 = i > 1 and (x1 - p[c + 1]) / (b[1] - p[1]) * d or 0
		local m1 = i < n - 1 and (q[c + 1] - x0) / (q[1] - a[1]) * d or 0
		pose[c] = (2 * u3 - 3 * u2 + 1) * x0 + (u3 - 2 * u2 + u) * m0 + (3 * u2 - 2 * u3) * x1 + (u3 - u2) * m1
	end
	return pose[1], pose[2], pose[3], pose[4]
end

-- after the weapon's own FracHold: the arms go from there to the throw and back
function T.Hold(w, ply)
	local H, now = hg.FracHands, CurTime()
	local st = w.hgCT
	if not st then st = { k = 0, at = now } w.hgCT = st end
	local dt = math.Clamp(now - st.at, 0, 0.05)
	st.at = now
	local throwing = w:GetThrowAt() > 0
	local t = throwing and now - w:GetThrowAt() or 0
	st.t = throwing and t
	st.k = math.Approach(st.k, (throwing and t < DONE - 0.14 or not throwing and w:GetAimAt() > 0) and 1 or 0, dt / (throwing and t > 0.4 and 0.16 or RAISE))
	if st.k <= 0 or not hg.CanUseRightHand(ply) then return end
	local fr = H.Frame(ply)
	if not fr then return end
	local k = H.Ease(st.k)
	local F, R = ply:EyeAngles():Forward(), fr.right
	F = LerpVector(0.85, fr.fwd, F):GetNormalized()
	local U = R:Cross(F):GetNormalized()
	local f, r, u, th = Along(t)
	-- through their own eyes it has to be seen
	if ply == LocalPlayer() and GetViewEntity() == ply then
		local e = math.Clamp(1 - t / 0.2, 0, 1)
		f, r = f + 9 * e, r + 3.5
	end
	if not throwing then u, th = u + 0.15 * math.sin(now * 5.3), th + 2 * math.sin(now * 2.1) end
	local rad = math.rad(th)
	local ang = H.PalmAngle(F * math.cos(rad) + U * math.sin(rad), F * math.sin(rad) - U * math.cos(rad))
	H.ElbowOut(ply, fr, "R", 11, 1, 2, k)
	H.Place(ply, w, "R", H.Reach(fr, "R", fr.R + F * f + R * r + U * u, 24.4), ang, k)
	local shut = w:GetGone() and 0.25 or 1
	H.Fingers(ply, "R", { -10 - 24 * shut, -14 - 30 * shut, -8 - 22 * shut, w = 1 })
	-- the other hand: out at whoever it is for, pulled in as the can goes
	if hg.CanUseLeftHand(ply) then
		local pull = throwing and H.Ease((t - 0.08) / 0.2) or 0
		local at = fr.L + F * Lerp(pull, 17, 6) + R * Lerp(pull, 2.5, -5) + U * Lerp(pull, -2.5, -11)
		H.ElbowOut(ply, fr, "L", 9 - 4 * pull, 12, 2 - 7 * pull, k)
		H.Place(ply, w, "L", H.Reach(fr, "L", at, 23), H.PalmAngle((F * Lerp(pull, 1, 0.8) + R * Lerp(pull, 0.18, 0.5) + U * 0.25):GetNormalized(), LerpVector(pull, (R * 0.5 - U):GetNormalized(), R)), k)
		H.Fingers(ply, "L", { -8 - 30 * pull, -14 - 34 * pull, -10 - 20 * pull, w = k })
	end
end

-- lean, twist, knees, roll, step, nod: wound up over the back foot, and the whole body goes after it
function T.Body(w, l, tw, dr, ro, sf, nod)
	local st = w.hgCT
	if not st or st.k <= 0 then return l, tw, dr, ro, sf, nod end
	local E = hg.FracHands.Ease
	local k, t = E(st.k), st.t or 0
	local wind = st.t and E(t / 0.1) or 0
	local go = st.t and E((t - 0.1) / 0.17) or 0
	return Lerp(k, l or 0, -5 - 5 * wind + 24 * go), Lerp(k, tw or 0, 13 + 11 * wind - 46 * go), Lerp(k, dr or 0, 0.8 + 0.8 * wind + 0.6 * go), Lerp(k, ro or 0, 3 + 2 * wind - 8 * go),
		Lerp(k, sf or 0, -2 - 2 * wind + 8 * go), Lerp(k, nod or 0, 2 + 6 * go)
end