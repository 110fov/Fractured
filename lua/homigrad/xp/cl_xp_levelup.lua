-- A new level: a brush of paint over the top of the screen, the old number turns over into the
-- new one, what it paid and what the shop sells you from now on. Five seconds, then it is gone.
-- It waits until there is nothing in the way: menus, the round end, the opening of a round.
--   hg_xp_levelup_test [level]   plays it, for looking at

local K = hg.Kit
local U = K.U

K.Fonts("FracLevelUp", function(mk)
	mk("FracLU_Word", 40, 400, K.HEAD)
	mk("FracLU_Num", 66, 400, K.HEAD)
	mk("FracLU_Note", 22, 400)
end)

local LEN, TURN = 5.4, 0.62
local INTRO = 14 -- seconds a round start keeps to itself
local wait       -- { from, to, rank, money }
local show       -- the same, while it plays
local clear = 0  -- how long the screen has been free
local state, stateAt = nil, 0

net.Receive("hg_xp_levelup", function()
	local to, rank = net.ReadUInt(16), net.ReadString()
	net.ReadColor()
	local money, from = net.ReadUInt(32), net.ReadUInt(16)
	if wait then
		-- two in a row before the first was seen: one animation for both
		wait.to, wait.rank, wait.money = math.max(wait.to, to), rank, wait.money + money
	else
		wait = { from = from, to = to, rank = rank, money = money }
	end
end)

concommand.Add("hg_xp_levelup_test", function(_, _, args)
	local to = math.Clamp(math.floor(tonumber(args[1]) or LocalPlayer():GetNWInt("hg_xp_level", 1) + 1), 2, XP.Config.MaxLevel)
	show = nil
	wait = { from = to - 1, to = to, rank = (XP.GetRank(to)), money = XP.GetLevelReward(to) }
end)

-- what it is called in the shop
function hg.XPItemName(id)
	local item = hg.LoadoutItem and hg.LoadoutItem(id)
	if item and item.name then return item.name end
	local card = hg.Cards and hg.Cards.Entry[id]
	return card and card.name or id
end

local function ShopLine(from, to)
	local new = {}
	for _, o in ipairs(XP.OpensBetween(from, to)) do
		if not (XP.IsUnlocked and XP.IsUnlocked(o[1])) then new[#new + 1] = hg.XPItemName(o[1]) end
	end
	if #new == 0 then return end
	if #new == 1 then return "You can buy the " .. new[1] .. " now" end
	local text = new[1] .. ", " .. new[2]
	if #new == 2 then text = new[1] .. " and " .. new[2] end
	if #new > 2 then text = text .. " and " .. (#new - 2) .. " more" end
	return "You can buy these now: " .. text
end

local function Start()
	local s = wait
	wait, show = nil, s
	s.at, s.turned = RealTime(), false
	s.sub = s.money > 0 and "+$" .. string.Comma(s.money) or nil
	if XP.GetRank(s.to) ~= XP.GetRank(s.from) then s.sub = (s.sub and s.sub .. ",  " or "") .. "you are " .. (string.find(s.rank, "^[AEIOU]") and "an " or "a ") .. s.rank .. " now" end
	s.shop = ShopLine(s.from, s.to)
	-- paint that flies off when the number turns
	s.drops = {}
	for i = 1, 9 do
		s.drops[i] = { x = math.Rand(-1, 1), vx = math.Rand(-130, 130), vy = math.Rand(-190, -60), r = math.Rand(1.6, 4.2) }
	end
end

hook.Add("Think", "FracLevelUp", function()
	local now = zb and zb.ROUND_STATE
	if now ~= state then state, stateAt = now, RealTime() end
	if not wait or show then return end
	local free = (now == nil or now == 1 and RealTime() - stateAt > INTRO)
		and not IsValid(hg.FracRoundEndPanel) and not vgui.CursorVisible() and not gui.IsGameUIVisible()
	clear = free and clear + RealFrameTime() or 0
	if clear > 1.2 then clear = 0 Start() end
end)

-- a number on a card that turns over: sy is how much of it faces you
local function Turned(text, font, x, y, sy, col)
	if sy <= 0.02 then return end
	local m = Matrix()
	m:Translate(Vector(x, y, 0))
	m:Scale(Vector(1, sy, 1))
	m:Translate(Vector(-x, -y, 0))
	cam.PushModelMatrix(m, true)
	K.Text(text, font, x, y, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.5)
	cam.PopModelMatrix()
end

hook.Add("HUDPaint", "FracLevelUp", function()
	local s = show
	if not s then return end
	local t = RealTime() - s.at
	if t >= LEN then show = nil return end
	local out = 1 - K.InOut((t - (LEN - 0.6)) / 0.6)
	local cx, y = ScrW() / 2, U(122) - U(26) * (1 - K.Out(t / 0.35)) - U(14) * (1 - out)

	local old, new = tostring(s.from), tostring(s.to)
	local word = K.TextW("Level", "FracLU_Word")
	local numW = Lerp(K.InOut((t - TURN) / 0.25), K.TextW(old, "FracLU_Num"), K.TextW(new, "FracLU_Num"))
	local w = word + U(14) + numW
	local x = cx - w / 2

	-- the paint
	local bw, bh = w + U(110), U(84)
	local hit = math.max(1 - math.abs(t - TURN) / 0.3, 0)
	K.Glow(cx, y, bw * 0.75, bh * 1.1, 0, 0, 0, 110 * out * K.Out(t / 0.5))
	K.Stroke(cx - bw / 2 - U(3) * hit, y - bh / 2 - U(2) * hit, bw + U(6) * hit, bh + U(4) * hit, K.InOut(t / 0.42), 164 + 30 * hit, 30, 26, 245 * out)
	draw.NoTexture()
	local ft = t - TURN
	if ft > 0 and ft < 0.8 then
		for _, d in ipairs(s.drops) do
			local dx = cx + d.x * bw * 0.4 + U(d.vx) * ft
			local dy = y + bh * 0.2 * d.x + U(d.vy) * ft + U(520) * ft * ft
			K.Disc(dx, dy, U(d.r) * (1 - ft * 0.5), 172, 32, 27, 235 * (1 - ft / 0.8))
		end
		draw.NoTexture()
	end

	-- the word, and the number turning over
	local a = K.Out((t - 0.12) / 0.3) * out
	local pale = Color(240, 236, 228, 255 * a)
	K.Text("Level", "FracLU_Word", x, y + U(4), pale, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.5)
	local nx = x + word + U(14)
	if ft < 0 then
		Turned(old, "FracLU_Num", nx, y, 1 - K.InOut((ft + 0.16) / 0.16), pale)
	else
		if not s.turned then
			s.turned = true
			surface.PlaySound("fractured/cards/card_flip.wav")
		end
		Turned(new, "FracLU_Num", nx, y, math.max(K.Back(ft / 0.34), 0), pale)
	end

	-- what it brought
	local ly = y + bh / 2 + U(20)
	local k = K.Out((t - TURN - 0.25) / 0.35) * out
	if k > 0 then
		if s.sub then
			K.Text(K.Say("levelup sub", s.sub, 0.05), "FracLU_Note", cx, ly, Color(238, 234, 226, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 0.8)
			ly = ly + U(28)
		end
		local k2 = K.Out((t - TURN - 0.55) / 0.35) * out
		if s.shop and k2 > 0 then
			K.Text(K.Say("levelup shop", s.shop, 0.05), "FracLU_Note", cx, ly, Color(188, 183, 174, 255 * k2), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 0.8)
		end
	end
end)
