-- Breathing through an open throat (autorun/sh_neck_slash.lua): air is dragged in through the blood
-- and pressed out of it again. Quick and loud at first, slower, wetter and weaker as they bleed out.
-- Conscious ones only: going under makes them quiet.
local ON = CreateConVar("hg_throat_gurgle", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Gurgling breath with a cut throat", 0, 1)

local function Body(ply) return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply end

timer.Create("hg_throat_gurgle", 0.1, 0, function()
	if not ON:GetBool() then return end
	local now = CurTime()
	for _, ply in player.Iterator() do
		local st, org = ply.ZC_Neck, ply.organism
		if not st then
			if ply.hgGurgle then ply.hgGurgle = nil end
		elseif ply:Alive() and org and not org.otrub and not org.headamputated and (ply.ZC_NeckMute or 0) < now then
			local g = ply.hgGurgle
			if not g then
				g = { next = now + math.Rand(0.5, 0.9), from = now }
				ply.hgGurgle = g
			end
			if now >= g.next and ply:WaterLevel() < 3 then
				g.out = not g.out
				local left = math.Clamp(((tonumber(org.blood) or 5000) - 2200) / 2600, 0, 1)
				local vol = (now - g.from < 3 and 0.5 or 0.75) * (0.45 + 0.55 * left)
				-- (a hand pressed on it leaves less for the air to go through)
				if org.neckpressed or st.holding then vol = vol * 0.8 end
				local pitch = math.random(94, 106) + (ThatPlyIsFemale and ThatPlyIsFemale(ply) and 7 or 0) - 8 * (1 - left)
				Body(ply):EmitSound("fractured/throat/" .. (g.out and "out" or "in") .. math.random(5) .. ".wav", 66, pitch, vol, CHAN_AUTO)
				g.next = now + (g.out and math.Rand(1.05, 1.5) or math.Rand(0.75, 0.95)) * Lerp(left, 1.75, 0.95)
			end
		end
	end
end)