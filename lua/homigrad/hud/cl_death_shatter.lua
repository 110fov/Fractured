-- Death, seen through your own eyes.
--
--   impact    a hard flash, the image splits into colour and a hairline
--             fracture runs across your vision (the glass refracts the world)
--   fading    colour drains out, everything smears, ears ring, the heart
--             slows and the edges of sight start closing in
--   light     a bright light shoots out of the crack's impact point along
--             the fracture lines and floods the screen white
--   gone      the white fades to black. your character's name, how long they lasted
--   after     the view comes back through the dead eyes: grey, dim, the
--             crack still faintly there, until you spectate or respawn
--
-- You're always kept in first person while dead (hg.ForceFirstPersonDeath is
-- read by fake/cl_fake.lua, fake/sh_render.lua and new_appearance/cl_init.lua).
-- hg_death_shatter 0 turns the sequence off.
-- hg_death_style picks the look (Settings > Gameplay > Death screen):
--   0  cracked glass: crack, light, white, then straight to spectating (or a
--      respawn in the lobby, sv_death_shatter.lua). No text.
--   1  text: no glass; sight closes, fades to black, the name is crossed out.
--   2  death report: cl_death_report.lua takes over instead of this file.
--   3  off: the screen goes black, then fades to spectating (or the new life).

local cvar = CreateClientConVar("hg_death_shatter", "1", true, false, "Cinematic death sequence", 0, 1)
local styleCvar = CreateClientConVar("hg_death_style", "0", true, false, "Death screen: 0 = cracked glass, 1 = text, 2 = death report, 3 = off (only black)", 0, 3)

hg.ForceFirstPersonDeath = true
function hg.FirstPersonDead()
	local lp = LocalPlayer()
	return hg.ForceFirstPersonDeath and IsValid(lp) and not lp:Alive()
end

-- timeline (seconds after death)
local T_LIGHT = 1.5     -- light starts breaking through the crack
local T_FLOOD = 2.45    -- the light has filled the whole screen (white)
local T_DARK = 3.5      -- white has faded to black
local T_TEXT_IN = 4.0
local T_STRIKE = 5.0    -- the name gets crossed out
local STRIKE_DUR = 0.45
local T_SCRAWL = 5.6    -- the verdict gets scribbled under it
local SCRAWL_LETTER = 0.07 -- average seconds per letter (irregular)
local T_TEXT_OUT = 7.9
local T_BACK = 8.4      -- start coming back to the dead view
local T_BACK_END = 9.8

-- what gets scribbled under the crossed-out name (one picked per death)
local VERDICTS = { "DECEASED", "TERMINATED", "FRACTURED" }
local BEATS = { 0.25, 1.05 } -- the heart's last beats before the light
local T_SPREAD = BEATS[2]   -- the crack gives way further on the last beat

local K = hg.Kit
local function Ease(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end
local function Smooth(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	surface.CreateFont("FracDeath_Name", { font = K.HEAD, size = math.floor(84 * ScrH() / 1080), weight = 400, antialias = true, extended = true })
	surface.CreateFont("FracDeath_Sub", { font = face, size = math.floor(24 * ScrH() / 1080), weight = 400, antialias = true, extended = true })
	-- hand-scrawled look (Ink Free ships with Windows 10/11; falls back to the default font elsewhere)
	surface.CreateFont("FracDeath_Scrawl", { font = "Ink Free", size = math.floor(54 * ScrH() / 1080), weight = 700, antialias = true, extended = true })
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracDeath_Fonts", Fonts)

local screenMat
local function ScreenMat()
	if not screenMat then
		screenMat = CreateMaterial("FracDeathScreen2", "UnlitGeneric", {
			["$basetexture"] = "_rt_FullFrameFB",
			["$vertexcolor"] = 1,
			["$vertexalpha"] = 1,
			["$ignorez"] = 1,
		})
	end
	return screenMat
end

local S -- the running sequence

-- glass mode: once the white has filled the screen and held for a moment,
-- you leave the body for good (spectating, or respawning where the round
-- allows it) and the white fades off whatever you're looking at now
local T_HAND = T_FLOOD + 0.3
local HAND_FADE = 0.7

-- off: black at once, and it lifts off whatever comes after (the server respawns nobody
-- sooner than 2 seconds after the death, sv_death_shatter.lua)
local NONE_IN, NONE_HAND, NONE_FADE = 0.25, 2.3, 0.9
local function NoneAt() return S.handAt or NONE_HAND end

-- when the view comes back to the dead eyes (text mode only now; glass
-- mode hands over at T_HAND instead)
local function BackAt() return (S and S.glass) and T_HAND or T_BACK end
local function BackEnd() if S and S.none then return NoneAt() + NONE_FADE end return (S and S.glass) and (T_HAND + HAND_FADE) or (BackAt() + (T_BACK_END - T_BACK)) end

---------------------------------------------------------------------------
-- the fracture: hairline cracks out of one impact point; the cells between
-- them are drawn from the screen with a tiny offset so the glass refracts
---------------------------------------------------------------------------
local function BuildCrack()
	local w, h = ScrW(), ScrH()
	local cx = w * (0.5 + math.Rand(-0.16, 0.16))
	local cy = h * (0.5 + math.Rand(-0.12, 0.1))
	local diag = math.sqrt(w * w + h * h)

	local spokes = math.random(9, 12)
	local angs = {}
	local base = math.Rand(0, math.pi * 2)
	for i = 1, spokes do angs[i] = base + (i - 1) / spokes * math.pi * 2 + math.Rand(-0.22, 0.22) end
	local radii = { h * 0.02, h * 0.07, h * 0.16, h * 0.3, diag }

	local pts = {}
	for j, r in ipairs(radii) do
		pts[j] = {}
		for i = 1, spokes do
			local rr = j == #radii and r or r * math.Rand(0.75, 1.25)
			local a = angs[i] + (j > 1 and j < #radii and math.Rand(-0.06, 0.06) or 0)
			pts[j][i] = { x = cx + math.cos(a) * rr, y = cy + math.sin(a) * rr }
		end
	end

	local cells = {}
	local function Cell(poly, ring)
		local sx, sy = 0, 0
		for _, p in ipairs(poly) do sx, sy = sx + p.x, sy + p.y end
		sx, sy = sx / #poly, sy / #poly
		local dx, dy = sx - cx, sy - cy
		local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
		cells[#cells + 1] = {
			poly = poly, cx = sx, cy = sy,
			ox = dx / len * h * math.Rand(0.002, 0.009) * (1.3 - ring / #radii),
			oy = dy / len * h * math.Rand(0.002, 0.009) * (1.3 - ring / #radii),
			rot = math.Rand(-0.005, 0.005),
			shade = math.Rand(0.86, 1.06),
			ring = ring,
		}
	end
	for i = 1, spokes do
		local n = i % spokes + 1
		Cell({ { x = cx, y = cy }, pts[1][i], pts[1][n] }, 0)
	end
	for j = 1, #radii - 1 do
		for i = 1, spokes do
			local n = i % spokes + 1
			Cell({ pts[j][i], pts[j][n], pts[j + 1][n], pts[j + 1][i] }, j)
		end
	end

	-- crack lines: the spokes (long, jagged) and short arcs between them.
	-- Arcs past the first ring and the outer branches only appear on the last
	-- heartbeat (T_SPREAD), when the glass gives way a second time.
	local lines = {}
	for i = 1, spokes do
		local ln = { { x = cx, y = cy } }
		for j = 1, #radii - 1 do ln[#ln + 1] = pts[j][i] end
		-- the outer spoke runs out to a random length, not to the screen edge
		local last = pts[#radii - 1][i]
		local a = angs[i] + math.Rand(-0.1, 0.1)
		local extra = h * math.Rand(0.05, 0.35)
		ln[#ln + 1] = { x = last.x + math.cos(a) * extra, y = last.y + math.sin(a) * extra }
		lines[#lines + 1] = { pts = ln, spoke = true, delay = math.Rand(0, 0.05), firstStage = math.Rand(0.5, 0.75) }
	end
	for j = 1, #radii - 2 do
		for i = 1, spokes do
			if math.random() < (j == 1 and 0.95 or 0.55) then
				local n = i % spokes + 1
				-- the arc bows slightly instead of running dead straight
				local a, b = pts[j][i], pts[j][n]
				local mx, my = (a.x + b.x) / 2, (a.y + b.y) / 2
				local dx, dy = mx - cx, my - cy
				local dl = math.max(math.sqrt(dx * dx + dy * dy), 1)
				local bow = math.Rand(-0.04, 0.08) * dl
				local m = { x = mx + dx / dl * bow, y = my + dy / dl * bow }
				lines[#lines + 1] = { pts = { a, m, b }, delay = j >= 2 and (T_SPREAD + (j - 2) * 0.06 + math.Rand(0, 0.08)) or (0.04 + j * 0.03) }
			end
		end
	end
	-- fine branches forking off the spokes, the way real glass splinters
	for i = 1, spokes do
		local sp = lines[i].pts
		for _ = 1, math.random(1, 3) do
			local s = math.random(2, #sp - 1)
			local a, b = sp[s], sp[s + 1]
			local f = math.Rand(0.15, 0.85)
			local ox, oy = Lerp(f, a.x, b.x), Lerp(f, a.y, b.y)
			local base2 = math.atan2(b.y - a.y, b.x - a.x)
			local ang = base2 + (math.random(2) == 1 and 1 or -1) * math.Rand(0.35, 0.9)
			local len = h * math.Rand(0.025, 0.09) * (1 + s * 0.25)
			local kx, ky = ox + math.cos(ang) * len * 0.5, oy + math.sin(ang) * len * 0.5
			local ang2 = ang + math.Rand(-0.25, 0.25)
			lines[#lines + 1] = {
				pts = { { x = ox, y = oy }, { x = kx, y = ky }, { x = kx + math.cos(ang2) * len * 0.5, y = ky + math.sin(ang2) * len * 0.5 } },
				branch = true, delay = s >= 3 and (T_SPREAD + 0.05 + s * 0.04) or (0.06 + s * 0.035),
			}
		end
	end

	-- flakes: tiny chips of glass along the spokes that catch the light
	local flakes = {}
	for i = 1, spokes do
		local sp = lines[i].pts
		for _ = 1, math.random(2, 4) do
			local s = math.random(1, #sp - 1)
			local a, b = sp[s], sp[s + 1]
			local f = math.Rand(0.1, 0.9)
			local px, py = Lerp(f, a.x, b.x), Lerp(f, a.y, b.y)
			local dx, dy = b.x - a.x, b.y - a.y
			local dl = math.max(math.sqrt(dx * dx + dy * dy), 1)
			local nx, ny = -dy / dl, dx / dl
			local side = math.random(2) == 1 and 1 or -1
			local sz = h * math.Rand(0.004, 0.012)
			local d = math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
			flakes[#flakes + 1] = {
				{ x = px, y = py },
				{ x = px + dx / dl * sz, y = py + dy / dl * sz },
				{ x = px + dx / dl * sz * 0.4 + nx * side * sz * 0.7, y = py + dy / dl * sz * 0.4 + ny * side * sz * 0.7 },
				at = (d < h * 0.3) and (0.1 + d / h * 0.4) or (T_SPREAD + 0.15),
			}
		end
	end

	-- real glass doesn't crack in straight lines: break every segment into
	-- small kinks (done last, so the branches above use the clean spokes)
	local function Jag(p, amt)
		local out = { p[1] }
		for s = 1, #p - 1 do
			local a, b = p[s], p[s + 1]
			local dx, dy = b.x - a.x, b.y - a.y
			local len = math.sqrt(dx * dx + dy * dy)
			local n = math.Clamp(math.floor(len / (h * 0.03)), 1, 7)
			local l1 = math.max(len, 1)
			local nx, ny = -dy / l1, dx / l1
			for k = 1, n - 1 do
				local f = (k + math.Rand(-0.25, 0.25)) / n
				local j = math.Rand(-1, 1) * len * amt / n
				out[#out + 1] = { x = a.x + dx * f + nx * j, y = a.y + dy * f + ny * j }
			end
			out[#out + 1] = b
		end
		return out
	end
	for _, ln in ipairs(lines) do
		ln.pts = Jag(ln.pts, ln.spoke and 0.22 or (ln.branch and 0.3 or 0.25))
	end

	-- crushed glass right at the impact: a dense knot of tiny splinters
	local chips = {}
	for k = 1, 18 do
		local ang = math.Rand(0, math.pi * 2)
		local r1 = h * math.Rand(0, 0.006)
		local r2 = r1 + h * math.Rand(0.004, 0.018)
		chips[k] = { cx + math.cos(ang) * r1, cy + math.sin(ang) * r1, cx + math.cos(ang) * r2, cy + math.sin(ang) * r2 }
	end
	return { cx = cx, cy = cy, cells = cells, lines = lines, diag = diag, chips = chips, flakes = flakes }
end

local function Rot(x, y, cx, cy, c, s)
	local dx, dy = x - cx, y - cy
	return cx + dx * c - dy * s, cy + dx * s + dy * c
end

-- one crack segment: a soft dark groove, a thin bright edge where the broken
-- glass catches the light on one side, and a faint shadow on the other
local function CrackSeg(ax, ay, bx, by, wid, a)
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.5 or a <= 0 then return end
	local nx, ny = -dy / len, dx / len
	if wid > 1.3 then K.Line(ax, ay, bx, by, wid * 1.7, 14, 16, 20, 105 * a) end
	local o = math.max(wid * 0.5, 0.6)
	K.Line(ax - nx * o, ay - ny * o + 1, bx - nx * o, by - ny * o + 1, math.max(wid * 0.6, 1), 0, 0, 0, 120 * a)
	K.Line(ax + nx * o * 0.4, ay + ny * o * 0.4, bx + nx * o * 0.4, by + ny * o * 0.4, math.max(wid * 0.55, 1), 240, 244, 250, 235 * a)
end

---------------------------------------------------------------------------
-- start / stop
---------------------------------------------------------------------------
local function TimeLived()
	local start = zb and zb.ROUND_START
	if not start then return nil end
	local sec = math.max(0, math.floor(CurTime() - start))
	if sec <= 0 or sec > 3600 then return nil end
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function StopSounds()
	if S and S.ring then S.ring:Stop() end
end

local function Start()
	StopSounds()
	-- the death report (style 2) replaces these screens
	if styleCvar:GetInt() == 2 then S = nil return end
	local none = styleCvar:GetInt() == 3
	if not none and not cvar:GetBool() then S = nil return end
	-- a mode with a death screen of its own
	local mode = CurrentRound and CurrentRound()
	if mode and mode.NoDeathScreen then S = nil return end
	local lp = LocalPlayer()
	if none then
		S = { start = RealTime(), none = true }
		lp:ConCommand("soundfade 0 0")
		return
	end
	local name = lp.GetPlayerName and lp:GetPlayerName() or ""
	if name == "" then name = lp:Nick() end
	S = {
		start = RealTime(),
		crack = BuildCrack(),
		beatDone = {},
		name = string.upper(name),
		lived = TimeLived(),
		verdict = VERDICTS[math.random(#VERDICTS)],
		seed = math.random(1, 100000),
		glass = styleCvar:GetInt() ~= 1,
	}
	-- dying while knocked out or with your ears ringing (a gunshot right at
	-- your head) leaves the game's sound faded out; lift it so the sequence
	-- is heard. cl_main.lua leaves it alone while this plays (FracShatterActive).
	lp:ConCommand("soundfade 0 0")
	if S.glass then surface.PlaySound("physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav") end
	surface.PlaySound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav")
	S.ring = CreateSound(lp, "tinnituslong.wav")
	if S.ring then
		S.ring:PlayEx(0, 100)
		S.ring:ChangeVolume(0.55, 0.6)
	end
end

hook.Add("Player_Death", "FracDeathShatter", function(ply)
	if ply == LocalPlayer() then Start() end
end)

hook.Add("Player Spawn", "FracDeathShatter", function(ply)
	if ply ~= LocalPlayer() then return end
	StopSounds()
	-- back sooner than the black was over: it lifts from here
	if S and S.none and not S.handed then
		S.handed, S.handAt = true, math.min(RealTime() - S.start, NONE_HAND)
	end
	-- respawned by the handover: let the white finish fading off the new life
	if not (S and S.handed) then S = nil end
end)

-- leave the body: drop the camera off the corpse (cl_fake.lua then shows
-- the spectator view) and ask the server to respawn us if the round allows
local function Handover()
	S.handed = true
	StopSounds()
	follow = nil
	-- (sv_death_shatter.lua registers it; skip if the server doesn't have it)
	if util.NetworkStringToID("FracDeath_Done") ~= 0 then
		net.Start("FracDeath_Done")
		net.SendToServer()
	end
end

-- the hit replay camera would pull you out of your own eyes
local function WrapDeathCam()
	local orig = hg.DeathCamAvailable
	if not orig or hg.FracShatterWrapped then return end
	hg.FracShatterWrapped = true
	hg.DeathCamAvailable = function(ply)
		if hg.ForceFirstPersonDeath then return false end
		return orig(ply)
	end
end
function hg.FracShatterActive()
	return S ~= nil and RealTime() - S.start < BackEnd()
end
WrapDeathCam()
hook.Add("InitPostEntity", "FracDeathShatter_Cam", WrapDeathCam)

-- how far into the sequence, or nil once you're alive again
local function Age()
	if not S then return end
	local lp = LocalPlayer()
	local t = RealTime() - S.start
	if S.none then
		if not S.handed then
			if IsValid(lp) and lp:Alive() and t > 0.5 then
				S.handed, S.handAt = true, math.min(t, NONE_HAND)
			elseif t >= NONE_HAND then
				Handover()
			end
		end
		if t > NoneAt() + NONE_FADE then S = nil return end
		return t
	end
	if S.glass then
		if not S.handed and IsValid(lp) and lp:Alive() and t > 0.5 then
			StopSounds()
			S = nil
			return
		end
		if not S.handed and t >= T_HAND then Handover() end
		if t > T_HAND + HAND_FADE then
			S = nil
			return
		end
		return t
	end
	-- alive again, or the camera has left your body (spectating): done
	local leftBody = t > BackAt() and not IsValid(follow)
	if (IsValid(lp) and lp:Alive() and t > 0.5) or leftBody then
		StopSounds()
		S = nil
		return
	end
	return t
end

-- 0..1 pulse of the most recent heartbeat
local function BeatPulse(t)
	local p = 0
	for i, b in ipairs(BEATS) do
		local d = t - b
		if d >= 0 and d < 0.6 then
			local strength = 1 - (i - 1) * 0.2
			p = math.max(p, (d < 0.08 and d / 0.08 or (1 - (d - 0.08) / 0.52)) * strength)
		end
	end
	return p
end

hook.Add("Think", "FracDeathShatter_Sounds", function()
	local t = Age()
	if not t or S.none then return end
	for i, b in ipairs(BEATS) do
		if not S.beatDone[i] and t >= b then
			S.beatDone[i] = true
			surface.PlaySound("heartbeat/heartbeat_single.wav")
		end
	end
	-- the glass creaks as the crack spreads on the last beat
	if S.glass and not S.spreadDone and t >= T_SPREAD then
		S.spreadDone = true
		-- the same crack as the hit, deeper and quieter
		local lp = LocalPlayer()
		if IsValid(lp) then lp:EmitSound("physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav", 0, 72, 0.55, CHAN_STATIC) end
	end
	if S.glass and not S.lightDone and t >= T_LIGHT then
		S.lightDone = true
		surface.PlaySound("ambient/energy/whiteflash.wav")
	end
	if S.ring and not S.ringFading and t > T_LIGHT then
		S.ringFading = true
		S.ring:ChangeVolume(0, 4)
	end
end)

---------------------------------------------------------------------------
-- the image: colour, smear, colour split, refraction
---------------------------------------------------------------------------
hook.Add("RenderScreenspaceEffects", "FracDeathShatter", function()
	local t = Age()
	if not t or S.none or S.handed then return end -- after the handover: leave the image alone
	local w, h = ScrW(), ScrH()
	local tBack = BackAt()
	local back = Smooth((t - tBack) / (BackEnd() - tBack))
	local drain = Smooth(t / 2.6)

	-- colour drains away; once you're looking out of the dead eyes it stays grey
	local sat = Lerp(drain, 1, 0.04)
	if t > tBack then sat = Lerp(back, 0.04, 0.16) end
	DrawColorModify({
		["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
		["$pp_colour_brightness"] = Lerp(drain, 0, -0.06) + BeatPulse(t) * 0.05,
		["$pp_colour_contrast"] = Lerp(drain, 1, 1.22),
		["$pp_colour_colour"] = sat,
		["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
	})
	if t < T_DARK + 0.5 then
		DrawMotionBlur(Lerp(drain, 0.4, 0.08), Lerp(drain, 0.4, 0.9), 0.01)
	end

	local m = ScreenMat()

	-- colour split: strong on the hit, settles, kicks again with each beat
	local split = (1 - Ease(t / 0.7)) * h * 0.012 + BeatPulse(t) * h * 0.004
	if t > tBack then split = h * 0.0015 end
	if split > 0.5 then
		render.UpdateScreenEffectTexture()
		cam.Start2D()
			surface.SetDrawColor(0, 0, 0, 255)
			surface.DrawRect(0, 0, w, h)
			render.OverrideBlend(true, BLEND_ONE, BLEND_ONE, BLENDFUNC_ADD)
			surface.SetMaterial(m)
			surface.SetDrawColor(255, 0, 0, 255)
			surface.DrawTexturedRect(-split, 0, w, h)
			surface.SetDrawColor(0, 255, 0, 255)
			surface.DrawTexturedRect(0, split * 0.3, w, h)
			surface.SetDrawColor(0, 0, 255, 255)
			surface.DrawTexturedRect(split, 0, w, h)
			render.OverrideBlend(false)
		cam.End2D()
	end

	if not S.glass then return end

	-- the cracked glass bends the world slightly, cell by cell
	local grow = Ease(t / 0.18)
	render.UpdateScreenEffectTexture()
	cam.Start2D()
		surface.SetMaterial(m)
		local C = S.crack
		for _, c in ipairs(C.cells) do
			local k = grow * (1 + BeatPulse(t) * 0.6)
			local co, si = math.cos(c.rot * k), math.sin(c.rot * k)
			local poly = {}
			for i, p in ipairs(c.poly) do
				local x, y = Rot(p.x, p.y, c.cx, c.cy, co, si)
				poly[i] = { x = x + c.ox * k, y = y + c.oy * k, u = p.x / w, v = p.y / h }
			end
			local v = 255 * Lerp(grow, 1, c.shade)
			surface.SetDrawColor(math.min(v, 255), math.min(v, 255), math.min(v, 255), 255)
			surface.DrawPoly(poly)
		end
	cam.End2D()
end)

---------------------------------------------------------------------------
-- over everything: crack lines, the closing dark, the name
---------------------------------------------------------------------------
-- dark closing in from the edges: clear inside r, black outside r + soft
local function Tunnel(cx, cy, r, soft, maxA)
	K.Tunnel(cx, cy, r, soft, maxA, ScrW(), ScrH())
end

---------------------------------------------------------------------------
-- the light: shafts burst out of the impact point along the crack's spokes,
-- a glow swells from the centre until the whole screen is white, then the
-- white sinks into black
---------------------------------------------------------------------------
local glowMat = Material("sprites/light_glow02_add")

-- a shaft of light from (cx,cy) along (dx,dy): bright at the source, soft at the
-- sides and gone at the tip. Half of a round glow, pulled out and widening
local CONE_STEPS = 6
local cone = { {}, {}, {}, {} }
local enoc = { cone[4], cone[3], cone[2], cone[1] }
local function Cone(cx, cy, dx, dy, reach, width, alpha, r, g, b)
	surface.SetMaterial(K.Mats.glow)
	surface.SetDrawColor(r, g, b, math.min(alpha, 255))
	local px, py = -dy, dx
	for i = 1, CONE_STEPS do
		local f1, f2 = (i - 1) / CONE_STEPS, i / CONE_STEPS
		local w1, w2 = width * (0.14 + 0.86 * f1), width * (0.14 + 0.86 * f2)
		local x1, y1, x2, y2 = cx + dx * reach * f1, cy + dy * reach * f1, cx + dx * reach * f2, cy + dy * reach * f2
		local u1, u2 = 0.5 + f1 * 0.5, 0.5 + f2 * 0.5
		local a, p, q, z = cone[1], cone[2], cone[3], cone[4]
		a.x, a.y, a.u, a.v = x1 - px * w1, y1 - py * w1, u1, 0
		p.x, p.y, p.u, p.v = x2 - px * w2, y2 - py * w2, u2, 0
		q.x, q.y, q.u, q.v = x2 + px * w2, y2 + py * w2, u2, 1
		z.x, z.y, z.u, z.v = x1 + px * w1, y1 + py * w1, u1, 1
		-- whichever way it faces, one of the two shows
		surface.DrawPoly(cone)
		surface.DrawPoly(enoc)
	end
end

local function Glow(x, y, sw, sh, r, g, b, a)
	surface.SetMaterial(glowMat)
	surface.SetDrawColor(r, g, b, math.Clamp(a, 0, 255))
	surface.DrawTexturedRect(x - sw / 2, y - sh / 2, sw, sh)
end

-- random extras for this death: thin god rays and sparks thrown out of the crack
local function LightExtras()
	if S.light then return S.light end
	local L = { rays = {}, sparks = {} }
	for i = 1, 26 do
		L.rays[i] = {
			ang = math.Rand(0, math.pi * 2), len = math.Rand(0.5, 1.15), width = math.Rand(0.004, 0.022),
			spin = math.Rand(-0.12, 0.12), delay = math.Rand(0, 0.18), a = math.Rand(25, 70),
		}
	end
	for i = 1, 55 do
		L.sparks[i] = {
			ang = math.Rand(0, math.pi * 2), speed = math.Rand(0.4, 2.2), born = math.Rand(0, 0.35),
			life = math.Rand(0.35, 0.8), size = math.Rand(1, 3),
		}
	end
	S.light = L
	return L
end

-- phases (seconds after T_LIGHT):
local LEAK = 0.4  -- light seeps through the hairline cracks, the centre heats up
local FLOOD_AT = (T_FLOOD - T_LIGHT) -- whole screen white

local function DrawLight(C, t, w, h)
	local lt = t - T_LIGHT
	local L = LightExtras()
	local cx, cy = C.cx, C.cy
	local hum = 0.94 + 0.06 * math.sin(RealTime() * 41) * math.sin(RealTime() * 17)
	local leak = Ease(lt / LEAK)                                  -- 0..1 seeping
	local burst = math.Clamp((lt - LEAK) / (FLOOD_AT - LEAK), 0, 1) -- 0..1 after the break
	local bk = Ease(burst)

	if not S.burstSound and lt >= LEAK then
		S.burstSound = true
		surface.PlaySound("physics/glass/glass_largesheet_break" .. math.random(1, 3) .. ".wav")
	end

	render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD)
	draw.NoTexture()

	-- 1. light leaking through the cracks: the hairlines turn into glowing seams
	local reachD = C.diag * (0.12 + 0.5 * leak + 0.6 * bk)
	for _, ln in ipairs(C.lines) do
		local pts = ln.pts
		for s = 1, #pts - 1 do
			local a, b = pts[s], pts[s + 1]
			local d = math.sqrt((a.x - cx) ^ 2 + (a.y - cy) ^ 2)
			if d < reachD then
				local near = 1 - d / reachD
				local inten = (0.35 + 0.65 * near) * (0.5 + 0.5 * leak) * hum
				-- hot and wide at the break, a thread further out
				local sz = 0.25 + 0.75 * near
				K.Line(a.x, a.y, b.x, b.y, h * 0.011 * sz, 255, 226, 180, 105 * inten * near)
				K.Line(a.x, a.y, b.x, b.y, math.max(h * 0.0026 * sz, 1), 255, 250, 240, 255 * inten * (0.4 + 0.6 * near))
			end
		end
	end

	draw.NoTexture()
	-- 2. the glass around the impact lights up from inside, ring by ring
	for _, c in ipairs(C.cells) do
		if c.ring <= 2 then
			local ca = (leak * 30 + bk * 90) * (1 - c.ring / 3) * hum
			if ca > 1 then
				surface.SetDrawColor(255, 248, 230, ca)
				local rev = {}
				for i = #c.poly, 1, -1 do rev[#rev + 1] = c.poly[i] end
				surface.DrawPoly(c.poly)
				surface.DrawPoly(rev)
			end
		end
	end

	-- 3. the core: a white-hot point that throbs while it builds, then blows open
	local throb = 1 + 0.25 * math.sin(lt * 30) * (1 - burst)
	local core = h * (0.08 + leak * 0.18 + bk * 1.4) * throb
	Glow(cx, cy, core * 2.2, core * 2.2, 255, 240, 210, 160 * leak + 95)
	Glow(cx, cy, core, core, 255, 255, 255, 255)
	Glow(cx, cy, core * 0.5, core * 0.5, 255, 255, 255, 255)

	if lt >= LEAK then
		-- 4. the break: main shafts burst out along the crack's spokes, with
		-- colour fringing at the edges like light through broken glass
		for i, ln in ipairs(C.lines) do
			if ln.spoke then
				local tip = ln.pts[#ln.pts]
				local dx, dy = tip.x - cx, tip.y - cy
				local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
				local ang = math.atan2(dy, dx)
				local grow = Ease((lt - LEAK - ln.delay * 2) / 0.3)
				if grow > 0 then
					local reach = C.diag * 1.1 * grow
					local wide = h * (0.035 + 0.16 * bk) * (0.75 + 0.5 * ((i * 0.37) % 1))
					-- soft warm shaft with a brighter thin core (no rainbow fringing)
					Cone(cx, cy, math.cos(ang), math.sin(ang), reach, wide * 1.7, 190 * hum, 255, 246, 232)
					Cone(cx, cy, math.cos(ang), math.sin(ang), reach * 0.95, wide * 0.3, 255 * hum, 255, 255, 255)
				end
			end
		end

		-- 5. thin god rays fanning out between them, slowly turning
		for _, r in ipairs(L.rays) do
			local g = Ease((lt - LEAK - r.delay) / 0.4)
			if g > 0 then
				local an = r.ang + r.spin * (lt - LEAK)
				Cone(cx, cy, math.cos(an), math.sin(an), C.diag * r.len * g, h * r.width * (1 + bk * 2), r.a * 1.7 * hum, 255, 250, 240)
			end
		end

		-- (6-8. the old shockwave ring, spark spray and blue anamorphic streak
		-- were cut: they made the light read as a stock effect. A faint warm
		-- haze around the core replaces them.)
		local fl = Ease((lt - LEAK) / 0.35)
		Glow(cx, cy, w * (0.5 + 0.9 * bk) * fl, h * (0.18 + 0.4 * bk) * fl, 255, 236, 210, 70 * fl)

		-- 9. the light swallowing the screen from the impact point outwards
		local swallow = Ease((lt - (FLOOD_AT - 0.35)) / 0.35)
		if swallow > 0 then
			local sz = h * (1 + swallow * 9)
			Glow(cx, cy, sz, sz, 255, 255, 255, 255 * swallow)
			Glow(cx, cy, sz * 0.6, sz * 0.6, 255, 255, 255, 255 * swallow)
		end
	end

	render.OverrideBlend(false)
	draw.NoTexture()

	-- whole screen white...
	local white = Smooth((t - (T_FLOOD - 0.2)) / 0.2)
	if white > 0 then
		surface.SetDrawColor(255, 255, 255, 255 * white)
		surface.DrawRect(0, 0, w, h)
	end
	-- ...holds for a beat, then sinks into black
	local black = Smooth((t - (T_FLOOD + 0.2)) / (T_DARK - T_FLOOD - 0.2))
	if black > 0 then
		surface.SetDrawColor(0, 0, 0, 255 * black)
		surface.DrawRect(0, 0, w, h)
	end
end

---------------------------------------------------------------------------
-- the name gets crossed out, then a verdict is scribbled under it.
-- Each stroke and letter is drawn crooked once and then holds still.
---------------------------------------------------------------------------
local CHOP = 11 -- frames per second of the hand-drawn jitter

-- deterministic noise so each chopped frame holds still
local function Noise(a, b)
	local v = math.sin(a * 12.9898 + b * 78.233 + S.seed * 0.137) * 43758.5453
	return (v - math.floor(v)) * 2 - 1
end

-- thick, slightly wobbly pen stroke from (x1,y1) to (x2,y2), revealed up to `prog`
local function PenStroke(x1, y1, x2, y2, prog, thick, alpha, frame, id)
	if prog <= 0 then return end
	local segs = 14
	local last
	for i = 0, math.floor(segs * prog) do
		local f = i / segs
		local x = Lerp(f, x1, x2) + Noise(id + i, frame) * thick * 0.6
		local y = Lerp(f, y1, y2) + Noise(id + i + 50, frame) * thick * 0.9
		if last then
			K.Line(last[1], last[2], x, y, thick, 235, 235, 235, alpha)
		end
		last = { x, y }
	end
end

local function DrawStrike(t, cx, cy, tw, th, a, h)
	local p = (t - T_STRIKE) / STRIKE_DUR
	if p <= 0 then return end
	if not S.strikeSound then
		S.strikeSound = true
		surface.PlaySound("physics/cardboard/cardboard_box_impact_soft" .. math.random(1, 7) .. ".wav")
	end
	local frame = 0 -- held still: no twitching
	local half = tw * 0.5 + h * 0.025
	local thick = math.max(2, math.floor(h * 0.004))
	-- two quick, slightly crossed strokes, the second starting just after the first
	PenStroke(cx - half, cy + th * 0.04, cx + half, cy - th * 0.08, Ease(p), thick, 240 * a, frame, 1)
	PenStroke(cx + half * 0.95, cy + th * 0.1, cx - half * 0.9, cy + th * 0.02, Ease(p * 1.6 - 0.6), thick, 220 * a, frame, 200)
end

-- when each letter lands: fast and irregular, like someone stabbing at the page
local function LetterTime(i)
	local tt = 0
	for k = 2, i do tt = tt + SCRAWL_LETTER * (0.55 + 0.9 * (Noise(k + 300, 0) * 0.5 + 0.5)) end
	return tt
end

local function DrawScrawl(t, cx, cy, a, h)
	local elapsed = t - T_SCRAWL
	if elapsed <= 0 then return end
	local word = S.verdict
	local chars = {}
	for _, code in utf8.codes(word) do chars[#chars + 1] = utf8.char(code) end

	local shown = 0
	for i = 1, #chars do if elapsed >= LetterTime(i) then shown = i end end

	-- a letter just landed: thud, a kick to the whole text, and a spray of ink
	if shown > (S.scrawlShown or 0) then
		for i = (S.scrawlShown or 0) + 1, shown do
			if chars[i] ~= " " then
				surface.PlaySound("physics/wood/wood_crate_impact_hard" .. math.random(1, 5) .. ".wav")
				S.kick = { t = t, x = math.Rand(-1, 1), y = math.Rand(-1, 1) }
				S.splats = S.splats or {}
				for s = 1, math.random(3, 7) do
					local ang, dist = math.Rand(0, math.pi * 2), math.Rand(0.02, 0.09)
					S.splats[#S.splats + 1] = {
						i = i, ang = ang, dist = dist,
						size = math.Rand(0.002, 0.007), streak = math.random() < 0.4,
					}
				end
			end
		end
		S.scrawlShown = shown
	end

	surface.SetFont("FracDeath_Scrawl")
	local widths, total = {}, 0
	local spacing = h * 0.002
	for i, ch in ipairs(chars) do
		widths[i] = surface.GetTextSize(ch)
		total = total + widths[i] + spacing
	end

	-- the kick from the last slam, dying out in a fraction of a second
	local kx, ky = 0, 0
	if S.kick then
		local d = 1 - math.Clamp((t - S.kick.t) / 0.14, 0, 1)
		kx, ky = S.kick.x * h * 0.012 * d, S.kick.y * h * 0.012 * d
	end

	local x = cx - total / 2
	local centers = {}
	for i = 1, shown do
		local ch = chars[i]
		-- final crooked resting place (stays put once landed)
		local jy = Noise(i + 60, 0) * h * 0.012
		local rot = Noise(i + 120, 0) * 14
		-- slam in: starts huge, spun and off to the side, snaps down in ~0.07s
		local land = math.Clamp((elapsed - LetterTime(i)) / 0.07, 0, 1)
		local snap = 1 - Ease(land)
		local scale = 1 + snap * 1.6
		local sx = Noise(i + 200, 0) * h * 0.05 * snap
		local sy = -h * 0.04 * snap
		local srot = rot + Noise(i + 240, 0) * 50 * snap
		local px, py = x + widths[i] / 2 + kx, cy + jy + ky
		centers[i] = { px, py }

		local m = Matrix()
		m:Translate(Vector(px + sx, py + sy, 0))
		m:Rotate(Angle(0, srot, 0))
		m:Scale(Vector(scale, scale, 1))
		-- centred on the matrix origin: with clipping on, GMod clips by the
		-- untransformed position and cuts the left / top of each letter off
		local oldClip = DisableClipping(true)
		cam.PushModelMatrix(m, true)
			local la = a * (0.4 + 0.6 * land)
			draw.SimpleText(ch, "FracDeath_Scrawl", 3, 3, Color(0, 0, 0, 220 * la), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			-- doubled stroke: the pen pressed hard
			draw.SimpleText(ch, "FracDeath_Scrawl", 1, 0, Color(235, 235, 235, 200 * la), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(ch, "FracDeath_Scrawl", 0, 0, Color(245, 245, 245, 250 * la), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		cam.PopModelMatrix()
		DisableClipping(oldClip)

		x = x + widths[i] + spacing
	end

	-- ink thrown off by each slam
	draw.NoTexture()
	for _, sp in ipairs(S.splats or {}) do
		local c = centers[sp.i]
		if c then
			local px = c[1] + math.cos(sp.ang) * sp.dist * h
			local py = c[2] + math.sin(sp.ang) * sp.dist * h * 0.7
			local sz = math.max(2, sp.size * h)
			surface.SetDrawColor(230, 230, 230, 200 * a)
			if sp.streak then
				K.Line(c[1] + math.cos(sp.ang) * h * 0.02, c[2] + math.sin(sp.ang) * h * 0.014, px, py, 1.2, 230, 230, 230, 200 * a)
			end
			K.Disc(px, py, sz * 0.5, 230, 230, 230, 200 * a)
		end
	end

	-- word finished: one frantic slash under it
	local done = LetterTime(#chars) + 0.12
	if elapsed > done then
		local half = total * 0.55
		local thick = math.max(2, math.floor(h * 0.004))
		local underY = cy + h * 0.035 + ky
		PenStroke(cx - half + kx, underY + h * 0.008, cx + half + kx, underY - h * 0.01, Ease((elapsed - done) / 0.12), thick, 230 * a, 0, 400)
		if not S.slashSound then
			S.slashSound = true
			surface.PlaySound("physics/cardboard/cardboard_box_impact_hard" .. math.random(1, 7) .. ".wav")
		end
	end
end

hook.Add("PostDrawHUD", "FracDeathShatter", function()
	local t = Age()
	if not t then return end
	local w, h = ScrW(), ScrH()
	if S.none then
		local a = t < NoneAt() and (S.handed and 1 or Smooth(t / NONE_IN)) or 1 - Smooth((t - NoneAt()) / NONE_FADE)
		cam.Start2D()
		surface.SetDrawColor(0, 0, 0, 255 * a)
		surface.DrawRect(0, 0, w, h)
		cam.End2D()
		return
	end
	local diag = math.sqrt(w * w + h * h)
	local C = S.crack

	-- handed over: the white lifts off the spectator view (or the new life)
	if S.handed then
		local a = 1 - Smooth((t - T_HAND) / HAND_FADE)
		if a > 0 then
			cam.Start2D()
			surface.SetDrawColor(255, 255, 255, 255 * a)
			surface.DrawRect(0, 0, w, h)
			cam.End2D()
		end
		return
	end
	local tBack = BackAt()
	local back = Smooth((t - tBack) / (BackEnd() - tBack))

	cam.Start2D()
	draw.NoTexture()

	-- hairline cracks: grow out of the impact, bright edge with a dark shadow
	local lineA = t < tBack and 1 or Lerp(back, 0, 0.25)
	if t >= T_DARK and t < tBack then lineA = 0 end
	if not S.glass then lineA = 0 end
	if lineA > 0 then
		-- a single glint of light running out along the cracks after the hit
		local glint = (t - 0.25) / 0.7
		local glintR = glint > 0 and glint < 1 and Ease(glint) * C.diag * 0.6 or -1
		for _, ln in ipairs(C.lines) do
			local prog
			if ln.spoke then
				-- runs partway on the hit, the rest on the last heartbeat
				local fs = ln.firstStage or 1
				prog = fs * Ease((t - ln.delay) / 0.2) + (1 - fs) * Ease((t - T_SPREAD - ln.delay) / 0.3)
			else
				prog = Ease((t - ln.delay) / 0.12)
			end
			if prog > 0 then
				local pts = ln.pts
				local total = prog * (#pts - 1)
				local kind = ln.spoke and 1 or (ln.branch and 0.55 or 0.75)
				for s = 1, #pts - 1 do
					if total <= s - 1 then break end
					local a, b = pts[s], pts[s + 1]
					local frac = math.min(1, total - (s - 1))
					local x2, y2 = a.x + (b.x - a.x) * frac, a.y + (b.y - a.y) * frac
					local dist = math.sqrt((a.x - C.cx) ^ 2 + (a.y - C.cy) ^ 2)
					local d = dist / C.diag
					local fade = math.Clamp(1 - d * 1.5, 0.2, 1) * lineA * kind
					-- tapered: wide and bright near the impact, a hair at the ends
					local wid = Lerp(math.Clamp(d * 2.2, 0, 1), 2.6, 0.7) * kind
					CrackSeg(a.x, a.y, x2, y2, wid, fade)
					if glintR > 0 then
						local gd = math.abs(dist - glintR) / (h * 0.06)
						if gd < 1 then
							K.Line(a.x, a.y, x2, y2, math.max(wid, 1.2), 255, 255, 255, 190 * (1 - gd) * lineA * kind)
						end
					end
				end
			end
		end
		draw.NoTexture()
		-- flakes: chips along the cracks; they flash once as they appear, and
		-- glint as the light runs past
		for _, f in ipairs(C.flakes or {}) do
			local fa = Ease((t - f.at) / 0.15)
			if fa > 0 then
				local flash = math.max(0, 1 - (t - f.at) / 0.35)
				local fd = math.sqrt((f[1].x - C.cx) ^ 2 + (f[1].y - C.cy) ^ 2)
				local gl = (glintR > 0 and math.abs(fd - glintR) < h * 0.06) and 0.6 or 0
				surface.SetDrawColor(235, 240, 248, (22 + 120 * math.max(flash, gl)) * fa * lineA)
				surface.DrawPoly({ f[1], f[2], f[3] })
				surface.DrawPoly({ f[3], f[2], f[1] })
				K.Line(f[1].x, f[1].y, f[3].x, f[3].y, 1, 250, 252, 255, 140 * fa * lineA)
				draw.NoTexture()
			end
		end

		-- the crushed spot where it hit: a soft pale bloom and a knot of splinters
		local ia = lineA * Ease(t / 0.1)
		surface.SetMaterial(glowMat)
		surface.SetDrawColor(230, 236, 245, 40 * ia)
		surface.DrawTexturedRect(C.cx - h * 0.035, C.cy - h * 0.035, h * 0.07, h * 0.07)
		draw.NoTexture()
		for _, c in ipairs(C.chips) do
			K.Line(c[1], c[2], c[3], c[4], 1.2, 245, 248, 252, 185 * ia)
		end
	end

	-- sight starts closing in (only partway: the light takes over from there)
	local close = Smooth(t / T_FLOOD) * 0.55
	local r = Lerp(close, diag * 0.75, 0)
	r = r + BeatPulse(t) * h * 0.06 * (1 - close)
	local soft = Lerp(close, h * 0.55, h * 0.3)
	if t < tBack then
		if t < T_FLOOD then Tunnel(w / 2, h / 2, r, soft, 255) end
		if S.glass then
			if t >= T_LIGHT and t < T_DARK then DrawLight(C, t, w, h) end
		elseif t >= T_LIGHT and t < T_DARK then
			-- text style: no light, sight just sinks into black
			surface.SetDrawColor(0, 0, 0, 255 * Smooth((t - T_LIGHT) / (T_DARK - T_LIGHT)))
			surface.DrawRect(0, 0, w, h)
		end
		if t >= T_DARK then
			surface.SetDrawColor(0, 0, 0, 255)
			surface.DrawRect(0, 0, w, h)
		end
	else
		-- coming back: black lifts into a permanent heavy vignette
		local hold = 1 - back
		surface.SetDrawColor(0, 0, 0, 255 * hold)
		surface.DrawRect(0, 0, w, h)
		Tunnel(w / 2, h / 2, h * 0.32, h * 0.6, 235)
	end

	-- the hit: one hard white flash
	if t < 0.12 then
		surface.SetDrawColor(255, 255, 255, 150 * (1 - t / 0.12))
		surface.DrawRect(0, 0, w, h)
	end

	-- name in the dark, crossed out, then torn away and the verdict scrawled in its place
	if not S.glass and t > T_TEXT_IN and t < T_TEXT_OUT + 0.6 then
		local a = Smooth((t - T_TEXT_IN) / 0.9) * (1 - Smooth((t - T_TEXT_OUT) / 0.6))
		local y = h * 0.47
		local drift = (t - T_TEXT_IN) * h * 0.003
		local ny = y - drift
		surface.SetFont("FracDeath_Name")
		local tw, th = surface.GetTextSize(S.name)

		-- once struck out the name dims, then is ripped away just before the scrawl lands
		local struck = Ease((t - T_STRIKE) / STRIKE_DUR)
		local rip = Ease((t - (T_SCRAWL - 0.12)) / 0.16)
		if rip < 1 then
			local nc = Lerp(struck, 225, 160)
			local na = a * (1 - rip)
			local shake = rip > 0 and math.Rand(-1, 1) * h * 0.01 or 0
			local nx, nny = w / 2 + shake, ny + rip * h * 0.02
			draw.SimpleText(S.name, "FracDeath_Name", nx, nny, Color(nc, nc, nc, 235 * na), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			DrawStrike(t, nx, nny, tw, th, na, h)
		end

		DrawScrawl(t, w / 2, ny, a, h)

		if S.lived then
			draw.SimpleText("Lasted " .. S.lived, "FracDeath_Sub", w / 2, ny + th * 0.5 + h * 0.05, Color(150, 150, 150, 220 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- film grain over the whole thing
	K.Grain(0, 0, w, h, t < tBack and 13 or 8)
	draw.NoTexture()
	cam.End2D()
end)
