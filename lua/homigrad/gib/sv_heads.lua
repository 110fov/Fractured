-- Heads in one piece: how they come off, who holds them (gib/sh_heads.lua says what this is).
-- (admin) hg_head [bones 0-5] [me]: cuts off the head of whoever you look at, "me" gives you one

local B = "ValveBiped.Bip01_"
local HANDS = { weapon_hands_sh = true, weapon_hg_coolhands = true }
local holders = {}

---------------------------------------------------------------------------
-- off it comes. Before Gib_Input takes the bone away (organism/tier_1/sv_input.lua, hg.ExplodeHead)
---------------------------------------------------------------------------
-- what a body looks like, to draw a part of it again on its own (cl_heads.lua, cl_limbs.lua)
function hg.BodyLook(rag)
	local data = { m = rag:GetModel(), s = rag:GetSkin() or 0, x = rag:GetMaterial() or "", b = {}, t = {}, at = CurTime() }
	for i = 0, rag:GetNumBodyGroups() - 1 do
		local g = rag:GetBodygroup(i)
		if g ~= 0 then data.b[#data.b + 1] = { i, g } end
	end
	for i = 0, #rag:GetMaterials() - 1 do
		local sub = rag:GetSubMaterial(i)
		if sub and sub ~= "" then data.t[#data.t + 1] = { i, sub } end
	end
	data.c = rag.GetPlayerColor and rag:GetPlayerColor() or rag:GetNWVector("PlayerColor", Vector(1, 1, 1))
	return data
end

-- bones: how many of the neck come with it, left out: sometimes three to five
function hg.SpawnHead(rag, force, bones)
	if not IsValid(rag) or rag.noHead then return end
	local id = rag:LookupBone(B .. "Head1")
	local pos, ang = nil, nil
	if id then pos, ang = rag:GetBonePosition(id) end
	if not pos then return end
	bones = bones or math.random(100) <= 35 and math.random(3, 5) or 0

	local data = hg.BodyLook(rag)
	data.a, data.n, data.e = {}, bones, math.random(1000)
	-- what is worn on it stays on it
	local worn = rag:GetNetVar("Accessories")
	for _, key in ipairs(istable(worn) and worn or { worn }) do
		local acc = hg.Accessories and hg.Accessories[key]
		if acc and (acc.bone == B .. "Head1" or acc.placement == "head" or acc.placement == "face") then data.a[#data.a + 1] = key end
	end
	data.k = istable(worn) and worn.colors or nil -- the colours of a keffiyeh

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
		if hg.HeadSpineForced then dir = dir * 0.4 end
		phys:SetVelocity(rag:GetVelocity() * 0.7 + dir * math.Rand(70, 130) + Vector(0, 0, math.Rand(130, 210)))
		phys:AddAngleVelocity(VectorRand(-320, 320))
	end
	-- torn off by a wall: the spine still joins it to the stump
	if hg.HeadSpineForced then
		hg.HeadSpineForced = nil
		ent.hgStump = rag
		ent:SetNWEntity("hgStump", rag)
		ent:SetNWInt("hgSpine", bones)
		hg.TieHead(ent)
	end
	-- it goes when the body goes, and the same way
	rag:CallOnRemove("hg_head", function() SafeRemoveEntity(ent) end)
	local watch = "hg_head_body" .. ent:EntIndex()
	timer.Create(watch, 0.2, 0, function()
		if not IsValid(ent) or not IsValid(rag) then timer.Remove(watch) return end
		if not rag:IsFlagSet(FL_DISSOLVING) then return end
		timer.Remove(watch)
		rag:RemoveCallOnRemove("hg_head")
		if IsValid(ent.hgBy) then hg.LetHeadGo(ent.hgBy) end
		if IsValid(ent:GetPhysicsObject()) then ent:Dissolve(0, 100, ent:GetPos()) else ent:Remove() end
	end)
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
-- thrown into a wall insanely fast, jaw first: the head comes off, but the spinal cord and the bones
-- round it still join it to the stump. Whoever takes the head and pulls draws the whole spine out
---------------------------------------------------------------------------
local BONE, WHOLE = 1.6, 17
function hg.StumpPos(rag)
	local b = rag:LookupBone(B .. "Neck1") or rag:LookupBone(B .. "Spine2")
	local m = b and rag:GetBoneMatrix(b)
	if m then return m:GetTranslation() + m:GetForward() * 1.5, m:GetForward() end
	return rag:GetPos(), vector_up
end

local function StumpPhys(rag)
	local b = rag:LookupBone(B .. "Spine2") or 0
	local n = rag:TranslateBoneToPhysBone(b)
	return n, rag:GetPhysicsObjectNum(n)
end

-- lying about it cannot go further than what is out of the neck
function hg.TieHead(ent)
	local rag = ent.hgStump
	if not IsValid(rag) or not IsValid(ent:GetPhysicsObject()) then return end
	local n, phys = StumpPhys(rag)
	if not IsValid(phys) then return end
	local at = phys:WorldToLocal((hg.StumpPos(rag)))
	constraint.Rope(ent, rag, 0, n, Vector(0, 0, -3), at, ent:GetNWInt("hgSpine", 5) * BONE + 1, 0, 0, 0, "", false)
end

local function PullSpine(ent, ply, now)
	local rag = ent.hgStump
	if not IsValid(rag) then ent.hgStump = nil ent:SetNWEntity("hgStump", NULL) return end
	local n = ent:GetNWInt("hgSpine", 5)
	-- (where the hands are: the middle of the belly, cl_heads.lua Place)
	local hand = ply:GetPos() + Angle(0, ply:EyeAngles().y, 0):Forward() * 13 + Vector(0, 0, ply:Crouching() and 26 or 41)
	local stump, up = hg.StumpPos(rag)
	local dir = hand - stump
	local d = dir:Length() - 4
	if d < n * BONE then return end
	dir:Normalize()
	local _, phys = StumpPhys(rag)
	if n < WHOLE then
		-- one bone after the other
		if (ent.hgPullAt or 0) > now then return end
		ent.hgPullAt = now + math.Rand(0.1, 0.2)
		ent:SetNWInt("hgSpine", n + 1)
		sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", stump, 68, math.random(105, 130), 0.5)
		if n % 2 == 0 then sound.Play("bones/bone" .. math.random(8) .. ".mp3", stump, 66, math.random(95, 115), 0.6) end
		if hg.SpawnBloodCloud and n % 4 == 0 then hg.SpawnBloodCloud(stump, dir, 0.35, 1) end
		if IsValid(phys) then phys:ApplyForceCenter(dir * phys:GetMass() * 60) end
		return
	end
	-- all of it is out: a last tug
	if d < WHOLE * BONE + 5 then
		if IsValid(phys) then phys:ApplyForceCenter(dir * phys:GetMass() * 25) end
		return
	end
	ent.hgStump = nil
	ent:SetNWEntity("hgStump", NULL)
	local data = ent:GetNetVar("Head")
	if data then
		data = table.Copy(data)
		data.n = WHOLE - 3
		ent.hgBones = data.n
		ent:SetNetVar("Head", data)
	end
	sound.Play("physics/flesh/flesh_bloody_break.wav", stump, 80, 92, 1)
	if hg.SpawnBloodCloud then hg.SpawnBloodCloud(stump, dir, 1, 2) end
	if hg.MakeGibBloodTrail then hg.MakeGibBloodTrail(ent) end
	ply:ViewPunch(Angle(-3, math.Rand(-1, 1), 0))
end

local FAST = 780 -- (a good throw is about 500, a car at full speed or an explosion gets there)
hook.Add("Ragdoll Collide", "hg_head_wall", function(rag, data)
	local v = data.OurOldVelocity
	if not v or v:LengthSqr() < FAST * FAST or rag.noHead or rag.hgWallHead then return end
	local hit = data.HitEntity
	if IsValid(hit) and hit:GetMoveType() == MOVETYPE_VPHYSICS and IsValid(hit:GetPhysicsObject()) and hit:GetPhysicsObject():IsMotionEnabled() and hit:GetPhysicsObject():GetMass() < 300 then return end
	local n = data.HitNormal
	if math.abs(n.z) > 0.65 or math.abs(v:Dot(n)) < FAST * 0.9 then return end
	local h = rag:LookupBone(B .. "Head1")
	if not h or rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(h)) ~= data.PhysObject then return end
	-- the jaw, not the back of the skull
	local m = rag:GetBoneMatrix(h)
	if not m or m:GetRight():Dot(v:GetNormalized()) < 0.15 then return end
	rag.hgWallHead = true
	local back = v * -1
	timer.Simple(0, function()
		if not IsValid(rag) or rag.noHead then return end
		hg.HeadBonesForced, hg.HeadSpineForced = 5, true
		hg.ExplodeHead(rag, back, true)
		hg.HeadSpineForced = nil
	end)
end)

---------------------------------------------------------------------------
-- a blade does not always get through at once: it is chopped off. Goes much quicker with somebody who
-- lies there and does not move. Returns true when this blow was the last one
---------------------------------------------------------------------------
-- was it the neck, or the skull above it
function hg.NeckHit(ent, pos)
	local n, h = ent:LookupBone("ValveBiped.Bip01_Neck1"), ent:LookupBone("ValveBiped.Bip01_Head1")
	n, h = n and ent:GetBoneMatrix(n), h and ent:GetBoneMatrix(h)
	if not n or not h or not pos then return false end
	local neck, head = n:GetTranslation(), h:GetTranslation()
	local up = (head - neck):GetNormalized()
	return (pos - neck):Dot(up) < (head - neck):Length() + 1.6
end

-- Did they go for the neck? A swing comes in from the side and stops at the first thing it meets: a
-- raised arm, a shoulder, the jaw. What they looked at says more than where it touched. Somebody who
-- runs is not quite where the blade met them any more (lag compensation), so there is some slack
function hg.NeckMeant(ent, pos, att)
	local n, h = ent:LookupBone("ValveBiped.Bip01_Neck1"), ent:LookupBone("ValveBiped.Bip01_Head1")
	n, h = n and ent:GetBoneMatrix(n), h and ent:GetBoneMatrix(h)
	if not n or not h or not pos then return false end
	local neck, head = n:GetTranslation(), h:GetTranslation()
	local mid = (neck + head) * 0.5
	local late = IsValid(att) and att:IsPlayer() and math.min(ent:GetVelocity():Length() * (att:Ping() / 1000 + 0.05), 12) or 0
	if pos:Distance(mid) < 4.5 then return true end
	if not IsValid(att) or not att:IsPlayer() or pos:Distance(mid) > 15 + late then return false end
	local eye, aim = att:EyePos(), att:GetAimVector()
	for k = 0, 2 do
		local p = neck + (head - neck) * (k * 0.5)
		if (eye + aim * math.max((p - eye):Dot(aim), 0)):Distance(p) < 4.5 + late then return true end
	end
	return false
end

-- { a normal blow, one that was drawn right back }, of a hundred that go for the neck
local OFF = { sword = { 35, 85 }, axe = { 18, 55 }, blade = { 10, 35 } }
local KNIFE = { 7, 18 } -- (only where bodies are fragile)
local function Edge(wep)
	if wep.HeavyGeo and wep.HeavyGeo.sword then return OFF.sword end
	local class = wep:GetClass()
	if string.find(class, "pickaxe", 1, true) then return end
	if class == "weapon_hg_axe" or class == "weapon_hg_fireaxe" then return OFF.axe end
	if hg.IsBlade and hg.IsBlade(wep) or string.find(class, "hatchet", 1, true) or string.find(class, "tomahawk", 1, true) then return OFF.blade end
end

-- a sword takes it off in one blow more often than not, an axe or a machete in a few. Everything else
-- has to go at it for a while, a small blade for a long while, and only in the neck itself
function hg.ChopNeck(ent, org, dmg, wep, alive, pos, att)
	if dmg < 1 or not IsValid(wep) or not (wep.Base == "weapon_melee" or wep.ismelee2 or wep.ismelee) then return false end
	local odds = Edge(wep)
	local frail = hg.FragileBodies and hg.FragileBodies()
	local big = odds or wep.TwoHanded or (wep.weight or 0) >= 1.4
	if frail and not odds then odds = KNIFE end
	-- (the point goes in and comes out again)
	if odds == OFF.sword and wep.GetSwingDir and wep:GetSwingDir() == 6 then odds = nil end
	local down = ent:IsRagdoll()
	-- (what somebody does to themselves does not take the whole head)
	local own = IsValid(att) and (att == ent or att.organism ~= nil and att.organism == org)
	local meant = odds and not own and hg.NeckMeant(ent, pos, att)
	if meant then
		-- (one roll for one blow, however often it touches)
		local blow = wep.HitEnts or CurTime()
		local last = org.neckRoll
		if not last or last[1] ~= blow or last[2] ~= wep then
			org.neckRoll = { blow, wep }
			local full = wep.hgSwing and (wep.hgSwing.power or 0) > 0.6
			if math.random(100) <= odds[full and 2 or 1] * (not alive and 2 or down and 1.4 or 1) * (frail and 2.3 or 1) then return true end
		end
	end
	local neck = meant or hg.NeckHit(ent, pos) and pos:Distance(ent:GetBonePosition(ent:LookupBone("ValveBiped.Bip01_Neck1"))) < 9
	if not neck then return false end
	local need
	if big then need = not alive and 60 or down and 110 or 170
	else need = not alive and 110 or down and 200 or 320 end
	org.neckChop = (org.neckChop or 0) + dmg * (big and 1.2 or 0.6)
	return org.neckChop >= need * (frail and 0.35 or 1)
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

local function Both(ply)
	local org = ply.organism
	return not (org and (org.larmamputated or org.rarmamputated))
end

function hg.TakeHead(ply, ent)
	if not IsValid(ent) or IsValid(ent.hgBy) or holders[ply] or not CanHold(ply) then return false end
	local hands
	for class in pairs(HANDS) do if ply:HasWeapon(class) then hands = class end end
	if not hands then return false end
	local wep = ply:GetActiveWeapon()
	-- a weapon stays out: the right hand keeps it, the left one takes the head
	local side = IsValid(wep) and not HANDS[wep:GetClass()] and (wep.ismelee or wep.ismelee2 or wep.ishgweapon or wep.Base == "weapon_melee") and Both(ply)
	ply:SetNWBool("hgHeadSide", side and true or false)
	if side then
	elseif not IsValid(wep) or not HANDS[wep:GetClass()] then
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
	ply.hgHeadEnt = ent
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
	if IsValid(ply) then ply:SetNWEntity("hgHead", NULL) ply.hgHeadEnt = nil ply:SetNWFloat("hgHeadWind", 0) end
	if not IsValid(ent) then return end
	ent.hgBy = nil
	ent:SetNWEntity("hgBy", NULL)
	local ang = IsValid(ply) and Angle(0, ply:EyeAngles().y, 0) or Angle()
	local eye = IsValid(ply) and ply:EyePos() or ent:GetPos()
	from = from or IsValid(ply) and ply:GetNWBool("hgHeadSide", false) and eye + ang:Forward() * 10 - ang:Right() * 12 - Vector(0, 0, 34) or eye + ang:Forward() * 14 - Vector(0, 0, 26)
	if IsValid(ply) then ply:SetNWBool("hgHeadSide", false) end
	-- (not into a wall)
	local tr = util.TraceHull({ start = eye, endpos = from, mins = Vector(-5, -5, -5), maxs = Vector(5, 5, 5), mask = MASK_SOLID, filter = { ply, ent } })
	ent:SetParent(NULL)
	ent:SetPos(tr.HitPos)
	ent:SetAngles(ang)
	ent:Solid()
	if ent.hgStump then hg.TieHead(ent) end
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
			if IsValid(ply) then ply:SetNWEntity("hgHead", NULL) ply.hgHeadEnt = nil end
			holders[ply] = nil
			if IsValid(ent) then ent:Remove() end
		else
			ent.hgGibAt = now -- (nobody clears it away meanwhile)
			if ent.hgStump then PullSpine(ent, ply, now) end
			local out = ply.hgHeadOut
			local wep = ply:GetActiveWeapon()
			local side = IsValid(wep) and not HANDS[wep:GetClass()]
			if now - ply:GetNWFloat("hgHeadAt", 0) > 0.8 and side ~= ply:GetNWBool("hgHeadSide", false) then
				ply:SetNWBool("hgHeadSide", side)
				ply.hgHeadKey, ply.hgHeadOut, out = nil, nil, nil
				ply:SetNWFloat("hgHeadWind", 0)
			end
			if not CanHold(ply) or side and not Both(ply) then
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
	if args[2] == "spine" then hg.HeadSpineForced, bones = true, 5 end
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
		rag:RemoveCallOnRemove("hg_head") -- (or the head goes with it)
		rag:Remove()
		if IsValid(head) then hg.TakeHead(ply, head) end
	elseif IsValid(ent) and (ent:IsRagdoll() or ent:IsPlayer() or ent:IsNPC()) then
		hg.HeadBonesForced = bones
		hg.ExplodeHead(ent, nil, true)
	end
end)