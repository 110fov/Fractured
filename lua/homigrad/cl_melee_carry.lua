-- How the things out of the melee pack are carried: chairs, monitors, buckets and tanks are
-- hugged against the body and come down with every step, the sickle, the rolling pin and
-- the rest hang by the leg and swing with the walk. Comes up by itself for a blow, a block
-- or a throw. Sizes come from SWEP.weight; a weapon joins in with SWEP.FracCarry = true.
hg = hg or {}
local UP = Vector(0, 0, 1)
local sin, cos, abs, clamp = math.sin, math.cos, math.abs, math.Clamp

local function Carried(wep) return IsValid(wep) and (wep.IsPropWeapon or wep.FracCarry) end

local function State(ply, wep)
	local st = wep.hgCarrySt
	local now = CurTime()
	if not st then st = { at = now, k = 0, walk = 0, step = 0, busy = now, two = wep.TwoHanded and 1 or 0 } wep.hgCarrySt = st end
	local dt = now - st.at
	if dt <= 0 then return st end
	st.at = now
	dt = math.min(dt, 0.1)
	local v = ply:GetVelocity()
	local speed = math.sqrt(v.x * v.x + v.y * v.y)
	local ground = ply:OnGround()
	local last = wep.GetLastAttack and wep:GetLastAttack() or 0
	if last + 0.9 > now or wep.GetBlocking and wep:GetBlocking() or wep.GetInAttack and wep:GetInAttack() or wep.propAt or wep.propThrow
		or ply.suiciding or wep.cutthroat or IsValid(ply.FakeRagdoll) then st.busy = now end
	-- too far away for the hands to be put on it (hg_tpik_distance): leave it where the plain animation has it
	if hg.ShouldTPIK and not hg.ShouldTPIK(ply) then st.busy, st.k = now, 0 end
	-- ready again the moment it is needed, back down without a hurry
	local calm = now - st.busy
	local want = calm < 0.05 and 0 or clamp((calm - 0.5) / 0.6, 0, 1)
	st.k = math.Approach(st.k, want, dt * (want < st.k and 9 or 1.7))
	st.walk = Lerp(1 - math.exp(-dt * 6), st.walk, ground and clamp(speed / 170, 0, 1.6) or 0)
	st.step = (st.step + speed * dt * (speed > 220 and 0.043 or 0.062) * (ground and 1 or 0)) % (math.pi * 2)
	-- a landing pushes the load down and it comes back up
	if ground and not st.ground then st.fall = clamp((st.vz or 0) / -300, 0, 1.4) end
	st.ground, st.vz = ground, v.z
	st.dv = (st.dv or 0) + ((-(st.d or 0) * 120) - (st.dv or 0) * 13) * dt
	if st.fall then st.dv = st.dv - st.fall * 26 st.fall = nil end
	st.d = clamp((st.d or 0) + st.dv * dt, -4, 4)
	return st
end

-- weapon_melee.lua, ModelAnim: where the thing is held
function hg.MeleeCarry(wep, ply, addPos, addAng)
	if not Carried(wep) then return end
	local st = State(ply, wep)
	local e = math.ease.InOutSine(st.k)
	if e < 0.004 then return end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local size = own and 0.4 or 1
	local heavy = clamp((wep.weight or 1) / 5, 0.12, 1)
	local w, p = st.walk, st.step
	local run = clamp(w - 1, 0, 0.6) / 0.6
	-- looking up or down must not carry it along
	local pitch = math.NormalizeAngle(ply:EyeAngles().p)
	if wep.TwoHanded or wep.IsPropWeapon and (wep.weight or 1) >= 2 then
		-- against the body, down with each foot, and tilting to the foot that carries
		local drop = abs(sin(p))
		addPos.x = addPos.x + e * size * (-3.5 + 0.7 * w * cos(p * 2))
		addPos.y = addPos.y + e * size * (1.1 + 0.5 * heavy) * w * sin(p)
		addPos.z = addPos.z + e * size * (-5 - 2 * heavy - (0.8 + 1.7 * heavy) * w * (1 - drop) + (st.d or 0) + 2 * run)
		addAng.p = addAng.p + e * size * (6 + 3 * w * cos(p * 2 + 0.5))
		addAng.y = addAng.y + e * size * 4 * w * sin(p + 0.3)
		addAng.r = addAng.r + e * size * (4 + 3 * heavy) * w * sin(p - 0.4)
	else
		-- by the leg: the arm swings against the left foot, the head of it trails behind
		local swing = sin(p) * w
		local trail = sin(p - 0.7) * w
		addPos.x = addPos.x + e * size * (-5 + 3.4 * swing + 2 * run)
		addPos.y = addPos.y + e * size * (-1.5 + 0.7 * swing)
		addPos.z = addPos.z + e * size * (-11 + 1.5 * abs(swing) + 5 * run + (st.d or 0) * 0.6)
		addAng.p = addAng.p + e * size * (34 - 20 * run - 13 * trail)
		addAng.y = addAng.y + e * size * 4 * trail
		addAng.r = addAng.r + e * size * 5 * swing
	end
	if not own then addAng.p = addAng.p - e * 0.75 * clamp(pitch, -60, 60) end
end

local function Turn(ent, name, axis, deg)
	if abs(deg) < 0.05 then return end
	local id = ent:LookupBone("ValveBiped.Bip01_" .. name)
	local m = id and ent:GetBoneMatrix(id)
	if not m then return end
	local a, scale = m:GetAngles(), m:GetScale()
	a:RotateAroundAxis(axis, deg)
	m:SetAngles(a)
	m:SetScale(scale)
	hg.bone_apply_matrix(ent, id, m)
end

-- cl_move_pose.lua: the back, the shoulders and the head take the weight
function hg.CarryBody(ent, ply, wep)
	if ent ~= ply or not Carried(wep) or not hg.bone_apply_matrix then return end
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	local st = wep.hgCarrySt
	if not st or st.k < 0.004 or EyePos():DistToSqr(ply:GetPos()) > 2250000 then return end
	local e = math.ease.InOutSine(st.k)
	local heavy = clamp((wep.weight or 1) / 5, 0.12, 1)
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local w, p = st.walk, st.step
	local both = wep.TwoHanded or wep.IsPropWeapon and (wep.weight or 1) >= 2
	if both then
		-- leaning back against the load, rocking over the foot that has it
		local dip = (1 - abs(sin(p))) * w
		Turn(ent, "Spine", r, e * (5 * heavy - 3 * heavy * dip))
		Turn(ent, "Spine1", f, e * (1.5 + 3 * heavy) * w * sin(p))
		Turn(ent, "Spine2", UP, e * 2.5 * w * sin(p + 0.3))
		Turn(ent, "Neck1", r, e * (-3 * heavy + 2 * dip))
		Turn(ent, "Head1", f, -e * (1 + 2 * heavy) * w * sin(p))
		Turn(ent, "R_Clavicle", f, e * 4 * heavy)
		Turn(ent, "L_Clavicle", f, -e * 4 * heavy)
	else
		-- the side that has it hangs a little and turns with the swing
		Turn(ent, "Spine1", f, e * 2)
		Turn(ent, "Spine2", UP, e * 5 * w * sin(p))
		Turn(ent, "Head1", UP, -e * 4 * w * sin(p))
		Turn(ent, "R_Clavicle", f, e * 4)
	end
end