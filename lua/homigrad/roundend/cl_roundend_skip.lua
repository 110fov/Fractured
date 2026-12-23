-- Round-end skip vote: client side (server: sv_roundend_skip.lua).
-- A small "SKIP  n / need" button sits above CONTINUE on the round-end screen.
-- It attaches itself to whatever screen is up (hg.FracRoundEndPanel), so every
-- mode's round end gets it. Console: hg_roundend_skip toggles your vote.

local SKIP = { active = false, count = 0, need = 1, passed = false, mine = false, at = 0 }
hg.FracRoundEndSkip = SKIP

local K = hg.Kit
local function U(n) return math.floor(n * ScrH() / 1080) end

net.Receive("frac_re_skipstate", function()
	SKIP.active = net.ReadBool()
	SKIP.count = net.ReadUInt(8)
	SKIP.need = net.ReadUInt(8)
	SKIP.passed = net.ReadBool()
	SKIP.mine = net.ReadBool()
	SKIP.endTime = net.ReadFloat()
	SKIP.at = RealTime()
	-- the server pulled the end in: CONTINUE's countdown follows it
	local RE = hg.FracRoundEndData
	if SKIP.passed and RE and RE.endTime and SKIP.endTime > 0 and SKIP.endTime < RE.endTime then
		RE.endTime = SKIP.endTime
	end
end)

local function SendVote()
	if (SKIP.nextSend or 0) > RealTime() then return end
	SKIP.nextSend = RealTime() + 0.45
	net.Start("frac_re_skipvote")
	net.SendToServer()
end

concommand.Add("hg_roundend_skip", function() SendVote() end, nil, "Toggle your vote to skip the round-end screen (needs 60% of players)")

local function Live()
	return SKIP.active and zb and zb.ROUND_STATE == 3
end

local function Attach(pnl)
	local btn = vgui.Create("DButton", pnl)
	pnl.FracSkipBtn = btn
	btn:SetText("")
	btn.hov = 0
	btn.pop = 0
	local function Layout()
		-- a screen can give it its own place (cl_roundend_hns.lua)
		local r = pnl.FracSkipRect
		if r then
			btn:SetSize(r.w, r.h)
			btn:SetPos(r.x, r.y)
			return
		end
		local bw, bh = U(300), U(40)
		-- CONTINUE sits at (W - 36 - 470, H - 36 - 64) with height 70: stay clear above it
		btn:SetSize(bw, bh)
		btn:SetPos(ScrW() - U(36) - bw, ScrH() - U(36) - U(64) - bh - U(14))
	end
	Layout()
	btn.PerformLayout = Layout
	btn.Think = function(self)
		local show = Live() and not pnl.Closing
		self:SetMouseInputEnabled(show and not SKIP.passed)
		self:SetCursor(show and not SKIP.passed and "hand" or "arrow")
	end
	btn.DoClick = function()
		if not Live() or SKIP.passed then return end
		surface.PlaySound("fractured/cards/card_select_pcm.wav")
		SendVote()
	end
	btn.Paint = function(self, w, h)
		local show = Live() and not pnl.Closing
		local ft = math.min(1, FrameTime() * 10)
		self.vis = Lerp(ft, self.vis or 0, show and 1 or 0)
		local a = self.vis
		if a < 0.01 then return true end
		local hot = show and self:IsHovered() and not SKIP.passed
		self.hov = Lerp(ft, self.hov, hot and 1 or 0)
		-- a short bump whenever the tally changes
		local bump = math.max(0, 1 - (RealTime() - SKIP.at) / 0.35)

		local frac = math.Clamp(SKIP.count / math.max(1, SKIP.need), 0, 1)
		self.fill = Lerp(ft, self.fill or 0, frac)

		-- the word, and under it a painted line that fills up as people vote
		local label = SKIP.passed and "Skipping" or SKIP.mine and "You voted to skip" or "Vote to skip"
		local tally = SKIP.passed and "" or string.format("%d of %d", SKIP.count, SKIP.need)
		local v = Lerp(self.hov, 172, 244)
		local x1 = w - U(28)
		local ty = h / 2 - U(5)
		local tw = 0
		if tally ~= "" then tw = draw.SimpleText(tally, "FracK_Small", x1, ty, Color(150, 147, 140, 235 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) + U(14) end
		local lw = draw.SimpleText(label, "FracK_Text", x1 - tw, ty, Color(v, v, v * 0.98, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		local full = lw + tw
		K.Line(x1 - full, h - U(7), x1, h - U(7), math.max(1, U(2)), 232, 229, 221, 40 * a)
		K.Stroke(x1 - full, h - U(12) - bump * U(2), full, U(10) + bump * U(4), self.fill, 222, 217, 206, 235 * a)
		if SKIP.mine and not SKIP.passed and self.hov > 0.05 then
			draw.SimpleText("Click again to take it back", "FracRE_Hint", x1, -U(4), Color(130, 127, 121, 220 * a * self.hov), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
		end
		return true
	end
end

-- attach to the screen when it opens; a cheap validity check per frame
hook.Add("Think", "FracRoundEndSkip_Attach", function()
	local pnl = hg.FracRoundEndPanel
	if IsValid(pnl) and not IsValid(pnl.FracSkipBtn) then Attach(pnl) end
	-- a new round: forget the old tally
	if SKIP.active and zb and zb.ROUND_STATE ~= 3 then
		SKIP.active, SKIP.count, SKIP.passed, SKIP.mine = false, 0, false, false
	end
end)
