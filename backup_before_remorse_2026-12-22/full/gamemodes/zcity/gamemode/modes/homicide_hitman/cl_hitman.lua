local MODE = MODE

-- round title / intro / role text for the base homicide intro screen
local base = zb.modes and zb.modes.hmcd
if base then
	if base.TypeNames then base.TypeNames.hitman = "Hitman" end
	if base.TypeSounds then base.TypeSounds.hitman = {"snd_jack_hmcd_psycho.mp3", "snd_jack_hmcd_shining.mp3"} end

	base.TypeObjectives = base.TypeObjectives or {}
	base.TypeObjectives.hitman = {
		traitor = {
			objective = "You came with nothing but a list. Find your targets (F4) and eliminate them.",
			name = "the Hitman",
			color1 = Color(190, 0, 0),
			color2 = Color(190, 0, 0),
		},
		gunner = {
			objective = "You are the hero. You carry a concealed firearm - someone here is on a contract. Stop them.",
			name = "the Hero",
			color1 = Color(0, 120, 190),
			color2 = Color(158, 0, 190),
		},
		innocent = {
			objective = "A hitman is here for someone. It might be you.",
			name = "a Bystander",
			color1 = Color(0, 120, 190),
		},
	}
end

-- ============================================================================
-- Target panel: the same black glass as the traitor panel, on the left, in
-- place of the accomplice list (a hitman works alone). Shows while the weapon
-- wheel is open; F4 pins it (shared through hg.FracTraitorPinned).
-- ============================================================================

local targets = {} -- {name, dead}
local changedAt = 0
local slide

local function TU(n) return math.floor(n * ScrH() / 1080) end
local function Fonts()
	local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(n, s, w, it)
		surface.CreateFont(n, { font = face, size = math.max(10, TU(s)), weight = w or 400, italic = it, antialias = true, extended = true })
	end
	mk("FracHM_Cap", 13, 600)
	mk("FracHM_Title", 30, 600, true)
	mk("FracHM_Name", 20, 400)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracHM_Fonts", Fonts)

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
hg.FracTraitorPanelOwners.hitman = Applies

local function Shown()
	if hg.FracTraitorPanelShown then return hg.FracTraitorPanelShown() end
	return hg.FracWheelOpen and hg.FracWheelOpen() or false
end

net.Receive("HG_HitmanTargets", function()
	local count = net.ReadUInt(3)
	targets = {}
	for i = 1, count do
		targets[i] = {name = net.ReadString(), dead = net.ReadBool()}
	end
	changedAt = CurTime()
end)

net.Receive("HG_HitmanClear", function()
	targets = {}
end)

hook.Add("Think", "HG_HitmanPanelSlide", function()
	local off = TU(330) + TU(60)
	if not Applies() then slide = off return end
	slide = Lerp(math.min(1, FrameTime() * 12), slide or off, Shown() and 0 or off)
end)

local colCap, colHint, colTitle = Color(150, 150, 150), Color(110, 110, 110), Color(245, 245, 245)
local colDead, colDeadTag = Color(120, 120, 120), Color(170, 40, 40)

local function DrawTargets()
	if not Applies() then return end
	local W = TU(330)
	if (slide or W) > W + TU(50) then return end

	local pad = TU(20)
	surface.SetFont("FracHM_Cap") local _, capH = surface.GetTextSize("A")
	surface.SetFont("FracHM_Title") local _, titleH = surface.GetTextSize("A")
	local rowH = TU(30)
	local H = pad + capH + TU(2) + titleH + TU(14) + TU(14) + capH + TU(8) + #targets * rowH + pad
	local x = math.floor(TU(24) - slide)
	local y = math.floor(ScrH() / 2 - H / 2)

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
	draw.SimpleText("THE CONTRACT", "FracHM_Cap", tx, cy, colCap, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(hg.FracTraitorPinned and "F4 TO HIDE" or "F4 TO PIN", "FracHM_Cap", right, cy, colHint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	cy = cy + capH + TU(2)
	draw.SimpleText("Targets", "FracHM_Title", tx, cy, colTitle, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	cy = cy + titleH + TU(14)
	surface.SetDrawColor(255, 255, 255, 40)
	surface.DrawRect(tx, cy, W - pad * 2, 1)
	cy = cy + TU(14)

	local alive = 0
	for _, t in ipairs(targets) do if not t.dead then alive = alive + 1 end end
	draw.SimpleText("NAMES", "FracHM_Cap", tx, cy, colCap, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(alive .. " OF " .. #targets .. " LEFT", "FracHM_Cap", right, cy, colCap, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	cy = cy + capH + TU(8)

	-- a fresh list lights up white, then settles back
	local flash = math.Clamp(1 - (CurTime() - changedAt) / 4, 0, 1)
	for _, t in ipairs(targets) do
		local mid = cy + rowH / 2
		if t.dead then
			surface.SetDrawColor(90, 90, 90, 255)
			surface.DrawRect(tx, math.floor(mid), TU(10), 2)
			surface.SetFont("FracHM_Cap")
			local dw = surface.GetTextSize("DEAD")
			local text = Fit(t.name, "FracHM_Name", W - pad * 2 - TU(20) - dw - TU(12))
			draw.SimpleText(text, "FracHM_Name", tx + TU(20), mid, colDead, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			surface.SetFont("FracHM_Name")
			local tw = surface.GetTextSize(text)
			surface.SetDrawColor(170, 30, 30, 255)
			surface.DrawRect(tx + TU(18), math.floor(mid), tw + TU(4), 1)
			draw.SimpleText("DEAD", "FracHM_Cap", right, mid, colDeadTag, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		else
			surface.SetDrawColor(170, 30, 30, 255)
			surface.DrawRect(tx, math.floor(mid), TU(10), 2)
			local g = 225 + 30 * flash - 15 * (1 - flash)
			local text = Fit(t.name, "FracHM_Name", W - pad * 2 - TU(20))
			draw.SimpleText(text, "FracHM_Name", tx + TU(20), mid, Color(240, g, g), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		cy = cy + rowH
	end
end

hook.Add("HUDPaint", "HG_HitmanTargetPanel", function()
	if hg.FracWheelOpen and hg.FracWheelOpen() then return end
	DrawTargets()
end)
hook.Add("FracRadialOverlay", "HG_HitmanTargetPanel", function()
	DrawTargets()
end)

hook.Add("PostPlayerDeath", "HG_HitmanPanelHide", function(ply)
	if ply == LocalPlayer() then slide = TU(330) + TU(60) end
end)
