-- Fractured: on-screen cue for the charged ragdoll kick (only for the one
-- kicking). While charging, the screen edges darken and tighten with the
-- charge and pulse at full power; on release, a short flash and a ring that
-- scale with the power. Driven by FracKickCharge / FracKickFired, which
-- homigrad/fake/sv_ragdoll_kicks.lua sets on the ragdoll.

local vignette = hg.GradMat("vgui/gradient-u")  -- opaque at the top
local vignetteL = hg.GradMat("vgui/gradient-l") -- opaque at the left
local shown, lastFired, firedAt, firedPow = 0, 0, -10, 0
local lastRag -- the ragdoll the state above belongs to

local function OwnRagdoll()
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply:Alive() then return end
	local rag = hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(lply)
	if IsValid(rag) and rag:IsRagdoll() then return rag end
end

-- frac_kick_check: are Z-City's kick sequences on your current player model?
-- If these print -1 the kick has no animation (dynabase didn't mount
-- models/akick/kick_anim_*.mdl for this model).
concommand.Add("frac_kick_check", function()
	local lply = LocalPlayer()
	print("model:", lply:GetModel())
	for _, s in ipairs({ "kick_pistol_base", "kick_pistol_base_crouch", "kick_pistol_25_base", "kick_pistol_45_base", "curbstomp_base" }) do
		local id, dur = lply:LookupSequence(s)
		print(string.format("  %-26s seq %d  len %.2fs", s, id or -1, dur or 0))
	end
end)

-- a kick from the floor landed: four ticks that close in round the crosshair
local lastHit
local hitAt, hitPow = -10, 0
hook.Add("HUDPaint", "FracKickHitMarker", function()
	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	local at = lply:GetNWFloat("FracKickHitAt", 0)
	if at ~= lastHit then
		if lastHit and at > CurTime() - 1 then
			hitAt, hitPow = RealTime(), lply:GetNWFloat("FracKickHitPow", 0.5)
			surface.PlaySound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav")
		end
		lastHit = at
	end

	local t = (RealTime() - hitAt) / 0.45
	if t >= 1 then return end
	local k = 1 - t * t
	local cx, cy, s = ScrW() / 2, ScrH() / 2, ScrH() / 1080
	local gap = (9 + 9 * (1 - math.min(t * 5, 1)) ) * s
	local len = (9 + 8 * hitPow) * s
	draw.NoTexture()
	for i = 0, 3 do
		local ang = 45 + i * 90
		local c, d = math.cos(math.rad(ang)), math.sin(math.rad(ang))
		local x, y = cx + c * (gap + len / 2), cy + d * (gap + len / 2)
		surface.SetDrawColor(0, 0, 0, 170 * k)
		surface.DrawTexturedRectRotated(x, y, len + 2 * s, 4.5 * s, -ang)
		surface.SetDrawColor(255, 255 - 150 * hitPow, 255 - 170 * hitPow, 255 * k)
		surface.DrawTexturedRectRotated(x, y, len, 2.5 * s, -ang)
	end
end)

hook.Add("HUDPaint", "FracKickChargeCue", function()
	local rag = OwnRagdoll()

	-- a new ragdoll (going into fake) starts clean: take its current fired
	-- stamp as the baseline instead of comparing it with the last ragdoll's,
	-- which made the release flash play on every fake after a kick
	if rag ~= lastRag then
		lastRag = rag
		shown, firedAt = 0, -10
		lastFired = IsValid(rag) and rag:GetNWFloat("FracKickFired", 0) or 0
	end
	if not IsValid(rag) then shown = 0 return end

	local charge = rag:GetNWFloat("FracKickCharge", 0)
	shown = Lerp(math.min(FrameTime() * 12, 1), shown, charge)

	local f = rag:GetNWFloat("FracKickFired", 0)
	if f ~= lastFired then
		lastFired = f
		if f > CurTime() - 1 then -- a real, fresh release
			firedAt, firedPow = RealTime(), rag:GetNWFloat("FracKickFiredPow", 0)
		end
	end

	local sw, sh = ScrW(), ScrH()
	if shown > 0.01 then
		local pulse = shown >= 0.97 and (0.5 + 0.5 * math.sin(RealTime() * 14)) or 0
		local a = (60 + 90 * shown + 40 * pulse)
		local depth = sh * (0.08 + 0.14 * shown)
		surface.SetMaterial(vignette)
		surface.SetDrawColor(0, 0, 0, a)
		surface.DrawTexturedRect(0, 0, sw, depth)
		surface.DrawTexturedRectUV(0, sh - depth, sw, depth, 0, 1, 1, 0)
		surface.SetMaterial(vignetteL)
		surface.DrawTexturedRect(0, 0, depth, sh)
		surface.DrawTexturedRectUV(sw - depth, 0, depth, sh, 1, 0, 0, 1)

		-- little balls in a circle under the crosshair. They light up one after
		-- another; each swells for a moment as it fills.
		local cx, cy = sw / 2, sh / 2 + sh * 0.07
		local balls = 10
		local ring = sh * (0.027 + 0.002 * pulse)
		for i = 0, balls - 1 do
			local fill = math.Clamp(shown * balls - i, 0, 1)
			local ang = math.rad(-90 + i / balls * 360)
			local pop = fill > 0 and fill < 1 and math.sin(fill * math.pi) or 0
			local r = math.max(sh * (0.0026 + 0.0016 * fill + 0.0013 * pop + 0.0006 * pulse), 2)
			local x, y = cx + math.cos(ang) * ring, cy + math.sin(ang) * ring
			draw.RoundedBox(r + 1, x - r - 1, y - r - 1, r * 2 + 2, r * 2 + 2, Color(0, 0, 0, 110))
			draw.RoundedBox(r, x - r, y - r, r * 2, r * 2, Color(255, 255, 255, 45 + 180 * fill + 30 * pulse))
		end
	end

	local t = RealTime() - firedAt
	if t < 0.35 then
		local k = 1 - t / 0.35
		surface.SetDrawColor(255, 255, 255, 22 * k * (0.4 + firedPow))
		surface.DrawRect(0, 0, sw, sh)
		-- the same balls fly outwards
		local cx, cy = sw / 2, sh / 2 + sh * 0.07
		local ring = sh * (0.027 + 0.06 * (1 - k) * (0.4 + firedPow))
		local r = math.max(sh * 0.0042 * k, 1)
		for i = 0, 9 do
			if (i + 1) / 10 <= firedPow + 0.05 then
				local ang = math.rad(-90 + i * 36)
				draw.RoundedBox(r, cx + math.cos(ang) * ring - r, cy + math.sin(ang) * ring - r, r * 2, r * 2, Color(255, 255, 255, 220 * k))
			end
		end
	end
end)
