-- Torn in half at the waist.
--
-- Nothing here knows about doors, cars or hands. Every body that is a ragdoll is watched for
-- three things: people pulling its two halves away from each other, a backbone that is stretched
-- further than it can go, and how hard it is being squeezed. Too much of it for too long (or far
-- too much at once) and it comes apart.
--
-- hg.RipBody(body, force, attacker)  does it straight away
-- hg.BodyPull(body, physnum, dir, effort, who)  somebody's hand is pulling at it

util.AddNetworkString("hg_rip")

local hg_rip = ConVarExists("hg_rip") and GetConVar("hg_rip") or CreateConVar("hg_rip", 1, FCVAR_ARCHIVE, "Bodies under too much tension get ripped in half", 0, 1)
local hg_rip_strength = ConVarExists("hg_rip_strength") and GetConVar("hg_rip_strength") or CreateConVar("hg_rip_strength", 1, FCVAR_ARCHIVE, "How much tension a body can take before it rips (1 is normal)", 0.1, 10)
local hg_rip_debug = ConVarExists("hg_rip_debug") and GetConVar("hg_rip_debug") or CreateConVar("hg_rip_debug", 0, FCVAR_NONE, "Print the tension on bodies", 0, 1)

local PULL_FREE = 0.35    -- pulling this hard from both ends does nothing
local PULL_TIME = 2.2     -- seconds of a full pull above that
local STRETCH_FREE = 0.3  -- a backbone this much longer than it should be is still fine
local STRETCH_NOW = 1.1   -- and at this it is over at once
local SQUEEZE_FREE = 2500
local SQUEEZE_TIME = 9000

local LOW = {
	["ValveBiped.Bip01_Pelvis"] = true,
	["ValveBiped.Bip01_L_Thigh"] = true, ["ValveBiped.Bip01_R_Thigh"] = true,
	["ValveBiped.Bip01_L_Calf"] = true, ["ValveBiped.Bip01_R_Calf"] = true,
	["ValveBiped.Bip01_L_Foot"] = true, ["ValveBiped.Bip01_R_Foot"] = true,
	["ValveBiped.Bip01_L_Toe0"] = true, ["ValveBiped.Bip01_R_Toe0"] = true,
}

local tears = { "physics/flesh/flesh_bloody_break.wav", "physics/flesh/flesh_squishy_impact_hard2.wav", "physics/flesh/flesh_squishy_impact_hard3.wav", "physics/flesh/flesh_squishy_impact_hard4.wav" }
for _, s in ipairs(tears) do util.PrecacheSound(s) end
util.PrecacheModel("models/fractured/waist_legs.mdl")
util.PrecacheModel("models/fractured/waist_top.mdl")

local first = {
	"My legs. Where are my legs?!", "I'm in two pieces. Oh god, I'm in two pieces!",
	"There's nothing below my waist!", "I got ripped in half. I got ripped in half!",
	"No. No no no. That's the rest of me over there.",
}
local later = {
	"I can feel my guts dragging...", "Somebody... push it back in...", "I can still feel my legs. They're not there.",
	"It's getting so cold...", "Don't let me look at it...", "I'm still awake. Why am I still awake?",
}
local strain = {
	"They're pulling me apart!", "My back! Stop, my back's going to go!", "Stop pulling! Stop!",
}

local watched = hg.RipWatched or {}
hg.RipWatched = watched

local function PhysOf(rag, name)
	local bone = rag:LookupBone(name)
	if not bone then return end
	local num = rag:TranslateBoneToPhysBone(bone)
	if not num or num < 0 then return end
	local phys = rag:GetPhysicsObjectNum(num)
	if IsValid(phys) then return phys, num, bone end
end

local function OwnerOf(rag)
	local ply = rag.ply
	if IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == rag then return ply end
end

function hg.RipWatch(rag)
	if not IsValid(rag) or rag:GetClass() ~= "prop_ragdoll" or watched[rag] then return end
	local top, topNum = PhysOf(rag, "ValveBiped.Bip01_Spine2")
	local low, lowNum = PhysOf(rag, "ValveBiped.Bip01_Pelvis")
	if not top or not low or topNum == lowNum then return end
	local pos, ang = WorldToLocal(low:GetPos(), low:GetAngles(), top:GetPos(), top:GetAngles())
	local isLow = {}
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		isLow[i] = LOW[rag:GetBoneName(rag:TranslatePhysBoneToBone(i))] or false
	end
	watched[rag] = {
		top = topNum, low = lowNum, rest = math.Clamp(pos:Length(), 6, 24), pos = pos, ang = ang,
		isLow = isLow, born = CurTime(), pulls = {}, load = 0, said = 0,
	}
	return watched[rag]
end

function hg.BodyPull(rag, num, dir, effort, who)
	local w = watched[rag]
	if not w then return end
	w.pulls[who] = { num, dir, effort, CurTime() }
end

-- ---------------------------------------------------------------------------
-- coming apart
-- ---------------------------------------------------------------------------

local function Look(from, to)
	to:SetSkin(from:GetSkin() or 0)
	to:SetColor(from:GetColor())
	to:SetMaterial(from:GetMaterial() or "")
	for i = 0, from:GetNumBodyGroups() - 1 do to:SetBodygroup(i, from:GetBodygroup(i)) end
	for i = 0, math.min(#(from:GetMaterials() or {}), 32) - 1 do to:SetSubMaterial(i, from:GetSubMaterial(i) or "") end
	to:SetNWString("PlayerName", from:GetNWString("PlayerName", ""))
	to:SetNWVector("PlayerColor", from:GetNWVector("PlayerColor", vector_origin))
	for _, k in ipairs({ "main", "pants", "boots", "gloves" }) do
		local v = from:GetNWString("Colthes" .. k, "")
		if v ~= "" then to:SetNWString("Colthes" .. k, v) end
	end
	to:SetNetVar("Accessories", "none")
end

-- the body that is kept: everything below the belly goes. What is left of the hips has no weight and
-- hits nothing, it only keeps the bones of the belly where they belong.
local function KeepTop(rag, w)
	for _, side in ipairs({ "L", "R" }) do
		local _, num, bone = PhysOf(rag, "ValveBiped.Bip01_" .. side .. "_Thigh")
		if num then Gib_RemoveBone(rag, bone, num) end
	end
	local top, low = rag:GetPhysicsObjectNum(w.top), rag:GetPhysicsObjectNum(w.low)
	if IsValid(top) and IsValid(low) then
		local pos, ang = LocalToWorld(w.pos, w.ang, top:GetPos(), top:GetAngles())
		low:EnableCollisions(false)
		low:SetMass(1)
		low:SetPos(pos)
		low:SetAngles(ang)
		low:SetVelocity(top:GetVelocity())
		constraint.Weld(rag, rag, w.low, w.top, 0, true, false)
	end
	rag:SetNWBool("hgTorsoSevered", true)
	rag.hgRipped = true
end

local function MakeLegs(rag, w)
	local legs = ents.Create("prop_ragdoll")
	if not IsValid(legs) then return end
	legs:SetModel(rag:GetModel())
	legs:SetPos(rag:GetPos())
	legs:SetAngles(rag:GetAngles())
	legs:Spawn()
	legs:Activate()
	legs:SetCollisionGroup(rag:GetCollisionGroup())
	Look(rag, legs)
	for i = 0, math.min(rag:GetPhysicsObjectCount(), legs:GetPhysicsObjectCount()) - 1 do
		local a, b = rag:GetPhysicsObjectNum(i), legs:GetPhysicsObjectNum(i)
		if IsValid(a) and IsValid(b) then
			b:SetMass(a:GetMass())
			b:SetPos(a:GetPos())
			b:SetAngles(a:GetAngles())
			b:SetVelocity(a:GetVelocity())
			b:Wake()
		end
	end
	for _, limb in ipairs({ "lleg", "rleg" }) do
		if rag:GetNWBool("HG_Amputated_" .. limb, false) then
			local _, num, bone = PhysOf(legs, limb == "lleg" and "ValveBiped.Bip01_L_Calf" or "ValveBiped.Bip01_R_Calf")
			if num then Gib_RemoveBone(legs, bone, num) end
		end
	end
	local _, num, bone = PhysOf(legs, "ValveBiped.Bip01_Spine2")
	if num then Gib_RemoveBone(legs, bone, num) end
	legs:SetNWBool("hgTorsoLower", true)
	legs.hgRipped = true

	-- fresh out of each other: they may not push until they are apart
	local nc = constraint.NoCollide(rag, legs, w.top, w.low)
	if IsValid(nc) then SafeRemoveEntityDelayed(nc, 1.5) end
	if zb and zb.CROUND and zb.CROUND ~= "hmcd" or engine.ActiveGamemode() == "sandbox" then SafeRemoveEntityDelayed(legs, hg.QuickBodies and hg.QuickBodies() or 180) end
	return legs
end

-- ---------------------------------------------------------------------------
-- what still holds the halves together: a few feet of gut (drawn by gib/cl_guts.lua). It is slack at
-- first, then it drags the other half along, and it tears when it is stretched too far or too long
-- ---------------------------------------------------------------------------
local LINK_SLACK, LINK_MAX, LINK_TIME = 44, 98, 5
local linked = {}
local function Unlink(rag, torn)
	local k = linked[rag]
	linked[rag] = nil
	if not k then return end
	if IsValid(k.spring) then k.spring:Remove() end
	if not IsValid(rag) then return end
	rag:SetNWEntity("hgLegs", NULL)
	rag:SetNWBool("hgLinkCut", true)
	if not torn then return end
	rag:EmitSound(tears[math.random(2, 4)], 80, math.random(92, 108), 0.9)
	local ply = OwnerOf(rag)
	if ply and ply.organism and not ply.organism.otrub then
		ply.organism.painadd = math.min((ply.organism.painadd or 0) + 25, 150)
		if ply.Notify then ply:Notify(k.said and "It tore. Oh god, it tore off." or "Something inside me just tore loose.", 3, "hg_rip_link", 0, nil, Color(255, 90, 80)) end
	end
end

local function Link(rag, legs, w)
	local top, low = rag:GetPhysicsObjectNum(w.top), legs:GetPhysicsObjectNum(w.low)
	if not IsValid(top) or not IsValid(low) then return end
	rag:SetNWBool("hgLinkCut", false)
	rag:SetNWEntity("hgLegs", legs)
	local spring = constraint.Elastic(rag, legs, w.top, w.low, vector_origin, vector_origin, 420, 24, 0, "", 0, true)
	if IsValid(spring) then spring:Fire("SetSpringLength", LINK_SLACK) end
	linked[rag] = { legs = legs, spring = spring, top = w.top, low = w.low, at = CurTime(), worn = 0 }
end

timer.Create("hg_rip_link", 0.2, 0, function()
	for rag, k in pairs(linked) do
		if not IsValid(rag) or not IsValid(k.legs) then Unlink(rag) continue end
		local a, b = rag:GetPhysicsObjectNum(k.top), k.legs:GetPhysicsObjectNum(k.low)
		if not IsValid(a) or not IsValid(b) then Unlink(rag) continue end
		local d = a:GetPos():Distance(b:GetPos())
		if d > LINK_SLACK + 8 then
			k.worn = k.worn + 0.2 * (d - LINK_SLACK) / 26
			if k.worn > LINK_TIME * 0.45 and not k.said then
				k.said = true
				rag:EmitSound(tears[math.random(2, 4)], 66, math.random(70, 82), 0.45)
				local ply = OwnerOf(rag)
				if ply and ply.organism and not ply.organism.otrub and ply.Notify then ply:Notify("I'm still hanging on to my legs. It's pulling...", 2.5, "hg_rip_link", 0, nil, Color(255, 120, 100)) end
			end
		end
		if d > LINK_MAX or k.worn > LINK_TIME then Unlink(rag, true) end
	end
end)

-- whoever had hold of the legs now holds only the legs
local function HandOver(rag, legs, w)
	for _, ply in player.Iterator() do
		local hands = ply:GetActiveWeapon()
		if IsValid(hands) and hands.SetCarrying and hands.CarryEnt == rag and w.isLow[hands.CarryBone or -1] then
			local num, dist, at = hands.CarryBone, hands.CarryDist or 40, hands.CarryPos
			local phys = legs:GetPhysicsObjectNum(num)
			hands:SetCarrying()
			if IsValid(phys) then
				local pos = at and LocalToWorld(at, angle_zero, phys:GetPos(), phys:GetAngles()) or phys:GetPos()
				hands:SetCarrying(legs, num, pos, dist / 0.7)
			end
		end
	end
	local held = heldents and heldents[rag:EntIndex()]
	if held and IsValid(held[2]) and w.isLow[held[5] or -1] and hg.SetCarryEnt2 then
		local ply, num, at = held[2], held[5], held[6]
		hg.SetCarryEnt2(ply)
		heldents[rag:EntIndex()] = nil
		local phys = legs:GetPhysicsObjectNum(num)
		if IsValid(phys) then
			hg.SetCarryEnt2(ply, legs, legs:TranslatePhysBoneToBone(num), phys:GetMass(), at or vector_origin)
		end
	end
end

local function Gore(rag, legs, pos, force)
	local up = Vector(0, 0, 1)
	if SpawnMeatGore then SpawnMeatGore(rag, pos, 10, VectorRand(-250, 250), 1.1) end
	if hg.SpawnNuggets then hg.SpawnNuggets(rag, pos, 14, up, 1) end
	if hg.SpawnBloodCloud then
		for i = 1, 3 do hg.SpawnBloodCloud(pos + VectorRand(-6, 6), (VectorRand() + up * 0.6):GetNormalized()) end
	end
	local tr = util.TraceLine({ start = pos, endpos = pos - up * 120, mask = MASK_SOLID_BRUSHONLY })
	if tr.Hit then
		for i = 1, 4 do
			local p = tr.HitPos + Vector(math.Rand(-22, 22), math.Rand(-22, 22), 0)
			util.Decal("Blood", p + up * 6, p - up * 6)
		end
	end
	rag:EmitSound(tears[1], 90, 82, 1)
	rag:EmitSound(tears[math.random(2, 4)], 88, math.random(85, 98), 1, CHAN_BODY)
	rag:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 88, math.random(80, 95), 1, CHAN_ITEM)

	-- both ends keep pumping for a while
	local name = "hg_rip_drip" .. rag:EntIndex() .. "_" .. (IsValid(legs) and legs:EntIndex() or 0)
	timer.Create(name, 0.16, 34, function()
		local left = timer.RepsLeft(name) or 0
		for _, e in ipairs({ rag, legs }) do
			if not IsValid(e) then continue end
			local spine = e:LookupBone("ValveBiped.Bip01_Spine1")
			local p = spine and e:GetBonePosition(spine)
			if not p or math.random(34) > left + 8 then continue end
			local fx = EffectData()
			fx:SetOrigin(p)
			fx:SetNormal((VectorRand() + up * 0.4):GetNormalized())
			fx:SetScale(0.4 + left / 34)
			fx:SetMagnitude(1)
			util.Effect("BloodImpact", fx, true, true)
		end
	end)
end

local function Hurt(ply, rag)
	local org = ply.organism
	if not org then return end
	org.torsoamputated = true
	org.llegamputated = true
	org.rlegamputated = true
	org.needfake = true
	org.painadd = math.min((org.painadd or 0) + 80, 150)
	org.shock = math.max(org.shock or 0, 18)
	org.internalBleed = (org.internalBleed or 0) + 20
	org.blood = math.max((org.blood or 5000) - 300, 0)

	local keep = {}
	for _, wound in pairs(org.arterialwounds or {}) do
		local name = tostring(wound[7])
		if not name:find("leg", 1, true) and not name:find("fibular", 1, true) then keep[#keep + 1] = wound end
	end
	keep[#keep + 1] = { 18, Vector(0, 0, 0), Angle(), "ValveBiped.Bip01_Spine1", CurTime(), Vector(-150, 0, 0), "waistartery" }
	keep[#keep + 1] = { 14, Vector(0, 0, 0), Angle(), "ValveBiped.Bip01_Spine1", CurTime(), Vector(-90, 60, 0), "waistartery2" }
	org.arterialwounds = keep
	ply:SetNetVar("arterialwounds", keep)
	if hg.organism.AddWoundManual then
		for i = 1, 4 do hg.organism.AddWoundManual(ply, 60, VectorRand(-2, 2), AngleRand(-12, 12), "ValveBiped.Bip01_Spine1", CurTime() + math.Rand(0, 1)) end
	end
	if ply.AddNaturalAdrenaline then ply:AddNaturalAdrenaline(3.5) end

	net.Start("organism_send")
	net.WriteTable({ owner = ply, torsoamputated = true, llegamputated = true, rlegamputated = true })
	net.WriteBool(true)
	net.WriteBool(false)
	net.WriteBool(false)
	net.WriteBool(true)
	net.Broadcast()

	ply:SetNWBool("hgTorsoSevered", true)
	if ply.Notify and not org.otrub then ply:Notify(first[math.random(#first)], 4, "hg_rip", 0, nil, Color(255, 80, 70)) end

	local name = "hg_rip_talk" .. ply:EntIndex()
	timer.Create(name, 6, 8, function()
		if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("hgTorsoSevered", false) then timer.Remove(name) return end
		if ply.organism and not ply.organism.otrub and ply.Notify then
			ply:Notify(later[math.random(#later)], 3, "hg_rip_later", 0, nil, Color(255, 105, 95))
		end
	end)
end

-- body: a player (standing or down), somebody's ragdoll or a corpse
function hg.RipBody(body, force, attacker)
	if not IsValid(body) then return false end
	if body:IsPlayer() then
		if not body:Alive() then return false end
		if not IsValid(body.FakeRagdoll) then hg.Fake(body, nil, nil, true) end
		body = body.FakeRagdoll
		if not IsValid(body) then return false end
	end
	if body:GetClass() ~= "prop_ragdoll" or body.hgRipped then return false end
	local w = watched[body] or hg.RipWatch(body)
	if not w or not Gib_RemoveBone then return false end
	local top, low = body:GetPhysicsObjectNum(w.top), body:GetPhysicsObjectNum(w.low)
	if not IsValid(top) or not IsValid(low) then return false end

	local ply = OwnerOf(body)
	if ply and ply.organism and ply.organism.superfighter then return false end
	local mid = (top:GetPos() + low:GetPos()) * 0.5

	-- somebody did this: it counts as theirs
	if IsValid(attacker) and attacker:IsPlayer() and attacker ~= ply and ply then
		local dmg = DamageInfo()
		dmg:SetDamage(40)
		dmg:SetDamageType(DMG_CLUB)
		dmg:SetAttacker(attacker)
		dmg:SetInflictor(attacker)
		dmg:SetDamagePosition(mid)
		dmg:SetDamageForce(vector_up)
		body:TakeDamageInfo(dmg)
		if not IsValid(body) or body.hgRipped then return false end
	end

	local legs = MakeLegs(body, w)
	if IsValid(legs) then HandOver(body, legs, w) end
	KeepTop(body, w)
	if IsValid(legs) then Link(body, legs, w) end
	watched[body] = nil
	body.hgLegs = legs

	local apart = (top:GetPos() - low:GetPos()):GetNormalized()
	local shove = force and force:Length() > 1 and math.Clamp(force:Length() * 0.012, 60, 400) or 70
	top:SetVelocity(top:GetVelocity() + apart * shove + vector_up * 30)
	if IsValid(legs) then
		local hip = legs:GetPhysicsObjectNum(w.low)
		if IsValid(hip) then hip:SetVelocity(hip:GetVelocity() - apart * shove * 0.6) end
	end

	Gore(body, legs, mid, force)
	net.Start("hg_rip")
	net.WriteEntity(body)
	net.WriteEntity(IsValid(legs) and legs or NULL)
	net.Broadcast()

	if ply then
		ply.hgLegs = legs
		Hurt(ply, body)
	end
	hook.Run("HG_RippedInHalf", ply, body, legs, attacker)
	return true
end
hg.AmputateTorso = hg.RipBody

-- ---------------------------------------------------------------------------
-- watching
-- ---------------------------------------------------------------------------

local function Creak(rag, w, ply)
	local step = w.load > 0.7 and 3 or w.load > 0.4 and 2 or w.load > 0.15 and 1 or 0
	if step <= w.said then
		if step == 0 then w.said = 0 end
		return
	end
	w.said = step
	rag:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 66 + step * 4, math.random(70, 85), 0.3 + step * 0.2)
	if step > 1 then rag:EmitSound(tears[math.random(2, 4)], 70, math.random(60, 75), 0.35) end
	if ply and ply.organism and not ply.organism.otrub then
		ply.organism.painadd = math.min((ply.organism.painadd or 0) + 8 * step, 150)
		if ply.Notify then ply:Notify(strain[step], 2, "hg_rip_strain", 0, nil, Color(255, 120, 100)) end
	end
end

hook.Add("Tick", "hg_rip", function()
	if not hg_rip:GetBool() then return end
	local now, dt = CurTime(), engine.TickInterval()
	local hold = hg_rip_strength:GetFloat()
	for rag, w in pairs(watched) do
		if not IsValid(rag) or rag.hgRipped then watched[rag] = nil continue end
		local top, low = rag:GetPhysicsObjectNum(w.top), rag:GetPhysicsObjectNum(w.low)
		if not IsValid(top) or not IsValid(low) then watched[rag] = nil continue end
		if now - w.born < 0.7 or (top:IsAsleep() and low:IsAsleep()) or IsValid(rag:GetParent()) then w.over = 0 continue end

		local axis = top:GetPos() - low:GetPos()
		local len = axis:Length()
		if len > 0.1 then axis:Mul(1 / len) end
		local add, who = 0, nil

		-- hands on both ends
		if next(w.pulls) then
			local up, down = 0, 0
			for ply, p in pairs(w.pulls) do
				if now - p[4] > 0.15 or not IsValid(ply) then w.pulls[ply] = nil continue end
				local d = p[2]:Dot(axis) * p[3]
				if w.isLow[p[1]] then down = down - d else up = up + d end
				if not who or ply == rag:GetPhysicsAttacker(5) then who = ply end
			end
			local pull = math.min(up, down)
			w.pull = pull
			if pull > PULL_FREE then add = add + (pull - PULL_FREE) / (1 - PULL_FREE) / PULL_TIME * dt end
		else
			w.pull = 0
		end

		-- the backbone itself
		local over = len / w.rest - 1
		if over > STRETCH_FREE * hold then
			w.over = (w.over or 0) + 1
			if over > STRETCH_NOW * hold and w.over > 1 then add = 1000
			elseif w.over > 2 then add = add + (over - STRETCH_FREE) * 6 * dt end
		else
			w.over = 0
		end

		-- squeezed
		local a, b = top:GetStress(), low:GetStress()
		local squeeze = math.max(a or 0, b or 0)
		if squeeze > SQUEEZE_FREE * hold then add = add + (squeeze - SQUEEZE_FREE * hold) / SQUEEZE_TIME * 8 * dt end

		if hg_rip_debug:GetBool() then
			w.max1, w.max2 = math.max(w.max1 or 0, over), math.max(w.max2 or 0, squeeze)
			if (w.told or 0) < now then
				w.told = now + 0.25
				print(string.format("[rip] %s load %.2f pull %.2f stretch %.2f (max %.2f) squeeze %.0f (max %.0f)", rag:EntIndex(), w.load, w.pull or 0, over, w.max1, squeeze, w.max2))
			end
		end

		w.load = add > 0 and w.load + add / hold or math.max(w.load - dt * 0.4, 0)
		if w.load > 0.15 or w.said > 0 then
			local ply = OwnerOf(rag)
			if w.load >= 1 then
				local by = who or rag:GetPhysicsAttacker(5)
				hg.RipBody(rag, axis * math.max(top:GetVelocity():Distance(low:GetVelocity()), 80) * 60, IsValid(by) and by or nil)
			else
				Creak(rag, w, ply)
			end
		end
	end
end)

hook.Add("Ragdoll_Create", "hg_rip", function(ply, rag)
	if not IsValid(rag) then return end
	-- already in two: a new body for them is only the top half
	if IsValid(ply) and ply.organism and ply.organism.torsoamputated then
		local w = hg.RipWatch(rag)
		if w and not rag.hgRipped then KeepTop(rag, w) end
		watched[rag] = nil
		return
	end
	if not rag.hgRipped then hg.RipWatch(rag) end
end)

hook.Add("CreateEntityRagdoll", "hg_rip", function(ent, rag)
	if IsValid(ent) and ent:IsNPC() then hg.RipWatch(rag) end
end)

hook.Add("EntityRemoved", "hg_rip", function(ent) watched[ent] = nil end)

hook.Add("Should Fake Up", "hg_rip", function(ply)
	if IsValid(ply) and ply.organism and ply.organism.torsoamputated then return false end
end)

hook.Add("Player Spawn", "hg_rip", function(ply)
	timer.Remove("hg_rip_talk" .. ply:EntIndex())
	if ply:GetNWBool("hgTorsoSevered", false) then ply:SetNWBool("hgTorsoSevered", false) end
	ply.hgLegs = nil
end)

concommand.Add("rip_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[1] == "aim" and IsValid(ply) then target = ply:GetEyeTrace().Entity end
	if args[1] == "me" or not args[1] or args[1] == "aim" then
		local ok = hg.RipBody(target, VectorRand() * 9000)
		if IsValid(ply) then ply:ChatPrint(ok and "Ripped in half." or "Nothing there to rip. rip_test [me|aim]") end
	end
end)