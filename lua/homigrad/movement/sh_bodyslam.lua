-- Body slam. Middle mouse button on somebody who is stumbling: they are picked up by the hips, both
-- hammer a movement key against each other (which one changes every few presses, and a wrong one
-- costs: a macro on one key, or on all of them, loses), and then either
--   the one who lifts wins: up, a lunge, and forwards onto the floor with them, back first
--   the one who is held wins: knees up, both feet into the chest, and both of them go down
--
-- The one who lifts is an ordinary player, bent by keyed poses (BS.Lifts) through hg.BodyDip
-- (cl_item_hands.lua), hands through cl_tpik.lua. The one who is held is a ragdoll the whole time,
-- steered by the physics (fake/sv_body_drive.lua): it hangs on the chest of those same poses
-- (BS.Hangs), so whatever the one does takes the other along.
--
-- hg_bodyslam 0/1                     on or off
-- hg_bodyslam_test [win|lose|off]     (admin) makes whoever you look at stumble, no waiting; win or
--                                     lose: how it always ends
-- How much a brawler gets out of every press: hg.Brawler.slam (sv_brawler_traitor.lua)

hg = hg or {}
hg.BodySlam = hg.BodySlam or {}
local BS = hg.BodySlam
local IsValid, CurTime = IsValid, CurTime
local clamp, max, min, abs, sin, cos, pi = math.Clamp, math.max, math.min, math.abs, math.sin, math.cos, math.pi
local WUP = Vector(0, 0, 1)

local GRAB, HOLD, SLAM, KICK, DOWN = 1, 2, 3, 4, 5
BS.GRAB, BS.HOLD, BS.SLAM, BS.KICK, BS.DOWN = GRAB, HOLD, SLAM, KICK, DOWN
local GRAB_LEN = 0.74            -- seconds: in low, the shoulder into the belly, and up out of the legs
BS.LOCK = 0.3                    -- seconds in which nothing counts after a wrong key (the same as Cfg.lock)
local HOLD_LEN = 6.5             -- the struggle: whoever is ahead by then has it
local RAISE, FALL = 0.44, 0.36   -- dip and heave, driven down
local KICK_AT, KICK_LEN = 0.54, 0.6 -- the knees come up between them, both feet push, and nobody holds anybody
local DOWN_LEN = 1.25            -- on one knee over them, then up

local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function Beatdown() return hg.InBeatdown and hg.InBeatdown() or false end -- (Overdrive as well: sv_impact_frames.lua)

---------------------------------------------------------------------------
-- the poses (both sides: the held body hangs on the chest of the one who lifts, so the server has
-- to know where that chest is)
---------------------------------------------------------------------------
-- { time, value, time, value, ... }: runs through every key without stopping there, and never past one
local function Slope(a, b) return a * b > 0 and 2 * a * b / (a + b) or 0 end
local function Key(k, t)
	if not k then return 0 end
	local n = #k
	if t <= k[1] then return k[2] end
	if t >= k[n - 1] then return k[n] end
	local i = 1
	while t > k[i + 2] do i = i + 2 end
	local h, y0, y1 = k[i + 2] - k[i], k[i + 1], k[i + 3]
	local d = (y1 - y0) / h
	local m0 = i > 1 and Slope((y0 - k[i - 1]) / (k[i] - k[i - 2]), d) or 0
	local m1 = k[i + 4] and Slope(d, (k[i + 5] - y1) / (k[i + 4] - k[i + 2])) or 0
	local s = (t - k[i]) / h
	local s2, s3 = s * s, s * s * s
	return y0 * (2 * s3 - 3 * s2 + 1) + m0 * h * (s3 - 2 * s2 + s) + y1 * (3 * s2 - 2 * s3) + m1 * h * (s3 - s2)
end
BS.Key = Key

-- The one who lifts. lean: the back, tilt: the hips with it, drop: the knees, shift: hips forwards,
-- twist / roll / across, nod / look: the head, lf ls rf rs: where the feet belong (forwards, out), heel
local LIFT = { "lean", "tilt", "drop", "shift", "twist", "roll", "across", "nod", "look", "lf", "ls", "rf", "rs", "heel" }
BS.Lifts = {
	[GRAB] = {
		lean = { 0, 0, 0.12, 22, 0.24, 36, 0.34, 24, 0.50, -10, 0.62, -9, 0.74, -3 },
		tilt = { 0, 0, 0.12, 22, 0.24, 32, 0.34, 22, 0.50, -6, 0.74, -1 },
		drop = { 0, 0, 0.12, 9, 0.26, 16, 0.36, 12, 0.50, 0.5, 0.62, 1, 0.74, 3.5 },
		shift = { 0, 0, 0.14, 5, 0.26, 6, 0.50, 1, 0.74, 2 },
		twist = { 0, 0, 0.14, 16, 0.26, 10, 0.46, -8, 0.74, 0 },
		roll = { 0, 0, 0.16, -12, 0.34, -10, 0.74, -6 },
		across = { 0, 0, 0.20, -3, 0.50, -1, 0.74, 0 },
		nod = { 0, 0, 0.12, -20, 0.26, -26, 0.42, 4, 0.56, -10, 0.74, -4 },
		look = { 0, 0, 0.20, 16, 0.74, 14 },
		lf = { 0, 4, 0.10, 14, 0.34, 12, 0.50, 6 }, ls = { 0, 7, 0.3, 9 }, rf = { 0, -4, 0.20, -10, 0.50, -6 }, rs = { 0, 7, 0.3, 9 },
		heel = { 0, 0 },
	},
	[SLAM] = {
		lean = { 0, 0, 0.14, 16, 0.34, -18, 0.44, -16, 0.54, 6, 0.66, 28, 0.80, 40, 0.90, 46 },
		tilt = { 0, 0, 0.14, 12, 0.34, -8, 0.44, -4, 0.54, 18, 0.66, 42, 0.80, 54, 0.90, 60 },
		drop = { 0, 3, 0.14, 11, 0.34, -1.5, 0.44, 0, 0.56, 5, 0.68, 13, 0.80, 21, 0.90, 26 },
		shift = { 0, 2, 0.14, -2, 0.36, 5, 0.50, 8, 0.80, 9 },
		twist = { 0, 0, 0.14, 10, 0.36, -8, 0.60, 4, 0.80, 0 },
		roll = { 0, -6, 0.30, -2, 0.50, 0, 0.80, 4 },
		across = { 0, 0 },
		nod = { 0, 0, 0.14, 10, 0.34, -16, 0.50, -12, 0.66, -18, 0.80, -30 },
		look = { 0, 14, 0.34, 6, 0.50, 0, 0.80, 16 },
		lf = { 0, 6, 0.30, 6, 0.42, 16 }, ls = { 0, 9 }, rf = { 0, -6, 0.30, -4, 0.50, -12, 0.80, -18 }, rs = { 0, 9 },
		heel = { 0, 0, 0.22, 0, 0.36, 24, 0.46, 12, 0.54, 0 },
	},
	[KICK] = {
		lean = { 0, 0, 0.16, 12, 0.42, -6, 0.54, -13, 0.64, -17 },
		tilt = { 0, 0, 0.16, 6, 0.42, -4, 0.54, -8 },
		drop = { 0, 4, 0.16, 9, 0.42, 5, 0.54, 6 },
		shift = { 0, 0, 0.42, -2, 0.54, -7 },
		twist = { 0, 0, 0.20, -10, 0.40, 8, 0.54, 0 },
		roll = { 0, -6, 0.30, 6, 0.54, 0 },
		across = { 0, 0 },
		nod = { 0, -4, 0.20, -8, 0.42, -24, 0.54, -10 },
		look = { 0, 12, 0.30, -6, 0.54, 0 },
		lf = { 0, 6, 0.54, 9 }, ls = { 0, 9 }, rf = { 0, -6, 0.40, -12 }, rs = { 0, 9 },
		heel = { 0, 0 },
	},
	[DOWN] = {
		lean = { 0, 44, 0.08, 48, 0.24, 38, 0.42, 44, 0.62, 38, 0.90, 16, 1.10, 4, 1.25, 3 },
		tilt = { 0, 58, 0.08, 62, 0.24, 52, 0.44, 52, 0.66, 40, 0.92, 14, 1.10, 2, 1.25, 0 },
		drop = { 0, 23, 0.08, 24.5, 0.24, 21, 0.44, 21, 0.66, 16, 0.92, 6, 1.10, 1, 1.25, 1.5 },
		shift = { 0, 9, 0.30, 6, 0.66, 2, 1.10, 0 },
		twist = { 0, 0, 0.30, -6, 0.66, 10, 0.95, -5, 1.25, 0 },
		roll = { 0, 4, 0.30, -4, 0.70, 6, 1.00, -3, 1.25, 0 },
		across = { 0, 0 },
		nod = { 0, -30, 0.10, -10, 0.30, -26, 0.50, -12, 0.80, 6, 1.10, 0 },
		look = { 0, 16, 0.30, 0 },
		lf = { 0, 15, 0.60, 12, 0.90, 4 }, ls = { 0, 9, 0.9, 8 }, rf = { 0, -18, 0.62, -14, 0.84, -4 }, rs = { 0, 9, 0.9, 8 },
		heel = { 0, 0 },
	},
}
-- The one who is held, on the chest of the other. lean, hang: trunk and hips forwards (over the
-- shoulder), up: along the other one's back, out: away from the chest, side: to the right shoulder
local HANG = { "lean", "hang", "rock", "side", "up", "out", "chin" }
BS.Hangs = {
	[GRAB] = {
		lean = { 0, 4, 0.16, 0, 0.26, 36, 0.36, 52, 0.56, 16, 0.74, 28 },
		hang = { 0, 0, 0.20, 0, 0.30, 16, 0.50, 30, 0.74, 10 },
		rock = { 0, 0, 0.30, 7, 0.55, -5, 0.74, 0 },
		side = { 0, 5, 0.74, 6 },
		up = { 0, 12, 0.36, 12, 0.56, 22, 0.74, 18 },
		out = { 0, 13, 0.30, 11, 0.74, 12 },
		chin = { 0, -6, 0.18, -10, 0.28, 26, 0.50, -22, 0.74, -4 },
	},
	[SLAM] = {
		lean = { 0, 30, 0.14, 46, 0.36, 10, 0.46, 2, 0.56, -26, 0.68, -64, 0.80, -94, 0.90, -100 },
		hang = { 0, 10, 0.14, 26, 0.36, 12, 0.46, 6, 0.56, -20, 0.68, -56, 0.80, -88, 0.90, -92 },
		rock = { 0, 0, 0.2, 6, 0.5, -4, 0.8, 0 },
		side = { 0, 6, 0.46, 5, 0.70, 0 },
		up = { 0, 16, 0.14, 13, 0.36, 22, 0.46, 23, 0.60, 20, 0.80, 14 },
		out = { 0, 12, 0.36, 11, 0.50, 11, 0.80, 13 },
		chin = { 0, 0, 0.36, -14, 0.56, 10, 0.70, 38, 0.80, 24 },
	},
	[KICK] = {
		lean = { 0, 0, 0.16, 10, 0.42, -36, 0.56, -54, 0.64, -58 },
		hang = { 0, 0, 0.16, -10, 0.42, -46, 0.56, -40, 0.64, -36 },
		rock = { 0, 0, 0.2, -6, 0.42, 0 },
		side = { 0, 4, 0.42, 0 },
		up = { 0, 17, 0.16, 14, 0.42, 16, 0.56, 8 },
		out = { 0, 12, 0.20, 13, 0.42, 19, 0.54, 37, 0.62, 42 },
		chin = { 0, 0, 0.2, 14, 0.42, 26, 0.56, -10 },
	},
}

local function Noise(t, s)
	return sin(t * 2.3 + s) * 0.6 + sin(t * 3.7 + s * 2) * 0.4, sin(t * 1.9 + s * 3) * 0.6 + sin(t * 4.3 + s) * 0.4, sin(t * 2.9 + s * 1.7) * 0.6 + sin(t * 1.3 + s * 2.3) * 0.4
end

-- what one press does to the two of them: a heave of the one, a buck of the other
local function Heave(o) o.hj = min((o.hj or 0) + 0.55, 1.1) end
local function Buck(o)
	o.vj, o.act = min((o.vj or 0) + 0.6, 1.2), min((o.act or 0) + 0.35, 1)
	o.kside = -(o.kside or 1)
end

-- how the one who lifts stands right now. o.show: the same, as late as the bodies are seen (client)
local function Lift(o, now)
	local c = o.c
	if c and o.poseAt == now then return c end
	local dt = clamp(now - (o.poseAt or now), 0, 0.1)
	o.poseAt = now
	local s = o.show or o
	local stage, t = s.stage, now - s.at
	if not c then
		c = { lf = 4, ls = 7, rf = -4, rs = 7 }
		for _, k in ipairs(LIFT) do c[k] = c[k] or 0 end
		o.c = c
	end
	if o.posed ~= stage then
		-- (from wherever the last part of it had got to)
		o.posed, o.cfrom = stage, table.Copy(c)
	end
	o.hj, o.vj, o.act = math.Approach(o.hj or 0, 0, dt * 4), math.Approach(o.vj or 0, 0, dt * 4), math.Approach(o.act or 0, 0, dt * 0.9)
	local soft = 1 - math.exp(-dt * 20)
	o.hs, o.vs = Lerp(soft, o.hs or 0, o.hj), Lerp(soft, o.vs or 0, o.vj)
	local from = o.cfrom
	if stage == HOLD then
		o.ps = Lerp(1 - math.exp(-dt * 9), o.ps or 0.5, o.p or 0.5)
		local p, h, v = o.ps, o.hs, o.vs
		local a, b, d = Noise(t, o.seed)
		local w, k = Smooth(t / 0.5), Smooth(t / 0.25)
		local side = o.kside or 1
		local function To(key, x) c[key] = Lerp(k, from[key], x) end
		-- winning: straight under them, hips in, chest out. Losing: bent over, the knees going
		To("lean", Lerp(p, 12, -13) + 4 * a * w + 10 * v - 8 * h)
		To("tilt", Lerp(p, 10, -5) + 3 * b * w + 6 * v - 4 * h)
		To("drop", max(Lerp(p, 9.5, 2.5) + 2 * abs(b) * w + 5 * v - 4 * h, 0))
		To("shift", Lerp(p, -3, 3.5) + 1.5 * d * w + 2 * h - 2 * v)
		To("twist", 9 * d * w + 9 * v * side)
		To("roll", -6 + 6 * a * w - 5 * v * side)
		To("across", 2.6 * d * w - 1.5 * v * side)
		To("nod", Lerp(p, 6, -10) + 5 * b * w - 8 * h + 6 * v)
		To("look", 14 + 8 * a * w)
		To("lf", Lerp(p, 9, 5)) To("ls", 9.5) To("rf", Lerp(p, -9, -5)) To("rs", 9.5) To("heel", 0)
		return c
	end
	local set, k = BS.Lifts[stage], stage == GRAB and 1 or Smooth(t / 0.13)
	if not set then return c end
	for i = 1, #LIFT do
		local key = LIFT[i]
		c[key] = Lerp(k, from[key], Key(set[key], t))
	end
	return c
end

-- where that puts the hips of the one who lifts, along the back and out of the chest
-- (as hg.BodyDip bends them: cl_item_hands.lua)
local function Chest(c, hp, n)
	local th = math.rad(c.tilt + c.lean * 0.8)
	local s, k = sin(th), cos(th)
	local right = n:Cross(WUP)
	return hp + n * (c.shift - c.lean * 0.11) + right * c.across + WUP * (38 - c.drop), n * s + WUP * k, n * k - WUP * s, right
end

---------------------------------------------------------------------------
-- the one who lifts: the feet (both sides)
---------------------------------------------------------------------------
local KEYS = bit.bor(IN_JUMP, IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_SPEED, IN_WALK, IN_DUCK, IN_USE, IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT)
local HELD = bit.bor(IN_JUMP, IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_USE, IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT)

local ledge = { mask = MASK_PLAYERSOLID }
local function Safe(ply, dir)
	local at = ply:GetPos() + dir * 26
	ledge.start, ledge.endpos, ledge.filter = at + WUP * 20, at - WUP * 34, ply
	return util.TraceLine(ledge).Hit
end

-- where the one who lifts goes, units a second
local function Walk(o, ply)
	local t = CurTime() - o.at
	if o.stage == GRAB then
		-- in under them
		return t < 0.22 and o.n * clamp((o.reach or 0) / 0.2, 0, 210) or nil
	elseif o.stage == HOLD then
		-- all that weight that will not keep still: a step here, a step there
		local yaw = Angle(0, ply:EyeAngles().y, 0)
		local a, b = Noise(t * 0.9, o.seed)
		return (yaw:Right() * (a * 44) + yaw:Forward() * (b * 34)) * Smooth(t / 0.5)
	elseif o.stage == SLAM then
		if t < 0.34 then return o.n * -16 end
		return o.n * 125
	elseif o.stage == KICK then
		return o.n * -46 * Smooth(t / 0.4)
	elseif o.stage == DOWN then
		if t < 0.08 then return o.n * 40 end
		return t > 0.74 and t < 1.15 and o.n * -34 or nil
	end
end

hook.Add("StartCommand", "hg_bodyslam", function(ply, cmd)
	if ply.hgSlamBy then cmd:ClearMovement() cmd:RemoveKey(HELD) return end
	local o = ply.hgSlam
	if not o then ply.hgSlamWalk = nil return end
	cmd:ClearMovement()
	cmd:RemoveKey(KEYS)
	if SERVER and ply:IsBot() and o.n then cmd:SetViewAngles(o.n:Angle()) end
	local go = Walk(o, ply)
	if go and (go:LengthSqr() < 1 or not Safe(ply, go:GetNormalized())) then go = nil end
	if go then
		local yaw = Angle(0, cmd:GetViewAngles().y, 0)
		cmd:SetForwardMove(go:Dot(yaw:Forward()))
		cmd:SetSideMove(go:Dot(yaw:Right()))
	end
	ply.hgSlamWalk = go and go:Length2D() or nil
end)

-- (the walking code makes full steps out of whatever it is given)
hook.Add("Move", "hg_bodyslam", function(ply, mv)
	local v = ply.hgSlam and ply.hgSlamWalk
	if not v then return end
	local f, s = mv:GetForwardSpeed(), mv:GetSideSpeed()
	local l = math.sqrt(f * f + s * s)
	if l < 1 then return end
	mv:SetMaxClientSpeed(v)
	mv:SetMaxSpeed(v)
	mv:SetForwardSpeed(f / l * v)
	mv:SetSideSpeed(s / l * v)
end)

-- (standing still under all of it: the steps are made here, Foot)
hook.Add("CalcMainActivity", "hg_bodyslam", function(ply)
	if ply.hgSlam then return ACT_MP_STAND_IDLE, -1 end
end)

---------------------------------------------------------------------------
if SERVER then
	util.AddNetworkString("hg_bodyslam")      -- s->c: who has whom, and how far they are
	util.AddNetworkString("hg_bodyslam_bar")  -- s->c: how it stands, only for the two of them
	util.AddNetworkString("hg_bodyslam_p")    -- s->c: the same for everybody else, now and then
	util.AddNetworkString("hg_bodyslam_mash") -- c->s: once for every press, and which key it was
	util.AddNetworkString("hg_bodyslam_key")  -- s->c: the key that counts now, and the one after it
	local cvOn = CreateConVar("hg_bodyslam", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Stumbling players can be picked up and slammed (middle mouse button)", 0, 1)
	local rand, random = math.Rand, math.random

	-- tune here
	BS.Cfg = BS.Cfg or {
		press = 0.05,            -- what one press moves the bar (it starts in the middle: 0.5)
		wrong = 1.2,             -- what a wrong key gives the other one, in presses
		lock = BS.LOCK,
		least = 2, most = 4,     -- right presses until it is another key
		need = 40,               -- stamina it takes to pick somebody up
		lift = 14, hold = 4,     -- stamina: picking up, and every second of holding
		tap = 0.8,               -- stamina of one press
		won = 18, lost = 0.65,   -- stamina: after a slam, and the share of all of it that a failed one costs
		thrown = 25,             -- stamina of the one who was slammed
		wait = 14, waitLost = 26, waitOther = 6, -- seconds until the next one
		rest = 5,                -- nobody is picked up again sooner than this
		damage = 22,
		ribs = 0.85, low = 0.38, high = 0.16, -- chances: ribs, lower spine (legs gone), upper spine (all below the chest gone)
	}
	-- Beatdown and Overdrive: quicker, cheaper, and a better start
	BS.CfgBeat = BS.CfgBeat or { need = 20, lift = 6, hold = 3, won = 0, wait = 6, waitLost = 14, waitOther = 3, head = 0.06, gain = 1.15, damage = 26 }
	local function Cfg(key) return Beatdown() and BS.CfgBeat[key] or BS.Cfg[key] end

	local going = BS.going or {}
	BS.going = going -- [the one who lifts] = o

	local tr = { mask = MASK_SOLID }
	local function Line(from, to)
		tr.start, tr.endpos, tr.filter = from, to, hg.BodyDrive.Ground
		return util.TraceLine(tr)
	end

	local function Stam(ply) local s = ply.organism and ply.organism.stamina return s and s[1] and s or nil end
	local function Tire(ply, n)
		local s = Stam(ply)
		if s then s[1] = max(s[1] - n / (ply.organism.superfighter and 4 or 1), 0) end
	end

	local function Arms(ply)
		local org, n = ply.organism, 0
		for _, arm in ipairs({ "rarm", "larm" }) do
			if not org[arm .. "amputated"] and (org[arm] or 0) < 1 and not org[arm .. "dislocation"] then n = n + 1 end
		end
		return n
	end

	local function Awake(ply)
		local org = ply.organism
		return org and ply:Alive() and not org.otrub and org.canmove ~= false and (org.consciousness or 1) > 0.35 and not org.seizureActive and not ply:InVehicle()
	end

	local function CanLift(ply)
		if not Awake(ply) or IsValid(ply.FakeRagdoll) or not ply:OnGround() or ply:GetMoveType() ~= MOVETYPE_WALK or ply:WaterLevel() > 1 then return false end
		if ply.hgSlam or ply.hgSlamBy or ply.hgHelp or ply.hgCraft or ply.hgDress or ply.ZC_Neck or ply:IsVaulting() then return false end
		if (ply.hgSlamNext or 0) > CurTime() or (ply.organism.stun or 0) > CurTime() then return false end
		if ply.GetNetVar and ply:GetNetVar("handcuffed", false) then return false end
		if IsValid(ply:GetNWEntity("hg_pull_on")) or ply.bdCharge or ply.bdAct or ply.bdRaise then return false end
		-- (whoever drags somebody along has their hands full)
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and wep.GetCarrying and IsValid(wep:GetCarrying()) then return false end
		local s = Stam(ply)
		if s and s[1] < Cfg("need") then return false end
		return Arms(ply) > 0
	end

	-- stumbling as a ragdoll (hg_stumble.lua), or knocked back a step on their feet (sv_melee_combat.lua)
	local function Stumbles(ply)
		if IsValid(ply.FakeRagdoll) then return hg.IsStumbling and hg.IsStumbling(ply) or false end
		return CurTime() - (ply.hgStumbledAt or -9) < 0.9
	end

	local function CanTake(h, v)
		if v == h or not v:Alive() or v.hgSlam or v.hgSlamBy or v.hgHelp or v.ZC_Neck or v:InVehicle() then return false end
		if (v.hgSlamRest or 0) > CurTime() or not Stumbles(v) then return false end
		local rag = v.FakeRagdoll
		if IsValid(rag) and (rag.hgChoke or rag.hgHelped or rag:IsPlayerHolding() or IsValid(rag.AnimModule)) then return false end
		if Beatdown() and ((v.bdTeam or 0) == 0 or v.bdTeam == h.bdTeam or (v.bdSafe or 0) > CurTime() or v.bdIron or v.bdCharge or v.bdAct) then return false end
		return true
	end

	local function Hips(v)
		local rag = v.FakeRagdoll
		if not IsValid(rag) then return v:GetPos() + WUP * 38 end
		local b = rag:LookupBone("ValveBiped.Bip01_Pelvis")
		return b and rag:GetBonePosition(b) or rag:GetPos()
	end

	-- is this one in front of them, near enough and not on the floor yet
	local function Near(h, v, more)
		local hp, at = h:GetPos(), Hips(v)
		local d = at - hp
		if d.z < 12 or d.z > 62 or d:Length2DSqr() > (66 + more) ^ 2 then return false end
		local flat = Vector(d.x, d.y, 0)
		if flat:LengthSqr() > 16 * 16 and Angle(0, h:EyeAngles().y, 0):Forward():Dot(flat:GetNormalized()) < 0.55 then return false end
		return not Line(hp + WUP * 44, at + WUP * 6).Hit
	end

	-- how much room there is over their head
	local function Top(h)
		local from = h:GetPos() + WUP * 44
		local up = Line(from, from + WUP * 62)
		return 44 + 62 * up.Fraction
	end

	local function Find(h, more)
		local best, far
		local hp = h:GetPos()
		for _, v in player.Iterator() do
			if v ~= h and v:Alive() then
				local p = IsValid(v.FakeRagdoll) and v.FakeRagdoll:GetPos() or v:GetPos()
				local d = p:DistToSqr(hp)
				if d < 130 * 130 and (not far or d < far) and CanTake(h, v) and Near(h, v, more) then best, far = v, d end
			end
		end
		return best
	end

	timer.Create("hg_bodyslam", 0.1, 0, function()
		if not hg.BodyDrive then return end
		local on = cvOn:GetBool()
		-- (nearly always nobody stumbles, and then there is nothing to look for)
		local any = false
		if on then for _, v in player.Iterator() do if v:Alive() and Stumbles(v) then any = true break end end end
		for _, h in player.Iterator() do
			local who = any and CanLift(h) and Find(h, 0) or NULL
			if IsValid(who) and Top(h) < 76 then who = NULL end
			if h:GetNWEntity("hgSlamWho") ~= who then h:SetNWEntity("hgSlamWho", who) end
		end
	end)

	local function Tell(o, stage)
		net.Start("hg_bodyslam")
		net.WriteEntity(o.helper)
		net.WriteUInt(stage, 3)
		if stage == GRAB then net.WriteEntity(o.victim) net.WriteUInt(clamp(math.Round(o.reach), 0, 127), 7) end
		if stage > 0 then net.WriteNormal(o.n) end
		net.Broadcast()
	end
	local function Go(o, stage) o.stage, o.at = stage, CurTime() Tell(o, stage) end

	local function Bar(o)
		o.told = CurTime() + 0.06
		if CurTime() > (o.toldAll or 0) and IsValid(o.helper) then
			o.toldAll = CurTime() + 0.12
			net.Start("hg_bodyslam_p", true)
			net.WriteEntity(o.helper)
			net.WriteFloat(o.p)
			net.SendPVS(o.helper:GetPos())
		end
		local to = {}
		if IsValid(o.helper) and not o.helper:IsBot() then to[1] = o.helper end
		if IsValid(o.victim) and not o.victim:IsBot() then to[#to + 1] = o.victim end
		if not to[1] then return end
		net.Start("hg_bodyslam_bar")
		net.WriteFloat(o.p)
		net.Send(to)
	end

	-- Which key it is. Everybody has their own: { key 1..4, left = presses until the next one }
	local function Want(not_)
		local key = random(3)
		return { key = key >= (not_ or 9) and key + 1 or key, left = random(BS.Cfg.least, BS.Cfg.most) }
	end
	local function TellKey(ply, lost)
		local w = ply.hgSlamWant
		if not w or ply:IsBot() then return end
		net.Start("hg_bodyslam_key")
		net.WriteBool(lost or false) -- (they count differently: this is how it is)
		net.WriteUInt(w.at, 8)
		net.WriteUInt(w.now.key - 1, 2) net.WriteUInt(w.now.left, 4)
		net.WriteUInt(w.next.key - 1, 2) net.WriteUInt(w.next.left, 4)
		net.Send(ply)
	end
	local function Keys(ply)
		local now = Want()
		ply.hgSlamWant = { at = 0, now = now, next = Want(now.key), tokens = 3, seen = CurTime(), lock = 0 }
		TellKey(ply)
	end

	local function Foley(ent, level) ent:EmitSound("player/clothes_generic_foley_0" .. random(1, 5) .. ".wav", level or 64, random(88, 104)) end
	local function Thud(ent, level, vol) ent:EmitSound("physics/body/body_medium_impact_soft" .. random(1, 7) .. ".wav", level or 64, random(88, 104), vol or 0.7) end

	-- the two of them never push each other off, whatever group either is in (somebody who has only just
	-- spawned is in one of their own, and used to crush whoever they picked up)
	local function Apart(rag, h)
		if not IsValid(rag) then return end
		local was = rag.hgSlamFor
		rag.hgSlamFor = h
		if h then rag:SetCustomCollisionCheck(true) end
		rag:CollisionRulesChanged()
		if IsValid(h or was) then (h or was):CollisionRulesChanged() end
	end
	hook.Add("ShouldCollide", "hg_bodyslam", function(a, b)
		if a.hgSlamFor == b and b ~= nil or b.hgSlamFor == a and a ~= nil then return false end
	end)

	-- the held one is a body of their own again
	local function Free(o)
		if o.free then return end
		o.free = true
		local v, rag = o.victim, o.rag
		if IsValid(rag) then rag.hgHelped = nil end
		if IsValid(v) then
			v.hgSlamBy = nil
			v.hgSlamRest = CurTime() + Cfg("rest")
		end
	end

	local function Wait(h, key) h.hgSlamNext = max(h.hgSlamNext or 0, CurTime() + Cfg(key)) end

	function BS.Stop(o, why)
		if o.ended then return end
		o.ended = true
		BS.last = why
		local h = o.helper
		going[h] = nil
		Tell(o, 0)
		Free(o)
		local rag = o.rag
		timer.Simple(0.6, function() if IsValid(rag) and rag.hgSlamFor == h and not rag.hgHelped then Apart(rag, nil) end end)
		if not IsValid(h) then return end
		h.hgSlam, h.hgSlamWalk = nil, nil
		if not o.over then Wait(h, "waitOther") end
		if h:Alive() and not IsValid(h.FakeRagdoll) then
			if IsValid(o.gun) and o.gun:GetOwner() == h then h:SelectWeapon(o.gun:GetClass()) end
			-- (up again, and a step or two until the legs are under them)
			if why == "slammed" and hg.MeleeCombat and hg.MeleeCombat.StumbleBack then hg.MeleeCombat.StumbleBack(h, h:GetPos() + o.n * 40, 0.75) end
		end
	end

	function BS.Start(h, v)
		if not cvOn:GetBool() or not hg.BodyDrive or not CanLift(h) or not CanTake(h, v) or not Near(h, v, 16) then return false end
		local top = Top(h)
		if top < 76 then return false end
		if not IsValid(v.FakeRagdoll) then
			v.hgVoluntaryFakeAt = CurTime() -- held, not another stumble
			hg.Fake(v, nil, nil, true)
		end
		local rag = v.FakeRagdoll
		if not IsValid(rag) then return false end
		local lost = hg.GetStumbleState and hg.GetStumbleState(v)
		lost = lost and lost.fall and true or false
		if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "picked up") end
		for _, key in ipairs({ "ConsLH", "ConsRH" }) do
			if IsValid(rag[key]) then rag[key]:Remove() end
			rag[key] = nil
		end

		local flat = Hips(v) - h:GetPos()
		flat.z = 0
		local n = flat:LengthSqr() > 100 and flat:GetNormalized() or Angle(0, h:EyeAngles().y, 0):Forward()
		local o = { helper = h, victim = v, rag = rag, n = n, born = CurTime(), top = top, arms = Arms(h), seed = h:EntIndex() % 7, reach = max(flat:Length() - 19, 0),
			p = 0.5 + (Beatdown() and BS.CfgBeat.head or 0) + (lost and 0.04 or 0) + (hg.IsBrawler and hg.IsBrawler(h) and 0.04 or 0) - (hg.IsBrawler and hg.IsBrawler(v) and 0.04 or 0) }
		h.hgSlam, v.hgSlamBy = o, o
		rag.hgHelped = true -- (nothing else steers it: sh_help_up.lua, sv_ledge_grab.lua)
		Apart(rag, h)
		going[h] = o
		h:SetNWEntity("hgSlamWho", NULL)
		local gun = h:GetActiveWeapon()
		if IsValid(gun) and gun:GetClass() ~= "weapon_hands_sh" and h:HasWeapon("weapon_hands_sh") then
			o.gun = gun
			h:SelectWeapon("weapon_hands_sh")
		end
		Tire(h, Cfg("lift"))
		Go(o, GRAB)
		Keys(h) Keys(v)
		Bar(o)
		Foley(h) Thud(rag)
		return true
	end

	-----------------------------------------------------------------------
	-- the struggle
	-----------------------------------------------------------------------
	local function Gain(ply, o, lifts)
		local org = ply.organism
		local g = BS.Cfg.press * (1 + 0.16 * (CurTime() - o.at)) -- (every press counts for more the longer it goes on)
		local s = Stam(ply)
		if s then g = g * clamp(s[1] / max((s.max or 180) * 0.6, 1), 0.4, 1) end
		if org then g = g * (1 - 0.35 * clamp((org.pain or 0) / 80, 0, 1)) end
		if lifts and o.arms < 2 then g = g * 0.65 end
		if lifts and Beatdown() then g = g * BS.CfgBeat.gain end
		if ply.bdFury then g = g * 1.6 end
		return g * (hg.BrawlerMul and hg.BrawlerMul(ply, "slam") or 1)
	end

	-- at: how many they had right when they pressed it, key: which one. Neither: the right one (bots)
	function BS.Press(ply, at, key)
		local o, w = ply.hgSlam or ply.hgSlamBy, ply.hgSlamWant
		local now = CurTime()
		if not o or not w or o.stage ~= HOLD or now - o.at < 0.2 or not Awake(ply) then return end
		-- (nobody hammers keys faster than this; a few at once is only the connection)
		w.tokens, w.seen = min(w.tokens + (now - w.seen) * 12, 3), now
		if w.tokens < 1 or w.lock > now then return end
		w.tokens = w.tokens - 1
		-- (pressed for a key that is over already, or the two of them do not count the same)
		if at and at ~= w.at then TellKey(ply, true) return end
		local lifts = o.helper == ply
		if key and key ~= w.now.key then
			-- (whoever still walked when it began: no harm)
			if now - o.at < 0.7 then return end
			w.lock = now + BS.Cfg.lock - 0.05
			o.p = clamp(o.p - Gain(ply, o, lifts) * BS.Cfg.wrong * (lifts and 1 or -1), 0, 1)
			Tire(ply, BS.Cfg.tap)
			if lifts then Buck(o) else Heave(o) end
			Bar(o)
			return
		end
		w.at = (w.at + 1) % 256
		w.now.left = w.now.left - 1
		if w.now.left <= 0 then
			w.now, w.next = w.next, Want(w.next.key)
			TellKey(ply)
		end
		o.p = clamp(o.p + Gain(ply, o, lifts) * (lifts and 1 or -1), 0, 1)
		Tire(ply, BS.Cfg.tap)
		if lifts then Heave(o) else Buck(o) end
		Bar(o)
	end
	net.Receive("hg_bodyslam_mash", function(_, ply) BS.Press(ply, net.ReadUInt(8), net.ReadUInt(2) + 1) end)

	-- which way they go down: forwards if there is room, or the nearest way round there is some
	local function Way(o)
		local h = o.helper
		local yaw, hp = h:EyeAngles().y, h:GetPos()
		local best, room
		for _, off in ipairs({ 0, 30, -30, 60, -60, 95, -95, 135, -135, 180 }) do
			local n = Angle(0, yaw + off, 0):Forward()
			local free = min(Line(hp + WUP * 40, hp + WUP * 40 + n * 84).Fraction, Line(hp + WUP * 14, hp + WUP * 14 + n * 84).Fraction) * 84
			if free > 78 and Line(hp + n * 44 + WUP * 20, hp + n * 44 - WUP * 60).Hit then return n, 44 end
			if not room or free > room then best, room = n, free end
		end
		return best, clamp(room - 40, 16, 44)
	end

	-----------------------------------------------------------------------
	-- how it ends
	-----------------------------------------------------------------------
	local function Hurt(o, ent, by, dmg, at, force)
		local info = DamageInfo()
		info:SetAttacker(by)
		info:SetInflictor(by)
		info:SetDamage(dmg)
		info:SetDamageType(DMG_CLUB)
		info:SetDamageForce(force)
		info:SetDamagePosition(at)
		ent:TakeDamageInfo(info)
	end

	-- (no impact frames in any of this, from the head on the floor neither: sv_impact_frames.lua skips
	-- whoever has just had some)
	local function Quiet(ply) ply.hgFramesNext, ply.hgFramesK = CurTime() + 1.8, 1 end

	-- every part of a body gets a speed of its own: Speed(kind, side)
	local function Throw(rag, Speed)
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local p = rag:GetPhysicsObjectNum(i)
			if IsValid(p) then
				local name = rag:GetBoneName(rag:TranslatePhysBoneToBone(i)) or ""
				local kind = (name:find("Calf") or name:find("Foot")) and "shin" or name:find("Thigh") and "thigh" or name:find("Head") and "head"
					or (name:find("Arm") or name:find("arm") or name:find("Hand")) and "arm" or "trunk"
				p:Wake()
				p:SetVelocity(Speed(kind, name:find("_R_") and 1 or name:find("_L_") and -1 or 0, p:GetVelocity()))
			end
		end
	end

	-- back first onto the floor
	local function Impact(o)
		local h, v, rag, n, now = o.helper, o.victim, o.rag, o.n, CurTime()
		o.over = true
		Free(o)
		Wait(h, "wait")
		Tire(h, Cfg("won"))
		Tire(v, BS.Cfg.thrown)
		v.hgNoStumble = now + 2.5 -- (hg_stumble.lua)
		v.hgBetrayedBy, v.hgBetrayedAt = h, now -- whoever dies of it was killed by this one (sh_help_betray.lua)
		Quiet(v) Quiet(h)
		-- the back stops, everything that hangs on it goes on: the head snaps back, the arms slap down
		-- on both sides, the legs fly up and fall apart
		local out = n:Cross(WUP) -- (their left: they lie with the feet towards the other one)
		Throw(rag, function(kind, side, was)
			if kind == "trunk" then return n * 55 - WUP * 150 end
			if kind == "head" then return n * 60 - WUP * 230 end
			if kind == "arm" then return n * 40 - out * (side * 95) - WUP * 120 end
			if kind == "thigh" then return n * 30 - out * (side * 35) + WUP * 70 end
			return n * 45 - out * (side * 60) + WUP * 150
		end)
		rag:SetPhysicsAttacker(h, 6)
		local at = Hips(v)
		rag:EmitSound("physics/body/body_medium_break" .. random(2, 4) .. ".wav", 78, random(82, 92))
		rag:EmitSound("physics/body/body_medium_impact_hard" .. random(1, 6) .. ".wav", 80, random(78, 88))
		local fx = EffectData()
		fx:SetOrigin(at - WUP * 6)
		fx:SetEntity(rag)
		fx:SetScale(28)
		util.Effect("ThumperDust", fx, true, true)
		util.ScreenShake(at, 9, 24, 0.6, 420)
		h:ViewPunch(Angle(10, rand(-2, 2), rand(-3, 3)))

		Hurt(o, v, h, Cfg("damage"), at + n * 12, n * 20 - WUP * 60)
		local org = v.organism
		if not org or not v:Alive() then return end

		-- what gives in the back
		local list = hg.organism and hg.organism.input_list
		if list then
			local C, much = BS.Cfg, hg.BrawlerMul and hg.BrawlerMul(h, "blunt") or 1
			local info = DamageInfo()
			info:SetAttacker(h)
			info:SetInflictor(h)
			info:SetDamageType(DMG_CLUB)
			info:SetDamage(20)
			info:SetDamagePosition(at)
			info:SetDamageForce(WUP * -40)
			local function Give(key, dmg) if list[key] then list[key](org, 1, dmg, info) end end
			if random() < C.ribs then Give("chest", rand(1.6, 3.8)) end
			local r = v.bdFury and 1 or random() / much -- (nothing breaks the back of a fury)
			if r < C.high then Give("spine2", 2.4)
			elseif r < C.high + C.low then Give("spine1", 2.4)
			else Give(random(2) == 1 and "spine1" or "spine2", rand(0.35, 0.8)) end
			if random() < 0.3 then Give("pelvis", rand(0.5, 1.6)) end
		end
		if hg.BeatdownSlam then hg.BeatdownSlam(h, v, (org.spine1 or 0) >= 1 or (org.spine2 or 0) >= 1) end
		-- the wind is out of them
		org.painadd = (org.painadd or 0) + rand(18, 28)
		org.disorientation = (org.disorientation or 0) + 1.2
		if org.o2 and org.o2[1] then org.o2[1] = max(org.o2[1] - 6, min(org.o2[1], 6)) end
		if hg.LightStunPlayer then hg.LightStunPlayer(v, 3) end
	end

	-- both feet into the chest of the one who had them
	local function Kicked(o)
		local h, v, n, now = o.helper, o.victim, o.n, CurTime()
		o.over, o.kicked = true, true
		o.hp = h:GetPos()
		Wait(h, "waitLost")
		local s = Stam(h)
		if s then Tire(h, (s.max or 180) * BS.Cfg.lost) end -- all of that for nothing
		h.hgSlam, h.hgSlamWalk = nil, nil
		h:EmitSound("physics/body/body_medium_impact_hard" .. random(1, 6) .. ".wav", 78, random(86, 96))
		Quiet(h) Quiet(v)
		Hurt(o, h, v, 9, h:GetPos() + WUP * 48 + n * 6, n * -50)
		if not h:Alive() then return end
		h.hgNoStumble = now + 1.5
		if not IsValid(h.FakeRagdoll) then hg.Fake(h, nil, nil, true) end
		if h.organism then h.organism.painadd = (h.organism.painadd or 0) + 10 end
		timer.Simple(0, function()
			local rag = IsValid(h) and h.FakeRagdoll
			if not IsValid(rag) then return end
			-- (hit in the chest: that goes first, the arms are left behind, the feet are swept off the floor)
			Throw(rag, function(kind)
				if kind == "trunk" then return n * -310 + WUP * 85 end
				if kind == "head" then return n * -250 + WUP * 80 end
				if kind == "arm" then return n * -170 + WUP * 150 end
				if kind == "thigh" then return n * -210 + WUP * 135 end
				return n * -90 + WUP * 170
			end)
			if hg.LightStunPlayer then hg.LightStunPlayer(h, 1.6) end
		end)
	end

	-- and nobody holds them up any more: they drop where they are, on their back, a body like any other
	local function Drop(o)
		local v, rag, n = o.victim, o.rag, o.n
		v.hgNoStumble = CurTime() + 2
		v.hgVoluntaryFakeAt = CurTime()
		Quiet(v)
		Free(o)
		Throw(rag, function(kind, side, was)
			if kind == "trunk" then return n * 115 - WUP * 25 end
			if kind == "head" then return n * 130 - WUP * 5 end
			if kind == "arm" then return n * 75 + WUP * 25 end
			-- (the legs come down again at once: nothing is left for them to stand against)
			if kind == "thigh" then return n * 120 - WUP * 70 end
			return n * 95 - WUP * 190
		end)
	end

	-----------------------------------------------------------------------
	-- the body that is held
	-----------------------------------------------------------------------
	local EASY = { gain = 15, top = 480, spin = 1000, push = 15000 }
	local HARD = { gain = 24, top = 1000, spin = 1700, push = 34000 }

	-- how it hangs on them right now
	local function Hang(o, t, dt)
		local v = o.v
		if not v then
			v = {} for i = 1, #HANG do v[HANG[i]] = 0 end
			o.v, o.speed = v, {}
		end
		if o.hung ~= o.stage then o.hung, o.vfrom, o.speed = o.stage, table.Copy(v), {} end
		if o.stage ~= HOLD then
			local set, k = BS.Hangs[o.stage], o.stage == GRAB and 1 or Smooth(t / 0.13)
			for i = 1, #HANG do
				local key = HANG[i]
				v[key] = Lerp(k, o.vfrom[key], Key(set[key], t))
			end
			return v
		end
		local p, h, b, w = o.ps or 0.5, o.hs, o.vs, Smooth(t / 0.4)
		local n1, n2, n3 = Noise(t * 1.25, o.seed + 1)
		local side = o.kside or 1
		-- losing: folded over the shoulder. Winning: upright, leaning out of the arms, hips pushed away
		local goal = o.goal or {}
		o.goal = goal
		goal.lean = Lerp(p, -22, 58) + 9 * n1 * w - 34 * b + 5 * h
		goal.hang = Lerp(p, -10, 22) + 8 * n2 * w + 18 * b
		goal.rock = 9 * n3 * w + 13 * b * side
		goal.side = Lerp(p, 8.5, 7)
		goal.up = Lerp(p, 15, 21) + 3.5 * h - 1.5 * b
		goal.out = Lerp(p, 16, 11.5) + 2.5 * b
		goal.chin = Lerp(p, 6, -26) + 14 * n2 * w - 22 * b
		-- a weight on a spring: it goes past the middle and comes back
		local W, Z = 13, 0.5
		for i = 1, #HANG do
			local key = HANG[i]
			local s = o.speed[key] or 0
			s = s + ((goal[key] - v[key]) * W * W - 2 * Z * W * s) * dt
			o.speed[key], v[key] = s, v[key] + s * dt
		end
		return v
	end

	-- returns why it is over, or nothing
	local function Step(o, now, dt)
		local BD, h, v, rag = hg.BodyDrive, o.helper, o.victim, o.rag
		if not IsValid(h) then return "gone" end
		local t = now - o.at
		if not o.kicked then
			if not h:Alive() or IsValid(h.FakeRagdoll) or not Awake(h) then return "gone" end
			if h:OnGround() then o.air = nil else
				o.air = o.air or now
				-- (once they are on their way down there is no stopping it, whatever is under the feet)
				if now - o.air > 0.7 and o.stage <= HOLD then return "no ground" end
			end
		end
		-- (a body that moves this fast is solid, and would throw the one who has it in their arms across
		-- the map: organism/tier_1/sv_organism.lua)
		if IsValid(rag) then
			rag.hgSoft = now + 0.5
			if rag:GetCollisionGroup() ~= COLLISION_GROUP_WEAPON then rag:SetCollisionGroup(COLLISION_GROUP_WEAPON) end
		end
		if o.stage == DOWN then return t >= DOWN_LEN and "slammed" or nil end
		if not IsValid(v) or not v:Alive() or not IsValid(rag) or v.FakeRagdoll ~= rag then return "gone" end
		o.body = o.body or BD.Build(rag)
		local body = o.body
		if not body or not BD.Alive(body) then return "gone" end
		BD.Limp(body, now)
		-- (their weight against the one who holds them never knocks that one down)
		v.hgLastHitBy, v.hgLastHitAt = h, now
		if o.stage == SLAM then h.hg_no_fake_until = max(h.hg_no_fake_until or 0, now + 0.35) end

		local hp = o.kicked and o.hp or h:GetPos()
		-- it turns with whoever holds it
		if o.stage <= HOLD then
			local to = Angle(0, h:EyeAngles().y, 0):Forward()
			if h:IsBot() then to = o.n end
			o.n = LerpVector(1 - math.exp(-dt * 14), o.n, to)
			o.n.z = 0
			o.n:Normalize()
		end
		local n = o.n
		if o.stage == SLAM and o.turn and t < 0.34 then
			-- (somewhere with more room: round on the way up)
			n = BD.Turn(o.n, WUP, -o.turn * (1 - Smooth(t / 0.34)))
		end
		local P = body.parts
		if not o.from then
			o.from = P.pelvis.phys:GetPos()
			local _, front = BD.PelvisFrame(body)
			front.z = 0
			o.off = front:LengthSqr() > 0.05 and math.AngleDifference(front:Angle().y, (-n):Angle().y) or 0
		end

		local c = Lift(o, now)
		local g = Hang(o, t, dt)
		local hold, back, chest, out = Chest(c, hp, n) -- (out: to the right of the one who lifts)

		-- they come round to face the one who lifts them
		local face = -n
		local turn = o.stage == GRAB and o.off * (1 - Smooth(t / 0.36)) or 0
		if turn ~= 0 then face = BD.Turn(face, WUP, turn) end
		local left = WUP:Cross(face)
		local right = -left
		local up, pup = BD.Turn(WUP, left, g.lean), BD.Turn(WUP, left, g.hang)
		up = BD.Turn(up, left:Cross(up), g.rock)
		pup = BD.Turn(pup, left:Cross(pup), g.rock * 0.5)
		local front, belly = left:Cross(up), left:Cross(pup)
		local ang, k = {}, {}
		ang.spine, ang.pelvis = BD.SpineAng(up, front), BD.PelvisAng(pup, belly)

		-- the hips: on that chest, whatever it does
		local root = hold + back * g.up + chest * g.out + out * g.side
		root.z = min(root.z, hp.z + min(62, o.top - 30))
		local steer, fall = EASY, 0
		if o.stage == GRAB then
			-- standing there until the shoulder arrives, driven back by it, then taken along
			root = LerpVector(Smooth((t - 0.2) / 0.26), o.from + n * (6 * Smooth((t - 0.13) / 0.1)), root)
			steer = t > 0.16 and HARD or EASY
		elseif o.stage == SLAM then
			steer = HARD
			fall = clamp((t - RAISE) / FALL, 0, 1)
			local low = (BD.Floor(root.x, root.y, hp.z, 24, 70) or hp.z) + 7.5
			root.z = max(Lerp(fall * fall * fall, root.z, low), low)
		elseif o.stage == KICK then steer = HARD end
		BD.Place(body, root, ang)
		local pos = body.pos
		k.pelvis, k.spine, k.head = 0.88, 0.82, 0.4
		local hup = BD.Turn(up, left, g.chin)
		ang.head = BD.HeadAng(hup, left:Cross(hup))

		-- arms and legs keep a beat of their own, faster the harder they fight
		local act = o.act or 0
		o.beat = (o.beat or o.seed) + dt * (5.5 + 8 * act)
		local wild = (o.stage == HOLD and Smooth(t / 0.3) or 0) * (0.45 + 0.55 * act)
		local p = o.ps or 0.5
		for i, side in ipairs({ "R", "L" }) do
			local s = side == "R" and 1 or -1
			local b = o.beat + i * pi
			local sh, hip = pos["up" .. side], pos["th" .. side]
			if sh then
				-- losing: fists on the back of the one who carries them. Winning: both hands against the
				-- shoulders, pushing themselves out
				local blow = max(sin(b), 0) * wild
				local pound = hold + back * (15 + 13 * blow) - chest * (8 + 5 * blow) + right * (s * 6)
				local push = hold + back * (22 + 2 * sin(b) * wild) + chest * (3 + 3 * act) + right * (s * 7.5)
				local want = LerpVector(Smooth((p - 0.35) / 0.4), push, pound)
				local firm, wide = 0.55, 0.4
				if o.stage == GRAB then
					-- thrown forwards over the one who runs into them
					local loose = sh + front * 13 + right * (s * 9) - up * (8 - 12 * Smooth((t - 0.16) / 0.12))
					want, firm = LerpVector(Smooth((t - 0.42) / 0.3), loose, want), 0.4
				elseif o.stage == SLAM then
					-- grabbing at the air up there, then dragged along behind
					local air = sh + right * (s * (13 + 4 * sin(b * 1.3))) + up * (11 - 5 * fall) + front * (4 + 9 * sin(fall * pi))
					want, firm = LerpVector(Smooth((t - 0.16) / 0.2), want, air), 0.42
				elseif o.stage == KICK then
					local off = Smooth((t - 0.43) / 0.1)
					want = LerpVector(off, hold + back * 21 + chest * 5 + right * (s * 8), sh + right * (s * 13) + up * 9 + front * 5)
					firm = 0.7
				end
				BD.Arm(body, ang, side, sh, want, right * s - up * wide, nil)
				k["up" .. side], k["fo" .. side], k["ha" .. side] = firm, firm, 0.25
			end
			if hip then
				-- legs hang from the hips, half the way they point and half the way everything falls
				local fallen = (pup + WUP)
				fallen = fallen:LengthSqr() > 0.1 and fallen:GetNormalized() or pup
				local swing, tuck = sin(b), max(cos(b), 0)
				local ankle = hip - fallen * (body.leg * (0.9 - 0.26 * tuck * wild - 0.12 * (1 - p))) + belly * (body.leg * (0.34 * swing * wild + 0.14 * (1 - p) - 0.04)) + right * (s * (4.5 + 3 * wild))
				local toe, firm, open = nil, 0.55, 0.25
				if o.stage == GRAB then
					-- on the floor until they are off it
					local z = BD.Floor(hip.x, hip.y, hip.z, 0, 80) or hp.z
					local stand = Vector(o.from.x, o.from.y, z + body.ankle) + right * (s * 5) + n * (i == 1 and -4 or 5)
					local off = Smooth((t - 0.27) / 0.22)
					-- (and then they swing after the rest)
					local late = hip - WUP * (body.leg * 0.86) + n * (12 * sin(clamp((t - 0.3) / 0.4, 0, 1) * pi)) + right * (s * 6)
					ankle = LerpVector(off, stand, LerpVector(Smooth((t - 0.5) / 0.24), late, ankle))
				elseif o.stage == SLAM then
					-- up there they trail, on the way down the thighs come round the waist of the other one
					local trail = hip - fallen * (body.leg * 0.74) - belly * (body.leg * (0.18 + 0.1 * s * sin(b))) + right * (s * 7)
					local round = hold + back * 3 - chest * 4 + right * (s * 15)
					ankle = LerpVector(Smooth((t - 0.42) / 0.2), LerpVector(Smooth(t / 0.2), ankle, trail), round)
					open, firm = 0.25 + 0.6 * Smooth((t - 0.42) / 0.2), 0.62
				elseif o.stage == KICK then
					local on = hold + back * 14 + chest * 6.5 + right * (s * 4.5)
					ankle = LerpVector(Smooth((t - 0.06 - 0.05 * (i - 1)) / 0.3), ankle, on)
					toe = t > 0.2 and (back * 0.94 + chest * 0.25):GetNormalized() or nil
					firm, open = 0.95, 0.4 * (1 - Smooth((t - 0.42) / 0.1))
				end
				BD.Leg(body, ang, side, hip, ankle, (belly + right * (s * open)):GetNormalized(), left, toe)
				k["th" .. side], k["ca" .. side], k["ft" .. side] = firm, firm, toe and 0.6 or 0.3
			end
		end
		BD.Follow(body, root, ang, k, dt, steer)

		-------------------------------------------------------------------
		if o.stage == GRAB then
			if t > 0.2 and not o.b1 then o.b1 = true Thud(rag, 70) Foley(h) end
			if t > 0.4 and not o.b2 then o.b2 = true Foley(rag) end
			if t >= GRAB_LEN then
				-- (something in the way: they never got hold of them)
				if P.pelvis.phys:GetPos():Distance(root) > 32 then return "slipped" end
				o.b2 = nil
				Go(o, HOLD)
			end
		elseif o.stage == HOLD then
			Tire(h, Cfg("hold") * dt)
			for _, ply in ipairs({ h, v }) do
				if ply:IsBot() and (ply.hgSlamBot or 0) < now then ply.hgSlamBot = now + rand(0.12, 0.3) BS.Press(ply) end
			end
			-- torn out of the arms by something that is in the way
			o.away = P.pelvis.phys:GetPos():Distance(root) > 32 and (o.away or 0) + dt or 0
			if o.away > 0.35 then return "slipped" end
			if not Awake(v) then o.p = 1 end
			if BS.force and t > 1.4 then o.p = BS.force == "win" and 1 or 0 end
			if now > (o.told or 0) then Bar(o) end
			if o.p >= 1 or o.p > 0 and t >= HOLD_LEN and o.p >= 0.5 then
				local was = o.n
				o.n = Way(o)
				o.turn = math.AngleDifference(o.n:Angle().y, was:Angle().y)
				Go(o, SLAM)
			elseif o.p <= 0 or t >= HOLD_LEN then
				Go(o, KICK)
				Foley(v, 66)
			end
		elseif o.stage == SLAM then
			if t > RAISE and not o.b2 then o.b2 = true h:EmitSound("weapons/slam/throw.wav", 68, 78) Foley(rag, 68) end
			-- down, or something was there before the floor was
			if t >= RAISE + FALL or t > RAISE + 0.2 and P.spine.phys:GetPos().z - hp.z < 8 then
				Impact(o)
				Go(o, DOWN)
			end
		elseif o.stage == KICK then
			if t >= KICK_AT and not o.kicked then Kicked(o) end
			if t >= KICK_LEN then
				Drop(o)
				return "kicked"
			end
		end
	end

	hook.Add("Think", "hg_bodyslam", function()
		if next(going) == nil then return end
		local now, dt = CurTime(), min(FrameTime(), 0.05)
		if dt <= 0 then return end
		for _, o in pairs(going) do
			local ok, why = pcall(Step, o, now, dt)
			if not ok and now > (BS.said or 0) then BS.said = now + 20 ErrorNoHalt("[hg_bodyslam] " .. tostring(why) .. "\n") end
			if not ok or why then BS.Stop(o, ok and why or "error") end
		end
	end)

	hook.Add("PlayerButtonDown", "hg_bodyslam", function(ply, button)
		if button ~= MOUSE_MIDDLE or ply.hgSlam or ply.hgSlamBy or not cvOn:GetBool() or not hg.BodyDrive or not CanLift(ply) then return end
		-- (the one they were offered, or whoever is there by now)
		local who = ply:GetNWEntity("hgSlamWho")
		if not (IsValid(who) and CanTake(ply, who) and Near(ply, who, 16)) then who = Find(ply, 10) end
		if IsValid(who) then BS.Start(ply, who) end
	end)
	hook.Add("PlayerUse", "hg_bodyslam", function(ply) if ply.hgSlam or ply.hgSlamBy then return false end end)
	hook.Add("Should Fake Up", "hg_bodyslam", function(ply) if ply.hgSlamBy then return false end end)
	hook.Add("PlayerSwitchWeapon", "hg_bodyslam", function(ply, _, new)
		if ply.hgSlam and IsValid(new) and new:GetClass() ~= "weapon_hands_sh" then return true end
	end)

	-- a proper hit from somebody else, and the arms open
	hook.Add("HomigradDamage", "hg_bodyslam", function(victim, dmgInfo)
		if next(going) == nil or not IsValid(victim) then return end
		local ply = victim:IsPlayer() and victim or hg.RagdollOwner(victim)
		local o = IsValid(ply) and ply.hgSlam
		if not o or o.stage == DOWN or o.stage == KICK or dmgInfo:GetAttacker() == o.victim then return end
		o.hurt = (o.hurt or 0) + (hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage())
		if o.hurt > 26 then BS.Stop(o, "hit") end
	end)

	local function Leave(ply)
		if ply.hgSlam then BS.Stop(ply.hgSlam, "gone") end
		local o = ply.hgSlamBy
		if o then BS.Stop(o, "gone") end
	end
	hook.Add("PlayerDeath", "hg_bodyslam", Leave)
	hook.Add("PlayerDisconnected", "hg_bodyslam", Leave)
	hook.Add("PlayerSpawn", "hg_bodyslam", function(ply) Leave(ply) ply.hgSlamNext, ply.hgSlamRest = nil, nil end)
	hook.Add("PostCleanupMap", "hg_bodyslam", function() for _, o in pairs(going) do BS.Stop(o, "gone") end end)

	concommand.Add("hg_bodyslam_test", function(ply, _, args)
		if not IsValid(ply) or not ply:IsAdmin() then return end
		local how = string.lower(args[1] or "")
		if how == "off" then BS.force = nil return end
		BS.force = (how == "win" or how == "lose") and how or nil
		ply.hgSlamNext = nil
		local who = ply:GetEyeTrace().Entity
		who = IsValid(who) and (who:IsPlayer() and who or hg.RagdollOwner(who))
		if not IsValid(who) then ply:ChatPrint("[bodyslam] Look at somebody.") return end
		who.hgSlamRest = nil
		if not IsValid(who.FakeRagdoll) then
			who.hgVoluntaryFakeAt = CurTime()
			hg.Fake(who, nil, nil, true)
		end
		timer.Simple(0.05, function()
			if not IsValid(who) or not IsValid(who.FakeRagdoll) then return end
			local ok, why = hg.RagdollStumble(who, who.FakeRagdoll, VectorRand(), 40, true, 6)
			if not ok and IsValid(ply) then ply:ChatPrint("[bodyslam] They do not stumble: " .. tostring(why)) end
		end)
	end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
local H
local B = "ValveBiped.Bip01_"
local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local bar = BS.bar or { p = 0.5, show = 0.5, jolt = 0, a = 0 }
BS.bar = bar

-- the bodies are seen a moment later than they are told about (cl_interp), so the pose of the one who
-- lifts waits for them: o.show runs behind o.stage by just that much
local cvI, cvR, cvU
local function Late()
	cvI, cvR, cvU = cvI or GetConVar("cl_interp"), cvR or GetConVar("cl_interp_ratio"), cvU or GetConVar("cl_updaterate")
	if not cvI or not cvR or not cvU then return 0.1 end
	return clamp(max(cvI:GetFloat(), cvR:GetFloat() / max(cvU:GetFloat(), 1)), 0, 0.15)
end

net.Receive("hg_bodyslam", function()
	local helper, stage = net.ReadEntity(), net.ReadUInt(3)
	local victim, reach
	if stage == GRAB then victim, reach = net.ReadEntity(), net.ReadUInt(7) end
	local n = stage > 0 and net.ReadNormal() or nil
	if not IsValid(helper) then return end
	local now, late = CurTime(), Late()
	if stage == GRAB then
		local o = { helper = helper, victim = victim, n = n, stage = GRAB, at = now, born = now, p = 0.5, reach = reach, seed = helper:EntIndex() % 7,
			show = { stage = GRAB, at = now + late }, queue = {} }
		helper.hgSlam, helper.hgSlamOut = o, nil
		if IsValid(victim) then victim.hgSlamBy = o end
		if helper == LocalPlayer() or victim == LocalPlayer() then bar.p, bar.show, bar.o, bar.jolt = 0.5, 0.5, o, 0 end
		return
	end
	local o = helper.hgSlam
	if not o then return end
	if stage == 0 or stage == DOWN then
		if IsValid(o.victim) and o.victim.hgSlamBy == o then o.victim.hgSlamBy = nil end
	end
	if stage == 0 then
		-- (the back straightens by itself)
		o.gone = now + late
		helper.hgSlam, helper.hgSlamOut = nil, o
		if o.stage == DOWN then helper.fracStumble = { at = now + late, side = math.random(2) == 1 and 1 or -1 } end
	else
		o.was, o.stage, o.at, o.n = o.stage, stage, now, n
		o.queue[#o.queue + 1] = { stage = stage, at = now + late }
	end
end)

-- how the struggle stands: what moved it is seen on the two of them
local function Stands(o, p)
	local d = p - (o.p or 0.5)
	if d > 0.004 then Heave(o) elseif d < -0.004 then Buck(o) end
	o.p = p
end
net.Receive("hg_bodyslam_bar", function()
	local p = net.ReadFloat()
	if abs(p - bar.p) > 0.004 then bar.jolt = min(bar.jolt + 0.5, 1.4) end
	bar.p = p
	if bar.o then Stands(bar.o, p) end
end)
net.Receive("hg_bodyslam_p", function()
	local helper, p = net.ReadEntity(), net.ReadFloat()
	local o = IsValid(helper) and helper.hgSlam
	if o and o ~= bar.o then Stands(o, p) end
end)

local function Now(ply)
	local o, now = ply.hgSlam, CurTime()
	if o and now - o.born > 13 then
		-- (the end of it never arrived)
		ply.hgSlam = nil
		if IsValid(o.victim) and o.victim.hgSlamBy == o then o.victim.hgSlamBy = nil end
		return
	end
	local w = 1
	if not o then
		o = ply.hgSlamOut
		if not o then return end
		w = 1 - Smooth((now - o.gone) / 0.35)
		if w <= 0 then ply.hgSlamOut = nil return end
	end
	while o.queue[1] and now >= o.queue[1].at do o.show = table.remove(o.queue, 1) end
	return o, w
end

-- The feet stand where they were put until the body has gone too far from them, and then take a real
-- step after it: one at a time, unless they are in a hurry
local STEP = { [GRAB] = { 4, 0.13, 3 }, [HOLD] = { 7, 0.21, 4.5 }, [SLAM] = { 8, 0.15, 5 }, [KICK] = { 8, 0.18, 4 }, [DOWN] = { 8, 0.26, 5 } }
local FLAT = { R = Angle(29, 0, -90), L = Angle(29, 0, -90) } -- (how a foot lies on the floor, only until one is seen standing)
local ground = { mask = MASK_PLAYERSOLID_BRUSHONLY }
local function Foot(ply, side, m)
	local o, w = Now(ply)
	if not o or not o.c then return end
	local now, base = CurTime(), ply:GetPos()
	local vel = ply:GetVelocity()
	vel.z = 0
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local fwd, right = yaw:Forward(), yaw:Right()
	local at, ang = m:GetTranslation(), m:GetAngles()
	local s = side == "R" and 1 or -1
	o.feet = o.feet or {}
	local f, c = o.feet[side], o.c
	if not f then
		f = { at = Vector(at.x, at.y, base.z), yaw = yaw.y, since = now, high = 4 }
		if vel:Length2DSqr() < 64 and at.z - base.z < 7 then
			f.high = clamp(at.z - base.z, 2.5, 6)
			local _, rel = WorldToLocal(vector_origin, ang, vector_origin, yaw)
			FLAT[side] = rel
		end
		o.feet[side] = f
	end
	if f.n ~= FrameNumber() then
		f.n = FrameNumber()
		local how = STEP[o.show.stage] or STEP[HOLD]
		local go = base + fwd * (side == "L" and c.lf or c.rf) + right * (s * (side == "L" and c.ls or c.rs)) + vel * 0.1
		local other = o.feet[side == "R" and "L" or "R"]
		if f.from then
			local k = (now - f.t) / how[2]
			go.z = f.z
			f.at = LerpVector(Smooth(k), f.from, go)
			f.yaw = math.ApproachAngle(f.yaw, yaw.y - 9 * s, RealFrameTime() * 400)
			f.lift = sin(clamp(k, 0, 1) * pi)
			f.up = f.lift * how[3]
			if k >= 1 then f.from = nil end
		else
			f.up, f.lift = 0, 0
			local d = (go - f.at):Length2D()
			if d > how[1] and (not (other and other.from) or d > how[1] * 2.4) then
				f.from, f.t = Vector(f.at), now
				ground.start, ground.endpos = go + WUP * 20, go - WUP * 16
				local tr = util.TraceLine(ground)
				f.z = tr.Hit and not tr.StartSolid and tr.HitPos.z or base.z
			end
		end
		-- behind the hips it stands on the toes
		local behind = (base + fwd * (c.shift - c.lean * 0.11) - f.at):Dot(fwd)
		f.heel = max(clamp((behind - 9) * 3.2, 0, 55), c.heel, 16 * f.lift)
	end
	local k = Smooth((now - f.since) / 0.12) * w
	local _, flat = LocalToWorld(vector_origin, FLAT[side], vector_origin, Angle(0, f.yaw, 0))
	return LerpVector(k, at, f.at + WUP * (f.high + f.up)), LerpAngle(k, ang, flat), f.heel * k
end

-- For hg.BodyDip (cl_item_hands.lua): lean, drop, twist, roll, across, nod, own eyes, left foot, and
-- what only this one has: hips forwards, hips tilted, the head turned, the feet
function BS.Body(ply)
	local o, w = Now(ply)
	if not o then return end
	local c = Lift(o, CurTime())
	local x = o.x or { Foot = Foot }
	o.x = x
	x.shift, x.tilt, x.look = c.shift * w, c.tilt * w, c.look * w
	return c.lean * w, max(c.drop, -2) * w, c.twist * w, c.roll * w, c.across * w, c.nod * w, w, 0, x
end

-- The arms: open on the way in, shut round the hips and the seat, thrown off by the kick or pushing
-- up off the body afterwards
local SHUT = { -38, -48, -30 }
function BS.Hands(ply, ent, wpn)
	local o, w = Now(ply)
	if not o or ent ~= ply then return end
	H = H or hg.FracHands
	local fr = H and H.Frame(ply)
	local v = o.victim
	if not fr or not IsValid(v) then return end
	-- (the frame of the shoulders is a smooth one, and too slow for any of this)
	local l, r = H.BoneMat(ply, B .. "L_UpperArm"), H.BoneMat(ply, B .. "R_UpperArm")
	if l and r then fr = setmetatable({ L = l:GetTranslation(), R = r:GetTranslation() }, { __index = fr }) end
	local body = v:GetNWEntity("FakeRagdoll")
	if not IsValid(body) then return end
	local stage, t = o.show.stage, CurTime() - o.show.at
	if stage == GRAB then w = w * Smooth(t / 0.12)
	elseif stage == DOWN then w = w * (1 - Smooth((t - 0.86) / 0.3)) end
	if w <= 0.01 then return end
	local spine, pelvis = H.BoneMat(body, B .. "Spine2"), H.BoneMat(body, B .. "Pelvis")
	if not spine or not pelvis then return end
	local sa, pa = spine:GetAngles(), pelvis:GetAngles()
	local su, sf = sa:Forward(), -sa:Right()
	local pu, pf = -pa:Right(), pa:Up()
	local hips, chest = pelvis:GetTranslation(), spine:GetTranslation()
	local base = ply:GetPos().z
	-- open: how far the arms are still apart. push: off the body. slip: down the legs that kick them away
	local open = stage == GRAB and 1 - Smooth((t - 0.17) / 0.13) or 0
	local push = stage == DOWN and Smooth(t / 0.16) or 0
	local slip = stage == KICK and Smooth((t - 0.16) / 0.2) or 0
	local lost = stage == KICK and Smooth((t - KICK_AT) / 0.06) or 0
	local rise = stage == DOWN and Smooth((t - 0.5) / 0.2) or 0
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local can = side == "R" and hg.CanUseRightHand or hg.CanUseLeftHand
		if can(ply) then
			-- one arm under the seat, the other round the small of the back
			local at = hips - pf * (side == "R" and 6.2 or 5.6) + pu * (side == "R" and -5.5 or 3.5) + fr.right * (side == "R" and 0.5 or -0.5)
			local fing, norm = (-fr.right * s - pu * 0.2 + fr.fwd * 0.1):GetNormalized(), pf
			local shut = 1 - open
			if open > 0 then
				-- reaching out on both sides of them
				local wide = fr[side] + fr.fwd * 17 + fr.right * (s * 8) - fr.up * 4
				at = LerpVector(open, at, wide)
				fing = LerpVector(open, fing, fr.fwd - fr.right * (s * 0.35)):GetNormalized()
				norm = LerpVector(open, norm, -fr.right * s):GetNormalized()
			end
			if slip > 0 then
				-- the grip slides down to the shins, and is torn open
				local leg = H.BoneMat(body, B .. (side == "R" and "L" or "R") .. "_Calf")
				if leg then
					local shin = leg:GetTranslation() + leg:GetAngles():Forward() * 7 + fr.right * (s * 3)
					at = LerpVector(slip, at, shin)
					fing = LerpVector(slip, fing, (fr.fwd * 0.5 + fr.up * 0.7 - fr.right * (s * 0.4)):GetNormalized()):GetNormalized()
					norm = LerpVector(slip, norm, -fr.right * s):GetNormalized()
				end
				shut = 1 - 0.45 * slip - 0.5 * lost
				at = at + (fr.right * (s * 8) + fr.up * 6) * lost
			end
			if push > 0 then
				-- flat on the chest, then one of them on their own knee to get up
				local on = chest + sf * 5.5 - su * 3 + fr.right * (s * 5.5)
				at = LerpVector(push, at, on)
				fing = LerpVector(push, fing, (fr.fwd + fr.right * (s * 0.25)):GetNormalized()):GetNormalized()
				norm = LerpVector(push, norm, -sf):GetNormalized()
				shut = 1 - push
				local knee = side == "L" and rise > 0 and H.BoneMat(ply, B .. "L_Calf")
				if knee then
					at = LerpVector(rise, at, knee:GetTranslation() + fr.up * 3.5 - fr.fwd * 1.5)
					fing = LerpVector(rise, fing, (fr.fwd * 0.75 + fr.right * 0.5 - fr.up * 0.35):GetNormalized()):GetNormalized()
					norm = LerpVector(rise, norm, -fr.up):GetNormalized()
				elseif side == "R" and rise > 0 then
					-- (the other one comes off the body and swings back)
					at = LerpVector(rise, at, fr.R - fr.up * 17 + fr.right * 5 + fr.fwd * 7)
				end
			end
			at.z = max(at.z, base + 2.2)
			local wrist, ang, pole = H.Settle(ply, fr, side, at, H.PalmAngle(fing, norm), 23.2)
			ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
			H.Pole(ply, side, LerpVector(0.5, pole, fr[side] + fr.right * (12 * s) - fr.up * (8 - 5 * open) + fr.fwd * 4), w)
			H.Place(ply, wpn, side, wrist, ang, w)
			H.Fingers(ply, side, { Lerp(shut, 5, SHUT[1]), Lerp(shut, -8, SHUT[2]), Lerp(shut, -4, SHUT[3]), w = w, spread = { 5, 1, -2, -5 }, thumb = Angle(0, -12 * (1 - shut), 0) })
		end
	end
end

-- The keys: whatever walking is bound to. Every press is told by itself (they are taken out of the
-- commands meanwhile). It counts along here as well, so the next key is there without waiting for the
-- server: want = { at, now = { key, left }, next }
local BINDS = { { "+forward", "W" }, { "+moveleft", "A" }, { "+back", "S" }, { "+moveright", "D" } }
local want, held, lockTo, lastRight = nil, {}, 0, 0
local function KeyName(i)
	local b = BINDS[i]
	if (b.at or 0) < RealTime() then
		b.at = RealTime() + 2
		b.name = string.upper(input.LookupBinding(b[1]) or b[2])
	end
	return b.name
end
local function Right()
	want.at = (want.at + 1) % 256
	want.now.left = want.now.left - 1
	if want.now.left <= 0 then
		-- (the one after that comes from the server)
		want.now, want.next = want.next, nil
		bar.keyAt = RealTime()
	end
end
net.Receive("hg_bodyslam_key", function()
	local lost = net.ReadBool()
	local w = { at = net.ReadUInt(8), now = { key = net.ReadUInt(2) + 1, left = net.ReadUInt(4) }, next = { key = net.ReadUInt(2) + 1, left = net.ReadUInt(4) } }
	local was = want
	local ahead = was and (was.at - w.at) % 256 or 0
	local old = was and was.now and was.now.key
	want = w
	-- (what was pressed since then is still on its way)
	if not lost and ahead > 0 and ahead < 7 and RealTime() - lastRight < 0.6 then for _ = 1, ahead do if want.now then Right() end end end
	if not want.now or want.now.key ~= old then bar.keyAt = RealTime() end
end)
hook.Add("Think", "hg_bodyslam_mash", function()
	local ply = LocalPlayer()
	local o = IsValid(ply) and (ply.hgSlam or ply.hgSlamBy)
	if not o then
		if want and bar.a <= 0 then want = nil end
		return
	end
	local free = not gui.IsGameUIVisible() and not ply:IsTyping() and not IsValid(vgui.GetKeyboardFocus())
	for i = 1, 4 do
		local code = input.GetKeyCode(KeyName(i))
		local down = code and code > 0 and input.IsButtonDown(code) and true or false
		if down and not held[i] and free then BS.Hit(i) end
		held[i] = down
	end
end)
-- one of the four went down
function BS.Hit(i)
	local ply = LocalPlayer()
	local o = ply.hgSlam or ply.hgSlamBy
	if not o or o.stage ~= HOLD or CurTime() - o.at < 0.25 or not want or not want.now or lockTo > RealTime() then return end
	net.Start("hg_bodyslam_mash")
	net.WriteUInt(want.at, 8)
	net.WriteUInt(i - 1, 2)
	net.SendToServer()
	if i == want.now.key then
		bar.press, lastRight = RealTime(), RealTime()
		Right()
	elseif CurTime() - o.at > 0.75 then
		lockTo = RealTime() + BS.LOCK
		bar.wrong = RealTime()
		surface.PlaySound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav")
	end
end
function BS.Wanted() return want end

-- where the one who lifts looks
local lastYaw
hook.Add("CreateMove", "hg_bodyslam", function(cmd)
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local o = ply.hgSlam
	if not o or IsValid(ply:GetNWEntity("FakeRagdoll")) then lastYaw = nil return end
	local a, dt = cmd:GetViewAngles(), RealFrameTime()
	local t = CurTime() - o.at
	local pitch, yaw, k
	if o.stage == GRAB then
		local body = IsValid(o.victim) and o.victim:GetNWEntity("FakeRagdoll")
		if IsValid(body) then yaw = (body:WorldSpaceCenter() - ply:EyePos()):Angle().y end
		pitch, k = Lerp(Smooth((t - 0.3) / 0.3), 24, -4), 10
	elseif o.stage == HOLD then
		-- it turns, but slowly: there is somebody in the arms
		if lastYaw then a.y = math.NormalizeAngle(lastYaw + clamp(math.AngleDifference(a.y, lastYaw), -120 * dt, 120 * dt)) end
		a.p = clamp(a.p, -30, 30)
	elseif o.stage == SLAM then
		yaw, k = o.n:Angle().y, 15
		pitch = t < 0.14 and 12 or t < RAISE and -20 or Lerp(Smooth((t - RAISE) / FALL), -20, 50)
	elseif o.stage == KICK then yaw, pitch, k = o.n:Angle().y, 4, 6
	elseif t < 0.6 then yaw, pitch, k = o.n:Angle().y, 48, 8
	elseif t < 1.1 then pitch, k = 8, 5 end
	if k then
		k = 1 - math.exp(-dt * k)
		if pitch then a.p = math.ApproachAngle(a.p, pitch, abs(math.AngleDifference(pitch, a.p)) * k) end
		if yaw then a.y = math.ApproachAngle(a.y, yaw, abs(math.AngleDifference(yaw, a.y)) * k) end
	end
	lastYaw = a.y
	cmd:SetViewAngles(a)
end)

-- Has the middle mouse button got something to do in here right now? (Beatdown opens its powers with
-- the same one: cl_beatdown_power.lua)
function BS.Owns(ply)
	if ply.hgSlam or ply.hgSlamBy or IsValid(ply:GetNWEntity("hgSlamWho")) then ply.hgSlamKey = true return true end
	-- (the press that started it is still going on)
	if ply.hgSlamKey and not input.IsMouseDown(MOUSE_MIDDLE) then ply.hgSlamKey = nil end
	return ply.hgSlamKey == true
end

---------------------------------------------------------------------------
-- what is seen of it on the screen: only the struggle (the offer itself is not shown)
---------------------------------------------------------------------------
local K = hg.Kit
if K and K.Fonts then
	K.Fonts("bodyslam", function(mk)
		mk("FracSlam", 40, 500, K.HEAD)
		mk("FracSlamName", 26, 500, K.HEAD)
	end)
end


-- a brush stroke that grows from the right to the left
local function FromRight(x, y, w, h, k, r, g, b, a)
	if k <= 0.003 or not K.Mats.stroke then return end
	k = min(k, 1)
	surface.SetMaterial(K.Mats.stroke)
	surface.SetDrawColor(r, g, b, a)
	surface.DrawTexturedRectUV(x + w * (1 - k), y, w * k, h, k, 1, 0, 0)
end

local function Struggle(ply)
	local o = ply.hgSlam or ply.hgSlamBy
	local on = o and o == bar.o and (o.stage == HOLD or o.stage == GRAB and CurTime() - o.at > 0.3)
	local rt = RealFrameTime()
	-- (it stays a moment, so that it is seen who has won)
	bar.a = math.Approach(bar.a, on and 1 or 0, rt * (on and 7 or 3))
	if bar.a <= 0 or not bar.o then return end
	o = bar.o
	if IsValid(o.helper) then bar.left = o.helper:Nick() end
	if IsValid(o.victim) then bar.right = o.victim:Nick() end
	local lifts = o.helper == ply
	local U, a = K.U, K.Out(bar.a)
	bar.jolt = math.Approach(bar.jolt, 0, rt * 5)
	local goal = bar.p
	if o.stage == SLAM or o.stage == DOWN then goal = 1 elseif o.stage == KICK then goal = 0 end
	bar.show = Lerp(1 - math.exp(-rt * 15), bar.show, goal)
	local p = bar.show
	local tight = 1 - min(p, 1 - p) * 2 -- how close it is to being over

	local w, h = U(760), U(46)
	local shake = (bar.jolt * 2.2 + max(tight - 0.55, 0) * 5) * (on and 1 or 0)
	local cx = ScrW() / 2 + math.Rand(-shake, shake)
	local y = ScrH() * 0.72 + U(26) * (1 - a) + math.Rand(-shake, shake) * 0.6
	local x = cx - w / 2

	-- what is lying under it, then both lines running into each other
	K.Stroke(x - U(14), y - h * 0.72, w + U(28), h * 1.44, 1, 12, 11, 10, 205 * a)
	local mine, theirs = { 226, 220, 206 }, { 142, 24, 18 }
	local L, R = lifts and mine or theirs, lifts and theirs or mine
	K.Stroke(x, y - h / 2, w, h, p, L[1], L[2], L[3], 250 * a)
	FromRight(x, y - h / 2, w, h, 1 - p, R[1], R[2], R[3], 250 * a)
	-- where they meet
	local mx = x + w * p
	K.Glow(mx, y, U(44) * (1 + bar.jolt * 0.5), U(36), 255, 236, 200, (70 + 90 * bar.jolt) * a)
	K.Line(mx - U(5), y + h * 0.62, mx + U(5), y - h * 0.62, U(3), 255, 250, 238, 255 * a)

	-- who is who
	local pale, dim = Color(232, 228, 218, 255 * a), Color(176, 168, 156, 235 * a)
	K.Text(K.Fit(bar.left or "", "FracSlamName", w * 0.46), "FracSlamName", x, y - h * 0.62 - U(4), lifts and pale or dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	K.Text(K.Fit(bar.right or "", "FracSlamName", w * 0.46), "FracSlamName", x + w, y - h * 0.62 - U(4), lifts and dim or pale, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)

	-- what to do about it: the key that counts, how often, and the one after it
	if not want or not want.now then return end
	local now = RealTime()
	local key = KeyName(want.now.key)
	local text = hg.Tip("struggle") and T(lifts and "SLAM THEM" or "FIGHT BACK")
	local big, small = 2.3, 1.45
	local kw = max(K.TextW(key, "FracK_KeyCap") + U(20), U(34))
	local nextKey = want.next and KeyName(want.next.key)
	local nw = nextKey and max(K.TextW(nextKey, "FracK_KeyCap") + U(20), U(34)) or U(34)
	local tw = text and K.TextW(text, "FracSlam") + U(20) or 0
	local all = kw * big + U(20) + nw * small + tw
	local bx, by = cx - all / 2, y + h * 0.62 + U(50)
	local wrong = clamp(1 - (now - (bar.wrong or 0)) / BS.LOCK, 0, 1)
	local hit = now - (bar.press or 0) < 0.09
	-- a new one comes down onto its place
	local new = 1 - Smooth((now - (bar.keyAt or 0)) / 0.14)
	local kx = bx + kw * big / 2 + math.sin(now * 70) * U(5) * wrong
	K.Tilt(nil, kx, by, -3 * new, big * (1 + 0.35 * new) * (hit and 0.94 or 1))
	if wrong > 0 then K.Stroke(kx - kw / 2 - U(8), by - U(20), kw * 1.18 + U(10), U(40), 1, 168, 30, 20, 255 * a * wrong) end
	K.Key(kx - kw / 2, by - U(13), key, 255 * a * (wrong > 0 and 0.75 or 1), wrong <= 0)
	K.TiltEnd()
	for i = 1, want.now.left do
		local tx = kx + (i - (want.now.left + 1) / 2) * U(13)
		K.Line(tx - U(2), by + U(50), tx + U(2), by + U(39), U(3), 232, 228, 218, 235 * a)
	end
	if nextKey then
		local nx = bx + kw * big + U(20) + nw * small / 2
		K.Tilt(nil, nx, by, 0, small)
		K.Key(nx - nw / 2, by - U(13), nextKey, 235 * a, false)
		K.TiltEnd()
	end
	if text then K.Text(K.Say("bodyslam_do" .. (lifts and 1 or 2), text), "FracSlam", bx + kw * big + U(20) + nw * small + U(20), by, pale, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
end
hook.Add("HUDPaint", "hg_bodyslam", function()
	local ply = LocalPlayer()
	K = K or hg.Kit
	if not IsValid(ply) or not K then return end
	Struggle(ply)
end)
