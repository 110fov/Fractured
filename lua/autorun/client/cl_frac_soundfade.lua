-- Faded sound.PlayFile playback: Gang Wars intro/end music and the death report goodbye.
hg = hg or {}
hg.FadeSounds = hg.FadeSounds or {}

local list = hg.FadeSounds

local function Apply(h)
	if IsValid(h.ch) then h.ch:SetVolume(math.Clamp(h.volume, 0, 1)) end
end

local function Fade(h, target, seconds, stopAfter)
	seconds = math.max(seconds or 0, 0)
	if seconds <= 0 and not stopAfter then
		h.fade = nil
		h.volume = target
		Apply(h)
		return
	end
	h.fade = { from = h.volume, to = target, t0 = RealTime(), dur = seconds, stop = stopAfter or false }
end

local function Step()
	local now = RealTime()
	for i = #list, 1, -1 do
		local h = list[i]
		local f = h.fade
		local removed = false
		if f then
			local p = f.dur > 0 and math.Clamp((now - f.t0) / f.dur, 0, 1) or 1
			h.volume = f.from + (f.to - f.from) * p
			Apply(h)
			if p >= 1 then
				h.fade = nil
				if f.stop then
					if IsValid(h.ch) then h.ch:Stop() end
					h.ch = nil
					h.stopped = true
					list[i] = list[#list]
					list[#list] = nil
					removed = true
					if h.onStopped then h.onStopped() end
				end
			end
		end
		if not removed and h.stopped and not IsValid(h.ch) then
			list[i] = list[#list]
			list[#list] = nil
		end
	end
end
hook.Add("Think", "FracSoundFade", Step)

-- Plays path from silence up to volume over fadeIn seconds (looping if asked).
-- Handle: :FadeTo(volume, seconds), :FadeOut(seconds, onStopped), :Stop()
function hg.PlayFadeSound(path, volume, fadeIn, loop)
	local h = { volume = 0 }
	list[#list + 1] = h
	Fade(h, volume or 1, fadeIn or 0, false)

	sound.PlayFile(path, "noblock", function(ch, err, errStr)
		if h.stopped then
			if IsValid(ch) then ch:Stop() end
			return
		end
		if not IsValid(ch) then
			h.stopped = true
			print("[Frac] Could not play " .. tostring(path) .. " (" .. tostring(err) .. ": " .. tostring(errStr) .. ")")
			return
		end
		h.ch = ch
		if loop then ch:EnableLooping(true) end
		Apply(h)
		ch:Play()
	end)

	function h:FadeTo(vol, seconds)
		if self.stopped then return end
		Fade(self, vol or 1, seconds or 0, false)
	end

	function h:FadeOut(seconds, onStopped)
		if self.stopped then return end
		self.onStopped = onStopped
		Fade(self, 0, seconds or 0, true)
	end

	function h:Stop()
		if self.stopped then return end
		self.stopped = true
		self.fade = nil
		if IsValid(self.ch) then self.ch:Stop() end
		self.ch = nil
	end

	function h:IsPlaying()
		return IsValid(self.ch) and self.ch:GetState() == GMOD_CHANNEL_PLAYING
	end

	return h
end
