-- Choke escape system (server)
-- Lets the player being choked struggle with E: every press adds heat to the
-- passive pedalling/prying overlay, gives a short kick toward the strangler,
-- shakes the victim's HUD, and rolls a small chance to break the choke and
-- knock the strangler down.
-- Works with both weapon_hands_sh chokes and weapon_hg_fiberwire strangles
-- (they share the rag.Strangler / rag.StrangleLocked flags).

local hg = hg
local vector_up = Vector(0, 0, 1)

local cvarChance = CreateConVar("hg_chokeescape_chance", "0.03", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Chance per struggle kick to escape a choke", 0, 1)
local cvarDebounce = CreateConVar("hg_chokeescape_debounce", "0.4", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Minimum seconds between struggle kicks", 0.1, 2)

-- Cleanly end a choke regardless of which weapon started it
local function BreakChoke(rag)
	local strangler = rag.Strangler

	if IsValid(strangler) and strangler:IsPlayer() then
		local wep = strangler:GetActiveWeapon()
		if IsValid(wep) then
			if wep.StopChoke and wep.GetIsChoking and wep:GetIsChoking() then
				wep:StopChoke()
			end
			if wep.BreakStrangle and wep.GetStrangling and wep:GetStrangling() then
				wep:BreakStrangle()
			end
		end

		-- cover the case where the choking weapon is not the active one
		local hands = strangler:GetWeapon("weapon_hands_sh")
		if IsValid(hands) and hands ~= wep and hands.GetIsChoking and hands:GetIsChoking() then
			hands:StopChoke()
		end
		local fw = strangler:GetWeapon("weapon_hg_fiberwire")
		if IsValid(fw) and fw ~= wep and fw.GetStrangling and fw:GetStrangling() then
			fw:BreakStrangle()
		end
	end

	-- safety net in case no weapon could clean up
	if rag.StrangleLocked ~= nil or rag.Strangler ~= nil then
		rag.Strangler = nil
		rag.StrangleLocked = nil
		if rag._oldCollisionGroup then
			rag:SetCollisionGroup(rag._oldCollisionGroup)
			rag._oldCollisionGroup = nil
		end
	end
end

hg.BreakChoke = hg.BreakChoke or BreakChoke

-- 3% (configurable) escape: break the choke and kick the strangler down
local function EscapeChoke(ply, rag, strangler)
	BreakChoke(rag)

	ply:SetNWBool("BeingChoked", false)
	ply:SetNWFloat("ChokeEscapedAt", CurTime())
	ply.chokeKickSide = nil
	rag.chokeKick = nil
	rag.chokeStruggleKick = nil
	rag.chokeStruggleHeat = nil
	rag.chokeStruggleLastThink = nil
	rag.chokeStrugglePhase = nil
	rag.chokeStrugglePryPhase = nil
	rag.chokeStruggleWobblePhase = nil
	rag.chokeStruggleBotRamp = nil
	rag.chokeStruggleBotKickNext = nil

	if IsValid(strangler) and strangler:IsPlayer() and strangler:Alive() then
		if not IsValid(strangler.FakeRagdoll) then
			-- shove queued forces, then ragdoll them so the forces land on the fall
			-- (deferred like LegAttack does, so we don't fake mid-command)
			local away = strangler:GetPos() - rag:GetPos()
			away.z = 0
			away:Normalize()

			hg.AddForceRag(strangler, 0, away * 4200 + vector_up * 1100, 0.3)
			hg.AddForceRag(strangler, 1, away * 2600 + vector_up * 500, 0.3)
			timer.Simple(0, function()
				if IsValid(strangler) and strangler:Alive() and not IsValid(strangler.FakeRagdoll) then
					hg.Fake(strangler)
				end
			end)
		else
			local rag2 = strangler.FakeRagdoll
			local phys = rag2:GetPhysicsObjectNum(hg.realPhysNum(rag2, 0))
			if IsValid(phys) then
				phys:ApplyForceCenter(((rag2:GetPos() - rag:GetPos()):GetNormalized() + vector_up * 0.4):GetNormalized() * 5000)
			end
		end

		strangler:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 70, math.random(90, 105), 0.50)
		strangler:ViewPunch(Angle(-6, math.Rand(-4, 4), math.Rand(-6, 6)))
	end

	rag:EmitSound("player/shove_0" .. math.random(1, 5) .. ".wav", 70, math.random(95, 110), 0.50)
end

-- One struggle kick: alternate legs, add to the pedalling heat, and let the
-- passive choke overlay carry the actual limb motion. The overlay reads
-- rag.chokeStruggleKick for the short extra extension toward the strangler.
local function DoChokeKick(ply, rag)
	local strangler = rag.Strangler
	if not IsValid(strangler) then return end

	local org = ply.organism
	if org then
		if org.otrub then return end -- unconscious: cannot struggle
		if org.stamina and org.stamina.subadd ~= nil then
			org.stamina.subadd = org.stamina.subadd + 2 -- struggling is exhausting
		end
	end

	-- kick direction: from the victim's head toward the strangler's chest
	local headPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, 10))
	local headPos = IsValid(headPhys) and headPhys:GetPos() or rag:GetPos()
	local chestPos = strangler:GetPos() + strangler:OBBCenter()
	local dir = chestPos - headPos
	dir:Normalize()

	-- alternate legs so the struggle reads naturally
	ply.chokeKickSide = not ply.chokeKickSide
	local side = ply.chokeKickSide and 1 or -1

	if org then
		local legBad
		if side == 1 then
			legBad = (org.rleg or 0) >= 1 or org.rlegdislocation or org.rlegamputated
		else
			legBad = (org.lleg or 0) >= 1 or org.llegdislocation or org.llegamputated
		end
		if legBad then return end
	end

	local thigh, calf, foot
	if side == 1 then
		thigh, calf, foot = 8, 9, 14  -- right leg
	else
		thigh, calf, foot = 11, 12, 13 -- left leg
	end

	local forceMul = 1 + (rag.chokeStruggleHeat or 0) * 0.5
	local footPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, foot))
	if IsValid(footPhys) then
		footPhys:ApplyForceCenter((dir + vector_up * 0.35):GetNormalized() * 1500 * forceMul)
	end
	local calfPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, calf))
	if IsValid(calfPhys) then
		calfPhys:ApplyForceCenter((dir + vector_up * 0.2):GetNormalized() * 950 * forceMul)
	end

	-- Every real kick raises the struggle heat. The overlay turns that into
	-- faster, wider pedalling and frantic prying; the short kick window makes
	-- the chosen leg snap out toward the strangler.
	local now = CurTime()
	rag.chokeStruggleHeat = math.min(1, (rag.chokeStruggleHeat or 0) + 0.18)
	rag.chokeStruggleLastPress = now
	rag.chokeStruggleKick = {
		side = side,
		at = now,
		endAt = now + 0.42,
	}
	ply:SetNWFloat("ChokeKickAt", now)

	-- Ragdoll impact audio removed.
	rag:EmitSound("player/clothes_generic_foley_0" .. math.random(1, 5) .. ".wav", 60, math.random(95, 115), 0.45)

	if math.random() < cvarChance:GetFloat() then
		EscapeChoke(ply, rag, strangler)
	end
end

-- E press detection for the strangled player (one kick per fresh press).
-- Heat is added on every fresh press, even during the escape debounce, so
-- mashing E visibly accelerates the pedalling and the hand-prying.
hook.Add("StartCommand", "ChokeEscapeInput", function(ply, cmd)
	if not ply:Alive() then
		ply.chokeUseHeld = nil
		return
	end

	local rag = ply.FakeRagdoll
	local choked = IsValid(rag) and rag.StrangleLocked == true and IsValid(rag.Strangler)
	if not choked then
		ply.chokeUseHeld = nil
		ply.chokeKickSide = nil
		return
	end

	if not cmd:KeyDown(IN_USE) then
		ply.chokeUseHeld = nil
		return
	end

	if ply.chokeUseHeld then return end -- must release and press again
	ply.chokeUseHeld = true

	local now = CurTime()
	rag.chokeStruggleHeat = math.min(1, (rag.chokeStruggleHeat or 0) + 0.22)
	rag.chokeStruggleLastPress = now

	-- every fresh E makes the HUD shake, even when the escape roll is on cooldown
	ply:SetNWFloat("ChokeKickAt", now)

	if (ply.nextChokeKick or 0) > now then return end
	ply.nextChokeKick = now + cvarDebounce:GetFloat()

	DoChokeKick(ply, rag)
end)

-- keep the networked "being choked" flag in sync with either choke weapon
hook.Add("Think", "ChokeEscapeState", function()
	for _, ply in ipairs(player.GetAll()) do
		local rag = ply.FakeRagdoll
		local choked = IsValid(rag) and rag.StrangleLocked == true and IsValid(rag.Strangler)

		if choked ~= ply:GetNWBool("BeingChoked") then
			ply:SetNWBool("BeingChoked", choked)
		end

		if not choked and IsValid(rag) then
			rag.chokeStruggleHeat = nil
			rag.chokeStruggleKick = nil
			rag.chokeStruggleLastThink = nil
			rag.chokeStrugglePhase = nil
			rag.chokeStrugglePryPhase = nil
			rag.chokeStruggleWobblePhase = nil
			rag.chokeStruggleBotRamp = nil
			rag.chokeStruggleBotKickNext = nil
		end
	end
end)

-- Passive struggle while choked -------------------------------------------------
-- Being strangled keeps the victim fighting even with no input: their knees are
-- tucked up and the legs pedal in the air, while both hands claw at the grip on
-- the neck. Each E press feeds `rag.chokeStruggleHeat`; the overlay turns that
-- heat into faster, wider pedalling, short kicks toward the strangler and
-- frantic prying. The normal fake control still drives the torso and this runs
-- right after it, overriding the limbs only. Proximal bones get a position-only
-- hold, which clears the standing-pose angle lock and lets the joint rotate
-- freely; distal targets are placed one bone length away so nothing fights the
-- joints.
local cvarStruggle = CreateConVar("hg_chokestruggle_enabled", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Automatic pedalling / neck-prying struggle while choked", 0, 1)
local cvarBotStruggle = CreateConVar("hg_chokestruggle_bot", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Simulate frantic E-mashing for bot victims so they kick, pry and can break free like a panicked player", 0, 1)

local STRUGGLE_RATE = 1.15          -- relaxed leg cycles per second
local STRUGGLE_RATE_MAX = 3.0       -- fully panicked leg cycles per second
local STRUGGLE_HEAT_DECAY = 0.65    -- heat lost per second with no E presses

local CHOKE_BONE = {
	pelvis = "ValveBiped.Bip01_Pelvis",
	head = "ValveBiped.Bip01_Head1",
	lThigh = "ValveBiped.Bip01_L_Thigh",
	lCalf = "ValveBiped.Bip01_L_Calf",
	lFoot = "ValveBiped.Bip01_L_Foot",
	rThigh = "ValveBiped.Bip01_R_Thigh",
	rCalf = "ValveBiped.Bip01_R_Calf",
	rFoot = "ValveBiped.Bip01_R_Foot",
	lUpperArm = "ValveBiped.Bip01_L_UpperArm",
	lForearm = "ValveBiped.Bip01_L_Forearm",
	lHand = "ValveBiped.Bip01_L_Hand",
	rUpperArm = "ValveBiped.Bip01_R_UpperArm",
	rForearm = "ValveBiped.Bip01_R_Forearm",
	rHand = "ValveBiped.Bip01_R_Hand",
}

local function ChokeBonePhys(rag, name)
	local bone = rag:LookupBone(name)
	if not bone then return nil end
	local physBone = rag:TranslateBoneToPhysBone(bone)
	if not physBone or physBone < 0 then return nil end
	local phys = rag:GetPhysicsObjectNum(physBone)
	if not IsValid(phys) then return nil end
	return phys
end

-- hg.ShadowControl drives by logical index and falls back to the pelvis on
-- models that miss a bone, so make sure the index really is the wanted bone.
local function ChokeBoneOK(rag, logical, name)
	local physBone = hg.realPhysNum(rag, logical)
	if not physBone then return false end
	local bone = rag:TranslatePhysBoneToBone(physBone)
	if not bone or bone < 0 then return false end
	return rag:GetBoneName(bone) == name
end

-- Bones the choke weapons (hands / fiberwire) and the struggle overlay drive
-- with ComputeShadowControl. Head and spine are the important ones: if they
-- are not released when the choke ends, the head stays pinned at the old hand
-- target and the neck skin stretches across the room.
local CHOKE_RELEASE_BONES = {
	"ValveBiped.Bip01_Head1",
	"ValveBiped.Bip01_Neck1",
	"ValveBiped.Bip01_Spine",
	"ValveBiped.Bip01_Spine1",
	"ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand",
	"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot",
	"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot",
}

-- ComputeShadowControl persists on the physics object until it is overwritten,
-- so releasing the choke must explicitly zero every joint the choke touched.
function hg.ReleaseChokeShadow(rag)
	if not IsValid(rag) then return end

	local release = {}
	release.secondstoarrive = 0.01
	release.maxangular = 0
	release.maxangulardamp = 0
	release.maxspeed = 0
	release.maxspeeddamp = 0
	release.teleportdistance = 0

	for _, name in ipairs(CHOKE_RELEASE_BONES) do
		local phys = ChokeBonePhys(rag, name)
		if IsValid(phys) then
			release.pos = phys:GetPos()
			release.angle = phys:GetAngles()
			phys:ComputeShadowControl(release)
			phys:Wake()
		end
	end

	rag.chokeStruggleDriving = nil
	rag.chokeReleased = true
end

hook.Add("PlayerDeath", "ChokeReleaseShadow", function(ply)
	-- Victim died: release their own fake body.
	local rag = IsValid(ply) and ply.FakeRagdoll
	if IsValid(rag) then hg.ReleaseChokeShadow(rag) end

	-- Attacker died while still holding a choke: release every body they
	-- were strangling, or the victim's head stays pinned to the last target.
	for _, other in ipairs(ents.FindByClass("prop_ragdoll")) do
		if other.Strangler == ply then
			other.Strangler = nil
			other.StrangleLocked = nil
			if other._oldCollisionGroup then
				other:SetCollisionGroup(other._oldCollisionGroup)
				other._oldCollisionGroup = nil
			end
			hg.ReleaseChokeShadow(other)
		end
	end
end)

local function ChokeClampReach(fromPos, toPos, minLen, maxLen)
	local diff = toPos - fromPos
	local len = diff:Length()
	if len < 0.001 then return fromPos + vector_up * minLen end
	if len > maxLen then return fromPos + diff * (maxLen / len) end
	if len < minLen then return fromPos + diff * (minLen / len) end
	return toPos
end

local function ChokeLegOK(org, side)
	if not org then return true end
	if side == 1 then
		return (org.rleg or 0) < 1 and not org.rlegdislocation and not org.rlegamputated
	end
	return (org.lleg or 0) < 1 and not org.llegdislocation and not org.llegamputated
end

function hg.ChokeStruggle(rag, ply)
	if not cvarStruggle:GetBool() then return end
	if not IsValid(rag) or not IsValid(ply) then return end

	if rag.StrangleLocked ~= true then
		-- The strangle just ended. Release the head/spine too: the weapons
		-- drive logical bone 10 and 1/2, and leaving those targets behind is
		-- what stretched the neck after the choker let go.
		if rag.chokeReleased ~= true then
			hg.ReleaseChokeShadow(rag)
		end
		return
	end

	-- A new choke starts with a fresh release state.
	rag.chokeReleased = nil

	local strangler = rag.Strangler
	if not IsValid(strangler) then
		hg.BreakChoke(rag) -- orphaned lock: never leave the victim frozen
		return
	end
	if not ply:Alive() then return end

	-- A choke overrides any fall-grab or ledge weld: both hands need to be
	-- free to claw at the strangler's grip.
	if hg.ClearFakeHandGrabs then hg.ClearFakeHandGrabs(rag) end

	local org = ply.organism
	if org and org.otrub then
		-- unconscious bodies go limp and stop contributing heat
		rag.chokeStruggleHeat = nil
		rag.chokeStruggleKick = nil
		rag.chokeStruggleLastThink = nil
		rag.chokeStrugglePhase = nil
		rag.chokeStrugglePryPhase = nil
		rag.chokeStruggleWobblePhase = nil
		return
	end
	if org and ((org.tasered or 0) > CurTime() or (org.lightstun or 0) > CurTime()) then
		-- Taser/stun owns the body; do not fight its convulsion with a pedal.
		return
	end

	local pelvis = ChokeBonePhys(rag, CHOKE_BONE.pelvis)
	if not pelvis then return end

	-- remember that the overlay is driving the limbs this tick, so the choke
	-- end can release the shadow controls it would otherwise leave behind
	rag.chokeStruggleDriving = true

	local pelvisPos = pelvis:GetPos()
	local head = ChokeBonePhys(rag, CHOKE_BONE.head)
	local headPos = head and head:GetPos()
	if not headPos then
		local headBone = ply:LookupBone(CHOKE_BONE.head)
		headPos = headBone and ply:GetBonePosition(headBone) or (pelvisPos + vector_up * 50)
	end

	local now = CurTime()
	local lastThink = rag.chokeStruggleLastThink or now
	local dt = math.Clamp(now - lastThink, 0, 0.1)
	rag.chokeStruggleLastThink = now

	-- Bots never press E themselves, so without this a bot victim would sit
	-- at the calm baseline forever: slow pedalling, small prying, no kicks,
	-- no escape rolls. Simulate its struggle input instead - the same frantic
	-- mash a panicked player does - so the bot ramps up, kicks at the
	-- strangler and can break free exactly like a player would.
	local isBot = cvarBotStruggle:GetBool() and ply.IsBot and ply:IsBot()
	if isBot then
		rag.chokeStruggleBotRamp = math.min(0.85, (rag.chokeStruggleBotRamp or 0) + dt * 0.35)

		local nextKick = rag.chokeStruggleBotKickNext
		if nextKick == nil then
			-- let the choke settle in before the bot starts fighting back
			nextKick = now + 0.6
		end
		if now >= nextKick then
			DoChokeKick(ply, rag) -- kicks, adds heat, rolls the escape chance
			nextKick = now + math.Rand(0.3, 0.55)
		end
		rag.chokeStruggleBotKickNext = nextKick
	else
		rag.chokeStruggleBotRamp = nil
		rag.chokeStruggleBotKickNext = nil
	end

	-- Heat only ever comes from E presses. It cools when the victim stops
	-- mashing, so the pedalling settles back into a weak, tired tread.
	local heat = math.max(0, (rag.chokeStruggleHeat or 0) - dt * STRUGGLE_HEAT_DECAY)
	if heat < 0.001 then heat = 0 end
	if isBot then
		-- the simulated mash keeps the struggle panicked between kicks
		heat = math.max(heat, rag.chokeStruggleBotRamp or 0)
	end
	rag.chokeStruggleHeat = heat

	local kick = rag.chokeStruggleKick
	if kick and now >= kick.endAt then
		rag.chokeStruggleKick = nil
		kick = nil
	end

	-- Accumulate the pedal phase instead of multiplying CurTime by the live
	-- rate: heat changes the rate, and a rate-multiplied clock would make the
	-- legs snap to a new angle every time E is pressed.
	local rate = STRUGGLE_RATE + (STRUGGLE_RATE_MAX - STRUGGLE_RATE) * heat
	local phase = rag.chokeStrugglePhase
	if phase == nil then phase = math.Rand(0, math.pi * 2) end
	phase = phase + dt * rate * math.pi * 2
	rag.chokeStrugglePhase = phase

	local toStrangler = strangler:GetPos() + strangler:OBBCenter() - pelvisPos
	toStrangler.z = 0
	local haveDir = toStrangler:LengthSqr() >= 1
	if haveDir then toStrangler:Normalize() end

	-- Body facing: AWAY from the strangler (a choke is applied from behind).
	-- It used to follow the victim's own mouse-look yaw: the legs then kicked
	-- toward wherever the victim looked, which pushed the whole body around
	-- in circles (the spin), since the view never turns with the body.
	local bodyForward
	if haveDir then
		bodyForward = -toStrangler
	else
		bodyForward = Angle(0, strangler:EyeAngles().y, 0):Forward()
		toStrangler = -bodyForward
	end
	local bodyRight = bodyForward:Cross(vector_up)

	-- Legs: knees are held up in a tuck and the feet pedal underneath. The
	-- chosen leg snaps out toward the strangler for a moment on each E kick.
	local function DriveLeg(thighLogical, thighName, calfLogical, calfName, footLogical, footName, legPhase, side)
		if not ChokeLegOK(org, side) then return end

		local thigh = ChokeBonePhys(rag, thighName)
		local calf = ChokeBonePhys(rag, calfName)
		local foot = ChokeBonePhys(rag, footName)
		if not thigh or not calf or not foot then return end

		local hipPos = thigh:GetPos()
		local kneePos = calf:GetPos()
		local thighLen = hipPos:Distance(kneePos)
		local calfLen = kneePos:Distance(foot:GetPos())
		if thighLen < 1 or calfLen < 1 then return end

		local s, c = math.sin(legPhase), math.cos(legPhase)

		local shove = 0
		if kick and kick.side == side then
			shove = math.sin(math.Clamp((now - kick.at) / math.max(kick.endAt - kick.at, 0.01), 0, 1) * math.pi)
		end

		-- Tucked thigh: knees point up and forward. The sine/cosine pair makes
		-- the hip trace a pedal circle instead of pumping straight up and down.
		-- Heat widens the circle, so mashing E turns a tired tread into a
		-- panicked, full-range bicycle kick.
		local thighLift = 0.72 + (0.20 + 0.34 * heat) * s + 0.10 * heat + 0.25 * shove
		local thighFwd = 0.78 + (0.18 + 0.30 * heat) * c + 0.12 * heat + 0.35 * shove
		local kneeDir = (bodyForward * thighFwd + vector_up * thighLift + bodyRight * (side * (0.10 + 0.05 * heat))):GetNormalized()
		if shove > 0 then
			local kickDir = (toStrangler * 1.1 + vector_up * 0.20):GetNormalized()
			local blend = shove * (0.55 + 0.15 * heat)
			kneeDir = (kneeDir * (1 - blend) + kickDir * blend):GetNormalized()
		end

		-- Shin bend is the other half of the bicycle stroke: it straightens out
		-- as the thigh comes forward, then folds back under the body. Heat
		-- increases the range of that bend; a kick nearly straightens the leg.
		local bend = math.rad(45 + (75 + 30 * heat) * (0.5 - 0.5 * c))
		bend = bend * (1 - 0.80 * shove)
		local bendPerp = (-bodyForward * 0.58 - vector_up * 0.81):GetNormalized()
		local calfDir = (kneeDir * math.cos(bend) + bendPerp * math.sin(bend)):GetNormalized()
		if shove > 0 then
			local kickDir = (toStrangler + vector_up * 0.10):GetNormalized()
			local blend = shove * (0.70 + 0.15 * heat)
			calfDir = (calfDir * (1 - blend) + kickDir * blend):GetNormalized()
		end

		local kneeTarget = hipPos + kneeDir * thighLen
		local footTarget = kneeTarget + calfDir * calfLen

		-- Position-only hold clears the fake control's hip angle lock.
		if ChokeBoneOK(rag, thighLogical, thighName) then
			hg.ShadowControl(rag, thighLogical, 0.075, nil, nil, nil, hipPos, 260 + 120 * heat + 100 * shove, 160)
		end
		if ChokeBoneOK(rag, calfLogical, calfName) then
			hg.ShadowControl(rag, calfLogical, 0.105, nil, nil, nil, kneeTarget, 420 + 240 * heat + 260 * shove, 250 + 80 * heat)
		end
		if ChokeBoneOK(rag, footLogical, footName) then
			hg.ShadowControl(rag, footLogical, 0.095, nil, nil, nil, footTarget, 520 + 320 * heat + 300 * shove, 300 + 100 * heat)
		end
	end

	DriveLeg(8, CHOKE_BONE.rThigh, 9, CHOKE_BONE.rCalf, 14, CHOKE_BONE.rFoot, phase, 1)
	DriveLeg(11, CHOKE_BONE.lThigh, 12, CHOKE_BONE.lCalf, 13, CHOKE_BONE.lFoot, phase + math.pi, -1)

	-- Arms: both hands claw at the grip on the throat. They alternate pulling
	-- outward as if trying to peel the strangler's fingers open, and the motion
	-- gets faster and wider as the heat rises.
	local lArmOK = not (org and (org.larmamputated or (org.larm or 0) >= 1))
	local rArmOK = not (org and (org.rarmamputated or (org.rarm or 0) >= 1))
	if not lArmOK and not rArmOK then return end

	local neckPos = headPos - vector_up * 7

	-- Pry/wobble phases are accumulated too, for the same reason as the legs:
	-- the heat changes their frequency, and a live `now * rate` would make the
	-- hands teleport every time E is pressed.
	local pryRate = 3.4 + 9.1 * heat
	local pryPhase = rag.chokeStrugglePryPhase
	if pryPhase == nil then pryPhase = math.Rand(0, math.pi * 2) end
	pryPhase = pryPhase + dt * pryRate
	rag.chokeStrugglePryPhase = pryPhase
	local pry = math.sin(pryPhase)

	local wobblePhase = rag.chokeStruggleWobblePhase
	if wobblePhase == nil then wobblePhase = math.Rand(0, math.pi * 2) end
	wobblePhase = wobblePhase + dt * (9 + 15 * heat)
	rag.chokeStruggleWobblePhase = wobblePhase

	local pryAmp = 2.0 + 7.6 * heat
	local reach = 1.2 + 3.5 * heat
	local spread = 2.8 + 2.4 * heat
	local wobble = math.sin(wobblePhase) * (1.0 + 2.4 * heat)
	local jitter = 0.8 + 1.4 * heat
	local jitterVec = Vector(math.sin(now * 17.3), math.sin(now * 15.7), math.sin(now * 19.1)) * jitter

	local lOut = math.max(0, pry) * pryAmp
	local rOut = math.max(0, -pry) * pryAmp
	local lHandTarget = neckPos - bodyRight * (spread + lOut) + toStrangler * (reach + 0.4 * math.max(0, -pry)) + vector_up * wobble + jitterVec
	local rHandTarget = neckPos + bodyRight * (spread + rOut) + toStrangler * (reach + 0.4 * math.max(0, pry)) - vector_up * wobble + jitterVec

	local function DriveArm(upperLogical, upperName, foreLogical, foreName, handLogical, handName, handTarget, side)
		local upper = ChokeBonePhys(rag, upperName)
		local fore = ChokeBonePhys(rag, foreName)
		local hand = ChokeBonePhys(rag, handName)
		if not upper or not fore or not hand then return end

		local shoulderPos = upper:GetPos()
		local elbowPos = fore:GetPos()
		local upperLen = shoulderPos:Distance(elbowPos)
		local foreLen = elbowPos:Distance(hand:GetPos())
		local total = upperLen + foreLen
		if total < 2 then return end

		handTarget = ChokeClampReach(shoulderPos, handTarget, math.abs(upperLen - foreLen) + 0.5, total - 0.5)

		-- Shoulder: position-only hold clears the angle lock, the chain below
		-- is then free to swing the arm up to the neck.
		if ChokeBoneOK(rag, upperLogical, upperName) then
			hg.ShadowControl(rag, upperLogical, 0.095, nil, nil, nil, shoulderPos, 220 + 160 * heat, 140)
		end
		-- Elbow gets a soft outward bias only, so it does not fold flat across
		-- the chest while the hand target pulls the forearm up. The bias grows
		-- with the panic, opening the elbows to make room for the prying.
		if ChokeBoneOK(rag, foreLogical, foreName) then
			local elbowTarget = elbowPos + bodyRight * (side * (2.0 + 1.5 * heat)) - vector_up * (1.5 + 1.0 * math.abs(pry))
			hg.ShadowControl(rag, foreLogical, 0.145, nil, nil, nil, elbowTarget, 180 + 160 * heat, 110)
		end
		if ChokeBoneOK(rag, handLogical, handName) then
			hg.ShadowControl(rag, handLogical, 0.105, nil, nil, nil, handTarget, 620 + 480 * heat, 340 + 180 * heat)
		end
	end

	if lArmOK then
		DriveArm(3, CHOKE_BONE.lUpperArm, 4, CHOKE_BONE.lForearm, 5, CHOKE_BONE.lHand, lHandTarget, -1)
	end
	if rArmOK then
		DriveArm(2, CHOKE_BONE.rUpperArm, 6, CHOKE_BONE.rForearm, 7, CHOKE_BONE.rHand, rHandTarget, 1)
	end
end

-- Silenced while choked ---------------------------------------------------------
-- A strangled victim has no air left to speak with: their mic is muted for
-- everyone no matter how voice got opened, and the phrase / voice-line system
-- is rejected too. Every attempt to speak only gives the victim a thought
-- about being unable to make a sound. The client swallows the voice bind
-- itself; this is the server-side guarantee on top of that.

local chokeNoVoiceThoughts = {
	"I can't breathe... I can't speak...",
	"No sound comes out. My throat is sealed shut.",
	"Can't... make... a sound...",
	"Nothing but a thin wheeze. No words.",
	"I try to call for help. Only a choke comes out.",
	"Air— I need air— I can't even scream—",
	"My voice is gone. Just a strangled rasp.",
}

local chokeNoVoiceColor = Color(255, 90, 90)
local nextNoVoiceThink = {}

local function ChokeVoiceDenied(ply)
	if not IsValid(ply) then return end

	local idx = ply:EntIndex()
	if (nextNoVoiceThink[idx] or 0) > CurTime() then return end
	nextNoVoiceThink[idx] = CurTime() + 2

	-- (msg, delay, msgKey, showTime, func, clr) - the key debounces repeat spam
	ply:Notify(table.Random(chokeNoVoiceThoughts), 2, "choke_no_voice", 0, nil, chokeNoVoiceColor)
end

-- nobody hears a strangled player, whatever opened their mic
hook.Add("HG_PlayerCanHearPlayersVoice", "ChokeSilenced", function(listener, speaker)
	if IsValid(speaker) and speaker:GetNWBool("BeingChoked", false) then
		return false
	end
end)

-- fallback for voice that starts without the bind (console command, other addons)
hook.Add("PlayerStartVoice", "ChokeVoiceAttempt", function(ply)
	if IsValid(ply) and ply:GetNWBool("BeingChoked", false) then
		ChokeVoiceDenied(ply)
	end
end)

-- the radial "say something" voice lines are speech too: no air for those either
hook.Add("HG_CanDoPhrase", "ChokeNoPhrases", function(ply)
	if IsValid(ply) and ply:GetNWBool("BeingChoked", false) then
		ChokeVoiceDenied(ply)
		return true
	end
end)

-- While a choke is active, the victim's normal fake control must not drive
-- the body: it spins the ragdoll toward the victim's view. The choke overlay
-- below still drives the kicking limbs.
hook.Add("CanControlFake", "ChokeStruggleControlLock", function(ply, rag)
	if IsValid(rag) and rag.StrangleLocked == true then
		return false
	end
end)

-- Drive the struggle overlay and oxygen loss every tick. Before this hook
-- existed the overlay was defined but never called, so choked players only
-- went limp: no neck grab, no pedalling, and no oxygen drain from hands.
hook.Add("Think", "ChokeStruggleDrive", function()
	local dt = math.min(FrameTime(), 0.1)
	for _, ply in ipairs(player.GetAll()) do
		local rag = ply.FakeRagdoll
		local org = ply.organism
		local locked = IsValid(rag) and rag.StrangleLocked == true
		if org then
			org.hgChoked = (locked and IsValid(rag.Strangler)) or nil
		end
		if not locked then continue end
		if not IsValid(rag.Strangler) then
			hg.BreakChoke(rag)
			if org then org.hgChoked = nil end
			continue
		end
		if org then
			-- Central choke drain: hands and fiberwire no longer drain on their
			-- own, so the victim cannot lose oxygen at double speed when both
			-- systems are active. Much slower than the old 10/s total.
			if org.o2 and org.o2[1] then
				org.o2[1] = math.max(org.o2[1] - 1.0 * dt, 0)
			end
		end
		if hg.ChokeStruggle then hg.ChokeStruggle(rag, ply) end
		hg.ChokeAntiSpin(rag, dt)
	end
end)

-- The strangler holds the head; nothing held the body's rotation, so any
-- leftover torque (a kick, the struggle, the grip pulling) span the victim
-- around the held head. Bleed off the torso's spin and its drift away from
-- the strangler every frame while the choke lasts. The limbs keep moving.
local ANTISPIN_BONES = {
	"ValveBiped.Bip01_Pelvis", "ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine1",
	"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Neck1", "ValveBiped.Bip01_Head1",
}
function hg.ChokeAntiSpin(rag, dt)
	if not IsValid(rag) then return end
	local k = 1 - math.exp(-math.max(dt, 0) * 14)
	if k <= 0 then return end
	local strangler = rag.Strangler
	local base = IsValid(strangler) and strangler:GetVelocity() or vector_origin
	for _, name in ipairs(ANTISPIN_BONES) do
		local phys = ChokeBonePhys(rag, name)
		if IsValid(phys) then
			phys:AddAngleVelocity(-phys:GetAngleVelocity() * k)
			local v = phys:GetVelocity()
			local rel = Vector(v.x - base.x, v.y - base.y, 0)
			phys:AddVelocity(-rel * k * 0.6)
		end
	end
end

print("[choke] standing lock, slow oxygen, no-spin controls v2 loaded")
