-- Electrocution effects (sv_electrocution.lua): arcs that crawl over the body and
-- light up the place while the current flows, then steam / fumes rising off it.
-- Whoever is being shocked sees it from the inside.

local smokeMats = {}
for i = 1, 4 do
	local m = Material("particle/smokesprites_000" .. i)
	if m and not m:IsError() then smokeMats[#smokeMats + 1] = m end
end
local ARC = Material("sprites/physbeama")
local GLOW = Material("sprites/light_glow02_add")

local BONES = { "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine",
	"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_L_Foot" }

local active = {} -- [ent] = { untilT, liveT, start, strong, next, arcs, nextArc }
local FAR = 2000 * 2000

net.Receive("hg_electro_fx", function()
	local ent = net.ReadEntity()
	local live = net.ReadFloat()
	local dur = net.ReadFloat()
	local strong = net.ReadBool()
	if not IsValid(ent) then return end
	local now = CurTime()
	local old = active[ent]
	active[ent] = { untilT = now + math.min(dur, 30), liveT = math.max(now + math.min(live, 20), old and old.liveT or 0),
		start = now, strong = strong, next = 0, arcs = {}, nextArc = 0, light = 0 }
end)

local function BonePos(ent, name)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation()
end

local function Puff(ent, rec, now)
	if #smokeMats == 0 then return end
	local pos = BonePos(ent, BONES[math.random(#BONES)])
	if not pos then return end
	local em = ParticleEmitter(pos, false)
	if not em then return end
	-- thick at first, thinning out towards the end
	local life = rec.untilT - rec.start
	local fade = life > 0 and math.Clamp((rec.untilT - now) / life, 0.15, 1) or 1
	for _ = 1, rec.strong and 2 or 1 do
		local p = em:Add(smokeMats[math.random(#smokeMats)], pos + VectorRand() * 2)
		if p then
			local grey = math.random(150, 200)
			p:SetVelocity(Vector(0, 0, math.Rand(14, 30)) + VectorRand() * 5)
			p:SetDieTime(math.Rand(1.6, 2.8))
			p:SetStartAlpha(math.floor((rec.strong and 70 or 45) * fade))
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(1.5, 3))
			p:SetEndSize(math.Rand(10, 18))
			p:SetRoll(math.Rand(0, 360))
			p:SetRollDelta(math.Rand(-0.5, 0.5))
			p:SetColor(grey, grey, grey)
			p:SetGravity(Vector(0, 0, 8))
			p:SetAirResistance(60)
			p:SetLighting(true)
			p:SetCollide(false)
		end
	end
	em:Finish()
end

-- one arc: from a bone to the next, or down to the floor. Lives a few frames.
local function NewArc(ent, now)
	local a = BonePos(ent, BONES[math.random(#BONES)])
	if not a then return end
	local b
	if math.random(3) == 1 then
		local tr = util.TraceLine({ start = a, endpos = a + VectorRand() * 14 - Vector(0, 0, 26), filter = ent, mask = MASK_SOLID_BRUSHONLY })
		b = tr.Hit and tr.HitPos
	end
	b = b or BonePos(ent, BONES[math.random(#BONES)])
	if not b or a:DistToSqr(b) < 9 or a:DistToSqr(b) > 60 * 60 then return end
	local n = math.Clamp(math.floor(a:Distance(b) / 4), 3, 9)
	local arc = { die = now + math.Rand(0.03, 0.09), size = math.Rand(0.5, 1.5) }
	local bow = VectorRand() * math.Rand(1.5, 5)
	for i = 0, n do
		local t = i / n
		local edge = math.sin(t * math.pi)
		arc[i + 1] = LerpVector(t, a, b) + bow * edge + VectorRand() * 1.7 * math.min(edge * 2, 1)
	end
	return arc
end

local function Mine(ent)
	local lp = LocalPlayer()
	return IsValid(lp) and lp:Alive() and (ent == lp or lp:GetNWEntity("FakeRagdoll") == ent)
end

-- took hold of something live: stuck to it until they fall (the pose: cl_item_hands.lua)
net.Receive("hg_electro_grab", function()
	local ply, len = net.ReadEntity(), net.ReadFloat()
	if not IsValid(ply) then return end
	ply.hgShock = { at = CurTime(), len = len, seed = math.Rand(0, 9) }
	ply.fracGrabHideAt = CurTime() + len + 0.4
end)

-- how far into it, 0-1 of the legs shooting straight, the shaking, the surges
function hg.ShockHold(ply)
	local z = ply.hgShock
	if not z then return end
	local t = CurTime() - z.at
	if t < 0 or t > z.len + 0.35 or IsValid(ply:GetNWEntity("FakeRagdoll")) or not ply:Alive() then ply.hgShock = nil return end
	local n = t + z.seed
	local surge = math.max(math.sin(n * 9.3) * math.sin(n * 5.1 + 1), 0)
	local rise = math.Clamp((t - 0.05) / 0.3, 0, 1)
	return rise * rise * (3 - 2 * rise), math.sin(n * 57) * 0.6 + math.sin(n * 91) * 0.4, surge, t
end
hook.Add("StartCommand", "hg_electro_lock", function(ply, cmd)
	if ply == LocalPlayer() and ply.hgShock and hg.ShockHold(ply) then
		cmd:ClearMovement()
		cmd:ClearButtons()
	end
end)

hook.Add("Think", "hg_electro_fx", function()
	if next(active) == nil then return end
	local now, eye = CurTime(), EyePos()
	for ent, rec in pairs(active) do
		if not IsValid(ent) or (now > rec.untilT and now > rec.liveT) then
			active[ent] = nil
		elseif not ent:IsDormant() and eye:DistToSqr(ent:GetPos()) < FAR then
			if now >= rec.next and now < rec.untilT then
				rec.next = now + (rec.strong and 0.12 or 0.2)
				if now > rec.start + 0.8 then Puff(ent, rec, now) end
			end
			if now < rec.liveT then
				-- comes in bursts, never a steady glow
				if now >= rec.nextArc then
					rec.nextArc = now + math.Rand(0.02, math.random(6) == 1 and 0.28 or 0.07)
					rec.light = math.Rand(0.35, 1)
					if #rec.arcs < 5 then rec.arcs[#rec.arcs + 1] = NewArc(ent, now) end
				end
				rec.light = rec.light * math.exp(-FrameTime() * 18)
				if rec.light > 0.05 then
					local d = DynamicLight(ent:EntIndex())
					if d then
						d.pos = ent:WorldSpaceCenter() + Vector(0, 0, 8)
						d.r, d.g, d.b = 150, 190, 255
						d.brightness = 3.2 * rec.light
						d.decay = 2500
						d.size = 230
						d.dietime = now + 0.1
					end
				end
			end
		end
	end
end)

local WHITE, BLUE = Color(235, 244, 255), Color(110, 160, 255, 150)
hook.Add("PostDrawTranslucentRenderables", "hg_electro_fx", function(depth, sky)
	if depth or sky or next(active) == nil then return end
	local now = CurTime()
	for ent, rec in pairs(active) do
		local arcs = rec.arcs
		for i = #arcs, 1, -1 do
			local arc = arcs[i]
			if now > arc.die or not IsValid(ent) then
				table.remove(arcs, i)
			else
				render.SetMaterial(ARC)
				for pass = 1, 2 do
					render.StartBeam(#arc)
					for n = 1, #arc do render.AddBeam(arc[n], arc.size * (pass == 1 and 2.6 or 0.8), n * 0.2, pass == 1 and BLUE or WHITE) end
					render.EndBeam()
				end
				render.SetMaterial(GLOW)
				render.DrawSprite(arc[1], 7, 7, BLUE)
				render.DrawSprite(arc[#arc], 5, 5, BLUE)
			end
		end
	end
end)

-- from the inside: the picture jumps and burns out in flashes, sounds go dull,
-- and it takes a while to come back
local after = 0
local mod = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
hook.Add("RenderScreenspaceEffects", "hg_electro_fx", function()
	if after <= 0.01 and next(active) == nil then return end
	local now, flash = CurTime(), 0
	for ent, rec in pairs(active) do
		if now < rec.liveT and IsValid(ent) and Mine(ent) then
			after = 1
			flash = math.max(flash, rec.light)
		end
	end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then after = 0 return end
	after = math.max(after - FrameTime() / 5, 0)
	if after <= 0.01 then return end
	mod["$pp_colour_brightness"] = 0.13 * flash - 0.04 * after
	mod["$pp_colour_contrast"] = 1 + 0.45 * flash + 0.1 * after
	mod["$pp_colour_colour"] = 1 - 0.7 * after
	mod["$pp_colour_addb"] = 0.05 * flash
	DrawColorModify(mod)
	DrawMotionBlur(0.25, 0.55 * after, 0.01)
	if flash > 0.3 then
		util.ScreenShake(EyePos(), 2.5 * flash, 40, 0.1, 64)
	end
end)

-- a rigged weapon on the floor gives itself away: a few small sparks, a quiet crackle
local function TellSparks(ent, first)
	if not IsValid(ent) or ent:IsDormant() or IsValid(ent:GetOwner()) then return end
	-- somewhere along its length
	local lo, hi = ent:OBBMins(), ent:OBBMaxs()
	local at = (lo + hi) * 0.5
	local size = hi - lo
	local axis = size.x >= size.y and size.x >= size.z and 1 or size.y >= size.z and 2 or 3
	at[axis] = at[axis] + size[axis] * math.Rand(-0.35, 0.35)
	local pos = ent:LocalToWorld(at)
	local em = ParticleEmitter(pos, false)
	if not em then return end
	for _ = 1, math.random(3, 6) do
		local p = em:Add("effects/spark", pos)
		if p then
			local dir = VectorRand()
			dir.z = math.abs(dir.z) + 0.35
			p:SetVelocity(dir * math.Rand(18, 52))
			p:SetDieTime(math.Rand(0.18, 0.5))
			p:SetStartAlpha(210)
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.25, 0.55))
			p:SetEndSize(0)
			p:SetStartLength(math.Rand(0.8, 2.2))
			p:SetEndLength(0.2)
			p:SetGravity(Vector(0, 0, -260))
			p:SetAirResistance(30)
			p:SetCollide(true)
			p:SetBounce(0.35)
			p:SetColor(205, 225, 255)
		end
	end
	local g = em:Add("sprites/light_glow02_add", pos)
	if g then
		g:SetDieTime(0.07)
		g:SetStartAlpha(120)
		g:SetEndAlpha(0)
		g:SetStartSize(3)
		g:SetEndSize(1)
		g:SetColor(150, 190, 255)
	end
	em:Finish()
	if LocalPlayer():EyePos():DistToSqr(pos) < 600 * 600 then
		local d = DynamicLight(ent:EntIndex())
		if d then
			d.pos = pos + Vector(0, 0, 3)
			d.r, d.g, d.b = 140, 180, 255
			d.brightness, d.decay, d.size, d.dietime = 0.8, 1800, 55, CurTime() + 0.08
		end
	end
	sound.Play("ambient/energy/spark" .. math.random(1, 6) .. ".wav", pos, first and 58 or 52, math.random(118, 140), first and 0.3 or 0.16)
end

net.Receive("hg_electro_tell", function()
	local ent = net.ReadEntity()
	if not IsValid(ent) or EyePos():DistToSqr(ent:GetPos()) > 1500 * 1500 then return end
	local at = 0
	for i = 1, math.random(2, 4) do
		timer.Simple(at, function() TellSparks(ent, i == 1) end)
		at = at + math.Rand(0.05, 0.22)
	end
end)