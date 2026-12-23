--[[ Fists while ragdolled ("fake")
	In fake with empty hands:
	  R   = raise / lower the fists (the meleecity fists, weapon_hg_coolhands,
	        or the original weapon_hands_sh when present)
	  LMB = punch, left and right hand alternate (a right after a pause is a heavy one)
	  RMB = two-handed shove / push (no blocking while ragdolled)
	  hold CTRL = the fists stay up but stop punching/shoving; LMB/RMB
	              become the fake leg kicks, exactly like the melee weapons
	  while the fists are up the mouse buttons don't grab with the ragdoll hands.
	The hit is the SWEP's own attack code (same damage, sounds, blocking, brass knuckles, berserk).
	The fists anim (fists_left / fists_right / fists_uppercut) is played on the ragdoll's arms on every client
	through its own arm IK (cl_fakefists.lua), and the ragdoll arms follow the fist.
	Fists drop after a few seconds without punching. The fists state carries over when you get up.
]]

local hg_fakepunch = CreateConVar("hg_fakepunch", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, "Allow punching with R while ragdolled", 0, 1)

-- the fists SWEPs that work with the fake punch; the meleecity fists used in
-- fractured come first (weapon_hands_sh no longer exists in this build)
local FIST_CLASSES = { "weapon_hg_coolhands", "weapon_hands_sh" }

local function GetFistsWeapon(ply)
	-- Prefer the fists the player is actually holding; a player can carry both
	-- the meleecity fists and the legacy v1 fists, and using the inactive one
	-- made the raise/punch state desync from the visible hands.
	local active = ply:GetActiveWeapon()
	if IsValid(active) then
		local activeClass = active:GetClass()
		for _, class in ipairs(FIST_CLASSES) do
			if activeClass == class then return active end
		end
	end

	for _, class in ipairs(FIST_CLASSES) do
		local wep = ply:GetWeapon(class)
		if IsValid(wep) then return wep end
	end
end

local function IsFistsClass(class)
	for _, c in ipairs(FIST_CLASSES) do
		if class == c then return true end
	end
	return false
end

util.AddNetworkString("zc_fakefists")

local ACT_LOWER, ACT_RAISE, ACT_LEFT, ACT_RIGHT, ACT_UPPER, ACT_PUSH = 0, 1, 2, 3, 4, 5
local IDLE_LOWER = 12

local function Broadcast(ply, action)
	net.Start("zc_fakefists")
		net.WritePlayer(ply)
		net.WriteUInt(action, 3)
	net.SendPVS(ply:GetPos())
end

local function SetFakeFists(ply, up)
	if ply:GetNWBool("zc_fakefists", false) == up then return end
	ply:SetNWBool("zc_fakefists", up)

	local hands = GetFistsWeapon(ply)
	if IsValid(hands) and hands.SetFists then
		hands:SetFists(up)
		if not up and hands.SetBlocking then hands:SetBlocking(false) end
	end

	Broadcast(ply, up and ACT_RAISE or ACT_LOWER)
end
hg.SetFakeFists = SetFakeFists

local function CanFakePunch(ply)
	if not hg_fakepunch:GetBool() then return false end
	local rag = ply.FakeRagdoll
	if not IsValid(rag) or not ply:Alive() then return false end
	if IsValid(ply.GetupAnim) or (ply:GetNWFloat("InGetup", 0) > CurTime()) or (ply:GetNWFloat("WWE_AnimUntil", 0) > CurTime()) or (ply:GetNWFloat("HG_FallAnimUntil", 0) > CurTime()) then return false end

	local org = ply.organism
	if not org or org.otrub or org.canmove == false then return false end
	if (org.stun or 0) > CurTime() then return false end
	if org.rarmamputated and org.larmamputated then return false end
	if ply:GetNetVar("handcuffed", false) then return false end

	local wep = ply:GetActiveWeapon()
	if IsValid(wep) and not IsFistsClass(wep:GetClass()) then return false end

	local hands = GetFistsWeapon(ply)
	if not IsValid(hands) or not hands.AttackFront then return false end

	return true, hands, rag, org
end

-- RMB: two-handed shove. Shorter reach than a standing shove because the
-- body is on the floor, and it never pushes the ragdoll itself - only what is
-- in front of it (no forward bounce when you punch or push).
local SHOVE_RANGE = 70
local SHOVE_HULL = Vector(8, 8, 8)
local shoveFilter = {}

local function FakeShove(ply, hands, rag)
	if not IsValid(ply) or not ply:Alive() or not IsValid(rag) then return end

	local eye = ply:EyePos()
	local aim = ply:GetAimVector()
	shoveFilter[1], shoveFilter[2] = ply, rag

	local tr = util.TraceHull({
		start = eye,
		endpos = eye + aim * SHOVE_RANGE,
		mins = -SHOVE_HULL,
		maxs = SHOVE_HULL,
		filter = shoveFilter,
		mask = MASK_SOLID,
	})

	local ent = tr.Entity
	if not IsValid(ent) or ent == ply or ent == rag then return end

	local hitPos = tr.HitPos
	local soft = ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or hg.RagdollOwner(ent)

	-- shattering thin glass is half the point of a shove
	if not soft and string.find(ent:GetClass(), "break") then
		local surf = ent.GetBrushSurfaces and ent:GetBrushSurfaces()
		local mat = surf and surf[1] and surf[1]:GetMaterial()
		if mat and string.find(mat:GetName() or "", "glass") then
			ent:EmitSound("physics/glass/glass_sheet_break" .. math.random(1, 3) .. ".wav", 70, 100, 0.50)
			ent:Fire("Break")
			return
		end
	end

	local phys
	if ent:IsRagdoll() and tr.PhysicsBone then
		phys = ent:GetPhysicsObjectNum(tr.PhysicsBone)
	else
		phys = ent:GetPhysicsObject()
	end
	if IsValid(phys) then
		phys:ApplyForceOffset(aim * (soft and 2600 or 4200) + Vector(0, 0, soft and 60 or 0), hitPos)
	end

	-- damage the person behind a ragdoll, not the ragdoll itself
	local victim = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
	if IsValid(victim) and victim:IsPlayer() then
		victim:SetVelocity(aim * 120)
		-- fractured: a push takes people off their feet, it does not hurt them
		if ent == victim and not IsValid(victim.FakeRagdoll) and not victim:IsBerserk() then
			if hg.NoteKnock then hg.NoteKnock(victim, aim, 35) end
			hg.LightStunPlayer(victim, 1.5)
		end
	end

	if soft and not ent:IsRagdoll() and not IsValid(victim) then
		local dmgEnt = ent
		local dmg = DamageInfo()
		dmg:SetAttacker(ply)
		dmg:SetInflictor(IsValid(hands) and hands or rag)
		dmg:SetDamage(math.random(1, 3))
		dmg:SetDamageType(DMG_CLUB)
		dmg:SetDamageForce(aim * 900)
		dmg:SetDamagePosition(hitPos)
		dmgEnt:TakeDamageInfo(dmg)
	end
end

local function FakePush(ply)
	local ok, hands, rag, org = CanFakePunch(ply)
	if not ok then return end

	local now = CurTime()
	if (ply.zc_fakepush_next or 0) > now then return end
	ply.zc_fakepush_next = now + 1.1
	ply.zc_fakepunch_next = math.max(ply.zc_fakepunch_next or 0, now + 0.45)
	ply.zc_fakefists_last = now

	if org.stamina and org.stamina[1] then
		org.stamina[1] = math.max(org.stamina[1] - 6, 0)
	end

	sound.Play("player/shove_0" .. math.random(1, 5) .. ".wav", rag:GetPos(), 75, math.random(105, 120), 0.50)
	Broadcast(ply, ACT_PUSH)

	-- the hit lands as the fists reach the end of the 0.9s Shove thrust
	timer.Simple(0.35, function()
		if not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then return end
		FakeShove(ply, hands, rag)
	end)
end

-- R: raise / lower the fists
hook.Add("KeyPress", "zc_fakepunch", function(ply, key)
	if key ~= IN_RELOAD then return end

	local ok, hands = CanFakePunch(ply)
	if not ok then return end

	local now = CurTime()
	if ply:GetNWBool("zc_fakefists", false) then
		SetFakeFists(ply, false)
	else
		SetFakeFists(ply, true)
		hands:SetNextDown(now + 7)
		ply.zc_fakepunch_next = now + 0.35
		ply.zc_fakefists_last = now
	end
end)

local function FakePunch(ply)
	local ok, hands, rag, org = CanFakePunch(ply)
	if not ok then return end

	local now = CurTime()
	if (ply.zc_fakepunch_next or 0) > now then return end

	-- alternate hands every punch (left, right, left...), skip an arm that can't punch
	local rand = not ply.zc_fakepunch_lastright
	ply.zc_fakepunch_lastright = rand
	if rand and (org.rarmamputated or (org.rarm or 0) >= 1) then rand = false end
	if not rand and (org.larmamputated or (org.larm or 0) >= 1) then rand = true end
	if rand and (org.rarmamputated or (org.rarm or 0) >= 1) then return end

	-- same rules as weapon_hands_sh:PrimaryAttack: a right after a pause is a heavy one
	local olddown = hands:GetNextDown()
	hands:SetNextDown(now + 7)
	local special = rand and (olddown - 5) < now

	local exhaust = org.stamina and org.stamina[1] and math.Clamp((180 - org.stamina[1]) / 90, 1, 2) or 1
	ply.zc_fakepunch_next = now + 0.35 * exhaust + (special and 0.5 or 0)
	ply.zc_fakefists_last = now

	sound.Play("weapons/knife/knife_slash1.wav", rag:GetPos(), 65, math.random(110, 120), 0.50)

	Broadcast(ply, special and ACT_UPPER or (rand and ACT_RIGHT or ACT_LEFT))

	-- arm follow so the fist lines up with the swing
	ply.zc_fakepunch = {start = now, right = rand or special, exhaust = exhaust}

	-- the actual hit is the fists SWEP's own attack, slightly delayed to line up with the swing
	timer.Simple(special and 0.12 or 0.06, function()
		if not IsValid(ply) or not IsValid(hands) or not IsValid(ply.FakeRagdoll) or not ply:Alive() then return end
		hands:AttackFront(special, rand)
	end)
end

-- LMB punches while the fists are up, RMB shoves; the mouse buttons don't
-- grab / reach with the ragdoll arms
hook.Add("StartCommand", "zc_fakepunch", function(ply, cmd)
	if not ply:GetNWBool("zc_fakefists", false) or not IsValid(ply.FakeRagdoll) then
		ply.zc_ff_buttons = nil
		return
	end

	local lmb, rmb = cmd:KeyDown(IN_ATTACK), cmd:KeyDown(IN_ATTACK2)

	-- Holding Ctrl works exactly like the melee weapons while ragdolled: the
	-- fists stay up but cannot punch or shove, and the mouse buttons belong to
	-- the leg kicks instead. The keys are left in the command here so the fake
	-- kick system in sv_input.lua / sv_control.lua still sees them.
	if cmd:KeyDown(IN_DUCK) then
		ply.zc_ff_buttons = (lmb and IN_ATTACK or 0) + (rmb and IN_ATTACK2 or 0)
		if lmb or rmb then ply.zc_fakefists_last = CurTime() end
		return
	end

	local last = ply.zc_ff_buttons or 0

	-- LMB throws the next punch (hands alternate by themselves)
	if lmb and bit.band(last, IN_ATTACK) == 0 then
		FakePunch(ply)
	end

	-- RMB shoves once per press
	if rmb and bit.band(last, IN_ATTACK2) == 0 then
		FakePush(ply)
	end

	ply.zc_ff_buttons = (lmb and IN_ATTACK or 0) + (rmb and IN_ATTACK2 or 0)
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)

-- arm + torso follow the punch physically
local STRIKE_END = 0.22

-- The punch drive is a shadow control that persists on the hand until it is
-- replaced. When the punch state expires the hand must be explicitly
-- released, or it stays pinned in front of the last aimed spot (the next
-- punch uses the other hand, so nothing would ever clear it).
local punchRelease = {}
local function ReleasePunchHand(rag, right)
	if not IsValid(rag) then return end
	local hand = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, right and 7 or 5))
	if not IsValid(hand) then return end
	punchRelease.secondstoarrive = 0.01
	punchRelease.pos = hand:GetPos()
	punchRelease.angle = hand:GetAngles()
	punchRelease.maxangular = 0
	punchRelease.maxangulardamp = 0
	punchRelease.maxspeed = 0
	punchRelease.maxspeeddamp = 0
	punchRelease.teleportdistance = 0
	hand:ComputeShadowControl(punchRelease)
	hand:Wake()
end

hook.Add("Think", "zc_fakepunch", function()
	local now = CurTime()

	for _, ply in player.Iterator() do
		if IsValid(ply.GetupAnim) or (ply:GetNWFloat("InGetup", 0) > now) or (ply:GetNWFloat("WWE_AnimUntil", 0) > now) or (ply:GetNWFloat("HG_FallAnimUntil", 0) > now) then
			if ply.zc_fakepunch then
				ReleasePunchHand(ply.FakeRagdoll, ply.zc_fakepunch.right)
				ply.zc_fakepunch = nil
			end
			if ply:GetNWBool("zc_fakefists", false) then SetFakeFists(ply, false) end
			continue
		end

		-- fists come down by themselves after a while, or when you can't use them
		if ply:GetNWBool("zc_fakefists", false) then
			local ok = CanFakePunch(ply)
			if not ok or (ply.zc_fakefists_last or 0) + IDLE_LOWER < now then
				-- keep them up if we just stood up, the SWEP takes over then
				if IsValid(ply.FakeRagdoll) or not ply:Alive() then
					SetFakeFists(ply, false)
				else
					ply:SetNWBool("zc_fakefists", false)
				end
			end
		end

		local p = ply.zc_fakepunch
		if not p then continue end

		local rag = ply.FakeRagdoll
		local t = now - p.start
		if not IsValid(rag) or not ply:Alive() or t > STRIKE_END * p.exhaust then
			ReleasePunchHand(rag, p.right)
			ply.zc_fakepunch = nil
			continue
		end

		local head = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, 10))
		if not IsValid(head) then
			ReleasePunchHand(rag, p.right)
			ply.zc_fakepunch = nil
			continue
		end

		local aim = ply:GetAimVector()
		local eyeang = ply:EyeAngles()
		local power = rag.power or 1
		local handIdx = p.right and 7 or 5

		if t > 0.05 * p.exhaust then
			local target = head:GetPos() + aim * 30 + eyeang:Right() * (p.right and 3 or -3) - eyeang:Up() * 3
			hg.ShadowControl(rag, handIdx, 0.02, nil, nil, nil, target, 2000 * power, 250)
		end
	end
end)

local function Clear(ply)
	ply.zc_fakepunch = nil
	ply.zc_fakepush_next = nil
	ply:SetNWBool("zc_fakefists", false)
end

hook.Add("PlayerDeath", "zc_fakepunch", Clear)
hook.Add("PlayerSpawn", "zc_fakepunch", Clear)

-- getting up with fists raised: hand over to the normal fists SWEP
hook.Add("Fake Up", "zc_fakepunch", function(ply)
	ply.zc_fakepunch = nil
	ply.zc_fakepush_next = nil
	if ply:GetNWBool("zc_fakefists", false) then
		ply:SetNWBool("zc_fakefists", false)
		timer.Simple(0, function()
			if not IsValid(ply) or not ply:Alive() then return end
			local hands = GetFistsWeapon(ply)
			if not IsValid(hands) then return end
			ply:SelectWeapon(hands:GetClass())
			hands:SetFists(true)
			hands:SetNextDown(CurTime() + 7)
		end)
	end
end)
