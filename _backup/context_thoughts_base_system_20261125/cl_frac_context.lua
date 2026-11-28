-- Death thoughts are sent outside the normal notification queue. The normal
-- queue is cleared on Player_Death, so draw this one separately while the
-- death screen is up.

if SERVER then return end

local deathText
local deathUntil = 0
local deathColor = Color(255, 95, 95, 255)

net.Receive("HGDeathThought", function()
	local msg = net.ReadString()
	local clr = net.ReadColor()

	if not IsValid(LocalPlayer()) or not msg or msg == "" then return end

	deathText = msg
	deathUntil = CurTime() + 7
	deathColor = clr or Color(255, 95, 95, 255)
end)

hook.Add("Player Spawn", "HGFracDeathThoughtReset", function(ply)
	if ply == LocalPlayer() then
		deathText = nil
		deathUntil = 0
	end
end)

hook.Add("DrawOverlay", "HGFracDeathThought", function()
	if not deathText or CurTime() >= deathUntil then return end
	if LocalPlayer():Alive() then return end

	local alpha = math.Clamp(deathUntil - CurTime(), 0, 1) * 255
	draw.SimpleTextOutlined(
		deathText,
		"ThoughtFont",
		ScrW() * 0.5,
		ScrH() * 0.71,
		Color(deathColor.r, deathColor.g, deathColor.b, alpha),
		TEXT_ALIGN_CENTER,
		TEXT_ALIGN_CENTER,
		1,
		Color(35, 23, 16, alpha)
	)
end)
