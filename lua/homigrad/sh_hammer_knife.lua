-- Hold Alt and click once per blow while bracing a knife against a ragdolled head.
hg = hg or {}
hg.HammerKnife = hg.HammerKnife or {}
local C = hg.HammerKnife
C.WIND, C.HIT, C.LEN, C.BRACE = 0.30, 0.50, 1.02, 0.38
C.MIN_HITS, C.MAX_HITS, C.LETHAL_CHANCE = 3, 5, 0.35
local REACH, TIMEOUT = 64, 8
local HEAD = "ValveBiped.Bip01_Head1"

local function Ease(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Wind up slowly, accelerate into contact, then let the hammer rebound. The
-- knife advances only during contact, rather than sliding in during the lift.
function C.Stroke(t)
	local touch = C.HIT - 0.045
	local drive = Ease((t - touch) / (C.HIT - touch))
	if t < 0 then return drive, 6, 0, 0 end
	if t < C.WIND then
		local wind = Ease(t / C.WIND)
		return drive, 6 + 16 * wind, wind, 0
	elseif t < touch then
		local fall = (t - C.WIND) / (touch - C.WIND)
		local wind = 1 - fall * fall
		return drive, 22 * wind, wind, 0
	elseif t < C.HIT then
		-- Stay on the butt while the point advances; a gap here would make
		-- the knife move before the hammer had actually reached it.
		return drive, 0, 0, drive
	end
	local after = t - C.HIT
	local rebound = Ease(after / 0.075)
	local recover = Ease((after - 0.075) / (C.LEN - C.HIT - 0.075))
	return drive, Lerp(recover, 2.8 * rebound, 6), 0, (1 - Ease(after / 0.22))
end

-- The head physics bone includes the jaw. Brace at temple height instead of
-- using the upper-skull box's centre, which puts the knife up in the hair.
function C.Placement(ply, body)
	local head = body:LookupBone(HEAD)
	local matrix = head and body:GetBoneMatrix(head)
	if not matrix then return end
	local centre, size = Vector(5.5, -1.5, 0), Vector(2.5, 4.8, 3.2)
	local temples, n = Vector(), 0
	local O = hg.organism
	local organs = O and O.GetHitBoxOrgans and O.GetHitBoxOrgans(body:GetModel(), body)
	local largest = 0
	for _, part in ipairs(organs and organs[HEAD] or {}) do
		if part[1] == "skull" and isvector(part[3]) and isvector(part[5]) then
			local volume = part[5].x * part[5].y * part[5].z
			if volume > largest then centre, size, largest = part[3], part[5], volume end
		end
		if part[1] == "brainTemporal" and isvector(part[3]) then
			temples, n = temples + part[3], n + 1
		end
	end
	-- Both temporal lobes give the model's middle/side level, including the
	-- lower head origin on female models. Never change the shared organ boxes.
	centre = n >= 2 and temples / n or centre + Vector(-1.7, 1, 0)
	local eye = hg.eye and hg.eye(ply) or ply:EyePos()
	local origin, turn = matrix:GetTranslation(), matrix:GetAngles()
	local localEye = WorldToLocal(eye, angle_zero, origin, turn) - centre
	-- Bone X runs towards the crown, Y towards the back, Z from side to side.
	-- An oval around that level chooses the exposed front/side/back smoothly.
	-- Discard the eye's height: looking down must not move the entry to the crown.
	local around = Vector(0, localEye.y / size.y, localEye.z / size.z)
	if around:LengthSqr() < 0.001 then around = Vector(0, 0, 1) end
	around:Normalize()
	local offset = Vector(0, around.y * size.y, around.z * size.z) * 0.9
	local pos = LocalToWorld(centre + offset, angle_zero, origin, turn)
	local middle = LocalToWorld(centre, angle_zero, origin, turn)
	local into = (middle - pos):GetNormalized()
	local clear = util.TraceLine({ start = eye, endpos = pos, filter = { ply, ply:GetActiveWeapon(), hg.Dual.Left(ply) }, mask = MASK_SHOT })
	if eye:DistToSqr(pos) > REACH * REACH or clear.Hit and clear.Entity ~= body then return end
	-- Leave the point inside the far side, including the longer knife models.
	return pos, into:AngleEx(turn:Forward()), offset:Length() * 1.5
end

function C.Of(ply)
	if not IsValid(ply) then return end
	local at = ply:GetNWFloat("hgHKAt", 0)
	if at > 0 then return ply:GetNWEntity("hgHKBody"), at end
end

local function Weapons(ply)
	local dual = hg.Dual
	if not IsValid(ply) or not ply:IsPlayer() or not dual or not dual.CanHold(ply) then return end
	if IsValid(ply.FakeRagdoll) or IsValid(ply:GetNWEntity("FakeRagdoll")) then return end
	local org = ply.organism
	if org and (org.canmove == false or (org.stun or 0) > CurTime()) then return end
	local hammer = ply:GetActiveWeapon()
	if not dual.IsHammer(hammer) then return end
	local knife = dual.Left(ply)
	if not IsValid(knife) or knife.NoStuckMelee or knife.hgLodging then return end
	return hammer, knife
end

function C.Target(ply)
	local hammer, knife = Weapons(ply)
	if not hammer then return end
	local eye = hg.eye and hg.eye(ply) or ply:EyePos()
	local tr = util.TraceLine({ start = eye, endpos = eye + ply:GetAimVector() * REACH, filter = { ply, hammer, knife }, mask = MASK_SHOT })
	local body = tr.Entity
	if not IsValid(body) or not body:IsRagdoll() then return end
	if hg.RagdollOwner and hg.RagdollOwner(body) == ply then return end
	local head = body:LookupBone(HEAD)
	local phys = head and body:TranslateBoneToPhysBone(head)
	if not phys or phys < 0 or tr.PhysicsBone ~= phys then return end
	if SERVER then
		local victim = hg.RagdollOwner and hg.RagdollOwner(body)
		local org = body.organism or (IsValid(victim) and victim.organism)
		if not org or not hg.Pullout then return end
		local n = 0
		for _, entry in ipairs(org.LodgedEntities or {}) do if hg.Pullout.Can(entry) then n = n + 1 end end
		if n >= 4 then return end
	end
	return body, hammer, knife, tr
end

function C.Can(ply)
	if not IsValid(ply) or C.Of(ply) or ply:GetNWFloat("hgHKNext", 0) > CurTime() then return end
	local body, hammer, knife, tr = C.Target(ply)
	if not body or hg.Dual.Up(ply, knife) then return end
	if hammer:GetInAttack() or hammer:GetBlocking() or (hg.MeleeCharge and hg.MeleeCharge.Busy(hammer)) then return end
	if hammer:GetLastAttack() + hammer:GetAttackWait() > CurTime() or hammer:GetNextPrimaryFire() > CurTime() then return end
	if hammer:GetLastBlocked() + 1 > CurTime() then return end
	local pos, ang, depth = C.Placement(ply, body)
	if not pos then return end
	tr.HitPos, tr.Normal, tr.LodgeAngle, tr.LodgeDepth = pos, ang:Forward(), ang, depth
	return body, hammer, knife, tr
end

-- The contact stays on the same part of the head even when the ragdoll moves.
function C.Anchor(ply)
	local body = C.Of(ply)
	if not IsValid(body) then return end
	local head = body:LookupBone(HEAD)
	local matrix = head and body:GetBoneMatrix(head)
	if not matrix then return end
	return LocalToWorld(ply:GetNWVector("hgHKPos"), ply:GetNWAngle("hgHKAng"), matrix:GetTranslation(), matrix:GetAngles())
end

-- A fallback before the base swing/charge code; StartCommand handles the fresh clicks.
function C.Input(wep)
	local ply = wep:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	if C.Of(ply) then return true end
	return hg.Dual and hg.Dual.IsHammer(wep) and hg.Dual.Left(ply) ~= nil
		and not wep.hgDualBlade and ply:KeyDown(IN_WALK) and ply:KeyDown(IN_ATTACK) or false
end

if SERVER then
	local active = {}
	local function Stop(ply)
		local st = active[ply]
		if st and IsValid(st.hammer) then st.hammer.hgHammerKnife = nil end
		active[ply] = nil
		if IsValid(ply) then
			ply:SetNWFloat("hgHKAt", 0)
			ply:SetNWFloat("hgHKStrike", 0)
			ply:SetNWEntity("hgHKBody", NULL)
			ply:SetNWInt("hgHKHits", 0)
			ply:SetNWInt("hgHKNeed", 0)
			if st then ply:SetNWFloat("hgHKNext", CurTime() + 0.3) end
		end
	end
	C.Stop = Stop

	local function Strike(ply, st, at)
		st.strike, st.hit, st.swung = at, false, false
		ply:SetNWInt("hgHKBase", st.count)
		ply:SetNWFloat("hgHKStrike", at)
		st.hammer:SetNextPrimaryFire(at + C.LEN)
		st.hammer:SetNextSecondaryFire(at + C.LEN)
	end

	function C.Start(ply, body, hammer, knife, tr)
		local target, right, left, placed = C.Can(ply)
		if active[ply] or target ~= body or right ~= hammer or left ~= knife then return false end
		local head = body:LookupBone(HEAD)
		local matrix = head and body:GetBoneMatrix(head)
		if not matrix then return false end
		local now = CurTime()
		local pos, ang = WorldToLocal(placed.HitPos, placed.LodgeAngle, matrix:GetTranslation(), matrix:GetAngles())
		local st = { body = body, hammer = hammer, knife = knife, depth = placed.LodgeDepth, at = now, count = 0, need = math.random(C.MIN_HITS, C.MAX_HITS) }
		active[ply], hammer.hgHammerKnife = st, st
		hammer.hgSwingLeft = false
		hammer:SetNetVar("AttackMode", 1)
		ply:SetNWBool("hgDualSwL", false)
		ply:SetNWEntity("hgHKBody", body)
		ply:SetNWVector("hgHKPos", pos)
		ply:SetNWAngle("hgHKAng", ang)
		ply:SetNWFloat("hgHKDepth", st.depth)
		ply:SetNWInt("hgHKHits", 0)
		ply:SetNWInt("hgHKNeed", st.need)
		ply:SetNWFloat("hgHKAt", now)
		hammer:PlayAnim("idle", 10, true, nil, false, true)
		Strike(ply, st, now + C.BRACE)
		ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 50, 100)
		return true
	end

	hook.Add("Think", "hg_hammer_knife", function()
		for ply, st in pairs(active) do
			local now = CurTime()
			if not IsValid(ply) or not ply:Alive() or not IsValid(st.body) or not IsValid(st.hammer)
				or ply:GetActiveWeapon() ~= st.hammer or not hg.Dual.CanHold(ply)
				or IsValid(ply.FakeRagdoll) or IsValid(ply:GetNWEntity("FakeRagdoll")) then
				Stop(ply)
			elseif st.done then
				if now >= st.strike + C.LEN then Stop(ply) end
			else
				local hammer, knife = Weapons(ply)
				local body = st.body
				local pos, ang = C.Anchor(ply)
				local eye = hg.eye and hg.eye(ply) or ply:EyePos()
				local clear = pos and util.TraceLine({ start = eye, endpos = pos, filter = { ply, hammer, knife }, mask = MASK_SHOT })
				if hammer ~= st.hammer or knife ~= st.knife or not pos
					or eye:DistToSqr(pos) > REACH * REACH or clear.Hit and clear.Entity ~= body
					or pos and ply:GetAimVector():Dot((pos - eye):GetNormalized()) < 0.62
					or now - st.strike > TIMEOUT then
					Stop(ply)
				else
					if not st.swung and now >= st.strike + C.WIND then
						st.swung = true
						ply:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 53, math.random(88, 96), 0.45)
					end
					if not st.hit and now >= st.strike + C.HIT then
						st.hit = true
						local head = body:LookupBone(HEAD)
						local tr = { HitPos = pos, Normal = ang:Forward(), LodgeAngle = ang, LodgeDepth = st.depth, PhysicsBone = body:TranslateBoneToPhysBone(head), HitGroup = HITGROUP_HEAD }
						if not hg.TryHammerKnife or not hg.TryHammerKnife(ply, body, hammer, tr, hammer.DamagePrimary or 15) then
							Stop(ply)
						else
							ply:SetNWInt("hgHKHits", st.count)
						end
					end
				end
			end
		end
	end)
	-- A held button never repeats. Early clicks are consumed, rather than queued.
	C.Command = function(ply, cmd)
		local down = cmd:KeyDown(IN_ATTACK)
		local fresh = down and not ply.hgHKDown
		ply.hgHKDown = down
		local alt = cmd:KeyDown(IN_WALK)
		local st = active[ply]
		if st and not st.done and not alt then Stop(ply) end
		if fresh and alt then
			if st then
				if not st.done and CurTime() >= st.strike + C.LEN then Strike(ply, st, CurTime()) end
			else
				local body, hammer, knife, tr = C.Can(ply)
				if body then C.Start(ply, body, hammer, knife, tr) end
			end
		end
	end
	hook.Add("PlayerDeath", "hg_hammer_knife", Stop)
	hook.Add("PlayerDisconnected", "hg_hammer_knife", Stop)
	hook.Add("PlayerSpawn", "hg_hammer_knife", function(ply) Stop(ply) ply.hgHKDown = nil end)
	hook.Add("PostCleanupMap", "hg_hammer_knife", function() for ply in pairs(active) do Stop(ply) end end)
end

local function BraceMove(cmd)
	cmd:SetForwardMove(math.Clamp(cmd:GetForwardMove(), -38, 38))
	cmd:SetSideMove(math.Clamp(cmd:GetSideMove(), -32, 32))
	cmd:RemoveKey(IN_SPEED)
	cmd:RemoveKey(IN_JUMP)
end
hook.Add("StartCommand", "hg_hammer_knife", function(ply, cmd)
	-- Keep the client's raw buttons intact so they reach the server. PrimaryAttack
	-- consumes the predicted special input before either ordinary swing can start.
	if CLIENT then
		if C.Of(ply) then BraceMove(cmd) end
		return
	end
	local hammer = ply:GetActiveWeapon()
	local chord = cmd:KeyDown(IN_WALK) and hg.Dual and hg.Dual.IsHammer(hammer) and hg.Dual.Left(ply)
	local busy = C.Of(ply) ~= nil
	if SERVER then C.Command(ply, cmd) end
	if busy or C.Of(ply) or chord then
		cmd:RemoveKey(IN_ATTACK)
		cmd:RemoveKey(IN_ATTACK2)
		cmd:RemoveKey(IN_RELOAD)
	end
	if C.Of(ply) then
		-- Small adjustments are possible while braced. Running or jumping would
		-- pull the shoulders beyond the hands' anchored reach.
		BraceMove(cmd)
	end
end)

if SERVER then return end

local function Turn(ang, v)
	return ang:Forward() * v.x - ang:Right() * v.y + ang:Up() * v.z
end
local function Mirror(v) return Vector(v.x, v.y, -v.z) end
local function Basis(a, b, wa, wb)
	local m, w = Matrix(), Matrix()
	m:SetForward(a) m:SetRight(-b) m:SetUp(a:Cross(b))
	w:SetForward(wa) w:SetRight(-wb) w:SetUp(wa:Cross(wb))
	return (w * m:GetInverseTR()):GetAngles()
end

-- The actual flat cap of models/weapons/zcity/w_hammer.mdl, measured on its
-- mesh. Hold.rel carries these model points into the same wrist space used to
-- draw it. The cap normal, rather than the handle's longest axis, leads the blow.
local FACE = Vector(5.8078, 16.1946, -1.9844)
local NORMAL = Vector(0.99957, -0.00085, -0.02919):GetNormalized()
function C.Calibrate(hold, hammer)
	if not hold or not hold.measure then return end
	if hold.hk then return hold.hk end
	local m, rel = hold.measure, hold.rel
	local g = hg.Pullout.Geo(hold.model)
	local points
	if hammer and rel then
		local ang = rel:GetAngles()
		local normal = Turn(ang, NORMAL):GetNormalized()
		local shaft = Turn(ang, Vector(0, 1, 0))
		shaft = (shaft - normal * shaft:Dot(normal)):GetNormalized()
		points = { face = rel * (FACE * hold.scale), normal = normal, axis = shaft }
	elseif g and rel then
		local mid, scale = g.mid or vector_origin, hold.scale
		local tip = rel * ((mid + g.a * g.tip) * scale)
		local butt = rel * ((mid + g.a * g.butt) * scale)
		local side = math.abs(g.a.z) > 0.5 and Vector(1, 0, 0) or Vector(0, 0, 1)
		points = { tip = tip, butt = butt, axis = (tip - butt):GetNormalized(), flat = Turn(rel:GetAngles(), side) }
	else
		-- Animated held knives have their own skeleton. These ends come from
		-- the visible mesh in wrist space, with the embedded arms excluded.
		points = { tip = m.tip or (m.core and m.core[10] or m.grip) + m.axis * m.len,
			butt = m.butt or m.grip + m.axis * m.back, axis = m.axis, flat = m.flat }
	end
	hold.hk = points
	return points
end

local poses = setmetatable({}, { __mode = "k" })
function C.Posing(ply)
	if not IsValid(ply) then return false end
	local st, active = poses[ply], ply:GetActiveWeapon()
	if not hg.Dual.IsHammer(active) or st and active ~= st.hammer then
		poses[ply] = nil
		return false
	end
	return C.Of(ply) ~= nil or st ~= nil
end

-- Shared by the body and both arms in a render frame. Targets follow the head
-- immediately. Only entering/leaving the brace is blended, so movement cannot
-- introduce independent lag in the two contacts.
local function Visual(ply)
	if not C.Posing(ply) then return end
	local body, at = C.Of(ply)
	local st, now = poses[ply], CurTime()
	if at and (not st or st.start ~= at) then
		st = { start = at, last = now, weight = 0, hammer = ply:GetActiveWeapon(), twist = {} }
		poses[ply] = st
	end
	if not st then return end
	if st.frame ~= FrameNumber() then
		local dt = math.Clamp(now - st.last, 0, 0.1)
		st.last, st.frame = now, FrameNumber()
		st.weight = math.Approach(st.weight, at and 1 or 0, dt / (at and C.BRACE or 0.28))
		st.blend = Ease(st.weight)
		if at then
			st.time = now
			local pos, ang = C.Anchor(ply)
			if pos then st.pos, st.direction = pos, ang end
			st.strike = ply:GetNWFloat("hgHKStrike", at)
			st.base = ply:GetNWInt("hgHKBase", 0)
			st.need = math.max(ply:GetNWInt("hgHKNeed", 3), 1)
			st.finished = ply:GetNWInt("hgHKHits", 0) >= st.need
		end
	end
	if st.weight <= 0 and not at then poses[ply] = nil return end
	return st
end

-- hg.BodyDip keeps the feet planted and solves the knees/back before the arms.
-- The loading shoulder winds back, then the hips and chest follow the strike.
function C.Body(_, ply, reach)
	local st = Visual(ply)
	if not st or not st.pos then return end
	local _, _, wind, follow = C.Stroke(st.time - st.strike)
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local need = reach or math.Clamp((ply:GetPos().z + 46 - st.pos.z) * 0.9, 0, 60)
	local lean = (need + 3 - 5 * wind + 7 * follow) * st.blend
	local drop = (2 + need * (ply:Crouching() and 0.08 or 0.24) + 2.5 * follow) * st.blend
	return lean / (own and 0.7 or 1), (-13 * wind + 9 * follow) * st.blend,
		drop / (own and 0.9 or 1), (-3 * wind + 2 * follow) * st.blend, 0, (-3 * wind + 4 * follow) * st.blend
end
function C.BodyWeight(ply)
	local st = Visual(ply)
	return st and st.blend or 0, st and st.pos
end

local function Hand(ent, side)
	local id = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	return id and ent:GetBoneMatrix(id)
end

-- Always solve the bracing hand first, and strike the butt where that hand
-- actually ended up. Reach limits must never leave the hammer aiming at a
-- requested wrist that the arm solver could not get to.
function C.Arms(ent, ply, leftHold, rightHold)
	if ent ~= ply then return false end
	local st = Visual(ply)
	if not st or not st.pos or ply:GetActiveWeapon() ~= st.hammer then return false end
	local H, L = hg.FracHands, hg.LimpKit
	local fr = H and H.Frame(ply)
	if not fr or not L then return false end
	st.left, st.right = leftHold or st.left, rightHold or st.right
	local blade, hammer = C.Calibrate(st.left), C.Calibrate(st.right, true)
	if not blade or not hammer then return false end
	-- H.Frame smooths walking. Use the shoulders of this final body pose when
	-- choosing elbow poles and the hammer handle's approach to the target.
	fr = table.Copy(fr)
	for _, side in ipairs({ "L", "R" }) do
		local id = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_UpperArm")
		local shoulder = id and ent:GetBoneMatrix(id)
		if shoulder then fr[side] = shoulder:GetTranslation() end
	end
	local into, flat = st.direction:Forward(), st.direction:Up()
	local ang = Basis(Mirror(blade.axis), Mirror(blade.flat), into, flat)
	-- An interrupted swing blends out from its last pose, instead of showing
	-- a phantom impact after the server has already cancelled it.
	local stroke = st.time - st.strike
	local drive, gap, wind = C.Stroke(stroke)
	local depth = math.Clamp((st.base + drive) / st.need, 0, 1)
	local knife = hg.Dual.Left(ply)
	if IsValid(knife) then
		local exchange = isstring(knife.WorldModelExchange) and knife.WorldModelExchange ~= ""
		st.entry = { model = knife.ResolveLodgedModel and knife:ResolveLodgedModel() or knife.WorldModel,
			scale = tonumber(exchange and knife.modelscale or knife.modelscale2) or 1, EmbedDepth = ply:GetNWFloat("hgHKDepth", 9) }
	end
	if not st.entry then return false end
	local deep = hg.Pullout.Deep(st.entry)
	local wrist = st.pos + into * (depth * deep) - Turn(ang, Mirror(blade.tip))
	local release = st.finished and Ease((stroke - C.HIT - 0.06) / 0.25) or 0
	wrist = wrist - into * (release * 2.5) + fr.up * (release * 3)
	local pole = H.ElbowFor(fr, "L", wrist, ang) - fr.L
	L.PutArm(ent, "L", wrist, ang, pole:GetNormalized(), st.blend)
	if H.Twist then H.Twist(ent, "L", st.blend, st.twist) end
	H.Curl(ent, "L", { -38 * (1 - release * 0.8), -52 * (1 - release * 0.85), -34 * (1 - release * 0.85), w = st.blend })
	local hand = Hand(ent, "L")
	if not hand then return false end
	local butt = hand:GetTranslation() + Turn(hand:GetAngles(), Mirror(blade.butt))
	if st.finished then
		-- The knife no longer follows the releasing fingers. Its butt is fixed
		-- in the wound while the hammer rebounds and the empty hand comes away.
		local seated = st.pos + into * deep - Turn(ang, Mirror(blade.tip))
		butt = seated + Turn(ang, Mirror(blade.butt))
	end
	local axis = butt - fr.R
	axis = axis - into * axis:Dot(into)
	if axis:LengthSqr() < 0.01 then axis = flat end
	axis:Normalize()
	-- The grip is towards the shoulder from the hammer head. Winding it back
	-- rotates the wrist with the tool, then uncocks it into a square impact.
	local cock = math.rad(66 * wind)
	local shaft = axis * math.cos(cock) - into * math.sin(cock)
	local face = into * math.cos(cock) + axis * math.sin(cock)
	local ha = Basis(hammer.axis, hammer.normal, shaft, face)
	local contact = butt - into * gap - axis * (5 * wind)
	local hp = contact - Turn(ha, hammer.face)
	pole = H.ElbowFor(fr, "R", hp, ha) - fr.R
	L.PutArm(ent, "R", hp, ha, pole:GetNormalized(), st.blend)
	if H.Twist then H.Twist(ent, "R", st.blend, st.twist) end
	H.Curl(ent, "R", { -45, -60, -40, w = st.blend })
	return true
end
