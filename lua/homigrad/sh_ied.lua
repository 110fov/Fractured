-- The three bombs of the traitor in the hands: the basic one (weapon_traitor_ied.lua), the
-- shitty one, wrapped up in wire first and only for the floor (weapon_traitor_ied_shitty.lua),
-- and the better one, wired up and switched on (weapon_traitor_ied_shrapnel.lua).
-- Putting one down takes its time: Begin starts it, the bomb is there at `place`, the phone is
-- in the hand at the end. Everything of it is seen by others too (NW2 iedAt, iedPos, iedAng).

local IED = {}
hg = hg or {}
hg.IED = IED

local PHONE = "models/saraphines/insurgency explosives/ied/insurgency_ied_phone.mdl"
IED.PHONE = PHONE
IED.WIRE = "models/fractured/ied_shit_wire.mdl"
local V = Vector

-- half: its size along the model's own axes. turn: how the model lies to whoever holds it.
-- down: when it goes to its place, place: when it is there
IED.Kinds = {
	basic = { model = "models/props_junk/cardboard_jox004a.mdl", scale = 0.4, half = V(2.48, 2.26, 1.73), turn = -90, down = 1.15, place = 1.8, len = 2.9 },
	shit = { model = "models/fractured/ied_shit.mdl", scale = 1, half = V(4.2, 5.35, 3.25), turn = 180, down = 3.55, place = 4.3, len = 5.4, wrap = { 0.45, 3.05 } },
	better = { model = "models/fractured/ied_better.mdl", scale = 1, half = V(3.4, 4.7, 2.42), turn = 180, down = 2.05, place = 2.75, len = 3.85 },
}
local TURNS = 6

function IED.Kind(wep) return IED.Kinds[wep.IEDKind or "basic"] or IED.Kinds.basic end

-- how far it is, or nil
function IED.At(wep)
	local at = wep:GetNW2Float("iedAt", 0)
	if at <= 0 then return end
	local t = CurTime() - at
	if t < 0 or t > IED.Kind(wep).len then return end
	return t
end

if SERVER then
	-- where it will stand: { pos, ang, attach } or nil and why not
	local function Spot(owner, K, tr, wall)
		local yaw = Angle(0, owner:EyeAngles().y, 0)
		local n = tr.HitNormal
		local static = tr.HitWorld or IsValid(tr.Entity) and not IsValid(tr.Entity:GetPhysicsObject())
		if tr.Hit and static and math.abs(n.z) < 0.7 and n:LengthSqr() > 0.5 then
			if not wall then return nil, "It won't hold on a wall. On the floor with it." end
			-- its underside against the wall, the top looks at you
			local across = vector_up:Cross(n):GetNormalized()
			local ang = (K.turn == 180 and across:Cross(n) or across):AngleEx(n)
			ang:RotateAroundAxis(n, math.Rand(-8, 8))
			return { pos = tr.HitPos + n * (K.half.z * 1 + 0.15), ang = ang, attach = true }
		end
		-- the floor: where you look, but no further than the arms go
		local feet = owner:GetPos()
		local spot = tr.Hit and n.z >= 0.7 and tr.HitPos or nil
		local fwd = yaw:Forward()
		local out = spot and (spot - feet) or fwd * 25
		local high = spot and spot.z - feet.z or 0
		out.z = 0
		local len = math.Clamp(out:Length(), 21, high > 20 and 34 or 27)
		out = out:LengthSqr() > 1 and out:GetNormalized() or fwd
		if out:Dot(fwd) < 0.3 then out = fwd end
		local from = feet + out * len + vector_up * math.max(high + 12, 34)
		local down = util.TraceLine({ start = from, endpos = from - vector_up * 110, filter = owner, mask = MASK_SOLID })
		if not down.Hit or down.StartSolid then
			down = util.TraceLine({ start = feet + fwd * 18 + vector_up * 30, endpos = feet + fwd * 18 - vector_up * 80, filter = owner, mask = MASK_SOLID })
		end
		if not down.Hit or down.StartSolid then return nil, "There's no room for it here." end
		if down.HitNormal.z < 0.7 then return nil, "It would slide off." end
		n = down.HitNormal
		local f = (Angle(0, yaw.y + K.turn + math.Rand(-7, 7), 0)):Forward()
		f = (f - n * f:Dot(n)):GetNormalized()
		return { pos = down.HitPos + n * (K.half.z + 0.1), ang = f:AngleEx(n) }
	end

	local function Stop(wep)
		timer.Remove("hg_ied_" .. wep:EntIndex())
		wep:SetNW2Float("iedAt", 0)
		wep.iedJob = nil
	end
	IED.Stop = Stop

	-- sounds on the way: { when, sound, level, pitch }
	local STEPS = {
		basic = { { 0.42, "keypad1.mp3", 52, 100 }, { 0.6, "keypad2.mp3", 52, 100 }, { 0.8, "keypad3.mp3", 52, 100 } },
		shit = {},
		better = { { 0.95, "buttons/lever6.wav", 50, 170 }, { 1.5, "buttons/lightswitch2.wav", 55, 120 }, { 1.6, "buttons/blip1.wav", 52, 150 } },
	}
	for i = 0, TURNS - 1 do STEPS.shit[#STEPS.shit + 1] = { 0.55 + i * 0.42, "player/clothes_generic_foley_0" .. (i % 5 + 1) .. ".wav", 52, 128 } end
	STEPS.shit[#STEPS.shit + 1] = { 3.1, "physics/metal/metal_solid_strain" .. 2 .. ".wav", 46, 220 }

	-- The wire that is on it stays on it: how far they got (seconds into it), whole turns only,
	-- and never past the last tug, so that it goes on with the next turn
	local function Keep(wep, t)
		local K = IED.Kind(wep)
		if not K.wrap or t <= K.wrap[1] then return end
		local each = (K.wrap[2] - K.wrap[1]) / TURNS
		local done = math.floor((math.min(t, K.wrap[2]) - K.wrap[1]) / each)
		if done > 0 then wep:SetNW2Float("iedKept", math.max(wep:GetNW2Float("iedKept", 0), K.wrap[1] + done * each)) end
	end

	-- true: it has been taken care of (also when it was refused)
	function IED.Begin(wep, object)
		local owner = wep:GetOwner()
		if not IsValid(owner) or not owner:IsPlayer() then return false end
		if wep.iedJob then return true end
		if hg.GetCurrentCharacter(owner) ~= owner or owner:InVehicle() then return false end
		if (wep.iedNext or 0) > CurTime() then return true end
		wep.iedNext = CurTime() + 0.4
		local K = IED.Kind(wep)
		local tr = hg.eyeTrace(owner)
		local job
		if object then
			local c = object:WorldSpaceCenter()
			local at = tr.Entity == object and tr.HitPos or c
			local look = Angle(0, owner:EyeAngles().y + K.turn, 0)
			job = { pos = LerpVector(0.35, at, c), ang = look, object = object, start = object:GetPos() }
		else
			local why
			job, why = Spot(owner, K, tr, wep.CanWallAttach)
			if not job then owner:Notify(why, 3) return true end
		end
		-- (on from the last turn of the wire)
		local kept = math.max(wep:GetNW2Float("iedKept", 0) - 0.3, 0)
		job.from, job.at, job.step = owner:GetPos(), CurTime() - kept, 1
		wep.iedJob = job
		wep:SetNW2Vector("iedPos", job.pos)
		wep:SetNW2Angle("iedAng", job.ang)
		wep:SetNW2Bool("iedIn", object ~= nil)
		wep:SetNW2Float("iedAt", job.at)
		local steps = STEPS[wep.IEDKind or "basic"] or STEPS.basic
		while steps[job.step] and steps[job.step][1] < kept do job.step = job.step + 1 end
		local name = "hg_ied_" .. wep:EntIndex()
		timer.Create(name, 0.03, 0, function()
			if not IsValid(wep) then timer.Remove(name) return end
			local t = CurTime() - job.at
			if not job.done then
				-- walked off, knocked down, put away: nothing has happened yet
				if not IsValid(owner) or not owner:Alive() or wep:GetOwner() ~= owner or owner:GetActiveWeapon() ~= wep
					or hg.GetCurrentCharacter(owner) ~= owner or owner.organism and owner.organism.otrub
					or owner:GetPos():DistToSqr(job.from) > 26 * 26
					or object and (not IsValid(object) or object:GetPos():DistToSqr(job.start) > 30 * 30) then
					Keep(wep, t)
					Stop(wep)
					return
				end
				while steps[job.step] and t >= steps[job.step][1] do
					local s = steps[job.step]
					owner:EmitSound(s[2], s[3], s[4], 0.8)
					job.step = job.step + 1
				end
				if t >= K.place then
					job.done = true
					wep.iedGo = job
					if object then wep:AttackHuy() else wep:PlantBomb(tr) end
					wep.iedGo = nil
				end
			elseif t > K.len then
				Stop(wep)
			end
		end)
		return true
	end

	-- on the phone (the thumb: see Hands)
	function IED.Press(wep) wep:SetNW2Float("iedPress", CurTime()) end

	-- nobody runs with it in the hands
	hook.Add("SetupMove", "hg_ied", function(ply, mv)
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and wep.iedJob and not wep.iedJob.done then
			mv:SetMaxClientSpeed(math.min(mv:GetMaxClientSpeed(), 40))
		end
	end)
	return
end

---------------------------------------------------------------------------
-- how it looks
---------------------------------------------------------------------------
local E
local clamp, sin, cos, pi = math.Clamp, math.sin, math.cos, math.pi

local function Model(wep, key, path, scale)
	local m = wep[key]
	if IsValid(m) and m:GetModel() ~= path:lower() then m:Remove() m = nil end
	if not IsValid(m) then
		m = ClientsideModel(path)
		if not IsValid(m) then return end
		m:SetNoDraw(true)
		m:SetModelScale(scale or 1)
		wep[key] = m
	end
	return m
end
function IED.Clean(wep)
	for _, k in ipairs({ "iedBox", "iedPhone", "iedWire" }) do if IsValid(wep[k]) then wep[k]:Remove() end end
end

-- once a frame: where the bomb is, and what the hands are at
local function Frame(wep, ply)
	local H = hg.FracHands
	E = H.Ease
	local s = wep.iedFrame
	if s and s.n == FrameNumber() then return s end
	local fr = H.Frame(ply)
	if not fr then return end
	local now = CurTime()
	local dt = clamp(now - (s and s.now or now), 0, 0.1)
	if not s or now - s.now > 0.5 then s = { w = 0, run = 0, step = 0 } wep.iedFrame = s end
	s.n, s.now, s.fr = FrameNumber(), now, fr
	s.w = math.Approach(s.w, 1, dt / 0.35)
	local speed = ply:GetVelocity():Length2D()
	s.run = Lerp(1 - math.exp(-dt * 7), s.run, clamp((speed - 90) / 150, 0, 1))
	s.step = s.step + dt * (3.2 + speed * 0.036)

	local K = IED.Kind(wep)
	local t = IED.At(wep)
	local planted = wep:GetPlanted()
	-- (the news of the bomb being there may be a little late)
	if planted then t = t and math.max(t, K.place) end
	s.t, s.K, s.planted = t, K, planted or t and t >= K.place
	local f, r, u = fr.fwd, fr.right, fr.up
	local breath = sin(now * 1.5 + ply:EntIndex())
	local side = K.turn == 180 and K.half.y or K.half.x
	local deep = K.turn == 180 and K.half.x or K.half.y
	s.side, s.deep, s.high = side, deep, K.half.z
	s.f, s.r, s.u = f, r, u

	-- carried in front of the belly, close to it on the run
	local swing = sin(s.step) * math.min(speed / 120, 1)
	local bob = cos(s.step * 2) * math.min(speed / 120, 1)
	local pos = fr.mid + f * (Lerp(s.run, 9, 6.8) + deep) - u * (Lerp(s.run, 11.2, 9.6) - 0.15 * breath - 0.45 * bob) + r * (0.8 + 0.7 * swing)
	local tilt = Angle(0, K.turn, 0)
	local yaw = f:Angle().y
	local ang = Angle(0, yaw + K.turn, 0)
	ang:RotateAroundAxis(r, 5 + 3 * s.run)
	ang:RotateAroundAxis(f, 2.5 * swing)
	s.turns, s.wrapping = 0, 0
	local kept = K.wrap and wep:GetNW2Float("iedKept", 0) or 0
	if kept > 0 and not t then s.turns = clamp((kept - K.wrap[1]) / (K.wrap[2] - K.wrap[1]), 0, 1) * TURNS end
	if t and not s.planted then
		-- up to see what one is doing, then out and down with it
		local up = E((t - math.max(kept - 0.3, 0)) / 0.35)
		local work = fr.mid + f * (8.6 + deep) - u * (7.6 + (side < 3 and 0 or 0.8)) + r * 0.6 + u * (0.1 * breath)
		local wang = Angle(0, yaw + K.turn, 0)
		wang:RotateAroundAxis(r, -13)
		if K.wrap then
			local k = clamp((t - K.wrap[1]) / (K.wrap[2] - K.wrap[1]), 0, 1)
			-- it starts slowly, and every turn is pulled tight
			k = k + 0.02 * sin(k * TURNS * pi * 2)
			s.turns = clamp(k, 0, 1) * TURNS
			local on = E((t - K.wrap[1]) / 0.2) * (1 - E((t - K.wrap[2]) / 0.2))
			local a = s.turns * pi * 2
			wang:RotateAroundAxis(r, 9 * sin(a - 0.5) * on)
			wang:RotateAroundAxis(u, 4 * cos(a) * on)
			work = work + u * (0.5 * sin(a) * on) + f * (0.5 * cos(a) * on)
			-- the last tug
			local tug = sin(clamp((t - 3.08) / 0.22, 0, 1) * pi)
			work = work - r * (0.5 * tug) + u * (0.4 * tug)
			wang:RotateAroundAxis(f, 5 * tug)
			s.wrapping = on
		else
			-- it gives a little under every touch
			for _, at in ipairs(wep.IEDKind == "better" and { 0.95, 1.5 } or {}) do
				local p = sin(clamp((t - at + 0.05) / 0.2, 0, 1) * pi)
				work = work - u * (0.35 * p)
				wang:RotateAroundAxis(r, -2.5 * p)
			end
		end
		pos, ang = LerpVector(up, pos, work), LerpAngle(up, ang, wang)
		local goal, gang = wep:GetNW2Vector("iedPos"), wep:GetNW2Angle("iedAng")
		local k = clamp((t - K.down) / (K.place - K.down), 0, 1)
		if k > 0 then
			-- out over the spot first, straight down at the end
			local a, b = E(k ^ 0.8), E(k ^ 1.35)
			local mid = LerpVector(a, pos, goal)
			mid.z = Lerp(b, pos.z, goal.z)
			pos, ang = mid, LerpAngle(E(k * 1.2), ang, gang)
		end
		s.k = k
	elseif t then
		pos, ang = wep:GetNW2Vector("iedPos"), wep:GetNW2Angle("iedAng")
	end
	s.pos, s.ang = pos, ang
	-- which of its sides is on the right, whatever the model's own axes are
	local X, Y, Z = ang:Forward(), -ang:Right(), ang:Up()
	s.right = K.turn == 180 and Y or X
	s.away = K.turn == 180 and -X or Y
	s.top = Z
	return s
end

-- where the wire is on the box after some turns
local function WirePoint(s, turns)
	local a = turns * pi * 2
	local c, n = cos(a), sin(a)
	local rr = 1 / (c ^ 4 + n ^ 4) ^ 0.25
	local along = Lerp(turns / TURNS, -0.8, 0.8) * s.side
	return s.pos + s.right * along + s.top * (c * rr * (s.high + 0.1)) + s.away * (n * rr * (s.deep - 0.35)), s.top * c + s.away * n
end

-- the phone in the right hand: up to look at it when it is dialled
local function PhoneHand(s, wep, ply, up, press)
	local fr, H = s.fr, hg.FracHands
	local f, r, u = s.f, s.r, s.u
	local swing = sin(s.step) * s.run
	local at = fr.mid + f * (Lerp(up, 8.5, 12.5) + 2 * swing) + r * Lerp(up, 7.5, 4.2) - u * (Lerp(up, 11.5, 6.8) + 0.3 * press)
	local fingers = (f * Lerp(up, 0.8, 0.5) + u * Lerp(up, 0.25, 0.85) - r * 0.3):GetNormalized()
	local palm = (-r * 0.75 + u * Lerp(up, 0.35, 0.1) - f * Lerp(up, 0.1, 0.65)):GetNormalized()
	return at, H.PalmAngle(fingers, palm)
end

function IED.Hands(wep, ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local s = Frame(wep, ply)
	if not s then return end
	local fr, t, K = s.fr, s.t, s.K
	local f, r, u = s.f, s.r, s.u
	local w = E(s.w)
	local kind = wep.IEDKind or "basic"
	local small = s.side < 3

	-- how much each hand holds the box, how much the phone
	local onL, onR, phone = 1, 1, 0
	local press = wep:GetNW2Float("iedPress", 0)
	press = press > 0 and CurTime() - press or 99
	if s.planted then
		local past = t and t - K.place or 99
		-- pressed down where it stands, then let go
		onL, onR = 1 - E((past - 0.18) / 0.3), 1 - E((past - 0.12) / 0.28)
		phone = E((past - 0.4) / 0.35)
	elseif t then
		if K.wrap then onR = 1 - E((t - 0.05) / 0.3) * (1 - E((t - K.down + 0.25) / 0.3))
		else onR = 1 - E(t / 0.25) * (1 - E((t - K.down + 0.15) / 0.3)) end
	end

	-- the left one
	if onL > 0.01 and hg.CanUseLeftHand(ply) then
		local palm, fingers, normal
		if small then
			-- on the flat of the hand
			palm = s.pos - s.top * (s.high + 0.15) - s.right * 0.9
			fingers, normal = s.away * 0.62 + s.right * 0.78, s.top
		else
			palm = s.pos - s.right * (s.side + 0.1) - s.top * (s.high * 0.35)
			fingers, normal = s.away * 0.86 - s.top * 0.35 + s.right * 0.18, s.right * 0.94 + s.top * 0.3
		end
		if s.planted then
			-- (over it, to push it down)
			local over = E(((t or 99) - K.place) / 0.12)
			palm = LerpVector(over * 0.6, palm, s.pos + s.top * (s.high + 0.3) - s.right * (s.side * 0.5))
		end
		local ang = H.PalmAngle(fingers, normal)
		local pos = H.Reach(fr, "L", H.WristFor(palm, ang), 23.5)
		ply.hgHemAt = FrameNumber()
		H.Pole(ply, "L", H.ElbowFor(fr, "L", pos, ang) - r * 3 - u * 2, 1)
		H.Place(ply, wep, "L", pos, ang, onL * w)
		H.Fingers(ply, "L", small and { -9, -14, -10, w = onL * w } or { -14, -20, -14, w = onL * w, thumb = Angle(0, 10, 0) })
	end

	if not hg.CanUseRightHand(ply) then return end
	-- the right one: on the side of it
	local palm = s.pos + s.right * (s.side + 0.1) - s.top * (s.high * (small and 0 or 0.35))
	local fingers, normal = s.away * 0.86 - s.top * 0.3 - s.right * 0.18, -s.right * 0.94 + s.top * 0.25
	if s.planted then
		local over = E(((t or 99) - K.place) / 0.12)
		palm = LerpVector(over * 0.6, palm, s.pos + s.top * (s.high + 0.3) + s.right * (s.side * 0.5))
	end
	local ang = H.PalmAngle(fingers, normal)
	local curl = { -14, -20, -14, w = w }
	local pos = H.WristFor(palm, ang)

	if t and not s.planted and onR < 0.99 then
		local busy = 1 - onR
		local p2, a2, c2
		if K.wrap then
			local point, out = WirePoint(s, s.turns)
			-- the hand goes round a little ahead of the wire
			local lead = E((t - K.wrap[1] + 0.1) / 0.2)
			local _, out2 = WirePoint(s, s.turns + 0.06)
			local tug = E((t - 3.0) / 0.14)
			local at = point + out2 * Lerp(tug, 2.3, 3.6) + s.right * (0.9 + 1.6 * tug)
			-- it comes from the hip with the roll
			at = LerpVector(lead, fr.mid + r * 9 + f * 4 - u * 19, at)
			local fing = (f * 0.72 - r * 0.42 - out2 * 0.35 - u * 0.12):GetNormalized()
			a2 = H.PalmAngle(fing, (-out2 * 0.62 - r * 0.45 - u * 0.3):GetNormalized())
			p2 = H.WristFor(at, a2)
			c2 = { -34, -44, -30, pinch = 1.3, pinchw = 0.9 }
			s.grip = at
		elseif kind == "better" then
			-- the lead onto the battery, then the switch
			local X, Y, Z = s.ang:Forward(), -s.ang:Right(), s.ang:Up()
			local lead = s.pos + X * -2.1 + Y * -3.9 + Z * 1.5
			local switch = s.pos + X * 0.75 + Y * 0.25 + Z * 2
			local k = E((t - 1.08) / 0.24)
			local tip = LerpVector(k, lead, switch) + Z * (0.9 * sin(k * pi))
			local off = 1 - E((t - 0.62) / 0.3) + 0.5 * E((t - 1) / 0.08) * (1 - k) + (1 - E((t - 1.36) / 0.12)) * k
			tip = tip + Z * (1.4 * clamp(off, 0, 1)) + f * (0.5 * E((t - 1.44) / 0.07) * k)
			local fing = (f * 0.62 - r * 0.42 - u * 0.66):GetNormalized()
			a2 = H.PalmAngle(fing, (-u * 0.62 - r * 0.5 - f * 0.3):GetNormalized())
			-- (the wrist sits a hand's length behind the fingertips)
			p2 = tip - fing * 6.6 + a2:Right() * -1.4
			c2 = { -16, -34, -20, pinch = 1.4, pinchw = 1 - k, each = nil }
		else
			-- the phone: three numbers, then back into the pocket
			local at
			at, a2 = PhoneHand(s, wep, ply, 1, 0)
			p2 = H.WristFor(at, a2)
			c2 = { -22, -40, -34 }
			local away = E((t - 0.88) / 0.24)
			p2 = LerpVector(away, p2, fr.mid + r * 8.5 + f * 1 - u * 21)
			busy = 1
			if t > 0.94 then busy = 1 end
			local thumb = 0
			for _, at2 in ipairs({ 0.42, 0.6, 0.8 }) do thumb = math.max(thumb, sin(clamp((t - at2 + 0.07) / 0.16, 0, 1) * pi)) end
			s.thumb, s.showPhone = thumb, t < 1.08
			onR = E((t - K.down + 0.05) / 0.3)
			busy = 1 - onR
			c2.at, c2.atw = nil, nil
		end
		pos, ang = LerpVector(busy, pos, p2), LerpAngle(busy, ang, a2)
		curl = { Lerp(busy, -14, c2[1]), Lerp(busy, -20, c2[2]), Lerp(busy, -14, c2[3]), w = w, pinch = c2.pinch, pinchw = c2.pinchw and c2.pinchw * busy }
	elseif s.planted then
		s.showPhone = phone > 0.02
		local up = press < 1.2 and E(press / 0.16) * (1 - E((press - 0.75) / 0.4)) or 0
		-- a look at it as it comes out
		if t then up = math.max(up, 0.7 * E((t - K.place - 0.55) / 0.25) * (1 - E((t - K.len + 0.25) / 0.25))) end
		local dial = press < 1 and sin(clamp((press - 0.12) / 0.16, 0, 1) * pi) or 0
		s.thumb = dial
		local at, a2 = PhoneHand(s, wep, ply, up, dial)
		local p2 = H.WristFor(at, a2)
		-- out of the pocket
		local past = t and t - K.place or 99
		p2 = LerpVector(E((past - 0.45) / 0.35), fr.mid + r * 8.5 + f * 1 - u * 21, p2)
		pos, ang = LerpVector(1 - onR, pos, p2), LerpAngle(1 - onR, ang, a2)
		local k = 1 - onR
		curl = { Lerp(k, -14, -22), Lerp(k, -20, -40), Lerp(k, -14, -34), w = w }
	end
	if s.showPhone and s.keys then
		curl.at, curl.atw = s.keys + s.keyn * (0.95 - 0.6 * (s.thumb or 0)), w * 0.9
	end
	pos = H.Reach(fr, "R", pos, 23.5)
	H.Pole(ply, "R", H.ElbowFor(fr, "R", pos, ang) + r * 3 - u * 2, 1)
	H.Place(ply, wep, "R", pos, ang, w)
	H.Fingers(ply, "R", curl)
end

-- down on the haunches with it: lean, twist, how far down
function IED.Body(wep)
	local ply = wep:GetOwner()
	local t = IED.At(wep)
	if not t or not IsValid(ply) then return end
	E = hg.FracHands.Ease
	local K = IED.Kind(wep)
	local goal = wep:GetNW2Vector("iedPos")
	local low = clamp((ply:GetPos().z + (ply:Crouching() and 26 or 42) - goal.z) / 38, 0, 1)
	local go = E((t - K.down + 0.12) / (K.place - K.down))
	local back = 1 - E((t - K.place - 0.28) / (K.len - K.place - 0.3))
	local on = go * back
	local look = E(t / 0.35) * (1 - go)
	local lean, twist, drop = 9 * look + (10 + 42 * low) * on, 0, (ply:Crouching() and 9 or 24) * low * on + 1.5 * look
	if K.wrap then
		local s = wep.iedFrame
		local a = (s and s.turns or 0) * pi * 2
		local w = s and s.wrapping or 0
		lean, twist, drop = lean + 1.4 * sin(a) * w, twist + 3.5 * cos(a) * w, drop + 0.4 * sin(a) * w
		twist = twist + 5 * sin(clamp((t - 3.05) / 0.25, 0, 1) * pi)
	end
	-- the hip the phone comes from
	twist = twist - 6 * sin(clamp((t - K.place - 0.35) / 0.6, 0, 1) * pi)
	return lean, twist, drop
end

local BEAM = Material("cable/cable2")
local RED, BLACK = Color(170, 34, 28), Color(40, 40, 42)
local GLOW = Material("sprites/light_glow02_add")

local function Put(m, pos, ang)
	m:SetRenderOrigin(pos)
	m:SetRenderAngles(ang)
	m:SetPos(pos)
	m:SetAngles(ang)
	m:SetupBones()
	m:DrawModel()
end

-- the phone's own model stands far off its own middle
-- (its back in the palm, its top along the fingers and to the side of the thumb)
local PHONE_ANG = V(0, 1, 0):AngleEx(V(0.8, 0, -0.6))
local PHONE_AT = V(4.3, -1.05, 0) - LocalToWorld(V(-1.36, 0, -15.04), angle_zero, vector_origin, PHONE_ANG)

function IED.Draw(wep)
	local owner = wep:GetOwner()
	local K = IED.Kind(wep)
	if not IsValid(owner) or not owner:IsPlayer() then
		-- lying about
		if wep:GetPlanted() then
			local p = Model(wep, "iedPhone", PHONE)
			if p then p:SetSkin(1) Put(p, LocalToWorld(-V(0, 0, 0), angle_zero, wep:GetPos(), wep:GetAngles())) end
			return
		end
		local m = Model(wep, "iedBox", K.model, K.scale)
		if m then Put(m, wep:GetPos(), wep:GetAngles()) end
		return
	end
	local body = hg.GetCurrentCharacter(owner)
	if not IsValid(body) then return end
	local s = body == owner and wep.iedFrame or nil
	local b = body:LookupBone("ValveBiped.Bip01_R_Hand")
	local hm = b and body:GetBoneMatrix(b)
	if not hm then return end
	local planted = s and s.planted or not s and wep:GetPlanted()

	if not planted then
		local m = Model(wep, "iedBox", K.model, K.scale)
		if not m then return end
		if not s then
			Put(m, LocalToWorld(V(4 + K.half.x * 0.5, -3, 0), angle_zero, hm:GetTranslation(), hm:GetAngles()))
			return
		end
		if s.w < 0.25 then return end
		-- into something: it is gone in there
		if wep:GetNW2Bool("iedIn") and s.t and s.k and s.k > 0.97 then return end
		Put(m, s.pos, s.ang)
		if s.turns > 0.01 then
			local wire = Model(wep, "iedWire", IED.WIRE)
			local point = WirePoint(s, s.turns)
			if wire then
				-- only as much of it as is on there
				local n = -s.right
				local old = render.EnableClipping(true)
				render.PushCustomClipPlane(n, n:Dot(s.pos + s.right * (Lerp(s.turns / TURNS, -1.02, 1.05) * s.side)))
				Put(wire, s.pos, s.ang)
				render.PopCustomClipPlane()
				render.EnableClipping(old)
			end
			if s.grip and s.wrapping > 0.05 then
				local ha = hm:GetAngles()
				local grip = hm:GetTranslation() + ha:Forward() * 4 + ha:Right() * 1.4
				render.SetMaterial(BEAM)
				for i = 0, 1 do
					local off = s.right * (i * 0.32)
					render.DrawBeam(point + off, grip + off * 0.4, 0.42, 0, 1, i == 0 and RED or BLACK)
					-- the rest of it hangs out of the fist
					local low = grip - vector_up * 2.6 - s.r * (0.6 - i * 1.4)
					render.DrawBeam(grip + off * 0.4, low, 0.42, 0, 1, i == 0 and RED or BLACK)
					render.DrawBeam(low, grip - vector_up * 0.4 + s.r * (0.9 + i * 0.5), 0.42, 0, 1, i == 0 and RED or BLACK)
				end
			end
		end
		-- the lamp on the board is on
		if wep.IEDKind == "better" and s.t and s.t > 1.52 and (s.t < 1.75 or s.t % 0.3 < 0.15) then
			render.SetMaterial(GLOW)
			render.DrawSprite(LocalToWorld(V(0.75, -0.75, 1.95), angle_zero, s.pos, s.ang), 3.4, 3.4, Color(255, 50, 30, 210))
		end
	end

	if planted and (not s or s.showPhone) or s and s.showPhone then
		local p = Model(wep, "iedPhone", PHONE)
		if p then
			p:SetSkin(1)
			local pos, ang = LocalToWorld(PHONE_AT, PHONE_ANG, hm:GetTranslation(), hm:GetAngles())
			Put(p, pos, ang)
			if s then s.keys, s.keyn = IED.Keys(pos, ang) end
		end
	end
end

-- where its keys are, and which way they look
IED.KEYS = V(-1.79, 0.1, -15.7)
function IED.Keys(pos, ang)
	return (LocalToWorld(IED.KEYS, angle_zero, pos, ang)), -ang:Forward()
end