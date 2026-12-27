-- Player hurt animations (port of "PlayerHurtAnimation" by XN, made for ZCity).
--
-- Plays a real flinch sequence (flinch_head_01, flinch_shoulder_l ...) on a
-- standing player that gets hurt, picked by WHERE they were hit.
--
-- What is different from the original addon, and why:
--   * Triggered from ZCity's HomigradDamage hook, not (Post)EntityTakeDamage.
--     ZCity routes damage through the organism and often lets the engine see
--     0 damage, so the original almost never fired; HomigradDamage also
--     carries ZCity's own hitgroup (its bone trace), which LastHitGroup()
--     does not have for melee, kicks, fiberwire...
--   * Skipped while the player is a fake ragdoll, unconscious, dead or doing
--     the suicide animation, and for drug injections (they report "damage"
--     to the right arm through the same hook).
--   * Legs and the neck get their own flinches.
--   * Small hits flinch softly, big hits fully (gesture weight), and a big
--     hit can interrupt the cooldown.
--   * Replaces ZCity's old ScalePlayerDamage flinch (sv_util.lua), which
--     fired on every bullet with no cooldown.
--   * Fixed the original's bugs (server gesture used a nil player, the max
--     interval read the min convar).
--   * The damage is the one the hit came in with (hg.RawHitDamage). What is
--     left in dmgInfo by then is close to zero, so hits used to count as
--     tiny: half strength, and never enough to cut the cooldown short.
--   * On top of the sequence the back, shoulders and head are knocked the way
--     the hit went (hg.HurtBody, hg.HurtArms: springs that swing out): the
--     sequences alone are small, and a weapon in the hands hides most of them.
-- The original convars are kept, so its settings still work.

local NET = "HG_HurtFlinch"

local HEAD = { "flinch_head_01", "flinch_head_02", "flinch_phys_01", "flinch_phys_02", "flinch_02" }
local SEQ_BY_GROUP = {
	[HITGROUP_HEAD]     = HEAD,
	[HITGROUP_CHEST]    = { "flinch_phys_01", "flinch_phys_02", "flinch_02" },
	[HITGROUP_STOMACH]  = { "flinch_stomach_01", "flinch_stomach_02" },
	[HITGROUP_LEFTARM]  = { "flinch_shoulder_l" },
	[HITGROUP_RIGHTARM] = { "flinch_shoulder_r" },
	[HITGROUP_LEFTLEG]  = { "flinch_01", "flinch_02" },
	[HITGROUP_RIGHTLEG] = { "flinch_01", "flinch_02" },
}
if HITGROUP_NECK then SEQ_BY_GROUP[HITGROUP_NECK] = HEAD end
local OTHER = { "flinch_01", "flinch_back_01", "flinch_stomach_02" }

local function FindFlinch(ent, group)
	if not (IsValid(ent) and ent.LookupSequence) then return -1 end
	local list = SEQ_BY_GROUP[group] or OTHER
	-- try the list in a random order, then the generic ones
	local start = math.random(#list)
	for i = 0, #list - 1 do
		local id = ent:LookupSequence(list[(start + i - 1) % #list + 1])
		if id and id >= 0 then return id end
	end
	for _, name in ipairs(OTHER) do
		local id = ent:LookupSequence(name)
		if id and id >= 0 then return id end
	end
	-- custom models without the named sequences: use the flinch activity
	local id = ent.SelectWeightedSequence and ent:SelectWeightedSequence(ACT_FLINCH_PHYSICS)
	return (id and id >= 0) and id or -1
end

local function PlayFlinch(ply, seq, weight)
	if not IsValid(ply) or seq < 0 then return end
	if CLIENT and not ply:Alive() then return end
	ply:AddVCDSequenceToGestureSlot(GESTURE_SLOT_FLINCH, seq, 0, true)
	if ply.AnimSetGestureWeight then ply:AnimSetGestureWeight(GESTURE_SLOT_FLINCH, weight or 1) end
end

local KIND_OTHER, KIND_BULLET, KIND_SLASH, KIND_BLUNT = 0, 1, 2, 3

if CLIENT then
	local JOLT_LEN = 1.3
	-- a bullet snaps through, a blade is drawn away from, something heavy pushes slowly
	local RATE = { [KIND_BULLET] = 1.12, [KIND_SLASH] = 0.95, [KIND_BLUNT] = 0.84 }

	net.Receive(NET, function()
		local ply = net.ReadEntity()
		local seq = net.ReadUInt(12)
		local power = net.ReadUInt(8) / 255
		local group = net.ReadUInt(5)
		local kind = net.ReadUInt(2)
		local dir = net.ReadNormal()
		local play = net.ReadBool()
		if not IsValid(ply) or not ply:IsPlayer() then return end

		-- your own screen. Melee has its own message (sv_meleefeedback.lua)
		if ply == LocalPlayer() and hg and kind ~= KIND_BLUNT and kind ~= KIND_SLASH then
			if hg.ZC_HitFrom then hg.ZC_HitFrom(dir, 0.3 + power * 0.9) end
			if hg.ZC_HitSnap and kind == KIND_BULLET then hg.ZC_HitSnap(0.35 + power * 0.65) end
		end

		if IsValid(ply.FakeRagdoll) then return end
		if play then PlayFlinch(ply, seq, 0.55 + 0.45 * power) end

		local list = ply.hgJolts or {}
		ply.hgJolts = list
		list[#list + 1] = { at = CurTime(), dir = dir, k = 0.35 + 0.85 * power, group = group,
			side = math.random(2) == 1 and 1 or -1, kind = kind, rate = RATE[kind] or 1 }
		if #list > 4 then table.remove(list, 1) end
	end)

	local B = "ValveBiped.Bip01_"
	local UP = Vector(0, 0, 1)
	local NONE = Vector()

	-- A thing on a spring that has been knocked: out quickly, back past the middle and
	-- still again. hz: how fast it swings, damp: how soon that is over. The highest point is 1
	local function Ring(t, hz, damp)
		if t <= 0 then return 0 end
		local w = hz * 6.2832
		local wd = w * math.sqrt(1 - damp * damp)
		local peak = math.atan2(wd, damp * w) / wd
		local top = math.exp(-damp * w * peak) * math.sin(wd * peak)
		-- (and really still at the end)
		return math.exp(-damp * w * t) * math.sin(wd * t) / top * math.Clamp((JOLT_LEN - t) / 0.3, 0, 1)
	end

	-- there and back once, without swinging: knees that give
	local function Give(t, inn, out)
		if t <= 0 then return 0 end
		if t < inn then return math.ease.InOutSine(t / inn) end
		return 1 - math.ease.InOutSine(math.min((t - inn) / out, 1))
	end

	local LIMB = { [HITGROUP_LEFTARM] = "L", [HITGROUP_RIGHTARM] = "R", [HITGROUP_LEFTLEG] = "L", [HITGROUP_RIGHTLEG] = "R" }

	-- the hits that are still ringing: calls fn(j, t, flat, bend) for each
	local function Each(ent, ply, fn, ...)
		local list = ply.hgJolts
		if not list then return end
		if ent ~= ply or not hg.bone_apply_matrix or not hg.PoseTools then ply.hgJolts = nil return end
		for i = #list, 1, -1 do
			local j = list[i]
			local t = (CurTime() - j.at) * (j.rate or 1)
			if t > JOLT_LEN or t < -1 then
				table.remove(list, i)
			elseif t > 0 then
				if not j.flat then
					local flat = Vector(j.dir.x, j.dir.y, 0)
					if flat:LengthSqr() < 0.01 then flat = -Angle(0, ply:EyeAngles().y, 0):Forward() end
					flat:Normalize()
					j.flat, j.bend = flat, UP:Cross(flat) -- turning around "bend" leans the way it was hit
					-- struck from the side the face is turned with it
					local across = flat:Dot(Angle(0, ply:EyeAngles().y, 0):Right())
					j.twist = math.abs(across) > 0.3 and -across or j.side * 0.3
				end
				fn(j, t, ent, ply, ...)
			end
		end
		if #list == 0 then ply.hgJolts = nil end
	end

	-- what one hit adds, gathered up so that several at once stay one movement
	local sum = {}
	local function Lean(part, axis, deg)
		if math.abs(deg) < 0.03 then return end
		sum[part] = (sum[part] or NONE) + axis * deg
	end

	-- a hit that shifts the weight is caught with a short step of the foot on that side
	-- (s 1 left, -1 right), which comes back when the body does
	local function Step(j, t, s, way)
		if j.k < 0.55 then return end
		local out = Give(t - 0.07, 0.16, 0.24)
		if t > 0.23 then out = t < 0.62 and 1 or 1 - math.ease.InOutSine(math.min((t - 0.62) / 0.26, 1)) end
		local up = t < 0.23 and math.sin(math.Clamp((t - 0.07) / 0.16, 0, 1) * math.pi) or math.sin(math.Clamp((t - 0.62) / 0.26, 0, 1) * math.pi) * 0.7
		if t <= 0.07 then return end
		local key = s > 0 and "stepL" or "stepR"
		sum[key] = (sum[key] or NONE) + way * (8 * out * j.k) + UP * (2.6 * up * j.k)
	end

	local function Gather(j, t, ent, ply)
		local g, k = j.group, j.k
		local flat, bend = j.flat, j.bend
		local fwd = Angle(0, ply:EyeAngles().y, 0):Forward()
		local right = Angle(0, ply:EyeAngles().y, 0):Right()
		local from = flat:Dot(fwd) -- 1: struck from behind

		if (g == HITGROUP_HEAD or HITGROUP_NECK and g == HITGROUP_NECK) and from > 0.5 then
			-- the back of the head: the chin is driven onto the chest and the shoulders come up
			-- round it, a step to catch it, then the face comes round to see who that was
			local a, late = Ring(t, 1.9, 0.42) * k, Give(t - 0.04, 0.14, 0.7) * k
			local see = Give(t - 0.42, 0.24, 0.55) * k
			Lean("Head1", right, -24 * a)
			Lean("Neck1", right, -15 * a)
			Lean("Spine2", right, -15 * late)
			Lean("Spine1", right, -10 * late)
			Lean("Spine2", fwd, 6 * j.side * late)
			Lean("Neck1", UP, 26 * j.side * see)
			Lean("Head1", UP, 24 * j.side * see)
			Lean("Spine2", UP, 13 * j.side * see)
			sum.move = (sum.move or NONE) + fwd * (4.2 * late)
			sum.drop = (sum.drop or 0) + 2.4 * late * k
			Step(j, t, j.side, fwd * 1.25)
			sum.nape = math.max(sum.nape or 0, math.min(k * 1.2, 1) * Give(t - 0.16, 0.22, 0.75)) sum.napeSide = -j.side
			return
		elseif (g == HITGROUP_HEAD or HITGROUP_NECK and g == HITGROUP_NECK) and j.dir.z > 0.4 and from < 0 then
			-- from below: the chin goes up, the back bends the wrong way, up onto the toes
			local a, late = Ring(t, 1.9, 0.36) * k, Ring(t - 0.05, 1.5, 0.45) * k
			Lean("Head1", right, 30 * a)
			Lean("Neck1", right, 16 * a)
			Lean("Spine2", right, 14 * late)
			Lean("Spine1", right, 9 * late)
			Lean("Head1", UP, 8 * j.twist * a)
			sum.drop = (sum.drop or 0) - 2.2 * Give(t, 0.1, 0.2) * k + 3.4 * Give(t - 0.24, 0.16, 0.6) * k * k
			sum.move = (sum.move or NONE) + flat * (3.4 * late)
			Step(j, t, j.side, flat)
			return
		elseif g == HITGROUP_STOMACH and from > 0.5 then
			-- the kidneys: arched away from it and over to that side, that knee gives, the hand goes there
			local s = j.side
			local a, hold = Ring(t, 2, 0.45) * k, Give(t - 0.03, 0.14, 0.95) * k
			Lean("Spine1", right, 12 * hold)
			Lean("Spine2", right, 8 * a)
			Lean("Spine1", fwd, -9 * s * hold)
			Lean("Spine2", fwd, -7 * s * hold)
			Lean("Spine2", UP, 10 * s * hold)
			Lean("Head1", right, 14 * a - 6 * hold)
			sum.move = (sum.move or NONE) + fwd * (3.6 * a)
			sum.drop = (sum.drop or 0) + 3.2 * hold * k
			Step(j, t, -s, fwd)
			sum.kidney = math.max(sum.kidney or 0, math.min(k * 1.2, 1) * Give(t - 0.12, 0.2, 0.85)) sum.kidneySide = s
			return
		elseif from > 0.5 and g ~= HITGROUP_LEFTARM and g ~= HITGROUP_RIGHTARM and g ~= HITGROUP_LEFTLEG and g ~= HITGROUP_RIGHTLEG then
			-- between the shoulders: the chest is pushed out, the head stays behind and is thrown
			-- forward after it, the arms fly back
			local a, late = Ring(t, 2, 0.42) * k, Ring(t - 0.09, 1.8, 0.4) * k
			Lean("Spine1", right, 9 * a)
			Lean("Spine2", right, 15 * a)
			Lean("Neck1", right, 13 * a - 9 * late)
			Lean("Head1", right, 12 * a - 12 * late)
			Lean("Spine2", UP, 9 * j.side * a)
			sum.move = (sum.move or NONE) + fwd * (4.6 * Give(t, 0.13, 0.7) * k)
			sum.drop = (sum.drop or 0) + 2 * Give(t - 0.08, 0.15, 0.55) * k * k
			Step(j, t, j.side, fwd * 1.2)
			sum.wings = math.max(sum.wings or 0, Give(t, 0.1, 0.45) * math.min(k * 1.2, 1))
			return
		end

		if g == HITGROUP_HEAD or HITGROUP_NECK and g == HITGROUP_NECK then
			-- it snaps away, swings back and wobbles out. The shoulders and then the hips
			-- are pulled along after it
			local a = Ring(t, 2.5, 0.27) * k
			local neck = Ring(t - 0.025, 2.3, 0.32) * k
			local late, hips = Ring(t - 0.06, 1.7, 0.42) * k, Ring(t - 0.11, 1.4, 0.5) * k
			Lean("Head1", bend, 15 * a)
			Lean("Head1", UP, 17 * j.twist * a)
			Lean("Head1", right, 12 * math.Clamp(j.dir.z, -0.6, 0.8) * a) -- from below: chin up
			Lean("Neck1", bend, 12 * neck)
			Lean("Neck1", UP, 7 * j.twist * neck)
			Lean("Spine2", bend, 7 * late)
			Lean("Spine2", UP, 6 * j.twist * late)
			Lean("Spine1", bend, 4 * hips)
			sum.move = (sum.move or NONE) + flat * (2.2 * hips)
			sum.drop = (sum.drop or 0) + 2.6 * Give(t - 0.08, 0.16, 0.6) * k * k
		elseif g == HITGROUP_LEFTARM or g == HITGROUP_RIGHTARM then
			-- that shoulder is thrown the way it was hit, the rest turns with it
			local s = g == HITGROUP_LEFTARM and 1 or -1
			local turn = -flat:Dot(fwd) * s
			if math.abs(turn) < 0.35 then turn = 0.35 * (turn < 0 and -1 or 1) end
			local a, late = Ring(t, 2, 0.4) * k, Ring(t - 0.07, 1.8, 0.45) * k
			-- and the whole body goes to the side it was hit on: the hips first, over that leg
			local go = Give(t, 0.15, 0.75) * k
			Lean("Spine2", UP, 21 * turn * a)
			Lean("Spine1", UP, 12 * turn * late)
			Lean("Pelvis", UP, 7 * turn * late)
			Lean("Spine2", bend, 5 * a)
			Lean("Spine1", fwd, -7 * s * go) -- that shoulder drops
			Lean("Spine2", fwd, -5 * s * go)
			Lean("Head1", fwd, 8 * s * Give(t - 0.05, 0.18, 0.7) * k) -- the head stays up
			Lean("Head1", UP, -12 * turn * late + 10 * s * Give(t - 0.16, 0.2, 0.7) * k) -- then looks at the arm
			sum.move = (sum.move or NONE) - right * (3.4 * s * go) + flat * (1.6 * late)
			sum.drop = (sum.drop or 0) + 1.5 * go * k
			Step(j, t, s, flat * 0.8 - right * (0.6 * s))
		elseif g == HITGROUP_STOMACH then
			-- folds over it, whichever way it came; the hips go with the blow
			local fold = Give(t, 0.13, 0.85) * k
			local a = Ring(t, 1.8, 0.5) * k
			Lean("Spine", right, -8 * fold)
			Lean("Spine2", right, -11 * fold)
			Lean("Head1", right, -8 * Give(t - 0.05, 0.16, 0.8) * k)
			Lean("Spine1", bend, 3 * a)
			sum.move = (sum.move or NONE) + flat * (3 * a)
			sum.drop = (sum.drop or 0) + 2.8 * fold * k
			Step(j, t, j.side, flat)
		elseif g == HITGROUP_LEFTLEG or g == HITGROUP_RIGHTLEG then
			-- that knee gives and the body goes down over it
			local s = g == HITGROUP_LEFTLEG and 1 or -1
			local give = Give(t, 0.12, 0.6) * k
			local a = Ring(t, 1.7, 0.45) * k
			sum.drop = (sum.drop or 0) + 5 * give
			sum.move = (sum.move or NONE) + flat * (2 * a) - right * (1.8 * s * give)
			Lean("Pelvis", fwd, -6 * s * give)
			Lean("Spine2", fwd, 7 * s * give) -- the shoulders catch it
			Lean("Spine1", right, -8 * give)
			Lean("Head1", right, 6 * give)
		else
			-- the chest gives where it was hit, the head stays behind and follows
			local a, late = Ring(t, 2.1, 0.4) * k, Ring(t - 0.08, 1.9, 0.38) * k
			Lean("Spine1", bend, 6 * a)
			Lean("Spine2", bend, 9 * a)
			Lean("Spine2", UP, 8 * j.twist * a)
			Lean("Neck1", bend, -7 * a + 4 * late)
			Lean("Head1", bend, -6 * a + 7 * late)
			sum.move = (sum.move or NONE) + flat * (2.4 * late)
			sum.drop = (sum.drop or 0) + 1.6 * Give(t - 0.06, 0.15, 0.55) * k * k
			Step(j, t, j.side, flat)
		end
	end

	local ORDER = { "Spine", "Spine1", "Spine2", "Neck1", "Head1" }
	local function Bend(ent, part, most)
		local by = sum[part]
		if not by then return end
		local deg = by:Length()
		if deg < 0.05 then return end
		local id = ent:LookupBone(B .. part)
		local m = id and ent:GetBoneMatrix(id)
		if not m then return end
		local ang = m:GetAngles()
		ang:RotateAroundAxis(by / deg, math.min(deg, most))
		local scale = m:GetScale()
		m:SetAngles(ang)
		m:SetScale(scale)
		hg.bone_apply_matrix(ent, id, m)
	end

	local feet = { {}, {} }
	-- called while the body is drawn, before the arms are put on the weapon (cl_move_pose.lua)
	function hg.HurtBody(ent, ply)
		if not ply.hgJolts then return end
		-- not on the body you are looking out of
		if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
		for key in pairs(sum) do sum[key] = nil end
		Each(ent, ply, Gather)
		if not next(sum) then return end

		-- the hips go with the blow and the knees give, the feet stay where they are
		local pelvis = ent:LookupBone(B .. "Pelvis")
		local mp = pelvis and ent:GetBoneMatrix(pelvis)
		local drop, move = math.min(sum.drop or 0, 8), sum.move or NONE
		if ply:GetVelocity():Length2DSqr() > 1600 then sum.stepL, sum.stepR = nil, nil end -- (walking: the legs are busy)
		if mp and ply:IsOnGround() and (drop > 0.1 or move:LengthSqr() > 0.05 or sum.stepL or sum.stepR) then
			local got = true
			for i = 1, 2 do
				local b = ent:LookupBone(B .. (i == 1 and "R" or "L") .. "_Foot")
				local m = b and ent:GetBoneMatrix(b)
				feet[i].b, feet[i].pos, feet[i].ang = b, m and m:GetTranslation(), m and m:GetAngles()
				got = got and m
			end
			if got then
				local len = move:Length()
				if len > 6 then move = move * (6 / len) end
				local both = ((sum.stepL or NONE) + (sum.stepR or NONE)) * 0.4
				move = move + Vector(both.x, both.y, 0)
				mp:SetTranslation(mp:GetTranslation() + move - UP * drop)
				hg.bone_apply_matrix(ent, pelvis, mp)
				Bend(ent, "Pelvis", 14)
				local flat = Angle(0, ply:EyeAngles().y, 0)
				local fwd, right = flat:Forward(), flat:Right()
				for i = 1, 2 do
					local step = i == 1 and sum.stepR or i == 2 and sum.stepL
					if step then feet[i].pos = feet[i].pos + step end
					hg.ReachLeg(ent, i == 1 and "R" or "L", feet[i].pos, fwd + right * (i == 1 and 0.25 or -0.25))
					local m = ent:GetBoneMatrix(feet[i].b)
					if m then
						m:SetAngles(feet[i].ang)
						hg.bone_apply_matrix(ent, feet[i].b, m)
					end
				end
			end
		end
		for _, part in ipairs(ORDER) do Bend(ent, part, part == "Head1" and 40 or 26) end
		ply.hgHurtHand = (sum.nape or sum.kidney or sum.wings) and { at = CurTime(), nape = sum.nape, ns = sum.napeSide, kidney = sum.kidney, ks = sum.kidneySide, wings = sum.wings } or nil
	end

	-- an empty hand that goes to the back of the head or to the kidneys, or both of them thrown back
	local function ToWound(ent, ply)
		local st = ply.hgHurtHand
		if not st or CurTime() - st.at > 0.1 or not hg.LimpKit or not hg.FracHands then return end
		local T = hg.PoseTools
		local yaw = Angle(0, ply:EyeAngles().y, 0)
		local f, r = yaw:Forward(), yaw:Right()
		if (st.nape or 0) > 0.02 then
			local head = T.PosOf(ent, B .. "Head1")
			local s = st.ns
			if head then
				local side = s > 0 and "L" or "R"
				hg.LimpKit.PutArm(ent, side, head - f * 4.6 - r * (s * 2.6) + UP * 1.5, hg.FracHands.PalmAngle(UP * 0.75 + r * (s * 0.65), f), UP * 0.5 - r * (s * 0.9) + f * 0.3, st.nape)
			end
		elseif (st.kidney or 0) > 0.02 then
			local waist = T.PosOf(ent, B .. "Spine1")
			local s = st.ks
			if waist then
				local side = s > 0 and "L" or "R"
				hg.LimpKit.PutArm(ent, side, waist - f * 5 - r * (s * 5) - UP * 1, hg.FracHands.PalmAngle(-UP * 0.4 + r * (s * 0.9), f), -f - r * (s * 0.7), st.kidney)
			end
		end
		if (st.wings or 0) > 0.02 then
			for _, side in ipairs({ "L", "R" }) do
				local s = side == "L" and 1 or -1
				local id = ent:LookupBone(B .. side .. "_UpperArm")
				local m = id and ent:GetBoneMatrix(id)
				if m then
					local ang = m:GetAngles()
					ang:RotateAroundAxis(r, -34 * st.wings)
					ang:RotateAroundAxis(f, 16 * s * -1 * st.wings)
					m:SetAngles(ang)
					hg.bone_apply_matrix(ent, id, m)
				end
			end
		end
	end

	-- the arms, after they have been put on what they hold: one that holds nothing is
	-- flung with the blow and swings out, the other lags behind the body
	local function Fling(j, t, ent, ply, side, mul, tuck)
		local mine = LIMB[j.group] == side and (j.group == HITGROUP_LEFTARM or j.group == HITGROUP_RIGHTARM)
		local up = mine and 26 * Ring(t, 2, 0.34) or -7 * Ring(t - 0.05, 1.6, 0.4)
		local low = mine and 20 * Ring(t - 0.05, 2.3, 0.32) or -6 * Ring(t - 0.09, 1.9, 0.38)
		for i = 1, 2 do
			local deg = (i == 1 and up or low) * j.k * mul
			local b = math.abs(deg) > 0.05 and ent:LookupBone(B .. side .. (i == 1 and "_UpperArm" or "_Forearm"))
			local m = b and ent:GetBoneMatrix(b)
			if m then
				-- an arm hangs: what pushes it one way lifts it that way
				local ang = m:GetAngles()
				ang:RotateAroundAxis(j.bend, -deg)
				m:SetAngles(ang)
				hg.bone_apply_matrix(ent, b, m)
			end
		end
		-- the arm that was hit is drawn in against the body for a moment
		if mine and tuck then
			local n = Give(t - 0.2, 0.22, 0.75) * math.min(j.k * 1.1, 1) * tuck
			if n > 0.01 then
				local yaw = Angle(0, ply:EyeAngles().y, 0)
				local s = side == "L" and 1 or -1
				local fore = ent:LookupBone(B .. side .. "_Forearm")
				local up2 = ent:LookupBone(B .. side .. "_UpperArm")
				for i, b in ipairs({ up2, fore }) do
					local m = b and ent:GetBoneMatrix(b)
					if m then
						local ang = m:GetAngles()
						ang:RotateAroundAxis(yaw:Right(), (i == 1 and -10 or 62) * n)
						if i == 2 then ang:RotateAroundAxis(UP, -38 * s * n) end
						m:SetAngles(ang)
						hg.bone_apply_matrix(ent, b, m)
					end
				end
			end
		end
	end

	local function Off(j, t, ent, ply, side, mul)
		if j.group ~= HITGROUP_LEFTARM or j.k < 0.5 then return end
		Fling(j, math.min(t, 0.9), ent, ply, side, mul * math.Clamp((0.8 - t) / 0.35, 0, 1))
	end

	function hg.HurtArms(ent, ply, wep)
		if not ply.hgJolts then return end
		local bare = not IsValid(wep) or wep.GetFists ~= nil or wep:GetClass() == "weapon_hg_coolhands"
		local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
		-- raised fists give less than arms that hang
		local mul = own and 0.45 or bare and IsValid(wep) and wep.GetFists and wep:GetFists() and 0.65 or 1
		local tuck = bare and not own and not (IsValid(wep) and wep.GetFists and wep:GetFists()) and 1 or nil
		if bare then Each(ent, ply, Fling, "R", mul, tuck) end
		if tuck then ToWound(ent, ply) end
		if bare or wep.ismelee and not wep.lhandik then
			Each(ent, ply, Fling, "L", mul, tuck)
		else
			-- both hands are on it: a hard hit on the left arm throws that hand off for a moment
			Each(ent, ply, Off, "L", own and 0.6 or 1)
		end
	end

	-- through your own eyes: a knock on the head tilts what you see and rocks it out
	hook.Add("PostHGCalcView", "HG_HurtWobble", function(ply, view)
		local list = ply.hgJolts
		if not list or not view.angles then return end
		if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
		local yaw = Angle(0, view.angles.y, 0)
		local fwd, right = yaw:Forward(), yaw:Right()
		local p, r, y, dip, aside = 0, 0, 0, 0, 0
		for i = #list, 1, -1 do
			local j = list[i]
			local t = CurTime() - j.at
			if t > JOLT_LEN or t < -1 then
				-- (your own body may not be drawn to clear them away)
				table.remove(list, i)
			else
				local head = j.group == HITGROUP_HEAD or HITGROUP_NECK and j.group == HITGROUP_NECK
				local a = Ring(t, head and 2.1 or 1.9, head and 0.28 or 0.45) * j.k * (head and 3.4 or 1.1)
				p = p - j.dir:Dot(fwd) * -a * 0.7
				r = r + (j.dir:Dot(right) + j.side * 0.25) * a
				-- the body goes to the side it was hit on and turns there, the eyes with it
				local g = j.group
				if g == HITGROUP_LEFTARM or g == HITGROUP_RIGHTARM then
					local s = g == HITGROUP_LEFTARM and 1 or -1
					local tt = t * (j.rate or 1)
					local go = Give(tt, 0.13, 0.7) * j.k
					y = y + 4.4 * s * Ring(tt, 1.7, 0.5) * j.k
					r = r - 3.2 * s * go
					aside = aside - 2.4 * s * go
					dip = dip + 0.9 * go
				elseif g == HITGROUP_LEFTLEG or g == HITGROUP_RIGHTLEG then
					local s = g == HITGROUP_LEFTLEG and 1 or -1
					local go = Give(t, 0.12, 0.6) * j.k
					dip = dip + 3.4 * go
					r = r - 2.6 * s * go
					aside = aside - 1.4 * s * go
				elseif g == HITGROUP_STOMACH then
					local go = Give(t, 0.13, 0.75) * j.k
					dip = dip + 2.6 * go
					p = p + 4 * go
				elseif not head then
					y = y - 2.2 * j.dir:Dot(right) * Ring(t, 1.8, 0.45) * j.k
					dip = dip + 0.8 * Give(t - 0.05, 0.14, 0.5) * j.k
				end
			end
		end
		if #list == 0 then ply.hgJolts = nil end
		view.angles.p = view.angles.p + math.Clamp(p, -5, 5)
		view.angles.r = view.angles.r + math.Clamp(r, -7, 7)
		view.angles.y = view.angles.y + math.Clamp(y, -7, 7)
		if view.origin and ply:IsOnGround() then
			view.origin = view.origin + right * math.Clamp(aside, -4, 4) - UP * math.Clamp(dip, 0, 5)
		end
	end)

	hg = hg or {}
	hg.HurtJolt = nil -- (was called from sh_render.lua; hg.HurtBody takes its place)
	return
end

-- ================= server =================
util.AddNetworkString(NET)

local cvEnable   = CreateConVar("XN_PlayerHurtAnimation", 1, FCVAR_ARCHIVE, "Flinch animations on hurt players")
local cvMin      = CreateConVar("XN_HurtAnimation_MinimumInterval", 1, FCVAR_ARCHIVE, "Min seconds between flinches")
local cvMax      = CreateConVar("XN_HurtAnimation_MaximumInterval", 3, FCVAR_ARCHIVE, "Max seconds between flinches")
local cvNextbot  = CreateConVar("XN_NextbotHurtAnimation", 1, FCVAR_ARCHIVE, "Flinch animations on hurt nextbots")

local BIG_HIT = 12      -- damage that may cut the cooldown short
local BIG_GAP = 0.3     -- ...but never closer together than this

local IGNORED = bit.bor(DMG_BURN, DMG_SLOWBURN, DMG_FALL, DMG_RADIATION, DMG_PARALYZE,
	DMG_POISON, DMG_DROWN, DMG_DROWNRECOVER, DMG_NERVEGAS)

local function IgnoredType(dmg)
	return bit.band(dmg:GetDamageType(), IGNORED) ~= 0
end

local function Owner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if hg and hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
end

local function CanFlinch(ply)
	if not ply:Alive() then return false end
	if IsValid(ply.FakeRagdoll) then return false end -- the ragdoll physics reacts instead
	if ply.suiciding then return false end
	local org = ply.organism
	if org and (org.otrub or org.incapacitated or org.alive == false) then return false end
	return true
end

local function Kind(info)
	if info:IsDamageType(DMG_BULLET) or info:IsDamageType(DMG_BUCKSHOT) or info:IsDamageType(DMG_SNIPER) then return KIND_BULLET end
	if info:IsDamageType(DMG_SLASH) then return KIND_SLASH end
	if info:IsDamageType(DMG_CLUB) then return KIND_BLUNT end
	return KIND_OTHER
end

-- everything that hit in one tick (all the pellets of a shotgun) is one reaction
local function React(ply)
	local hit = ply.hgHurtHit
	ply.hgHurtHit = nil
	if not hit or not ply:Alive() then return end

	local now = CurTime()
	local standing = CanFlinch(ply)
	local power = math.Clamp(hit.dmg / 45, 0.08, 1)

	-- the sequence has a cooldown: restarting it over and over looks broken.
	-- The knock itself doesn't.
	local play, seq = false, 0
	if standing then
		local big = hit.dmg >= BIG_HIT
		if now >= (ply.NextHurtAnimation_XN or 0) or (big and now - (ply.LastHurtAnimation_XN or 0) >= BIG_GAP) then
			seq = FindFlinch(ply, hit.group)
			play = seq >= 0
			if play then
				local lo = math.max(cvMin:GetFloat(), 0)
				ply.NextHurtAnimation_XN = now + math.Rand(lo, math.max(cvMax:GetFloat(), lo))
				ply.LastHurtAnimation_XN = now
				PlayFlinch(ply, seq, 0.55 + 0.45 * power) -- server copy (hitboxes follow the flinch)
			end
		end
	end

	net.Start(NET, true)
	net.WriteEntity(ply)
	net.WriteUInt(math.max(seq, 0), 12)
	net.WriteUInt(math.floor(power * 255), 8)
	net.WriteUInt(math.Clamp(hit.group, 0, 31), 5)
	net.WriteUInt(hit.kind, 2)
	net.WriteNormal(hit.dir)
	net.WriteBool(play)
	if standing then net.SendPVS(ply:GetPos()) else net.Send(ply) end
end

hook.Add("HomigradDamage", "HG_HurtFlinch", function(victim, dmgInfo, hitgroup, ent, harm)
	if not cvEnable:GetBool() then return end
	local ply = Owner(victim)
	if not IsValid(ply) or not ply:Alive() then return end
	if not dmgInfo or IgnoredType(dmgInfo) then return end

	-- injections (morphine, fentanyl ...) come through here with no damage
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
	dmg = tonumber(dmg) or 0
	if dmg < 0.5 or dmgInfo:GetDamageType() == 0 then return end
	-- by calibre (sv_penetration.lua)
	if hg.BulletBlow and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then dmg = dmg * hg.BulletBlow(victim) end

	local dir = dmgInfo:GetDamageForce()
	if dir:LengthSqr() < 1 then
		local att = dmgInfo:GetAttacker()
		dir = IsValid(att) and att ~= ply and ply:WorldSpaceCenter() - att:WorldSpaceCenter() or -ply:GetAimVector()
	end

	local hit = ply.hgHurtHit
	if not hit then
		hit = { dmg = 0, top = 0, dir = Vector() }
		ply.hgHurtHit = hit
		timer.Simple(0, function() if IsValid(ply) then React(ply) end end)
	end
	hit.dmg = hit.dmg + dmg
	if dmg > hit.top then
		hit.top, hit.group, hit.kind = dmg, tonumber(hitgroup) or 0, Kind(dmgInfo)
		hit.dir = dir:GetNormalized()
	end
end)

-- nextbots (ZBase NPCs are not nextbots, they keep their own pain anims)
hook.Add("PostEntityTakeDamage", "HG_HurtFlinchNextbot", function(ent, dmgInfo, took)
	if not took or not cvNextbot:GetBool() then return end
	if not (IsValid(ent) and ent:IsNextBot() and ent.AddGestureSequence) then return end
	if (ent.Health and ent:Health() or 1) <= 0 or IgnoredType(dmgInfo) then return end
	local now = CurTime()
	if (ent.NextHurtAnimation_XN or 0) > now then return end
	local lo = math.max(cvMin:GetFloat(), 0)
	ent.NextHurtAnimation_XN = now + math.Rand(lo, math.max(cvMax:GetFloat(), lo))
	local groups = { HITGROUP_HEAD, HITGROUP_CHEST, HITGROUP_STOMACH, HITGROUP_LEFTARM, HITGROUP_RIGHTARM }
	local seq = FindFlinch(ent, groups[math.random(#groups)])
	if seq >= 0 then ent:AddGestureSequence(seq, true) end
end)

-- ZCity's old flinch (sv_util.lua) is switched off at its source; this also
-- removes it in case an older copy of that file is loaded.
timer.Simple(0, function() hook.Remove("ScalePlayerDamage", "FlinchPlayersOnHit") end)
