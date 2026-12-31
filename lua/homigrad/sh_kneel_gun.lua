-- The end with a long gun (the "suicide" command with a shotgun, a rifle, anything that is
-- held at the shoulder): too long to be turned on oneself standing up, so they go down on
-- their knees first (the animation of the surrender addon, hg_surrender_shared.lua), the
-- stock comes to rest on the floor in front of them, one hand near the top of the barrel,
-- the other one reaches down. The head goes back. Taking it back (the same command) gets
-- them up again. Small guns stay as they were.
--
-- hg.KneelGun(ply)        the weapon, while it is like that
-- hg.KneelGunReady(ply)   down, and everything where it belongs

hg = hg or {}
local clamp, max, min = math.Clamp, math.max, math.min
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local READY = 2.1 -- seconds from the first move until it can go off

function hg.KneelGun(ply)
	if not ply.suiciding or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() then return end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or not wep.ishgweapon or not wep.CanSuicide or not wep.IsPistolHoldType or wep:IsPistolHoldType() or wep.reload then return end
	if not ply:IsOnGround() and not ply.hgKneel then return end
	return wep
end

function hg.KneelGunReady(ply)
	local st = ply.hgKneel
	return st ~= nil and st.down and CurTime() - st.at > READY
end

hook.Add("Player Think", "hg_kneel_gun", function(ply)
	local st = ply.hgKneel
	if not st and not ply.suiciding then return end
	local S = HGSurrender
	local on = hg.KneelGun(ply) ~= nil
	local now = CurTime()
	if on and (not st or not st.down) then
		if ply:GetNWBool("Kneeling", false) then return end
		st = { at = now, down = true, yaw = ply:EyeAngles().y, pos = ply:GetPos() }
		ply.hgKneel = st
		if S then S.PlayKneel(ply, 1, S.PHASE_BEGIN) end
		st.loop = now + (S and S.Timing.KneelBegin or 1.3)
		if SERVER then ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55) end
	elseif st and st.down and on then
		if now >= st.loop and S then
			st.loop = now + S.Timing.KneelLoop
			S.PlayKneel(ply, 1, S.PHASE_LOOP)
		end
	elseif st and st.down then
		st.down, st.off = false, now
		if S then
			if ply:Alive() and not IsValid(ply.FakeRagdoll) then S.PlayKneel(ply, 1, S.PHASE_END) else S.ResetGestures(ply) end
		end
	elseif st and (now - st.off > (S and S.Timing.KneelExit or 1.3) or not ply:Alive()) then
		ply.hgKneel = nil
	end
end)

local MOVES = IN_FORWARD + IN_BACK + IN_MOVELEFT + IN_MOVERIGHT + IN_JUMP + IN_DUCK
hook.Add("SetupMove", "hg_kneel_gun", function(ply, mv, cmd)
	if not ply.hgKneel then return end
	mv:SetForwardSpeed(0)
	mv:SetSideSpeed(0)
	mv:SetUpSpeed(0)
	mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(MOVES)))
end)

if SERVER then return end

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local function BoneAt(ent, name)
	local b = ent:LookupBone(name)
	return b and ent:GetBoneMatrix(b)
end

-- how far into it
local function How(ply)
	local st = ply.hgKneel
	if not st then return 0 end
	if st.down then return Smooth((CurTime() - st.at - 0.5) / 1.1) end
	return 1 - Smooth((CurTime() - st.off) / 0.55)
end

-- the muzzle as the hand has it: wep.handPos / handAng (sh_worldmodel.lua) look down the barrel
local function Muzzle(wep)
	local rel = wep.hgMuzRel
	if rel and rel.model == wep:GetWM() then return rel[1] end
	local model = wep:GetWM()
	if not IsValid(model) then return end
	local att = wep.GetMuzzleAtt and wep:GetMuzzleAtt(model, true)
	if not att or not att.Pos then return end
	local lp = WorldToLocal(att.Pos, angle_zero, model:GetPos(), model:GetAngles())
	local p, a = LocalToWorld(wep.WorldPos, wep.WorldAng + (wep.WorldAng2 or angle_zero), vector_origin, angle_zero)
	a:RotateAroundAxis(a:Forward(), 180)
	if wep:ShouldUseFakeModel() then p, a = LocalToWorld(wep.FakePos, wep.FakeAng, p, a) end
	local mp = LocalToWorld(lp, angle_zero, p, a)
	if mp.x < 6 or mp.x > 60 then mp = Vector(26, 0, -3) end -- (a model without one)
	wep.hgMuzRel = { mp, model = model }
	return mp
end

-- under the chin, and which way the barrel looks there
local function Chin(ply)
	local m = BoneAt(ply, B .. "Head1")
	if not m then return end
	local a = m:GetAngles()
	return m:GetTranslation() + a:Right() * 5 - a:Forward() * 1.9
end

-- from PosAngChanges (sh_worldmodel.lua)
function hg.KneelGunPlace(wep, ply, pos, ang)
	local w = How(ply)
	if w <= 0 then return pos, ang end
	local mp, chin = Muzzle(wep), Chin(ply)
	if not mp or not chin then return pos, ang end
	local st = ply.hgKneel
	local f = Angle(0, st.yaw, 0):Forward()
	-- from the floor before them up to the chin. A long one stands further out
	local long = mp.x + 12
	local high = chin.z - ply:GetPos().z
	local out = clamp(long > high and math.sqrt(long * long - high * high) or 9, 9, 24)
	local d = f * -out + UP * high
	d:Normalize()
	-- the sights look away from them. (That frame is upside down: its up is the gun's belly)
	local belly = -f - d * (-f):Dot(d)
	belly:Normalize()
	local want = d:AngleEx(belly)
	local to = chin - d * 0.7
	local off = LocalToWorld(mp, angle_zero, vector_origin, want)
	st.need = max(high - long, 0)
	st.d, st.reach = d, mp.x
	return LerpVector(w, pos, to - off), LerpAngle(w, ang, want)
end

-- from hg.MoveBody (cl_move_pose.lua): over it, and the head back
function hg.KneelGunBody(ent, ply)
	if not ply.hgKneel or ent ~= ply then return end
	local T, st = hg.PoseTools, ply.hgKneel
	local w = How(ply)
	if w <= 0 or not T then return end
	local yaw = Angle(0, st.yaw, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local t = CurTime() * 1.6 + ply:EntIndex()
	local breath = math.sin(t) * 1.2
	-- a short one makes them bend down to it, a long one has them reach down on the right
	local bend = 9 + clamp((st.need or 0) * 2.2, 0, 24) + breath
	local dip = clamp(((st.reach or 26) - 22) * 1.1, 0, 14)
	local function Turn(name, lean, roll)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, lean * w, 0, vector_origin, false, f, roll * w) end
	end
	Turn("Spine", -bend * 0.35, 0)
	Turn("Spine1", -bend * 0.35, -dip * 0.5)
	Turn("Spine2", -bend * 0.3, -dip * 0.5)
	Turn("Neck1", bend * 0.4 + 15, dip * 0.6)
	-- (looking up)
	Turn("Head1", bend * 0.5 + 27 + breath, dip * 0.4)
end

-- from hg.MainTPIKFunction
function hg.KneelGunHands(ply, ent, wpn)
	local st = ply.hgKneel
	local w = How(ply)
	if not st or ent ~= ply or w <= 0 or not wpn.handPos or not st.d then return end
	local H = hg.FracHands
	local fr = H and H.Frame(ply)
	local mp = Muzzle(wpn)
	if not fr or not mp then return end
	-- (where it is now that the head has gone back, not where it was before that)
	local gunAt, gunAng = hg.KneelGunPlace(wpn, ply, wpn.handPos, wpn.handAng)
	local d = gunAng:Forward()
	local muzzle = LocalToWorld(mp, angle_zero, gunAt, gunAng)
	if hg.CanUseLeftHand(ply) then
		-- round the barrel, a hand's breadth below the top
		local at = muzzle - d * min(7.5, mp.x * 0.35)
		local n = (fr.right * 0.9 - fr.fwd * 0.35):GetNormalized()
		n = (n - d * n:Dot(d)):GetNormalized()
		local fingers = d:Cross(n)
		if fingers:Dot(fr.fwd) < 0 then fingers = -fingers end
		local ang = H.PalmAngle(fingers, n)
		local pos = H.WristFor(at - n * 1.7 - fingers * 0.9, ang)
		local pole = fr.L - fr.right * 9 - fr.up * 10 + fr.fwd * 3
		H.Pole(ply, "L", pole, w)
		ply.lerp_lh = 1
		H.Place(ply, wpn, "L", pos, H.Bend((pos - H.Elbow(ply, fr.L, pole, pos)):GetNormalized(), ang, 60, 40), w)
		H.Fingers(ply, "L", { -42, -58, -38, w = w, tuck = 0.7 })
	end
	if hg.CanUseRightHand(ply) then
		-- down to the trigger: from the side, the fingers pointing at the floor
		local at = gunAt + d * 2.4
		local n = -fr.right
		n = (n - d * n:Dot(d)):GetNormalized()
		local ang = H.PalmAngle(-d * 0.95 + fr.fwd * 0.4, n)
		local pos = H.WristFor(at - n * 1.6, ang)
		pos = H.Reach(fr, "R", pos, 25)
		local pole = fr.R + fr.right * 9 - fr.up * 8 - fr.fwd * 3
		H.Pole(ply, "R", pole, w)
		ply.lerp_rh = 1
		H.Place(ply, wpn, "R", pos, H.Bend((pos - H.Elbow(ply, fr.R, pole, pos)):GetNormalized(), ang, 60, 40), w)
		H.Fingers(ply, "R", { -20, -34, -16, w = w, tuck = 0.3 })
	end
end

-- The knees are on the floor: the body stays the way it went down and only the head and the back look
-- about. (The engine turned the whole body after the eyes in one go, and the legs snapped round.)
-- Somebody who has surrendered can turn: slowly, once they look far enough to one side
hook.Add("UpdateAnimation", "hg_kneel_gun", function(ply)
	local gun, up = ply.hgKneel, ply:GetNWBool("Kneeling", false)
	if not gun and not up then ply.hgKneelYaw = nil return end
	if IsValid(ply.FakeRagdoll) or ply:InVehicle() then return end
	local eye = ply:EyeAngles().y
	if gun then ply.hgKneelYaw = gun.yaw
	else
		local yaw = ply.hgKneelYaw or eye
		local off = math.AngleDifference(eye, yaw)
		local k = ply.hgKneelTurns
		if math.abs(off) > 50 then k = true elseif math.abs(off) < 6 then k = false end
		ply.hgKneelTurns = k
		if k or math.abs(off) > 70 then yaw = math.ApproachAngle(yaw, eye, FrameTime() * clamp(math.abs(off) * 2.2, 25, 170)) end
		ply.hgKneelYaw = yaw
	end
	ply:SetRenderAngles(Angle(0, ply.hgKneelYaw, 0))
end)

-- no turning round on the knees with a gun
hook.Add("CreateMove", "hg_kneel_gun", function(cmd)
	local ply = LocalPlayer()
	local st = IsValid(ply) and ply.hgKneel
	if not st or not st.down then return end
	local a = cmd:GetViewAngles()
	local off = math.AngleDifference(a.y, st.yaw)
	local y = clamp(off, -28, 28)
	if y ~= off then a.y = st.yaw + y cmd:SetViewAngles(a) end
	cmd:ClearMovement()
end)

-- and the eyes go up with the head
hook.Add("PostHGCalcView", "hg_kneel_gun", function(ply, view)
	if not view or not view.angles or not ply.hgKneel or not (hg.ThroughOwnEyes and hg.ThroughOwnEyes()) then return end
	local w = How(ply)
	view.angles = Angle(clamp(view.angles.p - 20 * w, -80, 89), view.angles.y, view.angles.r)
end)