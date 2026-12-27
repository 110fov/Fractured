-- How somebody pulls at a gut (gib/sv_gut_pull.lua): hand over hand, leaning back with all of the
-- body, the feet braced. Called for every body that is drawn (cl_move_pose.lua).
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local clamp, exp = math.Clamp, math.exp
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function State(ply)
	local gut = ply:GetNWEntity("carryent")
	if not IsValid(gut) then gut = ply:GetNetVar("carryent") end
	local has = IsValid(gut) and gut:GetClass() == "ent_hg_gut"
	local st = ply.hgGutPose
	if not has and not st then return end
	local now, frame = CurTime(), FrameNumber()
	if not st then st = { w = 0, turn = 0, was = 0, pull = 0, at = now } ply.hgGutPose = st end
	if st.frame == frame then return st.on > 0.01 and st or nil end
	local dt = clamp(now - st.at, 0, 0.1)
	st.frame, st.at = frame, now
	st.w = math.Approach(st.w, has and 1 or 0, dt / 0.28)
	st.on = Ease(st.w)
	if has then
		st.gut = gut
		local out = gut:GetNWFloat("hgOut", 0)
		local more = st.was > 0 and out > st.was
		if more then st.busy = now + 0.35 end
		st.was = out
		-- one hand after the other, as fast as it comes out
		local busy = (st.busy or 0) > now and 1 or 0
		st.pull = Lerp(1 - exp(-dt * 6), st.pull, busy)
		st.turn = st.turn + dt * (0.5 + 5.2 * st.pull) * (st.pull > 0.05 and 1 or 0)
		gut.hgGrip = nil
	elseif st.w <= 0 then ply.hgGutPose = nil return end
	return st
end

function hg.GutBody(ent, ply)
	if ent ~= ply then return end
	local st, T = State(ply), hg.PoseTools
	if not st or not T then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local s = math.sin(st.turn)
	local lean, twist = (-7 - 8 * st.pull) * st.on, 13 * s * st.pull * st.on
	local function Turn(name, k, extra)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, -(lean * k + (extra or 0)), twist * k, vector_origin, false, f, 0) end
	end
	-- braced: one foot in front, the hips low and back
	local stand = ply:OnGround() and not ply:Crouching() and (1 - clamp(ply:GetVelocity():Length2D() / 60, 0, 1)) * st.on or 0
	if stand > 0.01 then
		local lb, rb = ent:LookupBone(B .. "L_Foot"), ent:LookupBone(B .. "R_Foot")
		local lf, rf, hip = T.PosOf(ent, B .. "L_Foot"), T.PosOf(ent, B .. "R_Foot"), T.PosOf(ent, B .. "Pelvis")
		if lb and rb and lf and rf and hip then
			local la, ra = ent:GetBoneMatrix(lb):GetAngles(), ent:GetBoneMatrix(rb):GetAngles()
			T.TurnBone(ent, B .. "Pelvis", hip, r, 0, twist * 0.5, (f * (-4 - 3 * st.pull) - UP * (4 + 2 * st.pull)) * stand, false, f, 0)
			hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", lf + (f * 9 - r) * stand, f * 30, 0.995)
			hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", rf + (r * 2 - f * 7) * stand, f * 30, 0.995)
			T.TurnFoot(ent, lb, la)
			T.TurnFoot(ent, rb, ra)
		end
	end
	Turn("Spine", 0.36)
	Turn("Spine1", 0.34)
	Turn("Spine2", 0.3)
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	Turn("Neck1", -0.4, 7 * st.on)
	Turn("Head1", -0.4, 9 * st.on)
end

local FIST = { -52, -66, -40, w = 1 }
function hg.GutArms(ent, ply)
	if ent ~= ply then return end
	local st, L, H = State(ply), hg.LimpKit, hg.FracHands
	if not st or not L or not H then return end
	local cb, sb = ent:LookupBone(B .. "Spine2"), ent:LookupBone(B .. "Spine")
	local cm, sm = cb and ent:GetBoneMatrix(cb), sb and ent:GetBoneMatrix(sb)
	if not cm or not sm then return end
	local f = Angle(0, ply:EyeAngles().y, 0):Forward()
	local r = f:Cross(UP)
	local base = LerpVector(0.55, sm:GetTranslation(), cm:GetTranslation())
	-- where the gut goes: down to the belly it hangs out of
	local to = IsValid(st.gut) and st.gut.hgBelly
	local dir = to and (to - (base + f * 14)):GetNormalized() or (f - UP * 0.6):GetNormalized()
	dir = (dir + f * 0.35):GetNormalized()
	local rear = base + f * 11 - UP * 1
	local grips = {}
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		if not (hg.ArmLimp and hg.ArmLimp(ply, side)) then
			-- far: how far out this hand is; on the way out it lets go and goes round above it
			local a = st.turn + (s > 0 and 0 or math.pi)
			local far = 0.5 + 0.5 * math.sin(a)
			local open = math.max(math.cos(a), 0) * st.pull
			if st.pull < 0.05 then far = Lerp(st.pull / 0.05, s > 0 and 0 or 1, far) end
			local at = rear + dir * (far * 13) + r * (s * (1.2 + 3 * open)) + UP * (4 * open)
			local fingers = (r * -s + UP * 0.35 - dir * 0.1):GetNormalized()
			local palm = H.PalmAngle(fingers, (UP * -1 + dir * 0.2):GetNormalized())
			L.PutArm(ent, side, H.WristFor(at, palm), palm, r * (s * 0.8) - UP * 0.8, st.on)
			H.Curl(ent, side, open > 0.35 and { -14, -20, -12, w = 1 } or FIST)
			grips[#grips + 1] = { far, at }
		end
	end
	if IsValid(st.gut) and grips[1] then
		-- the end hangs out of the hand that is nearer to the body
		local g = grips[2] and grips[2][1] < grips[1][1] and grips[2] or grips[1]
		st.gut.hgGrip, st.gut.hgGripAt = g[2], FrameNumber()
	end
end