-- Electrocution + faulty wiring (weapon_hg_faultywiring).
--
-- hg.RigFaultyWeapon(wep, rigger)  rig a weapon lying on the ground
-- hg.Electrocute(ply, opts)        shock a player: every muscle locks, they go over
--                                   stiff, severe pain, chars the body (no fire),
--                                   steam / fumes, high chance of death
--   opts: lethal, weapon (what they hold), force, jolt (a short one, never kills)
--
-- The current goes on: whoever holds or drags the body while it is live, and
-- everybody standing in the same water, gets a jolt of their own.
--
-- Picking up a rigged weapon electrocutes you. If you survive you drop it
-- (still live). If it kills you, it stays gripped in the corpse's hand,
-- still live, for the next person who takes it.
--
-- Console (admin / singleplayer):
--   faultywiring_test            rig the weapon you are looking at
--   electrocute_test [0|1|jolt]  shock the player you look at (or yourself);
--                                1 = force death, 0 = force survival
--                                a second word picks how they go down (fake/sv_electro_moves.lua):
--                                plank buckle kneel arch stagger throw

local cvDeath = CreateConVar("hg_faultywiring_death", "0.7", FCVAR_ARCHIVE,
	"Chance (0-1) that picking up a rigged weapon kills.", 0, 1)
local cvSparks = CreateConVar("hg_faultywiring_sparks", "1", FCVAR_ARCHIVE,
	"Rigged weapons lying around spark a little now and then: every 10 seconds, one time in four (a tell).", 0, 1)

util.AddNetworkString("hg_electro_fx")

util.AddNetworkString("hg_electro_tell")
util.AddNetworkString("hg_electro_grab")

local TELL_EVERY, TELL_CHANCE = 10, 0.25
local rigged = {} -- [wep] = when it may give itself away next

function hg.RigFaultyWeapon(wep, rigger)
	if not IsValid(wep) then return end
	wep:SetNWBool("hgFaultyWired", true)
	wep.hgFaultyBy = IsValid(rigger) and rigger or nil
	rigged[wep] = CurTime() + math.Rand(0.5, 1) * TELL_EVERY
	wep:CallOnRemove("hg_faultywired", function(e) rigged[e] = nil end)
end

-- live: seconds of arcs and light, dur: seconds of fumes
local function SendFx(body, live, dur, strong)
	if not IsValid(body) then return end
	net.Start("hg_electro_fx")
		net.WriteEntity(body)
		net.WriteFloat(live)
		net.WriteFloat(dur)
		net.WriteBool(strong and true or false)
	net.SendPVS(body:GetPos())
end

local function Zap(ent, lvl)
	if not IsValid(ent) then return end
	ent:EmitSound("ambient/energy/zap" .. math.random(1, 9) .. ".wav", lvl or 75, math.random(90, 115), 1, CHAN_AUTO)
end

local function Spark(pos, mag)
	local ed = EffectData()
	ed:SetOrigin(pos)
	ed:SetMagnitude(mag or 1)
	ed:SetScale(1)
	ed:SetRadius(mag or 1)
	util.Effect("ElectricSpark", ed, true, true)
end

local function HandPos(body)
	local b = IsValid(body) and body:LookupBone("ValveBiped.Bip01_R_Hand")
	local p = b and body:GetBonePosition(b)
	return p or (IsValid(body) and body:WorldSpaceCenter())
end

local function CharCap(lethal)
	local B = hg.Burn
	if not (B and B.GetThresholds) then return nil end
	local t1, t2, t3 = B.GetThresholds()
	-- lethal: badly charred but stopping short of fully black; survived: singed
	if lethal then return t2 + (t3 - t2) * 0.55 end
	return t1 + (t2 - t1) * 0.5
end

-- who else the current reaches: hands on the body, or the same water
local function Conduct(ply, rag, caught)
	local at = rag:GetPos()
	local wet = rag:WaterLevel() > 0
	for _, other in player.Iterator() do
		if other ~= ply and other:Alive() and not caught[other] and (other.hgElectroUntil or 0) < CurTime() then
			local body = IsValid(other.FakeRagdoll) and other.FakeRagdoll or other
			local dist = body:GetPos():DistToSqr(at)
			local touch = false
			if dist < 110 * 110 then
				local wep = other:GetActiveWeapon()
				if IsValid(wep) and wep.GetCarrying and wep:GetCarrying() == rag then touch = true end
				if IsValid(rag.Strangler) and rag.Strangler == other then touch = true end
			end
			if touch or (wet and body:WaterLevel() > 0 and dist < 260 * 260) then
				caught[other] = true
				hg.Electrocute(other, { jolt = true })
			end
		end
	end
end

function hg.Electrocute(ply, opts)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	opts = opts or {}
	local now = CurTime()
	if (ply.hgElectroUntil or 0) > now and not opts.force then return end
	local org = ply.organism
	if not org then return end

	local jolt = opts.jolt
	local lethal = not jolt and opts.lethal
	if not jolt and opts.lethal == nil then lethal = math.Rand(0, 1) < cvDeath:GetFloat() end
	local dur = jolt and math.Rand(0.8, 1.4) or lethal and math.Rand(5, 6.5) or math.Rand(3.8, 4.8)
	ply.hgElectroUntil = now + dur + (jolt and 3 or 6)

	if ply:InVehicle() then ply:ExitVehicle() end

	-- what they took hold of is in the hand from the first moment, and stays there
	local held = opts.weapon
	if IsValid(held) and held:GetOwner() == ply then
		held.fracComing = nil
		if ply:GetActiveWeapon() ~= held then ply:SetActiveWeapon(held) end
	else
		held = nil
	end
	local function LetGo(flung)
		if not IsValid(ply) or not IsValid(held) or held:GetOwner() ~= ply then return end
		local rag = ply.FakeRagdoll
		ply:DropWeapon(held)
		if not IsValid(rag) then return end
		held:SetPos(HandPos(rag))
		constraint.NoCollide(held, rag, 0, 0)
		local phys = held:GetPhysicsObject()
		if IsValid(phys) then
			phys:Wake()
			phys:SetVelocity(flung and Vector(0, 0, 150) + VectorRand() * 60 or VectorRand() * 15)
			if flung then phys:AddAngleVelocity(VectorRand() * 300) end
		end
	end

	-- severe pain, shock, can't get up or control the body while it lasts
	org.painadd = (org.painadd or 0) + (jolt and 22 or lethal and 90 or 60)
	org.shock = math.min((org.shock or 0) + (jolt and 8 or lethal and 40 or 25), 90)
	org.tasered = math.max(tonumber(org.tasered) or 0, now + dur) -- reuses the taser hooks (no get up / no control)
	if hg.StunPlayer then hg.StunPlayer(ply, dur + (jolt and 0.6 or 2)) end

	if not opts.began then Zap(ply, 85) end
	-- tazer.wav loops until stopped (weapon_taser stops it too): cut it
	-- after 3-5 s. The crackle zaps below stop at the same time.
	local soundEnd = now + (jolt and dur or math.Rand(3, 5))
	if not opts.began then ply:EmitSound("tazer.wav", 70, 80) end
	timer.Create("hg_electro_snd_" .. ply:EntIndex(), soundEnd - now, 1, function()
		if IsValid(ply) then ply:StopSound("tazer.wav") end
	end)
	Spark(HandPos(ply), 3)

	local cap = not jolt and CharCap(lethal) or nil
	local startHeat = ply.hgBurnHeat or 0
	local token = {}
	ply.hgElectroToken = token

	-- The pain is too much: pass out a little after the shock hits.
	-- org.unconUntil is read by sv_organism every tick (keeps needotrub).
	if not jolt then
		local knockFor = lethal and 30 or math.Rand(14, 26)
		timer.Create("hg_electro_ko_" .. ply:EntIndex(), lethal and math.Rand(1.5, 3) or dur + math.Rand(0.3, 1.2), 1, function()
			if not IsValid(ply) or not ply:Alive() or ply.hgElectroToken ~= token then return end
			local o = ply.organism
			if not o then return end
			o.unconUntil = math.max(o.unconUntil or 0, CurTime() + knockFor)
		end)
	end

	local ticks = math.max(math.floor(dur / 0.05), 1)
	local i, liveOn, nextZap, nextReach, caught = 0, nil, 0, now + 0.3, { [ply] = true }

	timer.Create("hg_electro_" .. ply:EntIndex(), 0.05, ticks, function()
		if not IsValid(ply) or ply.hgElectroToken ~= token then return end
		i = i + 1
		local t = CurTime()
		local rag = ply.FakeRagdoll
		if ply:Alive() and IsValid(rag) then
			-- a new body (the first one can be a tick late, or gets replaced) is live too
			if liveOn ~= rag then
				liveOn = rag
				local left = now + dur - t
				SendFx(rag, math.max(left, 0.1), left + (jolt and 0 or lethal and 8 or 3), lethal)
				if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "electrocuted") end
				-- on their feet first, then down and seizing (fake/sv_body_motor.lua)
				if hg.Motor then
					hg.Motor.Start(rag, "electro", { time = math.max(left, 0.2) + 0.9, power = lethal and 1.5 or jolt and 0.9 or 1.2, grip = IsValid(held), fall = opts.fall, thrown = not lethal and IsValid(held) and function() LetGo(true) end or nil,
						-- (they stood there with it in the hand already)
						stay = jolt and math.Rand(0.3, 0.5) or (lethal and math.Rand(1.1, 1.9) or math.Rand(0.8, 1.4)) * (opts.began and 0.5 or 1) })
				end
			end
			if t >= nextZap then
				nextZap = t + math.Rand(0.12, 0.6)
				if t < soundEnd then Zap(rag, 70) end
				Spark(HandPos(rag), 1)
			end
			if t >= nextReach then
				nextReach = t + 0.2
				Conduct(ply, rag, caught)
			end
		end
		if cap and ply:Alive() and hg.Burn and hg.Burn.SetHeat then
			local f = i / ticks
			hg.Burn.SetHeat(ply, math.max(ply.hgBurnHeat or 0, startHeat + (cap - startHeat) * f))
		end
		local o = ply.organism
		if o then o.avgpain = (o.avgpain or 0) + 0.02 end

		if i >= ticks and ply:Alive() then
			-- survived: only now does the hand let go of whatever it was holding
			if not lethal then LetGo() end
			if lethal then
				if o then o.heartstop = true end
				ply.hgElectroKilled = true
				ply:Kill()
			elseif o then
				-- it is over, but the muscles don't believe it yet
				o.disorientation = math.max(o.disorientation or 0, jolt and 0.8 or 3)
				if istable(o.stamina) and o.stamina[1] then o.stamina[1] = o.stamina[1] * (jolt and 0.6 or 0.15) end
				if IsValid(rag) and hg.Motor then
					timer.Simple(0.95, function()
						if IsValid(rag) and IsValid(ply) and ply.FakeRagdoll == rag then hg.Motor.Start(rag, "twitch", { time = jolt and 2 or 9 }) end
					end)
				end
			end
		end
	end)

	ply.hgElectroWep = lethal and opts.weapon or nil
	return lethal
end

-- The fingers close on it and that is as far as they get: the hand can't let go, the legs
-- shoot straight, everything shakes (cl_item_hands.lua). A moment later they go down with it.
local LOCK = 0.8
local function Seized(ply, wep)
	if not IsValid(wep) then return end
	local function Go(began)
		wep.hgShockHold = nil
		if not IsValid(ply) then return end
		ply.hgShockLock = nil
		if ply:Alive() and wep:GetOwner() == ply then hg.Electrocute(ply, { weapon = wep, began = began }) end
	end
	if not IsValid(ply) or not ply:Alive() or wep:GetOwner() ~= ply then wep.hgShockHold = nil return end
	if IsValid(ply.FakeRagdoll) or ply:InVehicle() or (ply.organism and ply.organism.otrub) then Go() return end
	local now = CurTime()
	ply.hgShockLock = now + LOCK + 0.1
	net.Start("hg_electro_grab")
		net.WriteEntity(ply)
		net.WriteFloat(LOCK)
	net.SendPVS(ply:GetPos())
	SendFx(ply, LOCK + 0.1, LOCK + 0.1, false)
	Zap(ply, 85)
	ply:EmitSound("tazer.wav", 70, 80)
	Spark(HandPos(ply), 3)
	ply:SetVelocity(-ply:GetVelocity())
	ply:ViewPunch(Angle(-9, math.Rand(-5, 5), math.Rand(-6, 6)))
	local org = ply.organism
	if org then org.painadd = (org.painadd or 0) + 15 end
	local name = "hg_electro_lock_" .. ply:EntIndex()
	timer.Create(name, 0.08, 0, function()
		if not IsValid(ply) or not IsValid(wep) or not ply:Alive() or wep:GetOwner() ~= ply then
			timer.Remove(name)
			if IsValid(wep) then wep.hgShockHold = nil end
			if IsValid(ply) then ply.hgShockLock = nil ply:StopSound("tazer.wav") end
			return
		end
		-- knocked over meanwhile, or the time is up
		if IsValid(ply.FakeRagdoll) or CurTime() >= now + LOCK - 0.04 then timer.Remove(name) Go(true) return end
		if math.random(3) == 1 then Spark(HandPos(ply), 1) Zap(ply, 68) end
		ply:ViewPunch(Angle(math.Rand(-1.6, 1.6), math.Rand(-1.6, 1.6), math.Rand(-1.6, 1.6)))
	end)
end

-- picking up a rigged weapon
hook.Add("WeaponEquip", "hg_faultywiring", function(wep, ply)
	if not IsValid(wep) or not wep:GetNWBool("hgFaultyWired", false) then return end
	constraint.RemoveAll(wep) -- taken out of a dead hand
	timer.Simple(0, function()
		if not IsValid(ply) or not IsValid(wep) or wep:GetOwner() ~= ply then return end
		-- how long the hand is on its way to it (sv_item_hands.lua)
		local coming = (wep.fracComing or 0) - CurTime() - 1
		if coming < 0.2 then hg.Electrocute(ply, { weapon = wep }) return end
		wep.hgShockHold = true -- (it is not raised any more, sh_utility.lua)
		timer.Simple(coming > 0.68 and 0.42 or 0.28, function() Seized(ply, wep) end)
	end)
end)

-- nothing works while it has them
hook.Add("StartCommand", "hg_electro_lock", function(ply, cmd)
	if not ply.hgShockLock then return end
	if ply.hgShockLock < CurTime() then ply.hgShockLock = nil return end
	cmd:ClearMovement()
	cmd:ClearButtons()
end)
hook.Add("PlayerSwitchWeapon", "hg_electro_lock", function(ply)
	if (ply.hgShockLock or 0) > CurTime() then return true end
end)

-- killed by it: the weapon stays gripped in the corpse's hand, still live
hook.Add("DoPlayerDeath", "hg_faultywiring", function(ply)
	local wep = ply.hgElectroWep
	ply.hgElectroWep = nil
	if not IsValid(wep) or not ply.hgElectroKilled then return end
	if wep:GetOwner() == ply and ply:GetActiveWeapon() ~= wep then
		ply:DropWeapon(wep)
	end
	-- after sv_inventory has dropped / placed the active weapon (0.1s)
	timer.Simple(0.2, function()
		if not IsValid(wep) or not IsValid(ply) or IsValid(wep:GetOwner()) then return end
		local rag = ply:GetNWEntity("RagdollDeath")
		if not IsValid(rag) then return end
		local bon = rag:LookupBone("ValveBiped.Bip01_R_Hand")
		local pb = bon and rag:TranslateBoneToPhysBone(bon)
		local phys = pb and rag:GetPhysicsObjectNum(pb)
		if not IsValid(phys) then return end
		constraint.RemoveAll(wep)
		wep:SetPos(phys:GetPos() + phys:GetAngles():Forward() * 3)
		wep:SetAngles(phys:GetAngles())
		constraint.Weld(wep, rag, 0, pb, 0, true, false)
		SendFx(rag, 0, 10, true)
	end)
end)

hook.Add("PlayerSpawn", "hg_faultywiring", function(ply)
	ply.hgElectroToken = nil
	ply.hgElectroWep = nil
	ply.hgElectroKilled = nil
	local id = ply:EntIndex()
	timer.Remove("hg_electro_" .. id)
	timer.Remove("hg_electro_ko_" .. id)
	timer.Remove("hg_electro_snd_" .. id)
	ply:StopSound("tazer.wav")
end)

-- dying mid-shock must not leave the loop running on the hidden player
hook.Add("PlayerDeath", "hg_faultywiring_snd", function(ply)
	timer.Remove("hg_electro_snd_" .. ply:EntIndex())
	timer.Remove("hg_electro_ko_" .. ply:EntIndex())
	timer.Remove("hg_electro_" .. ply:EntIndex())
	ply.hgElectroToken = nil
	ply.hgElectroUntil = nil
	ply:StopSound("tazer.wav")
end)

-- the taser's darts: the same light and arcs, no burns
function hg.ElectroFx(body, seconds) SendFx(body, seconds, seconds, false) end

-- a rigged weapon lying around: every 10 seconds, one time in four, a few small sparks
-- (drawn and heard by whoever is near, cl_electrocution.lua)
function hg.FaultySparks(wep)
	net.Start("hg_electro_tell", true)
		net.WriteEntity(wep)
	net.SendPVS(wep:WorldSpaceCenter())
end
timer.Create("hg_faultywiring_sparks", 1, 0, function()
	if not cvSparks:GetBool() or next(rigged) == nil then return end
	local now = CurTime()
	for wep, at in pairs(rigged) do
		if not IsValid(wep) then
			rigged[wep] = nil
		elseif now >= at then
			rigged[wep] = now + TELL_EVERY
			if not IsValid(wep:GetOwner()) and not wep:GetNoDraw() and math.random() < TELL_CHANCE then hg.FaultySparks(wep) end
		end
	end
end)

local function CanTest(ply)
	return not IsValid(ply) or game.SinglePlayer() or ply:IsAdmin()
end

concommand.Add("faultywiring_test", function(ply)
	if not IsValid(ply) or not CanTest(ply) then return end
	local ent = ply:GetEyeTrace().Entity
	if not IsValid(ent) or not ent:IsWeapon() or IsValid(ent:GetOwner()) then
		ply:ChatPrint("[faultywiring_test] look at a weapon lying on the ground") return
	end
	hg.RigFaultyWeapon(ent, ply)
	ply:ChatPrint("[faultywiring_test] rigged " .. ent:GetClass() .. (hg.IsMetalMelee and not hg.IsMetalMelee(ent) and " (not metal melee: the item itself would refuse it)" or ""))
end)

concommand.Add("electrocute_test", function(ply, _, args)
	if not IsValid(ply) or not CanTest(ply) then return end
	local target = ply:GetEyeTrace().Entity
	if IsValid(target) and target:IsRagdoll() and hg.RagdollOwner then target = hg.RagdollOwner(target) end
	if not IsValid(target) or not target:IsPlayer() then target = ply end
	local a = args[1]
	local lethal = (a == "1" and true) or (a == "0" and false) or nil
	local r = hg.Electrocute(target, { lethal = lethal, force = true, jolt = a == "jolt", fall = args[2] })
	ply:ChatPrint("[electrocute_test] " .. target:Nick() .. " lethal=" .. tostring(r))
end)
