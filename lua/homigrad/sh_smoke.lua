-- A lit cigarette (out of weapon_hg_cigs). It is not a weapon: it burns between two fingers of a hand
-- that is free: the right one when there is nothing in them, the left one next to a pistol. When both
-- are needed it stays in the corner of the mouth. Every few seconds it is drawn on, now and then the
-- ash is tapped off. Fists up or R with empty hands: it is flicked away.
-- Where it lands it is hot for a while yet: oil on the floor (liquidystuff/sh_liquidystuff.lua) catches fire
-- org.hgNic: each drag puts a little in. Some of it calms and steadies the aim, one cigarette
-- after the other makes them cough and shake
--
-- How it moves: every arm has a path through a few poses (Track), which it runs along without stopping
-- at each of them. The elbow goes first, the wrist and then the fingers come after it, and all of it
-- has weight (Spring): whatever it is torn out of, it never jumps. Back, shoulders and head have a path
-- of their own on the same clock. Between two drags the arm just hangs there and swings with the steps.
-- The model of the packet has an animation too ("eat"): how the fingers go round the packet and the
-- lighter is read off from that
hg = hg or {}
hg.Smoke = hg.Smoke or {}
local S = hg.Smoke
S.LEN, S.CYC, S.T0 = 84, 13, 5.77 -- seconds it burns, from one drag to the next, until it goes round in circles
S.FLICK, S.FLICKED = 0.6, 1.15 -- when it leaves the fingers, when the hand is done
local clamp, min, max, sin, floor = math.Clamp, math.min, math.max, math.sin, math.floor
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

S.HOT = 14 -- so long one on the floor still glows
-- how it leaves the finger: a flat bow to the side and away. The server lets it fly as well (it has to know
-- where it lands), so what is left to chance comes from the moment it was flicked and is the same for everybody
function S.Away(ply, at, left)
	local e, n = ply:EyeAngles(), floor(at * 4 + 0.5) % 4096
	local function R(k) local x = sin(n * 12.9898 + k * 78.233) * 43758.5453 return (x - floor(x)) * 28 - 14 end
	return ply:GetVelocity() + e:Forward() * 180 + e:Right() * (left and -45 or 45) + Vector(R(1), R(2), 70 + R(3))
end
-- one step of its way. What it hit, and how hard
function S.Fly(b, dt, filter)
	b.vel.z = b.vel.z - 560 * dt
	local to = b.pos + b.vel * dt
	local tr = util.TraceLine({ start = b.pos, endpos = to, mask = MASK_SOLID_BRUSHONLY, filter = filter })
	if not tr.Hit or tr.StartSolid then b.pos = to return end
	b.pos = tr.HitPos + tr.HitNormal * 0.2
	local hard = b.vel:Length()
	b.vel = (b.vel - tr.HitNormal * (2 * b.vel:Dot(tr.HitNormal))) * 0.28
	if tr.HitNormal.z > 0.6 and hard < 60 then b.still = true end
	return tr, hard
end

function S.Of(ply)
	local at = ply:GetNWFloat("hgCigAt", 0)
	if at <= 0 or CurTime() - at > S.LEN then return end
	return CurTime() - at
end
-- which drag this is, seconds into it, and when it is breathed out again
function S.Drag(t)
	if t < S.T0 then return 0, t - 0.1, 4 end
	t = t - S.T0
	return 1 + floor(t / S.CYC), t % S.CYC - 3, 3.6
end

if SERVER then
	local GOOD = { "That's better.", "Breathe. Just breathe.", "My hands stopped shaking.", "I needed that." }
	local BAD = { "I've had enough of these.", "My chest is burning.", "I can't stop coughing.", "I feel sick." }
	local CIG = "weapons/stalker/cigstandalone/ciga0"
	local function Say(ply, l, id) if ply.Notify and not ply.organism.otrub then ply:Notify(l[math.random(#l)], 6, id, 0) end end

	function S.Light(ply, from)
		ply:SetNWFloat("hgCigFlick", 0)
		ply:SetNWFloat("hgCigAt", CurTime())
		ply.hgCigDrag, ply.hgCigFrom = -1, { hgLaced = from and from.hgLaced and table.Copy(from.hgLaced), ConsumePoisoned_KCN = from and from.ConsumePoisoned_KCN, PoisonKCNOrganism = from and from.PoisonKCNOrganism, IsValid = function() return true end }
	end
	-- the ones that were thrown away, for as long as they are hot
	local butts = {}
	local function Touch(b)
		if not hg.gasolinePath or not hg.gasolinePath[1] or not hg.oil or not hg.oil.Near then return end
		local wet
		-- (as wide as the puddle looks)
		hg.oil.Near(b.pos, 40, function(p)
			if p[2] == false and p[1]:DistToSqr(b.pos) < clamp(p[6] * 1.5, 15, 40) ^ 2 then wet = p return true end
		end)
		if not wet then return end
		sound.Play("ambient/fire/ignite.wav", b.pos, 70, math.random(96, 108), 0.7)
		hg.oil.Ignite(wet[1], 4, b.who)
		return true
	end
	local function Fall()
		local now = CurTime()
		for i = #butts, 1, -1 do
			local b = butts[i]
			local gone = now - b.at > S.HOT
			if not gone and not b.still then
				local dt = min(now - b.last, 0.15)
				b.last = now
				if S.Fly(b, dt) then gone = Touch(b) end
				if bit.band(util.PointContents(b.pos), CONTENTS_WATER) ~= 0 then gone = true end
			elseif not gone and (b.look or 0) < now then
				-- it lies there, and oil comes to it
				b.look = now + 0.25
				gone = Touch(b)
			end
			if gone then table.remove(butts, i) end
		end
		if not butts[1] then hook.Remove("Think", "hg_smoke_butts") end
	end
	local function Lands(ply, pos, vel)
		if #butts > 40 then table.remove(butts, 1) end
		butts[#butts + 1] = { pos = pos, vel = vel, at = CurTime(), last = CurTime(), who = ply }
		hook.Add("Think", "hg_smoke_butts", Fall)
	end
	hook.Add("PostCleanupMap", "hg_smoke_butts", function() butts = {} end)

	-- fell: out of the mouth or the hand of somebody who is down
	function S.Stop(ply, fell)
		if ply:GetNWFloat("hgCigAt", 0) <= 0 then return end
		if fell and ply:WaterLevel() < 2 then
			local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
			local m = body:LookupBone("ValveBiped.Bip01_Head1")
			m = m and body:GetBoneMatrix(m)
			Lands(ply, m and m:GetTranslation() + ply:GetForward() * 5 or ply:EyePos(), ply:GetVelocity() + ply:GetForward() * 22)
		end
		ply:SetNWFloat("hgCigAt", 0)
	end
	function S.Flicking(ply) return CurTime() - ply:GetNWFloat("hgCigFlick", 0) < S.FLICKED end
	-- away with it. True when there was one
	function S.Flick(ply)
		if not S.Of(ply) or S.Flicking(ply) then return false end
		local at, wep = CurTime(), ply:GetActiveWeapon()
		local left = IsValid(wep) and not wep.GetFists -- (something in the right hand: it was in the other one)
		ply:SetNWFloat("hgCigFlick", at)
		timer.Simple(S.FLICK, function()
			-- (what goes over the network is not as exact as the clock)
			if not IsValid(ply) or math.abs(ply:GetNWFloat("hgCigFlick", 0) - at) > 0.05 then return end
			if S.Of(ply) then
				local e = Angle(0, ply:EyeAngles().y, 0)
				Lands(ply, ply:EyePos() + e:Forward() * 25 + e:Right() * (left and -7 or 6) - vector_up * 14, S.Away(ply, at, left))
			end
			S.Stop(ply)
			ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 48, 130, 0.35)
		end)
		return true
	end
	-- it is flicked away first and the fists come up after it (weapon_hands_sh.lua)
	function S.FistsAfter(ply, wep)
		if not S.Flick(ply) then return end
		timer.Simple(S.FLICK + 0.12, function()
			if not IsValid(ply) or not IsValid(wep) or not ply:Alive() or ply:GetActiveWeapon() ~= wep or wep:GetFists() or IsValid(ply.FakeRagdoll) then return end
			wep:SetFists(true)
			wep:SetNextDown(CurTime() + 7)
			wep:DoBFSAnimation("Draw", 1)
		end)
	end

	timer.Create("hg_smoke", 0.2, 0, function()
		for _, ply in player.Iterator() do
			if ply:GetNWFloat("hgCigAt", 0) <= 0 then continue end
			local t, org = S.Of(ply), ply.organism
			if not t or not org or not ply:Alive() or org.otrub or ply:WaterLevel() > 2 then S.Stop(ply, true) continue end
			if S.Flicking(ply) then continue end
			local wep = ply:GetActiveWeapon()
			local bare = IsValid(wep) and wep.GetFists
			-- (fists that came up in some other way; and the end of it goes the same way as any other)
			if bare and (wep:GetFists() or t > S.LEN - 1.6) and not IsValid(ply.FakeRagdoll) then S.Flick(ply) continue end
			local n, s = S.Drag(t)
			if s < 0 or n == ply.hgCigDrag then continue end
			ply.hgCigDrag = n
			if IsValid(wep) and wep.Bottle and wep:GetDrinkAt() > 0 then continue end
			hg.Drugs.Pass(ply.hgCigFrom, ply, 1 / 7)
			local nic = (org.hgNic or 0) + 0.11
			org.hgNic = nic
			if n > 0 then hg.GetCurrentCharacter(ply):EmitSound(CIG .. "4.ogg", 60, math.random(97, 103), 1)
			else timer.Simple(3.75, function() if IsValid(ply) and ply:Alive() and S.Of(ply) then hg.GetCurrentCharacter(ply):EmitSound(CIG .. "3.ogg", 60, 100, 1) end end) end
			if nic < 1 then
				for _, k in ipairs({ "fear", "anxiety", "anger", "despair" }) do if org[k] then org[k] = max(org[k] - 0.14, 0) end end
				if org.adrenaline then org.adrenaline = max(org.adrenaline - 0.3, 0) end
				if n == 2 then Say(ply, GOOD, "smoke") end
			else
				timer.Simple(math.Rand(3.9, 4.6), function()
					if not IsValid(ply) or not ply:Alive() then return end
					local f = ThatPlyIsFemale and ThatPlyIsFemale(ply)
					hg.GetCurrentCharacter(ply):EmitSound("ambient/voices/cough" .. math.random(4) .. ".wav", 62, (f and 126 or 98) + math.random(-4, 4), 0.4)
					ply:ViewPunch(Angle(5, math.Rand(-2, 2), 0))
					if org.stamina then org.stamina[1] = max(org.stamina[1] - 12, 0) end
					if math.random(3) == 1 then Say(ply, BAD, "smoke_bad") end
				end)
			end
		end
	end)
	hook.Add("PlayerSpawn", "hg_smoke", function(ply) if not OverrideSpawn then S.Stop(ply) end end)
	hook.Add("PlayerDeath", "hg_smoke", function(ply) if not OverrideSpawn then S.Stop(ply, true) end end)
	return
end

-- how much the view shakes (cl_camera.lua)
function hg.NicotineSway()
	local n = LocalPlayer():GetNWFloat("hgNic", 0)
	-- (and drink: sh_alcohol.lua)
	local k = 1 + 1.8 * (hg.Booze and hg.Booze.SelfK or 0)
	if n <= 0 then return k end
	return k * (n < 1 and 1 - 0.3 * min(n * 2.5, 1) or 1 + 0.9 * min(n - 0.9, 1))
end

---------------------------------------------------------------------------
-- the animation: a model nobody sees plays it, its hands are read off
---------------------------------------------------------------------------
local RIG, LAST, FPS = "models/weapons/stalker/cigarette/v_cigarettestandalone.mdl", 1125, 30
local RM = Vector(5.7, -1.05, -3) -- where the filter is between the lips, seen from the eyes (forward, left, up)
local rig, bones, noRig
local READ = { L = "ValveBiped.Bip01_L_Hand", R = "ValveBiped.Bip01_R_Hand", cig = "cig_body", pack = "wpn_body", lid = "cig_krishka" }

local function Rig()
	if IsValid(rig) then return rig end
	if noRig then return end
	rig = ClientsideModel(RIG, RENDERGROUP_OTHER)
	if not IsValid(rig) then return end
	rig:SetNoDraw(true)
	rig:SetPos(vector_origin)
	rig:SetAngles(angle_zero)
	local seq = rig:LookupSequence("eat")
	if not seq or seq < 0 then noRig = true rig:Remove() return end
	rig:ResetSequence(seq)
	rig:SetPlaybackRate(0)
	bones = { F = { L = {}, R = {} } }
	for k, name in pairs(READ) do bones[k] = rig:LookupBone(name) end
	for side, t in pairs(bones.F) do
		for f = 0, 4 do
			t[f] = {}
			for j, n in ipairs({ "", "1", "2" }) do t[f][j] = rig:LookupBone("ValveBiped.Bip01_" .. side .. "_Finger" .. f .. n) end
		end
	end
	return rig
end

-- { L = { p, a, f = fingers }, R, cig = { p, a }, pack, lid } at a frame
local last = {}
function S.Read(f)
	f = floor(clamp(f, 0, LAST) * 4) / 4
	if last.frame == f then return last end
	local m = Rig()
	if not m then return end
	m:SetCycle(f / LAST)
	m:InvalidateBoneCache()
	m:SetupBones()
	local o = { frame = f }
	for k in pairs(READ) do
		local bm = bones[k] and m:GetBoneMatrix(bones[k])
		if not bm then return end
		o[k] = { bm:GetTranslation(), bm:GetAngles() }
	end
	for side, t in pairs(bones.F) do
		local fingers = {}
		for i = 0, 4 do
			local was = o[side][2]
			fingers[i] = {}
			for j = 1, 3 do
				local bm = t[i][j] and m:GetBoneMatrix(t[i][j])
				if bm then
					local a = bm:GetAngles()
					fingers[i][j] = select(2, WorldToLocal(vector_origin, a, vector_origin, was))
					was = a
				end
			end
		end
		o[side].f = fingers
	end
	last = o
	return o
end

local function MixA(w, a, b)
	if w <= 0 then return a elseif w >= 1 then return b end
	local f, r = LerpVector(w, a:Forward(), b:Forward()), LerpVector(w, a:Right(), b:Right())
	if f:LengthSqr() < 0.01 or r:Cross(f):LengthSqr() < 0.01 then return LerpAngle(w, a, b) end
	return f:GetNormalized():AngleEx(r:Cross(f):GetNormalized())
end
S.MixA = MixA

function S.Mouth(ply, ent)
	ent = ent or ply
	if hg.InOwnEyes and hg.InOwnEyes(ply) then return LocalToWorld(RM, angle_zero, EyePos(), EyeAngles()), true end
	local b = ent:LookupBone("ValveBiped.Bip01_Head1")
	local m = b and ent:GetBoneMatrix(b)
	if not m then return ply:EyePos() end
	return m:GetTranslation() + m:GetAngles():Right() * 4.7 + m:GetAngles():Forward() * 0.7
end
-- where the animation's eyes are. near: 1 at the lips; hands that are down do not follow the look all the way
function S.Eyes(ply, ent, near)
	local mouth, own = S.Mouth(ply, ent)
	if own then
		local e = EyeAngles()
		return EyePos(), Angle(e.p * Lerp(near, 0.6, 1), e.y, e.r * near)
	end
	local e = ply:EyeAngles()
	local a = Angle(clamp(math.NormalizeAngle(e.p), -55, 55) * Lerp(near, 0.35, 0.8), e.y, 0)
	return mouth - LocalToWorld(RM, angle_zero, vector_origin, a), a
end

-- the fingers of a frame on somebody's hand
function S.Fingers(ent, side, fingers, w, flip)
	local H = hg.FracHands
	local hand = H.BoneMat(ent, "ValveBiped.Bip01_" .. side .. "_Hand")
	if not hand or not H.Chain then return end
	for i = 0, 4 do
		local t = fingers[i]
		H.Chain(ent, "ValveBiped.Bip01_" .. side .. "_Finger" .. i, hand, function(la, j)
			local a = t[j]
			if not a then return end
			if flip then a = Angle(-a.p, a.y, -a.r) end
			local o = w >= 1 and a or LerpAngle(w, la, a)
			la.p, la.y, la.r = o.p, o.y, o.r
		end)
	end
end

---------------------------------------------------------------------------
-- the cigarette, the packet and its lid: one model, every part where it is told to be
---------------------------------------------------------------------------
local GLOW = Material("sprites/light_glow02_add")
local ONE, NONE = Vector(1, 1, 1), Vector(0.001, 0.001, 0.001)
local prop, ids, parts = nil, nil, {}
local function Prop()
	if IsValid(prop) then return prop end
	prop = ClientsideModel(RIG, RENDERGROUP_OTHER)
	if not IsValid(prop) then return end
	prop:SetNoDraw(true)
	ids = {}
	for _, n in ipairs({ "cig_body", "cig_out_1", "wpn_body", "cig_krishka" }) do ids[n] = prop:LookupBone(n) end
	prop:AddCallback("BuildBonePositions", function(e)
		for n, id in pairs(ids) do
			local m, p = e:GetBoneMatrix(id), parts[n]
			if m then
				if p then m:SetTranslation(p[1]) m:SetAngles(p[2]) end
				m:SetScale(p and ONE or NONE)
				e:SetBoneMatrix(id, m)
			end
		end
	end)
	return prop
end
local function DrawParts(at)
	local m = Prop()
	if not m then return end
	m:SetPos(at)
	m:InvalidateBoneCache()
	m:SetupBones()
	m:DrawModel()
end

-- burnt 0..1, hot 0..1. Returns the tip
function S.DrawCig(pos, ang, burnt, hot)
	local along = -ang:Right()
	local long = Lerp(burnt, 1.55, -0.4)
	parts = { cig_body = { pos, ang }, cig_out_1 = { pos + along * (long - 3.05), along:AngleEx(ang:Up()) } }
	DrawParts(pos)
	local tip = pos + along * long
	if hot > 0 then
		render.SetMaterial(GLOW)
		render.DrawSprite(tip, 0.9 + 1.9 * hot, 0.9 + 1.9 * hot, Color(255, 92, 26, 90 + 165 * hot))
		render.DrawSprite(tip, 0.5 + 0.3 * hot, 0.5 + 0.3 * hot, Color(255, 190, 110, 120 * hot))
	end
	return tip
end
function S.DrawPack(pack, lid)
	parts = { wpn_body = pack, cig_krishka = lid }
	DrawParts(pack[1])
end

---------------------------------------------------------------------------
-- smoke, ash, and the ones that lie about
---------------------------------------------------------------------------
local function Puff(st, pos, vel, a, s0, s1, life, c, g)
	st.em = st.em or ParticleEmitter(pos)
	local p = st.em and st.em:Add("particle/smokesprites_000" .. math.random(9), pos)
	if not p then return end
	c = c or 208
	p:SetVelocity(vel) p:SetGravity(Vector(math.Rand(-3, 3), math.Rand(-3, 3), g or 9)) p:SetDieTime(life) p:SetAirResistance(60)
	p:SetStartAlpha(a) p:SetEndAlpha(0) p:SetStartSize(s0) p:SetEndSize(s1) p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-0.6, 0.6)) p:SetColor(c, c + 2, c + 7)
end
local butts = {}
local function Drop(pos, ang, vel, burnt, who)
	if #butts > 14 then table.remove(butts, 1) end
	butts[#butts + 1] = { pos = Vector(pos), ang = Angle(ang), vel = vel, spin = VectorRand(-1, 1) * min(vel:Length() * 7, 900), burnt = burnt, at = CurTime(), last = CurTime(), who = who }
end
hook.Add("PostDrawOpaqueRenderables", "hg_smoke_butts", function(depth, sky)
	if sky or depth or #butts == 0 then return end
	local now, eye = CurTime(), EyePos()
	for i = #butts, 1, -1 do
		local b = butts[i]
		local age = now - b.at
		if age > 26 or age < 0 then table.remove(butts, i) continue end
		local dt = min(now - b.last, 0.15)
		b.last = now
		if not b.still and dt > 0 then
			local tr, hard = S.Fly(b, dt, b.who)
			if tr then
				b.spin = b.spin * 0.4
				-- the ember bursts on whatever it hits
				if hard > 90 then for _ = 1, 5 do local p = b.em or ParticleEmitter(b.pos) b.em = p local s = p and p:Add("sprites/light_glow02_add", b.pos)
					if s then s:SetVelocity(b.vel + VectorRand(-26, 26)) s:SetGravity(Vector(0, 0, -260)) s:SetDieTime(math.Rand(0.2, 0.5)) s:SetStartAlpha(255) s:SetEndAlpha(0) s:SetStartSize(0.5) s:SetEndSize(0.1) s:SetColor(255, 120, 40) end
				end end
				if b.still then
					-- flat on the floor
					local on = -b.ang:Right()
					on = (on - tr.HitNormal * on:Dot(tr.HitNormal)):GetNormalized()
					b.ang = tr.HitNormal:Cross(on):AngleEx(tr.HitNormal)
				end
			end
			b.ang:RotateAroundAxis(b.spin:GetNormalized(), b.spin:Length() * dt)
		end
		if eye:DistToSqr(b.pos) > 1100 * 1100 then continue end
		local hot = 0.5 * (1 - age / S.HOT)
		local tip = S.DrawCig(b.pos, b.ang, b.burnt, max(hot, 0))
		if tip and hot > 0 and (b.next or 0) < now then
			b.next = now + (b.still and 0.09 or 0.02)
			Puff(b, tip, vector_up * 7, 34 * (0.4 + hot), 0.16, 1.4, 1.3)
		end
		if b.em and age > 15 then b.em:Finish() b.em = nil end
	end
end)

---------------------------------------------------------------------------
-- how an arm moves
---------------------------------------------------------------------------
-- A pose is a row of numbers. Everything is seen from the chest, or (near = 1) from the mouth:
-- forward, out (to the arm's own side), up.
--   1-3 wrist   4 near   5-7 where the fingers point   8-10 where the palm faces   11-13 where the elbow goes
--   14 how much of it is this and not the animation underneath   15-27 fingers (cigarette hand only)
local N, FINGERS = 27, 15
local LAG = {} -- seconds each of them is late
for i = 1, N do LAG[i] = i >= 15 and 0.07 or i >= 11 and i <= 13 and -0.05 or i >= 5 and i <= 10 and 0.045 or 0 end
local HEAVY = {} -- and how fast it gives in
for i = 1, N do HEAVY[i] = i >= 15 and 15 or i >= 11 and i <= 13 and 11 or i >= 5 and i <= 10 and 13.5 or 17 end
local BN, BLAG, BHEAVY = 5, { 0, 0, 0, 0, 0.03 }, { 7, 7, 7, 7, 8.5 } -- the body: lean, twist, drop, roll, nod

-- the fingers round a cigarette: index, middle, ring, little (three joints each), apart from each other
local GRIP = { -13, -24, -12, -19, -29, -15, -31, -44, -24, -35, -50, -28, 2.5 }
local DRAW = { -5, -13, -7, -9, -16, -9, -25, -38, -20, -32, -46, -26, 2.5 } -- flat against the lips
local REACH = { -3, -9, -6, -11, -18, -12, -30, -42, -22, -36, -48, -26, 8 } -- open for it
local COCKED = { -20, -40, -24, -30, -46, -26, -38, -52, -30, -42, -55, -31, 2 }
local OPEN = { 3, -3, -2, -3, -9, -5, -22, -32, -17, -29, -40, -23, 5 }
S.GRIP = GRIP

local function Pose(p, f, n, e, near, w, g)
	local t = { p[1], p[2], p[3], near or 0, f[1], f[2], f[3], n[1], n[2], n[3], e[1], e[2], e[3], w or 1 }
	g = g or GRIP
	for i = 1, 13 do t[14 + i] = g[i] end
	return t
end
-- the same one a little further that way
local function Off(p, x, y, z, g, f)
	local t = {}
	for i = 1, N do t[i] = p[i] end
	t[1], t[2], t[3] = t[1] + x, t[2] + y, t[3] + z
	if f then t[5], t[6], t[7] = t[5] + f[1], t[6] + f[2], t[7] + f[3] end
	if g then for i = 1, 13 do t[14 + i] = g[i] end end
	return t
end
S.Pose, S.Off = Pose, Off

local LOW = Pose({ 1.4, 1.9 + 7.4, -20 }, { 0.18, -0.1, -1 }, { 0.05, -1, -0.05 }, { -1, 0.35, -0.1 }, 0, 0) -- hanging down
local BELOW = Off(LOW, 0, 0, 0) BELOW[14] = 1
local MID = Pose({ 9.4, 7.4, -9 }, { 0.86, -0.32, 0.3 }, { -0.28, -0.8, -0.5 }, { -0.25, 0.42, -0.95 }) -- in front of the belly
local UPP = Pose({ 8.1, 8.2, -2.6 }, { 0.38, -0.3, 0.88 }, { -0.62, -0.74, 0.05 }, { -0.12, 0.18, -1 }) -- beside the chest, the cigarette up
local RISE = Pose({ 9.2, 9.2, -9.5 }, { 0.72, -0.1, 0.62 }, { -0.4, -0.85, -0.2 }, { -0.35, 0.5, -0.9 })
local FALL = Pose({ 7.4, 9.6, -13 }, { 0.8, -0.12, -0.25 }, { -0.1, -0.95, -0.25 }, { -0.55, 0.42, -0.75 }) -- on the way down
local LIPS = Pose({ -0.35, 0, 0 }, { 0.2, -0.66, 0.72 }, { -0.92, -0.2, 0.34 }, { 0.1, 0.56, -0.88 }, 1, 1, DRAW)
local LEAVE = Pose({ 4.6, 3.6, -1.6 }, { 0.42, -0.5, 0.76 }, { -0.8, -0.5, 0 }, { 0.05, 0.55, -0.9 }, 0.55)
S.LOW, S.BELOW = LOW, BELOW

-- a path through poses: { { time, pose }, ... }. What goes on in the same direction is not stopped
-- on the way, what turns round comes to rest there (Fritsch and Carlson)
local function Track(keys, n)
	local T, m = { keys = keys, n = n or N }, {}
	local c = #keys
	for i = 1, T.n do
		local d, s = {}, {}
		for k = 1, c - 1 do s[k] = (keys[k + 1][2][i] - keys[k][2][i]) / (keys[k + 1][1] - keys[k][1]) end
		d[1], d[c] = 0, 0
		for k = 2, c - 1 do
			local a, b = s[k - 1], s[k]
			if a * b <= 0 then d[k] = 0 else
				local h0, h1 = keys[k][1] - keys[k - 1][1], keys[k + 1][1] - keys[k][1]
				local w1, w2 = 2 * h1 + h0, h1 + 2 * h0
				d[k] = (w1 + w2) / (w1 / a + w2 / b)
			end
		end
		m[i] = d
	end
	T.m = m
	return T
end
local function At(T, t, i)
	local keys = T.keys
	local c = #keys
	if t <= keys[1][1] then return keys[1][2][i] elseif t >= keys[c][1] then return keys[c][2][i] end
	local k = 1
	while t >= keys[k + 1][1] do k = k + 1 end
	local a, b = keys[k], keys[k + 1]
	local h = b[1] - a[1]
	local u = (t - a[1]) / h
	local u2, u3 = u * u, u * u * u
	return (2 * u3 - 3 * u2 + 1) * a[2][i] + (u3 - 2 * u2 + u) * h * T.m[i][k] + (3 * u2 - 2 * u3) * b[2][i] + (u3 - u2) * h * T.m[i][k + 1]
end
S.Track = Track

-- something with weight that is pulled to a place and does not swing past it
local function Spring(x, v, to, w, dt)
	local e = math.exp(-w * dt)
	local y = x - to
	local j = (v + y * w) * dt
	return to + (y + j) * e, (v - j * w) * e
end

local function Arm(from)
	local a = { x = {}, v = {}, goal = {}, tw = {} }
	for i = 1, N do a.x[i], a.v[i] = (from or LOW)[i], 0 end
	return a
end
-- it takes up another path from wherever it is
local function Turn(a, T, now, over)
	if a.T == T then return end
	a.from = a.from or {}
	for i = 1, N do a.from[i] = a.goal[i] or a.x[i] end
	a.since, a.over = now, over or 0.4
	a.T = T
end
local function Step(a, t, now, dt, quick)
	local k = a.since and (now - a.since) / a.over or 1
	k = k < 1 and k * k * k * (10 - 15 * k + 6 * k * k) or 1
	for i = 1, N do
		local to = At(a.T, t - LAG[i] / quick, i)
		if k < 1 then to = a.from[i] + (to - a.from[i]) * k end
		a.goal[i] = to
	end
end
local function Move(a, dt, quick) for i = 1, N do a.x[i], a.v[i] = Spring(a.x[i], a.v[i], a.goal[i], HEAVY[i] * quick, dt) end end

---------------------------------------------------------------------------
-- the hand it is in
---------------------------------------------------------------------------
-- which hand has nothing else to do: "R", "L" or nil. Second: nothing at all is wanted of it, it may hang down
local function Side(ply, wep)
	if ply.fracItem or ply.hgCraft or ply.hgDress or ply.hgPull or IsValid(ply.FakeRagdoll) or ply:InVehicle() then return end
	if IsValid(ply:GetNetVar("carryent")) or IsValid(ply:GetNetVar("carryent2")) or IsValid(ply:GetNWEntity("hgLeads")) then return end
	local R, L = hg.CanUseRightHand(ply) and "R" or nil, hg.CanUseLeftHand(ply) and "L" or nil
	if not IsValid(wep) then return R or L, true end
	if hg.FracHands.EMPTY[wep:GetClass()] then
		if wep.GetFists and wep:GetFists() then return end
		return R or L, true
	end
	if wep:GetClass() == "weapon_hg_cigs" then return R, true end
	-- a bottle in the right one (weapon_hg_beer.lua); the left is wanted for the top of it
	if wep.Bottle and wep.GetOpenAt then
		local o = wep:GetOpenAt()
		return not (o > 0 and CurTime() < o + 2.4) and L or nil
	end
	if wep.IsPistolHoldType then return wep:IsPistolHoldType() and not wep.reload and not (hg.Dual and hg.Dual.Left(ply)) and L or nil end
end

-- a number between 0 and 1 that is the same for everybody
local function Dice(ply, n, k) local x = sin((ply:EntIndex() * 12.9898 + n * 78.233 + k * 37.719) % 6283) * 43758.5453 return x - floor(x) end

-- One round of it: 13 seconds, the drag starts at 3 and is let out at 6.6 (S.Drag).
-- No two are the same: how high the hand waits, how long, whether the ash is tapped off
local function Ends(ply, n) return n > 0 and Dice(ply, n, 1) < 0.74 end -- does it hang down at the end of this one
local function Round(ply, n, loose)
	local function R(k, a) return (Dice(ply, n, k) - 0.5) * 2 * a end
	local rest = loose and LOW or Off(MID, 0, R(9, 0.7), R(10, 0.8))
	local function Wait(m) return loose and Ends(ply, m) and LOW or loose and Off(UPP, 0.5, 0.4, -1.2) or Off(MID, 0, (Dice(ply, m, 9) - 0.5) * 1.4, (Dice(ply, m, 10) - 0.5) * 1.6) end
	local was, will = Wait(n - 1), Wait(n)
	local ash = Dice(ply, n, 2) < 0.6
	local late = R(3, 0.12)
	local up = Off(UPP, R(4, 0.9), R(5, 0.8), R(6, 1.2))
	local k = {
		{ 0, was }, { 1.62 + late, was },
		{ 2.2 + late * 0.5, was[14] < 0.5 and RISE or Off(LEAVE, 0.4, 1.8, -0.9) },
		{ 2.93, LIPS }, { 3.9, Off(LIPS, 0.12, 0, -0.06) }, { 4.78, LIPS },
		{ 5.22, LEAVE },
		{ 5.95 + late, up }, { 8.2 + late, Off(up, 0.7, 0.5, -1, nil, { 0.12, 0.1, -0.08 }) },
	}
	local b = {
		{ 0, { 0, 0, 0, 0, 0 } }, { 1.55, { 0, 0, 0, 0, 0 } }, { 2.1, { -0.8, 2.2, 0, 0.6, -0.5 } },
		{ 2.95, { 2.2, -3, 0.25, -0.6, 6 } }, { 4, { 0.6, -2.6, 0.1, -0.4, 4.4 } }, { 4.78, { -0.8, -2, 0, 0, 3 } },
		{ 5.7, { -2, 0.6, 0, 0.5, -2 } }, { 6.6, { -2.2, 1.4, 0, 0.7, -5 } }, { 7.3, { 0.2, 2, 0.3, 0.5, -8.5 } }, { 8.2, { 1.8, 1, 0.55, 0.2, -4 } },
	}
	local taps
	if ash then
		-- held out to the side, looked at, and tapped twice
		local o = Off(MID, 0.6, 2.4, 0.3, nil, { 0, 0.3, -0.3 })
		local tap = Off(o, 0.1, 0.1, -0.7, { -14, -34, -20, -19, -36, -22, -31, -44, -24, -35, -50, -28, 1 }, { 0, 0, -0.3 })
		for _, q in ipairs({ { 9.15, o }, { 9.4, o }, { 9.52, tap }, { 9.68, o }, { 9.82, tap }, { 10, o }, { 10.3, Off(o, -0.4, -0.5, 0.3) } }) do k[#k + 1] = q end
		for _, q in ipairs({ { 9.2, { 2.4, -4, 0.5, -0.8, 8 } }, { 10, { 2.2, -3.6, 0.5, -0.8, 7.5 } } }) do b[#b + 1] = q end
		taps = { 9.6, 9.9 }
	elseif not loose or not Ends(ply, n) then
		k[#k + 1] = { 9.9 + late, Off(up, -0.3, -0.6, -2.4) }
	else
		k[#k + 1] = { 9 + late, Off(up, 0.8, 0.8, -2.2) }
	end
	if will == LOW then k[#k + 1] = { 11.1 + late, FALL } k[#k + 1] = { 12 + late, LOW } else k[#k + 1] = { 11.4 + late, will } end
	k[#k + 1] = { 13, will }
	b[#b + 1] = { 11, { 0.3, R(7, 1.6), 0.1, R(8, 0.8), 0 } } b[#b + 1] = { 13, { 0, 0, 0, 0, 0 } }
	return { T = Track(k), B = Track(b, BN), taps = taps, n = n, loose = loose }
end

-- out of the mouth: closed round it at 0.98
local TAKE_AT, TAKEN = 0.98, 2.8
local TAKE = Track({ { 0, LOW }, { 0.08, LOW }, { 0.54, Off(RISE, 0.6, -0.4, 1.5, REACH) }, { 0.9, Off(LIPS, 0.25, 0.1, 0, REACH) }, { 1.06, Off(LIPS, 0, 0, 0, DRAW) }, { 1.34, LIPS }, { 1.76, LEAVE }, { 2.4, UPP }, { 2.8, UPP } })
local TAKE_B = Track({ { 0, { 0, 0, 0, 0, 0 } }, { 0.45, { -0.6, 1.8, 0, 0.5, 0 } }, { 1, { 1.6, -2.6, 0.2, -0.5, 4.5 } }, { 1.85, { -1.4, -0.4, 0, 0.3, 0 } }, { 2.8, { -1.6, 0.8, 0, 0.5, -3 } } }, BN)
local HOLD = Track({ { 0, UPP }, { 6, Off(UPP, 0.5, 0.4, -1.2) } })
local HOLD_B = Track({ { 0, { -1.8, 1, 0, 0.6, -4 } }, { 4.2, { -2, 1.2, 0, 0.6, -5 } }, { 4.9, { 0.4, 1.6, 0.3, 0.4, -8 } }, { 5.8, { 0, 0, 0, 0, 0 } } }, BN) -- (on the clock of the cigarette)
-- somebody needs that hand: back between the lips
local PUT_AT, PUT_LEN = 0.3, 0.72
local PUT = Track({ { 0, Off(LEAVE, 0.4, 1.6, -2.4) }, { 0.24, LIPS }, { 0.32, Off(LIPS, 0, 0, 0, REACH) }, { 0.46, Off(LEAVE, 0.6, 1.8, -2, REACH) }, { 0.72, LOW } })
local GONE = Track({ { 0, LOW }, { 1, LOW } })
local NOTHING = Track({ { 0, { 0, 0, 0, 0, 0 } }, { 1, { 0, 0, 0, 0, 0 } } }, BN)
-- no throw: drawn in a little, the wrist tips over, the finger snaps it away and the arm just falls
local COCK = Pose({ 8.2, 6.2, -5.4 }, { 0.5, -0.38, 0.8 }, { -0.62, -0.76, 0 }, { -0.1, 0.3, -1 }, 0, 1, COCKED)
local THROW = Pose({ 12.4, 8.2, -6.6 }, { 0.96, -0.02, 0.12 }, { 0.02, -0.86, -0.5 }, { -0.2, 0.38, -0.95 }, 0, 1, OPEN)
local FLICK = Track({ { 0, Off(COCK, 0.6, 1.4, 0.6, GRIP) }, { 0.3, COCK }, { 0.42, Off(COCK, -0.5, -0.4, 0.5) }, { 0.64, THROW }, { 0.76, Off(THROW, -0.2, 0.7, -2.2, nil, { -0.08, 0.04, -0.4 }) }, { 1.1, LOW } })
local FLICK_B = Track({ { 0, { 0, 0, 0, 0, 0 } }, { 0.34, { -0.8, -3.5, 0.1, -0.6, 2 } }, { 0.62, { 1.8, 4, 0.4, 0.9, 1 } }, { 0.8, { 1.4, 2.6, 0.3, 0.6, 0 } }, { 1.15, { 0, 0, 0, 0, 0 } } }, BN)

local LIP_AT -- where it sits between the lips: seen from the eyes
function S.AtLips(ply)
	if not LIP_AT then return end
	return LocalToWorld(LIP_AT[1], LIP_AT[2], S.Eyes(ply, ply, 1))
end
local FILTER = 1.62 -- from its middle to the end in the mouth

local function Bone(ent, side, n) return hg.FracHands.BoneMat(ent, "ValveBiped.Bip01_" .. side .. "_" .. n) end
-- between the first two fingers, just past the knuckle: it goes wherever they go
local function InHand(ent, side)
	local a, b, c, d = Bone(ent, side, "Finger1"), Bone(ent, side, "Finger11"), Bone(ent, side, "Finger2"), Bone(ent, side, "Finger21")
	local e, f = Bone(ent, side, "Finger12"), Bone(ent, side, "Finger22")
	if not a or not b or not c or not d or not e or not f then return end
	local at = (LerpVector(0.35, b:GetTranslation(), e:GetTranslation()) + LerpVector(0.35, d:GetTranslation(), f:GetTranslation())) * 0.5
	local palm = b:GetAngles():Right() + d:GetAngles():Right()
	local along = b:GetAngles():Forward() + d:GetAngles():Forward()
	palm:Normalize() along:Normalize()
	local out = -palm + along * 0.1
	out:Normalize()
	return at + out * 0.62, out:Cross(along):AngleEx(along)
end

-- puts an arm where its numbers say
local function PlaceArm(ent, ply, st, side, a, lift)
	local x = a.x
	local w = clamp(x[14], 0, 1)
	if w < 0.004 then a.tw.Loff, a.tw.Roff = nil, nil return end
	local H, fr = hg.FracHands, st.fr
	local s = side == "R" and 1 or -1
	local near = clamp(x[4], 0, 1)
	-- the chest is slower than the eyes, and the hand is slower than the chest
	local ea = st.ea
	local ang = Angle(math.NormalizeAngle(ea.p) * near, st.yaw + math.AngleDifference(ea.y, st.yaw) * near, ea.r * near)
	local f, r, u = ang:Forward(), ang:Right(), ang:Up()
	local base = LerpVector(near, fr.mid, st.mouth)
	local y = x[2]
	local far = 1 - near
	local pos = base + f * (x[1] + lift[1] * far) + r * (s * (y + lift[2] * far)) + u * (x[3] + lift[3] * far) + st.drift * far
	local want = f * x[5] + r * (s * x[6]) + u * x[7]
	local palm = f * x[8] + r * (s * x[9]) + u * x[10]
	local ha = H.PalmAngle(want, palm)
	if a.filter and near > 0 then
		local off = Vector(a.filter)
		off:Rotate(ha)
		pos = pos - off * near
	end
	local hm, um, fm = Bone(ent, side, "Hand"), Bone(ent, side, "UpperArm"), Bone(ent, side, "Forearm")
	if not hm or not um or not fm then return end
	local cy = Angle(0, st.yaw, 0)
	local bend = cy:Forward() * x[11] + cy:Right() * (s * x[12]) + vector_up * x[13]
	if w < 1 then
		local was = fm:GetTranslation() - (um:GetTranslation() + hm:GetTranslation()) * 0.5
		if was:LengthSqr() > 0.05 then bend = LerpVector(w, was:GetNormalized(), bend:GetNormalized()) end
		pos, ha = LerpVector(w, hm:GetTranslation(), pos), MixA(w, hm:GetAngles(), ha)
	end
	pos = H.Reach(fr, side, pos, 22.4)
	hg.LimpKit.PutArm(ent, side, pos, ha, bend, 1)
	H.Twist(ply, side, w, a.tw)
end

local EACH = { {}, {}, {}, {} }
local function Close(ent, side, a, w)
	if w < 0.01 then return end
	local x = a.x
	for f = 1, 4 do for j = 1, 3 do EACH[f][j] = x[14 + (f - 1) * 3 + j] end end
	local s = x[27]
	hg.FracHands.Curl(ent, side, { each = EACH, spread = { s * 0.5, -s * 0.5, -1.5, -3 }, thumb = Angle(-20, 8, 0), w = w })
end

local function Finish(ply, st)
	if st.em then st.em:Finish() end
	ply.hgSmoke = nil
end

local NOLIFT, LIFT = { 0, 0, 0 }, { 0, 0, 0 }
-- after everything else has had the arms (hg.MoveArms, cl_move_pose.lua)
function S.Arms(ent, ply, wep)
	local t = S.Of(ply)
	local st = ply.hgSmoke
	local now = CurTime()
	local flickAt = ply:GetNWFloat("hgCigFlick", 0)
	local fl = now - flickAt
	-- the packet in the hands (weapon_hg_cigs.lua)
	local pack = ent == ply and IsValid(wep) and wep.PackArms and wep.hgHeld == FrameNumber() and wep or nil
	if not t and not pack and not st then return end
	local H = hg.FracHands
	if not H or not hg.LimpKit then return end
	if not LIP_AT then local o = S.Read(270) if not o then return end LIP_AT = { o.cig[1], o.cig[2] } end
	if not st then
		st = { at = now, clip = "none", c = now, grab = 0, L = Arm(), R = Arm(), b = { 0, 0, 0, 0, 0 }, bv = { 0, 0, 0, 0, 0 }, step = 0, run = 0, fist = 0, drift = Vector(), yawv = 0, sip = 0 }
		ply.hgSmoke = st
	end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	-- burnt down, or let go of: it falls where it was
	if not t and st.t and st.clip ~= "flick" then
		if st.pos and st.lit and fl > 2 then Drop(st.pos, st.ang, ply:GetVelocity() + (st.look or vector_origin) * 22 + VectorRand(-6, 6), st.t / S.LEN, ply) end
		st.t, st.clip, st.side, st.pos = nil, "none", nil, nil
	end
	if t then
		if not st.t then st.clip, st.c, st.gone, st.grab, st.lit = "lips", now, nil, 0, nil end
		st.t = t
	end

	local fr = ent == ply and H.Frame(ply)
	st.fr = fr
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local o1, a1 = S.Eyes(ply, ent, 1)
	st.ea, st.mouth = a1, LocalToWorld(RM, angle_zero, o1, a1)
	if fr then
		local want = ply:EyeAngles().y + fr.diff
		if not st.yaw or math.abs(math.AngleDifference(want, st.yaw)) > 80 then st.yaw = want st.yawv = 0 end
		local d, v = Spring(0, st.yawv, math.AngleDifference(want, st.yaw), 15, dt)
		st.yaw, st.yawv = math.NormalizeAngle(st.yaw + d), v
		-- the steps, and a hand that is never quite still
		local vel = ply:GetVelocity()
		local speed = vel:Length2D()
		st.step = (st.step + speed * dt / 31) % (2 * math.pi)
		st.run = math.Approach(st.run, clamp((speed - 165) / 60, 0, 1), dt * 2.5)
		local k = clamp(speed / 110, 0, 1)
		st.walk = (st.walk or 0) + (k - (st.walk or 0)) * (1 - math.exp(-6 * dt))
		local e = ply:EntIndex()
		st.drift = fr.up * (0.16 * sin(now * 1.45 + e) + 0.07 * sin(now * 3.1) - 0.42 * st.walk * (0.5 + 0.5 * math.cos(st.step * 2)))
			+ fr.right * (0.12 * sin(now * 0.9 + e * 2) + 0.3 * st.walk * sin(st.step)) + fr.fwd * (0.12 * sin(now * 1.1 + 2) + 0.35 * st.walk * sin(st.step + 0.6))
	end

	-- which hand
	local want, loose
	if fr and not (pack and pack:Busy()) then want, loose = Side(ply, wep) end
	if st.t and fl >= 0 and fl < S.FLICKED and st.flickAt ~= flickAt then
		st.flickAt, st.clip, st.c = flickAt, "flick", now
		if not st.side or st[st.side].x[14] < 0.05 and not st.held then st.side = fr and (Side(ply, wep) or hg.CanUseRightHand(ply) and "R" or hg.CanUseLeftHand(ply) and "L") or nil st.lipflick = true else st.lipflick = nil end
	end
	local n, s, ex = 0, -9, 9
	if st.t then n, s, ex = S.Drag(st.t) end
	st.sip = math.Approach(st.sip, IsValid(wep) and wep.Bottle and wep:GetDrinkAt() > 0 and 1 or 0, dt / 0.5)

	local T, at, BT, bat, quick, held = GONE, 0, NOTHING, 0, 1, false
	if st.clip == "flick" then
		if fl >= S.FLICKED + 0.35 or fl < 0 then
			if not pack then return Finish(ply, st) end
			st.clip, st.t, st.side = "none", nil, nil
		else T, at, BT, bat, quick, held = FLICK, fl, FLICK_B, fl, 2.1, not st.gone end
	elseif st.t then
		if st.clip == "lips" and want and (st.t > 1.9 or st.t < 0) then st.side, st.clip, st.c = want, "take", now end
		if (st.clip == "take" or st.clip == "loop") and want ~= st.side then
			st.clip, st.c = st.held and "put" or "lips", now
			st.quickly = st.held
		end
		if st.clip == "take" then
			local x = now - st.c
			T, at, BT, bat, held = TAKE, x, TAKE_B, x, x >= TAKE_AT
			if x >= TAKEN then st.clip, st.c = "loop", now end
		end
		if st.clip == "put" then
			local x = now - st.c
			T, at, quick, held = PUT, x, 1.8, x < PUT_AT
			if x > PUT_LEN then st.clip = "lips" end
		elseif st.clip == "loop" then
			held = true
			if n == 0 then T, at, BT, bat = HOLD, st.t, HOLD_B, st.t
			else
				local q = st.round
				if not q or q.n ~= n or q.loose ~= (loose or false) then q = Round(ply, n, loose or false) st.round = q end
				T, at, BT, bat = q.T, s + 3, q.B, s + 3
				if q.taps and st.sip <= 0 then for i, x in ipairs(q.taps) do if at > x and at < x + 0.3 and st.ash ~= n * 10 + i then
					st.ash = n * 10 + i
					if st.pos and EyePos():DistToSqr(st.pos) < 300 * 300 then for _ = 1, 3 do Puff(st, st.pos - st.ang:Right() * 0.8, VectorRand(-3, 3), 200, 0.12, 0.05, 0.7, 120, -90) end end
				end end end
			end
		end
	end
	st.held = held
	-- (in your own eyes it is all held a little higher, or it would not be seen)
	if own then
		LIFT[1], LIFT[2], LIFT[3] = 4.2, -1.4, 5.4
	end

	for _, side in ipairs({ "L", "R" }) do
		local a = st[side]
		local mine = side == st.side
		local k = 1
		if mine then
			Turn(a, T, now, (st.clip == "flick" or st.clip == "put") and 0.2 or st.clip == "take" and 0.3 or 0.6)
			Step(a, at, now, dt, quick)
			k = quick
			-- not smoked while drinking, and nobody runs with it held up
			if st.sip > 0 and st.clip == "loop" then local q = E(st.sip) for i = 1, N do a.goal[i] = Lerp(q, a.goal[i], MID[i]) end end
			if loose and st.clip == "loop" then a.goal[14] = a.goal[14] * (1 - st.run * (1 - a.goal[4])) end
		elseif pack and not (st.side == side and st.t) then
			local PT, pt = pack:PackArms(side)
			Turn(a, PT, now, 0.6)
			Step(a, pt, now, dt, 1)
			k = 1.25
		else
			Turn(a, GONE, now, 0.5)
			Step(a, 0, now, dt, 1)
		end
		Move(a, dt, k)
		if fr then
			-- (only what is up in front of them anyway)
			local l = NOLIFT
			if own then
				local q = E((a.x[3] + 17) / 9) * a.x[14]
				l = a.lift or {} a.lift = l
				for i = 1, 3 do l[i] = LIFT[i] * q end
			end
			PlaceArm(ent, ply, st, side, a, l)
		end
	end
	if pack then
		local PT, pt = pack:PackBody()
		if PT then BT, bat = PT, pt end
		pack:PackFingers(ent, st)
	end
	st.calm = (st.calm or 0) + ((st.t and st.clip ~= "flick" and 1 - (st.walk or 0) or 0) - (st.calm or 0)) * (1 - math.exp(-1.6 * dt))
	local soft = st.clip == "flick" and 2.4 or 1
	for i = 1, BN do st.b[i], st.bv[i] = Spring(st.b[i], st.bv[i], At(BT, bat - BLAG[i], i), BHEAVY[i] * soft, dt) end

	if not st.t then
		-- nothing left to do
		if not pack and st.clip ~= "flick" then
			local still = st.L.x[14] < 0.01 and st.R.x[14] < 0.01
			for i = 1, BN do if math.abs(st.b[i]) > 0.05 then still = false end end if st.calm > 0.02 then still = false end
			if still then return Finish(ply, st) end
		end
		st.pull, st.out = 0, nil
		return
	end

	-- between the lips, or in the hand
	local look = a1:Forward()
	local pos, ang = LocalToWorld(LIP_AT[1], LIP_AT[2], o1, a1)
	st.fist = math.Approach(st.fist, (held or st.clip == "flick" or st.clip == "take" and now - st.c > 0.15 or st.clip == "put") and 1 or 0, dt / 0.22)
	st.grab = math.Approach(st.grab, held and 1 or 0, dt / 0.12)
	if fr and st.side then
		local a = st[st.side]
		Close(ent, st.side, a, E(st.fist))
		local hp, ha = InHand(ent, st.side)
		local hm = Bone(ent, st.side, "Hand")
		if hp and hm then
			local fil = WorldToLocal(hp + ha:Right() * FILTER, angle_zero, hm:GetTranslation(), hm:GetAngles())
			a.filter = a.filter and LerpVector(1 - math.exp(-20 * dt), a.filter, fil) or fil
			if st.grab > 0 then
				local k = E(st.grab)
				pos, ang = LerpVector(k, pos, hp), MixA(k, ang, ha)
			end
		end
	end
	if st.clip == "flick" and fl >= S.FLICK and not st.gone then
		st.gone = true
		Drop(st.pos or pos, st.ang or ang, S.Away(ply, flickAt, st.side == "L"), st.t / S.LEN, ply)
	end
	st.pull = E((s + 0.05) / 0.35) * (1 - E((s - 1.45) / 0.35)) * (1 - st.sip)
	st.out = st.clip ~= "flick" and st.sip < 0.3 and s > ex and s < ex + 1.6 and (s - ex) / 1.6 or nil
	st.was = st.f == FrameNumber() - 1 and st.pos or nil
	st.pos, st.ang, st.look, st.f, st.lit = pos, ang, look, FrameNumber(), true
	-- a little hangs in front of the lips when it is taken away
	if s > 1.95 and s < 2.4 and st.wisp ~= n and st.sip <= 0 then
		st.wisp = n
		for _ = 1, 3 do Puff(st, st.mouth + look * 1.2, look * 5 + VectorRand(-3, 3) + ply:GetVelocity(), 46, 0.5, 3.4, 1.1) end
	end
end

-- what the rest of the body does with it: lean, twist, drop, roll, step, nod (hg.BodyDip, cl_item_hands.lua)
function S.Body(ply)
	local st = ply.hgSmoke
	if not st or not st.b then return end
	local b = st.b
	local s = st.side == "L" and -1 or 1
	-- (the weight goes from one leg to the other)
	local now = CurTime() + ply:EntIndex() * 3
	local k = st.calm or 0
	return b[1], s * b[2] + 0.9 * k * sin(now * 0.43), b[3], s * b[4] + 0.7 * k * sin(now * 0.31 + 1), 0, b[5] + 0.6 * k * sin(now * 0.57)
end

function S.Draw(ply)
	local st = ply.hgSmoke
	if not st or not st.t or not st.pos or st.f ~= FrameNumber() or st.gone then return end
	local tip = S.DrawCig(st.pos, st.ang, st.t / S.LEN, 0.14 + 0.86 * st.pull)
	local now = CurTime()
	if not tip or EyePos():DistToSqr(tip) > 900 * 900 then return end
	-- a thread that hangs behind the hand, without holes in it however fast that goes
	local from = st.tip or tip
	st.tip = Vector(tip)
	if (st.next or 0) <= now then
		st.next = now + 0.035
		local far = from:Distance(tip)
		for i = 1, clamp(math.ceil(far / 0.8), 1, 5) do
			Puff(st, LerpVector(math.random(), from, tip), Vector(sin(now * 2.1) * 1.4, sin(now * 1.7 + 1) * 1.2, 9), far > 0.8 and 22 or 34, 0.14, 1.35, math.Rand(1.2, 1.7))
		end
	end
	if st.out then
		-- a thin hard stream that gets softer and drops
		local k = 1 - st.out
		st.breath = (st.breath or 0) + clamp(FrameTime(), 0, 0.05) * 62
		local way = st.look - vector_up * 0.1
		while st.breath >= 1 do
			st.breath = st.breath - 1
			Puff(st, st.mouth + way * math.Rand(0.8, 2.2), way * (26 + 58 * k) * math.Rand(0.8, 1.1) + VectorRand(-1, 1) * (3 + 4 * st.out) + ply:GetVelocity(), 34 * math.min(k * 2.5, 1) * math.min(st.out * 9, 1) + 5, 0.45, math.Rand(5, 11), math.Rand(1.1, 2.1), nil, 5)
		end
	end
end
