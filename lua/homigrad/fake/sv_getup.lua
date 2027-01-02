local PELVIS_BONE = "ValveBiped.Bip01_Pelvis"
local HEAD_BONE = "ValveBiped.Bip01_Head1"
local ANIM_MODEL = "models/mixamomovementanims.mdl"

if SERVER and resource and resource.AddFile then
	resource.AddFile(ANIM_MODEL)
end
local SEQ_FRONT = "wos_mma_standup_front01"
local SEQ_BACK = "wos_mma_standup_back01"
local SEQ_KIPUP = "wos_mma_kipup"
local KIPUP_CHANCE = 0.07
local FRONT_GETUP_RATE = 1.25
local LYING_DOT = 0.35
local LYING_BONE_DOT = 0.3
local LYING_GROUND_DIST = 40
local MIN_BODY_AXIS = 16
local MIN_SHOULDER_AXIS = 1
local DISORIENT_MIN = 2
local DISORIENT_MAX = 6
local FAIL_PROGRESS_MIN = 0.5
local FAIL_PROGRESS_RANGE = 0.3
local IMMOB_MIN = 10
local IMMOB_MAX = 30
local MAX_SLOWDOWN = 0.45
local RAISE_TIME = 0.5
local ARM_SLOWDOWN = 0.55
local BRAIN_DAMAGE_DIS = 0.05
local DISRUPT_MAX = 25
local BLUNT_MUL = 1.5
local BLAST_INSTANT = 30
local IMPACT_MIN = 400
local IMPACT_MUL = 1 / 15
local PAIN_CUR_WEIGHT = 0.6
local PAIN_AVG_WEIGHT = 0.4
-- pain, 0-100: how it slows you down, shakes you and makes you slip
local PAIN_SLOW_FROM, PAIN_SLOW_MAX = 8, 0.55
local PAIN_SLIP_FROM, PAIN_SLIP_MAX = 25, 0.7
local PAIN_WOBBLE_FROM, PAIN_WOBBLE = 30, 0.6
local LEG_SLIP = 0.2 -- each broken / dislocated leg

local function EffPain(org)
	if not org then return 0 end
	return (org.pain or 0) * PAIN_CUR_WEIGHT + (org.avgpain or 0) * PAIN_AVG_WEIGHT
end

local function Frac(v, from, to)
	return math.Clamp((v - from) / (to - from), 0, 1)
end

local function BadLegs(org)
	if not org then return 0 end
	return (((org.lleg or 0) >= 1 or org.llegdislocation) and 1 or 0)
		+ (((org.rleg or 0) >= 1 or org.rlegdislocation) and 1 or 0)
end

-- 0 for anybody unharmed. Dizziness alone only matters when it is severe.
local function SlipChance(org)
	if not org then return 0 end
	local chance = Frac(EffPain(org), PAIN_SLIP_FROM, 100) * PAIN_SLIP_MAX
	chance = chance + BadLegs(org) * LEG_SLIP
	chance = chance + Frac(org.disorientation or 0, 4, 8) * 0.25
	if (org.brain or 0) > BRAIN_DAMAGE_DIS then chance = chance + 0.2 end
	return math.Clamp(chance, 0, 0.85)
end
local developer = GetConVar("developer")
local function DebugPrint(...)
	if developer:GetInt() >= 2 then
		print("[GetupAnim]", ...)
	end
end

local SEQ_BY_NAME = { front = SEQ_FRONT, back = SEQ_BACK, kipup = SEQ_KIPUP }

local function ClearGetup(ply)
	ply.InGetup = nil
	ply.GetupAnim = nil
	ply.GetupRaising = nil
	ply.Disrupt = nil
	ply:SetNWFloat("InGetup", 0)
	ply:SetNWEntity("GetupAnim", NULL)
	ply:SetNWBool("GetupAim", false)
end

-- push: velocity the body gets from whatever stopped it (optional)
function hg.CancelGetup(ply, push)
	timer.Remove("GetupRaise" .. ply:EntIndex())
	ply.GetupRaising = nil
	local anm = ply.GetupAnim
	if IsValid(anm) then
		if isvector(push) then anm.CancelPush = push end
		anm:End(true)
		return
	end
	ClearGetup(ply)
end

function hg.InGetup(ply)
	return IsValid(ply) and (IsValid(ply.GetupAnim) or ply.GetupRaising == true)
end
local function GetupTarget(ply)
	if IsValid(ply.GetupAnim) then return ply.GetupAnim end
	if ply.GetupRaising then return ply end
end

local function IsLeg(rag, num)
	local bone = num and rag:TranslatePhysBoneToBone(num)
	local name = bone and bone >= 0 and rag:GetBoneName(bone) or ""
	return name:find("Thigh", 1, true) ~= nil or name:find("Calf", 1, true) ~= nil
		or name:find("Foot", 1, true) ~= nil or name:find("Toe", 1, true) ~= nil
end

local CONS = { "ConsLH", "ConsRH" }
local CARRY_HANDS = { "weapon_hands_sh", "weapon_hg_coolhands" }

-- Every hand on this body: calls fn(who, physbone, where they want that part to
-- be, where they hold it). fn returning true stops.
local function EachHold(rag, own, fn)
	for _, p in player.Iterator() do
		if p == own then continue end
		if p:GetNetVar("carryent") == rag then
			for _, class in ipairs(CARRY_HANDS) do
				local hands = p:GetWeapon(class)
				if IsValid(hands) and hands.CarryEnt == rag then
					local num = hands.CarryBone or 0
					local phys = rag:GetPhysicsObjectNum(num)
					if IsValid(phys) then
						local at = hands.CarryPos and phys:LocalToWorld(hands.CarryPos) or phys:GetPos()
						if fn(p, num, p:EyePos() + p:GetAimVector() * (hands.CarryDist or 50), at) then return true end
					end
				end
			end
		end
		local held = heldents and heldents[rag:EntIndex()]
		if held and held[1] == rag and held[2] == p then
			local phys = rag:GetPhysicsObjectNum(held[5] or 0)
			if IsValid(phys) then
				local want = LocalToWorld(held[4], angle_zero, p:EyePos(), p:EyeAngles())
				if fn(p, held[5] or 0, want, held[6] and phys:LocalToWorld(held[6]) or phys:GetPos()) then return true end
			end
		end
		-- another faked player hanging on to it: they want it where they are
		local body = p.FakeRagdoll
		if IsValid(body) and body ~= rag then
			for _, k in ipairs(CONS) do
				local c = body[k]
				if IsValid(c) and (c.Ent1 == rag or c.Ent2 == rag) then
					local num = (c.Ent1 == rag and c.Bone1 or c.Bone2) or 0
					local phys, own2 = rag:GetPhysicsObjectNum(num), body:GetPhysicsObjectNum(0)
					if IsValid(phys) and IsValid(own2) then
						local to = own2:GetPos() - phys:GetPos()
						local len = math.max(to:Length(), 1)
						if fn(p, num, phys:GetPos() + to / len * math.max(len - 30, 0), phys:GetPos()) then return true end
					end
				end
			end
		end
	end
end
hg.EachHold = EachHold
hg.IsLegPhys = IsLeg

-- something keeps this body down: a physgun, or hands round its legs. Hands
-- anywhere else have to pull it over (hg_ragdoll_anim). Returns "physgun" /
-- "hands", and who.
local function HeldBy(rag, own)
	if IsValid(rag.hgPhysgunBy) then return "physgun" end
	local who
	EachHold(rag, own, function(p, num)
		if IsLeg(rag, num) then who = p return true end
	end)
	if who then return "hands", who end
end

local function LetGo(p, rag)
	if p:GetNetVar("carryent2") == rag and hg.SetCarryEnt2 then
		hg.SetCarryEnt2(p)
		if heldents then heldents[rag:EntIndex()] = nil end
	end
	for _, class in ipairs({ "weapon_hands_sh", "weapon_hg_coolhands" }) do
		local hands = p:GetWeapon(class)
		if IsValid(hands) and hands.CarryEnt == rag and hands.SetCarrying then hands:SetCarrying() end
	end
	local body = p.FakeRagdoll
	if IsValid(body) then
		for _, k in ipairs({ "ConsLH", "ConsRH" }) do
			if IsValid(body[k]) and (body[k].Ent1 == rag or body[k].Ent2 == rag) then
				body[k]:Remove()
				body[k] = nil
				body[k == "ConsLH" and "cooldownLH" or "cooldownRH"] = CurTime() + 1
			end
		end
	end
end

-- true: nothing holds you (any more). A hand can be shaken off with a few
-- tries, harder when you hurt; a physgun can't.
local function FreeOfHands(ply, rag)
	local how, who = HeldBy(rag, ply)
	if not how then return true end
	if how == "hands" and (ply.hgShakeOff or 0) < CurTime() then
		ply.hgShakeOff = CurTime() + 0.6
		if math.random() < 0.4 * (1 - 0.7 * Frac(EffPain(ply.organism), 10, 90)) then
			LetGo(who, rag)
			return true
		end
	end
	if ply.Notify then ply:Notify("Something has got my legs!", 5, "getup_held", 0) end
	return false
end

-- physbone: the part that was grabbed. Legs go out from under you at once;
-- anything else has to be pulled (hg_ragdoll_anim watches that). nil: the lot.
local function StopGrabbed(ent, physbone, by)
	if not IsValid(ent) then return end
	local own = ent:IsPlayer() and ent or ent:IsRagdoll() and hg.RagdollOwner(ent)
	if not IsValid(own) or not hg.InGetup(own) then return end
	local rag = ent:IsRagdoll() and ent or own.FakeRagdoll
	if physbone and IsValid(rag) and not IsLeg(rag, physbone) then return end
	local push
	if IsValid(by) then
		-- the legs go towards whoever took them, the rest the other way
		push = own:EyeAngles():Forward()
		if IsValid(rag) then push = rag:GetPos() - by:GetPos() end
		push.z = 0
		push = push:GetNormalized() * 90
	end
	hg.CancelGetup(own, push)
end
hg.StopGetupOnGrab = StopGrabbed

hook.Add("OnPhysgunPickup", "HG-GetupAnim", function(ply, ent)
	if not IsValid(ent) or not ent:IsRagdoll() then return end
	ent.hgPhysgunBy = ply
	StopGrabbed(ent)
end)
hook.Add("PhysgunDrop", "HG-GetupAnim", function(_, ent)
	if IsValid(ent) then ent.hgPhysgunBy = nil end
end)

local function IsKick(attacker)
	if not IsValid(attacker) or not attacker:IsPlayer() then return false end
	return (attacker:GetNWFloat("InDropkick", 0)) > CurTime() or (attacker:GetNWFloat("InLegKick", 0)) > CurTime()
end

local RARM_BONE = "ValveBiped.Bip01_R_UpperArm"
local LARM_BONE = "ValveBiped.Bip01_L_UpperArm"
local SPINE_BONE = "ValveBiped.Bip01_Spine2"
local WALL_LEAN_DIST = 16
local WALL_NORMAL_DOT = 0.5

local function GetLyingSeqBones(rag)
	local rArm = rag:LookupBone(RARM_BONE)
	local lArm = rag:LookupBone(LARM_BONE)
	local pelvis = rag:LookupBone(PELVIS_BONE)
	local head = rag:LookupBone(HEAD_BONE)
	if not (rArm and lArm and pelvis and head) then return end

	local rpos = rag:GetBonePosition(rArm)
	local lpos = rag:GetBonePosition(lArm)
	local ppos = rag:GetBonePosition(pelvis)
	local hpos = rag:GetBonePosition(head)
	if not (rpos and lpos and ppos and hpos) then return end

	local bodyAxis = hpos - ppos
	if bodyAxis:LengthSqr() < MIN_BODY_AXIS then return end
	bodyAxis:Normalize()

	local sideAxis = rpos - lpos
	if sideAxis:LengthSqr() < MIN_SHOULDER_AXIS then return end
	sideAxis:Normalize()

	local frontAxis = bodyAxis:Cross(sideAxis)

	local seq
	if frontAxis.z > LYING_BONE_DOT then
		seq = SEQ_BACK
	elseif frontAxis.z < -LYING_BONE_DOT then
		seq = SEQ_FRONT
	end
	if not seq then return end

	local spine = rag:LookupBone(SPINE_BONE)
	local spos = spine and rag:GetBonePosition(spine)
	if spos then
		local tr = util.TraceLine({
			start = spos,
			endpos = spos - frontAxis * WALL_LEAN_DIST,
			filter = {rag},
			mask = MASK_SOLID,
		})
		if tr.Hit and math.abs(tr.HitNormal.z) < WALL_NORMAL_DOT then
			DebugPrint("leaning against wall")
			return
		end
	end

	return seq
end

-- Which way up the chest is decides it. The face used to: somebody on their belly
-- with the head turned to the side got the clip for lying on the back, and was
-- turned over inside out on the way into it.
local function GetLyingSeq(rag)
	local BD = hg.BodyDrive
	local body = BD and BD.Build(rag)
	if body then
		local _, chest = BD.SpineFrame(body)
		local _, hips = BD.PelvisFrame(body)
		local up = chest.z * 0.65 + hips.z * 0.35
		if up > 0.12 then return SEQ_BACK end
		if up < -0.12 then return SEQ_FRONT end
		-- on the side: the way the hips already lean
		return hips.z > 0 and SEQ_BACK or SEQ_FRONT
	end

	local att = rag:GetAttachment(rag:LookupAttachment("eyes"))
	local fwd = att and att.Ang:Forward()
	if fwd then
		if fwd.z > LYING_DOT then return SEQ_BACK end
		if fwd.z < -LYING_DOT then return SEQ_FRONT end
	end
	return GetLyingSeqBones(rag)
end

---------------------------------------------------------------------------
-- which way up: the moves of sv_getup_moves.lua and the old clips, by how they lie and how they are
---------------------------------------------------------------------------
-- how somebody lies: "back" / "belly" / "side", and which of their sides is up (> 0: the left one)
local function Lying(rag)
	local BD = hg.BodyDrive
	local body = BD and BD.Build(rag)
	if not body then return end
	local _, chest, cl = BD.SpineFrame(body)
	local _, hips, hl = BD.PelvisFrame(body)
	local up, left = chest.z * 0.6 + hips.z * 0.4, cl.z * 0.6 + hl.z * 0.4
	if math.abs(up) < 0.55 and math.abs(left) > 0.45 then return "side", left end
	return up > 0 and "back" or "belly", left
end

local function Bad(org, limb)
	return (org[limb] or 0) >= 1 or org[limb .. "dislocation"] or org[limb .. "amputated"]
end

-- in a fight: hit somebody or been hit, or shooting, a moment ago
local function Fought(ply) if IsValid(ply) and ply:IsPlayer() then ply.hgFightAt = CurTime() end end
hook.Add("HomigradDamage", "HG-GetupFight", function(victim, dmginfo)
	local att = dmginfo:GetAttacker()
	if not IsValid(att) or not IsValid(victim) or not (att:IsPlayer() or att:IsNPC() or att:IsNextBot()) then return end
	local ply = victim:IsPlayer() and victim or hg.RagdollOwner(victim)
	if ply == att then return end
	Fought(ply)
	Fought(att)
end)
hook.Add("EntityFireBullets", "HG-GetupFight", function(ent) if ent:IsPlayer() then ent.hgFightAt = CurTime() end end)

function hg.GetupState(ply)
	local org = ply.organism or {}
	local adr = math.Clamp((org.adrenaline or 0) / 1.5, 0, 1)
	local fear = math.Clamp(org.fear or 0, 0, 1)
	local fight = 1 - Frac(CurTime() - (ply.hgFightAt or -100), 6, 14)
	local stamina = org.stamina and org.stamina[1] and math.Clamp(org.stamina[1] / math.max(org.stamina.max or 180, 1), 0, 1) or 1
	local s = {
		hurt = Frac(EffPain(org), 6, 70) * (1 - 0.5 * adr), fear = fear,
		dizzy = math.max(Frac(org.disorientation or 0, 0.8, 4), (org.brain or 0) > BRAIN_DAMAGE_DIS and 0.8 or 0),
		weak = math.max(1 - Frac(org.blood or 5000, 2600, 4200), 0.7 * (1 - Frac(stamina, 0.05, 0.4))),
		legs = (Bad(org, "lleg") and 1 or 0) + (Bad(org, "rleg") and 1 or 0),
		arms = (Bad(org, "larm") and 1 or 0) + (Bad(org, "rarm") and 1 or 0),
	}
	s.rush = math.max(adr, fear * 0.9, fight) * (1 - 0.45 * s.hurt) * (1 - 0.5 * s.dizzy)
	return s
end

-- one of them by weight. name: that one and no other. Returns the move and whether it is mirrored; nil: a clip
local function ChooseMove(ply, rag, s, name)
	local GM = hg.GetupMoves
	if not GM or not GM.List or #GM.List == 0 then return end
	local how, left = Lying(rag)
	if not how then return end
	local org = ply.organism or {}
	local badLeg = Bad(org, "lleg") and "L" or "R"
	local badArm = Bad(org, "larm") and "L" or "R"
	local list, sum = {}, 0
	local function Try(from)
		for _, def in ipairs(GM.List) do
			if def.name == name or not name and def.from == from then
				local flip
				if def.leg and s.legs == 1 then flip = badLeg ~= def.leg
				elseif def.arm and s.arms == 1 then flip = badArm ~= def.arm
				elseif math.abs(left) > 0.2 then flip = left < 0
				else flip = math.random(2) == 1 end
				local w = name and 1 or math.max(def.w(s), 0)
				-- the leg they would have to lie on for it is the other one
				if not name and from == "side" and flip ~= (left < 0) then w = 0 end
				-- not the same one over and over
				if def.name == ply.hgLastGetup then w = w * 0.3 end
				if w > 0.01 then
					list[#list + 1] = { def, flip, w }
					sum = sum + w
				end
			end
		end
	end
	if s.arms < 2 or name then Try(how) end
	if #list == 0 and how == "side" and s.legs == 1 then Try("belly") end
	if #list == 0 then return end
	-- the clips stay in the mix for somebody who is all right
	local clip = (name or how == "side" or s.legs + s.arms > 0) and 0 or 0.7 * (1 - s.rush) * (1 - s.hurt)
	local at = math.Rand(0, sum + clip)
	for _, e in ipairs(list) do
		at = at - e[3]
		if at <= 0 then return e[1], e[2] end
	end
	if name then return list[1][1], list[1][2] end
end

---------------------------------------------------------------------------
-- in a hurry: the getup key over and over while they are getting up
---------------------------------------------------------------------------
-- Every press builds it up, it is gone again soon after the last one. At the most the animation runs
-- almost twice as fast. It costs breath, a hurt body or a bad leg allows less of it, and with severe
-- pain, two bad legs or no breath left there is nothing to be had from it.
local HURRY_PRESS, HURRY_FADE, HURRY_HOLD = 0.27, 1.1, 0.22 -- a press, lost per second, after so long without one
local HURRY_GAP = 0.09 -- faster than this is a macro, not a finger
local HURRY_SPEED = 0.9 -- on top of the normal speed
local HURRY_COST = 6 -- stamina
local HURRY_PAIN_FROM, HURRY_PAIN_MAX = 12, 45
local HURRY_BREATH = 0.12 -- of all the stamina

-- how much of it this body can do, 0..1, and what stops it
local function HurryCap(ply)
	local org = ply.organism
	if not org then return 1 end
	local pain = math.max(org.pain or 0, EffPain(org))
	if pain >= HURRY_PAIN_MAX then return 0, "pain" end
	local legs = (Bad(org, "lleg") and 1 or 0) + (Bad(org, "rleg") and 1 or 0)
	if legs > 1 then return 0, "legs" end
	local breath = org.stamina and org.stamina[1]
	if breath and breath < math.max(org.stamina.max or 180, 1) * HURRY_BREATH then return 0, "breath" end
	return (1 - 0.75 * Frac(pain, HURRY_PAIN_FROM, HURRY_PAIN_MAX)) * (legs > 0 and 0.5 or 1)
		* (1 - 0.5 * Frac(org.disorientation or 0, 1, 5))
end

-- 0..1, right now
local function Hurry(ply)
	local idle = CurTime() - (ply.hgHurryAt or -100) - HURRY_HOLD
	return math.max((ply.hgHurry or 0) - math.max(idle, 0) * HURRY_FADE, 0)
end
function hg.GetupHurrySpeed(ply) return 1 + HURRY_SPEED * Hurry(ply) end

local HURRY_NO = { pain = "It hurts too much to hurry.", legs = "My legs will not do that any faster.", breath = "I have no breath left for that." }
-- the key, while they are getting up (sv_input.lua)
function hg.GetupHurry(ply)
	local now = CurTime()
	if now - (ply.hgHurryAt or -100) < HURRY_GAP then return end
	local cap, why = HurryCap(ply)
	if cap <= 0 then
		ply.hgHurry = 0
		-- (not for the one press too many that everybody makes)
		if ply.Notify and now - (ply.hgHurryNo or -100) < 0.7 then ply:Notify(HURRY_NO[why], 8, "getup_hurry", 0) end
		ply.hgHurryNo = now
		return
	end
	local had = Hurry(ply)
	ply.hgHurry, ply.hgHurryAt = math.min(had + HURRY_PRESS, cap), now
	local org = ply.organism
	if org and org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + HURRY_COST end
	local rag = ply.FakeRagdoll
	if IsValid(rag) and (ply.hgHurrySnd or 0) < now then
		ply.hgHurrySnd = now + 0.3
		rag:EmitSound("npc/footsteps/softshoe_generic6.wav", 55, math.random(105, 122), 0.7)
	end
	-- no time for lifting the chest first
	local raise = "GetupRaise" .. ply:EntIndex()
	if ply.GetupRaising and ply.hgHurry >= HURRY_PRESS * 1.5 and timer.Exists(raise) then timer.Adjust(raise, 0, 1) end
end

local function IsOnGround(rag, ply)
	local pelvis = rag:LookupBone(PELVIS_BONE)
	local pos = pelvis and rag:GetBonePosition(pelvis)
	if not pos then return false end
	local tr = util.TraceLine({
		start = pos,
		endpos = pos - Vector(0, 0, LYING_GROUND_DIST),
		filter = {rag, ply},
		mask = MASK_SOLID,
	})
	return tr.Hit
end

local function GetBonePosAng(ent, bone)
	if not IsValid(ent) or not bone or bone < 0 then return end

	local pos, ang = ent:GetBonePosition(bone)
	if not pos then return end

	local entPos = ent:GetPos()
	if entPos and pos:IsEqualTol(entPos, 0.01) and ent.GetBoneMatrix then
		local mat = ent:GetBoneMatrix(bone)
		if mat then
			pos = mat:GetTranslation()
			ang = mat:GetAngles()
		end
	end

	return pos, ang
end

local function SampleBodyAxis(ent, pelvis, head)
	local ppos = GetBonePosAng(ent, pelvis)
	local hpos = GetBonePosAng(ent, head)
	if not ppos or not hpos then return end
	local axis = Vector(hpos.x - ppos.x, hpos.y - ppos.y, 0)
	if axis:LengthSqr() < MIN_BODY_AXIS then return end
	return axis
end

local function PrepareGetup(anm, rag, seq)
	anm:SetModel(ANIM_MODEL)
	local seqId = anm:LookupSequence(seq)
	if (not seqId or seqId < 0) and string.sub(seq, 1, 1) ~= "@" then
		seqId = anm:LookupSequence("@" .. seq)
	end
	if not seqId or seqId < 0 then DebugPrint("sequence missing: " .. seq) return end
	anm:ResetSequence(seqId)
	anm:SetCycle(0)
	-- Keep the sequence clock alive. A playback rate of 0 makes FrameAdvance
	-- a no-op on a dedicated server, leaving the bone cache stuck on the
	-- first frame (the getup then looked like it never started).
	if anm.SetPlaybackRate then pcall(anm.SetPlaybackRate, anm, 1) end
	if anm.FrameAdvance then pcall(anm.FrameAdvance, anm, 0.01) end
	if anm.SetupBones then pcall(anm.SetupBones, anm) end

	local gPelvis = anm:LookupBone(PELVIS_BONE)
	local gHead = anm:LookupBone(HEAD_BONE)
	local rPelvis = rag:LookupBone(PELVIS_BONE)
	local rHead = rag:LookupBone(HEAD_BONE)
	if not (gPelvis and gHead and rPelvis and rHead) then DebugPrint("bones missing") return end

	local gAxis = SampleBodyAxis(anm, gPelvis, gHead)
	local rAxis = SampleBodyAxis(rag, rPelvis, rHead)
	if not gAxis or not rAxis then DebugPrint("degenerate body axis") return end

	local yaw = math.NormalizeAngle(rAxis:Angle().yaw - gAxis:Angle().yaw)

	local gpelvis = GetBonePosAng(anm, gPelvis)
	local rmatrix = rag:GetBoneMatrix(rPelvis)
	if not gpelvis or not rmatrix then DebugPrint("pelvis sample failed") return end

	local pelvisOffset = gpelvis - anm:GetPos()
	pelvisOffset:Rotate(Angle(0, yaw, 0))

	return yaw, rmatrix:GetTranslation() - pelvisOffset
end

local function StartGetupDebug(ply, rag, anm)
	local key = "GetupDebug" .. ply:EntIndex()
	timer.Remove(key)
	timer.Create(key, 0.5, 0, function()
		if not IsValid(ply) or not IsValid(rag) or not IsValid(anm) then timer.Remove(key) return end
		if (ply:GetNWFloat("InGetup", 0)) <= CurTime() then timer.Remove(key) return end
		local gpos = anm.PelvisBone and anm:GetBonePosition(anm.PelvisBone)
		local rphys = rag:GetPhysicsObjectNum(0)
		local rpos = IsValid(rphys) and rphys:GetPos()
		print("[GetupAnim]", "cycle", math.Round(anm:GetCycle(), 2),
			"ghost", gpos and math.Round(gpos.x) .. " " .. math.Round(gpos.y) .. " " .. math.Round(gpos.z) or "nil",
			"rag", rpos and math.Round(rpos.x) .. " " .. math.Round(rpos.y) .. " " .. math.Round(rpos.z) or "nil")
	end)
end

local function CanKipup(org)
	if not org then return false end
	if (org.disorientation or 0) > DISORIENT_MIN then return false end
	if (org.lleg or 0) >= 1 or (org.rleg or 0) >= 1 or org.llegdislocation or org.rlegdislocation then return false end
	return true
end

-- lifts the torso first (fake/sv_control.lua reads GetupRaising like a held E)
local function StartRaisePhase(ply, rag)
	DebugPrint("raising upper body for " .. RAISE_TIME .. "s")
	ply.GetupRaising = true
	ply:SetNWFloat("InGetup", CurTime() + RAISE_TIME + 1)
	timer.Create("GetupRaise" .. ply:EntIndex(), RAISE_TIME, 1, function()
		if not IsValid(ply) then return end
		ClearGetup(ply)
		if not IsValid(rag) or not ply:Alive() or ply.FakeRagdoll ~= rag then return end
		if not hg.PlayGetupAnim(ply, true) then
			hg.FakeUp(ply)
		end
	end)
	return true
end
-- noRaise: skip the short "lift torso" phase before a back stand-up.
-- forced: ignore "Should Fake Up" blockers (used by WWE.StandUp / tests).
-- seqOverride: optional sequence name (test command).
function hg.PlayGetupAnim(ply, noRaise, forced, seqOverride)
	if not IsValid(ply) or not ply:Alive() then return false end
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then DebugPrint("no ragdoll") return false end
	if (ply:GetNWFloat("InGetup", 0)) > CurTime() then DebugPrint("already playing") return true end
	if not forced and hook.Run("Should Fake Up", ply) ~= nil then DebugPrint("blocked by Should Fake Up") return false end
	if not IsOnGround(rag, ply) then DebugPrint("not on ground") return false end
	ply.Disrupt = nil

	-- no room to stand (vent, under a table): the plain exit crouches you
	local at = rag:GetPhysicsObjectNum(0)
	at = IsValid(at) and at:GetPos() or rag:GetPos()
	local floor = hg.GetupFloor and hg.GetupFloor(at, rag, ply)
	if floor then
		local roof = util.TraceLine({ start = Vector(at.x, at.y, floor + 4), endpos = Vector(at.x, at.y, floor + 68),
			mask = MASK_PLAYERSOLID_BRUSHONLY })
		-- Under something they could sit up beneath they try it, and hit their
		-- head (hg_ragdoll_anim). Having done that, or with no room at all,
		-- they crouch out from under it.
		if roof.Hit and (roof.HitPos.z - floor < 40 or (ply.hgHeadBumped or -100) > CurTime() - 12) then
			DebugPrint("no headroom")
			return false
		end
	end

	local org = ply.organism
	local seq = GetLyingSeq(rag)
	if not seq then
		-- A body can end up perfectly on its side after a violent collision.
		-- The old code returned false here and ToggleFake stood the player up
		-- instantly, so the player never saw any getup. Default to the back
		-- animation rather than skipping the animation entirely.
		seq = SEQ_BACK
		DebugPrint("no clear lying pose; defaulting to " .. seq)
	end

	-- The fake fist IK would fight the getup animation's arm chain.
	if hg.SetFakeFists then hg.SetFakeFists(ply, false) end

	local state = hg.GetupState(ply)
	state.rush = math.max(state.rush, Hurry(ply))
	local moves = hg.GetupMoves and hg.GetupMoves.List or {}
	local move, flip
	if moves[seqOverride] then move, flip = ChooseMove(ply, rag, state, seqOverride)
	elseif not seqOverride and seq and not (seq == SEQ_BACK and CanKipup(org) and math.random() < KIPUP_CHANCE * (1 + state.rush)) then
		move, flip = ChooseMove(ply, rag, state)
	elseif not seqOverride and seq == SEQ_BACK then
		seqOverride = SEQ_KIPUP
	end
	local play = move and hg.GetupMoves.New(rag, move, { mirror = flip, hurt = state.hurt })
	if play then ply.hgLastGetup = move.name else move = nil end

	if move then
		seq = move.name
	elseif seqOverride then
		seq = moves[seqOverride] and SEQ_BACK or seqOverride
	end

	if seq == SEQ_BACK and not noRaise and not ply:KeyDown(IN_USE) then
		return StartRaisePhase(ply, rag)
	end

	local dis = org and org.disorientation or 0
	if org and (org.brain or 0) > BRAIN_DAMAGE_DIS then dis = math.max(dis, DISORIENT_MAX) end
	local wobble = math.Clamp((dis - DISORIENT_MIN) / (DISORIENT_MAX - DISORIENT_MIN), 0, 1)
	local immob = org and org.immobilization or 0
	local rate = 1 - MAX_SLOWDOWN * math.Clamp((immob - IMMOB_MIN) / (IMMOB_MAX - IMMOB_MIN), 0, 1)

	local effPain = EffPain(org)
	local painWobble = Frac(effPain, PAIN_WOBBLE_FROM, 100) * PAIN_WOBBLE
	-- the more it hurts, the slower: up to about half speed again
	rate = rate * (1 - PAIN_SLOW_MAX * Frac(effPain, PAIN_SLOW_FROM, 100))
	rate = rate * (1 - 0.18 * BadLegs(org))
	if move then
		-- the slow ones are slow already: the pain picked them
		rate = (0.96 + 0.36 * state.rush) * (1 - 0.28 * Frac(effPain, 20, 100)) * (1 - 0.18 * state.weak) * math.Rand(0.94, 1.07)
			* (1 - MAX_SLOWDOWN * math.Clamp((immob - IMMOB_MIN) / (IMMOB_MAX - IMMOB_MIN), 0, 1))
		if state.legs > 1 then rate = rate * 0.8 end
	end
	local larmMissing = org and org.larmamputated
	local rarmMissing = org and org.rarmamputated

	if seq == SEQ_FRONT and larmMissing and rarmMissing then
		DebugPrint("no arms, front getup impossible")
		return false
	end

	if (larmMissing or rarmMissing) and (seq == SEQ_FRONT or (seq == SEQ_BACK and larmMissing and rarmMissing)) then
		rate = rate * (1 - ARM_SLOWDOWN)
	end
	if seq == SEQ_FRONT then
		rate = rate * FRONT_GETUP_RATE
	end

	-- unharmed on your feet again every time; pain is what makes you slip
	local failCycle
	local chance = SlipChance(org)
	if (org and org.force_fake_up) or seqOverride then chance = 0 end
	if chance > 0 and math.random() < chance then
		failCycle = FAIL_PROGRESS_MIN + math.random() * FAIL_PROGRESS_RANGE
		DebugPrint("destined to fail at cycle " .. math.Round(failCycle, 2))
	end
	local pPhys = rag:GetPhysicsObjectNum(0)
	local ragvel = IsValid(pPhys) and pPhys:GetVelocity() or rag:GetVelocity()

	local anm = ents.Create("hg_ragdoll_anim")
	if not IsValid(anm) then return false end
	anm:Spawn()
	anm:SetPos(vector_origin)
	anm:SetAngles(angle_zero)

	local yaw, origin
	if play then
		-- along the way the body lies, with the hips where they are
		local pelvis, head = rag:LookupBone(PELVIS_BONE), rag:LookupBone(HEAD_BONE)
		local axis = pelvis and head and SampleBodyAxis(rag, pelvis, head)
		local lies = axis and axis:Angle().yaw or ply:EyeAngles().y
		yaw = math.NormalizeAngle(lies - hg.GetupMoves.Axis(play))
		local hips = hg.GetupMoves.Hips(play)
		hips:Rotate(Angle(0, yaw, 0))
		origin = at - hips
	else
		yaw, origin = PrepareGetup(anm, rag, seq)
	end
	if not yaw then
		DebugPrint("prep failed for " .. seq)
		anm:Remove()
		return false
	end

	-- The clip's own ground is at its origin. Standing it on the real floor
	-- (not on wherever the pelvis happens to lie) keeps the feet out of it.
	if floor and (play or math.abs(floor - origin.z) < 24) then origin.z = floor end

	local setupOk = anm:Setup(rag, nil, seq, {
		pos = origin,
		angles = Angle(0, yaw, 0),
		velocity = ragvel,
		align = false,
		checkVoid = true,
		rate = rate,
		play = play,
		hurry = state.rush,
		wobble = (wobble + painWobble) > 0 and (wobble + painWobble) or nil,
		wobbleFunc = (wobble + painWobble) > 0 and function()
			local org = ply.organism
			if not org then return 0 end
			local disWob = Frac(org.disorientation or 0, DISORIENT_MIN, DISORIENT_MAX)
			return math.Clamp(disWob + Frac(EffPain(org), PAIN_WOBBLE_FROM, 100) * PAIN_WOBBLE, 0, 1)
		end or nil,
		failCycle = failCycle,
		onFinish = function(anm, rag)
			local ply = hg.RagdollOwner(rag)
			if not IsValid(ply) and IsValid(anm.Player) then ply = anm.Player end
			if not IsValid(ply) then return end
			DebugPrint("finished, faking up")
			ClearGetup(ply)
			if not ply:Alive() or ply.FakeRagdoll ~= rag then return end

			-- Hand the player over facing where the standing body faces.
			if IsValid(rag) then
				local att = rag:GetAttachment(rag:LookupAttachment("eyes") or 0)
				if att then ply.hgGetupFaceYaw = att.Ang.yaw end
			end

			-- Already standing: no crouch after the handoff (noDuck).
			local stood = hg.FakeUp(ply, nil, nil, true)
			if stood == nil and IsValid(ply.FakeRagdoll) and hook.Run("Should Fake Up", ply) == nil then
				-- nil = no free standing spot found; nothing is blocking the
				-- player, so finish the stand-up anyway instead of dropping.
				hg.FakeUp(ply, true, nil, true)
			end
			ply.hgGetupFaceYaw = nil
		end,
		onFail = function(anm, rag)
			local ply = hg.RagdollOwner(rag)
			if not IsValid(ply) and IsValid(anm.Player) then ply = anm.Player end
			if not IsValid(ply) then return end
			DebugPrint("failed (void/stuck/slip)")
			ClearGetup(ply)
			if anm.Slipped and IsValid(rag) then
				rag:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 60, math.random(92, 104))
			end
		end,
	})

	if setupOk == false then
		DebugPrint("animation setup failed for " .. seq)
		anm:Remove()
		return false
	end

	rag.AnimModule = anm
	ply.GetupAnim = anm
	-- Clients need the animation-only ghost so they can mirror its pose onto
	-- the ragdoll even when the server bone cache is one frame behind.
	ply:SetNWEntity("GetupAnim", anm)

	local dur = anm.TotalTime or anm.Duration or ((anm.SeqDuration or anm:SequenceDuration()) / rate)
	ply.InGetup = CurTime() + dur + 0.15
	ply:SetNWFloat("InGetup", ply.InGetup)

	local pain = org and (org.pain or 0) or 0
	local avgpain = org and (org.avgpain or 0) or 0

	DebugPrint("playing " .. seq .. " yaw " .. math.Round(yaw, 1) .. " dur " .. math.Round(dur, 2) .. " dis " .. math.Round(dis, 2) .. " wobble " .. math.Round(wobble + painWobble, 2) .. " immob " .. math.Round(immob, 1) .. " pain " .. math.Round(pain, 1) .. " avgpain " .. math.Round(avgpain, 1) .. " rate " .. math.Round(rate, 2))
	if GetConVar("developer"):GetInt() >= 2 then StartGetupDebug(ply, rag, anm) end

	rag:EmitSound("npc/footsteps/softshoe_generic6.wav", 55, math.random(90, 110), 1)

	return true
end

hook.Add("Should Fake Up", "HG-GetupAnim", function(ply)
	if (ply:GetNWFloat("InGetup", 0)) > CurTime() then return false end
	if IsValid(ply.FakeRagdoll) and not FreeOfHands(ply, ply.FakeRagdoll) then return false end
	local org = ply.organism
	if org and org.larmamputated and org.rarmamputated then
		local rag = ply.FakeRagdoll
		if IsValid(rag) and GetLyingSeq(rag) == SEQ_FRONT then
			DebugPrint("no arms, blocked from getting up")
			return false
		end
	end
end)

hook.Add("PlayerDeath", "HG-GetupAnim", function(ply)
	if IsValid(ply.GetupAnim) then DebugPrint("died mid-anim") end
	hg.CancelGetup(ply)
end)

hook.Add("PlayerSpawn", "HG-GetupAnim", function(ply)
	timer.Remove("GetupRaise" .. ply:EntIndex())
	if IsValid(ply.GetupAnim) then
		ply.GetupAnim:End(true)
	else
		ClearGetup(ply)
	end
	ply.GetupRaising = nil
end)

hook.Add("HG_OnOtrub", "HG-GetupAnim", function(ply)
	if not GetupTarget(ply) then return end
	DebugPrint("went unconscious mid-anim, cancelling")
	hg.CancelGetup(ply)
end)

hook.Add("HG_SeizureStart", "HG-GetupAnim", function(ply)
	if not IsValid(ply) or not GetupTarget(ply) then return end
	DebugPrint("seizure started mid-anim, cancelling")
	hg.CancelGetup(ply)
end)

hook.Add("hg_head_amputated", "HG-GetupAnim", function(ent)
	if not IsValid(ent) then return end
	local ply = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
	if IsValid(ply) then hg.CancelGetup(ply) end
end)

hook.Add("HomigradDamage", "HG-GetupAnim", function(victim, dmginfo)
	if not IsValid(victim) then return end
	local ply = victim:IsPlayer() and victim or hg.RagdollOwner(victim)
	if not IsValid(ply) then return end

	local target = GetupTarget(ply)
	if not target then return end

	local dmg = dmginfo:GetDamage()
	if dmg <= 0 then return end

	-- the body brushing the floor or a wall while it is being raised
	local att, inf = dmginfo:GetAttacker(), dmginfo:GetInflictor()
	if (dmginfo:IsDamageType(DMG_CRUSH) or dmginfo:IsDamageType(DMG_FALL))
		and (not IsValid(att) or att == ply or att == ply.FakeRagdoll) then return end
	-- an arm that meets a crate or a door on the way: thrown things count below,
	-- by how fast they came
	if dmginfo:IsDamageType(DMG_CRUSH) and not att:IsPlayer() and not att:IsNPC() and not att:IsRagdoll() then return end

	local dir = dmginfo:GetDamageForce()
	dir.z = 0
	if dir:LengthSqr() < 1 and IsValid(att) then
		dir = ply:GetPos() - att:GetPos()
		dir.z = 0
	end
	dir:Normalize()

	-- a kick, on foot or from the floor (their body is what hits you then)
	local kick = IsKick(att)
	if not kick and IsValid(inf) and inf:IsRagdoll() and inf ~= ply.FakeRagdoll
		and (dmginfo:IsDamageType(DMG_CLUB) or dmginfo:IsDamageType(DMG_CRUSH)) then kick = true end
	if kick then
		DebugPrint("cancelled by a kick")
		hg.CancelGetup(ply, dir * 170)
		return
	end

	if dmginfo:IsDamageType(DMG_BLAST) and dmg >= BLAST_INSTANT then
		DebugPrint("cancelled by heavy blast")
		hg.CancelGetup(ply)
		return
	end

	local mul = dmginfo:IsDamageType(DMG_CLUB) and BLUNT_MUL or 1
	target.Disrupt = (target.Disrupt or 0) + dmg * mul
	if target.Disrupt >= DISRUPT_MAX then
		DebugPrint("cancelled by damage (" .. math.Round(target.Disrupt, 1) .. ")")
		hg.CancelGetup(ply, dir * math.Clamp(60 + dmg * 3, 60, 220))
	end
end)

hook.Add("Ragdoll Collide", "HG-GetupAnim", function(rag, data)
	local ply = hg.RagdollOwner(rag)
	if not IsValid(ply) then return end

	local target = GetupTarget(ply)
	if not target then return end

	-- only something that was thrown or driven into the body; the floor under
	-- it and its own movement are not a hit
	local other = data.HitEntity
	if not IsValid(other) or other:IsWorld() or other == rag or other == ply then return end
	local theirs = other:GetPhysicsObject()
	if not IsValid(theirs) or theirs:GetMass() < 4 then return end
	local speed = data.TheirOldVelocity and data.TheirOldVelocity:Length() or 0
	if speed < IMPACT_MIN then return end
	-- the arms give way, only the head, the back and the hips bring one down
	local arms = IsValid(ply.GetupAnim) and ply.GetupAnim.Arms
	if arms and IsValid(data.PhysObject) then
		for _, arm in pairs(arms) do
			for i = 1, 3 do if rag:GetPhysicsObjectNum(arm[i]) == data.PhysObject then return end end
		end
	end

	target.Disrupt = (target.Disrupt or 0) + (speed - IMPACT_MIN) * IMPACT_MUL
	if target.Disrupt >= DISRUPT_MAX then
		DebugPrint("cancelled by impact (" .. math.Round(speed) .. ")")
		local dir = data.TheirOldVelocity:GetNormalized()
		dir.z = 0
		-- not from inside the physics callback
		timer.Simple(0, function()
			if IsValid(ply) and hg.InGetup(ply) then hg.CancelGetup(ply, dir * 150) end
		end)
	end
end)

-- Up on their feet, whoever asks for it: with the animation, or crouching out
-- of it where that cannot play. (Straight to hg.FakeUp the body tilted up like
-- a plank, which was what bots did.) Gives what hg.FakeUp gives.
function hg.StandUp(ply)
	if not IsValid(ply) or not IsValid(ply.FakeRagdoll) then return false end
	if hg.GetupAnimEnabled() and not ply:InVehicle() then
		local ok, started = pcall(hg.PlayGetupAnim, ply)
		if not ok then
			ErrorNoHalt("[GetupAnim] " .. tostring(started) .. "\n")
		elseif started then
			return true
		end
	end
	if IsValid(ply.FakeRagdoll) then return hg.FakeUp(ply) end
end

--\\ Bots get up by themselves
local cvBots = CreateConVar("hg_bot_getup", "1", FCVAR_ARCHIVE, "Bots stand up again after being knocked down", 0, 1)
timer.Create("HG-BotGetup", 0.4, 0, function()
	if not cvBots:GetBool() then return end
	local now = CurTime()
	for _, bot in ipairs(player.GetBots()) do
		local rag = bot.FakeRagdoll
		local org = bot.organism
		local down = bot:Alive() and IsValid(rag) and org and not org.otrub and org.canmove ~= false
			and (org.lightstun or 0) < now and not hg.InGetup(bot) and not bot:InVehicle()
			and (bot.WWE_HoldDownUntil or 0) < now
		if not down then bot.hgBotUpAt = nil continue end

		local phys = rag:GetPhysicsObjectNum(0)
		local still = IsValid(phys) and phys:GetVelocity():LengthSqr() < 70 * 70
		if not bot.hgBotUpAt then
			-- the worse they feel, the longer they stay down
			bot.hgBotUpAt = now + math.Rand(1, 2.4) + EffPain(org) * 0.045
		elseif now >= bot.hgBotUpAt and still then
			bot.hgBotUpAt = nil
			-- "Should Fake Up" is asked by hand here, like the key press does it
			if hook.Run("Should Fake Up", bot) ~= nil then continue end
			hg.StandUp(bot)
		end
	end
end)
--//
--\\ Toggle + test command
-- hg_getup_anim 0 restores the plain Z-City exit (instant stand-up).
local cvGetup = CreateConVar("hg_getup_anim", "1", FCVAR_ARCHIVE, "Play stand-up animations when leaving fake (0 = stock Z-City exit)", 0, 1)
function hg.GetupAnimEnabled()
	return cvGetup:GetBool()
end

-- hg_getup_test [front|back|kipup|a move of sv_getup_moves.lua] [player name]   (admin)
-- Fakes the player if needed, waits for the body to settle, then plays the
-- chosen stand-up with blockers ignored. No argument = automatic choice.
concommand.Add("hg_getup_test", function(caller, _, args)
	if IsValid(caller) and not caller:IsAdmin() then return end

	local moves = hg.GetupMoves and hg.GetupMoves.List or {}
	local seq = args[1] and (SEQ_BY_NAME[string.lower(args[1])] or moves[string.lower(args[1])] and string.lower(args[1]))
	if args[1] and args[1] ~= "" and string.lower(args[1]) ~= "auto" and not seq then
		print("[GetupAnim] usage: hg_getup_test [front|back|kipup|auto] [player]")
		for _, def in ipairs(moves) do print("  " .. def.name) end
		return
	end

	local target = caller
	if args[2] then
		local needle = string.lower(args[2])
		for _, p in player.Iterator() do
			if string.find(string.lower(p:Nick()), needle, 1, true) then target = p break end
		end
	end
	if not IsValid(target) or not target:Alive() then print("[GetupAnim] no valid living target") return end

	if not IsValid(target.FakeRagdoll) then hg.Fake(target) end
	timer.Simple(1.5, function()
		if not IsValid(target) or not IsValid(target.FakeRagdoll) then return end
		local ok, started = pcall(hg.PlayGetupAnim, target, true, true, seq)
		local msg = "[GetupAnim] " .. target:Nick() .. ": " .. (ok and (started and "playing" or "did not start (run developer 2 for the reason)") or ("error " .. tostring(started)))
		print(msg)
		if IsValid(caller) then caller:ChatPrint(msg) end
	end)
end)
--//