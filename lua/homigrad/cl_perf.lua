-- Drawing players, cheaper.
-- One picture is made of several passes: the world, the shadows, water and mirrors. Every
-- one of them used to work out the whole pose of every player again (walking, arms on the
-- weapon, traces and all), about three times a frame. The pose is worked out once now and
-- put back for the other passes.
if SERVER then return end

local P = hg.Perf or {}
hg.Perf = P

local cvReuse = CreateClientConVar("hg_perf_pose_reuse", "1", true, false, "Work out each player's pose once a frame instead of once per render pass", 0, 1)
local cvShadow = CreateClientConVar("hg_perf_shadow_dist", "700", true, false, "Players further away than this get no detailed shadow (0 = nobody does)", 0, 4096)
local cvMax = CreateClientConVar("hg_perf_max_corpses", "0", true, false, "Draw only this many corpses, the nearest ones (0 = all of them)", 0, 40)

local cvFar = CreateClientConVar("hg_perf_far_pose", "800", true, false, "Players further away than this get a new pose every third frame and glide in between (0 = every frame for everybody)", 0, 8192)

local FrameNumber = FrameNumber

-- FrameNumber advances for the engine's separate render passes too (world, shadows,
-- water, screens), so it cannot tell whether a body was posed in this picture
-- already. A token that only moves at the start of a frame can.
local frame = P.frame or 0
P.frame = frame
hook.Add("PreRender", "hg_perf_frame", function()
	frame = frame + 1
	P.frame = frame
end)
function P.Token() return frame end

-- One pose per body per frame. A player can have both their own body and a fake
-- ragdoll drawn in the same frame; the old single slot per player made the two
-- passes overwrite each other and re-pose both every time.
local poses = P.poses
if not poses then poses = setmetatable({}, { __mode = "k" }) P.poses = poses end
function P.GetPose(ent)
	local pose = poses[ent]
	if pose and pose.model == ent:GetModel() and pose.count == ent:GetBoneCount() - 1 then return pose end
end

-- Each cached value points back to its entity, so weak keys alone cannot
-- release the matrices on LuaJIT.
hook.Add("EntityRemoved", "hg_perf_pose_cleanup", function(ent)
	poses[ent] = nil
end)

local function SetLegacy(ply, pose)
	ply.hgPoseBones, ply.hgPoseCount, ply.hgPoseEnt = pose.bones, pose.count, pose.ent
	ply.hgPoseShadow, ply.hgPoseOther = pose.shadow, pose.other
	ply.hgPoseFrame = FrameNumber()
end

-- somebody far off: the pose of a frame or two ago, moved along with them
local SLIDE = Matrix()
local function Far(ent, ply, pose)
	local d = cvFar:GetFloat()
	if d <= 0 or ent ~= ply or not pose.pos or ply == LocalPlayer() or hg.OtherEye then return false end
	local old = frame - pose.frame
	if old < 1 or old > 2 then return false end
	local pos = ent:GetPos()
	if pos:DistToSqr(hg.viewAt or EyePos()) < d * d then return false end
	local move = pos - pose.pos
	if move:LengthSqr() > 900 or math.abs(math.AngleDifference(ent:GetRenderAngles().y, pose.yaw)) > 3 then return false end
	SLIDE:SetTranslation(move)
	local bones, count = pose.bones, pose.count
	for i = 0, count do
		local m = bones[i]
		if m then ent:SetBoneMatrix(i, SLIDE * m) end
	end
	return true
end

-- true: the pose of this frame is on the body again
function P.Reuse(ent, ply)
	if not cvReuse:GetBool() then return false end
	local pose = P.GetPose(ent)
	if not pose or pose.ply ~= ply then return false end
	-- A shadow pass leaves out what only the eyes see, and a mirror moves your
	-- own body the way the others see it: neither may be given another pass's pose.
	if pose.shadow ~= hg.InShadowPass then return false end
	if pose.other ~= hg.OtherEye then return false end
	if pose.frame ~= frame then return Far(ent, ply, pose) end
	local bones, count = pose.bones, pose.count
	for i = 0, count do
		local m = bones[i]
		if m then ent:SetBoneMatrix(i, m) end
	end
	SetLegacy(ply, pose)
	return true
end

function P.Store(ent, ply)
	if not cvReuse:GetBool() then return end
	local pose = poses[ent]
	if not pose then pose = {} poses[ent] = pose end
	local bones = pose.bones or {}
	pose.bones = bones
	local n = ent:GetBoneCount() - 1
	pose.model = ent:GetModel()
	for i = n + 1, pose.count or -1 do bones[i] = nil end
	for i = 0, n do bones[i] = ent:GetBoneMatrix(i) end
	pose.ply, pose.ent, pose.frame, pose.count = ply, ent, frame, n
	pose.shadow, pose.other = hg.InShadowPass, hg.OtherEye
	if ent == ply and ply:IsPlayer() then
		pose.pos, pose.yaw = ent:GetPos(), ent:GetRenderAngles().y
	else
		pose.pos, pose.yaw = nil, nil
	end
	SetLegacy(ply, pose)
	ply.hgPosePos, ply.hgPoseYaw = pose.pos, pose.yaw
end

-- is this body worth its own detailed shadow?
function P.Shadow(ent)
	local d = cvShadow:GetFloat()
	if d <= 0 then return false end
	local lp = LocalPlayer()
	return ent == lp or ent:GetPos():DistToSqr(hg.viewAt or EyePos()) < d * d
end

-- Flashlights. One that throws shadows makes the game draw everything in its beam once more,
-- the people in it with it. Your own and the ones nearest to you do; the others shine less far
-- instead (without shadows light goes through walls)
local cvLights = CreateClientConVar("hg_perf_light_shadows", "3", true, false, "Flashlights of others that throw shadows, the nearest ones first", 0, 16)
local lights = {}
P.lights = lights
-- before light:Update(). who: whoever or whatever holds it
function P.Light(light, who, pos)
	local l = lights[light]
	if not l then l = { shadow = true } lights[light] = l end
	l.who, l.pos = who, pos
	light:SetEnableShadows(l.shadow)
	if not l.shadow then light:SetFarZ(500) end
end
timer.Create("hg_perf_lights", 0.25, 0, function()
	if not next(lights) then return end
	local at, own, list = hg.viewAt or EyePos(), LocalPlayer(), {}
	for light, l in pairs(lights) do
		if not IsValid(light) then lights[light] = nil
		elseif not IsValid(l.who) or l.who:IsDormant() then
			-- they are gone, their light was still standing there
			light:Remove()
			lights[light] = nil
		elseif l.who == own then l.shadow = true
		else list[#list + 1] = { l, l.pos:DistToSqr(at) } end
	end
	local limit = cvLights:GetInt()
	if limit > 0 and #list > limit then
		table.sort(list, function(a, b) return a[2] < b[2] end)
	end
	for i, e in ipairs(list) do e[1].shadow = i <= limit end
end)

-- corpses beyond the limit are not drawn (the living, faked or not, always are)
timer.Create("hg_perf_corpses", 0.5, 0, function()
	local max = cvMax:GetInt()
	if max <= 0 and not P.hiding then return end
	-- (EyePos is wherever something was drawn from last: a mirror, a scope)
	local at, list = hg.viewAt or LocalPlayer():EyePos(), {}
	for _, rag in ipairs(hg.ragdolls or {}) do
		if IsValid(rag) then
			local ply = rag:GetNWEntity("ply")
			if IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == rag then
				if rag.hgPerfHid then
					rag.hgPerfHid = nil
					rag:SetNoDraw(false)
				end
			else
				list[#list + 1] = { rag, rag:GetPos():DistToSqr(at) }
			end
		end
	end
	if max > 0 and #list > max then
		table.sort(list, function(a, b) return a[2] < b[2] end)
	end
	P.hiding = false
	for i, e in ipairs(list) do
		local hide = max > 0 and i > max and e[2] > 660 * 660 -- never one that lies near you
		if hide then P.hiding = true end
		if hide and not e[1].hgPerfHid then
			e[1].hgPerfHid = true
			e[1]:SetNoDraw(true)
		elseif not hide and e[1].hgPerfHid then
			e[1].hgPerfHid = nil
			e[1]:SetNoDraw(false)
		end
	end
end)

-- What only turns up in the middle of a fight is loaded beforehand, one piece at a time:
-- the first head to come apart used to freeze the picture.
hook.Add("InitPostEntity", "hg_perf_preload", function()
	local dir = "models/mosi/fnv/props/gore/"
	local list = { "models/gleb/zcity/headboom.mdl", dir .. "meatbit01.mdl", dir .. "meatbit02.mdl", dir .. "meatbit03.mdl" }
	for i = 1, 5 do list[#list + 1] = "models/fractured/headboom_" .. i .. ".mdl" end
	list[#list + 1] = "models/fractured/waist_top.mdl"
	list[#list + 1] = "models/fractured/waist_legs.mdl"
	for _, mdl in ipairs({ "tourniquet_roll", "tourniquet_knot" }) do list[#list + 1] = "models/fractured/" .. mdl .. ".mdl" end
	for i = 1, 6 do list[#list + 1] = dir .. "gorehead0" .. i .. ".mdl" end
	for i, mdl in ipairs(list) do
		timer.Simple(5 + i * 0.4, function()
			local e = ClientsideModel(mdl, RENDERGROUP_OTHER)
			if IsValid(e) then e:SetNoDraw(true) SafeRemoveEntityDelayed(e, 1) end
		end)
	end
end)