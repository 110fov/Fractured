--\\ Head amputation reaction.
-- When a player's head comes off, the body does not always just go limp.
-- Three things can happen instead, chosen at random:
--   * violent convulsion - forearms and hands shake hard, feet only a little
--   * the arms tense up, hands pulled to the chest and clenched
--   * every limb stiffens and rises slightly
-- The tension is held for a few seconds, then the limbs sag slowly back down
-- instead of snapping limp. The convulsion is the most common outcome but it
-- deliberately does not fire on every single amputation.

local vecUp = Vector(0, 0, 1)

local TWITCH, TENSE, RAISE = 1, 2, 3

local active = {}

local function Phys(rag, logical)
	local num = hg.realPhysNum and hg.realPhysNum(rag, logical) or logical
	local phys = rag:GetPhysicsObjectNum(num)
	return IsValid(phys) and phys or nil
end

local FINGERS = {
	{ "Finger0", 0.5, true }, { "Finger01", 0.6, true }, { "Finger02", 0.5, true },
	{ "Finger1", 1.0 }, { "Finger11", 1.1 }, { "Finger12", 0.55 },
	{ "Finger2", 1.0 }, { "Finger21", 1.1 }, { "Finger22", 0.55 },
	{ "Finger3", 0.95 }, { "Finger31", 1.05 }, { "Finger32", 0.55 },
	{ "Finger4", 0.9 }, { "Finger41", 1.0 }, { "Finger42", 0.5 },
}
local FINGER_CURL = Angle(0, -72, 0)
local THUMB_CURL = { R = Angle(0, 0, 80), L = Angle(0, 0, -80) }

-- Full fist, not a claw: curl every finger joint and fold the thumb in.
local function SetFingers(rag, side, amount)
	amount = math.Clamp(amount, 0, 1)
	for _, f in ipairs(FINGERS) do
		local id = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
		if id then
			local curl = f[3] and THUMB_CURL[side] or FINGER_CURL
			rag:ManipulateBoneAngles(id, curl * (amount * f[2]))
		end
	end
end

local function ClearFingers(rag)
	SetFingers(rag, "L", 0)
	SetFingers(rag, "R", 0)
end

local function Drive(rag, logical, pos, speed, damp)
	hg.ShadowControl(rag, logical, 0.06, nil, nil, nil, pos, speed, damp)
end

-- Zero-strength shadow controls at the limbs' own positions:
-- ComputeShadowControl persists on the physics objects, so when the reaction
-- ends the last drive would otherwise keep pinning the limbs in place
-- (the same stale-target problem the wound-hold release in sv_input.lua
-- works around).
local function ReleaseLimbs(rag)
	local release = {}
	release.secondstoarrive = 0.01
	release.maxangular = 0
	release.maxangulardamp = 0
	release.maxspeed = 0
	release.maxspeeddamp = 0
	release.teleportdistance = 0
	for _, num in ipairs({0, 4, 6, 5, 7, 9, 12, 13, 14}) do
		local phys = Phys(rag, num)
		if phys then
			release.pos = phys:GetPos()
			release.angle = phys:GetAngles()
			phys:ComputeShadowControl(release)
			phys:Wake()
		end
	end
end

-- A fake corpse keeps its joints rigid for normal control. A convulsion is
-- exactly the kind of involuntary motion that needs a little give, otherwise
-- the solver has nowhere to send the energy (this is the same reason the taser
-- re-enables stretch while the body is out of control).
local function SetStretch(rag, on)
	if on then
		if rag.hgStretchDisabled then
			rag.hgStretchDisabled = nil
			rag.hgStretchWasRigid = true
			pcall(function() rag:SetSaveValue("m_ragdoll.allowStretch", true) end)
		end
	elseif rag.hgStretchWasRigid then
		-- only re-rigidify bodies we loosened ourselves; a normal death ragdoll
		-- keeps its stock stretchy joints
		rag.hgStretchWasRigid = nil
		rag.hgStretchDisabled = true
		pcall(function() rag:SetSaveValue("m_ragdoll.allowStretch", false) end)
	end
end

-- Small chaotic shake: three different frequencies per axis so the limbs do
-- not move together like they are animated.
local function Jitter(seed, amp, t)
	return Vector(
		math.sin(t * 47 + seed * 1.7),
		math.sin(t * 59 + seed * 2.3),
		math.sin(t * 41 + seed * 0.9)
	) * amp
end

local function StartReaction(rag)
	if not IsValid(rag) then return end

	local ply = rag.ply
	if not IsValid(ply) or not ply:IsPlayer() then return end

	if rag.hgHeadAmpDone then return end
	rag.hgHeadAmpDone = true

	-- Keep the corpse rigid. Stretchy joints let limb jerks pull the whole
	-- body around (and off the ground); the angular twitches below do not
	-- need stretch to read as seizing.
	rag.hgStretchDisabled = true
	pcall(function() rag:SetSaveValue("m_ragdoll.allowStretch", false) end)

	local mode = TWITCH
	-- The head is gone: the body clenches its fists and flails for a few
	-- seconds. Do not randomise this away to the calmer tense/raise poses.
	local now = CurTime()
	local hold = math.Rand(3.0, 4.5)
	local sag = 1.0

	-- Clients use this to keep the fake player's fingers clenched even when
	-- the fake-fist IK is overwriting the ragdoll hand bones.
	if IsValid(ply) then
		ply:SetNWFloat("ZC_HeadAmpUntil", now + hold + sag)
	end

	local pelvis = Phys(rag, 0)
	local anchor
	if pelvis then
		local ground = util.TraceLine({
			start = pelvis:GetPos(),
			endpos = pelvis:GetPos() - vecUp * 512,
			filter = rag,
			mask = MASK_SOLID,
		})
		-- No ground under the pelvis: leave anchor nil and let gravity take
		-- the body. Anchoring to its current (possibly airborne) position
		-- would freeze it in the air.
		anchor = ground.Hit and (ground.HitPos + vecUp * 8) or nil
	end

	active[rag] = {
		mode = mode,
		activeEnd = now + hold,
		endTime = now + hold + sag,
		phase = math.Rand(0, 100),
		anchor = anchor,
	}
end

hg.StartHeadAmpReaction = StartReaction

hook.Add("hg_head_amputated", "HG_HeadAmpReaction", function(rag)
	StartReaction(rag)

	-- A standing player is passed as the player entity; the actual corpse is
	-- spawned a tick later. Run the same seizure on that death ragdoll.
	if IsValid(rag) and rag:IsPlayer() then
		timer.Simple(0.1, function()
			if not IsValid(rag) then return end
			local death = rag:GetNWEntity("RagdollDeath") or rag.FakeRagdoll
			if IsValid(death) then
				death.ply = death.ply or rag
				StartReaction(death)
			end
		end)
	end
end)

hook.Add("Think", "HG_HeadAmpReaction", function()
	if next(active) == nil then return end

	local now = CurTime()

	for rag, st in pairs(active) do
		if not IsValid(rag) then
			active[rag] = nil
			continue
		end

		if now >= st.endTime then
			ReleaseLimbs(rag)
			ClearFingers(rag)
			active[rag] = nil
			-- re-rigidify a moment later, after the limbs have started to fall
			-- free, so the joints do not snap while still mid-sag
			timer.Simple(0.15, function()
				if IsValid(rag) then SetStretch(rag, false) end
			end)
			continue
		end

		-- 0 while the limbs are tense, then 0..1 as they sag back down; the
		-- smoothstep eases the sag out instead of a linear slide.
		local sagLin = math.Clamp((now - st.activeEnd) / math.max(st.endTime - st.activeEnd, 0.01), 0, 1)
		local sag = sagLin * sagLin * (3 - 2 * sagLin)
		local sagDown = sag * 32

		if st.mode == TWITCH then
			local damp = 1 - sag

			if now < st.activeEnd then
				-- Fast, violent muscle jerks: replace the angular velocity of
				-- the limb physics with a short random impulse every few
				-- frames. No position targets are used, so the body falls and
				-- settles naturally instead of being held in the air.
				st.nextJerk = st.nextJerk or 0
				if now >= st.nextJerk then
					st.nextJerk = now + math.Rand(0.035, 0.09)
					local strength = 200 * damp
					for _, n in ipairs({2, 3, 4, 6, 5, 7, 8, 11, 9, 12, 13, 14}) do
						local p = Phys(rag, n)
						if p then
							p:SetAngleVelocity(VectorRand(-strength, strength))
						end
					end
				end
			else
				-- sag: damp the twitch velocity out instead of pinning limbs
				for _, n in ipairs({2, 3, 4, 6, 5, 7, 8, 11, 9, 12, 13, 14}) do
					local p = Phys(rag, n)
					if p then
						p:SetAngleVelocity(p:GetAngleVelocity() * 0.85)
					end
				end
			end

			local fist = damp
			SetFingers(rag, "L", fist)
			SetFingers(rag, "R", fist)

		elseif st.mode == TENSE then
			local spine = Phys(rag, 1)
			local chestPos = spine and spine:GetPos()
			if not chestPos then
				local main = Phys(rag, 0)
				chestPos = main and (main:GetPos() + vecUp * 25) or nil
			end

			if chestPos then
				local torsoAng = (spine and spine:GetAngles()) or rag:GetAngles()
				local bodyRight = torsoAng:Right()
				local bodyFwd = torsoAng:Forward()

				-- A fast fall must not be braked by the tension: the drives
				-- scale down with the body's speed so the ragdoll falls at
				-- normal speed while the limbs still read as tensed. The sag
				-- eases them out further, so the tense-to-limp transition is
				-- gradual instead of a sudden release.
				local ref = spine or Phys(rag, 0)
				local relax = ref and math.Clamp((ref:GetVelocity():Length() - 150) / 300, 0, 1) or 0
				local tf = (1 - relax * 0.85) * (1 - sag * 0.85)

				Drive(rag, 5, chestPos - bodyRight * 7 - bodyFwd * 4 + vecUp * 2 - vecUp * sagDown, 340 * tf, 240 * tf)
				Drive(rag, 7, chestPos + bodyRight * 7 - bodyFwd * 4 + vecUp * 2 - vecUp * sagDown, 340 * tf, 240 * tf)

				local lf, rf = Phys(rag, 4), Phys(rag, 6)
				if lf then Drive(rag, 4, lf:GetPos() - bodyRight * 4 - vecUp * sagDown * 0.5, 200 * tf, 160 * tf) end
				if rf then Drive(rag, 6, rf:GetPos() + bodyRight * 4 - vecUp * sagDown * 0.5, 200 * tf, 160 * tf) end
			end

			local fist = 1 - sag
			SetFingers(rag, "L", fist)
			SetFingers(rag, "R", fist)

		else -- RAISE
			local spine = Phys(rag, 1)
			local bodyRight = (spine and spine:GetAngles():Right()) or rag:GetAngles():Right()

			local lu, ru = Phys(rag, 3), Phys(rag, 2)
			local lf, rf = Phys(rag, 4), Phys(rag, 6)
			local lc, rc = Phys(rag, 12), Phys(rag, 9)
			local lft, rft = Phys(rag, 13), Phys(rag, 14)

			-- A fast fall must not be braked by the raise (same gate as the
			-- tense pose); the sag eases the drives out so the limbs go limp
			-- gradually. A small tremble keeps the stiff pose from reading
			-- as welded.
			local ref = spine or Phys(rag, 0)
			local relax = ref and math.Clamp((ref:GetVelocity():Length() - 150) / 300, 0, 1) or 0
			local tf = (1 - relax * 0.85) * (1 - sag * 0.85)

			local twitchL = Jitter(st.phase + 1, 2.0, now * 2.6)
			local twitchR = Jitter(st.phase + 7, 2.0, now * 2.6)

			if lu then Drive(rag, 5, lu:GetPos() - bodyRight * 9 + vecUp * 15 - vecUp * sagDown + twitchL, 320 * tf, 220 * tf) end
			if ru then Drive(rag, 7, ru:GetPos() + bodyRight * 9 + vecUp * 15 - vecUp * sagDown + twitchR, 320 * tf, 220 * tf) end
			if lf then Drive(rag, 4, lf:GetPos() - bodyRight * 3 + vecUp * 4 - vecUp * sagDown * 0.5 + Jitter(st.phase + 3, 1.4, now * 2.6), 260 * tf, 190 * tf) end
			if rf then Drive(rag, 6, rf:GetPos() + bodyRight * 3 + vecUp * 4 - vecUp * sagDown * 0.5 + Jitter(st.phase + 11, 1.4, now * 2.6), 260 * tf, 190 * tf) end

			-- the legs used to rise too high: a much smaller lift, easing
			-- down sooner than the arms
			if lc then Drive(rag, 12, lc:GetPos() + vecUp * 1.5 - vecUp * sagDown * 0.4, 220 * tf, 170 * tf) end
			if rc then Drive(rag, 9, rc:GetPos() + vecUp * 1.5 - vecUp * sagDown * 0.4, 220 * tf, 170 * tf) end
			if lft then Drive(rag, 13, lft:GetPos() + vecUp * 1 - vecUp * sagDown * 0.4, 220 * tf, 170 * tf) end
			if rft then Drive(rag, 14, rft:GetPos() + vecUp * 1 - vecUp * sagDown * 0.4, 220 * tf, 170 * tf) end

			local fist = 1 - sag
			SetFingers(rag, "L", fist)
			SetFingers(rag, "R", fist)
		end
	end
end)
