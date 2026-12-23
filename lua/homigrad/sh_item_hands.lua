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
}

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