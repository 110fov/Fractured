-- Who is talking, bottom right: the name, and their voice as a row of ink strokes that runs out of it.
-- Takes the place of the game's own grey boxes.
hg = hg or {}
local K = hg.Kit
if not K then return end
local U = function(n) return K.U(n) end
local cv = CreateClientConVar("hg_voice_list", "1", true, false, "Who is talking, bottom right: 0 the game's own boxes, 1 the new list", 0, 1)
if hg.settings and hg.settings.Add then hg.settings:Add({ category = "UI", convar = "hg_voice_list", title = "New voice list", desc = "The list of who is talking, bottom right. Off: the game's own boxes." }) end

local BARS = 26
local on, order = {}, {}

local function Start(ply)
	if not IsValid(ply) then return end
	local v = on[ply]
	if not v then
		v = { ply = ply, k = 0, y = nil, bars = {}, at = 0, seed = ply:EntIndex() * 7.3, slow = 0 }
		for i = 1, BARS do v.bars[i] = 0 end
		on[ply] = v
		order[#order + 1] = v
	end
	v.off = nil
	v.name = ply:Nick()
end
local function Stop(ply) local v = on[ply] if v then v.off = RealTime() end end

-- the gamemode's functions make the grey boxes: they are swapped, not hooked, so the other hooks still run
local function Swap()
	local gm = gmod.GetGamemode()
	if not gm or gm.fracVoice then return end
	gm.fracVoice = true
	local a, b = gm.PlayerStartVoice, gm.PlayerEndVoice
	gm.PlayerStartVoice = function(self, ply, ...)
		if cv:GetBool() then Start(ply) return end
		if a then return a(self, ply, ...) end
	end
	gm.PlayerEndVoice = function(self, ply, ...)
		Stop(ply)
		if b then return b(self, ply, ...) end
	end
end
hook.Add("InitPostEntity", "hg_voice_list", Swap)
timer.Simple(0, Swap)

local function Volume(v)
	if v.fake then return math.abs(math.sin(RealTime() * 6 + v.seed) * math.sin(RealTime() * 2.3)) * 0.4 end
	if not v.ply:IsSpeaking() then return 0 end
	local vol = v.ply:VoiceVolume()
	-- (your own microphone reads nothing without voice_loopback)
	if v.ply == LocalPlayer() and vol <= 0 then return 0.1 + 0.14 * math.abs(math.sin(RealTime() * 9) * math.sin(RealTime() * 3.7)) end
	return vol
end

hook.Add("HUDPaint", "hg_voice_list", function()
	if #order == 0 then return end
	local now, dt = RealTime(), RealFrameTime()
	local w, h = ScrW(), ScrH()
	local rowH, right = U(50), w - U(38)
	local base = h - U(168)
	local n = 0
	for i = #order, 1, -1 do
		local v = order[i]
		if not IsValid(v.ply) then on[v.ply] = nil table.remove(order, i) continue end
		if v.off and now - v.off > 0.35 then
			v.k = math.max(v.k - dt * 5, 0)
			if v.k <= 0 then on[v.ply] = nil table.remove(order, i) end
		else v.k = math.min(v.k + dt * 7, 1) end
	end
	for i = #order, 1, -1 do
		local v = order[i]
		n = n + 1
		if n > 7 then break end
		local want = base - (n - 1) * rowH
		v.y = v.y and K.To(v.y, want, 14) or want
		local k = K.Out(v.k)
		if now > v.at then
			v.at = now + 0.032
			table.remove(v.bars)
			table.insert(v.bars, 1, math.Clamp(Volume(v) * 2.4, 0, 1))
		end
		v.slow = K.To(v.slow, v.bars[1], 9)
		local x, y = right + (1 - k) * U(90), v.y
		local a = 255 * k
		local dead = not v.ply:Alive()
		local mine = v.ply == LocalPlayer()
		surface.SetFont("FracK_Text")
		local name = K.Fit(v.name, "FracK_Text", U(230))
		local tw, th = surface.GetTextSize(name)
		-- a dark breath of paint behind it, so that it reads over anything
		K.Grad("r", x - tw - U(210), y - rowH / 2 + U(2), tw + U(248), rowH - U(4), 0, 0, 0, 165 * k)
		-- the spot by the name swells with the voice
		local r = U(4) + U(5) * v.slow
		local cr, cg, cb = 196, 48, 40
		if dead then cr, cg, cb = 120, 118, 114 elseif mine then cr, cg, cb = 226, 222, 212 end
		K.Disc(x - U(4), y, r, cr, cg, cb, a)
		draw.NoTexture()
		local lit = 170 + 80 * v.slow
		if dead then lit = lit * 0.65 end
		K.Text(name, "FracK_Text", x - U(20), y, Color(lit, lit * 0.985, lit * 0.95, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		-- what was just said runs away to the left and dries out
		local bx = x - U(34) - tw
		for b = 1, BARS do
			local p = (b - 1) / BARS
			local e = v.bars[b]
			local bh = U(2) + (rowH * 0.62) * e * (0.75 + 0.5 * K.Hash(b + math.floor(v.seed), 3))
			local bw = math.max(1, U(3) * (1 - p * 0.6))
			local fade = (1 - p) ^ 1.3
			surface.SetDrawColor(cr, cg, cb, a * fade * (0.35 + 0.65 * math.min(e * 3, 1)))
			surface.DrawRect(math.floor(bx - b * U(6)), math.floor(y - bh / 2), bw, math.ceil(bh))
		end
	end
end)

concommand.Add("voice_list_test", function()
	for i, p in ipairs(player.GetAll()) do
		if i > 4 then break end
		Start(p)
		on[p].fake = true
		timer.Simple(4 + i, function() Stop(p) end)
	end
end)