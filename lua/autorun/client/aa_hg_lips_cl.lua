-- Talking faces: which shape a mouth has from moment to moment. Used by the faces in
-- hg_pain_face_cl.lua, for everybody close enough to see it.
--
--   voice lines, screams and the like   the silent copy that already plays along there is
--                 looked at 30 times a second: where in it the sound is says whether it is
--                 an F, an S, an SH, an M, or which vowel (that is what tells them apart by ear, too)
--   microphones   the game only gives away how loud somebody is, never what the sound is.
--                 So: the beat of the syllables, lips together or teeth on the lip in the
--                 gaps between them (nearly silent hissing = F and S), a new vowel for every
--                 syllable, and a scream when they really are screaming
--
-- lip_test <shape|off>   hold one shape on the face you look at, or your own
--                        (aa eh ee oh oo ff ss sh mm th)

hg = hg or {}
hg.Lips = hg.Lips or {}
local L = hg.Lips
local clamp, max, min, abs, exp, sin = math.Clamp, math.max, math.min, math.abs, math.exp, math.sin

-- the shapes, and how far the jaw is down in them
L.SHAPES = {
	aa = { part = 0.55, mouth_drop = 0.5, lower_lip = 0.2 },
	eh = { part = 0.6, stretcher = 0.3, mouth_drop = 0.2, upper_raiser = 0.12 },
	ee = { part = 0.65, stretcher = 0.6, corner_puller = 0.35, upper_raiser = 0.25, lower_lip = 0.2 },
	oh = { funneler = 0.8, puckerer = 0.45, mouth_drop = 0.25 },
	oo = { puckerer = 1, funneler = 0.65, part = 0.15 },
	-- the lower lip up against the teeth
	ff = { bite = 1, upper_raiser = 0.45, part = 0.25, chin_raiser = 0.35, lowerer = 0.1 },
	-- the teeth together, the lips off them
	ss = { part = 0.85, stretcher = 0.4, lower_lip = 0.35, upper_raiser = 0.25, jaw_clencher = 0.25 },
	sh = { funneler = 0.85, puckerer = 0.35, part = 0.55 },
	mm = { presser = 0.8, tightener = 0.4, chin_raiser = 0.25 },
	th = { part = 0.6, upper_raiser = 0.15, lower_lip = 0.15 },
	brow = { inner_raiser = 0.45, outer_raiser = 0.5, lid_raiser = 0.15 },
}
L.JAW = { aa = 1, eh = 0.62, ee = 0.26, oh = 0.62, oo = 0.3, ff = 0.06, ss = 0.04, sh = 0.12, mm = 0, th = 0.26 }
local NAMES = { "aa", "eh", "ee", "oh", "oo", "ff", "ss", "sh", "mm", "th" }
L.NAMES = NAMES

function L.New() return { w = {}, at = 0, jaw = 0 } end

local function Settle(m, shape, k, dt)
	local up, down = 1 - exp(-dt * 34), 1 - exp(-dt * 21)
	local jaw = 0
	for _, n in ipairs(NAMES) do
		local want = n == shape and k or 0
		local c = m.w[n] or 0
		c = c + (want - c) * (want > c and up or down)
		m.w[n] = c
		jaw = jaw + c * L.JAW[n]
	end
	m.jaw = jaw
	return jaw
end

---------------------------------------------------------------------------
-- from a stream
---------------------------------------------------------------------------
local EDGE = { 90, 300, 600, 1100, 1900, 3000, 4800, 9500 }
local fft, band = {}, {}

function L.Hear(ch, level)
	local n = ch:FFT(fft, FFT_512)
	if not n or n < 64 then return end
	local hz = (ch:GetSamplingRate() or 44100) / 2 / n
	local all = 0
	for i = 1, 7 do
		local a, b = max(math.floor(EDGE[i] / hz), 1), min(math.floor(EDGE[i + 1] / hz), n)
		local s = 0
		for j = a, b do local x = fft[j] or 0 s = s + x * x end
		band[i] = s ^ 0.5
		all = all + band[i]
	end
	if all < 1e-5 then return "mm" end
	local b0, b1, b2, b3, b4, b5, b6 = band[1], band[2], band[3], band[4], band[5], band[6], band[7]
	local hiss = (b5 + b6 + 0.35 * b4) / all
	if hiss > 0.5 and (b0 + b1) / all < 0.3 then
		-- all of it up there: air over teeth
		if level < 0.3 and b6 < 1.7 * b5 + 0.6 * b4 then return "ff" end
		if b6 > b5 * 0.95 then return "ss" end
		return "sh"
	end
	if b0 / all > 0.56 and level < 0.62 then return "mm" end
	local low = b0 + b1 + b2
	local open = b2 / max(low, 1e-6)
	local front = b4 / max(b2 + b3 + b4, 1e-6)
	if open > 0.4 and level > 0.25 then return "aa" end
	if front > 0.42 then return open < 0.24 and "ee" or "eh" end
	if open < 0.2 then return front < 0.24 and "oo" or "th" end
	if front < 0.24 then return "oh" end
	return "eh"
end

-- m: L.New(), ch: the stream, level: 0-1. How far the jaw is down
function L.FromSound(m, ch, level, now, dt)
	if now >= m.at then
		m.at = now + 0.033
		local s = level > 0.05 and L.Hear(ch, level) or level > 0.02 and "th" or nil
		-- (one odd look at it does not make a shape)
		if s == m.last or now - (m.since or 0) > 0.07 then
			if s ~= m.shape then m.since = now end
			m.shape = s
		end
		m.last = s
	end
	return Settle(m, m.shape, m.shape and (L.JAW[m.shape] < 0.15 and min(0.45 + level * 1.4, 1) or min(0.2 + level * 1.05, 1)) or 0, dt)
end

---------------------------------------------------------------------------
-- from a microphone
---------------------------------------------------------------------------
local VOWELS = { "aa", "eh", "ee", "oh", "eh", "aa", "oo", "ee", "th" }
local GAPS = { "mm", "ff", "ss", "mm", "th", "sh", "ff" }

-- vol: ply:VoiceVolume(). Returns how far the jaw is down and how much of a scream it is
function L.FromMic(m, vol, now, dt)
	m.fast = (m.fast or 0) + (vol - (m.fast or 0)) * (1 - exp(-dt * (vol > (m.fast or 0) and 55 or 30)))
	m.slow = (m.slow or 0) + (vol - (m.slow or 0)) * (1 - exp(-dt * 5))
	-- how loud this one usually is: microphones differ a lot
	if vol > 0.012 then m.usual = (m.usual or max(vol, 0.05)) + (vol - (m.usual or vol)) * (1 - exp(-dt * 0.35)) end
	local usual = max(m.usual or 0.1, 0.035)
	m.top = max((m.top or usual) * exp(-dt * 0.8), vol, usual)
	local rel = clamp(m.fast / m.top, 0, 1)
	-- a syllable begins where it swells again
	m.low = min((m.low or 1) + dt * 1.6, rel)
	if rel > 0.22 and rel > m.low + 0.16 and now - (m.syl or 0) > 0.085 then
		m.syl, m.low, m.gap = now, rel, false
		m.vowel = VOWELS[math.random(#VOWELS)]
	elseif rel < 0.2 and not m.gap then
		m.gap, m.gapAt = true, now
		m.cons = GAPS[math.random(#GAPS)]
	end
	local shape, k
	if m.gap then
		-- hissing: quiet, but there
		if vol > 0.004 and now - (m.gapAt or 0) < 0.35 then shape, k = m.cons, 0.85
		elseif vol > 0.004 then shape, k = "ff", 0.8 end
	elseif rel > 0.08 then
		shape, k = m.vowel or "eh", clamp(0.15 + rel ^ 0.8 * (0.5 + min(m.slow * 2.2, 0.6)), 0, 1)
	end
	local yell = clamp((m.slow - 0.3) / 0.26, 0, 1)
	-- far over how they talk
	yell = max(yell, clamp((m.slow / usual - 2) / 1.4, 0, 1) * clamp((m.slow - 0.13) / 0.12, 0, 1))
	m.yell = (m.yell or 0) + (yell - (m.yell or 0)) * (1 - exp(-dt * (yell > (m.yell or 0) and 12 or 5)))
	local jaw = Settle(m, shape, k or 0, dt)
	return max(jaw * (0.7 + 0.5 * min(m.slow * 3, 1)), m.yell * (0.75 + 0.25 * rel)), m.yell
end

-- your own volume is not always given back to you: talk along to nothing then
function L.Pretend(now, seed)
	local beat = max(sin(now * 14.3 + seed + 1.7 * sin(now * 2.1)), 0)
	return (0.05 + 0.16 * beat) * (sin(now * 1.9 + seed) > -0.75 and 1 or 0.02)
end

concommand.Add("lip_test", function(_, _, args)
	local n = args[1]
	L.test = n and L.JAW[n] and n or nil
	local who = LocalPlayer():GetEyeTrace().Entity
	if L.test then L.testOn = IsValid(who) and who:IsPlayer() and who or LocalPlayer() end
	print("[lips] " .. (L.test or "off") .. "   shapes: " .. table.concat(NAMES, " "))
end)