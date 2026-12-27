-- Making something with both hands, seen by everybody.
--
-- A scene says where the hands are at every moment (from the middle of the shoulders:
-- forward, right, up) and what is drawn between them. The server runs the clock: it is
-- called off when somebody is hit, goes down or takes something else in the hand.
--
-- hg.Craft.Start(ply, name, done, off, wep, info)  server: done() at the end, off() when it is called off;
--                                       wep: what is in the hand meanwhile (else bare hands)
-- hg.Craft.Jump(ply, t)                 server: go on from another moment of the scene
-- hg.Craft.Is(ply)                      in the middle of one?

hg = hg or {}
hg.Craft = hg.Craft or {}
local C = hg.Craft
C.Scenes = C.Scenes or {}
local S = C.Scenes

local IsValid, CurTime = IsValid, CurTime
local sin, cos, clamp, pi = math.sin, math.cos, math.Clamp, math.pi
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function L(k, a, b) return a + (b - a) * k end

---------------------------------------------------------------------------
-- two tourniquets into a belt: laid over each other, wound round three times, pulled
-- tight with a jerk, and round the waist
---------------------------------------------------------------------------
S.belt = {
	len = 4.1,
	sounds = { { 0.35, "snd_jack_hmcd_bandage.wav", 58, 96 }, { 1.05, "npc/footsteps/softshoe_generic6.wav", 58, 118 }, { 1.6, "npc/footsteps/softshoe_generic6.wav", 58, 108 },
		{ 2.33, "snd_jack_hmcd_bandage.wav", 62, 118 }, { 3.3, "snd_jack_tinyequip.wav", 60, 100 } },
	-- r, l: x y z of the palm, then where the fingers point, then where the palm looks
	pose = function(t, r, l)
		local up = E(t / 0.35)
		local wind = clamp((t - 0.5) / 1.6, 0, 1)
		local turn = wind * 3 * 2 * pi
		local on = E((t - 0.35) / 0.25) * (1 - E((t - 2.05) / 0.2))
		local pull = E((t - 2.2) / 0.13)
		local ease = E((t - 2.5) / 0.35)
		local waist = E((t - 2.95) / 0.45)
		-- the left one holds the bundle and gives a little with every turn
		l[1], l[2], l[3] = 14 + 0.7 * sin(turn) * on, -4.2, -11.5 + 0.8 * cos(turn) * on
		-- the right one goes round it, over the top and back under
		r[1], r[2], r[3] = 14 + 4.6 * sin(turn) * on, 1.8 + 1.4 * sin(turn * 0.5) * on, -11 + 4.4 * cos(turn) * on
		local apart = pull * L(ease, 6.4, 3.6)
		l[2], r[2] = l[2] - apart, r[2] + apart
		l[3], r[3] = l[3] + 1.6 * pull * (1 - ease), r[3] + 1.6 * pull * (1 - ease)
		-- and it goes on: both hands down to the sides of the waist, and together in front
		local shut = E((t - 3.4) / 0.25)
		l[1], r[1] = L(waist, l[1], L(shut, 5, 9)), L(waist, r[1], L(shut, 5, 9))
		l[2], r[2] = L(waist, l[2], L(shut, -8.5, -2.6)), L(waist, r[2], L(shut, 8.5, 2.6))
		l[3], r[3] = L(waist, l[3], -20.5), L(waist, r[3], -20.5)
		l[4], l[5], l[6] = 0.75, 0.55, L(waist, 0.15, -0.55)
		r[4], r[5], r[6] = 0.75, -0.55 + 0.25 * sin(turn) * on, L(waist, 0.1, -0.55)
		l[7], l[8], l[9] = -0.1, 0.8, L(waist, 0.55, 0.1)
		r[7], r[8], r[9] = -0.1, -0.8, L(waist, -0.5, 0.1)
		-- how far the fingers are closed
		r.grip, l.grip = 0.95, 1
		return up * (1 - E((t - 3.75) / 0.35))
	end,
	-- lean, knees
	body = function(t)
		local jerk = sin(clamp((t - 2.2) / 0.35, 0, 1) * pi)
		return 9 * E(t / 0.4) * (1 - E((t - 3.7) / 0.4)) - 6 * jerk, 0.8 * jerk
	end,
}

function C.Is(ply)
	local c = ply.hgCraft
	return c and CurTime() < c.at + S[c.name].len and c.name or false
end

if SERVER then
	util.AddNetworkString("hg_craft")
	local running = {}

	local function Tell(ply, name, t, info)
		net.Start("hg_craft")
		net.WriteEntity(ply)
		net.WriteString(name or "")
		net.WriteFloat(t or 0)
		net.WriteString(info or "")
		net.SendPVS(ply:GetPos())
	end

	local function Fit(ply, holds)
		if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() or ply:GetNetVar("handcuffed", false) then return false end
		local org = ply.organism
		if org and (org.otrub or org.larmamputated or org.rarmamputated) then return false end
		local wep = ply:GetActiveWeapon()
		if holds ~= nil then return IsValid(holds) and wep == holds end
		return IsValid(wep) and wep:GetClass() == "weapon_hands_sh"
	end
	C.Fit = Fit

	function C.Stop(ply, finished)
		local c = running[ply]
		if not c then return end
		running[ply] = nil
		if IsValid(ply) then
			ply.hgCraft = nil
			if not finished then Tell(ply) end
		end
		local f = finished and c.done or c.off
		if f then f(ply) end
	end

	function C.Jump(ply, t)
		local c = running[ply]
		if not c then return end
		c.at = CurTime() - t
		local list = S[c.name].sounds
		while list and list[c.snd] and list[c.snd][1] < t do c.snd = c.snd + 1 end
		Tell(ply, c.name, t, c.info)
	end

	function C.Start(ply, name, done, off, wep, info)
		if running[ply] or not S[name] or not Fit(ply, wep) then return false end
		local c = { name = name, at = CurTime(), last = CurTime(), done = done, off = off, wep = wep, snd = 1, info = info }
		running[ply], ply.hgCraft = c, c
		Tell(ply, name, 0, info)
		return true
	end

	hook.Add("Think", "hg_craft", function()
		if next(running) == nil then return end
		local now = CurTime()
		for ply, c in pairs(running) do
			local scene = S[c.name]
			if not Fit(ply, c.wep) then C.Stop(ply)
			else
				local t = now - c.at
				local s = scene.sounds and scene.sounds[c.snd]
				if s and t >= s[1] then
					c.snd = c.snd + 1
					ply:EmitSound(s[2], s[3], s[4] + math.random(-4, 4), 0.8)
				end
				if scene.think then scene.think(ply, c, t, now - c.last) end
				c.last = now
				if t >= scene.len and running[ply] == c then C.Stop(ply, true) end
			end
		end
	end)
	-- a knock takes it out of the hands
	hook.Add("HomigradDamage", "hg_craft", function(ply, dmg)
		if running[ply] and dmg:GetDamage() > 3 then C.Stop(ply) end
	end)
	hook.Add("PlayerDisconnected", "hg_craft", function(ply) running[ply] = nil end)
	-- no punching with the hands full
	hook.Add("StartCommand", "hg_craft", function(ply, cmd)
		local c = running[ply]
		if c then
			local down = cmd:KeyDown(IN_ATTACK)
			if down and c.up then c.tap = CurTime() end
			c.up = not down
			cmd:RemoveKey(IN_ATTACK) cmd:RemoveKey(IN_ATTACK2) cmd:RemoveKey(IN_RELOAD)
		end
	end)

	-----------------------------------------------------------------------
	-- the belt: two tourniquets on the floor, a builder of tier 2 or an engineer
	-----------------------------------------------------------------------
	local NEAR = 95

	local function Loose(ply)
		local list = {}
		for _, ent in ipairs(ents.FindInSphere(ply:GetPos() + Vector(0, 0, 20), NEAR)) do
			if ent:GetClass() == "weapon_tourniquet" and not IsValid(ent:GetOwner()) and not IsValid(ent:GetParent()) and not ent.hgCraftBy then
				local tr = util.TraceLine({ start = ply:EyePos(), endpos = ent:WorldSpaceCenter(), filter = { ply, ent }, mask = MASK_SOLID_BRUSHONLY })
				if not tr.Hit then list[#list + 1] = ent end
			end
		end
		table.sort(list, function(a, b) return a:GetPos():DistToSqr(ply:GetPos()) < b:GetPos():DistToSqr(ply:GetPos()) end)
		return list
	end

	local function Take(ply, ent)
		local rec = { by = ply, at = CurTime(), pos = ent:WorldSpaceCenter(), ang = ent:GetAngles(), model = ent:GetModel() or "", scale = ent:GetModelScale() or 1, big = false }
		ent:Remove()
		ply.fracGrabNext = 0
		hg.ItemGrab(ply, rec)
		ply:EmitSound("npc/footsteps/softshoe_generic6.wav", 60, math.random(95, 110), 0.8)
	end

	local function GiveBack(ply, n)
		if not IsValid(ply) then return end
		local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		for i = 1, n do
			local ent = ents.Create("weapon_tourniquet")
			if IsValid(ent) then
				ent:SetPos(rag:WorldSpaceCenter() + VectorRand() * 6)
				ent:SetAngles(AngleRand())
				ent.IsSpawned = true
				ent:Spawn()
			end
		end
	end

	concommand.Add("hg_craft_belt", function(ply)
		if not IsValid(ply) or not hg.Prosthetics or not hg.Prosthetics.CanCraft(ply) then return end
		if (ply.hgCraftNext or 0) > CurTime() or running[ply] then return end
		ply.hgCraftNext = CurTime() + 1
		if hg.HasMeleeHolster and hg.HasMeleeHolster(ply) then ply:Notify("I already have something to carry a melee weapon on.", 3) return end
		local two = Loose(ply)
		if #two < 2 then ply:Notify("I need two tourniquets on the floor in front of me.", 3) return end
		local hands = ply:GetWeapon("weapon_hands_sh")
		if IsValid(hands) and ply:GetActiveWeapon() ~= hands then ply:SelectWeapon("weapon_hands_sh") ply:SetActiveWeapon(hands) end
		if not Fit(ply) then return end
		two[1].hgCraftBy, two[2].hgCraftBy = ply, ply
		ply.hgCraftNext = CurTime() + 7

		Take(ply, two[1])
		timer.Simple(1.25, function()
			local second = IsValid(two[2]) and not IsValid(two[2]:GetOwner())
			if not Fit(ply) or not second then
				GiveBack(ply, 1)
				if IsValid(two[2]) then two[2].hgCraftBy = nil end
				return
			end
			Take(ply, two[2])
			timer.Simple(1.3, function()
				local ok = Fit(ply) and C.Start(ply, "belt", function()
					ply.inventory = ply:GetNetVar("Inventory", ply.inventory) or {}
					ply.inventory["Weapons"] = ply.inventory["Weapons"] or {}
					ply.inventory["Weapons"]["hg_melee_belt"] = true
					ply:SetNetVar("Inventory", ply.inventory)
					ply:Notify("That will hold a melee weapon.", 3)
				end, function() GiveBack(ply, 2) end)
				if not ok then GiveBack(ply, 2) end
			end)
		end)
	end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
local busy = {}

net.Receive("hg_craft", function()
	local ply, name, from, info = net.ReadEntity(), net.ReadString(), net.ReadFloat(), net.ReadString()
	if not IsValid(ply) then return end
	local old = ply.hgCraft
	if old and from > 0 and old.name == name then old.at, old.jumped = CurTime() - from, true return end
	if old and old.models then for _, m in pairs(old.models) do SafeRemoveEntity(m) end end
	ply.hgCraft = S[name] and { name = name, at = CurTime(), models = {}, info = info } or nil
	busy[ply] = ply.hgCraft
end)

hook.Add("Think", "hg_craft", function()
	for ply, c in pairs(busy) do
		if not IsValid(ply) or ply.hgCraft ~= c or CurTime() > c.at + S[c.name].len + 0.1 then
			for _, m in pairs(c.models) do SafeRemoveEntity(m) end
			busy[ply] = nil
			if IsValid(ply) and ply.hgCraft == c then ply.hgCraft = nil end
		end
	end
end)

-- a model of a scene, made once and only drawn by it
function C.Model(c, key, mdl)
	local m = c.models[key]
	if m == nil then
		-- (IsValidModel says no until the model was loaded once)
		m = file.Exists(mdl, "GAME") and ClientsideModel(mdl, RENDERGROUP_OPAQUE) or false
		if m then m:SetNoDraw(true) end
		c.models[key] = m
	end
	return IsValid(m) and m or nil
end

local R, Lf = {}, {}
local function Dir(fr, x, y, z) return fr.fwd * x + fr.right * y + fr.up * z end

function hg.CraftHands(ply, ent, wpn)
	local c = ply.hgCraft
	local H = hg.FracHands
	local scene = c and S[c.name]
	if not c or ent ~= ply or not H or not IsValid(wpn) or not (scene.holds and scene.holds[wpn:GetClass()] or not scene.holds and H.EMPTY[wpn:GetClass()]) then return end
	local t = CurTime() - c.at
	if t < 0 or t > scene.len then return end
	local fr = H.Frame(ply)
	if not fr then return end
	if scene.hands then scene.hands(ply, wpn, c, t, fr, H) return end
	local w = scene.pose(t, R, Lf)
	c.w = w
	if w <= 0 then return end
	for i = 1, 2 do
		local side, p = i == 1 and "R" or "L", i == 1 and R or Lf
		local at = fr.mid + Dir(fr, p[1], p[2], p[3])
		local ang = H.PalmAngle(Dir(fr, p[4], p[5], p[6]), Dir(fr, p[7], p[8], p[9]))
		ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
		local wrist = H.Reach(fr, side, H.WristFor(at, ang), 22)
		local pole = H.ElbowFor(fr, side, wrist, ang)
		ang = H.Bend((wrist - H.Elbow(ply, fr[side], pole, wrist)):GetNormalized(), ang)
		H.Pole(ply, side, pole, w)
		H.Place(ply, wpn, side, wrist, ang, w)
		local g = p.grip
		H.Fingers(ply, side, { -4 - 32 * g, -8 - 38 * g, -5 - 24 * g, w = w, thumb = Angle(0, -14 * (1 - g), 0) })
	end
end

-- after the arms are solved
function hg.CraftAfterIK(ply)
	local c = ply.hgCraft
	local scene = c and S[c.name]
	if scene and scene.after and c.n == FrameNumber() then scene.after(ply, c, CurTime() - c.at, hg.FracHands) end
end

function C.Body(ply)
	local c = ply.hgCraft
	if not c or not S[c.name].body then return end
	local t = CurTime() - c.at
	if t >= 0 and t < S[c.name].len then return S[c.name].body(t) end
end

-- the middle of a closed hand, as it is drawn
local function Palm(ply, side)
	local b = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local m = b and ply:GetBoneMatrix(b)
	if not m then return end
	local ang = m:GetAngles()
	return m:GetTranslation() + ang:Forward() * 3.6 + ang:Right() * 1.4, ang
end
C.Palm = Palm

local strap = CreateMaterial("hg_craft_strap3", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$nocull"] = 1 })

-- a flat band through some points
function C.Band(points, width, r, g, b)
	local mid = points[math.ceil(#points / 2)]
	local lit = render.ComputeLighting(mid, vector_up) + render.GetAmbientLightColor() * 0.6
	local bright = math.max(lit.x, lit.y, lit.z, 0.001)
	lit = lit * (math.min(bright, 1) * 0.82 / bright) -- (light in the sun goes far past 1)
	local col = Color(clamp(r * lit.x, 0, 255), clamp(g * lit.y, 0, 255), clamp(b * lit.z, 0, 255))
	-- darker at the edges, so it reads as a band and not as a line
	local edge = Color(col.r * 0.62, col.g * 0.62, col.b * 0.62)
	local near = (EyePos() - mid):GetNormalized() * 0.06
	render.SetMaterial(strap)
	for pass = 1, 2 do
		render.StartBeam(#points)
		for i, p in ipairs(points) do render.AddBeam(pass == 1 and p or p + near, pass == 1 and width or width * 0.66, i, pass == 1 and edge or col) end
		render.EndBeam()
	end
end

S.belt.draw = function(ply, c, t)
	local r, l = Palm(ply, "R"), Palm(ply, "L")
	if not r or not l then return end
	local across = r - l
	local d = across:Length()
	if d < 0.5 or d > 60 then return end
	across:Div(d)
	local up = across:Angle():Up()
	local pts = {}
	local wind = clamp((t - 0.5) / 1.6, 0, 1)
	local pulled = E((t - 2.2) / 0.13)
	local waist = E((t - 2.95) / 0.45)
	-- the loose end hangs down until it is wound up
	if t < 2.15 then
		local n = 7
		for i = 0, n do
			local k = i / n
			pts[#pts + 1] = l + Vector(0, 0, -(9 - 7 * wind) * k) + across * (-1.4 * sin(k * 2.4) * (1 - wind)) + up * (0.6 * sin(t * 5 + k * 3) * k * (1 - wind))
		end
		C.Band(pts, 1.5, 172, 46, 38)
		pts = {}
	end
	-- from hand to hand, slack until it is pulled
	local n = 9
	local slack = (1 - pulled) * 3.2 + waist * 2.4
	local fwd = waist > 0 and ply:EyeAngles() or nil
	if fwd then fwd.p = 0 fwd = fwd:Forward() end
	for i = 0, n do
		local k = i / n
		local p = LerpVector(k, l, r) + Vector(0, 0, -slack * sin(k * pi) * (1 - waist))
		if fwd then p = p + fwd * (sin(k * pi) * 4.5 * waist) end
		pts[#pts + 1] = p
	end
	C.Band(pts, 1.6, 166, 44, 36)
	-- the turns round the bundle in the left hand
	local turns = wind * 3 * (1 - E((t - 2.95) / 0.3))
	if turns > 0.1 then
		pts = {}
		local n2 = math.ceil(turns * 9)
		local fwd2 = across:Cross(up)
		for i = 0, n2 do
			local a = i / 9 * 2 * pi
			pts[#pts + 1] = l + across * (1.6 + i / 9 * 0.8) + (up * cos(a) + fwd2 * sin(a)) * (1.25 - 0.25 * pulled)
		end
		C.Band(pts, 1.1, 150, 38, 32)
	end
end

hook.Add("PostDrawOpaqueRenderables", "hg_craft", function(depth, sky)
	if depth or sky or next(busy) == nil then return end
	for ply, c in pairs(busy) do
		local scene = S[c.name]
		local t = CurTime() - c.at
		if IsValid(ply) and not ply:IsDormant() and scene.draw and (scene.always and (c.w or 0) > 0 or (c.w or 0) > 0.55 and t > 0.12 and t < scene.len - 0.12) then scene.draw(ply, c, t) end
	end
end)

-- in the radial menu while two of them lie there
hook.Add("radialOptions", "hg_craft_belt", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() or ply.organism and ply.organism.otrub then return end
	if not hg.Prosthetics or not hg.Prosthetics.CanCraft(ply) or hg.HasMeleeHolster and hg.HasMeleeHolster(ply) then return end
	local n = 0
	for _, ent in ipairs(ents.FindByClass("weapon_tourniquet")) do
		if not IsValid(ent:GetOwner()) and ent:GetPos():DistToSqr(ply:GetPos()) < 95 * 95 then n = n + 1 end
	end
	if n >= 2 then
		hg.radialOptions[#hg.radialOptions + 1] = { function() RunConsoleCommand("hg_craft_belt") end, "Craft melee belt (2 tourniquets)" }
	elseif n == 1 and hg.occs and hg.occs.Tier(ply, "engineer") >= 3 then
		hg.radialOptions[#hg.radialOptions + 1] = { function() end, "Melee belt: needs 2 tourniquets on the floor" }
	end
end)