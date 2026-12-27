-- Adrenaline, as you feel it yourself (what others see of it: sh_mood_show.lua).
--
--   the rush    a jolt when it hits: the picture leaps at you, the heart kicks, the ears ring out
--   while high  hard, vivid and sharp in the middle, gone at the edges, and all of it goes with
--               the heart. The hands will not keep still
--   afterwards  the bill: dull, heavy, the world leans from side to side for a while
--
-- hg_mood_show adrenaline [0-1]  (admins) to feel it. Follows hg_painfx and its scale.

local clamp, max, min, sin, exp = math.Clamp, math.max, math.min, math.sin, math.exp
local cm = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
local a, base, kick, low, peak = 0, 0, 0, 0, 0
local kickAt, scale = 0, 1
local frame

local ghost
local function Ghost(size, alpha)
	-- the picture once more, larger: only the edges of it are seen to move
	local w, h = ScrW(), ScrH()
	surface.SetMaterial(ghost)
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawTexturedRect(w / 2 - w * size / 2, h / 2 - h * size / 2, w * size, h * size)
end

local function Update()
	if frame == FrameNumber() then return end
	frame = FrameNumber()
	local ply = LocalPlayer()
	local org = IsValid(ply) and ply:Alive() and ply.organism
	local ft = min(FrameTime(), 0.1)
	if not org or org.otrub then a, base, kick, low, peak = 0, 0, 0, 0, 0 return end
	local v = clamp(tonumber(org.adrenaline) or 0, 0, 4)
	a = a + (clamp(v / 2, 0, 1.25) - a) * (1 - exp(-ft * 3))
	-- more than there was a moment ago, and quickly
	base = v < base and v or base + (v - base) * (1 - exp(-ft * 0.45))
	if v - base > 0.45 and CurTime() - kickAt > 9 then
		kickAt, base = CurTime(), v
		kick = clamp(0.55 + v * 0.25, 0.6, 1.1)
		ply:EmitSound("heartbeat/heartbeat_single.wav", 0, 78, 1, CHAN_STATIC)
		timer.Simple(0.34, function() if IsValid(ply) and ply:Alive() then ply:EmitSound("heartbeat/heartbeat_single.wav", 0, 92, 0.8, CHAN_STATIC) end end)
		if ViewPunch then ViewPunch(Angle(-2.6 * kick, math.Rand(-0.8, 0.8), math.Rand(-1.2, 1.2))) end
	end
	kick = max(kick - ft * 1.15, 0)
	-- what goes up
	peak = max(peak - ft * 0.012, v)
	if peak > 1.4 and v < 0.6 then low = clamp(peak / 3, 0.45, 1) peak = v end
	low = max(low - ft / 16, 0)
	if v > 1 then low = max(low - ft, 0) end
end
hg.AdrenalineFeel = function() return a, low, kick end

local function Beat(org)
	local t = org.lastpulse and CurTime() - org.lastpulse or 9
	if t < 0 then return 0 end
	-- two strokes, the second one weaker
	return exp(-t * 9) + 0.5 * exp(-max(t - 0.2, 0) * 11) * (t > 0.2 and 1 or 0)
end

hook.Add("RenderScreenspaceEffects", "hg_adrenaline", function()
	Update()
	if a < 0.015 and low < 0.01 and kick <= 0 then return end
	local cv = GetConVar("hg_painfx")
	if cv and not cv:GetBool() then return end
	local sc = GetConVar("hg_painfx_scale")
	scale = sc and sc:GetFloat() or 1
	local org = LocalPlayer().organism
	if not org then return end
	local now = CurTime()
	local beat = Beat(org) * min(a, 1)
	cm["$pp_colour_colour"] = max(1 + (0.2 * a + 0.35 * kick - 0.45 * low) * scale, 0.2)
	cm["$pp_colour_contrast"] = 1 + (0.07 * a + 0.05 * beat + 0.14 * kick - 0.08 * low) * scale
	cm["$pp_colour_brightness"] = (-0.012 * a + 0.05 * kick * kick - 0.022 * low) * scale
	cm["$pp_colour_addr"] = 0.008 * beat * scale
	cm["$pp_colour_addb"] = (0.008 * a + 0.008 * low) * scale
	DrawColorModify(cm)
	if a > 0.05 then DrawSharpen((0.34 * a + 0.5 * kick) * scale, 0.7) end
	cam.Start2D()
	local leap = kick * (1 - exp(-(now - kickAt) * 24))
	local move = (0.022 * beat + 0.13 * leap) * scale
	if move > 0.0025 then
		ghost = ghost or CreateMaterial("hg_adren_ghost", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$translucent"] = 1, ["$vertexalpha"] = 1, ["$vertexcolor"] = 1, ["$ignorez"] = 1 })
		render.UpdateScreenEffectTexture()
		for i = 1, 3 do Ghost(1 + move * i / 3, (96 - i * 20) * min(0.35 + leap + beat * 0.6, 1)) end
	end
	if hg.PainVignette then
		-- you only see what is in front of you
		-- (three of them over each other: no line where it begins)
		if a > 0.05 then
			local v, size = (66 * a + 30 * beat) * scale, 0.26 + 0.05 * beat + 0.05 * a
			for i = 0, 2 do hg.PainVignette(v, 0, 0, 0, size + i * 0.09) end
		end
		if low > 0.02 then hg.PainVignette((150 + 40 * sin(now * 1.1)) * low * scale, 4, 6, 12, 0.36) end
	end
	cam.End2D()
end)

hook.Add("PostHGCalcView", "hg_adrenaline", function(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles or a < 0.015 and low < 0.01 and kick <= 0 then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local now, org = CurTime(), ply.organism
	local beat = org and Beat(org) * min(a, 1) or 0
	local ang = view.angles
	-- fine and fast while it is up, slow and wide when it has gone
	ang.p = clamp(ang.p + 0.055 * a * (sin(now * 43) * 0.6 + sin(now * 61 + 1)) - 0.25 * beat + low * 1.1 * sin(now * 0.83), -89, 89)
	ang.y = ang.y + 0.045 * a * sin(now * 53 + 2) + low * 0.9 * sin(now * 0.61 + 1)
	ang.r = ang.r + 0.09 * a * sin(now * 47 + 4) + low * 2.4 * sin(now * 0.52)
	if view.fov then view.fov = view.fov * (1 + 0.012 * beat - 0.16 * kick * (1 - kick * 0.4) - 0.03 * low) end
end)