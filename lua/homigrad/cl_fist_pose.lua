-- Where bare fists are, on every frame: the guard, the block, the four punches,
-- the right hook and the push (weapon_hands_sh.lua). Every position is measured
-- from the eyes, so nothing can pass through the face: no wrist or knuckle comes
-- nearer than about eight units to them.
--
-- Units are written for either hand: { forward, outward, up }, outward being away
-- from the middle of the body. A pose is one flat list:
--   1-3 wrist    4-6 where the knuckles point    7-9 where the thumb points
--   10-12 where the elbow is drawn to
-- One pose per hand is worked out once a frame; the fingers were read off the arms
-- model once, when they were first needed. No model is animated for it.

hg = hg or {}
local F = {}
local UP = Vector(0, 0, 1)
hg.FistPose = F

-- the guard out of your own eyes: both fists close together low in the middle, backs up and
-- the knuckles leaning in to each other, the forearms coming in from the lower corners
local OWN = {
	L = { 9, 5, -4.7, 0.58, -0.62, 0.5, -0.6, -0.58, -0.04, 2.5, 15, -14.5 },
	R = { 8.6, 5.1, -5.1, 0.58, -0.62, 0.5, -0.64, -0.52, 0.12, 2, 15, -15 },
}
-- where the ways of the blows (below) were measured from: they are led over to the guard
local FROM = {
	L = { 14.2, 5.7, -3.6, 0.4, -0.2, 0.89, -0.68, -0.52, 0.5, 10, 7.5, -20 },
	R = { 11.4, 5.9, -5, 0.36, -0.22, 0.9, -0.7, -0.52, 0.48, 8, 7.8, -20 },
}
-- the way everybody else sees them: nearer to the face
local IDLE = {
	L = { 11.8, 3.9, -5.4, 0.5, -0.46, 0.73, -0.62, -0.58, 0.3, 2, 11, -20 },
	R = { 9.6, 4.2, -6.2, 0.46, -0.48, 0.75, -0.66, -0.54, 0.3, -0.5, 11, -21 },
}
-- covered up: both forearms a wall in front of the face, the rear one tighter
local BLOCK = {
	L = { 8.6, 3.2, -0.6, 0.06, -0.2, 0.98, -0.66, -0.74, 0.02, 5, 8, -19 },
	R = { 6.6, 3.6, -1.6, 0, -0.22, 0.97, -0.66, -0.74, 0, 3, 8, -20 },
}
local OWN_BLOCK = {
	L = { 11.6, 3.5, -2.2, 0.16, -0.2, 0.97, -0.6, -0.8, 0.02, 8, 9, -19 },
	R = { 10, 3.9, -3.2, 0.12, -0.2, 0.97, -0.6, -0.8, 0.02, 6, 9, -20 },
}
-- the hand that is not punching stays home: glued to the cheek, the elbow over the ribs
local CHIN = { 7.2, 4.2, -4.2, 0.22, -0.26, 0.94, -0.72, -0.62, 0.2, 2, 8.5, -21 }
local OWN_CHIN = { 9, 5.6, -4.8, 0.5, -0.5, 0.71, -0.68, -0.56, 0.08, 1.5, 13.5, -15.5 }
-- on the run the fists stay closed and the arms pump, bent at the elbow, each one with the
-- other leg: { drawn back past the ribs, on its way through, up in front of the chest }
local OWN_RUN = {
	{ 3.5, 9, -14.5, 0.86, -0.12, 0.3, -0.15, -0.4, 0.9, -9, 15, -15 },
	{ 8, 7.8, -11.6, 0.8, -0.26, 0.45, -0.3, -0.4, 0.86, -4, 14.5, -18 },
	{ 12, 5.2, -6.8, 0.58, -0.42, 0.68, -0.6, -0.42, 0.62, 2, 13.5, -17 },
}
local RUN = {
	{ -9, 9.8, -18, 0.92, -0.04, -0.12, 0.08, -0.35, 0.93, -22, 12.5, -13 },
	{ 2.5, 8.2, -17, 0.9, -0.2, 0.2, -0.18, -0.38, 0.9, -13, 12, -19 },
	{ 12.6, 4, -8.4, 0.5, -0.34, 0.8, -0.72, -0.4, 0.5, 3, 10, -20 },
}
local TUCK, OWN_TUCK = CHIN, OWN_CHIN
local DOWN = { 5, 8, -17, 0.9, 0, -0.3, 0, -0.6, 0.8, 0, 12, -24 }
-- the uppercut, loaded: the fist low by the ribs, palm up, the elbow behind it
local LOW = { 9, 6.4, -11.5, 0.84, -0.14, 0.5, 0.2, 0.95, 0.2, -4, 10, -21 }
-- the right hook, drawn back: the elbow up and behind, the fist beside the ear
local COCKED = { 9.4, 9.2, -5, 0.55, -0.4, 0.72, -0.55, -0.1, 0.83, -7, 17, -14 }

-- The blows. Every one is a way through space with a time to each place, the hand never
-- stops on it: { seconds, wrist 1-3, knuckles 4-6, thumb 7-9, elbow 10-12 }. It starts from
-- wherever the hand is and ends in the guard. hit: when it lands, the same as on the
-- server (weapon_hands_sh.lua).
-- body: { seconds, twist (+ = right shoulder forward), lean forward, knees, lean to the right }
-- view: { seconds, forward, right, up, pitch (+ = down), yaw (+ = left), roll (+ = right) }
-- The power of all of them comes out of the floor: the hips go first, the shoulder after
-- them, the arm last; the shoulder of the punching side comes up to the chin.
local PUNCH = {
	-- jab: straight off the guard, no swing, turned over in the last third, back on the same line
	{
		hit = 0.12, over = 0.46,
		way = {
			{ 0.035, 13.2, 5.2, -4.6, 0.62, -0.22, 0.74, -0.6, -0.62, 0.45, 4, 11.5, -18 },
			{ 0.085, 17.4, 3.6, -3.3, 0.92, -0.16, 0.3, -0.36, -0.9, 0.24, 7, 12.5, -15 },
			{ 0.12, 21, 1.7, -2.5, 0.99, -0.12, 0.05, -0.08, -0.99, 0.08, 8, 14.5, -11 },
			{ 0.155, 21.7, 1.4, -2.5, 0.99, -0.12, 0.02, -0.06, -0.99, 0.06, 8, 14.8, -10 },
			{ 0.235, 17, 3.7, -4.2, 0.84, -0.18, 0.46, -0.42, -0.86, 0.3, 7, 12, -17 },
			{ 0.33, 13.6, 5.2, -4.9, 0.52, -0.24, 0.82, -0.68, -0.54, 0.48, 6, 11.5, -19.5 },
		},
		body = { { 0.04, 0.3, 1, 0.6, 0 }, { 0.12, -2, 7, 1.8, 2.5 }, { 0.17, -2.1, 7, 1.6, 2.5 }, { 0.32, 0.2, 1, 0.4, 0 } },
		view = { { 0.04, -0.5, 0, -0.2, 0.2, 0.5, -0.4 }, { 0.12, 2.2, 0.35, -0.5, 0.7, -1.6, 1.6 }, { 0.17, 2, 0.3, -0.5, 0.5, -1.4, 1.4 }, { 0.33, -0.2, 0, 0, -0.1, 0.1, -0.2 } },
	},
	-- cross: the back heel turns out, the right hip comes through, the chin goes behind the shoulder
	{
		hit = 0.15, over = 0.56,
		way = {
			{ 0.055, 10, 6, -4.6, 0.55, -0.3, 0.78, -0.62, -0.5, 0.6, -2, 13, -18 },
			{ 0.11, 16, 4.4, -3, 0.93, -0.24, 0.26, -0.42, -0.86, 0.3, 6, 14, -14 },
			{ 0.15, 21.2, 0.8, -2.7, 0.97, -0.22, 0.04, -0.14, -0.98, 0.1, 9, 16.5, -9 },
			{ 0.2, 21.8, -0.7, -3, 0.96, -0.27, 0, -0.12, -0.98, 0.08, 9, 17, -8 },
			{ 0.3, 16.5, 2.4, -5.4, 0.82, -0.26, 0.42, -0.42, -0.84, 0.34, 7, 13.5, -17 },
			{ 0.42, 11.6, 5, -6.2, 0.48, -0.26, 0.84, -0.7, -0.52, 0.48, 4, 12, -20.5 },
		},
		body = { { 0.055, -1.4, -2, 1.6, 1 }, { 0.15, 3.7, 14, 3, -5 }, { 0.21, 3.9, 14, 2.8, -5 }, { 0.44, -0.2, 1, 0.5, 0 } },
		view = { { 0.055, -0.9, 0.5, -0.3, -0.3, -1.6, 1.6 }, { 0.15, 3.6, -0.8, -0.9, 1.7, 3.6, -4.2 }, { 0.21, 3.6, -0.9, -0.9, 1.5, 3.8, -4.4 }, { 0.44, -0.3, 0, 0, -0.2, -0.3, 0.4 } },
	},
	-- lead hook: the weight on the front foot, the elbow comes up level with the fist and stays
	-- bent at a right angle, the whole body turns it across
	{
		hit = 0.17, over = 0.62,
		way = {
			{ 0.07, 11.4, 7.6, -5.4, 0.66, -0.3, 0.68, -0.5, -0.2, 0.84, -2, 15, -14 },
			{ 0.125, 15.6, 9.2, -2.8, 0.78, -0.6, 0.18, -0.16, 0, 0.98, 2, 20, -7 },
			{ 0.17, 17, 1.2, -2.3, 0.22, -0.97, 0.04, -0.1, 0, 0.99, 8, 19, -4 },
			{ 0.225, 16.4, -4.4, -2.7, -0.12, -0.99, -0.02, -0.05, 0.02, 0.99, 10, 17, -4 },
			{ 0.29, 15.6, -4.2, -3.4, -0.1, -0.99, 0.06, -0.12, -0.02, 0.99, 10, 16, -6 },
			-- (back the way it came, in front of the other hand)
			{ 0.38, 16.2, 1.6, -4.4, 0.3, -0.8, 0.5, -0.5, -0.3, 0.8, 7, 15, -12 },
			{ 0.49, 13.4, 4.9, -5, 0.46, -0.28, 0.84, -0.68, -0.52, 0.5, 6, 12, -19 },
		},
		body = { { 0.075, 1.6, 2, 2.6, 4 }, { 0.17, -3, 7, 3, 2 }, { 0.24, -3.1, 6, 2.6, 1 }, { 0.48, 0.2, 1, 0.5, 0 } },
		view = { { 0.075, -0.5, -0.9, -1.1, 0.8, 2.6, -3.2 }, { 0.17, 1.8, 1, -0.7, 0.8, -4.4, 5 }, { 0.24, 1.4, 1.2, -0.5, 0.4, -5.2, 5.6 }, { 0.48, -0.2, 0, 0, -0.2, 0.4, -0.5 } },
	},
	-- overhand: the head dips out to the left, the arm is thrown over like a ball and comes
	-- down on them from above
	{
		hit = 0.19, over = 0.68,
		way = {
			{ 0.075, 8.6, 8, -2.6, 0.36, -0.3, 0.88, -0.75, -0.3, 0.6, -6, 16, -9 },
			{ 0.135, 14, 8.4, 4, 0.86, -0.32, 0.4, -0.4, -0.7, 0.6, 1, 20, 1 },
			{ 0.19, 19.8, 1.8, -1.9, 0.88, -0.32, -0.34, -0.3, -0.92, 0.1, 6, 19, 3 },
			{ 0.25, 17.2, -3.4, -8.4, 0.6, -0.48, -0.64, -0.5, -0.86, 0.1, 6, 17, -3 },
			{ 0.37, 10.6, 2, -9.6, 0.62, -0.4, 0.4, -0.6, -0.6, 0.5, 3, 13, -17 },
			{ 0.52, 11.6, 5, -6.2, 0.46, -0.26, 0.85, -0.7, -0.52, 0.48, 4, 12, -20 },
		},
		body = { { 0.08, -1.8, -4, 2, 3 }, { 0.19, 3.4, 20, 4.6, -10 }, { 0.26, 4, 24, 5, -11 }, { 0.54, -0.2, 1, 0.6, 0 } },
		view = { { 0.08, -0.8, 0.6, 0.3, -1.6, -1.8, 2.6 }, { 0.19, 3.4, -1.6, -2, 4, 2.8, -5.4 }, { 0.26, 3.4, -1.9, -2.6, 5.4, 3.4, -6.2 }, { 0.54, -0.3, 0, 0, -0.4, -0.3, 0.5 } },
	},
}
-- the right hook: wide and level, everything behind it, the fist pulled round in front of the
-- guard and back out the way it came: never through the arm that stays home
local HOOK = {
	hit = 0.18, over = 0.76,
	way = {
		{ 0.07, 10, 10.6, -4.8, 0.66, -0.36, 0.66, -0.4, 0, 0.92, -7, 19, -11 },
		{ 0.13, 16.4, 11.4, -2.4, 0.76, -0.64, 0.1, -0.12, 0, 0.99, 1, 22, -6 },
		{ 0.18, 17.8, 1.2, -2.4, 0.2, -0.98, 0.02, -0.1, 0, 0.99, 9, 20, -4 },
		{ 0.235, 17, -5.2, -2.9, -0.16, -0.98, -0.04, -0.04, 0.05, 0.99, 12, 17, -4 },
		{ 0.31, 16, -5.4, -3.8, -0.18, -0.98, 0.04, -0.12, 0, 0.99, 12, 16, -6 },
		{ 0.43, 16.4, 1.4, -4.8, 0.26, -0.84, 0.46, -0.5, -0.3, 0.8, 8, 15, -12 },
		{ 0.57, 12, 4.9, -6, 0.44, -0.28, 0.85, -0.7, -0.52, 0.48, 4, 12, -20 },
	},
	body = { { 0.07, -2.6, 0, 3.4, 5 }, { 0.18, 3.8, 11, 4.2, -4 }, { 0.26, 4.4, 12, 3.8, -5 }, { 0.6, -0.3, 1, 0.6, 0 } },
	view = { { 0.07, -1, 0.9, -1.2, 0.6, -3.6, 3.4 }, { 0.18, 2.6, -1, -1.2, 1.4, 6, -6.6 }, { 0.26, 2.2, -1.4, -1, 1, 7.6, -7.6 }, { 0.6, -0.3, 0, 0, -0.2, -0.6, 0.7 } },
}
-- the uppercut: the knees go first, then all of it straight up the middle, palm to yourself
local UPPER = {
	hit = 0.21, over = 0.74,
	way = {
		{ 0.09, 10.4, 5.8, -12.6, 0.84, -0.12, 0.52, 0.16, 0.98, 0.1, -2, 9.5, -21 },
		{ 0.16, 15, 3.2, -9.6, 0.6, -0.1, 0.79, 0.16, 0.98, 0.06, 5, 9, -21 },
		{ 0.21, 15.4, 1.4, -2.4, 0.2, -0.06, 0.98, 0.12, 0.99, 0.04, 10, 7, -16 },
		{ 0.275, 12.4, 0.8, 5.2, -0.14, -0.1, 0.98, 0.16, 0.98, 0.1, 11, 7.5, -9 },
		{ 0.4, 10.6, 3.4, -0.6, 0.12, -0.2, 0.97, -0.5, 0.1, 0.86, 7, 10, -16 },
		{ 0.56, 11.6, 5, -5.8, 0.44, -0.26, 0.86, -0.7, -0.5, 0.5, 4, 12, -20 },
	},
	body = { { 0.095, -1.8, 9, 7.6, 5 }, { 0.21, 3, -7, -0.8, -2 }, { 0.29, 3.3, -12, -1.8, -3 }, { 0.6, -0.2, 1, 0.5, 0 } },
	view = { { 0.095, 0.3, 0.8, -3.8, 3.6, -1.6, 3 }, { 0.21, 2, -0.5, 0.6, -3.6, 2.4, -2.8 }, { 0.29, 1.4, -0.7, 1.6, -5.6, 2.8, -3.4 }, { 0.6, -0.2, 0, -0.2, 0.4, -0.3, 0.4 } },
}
-- somebody held in the left hand: the right one goes at them again and again, never home
-- to the guard, only back up over the shoulder
local HELD = { 7.4, 8.6, -1.6, 0.42, -0.28, 0.86, -0.7, -0.35, 0.6, -6, 16, -10 }
local POUND = {
	{
		hit = 0.13, over = 0.4,
		way = {
			{ 0.05, 7, 8.8, 0.6, 0.4, -0.3, 0.87, -0.7, -0.4, 0.6, -7, 17, -6 },
			{ 0.095, 13.4, 6.2, 0.4, 0.9, -0.3, 0.05, -0.4, -0.8, 0.44, 2, 18, -4 },
			{ 0.13, 19.4, 2.2, -5.4, 0.86, -0.22, -0.45, -0.3, -0.94, 0, 6, 17, -3 },
			{ 0.175, 19, 0.4, -8.6, 0.76, -0.28, -0.58, -0.3, -0.94, 0, 6, 17, -5 },
			{ 0.28, 12, 6.8, -5, 0.6, -0.3, 0.6, -0.55, -0.6, 0.56, 0, 15, -13 },
		},
		body = { { 0.05, -1.8, -3, 1, 2 }, { 0.13, 3.2, 17, 3.6, -5 }, { 0.18, 3.6, 19, 3.8, -5 }, { 0.32, -1, 1, 1, 1 } },
		view = { { 0.05, -0.7, 0.4, 0.3, -1.4, -1.4, 1.6 }, { 0.13, 2.6, -0.7, -1.4, 3, 2.4, -3.4 }, { 0.18, 2.6, -0.8, -1.8, 3.6, 2.6, -3.6 }, { 0.32, -0.3, 0.1, 0, -0.5, -0.5, 0.5 } },
	},
	{
		hit = 0.13, over = 0.4,
		way = {
			{ 0.05, 7.4, 10.4, -3, 0.6, -0.34, 0.72, -0.5, -0.1, 0.86, -8, 18, -9 },
			{ 0.095, 15, 9.4, -2.6, 0.78, -0.6, -0.1, -0.2, -0.2, 0.96, 1, 20, -5 },
			{ 0.13, 18, 2.2, -5, 0.4, -0.88, -0.26, -0.2, -0.1, 0.97, 8, 19, -4 },
			{ 0.175, 15, -3.4, -7, -0.08, -0.94, -0.3, -0.2, 0, 0.97, 9, 17, -5 },
			{ 0.28, 10.4, 5, -5.6, 0.4, -0.5, 0.7, -0.6, -0.3, 0.7, 1, 15, -13 },
		},
		body = { { 0.05, -2, -1, 1.4, 3 }, { 0.13, 3.4, 12, 3.4, -4 }, { 0.18, 3.9, 13, 3.4, -5 }, { 0.32, -1, 1, 1, 1 } },
		view = { { 0.05, -0.6, 0.5, -0.2, -0.4, -2, 1.8 }, { 0.13, 2, -0.8, -1, 1.8, 3.6, -4 }, { 0.18, 1.8, -1, -1.2, 1.8, 4.6, -4.8 }, { 0.32, -0.2, 0.1, 0, -0.4, -0.6, 0.5 } },
	},
}
-- the shove: palms drawn in wide by the chest, driven out together, and the hands drop
-- over what they have just thrown away
local PUSH_LOAD = { 6.6, 6.6, -7, 0.55, -0.33, 0.76, -0.42, -0.86, 0.28, -5, 13.5, -20 }
local PUSH_OUT = { 17.4, 3.9, -4, 0.3, -0.28, 0.91, -0.36, -0.93, 0, 3, 14, -16 }
local PUSH_AFTER = { 16.6, 4.4, -7, 0.9, -0.3, 0.12, -0.18, -0.97, 0.12, 2, 15, -16 }

local OWN_PUSH_OUT = { 15.4, 4.9, -4.4, 0.3, -0.28, 0.91, -0.36, -0.93, 0, 3, 14, -16 }
local OWN_PUSH_AFTER = { 15, 5.2, -7.4, 0.9, -0.3, 0.4, -0.18, -0.97, 0.12, 2, 15, -16 }
local function Smooth(x)
	x = x < 0 and 0 or x > 1 and 1 or x
	return x * x * (3 - 2 * x)
end

local function Copy(out, a) for i = 1, 12 do out[i] = a[i] end return out end
-- two arms never go through each other: the one at rest gives way to the one that strikes.
-- Both as a line from the elbow over the wrist to the knuckles, both in the same space here
local function Line(P, s)
	local wrist, elbow = Vector(P[1], P[2] * s, P[3]), Vector(P[10], P[11] * s, P[12])
	local arm = elbow - wrist
	arm:Normalize()
	return wrist + Vector(P[4], P[5] * s, P[6]) * 3.6, wrist + arm * 11
end
local function GiveWay(other, strike, s, need)
	for _ = 1, 2 do
		local p1, q1 = Line(strike, -s)
		local p2, q2 = Line(other, s)
		local d1, d2, r = q1 - p1, q2 - p2, p1 - p2
		local a, e, f, c, b = d1:Dot(d1), d2:Dot(d2), d2:Dot(r), d1:Dot(r), d1:Dot(d2)
		local den = a * e - b * b
		local k = den > 0.001 and math.Clamp((b * f - c * e) / den, 0, 1) or 0
		local t = math.Clamp((b * k + f) / e, 0, 1)
		k = math.Clamp((b * t - c) / a, 0, 1)
		local away = (p2 + d2 * t) - (p1 + d1 * k)
		local short = need - away:Length()
		if short <= 0 then return end
		-- back towards the ribs and out to its own side, away from the other
		away = away + Vector(-2.2, 1.6 * s, -0.4)
		away:Normalize()
		away:Mul(math.min(short, 5))
		other[1], other[2], other[3] = math.max(other[1] + away.x, 4.4), other[2] + away.y * s, other[3] + away.z
		other[11] = other[11] + away.y * s
	end
end
local function Mix(out, a, b, k) for i = 1, 12 do out[i] = a[i] + (b[i] - a[i]) * k end return out end
-- through the three places of an arm that swings. go: -1 behind, 1 in front
local pumped = {}
local function Pump(way, go)
	local a, b, c = go * (go - 1) * 0.5, 1 - go * go, go * (go + 1) * 0.5
	for i = 1, 12 do pumped[i] = way[1][i] * a + way[2][i] * b + way[3][i] * c end
	return pumped
end

-- along a way at time t: a curve through every place with the speed carried on through it.
-- from: where it starts, to: where it is at the end (nil = zeros)
local function Along(out, way, from, to, over, t, n)
	local count = #way
	local i = 0
	while i < count and t >= way[i + 1][1] do i = i + 1 end
	-- the places round about: 0 is the start, count + 1 the end
	local t0 = i == 0 and 0 or way[i][1]
	local t1 = i == count and over or way[i + 1][1]
	local len = math.max(t1 - t0, 0.001)
	local x = math.Clamp((t - t0) / len, 0, 1)
	local x2, x3 = x * x, x * x * x
	local h1, h2, h3, h4 = 2 * x3 - 3 * x2 + 1, x3 - 2 * x2 + x, -2 * x3 + 3 * x2, x3 - x2
	local tb = i == 0 and 0 or i == 1 and 0 or way[i - 1][1]
	local ta = i >= count and over or i == count - 1 and over or way[i + 2][1]
	for c = 1, n do
		local a = i == 0 and (from and from[c] or 0) or way[i][c + 1]
		local b = i == count and (to and to[c] or 0) or way[i + 1][c + 1]
		local before = i == 0 and a or i == 1 and (from and from[c] or 0) or way[i - 1][c + 1]
		local after = i >= count and b or i == count - 1 and (to and to[c] or 0) or way[i + 2][c + 1]
		local m0 = i == 0 and 0 or (b - before) / math.max(t1 - tb, 0.001)
		local m1 = i == count and 0 or (after - a) / math.max(ta - t0, 0.001)
		out[c] = h1 * a + h2 * len * m0 + h3 * b + h4 * len * m1
	end
	return out
end

-- pulled home by a spring: off at once, quick, a hair past the guard and still
local function Home(x)
	if x <= 0 then return 0 elseif x >= 1 then return 1 end
	return 1 - math.exp(-7.5 * x) * (math.cos(7.5 * x) + math.sin(7.5 * x))
end

-- What a blow meets decides how it ends:
--   soft   somebody: the fist sinks in, drags through them and comes away heavy
--   guard  a raised guard: it glances off outwards
--   hard   a wall: stopped dead, thrown back, the wrist gives and the hand is sore
--   prop   something that can move: a short knock, a little of both
-- nil: nothing at all, and it runs on to where the arm ends
local META = {
	soft = { drag = 0.075, slow = 1, jolt = 1 },
	guard = { hold = 0.02, slow = 1, jolt = 0.95, bounce = 2, glance = 3 },
	prop = { hold = 0.015, slow = 1, jolt = 0.95, bounce = 1.9 },
	hard = { hold = 0, slow = 1.25, jolt = 1.3, bounce = 3.8, sore = 1 },
}

-- the start and the end of a way, moved over to where the guard is now
local function Lead(out, P, t, side)
	local first, last = P.way[1][1], P.way[#P.way][1]
	local w
	if t < P.hit then w = Smooth(t / first) * (1 - Smooth((t - first) / (P.hit - first)))
	else w = Smooth((t - P.hit) / (last - P.hit)) * (1 - Smooth((t - last) / (P.over - last))) end
	if w <= 0 then return end
	local A, B = FROM[side], OWN[side]
	for i = 1, 12 do out[i] = out[i] + (B[i] - A[i]) * w end
end

local at1, at2, at3 = {}, {}, {}
-- one hand of a punch, t seconds in. from: where the hand was, base: where it goes back to,
-- met: what it hit (above). Returns the time that the rest of the body is at, and how sore
-- the hand is
local function Strike(out, P, from, base, t, met, own, side)
	local hit = P.hit
	local m = met and META[met]
	-- others see it from outside: the fist starts nearer to the face
	local late = t - hit
	local tt = t
	if m and late > 0 and m.drag then
		tt = hit + (late < m.drag and late * 0.3 or m.drag * 0.3 + late - m.drag)
	end
	if not m or late <= 0 or m.drag then
		Along(out, P.way, from, base, P.over, tt, 12)
		if own then Lead(out, P, tt, side) end
		if not own then out[1] = out[1] - 1.8 * (1 - Smooth((out[1] - 10) / 8)) * Smooth(t / 0.05) * (1 - Smooth((t - P.over + 0.15) / 0.15)) end
		if m and late > 0 then
			local shake = m.jolt * math.exp(-late * 22)
			out[1] = out[1] - math.sin(late * 95) * 0.45 * shake
			out[2] = out[2] + math.sin(late * 120 + 1) * 0.4 * shake
			out[3] = out[3] + math.sin(late * 105) * 0.5 * shake
			local fold = m.jolt * math.min(late / 0.025, 1) * math.exp(-late * 9)
			out[6] = out[6] + 0.26 * fold
		end
		return tt, 0
	end

	-- thrown back off something that does not give
	Along(out, P.way, from, base, P.over, hit, 12)
	Along(at1, P.way, from, base, P.over, hit - 0.03, 12)
	local dx, dy, dz = out[1] - at1[1], out[2] - at1[2], out[3] - at1[3]
	local len = math.max(math.sqrt(dx * dx + dy * dy + dz * dz), 0.01)
	dx, dy, dz = dx / len, dy / len, dz / len
	local along = -m.bounce * (1 - math.exp(-late * 42))
	local shake = m.jolt * math.exp(-late * 20)
	out[1] = out[1] + dx * along - math.sin(late * 95) * 0.5 * shake
	out[2] = out[2] + dy * along + math.sin(late * 120 + 1) * 0.35 * shake
	out[3] = out[3] + dz * along + math.sin(late * 105) * 0.5 * shake
	local fold = m.jolt * math.min(late / 0.025, 1) * math.exp(-late * 9)
	out[5], out[6] = out[5] + 0.16 * fold, out[6] + 0.3 * fold
	if m.glance then
		local g = m.glance * (1 - math.exp(-late * 20))
		out[2], out[3] = out[2] + g, out[3] + g * 0.45
	end
	local sore = m.sore and math.min(late / 0.05, 1) * (1 - Smooth((late - 0.3) / 0.3)) or 0
	local stay = 0.06 + m.hold
	if late > stay then
		local x = (late - stay) / ((P.over - hit) * 0.9 * m.slow)
		local k, e = Home(x), Smooth(x * 2.6)
		local e1, e2, e3 = out[10], out[11], out[12]
		Mix(out, out, base, k)
		out[10], out[11], out[12] = e1 + (base[10] - e1) * e, e2 + (base[11] - e2) * e, e3 + (base[12] - e3) * e
		local arc = math.sin(math.Clamp(k, 0, 1) * math.pi)
		out[2], out[3] = out[2] + arc * 0.7, out[3] - arc * 1.4
		if sore > 0 then
			out[3] = out[3] + math.sin(late * 52) * 0.3 * sore
			out[6] = out[6] + math.sin(late * 52 + 0.8) * 0.13 * sore
		end
	end
	return hit + late * 1.15, sore
end
-- a weight on a spring: x runs after want and swings a little past it
local function Spring(st, name, want, dt, stiff, damp)
	local x, v = st[name] or 0, st[name .. "V"] or 0
	for _ = 1, 3 do
		local d = dt / 3
		v = v + ((want - x) * stiff - v * damp) * d
		x = x + v * d
	end
	st[name], st[name .. "V"] = x, v
	return x
end

local tmpBase = { L = {}, R = {} }

-- the pose of both hands. st holds what is carried from frame to frame:
-- st.L, st.R are the result. in: now, clock (slowed by a hit), dt, wind 0-1,
-- block, pace 0-1, act, at, kind, right, stop, stopPow, sx, sz
function F.Eval(st, s)
	local L, R = st.L, st.R
	if not L or not st.viewWant then
		L, R = Copy({}, DOWN), Copy({}, DOWN)
		st.L, st.R, st.fromL, st.fromR = L, R, Copy({}, DOWN), Copy({}, DOWN)
		st.hands = { L = L, R = R }
		st.view, st.viewV, st.viewWant = { 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0, 0 }
		st.froms = { L = st.fromL, R = st.fromR }
		st.off = { L = { 0, 0, 0 }, R = { 0, 0, 0 } }
		st.part = { L = 1, R = 1 }
		st.block, st.wind, st.up = 0, 0, st.ready or 0
	end
	local dt = s.dt
	st.up = math.min(st.up + dt / 0.28, 1)
	st.block = st.block + ((s.block and 1 or 0) - st.block) * (1 - math.exp(-dt * (s.block and 17 or 11)))
	if s.wind > 0 then st.windKind = s.windKind end
	st.wind = s.wind > 0 and s.wind or math.max(st.wind - dt * 5, 0)

	local up, block, wind = Smooth(st.up), st.block, Smooth(st.wind)
	-- breathing, and a little life in them when you walk
	local calm = 1 - math.max(block * 0.7, wind * 0.6)
	local pace = s.pace * calm
	for side, B in pairs(tmpBase) do
		local lead = side == "L"
		-- one hand after the other, a little past the guard and back into it
		local k = math.Clamp(st.up * 1.25 - (lead and 0 or 0.25), 0, 1)
		Mix(B, DOWN, (s.own and OWN or IDLE)[side], Smooth(k) + 0.09 * math.sin(k * math.pi) * k)
		local lag = lead and 0 or 0.8
		local side2 = lead and 1 or -1
		local run = s.run * calm
		if run > 0.01 then
			-- (the left arm is in front when the right leg is)
			Mix(B, B, Pump(s.own and OWN_RUN or RUN, -s.swing * side2), run)
		end
		if wind > 0 then Mix(B, B, st.windKind == 2 and PUSH_LOAD or lead and (s.own and OWN_TUCK or TUCK) or st.windKind == 1 and LOW or COCKED, wind) end
		if block > 0.001 then Mix(B, B, (s.own and OWN_BLOCK or BLOCK)[side], block) end
		-- never quite still: the weight goes from foot to foot (Body, below) and the hands
		-- ride on it, one behind the other
		local rock = s.now * 3.1 + s.seed
		B[1] = B[1] + math.sin(rock - lag) * 0.3 * calm * (1 - run) * side2
		B[2] = B[2] + math.sin(rock) * 0.22 * calm * (1 - run) * side2
		B[3] = B[3] - math.abs(math.cos(rock * 0.5 - lag * 0.5)) * 0.42 * calm * (1 - run) + 0.2 * calm
		B[1] = B[1] + math.sin(s.now * 1.5 - lag) * 0.16 * calm
		B[2] = B[2] + math.sin(s.now * 0.9) * 0.1 * side2 * calm + s.swing * 0.5 * pace * (1 - run)
		B[3] = B[3] + math.cos(s.now * 1.5 - lag) * 0.2 * calm + (0.5 - math.abs(s.swing)) * 0.8 * pace * (1 - run)
		if wind > 0.95 and (not lead or st.windKind == 2) then B[1] = B[1] + math.sin(s.now * 34) * 0.05 end
	end
	local BL, BR = tmpBase.L, tmpBase.R

	-- a new blow sets off from wherever the hands are
	if s.at ~= st.at then
		st.at = s.at
		Copy(st.fromL, L) Copy(st.fromR, R)
		-- without what the shoulders added to it: that is added again below
		for side, from in pairs(st.froms) do
			local off = st.off[side]
			for i = 1, 3 do from[i] = from[i] - off[i] end
		end
		st.wasOpen = st.open or 0
		if s.act ~= "punch" then st.wind = 0 end
	end
	local t = s.at and math.max(s.clock - s.at, 0) or 99
	st.open, st.twist = st.windKind == 2 and wind or 0, (st.windKind == 2 and 0 or -1.7) * wind
	st.openL, st.openR = 0, 0
	st.longL, st.longR = 0, 0
	st.firmL, st.firmR, st.lunge = 0, 0, st.windKind ~= 2 and -0.8 * wind or 0
	st.squeezeL, st.squeezeR = 1, 1
	st.lean, st.drop = st.windKind == 2 and -6 * wind or -3 * wind + 4 * block, 2.5 * wind + 2 * block
	local striking
	local act = s.act
	local P = act == "hook" and (s.upKind == 1 and UPPER or HOOK) or act == "punch" and (PUNCH[s.kind] or PUNCH[1]) or act == "pound" and (s.kind == 3 and POUND[2] or POUND[1]) or nil
	local V = st.viewWant
	for i = 1, 6 do V[i] = 0 end
	st.side = 0
	if s.held then Mix(BR, BR, HELD, 1 - wind) end
	if wind > 0 and st.windKind ~= 2 then
		-- loaded: the shoulder drawn back, the view with it, straining a little
		if st.windKind == 1 then V[1], V[3], V[4], V[5], V[6] = -0.2 * wind, -2.6 * wind, 2.2 * wind, -1.2 * wind, 2 * wind
		else V[1], V[2], V[4], V[5], V[6] = -1.2 * wind, 0.8 * wind, 0.4 * wind, -3 * wind, 2.8 * wind end
	end
	if P and t < P.over + 0.14 then
		local hook = act == "hook"
		local right = hook or act == "pound" or s.right
		-- looked at as it sets off (how near is it?) and once more as it lands (what is it?)
		if s.probe and st.probed ~= s.at and t >= P.hit * 0.4 then
			st.probed = s.at
			st.met, st.metDist = s.probe(hook, act == "pound")
			st.landed = nil
		end
		if s.probe and st.landed ~= s.at and t >= P.hit then
			st.landed = s.at
			st.met, st.metDist = s.probe(hook, act == "pound")
			if s.onLand then s.onLand(st.met, hook, s.upKind == 1, right, s.kind, st) end
		end
		local mine = st.probed == s.at
		local met, dist = mine and st.landed == s.at and st.met or s.met, mine and st.metDist or nil
		local H = right and R or L
		local tt, sore = Strike(H, P, right and st.fromR or st.fromL, right and BR or BL, t, met, s.own, right and "R" or "L")
		local gone = Smooth((t - P.over + 0.02) / 0.14)
		if gone > 0 then Mix(H, H, right and BR or BL, gone) end
		-- out: 0 at home, 1 where it lands
		local out = Smooth(t / P.hit) * (1 - Smooth((tt - P.hit - 0.06) / (P.over - P.hit - 0.1)))
		-- never through what is in front of it; and if they are a bit further off, a bit further
		if dist then
			local room = dist - (hook and s.upKind ~= 1 and 3 or 5)
			if H[1] > room then H[1] = math.max(room, 3.5)
			elseif met and room > 20 then H[1] = H[1] + math.min(room - 20, 2.6) * out end
		end
		-- the other hand goes home to the cheek and stays there
		local other, from, base = right and L or R, right and st.fromL or st.fromR, right and BL or BR
		striking = right and "R" or "L"
		Mix(other, from, base, Smooth(t / 0.14))
		Mix(other, other, s.own and OWN_CHIN or CHIN, out * (1 - block))
		-- out of the way of a blow that comes across
		if act == "hook" and s.upKind ~= 1 or s.kind == 3 then
			local by = Smooth(t / P.hit) * (1 - Smooth((tt - P.hit - 0.12) / (P.over - P.hit - 0.15))) * (1 - block)
			other[1], other[2], other[3] = other[1] - 1.1 * by, other[2] + 2.4 * by, other[3] - 0.8 * by
		end
		-- two of the same are never quite the same
		if st.varyAt ~= s.at then
			st.varyAt = s.at
			local seed = s.at * 37.3
			st.varyY, st.varyZ = math.sin(seed) * 0.7, math.sin(seed * 1.7 + 2) * 0.8
		end
		H[2], H[3] = H[2] + st.varyY * out, H[3] + st.varyZ * out
		if out > 0.01 then GiveWay(other, H, right and -1 or 1, (s.own and 5.2 or 4.6) * math.min(out * 3, 1)) end
		-- loose until it lands, then hard; a sore hand comes open a little
		local hard = (0.55 + 0.45 * Smooth((t - P.hit * 0.45) / (P.hit * 0.4))) * (1 - 0.8 * sore)
		local idle = right and "squeezeL" or "squeezeR"
		st[idle] = math.max(st[idle], 0.6 * out)
		if right then st.squeezeR = math.max(hard, 0.5) else st.squeezeL = math.max(hard, 0.5) end
		st[right and "openR" or "openL"] = 0.24 * sore
		st[right and "firmR" or "firmL"] = out
		if act == "punch" and (s.kind == 1 or s.kind == 2) then st[right and "longR" or "longL"] = Smooth((H[1] - 13) / 6) end
		local body = Along(at2, P.body, nil, nil, P.over, tt, 4)
		st.twist, st.lean, st.drop, st.side = body[1], body[2] + 4 * block, body[3], body[4]
		Along(V, P.view, nil, nil, P.over, tt, 6)
		st.lunge = V[1]
	elseif act == "push" and t < 0.75 then
		local PUSH_OUT, PUSH_AFTER = s.own and OWN_PUSH_OUT or PUSH_OUT, s.own and OWN_PUSH_AFTER or PUSH_AFTER
		for i = 1, 2 do
			local H, from, base = i == 1 and L or R, i == 1 and st.fromL or st.fromR, i == 1 and BL or BR
			-- one hand a blink behind the other
			local tt = i == 1 and t or t - 0.018
			if tt < 0.1 then
				Mix(H, from, PUSH_LOAD, Smooth(tt / 0.1))
			elseif tt < 0.19 then
				local k = (tt - 0.1) / 0.09
				k = k * (0.5 + 0.5 * k)
				Mix(H, PUSH_LOAD, PUSH_OUT, k)
				-- up from the chest, not along a rail
				H[3] = H[3] - math.sin(k * math.pi) * 1.6
			else
				-- the arms lock behind it for a moment and run on, then come away
				local on = 1 - math.exp(-(tt - 0.19) * 14)
				local k = Smooth((tt - 0.36) / 0.38)
				Mix(H, PUSH_OUT, PUSH_AFTER, Smooth((tt - 0.22) / 0.16))
				Mix(H, H, base, k)
				H[1] = H[1] + (s.own and 0.6 or 1.3) * on * (1 - k)
				H[3] = H[3] - math.sin(k * math.pi) * 1.2
			end
		end
		local go = t < 0.1 and -Smooth(t / 0.1) or t < 0.19 and -1 + 2 * Smooth((t - 0.1) / 0.09) or 1 - Smooth((t - 0.34) / 0.38)
		st.lean, st.drop = go > 0 and 17 * go or 7 * go, 3.4 * math.abs(go)
		st.open = t < 0.13 and math.max(Smooth(t / 0.13), st.wasOpen or 0) or 1 - Smooth((t - 0.36) / 0.3)
	else
		-- nothing going on: the hands rest where they belong
		Copy(L, BL) Copy(R, BR)
	end

	-- the shoulders carry both hands: one goes in, the other is drawn back with its
	-- side, and they swing a little when the weight comes home
	-- the view goes along on a stiff spring: calm when it is only air (F.View)
	Spring(st, "cam", st.lunge, dt, 700, 38)
	for i = 1, 6 do
		local x, v = st.view[i], st.viewV[i]
		for _ = 1, 3 do
			local d = dt / 3
			v = v + ((V[i] - x) * 900 - v * 46) * d
			x = x + v * d
		end
		st.view[i], st.viewV[i] = x, v
	end
	local turn = Spring(st, "sway", st.twist or 0, dt, 460, 28)
	local dip = Spring(st, "dip", (st.drop or 0) + (s.fall or 0), dt, 300, 23)
	for side, H in pairs(st.hands) do
		local own = side == "R" and 1 or -1
		-- (hardly the one that strikes, which has a way of its own)
		local part = math.Approach(st.part[side], striking == side and 0.15 or 1, dt * 9)
		st.part[side] = part
		local off = st.off[side]
		off[1] = math.Clamp(turn * own * 0.9, -1.3, 1.6) * part
		off[2] = -turn * own * 0.35 * part
		off[3] = -math.Clamp(dip * 0.2, -1.6, 1.6) * part
		for i = 1, 3 do H[i] = H[i] + off[i] end
	end

	return L, R
end

---------------------------------------------------------------------------
-- fingers: read once from the arms model, relative to its hand
---------------------------------------------------------------------------
local refs = {}
local tries = {}

local function ReadHand(m, side)
	local hand = m:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local hm = hand and m:GetBoneMatrix(hand)
	if not hm then return end
	local hp, ha = hm:GetTranslation(), hm:GetAngles()
	local out = { bones = {} }
	for _, name in ipairs(side == "R" and hg.TPIKBonesRH or hg.TPIKBonesLH) do
		if string.find(name, "Finger", 1, true) then
			local b = m:LookupBone(name)
			local bm = b and m:GetBoneMatrix(b)
			if bm then
				local p, a = WorldToLocal(bm:GetTranslation(), bm:GetAngles(), hp, ha)
				if p:LengthSqr() < 400 then out.bones[name] = { p, a } end
			end
		end
	end
	-- which way this hand points: from the wrist to the middle knuckle, and across
	-- the knuckles from the little finger to the first
	local pre = "ValveBiped.Bip01_" .. side .. "_Finger"
	local mid, first, last = out.bones[pre .. "2"], out.bones[pre .. "1"], out.bones[pre .. "4"]
	if not mid or not first or not last then return end
	local f, th = mid[1]:GetNormalized(), first[1] - last[1]
	th = th - f * th:Dot(f)
	if th:LengthSqr() < 0.01 then return end
	local _, turn = WorldToLocal(vector_origin, angle_zero, vector_origin, f:AngleEx(th:GetNormalized()))
	out.turn = turn
	return out
end

-- a closed fist, joint by joint (the ones that come with the arms model stay half
-- open: you can look into them). The palm is on the -y side of a hand, the thumb on
-- the -z side of the right one and on the +z side of the left
local CURL = {
	tight = { 88, 128, 62 },
	loose = { 84, 122, 66 },
}
local THUMB = { Vector(0.88, -0.3, -0.4), Vector(0.55, -0.8, 0.18), Vector(0.05, -0.42, 0.9) }
local JOINTS = { "", "1", "2" }
local function CloseHand(bones, side, how)
	local pre = "ValveBiped.Bip01_" .. side .. "_Finger"
	local out = {}
	local s = side == "R" and 1 or -1
	local curl = CURL[how]
	for f = 0, 4 do
		local pos, ang, was
		local turned = 0
		for j, joint in ipairs(JOINTS) do
			local b = bones[pre .. f .. joint]
			if not b then break end
			-- as long as this finger is
			pos = was and pos + ang:Forward() * b[1]:Distance(was) or b[1]
			was = b[1]
			if f == 0 then
				local d = Vector(THUMB[j].x, THUMB[j].y, THUMB[j].z * s):GetNormalized()
				-- it bends over the fingers
				ang = d:AngleEx(d:Cross(Vector(0, 0, s)))
			else
				turned = turned + curl[j]
				ang = Angle(0, -turned, 0)
			end
			out[pre .. f .. joint] = { pos, ang }
		end
	end
	return out
end

local function Reference(kind)
	local r = refs[kind]
	if r or (tries[kind] or 0) > 12 then return r end
	tries[kind] = (tries[kind] or 0) + 1
	local open = kind == "open"
	local m = ClientsideModel(open and "models/weapons/tfa_nmrih/v_me_fists.mdl" or "models/weapons/c_arms.mdl")
	if not IsValid(m) then return end
	m:SetNoDraw(true)
	m:SetPos(vector_origin)
	m:SetAngles(angle_zero)
	local seq = m:LookupSequence(open and "Shove" or "fists_idle_01") or -1
	if seq < 0 then seq = m:LookupSequence("Idle") or -1 end
	if seq >= 0 then
		m:ResetSequence(seq)
		m:SetCycle(open and 0.35 or 0.5)
		m:SetupBones()
		local rh, lh = ReadHand(m, "R"), ReadHand(m, "L")
		if rh and lh then
			if not open then
				for side, h in pairs({ R = rh, L = lh }) do
					h.held = h.bones -- as the arms model has them: loosely curled, the thumb beside
					h.loose, h.bones = CloseHand(h.bones, side, "loose"), CloseHand(h.bones, side, "tight")
				end
			end
			refs[kind] = { R = rh, L = lh }
		end
	end
	m:Remove()
	return refs[kind]
end

---------------------------------------------------------------------------
-- onto the body
---------------------------------------------------------------------------
local cvThird
-- Are you looking out of your own eyes? A camera, a view through something else or the
-- third person show you the way everybody else sees you.
function hg.ThroughOwnEyes()
	if hg.OtherEye then return false end -- (a mirror: hg.renderOverride in sh_utility.lua)
	if hg.ExecutionCam and hg.ExecutionCam.on then return false end -- (cl_execution_cam.lua)
	cvThird = cvThird or GetConVar("hg_thirdperson")
	if cvThird and cvThird:GetBool() then return false end
	local me = LocalPlayer()
	local through = GetViewEntity()
	if IsValid(through) and through ~= me then return false end
	return not isvector(hg.viewAt) or hg.viewAt:DistToSqr(me:EyePos()) < 3600
end

local function OwnEyes(wep)
	return wep:IsLocal() and hg.ThroughOwnEyes()
end
F.OwnEyes = OwnEyes

local ARM = 22.3 -- a little less than a whole arm: the elbow never locks
local LONG = 22.95 -- a straight as it lands: all but locked

-- The fist hold pulls the shoulders up to the ears and back, which leaves nothing of
-- the arm for a punch. They come down to where shoulders are, and go in with the fist
-- straight: 0-1, a jab or a cross at the end of its way; the arm is stretched for it
local function Shoulder(wep, ply, side, wrist, eye, ang, straight, firm)
	local arm = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_UpperArm")
	local m = arm and ply:GetBoneMatrix(arm)
	if not m then return end
	local was = m:GetTranslation()
	local pos
	if OwnEyes(wep) then
		-- fixed to the view, not to the body: the arms come in from the lower corners in the very
		-- same way whether you look up, down or straight ahead. Behind a blow they drop
		pos = eye + ang:Forward() * Lerp(firm, -5.8, -2.4) + ang:Right() * (side == "R" and 1 or -1) * Lerp(firm, 6, 8.2) - ang:Up() * Lerp(firm, 6.1, 12)
	else
		pos = Vector(was)
		pos.z = math.min(pos.z, math.max(eye.z - 6, pos.z - 3))
	end
	local d = wrist - pos
	local far = d:Length()
	local arm2 = ARM + (LONG - ARM) * straight
	if far > arm2 then pos = pos + d * (math.min(far - arm2, 5) / far)
	elseif far > 18 then pos = pos - d * (math.min(arm2 - far, 1.8) * straight / far) end
	local by = pos - was
	-- (kept within reach, never let go of: that was a twitch)
	local by2, most = by:LengthSqr(), OwnEyes(wep) and 1600 or 200
	if by2 > most then
		by:Mul(math.sqrt(most / by2))
		pos = was + by
	end
	-- (most clothes hang on small bones round the shoulder, the bicep and the elbow as well:
	-- they have to come along, or the sleeve is torn apart)
	local collar = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Clavicle")
	local cm = collar and ply:GetBoneMatrix(collar)
	if cm then
		cm:SetTranslation(cm:GetTranslation() + by * 0.4)
		hg.bone_apply_matrix(ply, collar, cm, arm)
	end
	m:SetTranslation(pos)
	hg.bone_apply_matrix(ply, arm, m, ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm"))
	return pos
end

-- a fist sits in line with the forearm: how far the wrist may bend, in degrees
local WRIST = 17
local function Straight(ply, side, shoulder, wrist, pole, point, more)
	local fore = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm")
	local len = fore and ply:BoneLength(fore) or 0
	if len < 5 then len = 11.6 end
	local d = wrist - shoulder
	local far = d:Length()
	if far < 1 then return point end
	d:Mul(1 / far)
	local bend = pole - shoulder
	bend = bend - d * bend:Dot(d)
	bend:Normalize()
	local half = math.min(far * 0.5, len * 0.995)
	local elbow = shoulder + d * half + bend * math.sqrt(len * len - half * half)
	local arm = (wrist - elbow):GetNormalized()
	local off = math.deg(math.acos(math.Clamp(arm:Dot(point), -1, 1)))
	local may = WRIST + more
	if off <= may or off > 175 then return point end
	local side2 = point - arm * arm:Dot(point)
	side2:Normalize()
	return arm * math.cos(math.rad(may)) + side2 * math.sin(math.rad(may))
end

local function PutHand(wep, ply, side, pose, open, hard, firm, straight, eye, ang)
	local fist = Reference("fist")
	if not fist then return false end
	local s = side == "R" and 1 or -1
	local f, r, u = ang:Forward(), ang:Right() * s, ang:Up()
	local out, own = pose[1], OwnEyes(wep)
	local from = eye

	-- (seen from behind, a fist at the end of a whole arm is hardly there: a bit short of it)
	if own and out > 14 then out = 14 + (out - 14) * 0.56 end
	local pos = from + f * out + r * pose[2] + u * pose[3]
	local point = (f * pose[4] + r * pose[5] + u * pose[6]):GetNormalized()
	local thumb = f * pose[7] + r * pose[8] + u * pose[9]
	local ref = fist[side]
	local pole = eye + f * pose[10] + r * pose[11] + u * pose[12]
	local shoulder = Shoulder(wep, ply, side, pos, eye, ang, straight, firm)
	if shoulder then point = Straight(ply, side, shoulder, pos, pole, point, open * 50 + (own and 4 * (1 - firm) or 0) - 9 * firm) end
	local _, handAng = LocalToWorld(vector_origin, ref.turn, vector_origin, point:AngleEx(thumb))

	local hand = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local hm = hand and ply:GetBoneMatrix(hand)
	if not hm then return false end
	hm:SetTranslation(pos)
	hm:SetAngles(handAng)
	-- seen from behind an arm that reaches out, a fist all but vanishes in its sleeve
	local big = own and 1 + Smooth((out - 6.8) / 3.6) * (0.16 + 0.34 * firm) or 1
	if big > 1 then hm:SetScale(Vector(big, big, big)) end
	ply:SetBoneMatrix(hand, hm)

	local flat = open > 0.01 and Reference("open") or nil
	flat = flat and flat[side].bones
	for name, v in pairs(ref.bones) do
		local b = ply:LookupBone(name)
		local m = b and ply:GetBoneMatrix(b)
		if m then
			local lp, la = v[1], v[2]
			local soft = hard < 0.99 and ref.loose[name]
			if soft then lp, la = LerpVector(hard, soft[1], lp), LerpAngle(hard, soft[2], la) end
			local o = flat and flat[name]
			if o then lp, la = LerpVector(open, lp, o[1]), LerpAngle(open, la, o[2]) end
			local p, a = LocalToWorld(lp * big, la, pos, handAng)
			m:SetTranslation(p)
			m:SetAngles(a)
			if big > 1 then m:SetScale(Vector(big, big, big)) end
			ply:SetBoneMatrix(b, m)
		end
	end

	-- the forearm takes its share when the fist turns over, or the wrist is wrung thin
	if hg.FracHands and hg.FracHands.Untwist then hg.FracHands.Untwist(ply, side) end
	if hg.FracHands and hg.FracHands.Pole then
		hg.FracHands.Pole(ply, side, pole)
	end
	return true
end

-- closes a hand that something else has put somewhere (the stomps, cl_kick_pose.lua)
function F.Close(ent, side, w)
	local fist = w > 0.01 and Reference("fist")
	local hand = fist and ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local hm = hand and ent:GetBoneMatrix(hand)
	if not hm then return end
	local hp, ha = hm:GetTranslation(), hm:GetAngles()
	for name, v in pairs(fist[side].bones) do
		local b = ent:LookupBone(name)
		local m = b and ent:GetBoneMatrix(b)
		if m then
			local p, a = LocalToWorld(v[1], v[2], hp, ha)
			m:SetTranslation(LerpVector(w, m:GetTranslation(), p))
			m:SetAngles(LerpAngle(w, m:GetAngles(), a))
			ent:SetBoneMatrix(b, m)
		end
	end
end

-- everyone else sees all of the body go with the blow: the back foot pushes, the hips
-- come round, the knees give and the shoulders follow (your own camera sits on this
-- body, so not on yours)
local B = "ValveBiped.Bip01_"

-- where the legs are, read off the animation itself so that the arms can never be out of step
-- with them. 1: the left foot in front, -1: the right one
local function Legs(ply, st)
	if st.legsFrame == FrameNumber() then return end
	st.legsFrame = FrameNumber()
	local lb, rb = ply:LookupBone(B .. "L_Foot"), ply:LookupBone(B .. "R_Foot")
	local lm, rm = lb and ply:GetBoneMatrix(lb), rb and ply:GetBoneMatrix(rb)
	if not lm or not rm then st.swing = nil return end
	local dt = math.Clamp(FrameTime(), 0, 0.05)
	local d = (lm:GetTranslation() - rm:GetTranslation()):Dot(Angle(0, ply:EyeAngles().y, 0):Forward())
	-- how long the steps are, so that a short step does not leave the arms hanging in the middle
	st.steps = math.max(math.abs(d), (st.steps or 26) - 14 * dt, 18)
	st.swing = Lerp(1 - math.exp(-26 * dt), st.swing or 0, math.Clamp(d / st.steps, -1, 1))
end

local function Body(wep, ply, st)
	if OwnEyes(wep) then return end
	local T = hg.PoseTools
	if not T then return end
	if st.bodyFrame ~= FrameNumber() then
		st.bodyFrame = FrameNumber()
		local dt = math.Clamp(FrameTime(), 0, 0.05)
		Spring(st, "bTurn", st.twist or 0, dt, 620, 36)
		Spring(st, "bLean", st.lean or 0, dt, 560, 36)
		Spring(st, "bDrop", st.drop or 0, dt, 460, 33)
		Spring(st, "bSide", st.side or 0, dt, 460, 33)
		local stands = ply:OnGround() and not ply:Crouching() and ply:GetVelocity():Length2DSqr() < 1600
		st.stands = math.Approach(st.stands or 0, stands and 1 or 0, dt * (stands and 3.5 or 7))
	end
	local turn, lean, drop = math.Clamp(st.bTurn, -4.4, 4.4), math.Clamp(st.bLean, -15, 24), math.Clamp(st.bDrop, -2.5, 9)
	local side = math.Clamp(st.bSide or 0, -14, 14)
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local pelvis = T.PosOf(ply, B .. "Pelvis")
	if not pelvis then return end
	local stands = Smooth(st.stands or 0)
	local held = st.held and 0.4 or 1
	-- a fighting stance: the left foot and shoulder in front, the weight on the balls of the
	-- feet and never still, the chin down behind the lead shoulder
	local now = CurTime() + ply:EntIndex()
	local rock = math.sin(now * 3.1) * stands * held
	local bounce = (0.5 + 0.5 * math.sin(now * 6.2)) * stands * held
	-- on the run nobody stays turned sideways: the chest comes round to the front and forward,
	-- and the shoulders swing with the arms
	local run = Smooth(st.run or 0) * (1 - math.Clamp(st.block or 0, 0, 1))
	local swing = (st.swing or 0) * run
	local blade = -17 * held * (0.35 + 0.65 * stands) * (1 - run)
	drop = drop + (1.8 * held + 0.7 * bounce) * stands
	lean = lean + 5 * held + 5 * run

	if stands > 0.01 then
		local feet = {}
		for _, s in ipairs({ "L", "R" }) do
			local b = ply:LookupBone(B .. s .. "_Foot")
			local m = b and ply:GetBoneMatrix(b)
			if m then feet[s] = { b, m:GetTranslation(), m:GetAngles() } end
		end
		if feet.L and feet.R then
			local origin = ply:GetPos()
			local body = ply:GetRenderAngles()
			body = body and body.y or flat.y
			-- the weight goes onto the front foot behind a blow, back onto the rear one before it
			local shift = math.Clamp(turn * 0.9 + lean * 0.12, -3, 5)
			T.TurnBone(ply, B .. "Pelvis", pelvis, r, -lean * 0.3, blade * 0.6 + turn * 7, f * (shift * stands + rock * 0.5) + r * (side * 0.22) - UP * math.max(drop, -0.8), false, f, side * 0.3)
			local walk = ply.hgWalk
			for s, foot in pairs(feet) do
				local lead = s == "L"
				local mine = lead == (turn < 0) and math.min(math.abs(turn), 4) or 0
				-- where it stands in the stance, turned with the steps of a turn on the spot
				local off = walk and walk[s] and walk[s].now and math.AngleDifference(walk[s].now, body) or 0
				local rel = lead and f * (7.4 * held) - r * 4.6 or f * (-7.2 * held) + r * 6.4
				rel:Rotate(Angle(0, off, 0))
				local at = LerpVector(stands * 0.85, foot[2], Vector(origin.x + rel.x, origin.y + rel.y, foot[2].z))
				-- up on the ball of the foot under the side that strikes, the rear heel is never down
				local heel = (lead and 0 or 1.3) + mine * 0.9
				local bend = (f + r * (lead and -0.2 or 0.45)):GetNormalized()
				hg.ReachLimb(ply, B .. s .. "_Thigh", B .. s .. "_Calf", B .. s .. "_Foot", at + UP * (heel * stands), bend, 0.998)
				local m = ply:GetBoneMatrix(foot[1])
				if m then
					local a = foot[3]
					-- toes: the front foot a little in, the rear one out to the side until the hip turns it
					a:RotateAroundAxis(UP, ((lead and -12 or -38) + (lead and math.min(turn, 0) * 10 or math.max(turn, 0) * 11)) * stands * held)
					a:RotateAroundAxis(r, -(lead and 2 or 9) * stands - 5 * mine)
					m:SetAngles(a)
					hg.bone_apply_matrix(ply, foot[1], m)
				end
			end
		end
	end
	local waist = T.PosOf(ply, B .. "Spine1")
	if waist then T.TurnBone(ply, B .. "Spine1", waist, r, -lean * 0.45, blade * 0.5 + turn * 6 + swing * 5, vector_origin, false, f, side * 0.6) end
	local chest = T.PosOf(ply, B .. "Spine2")
	if chest then T.TurnBone(ply, B .. "Spine2", chest, r, -lean * 0.25, blade * 0.4 + turn * 8 + swing * 8, vector_origin, false, f, side * 0.5) end
	-- the chin stays down and the eyes on them
	local neck = T.PosOf(ply, B .. "Neck1")
	if neck then T.TurnBone(ply, B .. "Neck1", neck, r, lean * 0.95 - 4 * held, -turn * 17 - blade * 1.3 - swing * 13, vector_origin, false, f, -side * 0.7) end
end

-- what the fist in front of these eyes is about to run into, and how far off it is.
-- Asked for once or twice a punch, by whoever sees it: the blow itself is the server's
local pWep, pPly
local MOVES = { prop_physics = true, prop_physics_multiplayer = true, prop_physics_override = true, func_physbox = true, func_physbox_multiplayer = true, prop_dynamic = true }
local function Probe(heavy, held)
	if held then return "soft", 24 end -- it is in your other hand
	local tr = hg.FistTrace(pPly, heavy and (pWep.upKind == 1 and "upper" or "hook") or nil)
	if not tr or not tr.Hit or tr.HitSky then return end
	local dist = tr.StartPos:Distance(tr.HitPos)
	local ent = tr.Entity
	if not IsValid(ent) then return "hard", dist end
	if ent:IsPlayer() then
		local wep = ent:GetActiveWeapon()
		if IsValid(wep) and wep.GetBlocking and wep:GetBlocking() and ent:GetAimVector():Dot(pPly:GetAimVector()) < -0.3 then return "guard", dist end
		return "soft", dist
	end
	if ent:IsNPC() or ent:IsNextBot() or ent:IsRagdoll() then return "soft", dist end
	if MOVES[ent:GetClass()] or ent:IsWeapon() then return "prop", dist end
	return "hard", dist
end

-- How worked up you are: 0 hitting the air, 1 in the middle of a fight. Every blow that
-- lands on somebody (and every one you take) drives it up, a few quiet seconds bring it down
local heat = 0
local kick = { t = -10, much = 0, x = 0, y = 0, r = 0 }
F.Kick = kick
local cvView = CreateClientConVar("hg_fist_view", "1", true, false, "How much your view goes with your punches", 0, 2)
local cvFx = CreateClientConVar("hg_fist_screenfx", "1", true, false, "Screen effects of punches that land", 0, 1)

local function Shake(much, x, y, r)
	kick.t, kick.much, kick.x, kick.y, kick.r = CurTime(), much, x, y, r
end

-- your own head feels it land
local function OnLand(met, heavy, upper, right, kind, st)
	if not pWep:IsLocal() then return end
	st.hitSoft = met == "soft"
	if not met then return end
	local side = right and 1 or -1
	local much = (heavy and 1.9 or kind == 1 and 0.75 or kind == 2 and 1.15 or 1.35) * (met == "hard" and 1.15 or met == "prop" and 0.7 or met == "guard" and 0.8 or 1)
	if met == "soft" then heat = math.min(heat + 0.28 * much, 1) end
	much = much * (0.75 + 0.5 * heat)
	if upper then Shake(much, -1.5, 0.3 * side, 0.6 * side)
	else Shake(much, met == "soft" and 0.7 or -1.1, (kind == 3 or heavy) and 1.3 * side or 0.35 * side, -1.2 * side) end
end

hook.Add("HomigradDamage", "hg_fist_heat", function(ply) if ply == LocalPlayer() then heat = math.min(heat + 0.3, 1) end end)
hook.Add("Think", "hg_fist_heat", function() if heat > 0 then heat = math.max(heat - FrameTime() * 0.14, 0) end end)

-- your eyes go in behind the blow and come back with it (hg.KickView)
function F.View(ply, view)
	local wep = ply:GetActiveWeapon()
	local st = IsValid(wep) and wep.fistState
	if not st or not st.view or CurTime() - (st.seen or 0) > 0.1 or IsValid(ply:GetNWEntity("FakeRagdoll")) then return end
	local mul = cvView:GetFloat()
	if mul <= 0 then return end
	local V = st.view
	local late = CurTime() - kick.t
	local hot = late < 0.35 and st.hitSoft and 1 or 0
	-- into the air it stays calm; the more of a fight it is the wilder it gets
	st.wild = Lerp(math.min(FrameTime() * 14, 1), st.wild or 0, math.max(heat, hot))
	local k = mul * (0.5 + 0.75 * st.wild)
	local ang = view.angles
	local f, r = ang:Forward(), ang:Right()
	f.z = f.z * 0.4
	local shift = (f * V[1] + r * V[2] + UP * V[3]) * math.min(k, 1.3)
	view.origin = view.origin + shift
	st.shift, st.shiftAt = shift, FrameNumber()
	local p, y, ro = V[4] * k, V[5] * k, V[6] * k
	if late < 0.5 then
		-- the knock that comes back through the arm: a jolt, then a rattle that dies away
		local a = kick.much * mul
		local jolt = math.exp(-late * 13) * math.min(late / 0.018, 1)
		local rattle = math.exp(-late * 16)
		p = p + a * (kick.x * 2 * jolt + math.sin(late * 88) * 0.75 * rattle)
		y = y + a * (kick.y * 2 * jolt + math.sin(late * 73 + 1) * 0.6 * rattle)
		ro = ro + a * (kick.r * 2.2 * jolt + math.sin(late * 64 + 2) * 1.1 * rattle)
		view.fov = (view.fov or 90) - a * 2.6 * jolt
	end
	ang:RotateAroundAxis(ang:Right(), -p)
	ang:RotateAroundAxis(UP, y)
	ang:RotateAroundAxis(ang:Forward(), ro)
end

-- a blow that lands blurs the edges for an instant
hook.Add("RenderScreenspaceEffects", "hg_fist_land", function()
	local late = CurTime() - kick.t
	if late < 0 or late > 0.22 or not cvFx:GetBool() or not hg.BhopFX or not hg.BhopFX.Blur then return end
	local k = math.min(kick.much, 2.2) * 0.42 * (1 - Smooth(late / 0.2)) * (0.55 + 0.45 * heat)
	if k > 0.03 then hg.BhopFX.Blur(math.min(k, 0.9)) end
end)

-- What is carried from frame to frame, one for each pair of eyes. A mirror or the water draws you
-- a second time in the same frame, the way others see you: with one state for both, your own
-- hands took over that pose and jumped as soon as you looked down.
function F.State(wep)
	local key = hg.OtherEye and wep:IsLocal() and "fistMirror" or "fistState"
	local st, now = wep[key], CurTime()
	-- fists that were not up a moment ago come up from below
	if not st or now - (st.seen or 0) > 0.25 or now < st.seen then
		st = {}
		wep[key] = st
		-- (in a mirror they are where they are)
		local main = key == "fistMirror" and wep.fistState
		if main and now - (main.seen or 0) < 0.25 then st.ready = main.up end
	end
	return st
end

local input = {}
-- once a frame: what the hands are doing. body: the ragdoll, for someone who is down
function F.Step(wep, ply, st, own, body)
	if st.frame == FrameNumber() then return end
	st.frame = FrameNumber()
	local now = CurTime()
	local s = input
	s.now, s.dt = now, math.Clamp(now - (st.seen or now), 0, 0.1)
	s.clock = now -- a blow has its own way of stopping (META)
	s.wind, s.block = wep:PowerWind(), wep:GetBlocking()
	s.own = own
	s.windKind, s.upKind = wep:WindKind(), wep.upKind
	local vel = (body or ply):GetVelocity()
	local ground = body ~= nil or ply:OnGround()
	local speed = vel:Length2D()
	s.pace = math.Clamp(speed / 160, 0, 1) * (ground and 1 or 0)
	-- (off the ground the guard comes back up, but not for every bump)
	st.run = math.Approach(st.run or 0, ground and not body and speed > 215 and math.Clamp((speed - 190) / 70, 0, 1) or 0, s.dt * (ground and 4 or 1.6))
	s.run = Smooth(st.run)
	st.stride = (st.stride or 0) + s.dt * (4.2 + math.min(speed, 340) * 0.026)
	s.stride, s.seed = st.stride, ply:EntIndex()
	s.swing = not body and st.swing or math.sin(st.stride)
	-- whichever came last is the one you see
	s.act, s.at, s.kind, s.right = nil, nil, wep.jabKind, wep.jabRight
	if wep.jabAt then s.act, s.at = "punch", wep.jabAt end
	if wep.upAt and wep.upAt > (s.at or 0) then s.act, s.at = "hook", wep.upAt end
	if wep.pushAt and wep.pushAt > (s.at or 0) then s.act, s.at = "push", wep.pushAt end
	s.held = wep.PoundReady ~= nil and wep:PoundReady()
	st.held = s.held
	if wep.poundAt and wep.poundAt > (s.at or 0) then s.act, s.at, s.kind = "pound", wep.poundAt, wep.poundKind end
	pWep, pPly = wep, ply
	s.probe, s.onLand = Probe, not hg.OtherEye and OnLand or nil
	-- they drop as you land and float as you fall
	local vz = ground and 0 or vel.z
	s.fall = math.Clamp((st.vz or 0) < -120 and ground and -st.vz * 0.05 or -vz * 0.012, -5, 14)
	st.vz = Lerp(math.min(s.dt * (ground and 9 or 40), 1), st.vz or 0, vz)
	F.Eval(st, s)
	-- they trail a little when you look round
	local sx, sz = 0, 0
	if wep:IsLocal() and angle_difference then
		sx, sz = math.Clamp(angle_difference.y * 0.5, -1.2, 1.2), math.Clamp(angle_difference.p * 0.4, -0.9, 0.9)
	end
	st.sx, st.sz = LerpFT(0.2, st.sx or 0, sx), LerpFT(0.2, st.sz or 0, sz)
	st.seen = now
end

-- the same hands on a ragdoll: its arms are its own, so they are bent to where the fist
-- is, never further than they reach. w: how much of it, for coming and going
function F.PutOn(ent, st, side, eye, ang, w)
	local fist = Reference("fist")
	if not fist then return end
	local pose = side == "R" and st.R or st.L
	local open, hard = math.max(st.open, side == "R" and st.openR or st.openL), side == "R" and st.squeezeR or st.squeezeL
	local s = side == "R" and 1 or -1
	local pre = B .. side
	local arm, hand = ent:LookupBone(pre .. "_UpperArm"), ent:LookupBone(pre .. "_Hand")
	local am, hm = arm and ent:GetBoneMatrix(arm), hand and ent:GetBoneMatrix(hand)
	if not am or not hm then return end
	local f, r, u = ang:Forward(), ang:Right() * s, ang:Up()
	local shoulder = am:GetTranslation()
	local to = eye + f * pose[1] + r * pose[2] + u * pose[3]
	local pole = eye + f * pose[10] + r * pose[11] + u * pose[12]
	local was = hm:GetTranslation()
	hg.ReachLimb(ent, pre .. "_UpperArm", pre .. "_Forearm", pre .. "_Hand", LerpVector(w, was, to), pole - shoulder, 0.985)
	hm = ent:GetBoneMatrix(hand)
	if not hm then return end
	local pos = hm:GetTranslation()
	local point = (f * pose[4] + r * pose[5] + u * pose[6]):GetNormalized()
	point = Straight(ent, side, shoulder, pos, pole, point, open * 50)
	local ref = fist[side]
	local _, handAng = LocalToWorld(vector_origin, ref.turn, vector_origin, point:AngleEx(f * pose[7] + r * pose[8] + u * pose[9]))
	if w < 0.999 then
		local a, b, q = Quaternion(), Quaternion(), nil
		a:SetAngle(hm:GetAngles()) b:SetAngle(handAng)
		q = a:SLerp(b, w)
		handAng = q:Angle()
	end
	hm:SetAngles(handAng)
	ent:SetBoneMatrix(hand, hm)
	local flat = open > 0.01 and Reference("open") or nil
	flat = flat and flat[side].bones
	for name, v in pairs(ref.bones) do
		local b = ent:LookupBone(name)
		local m = b and ent:GetBoneMatrix(b)
		if m then
			local lp, la = v[1], v[2]
			local soft = hard < 0.99 and ref.loose[name]
			if soft then lp, la = LerpVector(hard, soft[1], lp), LerpAngle(hard, soft[2], la) end
			local o = flat and flat[name]
			if o then lp, la = LerpVector(open, lp, o[1]), LerpAngle(open, la, o[2]) end
			local p, a = LocalToWorld(lp, la, pos, handAng)
			m:SetTranslation(p)
			m:SetAngles(w < 0.999 and LerpAngle(w, m:GetAngles(), a) or a)
			ent:SetBoneMatrix(b, m)
		end
	end
end

-- the back goes with it, whichever way up they are: turned about its own length
function F.TwistOn(ent, st, eye, ang, w)
	local T = hg.PoseTools
	if not T then return end
	if st.bodyFrame ~= FrameNumber() then
		st.bodyFrame = FrameNumber()
		local dt = math.Clamp(FrameTime(), 0, 0.05)
		Spring(st, "bTurn", st.twist or 0, dt, 620, 36)
		Spring(st, "bLean", st.lean or 0, dt, 560, 36)
	end
	local turn, lean = math.Clamp(st.bTurn, -4.4, 4.4) * w, math.Clamp(st.bLean, -15, 24) * w
	if math.abs(turn) < 0.03 and math.abs(lean) < 0.4 then return end
	local right = ang:Right()
	for _, part in ipairs({ "Spine1", "Spine2" }) do
		local b = ent:LookupBone(B .. part)
		local m = b and ent:GetBoneMatrix(b)
		if m then
			local at = m:GetTranslation()
			T.TurnBone(ent, B .. part, at, m:GetAngles():Forward(), turn * 6.5, 0, vector_origin)
			T.TurnBone(ent, B .. part, at, right, -lean * 0.3, 0, vector_origin)
		end
	end
	local b = ent:LookupBone(B .. "Neck1")
	local m = b and ent:GetBoneMatrix(b)
	if m then T.TurnBone(ent, B .. "Neck1", m:GetTranslation(), m:GetAngles():Forward(), -turn * 11, 0, vector_origin) end
end

function F.Apply(wep, ply)
	local st = F.State(wep)

	local eye = hg.eye(ply)
	if not eye then return end
	local ang = ply:EyeAngles()

	local own = OwnEyes(wep)
	Legs(ply, st)
	F.Step(wep, ply, st, own)
	-- looking up or down at a run turns the head, not the arms
	if not own then ang.p = ang.p * (1 - 0.75 * Smooth(st.run or 0) * (1 - st.block)) end

	Body(wep, ply, st)
	-- Out of your own eyes everything is measured from the camera. It is somewhere else than the
	-- eyes as soon as you look up or down, and the fists have to look the same at every angle
	-- (what a punch does to the view is left out: the fist goes there on its own)
	if own and isvector(hg.viewAt) then
		eye = hg.viewAt
		if st.shift and st.shiftAt >= FrameNumber() - 1 then eye = eye - st.shift end
	end
	eye = eye + ang:Right() * st.sx + ang:Up() * st.sz
	if wep.rhandik then PutHand(wep, ply, "R", st.R, math.max(st.open, st.openR), st.squeezeR, st.firmR, st.longR, eye, ang) end
	if wep.lhandik then PutHand(wep, ply, "L", st.L, math.max(st.open, st.openL), st.squeezeL, st.firmL, st.longL, eye, ang) end
end