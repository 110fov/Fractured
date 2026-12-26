-- Keeping your balance while you stumble (autorun/server/hg_stumble.lua): the body tips to one
-- side, the key of the other side brings it back. It never stands still by itself, so it is little
-- taps against wherever it is going. Pain and a head that spins make it go faster and further.
--   Held near the middle for a moment: the feet come back and they stay up.
--   All the way over for a moment: they go down.
--   Not touched at all: the stumble ends the way it would have ended anyway.
-- hg_stumble_balance 0/1   on the server
hg = hg or {}
hg.Balance = hg.Balance or {}
local BL = hg.Balance

local sin, abs, clamp, exp, min, max = math.sin, math.abs, math.Clamp, math.exp, math.min, math.max
local KEY = 8.5     -- what a key does
local EDGE = 1

-- One step, the same on both sides. b: -1 all the way over to the left .. 1 to the right,
-- v: how fast it goes, key: -1 left, 1 right, d: how hard it is, 0..1
function BL.Step(b, v, key, d, t, seed, dt)
	local stray = (sin(t * 1.9 + seed) + 0.7 * sin(t * 3.1 + seed * 2.3) + 0.5 * sin(t * 4.7 + seed * 0.7)) / 1.5
	v = v + (b * (3.2 + 4.5 * d) + stray * (1.1 + 2.4 * d) + key * KEY - v * 1.5) * dt
	b = b + v * dt
	if abs(b) >= EDGE then
		b = clamp(b, -EDGE, EDGE)
		if v * b > 0 then v = 0 end
	end
	return b, v
end

local function Keys(ply)
	return (ply:KeyDown(IN_MOVERIGHT) and 1 or 0) - (ply:KeyDown(IN_MOVELEFT) and 1 or 0)
end

if SERVER then
	util.AddNetworkString("hg_balance")
	local cvOn = CreateConVar("hg_stumble_balance", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Players can keep their balance with the left and right key while they stumble", 0, 1)

	local function Hard(st)
		local org = st.ply.organism or {}
		return clamp(0.06 + 0.5 * clamp((org.pain or 0) / 70, 0, 1) + 0.42 * clamp((org.disorientation or 0) / 4, 0, 1) + 0.2 * st.daze
			+ 0.15 * (1 - clamp(org.consciousness or 1, 0, 1)) + 0.12 * st.worn - 0.1 * clamp((org.adrenaline or 0) / 1.5, 0, 1), 0, 1)
	end

	-- nothing they do would keep these up
	local function Lost(st) return st.noRecover or st.neck or st.fire or st.kickedLow or st.amputee or st.gone.L or st.gone.R end

	local function Right(ply) return Angle(0, ply:EyeAngles().y, 0):Right() end

	local function Send(st, now, reliable)
		local bal = st.bal
		bal.sent = now
		net.Start("hg_balance", not reliable)
		net.WriteBool(true)
		net.WriteFloat(bal.b)
		net.WriteFloat(bal.v)
		net.WriteFloat(bal.d)
		net.WriteFloat(bal.seed)
		net.WriteFloat(clamp(bal.good / bal.need, 0, 1))
		net.Send(st.ply)
	end

	function BL.Stop(st)
		if not st.bal then return end
		st.bal, st.tip = nil, nil
		if not IsValid(st.ply) then return end
		net.Start("hg_balance")
		net.WriteBool(false)
		net.Send(st.ply)
	end

	-- a blow in the middle of it (dir: which way, much: 0..2)
	function BL.Hit(st, dir, much)
		if IsValid(st.ply) then st.balHit = (st.balHit or 0) + dir:Dot(Right(st.ply)) * (0.7 + 1.1 * much) end
	end

	-- every tick of a stumble. Returns why they go down, if they do
	function BL.Think(st, time, dt)
		local ply = st.ply
		if not cvOn:GetBool() or ply:IsBot() or Lost(st) then BL.Stop(st) return end
		local bal = st.bal
		local right = Right(ply)
		if not bal then
			local d = Hard(st)
			bal = { b = clamp(st.lean:Dot(right) * 0.6, -0.4, 0.4), v = 0, d = d, seed = math.Rand(0, 40), at = time, good = 0, need = 0.8 + 0.9 * d, over = 0 }
			st.bal = bal
			Send(st, time, true)
		end
		if st.balHit then
			bal.v = clamp(bal.v + st.balHit, -3, 3)
			bal.good, st.balHit = bal.good * 0.4, nil
			bal.sent = 0
		end
		bal.d = bal.d + (Hard(st) - bal.d) * (1 - exp(-dt * 3))
		bal.need = 0.8 + 0.9 * bal.d

		local key = Keys(ply)
		if key ~= 0 then bal.press = time end
		bal.b, bal.v = BL.Step(bal.b, bal.v, key, bal.d, time, bal.seed, dt)
		-- the body really goes where the needle goes
		st.tip = right * bal.b
		st.V = st.V + right * (bal.b * 42 * dt)
		if time - (bal.sent or 0) > 0.07 then Send(st, time) end

		-- (nobody at the keys: leave it to luck, as ever)
		if not bal.press then return end
		local far = abs(bal.b)
		if far < 0.45 and time - bal.press < 1.6 then
			bal.good = bal.good + dt * (1.15 - far)
			st.skill = min(st.skill + 0.45 * dt, 1.15)
			st.daze = max(st.daze - 0.15 * dt, 0)
			st.leanV = st.leanV * exp(-dt * 1.5)
			if bal.good >= bal.need and not bal.saved then
				bal.saved, st.willFall = true, false
				st.endTime = min(st.endTime, max(time + 0.3, st.startTime + 0.9))
			end
		elseif far > 0.8 then
			bal.good = max(bal.good - dt * 0.6, 0)
		end
		bal.over = far >= 0.97 and bal.over + dt or max(bal.over - dt * 2, 0)
		if bal.over > 0.4 and time - bal.at > 0.7 then return "lost their balance" end
	end
	return
end

---------------------------------------------------------------------------
-- a needle that tips over, and the two keys
---------------------------------------------------------------------------
local now, alpha = nil, 0
net.Receive("hg_balance", function()
	if not net.ReadBool() then
		if now then now.over = true end
		return
	end
	local b, v, d, seed, good = net.ReadFloat(), net.ReadFloat(), net.ReadFloat(), net.ReadFloat(), net.ReadFloat()
	if not now or now.over or now.seed ~= seed then now = { b = b, v = v, seed = seed, seen = b, good = good, lit = { L = 0, R = 0 } } end
	-- (worked out here in between, so that a key is felt at once: only drawn back to the truth)
	local ping = min(LocalPlayer():Ping() / 1000, 0.15)
	b, v = BL.Step(b, v, Keys(LocalPlayer()), d, CurTime(), seed, ping)
	now.b, now.v = Lerp(0.35, now.b, b), Lerp(0.35, now.v, v)
	now.d, now.good, now.at = d, good, CurTime()
end)

hg.Kit.Fonts("balance", function(mk) mk("FracBalanceKey", 24, 400) end)

local WARM, RED = Color(236, 230, 218), Color(214, 70, 56)
local function Letter(bind, or_) return string.upper(input.LookupBinding(bind) or or_) end

hook.Add("HUDPaint", "hg_balance", function()
	if not now then return end
	local ply = LocalPlayer()
	local ft = FrameTime()
	local live = not now.over and ply:Alive() and IsValid(ply:GetNWEntity("FakeRagdoll")) and CurTime() - now.at < 0.6
	alpha = math.Approach(alpha, live and 1 or 0, ft * (live and 6 or 4))
	if alpha <= 0 and not live then now = nil return end
	local key = live and Keys(ply) or 0
	if live then now.b, now.v = BL.Step(now.b, now.v, key, now.d, CurTime(), now.seed, min(ft, 0.05)) end
	now.seen = Lerp(1 - exp(-ft * 22), now.seen, now.b)

	local K = hg.Kit
	local s = max(ScrH() / 1080, 0.85)
	-- (with a dark edge, or it is lost on a bright floor)
	local function Line(x1, y1, x2, y2, t, cr, cg, cb, ca)
		K.Line(x1, y1, x2, y2, t + 3 * s, 0, 0, 0, ca * 0.55)
		K.Line(x1, y1, x2, y2, t, cr, cg, cb, ca)
	end
	local x, y = ScrW() / 2, ScrH() * 0.74
	local len, wide = 74 * s, math.rad(34)
	local b = now.seen
	local bad = clamp((abs(b) - 0.5) / 0.45, 0, 1)
	local a = alpha * (0.85 + 0.15 * bad)
	local r, g, bl = Lerp(bad, WARM.r, RED.r), Lerp(bad, WARM.g, RED.g), Lerp(bad, WARM.b, RED.b)

	-- the way it can go, thin, and the part in the middle where it should be
	local n = 18
	for pass = 1, 2 do
	local px, py
	for i = 0, n do
		local t = (i / n * 2 - 1) * wide
		local qx, qy = x + sin(t) * (len + 7 * s), y - math.cos(t) * (len + 7 * s)
		if px then
			local mid = abs(i - 0.5 - n / 2) < n * 0.22
			local c = mid and 185 + 70 * now.good or 110
			local thick = max((mid and 2.6 + 1.2 * now.good or 1.6) * s, 1.4)
			-- (each a little into the next one, the dark edge of all of them first)
			local ox, oy = (qx - px) * 0.12, (qy - py) * 0.12
			if pass == 1 then K.Line(px - ox, py - oy, qx + ox, qy + oy, thick + 3 * s, 0, 0, 0, c * a * 0.4)
			else K.Line(px - ox, py - oy, qx + ox, qy + oy, thick, WARM.r, WARM.g, WARM.b, c * a) end
		end
		px, py = qx, qy
	end
	end
	-- the needle; seen double when the head spins
	local function Needle(at, k)
		local t = at * wide
		Line(x, y, x + sin(t) * len, y - math.cos(t) * len, 3.4 * s, r, g, bl, 250 * a * k)
	end
	local double = clamp((now.d - 0.35) / 0.5, 0, 1)
	if double > 0 then Needle(b + sin(CurTime() * 2.7) * 0.16 * double, 0.32 * double) end
	Needle(b, 1)
	K.Disc(x, y, 6 * s, 0, 0, 0, 130 * a)
	K.Disc(x, y, 4.2 * s, r, g, bl, 250 * a)

	-- the key against it lights up
	for i = 1, 2 do
		local side = i == 1 and "L" or "R"
		local dir = i == 1 and -1 or 1
		local need = b * dir < -0.12
		now.lit[side] = math.Approach(now.lit[side], key == dir and 1 or need and 0.55 or 0, ft * 7)
		local lit = now.lit[side]
		draw.SimpleTextOutlined(i == 1 and Letter("+moveleft", "a") or Letter("+moveright", "d"), "FracBalanceKey", x + dir * (len * 0.86 + 12 * s), y - len * 0.42, Color(WARM.r, WARM.g, WARM.b, (120 + 135 * lit) * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(0, 0, 0, (60 + 90 * lit) * alpha))
	end
end)