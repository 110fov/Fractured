-- Taking a melee weapon out and putting it away, in your own eyes and on others.
-- A knife comes out of the trouser pocket, a pipe or a hatchet off the hip, and
-- anything big over the right shoulder off the back; the same way back when you
-- switch away from it. Where it goes: hg.MeleeStowSpot (equipment_system/sh_meleeholster.lua).
--   hg_melee_draw 0/1
hg = hg or {}
hg.MeleeDraw = hg.MeleeDraw or {}
local MD = hg.MeleeDraw
local cv = CreateClientConVar("hg_melee_draw", "1", true, false, "Taking melee weapons out of the pocket, off the hip or off the back", 0, 1)

-- out / away: seconds. reach: the part of it where the empty hand goes there first.
-- turn: pitch and roll of the weapon where it is stowed
local WAY = {
	pocket = { out = 0.58, away = 0.4, reach = 0.36, pitch = -78, roll = 14 },
	hip = { out = 0.62, away = 0.42, reach = 0.36, pitch = -96, roll = -24 },
	back = { out = 1, away = 0.86, reach = 0.32, pitch = 118, roll = 26 },
}

local function Smooth(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function At(ent, name)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation()
end

local function Can(ply, ent, wep)
	return cv:GetBool() and ent == ply and ply:Alive() and IsValid(wep) and wep.ismelee2 and not ply:InVehicle()
		and ply:GetNWFloat("MH_Kill", 0) < CurTime() and not (ply.suiciding == true)
end

-- Which weapon the hands are busy with right now: called for everybody who is drawn
-- (fake/sh_render.lua). While the last one is still being put away, that one.
function MD.Weapon(ent, ply, wep)
	local now = CurTime()
	local last = ply.hgDrawnWep
	if last ~= wep then
		-- A second switch can interrupt the old holster before its timer ends.
		local put = ply.hgPut
		if put and IsValid(put.wep) and put.wep:GetOwner() == ply then
			put.wep.hgDraw, put.wep.hgDrawHide = nil, nil
		end
		if IsValid(last) and last:GetOwner() == ply then
			last.hgDraw, last.hgDrawHide = nil, nil
		end
		ply.hgDrawnWep = wep
		local seen = ply.hgDrawnAt and now - ply.hgDrawnAt < 0.5 -- not when they walk into sight
		ply.hgPut = nil
		if last ~= nil and seen then
			local wait = 0
			if IsValid(last) and last:GetOwner() == ply and Can(ply, ent, last) then
				local way = WAY[hg.MeleeStowSpot(last) or "pocket"]
				ply.hgPut = { wep = last, at = now, dur = way.away }
				last.hgDraw = { at = now, dur = way.away, way = way, spot = hg.MeleeStowSpot(last) or "pocket", away = true }
				wait = way.away
			end
			-- one just picked up is already in the hand (cl_item_hands.lua)
			local grabbed = IsValid(wep) and (ply.fracGrabHide == wep:EntIndex() and (ply.fracGrabHideAt or 0) > now - 1)
			-- (or handed over from the left: sh_dual_wield.lua)
			if now - ply:GetNWFloat("hgDualPass", 0) < 1 then grabbed = true end
			if Can(ply, ent, wep) and not grabbed then
				local spot = hg.MeleeStowSpot(wep) or "pocket"
				wep.hgDraw = { at = now + wait, dur = WAY[spot].out, way = WAY[spot], spot = spot }
			end
		end
	end
	ply.hgDrawnAt = now

	local put = ply.hgPut
	if put then
		if now < put.at + put.dur and IsValid(put.wep) and put.wep:GetOwner() == ply and ent == ply then return put.wep end
		if IsValid(put.wep) and put.wep:GetOwner() == ply then put.wep.hgDraw, put.wep.hgDrawHide = nil, nil end
		ply.hgPut = nil
	end
	return wep
end

-- still (or again) on the body: sh_meleeholster.lua draws it there
-- (second: how far it has slid out of the hand and into its place on the back, 0..1)
function MD.Stowed(ply, wep)
	local put = ply.hgPut
	local d = wep.hgDraw
	local k = d and MD.Slid(d) or 0
	if k > 0 and d.mpos then return true, k, d end
	if put and put.wep == wep then return false end
	if d and not d.away and ply:GetActiveWeapon() == wep then return CurTime() < d.at + d.dur * d.way.reach end
end

-- a big one is let down behind the shoulder and slides into the belt, and is drawn up out of it
function MD.Slid(d)
	if d.spot ~= "back" then return 0 end
	local p = (CurTime() - d.at) / d.dur
	if d.away then return Smooth((p - 0.5) / 0.46) end
	if p < d.way.reach then return 1 end
	return 1 - Smooth((p - d.way.reach) / 0.3)
end
-- where the model is in the hand, right before it is drawn there. True: it is drawn on the body
function MD.Slide(wep, pos, ang, hand)
	local d = wep.hgDraw
	local own = wep:GetOwner()
	if not d or d.spot ~= "back" or not IsValid(own) or not hg.HasMeleeHolster or not hg.HasMeleeHolster(own) then return end
	d.mpos, d.mang = Vector(pos), Angle(ang)
	-- where along it the hand has it: that end has to stick up behind the shoulder
	if hand and MD.Slid(d) == 0 then wep.hgGripAt = WorldToLocal(hand, angle_zero, pos, ang) end
	return MD.Slid(d) > 0
end

function MD.Busy(wep) return wep.hgDraw ~= nil end

local handAt = Vector()
-- pos, ang: where the weapon's model would be. Moves it so that the hand on it goes
-- to where it is kept and back.
function MD.Pose(wep, owner, model, pos, ang)
	local d = wep.hgDraw
	if not d or not pos or not ang then return pos, ang end
	local p = (CurTime() - d.at) / d.dur
	if p >= 1 or not IsValid(model) or IsValid(owner.FakeRagdoll) then
		if not d.away then wep.hgDraw = nil end
		wep.hgDrawHide = d.away or nil
		return pos, ang
	end
	p = math.max(p, 0)

	-- the hand's own place on the model, as it was drawn last
	local b = model:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = b and model:GetBoneMatrix(b)
	if m then
		local rel = WorldToLocal(m:GetTranslation(), angle_zero, model:GetPos(), model:GetAngles())
		if rel:LengthSqr() < 3600 then d.rel = rel end
	end
	local rel = d.rel or handAt
	local hold = LocalToWorld(rel, angle_zero, pos, ang)

	local flat = Angle(0, owner:EyeAngles().y, 0)
	local f, r, u = flat:Forward(), flat:Right(), vector_up
	local pelvis, chest = At(owner, "ValveBiped.Bip01_Pelvis"), At(owner, "ValveBiped.Bip01_Spine4")
	if not pelvis or not chest then return pos, ang end

	local kept, over -- where it is kept, and the point the hand swings round on its way
	if d.spot == "back" then
		kept = chest + r * 5 - f * 6 + u * 6
		over = chest + r * 12 + f * 4 + u * 17
	elseif d.spot == "hip" then
		kept = pelvis - r * 4 + f * 6 + u * 3
		over = kept + f * 9 + u * 9
	else
		kept = pelvis + r * 8 + f * 3.5 - u * 2
		over = kept + r * 3 + f * 5 + u * 9
	end

	local reach = d.away and 0 or d.way.reach
	local x, at
	if d.away then
		x = 1 - Smooth(p)
	elseif p < reach then
		-- the empty hand goes there first
		x = 0
		local k = Smooth(p / reach)
		local from = d.spot == "back" and over + f * 2 - u * 12 or kept + f * 7 + u * 5
		at = LerpVector(k, from, kept)
	else
		x = Smooth((p - reach) / (1 - reach))
	end
	at = at or kept * ((1 - x) * (1 - x)) + over * (2 * x * (1 - x)) + hold * (x * x)
	wep.hgDrawHide = not d.away and p < reach or nil

	local turn = 1 - x
	ang = Angle(ang.p, ang.y, ang.r)
	ang:RotateAroundAxis(r, d.way.pitch * turn)
	ang:RotateAroundAxis(f, d.way.roll * turn)
	pos = at - LocalToWorld(rel, angle_zero, vector_origin, ang)
	return pos, ang
end

-- the body goes with it a little: shoulder back and down to the pocket, or up and
-- round for the back. lean, twist for hg.BodyDip
function MD.Body(wep)
	local d = wep.hgDraw
	if not d then return end
	local p = (CurTime() - d.at) / d.dur
	if p < 0 or p > 1 then return end
	local k = math.sin(math.pi * p)
	if d.spot == "back" then
		-- leaned forward under it and the shoulder turned back, then it all comes round again
		return 9 * k - 12 * math.sin(math.pi * math.min(p * 2, 1)) * (d.away and 1 or 0.4), -20 * k, 1.8 * k
	end
	return 5 * k, (d.spot == "hip" and 9 or -8) * k, 0.8 * k
end
-- the left arm: it lets go of the shaft, goes round behind the hip and guides the lower end in; on the
-- way out it waits at the side and comes up to meet the shaft (called from cl_move_pose.lua)
function MD.Arms(ent, ply)
	if ent ~= ply then return end
	local wep = ply.hgPut and ply.hgPut.wep or ply:GetActiveWeapon()
	local d = IsValid(wep) and wep.hgDraw
	local L, H = hg.LimpKit, hg.FracHands
	if not d or d.spot ~= "back" or not L or not H or hg.ArmLimp and hg.ArmLimp(ply, "L") then return end
	local p = (CurTime() - d.at) / d.dur
	if p < 0 or p >= 1 then return end
	local pelvis = At(ent, "ValveBiped.Bip01_Pelvis")
	if not pelvis then return end
	local f = Angle(0, ply:EyeAngles().y, 0):Forward()
	local r = f:Cross(vector_up)
	local side = pelvis - r * 9.5 + f * 4 + vector_up * 2
	local behind = pelvis - r * 7.5 - f * 7 + vector_up * 5
	local at, w, back
	if d.away then
		back = Smooth((p - 0.3) / 0.25) * (1 - Smooth((p - 0.8) / 0.2))
		w = Smooth(p / 0.25) * (1 - Smooth((p - 0.86) / 0.14))
	else
		back = Smooth(p / 0.2) * (1 - Smooth((p - 0.38) / 0.24)) * 0.8
		w = Smooth(p / 0.1) * (1 - Smooth((p - 0.66) / 0.34))
	end
	at = LerpVector(back, side, behind)
	local fingers = LerpVector(back, f * 0.35 - vector_up, r * 0.7 - f * 0.4 + vector_up * 0.3):GetNormalized()
	local palm = H.PalmAngle(fingers, LerpVector(back, r, f + r * 0.2):GetNormalized())
	L.PutArm(ent, "L", H.WristFor(at, palm), palm, -r * 0.8 - f * 0.5, w)
end
