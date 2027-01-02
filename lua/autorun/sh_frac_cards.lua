-- What a player's round-end card looks like: paint, frame, back and the way it turns over. Bought with
-- the money from rounds (homigrad/xp), worn from Settings, Cards. Everybody sees everybody's.
--   hg.Cards.List      the things there are
--   hg.Cards.Of(ply)   what they wear: { paint = id, frame = id, back = id, flip = id }
--   drawn from homigrad/roundend/cl_roundend.lua: Paint, Back, Face, Flip
if SERVER then AddCSLuaFile() end
hg = hg or {}
hg.Cards = hg.Cards or {}
local C = hg.Cards

C.Slots = { "paint", "frame", "back", "flip" }
C.SlotName = { paint = "Colour", frame = "Edge", back = "Back", flip = "How it turns over" }
C.List = {
	{ id = "card_p_blood", slot = "paint", name = "Oxblood", price = 1500, col = Color(104, 16, 18) },
	{ id = "card_p_navy", slot = "paint", name = "Navy", price = 1500, col = Color(24, 44, 92) },
	{ id = "card_p_forest", slot = "paint", name = "Forest", price = 1500, col = Color(24, 66, 42) },
	{ id = "card_p_plum", slot = "paint", name = "Plum", price = 1500, col = Color(74, 28, 82) },
	{ id = "card_p_rust", slot = "paint", name = "Rust", price = 1800, col = Color(134, 62, 20) },
	{ id = "card_p_soot", slot = "paint", name = "Soot", price = 2000, col = Color(34, 34, 36) },
	{ id = "card_f_lacquer", slot = "frame", name = "Black lacquer", price = 2500 },
	{ id = "card_f_steel", slot = "frame", name = "Brushed steel", price = 3500, level = 6 },
	{ id = "card_f_copper", slot = "frame", name = "Copper", price = 4500, level = 10 },
	{ id = "card_f_blood", slot = "frame", name = "Dripping", price = 6000, level = 15 },
	{ id = "card_f_gold", slot = "frame", name = "Gold plated", price = 12000, level = 25 },
	{ id = "card_b_diamond", slot = "back", name = "Diamonds", price = 1200 },
	{ id = "card_b_stripe", slot = "back", name = "Pinstripe", price = 1200 },
	{ id = "card_b_cross", slot = "back", name = "Graves", price = 1800 },
	{ id = "card_b_eye", slot = "back", name = "The eye", price = 3000, level = 8 },
	{ id = "card_b_gold", slot = "back", name = "Gold leaf", price = 8000, level = 20 },
	{ id = "card_t_slow", slot = "flip", name = "Slow turn", price = 1500, len = 0.95 },
	{ id = "card_t_double", slot = "flip", name = "Twice over", price = 2500, len = 0.8 },
	{ id = "card_t_throw", slot = "flip", name = "Thrown", price = 3500, len = 0.7, level = 6 },
	{ id = "card_t_coin", slot = "flip", name = "Coin toss", price = 4500, len = 0.9, level = 10 },
	{ id = "card_t_slam", slot = "flip", name = "Slammed down", price = 6000, len = 0.75, level = 14 },
}
C.Entry = {}
for _, e in ipairs(C.List) do
	e.requiredLevel = e.level or 1
	C.Entry[e.id] = e
end

local NONE = {}
function C.Of(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return NONE end
	local raw = ply:GetNWString("hgCard", "")
	if ply.hgCardRaw ~= raw then
		ply.hgCardRaw, ply.hgCardLook = raw, {}
		for _, id in ipairs(string.Explode(";", raw)) do
			local e = C.Entry[id]
			if e then ply.hgCardLook[e.slot] = id end
		end
	end
	return ply.hgCardLook or NONE
end

if SERVER then
	util.AddNetworkString("hg_card_wear")
	local function Owns(ply, id) return XP and XP.PlayerOwns and XP.PlayerOwns(ply, id) end
	local function Wear(ply, look)
		local out = {}
		for _, slot in ipairs(C.Slots) do
			local e = C.Entry[look[slot] or ""]
			if e and e.slot == slot and Owns(ply, e.id) then out[#out + 1] = e.id end
		end
		return table.concat(out, ";")
	end
	net.Receive("hg_card_wear", function(_, ply)
		if (ply.hgCardNext or 0) > CurTime() then return end
		ply.hgCardNext = CurTime() + 0.1
		local slot, id = net.ReadString(), net.ReadString()
		if not C.SlotName[slot] then return end
		local look = table.Copy(C.Of(ply))
		look[slot] = id ~= "" and id or nil
		local raw = Wear(ply, look)
		ply:SetNWString("hgCard", raw)
		ply:SetPData("hg_card", raw)
	end)
	hook.Add("PlayerInitialSpawn", "hg_cards", function(ply)
		timer.Simple(3, function()
			if not IsValid(ply) then return end
			local look = {}
			for _, id in ipairs(string.Explode(";", ply:GetPData("hg_card", "") or "")) do
				local e = C.Entry[id]
				if e then look[e.slot] = id end
			end
			ply:SetNWString("hgCard", Wear(ply, look))
		end)
	end)
	return
end

---------------------------------------------------------------------------
-- drawing. All of it inside the card's own matrix: 0, 0 is its top left corner
---------------------------------------------------------------------------
local function K() return hg.Kit end
local function Look(card) return card.look or C.Of(card.ply) end

-- metal that catches light: bands along the edge that wander as the card moves
local METAL = {
	card_f_gold = { { 92, 58, 12 }, { 212, 158, 52 }, { 255, 236, 164 } },
	card_f_steel = { { 62, 66, 72 }, { 148, 154, 162 }, { 236, 240, 244 } },
	card_f_copper = { { 74, 30, 14 }, { 184, 96, 52 }, { 250, 198, 158 } },
}
local function Shade(m, k)
	local a, b, f = m[1], m[2], k * 2
	if k > 0.5 then a, b, f = m[2], m[3], k * 2 - 1 end
	return Lerp(f, a[1], b[1]), Lerp(f, a[2], b[2]), Lerp(f, a[3], b[3])
end
local function Metal(m, x, y, w, h, move, a)
	local long = math.max(w, h)
	local n = 40
	for i = 0, n - 1 do
		local p = i / n
		local v = 0.42 + 0.3 * math.sin(p * 9 + move * 2.2) + 0.2 * math.sin(p * 23 - move * 1.3 + 1)
		v = v + 0.5 * math.max(0, 1 - math.abs(p - (move * 0.13) % 1.6 + 0.3) * 9)
		local r, g, b = Shade(m, math.Clamp(v, 0, 1))
		surface.SetDrawColor(r, g, b, a or 255)
		local p0, p1 = math.floor(long * p), math.floor(long * (i + 1) / n)
		if w >= h then surface.DrawRect(x + p0, y, p1 - p0, h) else surface.DrawRect(x, y + p0, w, p1 - p0) end
	end
end
local function Move(card) return RealTime() * 0.55 + (card.hoverU or 0.5) * 2.4 * (card.hov or 0) + (card.slot or 0) * 0.7 end

-- the paper itself, before anything is printed on it
function C.Paint(card, w, h)
	local e = C.Entry[Look(card).paint or ""]
	if not e then return end
	local c = e.col
	surface.SetDrawColor(c.r, c.g, c.b, 122)
	surface.DrawRect(0, 0, w, h)
	K().Grad("d", 0, h * 0.35, w, h * 0.65, c.r, c.g, c.b, 120)
	draw.NoTexture()
end

-- the black playing card is dyed right through
local BLACK = Color(13, 13, 14)
function C.Dark(card)
	local e = C.Entry[Look(card).paint or ""]
	if not e then return BLACK end
	card.darkOf = card.darkOf or {}
	if card.darkOf[1] ~= e then card.darkOf = { e, Color(e.col.r * 0.42 + 4, e.col.g * 0.42 + 4, e.col.b * 0.42 + 4) } end
	return card.darkOf[2]
end

-- over everything: the edge
function C.Face(card, w, h)
	local id = Look(card).frame
	if not id then return end
	local k = K()
	draw.NoTexture()
	local t = math.max(3, math.floor(w * 0.026))
	local m = METAL[id]
	if m then
		local mv = Move(card)
		Metal(m, 0, 0, w, t, mv)
		Metal(m, 0, h - t, w, t, mv + 1.1)
		Metal(m, 0, t, t, h - t * 2, mv + 0.4)
		Metal(m, w - t, t, t, h - t * 2, mv + 1.7)
		surface.SetDrawColor(0, 0, 0, 150)
		surface.DrawOutlinedRect(t, t, w - t * 2, h - t * 2, 1)
		surface.SetDrawColor(m[3][1], m[3][2], m[3][3], 120)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		-- small plates over the mitred corners
		local s = t * 2.4
		for i = 0, 3 do
			local x, y = i % 2 == 0 and 0 or w, i < 2 and 0 or h
			local dx, dy = i % 2 == 0 and 1 or -1, i < 2 and 1 or -1
			local r, g, b = Shade(m, 0.55 + 0.35 * math.sin(mv * 1.4 + i * 1.9))
			local p = { { x = x, y = y }, { x = x + dx * s, y = y }, { x = x, y = y + dy * s } }
			if dx * dy < 0 then p[2], p[3] = p[3], p[2] end
			surface.SetDrawColor(r, g, b, 255)
			surface.DrawPoly(p)
			k.Line(x + dx * s, y, x, y + dy * s, 1, 0, 0, 0, 110)
		end
	elseif id == "card_f_lacquer" then
		for i = 0, t - 1 do
			local v = 10 + 46 * math.max(0, 1 - math.abs(i / t - 0.35) * 4)
			surface.SetDrawColor(v, v, v + 2, 255)
			surface.DrawOutlinedRect(i, i, w - i * 2, h - i * 2, 1)
		end
		surface.SetDrawColor(214, 208, 196, 170)
		surface.DrawOutlinedRect(t + 2, t + 2, w - t * 2 - 4, h - t * 2 - 4, 1)
	elseif id == "card_f_blood" then
		surface.SetDrawColor(74, 5, 6, 250)
		surface.DrawRect(0, 0, w, t)
		surface.DrawRect(0, 0, t * 0.6, h * 0.5)
		surface.DrawRect(w - t * 0.6, 0, t * 0.6, h * 0.36)
		local n, seed = 13, (card.slot or 1) * 3.7
		for i = 0, n - 1 do
			local u = k.Hash(i, seed)
			local len = (0.02 + 0.2 * u ^ 3 + 0.03 * u) * h
			local bw = w * (0.018 + 0.02 * k.Hash(i, seed + 9))
			local x = w * ((i + 0.2 + 0.6 * k.Hash(i, seed + 4)) / n)
			surface.SetDrawColor(74, 5, 6, 250)
			surface.DrawRect(x - bw / 2, t * 0.5, bw, len)
			k.Disc(x, t * 0.5 + len, bw * 0.62, 74, 5, 6, 250)
			draw.NoTexture()
			surface.SetDrawColor(176, 40, 36, 120)
			surface.DrawRect(x - bw * 0.22, t, math.max(1, bw * 0.16), len * 0.86)
		end
	end
	draw.NoTexture()
end

-- the back. True: it drew one (else the ordinary black one is drawn)
function C.Back(card, w, h)
	local look = Look(card)
	local id, paint = look.back, C.Entry[look.paint or ""]
	if not id and not paint then return end
	local k = K()
	local c = paint and paint.col or Color(22, 22, 24)
	draw.NoTexture()
	surface.SetDrawColor(c.r * 0.6 + 4, c.g * 0.6 + 4, c.b * 0.6 + 4, 255)
	surface.DrawRect(0, 0, w, h)
	k.Glow(w / 2, h / 2, w * 0.7, h * 0.6, c.r * 1.1, c.g * 1.1, c.b * 1.1, 130)
	draw.NoTexture()
	local i1 = math.max(6, w * 0.075)
	local r, g, b = 226, 220, 206
	local x0, y0, x1, y1 = i1, i1, w - i1, h - i1
	if id == "card_b_diamond" then
		local st = (x1 - x0) / 6
		local rows = math.floor((y1 - y0) / st + 0.5)
		local sy = (y1 - y0) / rows
		for iy = 0, rows - 1 do
			for ix = 0, 5 do
				local cx, cy = x0 + st * (ix + 0.5), y0 + sy * (iy + 0.5)
				local q = (ix + iy) % 2 == 0 and 0.42 or 0.24
				surface.SetDrawColor(r, g, b, (ix + iy) % 2 == 0 and 120 or 60)
				surface.DrawPoly({ { x = cx, y = cy - sy * q }, { x = cx + st * q, y = cy }, { x = cx, y = cy + sy * q }, { x = cx - st * q, y = cy } })
			end
		end
	elseif id == "card_b_stripe" then
		local n = 15
		for i = 0, n do
			surface.SetDrawColor(r, g, b, i % 3 == 0 and 130 or 48)
			surface.DrawRect(math.floor(x0 + (x1 - x0) * i / n), y0, 1, y1 - y0)
		end
	elseif id == "card_b_cross" then
		local st = (x1 - x0) / 4
		local rows = math.floor((y1 - y0) / st)
		local sy = (y1 - y0) / rows
		for iy = 0, rows - 1 do
			for ix = 0, 3 - iy % 2 do
				local cx, cy = x0 + st * (ix + 0.5 + (iy % 2) * 0.5), y0 + sy * (iy + 0.5)
				local a, q = 90 + 60 * k.Hash(ix, iy), st * 0.3
				surface.SetDrawColor(r, g, b, a)
				surface.DrawRect(cx - q * 0.14, cy - q, q * 0.28, q * 2)
				surface.DrawRect(cx - q * 0.6, cy - q * 0.5, q * 1.2, q * 0.28)
			end
		end
	elseif id == "card_b_eye" then
		local cx, cy, ew, eh = w / 2, h / 2, w * 0.34, w * 0.17
		for i = 1, 28 do
			local a = i / 28 * math.pi * 2
			local far = i % 2 == 0 and 0.62 or 0.5
			k.Line(cx + math.cos(a) * w * 0.4, cy + math.sin(a) * w * 0.27, cx + math.cos(a) * w * far * 0.72, cy + math.sin(a) * w * far, 1, r, g, b, 90)
		end
		draw.NoTexture()
		local up, lo = {}, {}
		for i = 0, 16 do
			local u = i / 16
			local x, y = cx - ew + ew * 2 * u, math.sin(u * math.pi) * eh
			up[#up + 1] = { x = x, y = cy - y }
			table.insert(lo, 1, { x = x, y = cy + y })
		end
		for _, p in ipairs(lo) do up[#up + 1] = p end
		surface.SetDrawColor(r, g, b, 215)
		surface.DrawPoly(up)
		-- it looks where you point
		local ox = ((card.hoverU or 0.5) - 0.5) * ew * 0.7 * (card.hov or 0) + math.sin(RealTime() * 0.7) * ew * 0.08
		k.Disc(cx + ox, cy, eh * 0.78, c.r * 0.7, c.g * 0.7, c.b * 0.7, 255)
		k.Disc(cx + ox, cy, eh * 0.4, 6, 6, 7, 255)
		k.Disc(cx + ox - eh * 0.2, cy - eh * 0.24, eh * 0.12, 240, 238, 230, 220)
		draw.NoTexture()
	elseif id == "card_b_gold" then
		local m, mv = METAL.card_f_gold, Move(card)
		Metal(m, x0, y0, x1 - x0, y1 - y0, mv, 235)
		-- where the leaf did not take
		for i = 1, 26 do
			local fx, fy = x0 + (x1 - x0) * k.Hash(i, 3), y0 + (y1 - y0) * k.Hash(i, 7)
			surface.SetDrawColor(c.r * 0.5, c.g * 0.5, c.b * 0.5, 190)
			surface.DrawRect(fx, fy, w * 0.05 * k.Hash(i, 11), h * 0.006 + h * 0.012 * k.Hash(i, 15))
		end
		k.Text("F", "FracK_Huge", w / 2, h / 2, Color(48, 28, 6), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 0)
		draw.NoTexture()
	end
	surface.SetDrawColor(r, g, b, 170)
	surface.DrawOutlinedRect(x0 - 3, y0 - 3, x1 - x0 + 6, y1 - y0 + 6, 1)
	surface.SetDrawColor(r, g, b, 60)
	surface.DrawOutlinedRect(x0 - 6, y0 - 6, x1 - x0 + 12, y1 - y0 + 12, 1)
	return true
end

-- the turn. f 0..1; how long it takes comes from FlipLen
function C.FlipLen(card)
	local e = C.Entry[Look(card).flip or ""]
	return e and e.len or 0.32
end
local F = {}
function C.Flip(card, f)
	local id = Look(card).flip
	if not id or f <= 0 or f >= 1 then return end
	F.sx, F.sy, F.rot, F.lift, F.dy, F.front = 1, 1, 0, 1, 0, f >= 0.5
	local up = math.sin(f * math.pi)
	if id == "card_t_slow" then
		local e = f * f * (3 - 2 * f)
		F.sx, F.front, F.lift, F.rot = math.abs(math.cos(e * math.pi)), e >= 0.5, 1 + up * 0.14, math.sin(f * math.pi * 2) * 3
	elseif id == "card_t_double" then
		local e = 1 - (1 - f) ^ 2
		local a = e * 3
		F.sx, F.front, F.lift = math.abs(math.cos(a * math.pi)), math.floor(a + 0.5) % 2 == 1, 1 + up * 0.12
	elseif id == "card_t_throw" then
		local e = 1 - (1 - f) ^ 3
		F.sx, F.front, F.rot = math.abs(math.cos(e * math.pi)), e >= 0.5, (1 - e) * -400
		F.lift, F.dy = 1 + (1 - e) * 0.35, (1 - e) * 0.5
	elseif id == "card_t_coin" then
		local a = (1 - (1 - f) ^ 1.6) * 3
		F.sy, F.front = math.abs(math.cos(a * math.pi)), math.floor(a + 0.5) % 2 == 1
		F.lift, F.dy = 1 + up * 0.22, -up * 0.34
	elseif id == "card_t_slam" then
		if f < 0.68 then
			local e = K().Out(f / 0.68)
			F.sx, F.front, F.lift, F.dy, F.rot = math.abs(math.cos(e * math.pi)), e >= 0.5, 1 + 0.4 * e, -0.12 * e, 7 * e
		else
			local e = ((f - 0.68) / 0.32) ^ 3
			F.lift, F.dy, F.rot, F.front = 1.4 - 0.4 * e, -0.12 * (1 - e), 7 * (1 - e), true
		end
	end
	return F
end