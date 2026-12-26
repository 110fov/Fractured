-- The music of a round: one piece at a time, over and over, as loud as the game's own
-- music slider says. It gives way for a moment when something has to be heard.
--
-- hg.RoundMusic.Play(path, o)   path from sound/. o: vol (0.5), as long as o.on() says so, fade
-- hg.RoundMusic.Stop(fade)      seconds until it is gone (1.5)
-- hg.RoundMusic.Duck(k, time)   down to k of its volume for so long
-- hg.RoundMusic.Volume(v)       another vol from now on (whoever calls it every frame can fade it)
-- hg.RoundMusic.Speed(k)        1 as it is

hg = hg or {}
local M = hg.RoundMusic or {}
hg.RoundMusic = M
local clamp, IsValid, RealTime = math.Clamp, IsValid, RealTime
local slider = GetConVar("snd_musicvolume")

-- A song somebody does not have (the content addon is older than the game mode): the modes ask
-- again every moment, so it is tried once a minute and told once. path = when to try again
local AGAIN = 60
local missing, told = {}, {}

local function Kill(s) if s and IsValid(s.ch) then s.ch:Stop() end end

function M.Stop(fade)
	local s = M.now
	if not s then return end
	s.out = s.out or RealTime()
	s.fade = fade or 1.5
end

function M.Duck(k, time) M.duck = { k = k, till = RealTime() + (time or 1) } end
function M.Volume(v) if M.now then M.now.vol = v end end
function M.Speed(k) if M.now and IsValid(M.now.ch) then M.now.ch:SetPlaybackRate(k) end M.rate = k end

function M.Playing(path) local s = M.now return s ~= nil and s.out == nil and (path == nil or s.path == path) end

function M.Play(path, o)
	o = o or {}
	if M.Playing(path) then return end
	if (missing[path] or 0) > RealTime() then return end
	Kill(M.now)
	local s = { path = path, vol = o.vol or 0.5, on = o.on, inn = o.fade or 0.6, at = RealTime(), lv = 0 }
	M.now, M.rate = s, 1
	sound.PlayFile("sound/" .. path, "noplay", function(ch, code, err)
		if not IsValid(ch) then
			missing[path] = RealTime() + AGAIN
			if not told[path] then
				told[path] = true
				local here = file.Exists("sound/" .. path, "GAME")
				print("[round music] " .. path .. ": " .. tostring(err or code) .. (here and "" or " (you do not have this file: the Fractured content addon is not up to date)"))
			end
			if M.now == s then M.now = nil end
			return
		end
		if M.now ~= s or s.out then ch:Stop() return end
		missing[path], told[path] = nil, nil
		s.ch, s.at = ch, RealTime()
		ch:SetVolume(0)
		ch:EnableLooping(true)
		ch:Play()
	end)
end

hook.Add("Think", "hg_round_music", function()
	local s = M.now
	if not s then return end
	if not s.out and s.on and not s.on() then M.Stop(1.5) end
	if not IsValid(s.ch) then if s.out or RealTime() - s.at > 20 then M.now = nil end return end
	local now = RealTime()
	local k = clamp((now - s.at) / s.inn, 0, 1)
	if s.out then
		k = k * (1 - clamp((now - s.out) / s.fade, 0, 1))
		if k <= 0 then Kill(s) M.now = nil return end
	end
	local d = M.duck
	local want = d and now < d.till and d.k or 1
	s.dk = math.Approach(s.dk or 1, want, RealFrameTime() * (want < (s.dk or 1) and 5 or 0.8))
	slider = slider or GetConVar("snd_musicvolume")
	local v = clamp(k * s.dk * s.vol * (slider and slider:GetFloat() or 1), 0, 1)
	if v ~= s.lv then s.lv = v s.ch:SetVolume(v) end
	-- (some systems stop at the end all the same)
	if s.ch:GetState() == GMOD_CHANNEL_STOPPED and not s.out then s.ch:Play() end
end)