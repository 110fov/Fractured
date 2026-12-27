-- TZP inhalant: what the gas does (the can itself: weapons/weapon_tzp.lua).
--
-- dose is how many seconds of it are in somebody's lungs right now. It is breathed in one to
-- one and goes FADE times slower than it came. A little lifts them: lighter, faster, a high
-- voice. From OVER on it is an overdose. Afterwards the head pays for it (down).

hg = hg or {}
hg.TZP = hg.TZP or {}
local Z = hg.TZP
Z.CAN = 22      -- seconds in a can
Z.VOICE = 4     -- the voice is all the way up
Z.OVER = 12     -- too much
Z.DROP = 14.5   -- they go down
Z.FADE = 8      -- how many times slower it leaves them than it came

local clamp, min, max, sin = math.Clamp, math.min, math.max, math.sin

function Z.Dose(ply) return ply:GetNWFloat("TZP", 0) end
-- 0..1 of what lifts them, 0..1 of what comes after
function Z.High(ply) return clamp(ply:GetNWFloat("TZP", 0) / 8, 0, 1) end
function Z.Down(ply) return ply:GetNWFloat("TZPDown", 0) end

hook.Add("HG_MovementCalc_2", "hg_tzp", function(mul, ply)
	if not IsValid(ply) then return end
	local d = ply:GetNWFloat("TZP", 0)
	if d > 0.3 then mul[1] = mul[1] * (1 + 0.17 * clamp(d / 6, 0, 1)) end
	local down = ply:GetNWFloat("TZPDown", 0)
	if down > 0 and d < 1 then mul[1] = mul[1] * (1 - 0.1 * down) end
end)

if SERVER then
	local on = Z.on or {} -- [ply] = state
	Z.on = on

	function Z.VoicePitch(ply)
		local s = on[ply]
		if not s then return end
		local k = clamp((s.dose - 1) / (Z.VOICE - 1), 0, 1)
		if k > 0.05 then return 1 + 0.55 * k end
	end

	local OVERDOSE = { "Too much. Way too much.", "Everything is ringing.", "I can't stop shaking.", "My heart is going to burst." }
	local GOOD = { "Oh. Oh wow.", "I feel so light.", "My voice sounds so funny.", "Everything's floating." }
	local BAD = { "My head...", "Everything tastes like pennies.", "I feel awful." }
	local function Say(ply, list, col)
		if ply.Notify then ply:Notify(list[math.random(#list)], 3, "tzp", 0, nil, col) end
	end

	-- dt seconds of gas go in
	function Z.Inhale(ply, dt)
		local org = ply.organism
		if not org then return end
		local s = on[ply]
		if not s then
			s = { dose = 0, peak = 0, down = 0 }
			on[ply] = s
		end
		s.dose = min(s.dose + dt, 20)
		s.peak = max(s.peak, s.dose)
		s.last = CurTime()
		if s.dose > 3 and not s.told then s.told = true Say(ply, GOOD, Color(214, 190, 255)) end
		-- it is gas, not air
		if org.o2 and org.o2[1] then org.o2[1] = max(org.o2[1] - 1.5 * dt, 4) end
		if org.adrenalineAdd then org.adrenalineAdd = min(org.adrenalineAdd + 0.03 * dt, 4) end
	end

	local function Clear(ply)
		on[ply] = nil
		if not IsValid(ply) then return end
		ply:SetNWFloat("TZP", 0)
		ply:SetNWFloat("TZPDown", 0)
	end
	Z.Clear = Clear

	local STEP = 0.1
	timer.Create("hg_tzp", STEP, 0, function()
		if next(on) == nil then return end
		local now = CurTime()
		for ply, s in pairs(on) do
			local org = IsValid(ply) and ply:Alive() and ply.organism
			if not org then
				Clear(ply)
			else
				if now - (s.last or 0) > 0.8 then s.dose = max(s.dose - STEP / Z.FADE, 0) end
				local d = s.dose
				local high = clamp(d / 8, 0, 1)
				-- they hardly get tired
				local st = org.stamina
				if st and st[1] and d > 0.5 then st[1] = min(st[1] + STEP * 9 * high, st.max or st.range or 180) end

				if d >= Z.OVER then
					if not s.over then
						s.over = now
						Say(ply, OVERDOSE, Color(255, 90, 90))
						if hg.QueueVomit then hg.QueueVomit(ply, math.Rand(2, 5)) end
					end
					org.disorientation = max(org.disorientation or 0, 2.2)
					if org.brain then org.brain = min(org.brain + STEP * 0.0013 * (d - Z.OVER + 1), 0.3) end
					if (s.jerk or 0) < now then
						s.jerk = now + math.Rand(0.5, 1.4)
						ply:ViewPunch(Angle(math.Rand(-5, 5), math.Rand(-6, 6), math.Rand(-9, 9)))
					end
					-- the legs go first, then all of it
					if not s.fell and (d >= Z.DROP or now - s.over > 5) then
						s.fell = true
						if not IsValid(ply.FakeRagdoll) then hg.Fake(ply) end
						hg.StartSeizure(ply, 7 + (d - Z.OVER) * 1.6)
						if org.o2 and org.o2[1] then org.o2[1] = min(org.o2[1], 11) end
					end
				elseif d < Z.OVER - 4 then
					s.over, s.fell = nil, nil
				end

				-- and then it is paid for
				if d < 1 and s.peak > 1 then
					s.down = max(s.down, clamp(s.peak / 12, 0.1, 1))
					s.long = 20 + s.peak * 6
					s.peak = 0
					s.told = nil
					Say(ply, BAD, Color(190, 186, 170))
				end
				if d < 1 and s.down > 0 then
					s.down = max(s.down - STEP / (s.long or 20), 0)
					if s.down > 0.4 then org.disorientation = max(org.disorientation or 0, 0.7 * s.down) end
				end
				if s.sent ~= math.Round(d, 1) then s.sent = math.Round(d, 1) ply:SetNWFloat("TZP", s.sent) end
				if s.sentDown ~= math.Round(s.down, 2) then s.sentDown = math.Round(s.down, 2) ply:SetNWFloat("TZPDown", s.sentDown) end
				if d <= 0 and s.down <= 0 then Clear(ply) end
			end
		end
	end)
	hook.Add("PlayerSpawn", "hg_tzp", function(ply) if on[ply] then Clear(ply) end end)
	hook.Add("PlayerDeath", "hg_tzp", function(ply) if on[ply] then Clear(ply) end end)
	hook.Add("PlayerDisconnected", "hg_tzp", function(ply) on[ply] = nil end)
	return
end

---------------------------------------------------------------------------
-- what it looks like from inside. All of it grows with the dose
---------------------------------------------------------------------------
local tex = render.GetScreenEffectTexture and render.GetScreenEffectTexture()
local function Copy(name, add)
	return CreateMaterial("hg_tzp_" .. name, "UnlitGeneric", {
		["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1,
		["$additive"] = add and 1 or 0, ["$translucent"] = add and 0 or 1, ["$ignorez"] = 1,
	})
end
local GHOST, SPLIT = Copy("ghost"), Copy("split", true)
local VIG = Material("vgui/gradient-u")

local k, over, down = 0, 0, 0
local music
local function Layer(mat, x, y, zoom, r, g, b, a)
	local w, h = ScrW(), ScrH()
	surface.SetMaterial(mat)
	surface.SetDrawColor(r, g, b, a)
	surface.DrawTexturedRect(x * w - w * zoom / 2, y * h - h * zoom / 2, w * (1 + zoom), h * (1 + zoom))
end

local MOD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }

hook.Add("RenderScreenspaceEffects", "hg_tzp", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local alive = ply:Alive()
	local dose = alive and ply:GetNWFloat("TZP", 0) or 0
	local ft = min(FrameTime(), 0.1)
	k = k + (clamp(dose / 9, 0, 1) - k) * (1 - math.exp(-ft * 2.2))
	over = over + (clamp((dose - Z.OVER + 1.5) / 3, 0, 1) - over) * (1 - math.exp(-ft * 1.6))
	down = down + ((alive and ply:GetNWFloat("TZPDown", 0) or 0) - down) * (1 - math.exp(-ft * 1.2))
	local any = max(k, down * 0.6)
	if any < 0.005 then
		if music then music:Stop() music = nil end
		return
	end

	if not music and system.HasFocus() then music = CreateSound(ply, "fractured/tzp/high.wav") if music then music:PlayEx(0.01, 100) end end
	if music then
		music:ChangeVolume(clamp(any * 0.55 + over * 0.4, 0.01, 1), 0)
		music:ChangePitch(clamp(92 + 14 * sin(CurTime() * 0.7) + 40 * over - 24 * down, 40, 200), 0)
	end

	local t = CurTime()
	local breathe = 0.5 + 0.5 * sin(t * (2.1 + 2.4 * over))
	-- colours slide round, then burn out
	local hue = HSVToColor((t * 26) % 360, 1, 1)
	local c = 0.05 * k + 0.05 * over
	MOD["$pp_colour_addr"], MOD["$pp_colour_addg"], MOD["$pp_colour_addb"] = hue.r / 255 * c, hue.g / 255 * c * 0.7, hue.b / 255 * c
	MOD["$pp_colour_colour"] = 1 + 0.75 * k - 0.55 * down * (1 - k) - 0.5 * over
	MOD["$pp_colour_contrast"] = 1 + 0.1 * k + 0.16 * over * breathe
	MOD["$pp_colour_brightness"] = -0.02 * k - 0.05 * down * (1 - k) - 0.03 * over
	DrawColorModify(MOD)
	if any > 0.15 then DrawMotionBlur(Lerp(any, 0.6, 0.16), min(0.25 + 0.5 * any + 0.15 * over, 0.88), 0.01) end

	render.UpdateScreenEffectTexture()
	cam.Start2D()
	-- the picture comes apart into its colours
	local s = (0.0025 + 0.008 * k * (0.55 + 0.45 * breathe) + 0.012 * over) * min(any * 3, 1)
	local ax, ay = math.cos(t * 0.9) * s, sin(t * 1.3) * s * 0.8
	Layer(SPLIT, ax, ay, 0.004, 255, 0, 60, 46 * any + 40 * over)
	Layer(SPLIT, -ax, -ay, 0.004, 0, 120, 255, 46 * any + 40 * over)
	-- and breathes: a second one swells out of the first
	local a = (70 * k + 60 * over + 40 * down) * (0.55 + 0.45 * sin(t * 1.7))
	Layer(GHOST, sin(t * 0.8) * 0.012 * any, math.cos(t * 0.63) * 0.01 * any, 0.02 + 0.05 * any * breathe, 255, 255, 255, a)
	if over > 0.02 then
		Layer(GHOST, sin(t * 7.1) * 0.02 * over, sin(t * 5.3) * 0.016 * over, 0.12 * over * breathe, 255, 210, 255, 90 * over)
	end
	-- closing in
	-- (not from being high alone: bars at the top and bottom look like squinting)
	local v = 120 * over + 70 * down
	if v > 2 then
		local w, h = ScrW(), ScrH()
		surface.SetMaterial(VIG)
		surface.SetDrawColor(18 + 30 * breathe * k, 4, 26 + 24 * breathe * k, min(v * (0.75 + 0.25 * breathe), 235))
		surface.DrawTexturedRect(0, 0, w, h * (0.28 + 0.2 * over))
		surface.DrawTexturedRectRotated(w / 2, h - h * (0.14 + 0.1 * over), w, h * (0.28 + 0.2 * over), 180)
		surface.DrawTexturedRectRotated(w * 0.1, h / 2, h, w * 0.2, 90)
		surface.DrawTexturedRectRotated(w - w * 0.1, h / 2, h, w * 0.2, 270)
	end
	cam.End2D()
	if over > 0.05 then DrawSharpen(1.2 * over, 1.4 * over) end
end)

-- the aim swims with it
hook.Add("CreateMove", "hg_tzp", function(cmd)
	if k < 0.35 and over < 0.05 and down < 0.3 then return end
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() or vgui.CursorVisible() then return end
	local t, a = CurTime(), ((k - 0.35) * 0.05 + 0.13 * over + 0.03 * down) * FrameTime() * 66
	if a <= 0 then return end
	local ang = cmd:GetViewAngles()
	ang.p = clamp(ang.p + sin(t * 1.3) * a, -89, 89)
	ang.y = ang.y + math.cos(t * 0.9) * a * 1.3
	cmd:SetViewAngles(ang)
end)