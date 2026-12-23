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
	ZC_SpawnBloodMist(pos, face or vector_up, 3 + n, owner, "ValveBiped.Bip01_Head1", 0.26 + n * 0.03, n >= 4 and 2 or 0)
end

net.Receive("hg_teeth_bloodcloud", function()
	local owner = net.ReadEntity()
	local n = net.ReadUInt(4)
	MouthCloud(owner, n)
end)

-- blood smeared round the mouth: on the player, their ragdoll and their corpse,
-- a mark more for every few teeth, gone when they respawn. Same decal path as
-- the cut on the throat (sh_neck_slash.lua).
local MAX_MARKS = 5
local painted = setmetatable({}, { __mode = "k" }) -- body -> marks on it
local decalMats = {}

local function DecalMat()
	local path = "decals/z_blood" .. math.random(1, 10)
	if decalMats[path] == nil then
		local m = Material(path)
		decalMats[path] = m and not m:IsError() and m or false
	end
	return decalMats[path]
end

local function PaintMouth(body, i)
	local decalEx, mat = util.HG_RawDecalEx or util.DecalEx, DecalMat()
	local pos, face = MouthPos(body)
	if not (decalEx and mat and pos and face) then return false end
	local side = face:Cross(vector_up)
	if side:LengthSqr() < 0.01 then side = Vector(0, 1, 0) end
	side:Normalize()
	local down = face:Cross(side)
	if down.z > 0 then down = -down end
	-- the first on the lips, then the corners and down the chin
	local at = pos
	if i == 2 or i == 3 then at = pos + side * (i == 2 and 0.8 or -0.8) + down * 0.4 end
	if i >= 4 then at = pos + down * (i == 4 and 1.1 or 1.8) + side * math.Rand(-0.4, 0.4) end
	local s = i == 1 and 0.17 or math.Rand(0.10, 0.14)
	local tr = util.TraceLine({ start = at + face * 7, endpos = at - face * 4, mask = MASK_SHOT, ignoreworld = true,
		filter = function(e) return e == body end })
	local hit = tr.Hit and tr.Entity == body
	decalEx(mat, body, hit and tr.HitPos + tr.HitNormal or at + face * 0.6, hit and tr.HitNormal or face, Color(130, 12, 12, 255), s, s * 0.8)
	return true
end

-- a broken jaw: swollen and discoloured on the side it gave way, and blood that ran
-- from the corner of the mouth down the chin. Same side as the face hangs to
-- (hg_pain_face_cl.lua)
local jawed = setmetatable({}, { __mode = "k" }) -- body -> marks on it
local bruises = {}
local function BruiseMat(i)
	if bruises[i] == nil then
		local m = Material("advancedblood/wounds/bruise" .. i)
		bruises[i] = m and not m:IsError() and m or false
	end
	return bruises[i]
end
local function PaintJaw(ply, body, i)
	local decalEx = util.HG_RawDecalEx or util.DecalEx
	local pos, face = MouthPos(body)
	if not (decalEx and pos and face) then return false end
	local side = face:Cross(vector_up)
	if side:LengthSqr() < 0.01 then side = Vector(0, 1, 0) end
	side:Normalize()
	local down = face:Cross(side)
	if down.z > 0 then down = -down end
	-- (EntIndex % 2 == 0 is the left of the face: with the face towards us, -right)
	if ply:EntIndex() % 2 == 0 then side = -side end
	local mat, from, at, s, col
	if i <= 2 then
		mat = BruiseMat(i)
		at = pos - face * (i == 1 and 1.6 or 2.6) + side * 2.2 + down * (i == 1 and 0.7 or 0)
		from = (side + face * 0.35 + down * 0.2):GetNormalized()
		s, col = i == 1 and 0.062 or 0.048, Color(122, 62, 84, 205)
	else
		mat = DecalMat()
		at = pos + side * 0.9 + down * (0.7 + (i - 3) * 0.9)
		from = (face + side * 0.4):GetNormalized()
		s, col = 0.12, Color(120, 10, 10, 255)
	end
	if not mat then return true end
	local tr = util.TraceLine({ start = at + from * 7, endpos = at - from * 4, mask = MASK_SHOT, ignoreworld = true, filter = function(e) return e == body end })
	local hit = tr.Hit and tr.Entity == body
	decalEx(mat, body, hit and tr.HitPos + tr.HitNormal or at + from, hit and tr.HitNormal or from, col, s, s)
	return true
end
hook.Add("Think", "hg_jawmarks", function()
	if (jawed.next or 0) > RealTime() then return end
	jawed.next = RealTime() + 0.35
	for _, ply in player.Iterator() do
		if ply:GetNWBool("HG_JawBroken", false) then
			local body = FaceBody(ply)
			local n = IsValid(body) and (jawed[body] or 0) or 4
			if n < 4 and not body:IsDormant() then
				local ok, done = pcall(PaintJaw, ply, body, n + 1)
				if ok and done then jawed[body] = n + 1 end
			end
		elseif jawed[ply] then
			jawed[ply] = nil
			-- healed, or up again after dying: the teeth marks come back by themselves
			if ply:Alive() then painted[ply] = nil ply:RemoveAllDecals() end
		end
	end
end)

timer.Create("hg_mouthblood", 0.3, 0, function()
	for _, ply in player.Iterator() do
		local lost = ply:GetNWInt("hg_mouthblood", 0)
		if lost <= 0 then
			if painted[ply] then
				painted[ply] = nil
				ply:RemoveAllDecals()
			end
		else
			local want = math.min(1 + math.floor(lost / 2), MAX_MARKS)
			local body = FaceBody(ply)
			if IsValid(body) and not body:IsDormant() and (painted[body] or 0) < want then
				local i = (painted[body] or 0) + 1
				local ok, done = pcall(PaintMouth, body, i)
				if ok and done then painted[body] = i end
			end
		end
	end
end)

-- hg_bloodmist_test [mouth]: only you see it. On the player or body you look
-- at, else on yourself (use third person). hg_bloodmist_test 0..4 shows one kind:
-- 0 light cut, 1 slit neck, 2 heavy blow, 3 bullet, 4 crushed head
concommand.Add("hg_bloodmist_test", function(_, _, args)
	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	local ent = lply:GetEyeTrace().Entity
	if not IsValid(ent) or not (ent:IsPlayer() or ent:IsRagdoll()) then ent = lply end
	if args[1] == "mouth" then MouthCloud(ent, 3) return end
	local body = FaceBody(ent)
	local pos, face = MouthPos(body)
	if pos and ZC_SpawnBloodMist then
		ZC_SpawnBloodMist(pos - vector_up * 5, face or vector_up, 12, ent, "ValveBiped.Bip01_Head1", nil, tonumber(args[1]) or 1)
	end
end)
