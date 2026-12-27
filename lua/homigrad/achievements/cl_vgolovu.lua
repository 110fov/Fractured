-- "v golovu" headshot feedback, same behaviour as the reference gollavo effect:
-- a crit sprite at the hit head that floats up, grows and fades over 1.5s.
local critMat = Material("effects/crit", "smooth")
local effects = {}

-- Userinfo convars so the server can honour the settings per player.
-- Sound and look are chosen apart from each other: 0 nobody, 1 only you, 2 everybody near
CreateClientConVar("hg_vgolovu_effect", "1", true, true, "Enable the v golovu headshot effect", 0, 1)
CreateClientConVar("hg_vgolovu_sound", "2", true, true, "Who hears your headshots: 0 nobody, 1 only you, 2 everybody near", 0, 2)
CreateClientConVar("hg_vgolovu_look", "2", true, true, "Who sees your headshots: 0 nobody, 1 only you, 2 everybody", 0, 2)
-- these are only about your own ears and eyes
local cvVol = CreateClientConVar("hg_vgolovu_volume", "1", true, false, "How loud the headshot sound is for you", 0, 1)
local cvOthers = CreateClientConVar("hg_vgolovu_others", "1", true, false, "Hear and see the headshots of other people", 0, 1)
local cvSize = CreateClientConVar("hg_vgolovu_size", "1", true, false, "How big the headshot icon is", 0.4, 3)
local cvTime = CreateClientConVar("hg_vgolovu_time", "1.5", true, false, "How long the headshot icon stays, seconds", 0.5, 4)
local cvFar = CreateClientConVar("hg_vgolovu_far", "0", true, false, "The icon keeps its size on the screen however far away it is", 0, 1)

-- the two switches from before are read once and carried over
local oldOwn = CreateClientConVar("hg_vgolovu_clientside", "0", true, false, "old, see hg_vgolovu_sound and hg_vgolovu_look")
local oldMute = CreateClientConVar("hg_vgolovu_icon_only", "0", true, false, "old, see hg_vgolovu_sound")
timer.Simple(0, function()
	local own, mute = oldOwn:GetBool(), oldMute:GetBool()
	if not own and not mute then return end
	if own then RunConsoleCommand("hg_vgolovu_look", "1") end
	RunConsoleCommand("hg_vgolovu_sound", mute and "0" or "1")
	RunConsoleCommand("hg_vgolovu_clientside", "0")
	RunConsoleCommand("hg_vgolovu_icon_only", "0")
end)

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

local function Sound(pos, own)
	local vol = cvVol:GetFloat()
	if vol <= 0.01 then return end
	-- your own is always clear, somebody else's comes from where it happened
	if own then
		LocalPlayer():EmitSound("gollavo.wav", 75, 100, vol, CHAN_STATIC)
	else
		sound.Play("gollavo.wav", pos, 70, 100, vol)
	end
end

net.Receive("hg_vgolovu_headshot", function()
	local pos, own, hear, see = net.ReadVector(), net.ReadBool(), net.ReadBool(), net.ReadBool()
	if not own and not cvOthers:GetBool() then return end
	if see then effects[#effects + 1] = { pos = pos, time = CurTime() } end
	if hear then Sound(pos, own) end
end)

-- a taste of it whenever something about it is changed in the menu
local nextTry = 0
for _, name in ipairs({ "volume", "sound" }) do
	cvars.AddChangeCallback("hg_vgolovu_" .. name, function(_, _, new)
		if not hg.HasVGolovu() or tonumber(new) == 0 or RealTime() < nextTry then return end
		nextTry = RealTime() + 0.6
		timer.Create("hg_vgolovu_try", 0.12, 1, function() if IsValid(LocalPlayer()) then Sound(vector_origin, true) end end)
	end, "hg_vgolovu_try")
end

hook.Add("PostDrawTranslucentRenderables", "hg_vgolovu_headshot", function()
	if #effects == 0 then return end

	render.SetMaterial(critMat)
	local eye, life, big = EyePos(), cvTime:GetFloat(), cvSize:GetFloat()
	local far = cvFar:GetBool()

	for i = #effects, 1, -1 do
		local data = effects[i]
		local delta = (CurTime() - data.time) / life

		if delta >= 1 then
			table.remove(effects, i)
		else
			local pos = data.pos + Vector(0, 0, 9 + 5 * big + delta * 18)
			local size = Lerp(delta, 8, 18) * big
			if far then size = size * math.max(eye:Distance(pos) / 350, 1) end
			render.DrawSprite(pos, size, size, Color(255, 255, 255, 255 * math.min((1 - delta) / 0.45, 1)))
		end
	end
end)
