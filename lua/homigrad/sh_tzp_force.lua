-- TZP for somebody who did not ask for it. With a can in the hand and somebody's back in front of
-- you: hold RMB. One arm goes round their chest, the can goes over their mouth and they breathe it
-- for as long as the key is down. They can fight it off (W A S D, again and again).
-- What the gas does: sh_tzp.lua. The can: weapons/weapon_tzp.lua.
hg = hg or {}
hg.TZP = hg.TZP or {}
local Z = hg.TZP
local F = Z.Force or {}
Z.Force = F
F.GAS = 0.75          -- seconds from the grab until it hisses
local GAP, FAR = 13, 62 -- how close they are held, how far apart ends it
local PRESS, EASE = 0.085, 0.15 -- what one key press is worth, what is lost of it in a second
local TURN = 28       -- degrees they can turn in it
local MOVES = bit.bor(IN_JUMP, IN_DUCK)

local clamp, sin, pi = math.Clamp, math.sin, math.pi

-- who has got ply, since when
function F.By(ply)
	local at = ply:GetNWFloat("hgTFAt", 0)
	if at <= 0 then return end
	return ply:GetNWEntity("hgTFBy"), at
end
-- whom ply has got, since when
function F.Of(ply)
	local at = ply:GetNWFloat("hgTF", 0)
	if at <= 0 then return end
	return ply:GetNWEntity("hgTFVic"), at
end
local function In(ply) return ply:GetNWFloat("hgTF", 0) > 0 or ply:GetNWFloat("hgTFAt", 0) > 0 end

function F.Can(ply)
	if not ply:Alive() or ply:InVehicle() or In(ply) then return end
	local w = ply:GetActiveWeapon()
	if not IsValid(w) or w:GetClass() ~= "weapon_tzp" or w:GetLeft() <= 0 or w:GetHuffAt() > 0 then return end
	if IsValid(ply:GetNWEntity("FakeRagdoll")) or not hg.CanUseRightHand(ply) or not hg.CanUseLeftHand(ply) then return end
	local v = hg.BackKill and hg.BackKill.Target(ply)
	if v and not In(v) then return v, w end
end

hook.Add("SetupMove", "hg_tzp_force", function(ply, mv)
	if not In(ply) then return end
	mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1)
	mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(MOVES)))
end)
hook.Add("StartCommand", "hg_tzp_force", function(ply, cmd)
	if not In(ply) then return end
	cmd:RemoveKey(IN_ATTACK)
	if ply:GetNWFloat("hgTFAt", 0) > 0 then cmd:RemoveKey(IN_ATTACK2) end
end)

if SERVER then
	local held = {} -- [who does it] = state

	local function Sound(ent, name, vol, lo, hi)
		if IsValid(ent) then ent:EmitSound("fractured/tzp/" .. name .. ".wav", 64, math.random(lo, hi), vol, CHAN_AUTO) end
	end

	local function Free(ply, pos)
		return not util.TraceHull({ start = ply:GetPos(), endpos = pos, mins = ply:OBBMins(), maxs = ply:OBBMaxs(), filter = function(e) return not e:IsPlayer() end, mask = MASK_PLAYERSOLID }).Hit
	end

	local function End(ply, broke)
		local S = held[ply]
		if not S then return end
		held[ply] = nil
		if S.hiss then S.hiss:Stop() end
		local v = S.v
		if IsValid(ply) then
			ply:SetNWFloat("hgTF", 0)
			ply.hgTFNext = CurTime() + (broke and 2.5 or 1)
		end
		if IsValid(v) then
			v:SetNWFloat("hgTFAt", 0)
			v:SetNWFloat("hgTFFight", 0)
			if S.gas and v:Alive() then
				Sound(v, "release", 0.7, 97, 104)
				timer.Simple(0.3, function() if IsValid(v) and v:Alive() then Sound(v, "exhale", 0.85, 96, 104) end end)
			end
		end
		if not IsValid(ply) or not IsValid(v) or not ply:Alive() or not v:Alive() then return end
		if IsValid(ply.FakeRagdoll) or IsValid(v.FakeRagdoll) then return end
		-- (they stand inside each other: apart again, or neither of them can walk)
		local d = v:GetPos() - ply:GetPos()
		d.z = 0
		d = d:LengthSqr() > 1 and d:GetNormalized() or Angle(0, ply:EyeAngles().y, 0):Forward()
		local back, on = v:GetPos() - d * 36, ply:GetPos() + d * 36
		back.z, on.z = ply:GetPos().z, v:GetPos().z
		if Free(ply, back) then ply:SetPos(back) elseif Free(v, on) then v:SetPos(on) end
		if broke then
			ply:SetVelocity(d * -170)
			v:SetVelocity(d * 90)
			ply:ViewPunch(Angle(-9, math.Rand(-6, 6), math.Rand(-5, 5)))
			v:ViewPunch(Angle(5, 0, math.Rand(-4, 4)))
			ply:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 62, 96)
		end
	end
	F.End = End

	function F.Start(ply, v, wep)
		if held[ply] or In(ply) or In(v) then return false end
		local d = v:GetPos() - ply:GetPos()
		d.z = 0
		d:Normalize()
		local to = v:GetPos() - d * GAP
		to.z = ply:GetPos().z
		if Free(ply, to) then ply:SetPos(to) end
		ply:SetLocalVelocity(vector_origin) v:SetLocalVelocity(vector_origin)
		ply:SetEyeAngles(Angle(4, d:Angle().y, 0))
		local now = CurTime()
		held[ply] = { v = v, wep = wep, at = now, tick = now, fight = 0, breath = 0 }
		ply:SetNWEntity("hgTFVic", v)
		ply:SetNWFloat("hgTFYaw", d:Angle().y)
		ply:SetNWFloat("hgTF", now)
		v:SetNWEntity("hgTFBy", ply)
		v:SetNWFloat("hgTFYaw", v:EyeAngles().y)
		v:SetNWFloat("hgTFFight", 0)
		v:SetNWFloat("hgTFAt", now)
		ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 60, 96)
		Sound(ply, "shake" .. math.random(4), 0.7, 96, 106)
		v:ViewPunch(Angle(-6, math.Rand(-4, 4), math.Rand(-5, 5)))
		return true
	end

	hook.Add("KeyPress", "hg_tzp_force", function(ply, key)
		if key == IN_ATTACK2 then
			if (ply.hgTFNext or 0) > CurTime() then return end
			local v, w = F.Can(ply)
			if v and not (ply.organism and ply.organism.otrub) then F.Start(ply, v, w) end
			return
		end
		if key ~= IN_FORWARD and key ~= IN_BACK and key ~= IN_MOVELEFT and key ~= IN_MOVERIGHT then return end
		local by = F.By(ply)
		local S = IsValid(by) and held[by]
		if not S or S.v ~= ply then return end
		-- (who is out of breath, or full of it already, has less to put up)
		local st = ply.organism and ply.organism.stamina
		local strong = st and st[1] and clamp(st[1] / 90, 0.45, 1) or 1
		S.fight = S.fight + PRESS * strong * (1 - 0.45 * Z.High(ply))
		if st and st[1] then st[1] = math.max(st[1] - 1.5, 0) end
		if S.fight >= 1 then End(by, true) end
	end)

	hook.Add("Think", "hg_tzp_force", function()
		if next(held) == nil then return end
		local now = CurTime()
		for ply, S in pairs(held) do
			local v, w = S.v, S.wep
			local dt = clamp(now - S.tick, 0, 0.1)
			S.tick = now
			if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply.organism and ply.organism.otrub
				or not IsValid(v) or not v:Alive() or IsValid(v.FakeRagdoll) or v.organism and v.organism.otrub
				or not IsValid(w) or ply:GetActiveWeapon() ~= w or w:GetLeft() <= 0
				or ply:InVehicle() or v:InVehicle()
				or ply:GetPos():DistToSqr(v:GetPos()) > FAR * FAR or now - S.at > 0.5 and not ply:KeyDown(IN_ATTACK2) then
				End(ply)
				continue
			end
			S.fight = math.max(S.fight - EASE * dt, 0)
			local sent = math.Round(S.fight, 2)
			if sent ~= S.sent then S.sent = sent v:SetNWFloat("hgTFFight", sent) end
			if now - S.at < F.GAS then continue end
			if not S.gas then
				S.gas = true
				Sound(ply, "press", 0.8, 97, 104)
				S.hiss = CreateSound(w, "fractured/tzp/hiss.wav")
				S.hiss:SetSoundLevel(60)
				S.hiss:PlayEx(0.7, 100)
				if v.Notify then v:Notify("Something's over my mouth!", 3, "tzp_forced", 0, nil, Color(255, 120, 110)) end
			end
			if now >= S.breath then
				S.breath = now + 1.75
				Sound(v, "inhale", 0.9, 98, 108)
				v:ViewPunch(Angle(math.Rand(-3, -1), math.Rand(-2, 2), math.Rand(-2, 2)))
			end
			w:SetLeft(math.max(w:GetLeft() - dt, 0))
			w.modeValues[1] = w:GetLeft()
			Z.Inhale(v, dt)
			if w.poisoned2 and v.organism then v.organism.poison4 = CurTime() w.poisoned2 = nil end
			if w:GetLeft() <= 0 and ply.Notify then ply:Notify("The can is empty.", 2, "tzp_empty", 0) end
		end
	end)

	local function Out(ply)
		End(ply)
		for by, S in pairs(held) do if S.v == ply then End(by) end end
	end
	hook.Add("PlayerDeath", "hg_tzp_force", Out)
	hook.Add("PlayerDisconnected", "hg_tzp_force", Out)
	hook.Add("PlayerSpawn", "hg_tzp_force", function(ply)
		Out(ply)
		ply:SetNWFloat("hgTF", 0) ply:SetNWFloat("hgTFAt", 0)
	end)
	return
end

---------------------------------------------------------------------------
-- how it looks
---------------------------------------------------------------------------
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function At(ent, name)
	local b = IsValid(ent) and ent:LookupBone("ValveBiped.Bip01_" .. name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation(), m
end

-- the state of the picture: comes on with the grab, fades when it is over
local function State(ply, key, now, who, at)
	local st = ply[key]
	if not st and not at then return end
	if not st or at and st.at ~= at then st = { at = at, w = st and st.w or 0, tick = now } ply[key] = st end
	if IsValid(who) then st.who = who end
	if st.n ~= FrameNumber() then
		st.n = FrameNumber()
		st.w = math.Approach(st.w, at and 1 or 0, clamp(now - st.tick, 0, 0.1) / (at and 0.32 or 0.28))
		st.tick = now
	end
	if not at and st.w <= 0 or not IsValid(st.who) then ply[key] = nil return end
	return st
end

-- 0..1, how much of a breath of it is in
local function Breath(t) return t > F.GAS and 0.5 - 0.5 * math.cos(clamp((t - F.GAS) % 1.75 / 1.75, 0, 1) * pi * 2) or 0 end
local function Fight(ply)
	local st = ply.hgTFVicSt
	return st and st.fight or 0
end

-- lean, twist, knees, roll, step, nod (weapon_tzp.lua: FracBody)
function F.Body(ply)
	local st = ply.hgTFSt
	if not st or not IsValid(st.who) then return end
	local t, w = CurTime() - st.at, E(st.w)
	local fight = Fight(st.who)
	local pull = E((t - 0.2) / 0.35)
	local wild = sin(CurTime() * 8.5)
	return (7 - 6 * pull + 1.6 * wild * fight) * w, (-9 + 5 * pull + 6 * sin(CurTime() * 5.2) * fight) * w, (1.2 + 1.6 * pull + 0.8 * fight) * w,
		3.4 * sin(CurTime() * 6.1 + 1) * fight * w, -4 * pull * w, (4 - 2 * pull) * w
end

local function VictimBody(ply)
	local st = ply.hgTFVicSt
	if not st then return end
	local now = CurTime()
	local t, w = now - st.at, E(st.w)
	local k, fight, b = E((t - 0.1) / 0.35), st.fight, Breath(t)
	local go = 0.35 + 0.65 * fight
	-- hauled back off their heels, writhing in it, and the chest filling with the stuff
	return (4 * E(t / 0.1) * (1 - k) - 13 * k - 4 * b + 4 * sin(now * 7.3) * go) * w, (13 * sin(now * 4.9) * go) * w,
		(2.6 * k + 1.1 * go * math.abs(sin(now * 5.7))) * w, (6 * sin(now * 6.4 + 1) * go) * w,
		(4 * k + 2.5 * sin(now * 5.1) * go) * w, (-15 * k - 5 * b + 5 * sin(now * 9.1) * go) * w
end

-- (the body goes along by way of what they hold: hg.BodyDip in cl_item_hands.lua)
local function Wrap(ply)
	local act = ply:GetActiveWeapon()
	if not IsValid(act) or act.hgTFWrap then return end
	local was = act.FracBody
	act.hgTFWrap = true
	act.FracBody = function(self, ...)
		local o = self:GetOwner()
		if IsValid(o) and o.hgTFVicSt then return VictimBody(o) end
		if was then return was(self, ...) end
	end
end

-- (called from hg.MoveArms, cl_move_pose.lua)
function F.Arms(ent, ply)
	local now = CurTime()
	local v, at = F.Of(ply)
	local by, since = F.By(ply)
	if not at and not since and not ply.hgTFSt and not ply.hgTFVicSt then return end
	local st, vs = State(ply, "hgTFSt", now, v, at), State(ply, "hgTFVicSt", now, by, since)
	if vs then
		vs.fight = Lerp(1 - math.exp(-FrameTime() * 7), vs.fight or 0.4, clamp(0.25 + ply:GetNWFloat("hgTFFight", 0), 0, 1))
		Wrap(ply)
	end
	if ent ~= ply or not hg.LimpKit or not hg.FracHands then return end
	local H, Put = hg.FracHands, hg.LimpKit.PutArm
	local fr = H.Frame(ply)
	if not fr then return end
	local f, r, z = fr.fwd, fr.right, fr.up

	if st and not (IsValid(st.who:GetNWEntity("FakeRagdoll"))) then
		v = st.who
		local wep = ply:GetActiveWeapon()
		local head, skull = At(v, "Head1")
		local chest = At(v, "Spine2")
		if head and chest then
			local t, fight = now - st.at, Fight(v)
			local w = E(st.w)
			local face = Angle(0, v:EyeAngles().y, 0):Forward()
			local side = face:Cross(z) -- their right
			-- (the arm across the chest goes by the body, the can by the way the head really looks)
			local body, crown = face, skull:GetAngles():Forward()
			face = skull:GetAngles():Right()
			local shake = (side * sin(now * 13) + crown * sin(now * 17 + 1)) * (0.45 * fight)
			local mouth = head + face * 5.4 + crown * 0.9
			if v == LocalPlayer() and hg.InOwnEyes and hg.InOwnEyes(v) then mouth = EyePos() + EyeAngles():Forward() * 6.4 - EyeAngles():Up() * 1.3 end
			-- the can: round the right side of their head and over the mouth
			local cup = (crown - face * 0.1):GetNormalized()
			local nose = -face
			nose = (nose - cup * nose:Dot(cup)):GetNormalized()
			local arc = 1 - E((t - 0.18) / 0.42)
			local grip = mouth - nose * (0.2 + 6 * arc) - cup * 2.62 + side * (7 * arc) - z * (3 * arc) + shake
			local ra = H.PalmAngle(nose:Cross(cup), nose)
			Put(ent, "R", H.Reach(fr, "R", grip - ra:Forward() * 3.5 - ra:Right() * 1.5, 25), ra, r * 0.95 + z * 0.12, w * E(t / 0.3))
			H.Curl(ent, "R", { -34, -44, -30, w = w })
			-- the other arm: across the chest, and it hauls them in
			local palm = chest + body * 6.2 + side * (1.5 - 6 * (1 - E(t / 0.22))) + z * 2 - shake * 0.6
			local la = H.PalmAngle((side * 0.95 + z * 0.22):GetNormalized(), -body)
			Put(ent, "L", H.Reach(fr, "L", H.WristFor(palm, la), 25), la, -r * 0.9 - z * 0.35, w * E(t / 0.2))
			H.Curl(ent, "L", { -26, -38, -26, w = w })
			-- the gas (drawn by weapon_tzp.lua)
			if IsValid(wep) and wep:GetClass() == "weapon_tzp" and at then
				local on = t > F.GAS
				wep.hgPress = on and 1 or 0
				local s = wep.hgT
				local hand, hm = At(ent, "R_Hand")
				if on and s and hand then
					local ang = hm:GetAngles()
					local g = hand + ang:Forward() * 3.5 + ang:Right() * 1.5
					s.from, s.to, s.cup, s.spray = g + nose * 2.1 + cup * 2.62, mouth + nose * 0.9, cup, now
					Z.gas[wep] = s
				end
			end
		end
	end

	if vs then
		by = vs.who
		local can, bar = At(by, "R_Hand"), At(by, "L_Hand")
		local t, w = now - vs.at, E(vs.w) * E((now - vs.at - 0.14) / 0.25)
		if can and bar and not IsValid(ply.FakeRagdoll) then
			local tug = vs.fight
			local act = ply:GetActiveWeapon()
			-- (somebody with something in the right hand keeps it, and has one hand for this)
			local bare = not IsValid(act) or H.EMPTY[act:GetClass()]
			if bare and hg.CanUseRightHand(ply) then
				local pos = can + f * 1.6 + r * 1.6 - z * (0.8 + 1.4 * tug * (0.5 + 0.5 * sin(now * 9)))
				local a = H.PalmAngle((z * 0.8 - r * 0.55):GetNormalized(), -f)
				Put(ent, "R", H.Reach(fr, "R", H.WristFor(pos, a), 23), a, r * 0.9 - z * 0.5, w)
				H.Curl(ent, "R", { -34, -48, -32, w = w })
			end
			if hg.CanUseLeftHand(ply) then
				local pos = bar + f * 1.8 - r * 4 - z * (0.4 + 1.6 * tug * (0.5 + 0.5 * sin(now * 8.3 + 2)))
				local a = H.PalmAngle((z * 0.75 + r * 0.6):GetNormalized(), -f)
				Put(ent, "L", H.Reach(fr, "L", H.WristFor(pos, a), 23), a, -r * 0.9 - z * 0.5, w)
				H.Curl(ent, "L", { -36, -50, -34, w = w })
			end
		end
	end
end

-- shapes, jaw, lids for the face of who gets it (weapon_tzp.lua: hg.TZP.Face)
function F.Face(ply)
	local st = ply.hgTFVicSt
	if not st then return end
	local t, w = CurTime() - st.at, E(st.w)
	local b, first = Breath(t), 1 - E((t - 0.7) / 0.5)
	return { startle = 0.95 * first * w, fear = 0.8 * w, choke = (0.35 + 0.5 * b) * (1 - first) * w, grimace = 0.5 * st.fight * w },
		(0.12 + 0.3 * b + 0.2 * first) * w, 0.75 * b * (1 - first) * w
end

-- nobody spins round in it
hook.Add("CreateMove", "hg_tzp_force", function(cmd)
	local ply = LocalPlayer()
	if not IsValid(ply) or not In(ply) then return end
	local ang, yaw = cmd:GetViewAngles(), ply:GetNWFloat("hgTFYaw", 0)
	local d = math.AngleDifference(ang.y, yaw)
	if math.abs(d) <= TURN and math.abs(ang.p) <= 35 then return end
	ang.y = yaw + clamp(d, -TURN, TURN)
	ang.p = clamp(ang.p, -35, 35)
	cmd:SetViewAngles(ang)
end)

-- the head is torn back and about
local function View(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles then return end
	local now = CurTime()
	local vs, st = ply.hgTFVicSt, ply.hgTFSt
	if vs then
		local w, k = E(vs.w), 0.4 + 0.6 * (vs.fight or 0)
		view.angles = view.angles + Angle((-7 + 2.4 * sin(now * 7.1) * k) * w, 3.4 * sin(now * 4.9) * k * w, 5 * sin(now * 5.7 + 1) * k * w)
	elseif st and IsValid(st.who) then
		local k = Fight(st.who) * E(st.w)
		-- (their head is where yours looks from: back a little and up over the shoulder)
		local yaw = Angle(0, view.angles.y, 0)
		local off = (yaw:Forward() * -5 - yaw:Right() * 8 + Vector(0, 0, 4)) * E(st.w)
		view.origin = util.TraceHull({ start = view.origin, endpos = view.origin + off, mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), filter = ply, mask = MASK_SOLID_BRUSHONLY }).HitPos
		view.angles = view.angles + Angle(0.9 * sin(now * 7.1) * k, 1.2 * sin(now * 4.9) * k, 1.8 * sin(now * 5.7) * k)
	end
end
hook.Add("PostHGCalcView", "hg_tzp_force", View)
hook.Add("PostPostHGCalcView", "hg_tzp_force", View) -- (things without a camera of their own, the can too: cl_camera.lua)

local look = {}
hook.Add("HUDPaint", "hg_tzp_force", function()
	local ply, K = LocalPlayer(), hg.Kit
	if not K or not IsValid(ply) then return end
	local now = CurTime()
	local text, key, part
	if ply:Alive() then
		if ply:GetNWFloat("hgTFAt", 0) > 0 then
			text, key, part = "Fight it off, again and again", "W A S D", clamp(ply:GetNWFloat("hgTFFight", 0), 0, 1)
		elseif ply:GetNWFloat("hgTF", 0) > 0 then
			text, key = "Keep it on their mouth", "HOLD RMB"
		else
			if (look.next or 0) < now then look.next = now + 0.1 look.v = F.Can(ply) end
			if IsValid(look.v) then text, key = "Force it into their mouth", "HOLD RMB" end
		end
	end
	if text and not hg.Tip(part and "struggle" or "people") then text = nil end
	if text then look.text, look.key = text, key end
	look.a = math.Approach(look.a or 0, text and 1 or 0, FrameTime() * 6)
	look.part = part and Lerp(1 - math.exp(-FrameTime() * 14), look.part or 0, part) or nil
	if look.a <= 0 or not look.text then return end
	local U, a = K.U, look.a * 255
	local tw, kw = K.TextW(look.text, "FracK_Text"), K.TextW(look.key, "FracK_Text")
	local all = tw + kw + U(12)
	local x, y = ScrW() / 2 - all / 2, ScrH() * 0.7 + U(10) * (1 - look.a)
	K.Text(look.key, "FracK_Text", x, y, Color(204, 66, 50, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, true)
	K.Text(look.text, "FracK_Text", x + kw + U(12), y, Color(234, 226, 212, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, true)
	if look.part then
		surface.SetDrawColor(20, 16, 14, a * 0.6) surface.DrawRect(x, y + U(30), all, U(3))
		surface.SetDrawColor(204, 66, 50, a) surface.DrawRect(x, y + U(30), all * look.part, U(3))
	end
end)
