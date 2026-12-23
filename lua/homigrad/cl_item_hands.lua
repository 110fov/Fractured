-- Picking things up and putting them down. Something on the floor: down into a crouch,
-- the arm comes over it and onto it, closes, lifts it straight off the floor and only
-- then brings it in, on the way up again. Letting go is an overhand throw, out and down. Also the body's
-- part of it: hg.BodyDip bends the knees and the back with the feet staying where
-- they are (used here and while somebody holds a slit throat).
-- Runs inside hg.MainTPIKFunction (cl_tpik.lua). Server: sv_item_hands.lua

local H
local TOSS_LEN = 0.7
-- reach: the hand is on it. close: the fingers have it. bring: it leaves the floor.
-- away: it is in front of the chest or in the pocket. up: the knees straighten again
local LOW = { reach = 0.36, close = 0.45, bring = 0.47, away = 1, len = 1.36, up = 0.58 }
local HIGH = { reach = 0.24, close = 0.31, bring = 0.33, away = 0.74, len = 1.04 }
local RELEASE = 0.2 -- the hand opens (sv_item_hands.lua)

local cvThird, cvGopro
local function OwnEyes(ply)
	if ply ~= LocalPlayer() or GetViewEntity() ~= ply then return false end
	cvThird, cvGopro = cvThird or GetConVar("hg_thirdperson"), cvGopro or GetConVar("hg_gopro")
	return not (cvThird and cvThird:GetBool()) and not (cvGopro and cvGopro:GetBool())
end

-- who is doing something with their hands right now
local busy = {}
local function Clear(ply)
	local a = ply.fracItem
	if a and IsValid(a.ghost) then a.ghost:Remove() end
	ply.fracItem = nil
end

net.Receive("FracItemHands", function()
	local ply = net.ReadEntity()
	local toss, big = net.ReadBool(), net.ReadBool()
	local pos, ang = net.ReadVector(), net.ReadAngle()
	local model, scale, wep, late, low = net.ReadString(), net.ReadFloat(), net.ReadUInt(13), net.ReadBool(), net.ReadBool()
	if not IsValid(ply) or not ply:IsPlayer() then return end
	Clear(ply)
	ply.fracItem = { at = CurTime() - (late and RELEASE - 0.03 or 0), late = late, low = low, T = low and LOW or HIGH, toss = toss, big = big, pos = pos, ang = ang, model = model, scale = scale, wep = wep }
	busy[ply] = ply.fracItem
	-- it is in the hand, not on the back yet (homigrad_base/sh_worldmodel.lua)
	if not toss and wep > 0 then ply.fracGrabHide, ply.fracGrabHideAt = wep, CurTime() + (low and 1.2 or 0.94) end
end)

-- the weapon itself is up: the one the hand was bringing in goes in that same frame
hook.Add("Think", "frac_item_hands", function()
	for ply, a in pairs(busy) do
		local wep = IsValid(ply) and ply:GetActiveWeapon()
		local up = a.wep and a.wep > 0 and not a.toss and IsValid(wep) and wep:EntIndex() == a.wep
		if up and IsValid(a.ghost) then
			a.ghost:SetNoDraw(true)
			a.ghost:Remove()
		end
		if up or not IsValid(ply) or ply.fracItem ~= a then busy[ply] = nil end
	end
end)

local function Ghost(ply, a)
	if a.ghost ~= nil then return IsValid(a.ghost) and a.ghost or nil end
	a.ghost = false
	-- (looked at for the first time when it is all but over)
	if not busy[ply] then return end
	if a.model == "" or not util.IsValidModel(a.model) then return end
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
	SafeRemoveEntityDelayed(g, a.T.len)
	return g
end

local function Mix(k, a, b) return LerpVector(k, a, b) end

local function Grab(ply, wpn, a, t)
	local fr = H.Frame(ply)
	if not fr then return end
	local E = H.Ease
	local empty = H.EMPTY[wpn:GetClass()]
	local fwd, right, up = fr.fwd, fr.right, fr.up
	local T = a.T
	local AWAY = T.away

	-- the new weapon came up: hand over to it
	if a.with == nil then a.with = wpn elseif a.with ~= wpn and not a.out then a.out = t end
	-- a weapon that does not come up (you took another one meanwhile) is put away: to the
	-- belt, a long one over the shoulder
	local isGun = a.wep and a.wep > 0
	local late = isGun and not a.out and 0.2 or 0
	local stow = late > 0 and E((t - AWAY) / late) or 0
	local w = E(t / (T.reach * 0.7)) * (1 - E((t - AWAY - late) / (T.len - AWAY - late)))
	if a.out then w = w * (1 - E((t - a.out) / 0.14)) end

	local side = empty and hg.CanUseRightHand(ply) and "R" or hg.CanUseLeftHand(ply) and "L" or nil
	local g = Ghost(ply, a)
	if not side or w <= 0 then
		if g then g:Remove() end
		return
	end
	local s = side == "R" and 1 or -1
	local carry = E((t - T.bring - 0.07) / (AWAY - T.bring - 0.07))
	local lift = E((t - T.bring) / 0.24) * (1 - carry)

	-- a weapon comes up in front of the chest, anything else goes to the pocket
	-- (your own eyes are bent over it: not right in front of them)
	local near = OwnEyes(ply) and empty
	local rest = isGun and (fr.mid + fwd * (near and 19 or 12) - up * (near and 12 or 8) + right * (4 * s)) or (fr.mid + fwd * 5 - up * 19 + right * (8.5 * s))
	if stow > 0 then rest = Mix(stow, rest, a.big and fr.mid + up * 9 - fwd * 2 + right * (9 * s) or fr.mid + fwd * 3 - up * 18 + right * (9 * s)) end
	-- over it first, then down onto it
	local hover = 1 - E((t - T.reach * 0.35) / (T.reach * 0.65))
	local at = Mix(carry, a.pos, rest) + (up * 2 + fwd * 3) * math.sin(carry * math.pi) + up * (6 * lift + 7 * hover)

	local flat = a.pos - fr[side]
	flat.z = 0
	if flat:LengthSqr() < 4 then flat = Vector(fwd) end
	flat:Normalize()
	local fingers = Mix(carry, flat * 0.65 - up * 0.75, (fwd * 0.8 - right * (0.35 * s) - up * (isGun and 0.05 or 0.6)))
	local normal = Mix(carry, -up * 0.8 - flat * 0.25, -right * (0.85 * s) - up * 0.25)
	local ang = H.PalmAngle(fingers, normal)
	-- something small turns with the fist that closed on it
	local held
	if not a.big then
		local first = H.PalmAngle(flat * 0.65 - up * 0.75, -up * 0.8 - flat * 0.25)
		local _, rel = WorldToLocal(vector_origin, a.ang, vector_origin, first)
		_, held = LocalToWorld(vector_origin, rel, vector_origin, ang)
	end

	-- where the hand really gets to: the arm has a length
	local grip = Vector(at)
	local axis
	if g and a.big then
		axis = LocalToWorld(a.axis, angle_zero, vector_origin, a.ghostAng or a.ang)
		if axis:Dot(right) * s < 0 then axis = -axis end
		grip = grip + axis * (a.half * 0.6)
	end
	local wrist = H.Reach(fr, side, H.WristFor(grip, ang), 22.5)
	local palm = wrist + (grip - H.WristFor(grip, ang))

	-- a hand that wasn't on anything has no arm pose to come from
	local lerpKey = side == "R" and "lerp_rh" or "lerp_lh"
	ply[lerpKey] = 1
	-- (a wrist only bends so far: the elbow goes where the hand needs it)
	local pole = H.ElbowFor(fr, side, wrist, ang)
	ang = H.Bend((wrist - H.Elbow(ply, fr[side], pole, wrist)):GetNormalized(), ang)
	H.Pole(ply, side, pole, w)
	H.Place(ply, wpn, side, wrist, ang, w)
	local shut = E((t - T.reach + 0.04) / (T.close - T.reach + 0.04)) * (1 - E((t - AWAY - late) / 0.12))
	local curl = a.big and 1 or 1.15
	H.Fingers(ply, side, { Lerp(shut, 2, -34 * curl), Lerp(shut, -6, -42 * curl), Lerp(shut, -4, -26 * curl), w = w, thumb = Angle(0, -10 * (1 - shut), 0) })

	-- something long is lifted with both hands
	if axis and empty and side == "R" and hg.CanUseLeftHand(ply) then
		local w2 = w * E((t - 0.05) / (T.reach * 0.7))
		local other = palm - axis * (a.half * 1.6)
		local la = H.PalmAngle(Mix(carry, flat * 0.6 - up * 0.8, fwd * 0.75 + right * 0.45), Mix(carry, -up * 0.8 - flat * 0.25, right * 0.3 + up * 0.8))
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 11, 11, -4)
		H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(other, la), 21), la, w2)
		H.Fingers(ply, "L", { Lerp(shut, -5, -30), Lerp(shut, -9, -38), Lerp(shut, -6, -24), w = w2 })
	elseif a.low and empty and side == "R" and hg.CanUseLeftHand(ply) then
		-- the other hand leans on the knee
		local w2 = E((t - 0.1) / 0.3) * (1 - E((t - T.up - 0.1) / 0.4))
		local knee = w2 > 0 and H.BoneMat(ply, "ValveBiped.Bip01_L_Calf")
		if knee then
			local la = H.PalmAngle(fwd * 0.75 + right * 0.55 - up * 0.35, -up * 0.9 - fwd * 0.3)
			ply.lerp_lh = 1
			H.ElbowOut(ply, fr, "L", 12, 9, -3)
			H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(knee:GetTranslation() + up * 3 - fwd * 1.5, la), 22.5), la, w2)
			H.Fingers(ply, "L", { -14, -22, -14, w = w2 })
		end
	end

	if not g then return end
	if t > AWAY + 0.02 + late or a.out then
		g:Remove()
		return
	end
	-- from where it lay into the hand as the fingers close
	local k = E((t - T.reach) / (T.close - T.reach + 0.06))
	local level = Angle(0, fwd:Angle().y, 0)
	level.y = a.ang.y + math.AngleDifference(level.y, a.ang.y) * carry
	local ga = held or LerpAngle(carry, a.ang, level)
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

-- The arm comes up beside the head and throws forward and down, like putting
-- something away in anger. The hand opens at RELEASE, on the way down.
local function Toss(ply, wpn, a, t)
	local fr = H.Frame(ply)
	if not fr then return end
	local E = H.Ease
	local fwd, right, up = fr.fwd, fr.right, fr.up
	local g = Ghost(ply, a)

	local w = (a.late and 1 or E(t / 0.08)) * (1 - E((t - 0.42) / (TOSS_LEN - 0.42)))
	local cock = E(t / 0.13)
	local go = math.Clamp((t - 0.125) / 0.17, 0, 1)
	go = go * go * (3 - 2 * go)
	local after = E((t - 0.28) / 0.26)

	-- up behind the ear, over the top, out in front, down across the body
	local function Path(s)
		local start = fwd * 12 - up * 7 + right * (6 * s)
		local high = fwd * 1 + up * 13 + right * (10.5 * s)
		local front = fwd * 22 + up * 3 + right * (4.5 * s)
		local low = fwd * 13 - up * 19 - right * (1 * s)
		local p = Mix(go, Mix(cock, start, high), front) + up * (math.sin(go * math.pi) * 5)
		return fr.mid + Mix(after, p, low)
	end

	local function Arm(side)
		local s = side == "R" and 1 or -1
		local p = Path(s)
		-- the hand is bent back at the top and snaps over
		local fingers = Mix(after, Mix(go, up * 0.9 - fwd * 0.55 * cock + fwd * 0.4 * (1 - cock), fwd * 0.75 - up * 0.65), fwd * 0.35 - up * 0.95)
		local normal = Mix(go, fwd * 0.8 + up * 0.35 - right * (0.4 * s), -up * 0.75 - right * (0.35 * s) - fwd * 0.45)
		local ang = H.PalmAngle(fingers, Mix(after, normal, -fwd * 0.75 - right * (0.6 * s)))
		ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
		H.ElbowOut(ply, fr, side, Lerp(go, 13, 9), Lerp(go, 4, 9), Lerp(go, 5, -3))
		local want = H.WristFor(p, ang)
		local wrist = H.Reach(fr, side, want, 22)
		H.Place(ply, wpn, side, wrist, ang, w)
		local open = E((t - RELEASE + 0.03) / 0.06)
		local rest = E((t - 0.34) / 0.2)
		H.Fingers(ply, side, { Lerp(open, -36, 6 - 14 * rest), Lerp(open, -44, -2 - 16 * rest), Lerp(open, -28, -2 - 10 * rest),
			w = w, thumb = Angle(0, -14 * open * (1 - rest), 0) })
		return wrist + (p - want), ang
	end

	local empty = H.EMPTY[wpn:GetClass()]
	local palm, ang, both
	if empty and hg.CanUseRightHand(ply) then palm, ang = Arm("R") end
	if (a.big or not empty) and hg.CanUseLeftHand(ply) then
		local p2, a2 = Arm("L")
		if palm then palm, both = (palm + p2) * 0.5, true else palm, ang = p2, a2 end
	end

	if not g then return end
	if not palm or t >= RELEASE + 0.02 then
		g:Remove()
		return
	end
	-- it hangs back from the hand at the top and comes over with it
	local flat = Angle(Lerp(go, -65 * cock, 25), fwd:Angle().y, 0)
	local ga = LerpAngle(E(t / 0.1), a.ang, flat)
	local center = Mix(E(t / 0.1), a.pos, both and palm or palm + ang:Right() * 0.6)
	g:SetPos((LocalToWorld(-a.center, angle_zero, center, ga)))
	g:SetAngles(ga)
end
-- A long gun comes off the back (homigrad_base/sh_worldmodel.lua moves the gun): the
-- right hand goes up over the shoulder for it and brings it round.
local function BackDraw(ply, wpn)
	local d = wpn.deploy
	if not d or not wpn.FromBack or not wpn:FromBack() or not hg.CanUseRightHand(ply) then return end
	local len = (wpn.CooldownDeploy or 1) / math.max(wpn.Ergonomics or 1, 0.1)
	local t = 1 - (d - CurTime()) / math.max(len, 0.1)
	if t <= 0 or t >= 0.85 then return end
	H = H or hg.FracHands
	local fr = H and H.Frame(ply)
	if not fr then return end
	local E, fwd, right, up = H.Ease, fr.fwd, fr.right, fr.up

	-- out to the side and up, over the shoulder, onto the stock
	local rise = E(t / 0.2)
	local behind = fr.R + right * 1 - fwd * 6 + up * (6 + 3 * E((t - 0.2) / 0.12) * -1)
	local side = fr.R + right * 9 + fwd * 5 + up * 3
	local at = Mix(E((t - 0.06) / 0.2), side, behind)
	local gun = IsValid(wpn.worldModel) and wpn.worldModel:GetPos()
	local bring = E((t - 0.4) / 0.14)
	if gun and gun:DistToSqr(fr.R) < 60 * 60 then
		at = Mix(bring, at, gun) + (up * 5 + right * 4) * math.sin(bring * math.pi)
	end
	local w = rise * (1 - E((t - 0.56) / 0.22))
	if w <= 0 then return end
	local ang = H.PalmAngle(Mix(bring, -fwd * 0.75 - up * 0.65, fwd * 0.9 - up * 0.2), Mix(bring, -right * 0.75 - fwd * 0.2 - up * 0.3, -right))
	ply.lerp_rh = 1
	H.ElbowOut(ply, fr, "R", 12, Lerp(bring, -5, 8), Lerp(bring, 9, -4))
	H.Place(ply, wpn, "R", H.Reach(fr, "R", H.WristFor(at, ang), 22), ang, w)
	local shut = E((t - 0.24) / 0.12)
	H.Fingers(ply, "R", { Lerp(shut, -2, -36), Lerp(shut, -6, -44), Lerp(shut, -4, -28), w = w })
end

function hg.ItemHands(ply, ent, wpn)
	local a = ply.fracItem
	if ent == ply and IsValid(wpn) and wpn.deploy and not (a and not a.toss) then BackDraw(ply, wpn) end
	if not a then return end
	H = H or hg.FracHands
	local t = CurTime() - a.at
	if ent ~= ply or not IsValid(wpn) or not H or t < 0 or t > (a.toss and TOSS_LEN or a.T.len) or not ply:Alive()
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

-- How far to bend over for it: just enough for that arm to get there. Leaning also takes
-- the knees down and the hips over the feet
local function KneeOf(lean, low) return lean * Lerp(low, 0.3, 0.1) end
local HIPS = 0.13
local function BendFor(ply, a, side, low, fwd, right)
	local hips, arm = H.BoneMat(ply, "ValveBiped.Bip01_Pelvis"), H.BoneMat(ply, "ValveBiped.Bip01_" .. side .. "_UpperArm")
	if not hips or not arm then return 0 end
	hips = hips:GetTranslation()
	local off = arm:GetTranslation() - hips
	local x, y, z = off:Dot(fwd), off:Dot(right), off.z
	-- (the wrist is a little above it and on this side of it)
	local to = a.pos - ply:GetPos()
	to.z = 0
	to:Normalize()
	local wrist = a.pos - hips + Vector(0, 0, 3) - to * 2.3
	local wx, wy, wz = wrist:Dot(fwd), wrist:Dot(right), wrist.z
	for lean = 0, 60, 4 do
		local turn = math.rad(lean * 0.8)
		local s, c = math.sin(turn), math.cos(turn)
		local dx, dz = x * c + z * s + lean * HIPS - wx, z * c - x * s - KneeOf(lean, low) - wz
		if dx * dx + dz * dz + (y - wy) ^ 2 < 21.5 * 21.5 then return lean end
	end
	return 60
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
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local fwd, right = yaw:Forward(), yaw:Right()
	local hips, most, eyes = 0, 48, 0

	if a and not a.toss then
		local t = now - a.at
		local T = a.T
		if t >= 0 and t < T.len then
			local down = H.Ease(t / T.reach) * (1 - H.Ease((t - T.bring - 0.1) / (T.len - T.bring - 0.2)))
			-- (the crouch itself is a real one: hook "frac_item_crouch" below)
			st.low = math.Approach(st.low or 0, ply:Crouching() and 1 or 0, dt * 5)
			local empty = H.EMPTY[IsValid(wpn) and wpn:GetClass() or ""]
			local need = BendFor(ply, a, empty and hg.CanUseRightHand(ply) and "R" or "L", st.low, fwd, right)
			st.need = st.need and Lerp(1 - math.exp(-dt * 12), st.need, need) or need
			-- (the new weapon comes up while you are still on the way: no jump there)
			st.empty = math.Approach(st.empty or (empty and 1 or 0), empty and 1 or 0, dt * 3.4)
			local bare = H.Ease(st.empty)
			local k = down * Lerp(bare, 0.7, 1)
			eyes = bare * H.Ease(t / 0.15) * (1 - H.Ease((t - T.len + 0.3) / 0.3))
			k = k * math.Clamp(1.2 - ply:GetVelocity():Length2D() / 260, 0.35, 1)
			drop = drop + KneeOf(st.need, st.low) * k
			lean = lean + st.need * k
			hips, most = st.need * HIPS * k, 60
		end
	elseif a and a.toss then
		local t = now - a.at
		-- back a little, then into it
		if t >= 0 and t < 0.6 then lean = lean - 6 * math.sin(math.Clamp(t / 0.2, 0, 1) * math.pi) + 15 * math.sin(math.Clamp((t - 0.14) / 0.46, 0, 1) * math.pi) end
	end
	if loot and IsValid(loot.ent) then
		local down = math.Clamp((ply:GetPos().z + 40 - loot.ent:WorldSpaceCenter().z) / 30, 0, 1)
		lean = lean + 30 * down * H.Ease(loot.w or 0)
	end
	if not a or a.toss then st.need, st.empty = nil, nil end
	if ply:Crouching() then drop = math.min(drop, 6) end
	drop, lean = drop * st.floor, math.min(lean, most) * st.floor
	if drop < 0.15 and lean < 0.4 then
		if not neck and not a and not loot and st.neck < 0.02 then ply.fracDip = nil end
		return
	end
	local own
	if OwnEyes(ply) then
		-- your camera sits on this body: only bend for something you pick up with
		-- bare hands, and less, or the view would dive
		if eyes <= 0 then return end
		local bare = H.Ease(st.empty)
		drop, lean, hips = drop * 0.9 * bare, lean * 0.7 * bare, hips * 0.9 * bare
		own = ply:LookupBone("ValveBiped.Bip01_Neck1")
	end

	local pelvis = ply:LookupBone("ValveBiped.Bip01_Pelvis")
	local mp = pelvis and ply:GetBoneMatrix(pelvis)
	if not mp then return end

	-- hands that are on a weapon stay on it, the feet stay on the floor
	local keep = {}
	for i, name in ipairs({ "R_Hand", "L_Hand", "R_Foot", "L_Foot" }) do
		if i > 2 or (IsValid(wpn) and ((i == 1 and wpn.rhandik) or (i == 2 and wpn.lhandik))) then
			local b = ply:LookupBone("ValveBiped.Bip01_" .. name)
			keep[name] = b and { b, ply:GetBoneMatrix(b) } or nil
		end
	end

	mp:SetTranslation(mp:GetTranslation() - Vector(0, 0, drop) + fwd * (hips > 0 and hips or -lean * 0.11))
	hg.bone_apply_matrix(ply, pelvis, mp)
	Turn(ply, "ValveBiped.Bip01_Spine", right, -lean * 0.42)
	Turn(ply, "ValveBiped.Bip01_Spine1", right, -lean * 0.33)
	Turn(ply, "ValveBiped.Bip01_Spine2", right, -lean * 0.25)
	-- the camera is where the bent head is: in front of the collar, not over it
	if own then
		local m = ply:GetBoneMatrix(own)
		local turn = math.rad(lean * 0.8)
		if m then
			hg.dipEye = m:GetTranslation() + fwd * (8 * math.cos(turn) + 4.5 * math.sin(turn)) + Vector(0, 0, 4.5 * math.cos(turn) - 6 * math.sin(turn))
			hg.dipHow, hg.dipViewAt = eyes, FrameNumber()
		end
	end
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

-- down on your knees for what lies on the floor, and up again as it comes off it
hook.Add("CreateMove", "frac_item_crouch", function(cmd)
	local ply = LocalPlayer()
	local a = IsValid(ply) and ply.fracItem
	if not a or a.toss or not a.low then return end
	local t = CurTime() - a.at
	if t < 0 or t > a.T.up or not ply:Alive() or not ply:OnGround() or ply:InVehicle() then return end
	cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK))
end)

-- bending down for something: your own view goes with the body
local seen = Vector()
local function DipView(ply, view)
	local want = hg.dipEye and FrameNumber() - hg.dipViewAt < 3 and (hg.dipEye - view.origin) * hg.dipHow or vector_origin
	-- follows it directly, but never jumps when it starts or is broken off
	local step = 260 * math.min(RealFrameTime(), 0.05)
	local d = want - seen
	local l = d:Length()
	seen = l > step and seen + d * (step / l) or Vector(want)
	if seen:LengthSqr() < 0.001 then return end
	local tr = util.TraceHull({ start = view.origin, endpos = view.origin + seen, mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), filter = ply, mask = MASK_SOLID_BRUSHONLY })
	view.origin = tr.HitPos
	view.angles.p = view.angles.p + math.min(-seen.z * 0.25, 4)
end
hook.Add("PostHGCalcView", "frac_item_dip", DipView)
hook.Add("PostPostHGCalcView", "frac_item_dip", DipView)