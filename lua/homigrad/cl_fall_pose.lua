-- Falling on your feet (not as a ragdoll, that is fake/sv_fall_anim.lua): the body
-- tips back, the arms go round, the legs look for the ground. Called for every
-- drawn player from DrawPlayerRagdoll (fake/sh_render.lua), after everything else.

hg = hg or {}

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local sin, cos, clamp = math.sin, math.cos, math.Clamp
local cvThird

local function PosOf(ent, name)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation()
end

function hg.FallPose(ent, ply, wep)
	if ent ~= ply then return end
	local now = CurTime()
	local vz = ply:GetVelocity().z
	local falls = ply:Alive() and not ply:IsOnGround() and vz < -230 and ply:GetMoveType() == MOVETYPE_WALK
		and ply:WaterLevel() < 1 and not ply:InVehicle() and ply:GetNWInt("bd_power", 0) <= 0
	local w = ply.hgFallW or 0
	if not falls and w <= 0 then return end
	-- once per frame, however often they are drawn
	local frame = FrameNumber()
	if ply.hgFallFrame ~= frame then
		ply.hgFallFrame = frame
		local dt = math.min(RealFrameTime(), 0.05)
		-- a hop off a crate does not count: it comes in with the speed
		local goal = falls and clamp((-vz - 230) / 260, 0, 1) or 0
		w = w + (goal - w) * (1 - math.exp(-dt * (falls and 5 or 14)))
		if not falls and w < 0.02 then w = 0 end
		ply.hgFallW = w
		if not ply.hgFallAt or w < 0.03 then ply.hgFallAt = now ply.hgFallSeed = math.Rand(0, 50) end
	end
	if w <= 0.01 or not hg.PoseTools or not hg.ReachLimb then return end

	cvThird = cvThird or GetConVar("hg_thirdperson")
	local own = ply == LocalPlayer() and not (cvThird and cvThird:GetBool())
	local t, seed = now - ply.hgFallAt, ply.hgFallSeed or 0
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local pelvis = PosOf(ent, B .. "Pelvis")
	if not pelvis then return end
	local Turn = hg.PoseTools.TurnBone

	local lean = 0
	if not own then
		lean = (38 + 9 * sin(t * 2.1 + seed)) * w
		Turn(ent, B .. "Pelvis", pelvis, r, lean, 7 * sin(t * 1.6 + seed) * w, vector_origin)
		local waist = PosOf(ent, B .. "Spine1") or pelvis
		Turn(ent, B .. "Spine1", waist, r, -14 * w, 0, vector_origin)
		local neck = PosOf(ent, B .. "Neck1")
		if neck then Turn(ent, B .. "Neck1", neck, r, -16 * w, 0, vector_origin) end
	end
	-- the body's own up and front after leaning
	local a = math.rad(lean)
	local up = UP * cos(a) - f * sin(a)
	local fr = f * cos(a) + UP * sin(a)

	for i = 1, 2 do
		local side, s = i == 1 and "R" or "L", i == 1 and 1 or -1
		local hip, knee, foot = PosOf(ent, B .. side .. "_Thigh"), PosOf(ent, B .. side .. "_Calf"), PosOf(ent, B .. side .. "_Foot")
		if hip and knee and foot then
			local len = hip:Distance(knee) + knee:Distance(foot)
			local b = t * 6.6 + seed + i * 2.9
			local want = hip + (up * -(0.68 + 0.18 * cos(b)) + fr * (0.3 + 0.34 * sin(b)) + r * (s * 0.12)) * len
			hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", LerpVector(w, foot, want), fr + up * 0.4)
		end
	end

	-- hands that hold something stay on it; an empty left one still flails
	local fists = IsValid(wep) and wep.GetFists
	if fists or not IsValid(wep) then
		for i = 1, 2 do
			local side, s = i == 1 and "R" or "L", i == 1 and 1 or -1
			local shoulder, hand = PosOf(ent, B .. side .. "_UpperArm"), PosOf(ent, B .. side .. "_Hand")
			if shoulder and hand then
				local b = t * 7.8 * (i == 1 and 1 or 0.9) + seed + i * 2.4
				local want = shoulder + r * (s * (13 + 5 * cos(b))) + up * (7 + 12 * sin(b)) + fr * (5 + 9 * cos(b * 0.93))
				hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand",
					LerpVector(w, hand, want), r * (0.6 * s) - fr * 0.5 - up * 0.6)
			end
		end
	end
end
