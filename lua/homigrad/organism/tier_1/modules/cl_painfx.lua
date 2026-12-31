--[[ New pain / injury screen effects (client)
	  * veins            - dark veins creep in from the edges as it gets worse, blood runs through them with each beat
	  * waves            - bad pain comes in waves: the picture is pulled towards the middle and lets go again
	  * aches            - a broken or cut up limb throbs on its own side of the screen
	  * hit flash        - red flash + radial kick when you take a hit (melee, punches, any sudden pain spike)
	  * pain vignette    - dark red edges that pulse with your heartbeat as pain builds up
	  * double vision    - chromatic split / ghosting from concussion, disorientation and fresh head hits
	  * tunnel vision    - edges close in from blood loss / low oxygen
	  * head trauma      - your vision goes dark after a blow to the head, with blackout waves when it's bad
	  * broken leg       - extra pain pulse every step on a broken leg (from the limp)
	Toggle with hg_painfx 0/1, strength with hg_painfx_scale.
]]

hg = hg or {}

local hg_painfx = CreateClientConVar("hg_painfx", "1", true, false, "Enable the extra pain / injury screen effects", 0, 1)
local hg_painfx_scale = CreateClientConVar("hg_painfx_scale", "1", true, false, "Strength of the extra pain effects", 0, 2)

-- rounded edges: rings of triangles from an ellipse out past the corners, clear
-- inside and solid outside. Four gradient strips made a box with bright corners.
local vigMat = CreateMaterial("frac_pain_vignette", "UnlitGeneric", {
	["$basetexture"] = "vgui/white",
	["$translucent"] = "1",
	["$vertexcolor"] = "1",
	["$vertexalpha"] = "1",
	["$ignorez"] = "1",
	["$nocull"] = "1",
})
local VIG_SEGS, VIG_RINGS, VIG_OUT = 40, 5, 1.5
local vigCos, vigSin = {}, {}
for i = 0, VIG_SEGS do
	vigCos[i], vigSin[i] = math.cos(i / VIG_SEGS * math.pi * 2), math.sin(i / VIG_SEGS * math.pi * 2)
end

-- the corners of all the pieces, kept: it is drawn several times a frame while you are hurt
local vigKept, vigMade, vigW, vigH = {}, 0, 0, 0
local function VigCorners(from, hw, hh)
	if hw ~= vigW or hh ~= vigH or vigMade > 150 then vigKept, vigMade, vigW, vigH = {}, 0, hw, hh end
	local key = math.Round(from * 100)
	local rings = vigKept[key]
	if rings then return rings end
	rings, vigMade = {}, vigMade + 1
	for ring = 0, VIG_RINGS do
		local rad, row = Lerp(ring / VIG_RINGS, key / 100, VIG_OUT), {}
		for i = 0, VIG_SEGS do row[i] = Vector(hw + vigCos[i] * hw * rad, hh + vigSin[i] * hh * rad, 0) end
		rings[ring] = row
	end
	vigKept[key] = rings
	return rings
end

local function VigDraw(rings, r, g, b, alpha)
	local Position, Color, Next = mesh.Position, mesh.Color, mesh.AdvanceVertex
	for ring = 0, VIG_RINGS - 1 do
		local a0 = math.floor(alpha * math.min(ring / VIG_RINGS * 1.9, 1) ^ 1.5)
		local a1 = math.floor(alpha * math.min((ring + 1) / VIG_RINGS * 1.9, 1) ^ 1.5)
		local inner, outer = rings[ring], rings[ring + 1]
		for i = 0, VIG_SEGS - 1 do
			Position(inner[i]) Color(r, g, b, a0) Next()
			Position(outer[i]) Color(r, g, b, a1) Next()
			Position(outer[i + 1]) Color(r, g, b, a1) Next()
			Position(inner[i + 1]) Color(r, g, b, a0) Next()
		end
	end
end

-- size: how far in from the edge it reaches, as a share of the screen
function hg.PainVignette(alpha, r, g, b, size)
	alpha = math.Clamp(alpha, 0, 255)
	if alpha < 1 or size <= 0 then return end
	local hw, hh = ScrW() / 2, ScrH() / 2
	local from = math.max(1.08 - size * 1.9, 0.05)

	render.SetMaterial(vigMat)
	local rings = VigCorners(from, hw, hh)
	mesh.Begin(MATERIAL_QUADS, VIG_SEGS * VIG_RINGS)
	local ok, err = pcall(VigDraw, rings, r, g, b, alpha)
	mesh.End()
	if not ok then ErrorNoHaltWithStack(err) end
end

local gradLeft = hg.GradMat("gui/gradient")
local gradDown = hg.GradMat("gui/gradient_down")
local gradUp = hg.GradMat("gui/gradient_up")

local screenMat = CreateMaterial("zc_painfx_screen", "UnlitGeneric", {
	["$basetexture"] = "_rt_FullFrameFB",
	["$translucent"] = "1",
	["$vertexcolor"] = "1",
	["$vertexalpha"] = "1",
	["$ignorez"] = "1",
})

local flash = 0
local flashRed = true
local flashKick = 0
local lastPain = 0
local vignette = 0
local double = 0
local tunnel = 0
local dark = 0
local snap = 0
local beatAt = 0

-- a bullet: the world jerks dark and sharp for a blink, unlike the dull smear of a fist
function hg.ZC_HitSnap(k)
	snap = math.min(math.max(snap, k), 1)
end

function hg.ZC_HitFlash(amount, attacker, head)
	if attacker then return end -- the attacker gets hit-stop instead, see below
	flash = math.min(math.max(flash, amount), 1.5)
	flashRed = true
	flashKick = math.max(flashKick, math.min(amount, 1))
	if head then double = math.max(double, amount * 0.8) end
end

-- where the last blows came from: a dark red smear on that side of the screen,
-- and the head is knocked the way the blow went
local hitsFrom = {}
function hg.ZC_HitFrom(dir, intensity)
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local eye = Angle(0, ply:EyeAngles().y, 0)
	local side, front = dir:Dot(eye:Right()), dir:Dot(eye:Forward()) -- the way it pushes
	hitsFrom[#hitsFrom + 1] = { at = RealTime(), side = side, front = front, k = intensity }
	if #hitsFrom > 4 then table.remove(hitsFrom, 1) end
	if ViewPunch then
		ViewPunch(Angle(front * intensity * 5, -side * intensity * 4, side * intensity * 7))
	end
end

net.Receive("zc_meleehit", function()
	local intensity = net.ReadFloat()
	local isVictim = net.ReadBool()
	local dir = net.ReadNormal()

	if isVictim then
		hg.ZC_HitFlash(math.Clamp(intensity, 0.15, 1.2), false, false)
		hg.ZC_HitFrom(dir, math.Clamp(intensity, 0.2, 1.5))
	else
		hg.ZC_AttackerHit(intensity)
	end
end)

--\\ attacker feedback: hit-stop
-- when your hit connects, your aim briefly "bites" into the target (mouse input is damped for a moment,
-- longer for heavier blows) and the view dips once, small and always the same direction. No screen warp.
local hg_meleehitstop = CreateClientConVar("hg_meleehitstop", "1", true, false, "Hit-stop feel when your melee hit connects", 0, 1)

local hitstopEnd, hitstopLen, hitstopStrength = 0, 0.1, 0

function hg.ZC_AttackerHit(intensity)
	if not hg_meleehitstop:GetBool() then return end
	intensity = math.Clamp(intensity, 0.1, 1.5)

	hitstopLen = 0.05 + intensity * 0.06          -- 0.06s for a knife .. 0.14s for a sledgehammer
	hitstopEnd = CurTime() + hitstopLen
	hitstopStrength = math.Clamp(0.55 + intensity * 0.3, 0.6, 0.95)

	if ViewPunch then
		ViewPunch(Angle(0.4 + intensity * 0.9, 0, 0))
	end
end

-- goes through Z-City's own sensitivity hook so it doesn't fight its camera code
hook.Add("hg_AdjustMouseSensitivity", "zc_meleehitstop", function()
	local left = hitstopEnd - CurTime()
	if left <= 0 then return end

	-- strongest right at impact, eases back to normal
	local damp = hitstopStrength * math.ease.InQuad(math.Clamp(left / hitstopLen, 0, 1))
	return math.max(1 - damp, 0.05)
end)

local DrawVignette = hg.PainVignette

--\\ veins
-- Grown once per resolution from the edges of the screen towards the middle, then only
-- drawn: each piece knows how far along it lies (d), so the whole thing can creep in and
-- the beat can travel through it.
local veins, veinsFor
local function GrowVeins()
	local w, h = ScrW(), ScrH()
	veins, veinsFor = {}, w .. "x" .. h
	local seed = 7
	local function R() seed = (seed * 16807) % 2147483647 return seed / 2147483647 end
	local unit = h / 1080

	local function Grow(x, y, ang, d, step, thick, left, depth)
		local bend = 0
		for i = 1, left do
			bend = bend * 0.45 + (R() - 0.5) * 0.95
			-- drawn towards the middle, but never straight
			local want = math.atan2(h / 2 - y, w / 2 - x)
			local off = math.atan2(math.sin(want - ang), math.cos(want - ang))
			ang = ang + bend + off * (depth == 0 and 0.1 or 0.03)
			local len = step * (0.65 + R() * 0.7)
			local nx, ny = x + math.cos(ang) * len, y + math.sin(ang) * len
			local t = thick * (1 - (i - 1) / left) ^ 0.8 + 0.5 * unit
			veins[#veins + 1] = { (x + nx) / 2, (y + ny) / 2, len + t * 0.5, t, -math.deg(math.atan2(ny - y, nx - x)), d }
			d = d + 0.05 + 0.012 * depth
			x, y = nx, ny
			if depth < 3 and i < left and R() < (depth == 0 and 0.4 or 0.2) then
				local side = R() < 0.5 and -1 or 1
				Grow(x, y, ang + side * (0.45 + R() * 0.6), d + 0.03, step * 0.8, t * 0.6, math.max(3, math.floor((left - i) * 0.75) + 1), depth + 1)
			end
		end
	end

	local n = 34
	for i = 1, n do
		-- round the border, a few always close together
		local at = ((i + (R() - 0.5) * 2.6) / n % 1) * 2 * (w + h)
		local x, y
		if at < w then x, y = at, -8
		elseif at < w + h then x, y = w + 8, at - w
		elseif at < 2 * w + h then x, y = w - (at - w - h), h + 8
		else x, y = -8, h - (at - 2 * w - h) end
		Grow(x, y, math.atan2(h / 2 - y, w / 2 - x) + (R() - 0.5) * 1.7, R() * 0.2, 25 * unit, (2.5 + R() ^ 2 * 7) * unit, 7 + math.floor(R() * 8), 0)
	end
end

local lineMat = Material("vgui/white")
-- k = how far in they have come (0..1), run = where the beat is on its way through them
local function DrawVeins(k, run, alpha)
	if k <= 0.02 or alpha <= 0.02 then return end
	if veinsFor ~= ScrW() .. "x" .. ScrH() then GrowVeins() end
	local kit = hg.Kit
	surface.SetMaterial(kit and kit.Mats and kit.Mats.line or lineMat)
	local rot = surface.DrawTexturedRectRotated
	-- the soft dark round them first, then the vein itself
	for pass = 1, 2 do
		for i = 1, #veins do
			local v = veins[i]
			local a = (k * 1.05 - v[6]) * 5
			if a > 0 then
				if a > 1 then a = 1 end
				local b = v[6] - run
				b = b > -0.35 and b < 0.35 and 1 - math.abs(b) / 0.35 or 0
				if pass == 1 then
					surface.SetDrawColor(24, 0, 2, 62 * a * alpha)
					rot(v[1], v[2], v[3], v[4] * (7 + 3 * b), v[5])
				else
					surface.SetDrawColor(50 + 62 * b, 5 + 5 * b, 9 + 6 * b, (72 + 78 * b) * a * alpha)
					rot(v[1], v[2], v[3], v[4] * (1.8 + 0.9 * b), v[5])
				end
			end
		end
	end
end
--//

-- the picture pulled towards the middle, sharp there and smeared at the edges
local function DrawPull(k)
	if k <= 0.02 then return end
	render.UpdateScreenEffectTexture()
	screenMat:SetTexture("$basetexture", render.GetScreenEffectTexture())
	local w, h = ScrW(), ScrH()
	surface.SetMaterial(screenMat)
	for i = 1, 5 do
		local s = 1 + i * 0.013 * k
		surface.SetDrawColor(255, 255, 255, 150 / i * math.min(k * 1.5, 1))
		surface.DrawTexturedRect(-w * (s - 1) / 2, -h * (s - 1) / 2, w * s, h * s)
	end
end

local wave, waveAt, waveNext, creep = 0, -10, 0, 0
-- where a limb sits on the screen, as shares of it
local ACHES = { larm = { 0, 0.62 }, rarm = { 1, 0.62 }, lleg = { 0.22, 1 }, rleg = { 0.78, 1 } }
local aches = {}

function hg.PainWave(k) waveAt, wave = RealTime(), math.Clamp(k or 1, 0, 1.3) end


local function DrawGhost(amount, time)
	if amount <= 0.01 then return end
	render.UpdateScreenEffectTexture()
	screenMat:SetTexture("$basetexture", render.GetScreenEffectTexture())

	local w, h = ScrW(), ScrH()
	local off = amount * 14 * (0.6 + math.sin(time * 1.7) * 0.4)
	local offy = math.cos(time * 1.3) * amount * 5

	surface.SetMaterial(screenMat)
	-- red / cyan split
	surface.SetDrawColor(255, 40, 40, math.Clamp(amount * 70, 0, 110))
	surface.DrawTexturedRect(-off, -offy, w, h)
	surface.SetDrawColor(40, 200, 255, math.Clamp(amount * 60, 0, 100))
	surface.DrawTexturedRect(off, offy, w, h)
	-- slow ghost
	surface.SetDrawColor(255, 255, 255, math.Clamp(amount * 50, 0, 80))
	surface.DrawTexturedRect(math.sin(time * 0.7) * off * 2.2, math.cos(time * 0.9) * off, w, h)
end

local cm = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1,
	["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0,
}

hook.Add("RenderScreenspaceEffects", "zc_painfx", function()
	if not hg_painfx:GetBool() then return end

	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then
		flash, vignette, double, tunnel, dark, snap = 0, 0, 0, 0, 0, 0
		creep, waveAt, waveNext, aches = 0, -10, 0, {}
		return
	end

	local org = ply.organism
	if not org then return end
	if org.otrub then return end -- the unconscious blackout already covers everything

	local scale = hg_painfx_scale:GetFloat()
	local ft = FrameTime()
	local time = CurTime()

	local pain = org.pain or 0
	local blood = org.blood or 5000
	local o2 = (org.o2 and org.o2[1]) or 30
	local disorientation = org.disorientation or 0
	local pulse = math.max(org.pulse or 70, 30)
	local trauma = hg.ZC_HeadTrauma or 0

	-- sudden pain spikes = you just got hurt
	if pain - lastPain > 2.5 then
		hg.ZC_HitFlash(math.Clamp((pain - lastPain) / 25, 0.2, 1.2))
	end
	lastPain = pain

	flash = math.max(flash - ft * 2.2, 0)
	flashKick = math.max(flashKick - ft * 4, 0)
	snap = math.max(snap - ft * 3.4, 0)

	-- heartbeat: two knocks and a pause, at the rate of the real pulse. Counted
	-- up frame by frame, so a change of pulse does not make it skip.
	beatAt = (beatAt + ft * pulse / 60) % 1
	local beat = math.exp(-((beatAt - 0.1) / 0.055) ^ 2) + 0.6 * math.exp(-((beatAt - 0.33) / 0.07) ^ 2)

	vignette = Lerp(ft * 3, vignette, math.Clamp((pain - 12) / 55, 0, 1))
	double = math.max(Lerp(ft * 1.5, double, math.Clamp(disorientation / 4, 0, 1) + trauma * 0.35), 0)
	tunnel = Lerp(ft * 2, tunnel, math.Clamp((4200 - blood) / 2000, 0, 1) + math.Clamp((18 - o2) / 15, 0, 1))
	dark = Lerp(ft * 2, dark, trauma)

	-- it comes in waves once it is bad, closer together the worse it is. Painkillers take
	-- the waves away before they take the rest
	local dull = math.Clamp(1 - (org.analgesia or 0) / 1.5, 0, 1)
	local rt = RealTime()
	if pain > 28 and dull > 0.3 then
		if waveNext == 0 then waveNext = rt + math.Rand(1.5, 4) end
		if rt > waveNext then
			local k = math.Clamp((pain - 20) / 60, 0.25, 1) * dull
			waveNext = rt + math.Rand(5.5, 9.5) - 3.5 * k
			hg.PainWave(k)
			if ViewPunch then ViewPunch(Angle(1.6 * k, math.Rand(-1, 1) * k, math.Rand(-1.4, 1.4) * k)) end
		end
	else
		waveNext = 0
	end
	local wt = rt - waveAt
	local surge = wt < 2.2 and wave * math.min(wt / 0.16, 1) * math.exp(-math.max(wt - 0.16, 0) * 2.1) or 0

	-- colour grading: darker, washed out, red tint when hurt
	local blackout = 0
	if dark > 0.55 then
		-- waves of darkness when the head trauma is bad
		blackout = (math.max(math.sin(time * 0.8) + math.sin(time * 1.9) * 0.5, 0) / 1.5) * (dark - 0.55) * 1.4
	end

	cm["$pp_colour_brightness"] = (-dark * 0.22 - blackout * 0.35 - vignette * (0.03 + beat * 0.03) - surge * 0.06 - snap * snap * 0.07) * scale
	cm["$pp_colour_contrast"] = 1 + (dark * 0.15 + vignette * 0.16 + surge * 0.12 + flash * flash * 0.18 + snap * 0.22) * scale
	cm["$pp_colour_colour"] = math.Clamp(1 - (dark * 0.55 + vignette * 0.5 + surge * 0.2 + tunnel * 0.3) * scale, 0, 1)
	cm["$pp_colour_addr"] = (flash * 0.05 + vignette * beat * 0.02) * scale
	cm["$pp_colour_mulr"] = flash * 0.22 * scale
	if dark > 0.01 or vignette > 0.01 or flash > 0.01 or tunnel > 0.01 or snap > 0.01 then
		DrawColorModify(cm)
	end

	-- blur on hits and concussions
	-- and with every heartbeat once it really hurts
	local blur = math.Clamp((flash * 0.4 + dark * 0.35 + blackout + vignette * vignette * beat * 0.28) * scale, 0, 1)
	if blur > 0.02 then
		DrawToyTown(2, ScrH() * 0.5 * blur)
	end

	-- the picture drags behind for a moment after a hard one
	local drag = math.max(snap * 0.8, flash - 0.35) * scale
	if drag > 0.05 then
		DrawMotionBlur(0.22, math.Clamp(drag * 0.85, 0, 0.85), 0.01)
	end

	if flashKick > 0.02 then
		DrawMaterialOverlay("effects/strider_pinch_dudv", flashKick * 0.08 * scale)
	end

	cam.Start2D()
		DrawPull(math.min(surge + flash * 0.5 + vignette * beat * 0.16, 1.4) * scale)
		DrawGhost((double + snap * 0.45 + surge * 0.3) * scale, time)
		if snap > 0.01 then
			DrawVignette(230 * snap * scale, 0, 0, 0, 0.2 + 0.24 * snap)
		end

		-- tunnel vision / head trauma closes the edges in, black
		local edge = math.Clamp((tunnel * 0.8 + dark * 0.9 + blackout) * scale, 0, 1.4)
		if edge > 0.01 then
			DrawVignette(math.Clamp(edge * 255, 0, 255), 0, 0, 0, 0.25 + edge * 0.35)
			DrawVignette(math.Clamp((edge - 0.5) * 255, 0, 255), 0, 0, 0, 0.45 + edge * 0.2)
		end

		-- pain: dark red pulsing edges
		local pv = math.Clamp(vignette * (0.65 + beat * 0.35) * scale, 0, 1)
		if pv > 0.01 then
			local worst = vignette * vignette * scale
			DrawVignette(vignette * 250 * scale, 16, 0, 2, 0.18 + vignette * 0.17 + surge * 0.11)
			DrawVignette(worst * 235, 8, 0, 1, 0.3 + worst * 0.14)
			DrawVignette(pv * (60 + 70 * beat), 88, 3, 5, 0.14 + pv * 0.12)
		end

		-- limbs that are broken or badly hurt throb where they are
		for limb, at in pairs(ACHES) do
			local bad = org[limb .. "amputated"] and 1 or math.Clamp(((tonumber(org[limb]) or 0) - 0.35) / 0.6, 0, 1)
			if org[limb .. "dislocation"] then bad = math.max(bad, 0.6) end
			aches[limb] = Lerp(ft * 2, aches[limb] or 0, bad * dull)
			local a = aches[limb] * (0.45 + 0.55 * beat) * scale
			if a > 0.02 and hg.Kit then
				local x, y, r = ScrW() * at[1], ScrH() * at[2], ScrH() * (0.34 + 0.05 * beat)
				hg.Kit.Glow(x, y, r, r, 0, 0, 0, 190 * a)
				hg.Kit.Glow(x, y, r * 0.8, r * 0.8, 128, 6, 8, 150 * a)
			end
		end

		-- the veins creep in slowly and draw back slower
		local reach = math.Clamp((pain - 22) / 58, 0, 1) ^ 0.8
		creep = Lerp(ft * (reach > creep and 1.1 or 0.5), creep, reach)
		DrawVeins(math.min(creep * 0.85 + surge * 0.16, 1), (beatAt - 0.06) * 1.7, math.min(creep * 3, 1) * (0.72 + 0.28 * beat + surge * 0.2) * math.min(scale, 1))

		-- hit flash: the edges, not a red sheet over everything
		if flash > 0.01 then
			local f = math.min(flash, 1)
			DrawVignette(math.Clamp(f * f * 190 * scale, 0, 230), 95, 0, 0, 0.16 + 0.14 * f)
		end

		-- the side it came from
		local w, h = ScrW(), ScrH()
		for i = #hitsFrom, 1, -1 do
			local e = hitsFrom[i]
			local t = (RealTime() - e.at) / (0.55 + 0.5 * e.k)
			if t >= 1 then
				table.remove(hitsFrom, i)
			else
				local a = (1 - t) ^ 2 * math.min(e.k, 1) * scale
				local size = (0.16 + 0.16 * e.k) * (1 + 0.25 * t)
				local function Side(amount, mat, x, y, sw, sh, u0, v0, u1, v1)
					if amount < 0.15 then return end
					surface.SetMaterial(mat)
					surface.SetDrawColor(115, 4, 4, math.Clamp(255 * a * amount, 0, 255))
					surface.DrawTexturedRectUV(x, y, sw, sh, u0, v0, u1, v1)
				end
				Side(e.side, gradLeft, 0, 0, w * size, h, 0, 0, 1, 1)             -- pushed right: from the left
				Side(-e.side, gradLeft, w - w * size, 0, w * size, h, 1, 0, 0, 1) -- from the right
				Side(-e.front, gradDown, 0, 0, w, h * size, 0, 0, 1, 1)           -- in the face
				Side(e.front, gradUp, 0, h - h * size, w, h * size, 0, 0, 1, 1)   -- from behind
			end
		end

		-- total blackout moments
		if blackout > 0.01 then
			surface.SetDrawColor(0, 0, 0, math.Clamp(blackout * 180 * scale, 0, 230))
			surface.DrawRect(0, 0, ScrW(), ScrH())
		end
	cam.End2D()
end)

-- painful step on a broken leg = small red pulse
hook.Add("ZC_LegStepPain", "zc_painfx", function(amount)
	hg.ZC_HitFlash(amount)
end)
