-- Choke escape system (server)
-- Lets the player being choked struggle with E: every press performs a
-- physical kick toward the strangler, shakes the victim's HUD, and rolls a
-- small chance to break the choke and knock the strangler down.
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
	rag.chokeKick = nil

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

		strangler:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 70, math.random(90, 105))
		strangler:ViewPunch(Angle(-6, math.Rand(-4, 4), math.Rand(-6, 6)))
	end

	rag:EmitSound("player/shove_0" .. math.random(1, 5) .. ".wav", 70, math.random(95, 110))
end

-- One struggle kick: alternate legs, snap toward the strangler, then let the
-- steering hook carry the kick through its extend/retract phases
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
	local thigh, calf, foot
	if ply.chokeKickSide then
		thigh, calf, foot = 8, 9, 14  -- right leg
	else
		thigh, calf, foot = 11, 12, 13 -- left leg
	end

	local footPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, foot))
	if IsValid(footPhys) then
		footPhys:ApplyForceCenter((dir + vector_up * 0.35):GetNormalized() * 1400)
	end
	local calfPhys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, calf))
	if IsValid(calfPhys) then
		calfPhys:ApplyForceCenter((dir + vector_up * 0.2):GetNormalized() * 900)
	end

	-- guided kick: briefly steer the kicking leg toward the strangler with
	-- jitter (looks like a panicked kick), then pull it back in
	rag.chokeKick = {
		legThigh = thigh,
		legCalf = calf,
		legFoot = foot,
		startTime = CurTime(),
		endTime = CurTime() + 0.3,
		phase = 1,
	}

	rag:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 62, math.random(90, 110))
	rag:EmitSound("player/clothes_generic_foley_0" .. math.random(1, 5) .. ".wav", 60, math.random(95, 115))

	-- tell the victim's client to shake the prompt
	ply:SetNWFloat("ChokeKickAt", CurTime())

	if math.random() < cvarChance:GetFloat() then
		EscapeChoke(ply, rag, strangler)
	end
end

-- E press detection for the strangled player (one kick per fresh press)
hook.Add("StartCommand", "ChokeEscapeInput", function(ply, cmd)
	if not ply:Alive() or not ply:GetNWBool("BeingChoked") then
		ply.chokeUseHeld = nil
		return
	end

	if not cmd:KeyDown(IN_USE) then
		ply.chokeUseHeld = nil
		return
	end

	if ply.chokeUseHeld then return end -- must release and press again
	ply.chokeUseHeld = true

	if (ply.nextChokeKick or 0) > CurTime() then return end
	ply.nextChokeKick = CurTime() + cvarDebounce:GetFloat()

	local rag = ply.FakeRagdoll
	if not IsValid(rag) or rag.StrangleLocked ~= true then return end

	DoChokeKick(ply, rag)
end)

-- carry active kicks through their extend/retract phases each tick
hook.Add("Think", "ChokeEscapeSteerKicks", function()
	local now = CurTime()

	for _, ply in ipairs(player.GetAll()) do
		local rag = ply.FakeRagdoll
		if not IsValid(rag) then continue end

		local kick = rag.chokeKick
		if not kick then continue end

		if now >= kick.endTime or not IsValid(rag.Strangler) then
			rag.chokeKick = nil
			continue
		end

		local strangler = rag.Strangler
		local chestPos = strangler:GetPos() + strangler:OBBCenter()

		if kick.phase == 1 then
			if now >= kick.startTime + 0.18 then
				kick.phase = 2
			end

			-- extend toward the strangler, jittering like a real struggle
			local jitter = Vector(math.Rand(-7, 7), math.Rand(-7, 7), math.Rand(-7, 7))
			hg.ShadowControl(rag, kick.legFoot, 0.12, nil, nil, nil, chestPos + jitter, 900, 420)

			local mid = (chestPos + rag:GetPos()) * 0.5
			hg.ShadowControl(rag, kick.legCalf, 0.12, nil, nil, nil, mid, 500, 260)
		else
			-- retract: fold the leg back toward the body
			local hipPos = rag:GetPos() + vector_up * 10
			hg.ShadowControl(rag, kick.legFoot, 0.15, nil, nil, nil, hipPos, 420, 260)
		end
	end
end)

-- keep the networked "being choked" flag in sync with either choke weapon
hook.Add("Think", "ChokeEscapeState", function()
	for _, ply in ipairs(player.GetAll()) do
		local rag = ply.FakeRagdoll
		local choked = IsValid(rag) and rag.StrangleLocked == true and IsValid(rag.Strangler)

		if choked ~= ply:GetNWBool("BeingChoked") then
			ply:SetNWBool("BeingChoked", choked)
		end
	end
end)

-- Passive struggle while choked -------------------------------------------------
-- Being strangled keeps the victim fighting even with no input: the legs pedal
-- in the air and the hands paw at the grip on the neck. The normal fake control
-- still drives the torso (so the body stays upright) and this runs right after
-- it, overriding the limbs only. Proximal bones get a position-only hold, which
-- clears the standing-pose angle lock and lets the joint rotate freely; distal
-- targets are placed one bone length away so nothing fights the joints.
local cvarStruggle = CreateConVar("hg_chokestruggle_enabled", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Automatic pedalling / neck-prying struggle while choked", 0, 1)

local STRUGGLE_RATE = 1.25 -- leg cycles per second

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

local function ChokeClampReach(fromPos, toPos, minLen, maxLen)
	local diff = toPos - fromPos
	local len = diff:Length()
	if len < 0.001 then return fromPos + vector_up * minLen end
	if len > maxLen then return fromPos + diff * (maxLen / len) end
	if len < minLen then return fromPos + diff * (minLen / len) end
	return toPos
end

function hg.ChokeStruggle(rag, ply)
	if not cvarStruggle:GetBool() then return end
	if not IsValid(rag) or not IsValid(ply) then return end
	if rag.StrangleLocked ~= true then return end

	local strangler = rag.Strangler
	if not IsValid(strangler) then
		hg.BreakChoke(rag) -- orphaned lock: never leave the victim frozen
		return
	end
	if not ply:Alive() then return end

	local org = ply.organism
	if org and org.otrub then return end -- unconscious bodies go limp

	local pelvis = ChokeBonePhys(rag, CHOKE_BONE.pelvis)
	if not pelvis then return end

	local pelvisPos = pelvis:GetPos()
	local head = ChokeBonePhys(rag, CHOKE_BONE.head)
	local headPos = head and head:GetPos()
	if not headPos then
		local headBone = ply:LookupBone(CHOKE_BONE.head)
		headPos = headBone and ply:GetBonePosition(headBone) or (pelvisPos + vector_up * 50)
	end

	local now = CurTime()
	local phase = now * STRUGGLE_RATE * math.pi * 2

	-- Body facing comes from the hidden player's yaw so the knees keep bending
	-- forward; the hands pry toward the strangler.
	local bodyForward = Angle(0, ply:EyeAngles().y, 0):Forward()
	local bodyRight = bodyForward:Cross(vector_up)

	local toStrangler = strangler:GetPos() + strangler:OBBCenter() - pelvisPos
	toStrangler.z = 0
	if toStrangler:LengthSqr() < 1 then
		toStrangler = bodyForward
	else
		toStrangler:Normalize()
	end

	-- Legs: hips rotate freely while knees and feet trace a pedalling circle. --
	local function DriveLeg(thighLogical, thighName, calfLogical, calfName, footLogical, footName, legPhase, side)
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
		local thighAng = math.rad(16 + 34 * s)
		local calfAng = math.rad(16 + 42 * c)

		-- Position-only hold clears the fake control's hip angle lock.
		if ChokeBoneOK(rag, thighLogical, thighName) then
			hg.ShadowControl(rag, thighLogical, 0.08, nil, nil, nil, hipPos, 220, 140)
		end

		local kneeDir = (bodyForward * math.sin(thighAng) - vector_up * math.cos(thighAng) + bodyRight * (side * 0.12)):GetNormalized()
		if ChokeBoneOK(rag, calfLogical, calfName) then
			hg.ShadowControl(rag, calfLogical, 0.13, nil, nil, nil, hipPos + kneeDir * thighLen, 380, 230)
		end

		local calfDir = (bodyForward * math.sin(calfAng) - vector_up * math.cos(calfAng) + bodyRight * (side * 0.08)):GetNormalized()
		if ChokeBoneOK(rag, footLogical, footName) then
			hg.ShadowControl(rag, footLogical, 0.11, nil, nil, nil, kneePos + calfDir * calfLen, 480, 280)
		end
	end

	DriveLeg(8, CHOKE_BONE.rThigh, 9, CHOKE_BONE.rCalf, 14, CHOKE_BONE.rFoot, phase, 1)
	DriveLeg(11, CHOKE_BONE.lThigh, 12, CHOKE_BONE.lCalf, 13, CHOKE_BONE.lFoot, phase + math.pi, -1)

	-- Arms: reach up and pry at the hands clamped on the neck. ---------------
	local lArmOK = not (org and (org.larmamputated or (org.larm or 0) >= 1))
	local rArmOK = not (org and (org.rarmamputated or (org.rarm or 0) >= 1))
	if not lArmOK and not rArmOK then return end

	local neckPos = headPos - vector_up * 5
	local tug = 0.5 + 0.5 * math.sin(now * 4.7) -- slow pry in / out
	local reach = 2 + 2.5 * tug
	local spread = 4 + 2 * tug
	local wobble = math.sin(now * 9.1) * 1.6

	local lHandTarget = neckPos - bodyRight * spread + toStrangler * reach + vector_up * wobble
	local rHandTarget = neckPos + bodyRight * spread + toStrangler * reach - vector_up * wobble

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
			hg.ShadowControl(rag, upperLogical, 0.10, nil, nil, nil, shoulderPos, 180, 120)
		end
		-- Elbow gets a soft outward bias only, so it does not fold flat across
		-- the chest while the hand target pulls the forearm up.
		if ChokeBoneOK(rag, foreLogical, foreName) then
			hg.ShadowControl(rag, foreLogical, 0.16, nil, nil, nil, elbowPos + bodyRight * (side * 2) - vector_up * 1.5, 120, 90)
		end
		if ChokeBoneOK(rag, handLogical, handName) then
			hg.ShadowControl(rag, handLogical, 0.12, nil, nil, nil, handTarget, 450, 260)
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
