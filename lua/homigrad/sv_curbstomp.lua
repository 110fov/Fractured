-- Curb stomp. A downward stomp (sh_mightyfootengaged, pitch > 60) on the
-- head of a body lying FACE DOWN with the head raised above the chest (on a
-- curb, a step, a corpse...) does 10x damage, throws a cloud of blood and
-- knocks 5-9 teeth out of the mouth.
--
-- sh_mightyfootengaged calls hg.IsCurbStomp / hg.DoCurbStomp right before it
-- applies the kick damage.

local cvMul = CreateConVar("hg_curbstomp_mul", "10", FCVAR_ARCHIVE, "Damage multiplier for a curb stomp.", 1, 50)
local cvElev = CreateConVar("hg_curbstomp_elevation", "2", FCVAR_ARCHIVE,
	"How many units the head must sit above the chest for a curb stomp.", -10, 30)

hg.CurbStompMul = function() return cvMul:GetFloat() end

local function Bone(ent, name)
	local b = ent:LookupBone(name)
	if not b then return nil end
	return ent:GetBonePosition(b)
end

-- rag: the ragdoll that was stomped, pos: where the foot landed.
-- Returns ok, reason (reason is for the test command).
function hg.IsCurbStomp(rag, pos)
	if not IsValid(rag) or not rag:IsRagdoll() then return false, "not a body" end
	local head = Bone(rag, "ValveBiped.Bip01_Head1")
	local chest = Bone(rag, "ValveBiped.Bip01_Spine2")
	if not head or not chest then return false, "no head / chest bone" end
	if isvector(pos) and pos:DistToSqr(head) > 13 * 13 then return false, "not on the head" end

	-- face down: the eyes look at the floor
	local eyes = rag:LookupAttachment("eyes")
	local a = eyes and eyes > 0 and rag:GetAttachment(eyes)
	if not a then return false, "no eyes attachment" end
	if a.Ang:Forward().z > -0.45 then return false, "not face down" end

	if head.z - chest.z < cvElev:GetFloat() then return false, "head not raised above the chest" end
	return true
end

util.AddNetworkString("ZC_NeckCloud") -- shared with sh_neck_slash (client draws it)

function hg.DoCurbStomp(rag, attacker)
	if not IsValid(rag) then return end
	local now = CurTime()
	if (rag.hgCurbStompAt or 0) > now then return end
	rag.hgCurbStompAt = now + 0.6

	local owner = hg.RagdollOwner and hg.RagdollOwner(rag)
	local org = (IsValid(owner) and owner.organism) or rag.organism

	local pos = hg.organism and hg.organism.MouthPos and hg.organism.MouthPos(rag)
	pos = pos or Bone(rag, "ValveBiped.Bip01_Head1") or rag:GetPos()

	-- teeth burst out sideways along the ground
	if org and hg.organism and hg.organism.KnockTeeth then
		hg.organism.KnockTeeth(org, math.random(5, 9), { dir = Vector(0, 0, 0.6), speed = 120 })
	end

	-- the blood cloud (same fine mist as the neck slash, at its largest)
	net.Start("ZC_NeckCloud")
		net.WriteVector(pos)
		net.WriteVector(Vector(0, 0, 1))
		net.WriteUInt(18, 8)
		net.WriteBool(false)
	net.SendPVS(pos)

	-- splatter on whatever the face hit
	for _ = 1, 3 do
		local off = VectorRand() * 10
		off.z = 0
		util.Decal("Blood", pos + vector_up * 4 + off, pos - vector_up * 24 + off, rag)
	end
	rag:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 80, math.random(70, 85), 1, CHAN_AUTO)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", pos, 75, math.random(85, 100), 1)
end

-- curbstomp_test: run the stomp on the body you are looking at (admin /
-- singleplayer). Prints whether its posture counts as a curb stomp.
concommand.Add("curbstomp_test", function(ply)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	local tr = ply:GetEyeTrace()
	local rag = tr.Entity
	if not IsValid(rag) or not rag:IsRagdoll() then ply:ChatPrint("[curbstomp_test] look at a body") return end
	local ok, why = hg.IsCurbStomp(rag, nil)
	ply:ChatPrint("[curbstomp_test] posture counts: " .. tostring(ok) .. (why and (" (" .. why .. ")") or ""))
	rag.hgCurbStompAt = 0
	hg.DoCurbStomp(rag, ply)
end)
