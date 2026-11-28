-- "v golovu" headshot feedback, same behaviour as the reference gollavo effect:
-- a crit sprite at the hit head that floats up, grows and fades over 1.5s.
local critMat = Material("effects/crit", "smooth")
local effects = {}

-- Userinfo convars so the server can honour the settings per player.
CreateClientConVar("hg_vgolovu_effect", "1", true, true, "Enable the v golovu headshot effect", 0, 1)
CreateClientConVar("hg_vgolovu_clientside", "0", true, true, "Only show the v golovu effect for yourself (others do not see or hear it)", 0, 1)
CreateClientConVar("hg_vgolovu_icon_only", "0", true, true, "Show the v golovu icon without playing the sound", 0, 1)

function hg.HasVGolovu()
	local ply = LocalPlayer()
	if not IsValid(ply) then return false end

	local data = hg.achievements and hg.achievements.achievements_data
	if not data then return false end

	local info = data.created_achevements and data.created_achevements.vgolovu
	local player = data.player_achievements and data.player_achievements[tostring(ply:SteamID())]
	local value = player and player.vgolovu and (player.vgolovu.value or 0) or 0

	return info and value >= (info.needed_value or 3333)
end

-- The settings menu only builds after joining; make sure the local achievement
-- row is present so the three v golovu options can be shown for unlockers.
hook.Add("PlayerSpawn", "hg_vgolovu_req", function(ply)
	if ply ~= LocalPlayer() then return end
	timer.Simple(1, function()
		if hg.achievements and hg.achievements.LoadAchievements then
			hg.achievements.LoadAchievements()
		end
	end)
end)

net.Receive("hg_vgolovu_play_sound", function()
	surface.PlaySound("gollavo.wav")
end)

net.Receive("hg_vgolovu_headshot", function()
	effects[#effects + 1] = { pos = net.ReadVector(), time = CurTime() }
end)

hook.Add("PostDrawTranslucentRenderables", "hg_vgolovu_headshot", function()
	if #effects == 0 then return end

	render.SetMaterial(critMat)

	for i = #effects, 1, -1 do
		local data = effects[i]
		local delta = (CurTime() - data.time) / 1.5

		if delta >= 1 then
			table.remove(effects, i)
		else
			local pos = data.pos + Vector(0, 0, delta * 18)
			local size = Lerp(delta, 8, 18)
			render.DrawSprite(pos, size, size, Color(255, 255, 255, 255 * (1 - delta)))
		end
	end
end)
