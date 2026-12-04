-- Choke minigame (server side).
--
-- Replaces the old E-mash escape. The attacker and the victim both get a
-- mouse-gesture minigame for the whole choke. One variant per choke:
--   1 circle  (pc_mouse_circle_1..5)
--   2 saw     (pc_mouse_saw_1..2, vertical)
--   3 shake   (pc_mouse_shake1..2, horizontal)
--
-- The victim is released by escaping (small chance per completed cycle),
-- by stabbing the attacker with a small sharp melee, or when the attacker
-- lets go. Damage is only applied when the attacker completes cycles.

hg = hg or {}

local NET_BEGIN = "hg_choke_begin"
local NET_UPDATE = "hg_choke_update"
local NET_END = "hg_choke_end"
local NET_CYCLE = "hg_choke_cycle"
local NET_HOLD = "hg_choke_hold"
local NET_STAB = "hg_choke_stab"

for _, name in ipairs({ NET_BEGIN, NET_UPDATE, NET_END, NET_CYCLE, NET_HOLD, NET_STAB }) do
	util.AddNetworkString(name)
end

-- Content download list.
local CHOKE_IMAGES = {
	"pc_mouse_circle_1.png", "pc_mouse_circle_2.png", "pc_mouse_circle_3.png",
	"pc_mouse_circle_4.png", "pc_mouse_circle_5.png",
	"pc_mouse_saw_1.png", "pc_mouse_saw_2.png",
	"pc_mouse_shake1.png", "pc_mouse_shake2.png",
	"pc_mouse_grab_b.png", "pc_mouse_button_b.png",
}

if resource and resource.AddFile then
	for _, img in ipairs(CHOKE_IMAGES) do
		resource.AddFile("materials/hg_choke/" .. img)
	end
	resource.AddFile("sound/neckslit.ogg")
end

local cvBotResist = ConVarExists("hg_choke_bot_resist") and GetConVar("hg_choke_bot_resist")
	or CreateConVar("hg_choke_bot_resist", "1", FCVAR_ARCHIVE, "Bots try to resist chokes: 0/1", 0, 1)
local cvBotSpeed = ConVarExists("hg_choke_bot_speed") and GetConVar("hg_choke_bot_speed")
	or CreateConVar("hg_choke_bot_speed", "0.7", FCVAR_ARCHIVE, "Bot resist cycles per second", 0.1, 4)
local cvSimSpeed = ConVarExists("hg_choke_sim_speed") and GetConVar("hg_choke_sim_speed")
	or CreateConVar("hg_choke_sim_speed", "0.7", FCVAR_ARCHIVE, "Simulated attacker cycles per second", 0.1, 4)

local sessions = {}
local byId = {}
local nextId = 0

local SHARP = { "knife", "shard", "glass", "scalpel", "switchblade", "razor" }

local function IsSim(s)
	return s.attacker == nil
end

local function HasStabWeapon(ply)
	local wep = IsValid(ply) and ply:GetActiveWeapon()
	if not IsValid(wep) then return nil end

	local cls = string.lower(wep:GetClass())
	for _, key in ipairs(SHARP) do
		if cls:find(key, 1, true) then return wep end
	end
end

local function Condition(ply)
	if not IsValid(ply) then return 1 end

	local org = ply.organism
	local health = ply:Health() / math.max(ply:GetMaxHealth(), 1)
	if not org then return math.Clamp(health, 0.1, 1) end

	local pain = math.Clamp((org.pain or 0) / 100, 0, 1)
	local blood = math.Clamp((org.blood or 5000) / 5000, 0, 1)
	local o2 = math.Clamp((org.o2 and org.o2[1] or 100) / 100, 0, 1)

	return math.Clamp(health * 0.5 + (1 - pain) * 0.2 + blood * 0.2 + o2 * 0.1, 0.1, 1)
end

	local function UsesFiberwire(attacker)
	if not IsValid(attacker) then return false end

	local wep = attacker:GetActiveWeapon()
	if not IsValid(wep) then return false end

	if wep.GetStrangling and wep:GetStrangling() then return true end

	return string.find(string.lower(wep:GetClass()), "fiberwire", 1, true) ~= nil
	end

local function SendBegin(s)
	if not s.victimEnded and IsValid(s.victim) then
		net.Start(NET_BEGIN)
			net.WriteUInt(s.id, 16)
			net.WriteUInt(s.variant, 2)
			net.WriteUInt(2, 2) -- victim
			net.WriteBool(s.needsHold)
		net.Send(s.victim)
	end

	if IsValid(s.attacker) then
		net.Start(NET_BEGIN)
			net.WriteUInt(s.id, 16)
			net.WriteUInt(s.variant, 2)
			net.WriteUInt(1, 2) -- attacker
			net.WriteBool(s.needsHold)
		net.Send(s.attacker)
	end
end

local function SendUpdate(s)
	if s.victimEnded or not IsValid(s.victim) then return end

	net.Start(NET_UPDATE)
		net.WriteUInt(s.id, 16)
		net.WriteBool(HasStabWeapon(s.victim) ~= nil)
		net.WriteUInt(math.min(s.aProgress, 255), 8)
		net.WriteUInt(math.min(s.vProgress, 255), 8)
	net.Send(s.victim)
end

-- End only the victim's minigame. The attacker keeps their session and can
-- continue squeezing; the victim simply cannot struggle or stab any more.
local function EndVictimSide(s)
	if not s or s.victimEnded then return end
	s.victimEnded = true
	s.victimHeld = false
	s.vRate = 0

	if IsValid(s.victim) then
		s.victim.hgChokeSession = nil
		net.Start(NET_END)
			net.WriteUInt(s.id, 16)
			net.WriteString("unconscious")
		net.Send(s.victim)
	end
end

local function EndSession(s, reason)
	if not s or s.ended then return end
	s.ended = true

	sessions[s.victim] = nil
	byId[s.id] = nil

	if IsValid(s.victim) then
		s.victim.hgChokeSession = nil
	end
	if IsValid(s.attacker) then
		s.attacker.hgChokeSession = nil
	end

	if IsValid(s.victim) and not s.victimEnded then
		net.Start(NET_END)
			net.WriteUInt(s.id, 16)
			net.WriteString(reason or "released")
		net.Send(s.victim)
	end

	if IsValid(s.attacker) then
		local reasonText = reason == "escaped" and "They broke free."
			or reason == "stabbed" and "You were stabbed and let go."
			or "Released."

		net.Start(NET_END)
			net.WriteUInt(s.id, 16)
			net.WriteString(reason or "released")
		net.Send(s.attacker)

		s.attacker:ChatPrint("[choke] " .. reasonText)
	end

	if IsValid(s.victim) and reason == "escaped" then
		s.victim:ChatPrint("[choke] You broke free.")
	end
end

-- Public release used by the weapons, the sim and the minigame.
function hg.ReleaseChokeShadow(rag)
	if not IsValid(rag) then return end

	rag.hgChokeShadow = nil

	for _, name in ipairs({ "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine2" }) do
		local bone = rag:LookupBone(name)
		if bone then
			local physNum = rag:TranslateBoneToPhysBone(bone)
			local phys = physNum and rag:GetPhysicsObjectNum(physNum)
			if IsValid(phys) then phys:Wake() end
		end
	end
end

function hg.BreakChoke(rag)
	if not IsValid(rag) then return end

	local strangler = rag.Strangler

	if IsValid(strangler) and strangler:IsPlayer() then
		-- The weapon may not be the active one any more, so check every weapon.
		local weapons = { strangler:GetActiveWeapon() }
		for _, wep in ipairs(strangler:GetWeapons()) do
			weapons[#weapons + 1] = wep
		end

		for _, wep in ipairs(weapons) do
			if IsValid(wep) then
				if wep.ForceStopStrangle and wep.GetStrangling and wep:GetStrangling() then
					pcall(wep.ForceStopStrangle, wep)
				end
				if wep.StopChoke and wep.GetIsChoking and wep:GetIsChoking() then
					pcall(wep.StopChoke, wep)
				end
			end
		end
	end

	rag.Strangler = nil
	rag.StrangleLocked = nil
	rag.chokeReleased = true

	if rag._oldCollisionGroup then
		rag:SetCollisionGroup(rag._oldCollisionGroup)
		rag._oldCollisionGroup = nil
	end

	-- Belt and braces in case no weapon restored the victim's oxygen regen.
	local victim = hg.RagdollOwner and hg.RagdollOwner(rag) or nil
	if IsValid(victim) and victim.organism and victim.organism.o2
		and victim._fiberwire_old_o2regen ~= nil then
		victim.organism.o2.regen = victim._fiberwire_old_o2regen
		victim._fiberwire_old_o2regen = nil
	end

	hg.ReleaseChokeShadow(rag)
end

local function ReleaseSession(s, reason)
	if not s or s.ended then return end
	hg.BreakChoke(s.rag)
	EndSession(s, reason)
end

local function ApplyChokeDamage(s)
	if not IsValid(s.victim) or not s.victim:Alive() then return end

	local org = s.victim.organism
	if not org then return end

	-- Choking harms through oxygen, not a damage number: each completed squeeze
	-- drains a chunk of air, and the organism's hypoxia does the rest
	-- (dizziness, blackout, brain damage). Rate and relative condition decide
	-- how hard the squeeze is; struggling reduces it.
	local rateFactor = math.Clamp((s.aRate or 0) / 1.2, 0.15, 1.5)
	local attackerCond = IsValid(s.attacker) and Condition(s.attacker) or 0.9
	local victimCond = Condition(s.victim)
	local struggleFactor = 1 / (1 + (s.vRate or 0) * 0.8)

	local severity = rateFactor * (attackerCond / math.max(victimCond, 0.15)) * struggleFactor

	if org.o2 and org.o2[1] then
		org.o2[1] = math.max(org.o2[1] - 3 * severity, 0)
	end

	org.painadd = (org.painadd or 0) + 6 * severity

	s.lastDamageAt = CurTime()
end

local function TryEscape(s)
	if not IsValid(s.victim) then return end

	local chance = 0.03

	if not s.attackerHeld then
		chance = 0.15
	else
		local difference = (s.vRate or 0) - (s.aRate or 0)
		if difference > 0 then
			chance = math.Clamp(0.03 + difference * 0.02, 0.03, 0.06)
		end
	end

	if math.random() < chance then
		ReleaseSession(s, "escaped")
	end
end

local function OnAttackerCycle(s)
	if s.ended then return end

	local now = CurTime()
	if s.lastAttackerCycle then
		local dt = math.max(now - s.lastAttackerCycle, 0.05)
		s.aRate = (s.aRate or 0) * 0.6 + (1 / dt) * 0.4
	end
	s.lastAttackerCycle = now
	s.aProgress = s.aProgress + 1

	ApplyChokeDamage(s)
end

local function OnVictimCycle(s)
	if s.ended or s.victimEnded then return end

	local now = CurTime()
	if s.lastVictimCycle then
		local dt = math.max(now - s.lastVictimCycle, 0.05)
		s.vRate = (s.vRate or 0) * 0.6 + (1 / dt) * 0.4
	end
	s.lastVictimCycle = now
	s.vProgress = s.vProgress + 1

	TryEscape(s)
end

local function StartSession(victim, rag)
	local attacker = rag.Strangler
	if IsValid(attacker) and not attacker:IsPlayer() then attacker = nil end
	if attacker == victim then attacker = nil end

	nextId = (nextId % 65000) + 1

	local s = {
		id = nextId,
		victim = victim,
		rag = rag,
		attacker = attacker,
		variant = math.random(3),
		needsHold = not UsesFiberwire(attacker),
		startedAt = CurTime(),
		aProgress = 0,
		vProgress = 0,
		aRate = 0,
		vRate = 0,
		attackerHeld = false,
		victimHeld = false,
		simNext = CurTime() + 0.4,
		botNext = CurTime() + 0.6,
		botVictimNext = CurTime() + 1,
		simSpeed = cvSimSpeed:GetFloat(),
	}

	-- Bots and sims get a per-session speed so one bot is not identical to all.
	if not attacker or (IsValid(attacker) and attacker:IsBot()) then
		s.simSpeed = cvBotSpeed:GetFloat() * math.Rand(0.7, 1.3)
	end

	-- If the victim is already out, only the attacker gets the minigame.
	if victim.organism and victim.organism.otrub then
		s.victimEnded = true
	end

	sessions[victim] = s
	byId[s.id] = s
	victim.hgChokeSession = s
	if IsValid(attacker) then attacker.hgChokeSession = s end

	SendBegin(s)
end

-- Return the player being choked and the session, if any.
local function PollChoke(ply)
	local rag = ply.FakeRagdoll
	local choked = IsValid(rag) and rag.StrangleLocked == true and IsValid(rag.Strangler)

	if choked ~= ply:GetNWBool("BeingChoked", false) then
		ply:SetNWBool("BeingChoked", choked)
	end

	if choked and ply:Alive() and not sessions[ply] then
		StartSession(ply, rag)
	elseif not choked and sessions[ply] then
		EndSession(sessions[ply], "released")
	end
end

hook.Add("Think", "hg_choke_minigame", function()
	local now = CurTime()

	for _, ply in ipairs(player.GetAll()) do
		PollChoke(ply)
	end

	for victim, s in pairs(sessions) do
		if s.ended then
			sessions[victim] = nil
		elseif not IsValid(victim) or not victim:Alive() then
			EndSession(s, "released")
		else
			local victim = s.victim
			local org = IsValid(victim) and victim.organism

			-- An unconscious victim can no longer play the minigame. End only
			-- their side; the attacker keeps squeezing until they release or
			-- the victim dies.
			if org and org.otrub and not s.victimEnded then
				EndVictimSide(s)
			end

			-- Stale hold means the attacker stopped holding the mouse.
			if s.needsHold then
				if s.attackerHeld and now - (s.attackerHoldAt or 0) > 0.6 then
					s.attackerHeld = false
				end
				if s.victimHeld and now - (s.victimHoldAt or 0) > 0.6 then
					s.victimHeld = false
				end
			else
				-- Fiberwire: no button is held, so nobody can be "not holding".
				s.attackerHeld = true
				s.victimHeld = true
			end

			-- Simulated attacker (sim command, or a bot holding a player).
			if IsSim(s) or (IsValid(s.attacker) and s.attacker:IsBot()) then
				local speed = IsSim(s) and s.simSpeed or cvBotSpeed:GetFloat()
				if now >= (s.simNext or 0) then
					s.simNext = now + 1 / math.max(speed, 0.1)
					s.attackerHeld = true
					s.attackerHoldAt = now
					OnAttackerCycle(s)
				end
			end

			-- Bot victim resisting.
			if IsValid(s.victim) and s.victim:IsBot() and cvBotResist:GetBool() and not s.victimEnded then
				if now >= (s.botVictimNext or 0) then
					s.botVictimNext = now + 1 / math.max(cvBotSpeed:GetFloat(), 0.1)
					OnVictimCycle(s)
				end
			end

			-- Continuous suffocation while the attacker is actually choking.
			-- No hold, no squeeze, no oxygen loss: the victim can recover.
			if org and (s.attackerHeld or IsSim(s)) then
				local dt = FrameTime()
				local drain = 1.4 + math.min(s.aRate or 0, 2) * 1.6

				if org.o2 and org.o2[1] then
					org.o2[1] = math.max(org.o2[1] - drain * dt, 0)
				end
				if org.stamina and org.stamina.subadd ~= nil then
					org.stamina.subadd = org.stamina.subadd + drain * dt
				end

				org.painadd = (org.painadd or 0) + drain * dt * 0.5

				s.chokeTime = (s.chokeTime or 0) + dt

				-- Sustained choking bruises the windpipe; it stays damaged after
				-- release and keeps the victim short of breath.
				if s.chokeTime > 12 and (org.trachea or 0) < 1 then
					org.trachea = math.min((org.trachea or 0) + dt * 0.01, 1)
				end

				-- 30 s without enough air starts slow hypoxic brain damage.
				if s.chokeTime > 30 and org.o2 and (org.o2[1] or 0) < 25 then
					org.brain = math.min((org.brain or 0) + dt * 0.002, 1)
				end
			end

			if not s.ended and now - (s.lastUpdate or 0) > 0.5 then
				s.lastUpdate = now
				SendUpdate(s)
			end
		end
	end
end)

net.Receive(NET_CYCLE, function(_, ply)
	if not IsValid(ply) then return end

	local id = net.ReadUInt(16)
	local s = byId[id]
	if not s or s.ended then return end

	if s.victim == ply then
		if s.victimEnded then return end
		OnVictimCycle(s)
	elseif s.attacker == ply then
		OnAttackerCycle(s)
	end
end)

net.Receive(NET_HOLD, function(_, ply)
	if not IsValid(ply) then return end

	local id = net.ReadUInt(16)
	local held = net.ReadBool()
	local s = byId[id]
	if not s or s.ended then return end

	if s.victim == ply then
		if s.victimEnded then return end
		s.victimHeld = held
		s.victimHoldAt = CurTime()
	elseif s.attacker == ply then
		s.attackerHeld = held
		s.attackerHoldAt = CurTime()
	end
end)

net.Receive(NET_STAB, function(_, ply)
	if not IsValid(ply) then return end

	local id = net.ReadUInt(16)
	local s = byId[id]
	if not s or s.ended or s.victim ~= ply or s.victimEnded then return end

	local wep = HasStabWeapon(ply)
	if not IsValid(wep) then return end

	if CurTime() < (wep.GetNextPrimaryFire and wep:GetNextPrimaryFire() or 0) then return end
	if wep.SetNextPrimaryFire then wep:SetNextPrimaryFire(CurTime() + 0.7) end

	local target = IsValid(s.attacker) and s.attacker or s.victim
	local pos = IsValid(s.attacker) and s.attacker:GetPos() or s.victim:GetPos()
	sound.Play("weapons/knife/knife_slash1.wav", pos, 70, math.random(95, 110), 0.7)

	if math.random() < 0.50 and IsValid(s.attacker) then
		ReleaseSession(s, "stabbed")

		local dmg = DamageInfo()
		dmg:SetDamage(8)
		dmg:SetDamageType(DMG_SLASH)
		dmg:SetAttacker(ply)
		dmg:SetInflictor(wep)
		s.attacker:TakeDamageInfo(dmg)
	end
end)

-- A choke cannot be stood up out of.
hook.Add("Should Fake Up", "hg_choke_lock", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if IsValid(rag) and rag.StrangleLocked then return false end
end)

hook.Add("HG_PlayerCanHearPlayersVoice", "hg_choke_voice", function(listener, speaker)
	if IsValid(speaker) and speaker:GetNWBool("BeingChoked", false) then return false end
end)

hook.Add("PlayerStartVoice", "hg_choke_voice", function(ply)
	if IsValid(ply) and ply:GetNWBool("BeingChoked", false) then return false end
end)

-- Bot resist speed controls.
concommand.Add("hg_choke_bot_speed_random", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end

	local speed = math.Round(math.Rand(0.3, 1.4), 2)
	RunConsoleCommand("hg_choke_bot_speed", tostring(speed))
	print("[choke] bot resist speed set to " .. speed .. " cycles/s")
end)

-- Simulate being choked: hg_choke_sim [speed|random]
concommand.Add("hg_choke_sim", function(ply, _, args)
	if not IsValid(ply) then
		print("[choke] run this from a player's console")
		return
	end
	if not ply:IsAdmin() then return end

	local rag = ply.FakeRagdoll
	if not IsValid(rag) then
		hg.Fake(ply)
		timer.Simple(0.1, function()
			if IsValid(ply) and IsValid(ply.FakeRagdoll) then
				ply:ConCommand("hg_choke_sim " .. tostring(args[1] or ""))
			end
		end)
		return
	end

	local speed = tonumber(args[1])
	if args[1] == "random" or not speed then
		speed = math.Rand(0.3, 1.4)
	end
	speed = math.Clamp(speed, 0.1, 4)

	local prop = ents.Create("prop_physics")
	prop:SetModel("models/props_junk/Popcan01a.mdl")
	prop:SetPos(ply:GetPos() + Vector(0, 0, 40))
	prop:Spawn()
	prop:SetNotSolid(true)
	prop:SetNoDraw(true)

	rag._oldCollisionGroup = rag:GetCollisionGroup()
	rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	rag.Strangler = prop
	rag.StrangleLocked = true
	rag.chokeReleased = nil
	ply.HgChokeSimProp = prop

	RunConsoleCommand("hg_choke_sim_speed", tostring(math.Round(speed, 2)))

	print("[choke] simulation started at " .. math.Round(speed, 2) .. " attacker cycles/s")
	print("[choke] hg_choke_sim_stop to end it")
end)

concommand.Add("hg_choke_sim_stop", function(ply)
	if IsValid(ply) then
		if not ply:IsAdmin() then return end
		local rag = ply.FakeRagdoll
		if IsValid(rag) then hg.BreakChoke(rag) end
		if IsValid(ply.HgChokeSimProp) then
			ply.HgChokeSimProp:Remove()
			ply.HgChokeSimProp = nil
		end
	else
		for _, p in ipairs(player.GetAll()) do
			if p.HgChokeSimProp then
				local rag = p.FakeRagdoll
				if IsValid(rag) then hg.BreakChoke(rag) end
				if IsValid(p.HgChokeSimProp) then
					p.HgChokeSimProp:Remove()
					p.HgChokeSimProp = nil
				end
			end
		end
	end
end)
