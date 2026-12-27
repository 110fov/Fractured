-- Throws, shared by the server (when and where the thing leaves the hand:
-- sv_item_hands.lua) and the clients (what the arms do: cl_item_hands.lua).
-- A throw is a path the hand runs along: { time, forward, right, up } from the middle of
-- the shoulders, for the right hand (the left one is mirrored). It passes every point with
-- the speed it has there, so the thing leaves with the arm still going forward and down.

hg = hg or {}
hg.ItemMoves = hg.ItemMoves or {}
local M = hg.ItemMoves

-- release: the hand opens. both: two hands, the path is the middle between them.
-- lean / twist: what the back does, forward and to the left. fingers, palm: where they point
M.TOSS = {
	-- over the shoulder and down
	{
		release = 0.36, len = 0.9,
		hand = { { 0, 12, 6, -7 }, { 0.13, 4, 11, 3 }, { 0.24, -4, 11.5, 11 }, { 0.36, 18, 6.5, 5 }, { 0.42, 20, 3, -3 }, { 0.54, 14, -2, -14 }, { 0.72, 9, 0, -19 }, { 0.9, 10, 4, -15 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.24, -0.5, 0.1, 0.9 }, { 0.36, 0.85, 0, -0.3 }, { 0.54, 0.4, -0.2, -0.9 }, { 0.9, 0.6, 0, -0.7 } },
		palm = { { 0, 0.2, -0.9, 0.1 }, { 0.24, 0.85, -0.3, 0.3 }, { 0.36, -0.35, -0.35, -0.8 }, { 0.54, -0.8, -0.5, -0.1 }, { 0.9, -0.2, -0.9, 0 } },
		lean = { { 0, 0, 0, 0 }, { 0.24, -7, -16, 0 }, { 0.38, 9, 9, 0 }, { 0.54, 17, 16, 0 }, { 0.9, 0, 0, 0 } },
	},
	-- round the side, flat
	{
		release = 0.35, len = 0.9,
		hand = { { 0, 12, 6, -7 }, { 0.14, 3, 14, -6 }, { 0.25, -6, 17.5, -4 }, { 0.35, 10, 15.5, -5 }, { 0.42, 18, 7, -8 }, { 0.54, 14, -5, -12 }, { 0.72, 9, -3, -18 }, { 0.9, 10, 4, -15 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.25, -0.4, 0.9, 0 }, { 0.35, 0.65, 0.7, -0.1 }, { 0.54, 0.6, -0.7, -0.4 }, { 0.9, 0.6, 0, -0.7 } },
		palm = { { 0, 0.2, -0.9, 0.1 }, { 0.25, 0.9, 0.35, 0.2 }, { 0.35, 0.65, -0.7, 0 }, { 0.54, -0.7, -0.6, 0 }, { 0.9, -0.2, -0.9, 0 } },
		lean = { { 0, 0, 0, 0 }, { 0.25, 1, -24, 0 }, { 0.38, 8, 10, 0 }, { 0.54, 12, 24, 0 }, { 0.9, 0, 0, 0 } },
	},
	-- from beside the hip, low
	{
		release = 0.34, len = 0.88,
		hand = { { 0, 12, 6, -7 }, { 0.13, 4, 9, -15 }, { 0.23, -7, 10.5, -16 }, { 0.34, 11, 8, -16 }, { 0.42, 17, 6, -11 }, { 0.54, 16, 4, -8 }, { 0.72, 11, 4, -13 }, { 0.88, 10, 4, -15 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.23, -0.4, 0, -0.9 }, { 0.34, 0.6, 0, -0.75 }, { 0.54, 0.9, 0, 0.2 }, { 0.88, 0.6, 0, -0.7 } },
		palm = { { 0, 0.2, -0.9, 0.1 }, { 0.23, 0.85, -0.4, 0 }, { 0.34, 0.6, -0.4, 0.6 }, { 0.54, 0, -0.6, 0.75 }, { 0.88, -0.2, -0.9, 0 } },
		lean = { { 0, 0, 0, 0 }, { 0.23, 7, -13, 0 }, { 0.36, 15, 5, 0 }, { 0.54, 11, 9, 0 }, { 0.88, 0, 0, 0 } },
	},
	-- something big: up over the head with both hands and down in front
	{
		release = 0.44, len = 1.05, both = true,
		hand = { { 0, 13, 0, -9 }, { 0.17, 9, 0, 6 }, { 0.3, 0, 0, 14 }, { 0.44, 18, 0, 6 }, { 0.5, 19, 0, -2 }, { 0.64, 13, 0, -14 }, { 0.84, 10, 0, -17 }, { 1.05, 11, 0, -14 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.3, -0.35, 0, 0.9 }, { 0.44, 0.9, 0, 0.1 }, { 0.64, 0.5, 0, -0.85 }, { 1.05, 0.6, 0, -0.7 } },
		palm = { { 0, 0, -0.9, 0.3 }, { 0.3, 0.3, -0.9, 0.2 }, { 0.44, 0, -0.9, -0.3 }, { 0.64, -0.4, -0.9, 0 }, { 1.05, 0, -0.9, 0 } },
		lean = { { 0, 0, 0, 0 }, { 0.28, -10, 0, 0 }, { 0.46, 12, 0, 0 }, { 0.62, 24, 0, 0 }, { 1.05, 0, 0, 0 } },
	},
	-- something big: swung out from the hip
	{
		release = 0.42, len = 1, both = true,
		hand = { { 0, 13, 0, -9 }, { 0.16, 7, 5, -13 }, { 0.28, 3, 9, -13 }, { 0.42, 17, 3, -11 }, { 0.49, 19, -2, -11 }, { 0.62, 15, -6, -14 }, { 0.8, 11, -2, -17 }, { 1, 11, 0, -14 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.28, 0.6, 0.5, -0.5 }, { 0.42, 0.9, 0.1, -0.3 }, { 0.62, 0.8, -0.4, -0.4 }, { 1, 0.6, 0, -0.7 } },
		palm = { { 0, 0, -0.9, 0.3 }, { 0.28, 0.4, -0.7, 0.5 }, { 0.42, 0.2, -0.8, 0.5 }, { 0.62, 0, -0.8, 0.5 }, { 1, 0, -0.9, 0 } },
		lean = { { 0, 0, 0, 0 }, { 0.28, 9, -26, 0 }, { 0.44, 12, 8, 0 }, { 0.62, 11, 24, 0 }, { 1, 0, 0, 0 } },
	},
	-- Thrown at somebody, as hard as they can. off: what the free hand does (it aims, then is
	-- pulled in). step: the front foot, forward and up. hips: how far they go, forward and down.
	-- over the shoulder: knives, hammers, axes, bottles
	{
		release = 0.38, len = 1.1,
		hand = { { 0, 13, 6, -7 }, { 0.12, 5, 10.5, 1 }, { 0.23, -6, 12.5, 10 }, { 0.3, -6, 11, 13 }, { 0.38, 16, 7.5, 9 }, { 0.44, 21, 3, 0 }, { 0.56, 15, -6, -13 }, { 0.78, 8, -3, -19 }, { 1.1, 10, 5, -15 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.23, -0.35, 0.15, 0.95 }, { 0.31, -0.45, 0, 0.9 }, { 0.38, 0.85, 0, 0.35 }, { 0.44, 0.75, -0.1, -0.6 }, { 0.58, 0.2, -0.3, -0.95 }, { 1.1, 0.6, 0, -0.7 } },
		palm = { { 0, 0.2, -0.9, 0.1 }, { 0.23, 0.9, -0.25, 0.3 }, { 0.31, 0.85, -0.3, 0.35 }, { 0.38, 0.35, -0.5, -0.8 }, { 0.58, -0.85, -0.45, 0 }, { 1.1, -0.2, -0.9, 0 } },
		off = { { 0, 10, 6, -10 }, { 0.16, 16, 4, 0 }, { 0.29, 18, 3, 2 }, { 0.4, 8, 9, -7 }, { 0.56, 1, 11.5, -15 }, { 0.8, 4, 9, -18 }, { 1.1, 8, 6, -17 } },
		lean = { { 0, 0, 0, 0 }, { 0.26, -13, -30, 0 }, { 0.38, 5, 4, 0 }, { 0.52, 24, 30, 0 }, { 0.75, 14, 16, 0 }, { 1.1, 0, 0, 0 } },
		step = { { 0, 0, 0, 0 }, { 0.12, 1, 6, 0 }, { 0.24, 9, 5.5, 0 }, { 0.34, 15, 0, 0 }, { 0.72, 15, 0, 0 }, { 0.9, 7, 3, 0 }, { 1.1, 0, 0, 0 } },
		hips = { { 0, 0, 0, 0 }, { 0.22, -4, 1.5, 0 }, { 0.38, 6, 3, 0 }, { 0.54, 10, 3.6, 0 }, { 0.75, 7, 2, 0 }, { 1.1, 0, 0, 0 } },
	},
	-- round the side, the whole arm like a pitcher: bricks, pipes, mugs
	{
		release = 0.38, len = 1.1,
		hand = { { 0, 13, 6, -7 }, { 0.12, 5, 13, -7 }, { 0.23, -6, 18, -3 }, { 0.3, -7, 19, 1 }, { 0.38, 12, 16, 3 }, { 0.44, 20, 8, -2 }, { 0.56, 13, -7, -11 }, { 0.78, 7, -4, -18 }, { 1.1, 10, 5, -15 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.23, -0.5, 0.75, 0.3 }, { 0.31, -0.35, 0.85, 0.35 }, { 0.38, 0.75, 0.6, 0.1 }, { 0.44, 0.9, -0.2, -0.3 }, { 0.58, 0.35, -0.8, -0.5 }, { 1.1, 0.6, 0, -0.7 } },
		palm = { { 0, 0.2, -0.9, 0.1 }, { 0.23, 0.85, 0.35, 0.35 }, { 0.31, 0.9, 0.3, 0.2 }, { 0.38, 0.55, -0.75, -0.2 }, { 0.58, -0.75, -0.5, -0.2 }, { 1.1, -0.2, -0.9, 0 } },
		off = { { 0, 10, 6, -10 }, { 0.16, 15, 5, -3 }, { 0.29, 16, 4, -2 }, { 0.4, 6, 11, -8 }, { 0.56, -2, 13, -13 }, { 0.8, 3, 10, -18 }, { 1.1, 8, 6, -17 } },
		lean = { { 0, 0, 0, 0 }, { 0.26, -5, -40, 0 }, { 0.38, 8, 0, 0 }, { 0.52, 19, 38, 0 }, { 0.75, 11, 20, 0 }, { 1.1, 0, 0, 0 } },
		step = { { 0, 0, 0, 0 }, { 0.12, 1, 5, 0 }, { 0.24, 9, 4.5, 0 }, { 0.34, 15, 0, 0 }, { 0.72, 15, 0, 0 }, { 0.9, 7, 3, 0 }, { 1.1, 0, 0, 0 } },
		hips = { { 0, 0, 0, 0 }, { 0.22, -4, 2.5, 0 }, { 0.38, 6, 4, 0 }, { 0.54, 9, 4.5, 0 }, { 0.75, 6, 2.5, 0 }, { 1.1, 0, 0, 0 } },
	},
	-- a spear: drawn straight back beside the ear, driven straight out
	{
		release = 0.38, len = 1.15,
		hand = { { 0, 13, 6, -7 }, { 0.12, 4, 9, 4 }, { 0.24, -9, 10, 7 }, { 0.3, -9, 9.5, 8 }, { 0.38, 15, 7.5, 9 }, { 0.45, 22, 4.5, 5 }, { 0.6, 17, -2, -9 }, { 0.82, 9, -1, -18 }, { 1.15, 10, 5, -15 } },
		fingers = { { 0, 0.8, 0, 0.3 }, { 0.24, 0.1, 0.35, 0.95 }, { 0.31, 0.1, 0.3, 0.95 }, { 0.38, 0.45, 0, 0.85 }, { 0.46, 0.95, 0, -0.1 }, { 0.62, 0.35, -0.2, -0.9 }, { 1.15, 0.6, 0, -0.7 } },
		palm = { { 0, 0.2, -0.9, 0.1 }, { 0.24, 0.6, -0.75, 0.2 }, { 0.31, 0.65, -0.7, 0.2 }, { 0.38, 0.75, -0.5, -0.4 }, { 0.62, -0.8, -0.5, -0.2 }, { 1.15, -0.2, -0.9, 0 } },
		off = { { 0, 10, 6, -10 }, { 0.16, 17, 3, 1 }, { 0.3, 19, 2, 4 }, { 0.41, 9, 8, -5 }, { 0.58, 0, 12, -14 }, { 0.82, 4, 9, -18 }, { 1.15, 8, 6, -17 } },
		lean = { { 0, 0, 0, 0 }, { 0.27, -16, -34, 0 }, { 0.39, 6, 4, 0 }, { 0.54, 26, 28, 0 }, { 0.8, 14, 14, 0 }, { 1.15, 0, 0, 0 } },
		step = { { 0, 0, 0, 0 }, { 0.12, 1, 6, 0 }, { 0.24, 11, 6, 0 }, { 0.35, 18, 0, 0 }, { 0.75, 18, 0, 0 }, { 0.95, 8, 3, 0 }, { 1.15, 0, 0, 0 } },
		hips = { { 0, 0, 0, 0 }, { 0.24, -5, 2, 0 }, { 0.38, 7, 4, 0 }, { 0.56, 12, 5, 0 }, { 0.8, 8, 2.5, 0 }, { 1.15, 0, 0, 0 } },
	},
}
-- every hard throw lets go after this long
M.WINDUP = 0.38
M.WINDUP_BOTH = 0.43 -- something big, with both hands (the two "both" ones above)
local SIDE = { weapon_brick = true, weapon_leadpipe = true, weapon_hg_mug = true }
local SPEAR = { weapon_hg_spear = true, weapon_hg_spear_pro = true, weapon_hg_spear_knife = true }
function M.PickThrow(ply, wep)
	local class = wep:GetClass()
	if SPEAR[class] then return 8 end
	if wep.HoldToThrow then return math.random(4, 5) end
	-- mostly its own way, now and then the other one
	local own = SIDE[class] and 7 or 6
	local kind = ply.fracThrowLast == own and math.random(3) == 1 and 13 - own or own
	ply.fracThrowLast = kind
	return kind
end

-- the speed at every point: from the one before it to the one after it
for _, kind in ipairs(M.TOSS) do
	for _, keys in pairs(kind) do
		if istable(keys) then
			for i, k in ipairs(keys) do
				local a, b = keys[i - 1], keys[i + 1]
				for c = 2, 4 do k[c + 3] = a and b and (b[c] - a[c]) / (b[1] - a[1]) or 0 end
			end
		end
	end
end

-- where a path is at time t: three numbers
function M.At(keys, t)
	local a, b = keys[1], nil
	if t <= a[1] then return a[2], a[3], a[4] end
	for i = 2, #keys do
		b = keys[i]
		if t < b[1] then break end
		a = b
	end
	if a == b then return a[2], a[3], a[4] end
	local len = b[1] - a[1]
	local x = (t - a[1]) / len
	local x2, x3 = x * x, x * x * x
	local h1, h2, h3, h4 = 2 * x3 - 3 * x2 + 1, (x3 - 2 * x2 + x) * len, 3 * x2 - 2 * x3, (x3 - x2) * len
	return a[2] * h1 + a[5] * h2 + b[2] * h3 + b[5] * h4,
		a[3] * h1 + a[6] * h2 + b[3] * h3 + b[6] * h4,
		a[4] * h1 + a[7] * h2 + b[4] * h3 + b[7] * h4
end

-- how it flies off: where you look, and further down than that
local DOWN = { 17, 8, 5, 20, 7 }
function M.Speed(ply, power, kind)
	local a = ply:EyeAngles()
	a.p = math.Clamp(a.p + (DOWN[kind or 1] or 8), -35, 62)
	return ply:GetVelocity() + a:Forward() * (power or 120) * 1.7
end

-- One of the throws, not the same twice in a row. both: it takes two hands
function M.PickToss(ply, both)
	local down = ply:EyeAngles().p
	local a, b
	if both then a, b = 4, 5
		if down > 38 then a = 5 end
	elseif down > 38 then a, b = 3, 1
	else a, b = 1, 2 end
	local kind = a
	if a ~= b and (ply.fracTossLast == a or math.random(3) == 1) then kind = b end
	ply.fracTossLast = kind
	return kind
end