-- Hand gestures, made out of the arms themselves instead of ready animations: they start
-- from wherever the hands are, go with the view, bend at the wrist like a wrist does and
-- work from your own eyes as from everybody else's. With a weapon in the hands the left one
-- does what one hand can do.
--
-- hg_gesture <name>          do it (again: stop, for those that are held)
-- hg_gesture                 lists them
-- Radial menu: "Do Gesture", right mouse button (cl_hud.lua takes G.MENU).
--
-- A gesture: len seconds (hold = until something else is done with the hands), R / L the
-- keys of each hand. L = true: the left hand mirrors the right one. A key:
--   t    when it is there                 p    middle of the palm {forward, out, up} from between
--   h    p is seen from the head instead       the shoulders ("out" is to the hand's own side)
--   tip  p is where the first fingertip is
--   d    where the fingers point          n    where the palm looks           s    shape of the hand
--   e    where the elbow goes {out, down, forward}
-- osc = { from, to, rate, p =, d =, turn = true (a circle) }: goes on top of that
-- body(t, s): { shrug, tilt (to the right), nod, turn (to the left), bow } in degrees, s = 1 / -1 the hand     snd = { { when, file, loud, pitch } }

hg = hg or {}
hg.Gestures = hg.Gestures or {}
local G = hg.Gestures

local sin, cos, pi, clamp, min, max = math.sin, math.cos, math.pi, math.Clamp, math.min, math.max
local IsValid, CurTime = IsValid, CurTime

local LIST = {}   -- [name] = gesture
local ORDER = {}  -- [id] = name
local function Add(name, title, o)
	o.name, o.title = name, title
	o.len = o.len or 1.8
	ORDER[#ORDER + 1] = name
	o.id = #ORDER
	o.both = o.L ~= nil
	LIST[name] = o
end

local function Pulse(t, from, to, over)
	local a, b = clamp((t - from) / over, 0, 1), clamp((to - t) / over, 0, 1)
	local x = min(a, b)
	return x * x * (3 - 2 * x)
end
-- a, b, a, b ... every `step` seconds
local function Again(from, count, step, a, b, last)
	local out = {}
	local function Put(t, k)
		local c = table.Copy(k)
		c.t = t
		out[#out + 1] = c
	end
	Put(from, a)
	for i = 1, count do
		Put(from + (i - 0.5) * step, b)
		Put(from + i * step, a)
	end
	if last then out[#out + 1] = last end
	return out
end
local FOLEY = { "weapons/nmrih/items/clothes_generic_foley_01.wav", "weapons/nmrih/items/clothes_generic_foley_02.wav", "weapons/nmrih/items/clothes_generic_foley_03.wav", "weapons/nmrih/items/clothes_generic_foley_04.wav", "weapons/nmrih/items/clothes_generic_foley_05.wav" }

---------------------------------------------------------------------------
-- telling somebody something
---------------------------------------------------------------------------
Add("stop", "Stop!", { len = 1.7,
	R = { { t = 0.24, p = { 17, 4, 3 }, d = { 0.1, 0, 1 }, n = { 1, 0, 0 }, s = "open" }, { t = 0.36, p = { 20, 3.5, 3.5 }, d = { -0.12, 0, 1 }, n = { 1, 0, 0.12 }, s = "open" }, { t = 1.3, p = { 19.4, 3.5, 3.3 }, d = { -0.08, 0, 1 }, n = { 1, 0, 0.1 }, s = "open" } } })
Add("here", "Come here", { len = 2.3,
	R = Again(0.34, 3, 0.52, { p = { 15.5, 4, -2 }, d = { 1, -0.1, 0.35 }, n = { -0.35, 0, 1 }, s = "point" }, { p = { 14.6, 3.8, -1.6 }, d = { 0.92, -0.12, 0.5 }, n = { -0.5, 0, 1 }, s = "hook" }) })
Add("you", "You!", { len = 1.7, aim = 1,
	R = { { t = 0.2, p = { 14, 4, 3 }, d = { 0.9, 0, 0.5 }, n = { 0.2, -0.6, -1 }, s = "point" }, { t = 0.38, p = { 21.5, 2.6, 2.6 }, d = { 1, -0.04, 0 }, n = { 0, -0.55, -1 }, s = "point" }, { t = 1.2, p = { 20.8, 2.6, 2.4 }, d = { 1, -0.04, 0.02 }, n = { 0, -0.55, -1 }, s = "point" } } })
Add("shush", "Quiet!", { len = 2,
	R = { { t = 0.36, h = true, tip = true, p = { 7.3, 0.2, 3.9 }, d = { 0.1, -0.22, 1 }, n = { -0.5, -1, 0 }, s = "point", e = { 9, 13, 5 } }, { t = 1.45, h = true, tip = true, p = { 7, 0.1, 4.1 }, d = { 0.08, -0.2, 1 }, n = { -0.5, -1, 0 }, s = "point", e = { 9, 13, 5 } } },
	body = function(t) return { nod = 5 * Pulse(t, 0.2, 1.8, 0.4) } end })
Add("watching", "I'm watching you", { len = 2.6,
	R = { { t = 0.34, h = true, tip = true, p = { 8.2, 0.4, 3.6 }, d = { -1, -0.12, 0.16 }, n = { 0.1, 0, -1 }, s = "fork", e = { 14, 5, 7 } }, { t = 0.62, h = true, tip = true, p = { 9.2, 0.4, 3.7 }, d = { -1, -0.12, 0.12 }, n = { 0.1, 0, -1 }, s = "fork", e = { 14, 5, 7 } }, { t = 0.86, h = true, tip = true, p = { 8, 0.4, 3.6 }, d = { -1, -0.12, 0.16 }, n = { 0.1, 0, -1 }, s = "fork", e = { 14, 5, 7 } },
		{ t = 1.22, p = { 19.5, 3, 3.6 }, d = { 1, -0.03, 0 }, n = { 0, -0.35, -1 }, s = "fork" }, { t = 2.1, p = { 19, 3, 3.3 }, d = { 1, -0.03, -0.04 }, n = { 0, -0.35, -1 }, s = "fork" } } })
Add("listen", "Can't hear you", { len = 2.4,
	R = { { t = 0.34, h = true, p = { 1.6, 5.4, 3 }, d = { 0.28, 0.12, 1 }, n = { 0.8, -0.75, 0 }, s = "cup", e = { 15, 7, 2 } }, { t = 1.9, h = true, p = { 1.9, 5.2, 3.1 }, d = { 0.3, 0.12, 1 }, n = { 0.8, -0.75, 0 }, s = "cup", e = { 15, 7, 2 } } },
	body = function(t, s) local w = Pulse(t, 0.15, 2.2, 0.5) return { turn = 17 * s * w, tilt = 9 * s * w, bow = 5 * w } end })
Add("timeout", "Time out", { len = 2,
	R = { { t = 0.36, tip = true, p = { 13.5, -1.2, 3.4 }, d = { 0.06, -0.1, 1 }, n = { 0, -1, 0 }, s = "flat" }, { t = 0.5, tip = true, p = { 13.5, -1.2, 4.4 }, d = { 0.06, -0.1, 1 }, n = { 0, -1, 0 }, s = "flat" }, { t = 0.64, tip = true, p = { 13.5, -1.2, 3.6 }, d = { 0.06, -0.1, 1 }, n = { 0, -1, 0 }, s = "flat" }, { t = 0.78, tip = true, p = { 13.5, -1.2, 4.4 }, d = { 0.06, -0.1, 1 }, n = { 0, -1, 0 }, s = "flat" } },
	L = { { t = 0.34, p = { 13.5, 0, 5.6 }, d = { 0.12, -1, 0.02 }, n = { 0, 0, -1 }, s = "flat", e = { 14, 4, 5 } } } })
Add("no", "No way", { len = 1.9,
	R = { { t = 0.3, p = { 12.4, -3.6, 4.6 }, d = { 0.1, -0.55, 0.85 }, n = { 1, 0, 0 }, s = "flat", e = { 11, 9, 5 } }, { t = 1, p = { 12.4, -3.8, 4.4 }, d = { 0.1, -0.55, 0.85 }, n = { 1, 0, 0 }, s = "flat", e = { 11, 9, 5 } }, { t = 1.35, p = { 14, 11, 0 }, d = { 0.7, 0.4, 0.5 }, n = { 0.3, 0, -1 }, s = "flat" } },
	L = { { t = 0.3, p = { 14.4, -3.6, 4.6 }, d = { 0.1, -0.55, 0.85 }, n = { 1, 0, 0 }, s = "flat", e = { 11, 9, 5 } }, { t = 1, p = { 14.4, -3.8, 4.4 }, d = { 0.1, -0.55, 0.85 }, n = { 1, 0, 0 }, s = "flat", e = { 11, 9, 5 } }, { t = 1.35, p = { 14.5, 11, 0 }, d = { 0.7, 0.4, 0.5 }, n = { 0.3, 0, -1 }, s = "flat" } },
	body = function(t) return { turn = 9 * sin(t * 11) * Pulse(t, 0.35, 1.3, 0.2) } end })
Add("big", "This big", { len = 2.4,
	R = { { t = 0.32, p = { 14, 4, -1 }, d = { 1, 0.05, 0.12 }, n = { 0, -1, 0 }, s = "flat" }, { t = 1.05, p = { 13, 15, 0.5 }, d = { 1, 0.3, 0.14 }, n = { 0, -1, 0 }, s = "flat" }, { t = 1.25, p = { 13.4, 13.6, 0 }, d = { 1, 0.24, 0.14 }, n = { 0, -1, 0 }, s = "flat" }, { t = 1.95, p = { 13.2, 14, 0 }, d = { 1, 0.24, 0.12 }, n = { 0, -1, 0 }, s = "flat" } }, L = true })
Add("watch", "What time is it?", { len = 2.5,
	L = { { t = 0.36, p = { 11.5, -3, 0.6 }, d = { 0.2, -1, 0.06 }, n = { 0.35, 0, -1 }, s = "loose", e = { 13, 8, 4 } }, { t = 2, p = { 11.5, -3.2, 0.9 }, d = { 0.2, -1, 0.06 }, n = { 0.35, 0, -1 }, s = "loose", e = { 13, 8, 4 } } },
	R = Again(0.62, 4, 0.3, { tip = true, p = { 11.4, -3.6, 4.4 }, d = { 0, -0.75, -0.65 }, n = { -0.2, -0.5, -0.7 }, s = "point" }, { tip = true, p = { 11.2, -3.7, 2.5 }, d = { 0, -0.72, -0.7 }, n = { -0.2, -0.5, -0.7 }, s = "point" }),
	body = function(t) return { nod = 14 * Pulse(t, 0.2, 2.2, 0.4) } end })

---------------------------------------------------------------------------
-- talking with the hands
---------------------------------------------------------------------------
Add("ok", "OK", { len = 1.7,
	R = { { t = 0.28, p = { 13.5, 5.5, 5 }, d = { 0.25, 0.08, 1 }, n = { 1, -0.15, 0 }, s = "okay" }, { t = 0.46, p = { 15, 5.2, 5.6 }, d = { 0.12, 0.08, 1 }, n = { 1, -0.15, 0 }, s = "okay" }, { t = 1.3, p = { 14.6, 5.2, 5.4 }, d = { 0.14, 0.08, 1 }, n = { 1, -0.15, 0 }, s = "okay" } } })
Add("peace", "Peace", { len = 1.9,
	R = { { t = 0.3, p = { 13.5, 5.5, 5.6 }, d = { 0.1, 0.1, 1 }, n = { 1, -0.1, 0 }, s = "peace" }, { t = 1.5, p = { 13.7, 5.4, 5.8 }, d = { 0.1, 0.02, 1 }, n = { 1, -0.1, 0 }, s = "peace" } }, osc = { 0.35, 1.4, 1.5, d = { 0, 0.12, 0 } } })
Add("callme", "Call me", { len = 2.3,
	R = { { t = 0.36, h = true, p = { 3.4, 5.4, 0.7 }, d = { 0.82, -0.05, 0.55 }, n = { 0.05, -1, 0.05 }, s = "phone", e = { 13, 10, 5 } }, { t = 1.9, h = true, p = { 3.5, 5.3, 0.8 }, d = { 0.82, -0.05, 0.55 }, n = { 0.05, -1, 0.05 }, s = "phone", e = { 13, 10, 5 } } },
	osc = { 0.5, 1.7, 3.6, p = { 0, 0.25, 0.35 }, d = { 0, 0, 0.1 } }, body = function(t, s) return { tilt = 7 * s * Pulse(t, 0.2, 2.1, 0.4) } end })
Add("gun", "Finger gun", { len = 1.9, aim = 1,
	R = { { t = 0.3, p = { 18.5, 3, 4.4 }, d = { 1, -0.02, 0.02 }, n = { 0, -1, -0.12 }, s = "pistol" }, { t = 0.55, p = { 18.7, 3, 4.4 }, d = { 1, -0.02, 0.02 }, n = { 0, -1, -0.12 }, s = "pistol" }, { t = 0.61, p = { 17, 3.2, 5.8 }, d = { 0.82, -0.02, 0.6 }, n = { 0, -1, -0.12 }, s = "bang" }, { t = 0.85, p = { 18.7, 3, 4.4 }, d = { 1, -0.02, 0.02 }, n = { 0, -1, -0.12 }, s = "pistol" }, { t = 0.98, p = { 18.7, 3, 4.4 }, d = { 1, -0.02, 0.02 }, n = { 0, -1, -0.12 }, s = "pistol" }, { t = 1.04, p = { 17, 3.2, 5.8 }, d = { 0.82, -0.02, 0.6 }, n = { 0, -1, -0.12 }, s = "bang" }, { t = 1.3, h = true, p = { 11, 2.6, -1 }, d = { -0.1, 0.05, 1 }, n = { -0.2, -1, 0 }, s = "pistol" }, { t = 1.6, h = true, p = { 10.6, 2.4, -0.8 }, d = { -0.15, 0.05, 1 }, n = { -0.2, -1, 0 }, s = "pistol" } } })
Add("money", "Money", { len = 2.2,
	R = { { t = 0.3, p = { 13.5, 5, 1.5 }, d = { 0.62, -0.05, 0.75 }, n = { -0.75, -0.2, 0.65 }, s = "rub" }, { t = 1.8, p = { 13.7, 5, 1.7 }, d = { 0.62, -0.05, 0.75 }, n = { -0.75, -0.2, 0.65 }, s = "rub" } }, rub = true })
Add("snap", "Snap", { len = 1.7,
	R = { { t = 0.3, p = { 14, 5.5, 3.2 }, d = { 0.7, -0.05, 0.75 }, n = { 0.2, -1, 0.1 }, s = "snap" }, { t = 0.52, p = { 13.4, 5.6, 3.6 }, d = { 0.6, -0.05, 0.85 }, n = { 0.2, -1, 0.1 }, s = "snap" }, { t = 0.58, p = { 14.4, 5.4, 2.9 }, d = { 0.85, -0.1, 0.5 }, n = { 0.2, -1, 0.1 }, s = "snapped" }, { t = 0.86, p = { 13.6, 5.6, 3.4 }, d = { 0.65, -0.05, 0.8 }, n = { 0.2, -1, 0.1 }, s = "snap" }, { t = 0.98, p = { 13.4, 5.6, 3.6 }, d = { 0.6, -0.05, 0.85 }, n = { 0.2, -1, 0.1 }, s = "snap" }, { t = 1.04, p = { 14.4, 5.4, 2.9 }, d = { 0.85, -0.1, 0.5 }, n = { 0.2, -1, 0.1 }, s = "snapped" } },
	snd = { { 0.57, "fractured/gesture/snap1.wav", 66, 100 }, { 1.03, "fractured/gesture/snap2.wav", 66, 103 } } })
Add("quotes", "Air quotes", { len = 2.1,
	R = Again(0.32, 3, 0.4, { h = true, p = { 9.5, 7.6, -0.5 }, d = { 0.12, 0.06, 1 }, n = { 1, 0, 0 }, s = "peace" }, { h = true, p = { 9.7, 7.5, -0.8 }, d = { 0.2, 0.06, 1 }, n = { 1, 0, -0.1 }, s = "quote" }), L = true })
Add("crazy", "Crazy", { len = 2.4,
	R = { { t = 0.34, h = true, tip = true, p = { 2.6, 5.4, 4.6 }, d = { -0.06, -1, 0.3 }, n = { 0.25, -0.2, -1 }, s = "point", e = { 17, 5, 3 } } }, osc = { 0.4, 2, 1.7, p = { 1.5, 0, 1.5 }, turn = true },
	body = function(t, s) return { tilt = -6 * s * Pulse(t, 0.2, 2.2, 0.4) } end })
Add("shake", "Shake hands", { len = 4, hold = true,
	R = { { t = 0.4, p = { 18.5, 1.6, -6 }, d = { 1, -0.08, 0.02 }, n = { 0, -1, 0.08 }, s = "shake" } }, osc = { 0.4, 99, 0.35, p = { 0.15, 0, 0.25 } },
	body = function(t) return { bow = 6 * Pulse(t, 0.1, 99, 0.6) } end })
Add("highfive", "High five", { len = 4, hold = true,
	R = { { t = 0.36, p = { 14.5, 4.5, 11.5 }, d = { 0.1, 0.02, 1 }, n = { 1, -0.05, 0 }, s = "open" } }, osc = { 0.4, 99, 0.5, p = { 0.3, 0, 0.35 } } })

---------------------------------------------------------------------------
-- how it feels
---------------------------------------------------------------------------
Add("facepalm", "Facepalm", { len = 2.7,
	R = { { t = 0.3, h = true, p = { 10, 1.4, 5 }, d = { -0.1, -0.4, 0.9 }, n = { -1, 0, 0 }, s = "claw", e = { 10, 12, 6 } }, { t = 0.4, h = true, p = { 6.6, 0.7, 4.4 }, d = { -0.05, -0.42, 0.9 }, n = { -1, 0, 0 }, s = "face", e = { 10, 12, 6 } }, { t = 1.3, h = true, p = { 6.6, 0.7, 4.1 }, d = { -0.05, -0.42, 0.9 }, n = { -1, 0, 0 }, s = "face", e = { 10, 12, 6 } }, { t = 2.2, h = true, p = { 6.8, 0.6, 0.4 }, d = { -0.1, -0.4, 0.9 }, n = { -1, 0, 0 }, s = "face", e = { 10, 12, 6 } } },
	body = function(t) return { nod = 17 * Pulse(t, 0.36, 2.6, 0.3) + 2 * sin(t * 6) * Pulse(t, 0.8, 1.6, 0.3), bow = 5 * Pulse(t, 0.36, 2.6, 0.5) } end,
	snd = { { 0.39, "physics/body/body_medium_impact_soft5.wav", 55, 125 } } })
Add("think", "Hmm...", { len = 6, hold = true,
	R = { { t = 0.45, h = true, p = { 6.7, 1.3, -3.4 }, d = { -0.12, -0.2, 1 }, n = { -1, -0.1, 0.2 }, s = "chin", e = { 6, 14, 6 } } }, osc = { 0.6, 99, 0.45, p = { 0, 0, 0.25 }, d = { 0, 0.05, 0 } },
	body = function(t, s) return { tilt = 5 * s * Pulse(t, 0.3, 99, 0.6), nod = -4 * Pulse(t, 0.3, 99, 0.6), turn = 5 * sin(t * 0.7) * Pulse(t, 0.8, 99, 0.8) } end })
Add("scratch", "Scratch your head", { len = 2.5,
	R = { { t = 0.4, h = true, tip = true, p = { -0.6, 3, 8.4 }, d = { -0.2, -0.85, -0.4 }, n = { 0.05, -0.45, -1 }, s = "claw", e = { 14, 2, 3 } }, { t = 2, h = true, tip = true, p = { -0.8, 2.8, 8.5 }, d = { -0.2, -0.85, -0.4 }, n = { 0.05, -0.45, -1 }, s = "claw", e = { 14, 2, 3 } } }, osc = { 0.45, 1.95, 4.6, p = { 0.8, 0.35, 0 }, d = { 0.08, 0, 0 } },
	body = function(t, s) return { tilt = -7 * s * Pulse(t, 0.25, 2.3, 0.4), nod = 5 * Pulse(t, 0.25, 2.3, 0.4) } end })
Add("wipe", "Wipe your forehead", { len = 2.1,
	R = { { t = 0.42, h = true, p = { 7.4, -4, 6.6 }, d = { -0.15, -1, 0.25 }, n = { 1, -0.1, 0.25 }, s = "loose", e = { 15, 0, 6 } }, { t = 1.02, h = true, p = { 7.3, 4.6, 6.8 }, d = { 0.1, -1, 0.3 }, n = { 1, 0, 0.25 }, s = "loose", e = { 17, 0, 4 } }, { t = 1.3, p = { 14, 11, -3 }, d = { 0.6, 0.3, -0.7 }, n = { 0.6, 0, -0.9 }, s = "loose" }, { t = 1.42, p = { 14, 12, -5 }, d = { 0.5, 0.35, -0.9 }, n = { 0.6, 0, -0.9 }, s = "open" } },
	body = function(t, s) return { tilt = 5 * s * Pulse(t, 0.3, 1.3, 0.3), nod = -5 * Pulse(t, 0.3, 1.3, 0.3) } end, snd = { { 0.5, FOLEY, 48, 105 } } })
Add("heart", "Hand on heart", { len = 2.6,
	R = { { t = 0.45, p = { 6.4, -3.6, -4.6 }, d = { -0.05, -0.9, 0.42 }, n = { -1, 0, 0 }, s = "flat", e = { 9, 11, 5 } }, { t = 2.1, p = { 6.6, -3.6, -4.8 }, d = { -0.05, -0.9, 0.42 }, n = { -1, 0, 0 }, s = "flat", e = { 9, 11, 5 } } },
	body = function(t) local w = Pulse(t, 0.4, 2.4, 0.5) return { nod = 9 * w, bow = 6 * w } end })
Add("yes", "Yes!", { len = 1.6,
	R = { { t = 0.26, p = { 11, 6.5, 6 }, d = { 0.2, 0, 1 }, n = { -0.1, -1, 0 }, s = "fist" }, { t = 0.4, p = { 10.5, 6, -4 }, d = { 0.75, -0.1, 0.65 }, n = { -0.6, -0.5, 0.6 }, s = "fist" }, { t = 0.62, p = { 11, 6.4, 1.5 }, d = { 0.45, -0.05, 0.9 }, n = { -0.3, -1, 0.2 }, s = "fist" }, { t = 0.78, p = { 10.5, 6, -4.5 }, d = { 0.75, -0.1, 0.65 }, n = { -0.6, -0.5, 0.6 }, s = "fist" } },
	body = function(t) return { bow = 6 * (Pulse(t, 0.3, 0.55, 0.1) + Pulse(t, 0.68, 1.1, 0.12)) } end, snd = { { 0.36, FOLEY, 55, 108 } } })
Add("rock", "Rock on", { len = 2,
	R = { { t = 0.3, p = { 13.5, 6, 6.6 }, d = { 0.12, 0.04, 1 }, n = { 1, -0.15, 0 }, s = "horns" }, { t = 1.6, p = { 13.8, 6, 6.8 }, d = { 0.12, 0.04, 1 }, n = { 1, -0.15, 0 }, s = "horns" } }, osc = { 0.35, 1.6, 2.7, p = { 0.4, 0, 1 }, d = { 0.16, 0, 0 } },
	body = function(t) return { nod = (4 + 8 * math.abs(sin(t * 2.7 * pi))) * Pulse(t, 0.35, 1.7, 0.2) } end })
Add("throat", "You're dead", { len = 1.9,
	R = { { t = 0.34, h = true, p = { 5.6, -2.6, -3 }, d = { 0.12, -1, 0 }, n = { 0.1, 0, -1 }, s = "flat", e = { 15, 4, 6 } }, { t = 0.5, h = true, p = { 5.4, -2.8, -3 }, d = { 0.12, -1, 0 }, n = { 0.1, 0, -1 }, s = "flat", e = { 15, 4, 6 } }, { t = 0.86, h = true, p = { 5.8, 6.4, -2.8 }, d = { 0.5, -0.85, 0 }, n = { 0.1, 0, -1 }, s = "flat", e = { 17, 4, 3 } }, { t = 1.2, p = { 14, 8, 3 }, d = { 0.95, -0.1, -0.1 }, n = { 0.05, 0, -1 }, s = "flat" } },
	body = function(t, s) return { tilt = -7 * s * Pulse(t, 0.5, 1.6, 0.25), nod = -5 * Pulse(t, 0.3, 1.6, 0.3) } end })
Add("shrug", "No idea", { len = 1.9,
	R = { { t = 0.34, p = { 9, 9, -4.5 }, d = { 0.62, 0.7, 0.2 }, n = { -0.1, -0.15, 1 }, s = "loose", e = { 5, 13, -2 } }, { t = 0.5, p = { 9, 10.5, -3 }, d = { 0.55, 0.8, 0.12 }, n = { -0.1, -0.1, 1 }, s = "open", e = { 5, 13, -2 } }, { t = 1.3, p = { 9, 10.3, -3.3 }, d = { 0.55, 0.8, 0.12 }, n = { -0.1, -0.1, 1 }, s = "open", e = { 5, 13, -2 } } }, L = true,
	body = function(t) local w = Pulse(t, 0.28, 1.55, 0.2) return { shrug = 15 * w, tilt = 7 * w, nod = 3 * w } end, snd = { { 0.32, FOLEY, 50, 100 } } })
Add("lovely", "Heart", { len = 2.6,
	R = { { t = 0.45, tip = true, p = { 13.6, 0.5, 6 }, d = { 0.1, -0.72, 0.6 }, n = { 0.25, -0.65, -0.75 }, s = "heart", e = { 12, 9, 5 } }, { t = 0.75, tip = true, p = { 15.6, 0.5, 6.2 }, d = { 0.1, -0.72, 0.6 }, n = { 0.25, -0.65, -0.75 }, s = "heart", e = { 12, 9, 5 } }, { t = 2.1, tip = true, p = { 15, 0.5, 6.1 }, d = { 0.1, -0.72, 0.6 }, n = { 0.25, -0.65, -0.75 }, s = "heart", e = { 12, 9, 5 } } }, L = true,
	body = function(t) return { tilt = 6 * Pulse(t, 0.3, 2.3, 0.4) } end })

---------------------------------------------------------------------------
-- both hands
---------------------------------------------------------------------------
local clap, snaps = {}, {}
do
	local wide = { p = { 13.4, 3.6, -1 }, d = { 0.72, -0.05, 0.62 }, n = { 0.05, -1, 0 }, s = "flat" }
	local shut = { p = { 13, 0.35, -1.2 }, d = { 0.72, -0.12, 0.62 }, n = { 0.05, -1, 0 }, s = "flat" }
	clap = Again(0.28, 7, 0.27, wide, shut)
	for i = 1, 7 do snaps[i] = { 0.28 + (i - 0.5) * 0.27, { "fractured/gesture/clap1.wav", "fractured/gesture/clap2.wav", "fractured/gesture/clap3.wav" }, 70, 100 } end
end
Add("clap", "Clap", { len = 2.6, R = clap, L = true, snd = snaps })
Add("pray", "Please!", { len = 8, hold = true,
	R = { { t = 0.42, p = { 10.5, 0.45, 0.5 }, d = { 0.2, -0.03, 1 }, n = { 0, -1, 0 }, s = "flat", e = { 11, 8, 4 } } }, L = true, osc = { 0.5, 99, 0.9, p = { 0.5, 0, 0.25 }, d = { 0.06, 0, 0 } },
	body = function(t) local w = Pulse(t, 0.2, 99, 0.6) return { nod = 9 * w, bow = 8 * w } end })
Add("crossed", "Cross your arms", { len = 9999, hold = true,
	R = { { t = 0.5, p = { 8.6, -5.6, -5.4 }, d = { -0.32, -1, 0.12 }, n = { -1, 0.3, 0 }, s = "loose", e = { 9, 13, 5 } } },
	L = { { t = 0.62, p = { 9.8, -4.6, -7.6 }, d = { -0.45, -0.95, 0.02 }, n = { -0.9, 0.35, 0 }, s = "loose", e = { 9, 13, 6 } } },
	body = function(t) return { bow = -3 * Pulse(t, 0.3, 1e5, 0.6) } end, snd = { { 0.4, FOLEY, 46, 95 } } })
Add("hips", "Hands on hips", { len = 9999, hold = true,
	R = { { t = 0.5, p = { 2.4, 7.4, -17 }, d = { 0.75, -0.5, -0.45 }, n = { -0.45, -0.9, 0 }, s = "grip", e = { 15, 12, -7 } } }, L = true,
	body = function(t) return { bow = -3 * Pulse(t, 0.3, 1e5, 0.6) } end, snd = { { 0.45, FOLEY, 46, 95 } } })
Add("rubhands", "Rub your hands", { len = 3.2,
	R = { { t = 0.4, p = { 12.4, 0.45, -3.4 }, d = { 0.9, -0.22, 0.35 }, n = { 0.2, -1, 0 }, s = "flat" } }, L = true, osc = { 0.4, 2.8, 2.3, p = { 1.5, 0, 0.5 }, apart = true },
	body = function(t) local w = Pulse(t, 0.3, 2.9, 0.5) return { bow = 6 * w, shrug = 4 * w } end,
	snd = { { 0.5, FOLEY, 48, 118 }, { 1.1, FOLEY, 48, 122 }, { 1.7, FOLEY, 48, 118 }, { 2.3, FOLEY, 48, 122 } } })
Add("knuckles", "Crack your knuckles", { len = 2.6,
	R = { { t = 0.42, p = { 12.4, 0.5, -3.5 }, d = { 0.35, -0.85, 0.35 }, n = { -0.9, -0.35, 0 }, s = "fist" }, { t = 0.8, p = { 12.2, -0.4, -3.2 }, d = { 0.3, -0.85, 0.42 }, n = { -0.9, -0.35, 0 }, s = "fist" }, { t = 1.1, p = { 12.4, 0.5, -3.5 }, d = { 0.35, -0.85, 0.35 }, n = { -0.9, -0.35, 0 }, s = "fist" }, { t = 1.5, p = { 12.2, -0.6, -3 }, d = { 0.24, -0.85, 0.5 }, n = { -0.9, -0.35, 0 }, s = "fist" } },
	L = { { t = 0.42, p = { 14.6, -1, -3.4 }, d = { 0.1, -0.9, 0.42 }, n = { -1, -0.2, 0 }, s = "wrap" }, { t = 0.8, p = { 13.6, -0.6, -3.1 }, d = { 0.1, -0.9, 0.42 }, n = { -1, -0.2, 0 }, s = "wrap" }, { t = 1.1, p = { 14.6, -1, -3.4 }, d = { 0.1, -0.9, 0.42 }, n = { -1, -0.2, 0 }, s = "wrap" }, { t = 1.5, p = { 13.4, -0.6, -2.9 }, d = { 0.1, -0.9, 0.42 }, n = { -1, -0.2, 0 }, s = "wrap" } },
	body = function(t, s) return { tilt = 11 * Pulse(t, 1.35, 1.9, 0.2) - 7 * Pulse(t, 0.6, 1.05, 0.2) } end,
	snd = { { 0.76, "fractured/gesture/crack1.wav", 62, 100 }, { 1.47, "fractured/gesture/crack2.wav", 62, 98 } } })
Add("ears", "Cover your ears", { len = 9999, hold = true,
	R = { { t = 0.4, h = true, p = { 1, 4.3, 2.6 }, d = { -0.45, -0.1, 0.9 }, n = { 0, -1, 0 }, s = "flat", e = { 14, 4, 6 } } }, L = true, osc = { 0.4, 9999, 0.6, p = { 0, 0.12, 0 } },
	body = function(t) local w = Pulse(t, 0.15, 1e5, 0.35) return { nod = 10 * w, bow = 7 * w, shrug = 8 * w } end })
Add("eyes", "Cover your eyes", { len = 9999, hold = true,
	R = { { t = 0.4, h = true, p = { 6.4, 1.9, 3.8 }, d = { -0.1, -0.35, 0.95 }, n = { -1, -0.12, 0 }, s = "face", e = { 9, 12, 7 } } }, L = true,
	body = function(t) local w = Pulse(t, 0.15, 1e5, 0.4) return { nod = 10 * w, bow = 5 * w, shrug = 5 * w } end })

-- (not in the menu: something is in the eyes, sh_eyes_hurt.lua. The heels of the hands are pressed in and rub)
Add("hurteyes", "Eyes", { len = 9999, hold = true, forced = true,
	R = { { t = 0.16, h = true, p = { 6.2, 1.7, 3.5 }, d = { -0.15, -0.42, 0.9 }, n = { -1, -0.1, 0 }, s = "face", e = { 8, 11, 7 } } }, L = true, osc = { 0.2, 9999, 2.3, p = { 0.1, 0.42, 0.3 }, d = { 0, 0.1, 0 }, turn = true },
	body = function(t) local w = Pulse(t, 0.02, 1e5, 0.2) return { nod = (17 + 5 * sin(t * 2.3)) * w, bow = (12 + 3 * sin(t * 1.4)) * w, shrug = 9 * w, tilt = 5 * sin(t * 1.9) * w, turn = 8 * sin(t * 1.3) * w } end })

---------------------------------------------------------------------------
-- counting
---------------------------------------------------------------------------
for i, title in ipairs({ "One", "Two", "Three", "Four", "Five" }) do
	Add(tostring(i), title, { len = 1.9, R = { { t = 0.26, p = { 13, 5.5, 5 }, d = { 0.18, 0.04, 1 }, n = { 1, -0.12, 0 }, s = "n" .. i }, { t = 0.4, p = { 14.4, 5.3, 5.8 }, d = { 0.1, 0.04, 1 }, n = { 1, -0.12, 0 }, s = "n" .. i }, { t = 1.5, p = { 14, 5.3, 5.6 }, d = { 0.12, 0.04, 1 }, n = { 1, -0.12, 0 }, s = "n" .. i } } })
end

G.LIST, G.ORDER = LIST, ORDER
G.MENU = {
	{ "Signals", { "stop", "here", "you", "shush", "watching", "listen", "timeout", "no", "watch", "big" } },
	{ "Talking", { "ok", "peace", "callme", "gun", "money", "snap", "quotes", "crazy", "shake", "highfive" } },
	{ "Feelings", { "facepalm", "think", "scratch", "wipe", "heart", "yes", "rock", "throat", "shrug", "lovely" } },
	{ "Both hands", { "clap", "pray", "crossed", "hips", "rubhands", "knuckles", "ears", "eyes" } },
	{ "Counting", { "1", "2", "3", "4", "5" } },
}

local EMPTY = { weapon_hands_sh = true, weapon_hg_coolhands = true }
local function Bare(wep) return IsValid(wep) and EMPTY[wep:GetClass()] and not (wep.GetFists and wep:GetFists()) end

-- which hand may do it: "R", "L", "B" or nothing (and why not)
function G.Hand(ply, o)
	if not IsValid(ply) or not ply:Alive() or ply:InVehicle() then return end
	local org = ply.organism
	if IsValid(ply.FakeRagdoll) or org and org.otrub or ply:GetNetVar("handcuffed", false) or ply:GetNWBool("ZC_NeckActive", false) then return end
	local class = ply.GetPlayerClass and ply:GetPlayerClass()
	if class and class.CanUseGestures ~= nil and not class.CanUseGestures then return end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) then return end
	local free = Bare(wep) and not IsValid(ply:GetNetVar("carryent"))
	local r, l = free and hg.CanUseRightHand(ply), hg.CanUseLeftHand(ply) and not IsValid(ply:GetNetVar("carryent2"))
	if o.both then
		if r and l then return "B" end
		if o.forced and (r or l) then return r and "R" or "L" end
		return nil, free and "I need both my arms for that." or "I need both hands free for that."
	end
	return r and "R" or l and "L" or nil, "I can't move my hand."
end

-- something else is done with them
local KEYS = { IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_USE }
function G.Broken(ply, s)
	local o = s.o
	if ply:GetActiveWeapon() ~= s.wep then return true end
	if o.forced then return false end
	for _, key in ipairs(KEYS) do
		if ply:KeyDown(key) and CurTime() - s.at > 0.35 then return true end
	end
	return o.hold and ply:KeyDown(IN_SPEED) and ply:GetVelocity():Length2D() > 150 or false
end

if SERVER then
	util.AddNetworkString("hg_gesture")
	local on = G.on or {} -- [ply] = { o, at, wep, side }
	G.on = on

	local function Send(ply, id, side)
		net.Start("hg_gesture")
		net.WriteEntity(ply)
		net.WriteUInt(id, 7)
		net.WriteUInt(side == "B" and 2 or side == "L" and 1 or 0, 2)
		net.Broadcast()
	end
	function G.Stop(ply)
		if not on[ply] then return end
		on[ply] = nil
		if IsValid(ply) then Send(ply, 0) end
	end
	function G.Start(ply, name)
		local o = LIST[name]
		if not o then return false end
		local side, why = G.Hand(ply, o)
		if not side then
			if why and ply.Notify then ply:Notify(why, 3, "gesture", 0) end
			return false
		end
		on[ply] = { o = o, at = CurTime(), wep = ply:GetActiveWeapon(), side = side }
		Send(ply, o.id, side)
		return true
	end

	concommand.Add("hg_gesture", function(ply, _, args)
		if not IsValid(ply) then return end
		local name = string.lower(args[1] or "")
		if name == "" then
			ply:PrintMessage(HUD_PRINTCONSOLE, "hg_gesture " .. table.concat(ORDER, " | "))
			return
		end
		if (ply.hgGestureNext or 0) > CurTime() then return end
		if LIST[name] and LIST[name].forced or on[ply] and on[ply].o.forced then return end
		ply.hgGestureNext = CurTime() + 0.35
		local s = on[ply]
		if s and s.o.name == name then G.Stop(ply) return end
		if name == "stopit" then G.Stop(ply) return end
		G.Start(ply, name)
	end, nil, "Do something with your hands")

	timer.Create("hg_gesture", 0.1, 0, function()
		if next(on) == nil then return end
		local now = CurTime()
		for ply, s in pairs(on) do
			if not IsValid(ply) then
				on[ply] = nil
			elseif now - s.at >= s.o.len then
				on[ply] = nil -- everybody knows how long it takes
			elseif G.Broken(ply, s) or not G.Hand(ply, s.o) then
				G.Stop(ply)
			end
		end
	end)
	hook.Add("PlayerDisconnected", "hg_gesture", function(ply) on[ply] = nil end)
	return
end

---------------------------------------------------------------------------
-- shapes of a hand. Per finger (first to little): how far each joint is bent, and how far
-- it is spread. Then the thumb: over (across the closed fingers), at {along the fingers,
-- out of the palm, to the thumb's side}, or on = the finger it touches
---------------------------------------------------------------------------
local ST, IN, HALF = { -4, -5, -3 }, { -74, -94, -58 }, { -30, -48, -30 }
local SHAPES = {
	open = { ST, ST, ST, ST, spread = { 9, 3, -3, -9 }, at = { 3.6, 0.6, 3.6 } },
	flat = { { -6, -8, -5 }, { -6, -8, -5 }, { -6, -8, -5 }, { -6, -8, -5 }, spread = { 1, 0, 0, -1 }, at = { 4.2, 0.6, 1.9 } },
	loose = { { -14, -20, -14 }, { -18, -26, -18 }, { -22, -30, -20 }, { -24, -32, -22 }, spread = { 3, 1, -1, -4 }, at = { 3.8, 1.4, 2.2 } },
	shake = { { -6, -10, -8 }, { -9, -12, -9 }, { -12, -15, -10 }, { -15, -18, -12 }, spread = { 3, 1, 0, -2 }, at = { 3.2, 0.8, 3.4 } },
	cup = { { -16, -22, -14 }, { -18, -24, -15 }, { -20, -26, -16 }, { -22, -28, -18 }, at = { 3.8, 1.4, 1.8 } },
	claw = { { -26, -38, -26 }, { -26, -38, -26 }, { -28, -40, -28 }, { -30, -42, -28 }, spread = { 7, 2, -3, -8 }, at = { 3.6, 2, 3 } },
	face = { { -10, -16, -14 }, { -9, -15, -14 }, { -11, -17, -15 }, { -14, -20, -16 }, spread = { 6, 2, -2, -7 }, at = { 3, 1.4, 3.4 } },
	fist = { IN, IN, IN, IN, over = 1 },
	wrap = { { -40, -52, -30 }, { -42, -54, -32 }, { -44, -56, -34 }, { -46, -58, -34 }, at = { 3.4, 2.6, 1.6 } },
	grip = { { -24, -30, -18 }, { -26, -32, -20 }, { -28, -34, -22 }, { -30, -36, -24 }, spread = { 4, 1, -2, -5 }, at = { 1.8, 0.4, 3.9 } },
	point = { ST, IN, IN, IN, over = 1 },
	hook = { { -62, -70, -40 }, IN, IN, IN, over = 1 },
	fork = { ST, ST, IN, IN, spread = { 9, -8, 0, 0 }, over = 1 },
	peace = { ST, ST, IN, IN, spread = { 12, -11, 0, 0 }, over = 1 },
	quote = { { -48, -62, -40 }, { -48, -62, -40 }, IN, IN, spread = { 9, -8, 0, 0 }, over = 1 },
	okay = { { -46, -50, -30 }, { -14, -12, -8 }, { -8, -9, -6 }, { -3, -6, -4 }, spread = { 0, 2, -4, -10 }, on = 1 },
	phone = { IN, IN, IN, ST, spread = { 0, 0, 0, -10 }, at = { 3.2, 0.2, 4.4 } },
	pistol = { ST, { -10, -12, -8 }, IN, IN, spread = { 1, -2, 0, 0 }, at = { 2.8, 0, 4 } },
	bang = { ST, { -10, -12, -8 }, IN, IN, spread = { 1, -2, 0, 0 }, at = { 4.4, 0.4, 2 } },
	rub = { { -36, -42, -26 }, { -42, -46, -28 }, { -62, -72, -44 }, { -66, -78, -48 }, on = 1.5 },
	snap = { { -22, -26, -16 }, { -48, -46, -26 }, { -74, -84, -50 }, IN, on = 2 },
	snapped = { { -18, -22, -14 }, { -86, -96, -50 }, { -78, -90, -54 }, IN, at = { 4.6, 1.4, 1.6 } },
	chin = { { -20, -34, -26 }, { -62, -80, -50 }, { -68, -86, -54 }, { -72, -90, -56 }, spread = { 4, 0, 0, 0 }, at = { 3.6, 1.2, 3 } },
	horns = { ST, IN, IN, ST, spread = { 5, 0, 0, -8 }, over = 1 },
	heart = { { -34, -48, -34 }, { -36, -50, -34 }, { -40, -54, -36 }, { -42, -56, -36 }, at = { 2.2, 4, 1.4 } },
	n1 = { ST, IN, IN, IN, over = 1 },
	n2 = { ST, ST, IN, IN, spread = { 9, -8, 0, 0 }, over = 1 },
	n3 = { ST, ST, ST, { -70, -88, -54 }, spread = { 11, 0, -11, 0 }, over = 1 },
	n4 = { ST, ST, ST, ST, spread = { 9, 3, -3, -10 }, at = { 3.6, 2.2, 0.4 } },
	n5 = { ST, ST, ST, ST, spread = { 13, 4, -4, -13 }, at = { 3, 0.2, 4.4 } },
}
-- to plain numbers, so that one can turn into the other: 12 joints, 4 spreads, thumb over,
-- thumb at (3) and how much of that, thumb on a finger and which
local N = 23
local FLAT = {}
for name, s in pairs(SHAPES) do
	local v = {}
	for f = 1, 4 do for j = 1, 3 do v[(f - 1) * 3 + j] = s[f][j] end end
	for f = 1, 4 do v[12 + f] = s.spread and s.spread[f] or 0 end
	v[17] = s.over or 0
	for i = 1, 3 do v[17 + i] = s.at and s.at[i] or 3.6 end
	v[21], v[22], v[23] = s.at and 1 or 0, s.on and 1 or 0, s.on or 1
	FLAT[name] = v
end

---------------------------------------------------------------------------
-- doing it
---------------------------------------------------------------------------
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local FAR = 2200 * 2200
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

net.Receive("hg_gesture", function()
	local ply, id, side = net.ReadEntity(), net.ReadUInt(7), net.ReadUInt(2)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local s = ply.hgGesture
	if id == 0 then
		if s and not s.off then s.off = CurTime() end
		return
	end
	local o = LIST[ORDER[id] or ""]
	if not o then return end
	ply.hgGesture = { o = o, at = CurTime(), wep = ply:GetActiveWeapon(), side = side == 2 and "B" or side == 1 and "L" or "R", n = 1, seed = math.Rand(0, 9) }
end)

-- how much of it there is, and for how long it has been going on
local function Now(ply)
	local s = ply.hgGesture
	if not s then return end
	local t = CurTime() - s.at
	local o = s.o
	if not s.off and (not ply:Alive() or IsValid(ply:GetNWEntity("FakeRagdoll")) or ply:GetActiveWeapon() ~= s.wep or ply == LocalPlayer() and G.Broken(ply, s)) then s.off = CurTime() end
	local w = Smooth(t / 0.24)
	if o.len < 9000 then w = w * Smooth((o.len - t) / 0.3) end
	if s.off then w = w * (1 - Smooth((CurTime() - s.off) / 0.24)) end
	if t > o.len or s.off and CurTime() - s.off > 0.25 then
		ply.hgGesture = nil
		return
	end
	return s, t, w
end
G.Now = Now

-- the shoulders and the head go with it. Called from hg.MoveBody (cl_move_pose.lua)
function hg.GestureBody(ent, ply)
	if ent ~= ply or not ply.hgGesture then return end
	local s, t, w = Now(ply)
	if not s or not s.o.body or w < 0.01 then return end
	local T = hg.PoseTools
	if not T or EyePos():DistToSqr(ply:GetPos()) > FAR then return end
	local b = s.o.body(t, s.side == "L" and -1 or 1)
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	if b.bow and not own then
		local at = T.PosOf(ent, B .. "Spine1")
		if at then T.TurnBone(ent, B .. "Spine1", at, r, -b.bow * w, 0, vector_origin) end
	end
	if b.shrug then
		for _, side in ipairs({ "R", "L" }) do
			local at = T.PosOf(ent, B .. side .. "_Clavicle")
			if at then T.TurnBone(ent, B .. side .. "_Clavicle", at, f, 0, 0, vector_origin, false, f, (side == "R" and 1 or -1) * b.shrug * w) end
		end
	end
	if not own and (b.nod or b.tilt or b.turn) then
		local at = T.PosOf(ent, B .. "Neck1")
		if at then T.TurnBone(ent, B .. "Neck1", at, r, -((b.nod or 0) - (b.bow or 0) * 0.6) * w * 0.5, (b.turn or 0) * w * 0.5, vector_origin, false, f, -(b.tilt or 0) * w * 0.5) end
		at = T.PosOf(ent, B .. "Head1")
		if at then T.TurnBone(ent, B .. "Head1", at, r, -(b.nod or 0) * w * 0.5, (b.turn or 0) * w * 0.5, vector_origin, false, f, -(b.tilt or 0) * w * 0.5) end
	end
end

local function Mix(a, b, k) return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k end

-- a key in the world: palm, fingers, normal
local function Lay(key, side, F)
	local s = side == "R" and 1 or -1
	local f, r, u, at = F.f, F.r, F.u, F.at
	if key.h then f, r, u, at = F.hf, F.hr, F.hu, F.head end
	local d = f * key.d[1] + r * (key.d[2] * s) + u * key.d[3]
	local n = f * key.n[1] + r * (key.n[2] * s) + u * key.n[3]
	d:Normalize()
	n = n - d * n:Dot(d)
	n:Normalize()
	local p = at + f * key.p[1] + r * (key.p[2] * s) + u * key.p[3]
	-- (the finger is about this long from the middle of the palm on)
	if key.tip then p = p - d * 4.6 end
	return p, d, n
end

-- what the fingers are given, one table per hand and player
local function HandTable(ply, side)
	local all = ply.hgGestureHand
	if not all then all = { L = { each = { {}, {}, {}, {} }, spread = {}, local_ = Vector() }, R = { each = { {}, {}, {}, {} }, spread = {}, local_ = Vector() } } ply.hgGestureHand = all end
	return all[side]
end

local function Do(ply, wpn, side, keys, o, t, w, F, fr, H)
	-- between which two
	local a, b, k = keys[1], keys[1], 0
	for i = 1, #keys do
		if t >= keys[i].t then a, b = keys[i], keys[i + 1] or keys[i] end
	end
	if b ~= a then k = Smooth((t - a.t) / (b.t - a.t)) end
	local p, d, n = Lay(a, side, F)
	if k > 0 then
		local p2, d2, n2 = Lay(b, side, F)
		p, d, n = LerpVector(k, p, p2), LerpVector(k, d, d2), LerpVector(k, n, n2)
	end
	local s = side == "R" and 1 or -1
	local head = a.h
	local f, r, u = head and F.hf or F.f, head and F.hr or F.r, head and F.hu or F.u
	-- nobody holds a hand quite still
	local seed = (ply.hgGesture and ply.hgGesture.seed or 0) + s
	p = p + r * (0.14 * sin(t * 1.9 + seed)) + u * (0.16 * sin(t * 1.45 + seed * 2))
	local osc = o.osc
	if osc and t > osc[1] and t < osc[2] then
		local e = Smooth((t - osc[1]) / 0.2) * Smooth((osc[2] - t) / 0.2)
		local x = (t - osc[1]) * osc[3] * pi * 2
		local a1, a2 = sin(x) * e, (osc.turn and cos(x) or sin(x)) * e
		if osc.apart and side == "L" then a1, a2 = -a1, -a2 end
		if osc.p then p = p + f * (osc.p[1] * a1) + r * (osc.p[2] * a1 * s) + u * (osc.p[3] * a2) end
		if osc.d then d = d + f * (osc.d[1] * a1) + r * (osc.d[2] * a1 * s) + u * (osc.d[3] * a1) end
	end
	local ang = H.PalmAngle(d, n)
	local pos = H.Reach(fr, side, H.WristFor(p, ang), 21.8)
	local ea, eb = a.e, b.e
	local pole
	if ea and eb then
		local x, y, z = Mix(ea, eb, k)
		pole = fr[side] + fr.right * (s * x) - fr.up * y + fr.fwd * z
	else
		pole = H.ElbowFor(fr, side, pos, ang)
		local e = ea or eb
		if e then
			local own = fr[side] + fr.right * (s * e[1]) - fr.up * e[2] + fr.fwd * e[3]
			pole = LerpVector(ea and 1 - k or k, pole, own)
		end
	end
	ang = H.Bend((pos - H.Elbow(ply, fr[side], pole, pos)):GetNormalized(), ang)
	if side == "R" then ply.lerp_rh = 1 else ply.lerp_lh = 1 end
	H.Pole(ply, side, pole, w)
	H.Place(ply, wpn, side, pos, ang, w)

	-- the fingers are a little ahead of the arm
	local fk = b ~= a and Smooth(clamp((t - a.t) / (b.t - a.t) * 1.35, 0, 1)) or 0
	local x, y = FLAT[a.s], FLAT[b.s]
	local tab = HandTable(ply, side)
	for i = 1, 4 do
		for j = 1, 3 do
			local id = (i - 1) * 3 + j
			tab.each[i][j] = x[id] + (y[id] - x[id]) * fk
		end
		tab.spread[i] = x[12 + i] + (y[12 + i] - x[12 + i]) * fk
	end
	tab.tuck = x[17] + (y[17] - x[17]) * fk
	tab.local_:SetUnpacked(x[18] + (y[18] - x[18]) * fk, x[19] + (y[19] - x[19]) * fk, x[20] + (y[20] - x[20]) * fk)
	tab.localw = x[21] + (y[21] - x[21]) * fk
	tab.pinchw = x[22] + (y[22] - x[22]) * fk
	tab.pinch = y[22] > 0 and y[23] or x[23]
	if o.rub then tab.pinch = 1.5 + 0.55 * sin(t * 13) end
	tab[1], tab[2], tab[3], tab.w = 0, 0, 0, w
	H.Fingers(ply, side, tab)
end

-- called from hg.MainTPIKFunction (cl_tpik.lua)
function hg.GestureHands(ply, ent, wpn)
	if ent ~= ply or not IsValid(wpn) then return end
	local s, t, w = Now(ply)
	if not s then return end
	local H = hg.FracHands
	local far = EyePos():DistToSqr(ply:GetPos()) > FAR
	local o = s.o
	-- heard once, by everybody near it
	while o.snd and o.snd[s.n] and t >= o.snd[s.n][1] do
		local q = o.snd[s.n]
		s.n = s.n + 1
		if not s.off and not far and t - q[1] < 0.3 then
			local file = istable(q[2]) and q[2][math.random(#q[2])] or q[2]
			ply:EmitSound(file, q[3], q[4] + math.random(-4, 4))
		end
	end
	if far or w < 0.005 then return end
	local fr = H and H.Frame(ply)
	local hm = fr and H.BoneMat(ply, B .. "Head1")
	if not hm then return end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()

	-- up and down with the view, all of it for what points at something
	local look = clamp(ply:EyeAngles().p, -70, 70)
	local a = Angle(look * max(own and 0.85 or 0.4, o.aim or 0), own and ply:EyeAngles().y or fr.fwd:Angle().y, 0)
	local F = s.F
	if not F then F = {} s.F = F end
	F.f, F.r, F.u = a:Forward(), a:Right(), a:Up()
	F.at = fr.mid + (own and F.u * 2.6 or vector_origin)
	local ha = hm:GetAngles()
	F.head, F.hf, F.hr, F.hu = hm:GetTranslation(), ha:Right(), ha:Up(), ha:Forward()

	local left = o.L == true and o.R or o.L
	if s.side == "B" then
		if o.R then Do(ply, wpn, "R", o.R, o, t, w, F, fr, H) end
		if left then Do(ply, wpn, "L", left, o, t, w, F, fr, H) end
	else
		Do(ply, wpn, s.side, o.R or left, o, t, w, F, fr, H)
	end
end

-- gesture_test <name> [L]   only on your own screen, whatever you hold
concommand.Add("gesture_test", function(_, _, args)
	local o = LIST[args[1] or ""]
	local ply = LocalPlayer()
	if not o then print("gesture_test " .. table.concat(ORDER, " | ")) return end
	ply.hgGesture = { o = o, at = CurTime(), wep = ply:GetActiveWeapon(), side = o.both and "B" or args[2] == "L" and "L" or "R", n = 1, seed = 1 }
end)