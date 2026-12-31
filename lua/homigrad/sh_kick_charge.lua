-- Kicks that are charged by holding the kick key (full after four seconds), and the leg
-- sweep out of a crouch.
--
-- Let go early it is the ordinary kick. Charged it is a side kick (into the ribs of somebody
-- who has their side to you it hurts most), charged all the way a roundhouse to the head, and
-- with A or D pressed once meanwhile (nothing in the hands) a spinning hook kick, with S an axe
-- kick, with W the side kick again. Where it lands decides how they go down.
-- Jumping with it wound up and letting go in the air: both feet at once, a flying roundhouse or a
-- flying hook. You come down on your side or on your seat after those.
-- Looking down at the floor or at somebody who lies there it is a stomp: one leg drawn up high and
-- driven down, charged all the way a jump, and both feet come down on it together. On a head it may take the head off, on a curb every second time.
-- The bodies are posed in cl_kick_charge.lua, the ordinary kick is legkick/sv_legkick.lua.

hg = hg or {}
hg.KickCharge = hg.KickCharge or {}
local KC = hg.KickCharge
KC.TIME = 4
KC.TAP = 0.18  -- shorter than this it was only pressed
KC.LEAST = 0.2 -- charged less than this it is the ordinary kick
KC.FULL = 0.97 -- charged this far it is the roundhouse
KC.SIDE, KC.HOOK, KC.AXE = 0, 1, 2
KC.AIR = 0.34 -- (seconds until a flying kick meets something)
KC.SOFT = { dmg = 0.55, push = 0.5, less = 0.35 } -- the side kick of everybody who is not a brawler

local clamp, max, min, abs = math.Clamp, math.max, math.min, math.abs

-- which one it is going to be: "side", "round", "hook", "axe", "stomp", "slam", "fly", "flyround", "flyhook"
-- The roundhouse, the two-foot stomp and everything in the air belong to the brawler traitor
function KC.Brawler(ply)
	if SERVER then return hg.IsBrawler and hg.IsBrawler(ply) or false end
	return ply:GetNWBool("hg_Brawler", false)
end

function KC.Kind(ply, k)
	if not KC.Brawler(ply) then k = min(k, KC.FULL - 0.01) end
	if KC.Stomping(ply) and ply:IsOnGround() then return k >= KC.FULL and "slam" or "stomp" end
	local sel = ply:GetNWInt("hg_KickSel", 0)
	local kind = sel == KC.HOOK and KC.CanSpin(ply) and "hook" or sel == KC.AXE and "axe" or k >= KC.FULL and "round" or "side"
	if not ply:IsOnGround() then return kind == "round" and "flyround" or kind == "hook" and "flyhook" or "fly" end
	return kind
end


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

-- Looking down far enough for a stomp: at the floor before the feet, or at a body lying there
function KC.Stomping(ply)
	local p = math.NormalizeAngle(ply:EyeAngles().p)
	if p >= 56 then return true end
	if p < 34 then return false end
	local now = CurTime()
	if (ply.hgStompLook or 0) > now and ply.hgStompLook < now + 0.2 then return ply.hgStompSees end
	ply.hgStompLook, ply.hgStompSees = now + 0.12, false
	local eye, aim = ply:EyePos(), ply:EyeAngles():Forward()
	for _, rag in ipairs(ents.FindInSphere(ply:GetPos(), 80)) do
		if rag:IsRagdoll() then
			for _, name in ipairs({ "Head1", "Spine2", "Pelvis" }) do
				local b = rag:LookupBone("ValveBiped.Bip01_" .. name)
				local at = b and rag:GetBonePosition(b)
				if at and (at - ply:GetPos()):Length2DSqr() < 4600 and util.DistanceToLine(eye, eye + aim * 130, at) < 15 then ply.hgStompSees = true return true end
			end
		end
	end
	return false
end

hook.Add("HG_MovementCalc_2", "hg_kick_charge", function(mul, ply, cmd, mv)
	local c = KC.Of(ply)
	if not c then return end
	mul[1] = mul[1] * (0.66 - 0.18 * c) -- (slower than this it was a shuffle, not a walk)
	if cmd then cmd:RemoveKey(IN_SPEED) end
	if mv then mv:RemoveKey(IN_SPEED) end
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

local function CanKick(ply, air)
	local org = ply.organism
	if not ply:Alive() or not org or not org.stamina or IsValid(ply.FakeRagdoll) or ply:InVehicle() then return false end
	if not air and not ply:IsOnGround() or ply:GetNWFloat("InLegKick", 0) > CurTime() or ply:GetNWBool("TauntStopMoving", false) then return false end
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
	ply:SetNWInt("hg_KickSel", KC.SIDE)
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 60, 85)
	return true
end

function KC.Release(ply)
	local at = ply.hgKickCharge
	if not at then return end
	KC.Stop(ply)
	local k = clamp((CurTime() - at) / KC.TIME, 0, 1)
	local kind = KC.Kind(ply, k)
	if not ply:IsOnGround() then
		if KC.Brawler(ply) and CanKick(ply, true) then ply:FlyingKick(kind, k) end
		return
	end
	if k < KC.LEAST then return ply:LegAttack() end
	if not CanKick(ply) then return end
	if kind == "slam" then return ply:ChargedStomp(k) end
	if kind == "stomp" then return ply:LegStomp(k) end
	ply:ChargedKick(kind, k)
end

-- pressed once is enough
local PICK = { [IN_MOVELEFT] = KC.HOOK, [IN_MOVERIGHT] = KC.HOOK, [IN_FORWARD] = KC.SIDE, [IN_BACK] = KC.AXE }
hook.Add("KeyPress", "hg_kick_pick", function(ply, key)
	local sel = PICK[key]
	if not sel or not ply.hgKickCharge or ply:GetNWInt("hg_KickSel", 0) == sel then return end
	if sel == KC.HOOK and not KC.CanSpin(ply) then return end
	ply:SetNWInt("hg_KickSel", sel)
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55, 105, 0.6)
end)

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
		local brawler = KC.Brawler(ply)
		if ply:GetNWBool("hg_Brawler", false) ~= brawler then ply:SetNWBool("hg_Brawler", brawler) end
		local at = ply.hgKickCharge
		if at then
			local org = ply.organism
			if not ply:Alive() or not org or org.otrub or IsValid(ply.FakeRagdoll) or ply:IsOnGround() and ply:Crouching() then
				KC.Stop(ply)
			elseif not ply:IsOnGround() and (ply.hgKickAirAt or 0) > 0 and CurTime() - ply.hgKickAirAt > 1.3 then
				KC.Stop(ply)
			else
				ply.hgKickAirAt = not ply:IsOnGround() and (ply.hgKickAirAt or CurTime()) or nil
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

-- A charged kick opens it, locked or not, and now and then it is not the lock that gives but the hinges
local function HitDoor(self, ent, dmg, dir, metal, k)
	k = clamp(k or 0, 0, 1)
	ent.HP = (ent.HP or 200) - dmg * (metal and 1 or 2)
	ent:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(4) .. ".wav", 80, metal and 80 or 95)
	if metal then ent:EmitSound("physics/metal/metal_solid_impact_hard" .. math.random(4, 5) .. ".wav", 80, 85, 0.7) end
	util.ScreenShake(ent:WorldSpaceCenter(), 2 + 4 * k, 20, 0.35, 260)
	local off = (0.08 + 0.34 * k) * (metal and 0.3 or 1) * (KC.Brawler(self) and 1.5 or 1)
	if (ent.HP <= 0 or math.random() < off) and hook.Run("hg_CanDestroyDoor", ent, self, self:EyePos(), 1, 1) ~= false then
		dir = Vector(dir.x, dir.y, max(dir.z, 0) + 0.12)
		hgBlastThatDoor(ent, dir * (170 + 260 * k))
		return
	end
	if DoorIsOpen2(ent) then return end
	ent:Fire("Unlock")
	-- (it takes the lock a moment to know that it is open)
	timer.Simple(0.03, function()
		if not IsValid(ent) or not IsValid(self) then return end
		if ent.FastOpenDoor then ent:FastOpenDoor(self, 5, true) end
		local old = self:GetName()
		self:SetName("hg_kick_" .. self:EntIndex())
		ent:Fire(ent:GetClass() == "prop_door_rotating" and "OpenAwayFrom" or "Open", self:GetName(), 0, self, self)
		timer.Simple(0.1, function() if IsValid(self) then self:SetName(old) end end)
		ent:EmitSound("physics/wood/wood_box_impact_hard3.wav", 80)
	end)
end

-- the same as the ordinary kick (legkick/sv_legkick.lua)
local function Rustle(ply) ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 65) end
local function Whoosh(ply) ply:EmitSound("player/shove_0" .. math.random(5) .. ".wav", 65) end

-- one body or thing met by a foot
local function Land(self, tr, dir, dmg, k, spin, kind, much)
	local ent = tr.Entity
	local org = self.organism
	-- the leg was caught (melee_combat/sv_melee_combat.lua)
	if hg.MeleeCombat and hg.MeleeCombat.TryCatchKick and hg.MeleeCombat.TryCatchKick(self, ent, tr, k) then return end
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
			timer.Simple(0, function()
				if not IsValid(ent) or not IsValid(self) then return end
				if kind == "two" then return hg.DropLaunch(ent, dir, k * 0.55) end
				-- (from above: they are not thrown anywhere, they drop where they stand)
				KC.Down(self, ent, where, dir, kind == "axe" and k * 0.25 or kind == "side" and not KC.Brawler(self) and k * KC.SOFT.push - KC.SOFT.less or k, spin)
			end)
		end
	elseif hgIsDoor(ent) and not ent:GetNoDraw() then
		HitDoor(self, ent, dmg, dir, tr.MatType == MAT_METAL, k)
	elseif IsValid(phys) then
		phys:ApplyForceOffset(dir * dmg * 260, tr.HitPos)
	end
	return where
end

local BODY = Vector(6, 6, 6)
local PLAYER = FindMetaTable("Player")

-- unit: what part of the whole it takes until it hits (cl_kick_pose.lua), air: off the floor
local function Begin(self, anim, style, len, adjust, hitAt, fn, unit, air)
	unit = unit or 0.33
	self:SetNWInt("hg_KickStyle", style)
	self:PlayCustomAnims(anim, true, len, true, adjust)
	local start = self:GetNWFloat("hg_CustomAnimStartTime", 0)
	Rustle(self)
	-- (which way it goes is settled before it lands, as on the screen: cl_kick_pose.lua)
	self.hgKickYaw = self:EyeAngles().y
	timer.Simple(len * unit * 0.5, function() if IsValid(self) then self.hgKickYaw = self:EyeAngles().y end end)
	self.InLegKick = CurTime() + len - adjust
	self:SetNWFloat("InLegKick", CurTime() + len - adjust)
	for _, at in ipairs(istable(hitAt) and hitAt or { hitAt }) do
		timer.Simple(len * unit * at, function()
			if not IsValid(self) or not self:Alive() or IsValid(self.FakeRagdoll) or self:GetNWFloat("hg_CustomAnimStartTime", 0) ~= start then return end
			if not air and not self:IsOnGround() then self:PlayCustomAnims("") return end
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
	elseif kind == "axe" then
		-- straight up over their head and the heel down on it
		Begin(self, "kick_pistol_base", 17, 1.75 * tired, 0.25, { 0.3, 0.82, 1 }, function(me, at)
			if at < 0.5 then return Hop(me, 170, 40) end
			if at < 1 then return Whoosh(me) end
			local ang = Aim(me, 10, 20)
			local flat = Angle(0, ang.y, 0):Forward()
			local from = me:EyePos() + vector_up * 12
			local filter = { me, hg.GetCurrentCharacter(me) }
			local best
			for _, far in ipairs({ 40, 30, 50, 22 }) do
				local top = from + flat * far
				local tr = util.TraceHull({ start = top, endpos = top - vector_up * 52, mins = Vector(-5, -5, -3), maxs = Vector(5, 5, 3), filter = filter, mask = MASK_SHOT })
				if IsValid(tr.Entity) then best = tr break end
			end
			if not best then return end
			local ent = best.Entity
			Land(me, best, (flat * 0.4 - vector_up):GetNormalized(), (20 + 28 * k) * much, k, 0, "axe", much)
			local ply = IsValid(ent) and (ent:IsPlayer() and ent or ent:IsRagdoll() and hg.RagdollOwner(ent))
			local hurt = IsValid(ply) and ply:Alive() and ply.organism
			if hurt and not hurt.godmode then
				-- a heel on the crown of the head or on the collarbone
				hurt.skull = min((hurt.skull or 0) + math.Rand(0.12, 0.3) * k * much, 1)
				hurt.disorientation = min((hurt.disorientation or 0) + 2 + 3 * k, 8)
				hurt.painadd = (hurt.painadd or 0) + 14 + 18 * k
				if k > 0.7 and math.random() < 0.55 then hurt.needotrub = true end
			end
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
			Land(me, tr, dir, (14 + 24 * k) * much * (KC.Brawler(me) and 1 or KC.SOFT.dmg), k, 0, "side")
			if not IsValid(tr.Entity) or not (tr.Entity:IsPlayer() or tr.Entity:IsRagdoll()) then me:SetVelocity(dir * -220) end
		end)
	end
end

-- A dropkick: no stumbling about, the whole body leaves the ground and flies (sh_mightyfootengaged.lua,
-- fake/sv_ragdoll_kick_damage.lua). k 0..1
function hg.DropLaunch(ent, dir, k)
	local ply = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent)
	local rag = ent
	dir = Vector(dir.x, dir.y, 0):GetNormalized()
	if IsValid(ply) and ply:Alive() then
		ply.hgNoStumble = CurTime() + 2
		if not IsValid(ply.FakeRagdoll) then hg.Fake(ply, nil, nil, true) end
		rag = ply.FakeRagdoll
		if IsValid(rag) and hg.IsStumbling and hg.IsStumbling(ply) then hg.StopRagdollStumble(rag, "dropkicked") end
	end
	if not IsValid(rag) or not rag:IsRagdoll() or (rag.hgDropFly or 0) > CurTime() then return end
	rag.hgDropFly = CurTime() + 0.6
	local function Fly(much)
		if not IsValid(rag) then return end
		Each(rag, function(phys, part)
			local v = part == "body" and dir * (430 + 330 * k) + vector_up * (150 + 90 * k)
				or part == "legs" and dir * (330 + 280 * k) + vector_up * (190 + 110 * k)
				or part == "head" and dir * (340 + 270 * k) + vector_up * (110 + 60 * k)
				or dir * (290 + 260 * k) + vector_up * 140
			phys:Wake()
			phys:SetVelocity(phys:GetVelocity() * 0.15 + v * much)
		end)
	end
	Fly(1)
	timer.Simple(0.03, function() Fly(0.95) end)
end

---------------------------------------------------------------------------
-- the stomp: a jump and both feet at once
---------------------------------------------------------------------------
local cvOff = CreateConVar("hg_stomp_head_chance", "10", FCVAR_ARCHIVE, "One in how many charged stomps on a head takes it off (0 = never)", 0, 1000)
local cvCurb = CreateConVar("hg_stomp_head_chance_curb", "2", FCVAR_ARCHIVE, "The same for a head that lies on a curb, a step, another body", 0, 1000)
local REACH = 58 -- how far from the feet the spot may be

-- the head that is meant (whether it lies on something or not), or the spot on a body or the floor
local function StompSpot(self)
	local feet, eye, aim = self:GetPos(), self:EyePos(), self:GetAimVector()
	local best, at, near
	for _, rag in ipairs(ents.FindInSphere(feet, REACH + 40)) do
		local head = rag:IsRagdoll() and hg.StompHeadPos and hg.StompHeadPos(rag)
		if head and (head - feet):Length2DSqr() <= REACH * REACH and abs(head.z - feet.z) < 28 then
			local off = util.DistanceToLine(eye, eye + aim * 130, head)
			if off < 14 and (not near or off < near) and not util.TraceLine({ start = eye, endpos = head, mask = MASK_SOLID_BRUSHONLY, filter = self }).Hit then best, at, near = rag, head, off end
		end
	end
	if best then return at, best end
	local tr = util.TraceHull({ start = eye, endpos = eye + aim * 130, mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4), filter = { self, hg.GetCurrentCharacter(self) }, mask = MASK_SHOT })
	local off = tr.HitPos - feet
	off.z = 0
	if off:Length() > REACH then off = off:GetNormalized() * REACH end
	at = feet + off
	local down = util.TraceLine({ start = at + vector_up * 30, endpos = at - vector_up * 24, filter = { self, hg.GetCurrentCharacter(self) }, mask = MASK_SHOT_HULL })
	at.z = down.Hit and not down.StartSolid and down.HitPos.z or feet.z
	return at
end

local function StompDamage(self, ent, pos, dmg, pen)
	local info = DamageInfo()
	info:SetAttacker(self)
	info:SetInflictor(IsValid(self:GetWeapon("weapon_hands_sh")) and self:GetWeapon("weapon_hands_sh") or self)
	info:SetDamage(dmg)
	info:SetDamageForce(vector_up * -60)
	info:SetDamageType(DMG_CLUB)
	info:SetDamagePosition(pos)
	PenetrationGlobal, MaxPenLenGlobal = pen, pen
	ent:TakeDamageInfo(info)
	PenetrationGlobal, MaxPenLenGlobal = nil, nil
end

-- is it this stomp that takes the head off. curb: it lies on something
-- (both feet at once: much more often)
local function TakesHead(self, curb, full)
	if self.hgStompForce ~= nil then return self.hgStompForce end
	local one = (curb and cvCurb or cvOff):GetInt()
	return one > 0 and math.Rand(0, one) < (full and 2.6 or 1)
end

local function StompOnHead(self, rag, k, much)
	local pos = hg.StompHeadPos(rag)
	if not pos then return false end
	local owner = hg.RagdollOwner(rag)
	local org = IsValid(owner) and owner:Alive() and owner.organism or rag.organism
	local god = org and org.godmode
	local curb = hg.StompQuality(rag) ~= nil
	local off = not god and TakesHead(self, curb, k >= KC.FULL)
	if IsValid(owner) and hg.NoteHitKind then hg.NoteHitKind(owner, "kick", 1) end
	self.hgChargedHit, self.hgChargedHead = max(k, 0.01), true
	-- (on a curb it is the curb stomp there always was, teeth and all: sv_curbstomp.lua)
	if not curb or not hg.TryStompHead(self, rag) then
		StompDamage(self, rag, pos + vector_up * 5, (30 + 45 * k) * much, 3)
		if hg.BloodMist then hg.BloodMist(IsValid(owner) and owner or rag, pos, vector_up, 5 + 6 * k) end
		util.Decal("Blood", pos + vector_up * 4, pos - vector_up * 24, rag)
	end
	self.hgChargedHit, self.hgChargedHead = nil, nil
	if IsValid(owner) and owner:Alive() and org and not god then
		org.skull = min((org.skull or 0) + (0.2 + 0.35 * k) * min(much, 1.5), 1)
		org.jaw = min((org.jaw or 0) + math.Rand(0.1, 0.4) * (0.5 + k), 1)
		org.brain = min((org.brain or 0) + 0.02 + 0.05 * k, 1)
		org.painadd = (org.painadd or 0) + 20 + 25 * k
		org.disorientation = 8
		if k > 0.5 then org.unconUntil = max(org.unconUntil or 0, CurTime() + math.Rand(5, 11)) org.needotrub = true end
	end
	KC.StompSound(pos, off or k > 0.6, true)
	if off and IsValid(rag) then
		-- the head goes to pieces under the heels (a boot does not cut it off)
		local way = Angle(0, (self.hgKickYaw or self:EyeAngles().y) + math.random(-50, 50), 0):Forward()
		hg.ExplodeHead(rag, way + vector_up * 0.25)
	end
	return true, off, curb
end

-- A flying one: jumped with it wound up and let go in the air. "fly": turned on the side, both feet
-- at once, and down on that side. "flyround" and "flyhook": round, and down on the seat.

-- Nobody lands on their feet after the two-foot one and the roundhouse: once the legs have done
-- their work the body just falls (fake), lying in the air the way it was seen to
function KC.Drop(me, kind)
	local vel = me:GetVelocity()
	me:PlayCustomAnims("")
	me.InLegKick = 0
	me:SetNWFloat("InLegKick", 0)
	hg.Fake(me, nil, nil, true)
	local rag = me.FakeRagdoll
	if not IsValid(rag) then return end
	local bone = rag:LookupBone("ValveBiped.Bip01_Pelvis")
	local hip = rag:GetPhysicsObjectNum(bone and max(rag:TranslateBoneToPhysBone(bone), 0) or 0)
	if not IsValid(hip) then return end
	local yaw = Angle(0, me.hgKickYaw or me:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local mid = hip:GetPos()
	-- the feet go where they kicked, the head back: only with room for both
	local filter = { me, rag }
	local function Room(way) return util.TraceLine({ start = mid, endpos = mid + way * 44, filter = filter, mask = MASK_PLAYERSOLID }).Fraction * 44 end
	local front, back = Room(f), Room(-f)
	local lie = front + back >= 80
	local shift = lie and f * ((front < 44 and front - 44 or 0) + (back < 44 and 44 - back or 0)) or vector_origin
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local p = rag:GetPhysicsObjectNum(i)
		if IsValid(p) then
			if lie then
				local off, ang = p:GetPos() - mid, p:GetAngles()
				local function Turn(axis, deg)
					ang:RotateAroundAxis(axis, deg)
					local a = off:Angle()
					a:RotateAroundAxis(axis, deg)
					off = a:Forward() * off:Length()
				end
				Turn(r, kind == "fly" and 72 or 48)
				if kind == "fly" then Turn(f, 70) end
				p:SetPos(mid + off + shift)
				p:SetAngles(ang)
			end
			p:SetVelocity(vel)
			p:Wake()
		end
	end
	Rustle(me)
end

function PLAYER:FlyingKick(kind, k)
	local org = self.organism
	local much = Strength(self)
	k = max(k, 0.25)
	org.stamina.subadd = org.stamina.subadd + (28 + 16 * k) / (org.superfighter and 2 or 1)
	self:SetNWFloat("hg_KickPower", k)
	local flat = Angle(0, self:EyeAngles().y, 0)
	self:SetVelocity(flat:Forward() * (110 + 120 * k) + vector_up * max(90 - self:GetVelocity().z * 0.5, 0))
	Whoosh(self)
	local style = kind == "flyround" and 19 or kind == "flyhook" and 20 or 18
	local len = kind == "fly" and 2.7 or 2.6
	Begin(self, "kick_pistol_base", style, len, 0.15, { 0.8, 1, 1.12, 1.35, 1.9, 4.6 }, function(me, at)
		if at < 1 then return Whoosh(me) end
		if at > 4 then return Rustle(me) end
		if at > 1.5 then
			me:EmitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", 72, 92, 0.8)
			util.ScreenShake(me:GetPos(), 3, 18, 0.3, 90)
			return Rustle(me)
		end
		if at > 1.3 then
			if kind ~= "flyhook" then KC.Drop(me, kind) end
			return
		end
		if me.hgFlyHit and at > 1 then return end
		me.hgFlyHit = nil
		local ang = Aim(me, 26, 48)
		local filter = { me, hg.GetCurrentCharacter(me) }
		-- (they are higher up than whoever it is meant for: whatever is under the legs is met as well)
		local tall = min(me:GetPos().z - util.TraceLine({ start = me:GetPos(), endpos = me:GetPos() - vector_up * 60, filter = filter, mask = MASK_PLAYERSOLID }).HitPos.z, 45)
		local from = me:EyePos() - vector_up * ((kind == "fly" and 22 or 6) + tall * 0.75)
		local size = Vector(7, 7, 9 + tall * 0.25)
		for _, yaw in ipairs(kind == "fly" and { 0, 7, -7 } or kind == "flyround" and { -30, -16, -4, 8, 20 } or { 30, 16, 4, -8, -20 }) do
			local a = Angle(ang.p, ang.y + yaw, 0)
			local tr = util.TraceHull({ start = from, endpos = from + a:Forward() * (kind == "fly" and 92 or 78), mins = -size, maxs = size, filter = filter, mask = MASK_SHOT })
			if IsValid(tr.Entity) or tr.Hit and yaw == 0 then
				me.hgFlyHit = true
				local f, r = Angle(0, ang.y, 0):Forward(), Angle(0, ang.y, 0):Right()
				if kind == "fly" then
					Land(me, tr, f, (22 + 30 * k) * much, k, 0, "two", much)
					-- they push off each other
					me:SetVelocity(-f * 90)
				elseif kind == "flyround" then
					Land(me, tr, (f * 0.6 - r):GetNormalized(), (26 + 12 * k) * much, max(k, 0.6), 3, KC.Where(tr.Entity, tr.HitPos, tr.PhysicsBone) == "head" and "round" or "hook", much)
				else
					Land(me, tr, (f * 0.5 + r):GetNormalized(), (20 + 28 * k) * much, k, -(3 + 3 * k), "hook", much)
				end
				return
			end
		end
	end, 0.34 / len, true)
end

-- the blow of a heel on something that lies on the floor: bone, meat and what is in it
function KC.StompSound(pos, hard, head)
	sound.Play("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav", pos, 80, math.random(72, 86), 1)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", pos, 80, math.random(66, 80), 1)
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", pos, 82, math.random(68, 84), 1)
	if not head then return end
	timer.Simple(0.03, function() sound.Play("bones/bone" .. math.random(8) .. ".mp3", pos, 80, math.random(98, 118), 0.9) end)
	if hard then
		sound.Play("physics/flesh/flesh_bloody_break.wav", pos, 82, math.random(70, 84), 1)
		timer.Simple(0.09, function() sound.Play("physics/flesh/flesh_bloody_impact_hard1.wav", pos, 74, math.random(72, 88), 0.8) end)
	end
end

-- One leg drawn up as high as it goes and driven down with all the weight behind it: what a stomp is
-- that was not charged all the way. In the face it takes the jaw and the teeth
function PLAYER:LegStomp(k)
	local org = self.organism
	local tired = 2 - org.stamina[1] / org.stamina.max
	local much = Strength(self)
	org.stamina.subadd = org.stamina.subadd + (14 + 14 * k) / (org.superfighter and 2 or 1)
	self:SetNWFloat("hg_KickPower", k)
	local spot, rag = StompSpot(self)
	self:SetNWVector("hg_StompAt", spot)
	Begin(self, "kick_pistol_base", math.random(14, 16), 1.7 * tired, 0.25, { 0.4, 0.84, 1 }, function(me, at)
		local head = IsValid(rag) and hg.StompHeadPos(rag)
		if at < 0.5 then
			if head and (head - me:GetPos()):Length2D() < REACH then spot = head me:SetNWVector("hg_StompAt", spot) end
			local way = spot - me:GetPos()
			way.z = 0
			local far = way:Length() - 20
			if far > 2 then me:SetVelocity(way:GetNormalized() * min(far * 7 + 30, 300)) end
			return
		end
		if at < 1 then return Whoosh(me) end
		if org.rleg == 1 or org.rlegdislocation then org.painadd = org.painadd + 25 end
		me:EmitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", 75, 80, 0.9)
		util.ScreenShake(spot, 3 + 5 * k, 24, 0.35, 180)
		if head and head:DistToSqr(spot) < 16 * 16 then
			local owner = hg.RagdollOwner(rag)
			local o = IsValid(owner) and owner:Alive() and owner.organism or rag.organism
			local on = StompOnHead(me, rag, k * 0.7, much)
			if on then
				if o and not o.godmode then
					o.jaw = min((o.jaw or 0) + math.Rand(0.45, 0.8), 1)
					if math.random() < 0.88 then o.jawdislocation = true end
					if hg.organism and hg.organism.KnockTeeth then hg.organism.KnockTeeth(o, math.random(4, 9), { dir = Vector(0, 0, 0.5), speed = 110 }) end
				end
				if IsValid(rag) and hg.StompStop then hg.StompStop(me, rag, head, 0.1 + 0.09 * k) end
				return
			end
		end
		local tr = util.TraceHull({ start = spot + vector_up * 30, endpos = spot - vector_up * 6, mins = Vector(-5, -5, -2), maxs = Vector(5, 5, 2), filter = { me, hg.GetCurrentCharacter(me) }, mask = MASK_SHOT })
		local ent = tr.Entity
		if not IsValid(ent) then
			me:EmitSound("physics/concrete/concrete_impact_soft" .. math.random(3) .. ".wav", 68, 85, 0.7)
			return
		end
		local flesh = ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll()
		local whose = ent:IsRagdoll() and hg.RagdollOwner(ent) or ent
		if flesh and hg.NoteHitKind and IsValid(whose) and whose:IsPlayer() then hg.NoteHitKind(whose, "kick", 1) end
		me.hgChargedHit = max(k, 0.01)
		StompDamage(me, ent, tr.HitPos, (16 + 26 * k) * much, 2)
		me.hgChargedHit = nil
		if not IsValid(ent) then return end
		local phys = ent:GetPhysicsObjectNum(tr.PhysicsBone or 0)
		if IsValid(phys) then phys:Wake() phys:AddVelocity(vector_up * -(flesh and 220 or 120)) end
		if flesh then
			KC.StompSound(spot, k > 0.6)
			if hg.StompStop then hg.StompStop(me, ent, spot, 0.09 + 0.08 * k) end
		end
	end)
end

-- k: how far it was charged
function PLAYER:ChargedStomp(k)
	if not CanKick(self) then return end
	local org = self.organism
	local tired = 2 - org.stamina[1] / org.stamina.max
	local much = Strength(self)
	org.stamina.subadd = org.stamina.subadd + (24 + 18 * k) / (org.superfighter and 2 or 1)
	self:SetNWFloat("hg_KickPower", k)
	local spot, rag = StompSpot(self)
	self:SetNWVector("hg_StompAt", spot)

	Begin(self, "kick_pistol_base", 13, 1.95 * tired, 0.25, { 0.4, 0.82, 1, 1.5 }, function(me, at)
		if at < 0.5 then
			me:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 60, 115, 0.5)
			-- (they may have rolled a little: it still goes for the head)
			local head = IsValid(rag) and hg.StompHeadPos(rag)
			if head and (head - me:GetPos()):Length2D() < REACH + 10 then spot = head me:SetNWVector("hg_StompAt", spot) end
			-- the leap: until the spot is right before the feet
			local way = spot - me:GetPos()
			way.z = 0
			local far = way:Length() - 12
			if far > 2 then
				way:Normalize()
				local mid = me:WorldSpaceCenter() + vector_up * 6
				local free = util.TraceHull({ start = mid, endpos = mid + way * far, mins = -BODY, maxs = BODY, filter = { me, hg.GetCurrentCharacter(me), rag }, mask = MASK_PLAYERSOLID }).Fraction
				me:SetVelocity(way * min(far * free * 8 + 40, 420))
			end
			return
		end
		if at < 1 then return Whoosh(me) end
		if at > 1 then return Rustle(me) end

		if org.rleg == 1 or org.rlegdislocation then org.painadd = org.painadd + 25 end
		if org.lleg == 1 or org.llegdislocation then org.painadd = org.painadd + 25 end
		me:EmitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", 75, 78, 0.9)
		me:EmitSound("weapons/melee/blunt_light" .. math.random(8) .. ".wav")
		util.ScreenShake(spot, 4 + 6 * k, 24, 0.4, 220)

		local head = IsValid(rag) and hg.StompHeadPos(rag)
		if head and head:DistToSqr(spot) < 18 * 18 then
			local on, off = StompOnHead(me, rag, k, much)
			if on then
				if IsValid(rag) then
					local num = hg.HitPhysBone and hg.HitPhysBone(rag, head, HITGROUP_HEAD)
					local phys = not off and num and rag:GetPhysicsObjectNum(num)
					if IsValid(phys) then phys:AddVelocity(Vector(0, 0, -260)) end
					if hg.StompStop then hg.StompStop(me, rag, head, 0.12 + 0.09 * k) end
				end
				return
			end
		end

		-- whoever and whatever else is under it
		local met
		for _, ent in ipairs(ents.FindInSphere(spot + vector_up * 5, 17)) do
			if ent == me or ent == me.FakeRagdoll or ent:IsWeapon() and IsValid(ent:GetOwner()) then continue end
			if ent:IsPlayer() and (not ent:Alive() or IsValid(ent.FakeRagdoll)) then continue end
			local flesh = ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll()
			if not flesh and not IsValid(ent:GetPhysicsObject()) then continue end
			local pos, phys, near = ent:NearestPoint(spot), ent:GetPhysicsObject(), nil
			if ent:IsRagdoll() then
				for i = 0, ent:GetPhysicsObjectCount() - 1 do
					local p = ent:GetPhysicsObjectNum(i)
					local d = IsValid(p) and p:GetPos():DistToSqr(spot)
					if d and (not near or d < near) then near, phys, pos = d, p, p:GetPos() end
				end
				if not near or near > 20 * 20 then continue end
			end
			local whose = ent:IsRagdoll() and hg.RagdollOwner(ent) or ent
			if flesh and hg.NoteHitKind and IsValid(whose) and whose:IsPlayer() then hg.NoteHitKind(whose, "kick", 1) end
			me.hgChargedHit = max(k, 0.01)
			StompDamage(me, ent, pos + vector_up * 4, (18 + 30 * k) * much, 2)
			me.hgChargedHit = nil
			if not IsValid(ent) then continue end
			met = met or flesh and ent
			if IsValid(phys) then phys:Wake() phys:AddVelocity(vector_up * -(flesh and 220 or 120)) end
			if IsValid(whose) and whose:IsPlayer() and whose:Alive() and whose.organism and not whose.organism.godmode then
				-- all of your weight at once: the air goes out of them
				local o = whose.organism
				o.painadd = (o.painadd or 0) + 10 + 16 * k
				if o.o2 and o.o2[1] then o.o2[1] = max(o.o2[1] - 4 - 7 * k, 7) end
				if ent:IsPlayer() then timer.Simple(0, function() if IsValid(ent) and IsValid(me) then KC.Down(me, ent, "body", Angle(0, me:EyeAngles().y, 0):Forward(), k * 0.4, 0) end end) end
			end
		end
		if met then
			KC.StompSound(spot, true)
			if hg.StompStop then hg.StompStop(me, met, spot, 0.1 + 0.08 * k) end
		else
			me:EmitSound("physics/concrete/concrete_impact_soft" .. math.random(3) .. ".wav", 68, 80, 0.7)
		end
	end)
end

-- stomp_test [charge 0-1] [off / on]: a charged stomp where you look; off: the head comes off, on: it stays
concommand.Add("stomp_test", function(ply, _, args)
	if not IsValid(ply) or not (game.SinglePlayer() or ply:IsAdmin()) then return end
	ply.hgStompForce = args[2] == "off" and true or args[2] == "on" and false or nil
	ply:ChargedStomp(clamp(tonumber(args[1] or "") or 1, 0, 1))
	timer.Simple(3, function() if IsValid(ply) then ply.hgStompForce = nil end end)
end)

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