-- Executions seen the way Manhunt shows them. Stalking, the camera of that game is low and close behind
-- the shoulder; when the kill begins it becomes a tape: somebody is filming it. It starts behind the
-- killer, comes along with the two of them, and at every blow it is another angle, close, never quite
-- still, creeping in until the next one. The static of cl_execution_static.lua lies over the cuts.
-- The killer and the one who is killed see the same picture.
--
-- mh_camera 0/1   1 = third person, 0 = your own eyes

hg = hg or {}
local cvOn = CreateClientConVar("mh_camera", "1", true, false, "Executions in third person, filmed (0 = your own eyes)", 0, 1)

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local min, max, clamp, sin, rand = math.min, math.max, math.Clamp, math.sin, math.Rand
local S = {}
hg.ExecutionCam = S

-- round: degrees round the two of them, 0 = behind the killer, 90 = from their right
-- far, high: from the point it looks at    look: 0 = at the killer, 1 = at the victim
local FIRST = { round = 24, far = 50, high = 14, look = 0.6, fov = 62 }
local SHOTS = {
	{ round = 88, far = 58, high = 4, look = 0.65, fov = 54 },    -- from the side, level with them
	{ round = 152, far = 54, high = -12, look = 0.8, fov = 56 },  -- in front, from below, into the face
	{ round = 40, far = 42, high = 24, look = 0.9, fov = 52 },    -- over the shoulder and down
	{ round = 112, far = 78, high = -24, look = 0.45, fov = 50 }, -- low and further off
	{ round = 66, far = 40, high = 0, look = 1, fov = 50 },       -- right up against it
	{ round = 24, far = 88, high = 46, look = 0.55, fov = 46 },   -- from up in a corner, like the cameras on the walls there
}

local function Bone(ent, name)
	local id = IsValid(ent) and ent:LookupBone(B .. name)
	local m = id and ent:GetBoneMatrix(id)
	return m and m:GetTranslation()
end
local function Middle(ent)
	local head, chest = Bone(ent, "Head1"), Bone(ent, "Spine2")
	if head and chest then return head * 0.55 + chest * 0.45 end
	return IsValid(ent) and ent:WorldSpaceCenter() or nil
end
local function Body(ply)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then rag = ply:GetNWEntity("FakeRagdoll") end
	return IsValid(rag) and rag or ply
end

local trace = { mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4), mask = MASK_SOLID_BRUSHONLY }
local function Room(from, to)
	trace.start, trace.endpos = from, to
	return util.TraceHull(trace).Fraction
end

local function Offset(shot, yaw, side)
	return Angle(0, yaw + 180 - shot.round * side, 0):Forward() * shot.far + UP * shot.high
end

-- the side with more room, and another angle if there is none on either
local function Cut(at)
	local pick
	for _ = 1, #SHOTS do
		S.n = S.n % #S.order + 1
		local shot = SHOTS[S.order[S.n]]
		local a, b = Room(at, at + Offset(shot, S.yaw, 1)), Room(at, at + Offset(shot, S.yaw, -1))
		local side = math.abs(a - b) < 0.1 and (S.side or 1) or a > b and 1 or -1
		if not pick or max(a, b) > pick.room then pick = { shot = shot, side = side, room = max(a, b) } end
		if pick.room > 0.85 then break end
	end
	S.shot, S.side, S.cutAt, S.pos = pick.shot, pick.side, RealTime(), nil
end

local function Watched()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if not lp:Alive() and lp:GetObserverMode() == OBS_MODE_IN_EYE and IsValid(lp:GetObserverTarget()) and lp:GetObserverTarget():IsPlayer() then return lp:GetObserverTarget() end
	return lp
end

local function View()
	local ply = S.ply
	if not IsValid(ply) then return end
	local now, dt = RealTime(), min(RealFrameTime(), 0.1)
	local by, with = ply:GetNWEntity("MH_By"), ply:GetNWEntity("MH_With")
	local killer, victim
	if IsValid(by) then killer, victim = by, Body(ply) else killer, victim = Body(ply), with end
	local k, v = Middle(killer), Middle(victim)
	k = k or v
	if not k then return end
	v = v or k + Angle(0, ply:EyeAngles().y, 0):Forward() * 24

	-- the way from one to the other; on top of each other it stays as it was
	local way = v - k
	way.z = 0
	local want = way:LengthSqr() > 64 and way:Angle().y or nil
	if not S.yaw then S.yaw = want or ply:EyeAngles().y
	elseif want then S.yaw = S.yaw + math.AngleDifference(want, S.yaw) * (1 - math.exp(-dt * 1.6)) end

	local spot = LerpVector(S.shot.look, k, v)
	S.at = S.at and LerpVector(1 - math.exp(-dt * 7), S.at, spot) or spot

	-- another angle with the blow, not before the last one has been looked at
	local t = CurTime() - S.start
	while S.blows[1] and t >= S.blows[1] do
		table.remove(S.blows, 1)
		if now - S.cutAt > 0.75 then Cut(S.at) end
	end
	if now - S.cutAt > 2.6 then Cut(S.at) end

	local shot, age = S.shot, now - S.cutAt
	local off = Offset(shot, S.yaw + sin(now * 0.4) * 3, S.side) * (1 - 0.16 * clamp(age / 2.6, 0, 1))
	local goal = S.at + off
	local free = Room(S.at, goal)
	if free < 1 then goal = S.at + off * max(free - 0.04, 0.12) end
	-- whoever holds it walks after them
	S.pos = S.pos and LerpVector(1 - math.exp(-dt * 5), S.pos, goal) or goal
	if Room(S.at, S.pos) < 1 then S.pos = goal end

	local ang = (S.at - S.pos):Angle()
	local seed = S.seed
	ang.p = math.NormalizeAngle(ang.p) + sin(now * 1.9 + seed) * 0.7 + sin(now * 4.7) * 0.25
	ang.y = ang.y + sin(now * 1.3 + seed) * 0.8 + sin(now * 5.3) * 0.2
	ang.r = sin(now * 0.8 + seed) * 2.2 + S.tilt
	return { origin = S.pos, angles = ang, fov = shot.fov - 5 * clamp(age / 2.6, 0, 1), znear = 1.5, drawviewer = true }
end

local function Stop()
	if not S.on then return end
	S.on, S.ply = false, nil
	if hg.SceneView == View then hg.SceneView = S.other end
	S.other = nil
end

local function Start(ply)
	local K = MH and MH.Kills and MH.Kills[ply:GetNWString("MH_Name", "")]
	S.on, S.ply, S.start = true, ply, CurTime()
	S.shot, S.side, S.cutAt, S.pos, S.at, S.yaw = FIRST, 1, RealTime(), nil, nil, nil
	S.seed, S.tilt, S.n = rand(0, 9), rand(-3, 3), 0
	S.order = {}
	for i = 1, #SHOTS do table.insert(S.order, math.random(#S.order + 1), i) end
	S.blows = {}
	for _, at in ipairs(K and (K.blows or K.hits) or {}) do S.blows[#S.blows + 1] = istable(at) and at[1] or at end
	if hg.SceneView ~= View then S.other = hg.SceneView hg.SceneView = View end
end

hook.Add("Think", "mh_execution_cam", function()
	local ply = cvOn:GetBool() and Watched()
	local on = IsValid(ply) and ply:GetNWFloat("MH_Kill", 0) > CurTime() and ply:Alive()
	if S.on and (not on or S.ply ~= ply) then Stop() end
	if on and not S.on and (IsValid(ply:GetNWEntity("MH_With")) or IsValid(ply:GetNWEntity("MH_By"))) then Start(ply) end
end)