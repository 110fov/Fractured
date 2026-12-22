-- Fractured: a very small blood cloud at the mouth when a hit knocks teeth out
-- (sent by homigrad/organism/tier_1/modules/sv_teeth.lua). It is the same mist
-- as the neck slash (sh_neck_slash.lua), only smaller: it stays with the mouth
-- for half a second, whether they stand or fall into a ragdoll, then lets go,
-- drifts off and thins out where it is.

if not CLIENT then return end

-- the body showing the face right now (death ragdoll, fake ragdoll, player)
local function FaceBody(owner)
	if not owner:IsPlayer() then return owner end
	local ent = owner:GetNWEntity("RagdollDeath")
	if owner:Alive() or not IsValid(ent) then ent = owner:GetNWEntity("FakeRagdoll") end
	if not IsValid(ent) then ent = owner end
	return ent
end
local function MouthPos(body)
	local att = body:LookupAttachment("mouth")
	if att and att > 0 then
		local a = body:GetAttachment(att)
		if a then return a.Pos, a.Ang:Forward() end
	end
	local eyes = body:LookupAttachment("eyes")
	if eyes and eyes > 0 then
		local a = body:GetAttachment(eyes)
		if a then return a.Pos - a.Ang:Up() * 4.5, a.Ang:Forward() end
	end
	local head = body:LookupBone("ValveBiped.Bip01_Head1")
	if head then
		local pos, ang = body:GetBonePosition(head)
		if pos then return pos + ang:Forward() * 4 - ang:Up() * 2, ang:Right() end
	end
end

local function MouthCloud(owner, n)
	if not IsValid(owner) or not ZC_SpawnBloodMist then return end
	local body = FaceBody(owner)
	if not IsValid(body) or body:IsDormant() then return end
	local pos, face = MouthPos(body)
	if not pos then return end
	n = math.Clamp(n, 1, 6)
	ZC_SpawnBloodMist(pos, face or vector_up, 3 + n, owner, "ValveBiped.Bip01_Head1", 0.26 + n * 0.03)
end

net.Receive("hg_teeth_bloodcloud", function()
	local owner = net.ReadEntity()
	local n = net.ReadUInt(4)
	MouthCloud(owner, n)
end)

-- hg_bloodmist_test [mouth]: only you see it. On the player or body you look
-- at, else on yourself (use third person)
concommand.Add("hg_bloodmist_test", function(_, _, args)
	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	local ent = lply:GetEyeTrace().Entity
	if not IsValid(ent) or not (ent:IsPlayer() or ent:IsRagdoll()) then ent = lply end
	if args[1] == "mouth" then MouthCloud(ent, 3) return end
	local body = FaceBody(ent)
	local pos, face = MouthPos(body)
	if pos and ZC_SpawnBloodMist then
		ZC_SpawnBloodMist(pos - vector_up * 5, face or vector_up, 12, ent, "ValveBiped.Bip01_Head1")
	end
end)
