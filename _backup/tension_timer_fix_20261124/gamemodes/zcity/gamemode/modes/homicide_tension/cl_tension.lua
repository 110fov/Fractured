local MODE = MODE

local roleText, roleColor, roleUntil = nil, color_white, 0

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
		local left = math.max(math.ceil(endTime - CurTime()), 0)
		draw.SimpleTextOutlined("TRAITORS CHOOSE IN", "ZB_HomicideMedium", w / 2, h * 0.12, Color(255, 210, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
		draw.SimpleTextOutlined(string.format("00:%02d", left), "ZB_HomicideMediumLarge", w / 2, h * 0.17, Color(255, 70, 70), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
	elseif ply:GetNWBool("HG_TensionTraitor", false) then
		draw.SimpleTextOutlined("TRAITORS ARE ACTIVE", "ZB_HomicideMedium", w / 2, h * 0.12, Color(225, 35, 35), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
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
