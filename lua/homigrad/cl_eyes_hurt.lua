-- What it is like to have gas or acid in your own eyes (sh_eyes_hurt.lua says how bad it is).
--   the hit      white, with the muzzle flash burnt into the middle of it: that spot stays,
--                goes green, then violet, and drifts along with the eyes
--   shut         the lids are squeezed together and only tear open for a moment. What there is
--                to see then swims in water: streaks of it run down, lights burst into stars,
--                each eye sees its own picture
--   it passes    longer and longer looks, less and less water
-- With acid everything goes the same way, only red, and it does not pass: afterwards the eyes
-- open again, but what is left is light and dark behind a red cloud, until the next life.
-- Meanwhile it is loud in there: the blood, the hissing, their own heart.

hg = hg or {}
hg.EyesHurt = hg.EyesHurt or {}
local E = hg.EyesHurt

local sin, cos, clamp, min, max, exp, abs, floor = math.sin, math.cos, math.Clamp, math.min, math.max, math.exp, math.abs, math.floor
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local WATER = CreateMaterial("hg_eyes_picture", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$ignorez"] = 1, ["$vertexcolor"] = 1 })
local SPLIT = CreateMaterial("hg_eyes_split", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$additive"] = 1, ["$ignorez"] = 1 })
local LID, GLOW = Material("fractured/od/lid"), Material("fractured/od/soft_add")
local BLUR = Material("pp/blurscreen")

local st = { lids = 0, from = 0, peek = 0, nextPeek = 0 }

-- water over the eye: it bulges in slow waves, and thick drops of it run down
local GX, GY = 26, 14
local px, py, pu, pv, at = {}, {}, {}, {}, Vector()
local drops = {}
for i = 1, 6 do drops[i] = { x = (i - 0.5) / 6 + math.Rand(-0.06, 0.06), r = math.Rand(0.035, 0.075), v = math.Rand(0.09, 0.2), o = math.Rand(0, 1) } end
local function Water(w, h, k, t)
	local n = 0
	for j = 0, GY do
		local v = j / GY
		for i = 0, GX do
			local u = i / GX
			local x = u + k * (0.011 * sin(v * 7 + t * 1.6) + 0.006 * sin(v * 17 - t * 2.3 + u * 6))
			local y = v + k * (0.012 * sin(u * 6 + t * 1.2) + 0.006 * sin(u * 15 + t * 1.9))
			for d = 1, #drops do
				local q = drops[d]
				local dy = v - ((t * q.v + q.o) % 1.5 - 0.25)
				local dx = u - q.x - 0.012 * sin(v * 9 + d)
				-- a fat end below, a tail above it
				local s = exp(-(dx * dx) / (q.r * q.r)) * (dy > 0 and exp(-(dy * dy) / 0.004) or exp(dy * 4))
				x = x - dx * s * k * 0.85
				y = y - s * k * 0.05
			end
			n = n + 1
			px[n], py[n], pu[n], pv[n] = u * w, v * h, clamp(x, 0.002, 0.998), clamp(y, 0.002, 0.998)
		end
	end
	render.SetMaterial(WATER)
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

local function Stop()
	st.lids, st.began = 0, nil
end

hook.Add("RenderScreenspaceEffects", "hg_eyes_hurt", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not E.K then return end
	local k = ply:Alive() and E.Sight(ply) or 0
	if k < 0.01 then if st.began then Stop() end return end
	-- (blind for good: how much of the first agony is left)
	local blind = E.Blind(ply)
	local agony = blind and E.K(ply) or 1
	local org = ply.organism
	if istable(org) and org.otrub then return end
	local now, ft = CurTime(), min(FrameTime(), 0.1)
	local began = ply:GetNWFloat("hgEyesAt", 0)
	local acid = E.Kind(ply) == E.ACID
	if st.began ~= began then
		st.began, st.nextPeek, st.peek, st.sx, st.sy = began, began + 1.1, 0, 0.5, 0.47
		if system.HasFocus() then surface.PlaySound("weapons/flashbang/flashbang_explode1.wav") end
	end
	local t = now - began

	-- they tear open now and then, for longer the better it gets
	if now > st.nextPeek then
		local long = Lerp(k, 1.7, 0.42)
		st.peek = now + long
		st.nextPeek = st.peek + Lerp(k, 0.16, 1.05) * math.Rand(0.7, 1.35)
	end
	local open = now < st.peek
	local want = open and 0.34 * k or Lerp(Smooth(k * 1.6), 0.25, 1)
	want = want + 0.05 * k * sin(now * 23) * agony
	if blind then want = Lerp(agony, 0.16 + 0.03 * sin(now * 0.7), want) end
	if t < 0.09 then want = 0 end
	st.lids = st.lids + (want - st.lids) * (1 - exp(-ft * (want > st.lids and 17 or 8)))

	local w, h = ScrW(), ScrH()
	local hit = exp(-t * 2.6) * k
	MOD["$pp_colour_addr"] = (acid and 0.2 or 0.075) * k + 0.5 * hit
	MOD["$pp_colour_addg"] = (acid and 0.01 or 0.05) * k + 0.48 * hit
	MOD["$pp_colour_addb"] = 0.4 * hit
	MOD["$pp_colour_colour"] = 1 - 0.55 * k
	MOD["$pp_colour_contrast"] = 1 + 0.06 * k + 1.2 * hit
	MOD["$pp_colour_brightness"] = -0.05 * k + 0.22 * hit
	DrawColorModify(MOD)
	-- all light hurts
	DrawBloom(0.62, 1.1 * k, 14, 8, 1, 1, 1, 0.95, acid and 0.6 or 0.85)

	render.UpdateScreenEffectTexture()
	cam.Start2D()
	Water(w, h, clamp(k * 1.35, 0, 1), now)
	surface.SetMaterial(BLUR)
	surface.SetDrawColor(255, 255, 255, 255)
	for i = 1, 2 do
		BLUR:SetFloat("$blur", (2.2 + 5.5 * k) * i / 2)
		BLUR:Recompute()
		render.UpdateScreenEffectTexture()
		surface.DrawTexturedRect(0, 0, w, h)
	end
	-- each eye for itself
	render.UpdateScreenEffectTexture()
	if blind then
		-- nothing has an outline any more
		surface.SetMaterial(BLUR)
		surface.SetDrawColor(255, 255, 255, 255)
		for i = 1, 3 do
			BLUR:SetFloat("$blur", 5 + 6 * i)
			BLUR:Recompute()
			render.UpdateScreenEffectTexture()
			surface.DrawTexturedRect(0, 0, w, h)
		end
		surface.SetDrawColor(26, 4, 3, 205)
		surface.DrawRect(0, 0, w, h)
		if not GLOW:IsError() then
			-- what the acid left on the eyes: clouds that swim along with them
			for i = 1, 5 do
				local s = h * (0.42 + 0.13 * sin(i * 2.7))
				local x = w * (0.5 + 0.42 * sin(i * 1.9 + now * 0.11 * (1 + i * 0.13)))
				local y = h * (0.5 + 0.36 * cos(i * 2.6 + now * 0.09))
				Rect(GLOW, x - s, y - s * 0.75, s * 2, s * 1.5, 112, 22 + 4 * i, 16, 60 + 14 * sin(now * 0.8 + i), i * 50 + now * 2)
			end
		end
		render.UpdateScreenEffectTexture()
	end
	local ox, oy = w * 0.024 * k * (1 + 0.5 * sin(now * 1.3)), h * 0.013 * k * sin(now * 0.9)
	Rect(SPLIT, ox, oy, w, h, 255, 190, 140, 78 * k)
	Rect(SPLIT, -ox, -oy, w, h, 120, 190, 255, 78 * k)
	surface.SetDrawColor(0, 0, 0, 96 * k)
	surface.DrawRect(0, 0, w, h)

	-- the flash, burnt in
	if not GLOW:IsError() then
		local stay = exp(-t * 0.22) * min(k * 1.4, 1) * agony
		st.sx = st.sx + (0.5 + 0.05 * sin(now * 0.8) - st.sx) * ft * 2
		st.sy = st.sy + (0.47 + 0.05 * cos(now * 0.65) - st.sy) * ft * 2
		local big = h * (0.34 + 0.2 * hit)
		local turn = Smooth(t / 1.4)
		local late = Smooth((t - 3) / 3)
		local r, g, b = Lerp(late, Lerp(turn, 255, 90), 170), Lerp(late, Lerp(turn, 250, 255), 70), Lerp(late, Lerp(turn, 225, 120), 255)
		for i = 1, 3 do
			local s = big * (1.5 - 0.4 * i)
			Rect(GLOW, w * st.sx - s + 9 * sin(i * 2), h * st.sy - s * 0.8, s * 2, s * 1.6, r, g, b, 120 * stay * (0.8 + 0.2 * sin(now * 9 + i)), i * 40)
		end
		-- red behind the lids, with the pulse
		local beat = 0.6 + 0.4 * max(sin(now * 7.5), 0) ^ 3
		local dark = Smooth((st.lids - 0.35) / 0.5)
		if dark > 0 and agony > 0.05 then Rect(GLOW, -w * 0.3, -h * 0.3, w * 1.6, h * 1.6, acid and 190 or 130, acid and 14 or 38, 16, 120 * dark * beat) end
	end
	if not LID:IsError() and st.lids > 0.01 then
		local r, g, b = acid and 34 or 22, 5, 4
		local lh = h * 1.02
		-- the two of them meet a little below the middle
		local y = -lh + 0.14 * h + st.lids * 0.72 * h
		Rect(LID, -w * 0.05, y, w * 1.1, lh, r, g, b, 252)
		if y > 0 then surface.SetDrawColor(r, g, b, 252) surface.DrawRect(0, 0, w, y + 1) end
		local y2 = h - 0.12 * h - st.lids * 0.6 * h
		-- (its last row wraps round to a thin line)
		render.SetScissorRect(0, y2 + 4, w, h, true)
		Rect(LID, -w * 0.05, y2, w * 1.1, lh, r, g, b, 252, 180)
		render.SetScissorRect(0, 0, 0, 0, false)
	end
	if blind and agony < 1 then
		-- hardly more than whether it is day or night
		surface.SetDrawColor(9, 1, 1, 236 * (1 - agony))
		surface.DrawRect(0, 0, w, h)
		if not GLOW:IsError() then
			for i = 1, 4 do
				local s = h * (0.4 + 0.12 * sin(i * 2.7))
				Rect(GLOW, w * (0.5 + 0.42 * sin(i * 1.9 + now * 0.1 * (1 + i * 0.13))) - s, h * (0.5 + 0.36 * cos(i * 2.6 + now * 0.09)) - s * 0.75, s * 2, s * 1.5, 78, 10, 8, (34 + 12 * sin(now * 0.8 + i)) * (1 - agony), i * 50 + now * 2)
			end
		end
	end
	if hit > 0.03 then
		surface.SetDrawColor(255, 252, 240, 255 * min(hit * 1.25, 1))
		surface.DrawRect(0, 0, w, h)
	end
	cam.End2D()
end)

-- acid: what is running down their face runs over the picture as well, and it is loud
local loop, nextBlood, nextBeat = nil, 0, 0
hook.Add("Think", "hg_eyes_acid", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not E.Blind then return end
	local org = ply.organism
	local on = ply:Alive() and E.Blind(ply) and not (istable(org) and org.otrub)
	if not on then
		if loop then loop:FadeOut(0.4) loop = nil end
		nextBlood = 0
		return
	end
	local now, k = CurTime(), E.K(ply)
	if not loop then
		loop = CreateSound(ply, "fractured/acid/inside.wav")
		loop:SetSoundLevel(0)
		loop:PlayEx(0.05, 100)
	end
	loop:ChangeVolume(0.14 + 0.86 * k, 0.2)
	loop:ChangePitch(92 + 14 * k + 3 * sin(now * 1.7), 0.2)
	if now > nextBlood then
		nextBlood = now + (k > 0.3 and math.Rand(2.5, 4) or math.Rand(9, 14))
		if hg.ScreenBlood then hg.ScreenBlood(k > 0.3 and 0.9 or 0.45) end
	end
	if k > 0.1 and now > nextBeat then
		nextBeat = now + 0.44
		ply:EmitSound("heartbeat/heartbeat_single.wav", 0, 112, 0.55 + 0.45 * k, CHAN_STATIC)
	end
end)

-- the head is thrown about, the view with it
hook.Add("PostHGCalcView", "hg_eyes_hurt", function(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles or not E.K then return end
	local k = E.K(ply)
	if k < 0.01 then return end
	local t = CurTime()
	local a = view.angles
	view.angles = Angle(clamp(a.p + k * (9 + 4 * sin(t * 2.1) + 1.2 * sin(t * 5.3)), -89, 89), a.y + k * (4.5 * sin(t * 1.7) + 1.5 * sin(t * 4.1)), a.r + k * (6 * sin(t * 1.35) + 2 * sin(t * 3.6)))
end)