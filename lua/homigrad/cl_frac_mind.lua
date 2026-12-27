-- What only you see and hear (sv_frac_mind.lua says when): somebody crying or laughing far off,
-- voices, a dead body that crawls until you get near it, the Allseer that keeps in front of your
-- eyes, and the song with the dark closing in from the edges.

local rand, random, sin, cos, clamp, max, min = math.Rand, math.random, math.sin, math.cos, math.Clamp, math.max, math.min
local GL, GR, GU, GD = Material("vgui/gradient-l"), Material("vgui/gradient-r"), Material("vgui/gradient-u"), Material("vgui/gradient-d")

local function Around(near, far)
	local a = Angle(0, EyeAngles().y + rand(70, 290), 0):Forward()
	local tr = util.TraceLine({ start = EyePos(), endpos = EyePos() + a * rand(near, far), mask = MASK_SOLID_BRUSHONLY })
	return tr.HitPos - a * 12
end
local function Say(path, pos, level, pitch, vol) sound.Play(path, pos, level, pitch, vol) end

---------------------------------------------------------------------------
-- voices
---------------------------------------------------------------------------
local CRY = { { "ambient/voices/crying_loop1.wav", 0.5, 92 }, { "armartery/male/sob_1.mp3", 0.6, 84 }, { "armartery/male/sob_3.mp3", 0.6, 88 }, { "armartery/female/sob_1.mp3", 0.6, 88 }, { "armartery/female/femalecry.mp3", 0.55, 90 }, { "cry1.wav", 0.45, 96 } }
local LAUGH = { "vo/ravenholm/madlaugh01.wav", "vo/ravenholm/madlaugh02.wav", "vo/ravenholm/madlaugh03.wav", "ambient/voices/playground_memory.wav" }
local LINES = { "hi01", "hi02", "overhere01", "behindyou01", "behindyou02", "watchout", "help01", "ohno", "runforyourlife01", "runforyourlife02", "no02", "getdown02", "imhurt01", "waitingsomebody", "youdbetterreload01", "question02", "question06", "question11", "answer05", "answer13", "gethellout", "overthere01", "startle01", "moan04" }

local function Loop(path, pos, vol, pitch, secs)
	-- (a loop has to be stopped by hand)
	sound.PlayFile("sound/" .. path, "3d noplay", function(ch)
		if not IsValid(ch) then return end
		ch:SetPos(pos) ch:Set3DFadeDistance(180, 1400) ch:SetPlaybackRate(pitch / 100) ch:SetVolume(0) ch:Play()
		local at, id = RealTime(), "frac_mind_" .. random(1e6)
		timer.Create(id, 0.05, 0, function()
			local t = RealTime() - at
			if t > secs or not IsValid(ch) then if IsValid(ch) then ch:Stop() end timer.Remove(id) return end
			ch:SetVolume(vol * clamp(t / 1.5, 0, 1) * clamp((secs - t) / 2, 0, 1))
		end)
	end)
end
local function Phrase(n)
	for i = 0, (n or 1) - 1 do
		timer.Simple(i * rand(0.9, 2.2), function()
			local f = random(2) == 1 and "male01" or "female01"
			local p = "vo/npc/" .. f .. "/" .. LINES[random(#LINES)] .. ".wav"
			if file.Exists("sound/" .. p, "GAME") then Say(p, Around(120, 520), 66, random(90, 101), rand(0.45, 0.75)) end
		end)
	end
end

---------------------------------------------------------------------------
-- a dead body that crawls. Only what is drawn of it: it lies where it lies
---------------------------------------------------------------------------
local crawl = {}
local ARM = { L = {}, R = {} }
for _, s in ipairs({ "L", "R" }) do for _, b in ipairs({ "UpperArm", "Forearm", "Hand" }) do ARM[s]["ValveBiped.Bip01_" .. s .. "_" .. b] = b == "Hand" and 1 or b == "Forearm" and 0.72 or 0.25 end end
local function Bones(ent)
	local s = crawl[ent]
	if not s then ent.hgCrawl = nil return end
	for i = 0, ent:GetBoneCount() - 1 do
		local m = ent:GetBoneMatrix(i)
		-- (from where it lay, never from where it was drawn last)
		if m and not s.was[i] then s.was[i] = m:GetTranslation() end
		if m then
			local add = s.off * s.k
			local w = s.side[i]
			if w then
				-- one hand reaches out while the other pulls
				local p = sin(s.t * 3.1 + (w[2] == "L" and 0 or math.pi))
				add = add + (s.dir * (12 * p) + vector_up * (6 * max(cos(s.t * 3.1 + (w[2] == "L" and 0 or math.pi)), 0))) * w[1] * s.k
			elseif s.up[i] then add = add + vector_up * ((2.4 + 1.2 * sin(s.t * 6.2)) * s.up[i] * s.k) end
			m:SetTranslation(s.was[i] + add)
			ent:SetBoneMatrix(i, m)
		end
	end
end
local function Stop(ent, s)
	crawl[ent] = nil
	if IsValid(ent) then
		ent.hgCrawl = nil
		ent:DrawShadow(true)
		if s.lo then ent:SetRenderBounds(s.lo, s.hi) end
		ent:InvalidateBoneCache()
	end
end
local function Crawl(ent)
	if not IsValid(ent) or crawl[ent] then return end
	local hb, pb = ent:LookupBone("ValveBiped.Bip01_Head1"), ent:LookupBone("ValveBiped.Bip01_Pelvis")
	if not hb or not pb then return end
	local a, b = ent:GetBonePosition(hb), ent:GetBonePosition(pb)
	local dir = a - b
	dir.z = 0
	if dir:Length() < 8 then return end
	dir:Normalize()
	local s = { was = {}, lay = ent:GetPos(), off = Vector(), dir = dir, k = 1, t = 0, at = RealTime(), base = b, side = {}, up = {}, far = 0 }
	for side, list in pairs(ARM) do for n, w in pairs(list) do local id = ent:LookupBone(n) if id then s.side[id] = { w, side } end end end
	for n, w in pairs({ Head1 = 1, Neck1 = 0.8, Spine4 = 0.6, Spine2 = 0.4 }) do local id = ent:LookupBone("ValveBiped.Bip01_" .. n) if id then s.up[id] = w end end
	s.lo, s.hi = ent:GetRenderBounds()
	ent:SetRenderBounds(s.lo - Vector(220, 220, 40), s.hi + Vector(220, 220, 40))
	-- (called where bodies are drawn, fake/sh_render.lua: a body at rest never builds its bones anew)
	ent.hgCrawl = Bones
	ent:DrawShadow(false)
	crawl[ent] = s
end
local function CrawlThink(dt)
	for ent, s in pairs(crawl) do
		if not IsValid(ent) then crawl[ent] = nil continue end
		s.t = s.t + dt
		local at = s.base + s.off
		-- it pulls itself along, stroke by stroke
		local v = max(sin(s.t * 6.2 + 0.6), 0) * 26 * dt
		local tr = util.TraceLine({ start = at + vector_up * 10, endpos = at + vector_up * 10 + s.dir * (v + 34), mask = MASK_SOLID_BRUSHONLY })
		if not tr.Hit and s.far < 170 then
			s.off = s.off + s.dir * v
			s.far = s.far + v
			local down = util.TraceLine({ start = at + vector_up * 24, endpos = at - vector_up * 60, mask = MASK_SOLID_BRUSHONLY })
			local was = util.TraceLine({ start = s.base + vector_up * 24, endpos = s.base - vector_up * 60, mask = MASK_SOLID_BRUSHONLY })
			if down.Hit and was.Hit then s.off.z = Lerp(min(dt * 8, 1), s.off.z, down.HitPos.z - was.HitPos.z) end
			if s.t > (s.rub or 0) then s.rub = s.t + 1.01 sound.Play("physics/body/body_medium_scrape_rough_loop1.wav", at, 55, 100, 0) sound.Play("player/clothes_generic_foley_0" .. random(5) .. ".wav", at, 60, random(80, 92), 0.6) end
		end
		local near = LocalPlayer():EyePos():DistToSqr(at) < 190 * 190
		if near or ent:GetPos():DistToSqr(s.lay) > 16 or RealTime() - s.at > 34 or not LocalPlayer():Alive() then
			-- come close, something flickers, and it never moved
			if near and hg.FracGlitch then hg.FracGlitch(0.75, 0.28) end
			if near then surface.PlaySound("ambient/levels/citadel/pod_open1.wav") end
			Stop(ent, s)
		end
	end
end

---------------------------------------------------------------------------
-- the Allseer: it hangs in front of you, and wherever you look it comes after
---------------------------------------------------------------------------
local SEER = Material("vgui/theallseer.png", "smooth")
local seer
local LAST = 15
local function Seer()
	local e = EyeAngles()
	seer = { at = RealTime(), y = e.y + (random(2) == 1 and 80 or -80), p = 0, k = 0 }
	if hg.PlayFadeSound then seer.snd = hg.PlayFadeSound("sound/trenchplane.mp3", 0.75, 1.5, false) end
end
local function SeerGone()
	if seer and seer.snd then seer.snd:FadeOut(1.2) end
	seer = nil
end
local function DrawSeer(w, h, dt)
	local t = RealTime() - seer.at
	if t > LAST or not LocalPlayer():Alive() then SeerGone() return end
	local e = EyeAngles()
	-- slow at first, then there is no getting it out of your sight
	local rate = 1.1 + 2.6 * clamp(t / LAST, 0, 1)
	local dy, dp = math.AngleDifference(e.y, seer.y), math.AngleDifference(e.p, seer.p)
	seer.y = seer.y + dy * min(dt * rate, 1)
	seer.p = seer.p + dp * min(dt * rate, 1)
	local f = h / 2 / math.tan(math.rad(37))
	local x = w / 2 + math.tan(math.rad(clamp(math.AngleDifference(e.y, seer.y), -80, 80))) * f
	local y = h / 2 - math.tan(math.rad(clamp(math.AngleDifference(e.p, seer.p), -60, 60))) * f
	local size = h * (0.62 + 0.3 * clamp(t / LAST, 0, 1) ^ 2)
	local near = 1 - clamp(math.abs(x - w / 2) / w, 0, 1)
	local j = (1.5 + 5 * near) * h / 1080
	surface.SetMaterial(SEER)
	surface.SetDrawColor(255, 255, 255, 232 * clamp(t / 1.2, 0, 1) * clamp((LAST - t) / 0.25, 0, 1))
	local r = SEER:Width() / max(SEER:Height(), 1)
	surface.DrawTexturedRectRotated(x + rand(-j, j), y + rand(-j, j), size * r, size, rand(-0.6, 0.6))
	if near > 0.8 and t > LAST * 0.4 then util.ScreenShake(EyePos(), 0.7 * near, 30, 0.12, 60) end
end

---------------------------------------------------------------------------
-- the song, and the dark that comes with it
---------------------------------------------------------------------------
local song, dark = nil, 0
local function Song()
	if song and not song.stopped or not hg.PlayFadeSound then return end
	song = hg.PlayFadeSound("sound/fractured/music/schizophrenia.mp3", 0.3, 4, false)
	if song then song.mindAt = RealTime() end
end
local function SongOn()
	if not song or song.stopped then return false end
	if RealTime() - (song.mindAt or 0) < 2 then return true end
	return IsValid(song.ch) and song.ch:GetState() == GMOD_CHANNEL_PLAYING
end
local function Quiet()
	if song and not song.stopped then song:FadeOut(2) end
	song = nil
	SeerGone()
	for e, s in pairs(crawl) do Stop(e, s) end
end

local lastAt = 0
hook.Add("HUDPaintBackground", "frac_mind", function()
	local now = RealTime()
	local dt = clamp(now - lastAt, 0, 0.1)
	lastAt = now
	if next(crawl) then CrawlThink(dt) end
	local on = SongOn() and LocalPlayer():Alive()
	if song and not song.stopped and not LocalPlayer():Alive() then Quiet() end
	dark = math.Approach(dark, on and 1 or 0, dt / (on and 5 or 2))
	local w, h = ScrW(), ScrH()
	if dark > 0 then
		-- it breathes, and now and then it closes in as if something came
		local b = 0.5 + 0.5 * sin(now * 1.15)
		local close = max(sin(now * 0.31) * sin(now * 0.17 + 1), 0) ^ 2
		local k = dark * (0.72 + 0.12 * b + 0.16 * close)
		local gw, gh = w * (0.3 + 0.05 * b + 0.12 * close), h * (0.34 + 0.05 * b + 0.12 * close)
		surface.SetDrawColor(0, 0, 0, 255 * k)
		for _ = 1, 2 do
			surface.SetMaterial(GL) surface.DrawTexturedRect(0, 0, gw, h)
			surface.SetMaterial(GR) surface.DrawTexturedRect(w - gw, 0, gw, h)
			surface.SetMaterial(GU) surface.DrawTexturedRect(0, 0, w, gh)
			surface.SetMaterial(GD) surface.DrawTexturedRect(0, h - gh, w, gh)
		end
	end
	if seer then DrawSeer(w, h, dt) end
end)

net.Receive("frac_mind", function()
	local what = net.ReadUInt(4)
	if what == 1 then Crawl(net.ReadEntity())
	elseif what == 2 then Seer()
	elseif what == 3 then Song()
	elseif what == 4 then Say(LAUGH[random(#LAUGH)], Around(700, 1500), 74, random(78, 92), 0.4)
	elseif what == 5 then local c = CRY[random(#CRY)] Loop(c[1], Around(260, 900), c[2], c[3], rand(6, 11))
	elseif what == 6 then Phrase(LocalPlayer():GetNWBool("frac_schizo", false) and random(1, 3) or 1)
	elseif what == 7 then Quiet() end
end)
hook.Add("PostCleanupMap", "frac_mind", Quiet)