-- What an overdose on opioids is like from inside. In the order it comes:
--   the good part   everything warm and soft, light swims, the edges glow
--   too much        the picture turns to liquid: it swirls and runs down round the edges, what
--                   moves leaves itself behind and falls away into the distance, colours come
--                   apart and then go out. The heart is slow and moves everything
--   nodding off     the eyelids are heavy, shapes float on the inside of them; they catch
--                   themselves and it is bright again for a second
--   the end         the pupils are pinpoints: a small round picture in the dark, and a light
-- Follows how the body hangs and catches itself (cl_overdose_pose.lua). Melting walls and
-- moving faces on top of this: cl_analgesia_prism.lua. All of it goes with the setting
-- "Overdose visuals" (hg_overdose_fx).
--
-- overdose_screen_test [0-1|off] [seconds]   only on your own screen

hg = hg or {}
hg.Overdose = hg.Overdose or {}
local O = hg.Overdose

local sin, cos, pi, clamp, min, max, abs, exp = math.sin, math.cos, math.pi, math.Clamp, math.min, math.max, math.abs, math.exp
local IsValid, CurTime = IsValid, CurTime
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local FRONT = CreateMaterial("hg_od_picture", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$ignorez"] = 1 })
local SPLIT = CreateMaterial("hg_od_split", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$additive"] = 1, ["$ignorez"] = 1 })
local BEHIND = CreateMaterial("hg_od_behind", "UnlitGeneric", { ["$basetexture"] = "color/black", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$ignorez"] = 1 })
local TUNNEL, LID, GLOW = Material("fractured/od/tunnel"), Material("fractured/od/lid"), Material("fractured/od/soft_add")

local K, high, lids, heartAt, beat = 0, 0, 0, 0, 0
local trail, trailW, trailH, fresh
local drone, test, testUntil
local cvFx

O.SelfK = 0

-- the picture on a net whose knots move: more the further out they are, so that what you
-- look at stays where it is, more or less
local GX, GY = 20, 12
local px, py, pu, pv, at = {}, {}, {}, {}, Vector()
local function Liquid(w, h, k, t, breath)
	local n = 0
	local swirl = 0.34 * k * sin(t * 0.43) + 0.1 * k * sin(t * 1.27)
	for j = 0, GY do
		local v = j / GY
		for i = 0, GX do
			local u = i / GX
			local dx, dy = u - 0.5, v - 0.5
			local r = min(math.sqrt(dx * dx + dy * dy) * 1.42, 1)
			local out = 0.22 + 0.95 * r * r
			-- round and round, and in and out
			local a = swirl * r * r * (1 - 0.35 * r)
			local c, s = cos(a), sin(a)
			local zoom = 1 - k * (0.035 + 0.075 * breath * r)
			local x, y = (dx * c - dy * s) * zoom, (dx * s + dy * c) * zoom
			-- slow swell
			x = x + k * out * (0.013 * sin(v * 6.2 + t * 1.1) + 0.007 * sin(v * 15 - t * 1.7 + u * 4))
			y = y + k * out * (0.014 * sin(u * 5.4 + t * 0.9) + 0.007 * sin(u * 13 + t * 1.5))
			-- and strands of it run down
			local strand = 0.5 + 0.5 * sin(u * 21 + 1.7 * sin(u * 8.3 + 1) + 0.25 * t)
			y = y - k * k * out * 0.1 * strand * strand * strand * (0.55 + 0.45 * sin(t * 0.7 + u * 5)) * v
			n = n + 1
			px[n], py[n] = u * w, v * h
			pu[n], pv[n] = clamp(x + 0.5, 0.002, 0.998), clamp(y + 0.5, 0.002, 0.998)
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
				at:SetUnpacked(px[id], py[id], 0)
				mesh.Position(at)
				mesh.TexCoord(0, pu[id], pv[id])
				mesh.Color(255, 255, 255, 255)
				mesh.AdvanceVertex()
			end
		end
	end
	mesh.End()
end

local function Rect(mat, x, y, w, h, r, g, b, a, turn)
	surface.SetMaterial(mat)
	surface.SetDrawColor(r, g, b, a)
	if turn then surface.DrawTexturedRectRotated(x + w / 2, y + h / 2, w, h, turn) else surface.DrawTexturedRect(x, y, w, h) end
end

local MOD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }

-- shapes on the inside of the lids
local SHAPES = {}
for i = 1, 7 do SHAPES[i] = { a = i * 2.4, r = 0.2 + 0.05 * i, w = 0.13 + 0.021 * i, big = 0.2 + 0.07 * (i % 4), hue = i * 47 } end

local function Stop()
	if drone then drone:Stop() drone = nil end
	fresh = nil
	O.SelfK, O.Sight = 0, 0
end

hook.Add("RenderScreenspaceEffects", "hg_overdose", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	cvFx = cvFx or GetConVar("hg_overdose_fx")
	local much = cvFx and cvFx:GetFloat() or 1
	local alive = ply:Alive()
	local org = alive and (ply.new_organism or ply.organism) or nil
	local wantK, wantHigh = 0, 0
	if alive then
		wantK = ply:GetNWFloat("hgOD", 0)
		if istable(org) and org.opioidType and isnumber(org.analgesia) then
			wantHigh = clamp((org.analgesia - 0.25) / 1.1, 0, 1) * (1 - clamp(wantK * 2.2, 0, 1))
			if hg.FentanylAwareness then wantK = max(wantK, 0.45 * hg.FentanylAwareness()) end
		end
	end
	if test then
		if CurTime() > testUntil then test = nil else wantK = test end
	end
	local ft = min(FrameTime(), 0.1)
	K = K + (wantK - K) * (1 - exp(-ft * 0.9))
	high = high + (wantHigh - high) * (1 - exp(-ft * 0.6))
	if not alive then K, high = 0, 0 end
	O.SelfK = K * (much > 0 and 1 or 0)
	local a15 = istable(org) and isnumber(org.analgesia) and clamp((org.analgesia - 1.6) / 1.6, 0, 1) or 0
	O.Sight = max(K, a15 * 0.8) * much
	local tame = hg.DrugMix and hg.DrugMix.Tame() or 1
	local k, hi = K * much * tame, high * much * tame
	if k < 0.008 and hi < 0.008 then
		if drone or fresh then Stop() end
		return
	end
	local out = istable(org) and org.otrub

	local t = CurTime()
	local st = ply.hgODPose
	local nod, caught = 0.5 + 0.5 * sin(t * 0.55), 0
	if st and st.on and st.on > 0.3 then nod, caught = st.nod, st.caught end

	-- the heart: slow, and slower
	local pulse = istable(org) and tonumber(org.pulse) or 60
	local gap = 60 / clamp(pulse * (1 - 0.35 * K), 24, 90)
	if t - heartAt > gap then
		heartAt = t
		beat = 1
		if k > 0.12 and not out and system.HasFocus() then ply:EmitSound("fractured/od/heart.wav", 60, 100 - 14 * K, clamp(k * 1.3, 0.1, 1) * 0.8, CHAN_STATIC) end
	end
	local s = t - heartAt
	beat = max(exp(-s * 7), 0.6 * exp(-abs(s - 0.27) * 9)) * k

	if not drone and system.HasFocus() then
		drone = CreateSound(ply, "fractured/od/drone.wav")
		if drone then drone:PlayEx(0.01, 100) end
	end
	if drone then
		drone:ChangeVolume(clamp(0.75 * k + 0.12 * hi, 0.01, 0.9) * (out and 0.5 or 1), 0.1)
		drone:ChangePitch(clamp(104 - 26 * K + 5 * sin(t * 0.5) - 8 * nod * K, 50, 120), 0.1)
	end
	if out then fresh = nil return end

	local breath = 0.5 + 0.5 * sin(t * 0.95)
	-- warm at first, then all the blood goes out of it
	local cold = Smooth((k - 0.15) / 0.7)
	MOD["$pp_colour_addr"] = 0.03 * hi + 0.012 * k * (1 - cold) + 0.05 * beat * (1 - cold)
	MOD["$pp_colour_addg"] = 0.016 * hi + 0.008 * cold
	MOD["$pp_colour_addb"] = 0.03 * cold
	MOD["$pp_colour_colour"] = 1 + 0.4 * hi + 0.35 * k * (1 - cold) - 0.78 * cold * (0.8 + 0.2 * breath)
	MOD["$pp_colour_contrast"] = 1 + 0.05 * hi + 0.17 * k + 0.1 * beat
	MOD["$pp_colour_brightness"] = 0.015 * hi - 0.055 * k + 0.09 * caught * k
	DrawColorModify(MOD)
	if hi > 0.03 or k > 0.03 then DrawBloom(0.42 - 0.1 * hi, 0.9 * hi + 0.7 * k * (1 - 0.6 * cold), 6 + 7 * hi + 5 * k, 6 + 7 * hi + 5 * k, 1, 1.1, 1, 0.94, 0.82 + 0.2 * cold) end

	local w, h = ScrW(), ScrH()
	if not trail or trailW ~= w or trailH ~= h then
		trail = GetRenderTarget("hg_od_trail_" .. w .. "x" .. h, w, h)
		trailW, trailH, fresh = w, h, nil
		BEHIND:SetTexture("$basetexture", trail)
	end

	render.UpdateScreenEffectTexture()
	cam.Start2D()
	local liquid = clamp(k * 1.15 + 0.12 * hi, 0, 1)
	if liquid > 0.02 then Liquid(w, h, liquid, t, breath) end

	-- what was there before stays, and falls away backwards
	if fresh and k > 0.04 then
		local stay = exp(-ft / (0.05 + 0.42 * k * (0.6 + 0.4 * nod)))
		local grow = 1 + (0.5 + 0.9 * beat) * k * ft
		local turn = 6 * k * sin(t * 0.37) * ft
		local tint = HSVToColor((t * 14) % 360, 0.16 * (1 - cold) + 0.05, 1)
		Rect(BEHIND, w * (1 - grow) / 2, h * (1 - grow) / 2 + 9 * k * k * ft, w * grow, h * grow, tint.r, tint.g, tint.b, 255 * clamp(stay * 0.94, 0, 0.93), turn)
	end
	render.CopyRenderTargetToTexture(trail)
	fresh = true

	-- seeing double, each eye with a colour of its own
	local off = (0.004 + 0.019 * k * (0.6 + 0.4 * sin(t * 0.7)) + 0.008 * beat) * w * min(k * 3, 1)
	if k > 0.05 then
		local ox, oy = cos(t * 0.52) * off, sin(t * 0.71) * off * 0.6
		local z = max(0.012 * k * w, abs(ox), abs(oy)) + 2 -- (never so far aside that its edge comes into the picture)
		Rect(SPLIT, ox - z, oy - z, w + 2 * z, h + 2 * z, 255, 70, 90, 38 * k + 30 * beat)
		Rect(SPLIT, -ox - z, -oy - z, w + 2 * z, h + 2 * z, 40, 150, 255, 38 * k + 30 * beat)
		-- (the light that puts in is taken out again)
		surface.SetDrawColor(0, 0, 0, 26 * k)
		surface.DrawRect(0, 0, w, h)
	end

	-- lids: half shut, sinking with the head; blinks that take too long
	local blink = sin(clamp(((t * 0.21) % 1) / 0.13, 0, 1) * pi) ^ 2
	local want = clamp(k * (0.12 + 0.62 * nod) + 0.16 * hi * nod + 0.7 * blink * k - 0.6 * caught * k, 0, 0.94)
	lids = lids + (want - lids) * (1 - exp(-ft * (want < lids and 9 or 4)))

	-- shapes float where it is dark
	local dark = Smooth((k - 0.2) / 0.5) * (0.35 + 0.65 * lids)
	if dark > 0.02 and not GLOW:IsError() then
		for _, q in ipairs(SHAPES) do
			local x = w * (0.5 + (q.r + 0.12 * sin(t * q.w * 1.7)) * cos(q.a + t * q.w))
			local y = h * (0.5 + (q.r + 0.1) * sin(q.a * 1.3 + t * q.w * 0.8))
			local big = h * q.big * (1 + 0.25 * sin(t * 0.6 + q.a) + 0.3 * beat)
			local c = HSVToColor((q.hue + t * 9) % 360, 0.75, 1)
			Rect(GLOW, x - big, y - big * 0.7, big * 2, big * 1.4, c.r, c.g, c.b, 62 * dark, (q.a * 57 + t * 11) % 360)
		end
	end
	-- pinpoint pupils
	local close = Smooth((k - 0.06) / 0.85)
	if close > 0.01 and not TUNNEL:IsError() then
		local size = Lerp(close, 2.3, 0.94) - 0.09 * beat - 0.1 * breath * close
		-- (whole pixels, and what is drawn round it only touches it: where the two overlapped there was a line)
		local tw, th = math.floor(w * size), math.floor(max(h * size * 1.12, w * size * 0.6))
		local x, y = math.floor((w - tw) / 2 + sin(t * 0.8) * 26 * k), math.floor((h - th) / 2 + cos(t * 0.63) * 20 * k)
		local a = 255 * min(close * 1.7, 1)
		Rect(TUNNEL, x, y, tw, th, 5, 2, 7, a)
		-- (what it does not cover)
		surface.SetDrawColor(5, 2, 7, a)
		if y > 0 then surface.DrawRect(0, 0, w, y) end
		if y + th < h then surface.DrawRect(0, y + th, w, h - y - th) end
		local top, bottom = max(y, 0), min(y + th, h)
		if x > 0 then surface.DrawRect(0, top, x, bottom - top) end
		if x + tw < w then surface.DrawRect(x + tw, top, w - x - tw, bottom - top) end
	end
	-- and the light at the end of it
	local gone = Smooth((k - 0.66) / 0.3)
	if gone > 0.01 and not GLOW:IsError() then
		local big = h * (0.4 + 0.5 * gone + 0.08 * sin(t * 1.3) + 0.1 * beat)
		Rect(GLOW, w / 2 - big, h * 0.47 - big, big * 2, big * 2, 255, 244, 222, 190 * gone * (0.75 + 0.25 * breath))
		Rect(GLOW, w / 2 - big * 0.4, h * 0.47 - big * 0.4, big * 0.8, big * 0.8, 255, 255, 250, 210 * gone)
	end
	if lids > 0.01 and not LID:IsError() then
		local lh = h * 0.95
		local y = -0.78 * lh + lids * 0.74 * h
		-- (the last row of the picture runs over into its first one: a thin line right across the screen)
		local rim = math.ceil(lh / 128) + 1
		render.SetScissorRect(0, 0, w, max(y + lh - rim, 0), true)
		Rect(LID, -w * 0.04, y, w * 1.08, lh, 9, 3, 4, 255)
		render.SetScissorRect(0, 0, 0, 0, false)
		if y > 0 then surface.SetDrawColor(9, 3, 4, 255) surface.DrawRect(0, 0, w, y + 1) end
		local y2 = h - (0.22 * lh) - lids * 0.36 * h
		render.SetScissorRect(0, y2 + rim, w, h, true)
		Rect(LID, -w * 0.04, y2, w * 1.08, lh, 9, 3, 4, 255, 180)
		render.SetScissorRect(0, 0, 0, 0, false)
	end
	cam.End2D()
end)

hook.Add("ShutDown", "hg_overdose", Stop)
hook.Add("OnReloaded", "hg_overdose", Stop)

concommand.Add("overdose_screen_test", function(_, _, args)
	if args[1] == "off" then test = nil return end
	test, testUntil = clamp(tonumber(args[1]) or 0.6, 0, 1), CurTime() + (tonumber(args[2]) or 20)
end)