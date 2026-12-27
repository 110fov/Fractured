-- Stomping on a head. Look down at the head of a body on the ground and kick:
-- the foot goes for the head.
-- Only when the head lies higher than the body it belongs to: on a curb, a step,
-- a table leg, another body. On flat ground (or a ramp) it is just a kick.
--   face down or on the side (teeth against the floor, a step, a curb): a curb
--     stomp, hg_curbstomp_mul times the damage of a stomp, 5-9 teeth, blood cloud
--   face up: half of that, a few teeth
--
-- hg.StompTarget picks the head when the kick starts (so the stomp animation
-- plays), hg.TryStompHead lands it. Both kinds of kick use them:
-- sh_mightyfootengaged.lua and legkick/sv_legkick.lua.

local cvMul = CreateConVar("hg_curbstomp_mul", "10", FCVAR_ARCHIVE, "Damage multiplier for a curb stomp.", 1, 50)

-- a new name: the old hg_curbstomp_elevation is still saved as 2 on servers
local cvRaise = CreateConVar("hg_curbstomp_raise", "4", FCVAR_ARCHIVE,
	"How many units higher than the chest the head has to rest for a curb stomp.", 0, 30)

local STOMP_DAMAGE = 22  -- a plain stomp
local STOMP_PITCH = 38   -- how far down you have to look
local STOMP_REACH = 54   -- from your feet to the head
local AIM_SLACK = 14     -- how far the crosshair may be off the head

local function HeadPos(rag)
	local bone = rag:LookupBone("ValveBiped.Bip01_Head1")
	if not bone or rag.noHead or rag.headexploded then return end
	local pos, ang = rag:GetBonePosition(bone)
	if not pos then return end
	return pos + ang:Forward() * 4, bone
end

hg.StompHeadPos = HeadPos -- (the charged stomp: sh_kick_charge.lua)

local function InReach(ply, head, slack)
	local feet = ply:GetPos()
	if head.z - feet.z > 26 or head.z - feet.z < -26 then return false end
	return (head - feet):Length2DSqr() <= (STOMP_REACH + slack) ^ 2
end

-- the head under the player's crosshair: ragdoll, head position (or nil, why)
function hg.StompTarget(ply)
	if not IsValid(ply) or not ply:Alive() or not ply:OnGround() or IsValid(ply.FakeRagdoll) then return nil, "you are not standing" end
	if ply:EyeAngles().p < STOMP_PITCH then return nil, "look further down" end

	local eye, aim = ply:EyePos(), ply:GetAimVector()
	local best, bestPos, bestDist
	for _, rag in ipairs(ents.FindInSphere(ply:GetPos(), STOMP_REACH + 40)) do
		if rag:IsRagdoll() and rag ~= ply.FakeRagdoll then
			local head = HeadPos(rag)
			if head and InReach(ply, head, 0) then
				local dist = util.DistanceToLine(eye, eye + aim * 120, head)
				if dist <= AIM_SLACK and (not bestDist or dist < bestDist) then
					local tr = util.TraceLine({start = eye, endpos = head, mask = MASK_SOLID_BRUSHONLY})
					if not tr.Hit or tr.HitPos:DistToSqr(head) < 64 then best, bestPos, bestDist = rag, head, dist end
				end
			end
		end
	end

	if not best then return nil, "no head under your crosshair" end
	local quality, how = hg.StompQuality(best)
	if not quality then return nil, how end
	return best, bestPos
end

-- How far the chest's floor lies below what the head rests on. Measured against
-- the plane under the head, so a body on a slope is not "raised".
local function Raise(rag, under)
	local bone = rag:LookupBone("ValveBiped.Bip01_Spine2") or rag:LookupBone("ValveBiped.Bip01_Spine4") or rag:LookupBone("ValveBiped.Bip01_Pelvis")
	local chest = bone and rag:GetBonePosition(bone)
	if not chest then return 0 end
	local tr = util.TraceLine({ start = chest, endpos = chest - vector_up * 60, filter = rag, mask = MASK_SOLID })
	local floor = tr.Hit and tr.HitPos or tr.StartSolid and chest or chest - vector_up * 60
	return (under.HitPos - floor):Dot(under.HitNormal)
end

-- 1 = face down or sideways (a curb stomp), 0.5 = face up, nil = not on something
function hg.StompQuality(rag)
	local head = HeadPos(rag)
	if not head then return nil, "no head" end
	local tr = util.TraceLine({
		start = head,
		endpos = head - vector_up * 22,
		filter = rag,
		mask = MASK_SOLID,
	})
	if not tr.Hit or tr.StartSolid then return nil, "nothing under the head" end
	local raise = Raise(rag, tr)
	if raise < cvRaise:GetFloat() then return nil, string.format("the head is not raised (%.1f of %.1f units)", raise, cvRaise:GetFloat()) end

	local eyes = rag:LookupAttachment("eyes")
	local att = eyes and eyes > 0 and rag:GetAttachment(eyes)
	if att and att.Ang:Forward().z > 0.35 then return 0.5, "face up" end
	return 1, "face down"
end

-- sound, blood and teeth. quality as above
function hg.DoCurbStomp(rag, attacker, quality)
	if not IsValid(rag) then return end
	local now = CurTime()
	if (rag.hgCurbStompAt or 0) > now then return end
	rag.hgCurbStompAt = now + 0.6
	quality = quality or 1

	local owner = hg.RagdollOwner and hg.RagdollOwner(rag)
	local org = (IsValid(owner) and owner.organism) or rag.organism

	local pos = hg.organism and hg.organism.MouthPos and hg.organism.MouthPos(rag)
	pos = pos or HeadPos(rag) or rag:GetPos()

	-- teeth burst out sideways along the ground
	if org and hg.organism and hg.organism.KnockTeeth then
		local teeth = quality >= 1 and math.random(5, 9) or math.random(1, 4)
		hg.organism.KnockTeeth(org, teeth, { dir = Vector(0, 0, 0.6), speed = 120 })
	end

	-- the blood cloud (same fine mist as the neck slash, at its largest)
	if hg.BloodMist then hg.BloodMist(IsValid(owner) and owner or rag, pos, vector_up, quality >= 1 and 18 or 9) end

	-- splatter on whatever the face hit
	for _ = 1, quality >= 1 and 3 or 1 do
		local off = VectorRand() * 10
		off.z = 0
		util.Decal("Blood", pos + vector_up * 4 + off, pos - vector_up * 24 + off, rag)
	end
	rag:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 80, math.random(70, 85), 1, CHAN_AUTO)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", pos, 75, math.random(85, 100), 1)
end

-- the foot comes down. rag: what hg.StompTarget gave when the kick started
-- (nil = look again). Returns true when a head was stomped.
function hg.TryStompHead(ply, rag)
	if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) or not ply:OnGround() then return false end

	local head = IsValid(rag) and HeadPos(rag)
	-- they had half a second to roll away
	if not head or not InReach(ply, head, 10) then rag, head = hg.StompTarget(ply) end
	if not rag then return false end

	local quality = hg.StompQuality(rag)
	if not quality then return false end

	local org = ply.organism
	local power = 1
	if org and org.stamina and org.stamina.max and org.stamina[1] then
		power = math.Clamp(org.stamina[1] / org.stamina.max, 0.4, 1)
	end
	if ply.PlayerClassName == "homer" then power = power * 5 elseif ply.PlayerClassName == "bart" then power = power * 0.2 end
	if hg.BrawlerMul then power = power * hg.BrawlerMul(ply, "kick") end

	local hands = ply:GetWeapon("weapon_hands_sh")
	local dmg = DamageInfo()
	dmg:SetAttacker(ply)
	dmg:SetInflictor(IsValid(hands) and hands or ply)
	dmg:SetDamage(STOMP_DAMAGE * power * cvMul:GetFloat() * quality)
	dmg:SetDamageType(DMG_CLUB)
	dmg:SetDamageForce(Vector(0, 0, -60))
	dmg:SetDamagePosition(head + vector_up * 5) -- in through the top, down through the skull

	hg.DoCurbStomp(rag, ply, quality)
	PenetrationGlobal, MaxPenLenGlobal = 4, 4
	rag:TakeDamageInfo(dmg)
	PenetrationGlobal, MaxPenLenGlobal = nil, nil

	if IsValid(rag) then
		local num = hg.HitPhysBone and hg.HitPhysBone(rag, head, HITGROUP_HEAD)
		local phys = num and rag:GetPhysicsObjectNum(num)
		if IsValid(phys) then phys:AddVelocity(Vector(0, 0, -260)) end
	end
	util.ScreenShake(head, 5, 30, 0.35, 160)
	if IsValid(rag) and hg.StompStop then hg.StompStop(ply, rag, head, 0.19) end
	return true
end

-- curbstomp_test: stomp the head you are looking at (admin / singleplayer) and
-- say why it does not count when it does not
concommand.Add("curbstomp_test", function(ply)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	local rag, why = hg.StompTarget(ply)
	if not rag then ply:ChatPrint("[curbstomp_test] no: " .. why) return end
	local quality, how = hg.StompQuality(rag)
	ply:ChatPrint("[curbstomp_test] " .. (quality and "yes" or "no") .. ": " .. how)
	if quality then
		rag.hgCurbStompAt = 0
		hg.TryStompHead(ply, rag)
	end
end)