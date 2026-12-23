--[[ New pain / injury screen effects (client)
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

local gradLeft = Material("gui/gradient")
local gradDown = Material("gui/gradient_down")
local gradUp = Material("gui/gradient_up")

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

local function DrawVignette(alpha, r, g, b, size)
	if alpha <= 0 then return end
	local w, h = ScrW(), ScrH()
	local sw, sh = w * size, h * size

	surface.SetDrawColor(r, g, b, alpha)

	surface.SetMaterial(gradLeft)
	surface.DrawTexturedRect(0, 0, sw, h)
	surface.DrawTexturedRectUV(w - sw, 0, sw, h, 1, 0, 0, 1)

	surface.SetMaterial(gradDown)
	surface.DrawTexturedRect(0, 0, w, sh)

	surface.SetMaterial(gradUp)
	surface.DrawTexturedRect(0, h - sh, w, sh)
end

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
		flash, vignette, double, tunnel, dark = 0, 0, 0, 0, 0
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

	-- heartbeat pulse
	local beat = math.max(math.sin(time * pulse / 60 * math.pi * 2), 0) ^ 6

	vignette = Lerp(ft * 3, vignette, math.Clamp((pain - 12) / 55, 0, 1))
	double = math.max(Lerp(ft * 1.5, double, math.Clamp(disorientation / 4, 0, 1) + trauma * 0.35), 0)
	tunnel = Lerp(ft * 2, tunnel, math.Clamp((4200 - blood) / 2000, 0, 1) + math.Clamp((18 - o2) / 15, 0, 1))
	dark = Lerp(ft * 2, dark, trauma)

	-- colour grading: darker, washed out, red tint when hurt
	local blackout = 0
	if dark > 0.55 then
		-- waves of darkness when the head trauma is bad
		blackout = (math.max(math.sin(time * 0.8) + math.sin(time * 1.9) * 0.5, 0) / 1.5) * (dark - 0.55) * 1.4
	end

	cm["$pp_colour_brightness"] = (-dark * 0.22 - blackout * 0.35 - vignette * beat * 0.04) * scale
	cm["$pp_colour_contrast"] = 1 + (dark * 0.15 + vignette * 0.1 + flash * flash * 0.18) * scale
	cm["$pp_colour_colour"] = math.Clamp(1 - (dark * 0.55 + vignette * 0.25 + tunnel * 0.3) * scale, 0, 1)
	cm["$pp_colour_addr"] = (flash * 0.05 + vignette * beat * 0.02) * scale
	cm["$pp_colour_mulr"] = flash * 0.4 * scale
	if dark > 0.01 or vignette > 0.01 or flash > 0.01 or tunnel > 0.01 then
		DrawColorModify(cm)
	end

	-- blur on hits and concussions
	local blur = math.Clamp((flash * 0.4 + dark * 0.35 + blackout) * scale, 0, 1)
	if blur > 0.02 then
		DrawToyTown(2, ScrH() * 0.5 * blur)
	end

	if flashKick > 0.02 then
		DrawMaterialOverlay("effects/strider_pinch_dudv", flashKick * 0.08 * scale)
	end

	cam.Start2D()
		DrawGhost(double * scale, time)

		-- tunnel vision / head trauma closes the edges in, black
		local edge = math.Clamp((tunnel * 0.8 + dark * 0.9 + blackout) * scale, 0, 1.4)
		if edge > 0.01 then
			DrawVignette(math.Clamp(edge * 255, 0, 255), 0, 0, 0, 0.25 + edge * 0.35)
			DrawVignette(math.Clamp((edge - 0.5) * 255, 0, 255), 0, 0, 0, 0.45 + edge * 0.2)
		end

		-- pain: dark red pulsing edges
		local pv = math.Clamp(vignette * (0.65 + beat * 0.35) * scale, 0, 1)
		if pv > 0.01 then
			DrawVignette(pv * 200, 70, 0, 0, 0.2 + pv * 0.2)
		end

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
