-- Stairs under somebody who is stumbling: a foot misses the step and they go down
-- all of it, curled up, over and over, until the steps end.
--
-- hg.StairsFall.Ahead(x, y, z, dir)   are there steps going down that way
-- hg.StairsFall.Find(st, time)        for the stumble (autorun/server/hg_stumble.lua)
-- hg.StairsFall.Tumble(ply, rag, dir) let a body roll down them
-- hg_stairs_fall 0/1

hg = hg or {}
hg.StairsFall = hg.StairsFall or {}
local S = hg.StairsFall
S.run = S.run or {}
local run = S.run

local cvOn = CreateConVar("hg_stairs_fall", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "People who stumble on stairs fall down them", 0, 1)

local IsValid, CurTime = IsValid, CurTime
local sin, cos, min, max, abs, clamp, rand, random = math.sin, math.cos, math.min, math.max, math.abs, math.Clamp, math.Rand, math.random
local WUP = Vector(0, 0, 1)
local function Near(dt, rate) return 1 - math.exp(-dt * rate) end

-- how far down it goes in the next steps, nil = no stairs. A ramp is no stairs, and one
-- kerb is not either
function S.Ahead(x, y, z, dir)
	local Floor = hg.BodyDrive.Floor
	-- still level where the last step would be: no stairs, and the rest is not looked at
	local far, slant = Floor(x + dir.x * 54, y + dir.y * 54, z, 8, 5)
	if far and far > z - 5 and slant.z > 0.92 then return end
	local last, steps, first = nil, 0, nil
	for i = 0, 6 do
		local d = i * 9
		local low, normal = Floor(x + dir.x * d, y + dir.y * d, (last or z), 8, 40)
		if not low or normal.z < 0.92 then return end
		if last then
			local drop = last - low
			if drop > 4 and drop < 22 then
				steps = steps + 1
				first = first or d
			elseif abs(drop) > 4 then return end
		end
		last = low
	end
	if steps >= 2 then return z - last, first end
end

function S.Find(st, time)
	if time < (st.nextStairs or 0) or not cvOn:GetBool() or st.fire then return end
	st.nextStairs = time + 0.05
	local v = st.V:Length()
	if v < 25 then return end
	local dir = st.V / v
	local deep, first = S.Ahead(st.X.x, st.X.y, st.floor, dir)
	if not deep or first > 14 + v * 0.1 then return end
	return { dir = dir, speed = v }
end

function S.Tumble(ply, rag, dir)
	if not cvOn:GetBool() or run[rag] or not IsValid(rag) then return end
	local body = hg.BodyDrive.Build(rag)
	if not body then return end
	dir = Vector(dir.x, dir.y, 0)
	if dir:LengthSqr() < 0.01 then return end
	run[rag] = { ply = ply, body = body, dir = dir:GetNormalized(), at = CurTime(), seed = rand(0, 50), stairs = CurTime(), next = 0, spin = rand(3.6, 5), on = 1 }
	rag.hgTumble = true
	return true
end

local function Stop(rag)
	run[rag] = nil
	if IsValid(rag) then rag.hgTumble = nil end
end

local POSE = { gain = 9, top = 320, spin = 620, push = 5200, neutral = true }

local function Drive(rag, T, now, dt)
	local BD, body = hg.BodyDrive, T.body
	local P = body.parts
	BD.Limp(body, now)
	local at = P.pelvis.phys:GetPos()
	if now >= T.next then
		T.next = now + 0.08
		local z = BD.Floor(at.x, at.y, at.z, 4, 70)
		T.ground = z
		if z and S.Ahead(at.x, at.y, z, T.dir) then T.stairs = now end
	end
	-- past the last step it runs out
	local over = clamp((now - T.stairs - 0.25) / 0.6, 0, 1)
	T.on = 1 - over
	if T.on <= 0 or now - T.at > 7 then return true end

	-- the body as a whole
	local mass, v, mid = 0, Vector(0, 0, 0), Vector(0, 0, 0)
	local list = {}
	for _, part in pairs(P) do
		local phys = part.phys
		local m, c = phys:GetMass(), phys:LocalToWorld(part.com)
		list[#list + 1] = { phys, c, m }
		mass, v, mid = mass + m, v + phys:GetVelocity() * m, mid + c * m
	end
	v, mid = v / mass, mid / mass
	local axis = WUP:Cross(T.dir)
	local turn, inertia = 0, 0
	for _, p in ipairs(list) do
		local r = p[2] - mid
		turn = turn + r:Cross(p[1]:GetVelocity() - v):Dot(axis) * p[3]
		inertia = inertia + (r - axis * r:Dot(axis)):LengthSqr() * p[3]
	end
	turn = turn / max(inertia, 1) -- radians a second, forwards over
	-- the steps take speed out of it, the weight puts it back in
	local ahead = v:Dot(T.dir)
	local push = clamp((150 - ahead) * 5, 0, 620) * dt * T.on
	local spin = clamp((T.spin - turn) * 9, 0, 30) * dt * T.on
	for _, p in ipairs(list) do
		p[1]:Wake()
		p[1]:AddVelocity(T.dir * push + (axis * spin):Cross(p[2] - mid))
		p[1]:AddAngleVelocity(p[1]:WorldToLocalVector(axis * math.deg(spin)))
	end

	if T.limp then return end
	-- curled up: arms round the head, knees in, all of it thrown about by the edges
	local ang, k = { pelvis = P.pelvis.phys:GetAngles() }, {}
	local up, front, left = BD.PelvisFrame(body)
	local w = 0.3 * T.on * min((now - T.at) / 0.3, 1)
	local t = (now - T.at) * 5 + T.seed
	local chest = BD.Turn(up, left, 30 + 8 * sin(t))
	local cf = left:Cross(chest)
	ang.spine = BD.SpineAng(chest, cf)
	local head = BD.Turn(chest, left, 24)
	ang.head = BD.HeadAng(head, left:Cross(head))
	BD.Place(body, at, ang)
	for i = 1, 2 do
		local side, m = i == 1 and "R" or "L", i == 1 and -1 or 1
		local hip = body.pos["th" .. side]
		if hip then
			local s, h = 0.46 + 0.18 * sin(t * 0.8 + i * 2), 0.36 + 0.1 * cos(t * 0.7 + i * 2)
			BD.Leg(body, ang, side, hip, hip + (up * -s + front * h) * body.leg + left * (m * 2), front, left)
			k["th" .. side], k["ca" .. side] = w, w
		end
		if P["up" .. side] then
			BD.ArmPose(ang, side, chest, cf, left, 98 + 12 * sin(t + i), 18, 22, 112)
			k["up" .. side], k["fo" .. side], k["ha" .. side] = w, w, w * 0.6
		end
	end
	k.spine, k.head = w, w
	BD.Follow(body, nil, ang, k, dt, POSE)
end

hook.Add("Think", "hg_stairs_fall", function()
	if next(run) == nil then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	if dt <= 0 then return end
	for rag, T in pairs(run) do
		local ply = T.ply
		local org = IsValid(ply) and ply.organism
		if not IsValid(rag) or not org or ply.FakeRagdoll ~= rag or not hg.BodyDrive.Alive(T.body) or rag:IsPlayerHolding() or rag:WaterLevel() > 1 then
			Stop(rag)
		else
			if org.otrub or not ply:Alive() then T.limp = true end
			local ok, done = pcall(Drive, rag, T, now, dt)
			if not ok then ErrorNoHalt("[hg_stairs_fall] " .. tostring(done) .. "\n") end
			if not ok or done then Stop(rag) end
		end
	end
end)

hook.Add("CanControlFake", "hg_stairs_fall", function(_, rag) if run[rag] then return false end end)
hook.Add("Should Fake Up", "hg_stairs_fall", function(ply)
	if IsValid(ply.FakeRagdoll) and run[ply.FakeRagdoll] then return false end
end)
hook.Add("EntityRemoved", "hg_stairs_fall", function(ent) run[ent] = nil end)
