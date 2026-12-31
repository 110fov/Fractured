-- Strange. It says Homicide, and nobody has a gun, a knife or a job. Nothing is wrong at first.
--   what only you see and hear, and what comes after three dead bodies: homigrad/sv_frac_mind.lua
--   here: now and then a door opens by itself, and now and then somebody is taken away. Something
--   that is not there has them by the leg; they are cut up where nobody can see it, and there is
--   nothing to be found afterwards.
local MODE = MODE
MODE.name = "strange"
MODE.PrintName = "Strange"

MODE.start_time = 1
MODE.end_time = 7
MODE.ROUND_TIME = 600
MODE.randomSpawns = true
MODE.shouldfreeze = false
MODE.PoliceAllowed = false
MODE.OverrideSpawn = false
MODE.LootSpawn = true
MODE.LootOnTime = true
MODE.LootDivTime = 200
MODE.GuiltDisabled = true
MODE.Chance = 0.01
-- (data/zbattle/modeschances.json still remembers the 0.04 it had before)
if zb.ModesChances and math.abs((tonumber(zb.ModesChances.strange) or 0) - 0.04) < 0.0001 then zb.ModesChances.strange = MODE.Chance end

util.AddNetworkString("strange_start")

local rand, random, UP = math.Rand, math.random, Vector(0, 0, 1)
local FIRST, NEXT = { 80, 150 }, { 90, 170 } -- seconds until the first one is taken, and between them
local DOOR = { 25, 70 }
local PULL = 250 -- how fast they are dragged

local function On() local r = CurrentRound and CurrentRound() return istable(r) and r.name == "strange" end

---------------------------------------------------------------------------
-- taken away
---------------------------------------------------------------------------
local taken = {}
local Pieces

local function Living(but)
	local list = {}
	for _, p in player.Iterator() do if p ~= but and p:Alive() and p:Team() ~= TEAM_SPECTATOR then list[#list + 1] = p end end
	return list
end

-- is somebody (but not them) looking at this place
local function Watched(pos, who)
	for _, p in ipairs(Living(who)) do
		local eye = p:EyePos()
		local to = pos - eye
		if to:LengthSqr() < 2500 * 2500 and to:GetNormalized():Dot(p:GetAimVector()) > 0.35
			and not util.TraceLine({ start = eye, endpos = pos, filter = p, mask = MASK_OPAQUE }).Hit then return true end
	end
	return false
end

-- how far it is to whoever is nearest, and whether any of them could see it from where they stand
local function Lonely(pos, who)
	local near, seen = 3000, false
	for _, p in ipairs(Living(who)) do
		near = math.min(near, p:GetPos():Distance(pos))
		if not seen and not util.TraceLine({ start = p:EyePos(), endpos = pos, filter = p, mask = MASK_OPAQUE }).Hit then seen = true end
	end
	return near - (seen and 1500 or 0)
end

-- the way to somewhere nobody is: over the navigation mesh, else by feeling along the walls
local function Way(from, who)
	local start = navmesh.IsLoaded() and navmesh.GetNearestNavArea(from, false, 400, false, true)
	if IsValid(start) then
		local came, line, n = { [start] = false }, { start }, 1
		local dist = { [start] = 0 }
		local best, score
		local i = 1
		while i <= n and i <= 350 do
			local area = line[i]
			i = i + 1
			local d = dist[area]
			if d > 500 and i % 3 == 0 then
				local s = Lonely(area:GetCenter() + UP * 30, who) - math.abs(d - 1300) * 0.4
				if not score or s > score then best, score = area, s end
			end
			for _, to in ipairs(d < 2600 and area:GetAdjacentAreas() or {}) do
				-- (nothing is dragged up a ledge)
				if came[to] == nil and to:GetCenter().z - area:GetCenter().z < 60 then
					came[to], dist[to] = area, d + area:GetCenter():Distance(to:GetCenter())
					n = n + 1
					line[n] = to
				end
			end
		end
		if best then
			local path = {}
			while best do
				table.insert(path, 1, best:GetCenter() + UP * 14)
				best = came[best]
			end
			table.remove(path, 1)
			return path
		end
	end
	local best, score
	for turn = 0, 11 do
		local path, at, yaw = {}, from + UP * 20, turn * 30
		for _ = 1, 6 do
			local go, much
			for _, a in ipairs({ 0, 35, -35, 75, -75 }) do
				local tr = util.TraceHull({ start = at, endpos = at + Angle(0, yaw + a, 0):Forward() * 240, mins = Vector(-10, -10, -6), maxs = Vector(10, 10, 10), mask = MASK_SOLID_BRUSHONLY })
				if not much or tr.Fraction > much + 0.15 then go, much, yaw = tr.HitPos - tr.Normal * 12, tr.Fraction, yaw + a end
				if tr.Fraction > 0.95 then break end
			end
			at = go
			local floor = util.TraceLine({ start = at, endpos = at - UP * 220, mask = MASK_SOLID_BRUSHONLY })
			if floor.Hit then at = floor.HitPos + UP * 16 end
			path[#path + 1] = at
		end
		local s = Lonely(at, who) + math.min(at:Distance(from), 900) * 0.6
		if not score or s > score then best, score = path, s end
	end
	return best
end

local function BodyOf(ply) return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or not ply:Alive() and ply:GetNWEntity("RagdollDeath") or NULL end
local function PhysOf(rag, ...)
	for _, name in ipairs({ ... }) do
		local b = rag:LookupBone("ValveBiped.Bip01_" .. name)
		local i = b and rag:TranslateBoneToPhysBone(b) or -1
		local p = i >= 0 and rag:GetPhysicsObjectNum(i)
		if IsValid(p) then return p, i end
	end
end

local function Scream(ply, rag, first)
	local org = ply.organism
	if not ply:Alive() or org and org.otrub then return end
	local voice = "vo/npc/" .. (ThatPlyIsFemale and ThatPlyIsFemale(ply) and "female01/" or "male01/")
	rag:EmitSound(voice .. (first and "startle0" .. random(2) or "help01") .. ".wav", 88, random(100, 112), 1, CHAN_VOICE)
end

local function LetGo(ply)
	local s = taken[ply]
	taken[ply] = nil
	if s and IsValid(s.weld) then s.weld:Remove() end
	if IsValid(ply) then ply:SetNWBool("BeingDragged", false) end
	return s
end

-- keep: only dragged somewhere and left there. dest: where to. pin: against the nearest wall
local function Take(ply, keep, dest, pin)
	if not IsValid(ply) or not ply:Alive() or taken[ply] then return false end
	local s = { keep = keep, at = CurTime(), pin = pin, moved = CurTime(), dest = dest }
	taken[ply] = s
	ply:SetNWBool("BeingDragged", true) -- (they cannot get up while it has them)
	if not IsValid(ply.FakeRagdoll) then hg.Fake(ply, nil, true, true) end
	return true
end

local function Begin(ply, s, rag)
	s.rag = rag
	s.phys, s.bone = PhysOf(rag, unpack(s.pin and { "Spine2", "Spine1", "Pelvis" } or random(2) == 1 and { "R_Foot", "R_Calf", "L_Calf" } or { "L_Foot", "L_Calf", "R_Calf" }))
	s.hips = PhysOf(rag, "Pelvis", "Spine")
	if not s.phys then return false end
	local from = s.phys:GetPos()
	if s.pin then
		local wall
		for a = 0, 330, 30 do
			local tr = util.TraceLine({ start = from, endpos = from + Angle(0, a, 0):Forward() * 700, mask = MASK_SOLID_BRUSHONLY })
			if tr.Hit and not tr.HitSky and math.abs(tr.HitNormal.z) < 0.3 and (not wall or tr.Fraction < wall.Fraction) then wall = tr end
		end
		if not wall then return false end
		s.path = { wall.HitPos + wall.HitNormal * 5 + UP * 44 }
	else
		s.path = s.dest and { s.dest } or Way(from, ply)
	end
	s.last = from
	Scream(ply, rag, true)
	return s.path and #s.path > 0
end

local function Arrived(ply, s)
	if s.pin and not s.held then
		-- on the wall. It holds them there for a moment
		s.held = CurTime() + (s.keep and 6 or 1.5)
		s.weld = constraint.Weld(s.rag, game.GetWorld(), s.bone, 0, 0, false, false)
		s.rag:EmitSound("physics/body/body_medium_impact_hard" .. random(1, 6) .. ".wav", 85, 80)
		return
	end
	LetGo(ply)
	if not s.keep then Pieces(ply) end
end

hook.Add("Think", "strange_taken", function()
	if next(taken) == nil then return end
	local now, dt = CurTime(), FrameTime()
	for ply, s in pairs(taken) do
		if not IsValid(ply) then taken[ply] = nil continue end
		local rag = BodyOf(ply)
		if not IsValid(rag) then
			if now - s.at > 1.5 then LetGo(ply) end
			continue
		end
		if s.rag ~= rag and not Begin(ply, s, rag) then LetGo(ply) continue end
		-- (a push makes people stagger and keep their feet. With something pulling at their leg nobody does)
		if hg.IsStumbling and hg.IsStumbling(ply) then hg.StopRagdollStumble(rag, "dragged away") end
		if s.held then
			if now > s.held then Arrived(ply, s) end
			continue
		end
		local at = s.phys:GetPos()
		local to = s.path[1] - at
		if to:Length2DSqr() < 45 * 45 and math.abs(to.z) < 70 or s.pin and to:LengthSqr() < 20 * 20 then
			table.remove(s.path, 1)
			s.moved = now
			if #s.path == 0 then Arrived(ply, s) end
			continue
		end
		to:Normalize()
		-- it starts with a jerk
		local fast = PULL * (now - s.at < 0.7 and 1.9 or 1) * (0.85 + 0.15 * math.sin(now * 5))
		s.phys:Wake()
		s.phys:SetVelocity(LerpVector(math.min(dt * 12, 1), s.phys:GetVelocity(), to * fast + UP * 24))
		-- (one foot alone does not move a whole body over the ground: the rest of it slides along behind)
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local p = rag:GetPhysicsObjectNum(i)
			local name = IsValid(p) and p ~= s.phys and (rag:GetBoneName(rag:TranslatePhysBoneToBone(i)) or "")
			if name then
				-- (the legs lead and the arms hang back)
				local arm = name:find("Arm") or name:find("arm") or name:find("Hand")
				local leg = name:find("Thigh") or name:find("Calf") or name:find("Foot")
				local v = p:GetVelocity()
				local add = (to * fast * (leg and 1 or arm and 0.8 or 0.92) - v) * math.min(dt * (arm and 4 or p == s.hips and 12 or 8), 1)
				if to.z < 0.3 and not s.pin then add.z = 0 end
				p:Wake()
				p:AddVelocity(add)
			end
		end
		if now > (s.look or 0) then
			s.look = now + 0.3
			for _, e in ipairs(ents.FindInSphere(at + to * 40, 60)) do
				local c = e:GetClass()
				if c == "prop_door_rotating" or c == "func_door_rotating" or c == "func_door" then e:Fire("Unlock") e:Fire("Open") end
			end
			if at:DistToSqr(s.last) > 18 * 18 then s.last, s.moved = at, now end
		end
		if now > (s.voice or now + 1) then Scream(ply, rag) end
		if now > (s.voice or 0) then s.voice = now + rand(2.2, 3.6) end
		-- caught on something: try the next stretch, and the end of it is where they are
		if now - s.moved > 1.4 then
			s.moved = now
			table.remove(s.path, 1)
			if #s.path == 0 then Arrived(ply, s) continue end
		end
		if now - s.at > 22 then Arrived(ply, s) end
	end
end)

-- nothing they do helps
hook.Add("CanControlFake", "strange_taken", function(ply) if taken[ply] then return false end end)
hook.Add("Should Fake Up", "strange_taken", function(ply) if taken[ply] then return false end end)

-- cut up into little pieces by something that is not there. It can be heard a long way; there is
-- nothing to be found afterwards but blood
function Pieces(ply)
    if not IsValid(ply) then return end
    local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
    local at = IsValid(body) and body:WorldSpaceCenter() or ply:WorldSpaceCenter()
    if ply:Alive() then ply:Kill() end
    local rag
    local function Rag()
        if IsValid(rag) then return rag end
        rag = IsValid(ply) and (IsValid(ply:GetNWEntity("RagdollDeath")) and ply:GetNWEntity("RagdollDeath") or ply:GetRagdollEntity()) or nil
        if not IsValid(rag) and IsValid(body) and body:IsRagdoll() then rag = body end
        return rag
    end
    local voice = "vo/npc/" .. (ThatPlyIsFemale and ThatPlyIsFemale(ply) and "female01/" or "male01/")
    for i = 0, 9 do
        timer.Simple(0.15 + i * math.Rand(0.24, 0.34), function()
            if i % 3 == 0 and i < 8 then sound.Play(voice .. "pain0" .. math.random(7, 9) .. ".wav", at, 98, math.random(104, 118), 1) end
            local r = Rag()
            if IsValid(r) then at = r:WorldSpaceCenter() end
            sound.Play(i % 3 == 0 and "ambient/machines/slicer" .. math.random(1, 4) .. ".wav" or "physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", at, 92, math.random(78, 100), 1)
            if i % 2 == 0 then sound.Play("bones/bone" .. math.random(8) .. ".mp3", at, 88, math.random(80, 105), 1) end
            local limb = ({ "larm", "rleg", "rarm", "lleg" })[(i - 1) / 2]
            local org = IsValid(r) and (r.organism or ply.organism)
            if limb and org and not org[limb .. "amputated"] and hg.organism.AmputateLimb then pcall(hg.organism.AmputateLimb, org, limb) end
            if hg.BloodMist then hg.BloodMist(NULL, at + VectorRand() * 10, VectorRand(), 22, false, 4) end
            util.Decal("Blood", at, at + VectorRand() * 90 - Vector(0, 0, 60), r)
        end)
    end
    timer.Simple(3.7, function()
        local r = Rag()
        sound.Play("physics/flesh/flesh_bloody_break.wav", at, 95, 74, 1)
        -- the pieces go as well (they belong to the body)
        if IsValid(r) then r:Remove() end
    end)
end

---------------------------------------------------------------------------
-- the round
---------------------------------------------------------------------------
-- whoever nobody is looking at right now. (With a friend beside them it is all the better)
local function Pick()
	local list = {}
	for _, p in ipairs(Living()) do
		if not taken[p] and not p:InVehicle() and not Watched(p:WorldSpaceCenter(), p) then
			list[#list + 1] = p
			for _, o in ipairs(Living(p)) do
				if o:GetPos():DistToSqr(p:GetPos()) < 450 * 450 then list[#list + 1] = p break end
			end
		end
	end
	return list[random(math.max(#list, 1))]
end

-- a door nobody is looking at opens. Slowly, where it can
local function Door()
	local who = Living()
	who = who[random(math.max(#who, 1))]
	if not IsValid(who) then return end
	local list = {}
	for _, e in ipairs(ents.FindInSphere(who:GetPos(), 700)) do
		if e:GetClass() == "prop_door_rotating" and e:GetInternalVariable("m_eDoorState") == 0 and not e:GetInternalVariable("m_bLocked")
			and e:GetPos():DistToSqr(who:GetPos()) > 160 * 160 and not Watched(e:WorldSpaceCenter()) then list[#list + 1] = e end
	end
	local e = list[random(math.max(#list, 1))]
	if not IsValid(e) then return end
	local speed = e:GetInternalVariable("speed") or 100
	e:Fire("SetSpeed", "22")
	e:Fire("Open")
	e:EmitSound("doors/door_squeek1.wav", 58, random(78, 90), 0.5)
	timer.Simple(7, function() if IsValid(e) then e:Fire("SetSpeed", tostring(speed)) end end)
end

function MODE:CanLaunch() return true end

function MODE:Intermission()
	game.CleanUpMap()
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		ply:KillSilent()
		ply:SetupTeam(0)
	end
	net.Start("strange_start")
	net.WriteUInt(math.min(player.GetCount(), 126) + 1, 7) -- one more than there are
	net.Broadcast()
end

function MODE:CheckAlivePlayers()
	local list = {}
	for _, ply in ipairs(Living()) do
		if not (ply.organism and (ply.organism.incapacitated or ply.organism.dying)) then list[#list + 1] = ply end
	end
	return list
end

function MODE:ShouldRoundEnd() return #self:CheckAlivePlayers() <= 1 end

function MODE:RoundStart()
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		LetGo(ply)
		ply:Spawn()
		ply:GetRandomSpawn()
		if not ply:Alive() then continue end
		ply:SetSuppressPickupNotices(true)
		ply.noSound = true
		ply:SetActiveWeapon(ply:Give("weapon_hands_sh"))
		ply:SetNetVar("flashlight", false)
		timer.Simple(0.1, function()
			if not IsValid(ply) then return end
			ply.noSound = false
			ply:SetSuppressPickupNotices(false)
		end)
	end
	local take, door = CurTime() + rand(unpack(FIRST)), CurTime() + rand(unpack(DOOR))
	timer.Create("strange_round", 1, 0, function()
		if not On() then timer.Remove("strange_round") return end
		local now = CurTime()
		if now >= door then door = now + rand(unpack(DOOR)) Door() end
		if now < take or next(taken) ~= nil then return end
		-- (two are left: that is for them to sort out)
		if #self:CheckAlivePlayers() < 3 then take = now + 20 return end
		local who = Pick()
		-- everybody is being looked at: it waits
		if not who then take = now + 3 return end
		take = now + rand(unpack(NEXT))
		Take(who)
	end)
end

hook.Add("PlayerSpawn", "Strange_ApplyAppearanceOnSpawn", function(ply)
	if not On() then return end
	if OverrideSpawn and ply.hg_fake_exiting then return end -- got up from a fake: keep the look
	if ApplyAppearance then ApplyAppearance(ply) end
end)

function MODE:EndRound()
	timer.Remove("strange_round")
	for ply in pairs(taken) do LetGo(ply) end
	local left = self:CheckAlivePlayers()
	if #left ~= 1 then return end
	left[1]:GiveExp(random(150, 200))
	left[1]:GiveSkill(rand(0.2, 0.3))
end

function MODE:GiveWeapons() end
function MODE:GiveEquipment() end

function MODE:GetLootTable()
	-- hmcd.LootTable is a list of tiers ({ weight, { items } }), GenerateLoot wants the items of one
	local source = zb and zb.modes and zb.modes["hmcd"] and zb.modes["hmcd"].LootTable
	if not source then return nil end
	local _, tier = hg.WeightedRandomSelect(source)
	return tier
end

---------------------------------------------------------------------------
-- for admins, in any mode (admin_tools/sh_player_properties.lua uses these two)
---------------------------------------------------------------------------
function Strange_StartSmartDrag(ply, keep, dest) return Take(ply, keep, dest) end
function Strange_StartSmartPin(ply, keep) return Take(ply, keep, nil, true) end

local function Admin(name, fn)
	concommand.Add(name, function(ply, _, args)
		if IsValid(ply) and not ply:IsAdmin() then return end
		local who = IsValid(ply) and ply or Living()[1]
		if args[1] and not tonumber(args[1]) then
			for _, p in player.Iterator() do if string.find(string.lower(p:Name()), string.lower(args[1]), 1, true) then who = p break end end
		end
		if IsValid(who) then fn(who, ply, args) end
	end)
end
Admin("strange_debug_drag", function(who) Take(who, true) end)
Admin("strange_debug_drag_kill", function(who) Take(who, false) end)
Admin("strange_debug_drag_here", function(who, ply) if IsValid(ply) then Take(who, true, ply:GetEyeTrace().HitPos + UP * 10) end end)
Admin("strange_debug_drag_to", function(who, _, a)
	local x, y, z = tonumber(a[1]), tonumber(a[2]), tonumber(a[3])
	if x and y and z then Take(who, true, Vector(x, y, z)) end
end)
Admin("strange_debug_drag_stop", function(who) LetGo(who) end)
Admin("strange_debug_pin", function(who) Take(who, true, nil, true) end)
Admin("strange_debug_pin_kill", function(who) Take(who, false, nil, true) end)
Admin("strange_debug_door", function() Door() end)
local SAY = { ["!dragme"] = { true }, ["!dragmekill"] = { false }, ["!pinme"] = { true, true }, ["!pinmekill"] = { false, true } }
hook.Add("PlayerSay", "strange_say", function(ply, text)
	local s = SAY[string.lower(string.Trim(text or ""))]
	if not s or not ply:IsAdmin() then return end
	Take(ply, s[1], nil, s[2])
	return ""
end)