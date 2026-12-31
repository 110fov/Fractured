local util_TraceLine = util.TraceLine
local table_remove = table.remove
local math_random = math.random
local render_SetMaterial = render.SetMaterial
local render_DrawBeam = render.DrawBeam
local render_DrawSprite = render.DrawSprite

local tr = {output = {}}
local flightEnd = Vector()
local gravity = GetConVar("sv_gravity")
local radiusSqr = 20000 * 20000

hook.Add("InitPostEntity", "zcblood_worldsize", function()
	if hg and hg.GetWorldSize then
		local radius = hg.GetWorldSize()
		radiusSqr = radius * radius
	end
end)

local stack, stackCount = {}, 0

-- Screen blood is allowed only when a falling droplet actually reaches the
-- local player's face. A nearby head bone is not enough: blood hitting the
-- neck, shoulder or chest used to cover the screen while standing next to a
-- body. Require the hit point to be in front of the eyes/head and the surface
-- normal to point outward from the face.
local function IsLocalFaceContact(hitEnt, pos, normal, trace)
	if not IsValid(hitEnt) then return false end

	-- If the trace reports a concrete non-head hitgroup, this was a hand/arm
	-- or body hit even if it happened close to the camera.
	if trace and trace.HitGroup and trace.HitGroup ~= 0
		and trace.HitGroup ~= HITGROUP_HEAD then
		return false
	end

	local origin, forward
	if hitEnt:IsPlayer() then
		origin = hitEnt:EyePos()
		forward = hitEnt:EyeAngles():Forward()
	elseif hitEnt:IsRagdoll() then
		local head = hitEnt.LookupBone and hitEnt:LookupBone("ValveBiped.Bip01_Head1")
		local matrix = head and hitEnt:GetBoneMatrix(head)
		if not matrix then return false end
		origin = matrix:GetTranslation()
		forward = matrix:GetAngles():Forward()
	else
		return false
	end

	local delta = pos - origin
	local maxDist = 8
	if delta:LengthSqr() > maxDist * maxDist then return false end
	if delta:Dot(forward) <= 0 then return false end
	if normal and normal:Dot(forward) < 0.3 then return false end

	return true
end

-- Large head/limb explosions land dozens of droplets in the same fraction of a
-- second. Creating a decal and playing a drip sound for every single one was
-- the main client hitch on decapitation. Budget both globally.
local decalBudget, decalBudgetTime = 0, 0
local dripBudget, dripBudgetTime = 0, 0

-- fractured: blood from SOMEONE ELSE landing on a body mostly soaks in; only
-- a small share runs off and drips (all of it used to, which looked like the
-- splashed player was bleeding). A body's own blood is unchanged.
local OTHER_RUNOFF_CHANCE = 0.2
local function BodyPlayer(e)
	if not IsValid(e) then return nil end
	if e:IsPlayer() then return e end
	if e:IsRagdoll() and hg and hg.RagdollOwner then
		local p = hg.RagdollOwner(e)
		if IsValid(p) then return p end
	end
	return e
end
local function SameBody(a, b)
	if not IsValid(a) or not IsValid(b) then return false end
	return a == b or BodyPlayer(a) == BodyPlayer(b)
end

local function allowDropDecal()
	local now = CurTime()
	if decalBudgetTime < now then
		decalBudgetTime = now + 0.1
		decalBudget = 0
	end
	if decalBudget >= 4 then return false end
	decalBudget = decalBudget + 1
	return true
end

local function allowDripSound()
	local now = CurTime()
	if dripBudgetTime < now then
		dripBudgetTime = now + 0.3
		dripBudget = 0
	end
	if dripBudget >= 2 then return false end
	dripBudget = dripBudget + 1
	return true
end

local metalDrop -- (is that sound there: asked once)
local function decalBlood(pos, normal, trace, artery, owner, quiet, hitVel)
	-- Screen blood only when a blood droplet is actually falling onto the
	-- local player's face. Side sprays, upward splashes and blood running
	-- down a wall must not cover the screen.
	if hg and hg.ScreenBlood then
		local hitEnt = trace and trace.Entity
		if IsValid(hitEnt) then
			local hitOwner = hitEnt:IsPlayer() and hitEnt
				or (hitEnt:IsRagdoll() and hg.RagdollOwner and hg.RagdollOwner(hitEnt))
			if hitOwner == LocalPlayer() and IsLocalFaceContact(hitEnt, pos, normal, trace) then
				local falling = hitVel and hitVel.z < -10
					and trace.StartPos and trace.StartPos.z > pos.z
				if falling then
					hg.ScreenBlood(artery and 0.45 or 0.18)
				end
			end
		end
	end

	-- a body has its own mark (hg.BodyBloodHit); a floor decal there turns into a flat rectangle
	local on = trace and trace.Entity
	local allowDecal = not (IsValid(on) and (on:IsPlayer() or on:IsRagdoll() or on:IsNPC())) and allowDropDecal()

	if quiet then
		if allowDecal then
			util.Decal(artery and "Arterial.Blood21" or "Normal.Blood21", pos + normal, pos - normal, owner)
		end
		return
	end

	stackCount = stackCount + 1
	if stackCount > 10000 then stack, stackCount = {}, 0 end

	local key = math.Round(pos[1]) .. " " .. math.Round(pos[2]) .. " " .. math.Round(pos[3])
	local count = (stack[key] or 0) + 1
	stack[key] = count

	if allowDecal and count < 6 then
		local tier = math.Clamp(artery and count or count + math_random(0, 2), 1, 5)
		util.Decal((artery and "Arterial.Blood2" or "Normal.Blood2") .. tier, pos + normal, pos - normal, owner)
	end

	if not allowDripSound() then return end

	local metal = trace.MatType == MAT_METAL
	sound.Play("homigrad/blooddrip" .. math_random(1, 4) .. ".wav", pos, math_random(10, 55), metal and math_random(95, 108) or math_random(70, 95), 0.7)
	if metalDrop == nil then metalDrop = file.Exists("sound/zbattle/blood_drop_metal.mp3", "GAME") end
	if metal and metalDrop then
		sound.Play("zbattle/blood_drop_metal.mp3", pos, math_random(10, 40), math_random(100, 120))
	end
end

local mat_huy = Material("effects/blood_core")
local lightcolor = Color(0, 0, 0, 255)
local streamColor = Color(0, 0, 0, 255)
local glossColor = Color(0, 0, 0, 255)
local arterialTint = {175, 12, 8}
local venousTint = {95, 5, 4}
local glossTint = {255, 150, 140}
local glossAlpha = 120
local streamWidth = {arterial = 1.7, venous = 1}
local streamMinLength = 0.6
local streamLink = 9
local streamLookback = 4
local runWidth = 0.7

local function tint(col, rgb, light, alpha)
	col.r = math.min(rgb[1] * light[1], 255)
	col.g = math.min(rgb[2] * light[2], 255)
	col.b = math.min(rgb[3] * light[3], 255)
	col.a = alpha or 255
	return col
end

-- Keep the same four most recent drops per source, newest first when
-- searching. Reuse the records between passes without retaining owners.
local recent, chains = {}, {}
-- Only interpolated positions are retained for stream links. DrawBeam consumes
-- the endpoints immediately, so they can be reused for the next drop.
local toPart, tail, head = Vector(), Vector(), Vector()
local minStreak = vector_up * streamMinLength
local function drawDrops(anim_pos, mul)
	if #hg.bloodparticles1 == 0 then return end
	local drawDistance = GetConVar("hg_blood_draw_distance")
	local int = drawDistance and drawDistance:GetInt() or 1024
	local dstsqr = int * int
	local eye = EyePos()
	local fwd = EyeAngles():Forward()
	local used = 0
	local currentMaterial, lastPos, light, lastTint
	local linkSqr = streamLink * streamLink

	for i = 1, #hg.bloodparticles1 do
		local part = hg.bloodparticles1[i]
		if not part then continue end

		-- Fresh drops have identical endpoints until their first step.
		local pos = part[2] == part[1] and part[2] or LerpVector(anim_pos, part[2], part[1])
		toPart:Set(pos)
		toPart:Sub(eye)
		if toPart:Dot(fwd) < -16 or toPart:LengthSqr() > dstsqr then continue end

		-- A pellet spray starts at one exact point. Never share light between
		-- different positions, views or frames, even during a muzzle flash.
		if pos ~= lastPos then
			lastPos, lastTint = pos, nil
			light = render.GetLightColor(pos)
			light:Add(render.ComputeLighting(pos, vector_up))
			light:Add(render.ComputeDynamicLighting(pos, vector_up))
		end

		if part.kishki then
			if currentMaterial ~= part[4] then currentMaterial = part[4] render_SetMaterial(currentMaterial) end
			lightcolor.r = math.min((part.artery and 45 or 10) * light[1] * 3, 255)
			render_DrawSprite(pos, part[5], part[6], lightcolor)
			continue
		end

		local rgb = part.artery and arterialTint or venousTint
		if not lastTint then tint(glossColor, glossTint, light, glossAlpha) end
		if lastTint ~= rgb then
			tint(streamColor, rgb, light)
			lastTint = rgb
		end
		local col, gloss = streamColor, glossColor

		-- Only the midpoint is interpolated. All views use the same streak
		-- between two physics steps, including short and stationary drops.
		local streak = part.streak
		if not part.streakReady or not part.drawWidth then
			if not streak then streak = Vector() part.streak = streak end
			streak:Set(part[2])
			streak:Sub(part[1])
			streak:Mul(0.5)
			local len2 = streak:LengthSqr()
			if len2 < streamMinLength * streamMinLength then
				if len2 > 0 then
					streak:Normalize()
					streak:Mul(streamMinLength)
				else
					streak:Set(minStreak)
				end
			end
			local width = (part.artery and streamWidth.arterial or streamWidth.venous) * math.Clamp((part[5] or 2) / 2, 0.6, 1.5)
			part.drawWidth = part.run and width * runWidth or width
			part.streakReady = true
		end
		local width = part.drawWidth
		tail:Set(pos)
		tail:Sub(streak)
		head:Set(pos)
		head:Add(streak)

		if currentMaterial ~= mat_huy then currentMaterial = mat_huy render_SetMaterial(currentMaterial) end
		render_DrawBeam(tail, head, width, 0, 1, col)

		if not part.run and part.owner then
			local owner = part.owner
			local chain = recent[owner]
			if not chain then
				used = used + 1
				chain = chains[used] or {}
				chains[used], recent[owner] = chain, chain
				chain.count = 0
			end

			local best, bestDist
			for n = chain.count, math.max(chain.count - streamLookback + 1, 1), -1 do
				local other = chain[(n - 1) % streamLookback + 1]
				if other.artery == part.artery then
					local dist = other.pos:DistToSqr(pos)
					if dist < linkSqr and (not bestDist or dist < bestDist) then best, bestDist = other, dist end
				end
			end

			if best then
				render_DrawBeam(best.pos, pos, (best.width + width) * 0.45, 0, 1, col)
				render_DrawBeam(best.pos, pos, (best.width + width) * 0.12, 0, 1, gloss)
			end

			local index = chain.count % streamLookback + 1
			local record = chain[index] or {}
			record.pos, record.width, record.artery = pos, width, part.artery
			chain[index], chain.count = record, chain.count + 1
		end

		render_DrawBeam(tail, head, width * 0.3, 0, 1, gloss)
	end
	for owner in pairs(recent) do recent[owner] = nil end
end

local dropDrag = 0.003
local floorZ = 0.7
local ceilingZ = -0.3
local splashSpeed = 220
local splashCount = 3
local splashSpread = 0.3
local runSpeed = 12
local runLength = {12, 40}
local runTrailStep = 4
local bodyGrip = 0.3
local bodyRest = 2
local dropLife = 30
local particleCap = 200

local function splash(part, pos, normal, speed)
	if part.kishki or part.satellite or speed < splashSpeed then return 0 end
	local drops = hg.bloodparticles1
	if #drops + splashCount > particleCap then return 0 end
	local shifted = 0
	local origin, lift = pos + normal, Vector()
	for i = 1, math_random(1, splashCount) do
		local side = VectorRand()
		lift:Set(normal)
		lift:Mul(side:Dot(normal))
		side:Sub(lift)
		side:Normalize()
		side:Mul(speed)
		side:Mul(math.Rand(0.1, splashSpread))
		lift:Set(normal)
		lift:Mul(speed)
		lift:Mul(math.Rand(0.05, 0.15))
		side:Add(lift)
		local count = #drops
		local last = drops[count]
		hg.addBloodPart(origin, side, part[4], part[5] * 0.5, part[6] * 0.5, part.artery, nil, part.owner)

		local child = drops[#drops]
		-- The emitter evicts from the front when full. A takeover wrapper
		-- may also consume the emission without inserting a child at all.
		if child and child ~= last then
			if #drops == count then shifted = shifted + 1 end
			child.satellite = true
			child.launched = true
		end
	end
	return shifted
end

local function startRun(part, pos, normal)
	part.run = {normal = normal, left = math.Rand(runLength[1], runLength[2]), trail = 0}
	part[3] = Vector()
	part[1]:Set(pos)
	part[2]:Set(pos + normal * 0.5)
end

-- Trace inputs are temporary. Each run keeps its own normal and endpoints.
local down, step, wallStart, wallEnd = Vector(), Vector(), Vector(), Vector()
local function stepRun(part, mul)
	local run = part.run
	local normal = run.normal
	down:Set(normal)
	down:Mul(normal.z)
	down:Sub(vector_up)
	if down:LengthSqr() < 0.01 then return false end
	down:Normalize()

	local posSet = part[2]
	step:Set(down)
	step:Mul(runSpeed)
	step:Mul(mul)
	step:Mul(math.Rand(0.5, 1.2))

	tr.start = posSet
	flightEnd:Set(posSet)
	flightEnd:Add(step)
	tr.endpos = flightEnd
	tr.filter = nil
	tr.collisiongroup = COLLISION_GROUP_WORLD
	local ahead = util_TraceLine(tr)
	if ahead.Hit and ahead.HitNormal.z >= floorZ then
		decalBlood(ahead.HitPos, ahead.HitNormal, ahead, part.artery, part.owner)
		return false
	end

	local nextPos = ahead.HitPos
	wallStart:Set(normal)
	wallStart:Mul(2)
	wallStart:Add(nextPos)
	wallEnd:Set(normal)
	wallEnd:Mul(-4)
	wallEnd:Add(nextPos)
	tr.start, tr.endpos = wallStart, wallEnd
	local wall = util_TraceLine(tr)

	part[1]:Set(posSet)
	if not wall.Hit then
		part.run = nil
		part[3] = down * runSpeed - normal * runSpeed * 0.5
		posSet:Set(nextPos)
		return true
	end

	run.normal = wall.HitNormal
	posSet:Set(wall.HitNormal)
	posSet:Mul(0.5)
	posSet:Add(wall.HitPos)

	local moved = step:Length()
	run.left = run.left - moved
	run.trail = run.trail + moved
	if run.trail >= runTrailStep then
		run.trail = 0
		decalBlood(wall.HitPos, wall.HitNormal, wall, part.artery, part.owner, true)
	end

	return run.left > 0
end

local function physics(mul)
	local grav = math.max(gravity:GetFloat(), 0)
	local time = CurTime()

	local i = #hg.bloodparticles1 + 1
	while i > 1 do
		i = i - 1
		local part = hg.bloodparticles1[i]
		if not part or time - part[7] >= dropLife then table_remove(hg.bloodparticles1, i) continue end

		part.streakReady = false
		if not part.launched then
			part.launched = true
			if part.start_velocity then part[3]:Add(part.start_velocity) end
		end

		if part.run then
			if not stepRun(part, mul) then table_remove(hg.bloodparticles1, i) end
			continue
		end

		local vel = part[3]
		vel.z = vel.z - grav * mul
		local speed = vel:Length()
		vel:Mul(1 - math.min(dropDrag * speed * mul, 0.9))

		local pos, posSet = part[1], part[2]
		tr.start = posSet
		flightEnd:Set(vel)
		flightEnd:Mul(mul)
		flightEnd:Add(posSet)
		tr.endpos = flightEnd
		tr.filter = part.ignore
		tr.collisiongroup = part.kishki and COLLISION_GROUP_WORLD or COLLISION_GROUP_NONE
		local result = util_TraceLine(tr)
		local hitPos = result.HitPos

		if radiusSqr < hitPos:LengthSqr() then table_remove(hg.bloodparticles1, i) continue end

		if bit.band(util.PointContents(hitPos), CONTENTS_WATER) == CONTENTS_WATER then
			hg.addBloodPart2(hitPos, vel / 20 + VectorRand(-1, 1), nil, nil, nil, nil, true)
			table_remove(hg.bloodparticles1, i)
			continue
		end

		local ent = result.Entity
		local shouldhit = result.Hit
		if shouldhit and IsValid(ent) then
			if result.StartSolid or ent:IsVehicle() then
				part.ignore = ent
				shouldhit = false
			elseif ent.organism then
				local ph = ent:TranslatePhysBoneToBone(result.PhysicsBone)
				local nam = ent:GetBoneName(ph ~= -1 and ph or 0)
				shouldhit = not hg.BoneLost(ent.organism, nam)
			end
		end

		pos:Set(posSet)

		if not shouldhit then
			posSet:Set(tr.endpos)
			continue
		end

		local normal = result.HitNormal
		if result.HitWorld or not IsValid(ent) or not (ent:IsRagdoll() or ent:IsPlayer() or ent:IsNPC()) then
			-- Keep the cursor on the parent even if splashes shifted the list.
			-- A parent evicted by its own splash still makes its contact decal.
			i = i - splash(part, hitPos, normal, speed)
			decalBlood(hitPos, normal, result, part.artery, part.owner, nil, vel)
			if i > 0 then
				if normal.z >= floorZ or normal.z <= ceilingZ or part.kishki then
					table_remove(hg.bloodparticles1, i)
				else
					startRun(part, hitPos, normal)
				end
			end

			continue
		end

		-- first contact with this body: blood mark on the model, screen blood
		-- if it is the local player's body (util.Decal is blocked on bodies)
		if part.bodyHit ~= ent then
			part.bodyHit = ent
			if hg.BodyBloodHit then hg.BodyBloodHit(ent, hitPos, normal, part.artery) end
			-- someone else's blood: most of it soaks in instead of running off
			if not SameBody(part.owner, ent) and math.random() > OTHER_RUNOFF_CHANCE then
				decalBlood(hitPos, normal, result, part.artery, part.owner, nil, vel)
				table_remove(hg.bloodparticles1, i)
				continue
			end
		end

		if (part.nextput or 0) < time then
			part.nextput = time + 1
			decalBlood(hitPos, normal, result, part.artery, part.owner, nil, vel)
		end

		vel:Sub(normal * vel:Dot(normal))
		vel:Mul(bodyGrip)
		if vel:LengthSqr() < bodyRest * bodyRest then
			decalBlood(hitPos, normal, result, part.artery, part.owner, nil, vel)
			table_remove(hg.bloodparticles1, i)
			continue
		end
		vel:Add(ent:GetVelocity())
		posSet:Set(hitPos + normal * 0.5)
	end
end

local function install()
	if not bloodparticles_hook or not hg or not hg.bloodparticles1 then return end

	if bloodparticles_hook[1] ~= drawDrops then bloodparticles_hook[1] = drawDrops end
	if bloodparticles_hook[2] ~= physics then bloodparticles_hook[2] = physics end
end

hook.Add("InitPostEntity", "zcblood_physics", install)
timer.Create("zcblood_physics", 2, 0, install)

hook.Add("PostCleanupMap", "zcblood_physics", function()
	stack, stackCount = {}, 0
end)
