-- Picking things up and putting them down. Something on the floor: down into a crouch,
-- the arm comes over it and onto it, closes, lifts it straight off the floor and only
-- then brings it in, on the way up again. Letting go is an overhand throw, out and down. Also the body's
-- part of it: hg.BodyDip bends the knees and the back with the feet staying where
-- they are (used here and while somebody holds a slit throat).
-- Runs inside hg.MainTPIKFunction (cl_tpik.lua). Server: sv_item_hands.lua

local H

-- reach: the hand is on it. close: the fingers have it. bring: it leaves the floor.
-- away: it is in front of the chest or in the pocket. up: the knees straighten again
local LOW = { reach = 0.36, close = 0.45, bring = 0.47, away = 1, len = 1.36, up = 0.58 }
local HIGH = { reach = 0.24, close = 0.31, bring = 0.33, away = 0.74, len = 1.04 }


local cvThird
local function OwnEyes(ply)
	if ply ~= LocalPlayer() or GetViewEntity() ~= ply then return false end
	cvThird = cvThird or GetConVar("hg_thirdperson")
	return not (cvThird and cvThird:GetBool()) and not (hg.LensOn and hg.LensOn())
end

hg = hg or {}
hg.InOwnEyes = OwnEyes

-- who is doing something with their hands right now
local busy = {}
local function Clear(ply)
	local a = ply.fracItem
	if a and IsValid(a.ghost) then a.ghost:Remove() end
	ply.fracItem = nil
end

net.Receive("FracItemHands", function()
	local ply = net.ReadEntity()
	local toss, big = net.ReadUInt(4), net.ReadBool()
	local pos, ang = net.ReadVector(), net.ReadAngle()
	local model = net.ReadString()
	local org = net.ReadBool() and net.ReadVector() or nil
	local scale, wep, late, low = net.ReadFloat(), net.ReadUInt(13), net.ReadBool(), net.ReadBool()
	local rate, held = net.ReadUInt(7) / 100, net.ReadBool()
	toss = toss > 0 and toss or nil
	if not IsValid(ply) or not ply:IsPlayer() then return end
	Clear(ply)
	ply.fracItem = { at = CurTime() - (late and 0.33 or 0), rate = rate, held = held, late = late, low = low, T = low and LOW or HIGH, toss = toss, big = big, pos = pos, ang = ang, org = org, model = model, scale = scale, wep = wep }
	busy[ply] = ply.fracItem
	-- the weapon hangs on the hand that throws it (weapon_melee.lua)
	local own = held and Entity(wep)
	if IsValid(own) then own.hgTossHand = CurTime() + 0.75 / math.max(rate, 0.2) end
	-- it is in the hand, not on the back yet (homigrad_base/sh_worldmodel.lua)
	if not toss and wep > 0 then ply.fracGrabHide, ply.fracGrabHideAt = wep, CurTime() + (low and 1.2 or 0.94) end
end)

-- the weapon itself is up: the one the hand was bringing in goes in that same frame
hook.Add("Think", "frac_item_hands", function()
	for ply, a in pairs(busy) do
		local wep = IsValid(ply) and ply:GetActiveWeapon()
		local up = a.wep and a.wep > 0 and not a.toss and IsValid(wep) and wep:EntIndex() == a.wep
		-- it is in the other hand already, whichever way it got there: never two of them
		if IsValid(wep) and not a.toss and not up then
			if a.first == nil then a.first = wep
			elseif a.first ~= wep then up = wep.WorldModelExchange == a.model or wep.WorldModelFake == a.model or wep:GetModel() == a.model end
		end
		if up and IsValid(a.ghost) then
			a.ghost:SetNoDraw(true)
			a.ghost:Remove()
		end
		-- (nobody is being drawn with it, or no longer: it does not hang in the air alone)
		if IsValid(a.ghost) and a.seen then a.ghost:SetNoDraw(a.fit ~= nil or FrameNumber() - a.seen > 2) end
		if up or not IsValid(ply) or ply.fracItem ~= a then busy[ply] = nil end
	end
end)

local function Ghost(ply, a)
	a.seen = FrameNumber()
	local g = a.ghost
	if g ~= nil and not IsValid(g) then return end
	if IsValid(g) and a.center then return g end
	if not IsValid(g) then
		-- (looked at for the first time when it is all but over)
		if not busy[ply] then return end
		local wep = Entity(a.wep or 0)
		-- Its entity can arrive after the event. Wait for the real model
		-- rather than flashing the physics placeholder for a frame.
		if (a.wep or 0) > 0 and not IsValid(wep) then return end
		a.ghost = false
		local gun = IsValid(wep) and isstring(wep.WorldModelFake) and wep.WorldModelFake ~= ""
		local live = gun and wep.GetWM and wep:GetWM()
		local same = IsValid(live) and live:GetModel() == wep.WorldModelFake
		if gun then
			-- The server sends the CSS physics model. The animation needs an
			-- isolated copy of the gun we actually see, just like the menu.
			a.model, a.scale = wep.WorldModelFake, wep.FakeScale or 1
			if not hg.SetupWeaponPreview or not hg.WeaponPreviewPreDraw then return end
		end
		if a.model == "" or not (same or util.IsValidModel(a.model) or file.Exists(a.model, "GAME")) then return end
		g = ClientsideModel(a.model, RENDERGROUP_OPAQUE)
		if not IsValid(g) then return end
		a.ghost = g
		g:SetModelScale(a.scale, 0)
		g:DrawShadow(false)
		if gun then
			g:SetNoDraw(true)
			-- Shared fits are in model space. Never cache world coordinates
			-- from the place this particular weapon was picked up.
			g:SetPos(vector_origin)
			g:SetAngles(angle_zero)
			local groups = wep.GetRandomBodygroups and wep:GetRandomBodygroups()
			if not isstring(groups) or groups == "" then groups = wep.FakeBodyGroups end
			if same then
				local digits, out = "0123456789abcdefghijklmnopqrstuvwxyz", {}
				for i = 0, live:GetNumBodyGroups() - 1 do
					local n = live:GetBodygroup(i)
					out[#out + 1] = string.sub(digits, n + 1, n + 1)
				end
				groups = table.concat(out)
				g:SetSkin(live:GetSkin())
			else
				g:SetSkin(wep.GetGlockSkin and wep:GetGlockSkin() or wep:GetSkin())
			end
			a.fit = { Entity = g }
			hg.SetupWeaponPreview(a.fit, a.model, groups, true, wep.AnimList and wep.AnimList.idle)
		end
		-- whatever happens to the player, it doesn't stay behind
		SafeRemoveEntityDelayed(g, a.toss and 1 or a.T.len + 1)
	end
	local lo, hi
	if a.fit then
		if not a.fit.previewFit then hg.WeaponPreviewPreDraw(a.fit, g) end
		local fit = a.fit.previewFit
		if not fit then return end
		lo, hi, a.fit = fit.mins, fit.maxs, nil
	else
		lo, hi = g:GetModelBounds()
		lo, hi = lo * a.scale, hi * a.scale
	end
	a.center = (lo + hi) * 0.5
	if a.org and not a.toss then a.pos = LocalToWorld(a.center, angle_zero, a.org, a.ang) end
	g:SetPos(a.pos)
	g:SetAngles(a.ang)
	g:SetNoDraw(false)
	local s = hi - lo
	a.axis = s.x >= s.y and s.x >= s.z and Vector(1, 0, 0) or s.y >= s.z and Vector(0, 1, 0) or Vector(0, 0, 1)
	a.half = math.min(math.max(s.x, s.y, s.z) * 0.28, 9)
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
	-- it is live (cl_electrocution.lua): the hand can't open, the arm folds up with it, shaking
	local shock, buzz, surge = nil, 0, 0
	if ply.hgShock and hg.ShockHold then shock, buzz, surge = hg.ShockHold(ply) end
	if shock then w, carry, lift = 1, shock, 0 end

	-- a weapon comes up in front of the chest, anything else goes to the pocket
	-- (your own eyes are bent over it: not right in front of them)
	local near = OwnEyes(ply) and empty
	local rest = isGun and (fr.mid + fwd * (near and 19 or 12) - up * (near and 12 or 8) + right * (4 * s)) or (fr.mid + fwd * 5 - up * 19 + right * (8.5 * s))
	if stow > 0 then rest = Mix(stow, rest, a.big and fr.mid + up * 9 - fwd * 2 + right * (9 * s) or fr.mid + fwd * 3 - up * 18 + right * (9 * s)) end
	if shock then rest = fr.mid + fwd * (13 + 0.7 * buzz) - up * (8 - 4 * surge + 0.6 * buzz) + right * ((a.big and 1 or 5) * s + 0.9 * buzz) end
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
	if shock then shut = 1 end
	local curl = shock and 1.45 or a.big and 1 or 1.15
	-- on the way there the hand opens, further for something thick
	local open = math.sin(math.Clamp(t / T.reach, 0, 1) * math.pi) * (a.big and 1 or 0.55)
	H.Fingers(ply, side, { Lerp(shut, 2, -34 * curl) + 9 * open, Lerp(shut, -6, -42 * curl) + 6 * open, Lerp(shut, -4, -26 * curl) + 4 * open, w = w, thumb = Angle(0, -10 * (1 - shut) - 14 * open, 0) })

	-- something long is lifted with both hands
	if axis and empty and side == "R" and hg.CanUseLeftHand(ply) then
		local w2 = w * E((t - 0.05) / (T.reach * 0.7))
		local other = palm - axis * (a.half * 1.6)
		local la = H.PalmAngle(Mix(carry, flat * 0.6 - up * 0.8, fwd * 0.75 + right * 0.45), Mix(carry, -up * 0.8 - flat * 0.25, right * 0.3 + up * 0.8))
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 11, 11, -4)
		H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(other, la), 21), la, w2)
		H.Fingers(ply, "L", { Lerp(shut, -5, -30), Lerp(shut, -9, -38), Lerp(shut, -6, -24), w = w2 })
	elseif shock and empty and side == "R" and hg.CanUseLeftHand(ply) then
		-- the free arm is drawn up against the chest, a fist
		local la = H.PalmAngle(right * 0.55 + up * 0.7 + fwd * 0.25, -fwd * 0.85 + right * 0.2)
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 8, 4 + 5 * surge, 2)
		H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(fr.mid + fwd * (7 + 0.6 * buzz) - right * (7 + 3 * surge) - up * (6 - 5 * surge - 0.7 * buzz), la), 21), la, shock)
		H.Fingers(ply, "L", { -44, -58, -38, w = shock })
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
	local k = shock and 1 or E((t - T.reach) / (T.close - T.reach + 0.06))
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

-- Throwing something: one of the ways in sh_item_hands.lua. The thing lies in the hand as
-- it was held, goes the whole way with it and leaves where the arm lets go, and it flies on
-- here until the real one can be seen.
local function V(fr, x, y, z, s) return fr.fwd * x + fr.right * (y * s) + fr.up * z end

-- how a melee weapon lies in the hand: its own picture knows
local function GripOf(a)
	local wep = Entity(a.wep or 0)
	if not IsValid(wep) or not wep.ismelee2 then return end
	local arms, seen = wep.worldModel, wep.worldModel2
	if not IsValid(arms) then return end
	if not (IsValid(seen) and seen:GetModel() == a.model) then seen = arms:GetModel() == a.model and arms or nil end
	local b = seen and arms:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = b and arms:GetBoneMatrix(b)
	if not m or m:GetTranslation():DistToSqr(seen:GetPos()) > 40 * 40 then return end
	a.gripPos, a.gripAng = WorldToLocal(seen:GetPos(), seen:GetAngles(), m:GetTranslation(), m:GetAngles())
end

local function Toss(ply, wpn, a, t)
	local fr = H.Frame(ply)
	if not fr then return end
	local E, M = H.Ease, hg.ItemMoves
	local K = M.TOSS[a.toss] or M.TOSS[1]
	local open = K.release
	local g = not a.held and Ghost(ply, a) or nil

	local w = (a.late and 1 or E(t / 0.1)) * (1 - E((t - K.len + 0.32) / 0.32))
	local empty = H.EMPTY[wpn:GetClass()]
	local rightHand = (empty or a.held) and hg.CanUseRightHand(ply)
	local both = K.both and rightHand and hg.CanUseLeftHand(ply)
	local x, y, z = M.At(K.hand, t)
	local f1, f2, f3 = M.At(K.fingers, t)
	local n1, n2, n3 = M.At(K.palm, t)
	local off = both and (a.half and math.Clamp(a.half * 1.1, 4.5, 8) or 5) or 0

	local function Arm(side)
		local s = side == "R" and 1 or -1
		local p = both and fr.mid + V(fr, x, y, z, 1) + fr.right * (off * s) or fr.mid + V(fr, x, y, z, s)
		local ang = H.PalmAngle(V(fr, f1, f2, f3, both and 1 or s), V(fr, n1, n2, n3, s))
		ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
		local want = H.WristFor(p, ang)
		local wrist = H.Reach(fr, side, want, 22)
		local pole = H.ElbowFor(fr, side, wrist, ang)
		ang = H.Bend((wrist - H.Elbow(ply, fr[side], pole, wrist)):GetNormalized(), ang)
		H.Pole(ply, side, pole, w)
		H.Place(ply, wpn, side, wrist, ang, w)
		if not a.held or t > open - 0.03 then
			local gone = E((t - open + 0.03) / 0.06)
			local rest = E((t - open - 0.12) / 0.25)
			H.Fingers(ply, side, { Lerp(gone, -36, 4 - 14 * rest), Lerp(gone, -44, -4 - 16 * rest), Lerp(gone, -28, -3 - 10 * rest),
				w = w, thumb = Angle(0, -12 * gone * (1 - rest), 0) })
		end
		return wrist, ang, wrist + (p - want)
	end

	local wrist, ang, palm
	if rightHand then wrist, ang, palm = Arm("R") end
	if both then
		local _, _, p2 = Arm("L")
		palm = (palm + p2) * 0.5
	elseif not rightHand and hg.CanUseLeftHand(ply) then
		wrist, ang, palm = Arm("L")
	end
	-- the free hand points at them, then the elbow is pulled in as the other arm comes round
	if K.off and rightHand and hg.CanUseLeftHand(ply) then
		local ox, oy, oz = M.At(K.off, t)
		local aim = E(t / 0.14) * (1 - E((t - 0.3) / 0.16))
		local la = H.PalmAngle(V(fr, Lerp(aim, 0.55, 0.95), -0.15, Lerp(aim, -0.6, 0.15), -1), V(fr, 0.1, -0.55, -0.8, -1))
		ply.lerp_lh = 1
		local lw = H.Reach(fr, "L", H.WristFor(fr.mid + V(fr, ox, oy, oz, -1), la), 22)
		H.ElbowOut(ply, fr, "L", 11, 10, Lerp(aim, -7, 2), w)
		H.Place(ply, wpn, "L", lw, la, w)
		H.Fingers(ply, "L", { Lerp(aim, -34, -10), Lerp(aim, -44, -14), Lerp(aim, -30, -8), w = w })
	end
	if not g then return end
	if not palm then g:Remove() return end

	if t >= open then
		local real = Entity(a.wep or 0)
		if t > open + 0.3 or not a.flyPos or IsValid(real) and not real:IsDormant() and not real:GetNoDraw() then
			g:Remove()
			return
		end
		local dt = t - open
		local at = a.flyPos + a.fly * dt - fr.up * (300 * dt * dt)
		local ga = Angle(a.flyAng)
		ga:RotateAroundAxis(fr.right, -200 * dt)
		g:SetPos((LocalToWorld(-a.center, angle_zero, at, ga)))
		g:SetAngles(ga)
		return
	end

	if a.gripPos == nil then
		a.gripPos = false
		if rightHand then GripOf(a) end
	end
	local origin, ga
	if a.gripPos and not both then
		origin, ga = LocalToWorld(a.gripPos, a.gripAng, wrist, ang)
	else
		local k = E(t / 0.14)
		if both then
			-- across the body, a hand on either side of its middle
			local fwdYaw = fr.fwd:Angle()
			local flat = a.axis.x == 1 and fr.right:Angle() or a.axis.y == 1 and fwdYaw or fr.fwd:AngleEx(fr.right)
			ga = LerpAngle(k, a.ang, flat)
		else
			if not a.relAng then _, a.relAng = WorldToLocal(vector_origin, a.ang, vector_origin, ang) end
			_, ga = LocalToWorld(vector_origin, a.relAng, vector_origin, ang)
		end
		local near = a.pos:DistToSqr(palm) < 50 * 50
		origin = LocalToWorld(-a.center, angle_zero, near and Mix(k, a.pos, both and palm or palm + ang:Right() * 0.6) or palm, ga)
	end
	g:SetPos(origin)
	g:SetAngles(ga)
	a.flyPos = LocalToWorld(a.center, angle_zero, origin, ga)
	a.flyAng, a.fly = ga, M.Speed(ply, 120, a.toss)
end
-- A long gun comes off the back (homigrad_base/sh_worldmodel.lua moves the gun): the
-- right hand goes up over the shoulder for it and brings it round.
local function BackDraw(ply, wpn)
	local d = wpn.deploy
	if not d or not wpn.FromBack or not wpn:FromBack() or not hg.CanUseRightHand(ply) then return end
	local len = wpn:DeployLen()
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
	-- (hgOneHand: it is out, the other hand is on its way to it)
	if ent == ply and IsValid(wpn) and (wpn.deploy or ply.hgOneHand or wpn.DeployLen and hg.GunDraw and hg.GunDraw.Waits(wpn, ply)) and wpn.DeployLen and not (a and not a.toss) then
		if not (hg.GunDraw and hg.GunDraw.Hands(ply, wpn)) then BackDraw(ply, wpn) end
	end
	if not a then return end
	H = H or hg.FracHands
	local t = (CurTime() - a.at) * (a.rate or 1)
	local throw = a.toss and (hg.ItemMoves.TOSS[a.toss] or hg.ItemMoves.TOSS[1])
	if not a.toss and ply.hgShock and hg.ShockHold and hg.ShockHold(ply) then t = math.min(t, a.T.close) end
	-- another weapon in hand before it was thrown: nothing is thrown
	if a.held and t < throw.release - 0.08 and IsValid(wpn) and wpn:EntIndex() ~= a.wep then t = 99 end
	if ent ~= ply or not IsValid(wpn) or not H or t < 0 or t > (throw and throw.len or a.T.len) or not ply:Alive()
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

local OWN_BODY = { Body = function(wpn) return wpn:FracBody() end }
local MINE_BODY = { Body = function(wpn, ply) return hg.Mines.Body(ply) end } -- (a landmine under the foot: sh_frac_mines.lua)
local SMOKE_BODY = { Body = function(_, ply) return hg.Smoke.Body(ply) end } -- (a lit cigarette: sh_smoke.lua)
local WIPE_BODY = { Body = function(wpn)
	local l, t, d = hg.FaceWipeBody(wpn:GetOwner())
	return l or 0, t or 0, d or 0
end }
-- a needle, a pill or a bottle is held in the pose of empty hands, and in that one only the legs and the
-- eyes turn: the arm goes with the eyes, so the back has to as well
local BACK = { { "Spine", 0.2 }, { "Spine1", 0.25 }, { "Spine2", 0.3 }, { "Spine4", 0.15 } }
local function TurnBack(ply, wpn)
	local on = IsValid(wpn) and wpn.modeValues and wpn.GetHoldType and wpn:GetHoldType() == "normal" and not ply:InVehicle() and ply:WaterLevel() < 2 and ply:GetMoveType() ~= MOVETYPE_LADDER
	local st = ply.hgTurnBack
	if not on and not st then return end
	if not st then st = { w = 0, yaw = 0, at = CurTime() } ply.hgTurnBack = st end
	local dt = math.Clamp(CurTime() - st.at, 0, 0.1)
	st.at = CurTime()
	st.w = math.Approach(st.w, on and 1 or 0, dt * 4)
	if st.w <= 0 then
		if not on then ply.hgTurnBack = nil end
		return
	end
	local far = math.Clamp(math.AngleDifference(ply:EyeAngles().y, ply:GetRenderAngles().y), -70, 70)
	-- (the feet catch up in one go: the back does not)
	st.yaw = Lerp(1 - math.exp(-dt * 18), st.yaw, far)
	local yaw = st.yaw * st.w * st.w * (3 - 2 * st.w)
	if math.abs(yaw) < 0.3 then return end
	for _, b in ipairs(BACK) do Turn(ply, "ValveBiped.Bip01_" .. b[1], vector_up, yaw * b[2]) end
	-- (the head is turned already)
	Turn(ply, "ValveBiped.Bip01_Neck1", vector_up, -yaw * 0.9)
end
function hg.BodyDip(ply, ent, wpn)
	if ent ~= ply then return end
	TurnBack(ply, wpn)
	if ply.hgTooth and hg.ToothHead then hg.ToothHead(ply) end -- spitting out a tooth (cl_toothspit.lua)
	local neck = ply:GetNWBool("ZC_NeckStagger", false)
	local a = ply.fracItem
	local st = ply.fracDip
	local loot = ply.fracLootSt -- going through somebody's pockets (hud/cl_frac_loot_menu.lua)
	local trip = ply.fracStumble -- knocked back a step (melee_combat/sv_melee_combat.lua)
	if trip and CurTime() - trip.at > 0.85 then ply.fracStumble, trip = nil, nil end
	-- a knife drawn back for a charged blow (melee_combat/sh_melee_charge.lua)
	local swing = IsValid(wpn) and wpn.hgArm and hg.MeleeCharge or nil
	-- any blow with a knife (melee_combat/cl_melee_swap.lua)
	if not swing and IsValid(wpn) and wpn.hgStance and hg.MeleeSwap.Moving(wpn) then swing = hg.MeleeSwap end
	-- a weapon coming out of the pocket or off the back (cl_melee_draw.lua)
	if not swing and IsValid(wpn) and wpn.hgDraw and hg.MeleeDraw then swing = hg.MeleeDraw end
	if not swing and IsValid(wpn) and wpn.deploy and wpn.DeployLen and hg.GunDraw and hg.GunDraw.State(wpn, ply) then swing = hg.GunDraw end -- (cl_gun_draw.lua)
	-- the second one going into the left hand (sh_dual_wield.lua)
	if not swing and hg.Dual and hg.Dual.Moving and hg.Dual.Moving(ply) then swing = hg.Dual end
	-- a gun swung by the barrel (sh_gun_melee.lua)
	if not swing and hg.GunClub and hg.GunClub.Moving(ply, wpn) then swing = hg.GunClub end
	-- a weapon that moves the body itself (the mace: melee_combat/cl_mace_pose.lua)
	if IsValid(wpn) and wpn.FracBody and wpn:FracBody() then swing = OWN_BODY end
	-- any other melee weapon, swung by a clip of its own model (melee_combat/cl_melee_body.lua)
	local MB = hg.MeleeBody
	if MB and IsValid(wpn) and wpn.ismelee then
		if MB.Test and ply == LocalPlayer() then swing = MB.TEST elseif not swing and MB.Clip(wpn) then swing = MB.CLIP end
	end
	-- Both hands braced on a head have their own weight transfer and recovery.
	-- This takes priority over the hammer's ordinary melee clip.
	local hammerKnife = hg.HammerKnife
	if hammerKnife and hammerKnife.Posing(ply) then swing = hammerKnife end
	-- wiping the face with the palm (autorun/client/cl_screen_blood.lua)
	if not swing and IsValid(wpn) and wpn:GetOwner() == ply and hg.FaceWipeBody and hg.FaceWipeBody(ply) then swing = WIPE_BODY end
	if ply.hgMineSt and not swing and hg.Mines and hg.Mines.Body(ply) then swing = MINE_BODY end
	if not swing and ply.hgSmoke and hg.Smoke.Body then swing = SMOKE_BODY end
	local making = ply.hgCraft or ply.hgDress or ply.hgGive -- (sh_craft_hands.lua, sh_dress.lua, sh_medscenes.lua)
	local help = (ply.hgHelp or ply.hgHelpOut) and hg.HelpUp and hg.HelpUp.Body -- (movement/sh_help_up.lua)
	if (ply.hgSlam or ply.hgSlamOut) and hg.BodySlam then help = hg.BodySlam.Body end -- (movement/sh_bodyslam.lua)
	local sick = ply.hgPuke and hg.PukePose -- (sh_puke.lua)
	local sneeze = ply.hgSneeze and hg.Sneezing -- (sh_sneeze.lua)
	local wrist = not making and (ply.ZC_AA_Ease or 0) > 0.01 and hg.WristBody -- holding an opened wrist (cl_frac_hands.lua)
	-- a weapon out of somebody, or out of oneself (sh_pullout.lua, cl_pullout_pose.lua)
	local pull = ply.hgPullSelf and hg.PullSelf or hg.Pullout and hg.Pullout.Body and (ply.hgPull or ply:GetNWInt("hg_pull_id", 0) ~= 0) and hg.Pullout
	if not neck and not a and not st and not loot and not trip and not swing and not making and not pull and not help and not sick and not sneeze and not wrist then return end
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
	local hips, most, eyes, twist = 0, 48, 0, 0
	local shift, stepF, stepU = 0, 0, 0
	local lifts
	local hip, stepR, stepUR, heelL, heelR = 0, 0, 0, 0, 0 -- (a blow: melee_combat/cl_melee_body.lua)
	local own_x
	local roll, across, nod, look = 0, 0, 0, 0 -- (hands at work: sh_craft_hands.lua)
	local tilt, plant = 0, nil -- the hips bent along with the back, feet with a place of their own (the body slam)

	if a and not a.toss then
		local t = now - a.at
		local T = a.T
		local shock, buzz, surge
		if ply.hgShock and hg.ShockHold then shock, buzz, surge = hg.ShockHold(ply) end
		if shock then t = math.min(t, T.close) end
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
			-- the shoulder goes down after the hand, and comes back up a little past the middle
			local rs = empty and hg.CanUseRightHand(ply) and 1 or -1
			local out = H.Ease((t - T.bring) / 0.2)
			twist = twist + rs * ((7 + 0.2 * st.need) * H.Ease(t / T.reach) * (1 - out) - 6 * out * (1 - H.Ease((t - T.bring - 0.2) / (T.len - T.bring - 0.2)))) * Lerp(bare, 0.6, 1)
			-- the legs lift it, the back follows them
			local legs = H.Ease(t / (T.reach * 0.85)) * (1 - H.Ease((t - T.bring + 0.02) / (T.len - T.bring - 0.25)))
			local k = down * Lerp(bare, 0.7, 1)
			local kl = legs * Lerp(bare, 0.7, 1) * math.Clamp(1.2 - ply:GetVelocity():Length2D() / 260, 0.35, 1)
			eyes = bare * H.Ease(t / 0.15) * (1 - H.Ease((t - T.len + 0.3) / 0.3))
			k = k * math.Clamp(1.2 - ply:GetVelocity():Length2D() / 260, 0.35, 1)
			-- (something on a table still takes the weight off the heels)
			drop = drop + (KneeOf(st.need, st.low) + 1.2) * kl
			lean = lean + (st.need + 3) * k
			hips, most = st.need * HIPS * k, 60
			-- current in it: up as straight as a post, the back hollow, thrown about by the surges
			if shock then
				local r = 1 - shock
				drop, eyes, hips = drop * r, eyes * r, hips * r
				lean = lean * r - (8 + 8 * surge + 1.4 * buzz) * shock
				twist = twist * r + (4 * buzz * surge + 1.2 * buzz) * shock
			end
		end
	elseif a and a.toss then
		local t = (now - a.at) * (a.rate or 1)
		-- wound up, then into it
		local K = hg.ItemMoves.TOSS[a.toss] or hg.ItemMoves.TOSS[1]
		if t >= 0 and t < K.len then
			local l, tw = hg.ItemMoves.At(K.lean, t)
			if K.hips then
				-- standing still the front foot steps into it; on the move the legs are busy
				local still = math.Clamp(1.5 - ply:GetVelocity():Length2D() / 60, 0, 1)
				local f, d = hg.ItemMoves.At(K.hips, t)
				shift, drop = shift + f * still, drop + d * Lerp(still, 0.5, 1)
				local sf, su = hg.ItemMoves.At(K.step, t)
				if still > 0 then stepF, stepU = sf * still, su * still end
			end
			lean, twist = lean + l, (K.both or a.held or H.EMPTY[IsValid(wpn) and wpn:GetClass() or ""]) and tw or -tw
		end
	end
	if swing then
		local reach
		if swing == hammerKnife then
			local weight, pos = hammerKnife.BodyWeight(ply)
			if pos then
				local need = BendFor(ply, { pos = pos }, "L", ply:Crouching() and 1 or 0, fwd, right)
				st.hkReach = Lerp(1 - math.exp(-dt * 12), st.hkReach or need, need)
				reach = st.hkReach
			end
			most, lifts, hips = 88, weight * 0.55, (reach or 0) * 0.1 * weight
		end
		local l, tw, dr, ro, sf, hd, x = swing.Body(wpn, ply, reach)
		if l and swing ~= hg.Dual and swing ~= hammerKnife and hg.Dual and hg.Dual.LeftArm and hg.Dual.LeftArm(wpn, ply) then tw, ro = -tw, -(ro or 0) end
		if l then
			-- on the move the legs are busy
			local still = x and math.Clamp(1.6 - ply:GetVelocity():Length2D() / 70, 0, 1) or 1
			drop, lean, twist, roll, stepF, nod = drop + dr, lean + l, twist + tw, roll + (ro or 0), stepF + (sf or 0) * still, nod + (hd or 0)
			-- down on the floor with both hands (the mines): the back goes as far as it has to, the hips
			-- too, and your own eyes with them
			if IsValid(wpn) and (wpn.hgKneel or 0) > 0 then most, lifts = 64, wpn.hgKneel end
			if x then
				local w = x.w or 1
				own_x, hip = x, x[7] * w
				shift, across = shift + x[8] * w, across + x[9] * w
				stepR, heelR, heelL = x[10] * w * still, x[11] * w * still, x[12] * w * still
				if (sf or 0) >= x[10] * w then stepU = stepU + x.up * w * still else stepUR = x.up * w * still end
			end
		end
	end
	if trip then
		-- thrown back at once, caught again slowly, a little past the middle
		local t = now - trip.at
		local k = t < 0.13 and H.Ease(t / 0.13) or 1 - H.Ease((t - 0.13) / 0.55)
		local over = math.sin(math.Clamp((t - 0.5) / 0.35, 0, 1) * math.pi)
		drop, lean, twist = drop + 3.2 * k, lean - 17 * k + 5 * over, twist + 13 * trip.side * k
	end
	if pull then
		local l, dr, tw, ro, sh, hd, hl, sf, su, bk = pull.Body(ply)
		if l then
			lean, drop, twist, roll, across, nod, look = lean + l, drop + dr, twist + tw, roll + ro, across + sh, nod + hd, look + hl
			stepF, stepU, shift = stepF + sf, stepU + su, shift + (bk or 0)
		end
	end
	if sick then
		local l, dr = sick.Body(ply)
		if l then lean, drop = lean + l, drop + dr end
	end
	if sneeze then
		local l, dr, tw, ro, hd, sf = sneeze.Body(ply)
		if l then lean, drop, twist, roll, nod, stepF = lean + l, drop + dr, twist + tw, roll + ro, nod + hd, stepF + sf end
	end
	if help then
		local l, dr, tw, ro, sh, hd, own, sf, more = help(ply)
		if l then lean, drop = lean + l, drop + dr end
		-- (the proper lift, the body slam: the whole back works, and your own eyes go down with it)
		if tw then
			twist, roll, across, nod = twist + tw, roll + ro, across + sh, nod + hd
			most, lifts, stepF = 68, own, stepF + sf
			if more then shift, tilt, look, plant = shift + more.shift, more.tilt, look + more.look, more.Foot end
		end
	end
	if making then
		local l, dr, tw, ro, sh, hd, hl, sf, su = (ply.hgDress and hg.Dress or ply.hgCraft and hg.Craft or hg.Give).Body(ply)
		if l then lean, drop = lean + l, drop + (dr or 0) end
		if tw then twist, roll, across, nod, look = twist + tw, ro, sh, hd, hl end
		if sf then stepF, stepU = stepF + sf, stepU + su end
	end
	if wrist and not neck then
		local l, dr, tw, ro, sh, hd, hl = wrist(ply)
		if l then lean, drop, twist, roll, across, nod, look = lean + l, drop + dr, twist + tw, roll + ro, across + sh, nod + hd, look + hl end
	end
	if loot and IsValid(loot.ent) then
		local down = math.Clamp((ply:GetPos().z + 40 - loot.ent:WorldSpaceCenter().z) / 30, 0, 1)
		lean = lean + 30 * down * H.Ease(loot.w or 0)
	end
	if not a or a.toss then st.need, st.empty = nil, nil end
	if ply:Crouching() then drop = math.min(drop, lifts and 20 or 6) end
	drop, lean = drop * st.floor, math.min(lean, most) * st.floor
	-- (somebody who smokes moves so little that it would be seen jumping over this)
	if drop < 0.15 and math.abs(lean) < 0.4 and math.abs(twist) < 0.4 and math.abs(hip) < 0.4 and not plant and swing ~= SMOKE_BODY then
		-- (kept while anything goes on: thrown away on the first frame it never got off the ground)
		if not neck and not a and not loot and not trip and not swing and not help and not sick and not sneeze and not pull and not making and st.neck < 0.02 then ply.fracDip = nil end
		return
	end
	local own
	if OwnEyes(ply) then
		if own_x then MB.Own(lean, twist, drop, roll, own_x) end
		-- your camera sits on this body: only bend for something you pick up with
		-- bare hands, and less, or the view would dive
		if lifts then eyes = math.max(eyes, lifts) end
		if eyes <= 0 then return end
		local bare = lifts and 1 or H.Ease(st.empty)
		drop, lean, hips, tilt = drop * 0.9 * bare, lean * 0.7 * bare, hips * 0.9 * bare, tilt * 0.8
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

	-- (not down into the floor)
	if lifts then drop = math.min(drop, math.max(mp:GetTranslation().z - ply:GetPos().z - 12.5, 0)) end
	mp:SetTranslation(mp:GetTranslation() - Vector(0, 0, drop) + fwd * ((hips > 0 and hips or -lean * 0.11) + shift) + right * across)
	if hip ~= 0 or tilt ~= 0 then
		local ang, scale = mp:GetAngles(), mp:GetScale()
		ang:RotateAroundAxis(right, -tilt)
		ang:RotateAroundAxis(vector_up, hip)
		mp:SetAngles(ang)
		mp:SetScale(scale)
	end
	local kneel = IsValid(wpn) and (wpn.hgKneel or 0) > 0 and { R = ply:LookupBone("ValveBiped.Bip01_R_UpperArm"), L = ply:LookupBone("ValveBiped.Bip01_L_UpperArm") }
	if kneel then
		local r, l = kneel.R and ply:GetBoneMatrix(kneel.R), kneel.L and ply:GetBoneMatrix(kneel.L)
		kneel = r and l and { r = kneel.R, l = kneel.L, R = r:GetTranslation(), L = l:GetTranslation() }
	end
	hg.bone_apply_matrix(ply, pelvis, mp)
	Turn(ply, "ValveBiped.Bip01_Spine", right, -lean * 0.42)
	Turn(ply, "ValveBiped.Bip01_Spine1", right, -lean * 0.33)
	Turn(ply, "ValveBiped.Bip01_Spine2", right, -lean * 0.25)
	if twist ~= 0 then
		Turn(ply, "ValveBiped.Bip01_Spine", vector_up, twist * 0.33)
		Turn(ply, "ValveBiped.Bip01_Spine1", vector_up, twist * 0.33)
		Turn(ply, "ValveBiped.Bip01_Spine2", vector_up, twist * 0.33)
		Turn(ply, "ValveBiped.Bip01_Neck1", vector_up, -twist * 0.7)
	end
	-- (the face stays on them whatever the hips do)
	if hip ~= 0 then Turn(ply, "ValveBiped.Bip01_Neck1", vector_up, -hip * 0.9) end
	-- the camera is where the bent head is: in front of the collar, not over it
	if own then
		local m = ply:GetBoneMatrix(own)
		local turn = math.rad(lean * 0.8 + tilt)
		if m then
			hg.dipEye = m:GetTranslation() + fwd * (8 * math.cos(turn) + 4.5 * math.sin(turn)) + Vector(0, 0, 4.5 * math.cos(turn) - 6 * math.sin(turn))
			hg.dipHow, hg.dipViewAt = eyes, FrameNumber()
		end
	end
	if roll ~= 0 then
		Turn(ply, "ValveBiped.Bip01_Spine1", fwd, roll * 0.5)
		Turn(ply, "ValveBiped.Bip01_Spine2", fwd, roll * 0.5)
		Turn(ply, "ValveBiped.Bip01_Neck1", fwd, -roll * 0.6)
	end
	if nod ~= 0 or look ~= 0 then
		Turn(ply, "ValveBiped.Bip01_Neck1", right, -nod * 0.45)
		Turn(ply, "ValveBiped.Bip01_Head1", right, -nod * 0.55)
		Turn(ply, "ValveBiped.Bip01_Neck1", vector_up, look * 0.45)
		Turn(ply, "ValveBiped.Bip01_Head1", vector_up, look * 0.55)
	end
	-- the eyes stay on what they were on
	Turn(ply, "ValveBiped.Bip01_Neck1", right, lean * 0.25 + tilt * 0.2)
	Turn(ply, "ValveBiped.Bip01_Head1", right, lean * 0.3 + tilt * 0.2)

	-- (how far that took the shoulders: the hands reach from there)
	if kneel then
		local r, l = ply:GetBoneMatrix(kneel.r), ply:GetBoneMatrix(kneel.l)
		if r and l then ply.hgBentBy = { R = r:GetTranslation() - kneel.R, L = l:GetTranslation() - kneel.L, at = now } end
	end

	for _, side in ipairs({ "R", "L" }) do
		local foot = keep[side .. "_Foot"]
		if foot and foot[2] then
			local to = foot[2]:GetTranslation()
			local set, lies, up
			if plant then set, lies, up = plant(ply, side, foot[2]) end
			if set then
				to = set
				if side == "L" then heelL = up else heelR = up end
			end
			if side == "L" and (stepF ~= 0 or stepU ~= 0) then to = to + fwd * stepF + Vector(0, 0, stepU) end
			if side == "R" and (stepR ~= 0 or stepUR ~= 0) then to = to + fwd * stepR + Vector(0, 0, stepUR) end
			-- up on the ball of the foot, which turns with the hips
			local heel = side == "L" and heelL or heelR
			local knee, pivot = fwd + right * (side == "R" and 0.22 or -0.22), 0
			if heel > 0.5 then
				local h = math.rad(heel)
				to = to + fwd * (6 * (1 - math.cos(h))) + Vector(0, 0, 6 * math.sin(h))
				pivot = hip * 0.75 * math.min(heel / 25, 1)
			end
			if hip ~= 0 then knee:Rotate(Angle(0, math.max(math.abs(pivot), math.abs(hip) * 0.35) * (hip < 0 and -1 or 1), 0)) end
			hg.ReachLeg(ply, side, to, knee)
			local m = ply:GetBoneMatrix(foot[1])
			if m then
				local scale = m:GetScale()
				local ang = lies or foot[2]:GetAngles()
				if heel > 0.5 then
					ang:RotateAroundAxis(right, -heel)
					ang:RotateAroundAxis(vector_up, pivot)
				end
				m:SetAngles(ang)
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

-- The model a weapon has in the hands is another one than on the floor. Read from the disk
-- when it is picked up, it stops the game in the middle of the movement: fetched one at a
-- time as soon as such a weapon is on the map instead.
local wanted, loaded = {}, {}
hook.Add("OnEntityCreated", "frac_item_models", function(ent)
	if not ent:IsWeapon() then return end
	timer.Simple(0.5, function()
		if not IsValid(ent) then return end
		for _, mdl in ipairs({ ent.WorldModelFake or false, ent.WorldModelReal or false, ent.WorldModelExchange or false, ent.WorldModel or false }) do
			if isstring(mdl) and mdl ~= "" and not loaded[mdl] then
				loaded[mdl] = true
				wanted[#wanted + 1] = mdl
			end
		end
	end)
end)
timer.Create("frac_item_models", 0.4, 0, function()
	local mdl = table.remove(wanted, 1)
	if not mdl or not util.IsValidModel(mdl) then return end
	-- (precaching alone does not read it: something has to have it once)
	local m = ClientsideModel(mdl, RENDERGROUP_OTHER)
	if not IsValid(m) then return end
	m:SetNoDraw(true)
	m:SetupBones()
	m:Remove()
end)

-- down on your knees for what lies on the floor, and up again as it comes off it
hook.Add("CreateMove", "frac_item_crouch", function(cmd)
	local ply = LocalPlayer()
	local a = IsValid(ply) and ply.fracItem
	if not a or a.toss or not a.low or ply.hgShock then return end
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
