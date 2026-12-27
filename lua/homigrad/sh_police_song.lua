-- "Help Is Here": plays for everybody when the police come in, in every kind of Homicide
-- (modes/homicide/sv_homicide.lua), and fades out before it can get in the way.
-- hg_police_song   (admin) hear it now

local PATH = "sound/fractured/music/help_is_here.mp3"
local STAY, FADE = 20, 7 -- seconds at full volume, and to nothing (the song has 32)

if SERVER then
	util.AddNetworkString("frac_police_song")
	function hg.PoliceSong(who)
		net.Start("frac_police_song")
		if who then net.Send(who) else net.Broadcast() end
	end
	concommand.Add("hg_police_song", function(ply) if not IsValid(ply) or ply:IsAdmin() then hg.PoliceSong(IsValid(ply) and ply or nil) end end)
	return
end

local song
local function Out(secs)
	if song then song:FadeOut(secs) song = nil end
	timer.Remove("frac_police_song")
	hook.Remove("Think", "frac_police_song")
end
net.Receive("frac_police_song", function()
	if not hg.PlayFadeSound then return end
	Out(0.5)
	local slider = GetConVar("snd_musicvolume")
	-- (the siren is first)
	song = hg.PlayFadeSound(PATH, 0.6 * (slider and slider:GetFloat() or 1), 1.2, false)
	timer.Create("frac_police_song", STAY, 1, function() Out(FADE) end)
	-- a round that comes apart takes the song with it (cl_frac_end.lua)
	local mine = song
	if hg.BreakSong and hg.FracDecay and hg.FracDecay() > 0 then
		hg.BreakSong("police", function() return mine.ch end, function() return not mine.stopped end, 0.8 + 0.2 * hg.FracDecay())
	end
	local playing = zb and zb.ROUND_STATE == 1
	hook.Add("Think", "frac_police_song", function()
		if playing and zb.ROUND_STATE ~= 1 then Out(1.5) end
	end)
end)