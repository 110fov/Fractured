-- What comes out of the buckets, cans and pots (weapons weapon_hg_oilbucket, weapon_hg_paintcan,
-- weapon_hg_teapot): splashes, oil on the floor that people slip on, and what gets into a face.
-- Nothing here runs while nothing is wet.
--
-- server:
--   hg.Liquid.Splash(from, to, kind, colour)   the liquid flies from one point to the other
--   hg.Liquid.Slick(pos, owner)                a puddle of oil below pos. It burns (hg.oil) and is slippery
--   hg.Liquid.HeadAt(ent, pos)                 the player whose head is at pos, or nil
--   hg.Liquid.Face(ply, kind, colour, time)    it is in their eyes
-- client: hg_face_splash <1 oil, 2 paint, 4 scalded> to look at it (admins)
hg = hg or {}
hg.Liquid = hg.Liquid or {}
local L = hg.Liquid
L.OIL, L.PAINT, L.WATER, L.HOT = 1, 2, 3, 4
L.PAINTS = {
	{ decal = "PaintSplatBlue", color = Color(0, 130, 235) },
	{ decal = "PaintSplatGreen", color = Color(96, 200, 20) },
	{ decal = "PaintSplatPink", color = Color(240, 74, 160) },
	{ decal = "PaintSplatOrange", color = Color(250, 135, 10) },
}

if SERVER then
	util.AddNetworkString("hg_liquid")
	util.AddNetworkString("hg_liquid_face")

	function L.Splash(from, to, kind, colour)
		net.Start("hg_liquid", true)
		net.WriteVector(from)
		net.WriteVector(to)
		net.WriteUInt(kind, 3)
		net.WriteUInt(colour or 1, 3)
		net.SendPVS(to)
	end

	function L.HeadAt(ent, pos, radius)
		if not IsValid(ent) then return end
		local ply = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
		local body = hg.GetCurrentCharacter(ply)
		if not IsValid(body) then body = ply end
		local bone = body:LookupBone("ValveBiped.Bip01_Head1")
		local m = bone and body:GetBoneMatrix(bone)
		if m and (m:GetTranslation() + m:GetForward() * 3):DistToSqr(pos) < (radius or 13) ^ 2 then return ply end
	end

	function L.Face(ply, kind, colour, time)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		net.Start("hg_liquid_face")
		net.WriteUInt(kind, 3)
		net.WriteUInt(colour or 1, 3)
		net.WriteFloat(time or 10)
		net.Send(ply)
	end

	-------------------------------------------------------------------------
	-- slipping on it
	-------------------------------------------------------------------------
	local SLOW = 90      -- slower than this the feet hold
	local LIFE, MOST = 120, 40
	local slicks = {}

	-- which way every part of the body goes when the feet shoot out in front: along the way, and up
	local PART = {
		Foot = { 1.3, 260 }, Calf = { 1.2, 220 }, Thigh = { 1, 140 }, Pelvis = { 0.8, 60 },
		Spine2 = { 0.35, -30 }, Spine = { 0.5, 0 }, Head1 = { 0.25, -40 }, Hand = { 0.6, 120 },
	}
	local ORDER = { "Foot", "Calf", "Thigh", "Pelvis", "Spine2", "Spine", "Head1", "Hand" }

	local function Slip(ply)
		local vel = ply:GetVelocity()
		vel.z = 0
		local dir, speed = vel:GetNormalized(), math.max(vel:Length(), 160)
		ply.hgSlipNext = CurTime() + 4
		ply:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", 70, math.random(110, 125), 0.8)
		hg.Fake(ply)
		timer.Simple(0, function()
			local rag = IsValid(ply) and ply.FakeRagdoll
			if not IsValid(rag) then return end
			for i = 0, rag:GetPhysicsObjectCount() - 1 do
				local phys = rag:GetPhysicsObjectNum(i)
				local name = rag:GetBoneName(rag:TranslatePhysBoneToBone(i)) or ""
				if IsValid(phys) then
					local go = { 0.6, 0 }
					for _, part in ipairs(ORDER) do
						if string.find(name, part, 1, true) then go = PART[part] break end
					end
					phys:Wake()
					phys:SetVelocity(dir * speed * go[1] + Vector(0, 0, go[2]))
				end
			end
		end)
	end

	local function Think()
		local now = CurTime()
		for i = #slicks, 1, -1 do
			local s = slicks[i]
			-- burnt away, or trodden dry
			if s.ends < now or s.drop and s.drop[2] ~= false then table.remove(slicks, i) end
		end
		if not slicks[1] then timer.Remove("hg_liquid_slip") return end
		for _, ply in ipairs(player.GetAll()) do
			if ply:Alive() and ply:OnGround() and not IsValid(ply.FakeRagdoll) and not ply:InVehicle() and (ply.hgSlipNext or 0) < now
				and ply:GetMoveType() == MOVETYPE_WALK and ply:GetVelocity():Length2DSqr() > SLOW * SLOW then
				local at = ply:GetPos()
				for _, s in ipairs(slicks) do
					if math.abs(s.pos.z - at.z) < 18 and (s.pos.x - at.x) ^ 2 + (s.pos.y - at.y) ^ 2 < 784 then Slip(ply) break end
				end
			end
		end
	end

	function L.Slick(pos, owner)
		local tr = util.TraceLine({ start = pos + vector_up * 4, endpos = pos - vector_up * 160, mask = MASK_SOLID_BRUSHONLY })
		if not tr.Hit or tr.StartSolid or tr.HitNormal.z < 0.6 then return end
		local drop
		if hg.oil and hg.oil.Add then
			drop = hg.oil.Add(tr.HitPos, tr.HitNormal, 17)
			for i = 1, 4 do
				local a = i * 1.57 + math.Rand(-0.6, 0.6)
				local side = util.TraceLine({ start = tr.HitPos + vector_up * 6, endpos = tr.HitPos + Vector(math.cos(a), math.sin(a), 0) * math.Rand(11, 21) - vector_up * 14, mask = MASK_SOLID_BRUSHONLY })
				if side.Hit and not side.StartSolid and side.HitNormal.z > 0.6 then hg.oil.Add(side.HitPos, side.HitNormal, math.Rand(8, 13)) end
			end
		end
		slicks[#slicks + 1] = { pos = tr.HitPos, ends = CurTime() + LIFE, drop = drop, owner = owner }
		if #slicks > MOST then table.remove(slicks, 1) end
		if not timer.Exists("hg_liquid_slip") then timer.Create("hg_liquid_slip", 0.1, 0, Think) end
	end
	hook.Add("PostCleanupMap", "hg_liquid", function() slicks = {} end)

	concommand.Add("hg_face_splash", function(ply, _, args)
		if IsValid(ply) and ply:IsAdmin() then L.Face(ply, math.Clamp(tonumber(args[1]) or 1, 1, 4), math.random(4), tonumber(args[2])) end
	end)
	return
end

---------------------------------------------------------------------------
-- flying
---------------------------------------------------------------------------
local LOOK = {
	[1] = { Color(16, 13, 10), 235, { "effects/blooddrop", "effects/slime1" } },
	[2] = { nil, 245, { "effects/blooddrop", "effects/slime1" } },
	[3] = { Color(200, 225, 255), 190, { "effects/splash1", "effects/splash2", "effects/splash4" } },
	[4] = { Color(215, 230, 250), 190, { "effects/splash1", "effects/splash2", "effects/splash4" } },
}
local rand = math.Rand

function L.Drops(from, to, kind, colour, amount)
	local look = LOOK[kind] or LOOK[3]
	local c = look[1] or L.PAINTS[colour] and L.PAINTS[colour].color or color_white
	local em = ParticleEmitter(from)
	if not em then return end
	local way = to - from
	local far = math.max(way:Length(), 1)
	local time = math.Clamp(far / 420, 0.07, 0.5)
	for i = 1, amount or 34 do
		local p = em:Add(look[3][math.random(#look[3])], from + VectorRand() * 2)
		if p then
			local loose = i % 3 == 0 and 0.4 or 1
			-- it falls on the way, so it is thrown a little higher
			p:SetVelocity(way / time * rand(0.75, 1.05) * loose + VectorRand() * rand(6, 60) + Vector(0, 0, 300 * time))
			p:SetGravity(Vector(0, 0, -600))
			p:SetDieTime(rand(0.5, 1.3))
			p:SetStartAlpha(look[2]) p:SetEndAlpha(look[2] * 0.5)
			local s = rand(0.6, 2.6)
			p:SetStartSize(s) p:SetEndSize(s * 0.7)
			p:SetStartLength(s * 1.5) p:SetEndLength(s * 4)
			p:SetColor(c.r, c.g, c.b)
			p:SetLighting(kind < 3)
			p:SetCollide(true) p:SetBounce(0)
			p:SetCollideCallback(function(me) me:SetDieTime(0) end)
		end
	end
	-- where it hits, it bursts
	for i = 1, 14 do
		local p = em:Add(look[3][math.random(#look[3])], to + VectorRand() * 3)
		if p then
			p:SetVelocity(VectorRand() * rand(30, 110) + Vector(0, 0, rand(20, 90)))
			p:SetGravity(Vector(0, 0, -520))
			p:SetDieTime(rand(0.3, 0.7))
			p:SetStartAlpha(0) p:SetEndAlpha(look[2])
			local s = rand(0.5, 1.7)
			p:SetStartSize(s) p:SetEndSize(s)
			p:SetColor(c.r, c.g, c.b)
			p:SetLighting(kind < 3)
		end
	end
	em:Finish()
end

net.Receive("hg_liquid", function()
	local from, to, kind, colour = net.ReadVector(), net.ReadVector(), net.ReadUInt(3), net.ReadUInt(3)
	L.Drops(from, to, kind, colour)
end)

---------------------------------------------------------------------------
-- in the eyes
---------------------------------------------------------------------------
local blur = Material("pp/blurscreen")
local face, hot

local function Off() face = nil hook.Remove("HUDPaintBackground", "hg_liquid_face") end

-- Drawn as shapes: a thick wet blot with a ragged edge, darker where it is thin at the rim, with a
-- shine where the light is on it. (A smoke picture cannot be seen on the screen at all.)
local RIM = 30
local poly = {}
for i = 1, RIM + 2 do poly[i] = { x = 0, y = 0 } end
local cosT, sinT = {}, {}
for i = 0, RIM do cosT[i], sinT[i] = math.cos(i / RIM * math.pi * 2), math.sin(i / RIM * math.pi * 2) end

local function Blot(x, y, size, rim, flat)
	local c = poly[1]
	c.x, c.y = x, y
	for i = 0, RIM do
		local v, far = poly[i + 2], size * (rim and rim[i % RIM + 1] or 1)
		v.x, v.y = x + cosT[i] * far, y + sinT[i] * far * (flat or 1)
	end
	surface.DrawPoly(poly)
end

local function DrawFace()
	local ply = LocalPlayer()
	if not face or not IsValid(ply) or not ply:Alive() then Off() return end
	local t = CurTime() - face.at
	-- under water it comes off
	if ply:WaterLevel() >= 3 then face.ends = math.min(face.ends, t + 0.8) end
	if t >= face.ends then Off() return end
	local fade = math.Clamp((face.ends - t) / math.min(3, face.ends * 0.4), 0, 1)
	local w, h = ScrW(), ScrH()
	local r, g, b, shine = face.color.r, face.color.g, face.color.b, face.shine
	local come = math.min(t / 0.09, 1)
	come = come * (2 - come)
	draw.NoTexture()
	-- the runs first, the blots lie over where they start
	for _, d in ipairs(face.blobs) do
		local x, y, size = d.x * w, d.y * h, d.size * h * 0.5
		for _, run in ipairs(d.runs) do
			local long = run.long * h * (1 - math.exp(-math.max(t - run.wait, 0) * d.slow))
			if long > 3 then
				local rx, wide = x + run.at * size, run.wide * h
				local top = y + size * 0.3 + long * 0.12
				local foot = y + size * 0.6 + long
				for k = 1, 3 do
					local much = k == 1 and 1.35 or k == 2 and 1 or 0.35
					local dark = k == 1 and 0.55 or k == 2 and d.dark or 1
					local a = (k == 1 and 90 or k == 2 and 235 or 60) * fade * (k == 3 and shine[4] or 1)
					local dx = k == 3 and -wide * 0.3 or 0
					if k == 3 then surface.SetDrawColor(shine[1], shine[2], shine[3], a) else surface.SetDrawColor(r * dark, g * dark, b * dark, a) end
					-- thinner on the way down, and a heavy drop at the end
					for s = 0, 5 do
						local ww = wide * much * (1 - 0.09 * s)
						surface.DrawRect(rx + dx - ww * 0.5, top + (foot - top) * s / 6, ww, (foot - top) / 6 + 1)
					end
					Blot(rx + dx, foot, wide * much * 0.72, nil, 1.35)
				end
			end
		end
	end
	for _, d in ipairs(face.blobs) do
		local size = d.size * h * 0.5 * (0.55 + 0.45 * come)
		local x, y = d.x * w, d.y * h + d.sag * h * (1 - math.exp(-t * d.slow))
		surface.SetDrawColor(r * 0.5, g * 0.5, b * 0.5, 70 * fade * come)
		Blot(x, y, size * 1.045, d.rim)
		surface.SetDrawColor(r * 0.68, g * 0.68, b * 0.68, 200 * fade * come)
		Blot(x, y, size, d.rim)
		surface.SetDrawColor(r * d.dark, g * d.dark, b * d.dark, 235 * fade * come)
		Blot(x - size * 0.02, y - size * 0.03, size * 0.93, d.rim)
		-- the shine, up on one side
		for k = 1, 3 do
			surface.SetDrawColor(shine[1], shine[2], shine[3], (k * 13) * shine[4] * fade * come)
			Blot(x - size * 0.24, y - size * 0.3, size * (0.36 - 0.09 * k), d.rim, 0.55)
		end
	end
end
local function DrawHot()
	local ply = LocalPlayer()
	local left = hot and hot.ends - CurTime() or 0
	if left <= 0 or not IsValid(ply) or not ply:Alive() then
		hot = nil
		hook.Remove("RenderScreenspaceEffects", "hg_liquid_hot")
		return
	end
	local k = math.Clamp(left / hot.len, 0, 1)
	k = k * k * (3 - 2 * k)
	surface.SetMaterial(blur)
	surface.SetDrawColor(255, 255, 255, 255)
	for i = 1, 3 do
		blur:SetFloat("$blur", i * 2 * k)
		blur:Recompute()
		render.UpdateScreenEffectTexture()
		surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
	end
	surface.SetDrawColor(255, 240, 235, 34 * k)
	surface.DrawRect(0, 0, ScrW(), ScrH())
end

net.Receive("hg_liquid_face", function()
	local kind, colour, time = net.ReadUInt(3), net.ReadUInt(3), net.ReadFloat()
	if kind == L.HOT then
		hot = { ends = CurTime() + time, len = time }
		hook.Add("RenderScreenspaceEffects", "hg_liquid_hot", DrawHot)
		return
	end
	local c = kind == L.PAINT and L.PAINTS[colour] and L.PAINTS[colour].color or Color(14, 11, 9)
	face = { at = CurTime(), ends = time, color = c, blobs = {} }
	for i = 1, 14 do
		face.blobs[i] = {
			x = rand(0.02, 0.98), y = rand(-0.02, 0.8), size = i <= 4 and rand(0.4, 0.62) or rand(0.14, 0.32),
			run = rand(0.08, 0.5), slow = rand(0.12, 0.45), turn = rand(0, 360), off = rand(-0.2, 0.2),
			a = rand(0.8, 1), dark = rand(0.75, 1),
		}
	end
	hook.Add("HUDPaintBackground", "hg_liquid_face", DrawFace)
end)