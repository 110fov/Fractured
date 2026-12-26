-- Shaking with cold: a shudder now and then, a couple of seconds long, with long pauses. The arms
-- are pulled in and the shoulders come up, it runs up the back into the shoulders, the hands and
-- the jaw, and lets go again. Only somebody who is freezing: losing blood alone takes the body
-- temperature down to 35, and that used to make everybody with a wound shake without an end.
-- The colder, the longer and the more often; past the point where a body gives up on warming
-- itself it gets weaker again.
-- The server only says how much (one number, sent when it changes). It is put on the body
-- in hg.ShiverBody / hg.ShiverArms (called from cl_move_pose.lua).
-- Test: hg_shiver_test 0..1 (only you see it), hg_shiver_test -1 to stop.

local KEY = "hg_Shiver"

if SERVER then
	-- body temperature -> how much
	local function Level(ply)
		local org = ply.organism
		if not org or not ply:Alive() or org.otrub or org.alive == false then return 0 end
		local temp = org.temperature or 36.7
		if temp >= 34.6 then return 0 end
		local cold = math.Clamp((34.6 - temp) / 4.6, 0.1, 1)
		if temp < 29.5 then cold = cold * math.Clamp((temp - 25.5) / 4, 0.25, 1) end
		return ply:IsOnFire() and 0 or math.Round(cold * 15) / 15
	end

	timer.Create("hg_shiver", 1, 0, function()
		for _, ply in ipairs(player.GetAll()) do
			local want = Level(ply)
			if ply:GetNWFloat(KEY, 0) ~= want then ply:SetNWFloat(KEY, want) end
		end
	end)
	return
end

hg = hg or {}
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local sin, clamp = math.sin, math.Clamp
local cvOn = CreateClientConVar("hg_shiver", "1", true, false, "Bodies shake with cold", 0, 1)
local test = -1
concommand.Add("hg_shiver_test", function(_, _, args) test = tonumber(args[1] or "") or -1 end)

-- about seven shakes a second, each a little stronger or weaker than the one before
local function Shake(t, seed) return (sin(t * 43 + seed) * 0.7 + sin(t * 58.7 + seed * 2.7) * 0.3) * (0.7 + 0.3 * sin(t * 7.3 + seed * 1.9)) end
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- how much right now. st.k: the shaking, st.w: how far they are hunched up over it
local function State(ent, ply)
	local st = ply.hgShiver
	local want = cvOn:GetBool() and ply:Alive() and ply:GetNWFloat(KEY, 0) or 0
	if test >= 0 and ply == LocalPlayer() then want = math.min(test, 1) end
	if want <= 0 and not st then return end
	if ent ~= ply or IsValid(ply:GetNWEntity("FakeRagdoll")) then return end
	if not st then
		st = { w = 0, k = 0, cold = 0, at = CurTime(), seed = ply:EntIndex() * 1.7, near = 0, t0 = -10, len = 1, next = CurTime() + math.Rand(1, 5) }
		ply.hgShiver = st
	end
	local now = CurTime()
	if st.frame ~= FrameNumber() then
		st.frame = FrameNumber()
		local dt = clamp(now - st.at, 0, 0.1)
		st.at = now
		st.cold = math.Approach(st.cold, want, dt * 0.4)
		if now >= st.next and want > 0 then
			st.t0, st.len = now, math.Rand(1.3, 2.2) + 1.4 * want
			st.next = now + st.len + Lerp(want, 26, 7) * math.Rand(0.7, 1.5)
		end
		-- the shoulders first, then it breaks loose, then it runs out
		local t = now - st.t0
		local tense = E(t / 0.5) * (1 - E((t - st.len) / 1.1))
		local burst = E((t - 0.25) / 0.3) * (1 - E((t - st.len * 0.55) / (st.len * 0.6)))
		local much = st.cold > 0 and 0.45 + 0.55 * st.cold or 0
		st.k = much * burst
		st.w = math.max(much * tense * 0.9, clamp((st.cold - 0.45) / 0.5, 0, 1) * 0.55)
		-- running keeps you busy: the arms are needed
		local busy = ply:GetVelocity():Length2D() > 160 or not ply:IsOnGround() or ply:InVehicle() or ply.hgVaultPose
		st.near = Lerp(1 - math.exp(-dt * 4), st.near, busy and 0 or 1)
	end
	if st.cold <= 0.005 and want <= 0 then ply.hgShiver = nil return end
	return st, now
end

local function Turn(ent, name, axis, deg)
	local id = ent:LookupBone(B .. name)
	local m = id and ent:GetBoneMatrix(id)
	if not m then return end
	local ang, scale = m:GetAngles(), m:GetScale()
	ang:RotateAroundAxis(axis, deg)
	m:SetAngles(ang)
	m:SetScale(scale)
	hg.bone_apply_matrix(ent, id, m)
end

-- teeth: on top of whatever the face is doing
local function Jaw(ply, st, now)
	if st.model ~= ply:GetModel() then
		st.model = ply:GetModel()
		st.jaw = ply:GetFlexIDByName("jaw_drop")
		if st.jaw and st.jaw < 0 then st.jaw = nil end
		st.mine = nil
	end
	if not st.jaw then return end
	local cur = ply:GetFlexWeight(st.jaw)
	if not st.mine or math.abs(cur - st.mine) > 0.002 then st.base = cur end
	local add = math.max(sin(now * 63 + st.seed), 0) * 0.16 * st.k
	ply:SetFlexWeight(st.jaw, clamp((st.base or 0) + add, 0, 1))
	st.mine = ply:GetFlexWeight(st.jaw)
end

local function Far(ply) return EyePos():DistToSqr(ply:GetPos()) > 2250000 end

function hg.ShiverBody(ent, ply)
	local st, now = State(ent, ply)
	if not st or Far(ply) or not hg.bone_apply_matrix then return end
	Jaw(ply, st, now)
	-- your camera sits on this body
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	if st.k < 0.004 and st.w < 0.004 then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local k, s, w = st.k, st.seed, st.w * st.near
	-- hunched up over the arms, the head pulled in; it climbs the back: every part a little later
	Turn(ent, "Spine", r, -4 * w)
	Turn(ent, "Spine1", r, -5 * w + 0.4 * k * Shake(now, s))
	Turn(ent, "Spine2", r, -5 * w + 0.5 * k * Shake(now - 0.03, s))
	Turn(ent, "Spine2", UP, 0.9 * k * Shake(now - 0.03, s + 1))
	Turn(ent, "Neck1", r, 5 * w)
	Turn(ent, "Head1", r, 5 * w + 0.6 * k * Shake(now - 0.07, s + 1))
	Turn(ent, "Head1", UP, 1.0 * k * Shake(now - 0.07, s + 1))
	-- the shoulders come up
	Turn(ent, "R_Clavicle", f, -(9 * w + 1.1 * k * Shake(now - 0.05, s + 1)))
	Turn(ent, "L_Clavicle", f, 9 * w + 1.1 * k * Shake(now - 0.05, s + 1.6))
end

local function Arm(ent, ply, side, st, now, own, held)
	local T = hg.PoseTools
	local s = side == "R" and 1 or -1
	local seed = st.seed + (side == "R" and 11 or 17)
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	if not held then
		-- drawn in: the forearms across the belly, the elbows at the ribs
		local shoulder, hand = T.PosOf(ent, B .. side .. "_UpperArm"), T.PosOf(ent, B .. side .. "_Hand")
		if not shoulder or not hand then return end
		local w = clamp(st.w * 1.7, 0, 1) * 0.85 * st.near
		w = w * w * (3 - 2 * w)
		if w > 0.01 then
			local want
			if own then
				-- low in view
				want = shoulder + f * 14 - r * (s * 2.5) - UP * (7.5 - 2 * s)
			else
				want = shoulder + f * 9.5 - r * (s * 5) - UP * (11.5 - 1.6 * s)
			end
			want = want + UP * (sin(now * 1.7 + st.seed) * 0.35)
			hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", LerpVector(w, hand, want), r * (s * 0.35) - UP - f * 0.55, 0.97)
		end
	end
	local amp = st.k * (held and 0.35 or own and 0.8 or 1.1)
	if amp < 0.004 then return end
	Turn(ent, side .. "_Forearm", UP, amp * Shake(now, seed))
	Turn(ent, side .. "_Forearm", r, amp * 0.8 * Shake(now, seed + 2))
	if not held then Turn(ent, side .. "_Hand", r, amp * 1.6 * Shake(now, seed + 4)) end
end

function hg.ShiverArms(ent, ply, wep)
	local st, now = State(ent, ply)
	if not st or Far(ply) or not hg.PoseTools or not hg.ReachLimb then return end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local fists = IsValid(wep) and wep.GetFists
	local bare = not IsValid(wep) or fists or wep:GetClass() == "weapon_hg_coolhands"
	-- hands that are busy only shake
	local busy = not bare or fists and wep:GetFists() or ply.hgVaultPose or ply.fracLootSt or ply.fracItem
		or bare and IsValid(wep) and (wep.lhandik or wep.rhandik)
	if hg.CanUseRightHand(ply) then Arm(ent, ply, "R", st, now, own, busy) end
	if hg.CanUseLeftHand(ply) then Arm(ent, ply, "L", st, now, own, busy) end
end

-- what you see trembles a very little too, so a weapon in the hands is seen to shake
hook.Add("PostHGCalcView", "hg_shiver", function(ply, view)
	local st = ply.hgShiver
	if not st or not st.k or not view.angles or CurTime() - st.at > 0.3 then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	if st.k < 0.004 then return end
	local now = CurTime()
	view.angles.p = view.angles.p + 0.05 * st.k * Shake(now, st.seed + 20)
	view.angles.r = view.angles.r + 0.1 * st.k * Shake(now, st.seed + 23)
end)
