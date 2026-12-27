-- Round-end skip vote: client side (server: sv_roundend_skip.lua).
-- A small "SKIP  n / need" button sits above CONTINUE on the round-end screen.
-- It attaches itself to whatever screen is up (hg.FracRoundEndPanel), so every
-- mode's round end gets it. Console: hg_roundend_skip toggles your vote.

local SKIP = { active = false, count = 0, need = 1, passed = false, mine = false, at = 0 }
hg.FracRoundEndSkip = SKIP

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

		-- quiet underline bar: progress towards the 60%, not a big red box
		local barY = h - U(6)
		surface.SetDrawColor(240, 240, 240, 40 * a)
		surface.DrawRect(U(10), barY, w - U(10), 1)
		local fillCol = SKIP.passed and Color(150, 200, 150) or Color(235, 235, 235)
		surface.SetDrawColor(fillCol.r, fillCol.g, fillCol.b, (150 + 80 * self.hov) * a)
		surface.DrawRect(w - (w - U(10)) * self.fill, barY - 1, (w - U(10)) * self.fill, 2 + bump * 1.5)

		local label
		if SKIP.passed then label = "SKIPPING"
		elseif SKIP.mine then label = "VOTED TO SKIP"
		else label = "VOTE TO SKIP" end
		local v = Lerp(self.hov, 170, 255)
		local tally = string.format("%d / %d", SKIP.count, SKIP.need)
		surface.SetFont("FracRE_Hint")
		local tw = surface.GetTextSize(tally)
		draw.SimpleText(tally, "FracRE_Hint", w, barY - U(6), Color(150, 150, 150, 230 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
		draw.SimpleText(label, "FracRE_Hint", w - tw - U(14), barY - U(6), Color(v, v, v, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
		if SKIP.mine and not SKIP.passed and self.hov > 0.05 then
			draw.SimpleText("click again to take it back", "FracRE_Hint", w, barY - U(26), Color(120, 120, 120, 200 * a * self.hov), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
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
