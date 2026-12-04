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
			objective = "You have targets to eliminate. Press F4 for clues on who they are. The police are already here.",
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
-- Traitor target panel (F4, next to the normal traitor panel)
-- ============================================================================

local targets = {} -- {text, dead}
local nextHint = 0
local changedAt = 0

local panel = {
	visible = true,
	slide = 0,
	width = 340,
	lastToggle = 0,
	bg = Color(30, 0, 0, 230),
	border = Color(180, 0, 0, 255),
	inner = Color(90, 0, 0, 150),
}

net.Receive("HG_FramedTargets", function()
	nextHint = net.ReadFloat()
	local count = net.ReadUInt(4)

	local old = targets
	targets = {}
	for i = 1, count do
		targets[i] = {text = net.ReadString(), dead = net.ReadBool()}
		if old[i] and old[i].text ~= targets[i].text then changedAt = CurTime() end
	end

	if #old == 0 and count > 0 then
		panel.visible = true
		surface.PlaySound("buttons/button14.wav")
	end
end)

net.Receive("HG_FramedClear", function()
	targets = {}
	nextHint = 0
end)

hook.Add("PlayerButtonDown", "HG_FramedPanelToggle", function(ply, btn)
	if btn ~= KEY_F4 or ply ~= LocalPlayer() or #targets == 0 then return end
	if CurTime() - panel.lastToggle < 0.3 then return end
	panel.lastToggle = CurTime()
	panel.visible = not panel.visible
end)

hook.Add("HUDPaint", "HG_FramedTargetPanel", function()
	if #targets == 0 then return end

	local ply = LocalPlayer()
	if not IsValid(ply) or not ply.isTraitor or not ply:Alive() then return end

	local w = panel.width
	local hideOffset = w + 40
	panel.slide = Lerp(FrameTime() * 10, panel.slide, panel.visible and 0 or hideOffset)
	if panel.slide > hideOffset - 10 then return end

	local rowH = 24
	local h = 78 + #targets * rowH + 34
	local x = 20 - panel.slide
	local y = ScrH() / 2 - h / 2

	draw.RoundedBox(6, x, y, w, h, panel.bg)
	surface.SetDrawColor(panel.inner)
	surface.DrawOutlinedRect(x + 3, y + 3, w - 6, h - 6, 1)
	surface.SetDrawColor(panel.border)
	surface.DrawOutlinedRect(x, y, w, h, 2)

	draw.SimpleText("TARGETS", "TraitorPanelTitle", x + w / 2, y + 15, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	surface.SetDrawColor(panel.border)
	surface.DrawLine(x + 15, y + 30, x + w - 15, y + 30)

	local alive = 0
	for _, t in ipairs(targets) do
		if not t.dead then alive = alive + 1 end
	end
	draw.SimpleText(alive .. " of " .. #targets .. " left - press F4 to hide", "TraitorPanelText", x + w / 2, y + 44, Color(180, 180, 180, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- clues flash for a few seconds right after they change
	local flash = math.Clamp(1 - (CurTime() - changedAt) / 4, 0, 1)
	local rowY = y + 70
	for i, t in ipairs(targets) do
		local col
		if t.dead then
			col = Color(130, 130, 130)
		else
			col = Color(255, 80 + 175 * flash, 80 + 175 * flash)
		end

		local text = i .. ". " .. (t.dead and "[ELIMINATED]" or t.text)
		draw.SimpleText(text, "TraitorPanelText", x + 18, rowY + rowH / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if t.dead then
			surface.SetDrawColor(130, 130, 130, 200)
			surface.DrawLine(x + 34, rowY + rowH / 2, x + w - 18, rowY + rowH / 2)
		end
		rowY = rowY + rowH
	end

	surface.SetDrawColor(panel.inner)
	surface.DrawLine(x + 15, rowY + 6, x + w - 15, rowY + 6)
	local left = math.max(nextHint - CurTime(), 0)
	draw.SimpleText("Clues change in " .. string.FormattedTime(left, "%02i:%02i"), "TraitorPanelText", x + w / 2, rowY + 22, Color(220, 220, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("PostPlayerDeath", "HG_FramedPanelHide", function(ply)
	if ply == LocalPlayer() then panel.slide = panel.width + 40 end
end)
