local MODE = MODE

-- Lunatic Invasion, the start of the round: a steel door in a dark corridor. The hatch
-- in it slides open, you lean in, and there they are, the real ones, in a tiled cell
-- under one bad lamp. They have seen you. Then the hatch slams, and in the end the door
-- does not hold. The cell is a real room (3D), the door is drawn over it with a hole in it.

local K = hg and hg.Kit
local U = K and K.U or function(n) return n end
local S = MODE.LunUI or { side = 0 }
MODE.LunUI = S
local clamp, sin, cos, abs, max, min, exp = math.Clamp, math.sin, math.cos, math.abs, math.max, math.min, math.exp

if K then K.Fonts("lunatics_cell", function(mk)
	mk("LunC_Title", 172, 400, K.HEAD)
	mk("LunC_Role", 46, 400, K.HEAD)
	mk("LunC_Line", 29, 500)
	mk("LunC_Tag", 24, 600)
end) end

-- when what happens (seconds)
local OPEN, LEAN, DARK1, STAND, DARK2, NEAR, DARK3, FACE, SLAM = 1.35, 1.75, 4.1, 4.5, 5.15, 5.42, 5.85, 6.0, 6.32
local BANGS = { 7.35, 8.45, 9.15, 9.55 }
S.CELL_LONG = 11 -- (the door gives way 1.1 seconds before that)
local FALLS = S.CELL_LONG - 1.1

---------------------------------------------------------------------------
-- the room: x away from the door, z up. Light is worked out once, for every corner
---------------------------------------------------------------------------
local LONG, HALF, HIGH = 196, 98, 128
local LAMP = Vector(104, 6, 112)
local room
local function Mat(name, tex)
	return CreateMaterial("frac_lun_" .. name, "UnlitGeneric", { ["$basetexture"] = tex, ["$vertexcolor"] = 1, ["$nocull"] = 1 })
end
local function LightAt(p, n)
	local d = LAMP - p
	local far = d:Length()
	d:Mul(1 / far)
	local v = max(d:Dot(n), 0) * 0.85 + 0.15
	v = v * 9400 / (far * far + 2600)
	-- corners are dirty and dark
	local edge = min(p.x, LONG - p.x, 40) / 40 * 0.25 + min(HALF - abs(p.y), 34) / 34 * 0.35 + min(p.z, HIGH - p.z, 30) / 30 * 0.4
	return clamp(v * (0.35 + 0.65 * clamp(edge + 0.25, 0, 1)), 0.012, 1)
end
local function Side(o, a, b, n, su, sv, tr)
	local N, v = 14, {}
	local function P(i, j)
		local p = o + a * (i / N) + b * (j / N)
		local l = LightAt(p, n)
		return { pos = p, u = i / N * su, v = j / N * sv, normal = n, color = Color(255 * min(l * tr[1], 1), 255 * min(l * tr[2], 1), 255 * min(l * tr[3], 1)) }
	end
	for i = 0, N - 1 do
		for j = 0, N - 1 do
			local p1, p2, p3, p4 = P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)
			v[#v + 1] = p1 v[#v + 1] = p2 v[#v + 1] = p3
			v[#v + 1] = p1 v[#v + 1] = p3 v[#v + 1] = p4
		end
	end
	local m = Mesh()
	m:BuildFromTriangles(v)
	return m
end
local function Room()
	if room then return room end
	local X, Y, Z = Vector(LONG, 0, 0), Vector(0, HALF * 2, 0), Vector(0, 0, HIGH)
	local tile, floor, top = Mat("tile", "tile/tilefloor009a"), Mat("floor", "concrete/concretefloor023a"), Mat("top", "plaster/plasterceiling008a")
	local w = { 1.0, 0.98, 0.84 }
	room = {
		mats = { tile, floor, top },
		{ tile, Side(Vector(LONG, -HALF, HIGH), Y, -Z, Vector(-1, 0, 0), 2, 1.3, w) },
		{ tile, Side(Vector(0, -HALF, HIGH), X, -Z, Vector(0, 1, 0), 2, 1.3, w) },
		{ tile, Side(Vector(0, HALF, HIGH), X, -Z, Vector(0, -1, 0), 2, 1.3, w) },
		{ floor, Side(Vector(0, -HALF, 0), X, Y, Vector(0, 0, 1), 2, 2, { 0.72, 0.7, 0.62 }) },
		{ top, Side(Vector(0, -HALF, HIGH), X, Y, Vector(0, 0, -1), 1.4, 1.4, { 0.7, 0.68, 0.6 }) },
	}
	return room
end

---------------------------------------------------------------------------
-- who is in there
---------------------------------------------------------------------------
local cast
local function DropCast()
	for _, c in ipairs(cast or {}) do if IsValid(c.ent) then c.ent:Remove() end end
	cast = nil
end
S.DropCast = DropCast

-- where, which way (0: turned away from the door), what they do, and where they stand later
local ROLES = {
	{ at = Vector(150, 34, 0), yaw = 180, seq = "taunt_laugh_base", stand = Vector(112, 24, 0), near = Vector(66, 17, 0) },
	{ at = Vector(183, -32, 0), yaw = 0, seq = "idle_all_01", bang = true, stand = Vector(136, -22, 0), near = Vector(84, -27, 0) },
	{ at = Vector(108, -62, 0), yaw = 118, seq = "sit_zen", rock = true, stand = Vector(98, -46, 0), near = Vector(58, -13, 0) },
	{ at = Vector(128, 0, 0), yaw = 90, seq = "walk_all", pace = 46, stand = Vector(150, 52, 0), near = Vector(98, 42, 0) },
	{ at = Vector(170, 76, 0), yaw = 215, seq = "seq_cower", stand = Vector(160, 4, 0), near = Vector(112, 4, 0) },
}
local GRIN = { right_corner_puller = 1, left_corner_puller = 1, smile = 0.9, right_part = 0.5, left_part = 0.5, right_upper_raiser = 0.35, left_upper_raiser = 0.35,
	right_outer_raiser = 0.9, left_outer_raiser = 0.9, right_inner_raiser = 0.5, left_inner_raiser = 0.5, right_lid_raiser = 1, left_lid_raiser = 1, right_cheek_raiser = 0.5, left_cheek_raiser = 0.5 }

local function Cast()
	if cast then return cast end
	cast = {}
	local list = {}
	for _, p in player.Iterator() do if p:GetNWInt("lun_side", 0) == 2 then list[#list + 1] = p end end
	-- (you, if you are one of them, sit in the front)
	table.sort(list, function(a, b) return (a == LocalPlayer() and 1 or 0) > (b == LocalPlayer() and 1 or 0) end)
	local AP, extra = hg.Appearance and hg.Appearance.PlayerModels, {}
	for i = 1, 2 do for _, d in pairs(AP and AP[i] or {}) do if istable(d) and d.mdl then extra[#extra + 1] = d.mdl end end end
	for i, r in ipairs(ROLES) do
		local ply = list[i]
		local mdl = IsValid(ply) and ply:GetModel() or extra[math.random(max(#extra, 1))] or "models/player/group01/male_07.mdl"
		if not util.IsValidModel(mdl) and not file.Exists(mdl, "GAME") then mdl = "models/player/group01/male_07.mdl" end
		local e = ClientsideModel(mdl, RENDERGROUP_OTHER)
		if IsValid(e) then
			e:SetNoDraw(true)
			local white = Vector(0.93, 0.91, 0.86)
			e.GetPlayerColor = function() return white end
			e:SetNWVector("PlayerColor", white)
			e:SetIK(false)
			e:SetFlexScale(1.7)
			-- the same white from head to foot, whatever they wear outside
			for id, name in ipairs(e:GetMaterials()) do
				local base = string.GetFileFromFilename(name)
				if base == "cross" or base == "pants" or base == "players_sheet" then e:SetSubMaterial(id - 1, string.find(mdl, "female") and "models/humans/female/group01/normal" or "models/humans/male/group01/players_sheet") end
			end
			local c = { ent = e, r = r, grin = {}, seed = i * 1.7 }
			for f = 0, e:GetFlexNum() - 1 do
				local g = GRIN[e:GetFlexName(f)]
				if g then c.grin[#c.grin + 1] = { f, g } end
			end
			cast[#cast + 1] = c
		end
	end
	return cast
end

local function Play(c, name, rate)
	if c.now == name then return end
	c.now = name
	local s = c.ent:LookupSequence(name)
	if s and s >= 0 then c.ent:ResetSequence(s) c.ent:SetCycle((c.seed * 0.37) % 1) end
	c.ent:SetPlaybackRate(rate or 1)
end

local EYE = Vector(-9, 0, 63)
local function Pose(c, i, t, dt)
	local e, r = c.ent, c.r
	local pos, ang, tilt = Vector(r.at), Angle(0, r.yaw, 0), 0
	local grin, look = 0, false
	if t < DARK1 then
		Play(c, r.seq)
		if r.bang then
			-- forehead against the tiles, again and again
			local q = (t * 1.15) % 1
			ang.p = 13 * (q < 0.22 and (q / 0.22) ^ 2 or max(1 - (q - 0.22) / 0.5, 0))
			local n = math.floor(t * 1.15 - 0.22)
			if n ~= c.hit and t > OPEN then c.hit = n EmitSound("physics/body/body_medium_impact_soft" .. (n % 4 + 1) .. ".wav", EyePos(), 0, CHAN_AUTO, 0.35, 0, 0, 78) end
		elseif r.pace then
			local q = (t * 0.62 + 0.3) % 2
			local back = q > 1
			pos.y = pos.y + (back and Lerp(q - 1, r.pace, -r.pace) or Lerp(q, -r.pace, r.pace))
			ang.y = back and -90 or 90
			e:SetPoseParameter("move_x", 0.6)
		elseif r.rock then
			ang.p = sin(t * 3.1) * 7
		end
	else
		-- the light was gone for a moment, and now all of them stand and look at the door
		local at = t < DARK2 and r.stand or r.near
		pos:Set(at)
		if t >= DARK3 and i == 1 then pos:SetUnpacked(22 - 5 * clamp((t - FACE) / 0.3, 0, 1), 1, 0) end
		Play(c, i % 2 == 0 and "zombie_idle_01" or "idle_all_01", 0.4)
		e:SetPoseParameter("move_x", 0)
		ang.y = 180 + math.deg(math.atan2(at.y, at.x + 9)) * 1
		tilt = ({ 17, -13, 9, -21, 14 })[i] or 0
		grin, look = 1, true
	end
	e:SetPos(pos)
	e:SetAngles(ang)
	e:FrameAdvance(dt)
	for _, f in ipairs(c.grin) do e:SetFlexWeight(f[1], f[2] * grin) end
	if look then e:SetEyeTarget(EYE) end
	e:SetPoseParameter("head_yaw", 0)
	local head = e:LookupBone("ValveBiped.Bip01_Head1")
	if head then e:ManipulateBoneAngles(head, Angle(look and tilt or 0, 0, 0)) end
	-- the tall ones bend down to the hatch
	if t >= DARK3 and i == 1 and head then
		e:InvalidateBoneCache() e:SetupBones()
		local m = e:GetBoneMatrix(head)
		if m then pos.z = pos.z + EYE.z - 3.4 - m:GetTranslation().z e:SetPos(pos) end
	end
	e:InvalidateBoneCache()
	e:SetupBones()
end

local shade
local function DrawRoom(w, h, t, light, zoom, dt)
	local rm, who = Room(), Cast()
	for i, c in ipairs(who) do if IsValid(c.ent) then Pose(c, i, t, dt) end end
	render.ClearDepth()
	local sway = Vector(0, sin(t * 0.9) * 1.1, sin(t * 1.3) * 0.7)
	cam.Start3D(EYE + sway + Vector(5 * zoom, 0, 0), Angle(3 + sin(t * 0.7) * 0.5, sin(t * 0.6) * 1.2, 0), 78, 0, 0, w, h, 2, 600)
	local ok, err = pcall(function()
		for _, m in ipairs(rm.mats) do m:SetVector("$color", Vector(light, light, light)) end
		for _, s in ipairs(rm) do render.SetMaterial(s[1]) s[2]:Draw() end
		-- what stands on the floor touches it
		shade = shade or Material("particle/particle_noisesphere")
		if light > 0.02 then
			render.SetMaterial(shade)
			for _, c in ipairs(who) do
				if IsValid(c.ent) then
					local p = c.ent:GetPos()
					render.DrawQuadEasy(Vector(p.x, p.y, 0.4), Vector(0, 0, 1), 52, 52, Color(0, 0, 0, 215), 0)
				end
			end
		end
		render.SuppressEngineLighting(true)
		for _, c in ipairs(who) do
			local e = c.ent
			if IsValid(e) then
				local p = e:GetPos() + Vector(0, 0, 50)
				local d = LAMP - p
				local far = d:Length()
				d:Mul(1 / far)
				local v = light * 11500 / (far * far + 3000)
				local function L(side, n, add) local q = v * (max(d:Dot(n), 0) + add) render.SetModelLighting(side, q, q * 0.97, q * 0.84) end
				render.SetLightingOrigin(p)
				render.ResetModelLighting(0, 0, 0)
				L(BOX_FRONT, Vector(1, 0, 0), 0.1) L(BOX_BACK, Vector(-1, 0, 0), 0.1)
				L(BOX_RIGHT, Vector(0, 1, 0), 0.1) L(BOX_LEFT, Vector(0, -1, 0), 0.1)
				L(BOX_TOP, Vector(0, 0, 1), 0.15) L(BOX_BOTTOM, Vector(0, 0, -1), 0.05)
				-- (a little comes in through the hatch)
				local near = clamp(1 - p.x / 60, 0, 1) * 0.55 * min(light * 2, 1)
				if near > 0 then render.SetModelLighting(BOX_BACK, v * 0.1 + near, v * 0.1 + near * 0.95, v * 0.08 + near * 0.85) end
				e:DrawModel()
			end
		end
		render.SuppressEngineLighting(false)
	end)
	cam.End3D()
	if not ok and not S.cellWarned then S.cellWarned = true render.SuppressEngineLighting(false) ErrorNoHalt("[lunatics] " .. tostring(err) .. "\n") end
end

---------------------------------------------------------------------------
-- the door
---------------------------------------------------------------------------
local steel, rust
local once = {}
local function Once(key, fn) if not once[key] then once[key] = true fn() end end
local function Snd(name, vol, pitch) EmitSound(name, EyePos(), 0, CHAN_AUTO, vol, 0, 0, pitch or 100) end

-- light in the corridor: comes on badly, and jumps whenever something hits the door
local function Corridor(t)
	if t < 0.25 then return 0 end
	if t < 0.95 then return K.Hash(math.floor(t * 23), 4) > 0.55 and 0.75 or 0.04 end
	local v = 0.86 + 0.06 * sin(t * 47) * sin(t * 3.7)
	for _, b in ipairs(BANGS) do
		local q = t - b
		if q > 0 and q < 0.5 then v = v * (K.Hash(math.floor(q * 30), 9) > 0.45 and 1 or 0.35) end
	end
	return v
end

local function Screw(x, y, s, seed, l)
	K.Disc(x + s * 0.2, y + s * 0.3, s * 1.15, 0, 0, 0, 120)
	K.Disc(x, y, s, 92 * l, 98 * l, 90 * l, 255)
	K.Disc(x - s * 0.18, y - s * 0.22, s * 0.62, 138 * l, 144 * l, 132 * l, 255)
	local a = K.Hash(seed, 3) * 3.1
	K.Line(x - cos(a) * s * 0.7, y - sin(a) * s * 0.7, x + cos(a) * s * 0.7, y + sin(a) * s * 0.7, s * 0.24, 20, 22, 20, 230)
end

-- text sprayed through a stencil: the paint is thin in places and ran a little
local function Sprayed(text, font, x, y, r, g, b, a)
	draw.SimpleText(text, font, x + U(1), y + U(3), Color(0, 0, 0, a * 0.35), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(text, font, x, y, Color(r, g, b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function DrawDoor(w, h, cx, hy, hw, hh, open, t, l, dents)
	steel = steel or Mat("steel", "plaster/plasterwall003a")
	rust = rust or CreateMaterial("frac_lun_rust", "UnlitGeneric", { ["$basetexture"] = "metal/metalwall014a", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1 })
	local x0, y0, x1, y1 = -w * 0.25, -h * 0.25, w * 1.25, h * 1.25
	local size = h * 0.95
	local function Part(m, x, y, pw, ph, r, g, b, a)
		surface.SetMaterial(m)
		surface.SetDrawColor(r, g, b, a or 255)
		surface.DrawTexturedRectUV(x, y, pw, ph, x / size, y / size, (x + pw) / size, (y + ph) / size)
	end
	local function Round(m, r, g, b, a)
		Part(m, x0, y0, x1 - x0, hy - hh - y0 + 1, r, g, b, a)
		Part(m, x0, hy + hh - 1, x1 - x0, y1 - hy - hh + 1, r, g, b, a)
		Part(m, x0, hy - hh, cx - hw - x0, hh * 2, r, g, b, a)
		Part(m, cx + hw, hy - hh, x1 - cx - hw, hh * 2, r, g, b, a)
	end
	if open <= 0 then surface.SetDrawColor(12 * l, 14 * l, 13 * l, 255) surface.DrawRect(x0, y0, x1 - x0, y1 - y0) end
	Round(steel, 108 * l, 128 * l, 116 * l)
	Round(rust, 150 * l, 140 * l, 130 * l, 46)
	-- light from above, and the lower half in its own dark
	local function Dim(x, y, pw, ph, side, a) K.Grad(side, x, y, pw, ph, 0, 0, 0, a) end
	Dim(x0, hy + hh, x1 - x0, y1 - hy - hh, "d", 235)
	Dim(x0, y0, x1 - x0, h * 0.34, "u", 150)
	Dim(x0, y0, w * 0.55, y1 - y0, "l", 225)
	Dim(x1 - w * 0.55, y0, w * 0.55, y1 - y0, "r", 225)
	-- the edges of the door, bolted steel bands
	for _, s in ipairs({ -1, 1 }) do
		local bx = cx + s * w * 0.415
		surface.SetDrawColor(0, 0, 0, 150)
		surface.DrawRect(bx - U(30), y0, U(60), y1 - y0)
		Part(steel, bx - U(26), y0, U(50), y1 - y0, 84 * l, 98 * l, 90 * l)
		surface.SetDrawColor(196 * l, 210 * l, 196 * l, 40)
		surface.DrawRect(bx - U(26), y0, U(2), y1 - y0)
		for i = 0, 8 do Screw(bx, h * (0.06 + i * 0.112), U(9), i + s, l) end
	end
	-- dents, from the inside out
	for i, d in ipairs(dents) do
		local k = clamp((t - d.at) / 0.05, 0, 1)
		if k > 0 then
			local x, y, r = w * d.x, h * d.y, U(d.r) * (0.6 + 0.4 * k)
			K.Glow(x + r * 0.16, y + r * 0.2, r * 1.25, r * 1.1, 0, 0, 0, 190 * k)
			K.Glow(x - r * 0.12, y - r * 0.2, r * 0.9, r * 0.78, 128 * l, 148 * l, 134 * l, 46 * k)
			K.Glow(x - r * 0.2, y - r * 0.34, r * 0.5, r * 0.2, 176 * l, 194 * l, 178 * l, 44 * k)
			for c = 1, 5 do
				local a = c * 1.31 + i
				K.Line(x + cos(a) * r * 0.45, y + sin(a) * r * 0.4, x + cos(a) * r * (0.8 + K.Hash(c, i) * 0.4), y + sin(a) * r * (0.7 + K.Hash(i, c) * 0.4), U(1.6), 20, 14, 10, 150 * k)
			end
		end
	end
	-- the frame of the hatch, and the plate that slides in it
	local f = U(17)
	surface.SetDrawColor(0, 0, 0, 170)
	surface.DrawRect(cx - hw * 3.3, hy - hh - f * 0.4, hw * 2.4, U(5))
	surface.DrawRect(cx - hw * 3.3, hy + hh + f * 0.1, hw * 2.4, U(5))
	local function Bar(x, y, pw, ph, v)
		surface.SetDrawColor(0, 0, 0, 160)
		surface.DrawRect(x + U(2), y + U(4), pw, ph)
		Part(steel, x, y, pw, ph, 112 * l * v, 122 * l * v, 114 * l * v)
	end
	-- (thickness of the door seen through the hole)
	if open > 0.01 then
		K.Grad("u", cx - hw, hy - hh, hw * 2, hh * 0.42, 0, 0, 0, 240)
		K.Grad("l", cx - hw, hy - hh, hw * 0.26, hh * 2, 0, 0, 0, 235)
		K.Grad("r", cx + hw - hw * 0.26, hy - hh, hw * 0.26, hh * 2, 0, 0, 0, 235)
		K.Grad("d", cx - hw, hy + hh - hh * 0.2, hw * 2, hh * 0.2, 0, 0, 0, 200)
	end
	if open < 0.995 then
		local sx = cx - hw - open * hw * 2.06
		Part(steel, sx, hy - hh, hw * 2, hh * 2, 86 * l, 98 * l, 91 * l)
		Part(rust, sx, hy - hh, hw * 2, hh * 2, 140 * l, 130 * l, 120 * l, 90)
		K.Grad("u", sx, hy - hh, hw * 2, hh * 0.6, 0, 0, 0, 200)
		K.Grad("r", sx + hw * 1.7, hy - hh, hw * 0.3, hh * 2, 0, 0, 0, 120)
		-- the grip on it
		Bar(sx + hw * 1.62, hy - hh * 0.42, U(20), hh * 0.84, 1.25)
	end
	Bar(cx - hw - f, hy - hh - f, hw * 2 + f * 2, f, 1.2)
	Bar(cx - hw - f, hy + hh, hw * 2 + f * 2, f, 0.95)
	Bar(cx - hw - f, hy - hh, f, hh * 2, 1.05)
	Bar(cx + hw, hy - hh, f, hh * 2, 1.05)
	for _, s in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do Screw(cx + s[1] * (hw + f * 0.5), hy + s[2] * (hh + f * 0.5), U(6), s[1] * 3 + s[2], l) end
end

-- a small enamelled plate, screwed on
local function Plate(x, y, pw, ph, l)
	surface.SetDrawColor(0, 0, 0, 170)
	surface.DrawRect(x - pw / 2 + U(3), y - ph / 2 + U(6), pw, ph)
	surface.SetDrawColor(24 * l, 26 * l, 27 * l, 255)
	surface.DrawRect(x - pw / 2, y - ph / 2, pw, ph)
	surface.SetDrawColor(214 * l, 208 * l, 186 * l, 255)
	surface.DrawRect(x - pw / 2 + U(4), y - ph / 2 + U(4), pw - U(8), ph - U(8))
	K.Grad("d", x - pw / 2 + U(4), y, pw - U(8), ph / 2 - U(4), 60 * l, 44 * l, 24 * l, 90)
	K.Glow(x - pw * 0.47, y - ph * 0.3, U(34), U(30), 120 * l, 62 * l, 22 * l, 150)
	K.Glow(x + pw * 0.47, y + ph * 0.2, U(40), U(34), 120 * l, 62 * l, 22 * l, 130)
	Screw(x - pw / 2 + U(18), y, U(6), 2, l)
	Screw(x + pw / 2 - U(18), y, U(6), 7, l)
end

local DENTS = { { x = 0.24, y = 0.57, r = 130 }, { x = 0.77, y = 0.5, r = 160 }, { x = 0.71, y = 0.8, r = 150 }, { x = 0.25, y = 0.27, r = 150 } }
for i, b in ipairs(BANGS) do DENTS[i].at = b end

function S.CellReset() once = {} DropCast() end

function S.DrawCell(t, w, h)
	local dt = min(RealFrameTime(), 0.06)
	local cx, hy, hw, hh = w * 0.5, h * 0.27, w * 0.125, h * 0.105
	local fall = clamp((t - FALLS) / (S.CELL_LONG - FALLS), 0, 1)

	-- sounds, each of them once
	if t > 0.25 then Once("hum", function() Snd("ambient/energy/spark6.wav", 0.3, 80) end) end
	if t > 0.5 then Once("far", function() Snd("vo/ravenholm/madlaugh03.wav", 0.16, 78) end) end
	if t > OPEN - 0.04 then Once("slide", function() Snd("doors/door_metal_thin_open1.wav", 0.8, 118) Snd("physics/metal/metal_box_scrape_rough_loop1.wav", 0, 100) end) end
	if t > DARK1 then Once("d1", function() Snd("ambient/energy/spark5.wav", 0.55, 92) end) end
	if t > STAND then Once("d2", function() Snd("buttons/lightswitch2.wav", 0.5, 80) end) end
	if t > DARK2 then Once("d3", function() Snd("ambient/energy/spark4.wav", 0.6, 100) end) end
	if t > FACE then Once("face", function() Snd("vo/ravenholm/madlaugh02.wav", 0.9, 112) end) end
	if t > SLAM then Once("slam", function() Snd("physics/metal/metal_solid_impact_hard1.wav", 1, 88) Snd("doors/door_metal_thin_close2.wav", 1, 92) end) end
	for i, b in ipairs(BANGS) do
		if t > b then Once("b" .. i, function() Snd("physics/metal/metal_barrel_impact_hard" .. (i % 3 + 1) .. ".wav", 0.75 + i * 0.06, 62 + i * 4) end) end
	end
	if t > FALLS then Once("fall", function() Snd("physics/metal/metal_barrel_impact_hard5.wav", 1, 58) Snd("doors/heavy_metal_stop1.wav", 1, 90) Snd("vo/ravenholm/madlaugh01.wav", 0.8, 108) end) end

	-- how far the hatch is open, and how close you are to it
	local open = K.InOut((t - OPEN) / 0.36) * (t < SLAM and 1 or 1 - clamp((t - SLAM) / 0.07, 0, 1))
	local lean = K.InOut((t - LEAN) / 1.5)
	if t > SLAM then lean = exp(-(t - SLAM) * 13) * lean end
	local zoom = 1 + 3.1 * lean

	-- the lamp in there
	local light = 1
	if t < DARK1 then light = 0.92 + 0.08 * sin(t * 39) * sin(t * 2.3) if K.Hash(math.floor(t * 11), 6) > 0.93 then light = 0.35 end
	elseif t < STAND then light = t > DARK1 + 0.1 and t < DARK1 + 0.16 and 0.4 or 0
	elseif t < DARK2 then light = t < STAND + 0.12 and K.Hash(math.floor(t * 40), 2) or 0.9
	elseif t < NEAR then light = 0
	elseif t < DARK3 then light = 0.8 + 0.2 * sin(t * 60)
	elseif t < FACE then light = 0
	else light = 0.85 + 0.15 * sin(t * 90) end

	if open > 0 and t < SLAM + 0.1 then DrawRoom(w, h, t, light, lean, dt) end
	if t > SLAM + 0.2 and cast then DropCast() end

	-- the door shakes when it is hit
	local jx, jy, turn = 0, 0, 0
	local function Jolt(at, a)
		local q = t - at
		if q > 0 and q < 0.6 then
			local v = exp(-q * 11) * a
			jx, jy, turn = jx + sin(q * 90) * U(9) * v, jy + cos(q * 74) * U(12) * v, turn + sin(q * 66) * 0.7 * v
		end
	end
	Jolt(SLAM, 1.6)
	for i, b in ipairs(BANGS) do Jolt(b, 0.8 + i * 0.22) end
	local scale = zoom
	if fall > 0 then
		-- the upper hinge goes first: it hangs, then it drops
		local hang, drop = K.Out(fall / 0.32), clamp((fall - 0.24) / 0.62, 0, 1)
		turn = turn + 7 * hang + 11 * drop
		jx = jx + U(46) * hang
		jy = jy + U(40) * hang + h * 1.75 * drop * drop
		scale = scale * (1 + 0.1 * drop)
	end
	local m = Matrix()
	m:Translate(Vector(cx + jx, Lerp(lean, hy, h * 0.5) + jy, 0))
	m:Rotate(Angle(0, turn, 0))
	m:Scale(Vector(scale, scale, 1))
	m:Translate(Vector(-cx, -hy, 0))
	local l = Corridor(t)
	cam.PushModelMatrix(m, true)
	local ok, err = pcall(function()
		DrawDoor(w, h, cx, hy, hw, hh, open, t, l, DENTS)
		if lean < 0.8 then
			local a = 225 * clamp(1 - lean * 1.6, 0, 1)
			Sprayed("LUNATIC", "LunC_Title", cx, h * 0.5, 198 * l, 190 * l, 160 * l, a)
			Sprayed("INVASION", "LunC_Title", cx, h * 0.635, 198 * l, 190 * l, 160 * l, a)
		end
		if t > SLAM + 0.3 then
			-- (the plate has been there all along; now you have time to read it)
			local mad = S.side == 2
			local role = mad and "YOU ARE A LUNATIC" or "YOU ARE SANE, SO FAR"
			local pw = max(K.TextW(role, "LunC_Role") + U(130), U(560))
			Plate(cx, h * 0.775, pw, U(78), l)
			draw.SimpleText(role, "LunC_Role", cx, h * 0.775, Color(mad and 124 * l or 26 * l, mad and 30 * l or 32 * l, mad and 18 * l or 36 * l, 240), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end)
	cam.PopModelMatrix()
	if not ok and not S.cellWarned then S.cellWarned = true ErrorNoHalt("[lunatics] " .. tostring(err) .. "\n") end

	-- dust shaken off the frame
	for i, b in ipairs(BANGS) do
		local q = t - b
		if q > 0 and q < 1 then
			for n = 1, 14 do
				local x = w * K.Hash(n, i * 7) + sin(q * 5 + n) * U(6)
				local y = h * 0.02 + q * q * h * (0.4 + K.Hash(i, n) * 0.6)
				K.Glow(x, y, U(5), U(9), 190, 184, 166, 110 * (1 - q))
			end
		end
	end
	if fall <= 0 then
		if t > SLAM + 0.9 then
			local k = clamp((t - SLAM - 0.9) / 0.5, 0, 1)
			local mad = S.side == 2
			local l1 = mad and "The doors open in a minute and a half. Until then you watch them work." or "They get out in a minute and a half. Nail it shut, tape the rest."
			local l2 = mad and "Decide who you think you are while you wait." or "Whoever dies goes mad and comes back on the other side."
			draw.SimpleText(l1, "LunC_Line", cx, h * 0.873, Color(206, 202, 188, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(l2, "LunC_Line", cx, h * 0.912, Color(158, 156, 146, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		K.Grain(0, 0, w, h, 3)
	end
	if t < 0.25 then surface.SetDrawColor(0, 0, 0, 255) surface.DrawRect(0, 0, w, h) end
end