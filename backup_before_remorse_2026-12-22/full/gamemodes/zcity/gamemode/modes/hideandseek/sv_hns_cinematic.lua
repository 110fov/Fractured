local MODE = MODE

util.AddNetworkString("hns_cine") -- s->c: kind, start, length, walk end, yaw, leader, focus point, rows, grouped

local HULL_MIN, HULL_MAX = Vector(-16, -16, 0), Vector(16, 16, 72)
local ROW, SIDE = 62, 56 -- between the rows / between shoulders
local WALK_MAX = 460

local function NotPlayer(ent)
	return not (ent:IsPlayer() or ent:IsWeapon() or ent:IsRagdoll())
end

-- the floor under a spot, if a player fits on it
local function Floor(pos)
	local tr = util.TraceHull({
		start = pos + Vector(0, 0, 20), endpos = pos - Vector(0, 0, 70),
		mins = HULL_MIN, maxs = HULL_MAX, mask = MASK_PLAYERSOLID, filter = NotPlayer,
	})
	if tr.StartSolid or not tr.Hit then return end
	return tr.HitPos + Vector(0, 0, 1)
end

local function Clear(from, to)
	return not util.TraceLine({ start = from, endpos = to, mask = MASK_PLAYERSOLID, filter = NotPlayer }).Hit
end

-- a triangle pointing along yaw: 1 in front, 2 behind, 3 behind them...
-- spots nobody fits on are skipped, so in a tight place the rows just run on
local function Formation(center, yaw, count)
	local base = Floor(center)
	if not base then return {}, 0, 0 end
	local fwd, right = Angle(0, yaw, 0):Forward(), Angle(0, yaw, 0):Right()
	local slots, rows = {}, 0
	local chest = Vector(0, 0, 50)
	for r = 0, 9 do
		for i = 0, r do
			if #slots >= count then break end
			local at = r == 0 and base or Floor(base - fwd * ROW * r + right * (i - r / 2) * SIDE)
			if at and math.abs(at.z - base.z) < 50 and (r == 0 or Clear(base + chest, at + chest)) then
				slots[#slots + 1] = at
				rows = r
			end
		end
	end

	-- open, walkable ground ahead
	local ahead = 0
	local z = base.z
	for d = 40, WALK_MAX, 60 do
		local at = base + fwd * d
		at.z = z
		local floor = Floor(at)
		if not floor or math.abs(floor.z - z) > 40 or not Clear(base + chest, floor + chest) then break end
		z = floor.z
		ahead = d
	end
	return slots, ahead, rows
end

-- the spawns placed for this side with the point editor, shuffled: {pos, ang}
-- lead: the lead seeker's own points
local function EditorPoints(kind, lead)
	local group = kind ~= MODE.HNS_CINE_SEEKER and "HNS_HIDERS" or lead and "HNS_LEAD_SEEKER" or "HNS_SEEKERS"
	local points = zb.GetMapPoints(group)
	local list = {}
	for _, p in ipairs(points or {}) do
		if istable(p) and isvector(p.pos) then list[#list + 1] = p end
	end
	table.Shuffle(list)
	return list
end

-- on a placed point the group faces the way the point does, as long as they fit
-- like that. The first point with room for everybody is taken, so with several
-- points it is a different one each round.
local function FindPlacedSpot(points, count)
	local best
	for _, p in ipairs(points) do
		local base = isangle(p.ang) and p.ang.y or 0
		for k = 0, 7 do
			local yaw = math.NormalizeAngle(base + k * 45)
			local slots, ahead, rows = Formation(p.pos, yaw, count)
			if #slots > 0 and (not best or #slots > #best.slots) then
				best = { slots = slots, ahead = ahead, yaw = yaw, rows = rows }
			end
			if best and #best.slots >= count then return best end
		end
	end
	return best
end

-- put one player on a spawn of their side, next to whoever already stands there
function MODE.HNSPlace(ply, kind)
	local points = EditorPoints(kind, ply.hnsLead)
	if #points == 0 and ply.hnsLead then points = EditorPoints(kind) end
	if #points == 0 then
		if ply.GetRandomSpawn then ply:GetRandomSpawn() end
		return
	end

	for _, p in ipairs(points) do
		local yaw = isangle(p.ang) and p.ang.y or 0
		for _, slot in ipairs((Formation(p.pos, yaw, 24))) do
			local free = true
			for _, other in player.Iterator() do
				if other ~= ply and other:Alive() and other:GetPos():DistToSqr(slot) < 40 * 40 then free = false break end
			end
			if free then
				ply:SetPos(slot)
				ply:SetEyeAngles(Angle(0, yaw, 0))
				return
			end
		end
	end

	-- every point is full or too tight: on the point itself all the same
	ply:SetPos(points[1].pos + Vector(0, 0, 1))
end

-- the best of a few spawns and eight directions
local function FindPlace(spots, count)
	local best
	for _, pos in ipairs(spots) do
		local sky = util.TraceLine({ start = pos + Vector(0, 0, 60), endpos = pos + Vector(0, 0, 1700), mask = MASK_SOLID_BRUSHONLY }).Fraction
		for k = 0, 7 do
			local yaw = k * 45
			local slots, ahead, rows = Formation(pos, yaw, count)
			if #slots > 0 then
				local score = #slots / count * 1000 + ahead * 1.2 + sky * 350
				if not best or score > best.score then
					best = { score = score, slots = slots, ahead = ahead, yaw = yaw, rows = rows }
				end
			end
		end
	end
	return best
end

local function Spots()
	local list, seen = {}, {}
	for _ = 1, 10 do
		local pos = zb.GetRandomSpawn and zb:GetRandomSpawn()
		if isvector(pos) then
			local key = tostring(pos)
			if not seen[key] then
				seen[key] = true
				list[#list + 1] = pos
			end
		end
	end
	return list
end

-- players: alive and already spawned; the first one leads. Returns how long it
-- takes (0 = intros are off, everybody simply stays where they are).
function MODE:StageCine(kind, players)
	if not MODE.HNSCineCvar:GetBool() or #players == 0 then return 0 end
	local K = MODE.HNS_CINE[kind]
	-- the lead seeker (first in the list) has a spot of their own on this map:
	-- they get their own camera, the others form up without them
	local solo = kind == MODE.HNS_CINE_SEEKER and FindPlacedSpot(EditorPoints(kind, true), 1) or nil
	local skip = solo and 1 or 0
	local count = #players - skip

	local points = EditorPoints(kind)
	local place
	if count > 0 then
		if #points > 0 then place = FindPlacedSpot(points, count) else place = FindPlace(Spots(), count) end
	end
	local now = CurTime()
	local leader = players[1 + skip]

	-- all seekers watch the lead seeker, wherever they stand themselves
	local star = kind == MODE.HNS_CINE_SEEKER and (solo or (place and place.slots[1] and place)) or nil

	for i, ply in ipairs(players) do
		local slot = place and place.slots[i - skip]
		local yaw, ahead, rows, focus, lead = 0, 0, 0, nil, leader
		if solo and i == 1 then
			yaw, ahead, rows = solo.yaw, solo.ahead, solo.rows
			focus, lead = solo.slots[1], ply
			ply:SetPos(focus)
		elseif slot then
			yaw, ahead, rows = place.yaw, place.ahead, place.rows
			ply:SetPos(slot)
			focus = place.slots[1]
		else
			-- no room in the group: this one keeps their own spawn, and their
			-- camera comes down on them alone
			local own = FindPlace({ ply:GetPos() }, 1)
			if own then
				yaw, ahead = own.yaw, own.ahead
			else
				yaw = ply:EyeAngles().y
			end
			focus, lead = ply:GetPos(), ply
		end
		ply:SetLocalVelocity(vector_origin)
		ply:SetEyeAngles(Angle(0, yaw, 0))

		local walk = 0
		if kind == MODE.HNS_CINE_HIDER then
			walk = now + math.min(K.len, ahead / math.max(ply:GetWalkSpeed(), 50))
		end
		local camYaw = yaw
		if star then
			camYaw, lead, focus = star.yaw, players[1], star.slots[1]
			rows = solo and 0 or star.rows
		end
		ply.hnsCineUntil = now + K.len
		ply.hnsCineFocus = focus
		ply:SetNWFloat("hns_cine_yaw", yaw)
		ply:SetNWFloat("hns_cine_walk", walk)
		ply:SetNWFloat("hns_cine_until", now + K.len)

		if not ply:IsBot() then
			net.Start("hns_cine")
				net.WriteUInt(kind, 1)
				net.WriteFloat(now)
				net.WriteFloat(K.len)
				net.WriteFloat(walk)
				net.WriteFloat(yaw)
				net.WriteEntity(lead)
				net.WriteVector(focus)
				net.WriteUInt(rows, 4)
				net.WriteFloat(camYaw)
				net.WriteUInt(kind == MODE.HNS_CINE_HIDER and 0 or (i == 1 and 2 or 1), 2) -- hider, seeker, lead seeker
			net.Send(ply)
		end
	end
	print(string.format("[hideandseek] camera intro: %s, %d player(s), %d in formation", kind == MODE.HNS_CINE_SEEKER and "seekers" or "hiders", #players, place and #place.slots or 0))
	return K.len
end

-- the lead seeker can stand far away from the others: send them along anyway
hook.Add("SetupPlayerVisibility", "HNS_Cine", function(ply)
	if (ply.hnsCineUntil or 0) > CurTime() and ply.hnsCineFocus then AddOriginToPVS(ply.hnsCineFocus + Vector(0, 0, 60)) end
end)

function MODE:StopCine()
	for _, ply in player.Iterator() do
		if ply.hnsCineUntil then
			ply.hnsCineUntil = nil
			ply:SetNWFloat("hns_cine_until", 0)
		end
	end
end

-- hns_cine_test [seeker|hider]: play it now for everyone alive, you in front
-- (moves people into the formation; works in any mode, with bots too)
concommand.Add("hns_cine_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local list = {}
	if IsValid(ply) and ply:Alive() then list[1] = ply end
	for _, p in player.Iterator() do
		if p ~= ply and p:Alive() then list[#list + 1] = p end
	end
	if #list == 0 then print("[hideandseek] nobody is alive") return end
	if MODE:StageCine(args[1] == "hider" and MODE.HNS_CINE_HIDER or MODE.HNS_CINE_SEEKER, list) == 0 then
		print("[hideandseek] camera intros are off (hg_hns_cinematics 0)")
	end
end)
