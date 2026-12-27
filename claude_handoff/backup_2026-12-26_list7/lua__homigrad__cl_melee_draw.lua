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
	back = { out = 0.8, away = 0.56, reach = 0.38, pitch = 118, roll = 26 },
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
		if IsValid(put.wep) then put.wep.hgDraw, put.wep.hgDrawHide = nil, nil end
		ply.hgPut = nil
	end
	return wep
end

-- still (or again) on the body: sh_meleeholster.lua draws it there
function MD.Stowed(ply, wep)
	local put = ply.hgPut
	if put and put.wep == wep then return false end
	local d = wep.hgDraw
	if d and not d.away and ply:GetActiveWeapon() == wep then return CurTime() < d.at + d.dur * d.way.reach end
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
	if d.spot == "back" then return -5 * k, -13 * k, 0.4 * k end
	return 5 * k, (d.spot == "hip" and 9 or -8) * k, 0.8 * k
end