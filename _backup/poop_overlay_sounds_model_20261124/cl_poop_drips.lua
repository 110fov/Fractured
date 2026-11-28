-- Brown poop drips for Indian War bugbait hits.
local untilTime = 0

net.Receive("HG_PoopSplat", function()
	local t = net.ReadFloat()
	net.ReadEntity()
	untilTime = math.max(untilTime, t or (CurTime() + 8))
end)

hook.Add("HUDPaint", "HG_PoopDrips", function()
	if CurTime() >= untilTime then return end

	local w, h = ScrW(), ScrH()
	local now = CurTime()
	local fade = math.Clamp((untilTime - now) / 1.5, 0, 1)

	-- Semi-transparent brown wash and long irregular drips from the top edge.
	surface.SetDrawColor(82, 47, 15, 70 * fade)
	surface.DrawRect(0, 0, w, h)

	for i = 1, 16 do
		local seed = i * 97.13
		local x = (math.sin(seed) * 0.5 + 0.5) * w
		local speed = 30 + (i % 5) * 9
		local length = (80 + (i * 53) % 240) + math.sin(now * 0.8 + i) * 12
		local tip = (now * speed + i * 71) % (h + length)
		local y = math.min(tip, h)
		local width = 5 + (i % 4) * 3

		-- thick top blob
		draw.RoundedBox(width, x - width * 0.9, -12, width * 1.8, 32, Color(88, 53, 19, 220 * fade))
		-- running streak
		surface.SetDrawColor(91, 56, 21, 205 * fade)
		surface.DrawRect(x - width * 0.45, 0, width * 0.9, math.min(y, h))
		-- rounded tip
		draw.RoundedBox(width, x - width * 0.7, y - 9, width * 1.4, 18, Color(80, 48, 17, 225 * fade))

		-- occasional smaller splat farther down
		if i % 3 == 0 then
			local sy = (y + length * 0.7) % h
			draw.RoundedBox(width, x - 8 + math.sin(seed * 2) * 20, sy, 16, 28, Color(78, 45, 15, 170 * fade))
		end
	end
end)
