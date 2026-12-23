local MODE = MODE

-- round title / intro track for the base homicide intro screen
local base = zb.modes and zb.modes.hmcd
if base then
	if base.TypeNames then base.TypeNames.framed = "Framed" end
	if base.TypeSounds then base.TypeSounds.framed = "framed.mp3" end
	-- streamed like the other new intros: also plays 48 kHz files and fades out from 5 to 12 seconds
	if base.IntroStreamTypes then base.IntroStreamTypes.framed = true end

	-- the round start screen only draws its text for round types listed here (else it stays black)
	base.TypeObjectives = base.TypeObjectives or {}
	base.TypeObjectives.framed = {
		traitor = {
			objective = "You have targets to eliminate. Open your weapon wheel for clues on who they are. The police are already here.",
			name = "the Killer",
			color1 = Color(190, 0, 0),
			color2 = Color(190, 0, 0),
		},
		gunner = {
			objective = "You are a bystander with a concealed firearm. Help the police find the killer.",
			name = "a Bystander",
			color1 = Color(0, 120, 190),
			color2 = Color(158, 0, 190),
		},
		innocent = {
			objective = "Someone in this town is hunting specific people. Stay close to the police.",
			name = "a Bystander",
			color1 = Color(0, 120, 190),
		},
	}
end

-- ============================================================================
-- Traitor target panel: the same black glass as the traitor panel, on the
-- left. Shows while the weapon wheel is open; F4 pins it (shared with the
-- traitor panel through hg.FracTraitorPinned).
-- ============================================================================

local targets = {} -- {text, dead}
local nextHint = 0
local changedAt = 0
local slide

local function TU(n) return math.floor(n * ScrH() / 1080) end
local function Fonts()
	local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(n, s, w, it)
		surface.CreateFont(n, { font = face, size = math.max(10, TU(s)), weight = w or 400, italic = it, antialias = true, extended = true })
	end
	mk("FracFR_Cap", 13, 600)
	mk("FracFR_Title", 30, 600, true)
	mk("FracFR_Clue", 20, 400)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracFR_Fonts", Fonts)

local function Fit(text, font, maxW)
	surface.SetFont(font)
	if surface.GetTextSize(text) <= maxW then return text end
	while surface.GetTextSize(text .. "...") > maxW do
		local off = utf8.offset(text, -1)
		if not off or off <= 1 then break end
		text = text:sub(1, off - 1)
	end
	return string.TrimRight(text) .. "..."
end

local function Applies()
	local ply = LocalPlayer()
	return #targets > 0 and IsValid(ply) and ply.isTraitor and ply:Alive()
end

hg.FracTraitorPanelOwners = hg.FracTraitorPanelOwners or {}
hg.FracTraitorPanelOwners.framed = Applies

local function Shown()
	if hg.FracTraitorPanelShown then return hg.FracTraitorPanelShown() end
	return hg.FracWheelOpen and hg.FracWheelOpen() or false
end

net.Receive("HG_FramedTargets", function()
	nextHint = net.ReadFloat()
	local count = net.ReadUInt(4)

	local old = targets
	targets = {}
	for i = 1, count do
		targets[i] = {text = net.ReadString(), dead = net.ReadBool()}
		if old[i] and old[i].text ~= targets[i].text then changedAt = CurTime() end
	end
	if #old == 0 and count > 0 then changedAt = CurTime() end
end)

net.Receive("HG_FramedClear", function()
	targets = {}
	nextHint = 0
end)

hook.Add("Think", "HG_FramedPanelSlide", function()
	local off = TU(330) + TU(60)
	if not Applies() then slide = off return end
	slide = Lerp(math.min(1, FrameTime() * 12), slide or off, Shown() and 0 or off)
end)

local function DrawTargets()
	if not Applies() then return end
	local W = TU(330)
	if (slide or W) > W + TU(50) then return end

	local pad = TU(20)
	surface.SetFont("FracFR_Cap") local _, capH = surface.GetTextSize("A")
	surface.SetFont("FracFR_Title") local _, titleH = surface.GetTextSize("A")
	local rowH = TU(30)
	local H = pad + capH + TU(2) + titleH + TU(14) + TU(14) + capH + TU(8) + #targets * rowH + TU(16) + TU(12) + capH + pad
	local x = math.floor(TU(24) - slide)
	local y = math.floor(ScrH() / 2 - H / 2)

	-- black glass, a red edge, hairlines
	for i = 3, 1, -1 do
		surface.SetDrawColor(0, 0, 0, 35)
		surface.DrawRect(x - i * 2, y + i * 3, W + i * 4, H)
	end
	surface.SetDrawColor(8, 8, 9, 228)
	surface.DrawRect(x, y, W, H)
	surface.SetDrawColor(255, 255, 255, 22)
	surface.DrawOutlinedRect(x, y, W, H, 1)
	surface.SetDrawColor(255, 255, 255, 170)
	surface.DrawRect(x, y, W, 1)
	surface.SetDrawColor(150, 22, 22, 255)
	surface.DrawRect(x + W - TU(3), y, TU(3), H)

	local tx = x + pad
	local right = x + W - pad
	local cy = y + pad
	draw.SimpleText("THE ONES YOU WANT", "FracFR_Cap", tx, cy, Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(hg.FracTraitorPinned and "F4 TO HIDE" or "F4 TO PIN", "FracFR_Cap", right, cy, Color(110, 110, 110), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	cy = cy + capH + TU(2)
	draw.SimpleText("Targets", "FracFR_Title", tx, cy, Color(245, 245, 245), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	cy = cy + titleH + TU(14)
	surface.SetDrawColor(255, 255, 255, 40)
	surface.DrawRect(tx, cy, W - pad * 2, 1)
	cy = cy + TU(14)

	local alive = 0
	for _, t in ipairs(targets) do if not t.dead then alive = alive + 1 end end
	draw.SimpleText("CLUES", "FracFR_Cap", tx, cy, Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(alive .. " OF " .. #targets .. " LEFT", "FracFR_Cap", right, cy, Color(150, 150, 150), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	cy = cy + capH + TU(8)

	-- new clues light up white, then settle back
	local flash = math.Clamp(1 - (CurTime() - changedAt) / 4, 0, 1)
	for _, t in ipairs(targets) do
		local mid = cy + rowH / 2
		if t.dead then
			surface.SetDrawColor(90, 90, 90, 255)
			surface.DrawRect(tx, math.floor(mid), TU(10), 2)
			surface.SetFont("FracFR_Cap")
			local dw = surface.GetTextSize("DEAD")
			local text = Fit(t.text, "FracFR_Clue", W - pad * 2 - TU(20) - dw - TU(12))
			draw.SimpleText(text, "FracFR_Clue", tx + TU(20), mid, Color(120, 120, 120), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			surface.SetFont("FracFR_Clue")
			local tw = surface.GetTextSize(text)
			surface.SetDrawColor(170, 30, 30, 255)
			surface.DrawRect(tx + TU(18), math.floor(mid), tw + TU(4), 1)
			draw.SimpleText("DEAD", "FracFR_Cap", right, mid, Color(170, 40, 40), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		else
			surface.SetDrawColor(170, 30, 30, 255)
			surface.DrawRect(tx, math.floor(mid), TU(10), 2)
			local g = 225 + 30 * flash
			local text = Fit(t.text, "FracFR_Clue", W - pad * 2 - TU(20))
			draw.SimpleText(text, "FracFR_Clue", tx + TU(20), mid, Color(240, g - 15 * (1 - flash), g - 15 * (1 - flash)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		cy = cy + rowH
	end

	-- when the clues change
	cy = cy + TU(16)
	surface.SetDrawColor(255, 255, 255, 40)
	surface.DrawRect(tx, cy, W - pad * 2, 1)
	cy = cy + TU(12)
	local left = math.max(nextHint - CurTime(), 0)
	draw.SimpleText("CLUES CHANGE IN", "FracFR_Cap", tx, cy, Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(string.FormattedTime(left, "%01i:%02i"), "FracFR_Cap", right, cy, Color(235, 235, 235), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
end

hook.Add("HUDPaint", "HG_FramedTargetPanel", function()
	if hg.FracWheelOpen and hg.FracWheelOpen() then return end
	DrawTargets()
end)
hook.Add("FracRadialOverlay", "HG_FramedTargetPanel", function()
	DrawTargets()
end)

hook.Add("PostPlayerDeath", "HG_FramedPanelHide", function(ply)
	if ply == LocalPlayer() then slide = TU(330) + TU(60) end
end)