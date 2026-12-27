-- Fractured: on-screen cue for the charged ragdoll kick (only for the one
-- kicking). While charging, the screen edges darken and tighten with the
-- charge and pulse at full power; on release, a short flash and a ring that
-- scale with the power. Driven by FracKickCharge / FracKickFired, which
-- sv_control.lua sets on the ragdoll.

local vignette = Material("vgui/gradient-u")  -- opaque at the top
local vignetteL = Material("vgui/gradient-l") -- opaque at the left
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

		-- small arc meter under the crosshair
		draw.NoTexture()
		local cx, cy, r = sw / 2, sh / 2 + sh * 0.06, math.floor(sh * 0.018)
		local segs = 24
		for i = 0, segs - 1 do
			local on = (i + 1) / segs <= shown + 0.001
			local ang = math.rad(-90 + i / segs * 360)
			surface.SetDrawColor(255, 255, 255, on and (190 + 65 * pulse) or 28)
			surface.DrawRect(cx + math.cos(ang) * r - 1, cy + math.sin(ang) * r - 1, 3, 3)
		end
	end

	local t = RealTime() - firedAt
	if t < 0.35 then
		local k = 1 - t / 0.35
		surface.SetDrawColor(255, 255, 255, 22 * k * (0.4 + firedPow))
		surface.DrawRect(0, 0, sw, sh)
		local cx, cy = sw / 2, sh / 2 + sh * 0.06
		local r = sh * (0.018 + 0.05 * (1 - k))
		draw.NoTexture()
		for i = 0, 31 do
			local ang = math.rad(i / 32 * 360)
			surface.SetDrawColor(255, 255, 255, 200 * k)
			surface.DrawRect(cx + math.cos(ang) * r - 1, cy + math.sin(ang) * r - 1, 2, 2)
		end
	end
end)
