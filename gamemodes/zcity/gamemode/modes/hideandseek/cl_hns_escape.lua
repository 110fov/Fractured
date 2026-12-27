local MODE = MODE

-- Hide and seek, what is seen of the second half (sv_hns_escape.lua): where the crate comes
-- down, the areas to get out by, getting out, and the police coming for the seekers.

local K = hg.Kit
local clamp, sin, cos, max, min, floor = math.Clamp, math.sin, math.cos, math.max, math.min, math.floor
local MID = TEXT_ALIGN_CENTER
local UP = Vector(0, 0, 1)
local CHALK, GREEN, RED = Color(232, 228, 218), Color(98, 178, 104), Color(205, 48, 40)
local function U(n) return floor(n * ScrH() / 1080) end
local function A(c, a) return Color(c.r, c.g, c.b, a) end
local function Seeker() return MODE.HNSRole and MODE.HNSRole() ~= 0 end

local S = MODE.HNSOutUI or {}
MODE.HNSOutUI = S

local function Open() return MODE.HNSActive() and zb.ROUND_STATE == 1 and GetGlobalFloat("hns_out_end", 0) > 0 end
local function Areas()
	local t = {}
	for i = 1, 3 do local v = GetGlobalVector("hns_out_" .. i) if v and v ~= vector_origin then t[#t + 1] = v end end
	return t
end

net.Receive("hns_out", function()
	local kind = net.ReadUInt(2)
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if kind == 1 then
		if MODE.HNSNewEnding then MODE.HNSNewEnding() end
		S.rings, S.openAt = {}, RealTime()
		if Seeker() then
			MODE.HNSPopup("The time is up", "They are getting out", "Find the white circles and keep them away.", RED, "ambient/alarms/warningbell1.wav")
		else
			MODE.HNSPopup("The time is up", "Get out", "Go to a circle and stay in it.", GREEN, "ambient/alarms/warningbell1.wav")
		end
	elseif kind == 2 then
		local name, ply = net.ReadString(), net.ReadEntity()
		if ply == lp then S.gone = RealTime() surface.PlaySound("doors/door_metal_medium_open1.wav")
		else MODE.HNSPopup("A hider got away", name, "Out of here.", GREEN, "doors/door_metal_medium_open1.wav") end
	elseif kind == 3 then
		S.drop = { at = net.ReadVector(), since = RealTime() }
		MODE.HNSPopup("For the hiders", "Supply drop", "Something to fight back with. Kick it open.", GREEN, "buttons/button17.wav")
	end
end)

---------------------------------------------------------------------------
-- the circles on the floor
---------------------------------------------------------------------------
local paint = CreateMaterial("frac_hns_paint", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1 })
local SEG = 84
local function Ring(at)
	S.rings = S.rings or {}
	local key = tostring(at)
	local r = S.rings[key]
	if r then return r end
	r = { at = Vector(at), z = {}, since = RealTime() }
	for i = 0, SEG do
		local n = i / SEG * math.pi * 2
		local d, z = Vector(sin(n), cos(n), 0), {}
		for j, rad in ipairs({ MODE.HNS_OUT_R, MODE.HNS_OUT_R - 24 }) do
			local p = at + d * rad
			local tr = util.TraceLine({ start = p + UP * 40, endpos = p - UP * 60, mask = MASK_SOLID_BRUSHONLY })
			z[j] = not tr.StartSolid and tr.Hit and tr.HitPos.z + 0.6 or at.z + 0.6
		end
		r.z[i] = { d, z[1], z[2] }
	end
	S.rings[key] = r
	return r
end
local function Band(rg, r1, r2, to, r, g, b, a, seed, rough)
	local n = math.ceil(to * SEG)
	if n <= 0 then return end
	mesh.Begin(MATERIAL_QUADS, n)
	for i = 0, n - 1 do
		local p, q = rg.z[i % SEG], rg.z[(i + 1) % SEG]
		local w0, w1 = (K.Hash(i, seed) - 0.5) * rough, (K.Hash(i + 1, seed) - 0.5) * rough
		local al = a * (0.72 + 0.28 * K.Hash(i, seed + 5))
		local function V(e, rad, wob)
			local o = rg.at + e[1] * (rad + wob)
			mesh.Position(Vector(o.x, o.y, Lerp(clamp((MODE.HNS_OUT_R - rad) / 24, 0, 1), e[2], e[3])))
			mesh.Color(r, g, b, al)
			mesh.AdvanceVertex()
		end
		V(p, r1, w0) V(q, r1, w1) V(q, r2, w1) V(p, r2, w0)
	end
	mesh.End()
end
hook.Add("PostDrawTranslucentRenderables", "HNS_Areas", function(depth, sky)
	if depth or sky or not Open() or S.fin then return end
	local eye, fill = EyePos(), LocalPlayer():Alive() and LocalPlayer():GetNWFloat("hns_out", 0) or 0
	S.fill = math.Approach(S.fill or 0, fill, RealFrameTime() * max(math.abs((S.fill or 0) - fill) * 5, 0.02))
	render.SetMaterial(paint)
	for _, at in ipairs(Areas()) do
		if eye:DistToSqr(at) < 5000 * 5000 then
			local rg = Ring(at)
			local lit = render.GetLightColor(at + UP * 20)
			local l = clamp((lit.x + lit.y + lit.z) / 3 * 1.6 + 0.3, 0.42, 1)
			local on = K.InOut(clamp((RealTime() - rg.since) / 1.1, 0, 1))
			local R = MODE.HNS_OUT_R
			Band(rg, R, R - 3.4, on, 226 * l, 222 * l, 210 * l, 225, 3, 1.1)
			Band(rg, R - 20.5, R - 22, on, 226 * l, 222 * l, 210 * l, 150, 9, 0.8)
			if S.fill > 0.004 and eye:DistToSqr(at) < (R + 120) ^ 2 then
				local c = LocalPlayer():GetNWBool("hns_out_held") and RED or GREEN
				Band(rg, R - 5.4, R - 18.5, S.fill, c.r * max(l, 0.6), c.g * max(l, 0.6), c.b * max(l, 0.6), 235, 14, 1.6)
			end
			cam.Start3D2D(at + UP * 0.9, Angle(0, EyeAngles().y - 90, 0), 0.24)
				draw.SimpleText("OUT", "HNS_PopName", 0, 0, Color(226 * l, 222 * l, 210 * l, 200 * on), MID, MID)
			cam.End3D2D()
			render.SetMaterial(paint)
		end
	end
end)

---------------------------------------------------------------------------
-- where they are, for whoever has to get there
---------------------------------------------------------------------------
local function Spot(pos, w, h)
	local m, s = U(74), pos:ToScreen()
	local x, y = s.x, s.y
	local fwd = (pos - EyePos()):Dot(EyeAngles():Forward()) > 0
	if fwd and x > m and x < w - m and y > m and y < h - m then return x, y end
	local dx, dy = x - w / 2, y - h / 2
	if not fwd then dx, dy = -dx, math.abs(dy) end
	if dx == 0 and dy == 0 then dy = 1 end
	local k = min((w / 2 - m) / max(math.abs(dx), 1), (h / 2 - m) / max(math.abs(dy), 1))
	return w / 2 + dx * k, h / 2 + dy * k, math.atan2(dy, dx)
end
local function Marker(pos, label, c, a, w, h)
	local x, y, way = Spot(pos, w, h)
	a = a * clamp(math.sqrt((x - w / 2) ^ 2 + (y - h / 2) ^ 2) / U(170), 0.3, 1)
	local r = U(17)
	K.Glow(x, y, r * 2.4, r * 2.4, 0, 0, 0, 170 * a)
	K.Disc(x, y, r, c.r * 0.55, c.g * 0.55, c.b * 0.55, 235 * a)
	K.Disc(x, y, r - U(3), 20, 19, 18, 235 * a)
	K.Disc(x, y, U(5), c.r, c.g, c.b, 255 * a)
	if way then
		local fx, fy = cos(way), sin(way)
		draw.NoTexture()
		surface.SetDrawColor(c.r, c.g, c.b, 255 * a)
		surface.DrawPoly({ { x = x + fx * (r + U(14)), y = y + fy * (r + U(14)) }, { x = x + fx * (r + 2) - fy * U(8), y = y + fy * (r + 2) + fx * U(8) }, { x = x + fx * (r + 2) + fy * U(8), y = y + fy * (r + 2) - fx * U(8) } })
	end
	K.Text(label .. "  " .. max(math.Round(EyePos():Distance(pos) / 52.5), 0) .. " m", "HNS_Small", x, y + r + U(14), A(CHALK, 235 * a), MID, MID)
end

hook.Add("HUDPaint", "HNS_Out", function()
	local lp = LocalPlayer()
	if not IsValid(lp) or not MODE.HNSActive() or zb.ROUND_STATE ~= 1 or S.fin or not lp:Alive() or Seeker() then return end
	local w, h = ScrW(), ScrH()
	local d = S.drop
	if d then
		local age = RealTime() - d.since
		if age > 70 or (age > 16 and lp:GetPos():DistToSqr(d.at) < 120 * 120) then S.drop = nil
		else Marker(d.at + UP * 40, "Supply drop", GREEN, clamp(age / 0.5, 0, 1) * clamp(70 - age, 0, 1), w, h) end
	end
	if not Open() or S.gone then return end
	local k = lp:GetNWFloat("hns_out", 0)
	if k <= 0 then
		for _, at in ipairs(Areas()) do Marker(at + UP * 50, "Out", CHALK, 1, w, h) end
		return
	end
	-- standing in one
	local held = lp:GetNWBool("hns_out_held")
	local c = held and RED or GREEN
	S.bar = math.Approach(S.bar or k, k, RealFrameTime() * max(math.abs((S.bar or k) - k) * 6, 0.02))
	local bw, bh, y = U(420), U(20), h * 0.71
	local shake = held and sin(RealTime() * 40) * U(2) or 0
	K.Stroke(w / 2 - bw / 2 - U(26) + shake, y - U(50), bw + U(52), U(92), 1, 14, 13, 12, 225)
	K.Text(held and "A seeker is in here with you" or "Stay in the circle", "HNS_PopName", w / 2 + shake, y - U(20), CHALK, MID, MID)
	K.Stroke(w / 2 - bw / 2 + shake, y + U(8), bw, bh, 1, 48, 46, 43, 255)
	K.Stroke(w / 2 - bw / 2 + shake, y + U(8), bw, bh, S.bar, c.r, c.g, c.b, 255)
end)

---------------------------------------------------------------------------
-- the police. Everybody left got out, and this is what the seekers get
---------------------------------------------------------------------------
local LEN = 11.5
local COPS = { "male_01", "male_03", "male_05", "male_08", "male_04_2", "male_07_2" }
local CAR, WHEEL = "models/gta5/vehicles/police/chassis.mdl", "models/gta5/vehicles/police/wheel.mdl"
local RIFLE, PUMP = "models/weapons/w_rif_m4a1.mdl", "models/weapons/w_shot_m3super90.mdl"
local GLOW = Material("sprites/light_glow02_add")
local FLASH = Material("effects/muzzleflash2")
local TRACE = Material("effects/spark")
local CARS, RUN, STOP, FIRE, CEASE = 1.9, 3.0, 4.7, 5.6, 8.7

local function Prop(f, mdl)
	if not mdl or mdl == "" or not file.Exists(mdl, "GAME") then return end
	util.PrecacheModel(mdl)
	local e = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
	if not IsValid(e) then return end
	f.all[#f.all + 1] = e
	return e
end
local function Hold(f, who, mdl)
	local g = Prop(f, mdl)
	if not g then return end
	if not g:LookupBone("ValveBiped.Bip01_R_Hand") then
		-- this one does not know where a hand is: stood up in the fist by its longest side
		local n = who:LookupAttachment("anim_attachment_RH")
		if not n or n <= 0 then g:SetNoDraw(true) return end
		local a, b = g:GetModelBounds()
		local size, mid = b - a, (a + b) / 2
		local ang = size.x >= size.y and size.x >= size.z and Angle(-90, 0, 0) or size.y > size.z and Angle(0, 0, 90) or Angle(0, 0, 0)
		local long = max(size.x, size.y, size.z)
		mid:Rotate(ang)
		g:SetParent(who, n)
		g:SetLocalAngles(ang)
		g:SetLocalPos(UP * long * 0.32 - mid)
		return g
	end
	g:SetParent(who)
	g:AddEffects(EF_BONEMERGE)
	return g
end
local function Act(e, ...)
	for _, n in ipairs({ ... }) do
		local q = e:LookupSequence(n)
		if q and q >= 0 then
			if e.hnsSeq ~= n then e.hnsSeq = n e:ResetSequence(q) e:SetCycle(e.hnsPhase or 0) end
			return
		end
	end
end
local function Close(f)
	for _, e in ipairs(f.all) do if IsValid(e) then e:Remove() end end
	if S.siren then S.siren:Stop() S.siren = nil end
	if S.fin == f then S.fin = nil end
end
local function Floor(p) local t = util.TraceLine({ start = p + UP * 45, endpos = p - UP * 90, mask = MASK_SOLID_BRUSHONLY }) return t.Hit and not t.StartSolid and t.HitPos or p end

net.Receive("hns_finale", function()
	if S.fin then Close(S.fin) end
	local f = { start = net.ReadFloat(), at = net.ReadVector(), yaw = net.ReadFloat(), room = net.ReadFloat(), all = {}, bad = {}, cops = {}, cars = {}, shots = {}, hits = {} }
	f.f = Angle(0, f.yaw, 0):Forward()
	f.r = Angle(0, f.yaw, 0):Right()
	f.far = clamp(f.room - 70, 110, 400)
	for i = 1, net.ReadUInt(4) do
		local p, gun = net.ReadEntity(), net.ReadString()
		if IsValid(p) then
			local e = Prop(f, p:GetModel())
			if e then
				local row, s = floor(i / 2), i % 2 == 0 and 1 or -1
				local pos = Floor(f.at + f.r * (i == 1 and 0 or s * (22 + 26 * row)) - f.f * (i == 1 and 0 or 16 * row + 8))
				e:SetSkin(p:GetSkin() or 0)
				for b = 0, p:GetNumBodyGroups() - 1 do e:SetBodygroup(b, p:GetBodygroup(b)) end
				-- (a model of ours does not tell what was put on it: kept for the body)
				e.hnsSub = {}
				for m = 0, 31 do e.hnsSub[m] = p:GetSubMaterial(m) or "" e:SetSubMaterial(m, e.hnsSub[m]) end
				local col = p:GetPlayerColor()
				e:SetNWVector("PlayerColor", col)
				e.GetPlayerColor = function() return col end
				e.hnsPhase = math.Rand(0, 1)
				e:SetPos(pos)
				e:SetAngles(Angle(0, f.yaw + math.Rand(-50, 50), 0))
				Act(e, "idle_melee", "idle_all_angry", "idle_all_01")
				f.bad[#f.bad + 1] = { e = e, pos = pos, gun = Hold(f, e, gun), dies = FIRE + 0.35 + (i == 1 and 0 or 0.35 * i + math.Rand(0, 0.3)), yaw = f.yaw + math.Rand(-50, 50) }
			end
		end
	end
	local n = 5
	for i = 1, n do
		local e = Prop(f, "models/monolithservers/mpd/" .. COPS[(i - 1) % #COPS + 1] .. ".mdl") or Prop(f, "models/player/police.mdl")
		if e then
			local to = Floor(f.at + f.f * (f.far + (i % 2) * 22) + f.r * ((i - 3) * 38))
			local from = Floor(f.at + f.f * (f.far + 130) + f.r * ((i - 3) * 78))
			local v = Vector(10 / 255, 10 / 255, 100 / 255)
			e:SetNWVector("PlayerColor", v)
			e.GetPlayerColor = function() return v end
			e.hnsPhase = math.Rand(0, 1)
			e:SetPos(from)
			e:SetNoDraw(true)
			f.cops[i] = { e = e, from = from, to = to, gun = Hold(f, e, i == 3 and PUMP or RIFLE), pump = i == 3, late = math.abs(i - 3) * 0.13, next = FIRE + i * 0.06 }
		end
	end
	-- the cars, if there is room for them
	if f.room > 380 then
		for i = 1, 2 do
			local s = i == 1 and -1 or 1
			local e = Prop(f, CAR)
			if e then
				local to = Floor(f.at + f.f * (f.far + 170) + f.r * (s * 125))
				local c = { e = e, to = to, from = to + f.f * 700 + f.r * (s * 90), yaw = f.yaw + 180 + s * 38, wheels = {} }
				for _, o in ipairs({ Vector(75, 38, -5), Vector(75, -38, -5), Vector(-60, 38, -5), Vector(-60, -38, -5) }) do
					local wh = Prop(f, WHEEL)
					if wh then c.wheels[#c.wheels + 1] = { wh, o } end
				end
				f.cars[#f.cars + 1] = c
			end
		end
	end
	S.fin = f
	if hg.RoundMusic then hg.RoundMusic.Duck(0.4, LEN) end
	S.siren = CreateSound(LocalPlayer(), "snd_jack_hmcd_policesiren.wav")
	if S.siren then S.siren:PlayEx(0.05, 100) S.siren:ChangeVolume(0.42, 2.2) end
end)

local function Ease(k) k = clamp(k, 0, 1) return k * k * (3 - 2 * k) end
local function Once(f, key, fn) if not f.hits[key] then f.hits[key] = true fn() end end

local function Chest(e)
	local b = e:LookupBone("ValveBiped.Bip01_Spine2")
	local m = b and e:GetBoneMatrix(b)
	return m and m:GetTranslation() or e:GetPos() + UP * 48
end
local function Drop(f, b, i)
	b.dead = true
	local e = b.e
	e:SetupBones()
	local rag = ClientsideRagdoll(e:GetModel(), RENDERGROUP_OPAQUE)
	e:SetNoDraw(true)
	if IsValid(b.gun) then b.gun:SetNoDraw(true) end
	if IsValid(rag) then
		f.all[#f.all + 1] = rag
		b.rag = rag
		rag:SetNoDraw(false)
		rag:DrawShadow(true)
		rag:SetSkin(e:GetSkin() or 0)
		for g = 0, e:GetNumBodyGroups() - 1 do rag:SetBodygroup(g, e:GetBodygroup(g)) end
		-- (what is set before it was drawn once does not stay)
		local function Wear()
			if not IsValid(rag) or not IsValid(e) then return end
			for m = 0, 31 do rag:SetSubMaterial(m, e.hnsSub[m]) end
		end
		Wear()
		for _, w in ipairs({ 0, 0.02, 0.1 }) do timer.Simple(w, Wear) end
		local col = e:GetNWVector("PlayerColor")
		rag:SetNWVector("PlayerColor", col)
		rag.GetPlayerColor = function() return col end
		for q = 0, rag:GetPhysicsObjectCount() - 1 do
			local ph = rag:GetPhysicsObjectNum(q)
			local bone = rag:TranslatePhysBoneToBone(q)
			local m = bone and bone >= 0 and e:GetBoneMatrix(bone)
			if IsValid(ph) and m then ph:SetPos(m:GetTranslation(), true) ph:SetAngles(m:GetAngles()) ph:Wake() end
			if IsValid(ph) then ph:SetVelocity(-f.f * math.Rand(120, 210) + f.r * math.Rand(-50, 50) + UP * math.Rand(10, 60)) end
		end
	end
	sound.Play("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", b.e:GetPos(), 80, 95)
end

hook.Add("Think", "HNS_Finale", function()
	local f = S.fin
	if not f then return end
	local t = CurTime() - f.start
	if t > LEN + 1.5 or not MODE.HNSActive() then Close(f) return end
	if t > CEASE + 0.6 and S.siren and not f.low then f.low = true S.siren:ChangeVolume(0.12, 1.6) end
	if t > LEN - 0.4 and S.siren then S.siren:ChangeVolume(0, 0.6) end
	local dt = min(FrameTime(), 0.1)
	-- the seekers look for somebody who is not there any more, then towards the noise
	for i, b in ipairs(f.bad) do
		local e = b.e
		if not b.dead and IsValid(e) then
			local seen = Ease((t - CARS - i * 0.12) / 0.5)
			local yaw = math.ApproachAngle(0, math.AngleDifference(f.yaw, b.yaw), 360) * seen + b.yaw + sin(t * 0.8 + i) * 14 * (1 - seen)
			local pos = b.pos
			-- the one in front goes for them all the same
			if i == 1 and t > STOP + 0.2 then
				Act(e, "run_melee", "run_all_01")
				e:SetPoseParameter("move_x", 1)
				pos = Floor(b.pos + f.f * min((t - STOP - 0.2) * 95, f.far - 120))
			elseif i % 3 == 0 and t > STOP then
				b.up = Ease((t - STOP) / 0.5)
			end
			e:SetPos(pos)
			e:SetAngles(Angle(0, yaw, 0))
			e:SetPoseParameter("head_yaw", sin(t * 1.7 + i * 2) * 45 * (1 - seen))
			e:FrameAdvance(dt)
			if t >= b.dies then Drop(f, b, i) end
		end
	end
	for i, c in ipairs(f.cops) do
		local e = c.e
		if IsValid(e) then
			local k = clamp((t - RUN - c.late) / (STOP - RUN), 0, 1)
			local hide = t < RUN - 0.05
			e:SetNoDraw(hide)
			if IsValid(c.gun) then c.gun:SetNoDraw(hide) end
			local on = max(t - CEASE - 0.5 - c.late, 0)
			local pos = LerpVector(k, c.from, c.to)
			if k < 1 then
				Act(e, "run_ar2", "run_all_02")
				e:SetPoseParameter("move_x", 1)
			elseif on > 0 and i % 2 == 1 then
				Act(e, "walk_ar2", "walk_all")
				e:SetPoseParameter("move_x", 0.8)
				pos = c.to - f.f * min(on * 48, f.far * 0.5)
			else Act(e, i % 2 == 0 and "cidle_ar2" or "idle_ar2", "idle_all_01") end
			e:SetPos(Floor(pos))
			e:SetAngles(Angle(0, f.yaw + 180, 0))
			e:SetPoseParameter("aim_pitch", 4)
			e:FrameAdvance(dt)
			-- they do not stop at the first one that hits
			if t >= c.next and t < CEASE then
				c.next = t + (c.pump and 0.72 or (math.random() < 0.22 and 0.34 or 0.088))
				local b = f.bad[math.random(#f.bad)]
				if b then
					local body = IsValid(b.rag) and b.rag or b.e
					local to = (IsValid(body) and Chest(body) or b.pos + UP * 30) + VectorRand() * 9
					local g = IsValid(c.gun) and c.gun or e
					local at = g:GetAttachment(max(g:LookupAttachment("muzzle"), 1))
					local from = at and at.Pos or Chest(e) - f.f * 24
					if from:Distance(e:GetPos()) > 110 then from = Chest(e) - f.f * 26 + UP * 4 end
					f.shots[#f.shots + 1] = { at = CurTime(), from = from, to = to, big = c.pump }
					e:EmitSound(c.pump and "zcitysnd/sound/weapons/firearms/shtg_remington870/remington_fire_01.wav" or "m4a1/m4a1_fp.wav", 95, math.random(94, 106), 0.55, CHAN_STATIC)
					local fx = EffectData()
					fx:SetOrigin(to) fx:SetNormal(-f.f) fx:SetScale(1) fx:SetFlags(3) fx:SetColor(0) fx:SetMagnitude(1)
					util.Effect("BloodImpact", fx)
					if math.random() < 0.5 then util.Decal("Blood", to, to - f.f * 200 - UP * 60) end
					if math.random() < 0.6 then sound.Play("physics/flesh/flesh_impact_bullet" .. math.random(1, 5) .. ".wav", to, 78, 100, 0.7) end
					if IsValid(b.rag) then
						local ph = b.rag:GetPhysicsObjectNum(math.random(0, max(b.rag:GetPhysicsObjectCount() - 1, 0)))
						if IsValid(ph) then ph:ApplyForceCenter((-f.f * 60 + UP * 26) * ph:GetMass()) end
					end
				end
			end
		end
	end
	for i, c in ipairs(f.cars) do
		local e = c.e
		if IsValid(e) then
			local k = 1 - (1 - clamp((t - CARS + 0.5 - i * 0.18) / 1.35, 0, 1)) ^ 2.4
			local hide = t < CARS - 0.5
			e:SetNoDraw(hide)
			local ang = Angle(5 * (1 - k) * k * 4, c.yaw - (1 - k) * 26 * (i == 1 and 1 or -1), 0)
			e:SetPos(LerpVector(k, c.from, c.to) + UP * 21)
			e:SetAngles(ang)
			for _, wh in ipairs(c.wheels) do
				wh[1]:SetNoDraw(hide)
				wh[1]:SetPos(e:LocalToWorld(wh[2]))
				local a = e:GetAngles()
				if wh[2].y < 0 then a:RotateAroundAxis(a:Up(), 180) end
				wh[1]:SetAngles(a)
			end
			if not hide then Once(f, "skid" .. i, function() e:EmitSound("vehicles/v8/skid_highfriction.wav", 88, 96 + i * 5, 0.5) end) end
			if k > 0.97 then Once(f, "stop" .. i, function() e:StopSound("vehicles/v8/skid_highfriction.wav") e:EmitSound("doors/door_metal_medium_open1.wav", 80, 120, 0.6) end) end
			e.hnsLit = not hide
		end
	end
	-- red and blue over everything
	local blue = t % 0.62 < 0.31
	local d = DynamicLight(8121)
	if d and t > 0.6 then
		d.pos = f.at + f.f * (f.far + 120) + UP * 90 + f.r * (blue and 90 or -90)
		d.r, d.g, d.b = blue and 40 or 255, blue and 80 or 30, blue and 255 or 30
		d.brightness, d.size, d.decay, d.dietime = 2.4 * clamp((t - 0.6) / 1.4, 0, 1), 900, 1800, CurTime() + 0.2
	end
	local last = f.shots[#f.shots]
	if last and CurTime() - last.at < 0.05 then
		local l = DynamicLight(8122)
		if l then l.pos, l.r, l.g, l.b, l.brightness, l.size, l.decay, l.dietime = last.from, 255, 196, 120, 2.6, 420, 4000, CurTime() + 0.05 end
	end
end)

hook.Add("PostDrawTranslucentRenderables", "HNS_Finale", function(depth, sky)
	local f = S.fin
	if not f or depth or sky then return end
	local now = CurTime()
	for i = #f.shots, 1, -1 do
		local s = f.shots[i]
		local k = (now - s.at) / 0.07
		if k > 1 then table.remove(f.shots, i)
		else
			local a = 255 * (1 - k)
			render.SetMaterial(FLASH)
			render.DrawSprite(s.from, s.big and 30 or 19, s.big and 30 or 19, Color(255, 220, 160, a))
			render.SetMaterial(GLOW)
			render.DrawSprite(s.from, 46, 46, Color(255, 180, 90, a))
			render.SetMaterial(TRACE)
			local d = s.to - s.from
			render.DrawBeam(s.from + d * k * 0.7, s.from + d * min(k * 0.7 + 0.35, 1), 2.2, 0, 1, Color(255, 214, 150, a))
		end
	end
	render.SetMaterial(GLOW)
	local blue = (now - f.start) % 0.62 < 0.31
	for _, c in ipairs(f.cars) do
		if IsValid(c.e) and c.e.hnsLit then
			local p = c.e:LocalToWorld(Vector(-6, blue and 18 or -18, 46))
			render.DrawSprite(p, 90, 60, blue and Color(60, 110, 255) or Color(255, 40, 40))
			for _, y in ipairs({ -26, 26 }) do render.DrawSprite(c.e:LocalToWorld(Vector(100, y, 8)), 44, 44, Color(255, 244, 214, 200)) end
		end
	end
end)

-- nobody real is in this picture
hook.Add("PrePlayerDraw", "HNS_Finale", function() if S.fin and CurTime() - S.fin.start < LEN + 0.5 then return true end end)

-- { from, camera forward / right / up, looks at forward / right / up, the same at the end of it, fov }
local function Shots(f)
	local far = f.far
	return {
		{ 0, { 104, 34, 46, 0, 0, 50 }, { 84, 12, 52, 0, 0, 54 }, 58 },
		{ CARS + 0.35, { -92, 44, 62, far, 0, 44 }, { -74, 30, 58, far, 0, 44 }, 66 },
		{ STOP - 0.1, { far - 14, -64, 50, far * 0.25, 10, 44 }, { far - 40, -52, 54, 0, 4, 44 }, 60 },
		{ FIRE + 0.05, { far + 34, 22, 66, 0, 0, 34 }, { far + 24, 15, 64, 0, 0, 30 }, 52 },
		{ FIRE + 1.25, { 46, 74, 24, 0, 0, 34 }, { 34, 62, 18, 0, 0, 16 }, 62 },
		{ FIRE + 2.2, { -60, -46, 30, far, 0, 46 }, { -50, -34, 26, far, 0, 44 }, 60 },
		{ CEASE - 0.05, { 78, -34, 14, -10, 6, 14 }, { 58, -14, 34, -6, 0, 4 }, 56 },
	}
end
local HULL = Vector(5, 5, 5)
local function View()
	local f = S.fin
	if not f then return end
	local t = CurTime() - f.start
	if t < 0 or t > LEN + 0.3 then return end
	local list, n = Shots(f), 1
	for i, s in ipairs(list) do if t >= s[1] then n = i end end
	local s = list[n]
	local k = Ease((t - s[1]) / ((list[n + 1] and list[n + 1][1] or LEN) - s[1]))
	local function P(a, b, q) return f.at + f.f * Lerp(k, a[q], b[q]) + f.r * Lerp(k, a[q + 1], b[q + 1]) + UP * Lerp(k, a[q + 2], b[q + 2]) end
	local at, look = P(s[2], s[3], 1), P(s[2], s[3], 4)
	-- (out of the walls)
	local mid = f.at + f.f * clamp((at - f.at):Dot(f.f), -20, f.far) + UP * 46
	local tr = util.TraceHull({ start = mid, endpos = at, mins = -HULL, maxs = HULL, mask = MASK_SOLID_BRUSHONLY })
	if tr.Hit and not tr.StartSolid then at = tr.HitPos end
	local ang = (look - at):Angle()
	local shake = (t > FIRE and t < CEASE) and 0.8 or 0.18
	ang.p = ang.p + sin(t * 13) * 0.3 * shake + sin(t * 1.7) * 0.3
	ang.y = ang.y + sin(t * 17 + 1) * 0.3 * shake + cos(t * 1.3) * 0.3
	ang.r = sin(t * 0.9) * 0.8 + sin(t * 21) * 0.4 * shake
	f.view = f.view or {}
	f.view.origin, f.view.angles, f.view.fov, f.view.drawviewer = at, ang, s[4], true
	return f.view
end
-- (the kill cam puts its own there and takes it away: asked for each time)
hook.Add("PreRender", "HNS_FinaleView", function()
	if S.fin then
		if hg.SceneView ~= View then S.other = hg.SceneView hg.SceneView = View end
	elseif hg.SceneView == View then hg.SceneView = S.other S.other = nil end
end)

local BAD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0.01, ["$pp_colour_brightness"] = -0.02, ["$pp_colour_contrast"] = 1.12, ["$pp_colour_colour"] = 0.78, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
hook.Add("RenderScreenspaceEffects", "HNS_Finale", function() if S.fin then DrawColorModify(BAD) end end)
hook.Add("HUDShouldDraw", "HNS_Finale", function(n) if S.fin and n ~= "CHudGMod" then return false end end)

local WORDS = {
	{ 0.5, 2.9, "Everybody got out", "Nobody is hiding here any more" },
	{ 4.0, 5.5, "Police! Drop it!", nil, true },
	{ 9.2, 11.1, "And that was that", "The hiders called them on the way out" },
}
hook.Add("DrawOverlay", "HNS_Finale", function()
	local w, h = ScrW(), ScrH()
	local f = S.fin
	-- got out: the door shuts behind you
	if S.gone then
		local t = RealTime() - S.gone
		if t > 4.6 or f then S.gone = nil
		else
			local a = clamp(t / 0.6, 0, 1) * clamp((4.6 - t) / 0.8, 0, 1)
			surface.SetDrawColor(8, 8, 8, 255 * a)
			surface.DrawRect(0, 0, w, h)
			local b = a * clamp((t - 0.7) / 0.4, 0, 1)
			K.Stroke(w / 2 - U(270), h * 0.44, U(540), U(112), K.Out((t - 0.7) / 0.5), 62, 122, 70, 235 * b)
			K.Text("You got out", "FracK_Huge", w / 2, h * 0.44 + U(56), A(CHALK, 255 * b), MID, MID)
			K.Text("Whoever is still in there has to manage without you", "HNS_Small", w / 2, h * 0.44 + U(146), Color(170, 165, 156, 255 * b), MID, MID)
		end
	end
	if not f then return end
	local t = CurTime() - f.start
	if t > LEN + 0.4 then return end
	local bh = h * 0.115
	K.Grain(0, 0, w, h, 8)
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawRect(0, 0, w, bh)
	surface.DrawRect(0, h - bh, w, bh + 1)
	for _, o in ipairs(WORDS) do
		local a = Ease((t - o[1]) / 0.25) * (1 - Ease((t - o[2] + 0.3) / 0.3))
		if a > 0.01 then
			local tw, y = K.TextW(o[3], "FracK_Huge"), h * 0.76
			local c = o[5] and RED or Color(30, 78, 150)
			K.Stroke(w / 2 - tw * 0.6, y - U(52), tw * 1.2, U(104), K.Out((t - o[1]) / 0.35), c.r, c.g, c.b, 235 * a)
			K.Text(o[3], "FracK_Huge", w / 2, y, A(CHALK, 255 * a), MID, MID)
			if o[4] then K.Text(o[4], "HNS_Small", w / 2, y + U(78), Color(210, 205, 196, 255 * a), MID, MID) end
		end
	end
	local black = max(1 - t / 0.5, clamp((t - LEN + 0.45) / 0.4, 0, 1))
	if black > 0 then surface.SetDrawColor(0, 0, 0, 255 * black) surface.DrawRect(0, 0, w, h) end
end)