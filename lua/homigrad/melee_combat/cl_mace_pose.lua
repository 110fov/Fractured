-- The mace in two hands: every way it is held and swung is worked out here, not played
-- from a clip. A pose says where the right palm is on the shaft, where the head of the
-- mace points and where the left hand holds; the arms, the body and the model follow.
-- The weapon itself (what is hit, when, how hard) is lua/weapons/weapon_hg_mace.lua.
--
-- mace_pose_test <name>|off   holds one pose (third person or not)

hg = hg or {}
hg.MacePose = hg.MacePose or {}
local M = hg.MacePose
local H -- hg.FracHands

local MODEL = "models/wm/mace/w.mdl"
-- the shaft in the model: a point at its pommel end, the way to the head, and which way is "up" on it
-- (as it stands in its own sequence, not as the mesh is stored)
local SHAFT, ALONG = Vector(0.313, -0.055, -10.82), Vector(-0.008, -0.0019, 1):GetNormalized()
local TURNED = ALONG:AngleEx(Vector(1, 0, 0))
local HEAD = 31 -- the middle of the head, inches from that point
local GRIP = 10.5 -- where the right hand holds it
local BUTT = -7.6 -- the left hand, from the right one (minus: towards the pommel)

---------------------------------------------------------------------------
-- poses
---------------------------------------------------------------------------
-- p: right palm from the eyes, forward / right / up. d: where the head points.
-- l: the left hand on the shaft, from the right one. lw: how much it holds on.
-- tw, lean, drop: the body (degrees to the left, forward, inches down).
-- roll: the mace turned in the hands. spin: whirled round the right palm.
-- ro, lo: fingers opening. flat: 1 = the head's up and down doesn't count
-- rl: leaning over to the right, st: the left foot forward. c: the hands together at the end of the
-- handle, e: where its striking side faces (both only for cl_heavy_swing.lua)
local F = { "tw", "lean", "drop", "roll", "spin", "ro", "lo", "flat", "rl", "st", "c", "ex", "ey", "ez" }
local function P(at, p, d, o)
	o = o or {}
	local len = math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2)
	local k = { t = at, p[1], p[2], p[3], d[1] / len, d[2] / len, d[3] / len, o.l or BUTT, o.lw or 1 }
	for i, name in ipairs(F) do k[8 + i] = o[name] or 0 end
	return k
end
local N = 8 + #F
local ROLL, SPIN = 12, 13

local STAND = {
	idle = P(0, { 12.5, 6, -10.5 }, { 0.4, 0.27, 0.87 }),
	sprint = P(0, { 9.5, 8.5, -13 }, { 0.32, -0.78, 0.53 }, { l = 10.5, lean = 5 }),
	-- across in front of the face, both hands wide
	block = P(0, { 12.5, 6.5, -9 }, { 0.16, -0.7, 0.68 }, { l = 12.5, lean = 4, drop = 1.6 }),
	kick = P(0, { 6, 9.5, -9.5 }, { -0.3, 0.5, 0.81 }, { tw = -8 }),
	wall = P(0, { 7, 6.5, -11 }, { -0.08, 0.2, 0.97 }),
}

-- the ways to swing it
M.RIGHT, M.LEFT, M.OVER, M.LOW = 1, 2, 3, 4
M.NAMES = { "right", "left", "overhead", "uppercut" }

-- wound up. own: moved by this in your own eyes, or there would be nothing to see
local WIND = {
	{ P(0, { 2.5, 11, -4 }, { -0.7, 0.64, 0.32 }, { tw = -30, lean = 1, drop = 1.8 }), own = { 7.5, -2.2, -1 } },
	{ P(0, { 3.5, -5.5, -4 }, { -0.68, -0.66, 0.32 }, { tw = 30, lean = 1, drop = 1.8 }), own = { 7.5, 1.2, -1 } },
	{ P(0, { 2.5, 5, 4 }, { -0.8, 0.12, 0.59 }, { tw = -8, lean = -9 }), own = { 6.5, -0.5, 0.5 } },
	{ P(0, { 3, 10, -15 }, { -0.5, 0.42, -0.76 }, { tw = -24, lean = 15, drop = 4 }), own = { 6, -1, 5 } },
}

-- t: 0 where it starts, 1 it is on what it hits, 2 all over
local SWING = {
	-- the short ones: from the shoulder, mostly arms
	{
		P(0.02, { 9, 9, -6.5 }, { 0.05, 0.5, 0.86 }, { tw = -6 }),
		P(0.48, { 5.5, 10.5, -3.5 }, { -0.42, 0.62, 0.66 }, { tw = -15, lean = -2 }),
		P(0.8, { 12, 8.5, -5 }, { 0.42, 0.87, 0.24 }, { tw = -4, lean = 4 }),
		P(1, { 16.5, 2.5, -6.5 }, { 0.98, 0.1, 0.02 }, { tw = 9, lean = 9, drop = 1.4 }),
		P(1.12, { 14.5, -3.5, -8.5 }, { 0.6, -0.78, -0.16 }, { tw = 16, lean = 9, drop = 1.6 }),
		P(1.3, { 9.5, -6.5, -9.5 }, { -0.02, -0.98, -0.12 }, { tw = 19, lean = 6, drop = 1 }),
		P(1.62, { 10, -2, -11 }, { 0.12, -0.66, 0.74 }, { tw = 8, lean = 3 }),
	},
	{
		P(0.02, { 9.5, 2, -6.5 }, { 0.12, -0.35, 0.92 }, { tw = 6 }),
		P(0.48, { 7, -3.5, -5 }, { -0.36, -0.68, 0.63 }, { tw = 16, lean = -2 }),
		P(0.8, { 12.5, -2, -5.5 }, { 0.42, -0.88, 0.2 }, { tw = 5, lean = 4 }),
		P(1, { 17, 5, -6.5 }, { 0.98, 0.02, 0 }, { tw = -8, lean = 9, drop = 1.4 }),
		P(1.12, { 14, 9.5, -7.5 }, { 0.55, 0.83, -0.08 }, { tw = -16, lean = 8, drop = 1.6 }),
		P(1.3, { 8.5, 11.5, -8.5 }, { -0.05, 0.99, -0.04 }, { tw = -18, lean = 5, drop = 1 }),
		P(1.62, { 9.5, 9, -10 }, { 0.1, 0.62, 0.78 }, { tw = -7, lean = 2 }),
	},
	{
		P(0.02, { 10, 5.5, -5 }, { 0.12, 0.2, 0.97 }, { lean = -2 }),
		P(0.48, { 7.5, 5, 0.5 }, { -0.55, 0.14, 0.82 }, { lean = -6, tw = -4 }),
		P(0.8, { 13.5, 4, 1.5 }, { 0.42, 0.05, 0.9 }, { lean = 2 }),
		P(1, { 17, 2.5, -5 }, { 0.98, -0.02, 0.05 }, { lean = 12, drop = 1.8 }),
		P(1.12, { 15, 2, -10 }, { 0.8, -0.05, -0.6 }, { lean = 15, drop = 2.4 }),
		P(1.32, { 12.5, 2, -13 }, { 0.62, -0.05, -0.78 }, { lean = 13, drop = 2 }),
		P(1.64, { 12, 4, -12 }, { 0.93, 0.12, 0.34 }, { lean = 5, drop = 0.6 }),
	},
	-- up from the left hip to the right shoulder
	{
		P(0.02, { 10, 1, -9 }, { 0.3, -0.4, 0.86 }, { tw = 5 }),
		P(0.48, { 7.5, -4.5, -12 }, { -0.1, -0.78, -0.6 }, { tw = 17, lean = 7, drop = 2.4 }),
		P(0.8, { 12.5, -1, -10 }, { 0.55, -0.6, -0.5 }, { tw = 5, lean = 7, drop = 1.8 }),
		P(1, { 17, 4.5, -6.5 }, { 0.97, 0.05, 0.16 }, { tw = -8, lean = 4, drop = 0.6 }),
		P(1.12, { 14, 9, -2 }, { 0.5, 0.6, 0.62 }, { tw = -15, lean = -3 }),
		P(1.3, { 9, 11, 1 }, { -0.15, 0.68, 0.72 }, { tw = -18, lean = -5 }),
		P(1.62, { 9.5, 8.5, -6 }, { 0.05, 0.5, 0.86 }, { tw = -7 }),
	},
	-- from above the right shoulder down to the left hip
	{
		P(0.02, { 9.5, 8, -5 }, { 0.08, 0.4, 0.91 }, { tw = -4 }),
		P(0.48, { 5.5, 10, 1 }, { -0.5, 0.52, 0.7 }, { tw = -13, lean = -5 }),
		P(0.8, { 12, 7.5, 0 }, { 0.42, 0.6, 0.68 }, { tw = -3, lean = 3 }),
		P(1, { 16.5, 2.5, -6 }, { 0.96, 0.02, -0.1 }, { tw = 8, lean = 12, drop = 1.8 }),
		P(1.12, { 13.5, -3, -11 }, { 0.55, -0.6, -0.58 }, { tw = 15, lean = 14, drop = 2.4 }),
		P(1.3, { 9, -6, -13 }, { 0.05, -0.72, -0.69 }, { tw = 18, lean = 11, drop = 2 }),
		P(1.62, { 10, -1, -11.5 }, { 0.4, -0.5, 0.77 }, { tw = 7, lean = 4 }),
	},
}
-- drawn right back: the whole body behind it
local FULL = {
	{
		WIND[1][1],
		P(0.45, { 6.5, 12.5, -5.5 }, { -0.16, 0.98, 0.12 }, { tw = -22, lean = 4, drop = 2.6 }),
		P(0.78, { 13, 9, -6.5 }, { 0.6, 0.8, 0.02 }, { tw = -4, lean = 9, drop = 2.8 }),
		P(1, { 18, 1.5, -6.5 }, { 0.98, -0.17, -0.02 }, { tw = 17, lean = 13, drop = 2.8 }),
		P(1.13, { 13.5, -6.5, -7.5 }, { 0.28, -0.96, 0.04 }, { tw = 33, lean = 13, drop = 2.8 }),
		P(1.34, { 7, -7.5, -6.5 }, { -0.62, -0.76, 0.2 }, { tw = 40, lean = 9, drop = 2 }),
		P(1.68, { 8.5, -4, -9 }, { -0.08, -0.72, 0.69 }, { tw = 18, lean = 4, drop = 0.8 }),
	},
	{
		WIND[2][1],
		P(0.45, { 8, -6, -5.5 }, { -0.1, -0.99, 0.1 }, { tw = 22, lean = 4, drop = 2.6 }),
		P(0.78, { 14, -1, -6.5 }, { 0.62, -0.78, 0.02 }, { tw = 4, lean = 9, drop = 2.8 }),
		P(1, { 18, 6, -6.5 }, { 0.98, 0.2, -0.02 }, { tw = -16, lean = 13, drop = 2.8 }),
		P(1.13, { 13, 12, -7.5 }, { 0.26, 0.96, 0.04 }, { tw = -30, lean = 12, drop = 2.8 }),
		P(1.34, { 6.5, 12.5, -6.5 }, { -0.5, 0.84, 0.22 }, { tw = -35, lean = 8, drop = 2 }),
		P(1.68, { 8.5, 10, -9 }, { 0, 0.68, 0.73 }, { tw = -15, lean = 3, drop = 0.8 }),
	},
	{
		WIND[3][1],
		P(0.5, { 11, 4.5, 6.5 }, { -0.18, 0.08, 0.98 }, { tw = -3, lean = -3 }),
		P(0.78, { 16.5, 3.5, 3.5 }, { 0.6, 0.02, 0.8 }, { lean = 8, drop = 1 }),
		P(1, { 18, 2.5, -5 }, { 0.99, 0, -0.12 }, { tw = 3, lean = 19, drop = 3 }),
		P(1.14, { 14.5, 1.5, -13 }, { 0.5, -0.04, -0.86 }, { tw = 4, lean = 27, drop = 4.6 }),
		P(1.38, { 12.5, 1.5, -15.5 }, { 0.16, -0.08, -0.98 }, { tw = 3, lean = 27, drop = 4.6 }),
		P(1.72, { 12, 4.5, -13 }, { 0.92, 0.22, -0.32 }, { lean = 12, drop = 1.8 }),
	},
	{
		WIND[4][1],
		P(0.45, { 7, 9.5, -17 }, { 0.08, 0.28, -0.96 }, { tw = -18, lean = 17, drop = 5 }),
		P(0.78, { 13.5, 6.5, -14 }, { 0.84, 0.08, -0.54 }, { tw = -4, lean = 9, drop = 3 }),
		P(1, { 17.5, 3.5, -7 }, { 0.9, -0.04, 0.44 }, { tw = 9, lean = 1, drop = 0.6 }),
		P(1.13, { 15, 1, 1 }, { 0.36, -0.18, 0.92 }, { tw = 17, lean = -8 }),
		P(1.34, { 10, -1, 4 }, { -0.32, -0.34, 0.88 }, { tw = 21, lean = -11 }),
		P(1.7, { 9.5, 2, -5 }, { 0.08, -0.12, 0.99 }, { tw = 8, lean = -3 }),
	},
}
-- what the feet and the weight do in each of them: leaning over, the left foot, the hands closing up
local SHORT_X = { { 0, 0, 0 }, { 2, -1, 0.1 }, { 0, 3, 0.5 }, { -2, 4, 0.8 }, { -3, 4, 0.8 }, { -2, 3, 0.5 }, { -1, 1, 0.1 } }
local FULL_X = {
	{ { 6, -3, 0 }, { 5, 2, 0.3 }, { 1, 7, 0.8 }, { -4, 9, 1 }, { -7, 9, 1 }, { -6, 7, 0.8 }, { -2, 2, 0.3 } },
	{ { -6, -7, 0 }, { -5, -8, 0.3 }, { -1, -6, 0.8 }, { 4, -4, 1 }, { 7, -3, 1 }, { 6, -2, 0.8 }, { 2, 0, 0.3 } },
	{ { 3, -4, 0 }, { 1, 2, 0.2 }, { 0, 8, 0.8 }, { 0, 9, 1 }, { -1, 9, 1 }, { 0, 8, 0.9 }, { 0, 3, 0.4 } },
	{ { 7, -4, 0.2 }, { 5, 0, 0.5 }, { 1, 6, 0.9 }, { -4, 8, 1 }, { -8, 8, 1 }, { -8, 6, 0.8 }, { -3, 2, 0.3 } },
}
local RL, ST, CL = 17, 18, 19
for dir, keys in ipairs(SWING) do
	local back = (dir == 2 or dir == 4) and -1 or 1
	for i, k in ipairs(keys) do local x = SHORT_X[i] k[RL], k[ST], k[CL] = x[1] * back, x[2] * (back < 0 and -0.6 or 1), x[3] end
end
for dir, keys in ipairs(FULL) do for i, k in ipairs(keys) do local x = FULL_X[dir][i] k[RL], k[ST], k[CL] = x[1], x[2], x[3] end end
-- both buttons: out of the guard the head is driven straight into them
local BASH = {
	P(0.02, { 10, 7.5, -9 }, { 0.5, -0.55, 0.66 }, { l = 10, lean = 2, drop = 1.6 }),
	P(0.6, { 3.5, 9, -10 }, { 0.95, -0.24, 0.2 }, { l = 8.5, tw = -17, lean = -3, drop = 2.4 }),
	P(0.82, { 7, 7.5, -9 }, { 0.97, -0.2, 0.13 }, { l = 7, tw = -5, lean = 5, drop = 2.6 }),
	P(1, { 14.5, 4.5, -7.5 }, { 0.985, -0.14, 0.1 }, { l = 5, tw = 14, lean = 15, drop = 3 }),
	P(1.2, { 13.5, 5, -8 }, { 0.98, -0.16, 0.12 }, { l = 5.4, tw = 12, lean = 13, drop = 2.8 }),
	P(1.6, { 9.5, 7, -9.5 }, { 0.72, -0.4, 0.56 }, { l = 9, tw = 2, lean = 5, drop = 1.4 }),
}
-- off the back, over the shoulder (0..1 of the time it takes). The other way round to put it away
local DRAW = {
	P(0, { 9, 9, -14 }, { 0, 0, 1 }, { lw = 0, ro = 1, flat = 1 }),
	P(0.2, { 5, 13, -1 }, { -0.4, 0.2, -0.9 }, { lw = 0, ro = 1, flat = 1, tw = -9 }),
	P(0.38, { -3.5, 9.5, -1 }, { -0.12, -0.3, -0.95 }, { lw = 0, flat = 1, tw = -15, lean = -5 }),
	P(0.54, { 0.5, 10.5, 5 }, { -0.76, -0.05, -0.65 }, { lw = 0, flat = 1, tw = -15, lean = -5 }),
	P(0.7, { 7, 9.5, 3.5 }, { -0.8, 0.12, 0.59 }, { lw = 0, flat = 0.7, tw = -8, lean = -2 }),
	P(0.86, { 12.5, 7, -5 }, { 0.12, 0.24, 0.96 }, { lw = 0.35, flat = 0.3, tw = 4, lean = 4, drop = 0.8 }),
	P(1, STAND.idle, { 0.42, 0.27, 0.87 }, { lean = 2 }),
}

-- now and then, standing about. Seconds; a key without p is however it is held by then
local ABOUT = {
	-- laid on the shoulder
	shoulder = { len = 9.5, gap = 1.5,
		{ 0 }, P(1, { 9, 8, -9.5 }, { -0.1, 0.24, 0.97 }), P(1.7, { 6.8, 8, -11.6 }, { -0.83, 0.05, 0.54 }, { lean = -2 }),
		P(1.95, { 6.6, 8, -11.9 }, { -0.87, 0.03, 0.49 }, { lean = -2, drop = 0.5 }), P(4.6, { 6.9, 7.8, -11.7 }, { -0.86, 0.05, 0.5 }, { lean = -3 }),
		P(7.6, { 6.6, 8.2, -11.9 }, { -0.87, 0.02, 0.49 }, { lean = -2 }), P(8.4, { 8.6, 8, -10 }, { -0.12, 0.24, 0.96 }), { 9.5 },
		sounds = { { 0.2, "cloth" }, { 1.88, "cloth" }, { 7.8, "cloth" } } },
	-- its weight tried in both hands
	heft = { len = 2.3,
		{ 0 }, P(0.55, { 12.2, 6, -12.4 }, { 0.58, 0.25, 0.77 }, { drop = 0.8, lean = 3 }), P(1, { 12.2, 6, -8.6 }, { 0.24, 0.24, 0.94 }, { lean = -1, lo = 0.5 }),
		P(1.45, { 12.4, 6, -11.4 }, { 0.46, 0.27, 0.85 }, { drop = 0.4, lean = 1 }), { 2.3 },
		sounds = { { 0.75, "cloth" }, { 1.35, "grip" } } },
	-- the left hand takes a new hold
	regrip = { len = 2,
		{ 0 }, P(0.4, { 12.3, 6, -10.8 }, { 0.38, 0.24, 0.89 }, { lo = 1 }), P(0.85, { 12.2, 5.8, -10.8 }, { 0.36, 0.22, 0.9 }, { l = -4.6, lo = 1 }),
		P(1.15, { 12.3, 5.9, -10.7 }, { 0.37, 0.24, 0.89 }, { l = -4.4, lo = 0.2 }), P(1.6, { 12.5, 6, -10.6 }, { 0.4, 0.26, 0.88 }, { l = -7.2, lo = 0.3 }), { 2 },
		sounds = { { 0.45, "cloth" }, { 1.5, "grip" } } },
	-- the head sinks to the floor and comes up again
	sink = { len = 6.6,
		{ 0 }, P(1.3, { 12, 7, -13.5 }, { 0.9, 0.4, -0.1 }, { lean = 4 }), P(2.1, { 11.4, 7, -14.6 }, { 0.8, 0.4, -0.45 }, { lean = 5 }),
		P(4.4, { 11.2, 7.2, -14.8 }, { 0.78, 0.44, -0.44 }, { lean = 5 }), P(5.4, { 12.4, 6.6, -12 }, { 0.86, 0.34, 0.38 }, { lean = 2, drop = 0.6 }), { 6.6 },
		sounds = { { 0.3, "cloth" }, { 4.7, "cloth" } } },
	-- turned once in the hands
	turn = { len = 2.6,
		{ 0 }, P(0.8, { 12.4, 6, -10 }, { 0.36, 0.24, 0.9 }, { roll = 70, ro = 0.5, lo = 0.5 }), P(1.7, { 12.6, 6, -10.8 }, { 0.42, 0.27, 0.86 }, { roll = 180, ro = 0.4, lo = 0.4 }), { 2.6, roll = 180 },
		sounds = { { 0.6, "cloth" } } },
}
local ABOUT_LIST = { "shoulder", "heft", "regrip", "sink", "turn", "heft", "regrip" }

-- looked over (hg_inspect): along its length, the head up close and slapped, whirled
-- round once beside the arm and thrown onto the shoulder
local LOOK = { len = 8.6,
	{ 0 },
	P(0.75, { 13.5, 8, -7.5 }, { 0.2, -0.82, 0.54 }, { l = 12, lo = 0.3 }),
	P(1.35, { 13.5, 8.5, -5.5 }, { 0.24, -0.97, 0.06 }, { l = 14, lean = -1 }),
	P(2.2, { 13.2, 8.5, -5.2 }, { 0.22, -0.97, 0.1 }, { l = 14, roll = 95, ro = 0.5 }),
	P(2.9, { 12.8, 8, -7.5 }, { 0.28, -0.84, 0.47 }, { l = 13, roll = 180, ro = 0.4 }),
	P(3.35, { 12.5, 7.5, -9 }, { 0.36, -0.7, 0.62 }, { l = 13.5, roll = 180, lw = 0.9 }),
	-- the flat of the hand on the head of it, twice
	P(3.7, { 12.5, 7.5, -9 }, { 0.36, -0.7, 0.62 }, { l = 15, roll = 180, lw = 0 }),
	P(4.5, { 12.6, 7.6, -9.4 }, { 0.4, -0.66, 0.63 }, { l = 15, roll = 180, lw = 0 }),
	P(4.95, { 12.4, 9, -8.5 }, { 0.3, -0.2, 0.93 }, { l = BUTT, roll = 180, lw = 0 }),
	-- down past the leg, up behind, over and round again
	P(5.3, { 12, 10.5, -8 }, { 0.2, 0.1, 0.97 }, { roll = 180, lw = 0, ro = 0.3, tw = -4 }),
	P(5.55, { 12.4, 11, -7.6 }, { 0.2, 0.1, 0.97 }, { roll = 180, lw = 0, spin = 90, ro = 0.8, tw = -5 }),
	P(5.75, { 12.6, 11, -7 }, { 0.2, 0.1, 0.97 }, { roll = 180, lw = 0, spin = 200, ro = 0.9, tw = -5 }),
	P(5.95, { 12.4, 10.6, -7 }, { 0.2, 0.1, 0.97 }, { roll = 180, lw = 0, spin = 310, ro = 0.8, tw = -3 }),
	P(6.15, { 12, 9.6, -8.4 }, { 0.15, 0.15, 0.98 }, { roll = 180, lw = 0.1, spin = 360, drop = 0.6 }),
	P(6.6, { 8, 8.2, -10.6 }, { -0.62, 0.12, 0.77 }, { roll = 180, spin = 360, lw = 1 }),
	P(6.85, { 6.6, 8, -11.9 }, { -0.87, 0.03, 0.49 }, { roll = 180, spin = 360, drop = 0.8, lean = -2 }),
	P(7.7, { 6.7, 8, -11.7 }, { -0.86, 0.04, 0.5 }, { roll = 180, spin = 360, lean = -3 }),
	{ 8.6, roll = 180, spin = 360 },
	slaps = { 3.95, 4.3 },
	sounds = { { 0.1, "cloth" }, { 1.7, "cloth" }, { 3.98, "slap" }, { 4.33, "slap" }, { 5.45, "swish" }, { 5.8, "swish" }, { 6.15, "grip" }, { 6.82, "cloth" }, { 7.8, "cloth" } } }
M.LookLength = LOOK.len

local SOUND = {
	cloth = function() return "player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 0.38, math.random(92, 108) end,
	grip = function() return "physics/flesh/flesh_impact_hard" .. math.random(6) .. ".wav", 0.12, math.random(108, 122) end,
	slap = function() return "physics/metal/metal_solid_impact_soft" .. math.random(3) .. ".wav", 0.3, math.random(86, 98) end,
	swish = function() return "weapons/iceaxe/iceaxe_swing1.wav", 0.24, math.random(74, 84) end,
}
local function Sound(wep, st, list, t)
	for i, s in ipairs(list or {}) do
		if (st.heard or 0) < i and t >= s[1] then
			st.heard = i
			local name, vol, pitch = SOUND[s[2]]()
			sound.Play(name, wep:GetPos() + Vector(0, 0, 44), 60, pitch, vol)
		end
	end
end

---------------------------------------------------------------------------
-- curves
---------------------------------------------------------------------------
local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
M.Smooth = Smooth

-- one unbroken movement through all the keys
local function Along(keys, t, out)
	local n = #keys
	out = out or {}
	if t <= keys[1].t then for j = 1, N do out[j] = keys[1][j] end return out end
	if t >= keys[n].t then for j = 1, N do out[j] = keys[n][j] end return out end
	local i = 1
	while keys[i + 1].t < t do i = i + 1 end
	local a, b = keys[i], keys[i + 1]
	local z, y = keys[i - 1], keys[i + 2]
	local h = b.t - a.t
	local x = (t - a.t) / h
	local x2, x3 = x * x, x * x * x
	local h00, h10, h01, h11 = 2 * x3 - 3 * x2 + 1, x3 - 2 * x2 + x, 3 * x2 - 2 * x3, x3 - x2
	for j = 1, N do
		local s = ((b[j] or 0) - (a[j] or 0)) / h
		-- the speed at each key: between that of its two neighbours, none where it turns back
		local function Slope(p, q, d1, d2)
			if p * q <= 0 then return 0 end
			return (d1 + d2) * p * q / (d2 * p + d1 * q)
		end
		local m0 = z and Slope((a[j] - z[j]) / (a.t - z.t), s, a.t - z.t, h) or s
		local m1 = y and Slope(s, (y[j] - b[j]) / (y.t - b.t), h, y.t - b.t) or 0
		out[j] = h00 * a[j] + h10 * h * m0 + h01 * b[j] + h11 * h * m1
	end
	return out
end

local function Mix(a, b, w, out)
	out = out or {}
	if w <= 0 then for j = 1, N do out[j] = a[j] end return out end
	if w >= 1 then for j = 1, N do out[j] = b[j] end return out end
	for j = 1, N do
		if j == ROLL or j == SPIN then out[j] = a[j] + math.NormalizeAngle(b[j] - a[j]) * w
		else out[j] = a[j] + (b[j] - a[j]) * w end
	end
	return out
end

-- keys without a place of their own are where it is held anyway
local function Fill(def, base)
	local keys = {}
	for i, k in ipairs(def) do
		if k.t then keys[i] = k else
			local q = {}
			for j = 1, N do q[j] = base[j] end
			q.t, q[ROLL], q[SPIN] = k[1], k.roll or 0, k.spin or 0
			keys[i] = q
		end
	end
	return keys
end

---------------------------------------------------------------------------
-- when it is ours to pose
---------------------------------------------------------------------------
function M.Posed(wep, owner)
	owner = owner or wep:GetOwner()
	if not IsValid(owner) or not owner:IsPlayer() or not owner:Alive() then return false end
	if hg.GetCurrentCharacter(owner) ~= owner or owner:InVehicle() or owner.suiciding or hg.ArmLimp(owner, "R") then return false end
	if (wep.hgTossHand or 0) > CurTime() or owner:GetNWFloat("MH_Kill", 0) > CurTime() then return false end
	return owner:GetActiveWeapon() == wep or wep.hgDraw ~= nil
end

local function LeftFree(ply)
	if (ply:GetTable().ChatGestureWeight or 0) >= 0.1 or not hg.CanUseLeftHand(ply) then return false end
	local org = ply.organism
	return not (org and org.larmamputated)
end

---------------------------------------------------------------------------
-- what is going on: one thing at a time on top of how it is held
---------------------------------------------------------------------------
local function State(wep)
	local st = wep.mcSt
	local now, frame = CurTime(), FrameNumber()
	if st and (now - st.at > 0.5 and frame - st.frame > 3 or now < st.at - 1) then st = nil end
	if not st then
		st = { at = now, frame = frame, w = { sprint = 0, block = 0, kick = 0, wall = 0, walk = 0 }, step = math.Rand(0, 6), seed = math.Rand(0, 100), calm = now }
		wep.mcSt = st
	end
	return st
end

-- a swing starts (weapon_hg_mace.lua PlayAnim, on every client that sees it).
-- hit: seconds until it is on what it hits; len: until it is over
function M.Swing(wep, dir, full, hit, len)
	local st = State(wep)
	st.act = { kind = "swing", keys = full and FULL[dir] or SWING[dir] or SWING[1], dir = dir, full = full, t = 0, hit = hit, len = math.max(len, hit + 0.3) }
	st.look, st.about, st.calm = nil, nil, CurTime()
end

function M.Bash(wep, hit, len)
	local st = State(wep)
	st.act = { kind = "bash", keys = BASH, t = 0, hit = hit, len = math.max(len, hit + 0.3) }
	st.look, st.about, st.calm = nil, nil, CurTime()
end

function M.Stop(wep)
	local st = wep.mcSt
	if st and st.act then st.act = nil end
end

-- it landed (your own client): bites and goes on, or jumps back off something hard
function M.Struck(wep, soft, thrown)
	local act = wep.mcSt and wep.mcSt.act
	if not act or act.hold then return end
	local pow = act.full and 1.4 or 1
	if soft then
		act.hold = 0.05 + 0.045 * pow
	else
		act.hold, act.back = thrown and 0.03 or 0.06, thrown and 0.3 or 0.2
	end
	wep.hgStopAt, wep.hgStopPow = CurTime() + math.max(act.hit - act.t, 0) * 0.2, pow * (soft and 0.8 or 1.35)
	util.ScreenShake(wep:GetPos(), (soft and 2 or 3.5) + 2.5 * pow, 24, 0.24, 60)
end

-- 0..2 through the attack
-- (not even in time: drawn back, a moment of rest, then faster and faster, cl_melee_body.lua)
local function Phase(act)
	return hg.MeleeBody.Warp(act.t < act.hit and act.t / act.hit or 1 + (act.t - act.hit) / (act.len - act.hit), act.full)
end

local function Advance(act, dt)
	if act.hold then
		-- the blow counts from the moment it can land: the picture catches up at once
		if act.t < act.hit and not act.stopped then
			act.t = math.min(act.t + dt * 5, act.hit)
			return
		end
		act.stopped = true
		if act.hold > 0 then act.hold = act.hold - dt act.t = act.t + dt * 0.06 return end
		if act.back then
			act.back = act.back - dt
			act.t = math.max(act.t - dt * 0.85, 0)
			if act.back <= 0 then act.over = true end
			return
		end
	end
	act.t = act.t + dt
	if act.t >= act.len then act.over = true end
end

---------------------------------------------------------------------------
-- how it is held: standing, walking, running, guarding, in front of a wall
---------------------------------------------------------------------------
local base, sum = {}, {}
local function Held(wep, ply, st, dt)
	local now = CurTime()
	local vel = ply:GetVelocity()
	local speed = vel:Length2D()
	local ground = ply:OnGround()
	local w = st.w
	local function Go(name, want, rate) w[name] = Lerp(1 - math.exp(-dt * rate), w[name], want) end
	Go("sprint", wep:IsSprinting() and speed > 120 and not wep:GetBlocking() and 1 or 0, 7)
	Go("block", wep:GetBlocking() and 1 or 0, 15)
	Go("kick", ply:GetNWFloat("InLegKick", 0) > now and 1 or 0, 12)
	Go("walk", ground and math.Clamp(speed / 160, 0, 1.4) or 0, 6)
	local tr = hg.eyeTrace(ply, 36, ply)
	Go("wall", tr and tr.Hit and not wep:IsEntSoft(tr.Entity) and math.Clamp(1.15 - tr.Fraction * 1.3, 0, 1) or 0, 9)
	st.step = st.step + dt * (ground and math.Clamp(speed, 0, 320) or 0) * 0.052

	for j = 1, N do base[j] = STAND.idle[j] end
	Mix(base, STAND.wall, w.wall, base)
	Mix(base, STAND.sprint, w.sprint, base)
	Mix(base, STAND.kick, w.kick, base)
	Mix(base, STAND.block, w.block, base)

	-- breath: slow waves that never fall together again, so it has no loop to see
	local s = st.seed
	local tired = math.Clamp(1 - ((ply.organism and ply.organism.stamina and ply.organism.stamina[1] or 180) - 40) / 140, 0, 1)
	local b = 1 + 1.3 * tired
	local quick = 1 + 0.7 * tired
	st.breath = (st.breath or 0) + dt * quick
	local t = st.breath
	local still = 1 - 0.55 * w.block
	base[3] = base[3] + (math.sin(t * 1.55 + s) * 0.3 + math.sin(t * 0.61 + s * 2) * 0.22) * b * still
	base[2] = base[2] + (math.sin(t * 0.47 + s * 1.7) * 0.24 + math.sin(t * 0.83 + s) * 0.12) * still
	base[1] = base[1] + math.sin(t * 0.39 + s * 0.6) * 0.18 * still
	base[4] = base[4] + (math.sin(t * 1.55 + s - 0.7) * 0.012 + math.sin(t * 0.53 + s * 3) * 0.03) * b * still
	base[5] = base[5] + (math.sin(t * 0.71 + s * 1.3) * 0.032 + math.sin(t * 0.29 + s) * 0.03) * still
	-- steps: it swings a little behind the hands
	local walk, run = w.walk * (1 - w.sprint) * (1 - 0.5 * w.block), w.sprint
	local p = st.step
	base[2] = base[2] + math.sin(p) * (0.55 * walk + 1.5 * run)
	base[3] = base[3] - math.abs(math.cos(p)) * (0.7 * walk + 1.5 * run) + 0.35 * walk + 0.75 * run
	base[1] = base[1] + math.sin(p + 0.6) * 0.9 * run
	base[5] = base[5] + math.sin(p - 0.8) * (0.03 * walk + 0.05 * run)
	base[4] = base[4] + math.cos(p * 2 - 0.9) * (0.022 * walk + 0.05 * run)
	base[9] = base[9] + math.sin(p) * 3 * run
	-- thrown up and down by jumps, held back by speed
	st.lag = st.lag or Vector()
	local ey = Angle(0, ply:EyeAngles().y, 0)
	local want = Vector(math.Clamp(vel:Dot(ey:Forward()) / 300, -1, 1), math.Clamp(vel:Dot(ey:Right()) / 300, -1, 1), math.Clamp(vel.z / 300, -1.4, 1.2))
	st.lag = LerpVector(1 - math.exp(-dt * 7), st.lag, want)
	base[1] = base[1] - st.lag.x * 0.7
	base[2] = base[2] - st.lag.y * 0.7
	base[3] = base[3] - st.lag.z * 2.2
	base[4] = base[4] - st.lag.x * 0.05
	base[5] = base[5] - st.lag.y * 0.07

	-- hit on the guard: knocked back into you, or pushed out to meet a blow (a parry)
	local at = wep.hgBlockAt
	if at then
		local tb, tier = now - at, wep.hgBlockTier or 1
		local time = ({ 0.45, 0.4, 0.5, 0.45, 0.7, 0.9 })[tier] or 0.45
		if tb > time or tb < 0 then wep.hgBlockAt = nil else
			local k = math.min(tb / 0.035, 1) * (1 - tb / time) ^ 2
			local side = wep.hgBlockSide or 1
			local back = ({ 3.4, 2.4, -4.5, 3, 5, 6 })[tier] or 3
			local down = ({ 1.2, 0.5, -1, 0.3, 4, 7 })[tier] or 1
			local twist = ({ 0.16, 0.1, 0.4, 0.24, 0.5, 0.8 })[tier] or 0.2
			local ring = math.sin(tb * 80) * k * 0.035
			base[1] = base[1] - back * k
			base[3] = base[3] - down * k
			base[5] = base[5] + side * twist * k + ring
			base[6] = base[6] - twist * 0.5 * k + ring
			base[10] = base[10] - back * 1.6 * k
			base[11] = base[11] + math.abs(back) * 0.4 * k
		end
	end
	return base
end

---------------------------------------------------------------------------
-- all of it together
---------------------------------------------------------------------------
local function Charge(wep)
	local CH = hg.MeleeCharge
	if not CH or not CH.Read then return end
	local kind, start = CH.Read(wep)
	if kind == 0 then return end
	local prof = CH.GetProfile(wep)
	return prof and math.Clamp((CurTime() - start) / prof.wind, 0, 1), CurTime() - start
end

local target, testKeys = {}, nil
local function Target(wep, ply, st, dt)
	local now = CurTime()
	local held = Held(wep, ply, st, dt)
	local token, over = "held", 0.3
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local out = target
	for j = 1, N do out[j] = held[j] end

	if M.Test and ply == LocalPlayer() then
		for j = 1, N do out[j] = M.Test[j] end
		return out, "test", 0.2
	end

	local draw = wep.hgDraw
	wep.hgDrawHide = nil
	if draw then
		local x = (now - draw.at) / draw.dur
		if x >= 1 or x < -2 then
			if not draw.away then wep.hgDraw = nil end
			wep.hgDrawHide = draw.away or nil
		else
			x = math.max(x, 0)
			local at = draw.away and 1 - x or x
			-- quick there, slower where it is taken hold of
			local pose = Along(DRAW, at, sum)
			local w = draw.away and Smooth(x / 0.25) or 1 - Smooth((x - 0.86) / 0.14)
			Mix(held, pose, w, out)
			wep.hgDrawHide = at < 0.36 or nil
			st.act = nil
			return out, draw.away and "away" or "draw", 0.12
		end
	end

	local act = st.act
	if act then
		Advance(act, dt)
		if act.over then
			st.act, act = nil, nil
			over = 0.36
		end
	end
	if act then
		st.calm = now
		local ph = Phase(act)
		local pose = Along(act.keys, ph, sum)
		local MB = hg.MeleeBody
		if act.kind == "swing" then MB.Whip(Along, act.keys, ph, pose, 4, 5, 6) end
		local kind = act.kind == "bash" and MB.STAB or not act.full and act.dir == M.LOW and MB.LOWLEFT or act.dir
		st.bodyTo = { kind, act.full and ph < 1 and 0.5 + 0.5 * ph or ph, act.full and 1.05 or 0.74 }
		local w = 1
		if not act.full then w = Smooth(ph / 0.3) end
		w = w * (1 - Smooth((ph - 1.5) / 0.5))
		if own and act.full then
			local o, k = WIND[act.dir].own, 1 - Smooth(ph / 0.7)
			for j = 1, 3 do pose[j] = pose[j] + o[j] * k end
		end
		return Mix(held, pose, w, out), act, act.full and act.hit * 0.45 or 0.12
	end

	local x, since = Charge(wep)
	if x then
		st.calm = now
		local dir = math.Clamp(wep.GetSwingDir and wep:GetSwingDir() or 3, 1, 4)
		local def = WIND[dir]
		local pose = Mix(def[1], def[1], 0, sum)
		if own then for j = 1, 3 do pose[j] = pose[j] + def.own[j] end end
		-- the weight of it: sinks a little further, sways, and begins to shake
		local k = Smooth(x)
		pose[3] = pose[3] + math.sin(now * 1.7 + st.seed) * 0.35
		pose[5] = pose[5] + math.sin(now * 1.1 + st.seed) * 0.03
		pose[4] = pose[4] - 0.08 * k
		local sh = k * k * 0.013
		for j = 4, 6 do pose[j] = pose[j] + (math.sin(now * (31 + j * 3)) + math.sin(now * (23 + j * 5) + j)) * sh end
		pose[2] = pose[2] + math.sin(now * 37) * sh * 4
		-- most of the way at once, the last of it slowly
		local w = Smooth(math.min(x * 1.35, 1)) * 0.9 + 0.1 * k
		st.bodyTo = { dir, 0.5 * w, 0.9 + 0.3 * k }
		return Mix(held, pose, w, out), "wind" .. dir, 0.3
	end

	-- looked over
	local looking = (wep.inspect or 0) > now
	if looking and st.lookAt ~= wep.inspect and not (st.look and st.look.t < 4) then
		st.lookAt = wep.inspect
		st.look = { t = 0 }
	end
	local busy = wep:GetBlocking() or st.w.sprint > 0.4 or st.w.kick > 0.3 or (wep:GetLastAttack() + 0.2 > now)
	local look = st.look
	if look then
		look.t = look.t + dt
		if (not looking or busy) and not look.out then look.out = look.t if busy then wep.inspect = nil end end
		if look.t >= LOOK.len or look.out and look.t > look.out + 0.3 then
			if look.t >= LOOK.len then wep.inspect = nil end
			st.look, look = nil, nil
			token, over = "held", 0.3
		else
			st.calm = now
			look.keys = look.keys or Fill(LOOK, held)
			local pose = Along(look.keys, look.t, sum)
			local w = Smooth(look.t / 0.3) * (1 - Smooth((look.t - LOOK.len + 0.7) / 0.7))
			if look.out then w = w * (1 - Smooth((look.t - look.out) / 0.3)) else Sound(wep, look, LOOK.sounds, look.t) end
			look.w = w
			return Mix(held, pose, w, out), look, 0.15
		end
	end

	-- standing about
	if busy or st.w.walk > 0.25 or st.w.wall > 0.35 or not ply:OnGround() then st.calm = now end
	local ab = st.about
	if ab then
		ab.t = ab.t + dt
		if now == st.calm and not ab.out then ab.out = ab.t end
		if ab.t >= ab.def.len or ab.out and ab.t > ab.out + 0.45 then
			st.about, ab = nil, nil
			st.nextAbout = now + math.Rand(6, 15)
		else
			local pose = Along(ab.keys, ab.t, sum)
			local gap = math.min(ab.def.gap or 0.6, ab.def.len * 0.3)
			local w = Smooth(ab.t / gap) * (1 - Smooth((ab.t - ab.def.len + gap) / gap))
			if ab.out then w = w * (1 - Smooth((ab.t - ab.out) / 0.45)) else Sound(wep, ab, ab.def.sounds, ab.t) end
			return Mix(held, pose, w, out), ab, 0.15
		end
	elseif now - st.calm > 4 and now > (st.nextAbout or 0) then
		-- never the same one twice running
		local name = ABOUT_LIST[math.random(#ABOUT_LIST)]
		if name ~= st.lastAbout then
			st.lastAbout = name
			st.about = { t = 0, def = ABOUT[name], keys = Fill(ABOUT[name], held) }
		end
	end
	return out, token, over
end

-- what is shown: whatever begins, begins from where the hands are
local function Show(wep, ply)
	local st = State(wep)
	local now, frame = CurTime(), FrameNumber()
	if st.shown and st.frame == frame then return st.shown, st end
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.frame = now, frame
	st.bodyTo = nil
	local pose, token, over = Target(wep, ply, st, dt)
	local bt = st.bodyTo
	hg.MeleeBody.Follow(st, bt and bt[1], bt and bt[2], bt and bt[3], dt)
	if token ~= st.token then
		if st.shown and st.token ~= nil then
			st.off, st.offAt, st.offLen = {}, now, over
			for j = 1, N do
				local d = st.shown[j] - pose[j]
				if j == ROLL or j == SPIN then d = math.NormalizeAngle(d) end
				st.off[j] = d
			end
		end
		st.token = token
	end
	local shown = st.shown or {}
	st.shown = shown
	local k = st.off and 1 - Smooth((now - st.offAt) / st.offLen) or 0
	if k <= 0 then st.off = nil end
	for j = 1, N do shown[j] = pose[j] + (st.off and st.off[j] * k or 0) end
	-- the shudder after it struck something
	local at = wep.hgStopAt
	if at then
		local t = now - at
		if t > 0.5 or t < -0.5 then wep.hgStopAt = nil elseif t >= 0 then
			local p = (wep.hgStopPow or 1) * math.exp(-t * 11)
			shown[1] = shown[1] - 0.7 * p * math.exp(-t * 6)
			shown[5] = shown[5] + math.sin(t * 78) * 0.045 * p
			shown[6] = shown[6] + math.sin(t * 92 + 0.6) * 0.05 * p
		end
	end
	local l = math.sqrt(shown[4] ^ 2 + shown[5] ^ 2 + shown[6] ^ 2)
	if l > 0.05 then shown[4], shown[5], shown[6] = shown[4] / l, shown[5] / l, shown[6] / l end
	return shown, st
end

-- lean, twist, drop for hg.BodyDip (cl_item_hands.lua)
function M.Body(wep)
	local st = wep.mcSt
	local s = st and st.shown
	if not s or CurTime() - st.at > 0.2 then return end
	-- (how it is held, and the blow over that)
	local q = 1 - (st.bw or 0)
	if not st.body then return s[10], s[9], s[11], s[RL], s[ST], 0 end
	local l, t, d, r, f, n, x = hg.MeleeBody.Give(st.body, 1)
	return l + s[10] * q, t + s[9] * q, d + s[11] * q, r + s[RL] * q, f + s[ST] * q, n, x
end

---------------------------------------------------------------------------
-- onto the arms
---------------------------------------------------------------------------
local ARM = 22.6 -- from the shoulder to the middle of the palm, the elbow still bent

-- a hand closed round the shaft at `at`. d: towards the head of the mace
-- e: where the striking side of it faces, the fingers point there
local function Hold(ply, fr, side, at, d, left, e)
	H = H or hg.FracHands
	local s = side == "R" and 1 or -1
	local shoulder = fr[side]
	-- the elbow hangs; for a hand up high it comes up in front
	local high = math.Clamp((at.z - shoulder.z + 3) / 13, 0, 1)
	local pole = shoulder + fr.right * (s * Lerp(high, 10, 9)) + fr.up * Lerp(high, -15, -1) + fr.fwd * Lerp(high, -3, 12)
	H.Pole(ply, side, pole)
	local elbow = H.Elbow(ply, shoulder, pole, at)
	local fore = at - elbow
	fore:Normalize()
	-- the fingers go on where the forearm points, as far as they can across the shaft; what
	-- the forearm doesn't settle: thumbs towards the head, palms facing each other
	local inward = left * s
	local hint = e or s == 1 and inward:Cross(d) or d:Cross(inward)
	local f = fore * (e and 0.75 or 1) + hint * (e and 0.8 or 0.55)
	f = f - d * f:Dot(d)
	if f:LengthSqr() < 0.0004 then f = hint - d * hint:Dot(d) end
	f:Normalize()
	local n = s == 1 and d:Cross(f) or f:Cross(d)
	-- a fist sits a little slanted on a shaft
	local by = math.Clamp(math.deg(math.atan2(fore:Dot(d), math.max(fore:Dot(f), 0.05))), -20, 32)
	f = f * math.cos(math.rad(by)) + d * math.sin(math.rad(by))
	local ang = H.PalmAngle(f, n)
	ang = H.Bend(fore, ang, 62, 42)
	return H.WristFor(at - ang:Right() * 0.62, ang), ang
end

local CLOSED = { -42, -62, -44 }
local function Fingers(ply, side, open, w)
	H = H or hg.FracHands
	open = math.Clamp(open, 0, 1)
	H.Fingers(ply, side, { Lerp(open, CLOSED[1], -16), Lerp(open, CLOSED[2], -24), Lerp(open, CLOSED[3], -14), w = w, tuck = 0.75 * (1 - open) })
end

-- the other big ones are swung with this as well (cl_heavy_swing.lua)
M.Kit = { N = N, WIND = WIND, SWING = SWING, FULL = FULL, Along = Along, Hold = Hold, Fingers = Fingers, LeftFree = LeftFree, ARM = ARM, RL = RL, ST = ST, CL = CL }

-- hands and mace for this frame (called from cl_tpik.lua by way of SWEP:FracHold)
function M.Hands(wep, ply, ent)
	H = H or hg.FracHands
	if ent ~= ply then return end
	local fr = H.Frame(ply)
	if not fr then return end
	local s, st = Show(wep, ply)

	local tr = hg.eyeTrace(ply, 36, ply)
	if not tr then return end
	local eye, ea = tr.StartPos, Angle(ply:EyeAngles())
	ea.r = 0
	ea.p = math.Clamp(ea.p, -65, 58) * (1 - math.Clamp(s[8 + 8], 0, 1))
	local f, r, u = ea:Forward(), ea:Right(), ea:Up()
	-- looking round, it comes along a little late
	if ply == LocalPlayer() and hg.InOwnEyes and hg.InOwnEyes(ply) and angle_difference then
		st.sway = st.sway or Angle()
		local a = angle_difference
		eye = eye + r * math.Clamp(a.y * 1.6, -2, 2) + u * math.Clamp(a.p * 1.6, -2, 2)
		local turn = Angle(math.Clamp(a.p * 4, -7, 7), math.Clamp(a.y * 4, -7, 7), 0)
		local _, ang = LocalToWorld(vector_origin, turn, vector_origin, ea)
		f, r, u = ang:Forward(), ang:Right(), ang:Up()
	end

	local at = eye + f * s[1] + r * s[2] + u * s[3]
	local d = f * s[4] + r * s[5] + u * s[6]
	d:Normalize()

	-- both hands have to get there: the whole of it comes nearer otherwise
	local lw = math.Clamp(s[8], 0, 1)
	st.left = math.Approach(st.left or 1, LeftFree(ply) and 1 or 0, FrameTime() / 0.22)
	lw = lw * Smooth(st.left)
	for _ = 1, 3 do
		local o = at - fr.R
		local len = o:Length()
		if len > ARM then at = at - o * ((len - ARM) / len) end
		if lw > 0.3 then
			o = at + d * s[7] - fr.L
			len = o:Length()
			if len > ARM then at = at - o * ((len - ARM) / len * lw * 0.85) end
		end
	end

	local left = r * -1
	local pos, ang = Hold(ply, fr, "R", at, d, left)
	ply.lerp_rh = 1
	H.Place(ply, wep, "R", pos, ang, 1)
	Fingers(ply, "R", s[8 + 6], 1)

	-- the mace, as that hand holds it
	local up = ang:Right()
	local shaft = Angle(0, 0, 0)
	shaft = d:AngleEx(up)
	shaft:RotateAroundAxis(d, s[ROLL])
	local spin = s[SPIN] % 360
	if spin ~= 0 then shaft:RotateAroundAxis(up, spin) end
	local axis = shaft:Forward()
	local world, own = Matrix(), Matrix()
	world:SetAngles(shaft)
	own:SetAngles(TURNED)
	local ma = (world * own:GetInverseTR()):GetAngles()
	local mp = at - axis * GRIP - LocalToWorld(SHAFT, angle_zero, vector_origin, ma)
	st.relPos, st.relAng = WorldToLocal(mp, ma, pos, ang)
	st.head = at + axis * (HEAD - GRIP)

	-- the left hand: on the shaft, off on its own, or slapping the head of it
	local lat = at + d * s[7]
	local look = st.look
	local slap = 0
	if look then
		for _, t in ipairs(LOOK.slaps) do
			slap = math.max(slap, 1 - math.Clamp(math.abs(look.t - t) / 0.13, 0, 1))
		end
		local on = Smooth((look.t - 3.4) / 0.3) * (1 - Smooth((look.t - 4.45) / 0.45)) * (look.w or 0) * Smooth(st.left)
		if on > 0.01 then
			local n = r - u * 0.25 + f * 0.15 -- facing the head, from the left
			n:Normalize()
			local la = H.PalmAngle((f * 0.55 + u * 0.8):GetNormalized(), n)
			local palm = st.head - n * (3.1 + 5 * (1 - Smooth(slap)))
			palm = H.Reach(fr, "L", palm, ARM)
			H.ElbowOut(ply, fr, "L", 9, 14, 2)
			ply.lerp_lh = 1
			H.Place(ply, wep, "L", H.WristFor(palm, la), la, math.max(on, lw))
			H.Fingers(ply, "L", { -8, -12, -8, w = on })
			wep.lhandik = true
			return
		end
	end
	if lw > 0.01 then
		local lp, la = Hold(ply, fr, "L", lat, d, left)
		-- it slides along with the fingers off the shaft
		local open = s[8 + 7]
		if open > 0 then lp = lp - la:Right() * (0.7 * open) end
		ply.lerp_lh = 1
		H.Place(ply, wep, "L", lp, la, lw)
		Fingers(ply, "L", math.max(open, 1 - lw), lw)
		wep.lhandik = true
	else
		wep.lhandik = false
	end
end

---------------------------------------------------------------------------
-- drawn in the hand that really holds it
---------------------------------------------------------------------------
function M.Draw(wep, owner)
	local st = wep.mcSt
	if not st or not st.relPos then return end
	local model = wep:GetWM()
	if not IsValid(model) then return end
	if model:GetModel() ~= MODEL then
		model:SetModel(MODEL)
		model:SetSequence(0)
		wep.mcOwnModel = true
	end
	-- it has a second material that does not exist, and what was painted away on the other model must not be missing here
	if wep.mcPainted ~= model or model:GetSubMaterial(1) == "" then
		wep.mcPainted = model
		model:SetSubMaterial()
		model:SetSubMaterial(1, "NULL")
		model:SetLOD(0)
	end
	if wep.hgDrawHide then return end
	local b = owner:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = b and owner:GetBoneMatrix(b)
	if not m then return end
	local pos, ang = LocalToWorld(st.relPos, st.relAng, m:GetTranslation(), m:GetAngles())
	model:SetModelScale(1)
	model:SetRenderOrigin(pos)
	model:SetRenderAngles(ang)
	model:SetPos(pos)
	model:SetAngles(ang)
	model:SetupBones()
	model:DrawModel()
	st.drawnPos, st.drawnAng = pos, ang
	if wep:WaterLevel() > 0 then ClearDecalToEnt(model, wep:EntIndex()) end
end

-- a point on it for the lines of the read-out: k from the hand to its end
function M.Point(wep, k)
	local st = wep.mcSt
	if not st or not st.drawnPos or not st.look then return end
	return (LocalToWorld(SHAFT + ALONG * Lerp(math.Clamp(k or 0.5, 0, 1), GRIP, HEAD + 4), angle_zero, st.drawnPos, st.drawnAng))
end

-- your eyes go a little with the head of it
function M.View(wep, eyeAng)
	local st = wep.mcSt
	local s = st and st.shown
	if not s then return end
	local y, z = s[2] + s[5] * 21, s[3] + s[6] * 21
	local oy, oz = st.vy or y, st.vz or z
	st.vy, st.vz = y, z
	local dy, dz = math.Clamp(y - oy, -12, 12), math.Clamp(z - oz, -12, 12)
	local k = st.act and 0.05 or 0.022
	ViewPunch(Angle(-dz * k, -dy * k, dy * k * 0.4))
end

concommand.Add("mace_pose_test", function(_, _, args)
	local name = args[1] or "off"
	M.Test = STAND[name]
	for i, n in ipairs(M.NAMES) do
		if name == n then M.Test = WIND[i][1] end
	end
	-- a moment of a swing: right 0.8, full_low 1.2, bash 1, look 3.9, shoulder 3
	local t = tonumber(args[2])
	if t then
		for i, n in ipairs(M.NAMES) do
			if name == n and SWING[i] then M.Test = Along(SWING[i], t) end
			if name == "full_" .. n then M.Test = Along(FULL[i], t) end
		end
		if name == "bash" then M.Test = Along(BASH, t) end
		if name == "draw" then M.Test = Along(DRAW, t) end
		if name == "look" then M.Test = Along(Fill(LOOK, STAND.idle), t) end
		if ABOUT[name] then M.Test = Along(Fill(ABOUT[name], STAND.idle), t) end
	end
end)

-- which of the small things to do now (for a look at each)
concommand.Add("mace_about_test", function(_, _, args)
	local wep = LocalPlayer():GetActiveWeapon()
	local st = IsValid(wep) and wep.mcSt
	if st and ABOUT[args[1]] then st.about = { t = 0, def = ABOUT[args[1]], keys = Fill(ABOUT[args[1]], STAND.idle) } st.calm = CurTime() - 5 end
end)