-- Hold Alt and click once per blow while bracing a knife against a ragdolled head.
hg = hg or {}
hg.HammerKnife = hg.HammerKnife or {}
local C = hg.HammerKnife
C.HIT, C.LEN = 0.42, 0.78
C.MIN_HITS, C.MAX_HITS, C.LETHAL_CHANCE = 3, 5, 0.35
local REACH, TIMEOUT = 64, 8
local HEAD = "ValveBiped.Bip01_Head1"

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
		st.strike, st.hit = at, false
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
		Strike(ply, st, now + 0.25) -- let the knife hand reach the head first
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
				local body, hammer, knife = C.Target(ply)
				local pos, ang = C.Anchor(ply)
				local eye = hg.eye and hg.eye(ply) or ply:EyePos()
				local clear = pos and util.TraceLine({ start = eye, endpos = pos, filter = { ply, hammer, knife }, mask = MASK_SHOT })
				if body ~= st.body or hammer ~= st.hammer or knife ~= st.knife or not pos
					or eye:DistToSqr(pos) > REACH * REACH or clear.Hit and clear.Entity ~= body
					or now - st.strike > TIMEOUT then
					Stop(ply)
				elseif not st.hit and now >= st.strike + C.HIT then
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

hook.Add("StartCommand", "hg_hammer_knife", function(ply, cmd)
	-- Keep the client's raw buttons intact so they reach the server. PrimaryAttack
	-- consumes the predicted special input before either ordinary swing can start.
	if CLIENT then return end
	local hammer = ply:GetActiveWeapon()
	local chord = cmd:KeyDown(IN_WALK) and hg.Dual and hg.Dual.IsHammer(hammer) and hg.Dual.Left(ply)
	local busy = C.Of(ply) ~= nil
	if SERVER then C.Command(ply, cmd) end
	if busy or C.Of(ply) or chord then
		cmd:RemoveKey(IN_ATTACK)
		cmd:RemoveKey(IN_ATTACK2)
		cmd:RemoveKey(IN_RELOAD)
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

-- Solve from each model's measured point/handle, so the knife's point touches the
-- head and the hammer's head travels to the exposed butt rather than the fingers.
function C.Arms(ent, ply, leftHold, rightHold)
	local body, at = C.Of(ply)
	if not at or ent ~= ply or not IsValid(body) then return false end
	local H, L = hg.FracHands, hg.LimpKit
	local pos, direction = C.Anchor(ply)
	local fr = H and H.Frame(ply)
	local blade, hammer = leftHold and leftHold.measure, rightHold and rightHold.measure
	if not pos or not fr or not L or not blade or not hammer then return false end
	local into = direction:Forward()
	local flat = direction:Up()
	local ang = Basis(Mirror(blade.axis), Mirror(blade.flat), into, flat)
	local base, need = ply:GetNWInt("hgHKBase", 0), math.max(ply:GetNWInt("hgHKNeed", 3), 1)
	local stroke = CurTime() - ply:GetNWFloat("hgHKStrike", at)
	local p = math.Clamp(stroke / C.HIT, 0, 1)
	-- The hit count can arrive just before this client's impact time. Use the
	-- count at the start of this stroke so that update never advances it twice.
	local depth = math.Clamp((base + H.Ease(p)) / need, 0, 1)
	local tip = (blade.core and blade.core[10] or blade.grip) + blade.axis * blade.len
	local knife = hg.Dual.Left(ply)
	local model = knife.ResolveLodgedModel and knife:ResolveLodgedModel() or knife.WorldModel
	local exchange = isstring(knife.WorldModelExchange) and knife.WorldModelExchange ~= ""
	local scale = tonumber(exchange and knife.modelscale or knife.modelscale2) or 1
	local deep = hg.Pullout.Deep({ model = model, scale = scale, EmbedDepth = ply:GetNWFloat("hgHKDepth", 9) })
	local wrist = pos + into * (depth * deep) - Turn(ang, Mirror(tip))
	local w = H.Ease((CurTime() - at) / 0.25)
	L.PutArm(ent, "L", wrist, ang, -fr.right - fr.up * 0.3, w)
	H.Curl(ent, "L", { -38, -52, -34, w = w })
	local butt = wrist + Turn(ang, Mirror(blade.grip + blade.axis * blade.back))
	local lift = stroke < 0 and 8 or stroke < C.HIT and 8 + 6 * math.sin(p * math.pi) - 8 * p * p
		or 8 * H.Ease((stroke - C.HIT) / (C.LEN - C.HIT))
	local axis = fr.up + fr.right * 0.45
	axis = axis - into * axis:Dot(into)
	if axis:LengthSqr() < 0.001 then axis = flat end
	axis:Normalize()
	local ha = Basis(hammer.axis, hammer.flat, axis, axis:Cross(into):GetNormalized())
	local contact = (hammer.core and hammer.core[9] or hammer.grip) + hammer.axis * (hammer.len * 0.9)
		+ hammer.flat:Cross(hammer.axis) * 2
	local hp = butt - into * lift - Turn(ha, contact)
	L.PutArm(ent, "R", hp, ha, fr.right - fr.up * 0.4, w)
	H.Curl(ent, "R", { -45, -60, -40, w = w })
	return true
end
