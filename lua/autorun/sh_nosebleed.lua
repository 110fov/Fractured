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
		-- blood detail at maximum: it runs down the face instead (homigrad/cl_max_blood.lua)
		if hg.MaxBlood and hg.MaxBlood() then continue end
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
-- The back of a closed fist goes hard across under the nose, elbow up, the arm carries on
-- out to the side, and the blood is flicked off the knuckles: down, stopped dead, and once
-- more for what is left.
-- ---------------------------------------------------------------------------
local WIPE_AT, WIPE_END = 0.46, 0.72             -- seconds: across the lip
local FLICK, FLICK2 = 1.13, 1.5                  -- where the fist stops

-- (seconds, right, forward, up from the chest, how far the wrist is cocked back)
local FLING = {
	{ 0.72, -7, 11, 7, 0.1 }, { 0.86, -13, 11, 6, 0.35 }, { 1.03, -11, 8, 9, 1 }, { FLICK, -8, 18, -1, -0.75 },
	{ 1.2, -8.5, 17, 0.5, -0.3 }, { 1.4, -9.5, 11, 6, 0.8 }, { FLICK2, -7.5, 17.5, -2, -0.7 },
	{ 1.6, -8, 16, -1.5, -0.2 }, { 1.85, -10, 11, -8, 0 }, { 2.4, -11, 4, -19, 0 },
}
local function Fling(t, E)
	for i = 2, #FLING do
		local a, b = FLING[i - 1], FLING[i]
		if t <= b[1] then
			local k = math.Clamp((t - a[1]) / (b[1] - a[1]), 0, 1)
			-- into the flick it only gets faster, and there it stops
			k = (b[1] == FLICK or b[1] == FLICK2) and k * k or E(k)
			return Lerp(k, a[2], b[2]), Lerp(k, a[3], b[3]), Lerp(k, a[4], b[4]), Lerp(k, a[5], b[5])
		end
	end
	local e = FLING[#FLING]
	return e[2], e[3], e[4], e[5]
end

function hg.NoseHands(ply, ent, wpn)	local at = ply:GetNWFloat(NW_WIPE, 0)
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
	local up, t = fr.up, f * WIPE_LEN
	local yaw = Angle(0, look.y, 0)
	local fwd, right = yaw:Forward(), yaw:Right()

	-- up to the far side of the nose, pressed on, and across
	local pass = math.Clamp((t - WIPE_AT) / (WIPE_END - WIPE_AT), 0, 1)
	pass = pass * pass * (2.2 - 1.2 * pass)
	local press = E((t - 0.3) / 0.14) * (1 - E((t - WIPE_END + 0.04) / 0.08))
	local face = nose - up * (1.7 - 0.5 * pass) + fwd * (3.4 - 1.5 * press) + right * Lerp(pass, 3.4, -5.5)
	-- the back of the hand is on the lip, the knuckles lead round as the arm opens
	local fFace = right * Lerp(pass, 0.95, 0.55) + fwd * Lerp(pass, 0.1, 0.75) + up * Lerp(pass, 0.05, 0.3)
	local nFace = fwd * Lerp(pass, 0.9, 0.5) - up * 0.45 - right * 0.2 * pass

	local r, o, u, cock = Fling(t, E)
	local out = fr.mid + fr.right * r + fr.fwd * o + up * u
	-- the forearm throws it, the wrist snaps after it
	local fOut = fr.fwd * (0.85 - 0.25 * cock) + up * (0.15 + 0.85 * cock) - fr.right * 0.2
	local nOut = fr.right * 0.75 - up * 0.45 + fr.fwd * 0.3 * cock

	local go = E((t - WIPE_END + 0.03) / 0.16)
	local palm, ang = LerpVector(go, face, out), H.PalmAngle(LerpVector(go, fFace, fOut), LerpVector(go, nFace, nOut))
	local w = E(t / 0.36) * (1 - E((t - 1.85) / 0.55))

	ply.lerp_lh = 1
	H.ElbowOut(ply, fr, "L", Lerp(go, 17, 11), Lerp(go, 2, 11), 1)
	H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 21), ang, w)
	-- a closed fist all the way
	H.Fingers(ply, "L", { -78, -102, -64, w = w, tuck = 1 })

	-- what flies off it, where it stops
	local n = t >= FLICK2 and 2 or t >= FLICK and 1 or 0
	local had = ply.hgNoseFlick
	if not had or had.at ~= at then had = { at = at, n = n } ply.hgNoseFlick = had end
	if n > had.n then
		had.n = n
		if hg.addBloodPart and palm:DistToSqr(EyePos()) < 1000 * 1000 then
			local away = (fr.fwd * 0.75 - up * 0.65 - fr.right * 0.35):GetNormalized()
			for _ = 1, n == 1 and 7 or 3 do
				local s = math.Rand(0.35, 0.8)
				hg.addBloodPart(palm + fOut:GetNormalized() * 2.5 + VectorRand(-1, 1), away * math.Rand(90, 210) + VectorRand(-32, 32) + ply:GetVelocity() * 0.6, nil, s, s, false, false, ply)
			end
		end
		ply:EmitSound("weapons/slam/throw.wav", 50, math.random(128, 142), n == 1 and 0.22 or 0.14)
	end
end