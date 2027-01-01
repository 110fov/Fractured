-- Falling past a ledge: the arms go for it by themselves. The faster the fall, the less
-- often the hands hold; mostly they are torn off again and it only turns the body.
-- Only when it is a long way down from there (hg_ledge_drop).
-- Someone who hangs there is steered by the player: hold forward or jump and they pull
-- themselves up for as long as it is held (let go of it and they sink back), left and
-- right moves along the edge hand over hand, duck lets go. They slip when the strength
-- runs out, and only pull themselves up if nothing is pressed for a long time.
--
-- Only for people who did not mean to go over: tripped, knocked, shoved or stumbling. Whoever
-- walks or jumps off by themselves just falls.
--
-- hg_ledge_grab 0/1         on or off
-- hg_ledge_chance 0-2       how often it works, 1 = normal

hg = hg or {}
hg.LedgeGrab = hg.LedgeGrab or {}
local LG = hg.LedgeGrab
LG.run = LG.run or {}
local run = LG.run -- [rag] = state

local cvOn = CreateConVar("hg_ledge_grab", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Falling people grab at ledges", 0, 1)
local cvChance = CreateConVar("hg_ledge_chance", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "How often a falling hand holds on to a ledge (1 = normal)", 0, 2)

local cvDrop = CreateConVar("hg_ledge_drop", "230", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "How far down it has to go below someone before they grab at a ledge (a person is 72 tall)", 80, 2000)

local IsValid, CurTime = IsValid, CurTime
local sin, cos, min, max, abs, clamp, rand, random = math.sin, math.cos, math.min, math.max, math.abs, math.Clamp, math.Rand, math.random
local WUP, NOANG = Vector(0, 0, 1), Angle(0, 0, 0)
local function Near(dt, rate) return 1 - math.exp(-dt * rate) end
local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local SLOW, FAST = 150, 720 -- units/s: from here on they reach, from here on nothing holds
LG.Slow, LG.Fast = SLOW, FAST

---------------------------------------------------------------------------
-- where a ledge is
---------------------------------------------------------------------------
local tr = { mask = MASK_SOLID }
local function Line(from, to)
	tr.start, tr.endpos, tr.filter = from, to, hg.BodyDrive.Ground
	return util.TraceLine(tr)
end

-- a wall that way whose top edge is about to come by. A handful of traces at most
local function LedgeAt(c, dir, speed)
	for i = 1, 2 do
		local wall = Line(c - WUP * (i == 1 and 12 or 14 + speed * 0.14), c - WUP * (i == 1 and 12 or 14 + speed * 0.14) + dir * 40)
		if wall.Hit and not wall.StartSolid and not wall.HitSky and abs(wall.HitNormal.z) < 0.3 then
			local n = Vector(wall.HitNormal.x, wall.HitNormal.y, 0)
			n:Normalize()
			local over = wall.HitPos - n * 5
			local top = Line(Vector(over.x, over.y, c.z + 34), Vector(over.x, over.y, wall.HitPos.z - 2))
			if top.Hit and not top.StartSolid and top.HitNormal.z > 0.75 then
				return { lip = Vector(wall.HitPos.x, wall.HitPos.y, top.HitPos.z), n = n, along = WUP:Cross(n), ent = top.Entity, bone = top.PhysicsBone }
			end
		end
	end
end

-- how deep it is under them, and under the place where they would hang
local function Deep(c, L)
	local d = cvDrop:GetFloat() + 40 -- c is the chest
	if Line(c, c - WUP * d).Hit then return false end
	local at = L.lip + L.n * 16
	at.z = math.min(c.z, L.lip.z)
	return not Line(at, at - WUP * (d + 20)).Hit
end

local function Find(c, vel, state)
	local speed = -vel.z
	local flat = Vector(vel.x, vel.y, 0)
	if flat:LengthSqr() > 40 * 40 then
		local L = LedgeAt(c, flat:GetNormalized(), speed)
		if L then return L end
	end
	-- and round about, a third of the circle every time
	state.turn = ((state.turn or 0) + 1) % 3
	for i = 0, 2 do
		local L = LedgeAt(c, Angle(0, (i * 3 + state.turn) * 40, 0):Forward(), speed)
		if L then return L end
	end
end

---------------------------------------------------------------------------
-- who can
---------------------------------------------------------------------------
local function Arms(ply)
	local org, WH = ply.organism, hg.WoundHold
	local can, n = {}, 0
	for _, side in ipairs({ "R", "L" }) do
		local arm = side == "R" and "rarm" or "larm"
		can[side] = not org[arm .. "amputated"] and (org[arm] or 0) < 1 and not org[arm .. "dislocation"] or nil
		if can[side] then n = n + 1 end
	end
	return can, n
end

local function Fit(ply)
	local org = ply.organism
	if not org or org.otrub or org.canmove == false or (org.consciousness or 1) < 0.45 or org.seizureActive or ply.ZC_Neck then return false end
	if (org.stun or 0) - CurTime() > 0.8 then return false end
	return not ply:InVehicle() and not (ply.GetNetVar and ply:GetNetVar("handcuffed", false))
end

local function Busy(ply, rag)
	return IsValid(rag.AnimModule) or IsValid(ply.GetupAnim) or rag.hgChoke or rag.hgHelped or rag.hgTumble or rag:IsPlayerHolding() or rag:WaterLevel() > 0
		or IsValid(rag.ConsLH) or IsValid(rag.ConsRH) or hg.Motor and hg.Motor.Busy and hg.Motor.Busy(rag, 4) or hg.IsStumbling and hg.IsStumbling(ply)
end

local function Drop(G, side)
	local w = G.weld[side]
	G.weld[side], G.hold[side] = nil, nil
	if IsValid(w) then w:Remove() end
end

local function Stop(rag, G)
	Drop(G, "R") Drop(G, "L")
	run[rag] = nil
	if IsValid(rag) then rag.hgLedge = nil end
	if IsValid(G.ply) then G.ply.hgLedgeNext = max(G.ply.hgLedgeNext or 0, CurTime() + 0.7) end
end

local function Sound(rag, kind)
	rag:EmitSound((kind == "grab" and "physics/body/body_medium_impact_soft" or "physics/body/body_medium_scrape_rough_loop") .. (kind == "grab" and random(1, 7) or 1) .. ".wav", 68, random(95, 108), 0.8)
end

---------------------------------------------------------------------------
-- the moment the hands get there
---------------------------------------------------------------------------
local function Try(rag, G, speed)
	local ply, org = G.ply, G.ply.organism
	local can, n = Arms(ply)
	local fit = (n == 2 and 1 or 0.45) * clamp((org.stamina and org.stamina[1] or 100) / 90, 0.35, 1) * (1 - 0.4 * clamp((org.pain or 0) / 80, 0, 1))
	local odds = speed >= FAST and 0.03 or clamp(1.02 - ((speed - SLOW) / (FAST - SLOW)) ^ 0.8, 0.05, 0.95)
	odds = clamp(odds * fit * cvChance:GetFloat(), 0, 0.97)
	if n > 0 and random() < odds then
		-- it holds: the jerk goes through the whole body
		for _, part in pairs(G.body.parts) do part.phys:SetVelocity(part.phys:GetVelocity() * 0.22) end
		G.stage, G.at, G.can = "hang", CurTime(), can
		G.hold = { R = can.R, L = can.L }
		-- at speed often only one hand is left on it
		if n == 2 and random() < speed / 900 then Drop(G, random(2) == 1 and "R" or "L") end
		G.till = CurTime() + rand(5.5, 9.5) * fit * (G.hold.R and G.hold.L and 1 or 0.45)
		G.climbAt = CurTime() + rand(1.2, 2.6)
		org.painadd = (org.painadd or 0) + speed / 90
		Sound(rag, "grab")
		if ply.Notify and not ply:IsBot() then ply:Notify("I'm hanging by my hands. Hold FORWARD to pull myself up, LEFT and RIGHT to move along, DUCK to let go.", 20, "ledge_hang", 0, nil, Color(200, 90, 60)) end
		return
	end
	-- torn off: the arms are thrown up, the body swings round a little and goes on
	for side in pairs(can) do
		for _, key in ipairs({ "up", "fo", "ha" }) do
			local part = G.body.parts[key .. side]
			if part then part.phys:AddVelocity(WUP * min(speed * (key == "ha" and 0.4 or 0.22), 210) + G.n * 30) end
		end
	end
	for _, part in pairs(G.body.parts) do part.phys:AddVelocity(WUP * (speed * 0.08) + G.n * 22) end
	if n > 0 then
		org.painadd = (org.painadd or 0) + clamp(speed / 45, 2, 18)
		Sound(rag, "grab")
	end
	G.stage, G.at = "torn", CurTime()
end

---------------------------------------------------------------------------
-- every tick
---------------------------------------------------------------------------
local REACH = { gain = 13, top = 520, spin = 900, push = 8000, neutral = true }
local CLIMB = { gain = 9, top = 230, spin = 520, push = 7000 }

local function HandSpot(G, side)
	local _, front = nil, -G.n
	local s = G.along:Dot(front:Cross(WUP)) > 0 and 1 or -1 -- along, seen from the front: to the right
	return G.lip + G.along * (s * (side == "R" and 7 or -7) + (G.off and G.off[side] or 0)) + WUP * 0.8 + G.n * 0.6
end

local function ArmsTo(G, ang, k, w, now)
	local BD, body, P = hg.BodyDrive, G.body, G.body.parts
	local sAng = ang.spine or P.spine.phys:GetAngles()
	local up, front, left = sAng:Forward(), -sAng:Right(), sAng:Up()
	for side in pairs(G.stage == "reach" and G.can or G.hold) do
		local s = side == "L" and 1 or -1
		local upper = P["up" .. side]
		if upper then
			local shoulder = body.pos["up" .. side]
			local spot = HandSpot(G, side)
			-- the wrist is behind and above the fingers that lie on the edge
			local wrist = spot + G.n * 3 + WUP * 0.8
			local out = left * (s * 0.7) - G.n * 0.4 - WUP * 0.4
			BD.Arm(body, ang, side, shoulder, wrist, out, -WUP, (-G.n - WUP * 0.35):GetNormalized())
			k["up" .. side], k["fo" .. side], k["ha" .. side] = w, w, w
		end
	end
end

local function Fasten(rag, G, dt)
	for side in pairs(G.hold) do
		local hand = G.body.parts["ha" .. side]
		if hand and not IsValid(G.weld[side]) then
			local at = G.moved and G.moved[side] or G.at
			local off = HandSpot(G, side) + G.n * 3 + WUP * 0.8 - hand.phys:GetPos()
			local d = off:Length()
			local late = at ~= G.at
			if d < 6 or CurTime() - at > (late and 0.12 or 0.3) and d < 13 then
				local ent = IsValid(G.ent) and G.ent or game.GetWorld()
				G.weld[side] = constraint.Weld(rag, ent, hand.id, IsValid(G.ent) and G.bone or 0, 0, false, false)
				if not IsValid(G.weld[side]) then Drop(G, side) end
			elseif CurTime() - at > (late and 1.2 or 0.5) then
				Drop(G, side)
			else
				hand.phys:SetVelocity(off * min(26, 0.8 / dt))
			end
		end
	end
end

-- one hand lets go, moves along, holds on; then the other one
local function Along(rag, G, now, way)
	if not (G.hold.R and G.hold.L and IsValid(G.weld.R) and IsValid(G.weld.L)) or now < (G.nextAlong or 0) then return end
	G.off = G.off or { R = 0, L = 0 }
	local s = G.along:Dot((-G.n):Cross(WUP)) > 0 and 1 or -1
	local lead, rear = way > 0 and "R" or "L", way > 0 and "L" or "R"
	local side = G.off[lead] ~= 0 and rear or lead
	if side == lead then
		-- is there still an edge over there
		local at = G.lip + G.along * (s * way * 20)
		local top = Line(at - G.n * 5 + WUP * 12, at - G.n * 5 - WUP * 8)
		local free = Line(at + G.n * 9 + WUP * 2, at + G.n * 9 - WUP * 30)
		if not top.Hit or top.StartSolid or top.HitNormal.z < 0.75 or abs(top.HitPos.z - G.lip.z) > 7 or free.Hit then
			G.nextAlong = now + 0.5
			return
		end
		G.newZ = top.HitPos.z
	end
	local weld = G.weld[side]
	G.weld[side] = nil
	if IsValid(weld) then weld:Remove() end
	G.moved = G.moved or {}
	G.moved[side], G.off[side] = now, s * way * 11
	if side == rear then
		-- both there: that is where they hang now
		G.lip = G.lip + G.along * (s * way * 11)
		G.lip.z = G.newZ or G.lip.z
		G.off.R, G.off.L = 0, 0
		local org = G.ply.organism
		if org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + 2 end
	end
	G.nextAlong = now + 0.32
	rag:EmitSound("player/clothes_generic_foley_0" .. random(1, 5) .. ".wav", 60)
end

local function Step(rag, G, now, dt)
	local BD, body, ply = hg.BodyDrive, G.body, G.ply
	local P = body.parts
	BD.Limp(body, now)
	local org = ply.organism
	local chest, vel = P.spine.phys:GetPos(), P.pelvis.phys:GetVelocity()
	local t = now - G.at
	local ang, k = { pelvis = P.pelvis.phys:GetAngles(), spine = P.spine.phys:GetAngles() }, {}
	BD.Place(body, P.pelvis.phys:GetPos(), ang)

	if G.stage == "torn" then return t > 0.35 and "torn off" or nil end

	if G.stage == "reach" then
		local gone = chest.z - G.lip.z
		if vel.z > -60 or gone < -40 or t > 1.2 then return "missed" end
		local face = WUP:Cross(P.spine.phys:GetAngles():Up())
		local at = HandSpot(G, "R") - chest
		if Vector(at.x, at.y, 0):Length() > 46 then return "too far" end
		ArmsTo(G, ang, k, 0.6 * Smooth(t / 0.1), now)
		-- looks at it
		local to = (G.lip - chest):GetNormalized()
		if P.head then ang.head, k.head = BD.HeadAng(WUP, BD.Flat(to, WUP):GetNormalized()), 0.2 end
		BD.Follow(body, nil, ang, k, dt, REACH)
		for side in pairs(G.can) do
			local hand = P["ha" .. side]
			if hand and (hand.phys:GetPos() - HandSpot(G, side)):LengthSqr() < 11 * 11 then Try(rag, G, -vel.z) return end
		end
		if gone < 6 then Try(rag, G, -vel.z) end -- as high as the arms go
		return
	end

	-- hanging, climbing
	if not Fit(ply) or not next(G.hold) then return "let go" end
	if IsValid(G.ent) and G.ent:GetVelocity():LengthSqr() > 200 * 200 then return "it moves" end
	if G.stage == "hang" then
		-- the grip takes the weight, not only the fingertips
		if t < 0.3 then
			for _, part in pairs(P) do
				local v = part.phys:GetVelocity()
				if v.z < 0 then part.phys:AddVelocity(WUP * (-v.z * Near(dt, 16) + 560 * dt)) end
			end
		end
		Fasten(rag, G, dt)
		if not next(G.hold) then return "lost it" end
		if not ply:IsBot() and ply:KeyDown(IN_DUCK) and t > 0.8 and ply.hgLedgeDuck == false then return "let go by choice" end
		if t > 0.4 then ply.hgLedgeDuck = ply.hgLedgeDuck and ply:KeyDown(IN_DUCK) or false end
		-- one hand slips, then the other
		local left = G.till - now
		if left < 1.1 and G.hold.R and G.hold.L then
			Drop(G, random(2) == 1 and "R" or "L")
			Sound(rag, "grab")
		end
		if left <= 0 then return "slipped" end
		-- the hand that hangs down goes for the edge again
		if left > 1.6 and t > 0.8 and now >= (G.regrab or 0) then
			for side in pairs(G.can) do
				if not G.hold[side] then
					G.regrab = now + 1.6
					G.moved, G.off = G.moved or {}, { R = 0, L = 0 }
					G.hold[side], G.moved[side] = true, now
					break
				end
			end
		end
		-- legs look for something to stand on, less and less
		local pup, pf, pl = BD.PelvisFrame(body)
		local on = 0.2 * Smooth(t / 0.5) * clamp(left / 4, 0.25, 1)
		for i = 1, 2 do
			local side, m = i == 1 and "R" or "L", i == 1 and -1 or 1
			local hip = body.pos["th" .. side]
			if hip then
				local a = now * 4.6 + G.seed + i * 3.1
				BD.Leg(body, ang, side, hip, hip - WUP * (body.leg * (0.82 + 0.12 * cos(a))) - G.n * (body.leg * 0.22 * (1 + sin(a))) + pl * (m * 1.5), pf, pl)
				k["th" .. side], k["ca" .. side], k["ft" .. side] = on, on, on * 0.6
			end
		end
		if P.head then ang.head, k.head = BD.HeadAng((WUP + G.n * 0.35):GetNormalized(), BD.Flat(-G.n, (WUP + G.n * 0.35):GetNormalized()):GetNormalized()), 0.25 end
		-- the chest turns to the wall
		ang.spine, k.spine = BD.SpineAng(WUP, -G.n), 0.12 * Smooth(t / 0.6)
		BD.Follow(body, nil, ang, k, dt, REACH)

		local both = G.hold.R and G.hold.L
		-- their own keys; whoever does nothing at all pulls up by themselves in the end
		local mine = not ply:IsBot()
		local up = ply:KeyDown(IN_JUMP) or ply:KeyDown(IN_FORWARD)
		local way = mine and (ply:KeyDown(IN_MOVERIGHT) and 1 or 0) - (ply:KeyDown(IN_MOVELEFT) and 1 or 0) or 0
		if way ~= 0 and not up then
			G.climbAt = now + 4
			if t > 0.7 then Along(rag, G, now, way) end
		end
		local wants = up or now >= G.climbAt
		if wants and t > 0.7 and now >= (G.nextClimb or 0) then
			G.nextClimb = now + 0.6
			local room = not Line(G.lip - G.n * 14 + WUP * 3, G.lip - G.n * 14 + WUP * 34).Hit
			local power = (up and mine and 1.6 or 1) * clamp((org.stamina and org.stamina[1] or 100) / 70, 0, 1) * (both and 1 or 0.35) * (1 - 0.5 * clamp((org.pain or 0) / 80, 0, 1))
			if room and random() < power then
				G.stage, G.climbFrom, G.at, G.u, G.over = "climb", P.pelvis.phys:GetPos(), now, 0, nil
				G.steer = up and mine
				if org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + 14 end
				ply:EmitSound("player/clothes_generic_foley_0" .. random(1, 5) .. ".wav", 65)
			elseif not room then G.nextClimb = now + 3 end
		end
		return
	end

	-- up on the arms, chest over the edge, a knee after it
	local len = 1.7
	-- as far as they pull: let go of the key and they sink back. Once the chest is over the
	-- edge the rest goes by itself
	local pulling = not G.steer or ply:KeyDown(IN_JUMP) or ply:KeyDown(IN_FORWARD) or G.u > 0.62
	local might = clamp((org.stamina and org.stamina[1] or 100) / 60, 0.55, 1) * (1 - 0.35 * clamp((org.pain or 0) / 80, 0, 1))
	G.u = clamp(G.u + dt / len * (pulling and might or -1.3), 0, 1)
	if G.u <= 0 and not pulling then
		G.stage, G.at, G.nextClimb = "hang", now - 0.5, now + 0.25
		G.climbAt = now + 5
		return
	end
	if not ply:IsBot() and ply:KeyDown(IN_DUCK) and G.u < 0.5 then return "let go by choice" end
	local u = G.u
	if u >= 1 then G.over = G.over or now end
	local since = G.over and now - G.over or 0
	if u < 0.72 then Fasten(rag, G, dt) end
	local rise, over = Smooth(u / 0.62), Smooth((u - 0.45) / 0.55)
	local goal = Vector(G.lip.x, G.lip.y, 0) + G.n * Lerp(over, 9.5, -36) + WUP * (Lerp(rise, G.climbFrom.z, G.lip.z + 4) + 4.5 * sin(over * math.pi))
	local from = Vector(G.climbFrom.x, G.climbFrom.y, goal.z)
	local root = LerpVector(Smooth(u / 0.3), from, goal)
	local pitch = 22 * rise + 60 * over
	local side = WUP:Cross(-G.n)
	local up = BD.Turn(WUP, side, pitch)
	local pup = BD.Turn(WUP, side, 10 * rise + 72 * over)
	local cf, pf = side:Cross(up), side:Cross(pup)
	ang.pelvis, ang.spine = BD.PelvisAng(pup, pf), BD.SpineAng(up, cf)
	local hup = BD.Turn(up, side, -20)
	ang.head = BD.HeadAng(hup, side:Cross(hup))
	BD.Place(body, root, ang)
	-- the hands are needed on the edge until the chest is over it
	if u > 0.72 then Drop(G, "R") Drop(G, "L") G.hold = { R = true, L = true } end
	if u < 0.72 then ArmsTo(G, ang, k, 0.6, now)
	else for i = 1, 2 do local sd = i == 1 and "R" or "L" if P["up" .. sd] then BD.ArmPose(ang, sd, up, cf, side, 100, 30, 0, 80) k["up" .. sd], k["fo" .. sd] = 0.3, 0.3 end end end
	for i = 1, 2 do
		local sd, m = i == 1 and "R" or "L", i == 1 and -1 or 1
		local hip = body.pos["th" .. sd]
		if hip then
			-- the lead knee comes up on the side, the other foot pushes off the wall
			local lift = i == G.lead and Smooth((u - 0.35) / 0.35) or Smooth((u - 0.6) / 0.35) * 0.5
			local ankle = hip + (pup * -Lerp(lift, 0.9, 0.42) + pf * Lerp(lift, 0.12, 0.3)) * body.leg + side * (m * Lerp(lift, 1.5, 8))
			BD.Leg(body, ang, sd, hip, ankle, pf, side)
			k["th" .. sd], k["ca" .. sd], k["ft" .. sd] = 0.45, 0.45, 0.3
		end
	end
	k.pelvis, k.spine, k.head = 0.55, 0.5, 0.35
	BD.Follow(body, root, ang, k, dt, CLIMB)
	local z = P.pelvis.phys:GetPos().z
	if u >= 1 then
		if z < G.lip.z - 6 then
			if since < 0.5 then return end
			return "slipped off"
		end
		-- on it, but the legs would pull them down again
		if (P.pelvis.phys:GetPos() - G.lip):Dot(G.n) > -13 and since < 0.9 then return end
		ply.hgLedgeNext = now + 2.5
		return "up"
	end
	-- held back by something: give up instead of straining on for ever
	if u > 0.6 and z < G.lip.z - 26 then return "too weak" end
end

---------------------------------------------------------------------------
local function Begin(ply, rag, L)
	local body = hg.BodyDrive.Build(rag)
	if not body then return end
	local can, n = Arms(ply)
	if n == 0 then return end
	local G = L
	G.ply, G.body, G.stage, G.at, G.can, G.hold, G.weld, G.seed, G.lead = ply, body, "reach", CurTime(), can, {}, {}, rand(0, 50), random(2)
	if G.ent and G.ent:IsWorld() then G.ent = nil end
	run[rag] = G
	rag.hgLedge = true
	ply.hgLedgeDuck = ply:KeyDown(IN_DUCK)
end

-- did somebody or something else send them over the edge? Noted when the feet leave the ground
-- (hit, shoved: hgPushedAt) or when the body goes limp without their own doing
local function Note(ply, now)
	if ply:OnGround() or ply:WaterLevel() > 0 then ply.hgWentOver = nil return end
	if ply.hgWentOver == nil then ply.hgWentOver = now - (ply.hgPushedAt or -99) < 1.2 end
end
hook.Add("EntityTakeDamage", "hg_ledge_pushed", function(ent, dmg)
	if not ent:IsPlayer() or dmg:IsDamageType(DMG_FALL) then return end
	local by = dmg:GetAttacker()
	if IsValid(by) and by ~= ent or dmg:IsExplosionDamage() then ent.hgPushedAt = CurTime() end
end)
local function Unwilling(ply, now)
	if now - (ply.hgPushedAt or -99) < 1.5 then return true end
	return ply.hgWentOver == true
end
-- gone limp: a stumble, a trip or a blow does it; the ragdoll key does not
hook.Add("Ragdoll_Create", "hg_ledge_pushed", function(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local now = CurTime()
	-- walked off and only then went limp in the air: that is still their own doing
	local own = now - (ply.hgVoluntaryFakeAt or -99) < 0.3 or ply.hgWentOver == false
	ply.hgWentOver = not own or now - (ply.hgPushedAt or -99) < 1.5
end)

hook.Add("Think", "hg_ledge_grab", function()
	if not hg.BodyDrive then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	if dt <= 0 then return end

	if now >= (LG.next or 0) then
		LG.next = now + 0.045
		if cvOn:GetBool() then
			for _, ply in player.Iterator() do
				if not IsValid(ply.FakeRagdoll) then Note(ply, now) end
				if ply:Alive() and now >= (ply.hgLedgeNext or 0) and Unwilling(ply, now) then
					local rag = ply.FakeRagdoll
					if IsValid(rag) then
						local vel = rag:GetVelocity()
						if vel.z < -SLOW and not run[rag] and Fit(ply) and not Busy(ply, rag) then
							local spine = rag:LookupBone("ValveBiped.Bip01_Spine2")
							local c = spine and rag:GetBonePosition(spine) or rag:GetPos()
							local L = Find(c, vel, ply)
							if L and Deep(c, L) then Begin(ply, rag, L) end
						end
					elseif ply:GetMoveType() == MOVETYPE_WALK and not ply:OnGround() then
						-- on their feet in the air: only when it is a long way down
						local vel = ply:GetVelocity()
						if vel.z < -320 and ply:WaterLevel() < 1 and Fit(ply) and not (ply.IsVaulting and ply:IsVaulting()) then
							local at = ply:GetPos()
							local L = not Line(at, at - WUP * cvDrop:GetFloat()).Hit and Find(at + WUP * 50, vel, ply)
							if L and Deep(at + WUP * 50, L) then
								ply.hgVoluntaryFakeAt = now -- a grab, not a stumble
								ply.hgOwnFakeAt = CurTime()
								hg.Fake(ply, nil, nil, true)
							end
						end
					end
				end
			end
		end
	end

	for rag, G in pairs(run) do
		local ply = G.ply
		if not IsValid(rag) or not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag or not hg.BodyDrive.Alive(G.body) then
			Stop(rag, G)
		else
			local ok, why = pcall(Step, rag, G, now, dt)
			if not ok and now > (LG.said or 0) then LG.said = now + 20 ErrorNoHalt("[hg_ledge_grab] " .. tostring(why) .. "\n") end
			LG.last = ok and why or LG.last
			if not ok or why then Stop(rag, G) end
		end
	end
end)

-- somebody above has their hands (movement/sh_help_up.lua)
function LG.Release(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	local G = IsValid(rag) and run[rag]
	if G then Stop(rag, G) end
end

function LG.State(ply)
	local G = IsValid(ply) and IsValid(ply.FakeRagdoll) and run[ply.FakeRagdoll]
	return G and G.stage or nil
end

hook.Add("CanControlFake", "hg_ledge_grab", function(_, rag) if run[rag] then return false end end)
hook.Add("Should Fake Up", "hg_ledge_grab", function(ply)
	if IsValid(ply.FakeRagdoll) and run[ply.FakeRagdoll] then return false end
end)
-- a hit loosens the grip
hook.Add("HomigradDamage", "hg_ledge_grab", function(victim, dmgInfo)
	if next(run) == nil or not IsValid(victim) then return end
	local ply = victim:IsPlayer() and victim or hg.RagdollOwner and hg.RagdollOwner(victim)
	local G = IsValid(ply) and IsValid(ply.FakeRagdoll) and run[ply.FakeRagdoll]
	if not G or G.stage ~= "hang" then return end
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
	G.till = G.till - clamp(dmg / 12, 0, 6)
end)
hook.Add("EntityRemoved", "hg_ledge_grab", function(ent) run[ent] = nil end)
