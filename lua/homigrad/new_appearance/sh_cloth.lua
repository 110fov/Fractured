-- fractured: clothes with colours of their own (the keffiyeh, its pattern, the qamis), and a
-- colour for everything else that is worn: hats, masks, scarves, bags.
-- A look keeps them in look.AColors, one number per part (0xRRGGBB): "pattern", or for the rest
-- the name of the thing itself, "fedora". One without a number looks the way it was made. On the server they are
-- checked and travel with the list of what is worn, as list.colors, so everything that hands
-- that list on (ragdolls, the killcam, portraits, cut off heads) has the colours as well
hg = hg or {}
hg.Cloth = hg.Cloth or {}
local C = hg.Cloth

-- id, what it is called in the menu, colour when nothing was picked
C.Parts = {
	{ "keffiyeh", "Keffiyeh", 0xECE8DE },
	{ "pattern", "Pattern", 0x1C1C1E },
	{ "qamis", "Qamis", 0x242426 },
}
C.Default = {}
for _, p in ipairs(C.Parts) do C.Default[p[1]] = p[3] end

local band, rshift, floor = bit.band, bit.rshift, math.floor

function C.Number(c)
	local function part(v) return math.Clamp(floor(tonumber(v) or 255), 0, 255) end
	return part(c.r) * 65536 + part(c.g) * 256 + part(c.b)
end
function C.Color(n)
	return Color(band(rshift(n, 16), 255), band(rshift(n, 8), 255), band(n, 255))
end

-- a round that gives everybody the colour of their team: the qamis is in it as well. look: a copy
-- of their look, before it is put on
function C.Team(look, col)
	look.AColors = istable(look.AColors) and look.AColors or {}
	look.AColors.qamis = C.Number(col)
end

-- what can be coloured on one thing that is worn
function C.PartsOf(key)
	local a = hg.Accessories and hg.Accessories[key]
	if not a or not a.model then return {} end
	return a.dye or { key }
end

-- a look from before the keffiyeh that left the face open was taken out
function C.Old(list)
	if not istable(list) then return end
	for i, key in ipairs(list) do if key == "keffiyeh open" then list[i] = "keffiyeh" end end
end

-- a copy of the list of what is worn, with the colours of the parts that are on it: only those,
-- and only real colours. This comes from the clients
function C.Worn(list, colors)
	if not istable(list) then return list end
	local out, has = {}, istable(colors)
	for i, key in ipairs(list) do
		out[i] = key
		for _, part in ipairs(has and C.PartsOf(key) or {}) do
			local v = colors[part]
			if isnumber(v) and v >= 0 and v <= 0xFFFFFF then
				out.colors = out.colors or {}
				out.colors[part] = floor(v)
			end
		end
	end
	return out
end
