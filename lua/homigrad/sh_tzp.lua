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

	-- Real voice chat goes up with it. The game itself cannot pitch a voice, the server module
	-- does (lua/bin, gmsv_eightbit, SetPitch). A mask or the furry voice stays on top of it
	local function VoiceChat(ply, pitch)
		if eightbit and eightbit.SetPitch then eightbit.SetPitch(ply:UserID(), pitch) end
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
		local s = on[ply]
		on[ply] = nil
		if not IsValid(ply) then return end
		if s and s.voice then VoiceChat(ply, 1) end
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
				local p = Z.VoicePitch(ply)
				p = p and math.Round(p, 2)
				if p ~= s.voice then s.voice = p VoiceChat(ply, p or 1) end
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
	hook.Add("PlayerDisconnected", "hg_tzp", function(ply) VoiceChat(ply, 1) on[ply] = nil end)
	return
end

---------------------------------------------------------------------------
-- what it looks like from inside. All of it grows with the dose
---------------------------------------------------------------------------
local cvMusic = CreateClientConVar("hg_tzp_music", "0.16", true, false, "How loud the music of a TZP high is, 0 is off", 0, 1)
local cvSway = CreateClientConVar("hg_tzp_sway", "1", true, false, "How much the view sways and twists on TZP", 0, 1)
Z.Self = 0 -- 0..1, how high the one at this screen is (cl_tzp_faces.lua)
local function Copy(name, add)
	return CreateMaterial("hg_tzp_" .. name, "UnlitGeneric", {
		["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1,
		["$additive"] = add and 1 or 0, ["$translucent"] = add and 0 or 1, ["$ignorez"] = 1,
	})
end
local GHOST, SPLIT = Copy("ghost"), Copy("split", true)
local FRONT = CreateMaterial("hg_tzp_front", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$ignorez"] = 1 })

-- the picture on a net whose knots go round: twisted about the middle, and running in slow
-- waves. The rim of it stays where it is, so nothing from outside of the screen is ever needed
local GX, GY = 24, 14
local px, py, pu, pv, knot = {}, {}, {}, {}, Vector()
local function Twist(w, h, much, t)
	local n = 0
	local turn = much * (0.62 * sin(t * 0.41) + 0.24 * sin(t * 1.07 + 1))
	for j = 0, GY do
		local v = j / GY
		for i = 0, GX do
			local u = i / GX
			local dx, dy = (u - 0.5) * w / h, v - 0.5
			local rim = (1 - (2 * u - 1) ^ 2) * (1 - (2 * v - 1) ^ 2) -- 1 in the middle, 0 at the edge
			local a = turn * rim * (0.45 + 0.55 * math.sqrt(dx * dx + dy * dy) * 2)
			local c, s = math.cos(a), sin(a)
			local x, y = (dx * c - dy * s) * h / w + 0.5, dx * s + dy * c + 0.5
			x = x + much * rim * (0.016 * sin(v * 7 + t * 1.3) + 0.007 * sin(v * 17 - t * 1.9 + u * 4))
			y = y + much * rim * (0.018 * sin(u * 6 + t * 1.1) + 0.007 * sin(u * 15 + t * 1.6))
			n = n + 1
			px[n], py[n] = u * w, v * h
			pu[n], pv[n] = clamp(x, 0, 1), clamp(y, 0, 1)
		end
	end
	render.SetMaterial(FRONT)
	mesh.Begin(MATERIAL_QUADS, GX * GY)
	local row = GX + 1
	for j = 0, GY - 1 do
		for i = 1, GX do
			local a = j * row + i
			for q = 1, 4 do
				local id = q == 1 and a or q == 2 and a + 1 or q == 3 and a + 1 + row or a + row
				knot:SetUnpacked(px[id], py[id], 0)
				mesh.Position(knot)
				mesh.TexCoord(0, pu[id], pv[id])
				mesh.Color(255, 255, 255, 255)
				mesh.AdvanceVertex()
			end
		end
	end
	mesh.End()
end
-- (particle_glow_04 is a whole sheet of pictures: drawn like this every speck was a square full of dots)
local GLOW = Material("fractured/od/soft_add")
local FOG = {}
for i = 1, 6 do FOG[i] = Material("particle/smokesprites_000" .. i) end

local k, over, down = 0, 0, 0
local puff, rush, fog = 0, 0, 0 -- breathing it in right now, what it does when it is let go of, gas before the eyes
local music
local song, asked -- fractured/tzp/peak.mp3
local function StopSong()
	if IsValid(song) then song:Stop() end
	song, Z.Song = nil, nil
end
-- (always so much bigger than the screen that its edge never comes into the picture)
local function Layer(mat, x, y, zoom, r, g, b, a)
	local w, h = ScrW(), ScrH()
	zoom = max(zoom, 2 * math.abs(x), 2 * math.abs(y)) + 0.003
	surface.SetMaterial(mat)
	surface.SetDrawColor(r, g, b, a)
	surface.DrawTexturedRect(x * w - w * zoom / 2, y * h - h * zoom / 2, w * (1 + zoom), h * (1 + zoom))
end

local MOD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }

-- lilac, rose, gold and back: what the light turns to
local TINT = { Vector(0.62, 0.42, 1), Vector(1, 0.42, 0.72), Vector(1, 0.78, 0.4) }
local function Tint(t)
	t = t % 3
	local i = math.floor(t)
	local f = t - i
	return LerpVector(f * f * (3 - 2 * f), TINT[i + 1], TINT[(i + 1) % 3 + 1])
end

-- specks of light that drift through the eyes, brightest near the edge of what is seen
local MOTES = {}
for i = 1, 30 do MOTES[i] = { a = math.Rand(0, 360), r = math.Rand(0.45, 1.15), s = math.Rand(5, 19), v = math.Rand(-13, 13), p = math.Rand(0, 7), c = math.Rand(0, 3) } end

hook.Add("RenderScreenspaceEffects", "hg_tzp", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local alive = ply:Alive()
	local dose = alive and ply:GetNWFloat("TZP", 0) or 0
	local ft, now = min(FrameTime(), 0.1), CurTime()
	k = k + (clamp(dose / 9, 0, 1) - k) * (1 - math.exp(-ft * 2.2))
	over = over + (clamp((dose - Z.OVER + 1.5) / 3, 0, 1) - over) * (1 - math.exp(-ft * 1.6))
	down = down + ((alive and ply:GetNWFloat("TZPDown", 0) or 0) - down) * (1 - math.exp(-ft * 1.2))

	-- at the can: every breath of it, and what it does once the can comes down
	local wep = alive and ply:GetActiveWeapon()
	local at = IsValid(wep) and wep:GetClass() == "weapon_tzp" and wep.GetHuffAt and wep
	local forced = alive and ply:GetNWFloat("hgTFAt", 0) or 0 -- (somebody holds it over their mouth: sh_tzp_force.lua)
	local gone = forced > 0 and now - forced - (Z.Force and Z.Force.GAS or 0.75) or at and at:GetHuffAt() > 0 and now - at:GetGasAt() or -1
	local breath = gone > 0 and 0.35 + 0.65 * sin(clamp(gone % 1.75 / 1.75, 0, 1) * math.pi) or 0
	puff = puff + (breath - puff) * (1 - math.exp(-ft * 7))
	fog = math.Approach(fog, gone > 0 and 1 or 0, ft * (gone > 0 and 0.9 or 0.45))
	if gone > 0 then Z.took = now rush = max(rush, clamp(gone / 3, 0, 1) * 0.25) Z.long = gone
	elseif Z.took and now - Z.took > 0.25 then rush = clamp(0.3 + (Z.long or 0) / 4, 0, 1) Z.took = nil end
	if gone <= 0 and not Z.took then rush = max(rush - ft / 3.2, 0) end

	local any = max(k, down * 0.6)
	Z.Self = k

	-- the song: quiet, there as long as they are up, and gone with the high
	local loud = cvMusic:GetFloat() * clamp((k - 0.04) * 2.6, 0, 1)
	if loud > 0.002 then
		if not song and (asked or 0) < now then
			asked = now + 5
			sound.PlayFile("sound/fractured/tzp/peak.mp3", "noplay noblock", function(ch)
				if not IsValid(ch) then return end
				if IsValid(song) or Z.Self < 0.04 then ch:Stop() return end
				song, Z.Song = ch, ch
				ch:EnableLooping(true)
				ch:SetVolume(0)
				ch:Play()
			end)
		elseif IsValid(song) then
			song:SetVolume(system.HasFocus() and loud or 0)
			-- (it goes sour with too much of it)
			song:SetPlaybackRate(clamp(1 + 0.012 * sin(now * 0.8) - (0.16 + 0.07 * sin(now * 2.3)) * over, 0.6, 1.1))
		elseif song then song = nil end
	elseif song then StopSong() end

	if max(any, puff, rush, fog) < 0.005 then
		if music then music:Stop() music = nil end
		return
	end

	if not music and any > 0.02 and system.HasFocus() then music = CreateSound(ply, "fractured/tzp/high.wav") if music then music:PlayEx(0.01, 100) end end
	if music then
		-- (low, under the song)
		music:ChangeVolume(clamp(any * 0.22 + over * 0.4 + rush * 0.15, 0.01, 1), 0)
		music:ChangePitch(clamp(92 + 14 * sin(now * 0.7) + 40 * over + 16 * rush - 24 * down, 40, 200), 0)
	end

	local t = now
	local breathe = 0.5 + 0.5 * sin(t * (2.1 + 2.4 * over))
	local high = max(k, rush * 0.8)
	local w, h = ScrW(), ScrH()

	local c = Tint(t * 0.16)
	local much = 0.055 * high + 0.05 * over + 0.03 * puff
	MOD["$pp_colour_addr"], MOD["$pp_colour_addg"], MOD["$pp_colour_addb"] = c.x * much - 0.035 * high, c.y * much - 0.035 * high, c.z * much - 0.035 * high
	MOD["$pp_colour_mulr"], MOD["$pp_colour_mulb"] = 0.1 * high, 0.2 * high
	MOD["$pp_colour_colour"] = 1 + 0.45 * k + 0.35 * rush - 0.55 * down * (1 - k) - 0.5 * over
	MOD["$pp_colour_contrast"] = 1 + 0.08 * k + 0.12 * rush + 0.16 * over * breathe
	MOD["$pp_colour_brightness"] = -0.015 * k - 0.05 * down * (1 - k) - 0.03 * over
	DrawColorModify(MOD)
	-- whatever is bright runs over
	local glow = 0.75 * high + 0.5 * over
	if glow > 0.06 then DrawBloom(0.78 - 0.06 * rush, glow * 0.6 * (0.8 + 0.2 * breathe), 11, 11, 1, 1.2, 0.8 + 0.4 * c.x, 0.8 + 0.4 * c.y, 0.8 + 0.4 * c.z) end

	render.UpdateScreenEffectTexture()
	cam.Start2D()
	-- all of it turns about the middle, one way and then the other
	local much2 = (0.75 * high + 0.55 * over + 0.12 * puff + 0.12 * down) * cvSway:GetFloat()
	if much2 > 0.01 then
		Twist(w, h, much2, t)
		render.UpdateScreenEffectTexture()
	end
	-- the colours come apart, red one way and blue the other
	local s = (0.003 + 0.011 * high * (0.6 + 0.4 * breathe) + 0.014 * over + 0.008 * puff) * min(max(any, puff, rush) * 3, 1)
	local ax, ay = math.cos(t * 0.9) * s, sin(t * 1.3) * s * 0.6
	Layer(SPLIT, ax, ay, 0, 255, 20, 90, 40 * high + 40 * over + 16 * puff)
	Layer(SPLIT, -ax, -ay, 0, 30, 90, 255, 40 * high + 40 * over + 16 * puff)
	-- and it breathes: a second one swells out of the first
	local a = (62 * k + 50 * over + 34 * down + 44 * rush) * (0.55 + 0.45 * sin(t * 1.7))
	Layer(GHOST, sin(t * 0.8) * 0.012 * any, math.cos(t * 0.63) * 0.01 * any, 0.02 + 0.06 * max(any, rush) * breathe, 255, 255, 255, a)
	if over > 0.02 then
		Layer(GHOST, sin(t * 3.1) * 0.02 * over, sin(t * 2.3) * 0.016 * over, 0.12 * over * breathe, 255, 210, 255, 80 * over)
	end

	-- the gas that goes past the mouth: up from below, and drawn back down with the breath
	if fog > 0.01 then
		for i = 1, 16 do
			local life = (t * (0.22 + (i % 5) * 0.035) + i * 0.377) % 1
			local side = ((i * 0.618) % 1 - 0.5) * 1.5
			local up = life * (0.42 - 0.24 * puff)
			local x = w * (0.5 + side * (0.35 + 0.65 * life) * (1 - 0.3 * puff)) + sin(t * 0.7 + i) * w * 0.02
			local size = h * (0.28 + 0.5 * life)
			surface.SetMaterial(FOG[i % 6 + 1])
			surface.SetDrawColor(222, 208, 244, 40 * fog * sin(life * math.pi))
			surface.DrawTexturedRectRotated(x, h * (1.1 - up), size * 1.3, size, i * 57 + t * (i % 2 == 0 and 9 or -9))
		end
	end

	-- specks
	local lit = max(high - 0.12, 0) * (1 - 0.5 * down)
	if lit > 0.01 then
		surface.SetMaterial(GLOW)
		for i = 1, #MOTES do
			local m = MOTES[i]
			local g = math.rad(m.a + t * m.v)
			local r = m.r * (0.86 + 0.14 * sin(t * 0.6 + m.p)) - 0.12 * rush
			local tw = 0.5 + 0.5 * sin(t * 2.3 + m.p * 3)
			local col = Tint(m.c + t * 0.2)
			local z = 1.6 * m.s * h / 1080 * (1 + 1.4 * tw * lit)
			surface.SetDrawColor(120 + 135 * col.x, 120 + 135 * col.y, 120 + 135 * col.z, 235 * lit * tw * clamp(r * 1.5 - 0.45, 0, 1))
			surface.DrawTexturedRectRotated(w * (0.5 + 0.5 * math.cos(g) * r), h * (0.5 + 0.5 * sin(g) * r), z, z, 0)
		end
	end
	-- closing in: a soft ring, lilac while it is good and black once it is not
	if hg.PainVignette then
		if high + puff > 0.02 then hg.PainVignette(60 * high + 34 * puff, 40 + 60 * c.x, 14 + 24 * c.y, 60 + 60 * c.z, 0.24 + 0.08 * breathe) end
		local v = 170 * over * (0.7 + 0.3 * breathe) + 90 * down
		if v > 2 then hg.PainVignette(min(v, 235), 12, 4, 18, 0.34 + 0.16 * over * breathe + 0.06 * down) end
	end
	cam.End2D()
	if over > 0.05 then DrawSharpen(1.2 * over, 1.4 * over) end
end)

-- the head goes back with every breath of it. While it lasts the whole world sways, twists and
-- turns under them, and it drops when it is over
local viewed, viewedAt
local function View(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles then return end
	-- (knocked down, both hooks run on the same picture: once is enough)
	if viewed == view and viewedAt == FrameNumber() then return end
	viewed, viewedAt = view, FrameNumber()
	local h = max(k, rush * 0.6)
	if h < 0.01 and puff < 0.01 and down < 0.05 then return end
	local t, m = CurTime(), cvSway:GetFloat()
	view.angles = view.angles + Angle(
		-2.6 * puff + (2.4 * sin(t * 0.83) + 1.3 * sin(t * 1.9 + 2)) * h * m + 1.2 * down * sin(t * 0.5),
		(4.2 * sin(t * 0.57) + 1.9 * sin(t * 1.37 + 1)) * h * m,
		((9 * sin(t * 0.47) + 4 * sin(t * 1.13 + 1)) * h + 8 * over * sin(t * 1.9)) * m + 1.6 * down * sin(t * 0.4))
	if view.fov then view.fov = view.fov + 7 * rush * (1 - puff) - 4 * puff + (6 * sin(t * 0.71) + 2 * sin(t * 1.7)) * k * m end
end
hook.Add("PostHGCalcView", "hg_tzp", View)
hook.Add("PostPostHGCalcView", "hg_tzp", View)
hook.Add("ShutDown", "hg_tzp", StopSong)

-- the aim swims with it
hook.Add("CreateMove", "hg_tzp", function(cmd)
	if k < 0.2 and over < 0.05 and down < 0.3 then return end
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() or vgui.CursorVisible() then return end
	local t, a = CurTime(), (max(k - 0.2, 0) * 0.08 + 0.13 * over + 0.03 * down) * FrameTime() * 66
	if a <= 0 then return end
	local ang = cmd:GetViewAngles()
	ang.p = clamp(ang.p + sin(t * 1.3) * a, -89, 89)
	ang.y = ang.y + math.cos(t * 0.9) * a * 1.3
	cmd:SetViewAngles(ang)
end)