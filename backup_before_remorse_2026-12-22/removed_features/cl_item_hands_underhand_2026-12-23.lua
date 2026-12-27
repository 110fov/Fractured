-- Picking things up and putting them down: the arm goes out to the thing, closes
-- on it and brings it in; letting go is a short underhand swing. Also the body's
-- part of it: hg.BodyDip bends the knees and the back with the feet staying where
-- they are (used here and while somebody holds a slit throat).
-- Runs inside hg.MainTPIKFunction (cl_tpik.lua). Server: sv_item_hands.lua

local H
local GRAB_LEN, TOSS_LEN = 0.84, 0.72
local CLOSE, BRING, AWAY = 0.2, 0.27, 0.56

local function Clear(ply)
	local a = ply.fracItem
	if a and IsValid(a.ghost) then a.ghost:Remove() end
	ply.fracItem = nil
end

net.Receive("FracItemHands", function()
	local ply = net.ReadEntity()
	local toss, big = net.ReadBool(), net.ReadBool()
	local pos, ang = net.ReadVector(), net.ReadAngle()
	local model, scale, wep
	if not toss then model, scale, wep = net.ReadString(), net.ReadFloat(), net.ReadUInt(13) end
	if not IsValid(ply) or not ply:IsPlayer() then return end
	Clear(ply)
	ply.fracItem = { at = CurTime(), toss = toss, big = big, pos = pos, ang = ang, model = model, scale = scale, wep = wep }
	-- it is in the hand, not on the back yet (homigrad_base/sh_worldmodel.lua)
	if wep and wep > 0 then ply.fracGrabHide, ply.fracGrabHideAt = wep, CurTime() + 0.5 end
end)

local function Ghost(ply, a)
	if a.ghost ~= nil then return IsValid(a.ghost) and a.ghost or nil end
	a.ghost = false
	if not util.IsValidModel(a.model) then return end
	local g = ClientsideModel(a.model, RENDERGROUP_OPAQUE)
	if not IsValid(g) then return end
	g:SetModelScale(a.scale)
	g:SetPos(a.pos)
	g:SetAngles(a.ang)
	a.ghost = g
	local lo, hi = g:GetModelBounds()
	a.center = (lo + hi) * 0.5 * a.scale
	local s = hi - lo
	a.axis = s.x >= s.y and s.x >= s.z and Vector(1, 0, 0) or s.y >= s.z and Vector(0, 1, 0) or Vector(0, 0, 1)
	a.half = math.min(math.max(s.x, s.y, s.z) * a.scale * 0.28, 9)
	-- whatever happens to the player, it doesn't stay behind
	SafeRemoveEntityDelayed(g, GRAB_LEN)
	return g
end

local function Mix(k, a, b) return LerpVector(k, a, b) end

local function Grab(ply, wpn, a, t)
	local fr = H.Frame(ply)
	if not fr then return end
	local E = H.Ease
	local empty = H.EMPTY[wpn:GetClass()]
	local fwd, right, up = fr.fwd, fr.right, fr.up

	-- the new weapon came up: hand over to it
	if a.with == nil then a.with = wpn elseif a.with ~= wpn and not a.out then a.out = t end
	local w = E(t / 0.17) * (1 - E((t - AWAY) / (GRAB_LEN - AWAY)))
	if a.out then w = w * (1 - E((t - a.out) / 0.14)) end

	local side = empty and hg.CanUseRightHand(ply) and "R" or hg.CanUseLeftHand(ply) and "L" or nil
	local g = Ghost(ply, a)
	if not side or w <= 0 then
		if g then g:Remove() end
		return
	end
	local s = side == "R" and 1 or -1
	local carry = E((t - BRING) / (AWAY - BRING))

	-- a weapon comes up in front of the chest, anything else goes to the pocket
	local isGun = a.wep and a.wep > 0
	local rest = isGun and (fr.mid + fwd * 12 - up * 8 + right * (4 * s)) or (fr.mid + fwd * 5 - up * 19 + right * (8.5 * s))
	local at = Mix(carry, a.pos, rest) + (up * 3 + fwd * 3) * math.sin(carry * math.pi)

	local flat = a.pos - fr[side]
	flat.z = 0
	if flat:LengthSqr() < 4 then flat = Vector(fwd) end
	flat:Normalize()
	local fingers = Mix(carry, flat * 0.65 - up * 0.75, (fwd * 0.8 - right * (0.35 * s) - up * (isGun and 0.05 or 0.6)))
	local normal = Mix(carry, -up * 0.8 - flat * 0.25, -right * (0.85 * s) - up * 0.25)
	local ang = H.PalmAngle(fingers, normal)

	-- where the hand really gets to: the arm has a length
	local grip = Vector(at)
	local axis
	if g and a.big then
		axis = LocalToWorld(a.axis, angle_zero, vector_origin, a.ghostAng or a.ang)
		if axis:Dot(right) * s < 0 then axis = -axis end
		grip = grip + axis * (a.half * 0.6)
	end
	local wrist = H.Reach(fr, side, H.WristFor(grip, ang), 21)
	local palm = wrist + (grip - H.WristFor(grip, ang))

	-- a hand that wasn't on anything has no arm pose to come from
	local lerpKey = side == "R" and "lerp_rh" or "lerp_lh"
	ply[lerpKey] = 1
	H.ElbowOut(ply, fr, side, 11, 11, -4)
	H.Place(ply, wpn, side, wrist, ang, w)
	local shut = E((t - 0.12) / (CLOSE - 0.12)) * (1 - E((t - AWAY) / 0.12))
	local curl = a.big and 1 or 1.15
	H.Fingers(ply, side, { Lerp(shut, -5, -34 * curl), Lerp(shut, -9, -42 * curl), Lerp(shut, -6, -26 * curl), w = w })

	-- something long is lifted with both hands
	if axis and empty and side == "R" and hg.CanUseLeftHand(ply) then
		local w2 = w * E((t - 0.05) / 0.16)
		local other = palm - axis * (a.half * 1.6)
		local la = H.PalmAngle(Mix(carry, flat * 0.6 - up * 0.8, fwd * 0.75 + right * 0.45), Mix(carry, -up * 0.8 - flat * 0.25, right * 0.3 + up * 0.8))
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 11, 11, -4)
		H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(other, la), 21), la, w2)
		H.Fingers(ply, "L", { Lerp(shut, -5, -30), Lerp(shut, -9, -38), Lerp(shut, -6, -24), w = w2 })
	end

	if not g then return end
	if t > AWAY + 0.02 or a.out then
		g:Remove()
		return
	end
	-- from where it lay into the hand as the fingers close
	local k = E((t - 0.13) / (CLOSE - 0.1))
	local level = Angle(0, fwd:Angle().y, 0)
	level.y = a.ang.y + math.AngleDifference(level.y, a.ang.y) * carry
	local ga = LerpAngle(carry, a.ang, level)
	a.ghostAng = ga
	local hold = palm + ang:Right() * 0.6
	if axis then hold = hold - axis * (a.half * 0.6) end
	local center = Mix(k, a.pos, hold)
	local origin = LocalToWorld(-a.center, angle_zero, center, ga)
	g:SetPos(origin)
	g:SetAngles(ga)
	-- into the pocket
	if not isGun then g:SetModelScale(a.scale * (1 - 0.75 * E((t - AWAY + 0.12) / 0.12))) end
end

local function Toss(ply, wpn, a, t)
	local fr = H.Frame(ply)
	if not fr then return end
	local E = H.Ease
	local fwd, right, up = fr.fwd, fr.right, fr.up
	if not a.from then
		-- the hand starts where the thing was, near the hip at the least
		local rel = a.pos - fr.mid
		a.from = Vector(math.Clamp(rel:Dot(fwd), 5, 15), 0, math.Clamp(rel.z, -17, -6))
	end
	local w = E(t / 0.07) * (1 - E((t - 0.24) / (TOSS_LEN - 0.24)))
	local swing = math.ease.OutCubic(math.Clamp(t / 0.22, 0, 1))
	local sink = E((t - 0.22) / 0.4)
	local lift = math.Clamp(-math.sin(math.rad(a.ang.p)), -0.5, 0.6)

	local function Arm(side)
		local s = side == "R" and 1 or -1
		-- down past the hip and up in front: an underhand arc
		local p = fr.mid + fwd * (a.from.x + 10 * swing - 6 * sink) + right * ((6 + 2.5 * swing) * s)
			+ up * (a.from.z + (4 + 9 * lift) * swing - 4 * math.sin(swing * math.pi) - 9 * sink)
		local fingers = fwd * (0.9 - 0.4 * sink) - up * (0.55 - 0.45 * swing + 0.7 * sink) + right * (0.12 * s)
		-- the palm turns up as it opens
		local normal = -right * (s * (1 - 0.75 * swing)) + up * (0.75 * swing * (1 - sink))
		local ang = H.PalmAngle(fingers, normal)
		ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
		H.ElbowOut(ply, fr, side, 9, 13, -5)
		H.Place(ply, wpn, side, H.Reach(fr, side, H.WristFor(p, ang), 21.5), ang, w)
		local open = E((t - 0.05) / 0.09)
		H.Fingers(ply, side, { Lerp(open, -34, 4), Lerp(open, -42, -3), Lerp(open, -26, -2), w = w * (1 - 0.6 * sink), thumb = Angle(0, -12 * open, 0) })
	end
	local empty = H.EMPTY[wpn:GetClass()]
	if empty and hg.CanUseRightHand(ply) then Arm("R") end
	if (a.big or not empty) and hg.CanUseLeftHand(ply) then Arm("L") end
end

function hg.ItemHands(ply, ent, wpn)
	local a = ply.fracItem
	if not a then return end
	H = H or hg.FracHands
	local t = CurTime() - a.at
	if ent ~= ply or not IsValid(wpn) or not H or t < 0 or t > (a.toss and TOSS_LEN or GRAB_LEN) or not ply:Alive()
		or ply:GetNWBool("ZC_NeckStagger", false) then
		if t >= 0 then Clear(ply) end
		return
	end
	if a.toss then Toss(ply, wpn, a, t) else Grab(ply, wpn, a, t) end
end

---------------------------------------------------------------------------
-- knees and back
---------------------------------------------------------------------------
local function Turn(ent, name, axis, deg)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local ang, scale = m:GetAngles(), m:GetScale()
	ang:RotateAroundAxis(axis, deg)
	m:SetAngles(ang)
	m:SetScale(scale)
	hg.bone_apply_matrix(ent, b, m)
end

local cvThird, cvGopro
local function OwnEyes(ply)
	if ply ~= LocalPlayer() or GetViewEntity() ~= ply then return false end
	cvThird, cvGopro = cvThird or GetConVar("hg_thirdperson"), cvGopro or GetConVar("hg_gopro")
	return not (cvThird and cvThird:GetBool()) and not (cvGopro and cvGopro:GetBool())
end

function hg.BodyDip(ply, ent, wpn)
	if ent ~= ply then return end
	local neck = ply:GetNWBool("ZC_NeckStagger", false)
	local a = ply.fracItem
	local st = ply.fracDip
	local loot = ply.fracLootSt -- going through somebody's pockets (hud/cl_frac_loot_menu.lua)
	if not neck and not a and not st and not loot then return end
	if not hg.ReachLeg or not hg.bone_apply_matrix then return end
	H = H or hg.FracHands

	local now = CurTime()
	if not st then st = { neck = 0, floor = 0, at = now } ply.fracDip = st end
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at = now
	local ground = ply:OnGround() and not ply:InVehicle() and ply:GetMoveType() == MOVETYPE_WALK
	st.neck = Lerp(1 - math.exp(-dt * 4), st.neck, neck and ground and 1 or 0)
	st.floor = math.Approach(st.floor, ground and 1 or 0, dt * 6)

	-- hurt and short of breath: the knees give a little, and a little more now and then
	local sway = 0.5 + 0.5 * math.sin(now * 1.9 + ply:EntIndex())
	local drop, lean = st.neck * (4.2 + 1.6 * sway), st.neck * (8 + 3 * sway)

	if a and not a.toss then
		local t = now - a.at
		if t >= 0 and t < GRAB_LEN then
			local down = H.Ease(t / 0.2) * (1 - H.Ease((t - 0.3) / (GRAB_LEN - 0.32)))
			local need = math.Clamp(ply:GetPos().z + (ply:Crouching() and 36 or 54) - a.pos.z - 20, 0, 36)
			local k = down * (H.EMPTY[IsValid(wpn) and wpn:GetClass() or ""] and 1 or 0.45)
			k = k * math.Clamp(1.2 - ply:GetVelocity():Length2D() / 260, 0.35, 1)
			drop = drop + need * 0.5 * k * (ply:Crouching() and 0.3 or 1)
			lean = lean + need * 1.15 * k
		end
	elseif a and a.toss then
		local t = now - a.at
		if t >= 0 and t < 0.5 then lean = lean + 5 * math.sin(t / 0.5 * math.pi) end
	end
	if loot and IsValid(loot.ent) then
		local down = math.Clamp((ply:GetPos().z + 40 - loot.ent:WorldSpaceCenter().z) / 30, 0, 1)
		lean = lean + 30 * down * H.Ease(loot.w or 0)
	end
	if ply:Crouching() then drop = math.min(drop, 6) end
	drop, lean = drop * st.floor, math.min(lean, 48) * st.floor
	if drop < 0.15 and lean < 0.4 then
		if not neck and not a and not loot and st.neck < 0.02 then ply.fracDip = nil end
		return
	end
	if OwnEyes(ply) then return end -- your camera sits on this body

	local pelvis = ply:LookupBone("ValveBiped.Bip01_Pelvis")
	local mp = pelvis and ply:GetBoneMatrix(pelvis)
	if not mp then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local fwd, right = yaw:Forward(), yaw:Right()

	-- hands that are on a weapon stay on it, the feet stay on the floor
	local keep = {}
	for i, name in ipairs({ "R_Hand", "L_Hand", "R_Foot", "L_Foot" }) do
		if i > 2 or (IsValid(wpn) and ((i == 1 and wpn.rhandik) or (i == 2 and wpn.lhandik))) then
			local b = ply:LookupBone("ValveBiped.Bip01_" .. name)
			keep[name] = b and { b, ply:GetBoneMatrix(b) } or nil
		end
	end

	mp:SetTranslation(mp:GetTranslation() - Vector(0, 0, drop) - fwd * (lean * 0.11))
	hg.bone_apply_matrix(ply, pelvis, mp)
	Turn(ply, "ValveBiped.Bip01_Spine", right, -lean * 0.42)
	Turn(ply, "ValveBiped.Bip01_Spine1", right, -lean * 0.33)
	Turn(ply, "ValveBiped.Bip01_Spine2", right, -lean * 0.25)
	-- the eyes stay on what they were on
	Turn(ply, "ValveBiped.Bip01_Neck1", right, lean * 0.25)
	Turn(ply, "ValveBiped.Bip01_Head1", right, lean * 0.3)

	for _, side in ipairs({ "R", "L" }) do
		local foot = keep[side .. "_Foot"]
		if foot and foot[2] then
			hg.ReachLeg(ply, side, foot[2]:GetTranslation(), fwd + right * (side == "R" and 0.22 or -0.22))
			local m = ply:GetBoneMatrix(foot[1])
			if m then
				local scale = m:GetScale()
				m:SetAngles(foot[2]:GetAngles())
				m:SetScale(scale)
				hg.bone_apply_matrix(ply, foot[1], m)
			end
		end
	end
	for _, name in ipairs({ "R_Hand", "L_Hand" }) do
		local h = keep[name]
		if h and h[2] then hg.bone_apply_matrix(ply, h[1], h[2]) end
	end
end