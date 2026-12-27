-- Evaluate, client side (server: sv_evaluate.lua).
-- Radial option for traitors. When the server answers, the character raises
-- their hands, turns the palms up and looks them over (view pitch is steered in
-- CreateMove, the arms go through the normal hand IK in cl_tpik.lua). The readout
-- comes out of the palms on the same lines and plates as the weapon inspect
-- (autorun/client/hg_weapon_inspect_hud.lua): kills this round, the closest living
-- player and how long until the police come.
-- With a weapon out, the right hand keeps it and only the left palm is looked at.
-- Attacking, aiming or jumping puts the hands down early.
--
-- Console: hg_evaluate       (same as the radial option)
--          hg_evaluate_test  (admin / singleplayer, skips role/time/cooldown)

local UNLOCK_AFTER = 300
-- LOOK_IN + HOLD is also ANIM_LEN in sv_evaluate.lua
local LOOK_IN, HOLD, LOOK_OUT = 0.6, 7.6, 1.15
local LOOK_PITCH = 26
local UNIT_TO_M = 0.01905
local POLICE_NONE, POLICE_COMING, POLICE_HERE = 0, 1, 2

local ev = { active = false } -- current readout
local nextAllowed = 0          -- client-side copy of the cooldown, for the radial label

-- ragdolled or in a vehicle. "FakeRagdoll" is an entity (NULL while standing):
-- read as a bool, that NULL counts as true and nothing ever played.
local function CantLook(ply)
	return ply:InVehicle() or IsValid(ply.FakeRagdoll) or IsValid(ply:GetNWEntity("FakeRagdoll"))
end

-- hg_evaluate_debug 1: says in the console what the hands are doing, or what stops them
local cvDebug = CreateClientConVar("hg_evaluate_debug", "0", false, false, "Print why the Evaluate hand animation plays or not", 0, 1)
local lastNote
local function Note(ply, msg)
	if ply ~= LocalPlayer() or not cvDebug:GetBool() or lastNote == msg then return end
	lastNote = msg
	print("[evaluate] hands: " .. msg)
end

local function Ask()
	net.Start("hg_evaluate")
	net.SendToServer()
end
concommand.Add("hg_evaluate", Ask)

local function Say(msg)
	local lply = LocalPlayer()
	if IsValid(lply) and lply.Notify then lply:Notify(msg, 3) else chat.AddText(color_white, msg) end
end

net.Receive("hg_evaluate_result", function()
	local ok = net.ReadBool()
	local reason = net.ReadString()
	local nextAt = net.ReadFloat()
	if nextAt > 0 then nextAllowed = nextAt end
	if not ok then
		if reason ~= "" then Say(reason) end
		return
	end
	local kills = net.ReadUInt(8)
	local target = net.ReadBool() and net.ReadVector() or nil
	local police = net.ReadUInt(2)
	local policeAt = net.ReadFloat()
	local others, down, armed = net.ReadUInt(8), net.ReadUInt(8), net.ReadUInt(8)
	local victims = {}
	for i = 1, net.ReadUInt(2) do victims[i] = net.ReadString() end

	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	lastNote = nil
	if CantLook(lply) then Note(lply, "skipped, ragdolled or in a vehicle") end
	ev = {
		active = true,
		start = CurTime(),
		hold = HOLD,
		kills = kills,
		target = target,
		dist = target and math.Round(lply:GetPos():Distance(target) * UNIT_TO_M) or 0,
		police = police,
		policeAt = policeAt,
		others = others, down = down, armed = armed,
		victims = victims,
		springs = {},
		palms = {},
		-- ragdolled or driving: just the readout, the view is left alone
		lookLocked = CantLook(lply),
	}
	local T = hg.InspectUI and hg.InspectUI.Upper or string.upper
	local title = T(hg.LangTranslate and hg.LangTranslate("Evaluate") or "Evaluate")
	ev.title = title
	ev.sc = hg.FracScramble and hg.FracScramble(title) or nil
	if ev.sc and hg.FracScrambleStart then hg.FracScrambleStart(ev.sc, 0.5, 0.7) end
	surface.PlaySound("shitty/tap-resonant.wav")
end)

-- 0..1 how far the hands are up / the head is down
local function LookAmount(t, hold)
	if t <= 0 then return 0 end
	if t < LOOK_IN then return math.ease.OutCubic(t / LOOK_IN) end
	if t < LOOK_IN + hold then return 1 end
	local o = (t - LOOK_IN - hold) / LOOK_OUT
	if o >= 1 then return 0 end
	return 1 - math.ease.InOutSine(o)
end

local CANCEL_KEYS = bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP)

hook.Add("CreateMove", "hg_evaluate_look", function(cmd)
	if not ev.active then return end
	local lply = LocalPlayer()
	local t = CurTime() - ev.start
	if not IsValid(lply) or not lply:Alive() or t > LOOK_IN + ev.hold + LOOK_OUT then
		ev.active = false
		return
	end

	-- the click that picked it in the radial menu doesn't count
	if t > 0.6 and t < LOOK_IN + ev.hold and bit.band(cmd:GetButtons(), CANCEL_KEYS) ~= 0 then
		ev.hold = t - LOOK_IN
		net.Start("hg_evaluate_stop")
		net.SendToServer()
	end

	if ev.lookLocked then return end
	if CantLook(lply) then
		ev.lookLocked = true
		return
	end
	local ang = cmd:GetViewAngles()
	if not ev.basePitch then ev.basePitch = ang.p end
	-- yaw stays free; pitch is taken to the hands and handed back afterwards
	ang.p = Lerp(LookAmount(t, ev.hold), ev.basePitch, LOOK_PITCH)
	cmd:SetViewAngles(ang)
end)

---------------------------------------------------------------------------
-- the arms (hg.EvalHands: from hg.MainTPIKFunction in cl_tpik.lua, for every
-- player, before the arm IK runs; hg.EvalFingers: right after it)
---------------------------------------------------------------------------
-- how far into the move this player is: seconds, 0..1 on the way out
local function PoseTime(ply)
	if ply == LocalPlayer() then
		if not ev.active or ev.lookLocked then return end
		local t = CurTime() - ev.start
		return t, math.Clamp((t - LOOK_IN - ev.hold) / LOOK_OUT, 0, 1)
	end
	local fin = ply:GetNWFloat("hgEvalEnd", 0)
	if fin <= 0 or CurTime() > fin + LOOK_OUT then return end
	local start = ply:GetNWFloat("hgEvalStart", 0)
	return CurTime() - start, math.Clamp((CurTime() - fin) / LOOK_OUT, 0, 1)
end

local function BoneMat(e, name)
	local b = e:LookupBone(name)
	return b and e:GetBoneMatrix(b), b
end

-- the move: hands come up one after the other, palms turned to the face; each is
-- looked over; both are turned to see the backs; they're rubbed together as if
-- something would come off; looked at once more. Then they close into fists,
-- sink and are let go.
local BACKS_AT, BACKS_FOR = 2.6, 1.7
local RUB_AT, RUB_FOR = 5.0, 1.6

function hg.EvalHands(ply, ent, wpn)
	ply.hgEvalPose = nil
	local H = hg.FracHands
	if not H or ent ~= ply or not IsValid(wpn) or ply:InVehicle() then return end
	local t, out = PoseTime(ply)
	if not t or out >= 1 or t <= 0 then return end

	-- hands that are busy with something else stay with it
	local busy
	if wpn.reload then busy = "reloading"
	elseif ply:GetNetVar("handcuffed", false) then busy = "handcuffed"
	elseif ply:GetNetVar("headcrab") then busy = "headcrab"
	elseif IsValid(ply:GetNWEntity("carryent")) or IsValid(ply:GetNetVar("carryent2")) then busy = "carrying something"
	elseif IsValid(ply:GetNWEntity("FracLootEnt")) then busy = "looting"
	elseif ply:GetNWBool("ZC_NeckStagger", false) then busy = "holding their throat"
	elseif ply:GetNWBool("ZC_AA_Hold", false) then busy = "holding a wrist"
	elseif ply.Ability_NeckBreak and IsValid(ply.Ability_NeckBreak.Victim) then busy = "breaking a neck"
	elseif wpn.GetIsChoking and wpn:GetIsChoking() then busy = "choking someone" end
	if busy then Note(ply, "skipped, " .. busy) return end

	local head = BoneMat(ply, "ValveBiped.Bip01_Head1")
	local fr = H.Frame(ply)
	if not head or not fr then Note(ply, "skipped, the model is missing bones") return end

	local E = H.Ease
	local fwd, right, up = fr.fwd, fr.right, fr.up
	local eye = head:GetTranslation() + up * 3 + fwd * 4
	local both = H.EMPTY[wpn:GetClass()] or false
	local breath = math.sin(t * 1.6) * 0.25

	-- 0..1 for each beat of the move
	local function Beat(at, len, soft)
		return E((t - at) / soft) * (1 - E((t - at - len) / soft))
	end
	local rub = both and Beat(RUB_AT, RUB_FOR, 0.5) or 0
	local fist = E(out / 0.3)
	local shiver = fist * (1 - E((out - 0.3) / 0.3))

	for i = 1, both and 2 or 1 do
		local left = i == 1
		local S = left and "L" or "R"
		local side = left and -1 or 1
		local free = left and hg.CanUseLeftHand(ply) or not left and hg.CanUseRightHand(ply)
		if free then
			local lagIn, lagOut = (i - 1) * 0.16, (i - 1) * 0.07
			local w = E((t - lagIn) / 0.75) * (1 - E((out - 0.36 - lagOut) / 0.55))

			-- the palms take turns coming a little closer, each slowly tilting
			local look = math.sin((t - 0.6) * 1.35) * -side
			local palm = fr.mid
				+ fwd * (16.5 - math.max(look, 0) * 2 - fist * 2.5)
				+ right * side * (both and 5.4 or 3.4)
				+ up * (-1.2 + look * 0.9 + breath - fist * 2.5)
			local fingers = up * 0.85 + fwd * 0.5 - right * side * 0.12

			-- palms-down on the way up, over to see the backs, down again as they drop
			local turnIn = E((t - 0.2 - lagIn) / 0.8)
			local back = Beat(BACKS_AT + (i - 1) * 0.22, BACKS_FOR, 0.55)
			local turn = (1 - turnIn) * 115 + back * 158 + fist * 62
				+ (10 * math.sin(t * 1.7 + i * 1.9) + 6) * turnIn * (1 - fist)
			local ang = H.PalmAngle(fingers, eye - palm)
			ang:RotateAroundAxis(ang:Forward(), left and turn or -turn)
			local pos = H.WristFor(palm, ang)

			if rub > 0 then
				-- palm to palm, sliding past each other
				local along = (fwd * 0.72 + up * 0.55):GetNormalized()
				local slide = math.sin((t - RUB_AT) * 11) * 1.7 * side
				local rubPalm = fr.mid + fwd * 14 - up * 2.5 + right * side * 0.35 + along * slide
				local rubAng = H.PalmAngle(along - right * side * 0.12, right * -side)
				pos = LerpVector(rub, pos, H.WristFor(rubPalm, rubAng))
				ang = LerpAngle(rub, ang, rubAng)
			end

			if shiver > 0 then
				pos = pos + up * (math.sin(t * 47 + i) * 0.1 * shiver) + right * (math.sin(t * 41 + i * 2) * 0.1 * shiver)
			end
			pos = H.Reach(fr, S, pos, 21.5)
			H.ElbowOut(ply, fr, S, 8 + rub * 5, 18, 1)
			H.Place(ply, wpn, S, pos, ang, w)

			-- open and slowly moving, flat while rubbing, a fist at the end
			local o1, o2, o3 = Lerp(rub, -17, -5), Lerp(rub, -21, -7), Lerp(rub, -14, -4)
			H.Fingers(ply, S, { Lerp(fist, o1, -64), Lerp(fist, o2, -82), Lerp(fist, o3, -46),
				w = w, amp = 0.75 * (1 - fist) * (1 - rub), rate = 2.1, lag = 0.45 + i * 0.1 })
		end
	end

	Note(ply, "posing " .. (both and "both hands" or "the left hand") .. " with " .. wpn:GetClass()
		.. (hg.CanUseLeftHand(ply) and "" or " (left hand not free)"))
	ply.hgEvalPose = { both = both }
end
-- after the arm IK: the middle of each palm, for the lines of the readout
function hg.EvalFingers(ply, ent)
	local pose = ply.hgEvalPose
	if not pose or ent ~= ply or ply ~= LocalPlayer() then return end
	for i = 1, pose.both and 2 or 1 do
		local s = i == 1 and "L" or "R"
		local m = BoneMat(ent, "ValveBiped.Bip01_" .. s .. "_Hand")
		if m and (i == 1 and hg.CanUseLeftHand(ply) or i == 2 and hg.CanUseRightHand(ply)) then
			local ang = m:GetAngles()
			ev.palms[s] = { pos = m:GetTranslation() + ang:Forward() * 3.6 + ang:Right() * 0.9, at = CurTime() }
		end
	end
end

---------------------------------------------------------------------------
-- the readout
---------------------------------------------------------------------------
local arrowPoly = {}
local function Arrow(cx, cy, size, rad)
	local s, c = math.sin(rad), math.cos(rad)
	local pts = { { 0, -size }, { size * 0.62, size * 0.7 }, { 0, size * 0.32 }, { -size * 0.62, size * 0.7 } }
	for i, p in ipairs(pts) do
		local v = arrowPoly[i] or {}
		v.x = cx + p[1] * c - p[2] * s
		v.y = cy + p[1] * s + p[2] * c
		arrowPoly[i] = v
	end
	draw.NoTexture()
	surface.DrawPoly(arrowPoly)
end

-- where a palm is on screen (no hands to see: the bottom of the screen)
local function PalmOnScreen(s, a)
	local p = ev.palms[s]
	if p and CurTime() - p.at < 0.2 then
		local scr = p.pos:ToScreen()
		if scr.visible ~= false and scr.x > 0 and scr.x < ScrW() and scr.y > 0 and scr.y < ScrH() then
			return scr.x, scr.y, true
		end
	end
	return ScrW() / 2 + (s == "L" and -1 or 1) * ScrH() * 0.09, ScrH() * Lerp(a, 1.1, 0.72), false
end

local function Clock(sec)
	sec = math.max(0, math.ceil(sec))
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

hook.Add("HUDPaint", "hg_evaluate_card", function()
	if not ev.active then return end
	local lply = LocalPlayer()
	local ui = hg.InspectUI
	if not IsValid(lply) or not lply:Alive() or not ui then return end
	local U, T, Upper, Ease = ui.U, ui.T, ui.Upper, ui.EaseOut

	local now, rt = CurTime(), RealTime()
	local t = now - ev.start
	-- on the way out the plates fold up one after another and are pulled into
	-- the closing hands
	local exit = math.Clamp((t - LOOK_IN - ev.hold) / LOOK_OUT, 0, 1)
	if exit >= 1 then return end
	local out = 1 - Ease((exit - 0.82) / 0.18)

	local sw, sh = ScrW(), ScrH()
	local a = LookAmount(t, ev.hold)
	local lx, ly, lSeen = PalmOnScreen("L", a)
	local rx, ry, rSeen = PalmOnScreen("R", a)
	if lSeen and not rSeen then rx, ry = lx, ly elseif rSeen and not lSeen then lx, ly = rx, ry end

	-- motes rising off the palms
	for i = 1, 12 do
		local k = (rt * 0.32 + i * 0.137) % 1
		local ox, oy = lx, ly
		if i % 2 == 0 then ox, oy = rx, ry end
		local mx = ox + math.sin(i * 12.9 + k * 3) * U(34)
		surface.SetDrawColor(255, 255, 255, 130 * math.sin(k * math.pi) * out * math.Clamp((t - 0.5) / 0.6, 0, 1))
		surface.DrawRect(mx, oy - k * U(120), U(2), U(2))
	end

	-- the plates sit around the hands and trail them a little
	local cx = math.Clamp((lx + rx) / 2, sw / 2 - U(160), sw / 2 + U(160))
	local cy = math.Clamp((ly + ry) / 2, sh * 0.5, sh * 0.68)
	local pw, ph = U(300), U(112)
	local gap = U(200)

	-- one plate: opens out of the hand after `delay`. Returns its rect, text alpha
	local function Plate(key, isLeft, dy, delay)
		local pt = t - delay
		if pt <= 0 then return end
		local hx, hy = rx, ry
		if isLeft then hx, hy = lx, ly end
		local tx = isLeft and (cx - gap - pw) or (cx + gap)
		tx = math.Clamp(tx, U(20), sw - pw - U(20))
		local ty = math.Clamp(cy + dy, U(20), sh - ph - U(20))
		local q = exit > 0 and math.Clamp((exit - (delay - 0.45) * 0.45) / 0.42, 0, 1) or 0
		local pull = math.Clamp((q - 0.3) / 0.7, 0, 1) ^ 2
		if pull > 0 then tx, ty = Lerp(pull, tx, hx - pw / 2), Lerp(pull, ty, hy - ph / 2) end
		local sp = ev.springs
		if not sp[key] then sp[key] = { x = hx - pw / 2, y = hy - ph / 2, vx = 0, vy = 0 } end
		local x, y = ui.Spring(sp, key, tx, ty, q > 0 and 5 or 1.6)
		x = math.floor(x + math.cos(rt * 0.9 + delay * 7) * U(2))
		y = math.floor(y + math.sin(rt * 1.2 + delay * 9) * U(3))

		if q >= 1 then return end
		local p = Ease(pt / 0.7) * (1 - math.Clamp(q / 0.45, 0, 1) * 0.92)
		local alpha = 255 * Ease(pt / 0.7) * out * (1 - pull)
		ui.Line(hx, hy, isLeft and x + pw or x, y + ph / 2, Ease(pt / 0.6), alpha, delay)
		return x, y, p, alpha * math.Clamp((p - 0.5) / 0.5, 0, 1), pt, 1 - pull
	end

	local function Body(x, y, p, isLeft, vis)
		-- folding up: flat first, then narrow
		local h = math.max(ph * (exit > 0 and p or 0.3 + 0.7 * p), U(2))
		ui.Box(x, y + (ph - h) / 2, pw, h, 235 * (exit > 0 and vis or p) * out, isLeft)
	end
	local function Head(x, y, s, ta)
		draw.SimpleText(Upper(T(s)), "FracIns_Tag", x + U(16), y + U(12), Color(140, 140, 140, ta), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	local function Big(x, y, s, ta)
		-- long words (translations) drop to the smaller font rather than run out of the plate
		surface.SetFont("FracIns_Name")
		local fits = surface.GetTextSize(s) <= pw - U(32)
		ui.Text(s, fits and "FracIns_Name" or "FracIns_Body", x + U(16), y + (fits and U(30) or U(42)), ta)
	end
	local function Small(x, y, s, ta, pt)
		ui.Text(ui.Reveal((pt - 0.5) / 0.7, s), "FracIns_Small", x + U(16), y + U(80), ta * 0.75, nil, 190)
	end

	-- title: no box, a line runs on under it like the weapon name
	local x, y, p, ta = Plate("title", false, -U(330), 0.45)
	if x then
		local ny = y + ph / 2
		draw.SimpleText(Upper(T("Looking over your hands")), "FracIns_Tag", x + U(14), ny - U(66), Color(160, 160, 160, ta), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		ui.Text(ev.sc and hg.FracScrambleText and hg.FracScrambleText(ev.sc) or ev.title, "FracIns_Name", x + U(14), ny - U(50), ta)
		surface.SetDrawColor(255, 255, 255, 230 * p * out)
		surface.DrawRect(x, ny, pw * p, 1)
		surface.DrawRect(x + pw * p - 1, ny - U(3), 1, U(7))
		surface.SetDrawColor(255, 255, 255, 64 * p * out)
		surface.DrawRect(x, ny + U(4), pw * p * (1 - math.Clamp(t / (LOOK_IN + ev.hold), 0, 1)), 1)
		local left = math.ceil(nextAllowed - now)
		if left > 0 then
			ui.Text(T("Ready again in") .. " " .. left .. "s", "FracIns_Small", x + U(14), ny + U(10), ta * 0.75, nil, 190)
		end
	end

	-- closest player
	local pt, vis
	x, y, p, ta, pt, vis = Plate("closest", true, -U(330), 0.6)
	if x then
		Body(x, y, p, true, vis)
		Head(x, y, "Closest player", ta)
		if ev.target then
			local count = Ease((pt - 0.2) / 1.1)
			Big(x, y, math.Round(ev.dist * count) .. " m", ta)
			Small(x, y, T("where they stood when you looked"), ta, pt)
			-- the needle spins in and settles on them
			local dir = (ev.target - lply:GetPos()):Angle().y
			local rad = math.rad(-math.AngleDifference(dir, lply:EyeAngles().y)) + (1 - Ease((pt - 0.2) / 1.4)) * math.pi * 3
			surface.SetDrawColor(235, 235, 235, ta)
			Arrow(x + pw - U(38), y + U(46), U(17) * (1 + 0.05 * math.sin(rt * 4)), rad)
		else
			Big(x, y, T("No one left"), ta)
		end
	end

	-- kills
	x, y, p, ta, pt, vis = Plate("kills", true, -U(110), 0.75)
	if x then
		Body(x, y, p, true, vis)
		Head(x, y, "Kills this round", ta)
		Big(x, y, tostring(math.Round(ev.kills * Ease((pt - 0.2) / 0.9))), ta)
		-- who, latest first
		if ev.victims[1] then
			surface.SetFont("FracIns_Small")
			local ny = y + U(16)
			for i, name in ipairs(ev.victims) do
				local k = math.Clamp((pt - 0.5 - i * 0.12) / 0.3, 0, 1)
				local label = utf8.len(name) and utf8.len(name) > 18 and utf8.sub(name, 1, 17) .. "..." or name
				draw.SimpleText(label, "FracIns_Small", x + pw - U(16) + U(14) * (1 - k), ny, Color(200, 200, 200, ta * k * (1.1 - i * 0.25)), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
				ny = ny + U(18)
			end
		end
		-- a tally mark for each
		for i = 1, math.min(ev.kills, 20) do
			local k = math.Clamp((pt - 0.4 - i * 0.07) / 0.2, 0, 1)
			surface.SetDrawColor(235, 235, 235, ta * 0.8 * k)
			surface.DrawRect(x + U(16) + (i - 1) * U(9) + math.floor((i - 1) / 5) * U(6), y + U(84), U(2), U(14) * k)
		end
	end

	-- police: counts down live
	x, y, p, ta, pt, vis = Plate("police", false, -U(110), 0.9)
	if x then
		Body(x, y, p, false, vis)
		local remain = ev.policeAt - now
		if ev.police == POLICE_COMING and remain > 0 then
			local pulse = remain < 30 and 0.6 + 0.4 * math.abs(math.sin(rt * 5)) or 1
			Head(x, y, "Police arrive in", ta)
			-- the clock winds up to the real time, then runs
			Big(x, y, Clock(remain * Ease((pt - 0.2) / 1.1)), ta * pulse)
			local f = remain % 1
			surface.SetDrawColor(255, 255, 255, ta * 0.12)
			surface.DrawRect(x + U(16), y + U(90), pw - U(32), U(2))
			surface.SetDrawColor(255, 255, 255, ta * 0.8)
			surface.DrawRect(x + U(16), y + U(90), (pw - U(32)) * f, U(2))
		else
			Head(x, y, "Police", ta)
			Big(x, y, T(ev.police == POLICE_HERE and "Already here"
				or ev.police == POLICE_COMING and "Any moment" or "Not coming"), ta)
		end
	end

	-- everybody else
	x, y, p, ta, pt, vis = Plate("left", false, U(110), 1.05)
	if x then
		Body(x, y, p, false, vis)
		Head(x, y, "Still alive", ta)
		Big(x, y, tostring(math.Round(ev.others * Ease((pt - 0.2) / 0.9))), ta)
		local parts = {}
		if ev.down > 0 then parts[#parts + 1] = ev.down .. " " .. T("unconscious") end
		if ev.armed > 0 then parts[#parts + 1] = ev.armed .. " " .. T("with a gun") end
		Small(x, y, #parts > 0 and table.concat(parts, ", ") or T("none of them armed"), ta, pt)
	end

	-- your own body
	x, y, p, ta, pt, vis = Plate("body", true, U(110), 1.05)
	if x then
		Body(x, y, p, true, vis)
		Head(x, y, "Your body", ta)
		local org = lply.organism or {}
		local blood = math.Clamp((tonumber(org.blood) or 5000) / 5000, 0, 1)
		local bleeding = (tonumber(org.bleed) or 0) > 0.05
		local pulse = math.Round(tonumber(org.pulse) or 70)
		Big(x, y, T(bleeding and "Bleeding" or blood < 0.7 and "Weak" or blood < 0.92 and "Hurt" or "Unhurt"), ta)
		Small(x, y, T("Blood") .. " " .. math.Round(blood * 100) .. "%   " .. T("Pulse") .. " " .. pulse, ta, pt)
		-- a pulse line running at your own rate
		local bx, bw, by = x + pw - U(100), U(84), y + U(48)
		surface.SetDrawColor(235, 235, 235, ta * 0.8)
		local px, py
		for i = 0, 28 do
			local f = i / 28
			local ph2 = (f * 1.6 + rt * math.max(pulse, 10) / 60) % 1
			local v = ph2 < 0.08 and ph2 / 0.08 or ph2 < 0.2 and 1 - (ph2 - 0.08) / 0.12 * 1.5 or ph2 < 0.28 and -0.5 + (ph2 - 0.2) / 0.08 * 0.5 or 0
			if pulse < 3 then v = 0 end
			local nx, ny = bx + bw * f, by - v * U(16)
			if px then surface.DrawLine(px, py, nx, ny) end
			px, py = nx, ny
		end
	end

	-- the points in the palms, over the lines
	local da = 255 * out * math.Clamp((t - 0.35) / 0.4, 0, 1)
	ui.Dot(lx, ly, da, rt * 0.8)
	if rx ~= lx or ry ~= ly then ui.Dot(rx, ry, da, rt * 0.8 + 0.5) end
end)

-- radial option, traitors only
hook.Add("radialOptions", "hg_evaluate", function()
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply.isTraitor or not lply:Alive() then return end
	if lply.organism and lply.organism.otrub then return end
	if not hg or not hg.radialOptions then return end
	local now = CurTime()
	local since = now - (zb and zb.ROUND_START or now)
	local label = "Evaluate"
	if since < UNLOCK_AFTER then
		local r = math.ceil(UNLOCK_AFTER - since)
		label = string.format("Evaluate (in %d:%02d)", math.floor(r / 60), r % 60)
	elseif nextAllowed > now then
		label = "Evaluate (" .. math.ceil(nextAllowed - now) .. "s)"
	end
	hg.radialOptions[#hg.radialOptions + 1] = { Ask, label }
end)

-- a new round clears the client cooldown copy and any open readout
hook.Add("InitPostEntity", "hg_evaluate_reset", function() nextAllowed = 0 end)
net.Receive("hg_evaluate_reset", function() nextAllowed = 0 ev.active = false end)
