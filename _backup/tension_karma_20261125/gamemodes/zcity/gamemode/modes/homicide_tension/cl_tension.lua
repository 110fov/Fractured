local MODE = MODE

local roleText, roleColor, roleUntil = nil, color_white, 0
local posadd = 0

net.Receive("HG_TensionRole", function()
	local traitor = net.ReadBool()
	local seconds = net.ReadFloat()
	roleText = traitor and "YOU ARE THE TRAITOR" or "YOU ARE A BYSTANDER"
	roleColor = traitor and Color(235, 40, 40) or Color(230, 230, 230)
	roleUntil = CurTime() + math.max(seconds or 7, 1)
	chat.AddText(roleColor, roleText)
end)

hook.Add("HUDPaint", "HG_TensionHUD", function()
	if not CurrentRound or not CurrentRound() or CurrentRound().name ~= "tension" then return end
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	local endTime = ply:GetNWFloat("HG_TensionEnd", 0)
	local w, h = ScrW(), ScrH()

	if endTime > CurTime() then
		local delay = MODE.TensionDelay or 60
		local startTime = endTime - delay

		-- Same bottom-left countdown treatment as Active Shooter, but for the
		-- delayed traitor roll instead of the shooter arrival.
		posadd = Lerp(FrameTime() * 5, posadd or 0, startTime + 7.3 < CurTime() and 0 or -w * 0.4)
		local blink = math.sin(CurTime() * 3) >= 0 and Color(255, 0, 0) or Color(0, 0, 0)
		local text = (MODE.TensionTimerText or "The traitors are chosen in: ")
			.. string.FormattedTime(math.max(endTime - CurTime(), 0), "%02i:%02i")

		draw.SimpleText(text, "ZB_HomicideMedium", w * 0.02 + posadd, h * 0.91, Color(0, 0, 0), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(text, "ZB_HomicideMedium", (w * 0.02) - 2 + posadd, (h * 0.91) - 2, blink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	if roleText and CurTime() < roleUntil then
		local a = math.Clamp((roleUntil - CurTime()) / 1.2, 0, 1)
		local col = Color(roleColor.r, roleColor.g, roleColor.b, 255 * a)
		surface.SetFont("ZB_HomicideMediumLarge")
		local tw = select(1, surface.GetTextSize(roleText))
		local boxW = math.min(tw + ScreenScale(40), w * 0.9)
		surface.SetDrawColor(10, 10, 10, 190 * a)
		surface.DrawRect(w / 2 - boxW / 2, h * 0.40, boxW, ScreenScale(34))
		draw.SimpleTextOutlined(roleText, "ZB_HomicideMediumLarge", w / 2, h * 0.40 + ScreenScale(17), col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 2, Color(0, 0, 0, 220 * a))
	end
end)

print("[tension] HUD timer v2 loaded")
