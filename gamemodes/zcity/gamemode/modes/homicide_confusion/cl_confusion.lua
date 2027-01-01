-- the hints about the traitor that come every 30 seconds (sv_confusion.lua), at the left side of the screen
local K = hg.Kit
local U = K.U

local STAY = 10
local now

local function T(s) return hg.L and hg.L(s) or s end

net.Receive("hg_confusion_hint", function()
	local text, many = net.ReadString(), net.ReadBool()
	now = { at = RealTime(), text = T(text), head = T(many and "About one of the traitors" or "About the traitor"), seed = math.Rand(1, 9) }
	surface.PlaySound("physics/cardboard/cardboard_box_impact_soft2.wav")
end)

hook.Add("HUDPaint", "hg_confusion_hint", function()
	if not now then return end
	local t = RealTime() - now.at
	local round = CurrentRound and CurrentRound()
	if t > STAY or not round or round.name ~= "confusion" then now = nil return end

	local come, go = K.Out(t / 0.45), K.InOut((t - (STAY - 0.6)) / 0.6)
	local a = 255 * come * (1 - go)
	local pad, step = U(22), U(28)
	local rows = K.Wrap(now.text, "FracK_Text", U(310))
	local w = K.TextW(now.head, "FracK_Num")
	for _, row in ipairs(rows) do w = math.max(w, K.TextW(row, "FracK_Text")) end
	w = w + pad * 2
	local h = U(62) + #rows * step
	local x = U(24) - (1 - come) * (w + U(40)) - go * U(60)
	local y = math.floor(ScrH() * 0.34)

	K.Plate(x, y, w, h, a * 0.94, now.seed)
	draw.SimpleText(now.head, "FracK_Num", x + pad, y + U(14), Color(196, 62, 46, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	for i, row in ipairs(rows) do
		draw.SimpleText(K.Say("confusion_hint" .. i, row, 0.25, 0.7), "FracK_Text", x + pad, y + U(46) + (i - 1) * step, Color(224, 219, 208, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
end)