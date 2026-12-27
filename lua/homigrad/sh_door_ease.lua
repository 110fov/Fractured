-- Easing a door open or shut: ALT + E.
--
-- The door is in your hand for as long as E is held. It gets going softly, follows how far
-- down you look (level = all the way open), can be taken back again, and stays where you let
-- go of it. One that stood open is eased shut; let go half way and it stays there.
-- Just a tap: it glides to where you looked by itself (or shut).
--
-- The engine still moves the door (so it is pushed, blocked, seen and heard like any other,
-- area portals and what the map hangs on it included). Only how fast it turns is decided
-- here, every tick, in place of one speed from the first moment to the last.

hg = hg or {}

if SERVER then
	local doors = {} -- door -> what is being done with it
	local REACH = 118 * 118
	local clamp, abs, max, min = math.Clamp, math.abs, math.max, math.min

	local function A(v) return v and Angle(v.x or v.p, v.y, v.z or v.r) or nil end
	local function Diff(a, b)
		return Angle(math.AngleDifference(a.p, b.p), math.AngleDifference(a.y, b.y), math.AngleDifference(a.r, b.r))
	end
	-- 0 shut 1 opening 2 open 3 closing
	local TOGGLE = { [0] = 2, [1] = 0, [2] = 1, [3] = 3 }
	local function State(door)
		if door:GetClass() == "prop_door_rotating" then return door:GetInternalVariable("m_eDoorState") or 0 end
		return TOGGLE[door:GetInternalVariable("m_toggle_state") or 1] or 0
	end
	local function Goal(door) return door:GetClass() == "prop_door_rotating" and "m_angGoal" or "m_vecFinalAngle" end
	-- (the engine takes angles only as a vector here)
	local function SetGoal(door, a) door:SetSaveValue(Goal(door), Vector(a.p, a.y, a.r)) end
	local function Closed(door)
		return A(door:GetClass() == "prop_door_rotating" and door:GetInternalVariable("m_angRotationClosed") or door:GetInternalVariable("m_vecAngle1"))
	end
	-- how far the angle has come, along the axis that turns most
	local function Along(door, closed, full)
		local d = Diff(door:GetLocalAngles(), closed)
		if abs(full.y) >= abs(full.p) and abs(full.y) >= abs(full.r) then return d.y / full.y end
		if abs(full.p) >= abs(full.r) then return d.p / full.p end
		return d.r / full.r
	end
	-- which way it stands open
	local function Full(door, closed)
		if door:GetClass() ~= "prop_door_rotating" then
			local open = A(door:GetInternalVariable("m_vecAngle2"))
			return open and Diff(open, closed)
		end
		local best, bestU
		for _, name in ipairs({ "m_angRotationOpenForward", "m_angRotationOpenBack" }) do
			local open = A(door:GetInternalVariable(name))
			if open then
				local full = Diff(open, closed)
				if abs(full.y) + abs(full.p) + abs(full.r) > 1 then
					local u = Along(door, closed, full)
					if not bestU or u > bestU then best, bestU = full, u end
				end
			end
		end
		return best
	end

	local function Together(door)
		local list, seen = {}, {}
		local function Add(e)
			if IsValid(e) and not seen[e] and e.SDOIsDoor and e:SDOIsDoor() then seen[e] = true list[#list + 1] = e end
		end
		Add(door)
		local master = door:GetInternalVariable("m_hMaster")
		if IsValid(master) then Add(master) end
		for _, e in ipairs(ents.FindByClass(door:GetClass())) do
			local m = e:GetInternalVariable("m_hMaster")
			if IsValid(m) and (m == door or m == master) then Add(e) end
		end
		local slave = door:GetInternalVariable("slavename")
		if slave and slave ~= "" then for _, e in ipairs(ents.FindByName(slave)) do Add(e) end end
		return list
	end

	local function Look(ply) return 1 - min(abs(ply:EyeAngles().p) / 60, 1) end

	local function Drop(door)
		local s = doors[door]
		doors[door] = nil
		if IsValid(door) and door.RestoreDoor then door:RestoreDoor() end
		if s and IsValid(s.ply) and s.ply:GetNWEntity("hgDoorHand") == door then s.ply:SetNWEntity("hgDoorHand", NULL) end
	end

	-- from StealthOpenDoor (sv_util.lua), the moment before the engine sets it going
	function hg.EaseDoor(ply, door, shut)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local closed = Closed(door)
		if not closed then return end
		doors[door] = { ply = ply, shut = shut, closed = closed, at = CurTime(), v = 0, goal = shut and 0 or max(Look(ply), 0.05), held = true, from = 0 }
		if not IsValid(ply:GetNWEntity("hgDoorHand")) then ply:SetNWEntity("hgDoorHand", door) end
	end

	-- a door that stands open
	function hg.EaseDoorShut(ply, door)
		local any
		for _, e in ipairs(Together(door)) do
			if not doors[e] and State(e) == 2 then
				any = true
				e:QuietDoor()
				hg.EaseDoor(ply, e, true)
				e:Fire("Close", "", 0, ply, ply)
			end
		end
		return any
	end
	function hg.DoorEased(door) return doors[door] ~= nil end
	-- taken hold of again while it is still gliding
	function hg.DoorRegrab(ply, door)
		local s = doors[door]
		if not s or s.held or s.ending or not s.going then return end
		for _, e in ipairs(Together(door)) do
			local o = doors[e]
			if o and not o.held and not o.ending then o.ply, o.held, o.at = ply, true, CurTime() - 0.3 end
		end
		if not IsValid(ply:GetNWEntity("hgDoorHand")) then ply:SetNWEntity("hgDoorHand", door) end
	end

	local function Step(door, s, dt, now)
		local ply = s.ply
		local state = State(door)
		if not s.going then
			-- (it did not give: locked, nailed shut)
			if state == (s.shut and 3 or 1) then
				local to = A(door:GetInternalVariable(Goal(door)))
				s.full = s.shut and Full(door, s.closed) or to and Diff(to, s.closed)
				if not s.full or abs(s.full.y) + abs(s.full.p) + abs(s.full.r) < 4 then Drop(door) return end
				s.going, s.u = true, Along(door, s.closed, s.full)
				s.from = s.u
				door:EmitSound("doors/door_latch1.wav", 48, math.random(104, 116), 0.16)
			elseif now - s.at > 0.35 then
				Drop(door)
			end
			return
		end
		if s.ending then
			if state == 0 or state == 2 or now - s.ending > 3 then Drop(door) end
			return
		end

		-- somebody else took it, or the map did
		if state == 0 then Drop(door) return end
		if state ~= (s.back and 1 or s.shut and 3 or 1) then
			if state == 2 or now - (s.turned or 0) > 0.3 then Drop(door) end
			return
		end

		local u = Along(door, s.closed, s.full)
		-- something stands in the way: no pushing on, no jump once it is gone
		if s.last and abs(s.v) > 0.05 and abs(u - s.last) < abs(s.v) * dt * 0.2 then s.v = s.v * 0.5 end
		s.last = u

		local fine = IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll) and not (ply.organism and ply.organism.otrub)
			and door:NearestPoint(ply:EyePos()):DistToSqr(ply:EyePos()) < REACH
		if s.held and not (fine and ply:KeyDown(IN_USE)) then
			s.held = false
			-- (a tap lets it go all the way)
			if now - s.at > 0.28 then
				s.goal = clamp(u + s.v * 0.16, 0, 1)
				if s.goal < 0.07 then s.goal = 0 end
			end
			if IsValid(ply) and ply:GetNWEntity("hgDoorHand") == door then ply:SetNWEntity("hgDoorHand", NULL) end
		elseif s.held and now - s.at > 0.28 then
			s.goal = s.shut and 0 or max(Look(ply), 0.03)
		end

		-- critically damped, with a soft start and no faster than somebody who is careful
		local w = 3.6
		local a = w * w * (s.goal - u) - 2 * w * s.v
		s.v = clamp(s.v + clamp(a, -2.4, 2.4) * dt, -0.62, 0.62)

		if abs(s.goal - u) < 0.006 and abs(s.v) < 0.03 and not s.held then
			if s.goal <= 0 then
				-- the last bit and the latch are the engine's
				if s.shut and not s.back then
					SetGoal(door, s.closed)
				else
					door:Fire("Close", "", 0.05, ply, ply)
				end
			elseif s.shut and not s.back then
				-- it was on its way shut, now it stays open
				s.back, s.turned = true, now
				door:Fire("Open", "", 0, ply, ply)
				return
			end
			if not (s.goal <= 0 and s.shut and not s.back) then SetGoal(door, door:GetLocalAngles()) end
			door:SetLocalAngularVelocity(angle_zero)
			door:SetSaveValue("m_flMoveDoneTime", (door:GetInternalVariable("m_flLocalTime") or 0) + 0.02)
			s.ending = now
			return
		end
		door:SetLocalAngularVelocity(Angle(s.full.p * s.v, s.full.y * s.v, s.full.r * s.v))
		door:SetSaveValue("m_flMoveDoneTime", (door:GetInternalVariable("m_flLocalTime") or 0) + 0.5)

		-- old hinges, when it is not quite careful enough
		if abs(s.v) > 0.34 and now > (s.creak or 0) then
			s.creak = now + math.Rand(0.9, 2.2)
			door:EmitSound("doors/door_squeek1.wav", 45, math.random(78, 96), 0.05 + 0.1 * abs(s.v))
		end
	end

	hook.Add("Tick", "hg_door_ease", function()
		if next(doors) == nil then return end
		local dt, now = engine.TickInterval(), CurTime()
		for door, s in pairs(doors) do
			if IsValid(door) then Step(door, s, dt, now) else doors[door] = nil end
		end
	end)
	hook.Add("PostCleanupMap", "hg_door_ease", function() table.Empty(doors) end)
	return
end

---------------------------------------------------------------------------
-- the hand on it
---------------------------------------------------------------------------
-- the edge of the leaf away from the hinge at the height of a handle, and the two sides of it
local function Leaf(door)
	local mins, maxs = door:OBBMins(), door:OBBMaxs()
	local wideY = maxs.y - mins.y > maxs.x - mins.x
	local far = wideY and (math.abs(maxs.y) > math.abs(mins.y) and maxs.y or mins.y) or (math.abs(maxs.x) > math.abs(mins.x) and maxs.x or mins.x)
	return wideY, far, mins, maxs
end

function hg.DoorHand(ply, ent, wpn)
	if ent ~= ply then return end
	local door = ply:GetNWEntity("hgDoorHand")
	local st = ply.hgDoorHand
	local now = CurTime()
	if IsValid(door) then
		if not st then st = { w = 0, at = now } ply.hgDoorHand = st end
		st.door = door
	elseif not st then
		return
	end
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at = now
	-- (out of reach it slips off, near enough it takes hold again)
	local hold = IsValid(door) and not st.far
	st.w = math.Approach(st.w, hold and 1 or 0, dt / (hold and 0.26 or 0.34))
	if not IsValid(st.door) or st.w <= 0 and not IsValid(door) then ply.hgDoorHand = nil return end
	door = st.door
	local H = hg.FracHands
	local fr = H and H.Frame(ply)
	if not fr or not hg.CanUseLeftHand(ply) then return end

	local wideY, far, mins, maxs = Leaf(door)
	local a = door:GetAngles()
	local thick = wideY and a:Forward() or a:Right()
	local flat = wideY and -a:Right() or a:Forward() -- (+y of an entity is to its left)
	local z = Lerp(0.47, mins.z, maxs.z)
	local handle = door:LookupBone("handle")
	local hm = handle and door:GetBoneMatrix(handle)
	local mid = hm and hm:GetTranslation() or door:LocalToWorld(wideY and Vector((mins.x + maxs.x) / 2, far * 0.9, z) or Vector(far * 0.9, (mins.y + maxs.y) / 2, z))
	-- the side they stand on
	local n = thick
	if (fr.mid - mid):Dot(n) < 0 then n = -n end
	local tip = flat * (far >= 0 and 1 or -1) -- towards the free edge
	local away = (mid - fr.L):Length()
	st.far = away > (st.far and 31 or 34)
	if st.w <= 0 then return end
	-- round the handle, knuckles up, the back of the hand to themselves
	local into = -n
	local along = tip:Dot(fr.right) > 0 and tip or -tip
	local at = mid + n * 2.4 - vector_up * 0.4
	-- (the left hand's fingers go to its right)
	local ang = H.PalmAngle((along * 0.85 + vector_up * 0.35):GetNormalized(), into)
	local pos = H.Reach(fr, "L", H.WristFor(at, ang), 22)
	local w = H.Ease(st.w)
	ply.lerp_lh = 1
	local pole = fr.L - fr.right * 5 - fr.up * 9 + fr.fwd
	H.Pole(ply, "L", pole, w)
	ang = H.Bend((pos - H.Elbow(ply, fr.L, pole, pos)):GetNormalized(), ang, 55, 35)
	H.Place(ply, wpn, "L", pos, ang, w)
	H.Fingers(ply, "L", { -28, -46, -30, w = w, tuck = 0.5 })
end