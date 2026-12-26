-- Who is talking once the round is over: a little box at the bottom of the round end
-- screen, over whichever screen that is (the cards, Hide and Seek's, a mode's own).
-- Everybody hears everybody then (sv_comunication.lua).
--   Looks at it alone: round_voice_test
hg = hg or {}
local K = hg.Kit
if not K then return end
local U = K.U

K.Fonts("roundvoice", function(mk)
	mk("FracRV_Name", 25, 600)
	mk("FracRV_Hint", 21, 400)
end)

local MOST = 4
local shown = {} -- { ply, name, k: how far it is in, v: how loud, last: heard }
local fake
local box, wide, tall = 0, nil, nil

local box_corner

local function Talking(ply)
	if fake and ply.hgFakeTalk then return true end
	return ply.hgTalks == true or ply:IsSpeaking()
end

local function Loud(ply)
	if fake and ply.hgFakeTalk then return math.abs(math.sin(RealTime() * 5 + ply:EntIndex())) * 0.7 + 0.1 end
	return math.Clamp(ply:VoiceVolume() * 2.2, 0, 1)
end

local function Collect()
	local now = RealTime()
	for _, ply in player.Iterator() do
		if Talking(ply) then
			local s
			for _, o in ipairs(shown) do if o.ply == ply then s = o break end end
			if not s and #shown < MOST then
				s = { ply = ply, k = 0, v = 0, seed = ply:EntIndex() % 7 + 1, bars = {} }
				shown[#shown + 1] = s
			end
			if s then
				s.last = now
				local n = ply.GetPlayerName and ply:GetPlayerName() or ""
				s.short = n ~= "" and n or ply:Nick()
				s.name = n ~= "" and n ~= ply:Nick() and n .. " (" .. ply:Nick() .. ")" or ply:Nick()
			end
		end
	end
	for i = #shown, 1, -1 do
		local s = shown[i]
		local on = IsValid(s.ply) and now - (s.last or 0) < 0.35
		s.k = K.To(s.k, on and 1 or 0, on and 16 or 9)
		s.v = K.To(s.v, on and Loud(s.ply) or 0, 18)
		if not on and s.k < 0.02 then table.remove(shown, i) end
	end
end

local function Key()
	local key = input.LookupBinding("+voicerecord")
	return key and string.upper(key) or nil
end

local function Draw()
	local h, pad = U(46), U(12)
	local x, y = U(40), ScrH() - U(18) - h
	local n = #shown
	local font = "FracRV_Name"
	-- nobody talks: the box says that you could
	local quiet = K.Out(1 - (n > 0 and 1 or 0))
	local key = Key()
	local hint = key and "Everybody can hear you. Hold " .. key .. " to talk" or "Everybody can hear everybody now"
	local want = 0
	-- the cards have their level and their buttons down there: on them it stands between the
	-- big card and the small ones, one name over the other
	local pnl = hg.FracRoundEndPanel
	local corner = IsValid(pnl) and not pnl.Closing
	local most = U(corner and 150 or 300)
	if corner and key then hint = "Hold " .. key .. " to talk" end
	if n == 0 then want = K.TextW(hint, "FracRV_Hint") + pad * 2 + U(30)
	else
		for _, s in ipairs(shown) do
			s.w = K.TextW(K.Fit(corner and s.short or s.name, font, most), font) + U(corner and 44 or 62)
			if corner then want = math.max(want, s.w + U(8)) else want = want + (s.w + U(8)) * s.k end
		end
		want = want + pad * 2
	end
	local high = h
	if corner and n > 0 then high = 0 for _, s in ipairs(shown) do high = high + h * 0.86 * s.k end high = math.max(high + h * 0.14, h) end
	if corner ~= box_corner then wide, tall, box_corner = want, high, corner end
	wide, tall = K.To(wide or want, want, 14), K.To(tall or high, high, 14)
	local a = 255 * box
	if corner then x, y = ScrW() * 0.347, ScrH() * 0.855 - tall + (1 - box) * U(40) else y = y + (1 - box) * U(40) end
	K.Paper(x, y, wide, corner and tall or h, 18, 17, 16, 0.86 * a, 5, 0.8)
	if n == 0 then
		K.Disc(x + pad + U(7), y + h / 2, U(5), 150, 146, 138, a * (0.45 + 0.2 * math.sin(RealTime() * 2)) * quiet)
		draw.SimpleText(hint, "FracRV_Hint", x + pad + U(24), y + h / 2, Color(168, 164, 156, a * quiet), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		return
	end
	local at = x + pad
	for _, s in ipairs(shown) do
		local k = K.Out(s.k)
		local sa = a * k
		-- the louder, the further the bars go
		for i = 1, 4 do
			local want2 = math.Clamp(s.v * (0.55 + 0.6 * math.abs(math.sin(RealTime() * (9 + i * 2.3) + i * 1.7))), 0.08, 1)
			s.bars[i] = K.To(s.bars[i] or 0, want2, 22)
			local bh = math.max(U(4), h * 0.6 * s.bars[i])
			surface.SetDrawColor(226, 221, 210, sa * (0.55 + 0.45 * s.bars[i]))
			surface.DrawRect(at + (i - 1) * U(7), y + h / 2 - bh / 2, U(4), bh)
		end
		local dead = IsValid(s.ply) and not s.ply:Alive()
		draw.SimpleText(K.Fit(corner and s.short or s.name, font, most), font, at + U(38), y + h / 2 + (1 - k) * U(8), Color(dead and 176 or 232, dead and 170 or 228, dead and 162 or 219, sa), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if corner then y = y + h * 0.86 * s.k else at = at + (s.w + U(8)) * s.k end
	end
end

-- over the panels: the round end is one
hook.Add("PostRenderVGUI", "hg_round_voice", function()
	local on = fake and RealTime() < fake or zb and zb.ROUND_STATE == 3 and not gui.IsGameUIVisible()
	if fake and RealTime() >= fake then
		fake = nil
		for _, p in player.Iterator() do p.hgFakeTalk = nil end
	end
	box = K.To(box, on and 1 or 0, 7)
	if box < 0.01 then if #shown > 0 then shown = {} end return end
	Collect()
	Draw()
end)

concommand.Add("round_voice_test", function()
	fake = RealTime() + 12
	local i = 0
	for _, p in player.Iterator() do i = i + 1 p.hgFakeTalk = i <= 3 or nil end
end)