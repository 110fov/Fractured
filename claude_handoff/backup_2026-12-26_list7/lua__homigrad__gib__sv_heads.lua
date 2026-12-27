-- Heads in one piece: how they come off, who holds them (gib/sh_heads.lua says what this is).
-- (admin) hg_head [bones 0-5] [me]: cuts off the head of whoever you look at, "me" gives you one

local B = "ValveBiped.Bip01_"
local HANDS = { weapon_hands_sh = true, weapon_hg_coolhands = true }
local holders = {}

---------------------------------------------------------------------------
-- off it comes. Before Gib_Input takes the bone away (organism/tier_1/sv_input.lua, hg.ExplodeHead)
---------------------------------------------------------------------------
-- bones: how many of the neck come with it, left out: sometimes three to five
function hg.SpawnHead(rag, force, bones)
	if not IsValid(rag) or rag.noHead then return end
	local id = rag:LookupBone(B .. "Head1")
	local pos, ang = nil, nil
	if id then pos, ang = rag:GetBonePosition(id) end
	if not pos then return end
	bones = bones or math.random(100) <= 35 and math.random(3, 5) or 0

	local data = { m = rag:GetModel(), s = rag:GetSkin() or 0, x = rag:GetMaterial() or "", b = {}, t = {}, a = {}, n = bones, e = math.random(1000), at = CurTime() }
	for i = 0, rag:GetNumBodyGroups() - 1 do
		local g = rag:GetBodygroup(i)
		if g ~= 0 then data.b[#data.b + 1] = { i, g } end
	end
	for i = 0, #rag:GetMaterials() - 1 do
		local sub = rag:GetSubMaterial(i)
		if sub and sub ~= "" then data.t[#data.t + 1] = { i, sub } end
	end
	data.c = rag.GetPlayerColor and rag:GetPlayerColor() or rag:GetNWVector("PlayerColor", Vector(1, 1, 1))
	-- what is worn on it stays on it
	local worn = rag:GetNetVar("Accessories")
	for _, key in ipairs(istable(worn) and worn or { worn }) do
		local acc = hg.Accessories and hg.Accessories[key]
		if acc and (acc.bone == B .. "Head1" or acc.placement == "head" or acc.placement == "face") then data.a[#data.a + 1] = key end
	end

	local ent = ents.Create("ent_hg_head")
	if not IsValid(ent) then return end
	local at, turn = hg.HeadFromBone(pos, ang)
	ent:SetPos(at)
	ent:SetAngles(turn)
	ent:Spawn()
	ent:SetNetVar("Head", data)
	ent.hgBones = bones
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		local dir = force and force:LengthSqr() > 0 and force:GetNormalized() or VectorRand()
		dir.z = 0
		phys:SetVelocity(rag:GetVelocity() * 0.7 + dir * math.Rand(70, 130) + Vector(0, 0, math.Rand(130, 210)))
		phys:AddAngleVelocity(VectorRand(-320, 320))
	end
	if hg.TrackGib then hg.TrackGib(ent, 8) end
	if hg.MakeGibBloodTrail then hg.MakeGibBloodTrail(ent) end
	sound.Play("physics/flesh/flesh_bloody_break.wav", at, 82, math.random(88, 100), 1)
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", at, 80, math.random(80, 95), bones > 0 and 1 or 0.6)
	if bones > 0 then
		sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", at, 80, 72, 1)
	end
	return ent
end

---------------------------------------------------------------------------
-- a blade does not always get through at once: it is chopped off. Goes much quicker with somebody who
-- lies there and does not move. Returns true when this blow was the last one
---------------------------------------------------------------------------
function hg.ChopNeck(ent, org, dmg, wep, alive)
	if dmg < 9 or not IsValid(wep) or not (wep.Base == "weapon_melee" or wep.ismelee2) then return false end
	local big = wep.TwoHanded or (wep.weight or 0) >= 1.4
	if not big and dmg < 14 then return false end
	local need = not alive and 75 or ent:IsRagdoll() and 110 or 190
	org.neckChop = (org.neckChop or 0) + dmg * (big and 1.25 or 0.6)
	return org.neckChop >= need
end

---------------------------------------------------------------------------
-- in somebody's hands
---------------------------------------------------------------------------
local function CanHold(ply)
	if not ply:Alive() or ply:InVehicle() or IsValid(ply.FakeRagdoll) or ply:GetNetVar("handcuffed", false) then return false end
	local org = ply.organism
	if org and (org.otrub or org.incapacitated or org.larmamputated and org.rarmamputated) then return false end
	return true
end

function hg.TakeHead(ply, ent)
	if not IsValid(ent) or IsValid(ent.hgBy) or holders[ply] or not CanHold(ply) then return false end
	local hands
	for class in pairs(HANDS) do if ply:HasWeapon(class) then hands = class end end
	if not hands then return false end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or not HANDS[wep:GetClass()] then
		ply:SelectWeapon(hands)
	else
		if wep.SetCarrying then wep:SetCarrying() end
		if wep.SetFists then wep:SetFists(false) end
	end
	holders[ply] = ent
	ent.hgBy = ply
	ply.hgHeadKey, ply.hgHeadOut = nil, nil
	ply:SetNWVector("hgHeadFrom", ent:GetPos())
	ply:SetNWAngle("hgHeadTurn", ent:GetAngles())
	ply:SetNWFloat("hgHeadWind", 0)
	ply:SetNWFloat("hgHeadThrow", 0)
	ply:SetNWFloat("hgHeadAt", CurTime())
	ply:SetNWEntity("hgHead", ent)
	ent:SetNWEntity("hgBy", ply)
	ent:PhysicsDestroy()
	ent:SetMoveType(MOVETYPE_NONE)
	ent:SetSolid(SOLID_NONE)
	ent:SetParent(ply)
	ent:SetLocalPos(Vector(13, 0, 40))
	ent:SetLocalAngles(angle_zero)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", ply:GetShootPos() - Vector(0, 0, 30), 62, math.random(115, 130), 0.5)
	return true
end

-- vel: how fast it leaves the hands
function hg.LetHeadGo(ply, vel, from)
	local ent = holders[ply]
	holders[ply] = nil
	if IsValid(ply) then ply:SetNWEntity("hgHead", NULL) ply:SetNWFloat("hgHeadWind", 0) end
	if not IsValid(ent) then return end
	ent.hgBy = nil
	ent:SetNWEntity("hgBy", NULL)
	local ang = IsValid(ply) and Angle(0, ply:EyeAngles().y, 0) or Angle()
	local eye = IsValid(ply) and ply:EyePos() or ent:GetPos()
	from = from or eye + ang:Forward() * 14 - Vector(0, 0, 26)
	-- (not into a wall)
	local tr = util.TraceHull({ start = eye, endpos = from, mins = Vector(-5, -5, -5), maxs = Vector(5, 5, 5), mask = MASK_SOLID, filter = { ply, ent } })
	ent:SetParent(NULL)
	ent:SetPos(tr.HitPos)
	ent:SetAngles(ang)
	ent:Solid()
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity(vel or (IsValid(ply) and ply:GetVelocity() or vector_origin))
		phys:Wake()
	end
	return ent, phys
end

local function Throw(ply, k)
	local dir = ply:GetAimVector()
	local ent, phys = hg.LetHeadGo(ply, ply:GetVelocity() * 0.8 + dir * Lerp(k, 330, 900) + Vector(0, 0, Lerp(k, 90, 60)), ply:EyePos() + dir * 16 + Vector(0, 0, Lerp(k, -8, 5)))
	if not IsValid(phys) then return end
	phys:AddAngleVelocity(Vector(math.Rand(-60, 60), Lerp(k, 260, 620), math.Rand(-90, 90)))
	if hg.NoteThrownProp then hg.NoteThrownProp(ent, ply) end
	local org = ply.organism
	if org and org.stamina and org.stamina[1] then org.stamina[1] = math.max(org.stamina[1] - Lerp(k, 2, 7), 0) end
	ply:EmitSound("weapons/slam/throw.wav", 62, Lerp(k, 105, 85), 0.6)
	ply:ViewPunch(Angle(Lerp(k, 1, 4), 0, 0))
end

-- the buttons, from StartCommand (sh_heads.lua)
function hg.HeadKeys(ply, a, b)
	local ent = holders[ply]
	local now = CurTime()
	if not ent or ply.hgHeadOut or now - ply:GetNWFloat("hgHeadAt", 0) < 0.55 then return end
	if a then
		if not ply.hgHeadKey then ply.hgHeadKey = now ply:SetNWFloat("hgHeadWind", now) end
	elseif ply.hgHeadKey then
		-- it leaves the hands a moment later, when they are in front
		local k = math.Clamp((now - ply.hgHeadKey) / hg.HeadWind, 0, 1)
		ply.hgHeadKey, ply.hgHeadOut = nil, { now + 0.13, k }
		ply:SetNWFloat("hgHeadThrow", now)
	elseif b then
		hg.LetHeadGo(ply)
	end
end

hook.Add("Think", "hg_heads", function()
	if not next(holders) then return end
	local now = CurTime()
	for ply, ent in pairs(holders) do
		if not IsValid(ply) or not IsValid(ent) then
			if IsValid(ply) then ply:SetNWEntity("hgHead", NULL) end
			holders[ply] = nil
			if IsValid(ent) then ent:Remove() end
		else
			ent.hgGibAt = now -- (nobody clears it away meanwhile)
			local out = ply.hgHeadOut
			local wep = ply:GetActiveWeapon()
			if not CanHold(ply) or now - ply:GetNWFloat("hgHeadAt", 0) > 0.8 and not (IsValid(wep) and HANDS[wep:GetClass()]) then
				hg.LetHeadGo(ply)
			elseif out and out[1] <= now then
				ply.hgHeadOut = nil
				Throw(ply, out[2])
			end
		end
	end
end)
-- (it would go with whoever leaves)
hook.Add("PlayerDisconnected", "hg_heads", function(ply) if holders[ply] then hg.LetHeadGo(ply) end end)
hook.Add("PlayerDeath", "hg_heads", function(ply) if holders[ply] then hg.LetHeadGo(ply) end end)

concommand.Add("hg_head", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	local bones = tonumber(args[1])
	local ent = ply:GetEyeTrace().Entity
	if args[2] == "me" then
		local rag = ents.Create("prop_ragdoll")
		rag:SetModel(ply:GetModel())
		rag:SetPos(ply:GetEyeTrace().HitPos + Vector(0, 0, 10))
		rag:Spawn()
		rag:SetSkin(ply:GetSkin())
		for i = 0, ply:GetNumBodyGroups() - 1 do rag:SetBodygroup(i, ply:GetBodygroup(i)) end
		for i = 0, #ply:GetMaterials() - 1 do rag:SetSubMaterial(i, ply:GetSubMaterial(i)) end
		rag:SetNWVector("PlayerColor", ply:GetPlayerColor())
		rag:SetNetVar("Accessories", ply:GetNetVar("Accessories"))
		local head = hg.SpawnHead(rag, nil, bones)
		rag:Remove()
		if IsValid(head) then hg.TakeHead(ply, head) end
	elseif IsValid(ent) and (ent:IsRagdoll() or ent:IsPlayer() or ent:IsNPC()) then
		hg.HeadBonesForced = bones
		hg.ExplodeHead(ent, nil, true)
	end
end)