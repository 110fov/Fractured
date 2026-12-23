-- ============================================================================
-- Nosebleeds
--
-- A blunt hit to the face (fists, bats, kicks, crowbars, props, a bad fall on
-- the head) can start the nose bleeding. Blood drips from the nose for a while,
-- harder the harder the hit, and slowly costs a little blood. It stops on its
-- own, on death and on respawn. Drips come from the face on the player and on
-- their ragdoll while they're down.
-- ============================================================================

local NW_END, NW_SEV = "hg_nosebleed_end", "hg_nosebleed_sev"
local NW_WIPE = "hg_nosewipe_at" -- CurTime the left-hand nose wipe started
local WIPE_LEN = 2.4

local function OwnerOf(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end
	if hg and hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
	return nil
end

if SERVER then
	local MIN_DAMAGE = 4      -- lighter taps don't do anything
	local MIN_FALL = 8        -- hitting the floor head first
	local BLUNT = bit.bor(DMG_CLUB, DMG_CRUSH, DMG_GENERIC, DMG_FALL, DMG_PHYSGUN)
	local BLOOD_PER_SEC = 1.2 -- blood lost per second per severity level (out of 5000)

	function hg.StartNosebleed(ply, severity, duration)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
		severity = math.Clamp(math.floor(severity or 1), 1, 3)
		local now = CurTime()
		local left = math.max(ply:GetNWFloat(NW_END, 0) - now, 0)
		-- another hit keeps it going longer and can make it worse, never weaker
		ply:SetNWFloat(NW_END, now + math.min(left + (duration or 30), 150))
		ply:SetNWInt(NW_SEV, math.max(ply:GetNWInt(NW_SEV, 0), severity))
	end

	function hg.StopNosebleed(ply)
		if not IsValid(ply) then return end
		ply:SetNWFloat(NW_END, 0)
		ply:SetNWInt(NW_SEV, 0)
		ply:SetNWFloat(NW_WIPE, 0)
		ply.hgNextWipe = nil
	end

	hook.Add("HomigradDamage", "HG_Nosebleed", function(victim, dmgInfo, hitgroup)
		if hitgroup ~= HITGROUP_HEAD or not dmgInfo then return end
		if dmgInfo:IsBulletDamage() or dmgInfo:IsDamageType(DMG_SLASH) or dmgInfo:IsDamageType(DMG_BLAST) then return end
		local dt = dmgInfo:GetDamageType()
		if dt ~= 0 and bit.band(dt, BLUNT) == 0 then return end
		-- the damage the hit came in with: the skull and jaw scale what is left
		-- in dmgInfo to almost nothing
		local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage() or 0
		-- a body rolling along the floor bumps its head all the time
		if dmg < (dmgInfo:IsDamageType(DMG_FALL) and MIN_FALL or MIN_DAMAGE) then return end
		local ply = OwnerOf(victim)
		if not ply or not ply:Alive() then return end
		-- a solid punch usually does it, a heavy blow always does
		if math.random() > math.Clamp(dmg / 25, 0.35, 1) then return end
		local sev = dmg >= 35 and 3 or (dmg >= 15 and 2 or 1)
		hg.StartNosebleed(ply, sev, 20 + dmg * 1.5)
	end)

	-- the left hand is free: bare hands with the fists down, or a one-handed
	-- weapon (knives, one-handed melee, small items). Pistols and rifles are
	-- held with both hands.
	local ONE_HANDED = { knife = true, melee = true, normal = true, slam = true, grenade = true, fist = false }
	local function LeftHandFree(ply)
		local org = ply.organism
		-- a broken, dislocated or missing left arm can't do it
		if istable(org) and ((org.larm or 0) >= 1 or org.larmamputated or org.larmdislocation == true) then return false end
		if IsValid(ply.FakeRagdoll) or ply:GetNWBool("ZC_AA_Hold", false) then return false end
		if ply:GetNetVar("handcuffed", false) then return false end
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) then return true end
		if wep:GetClass() == "weapon_hands_sh" then
			return not (wep.GetFists and wep:GetFists())
		end
		if wep.IsPistolHoldType and wep:IsPistolHoldType() then return false end
		local ht = wep.GetHoldType and wep:GetHoldType() or ""
		return ONE_HANDED[ht] == true
	end
	hg.LeftHandFree = LeftHandFree -- sv_screen_blood.lua: wiping the face

	local WIPE_CHANCE = 0.35 -- per check (every 6-12 s while bleeding): not every time

	local nextTick = 0
	hook.Add("Think", "HG_Nosebleed_Drain", function()
		local now = CurTime()
		if now < nextTick then return end
		nextTick = now + 1
		for _, ply in player.Iterator() do
			local sev = ply:GetNWInt(NW_SEV, 0)
			if sev > 0 then
				if not ply:Alive() or ply:GetNWFloat(NW_END, 0) <= now then
					hg.StopNosebleed(ply)
				else
					local org = ply.organism
					if istable(org) and isnumber(org.blood) then
						org.blood = math.max(org.blood - BLOOD_PER_SEC * sev, 1)
					end

					-- now and then wipe it with the left hand, if that hand is free
					if not ply.hgNextWipe then ply.hgNextWipe = now + math.Rand(3, 6) end
					if now >= ply.hgNextWipe then
						ply.hgNextWipe = now + math.Rand(6, 12)
						if math.random() < WIPE_CHANCE and LeftHandFree(ply) then
							ply:SetNWFloat(NW_WIPE, now)
						end
					end
				end
			end
		end
	end)

	-- console test: start a nosebleed on yourself and wipe right away
	concommand.Add("nosebleed_test", function(ply, _, args)
		if not IsValid(ply) or not (ply:IsAdmin() or game.SinglePlayer()) then return end
		hg.StartNosebleed(ply, tonumber(args[1]) or 2, 40)
		if args[2] == "wipe" then ply:SetNWFloat(NW_WIPE, CurTime()) end
		ply:ChatPrint("Nosebleed started (severity " .. math.Clamp(tonumber(args[1]) or 2, 1, 3) .. "). Left hand free: " .. tostring(LeftHandFree(ply)))
	end)

	hook.Add("PlayerSpawn", "HG_Nosebleed_Reset", hg.StopNosebleed)
	hook.Add("PlayerDeath", "HG_Nosebleed_Reset", hg.StopNosebleed)
	return
end

-- ---------------------------------------------------------------------------
-- client: the drips
-- ---------------------------------------------------------------------------
local nextDrip = setmetatable({}, { __mode = "k" })
local told = setmetatable({}, { __mode = "k" })

-- by severity: 1 a bleed, 2 busted, 3 broken
local THOUGHTS = {
	{ "My nose is bleeding.", "I can taste blood. My nose is bleeding." },
	{ "My nose is busted.", "That busted my nose. It's pouring." },
	{ "My nose is broken.", "I felt it crunch. My nose is broken." },
}

-- the tip of the nose, from the "eyes" attachment (falls back to the head bone)
local function NosePos(ent)
	local att = ent:LookupAttachment("eyes")
	if att and att > 0 then
		local a = ent:GetAttachment(att)
		if a then
			return a.Pos + a.Ang:Forward() * 1.2 - a.Ang:Up() * 2.4, a.Ang
		end
	end
	local bone = ent:LookupBone("ValveBiped.Bip01_Head1")
	if bone then
		local m = ent:GetBoneMatrix(bone)
		if m then
			local ang = m:GetAngles()
			return m:GetTranslation() + ang:Forward() * 3 + ang:Right() * -5, ang
		end
	end
end

-- Fractured: the face streak (flat beams under the nose) and the screen
-- overlay (red haze + sliding drops at the bottom of the view) were removed:
-- the nose drips real blood particles below, which is enough.

hook.Add("Think", "HG_Nosebleed_Drips", function()
	if not hg or not hg.addBloodPart then return end
	local now = CurTime()
	local lp = LocalPlayer()
	for _, ply in player.Iterator() do
		local sev = ply:GetNWInt(NW_SEV, 0)
		local active = sev > 0 and ply:Alive() and ply:GetNWFloat(NW_END, 0) > now
		if not active then
			told[ply] = nil
			continue
		end
		if ply == lp and not told[ply] then
			told[ply] = true
			-- a thought, only with the "New thoughts" setting on
			local cv = GetConVar("hg_newthoughts")
			if ply.Notify and (not cv or cv:GetBool()) then
				local pool = THOUGHTS[math.Clamp(sev, 1, 3)]
				ply:Notify(pool[math.random(#pool)], 3)
			end
		end
		if (nextDrip[ply] or 0) > now then continue end
		local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		if ent:IsDormant() or ent:GetPos():DistToSqr(EyePos()) > 1500 * 1500 then
			nextDrip[ply] = now + 0.5
			continue
		end
		-- worse bleeds drip faster, and the flow eases off as it runs out
		local left = ply:GetNWFloat(NW_END, 0) - now
		local ease = math.Clamp(left / 10, 0.35, 1)
		-- kept sparse: a nosebleed leaves a few spots, not a pool
		nextDrip[ply] = now + math.Rand(3.5, 6) / (math.sqrt(sev) * ease)
		local pos, ang = NosePos(ent)
		if not pos then continue end
		-- in first person, keep your own drips just out of the camera
		if ply == lp and ent == ply and not ply:ShouldDrawLocalPlayer() then
			pos = pos + ang:Forward() * 2.5
		end
		local n = 1
		for i = 1, n do
			local vel = Vector(math.Rand(-4, 4), math.Rand(-4, 4), math.Rand(-15, -5)) + ang:Forward() * math.Rand(2, 8)
			local size = math.Rand(0.5, 0.8) * (0.8 + sev * 0.1)
			hg.addBloodPart(pos + VectorRand(-0.3, 0.3), vel, nil, size, size, false, false, ent)
		end
	end
end)

-- ---------------------------------------------------------------------------
-- client: wiping the nose with the left hand. The server picks when (NW_WIPE,
-- only with a free left hand, not every time). Called from hg.MainTPIKFunction
-- (cl_tpik.lua), on the shared hands (homigrad/cl_frac_hands.lua).
--
-- Two passes under the nose with the side of the finger, a look at what came
-- off, and it is wiped on the trousers.
-- ---------------------------------------------------------------------------
function hg.NoseHands(ply, ent, wpn)
	local at = ply:GetNWFloat(NW_WIPE, 0)
	if at <= 0 then return end
	local f = (CurTime() - at) / WIPE_LEN
	if f < 0 or f >= 1 or ent ~= ply or not ply:Alive() or not IsValid(wpn) then return end
	if ply:GetNWBool("ZC_NeckStagger", false) or IsValid(ply:GetNWEntity("FracLootEnt")) then return end
	local H = hg.FracHands
	if not H or not hg.CanUseLeftHand(ply) then return end
	local fr = H.Frame(ply)
	local nose, look = NosePos(ply)
	if not fr or not nose then return end
	local E = H.Ease
	local up = fr.up
	local yaw = Angle(0, look.y, 0)
	local fwd, right = yaw:Forward(), yaw:Right()

	-- across under the nose, right to left: once slowly, once quickly
	local pass = f < 0.2 and 0 or f < 0.38 and E((f - 0.2) / 0.18) or f < 0.45 and 1 - E((f - 0.38) / 0.07) or E((f - 0.45) / 0.12)
	local press = math.sin(math.Clamp((f - 0.2) / 0.37, 0, 1) * math.pi)
	local face = nose - up * (2.1 - 0.35 * press) + fwd * (2.2 - 0.7 * press) + right * Lerp(pass, 2.6, -3.4)
	local seen = fr.mid + fr.fwd * 13 - fr.right * 5 - up * 1.5
	local leg = fr.mid - fr.right * 9.5 + fr.fwd * (3.5 + 1.5 * math.sin(f * 40)) - up * (21 + 2 * E((f - 0.86) / 0.08))

	local toLook, toLeg = E((f - 0.57) / 0.1), E((f - 0.74) / 0.11)
	local palm = LerpVector(toLeg, LerpVector(toLook, face, seen), leg)
	-- side of the finger against the lip, then the palm turned up to the eyes, then flat on the leg
	local fingers = LerpVector(toLeg, LerpVector(toLook, right * 0.9 + up * 0.25 + fwd * 0.1, fr.right * 0.75 + fr.fwd * 0.35 + up * 0.35), -up * 0.9 + fr.fwd * 0.3)
	local normal = LerpVector(toLeg, LerpVector(toLook, -fwd * 0.8 - up * 0.45, up * 0.5 - fr.fwd * 0.8), fr.right)
	local ang = H.PalmAngle(fingers, normal)
	local w = E(f / 0.17) * (1 - E((f - 0.9) / 0.1))

	ply.lerp_lh = 1
	H.ElbowOut(ply, fr, "L", 12, 10, 1)
	H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 21), ang, w)
	-- loosely closed for the wipe, opened to look, rubbing on the way off
	local open = toLook * (1 - toLeg)
	H.Fingers(ply, "L", { Lerp(open, -26, -8), Lerp(open, -34, -14), Lerp(open, -20, -8), w = w, amp = open > 0.5 and 0.35 or 0.04, rate = 9 })
end