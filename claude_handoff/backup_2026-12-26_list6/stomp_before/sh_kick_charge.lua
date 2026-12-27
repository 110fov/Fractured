-- Kicks that are charged by holding the kick key (full after four seconds), and the leg
-- sweep out of a crouch.
--
-- Let go early it is the ordinary kick. Charged it is a side kick (into the ribs of somebody
-- who has their side to you it hurts most), charged all the way a roundhouse to the head, and
-- with A or D held and nothing in the hands a spinning hook kick. Where it lands decides how
-- they go down. All of them sound like the ordinary kick.
-- The bodies are posed in cl_kick_charge.lua, the ordinary kick is legkick/sv_legkick.lua.

hg = hg or {}
hg.KickCharge = hg.KickCharge or {}
local KC = hg.KickCharge
KC.TIME = 4
KC.TAP = 0.18  -- shorter than this it was only pressed
KC.LEAST = 0.2 -- charged less than this it is the ordinary kick
KC.FULL = 0.97 -- charged this far it is the roundhouse

local clamp, max, min = math.Clamp, math.max, math.min

-- 0..1, nil = not charging
function KC.Of(ply)
	local at = ply:GetNWFloat("hg_KickCharge", 0)
	if at <= 0 then return end
	return clamp((CurTime() - at) / KC.TIME, 0, 1)
end

function KC.CanSpin(ply)
	local wep = ply:GetActiveWeapon()
	return not IsValid(wep) or wep.GetFists ~= nil
end

hook.Add("HG_MovementCalc_2", "hg_kick_charge", function(mul, ply, cmd, mv)
	local c = KC.Of(ply)
	if not c then return end
	mul[1] = mul[1] * (0.66 - 0.18 * c) -- (slower than this it was a shuffle, not a walk)
	if cmd then cmd:RemoveKey(IN_JUMP) cmd:RemoveKey(IN_SPEED) end
	if mv then mv:RemoveKey(IN_JUMP) mv:RemoveKey(IN_SPEED) end
end)

if CLIENT then
	local held -- the key that is down for it

	local function Free(ply)
		return IsValid(ply) and ply:Alive() and not IsValid(ply:GetNWEntity("FakeRagdoll")) and ply:IsOnGround() and not ply:Crouching()
			and not ply:InVehicle() and ply:GetNWFloat("InLegKick", 0) <= CurTime()
	end
	local function IsDown(key) return key >= MOUSE_FIRST and input.IsMouseDown(key) or key < MOUSE_FIRST and input.IsKeyDown(key) end
	local function Send(what)
		net.Start("hg_kick_charge")
		net.WriteUInt(what, 2)
		net.SendToServer()
	end

	-- the kick key went down. true = it is being held for a charge, do not kick yet
	function KC.Press(code)
		local ply = LocalPlayer()
		if held then return true end
		if not code or not IsDown(code) or not Free(ply) then return false end
		held = { key = code, at = SysTime() }
		return true
	end

	hook.Add("Think", "hg_kick_charge", function()
		if not held then return end
		local ply = LocalPlayer()
		local since = SysTime() - held.at
		local stop = gui.IsGameUIVisible() or IsValid(vgui.GetKeyboardFocus())
		if stop or not IsValid(ply) or not ply:Alive() or IsValid(ply:GetNWEntity("FakeRagdoll")) then
			if held.sent then Send(2) end
			held = nil
			return
		end
		if not IsDown(held.key) then
			if held.sent then Send(0) else RunConsoleCommand("hg_kick") end
			held = nil
		elseif not held.sent and since > KC.TAP then
			held.sent = true
			Send(1)
		end
	end)

	hook.Add("PlayerBindPress", "hg_kick_charge", function(_, bind, pressed, code)
		if pressed and string.Trim(bind) == "hg_kick" and KC.Press(code) then return true end
	end)
	return
end

---------------------------------------------------------------------------
util.AddNetworkString("hg_kick_charge")

local function CanKick(ply)
	local org = ply.organism
	if not ply:Alive() or not org or not org.stamina or IsValid(ply.FakeRagdoll) or ply:InVehicle() then return false end
	if not ply:IsOnGround() or ply:GetNWFloat("InLegKick", 0) > CurTime() or ply:GetNWBool("TauntStopMoving", false) then return false end
	if org.otrub or org.rlegamputated or org.llegamputated then return false end
	return hook.Run("PlayerCanLegAttack", ply) ~= false
end

function KC.Stop(ply)
	if ply:GetNWFloat("hg_KickCharge", 0) ~= 0 then ply:SetNWFloat("hg_KickCharge", 0) end
	ply.hgKickCharge = nil
end

function KC.Start(ply)
	if ply.hgKickCharge or not CanKick(ply) or ply:Crouching() then return false end
	ply.hgKickCharge = CurTime()
	ply:SetNWFloat("hg_KickCharge", CurTime())
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 60, 85)
	return true
end

function KC.Release(ply)
	local at = ply.hgKickCharge
	if not at then return end
	KC.Stop(ply)
	local k = clamp((CurTime() - at) / KC.TIME, 0, 1)
	if k < KC.LEAST then return ply:LegAttack() end
	if not CanKick(ply) then return end
	local side = ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT)
	ply:ChargedKick(side and KC.CanSpin(ply) and "hook" or k >= KC.FULL and "round" or "side", k)
end

net.Receive("hg_kick_charge", function(_, ply)
	local what = net.ReadUInt(2)
	if what == 1 then
		if (ply.hgKickChargeNext or 0) > CurTime() then return end
		ply.hgKickChargeNext = CurTime() + 0.15
		KC.Start(ply)
	elseif what == 0 then
		KC.Release(ply)
	else
		KC.Stop(ply)
	end
end)

-- standing on one leg like that costs strength, and nobody can do it for ever
timer.Create("hg_kick_charge", 0.1, 0, function()
	for _, ply in player.Iterator() do
		local at = ply.hgKickCharge
		if at then
			local org = ply.organism
			if not ply:Alive() or not org or org.otrub or IsValid(ply.FakeRagdoll) or not ply:IsOnGround() or ply:Crouching() then
				KC.Stop(ply)
			else
				org.stamina.subadd = org.stamina.subadd + 0.32
				if CurTime() - at > KC.TIME + 4 or org.stamina[1] < 12 then KC.Release(ply) end
			end
		end
	end
end)

-- knocked out of it
hook.Add("PostEntityTakeDamage", "hg_kick_charge", function(ent, dmg, took)
	if took and ent.hgKickCharge and dmg:GetDamage() > 4 then KC.Stop(ent) end
end)
hook.Add("PlayerDeath", "hg_kick_charge", function(ply) KC.Stop(ply) end)
hook.Add("PlayerSpawn", "hg_kick_charge", function(ply) KC.Stop(ply) end)

---------------------------------------------------------------------------
-- what it does to them
---------------------------------------------------------------------------
local HEAD = { ["ValveBiped.Bip01_Head1"] = true, ["ValveBiped.Bip01_Neck1"] = true }
local function PartOf(bone)
	if HEAD[bone] then return "head" end
	if string.find(bone, "Thigh", 1, true) or string.find(bone, "Calf", 1, true) or string.find(bone, "Foot", 1, true) or string.find(bone, "Toe", 1, true) then return "legs" end
	if string.find(bone, "Arm", 1, true) or string.find(bone, "arm", 1, true) or string.find(bone, "Hand", 1, true) then return "arms" end
	return "body"
end

local function Each(rag, fn)
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		local bone = IsValid(phys) and rag:GetBoneName(rag:TranslatePhysBoneToBone(i)) or nil
		if bone then fn(phys, PartOf(bone), bone) end
	end
end

-- how a body goes down, by where it was met. dir: the way the foot went, k: how hard 0..1
-- head  the head is taken, the feet stay behind and come up: flat on the back
-- body  folds round the foot and is thrown back, hands and feet trailing
-- legs  the legs go from under them, the top half falls the other way over the foot
local function Launch(rag, where, dir, k, spin)
	local up = vector_up
	Each(rag, function(phys, part)
		local v
		if where == "head" then
			v = part == "head" and dir * (190 + 150 * k) + up * (10 + 20 * k)
				or part == "legs" and dir * (10 + 20 * k) + up * (10 + 30 * k)
				or part == "arms" and dir * (90 + 60 * k) + up * 40
				or dir * (120 + 110 * k) + up * (10 + 25 * k)
		elseif where == "legs" then
			v = part == "legs" and dir * (150 + 150 * k) + up * (35 + 45 * k)
				or part == "head" and dir * (-40 - 60 * k)
				or dir * (-10 - 30 * k) + up * 10
		else
			v = part == "body" and dir * (210 + 260 * k) + up * (30 + 60 * k)
				or part == "legs" and dir * (130 + 170 * k) + up * (25 + 45 * k)
				or dir * (90 + 170 * k) + up * 30
		end
		phys:Wake()
		phys:SetVelocity(phys:GetVelocity() * 0.3 + v)
		if spin and spin ~= 0 then phys:AddAngleVelocity(VectorRand(-40, 40)) end
	end)
	if spin and spin ~= 0 then
		-- turned round by it as well
		local at = rag:WorldSpaceCenter()
		Each(rag, function(phys)
			local off = phys:GetPos() - at
			off.z = 0
			phys:AddVelocity(up:Cross(off) * spin)
		end)
	end
end

-- where on somebody a point is
function KC.Where(ent, pos, physbone)
	if ent:IsRagdoll() then
		local bone = physbone and ent:GetBoneName(ent:TranslatePhysBoneToBone(physbone))
		local part = bone and PartOf(bone) or "body"
		return part == "arms" and "body" or part
	end
	local feet = ent:GetPos().z
	local high = max(ent:EyePos().z + 6 - feet, 20)
	local f = (pos.z - feet) / high
	return f > 0.79 and "head" or f < 0.44 and "legs" or "body"
end

function KC.Down(att, ent, where, dir, k, spin)
	local ply = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent)
	local rag = ent
	if IsValid(ply) and ply:Alive() then
		ply.hgNoStumble = CurTime() + 1.5 -- (hg_stumble.lua) nobody keeps their feet after that
		if not IsValid(ply.FakeRagdoll) then hg.Fake(ply, nil, nil, true) end
		rag = ply.FakeRagdoll
		if IsValid(rag) and hg.IsStumbling and hg.IsStumbling(ply) then hg.StopRagdollStumble(rag, "kicked down") end
	end
	if not IsValid(rag) or not rag:IsRagdoll() then return end
	Launch(rag, where, dir, k, spin)
	-- (the ragdoll is a frame old: once more when it has settled into the solver)
	timer.Simple(0.03, function() if IsValid(rag) then Launch(rag, where, dir, k * 0.85, spin) end end)

	local org = IsValid(ply) and ply.organism
	if not org or org.godmode then return end
	if where == "head" then
		org.disorientation = min((org.disorientation or 0) + 1.5 + 3 * k, 8)
		org.consciousness = max((org.consciousness or 1) - (0.1 + 0.5 * k), 0.05)
		if k > 0.75 and math.random() < 0.6 then org.needotrub = true end
	elseif where == "body" then
		-- the air is knocked out of them
		if org.o2 and org.o2[1] then org.o2[1] = max(org.o2[1] - 6 - 9 * k, 7) end
		org.painadd = (org.painadd or 0) + 6 + 14 * k
	else
		org.painadd = (org.painadd or 0) + 5 + 12 * k
	end
end

local function HitDoor(self, ent, dmg, dir, metal)
	ent.HP = (ent.HP or 200) - dmg * (metal and 1 or 2)
	ent:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(4) .. ".wav")
	if DoorIsOpen(ent) and not DoorIsOpen2(ent) and ent.FastOpenDoor then ent:FastOpenDoor(self, 5, true) end
	if ent.HP <= 0 then hgBlastThatDoor(ent, dir * 160) end
end

-- the same as the ordinary kick (legkick/sv_legkick.lua)
local function Rustle(ply) ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 65) end
local function Whoosh(ply) ply:EmitSound("player/shove_0" .. math.random(5) .. ".wav", 65) end

-- one body or thing met by a foot
local function Land(self, tr, dir, dmg, k, spin, kind, much)
	local ent = tr.Entity
	local org = self.organism
	if org.rleg == 1 or org.rlegdislocation then org.painadd = org.painadd + 25 end
	self:EmitSound("weapons/melee/blunt_light" .. math.random(8) .. ".wav")
	local flesh = IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll())
	hg.Hitstop(self, flesh and ent or game.GetWorld(), flesh and 0.07 + 0.09 * k or 0.06, tr.HitPos)
	util.ScreenShake(tr.HitPos, 3 + 5 * k, 22, 0.3, 160)
	if not IsValid(ent) then return end

	local bone = hg.HitPhysBone(ent, tr.HitPos, tr.HitGroup) or tr.PhysicsBone or 0
	local phys = ent:GetPhysicsObjectNum(bone)
	local where = flesh and not ent:IsNPC() and KC.Where(ent, tr.HitPos, bone) or "body"
	if kind == "round" and tr.hgHead then where = "head" end
	-- a heel in the ribs: from the side there is no guard and no stomach to take it
	local ribs = kind == "side" and where == "body" and ent:IsPlayer() and math.abs(Angle(0, ent:EyeAngles().y, 0):Right():Dot(dir)) > 0.55
	if ribs then dmg = dmg * 1.35 end
	if kind == "round" and where == "head" then dmg = dmg * 1.9 end
	local info = DamageInfo()
	info:SetAttacker(self)
	info:SetInflictor(IsValid(self:GetWeapon("weapon_hands_sh")) and self:GetWeapon("weapon_hands_sh") or self)
	info:SetDamage(dmg)
	info:SetDamageForce(dir * dmg)
	info:SetDamageType(ent:GetClass() == "func_breakable_surf" and DMG_SLASH or DMG_CLUB)
	info:SetDamagePosition(tr.HitPos)
	PenetrationGlobal, MaxPenLenGlobal = 1, 1
	local ply = ent:IsPlayer() and ent or flesh and hg.RagdollOwner(ent) or nil
	if flesh and hg.NoteHitKind then hg.NoteHitKind(ply, "kick", 1) end
	-- (who asks: modes/beatdown/sv_beatdown.lua)
	self.hgChargedHit, self.hgChargedHead = kind ~= "sweep" and max(k, 0.01) or nil, where == "head" and kind ~= "sweep"
	ent:TakeDamageInfo(info)
	self.hgChargedHit, self.hgChargedHead = nil, nil
	if not IsValid(ent) then return end
	if flesh then
		hg.HitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", tr.HitPos, 68, math.random(85, 105), 0.8)
		local hurt = IsValid(ply) and ply:Alive() and ply.organism
		if hurt and not hurt.godmode and ribs then
			hurt.chest = min((hurt.chest or 0) + 0.1 + 0.3 * k * math.Rand(0.6, 1), 1)
			hurt.painadd = (hurt.painadd or 0) + 14 + 16 * k
		end
		if hurt and not hurt.godmode and kind == "round" and where == "head" then
			-- a shin at the head with everything behind it: lights out, a cracked skull (the
			-- second one breaks it), the jaw often out of its joint
			hurt.skull = min((hurt.skull or 0) + math.Rand(0.4, 0.62) * min(much or 1, 1.5), 1)
			hurt.jaw = min((hurt.jaw or 0) + math.Rand(0.2, 0.5), 1)
			if math.random() < 0.5 then hurt.jawdislocation = true end
			hurt.brain = min((hurt.brain or 0) + 0.05, 1)
			hurt.painadd = (hurt.painadd or 0) + 45
			hurt.shock = (hurt.shock or 0) + 12
			hurt.disorientation = 8
			hurt.unconUntil = max(hurt.unconUntil or 0, CurTime() + math.Rand(7, 13))
			hurt.needotrub = true
			if hg.BloodMist then hg.BloodMist(ply, tr.HitPos, dir, 7) end
		end
		if not ent:IsNPC() then
			timer.Simple(0, function() if IsValid(ent) and IsValid(self) then KC.Down(self, ent, where, dir, k, spin) end end)
		end
	elseif hgIsDoor(ent) and not ent:GetNoDraw() then
		HitDoor(self, ent, dmg, dir, tr.MatType == MAT_METAL)
	elseif IsValid(phys) then
		phys:ApplyForceOffset(dir * dmg * 260, tr.HitPos)
	end
	return where
end

local BODY = Vector(6, 6, 6)
local PLAYER = FindMetaTable("Player")

local function Begin(self, anim, style, len, adjust, hitAt, fn)
	self:SetNWInt("hg_KickStyle", style)
	self:PlayCustomAnims(anim, true, len, true, adjust)
	local start = self:GetNWFloat("hg_CustomAnimStartTime", 0)
	Rustle(self)
	-- (which way it goes is settled before it lands, as on the screen: cl_kick_pose.lua)
	self.hgKickYaw = self:EyeAngles().y
	timer.Simple(len * 0.33 * 0.5, function() if IsValid(self) then self.hgKickYaw = self:EyeAngles().y end end)
	self.InLegKick = CurTime() + len - adjust
	self:SetNWFloat("InLegKick", CurTime() + len - adjust)
	for _, at in ipairs(istable(hitAt) and hitAt or { hitAt }) do
		timer.Simple(len * 0.33 * at, function()
			if not IsValid(self) or not self:Alive() or IsValid(self.FakeRagdoll) or self:GetNWFloat("hg_CustomAnimStartTime", 0) ~= start then return end
			if not self:IsOnGround() then self:PlayCustomAnims("") return end
			fn(self, at)
		end)
	end
end

local function Aim(self, up, down)
	local ang = self:EyeAngles()
	return Angle(clamp(ang.p, -up, down), self.hgKickYaw or ang.y, 0)
end

local function Strength(self)
	local org = self.organism
	return (0.6 + 0.4 * org.stamina[1] / org.stamina.max) * (self:IsBerserk() and org.berserk * 5 or 1) * (org.legstrength or 1) * (org.superfighter and 1.4 or 1)
end

-- kind: "side", "round" or "hook", k: how far it was charged
function PLAYER:ChargedKick(kind, k)
	if not CanKick(self) then return end
	local org = self.organism
	local tired = 2 - org.stamina[1] / org.stamina.max
	local much = Strength(self)
	org.stamina.subadd = org.stamina.subadd + (22 + 16 * k) / (org.superfighter and 2 or 1)
	self:SetNWFloat("hg_KickPower", k)

	-- the step into it, no further than to where they stand
	local function Hop(me, much, near)
		local way = Aim(me, 0, 0):Forward()
		local mid = me:WorldSpaceCenter()
		local room = util.TraceHull({ start = mid, endpos = mid + way * 130, mins = -BODY, maxs = BODY, filter = { me, hg.GetCurrentCharacter(me) }, mask = MASK_SHOT_HULL }).Fraction * 130
		me:SetVelocity(way * (much * clamp((room - near) / 50, 0, 1)))
	end

	if kind == "hook" then
		local len = 2.05 * tired
		Begin(self, "kick_pistol_base", 11, len, 0.25, { 0.8, 1 }, function(me, at)
			if at < 1 then return Whoosh(me) end
			-- the heel comes round from the left to the right, at the height you look at
			local ang = Aim(me, 22, 32)
			local from = me:EyePos() - vector_up * 3
			for _, yaw in ipairs({ 34, 17, 0, -17 }) do
				local a = Angle(ang.p, ang.y + yaw, 0)
				local tr = util.TraceHull({ start = from, endpos = from + a:Forward() * 74, mins = -BODY, maxs = BODY, filter = { me, hg.GetCurrentCharacter(me) }, mask = MASK_SHOT })
				if tr.Hit and (IsValid(tr.Entity) or yaw == 0) then
					local dir = (Angle(0, ang.y, 0):Right() + Angle(0, ang.y, 0):Forward() * 0.35):GetNormalized()
					Land(me, tr, dir, (13 + 25 * k) * much, k, -(2.5 + 3 * k), "hook")
					return
				end
			end
		end)
	elseif kind == "round" then
		local len = 1.5 * tired
		Begin(self, "kick_pistol_base", 12, len, 0.25, { 0.5, 0.86, 1 }, function(me, at)
			if at < 0.8 then return Hop(me, 210, 44) end
			if at < 1 then return Whoosh(me) end
			-- the shin comes round from the right to the left at the height of a head
			local ang = Aim(me, 26, 40)
			local from = me:EyePos() - vector_up * 2
			local filter = { me, hg.GetCurrentCharacter(me) }
			local best
			for _, yaw in ipairs({ -34, -20, -7, 6, 18 }) do
				local a = Angle(ang.p, ang.y + yaw, 0)
				local tr = util.TraceHull({ start = from, endpos = from + a:Forward() * 72, mins = -BODY, maxs = BODY, filter = filter, mask = MASK_SHOT })
				if tr.Hit and (IsValid(tr.Entity) or yaw == -7) then best = tr break end
			end
			if not best then return end
			-- it is meant for the head: if that is anywhere near the way of the foot, it is what it meets
			local ent = best.Entity
			if IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll()) then
				local b = ent:LookupBone("ValveBiped.Bip01_Head1")
				local head = b and ent:GetBonePosition(b)
				if head and (not ent:IsPlayer() or not ent:Crouching()) and math.abs(head.z - best.HitPos.z) < 15 and head:Distance(from) < 78 then
					local tr = util.TraceLine({ start = from, endpos = head + (head - from):GetNormalized() * 4, filter = filter, mask = MASK_SHOT })
					if tr.Entity == ent then best = tr best.hgHead = true end
				end
			end
			local flat = Angle(0, ang.y, 0)
			local dir = (flat:Right() * -1 + flat:Forward() * 0.45):GetNormalized()
			Land(me, best, dir, 32 * much, k, 2.5, "round", much)
		end)
	else
		-- a jump, turned side on in the air (cl_kick_charge.lua)
		local len = 1.56 * tired
		Begin(self, "kick_pistol_base", 10, len, 0.25, { 0.46, 0.64, 0.84, 1, 1.46 }, function(me, at)
			if at < 0.5 then
				me:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 60, 120, 0.5)
				return Hop(me, 210 + 170 * k, 46)
			end
			if at < 0.7 then return Hop(me, 130 + 70 * k, 46) end
			if at < 1 then return Whoosh(me) end
			if at > 1 then
				me:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 68, 88, 0.8)
				return Rustle(me)
			end
			local ang = Aim(me, 30, 48)
			-- (level, it goes into the ribs)
			local from = me:EyePos() - vector_up * 13
			local tr = util.TraceHull({ start = from, endpos = from + ang:Forward() * 88, mins = -BODY, maxs = BODY, filter = { me, hg.GetCurrentCharacter(me) }, mask = MASK_SHOT })
			if not tr.Hit then return end
			local dir = Angle(0, ang.y, 0):Forward()
			Land(me, tr, dir, (14 + 24 * k) * much, k, 0, "side")
			if not IsValid(tr.Entity) or not (tr.Entity:IsPlayer() or tr.Entity:IsRagdoll()) then me:SetVelocity(dir * -220) end
		end)
	end
end

-- out of a crouch: one hand on the floor and the leg swept round at the ankles
function PLAYER:LegSweep()
	if not CanKick(self) then return end
	local org = self.organism
	local tired = 2 - org.stamina[1] / org.stamina.max
	local much = Strength(self)
	org.stamina.subadd = org.stamina.subadd + 16 / (org.superfighter and 2 or 1)
	local met = {}
	Begin(self, "kick_pistol_base_crouch", 9, 1.65 * tired, 0.25, { 0.76, 0.84, 0.92, 1, 1.08, 1.17 }, function(me, at)
		if at < 0.8 then return Whoosh(me) end
		local yaw = me.hgKickYaw or me:EyeAngles().y
		-- it goes round from the right to the left (the same arc as on the screen)
		local now = Lerp((at - 0.84) / 0.33, -76, 38)
		local from = me:GetPos() + vector_up * 7
		for _, off in ipairs({ -20, 0, 20 }) do
			local a = Angle(0, yaw + now + off, 0)
			local tr = util.TraceHull({ start = from, endpos = from + a:Forward() * 58, mins = Vector(-5, -5, -4), maxs = Vector(5, 5, 8), filter = { me, hg.GetCurrentCharacter(me), unpack(met) }, mask = MASK_SHOT_HULL })
			local ent = tr.Entity
			-- (somebody it has met already is a ragdoll by now)
			local whose = IsValid(ent) and ent:IsRagdoll() and hg.RagdollOwner(ent)
			if IsValid(whose) and table.HasValue(met, whose) then
				met[#met + 1] = ent
			elseif IsValid(ent) then
				met[#met + 1] = ent
				local dir = Angle(0, yaw + now + 90, 0):Forward()
				if (ent:IsPlayer() or ent:IsRagdoll()) and hg.NoteHitKind then hg.NoteHitKind(ent:IsPlayer() and ent or hg.RagdollOwner(ent), "kick", 1) end
				if ent:IsPlayer() then
					-- both feet are gone, whatever they were doing
					Land(me, tr, dir, 6 * much, 0.45, 0, "sweep")
				elseif not hgIsDoor(ent) then
					Land(me, tr, dir, 5 * much, 0.1, 0, "sweep")
				end
				return
			end
		end
	end)
end