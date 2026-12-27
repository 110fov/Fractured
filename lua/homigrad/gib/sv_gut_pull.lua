-- Taking hold of somebody's intestines and pulling them out. Bare hands, right button on an open belly
-- (or on the end of a gut that is already out): the gut is held at an invisible little thing
-- (ent_hg_gut) that the hands carry like anything else, every client draws the gut to it
-- (gib/cl_guts.lua). Each bit that comes out bleeds and hurts. Too far and it tears off.
local B = "ValveBiped.Bip01_"
local MOST = 118 -- how much of it there is
local pulled = {}
hg.GutPulls = pulled

local function Belly(ent)
	local b = ent:LookupBone(B .. "Spine") or ent:LookupBone(B .. "Pelvis")
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local up, out = m:GetForward(), m:GetRight() * -1
	if ent:GetNWBool("hgTorsoSevered", false) then return m:GetTranslation() - up * 1.5, up * -1 end
	return m:GetTranslation() + up + out * 6, out
end

-- whose belly it is and what the client knows it by
local function Mark(body)
	if IsValid(body.StomachGoreEnt) then return body.StomachGoreEnt end
	if body:GetNWBool("hgTorsoSevered", false) then return body end
end

local function Body(ent)
	if ent:IsPlayer() and IsValid(ent.FakeRagdoll) then return ent.FakeRagdoll end
	return ent
end

local function Hurt(body, much)
	local own = body:IsPlayer() and body or hg.RagdollOwner(body)
	local org = IsValid(own) and own:IsPlayer() and own:Alive() and own.organism or body.organism
	if not org or org.godmode then return end
	org.internalBleed = math.min((org.internalBleed or 0) + much * 0.32, 60)
	org.painadd = (org.painadd or 0) + much * 1.6
	org.shock = math.min((org.shock or 0) + much * 0.5, 75)
	if IsValid(own) and own:IsPlayer() and own:Alive() then
		if hg.organism.AddWoundManual and (own.hgGutWound or 0) < CurTime() then
			own.hgGutWound = CurTime() + 1.4
			hg.organism.AddWoundManual(own, 14 + much, vector_origin, angle_zero, own:LookupBone(B .. "Spine1") or 0, CurTime())
			own:SetNetVar("wounds", org.wounds)
		end
	end
end

-- the gut under the crosshair, or nil
function hg.GutUnder(ply, tr)
	local at = tr.HitPos
	local best, dist
	for h in pairs(pulled) do
		if IsValid(h) and not IsValid(h.hgBy) then
			local d = h:GetPos():DistToSqr(at)
			if d < 150 and (not dist or d < dist) then best, dist = h, d end
		end
	end
	if best then return best end
	local ent = tr.Entity
	if not IsValid(ent) or not (ent:IsRagdoll() or ent:IsPlayer()) then return end
	ent = Body(ent)
	local mark = Mark(ent)
	if not mark then return end
	local belly, out = Belly(ent)
	if not belly or belly:DistToSqr(at) > 150 then return end
	-- the one that is out already
	if IsValid(ent.hgGut) then return not IsValid(ent.hgGut.hgBy) and ent.hgGut or nil end
	if ent.hgGutTorn then return end
	local h = ents.Create("ent_hg_gut")
	if not IsValid(h) then return end
	h:SetPos(belly + out * 5)
	h:Spawn()
	h.hgOf, h.hgOut = ent, 14
	ent.hgGut = h
	pulled[h] = true
	h:SetNWFloat("hgOut", h.hgOut)
	return h
end

-- (bent down to it: a little further than the hands usually go)
function hg.GrabGut(ply, wep)
	local eye = hg.eye(ply)
	local tr = util.QuickTrace(eye, ply:GetAimVector() * 66, ply)
	if not tr.Hit then return false end
	local h = hg.GutUnder(ply, tr)
	if not h then return false end
	local dist = eye:Distance(tr.HitPos)
	wep:SetCarrying(h, 0, h:GetPos(), math.max(dist, 30))
	wep.CarryDist = 25 -- (close to the body, in the fist)
	h.hgBy = ply
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", h:GetPos(), 66, math.random(110, 130), 0.7)
	return true
end

local function Tear(h, body)
	pulled[h] = nil
	if IsValid(body) then
		body.hgGut, body.hgGutTorn = nil, true
		local belly = Belly(body) or body:GetPos()
		sound.Play("physics/flesh/flesh_bloody_break.wav", belly, 78, 95, 1)
		if hg.SpawnBloodCloud then hg.SpawnBloodCloud(belly, (h:GetPos() - belly):GetNormalized(), 0.8, 1) end
		Hurt(body, 14)
	end
	h:SetNWBool("hgTorn", true)
	SafeRemoveEntityDelayed(h, 45)
end

hook.Add("Think", "hg_gut_pull", function()
	if not next(pulled) then return end
	local now, dt = CurTime(), FrameTime()
	for h in pairs(pulled) do
		local body = IsValid(h) and h.hgOf
		if not IsValid(h) then pulled[h] = nil
		else
			-- they fall down, die or get up: it stays in the same belly
			if IsValid(body) then body = Body(body) end
			if not IsValid(body) and IsValid(h.hgOwner) then body = Body(h.hgOwner) end
			local mark = IsValid(body) and Mark(body)
			if not mark and IsValid(h.hgOwner) then
				local dead = h.hgOwner:GetNWEntity("RagdollDeath")
				if IsValid(dead) and Mark(dead) then body, mark = dead, Mark(dead) end
			end
			if not mark then
				if not h.hgLost then h.hgLost = now elseif now - h.hgLost > 1 then pulled[h] = nil h:Remove() end
			else
				h.hgLost = nil
				h.hgOf, body.hgGut = body, h
				h.hgOwner = body:IsPlayer() and body or hg.RagdollOwner(body) or h.hgOwner
				if h.hgMark ~= mark then
					h.hgMark = mark
					mark:SetNWEntity("hgGutHand", h)
				end
				local by = h.hgBy
				if IsValid(by) then
					local wep = by:GetActiveWeapon()
					if not IsValid(wep) or wep.CarryEnt ~= h then h.hgBy, by = nil, nil end
				end
				local belly = Belly(body)
				local phys = h:GetPhysicsObject()
				if belly and IsValid(phys) then
					local dir = h:GetPos() - belly
					local d = dir:Length()
					dir:Normalize()
					local out = h.hgOut
					if d > out then
						-- it gives, slower than one would like
						local more = math.min((d - out) * 4, 46) * dt
						if IsValid(by) and out < MOST then
							h.hgOut = math.min(out + more, MOST)
							h.hgHurt = (h.hgHurt or 0) + more
							if h.hgHurt > 5 then
								Hurt(body, h.hgHurt)
								h.hgHurt = 0
								h:SetNWFloat("hgOut", h.hgOut)
								sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", belly, 64, math.random(85, 125), 0.4)
								if hg.SpawnBloodCloud and math.random(7) == 1 then hg.SpawnBloodCloud(belly, dir, 0.1, 1) end
							end
						end
						-- the rest pulls at both ends
						local over = math.min(d - h.hgOut, 40)
						if over > 0 then
							phys:SetVelocity(phys:GetVelocity() * 0.9 - dir * over * 1.5)
							if body:IsRagdoll() then
								local p = body:GetPhysicsObjectNum(body:TranslateBoneToPhysBone(body:LookupBone(B .. "Spine1") or 0))
								if IsValid(p) then p:ApplyForceCenter(dir * p:GetMass() * over * 60 * dt) end
							elseif body:IsPlayer() then body:SetVelocity(dir * over * 6 * dt) end
						end
					end
					if d > MOST + 34 then Tear(h, body) end
				end
			end
		end
	end
end)