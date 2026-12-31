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

local cvCrowd = CreateClientConVar("hg_perf_crowd", "10", true, false, "With more people than this in the picture, those further than 300 units away get a new pose every second frame (0 = never)", 0, 64)

local FrameNumber = FrameNumber
local ENT = FindMetaTable("Entity")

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
-- Several per body: your own one moves another way in a mirror, and in its shadow. There was one place for
-- all of them, so with water or a mirror in the picture every pass threw away the pose of the one before,
-- and everybody was worked out from the start each time. Other people look the same from everywhere: one for all.
local function Slot(ent, ply)
	local lp = LocalPlayer()
	if ply == lp or ent == lp or IsValid(lp) and ply == lp:GetNWEntity("spect") then
		return (hg.InShadowPass and 2 or 1) + (hg.OtherEye and 2 or 0)
	end
	-- (faces that melt are only for your own eyes: cl_overdose_pose.lua)
	return hg.InShadowPass and hg.Overdose and (hg.Overdose.Sight or 0) > 0.02 and 2 or 1
end
function P.GetPose(ent, slot)
	local pose = poses[ent] and poses[ent][slot or 1]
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
	if ent ~= ply or not pose.pos or ply == LocalPlayer() then return false end
	local old = frame - pose.frame
	if old < 1 or old > 2 then return false end
	local pos = ent:GetPos()
	local far = pos:DistToSqr(hg.viewAt or EyePos())
	if d <= 0 or far < d * d then
		-- a crowd: half of them in this frame, the other half in the next
		local crowd = cvCrowd:GetInt()
		if crowd <= 0 or old > 1 or far < 90000 or #(hg.seenents or {}) <= crowd or (frame + ent:EntIndex()) % 2 == 0 then return false end
	end
	local move = pos - pose.pos
	if move:LengthSqr() > 900 or math.abs(math.AngleDifference(ent:GetRenderAngles().y, pose.yaw)) > 3 then return false end
	SLIDE:SetTranslation(move)
	local bones, count, set = pose.bones, pose.count, ENT.SetBoneMatrix
	for i = 0, count do
		local m = bones[i]
		if m then set(ent, i, SLIDE * m) end
	end
	return true
end

-- true: the pose of this frame is on the body again
function P.Reuse(ent, ply)
	if not cvReuse:GetBool() then return false end
	local pose = P.GetPose(ent, Slot(ent, ply))
	if not pose or pose.ply ~= ply then return false end
	if pose.frame ~= frame then return Far(ent, ply, pose) end
	local bones, count, set = pose.bones, pose.count, ENT.SetBoneMatrix
	for i = 0, count do
		local m = bones[i]
		if m then set(ent, i, m) end
	end
	SetLegacy(ply, pose)
	return true
end

function P.Store(ent, ply)
	if not cvReuse:GetBool() then return end
	local all, slot = poses[ent], Slot(ent, ply)
	if not all then all = {} poses[ent] = all end
	local pose = all[slot]
	if not pose then pose = {} all[slot] = pose end
	local bones = pose.bones or {}
	pose.bones = bones
	local n = ent:GetBoneCount() - 1
	pose.model = ent:GetModel()
	for i = n + 1, pose.count or -1 do bones[i] = nil end
	local get = ENT.GetBoneMatrix
	for i = 0, n do bones[i] = get(ent, i) end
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
	if max <= 0 and not P.hiding or not IsValid(LocalPlayer()) then return end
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

-- What you can't see is not worked out or drawn. The game itself leaves out whoever is outside
-- the picture; somebody behind a wall it draws in full, hands, clothes, wounds and all. Here a few
-- lines go from your eye to the body: when the map itself is in the way of every one of them it is
-- hidden. The lines reach out round the body and ahead of where it runs, so it is back before it shows.
local cvWalls = CreateClientConVar("hg_perf_walls", "1", true, false, "Don't draw people and bodies behind walls", 0, 1)
local cvUnseen = CreateClientConVar("hg_perf_unseen", "1", true, false, "Faces and eyes of people outside the picture rest", 0, 1)
local wallTr, wallOut = { mask = MASK_OPAQUE }, {}
wallTr.output = wallOut
local AROUND = { { 0, 0 }, { 0, 30 }, { 0, -30 }, { 34, 8 }, { -34, 8 }, { 34, -28 }, { -34, -28 }, { 0, 52 } }

-- is the map itself between these two?
local function Shut(from, to)
	wallTr.start, wallTr.endpos = from, to
	util.TraceLine(wallTr)
	return wallOut.HitWorld and wallOut.HitTexture ~= "**studio**"
end

local function Behind(ent, eye, soon)
	wallTr.filter = LocalPlayer()
	-- as they stand there now, from where you look now
	local mid = ent:WorldSpaceCenter()
	if not Shut(eye, mid) then return false end
	if not Shut(eye, ent:IsPlayer() and ent:EyePos() or mid + Vector(0, 0, 14)) then return false end
	-- and a moment on, for both of you
	eye = soon
	local at = mid + ent:GetVelocity() * 0.12
	local dx, dy = at.x - eye.x, at.y - eye.y
	local far = math.sqrt(dx * dx + dy * dy)
	if far < 150 then return false end
	local rx, ry = -dy / far, dx / far
	-- (the line that was free the last time first: one is enough for most)
	local first = ent.hgWallRay or 1
	for i = 0, #AROUND - 1 do
		local k = (first + i - 1) % #AROUND + 1
		local o = AROUND[k]
		if not Shut(eye, Vector(at.x + rx * o[1], at.y + ry * o[1], at.z + o[2])) then ent.hgWallRay = k return false end
	end
	return true
end

hook.Add("Think", "hg_perf_walls", function()
	local eye, now = hg.viewAt, RealTime()
	if not cvWalls:GetBool() or not eye then
		if P.walls then
			P.walls = false
			for _, e in ipairs(ents.GetAll()) do e.hgWall = nil end
		end
		return
	end
	P.walls = true
	-- (the eye of the picture before: where it will be in this one)
	local was, soon = P.wallEye, eye
	if was and was:DistToSqr(eye) < 200 * 200 then soon = eye + (eye - was) * 1.5 end
	P.wallEye = Vector(eye)
	local lp = LocalPlayer()
	local own = IsValid(lp) and lp.FakeRagdoll
	for _, ent in ipairs(hg.seenents or {}) do
		if IsValid(ent) and ent ~= lp and ent ~= own and now >= (ent.hgWallNext or 0) then
			local hid = Behind(ent, eye, soon) or nil
			ent.hgWall = hid
			-- somebody hidden is looked at in every picture, somebody in view has time
			ent.hgWallNext = now + (hid and 0 or 0.2 + (ent:EntIndex() % 8) * 0.01)
		end
	end
end)

-- hg.renderOverride asks this. Not for mirrors and cameras, and not while a glow is drawn round it
function P.Skip(ent)
	return ent.hgWall and RealTime() - (ent.hgWallNext or 0) < 0.25 and not hg.OtherEye and not IsValid(halo.RenderedEntity())
end

-- is anybody going to see this face?
function P.Unseen(ent)
	return cvUnseen:GetBool() and (ent.NotSeen or ent.hgWall) and true or false
end

-- Reflections. Water anywhere in view had everybody drawn a second time, face, clothes, wounds and all,
-- though most of them stand where the water can't show them. For a body the spot on the surface is worked
-- out where its reflection would be: no water there, then it is not drawn for it.
local cvReflect = CreateClientConVar("hg_perf_reflect", "1", true, false, "Water only reflects people it can really show", 0, 1)
local wetOut = {}
local wetTr = { mask = MASK_WATER, output = wetOut }
local ACROSS, UP = { 0, -45, 45 }, { 0, -40, 48 }

local function OnWater()
	local rt = render.GetRenderTarget()
	return rt and rt:GetName() == "_rt_waterreflection"
end

local function Shows(ent, eye, wz)
	local above = eye.z - wz
	if above <= 1 then return true end
	local mid = ent:WorldSpaceCenter()
	local dx, dy = mid.x - eye.x, mid.y - eye.y
	local far = math.sqrt(dx * dx + dy * dy)
	if far < 120 then return true end
	local rx, ry = -dy / far, dx / far
	for i = 1, 3 do
		local high = mid.z + UP[i] - wz
		if high < 0 then return true end -- (stands in it)
		local t = above / (above + high)
		for k = 1, 3 do
			local x, y = eye.x + (dx + rx * ACROSS[k]) * t, eye.y + (dy + ry * ACROSS[k]) * t
			wetTr.start, wetTr.endpos = Vector(x, y, wz + 6), Vector(x, y, wz - 6)
			util.TraceLine(wetTr)
			if wetOut.Hit then return true end
		end
	end
	return false
end

-- asked by hg.renderOverride (sh_utility.lua) for every picture that is not taken from your own eyes
function P.NotReflected(ent)
	local eye = hg.viewAt
	if not eye or not cvReflect:GetBool() or not OnWater() then return false end
	local now = RealTime()
	if now >= (ent.hgWetNext or 0) then
		-- (the picture on the water is taken from as far below the surface as you are above it)
		ent.hgWet = Shows(ent, eye, (eye.z + EyePos().z) / 2)
		ent.hgWetNext = now + (ent.hgWet and 0.4 or 0.1)
	end
	return not ent.hgWet
end

-- Guns and melee weapons lying on the floor. Each was put together again for every picture (its place,
-- its bones, every attachment), and once more for the reflection in water. One that lies still keeps
-- what was worked out for it and is only drawn; twice a second it is looked at in full.
local cvLoose = CreateClientConVar("hg_perf_loose", "1", true, false, "Weapons lying still on the floor are not put together again for every picture", 0, 1)
local L = {}
hg.Loose = L

-- drawn from what is kept? S is its table
function L.Draw(wep, S)
	if not S.hgRestTill then return false end
	if RealTime() > S.hgRestTill or not IsValid(S.hgRestModel) or wep:GetPos() ~= S.hgRestPos or wep:GetAngles() ~= S.hgRestAng or not cvLoose:GetBool() then
		S.hgRestTill = nil
		return false
	end
	if OnWater() then return true end -- (little things on the floor are left out of the reflection)
	S.hgRestModel:DrawModel()
	if hg.DrawWeaponBlood then hg.DrawWeaponBlood(wep, S.hgRestModel) end
	local atts = S.hgRestAtts
	if atts == true then
		wep:DrawAttachments()
	elseif atts then
		for i = 1, #atts do
			if IsValid(atts[i]) then atts[i]:DrawModel() end
		end
	end
	return true
end

-- it was just drawn in full, with this model: can that be kept?
function L.Keep(wep, S, model, atts)
	local pos, ang = wep:GetPos(), wep:GetAngles()
	local still = S.hgRestPos == pos and S.hgRestAng == ang
	S.hgRestPos, S.hgRestAng = pos, ang
	if not still or not IsValid(model) or not cvLoose:GetBool() then return end
	-- (a melee weapon only moves in the hand, whatever its clock says)
	-- ("idle" is a single picture)
	if wep.ishgweapon and (S.seq ~= "idle" and ((S.animtime or 0) > CurTime() or S.cycling) or S.callback or (S.dmgStack2 or 0) > 0.5 or S.hgInspectFlashStart or S.GetDebug) then return end
	S.hgRestModel, S.hgRestAtts = model, atts
	-- (not all of them in the same picture)
	S.hgRestTill = RealTime() + 0.4 + (wep:EntIndex() % 16) * 0.015
end

-- the attachments of a gun: a list when they only have to be drawn, true when they do more (lasers, lamps, sights)
function L.Attachments(gun, S)
	if not S.attachments or not S.modelAtt then return true end
	local list
	for plc, att in pairs(S.attachments) do
		local data = hg.attachments[plc] and hg.attachments[plc][att[1]]
		if data and gun:HasAttachment(plc, att[1]) then
			if data.drawFunction or data.transformFunction or data.holotex or data.mount or data.laser then return true end
			local model = S.modelAtt[plc]
			if IsValid(model) and not data.norenderWhenDrop then
				list = list or {}
				list[#list + 1] = model
			end
		end
	end
	return list
end
