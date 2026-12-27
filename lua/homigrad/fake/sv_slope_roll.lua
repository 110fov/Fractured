-- Down on a slope: nobody gets up there. The arms come in to the chest, the legs go
-- together, and they roll like a log until the ground is level again.
--
-- hg.SlopeRoll.Start(ply, rag, dir, speed)  false when it is not steep enough here
-- hg_slope_roll 0/1

hg = hg or {}
hg.SlopeRoll = hg.SlopeRoll or {}
local S = hg.SlopeRoll
S.run = S.run or {}
local run = S.run

local cvOn = CreateConVar("hg_slope_roll", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "People who fall over on a slope roll down it", 0, 1)

local IsValid, CurTime = IsValid, CurTime
local sin, min, max, abs, clamp, rand = math.sin, math.min, math.max, math.abs, math.Clamp, math.Rand
local WUP = Vector(0, 0, 1)
local STEEP, LEVEL = 0.965, 0.985 -- normal.z: starts from about 15 degrees, ends below 10

-- the way down here and how steep it is, nil = level
local function Slope(at, most)
	local z, normal = hg.BodyDrive.Floor(at.x, at.y, at.z, 6, 60)
	if not z or normal.z > most or normal.z < 0.45 then return nil, z end
	local down = Vector(normal.x, normal.y, 0)
	local steep = down:Length()
	return down / steep, z, steep
end

function S.Start(ply, rag, dir, speed)
	if not cvOn:GetBool() or run[rag] or not IsValid(rag) or not IsValid(ply) then return false end
	if hg.StairsFall and hg.StairsFall.run and hg.StairsFall.run[rag] then return false end
	local body = hg.BodyDrive.Build(rag)
	if not body then return false end
	local at = body.parts.pelvis.phys:GetPos()
	local down = Slope(at, STEEP)
	if not down then return false end
	-- one step further it has to go on, a tilted kerb is no hill
	if not Slope(at + down * 26, STEEP) then return false end
	run[rag] = { ply = ply, body = body, down = down, at = CurTime(), last = CurTime(), next = 0, seed = rand(0, 50), steep = 0.3,
		legs = rand(0.82, 0.96), loose = 0, looseAt = CurTime() + rand(0.7, 1.6) }
	rag.hgTumble = true
	return true
end

local function Stop(rag)
	run[rag] = nil
	if IsValid(rag) then rag.hgTumble = nil end
end

local POSE = { gain = 10, top = 340, spin = 640, push = 5200, neutral = true }

local function Drive(rag, T, now, dt)
	local BD, body = hg.BodyDrive, T.body
	local P = body.parts
	BD.Limp(body, now)
	local at = P.pelvis.phys:GetPos()
	if now >= T.next then
		T.next = now + 0.06
		local down, z, steep = Slope(at, LEVEL)
		if down then
			T.down = LerpVector(0.45, T.down, down)
			T.down:Normalize()
			T.last, T.steep = now, steep
		end
		T.air = not z
	end
	local on = 1 - clamp((now - T.last - 0.35) / 0.7, 0, 1) -- runs out on level ground
	if on <= 0 or now - T.at > 14 then return true end

	local mass, v, mid, list = 0, Vector(0, 0, 0), Vector(0, 0, 0), {}
	for _, part in pairs(P) do
		local phys = part.phys
		local m, c = phys:GetMass(), phys:LocalToWorld(part.com)
		list[#list + 1] = { phys, c, m }
		mass, v, mid = mass + m, v + phys:GetVelocity() * m, mid + c * m
	end
	v, mid = v / mass, mid / mass
	local speed = v:Dot(T.down)
	-- caught on something: it is over
	T.stuck = (speed < 18 and not T.air) and (T.stuck or 0) + dt or 0
	if T.stuck > 1.1 then return true end

	local function Turning(axis)
		local turn, inertia = 0, 0
		for _, p in ipairs(list) do
			local r = p[2] - mid
			turn = turn + r:Cross(p[1]:GetVelocity() - v):Dot(axis) * p[3]
			inertia = inertia + (r - axis * r:Dot(axis)):LengthSqr() * p[3]
		end
		return turn / max(inertia, 1)
	end
	local up, front, left = BD.PelvisFrame(body)
	local axis = WUP:Cross(T.down) -- rolling over it goes down the hill
	local way = up:Dot(axis) >= 0 and 1 or -1
	-- lie across the slope
	local bring = up:Cross(axis * way)
	local off = bring:Length()
	local spin = axis * clamp((clamp(speed / 15, 2.5, 11) - Turning(axis)) * 10, -20, 34)
	if off > 0.05 then
		bring:Div(off)
		spin = spin + bring * clamp((off * 5 - Turning(bring)) * 8, -18, 24)
	end
	spin = spin * (dt * on * (T.air and 0.15 or 1))
	local want = 90 + 420 * T.steep
	local push = clamp((want - speed) * 4, 0, 560) * dt * on * (T.air and 0 or 1)
	for _, p in ipairs(list) do
		p[1]:Wake()
		p[1]:AddVelocity(T.down * push + spin:Cross(p[2] - mid))
		p[1]:AddAngleVelocity(p[1]:WorldToLocalVector(spin * (180 / math.pi)))
	end
	if T.limp then return end

	-- now and then the ground knocks an arm loose, and it is pulled in again
	if now > T.looseAt then
		T.looseAt = now + rand(0.8, 2)
		T.loose, T.looseSide = 1, math.random(2) == 1 and "R" or "L"
	end
	T.loose = max(T.loose - dt * 2.4, 0)

	local ang, k = { pelvis = P.pelvis.phys:GetAngles() }, {}
	local w = 0.36 * on * min((now - T.at) / 0.35, 1)
	local t = (now - T.at) * 6 + T.seed
	local chest = BD.Turn(up, left, 10 + 5 * sin(t * 0.7))
	local cf = left:Cross(chest)
	ang.spine = BD.SpineAng(chest, cf)
	local head = BD.Turn(chest, left, 26) -- chin on the chest
	ang.head = BD.HeadAng(head, left:Cross(head))
	BD.Place(body, at, ang)
	for i = 1, 2 do
		local side, s = i == 1 and "R" or "L", i == 1 and -1 or 1
		local hip = body.pos["th" .. side]
		if hip then
			local bend = T.legs - 0.07 - 0.07 * sin(t * 0.6 + i * 1.7)
			BD.Leg(body, ang, side, hip, hip + (up * -bend + front * (0.12 + 0.06 * sin(t * 0.5 + i))) * body.leg - left * (s * 1.6), front, left)
			k["th" .. side], k["ca" .. side] = w, w
		end
		if P["up" .. side] then
			-- forearms crossed over the chest, fists under the chin
			local free = T.looseSide == side and T.loose or 0
			BD.ArmPose(ang, side, chest, cf, left, 38 + 5 * sin(t + i) + 30 * free, 2 + 55 * free, 30 * (1 - free), 128 - 70 * free)
			local a = w * (1.25 - 0.8 * free)
			k["up" .. side], k["fo" .. side], k["ha" .. side] = a, a, a * 0.6
		end
	end
	k.spine, k.head = w, w
	BD.Follow(body, nil, ang, k, dt, POSE)
end

hook.Add("Think", "hg_slope_roll", function()
	if next(run) == nil then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	if dt <= 0 then return end
	for rag, T in pairs(run) do
		local ply = T.ply
		local org = IsValid(ply) and ply.organism
		if not IsValid(rag) or not org or ply.FakeRagdoll ~= rag or not hg.BodyDrive.Alive(T.body) or rag:IsPlayerHolding() or rag:WaterLevel() > 1
			or hg.IsStumbling and hg.IsStumbling(ply) then
			Stop(rag)
		else
			if org.otrub or not ply:Alive() then T.limp = true end
			local ok, done = pcall(Drive, rag, T, now, dt)
			if not ok then ErrorNoHalt("[hg_slope_roll] " .. tostring(done) .. "\n") end
			if not ok or done then Stop(rag) end
		end
	end
end)

hook.Add("CanControlFake", "hg_slope_roll", function(_, rag) if run[rag] then return false end end)
hook.Add("Should Fake Up", "hg_slope_roll", function(ply)
	if IsValid(ply.FakeRagdoll) and run[ply.FakeRagdoll] then return false end
end)
hook.Add("EntityRemoved", "hg_slope_roll", function(ent) run[ent] = nil end)