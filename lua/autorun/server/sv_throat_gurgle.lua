-- Breathing through an open throat (autorun/sh_neck_slash.lua): air is dragged in through the blood
-- and pressed out of it again. Quick and loud at first, slower, wetter and weaker as they bleed out.
-- Conscious ones only: going under makes them quiet. Recorded wheezing and coughing.
local ON = CreateConVar("hg_throat_gurgle", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Gurgling breath with a cut throat", 0, 1)

local function Body(ply) return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply end

timer.Create("hg_throat_gurgle", 0.1, 0, function()
	if not ON:GetBool() then return end
	local now = CurTime()
	for _, ply in player.Iterator() do
		local st, org = ply.ZC_Neck, ply.organism
		if not st then
			local g = ply.hgGurgle
			if g then
				if g.snd and IsValid(g.on) then g.on:StopSound(g.snd) end
				ply.hgGurgle = nil
			end
		elseif ply:Alive() and org and not org.otrub and not org.headamputated and (ply.ZC_NeckMute or 0) < now then
			local g = ply.hgGurgle
			if not g then
				g = { next = now + math.Rand(0.5, 0.9), from = now }
				ply.hgGurgle = g
			end
			if now >= g.next and ply:WaterLevel() < 3 then
				local left = math.Clamp(((tonumber(org.blood) or 5000) - 2200) / 2600, 0, 1)
				local vol = (now - g.from < 3 and 0.4 or 0.65) * (0.45 + 0.55 * left)
				-- (a hand pressed on it leaves less for the air to go through)
				if org.neckpressed or st.holding then vol = vol * 0.8 end
				local who = ThatPlyIsFemale and ThatPlyIsFemale(ply) and "female" or "male"
				-- recordings of people, nothing made up: the made up ones sounded like bubbles in a cartoon
				local cough = not g.cough and math.random() < 0.3
				g.cough = cough
				local snd = "zcitysnd/real_sonar/" .. who .. (cough and "_cough" .. math.random(4) or "_wheeze" .. math.random(5)) .. ".mp3"
				if g.snd and IsValid(g.on) then g.on:StopSound(g.snd) end
				g.on, g.snd = Body(ply), snd
				g.on:EmitSound(snd, 62, math.random(95, 101) - 7 * (1 - left), vol, CHAN_AUTO)
				g.next = now + (cough and math.Rand(1.6, 2.4) or math.Rand(4.2, 5.2)) * Lerp(left, 1.35, 1)
			end
		end
	end
end)