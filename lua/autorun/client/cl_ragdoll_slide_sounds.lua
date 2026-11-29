-- Random soap-bar-style sections of the custom sliding mp3 for ragdolls
-- sliding on the floor, with a real fade-out instead of a hard cut.
local PATH = "sound/homigrad/fake/slide.mp3"
local active = {}

net.Receive("hg_ragdoll_slide", function()
	local pos = net.ReadVector()
	local vol = net.ReadFloat()
	if not file.Exists(PATH, "GAME") then return end

	sound.PlayFile(PATH, "3d", function(ch, err)
		if not ch or err then return end

		local len = ch:GetLength() or 0
		if len > 1.4 then
			pcall(function() ch:SetTime(math.Rand(0, len - 1.4)) end)
		end

		pcall(function()
			ch:SetPos(pos)
			ch:SetVolume(vol)
			ch:Set3DFadeDistance(140, 1200)
			ch:Play()
		end)

		local now = CurTime()
		active[#active + 1] = {
			ch = ch,
			vol = vol,
			fadeAt = now + math.Rand(0.9, 1.5),
			endAt = now + math.Rand(1.8, 2.4),
		}
	end)
end)

hook.Add("Think", "hg_ragdoll_slide_fade", function()
	if #active == 0 then return end
	local now = CurTime()

	for i = #active, 1, -1 do
		local s = active[i]
		local ch = s.ch
		local valid = ch and (not ch.IsValid or ch:IsValid())
		if not valid then
			table.remove(active, i)
			continue
		end

		if now >= s.endAt then
			pcall(function() ch:Stop() end)
			table.remove(active, i)
		elseif now >= s.fadeAt then
			local k = math.Clamp((s.endAt - now) / math.max(s.endAt - s.fadeAt, 0.01), 0, 1)
			pcall(function() ch:SetVolume(s.vol * k) end)
		end
	end
end)
