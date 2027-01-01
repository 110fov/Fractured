hg = hg or {}
hg.organism = hg.organism or {}
hg.organism.fake_spine1 = 1
hg.organism.fake_spine2 = 1
hg.organism.fake_spine3 = 0.5
hg.organism.fake_legs = 1
hg.organism.input_list = hg.organism.input_list or {}

local vecZero, angZero = Vector(), Angle()
local hook_Run = hook.Run
local input_list = hg.organism.input_list
local head_otrub_min_damage = 0.05
local head_otrub_chance_mul = 1.25
local head_otrub_max_chance = 0.35
-- fractured: a head bump used to cost all consciousness, however light it was.
-- Now a short fall costs about a third, only a hard one knocks out.
local head_consciousness_mul = 3
local head_otrub_consciousness_cap = 0.04
local instant_pain_shock_scale = 0.75
local gib_damage = 100 -- fractured: as before the new organism, see "dmgstack" below
local blastLimbs = {"lleg", "rleg", "larm", "rarm"}
local player_stomach_gib_threshold = 480
local full_body_blast_gib_threshold = 3500
local full_body_blast_damage_threshold = 1000
local full_body_physics_speed_threshold = 2800
local full_body_physics_damage_threshold = 3000
local blast_gib_damage_mul = 700
local melee_gib_damage_mul = 0.35
local ragdoll_fall_skull_damage_mul = 1.2
local ragdoll_fall_jaw_damage_mul = 0.45
local ragdoll_fall_skull_break_blood_mul = 1.15
local body_part_health = {
	[HITGROUP_STOMACH] = player_stomach_gib_threshold,
}
local body_part_heal = {
	[HITGROUP_STOMACH] = 1,
}

local function Trace_Bullet(box, hit, ricochet, org, organs, dmg, dmgInfo, dir)
	dmg = dmgInfo:GetDamage() / 25
	local organ = box[6] and organs[box[6]][box[7]]
	if not organ then return 0 end
	local name = organ[1]
	if not name then return 0 end
	if org.superfighter and not (string.find(name,"vest") or string.find(name,"helmet")) then return 0 end
	if name == "stomach" or name == "intestines" then
		org.lastGibHitGroup = HITGROUP_STOMACH
		org.lastGibHitTime = CurTime()
	end
	local bone = organ[2] or 0
	local func = input_list[name]
	local hook_info = {
		restricted = false,
		dmg = dmg,
	}
	
	hook_Run("PreTraceOrganBulletDamage", org, bone, dmg, dmgInfo, box, dir, hit, ricochet, organ, hook_info)
	
	dmg = hook_info.dmg
	
	if func and !hook_info.restricted then
		return func(org, bone, dmg, dmgInfo, box[6], dir, hit, ricochet)
	else
		return 0
	end
end

local function Trace_Blast(box, amt, org, organs, dmg, dmgInfo)
	dmg = dmgInfo:GetDamage() / 25
	local organ = box[6] and organs[box[6]][box[7]]
	if not organ then return 0 end
	local name = organ[1]
	if not name then return 0 end
	if org.superfighter and not (string.find(name,"vest") or string.find(name,"helmet")) then return 0 end
	local bone = organ[2] or 0
	local func = input_list[name]

	local amount = amt * dmg
	
	if func then return func(org, 1, amount, dmgInfo, box[6], vector_origin, true, false) end
end

local dir = Vector(0, 0, 0)
local CurTime = CurTime
local angZero = Angle(0, 0, 0)

local function DamageBodyPart(org, hitgroup, damage, maxHealth)
	maxHealth = maxHealth or body_part_health[hitgroup]
	if not maxHealth then return end

	org.gibhealth = org.gibhealth or {}
	org.gibhealth[hitgroup] = org.gibhealth[hitgroup] or {maxHealth, CurTime()}

	local health = org.gibhealth[hitgroup]
	local curtime = CurTime()
	health[1] = math.min((health[1] or maxHealth) + (curtime - (health[2] or curtime)) * body_part_heal[hitgroup], maxHealth)
	health[1] = math.max(health[1] - damage, 0)
	health[2] = curtime

	return maxHealth - health[1]
end

local RagdollDamageBoneMul = {
	[HITGROUP_LEFTLEG] = 0.25,
	[HITGROUP_RIGHTLEG] = 0.25,
	[HITGROUP_GENERIC] = 1,
	[HITGROUP_LEFTARM] = 0.25,
	[HITGROUP_RIGHTARM] = 0.25,
	[HITGROUP_CHEST] = 1,
	[HITGROUP_STOMACH] = 1,
	[HITGROUP_HEAD] = 0.1
}

local RagdollForceBoneMul = {
	[HITGROUP_LEFTLEG] = 0.5,
	[HITGROUP_RIGHTLEG] = 0.5,
	[HITGROUP_GENERIC] = 1,
	[HITGROUP_LEFTARM] = 0.5,
	[HITGROUP_RIGHTARM] = 0.5,
	[HITGROUP_CHEST] = 1,
	[HITGROUP_STOMACH] = 1,
	[HITGROUP_HEAD] = 0.5
}

local bonetohitgroup = {
	["ValveBiped.Bip01_Head1"] = HITGROUP_HEAD,
	["ValveBiped.Bip01_L_UpperArm"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_L_Forearm"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_L_Hand"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_R_UpperArm"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_R_Forearm"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_R_Hand"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_Pelvis"] = HITGROUP_STOMACH,
	["ValveBiped.Bip01_Spine2"] = HITGROUP_CHEST,
	["ValveBiped.Bip01_Spine1"] = HITGROUP_STOMACH,
	["ValveBiped.Bip01_Spine4"] = HITGROUP_CHEST,
	["ValveBiped.Bip01_Spine"] = HITGROUP_STOMACH,
	["ValveBiped.Bip01_L_Thigh"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_L_Calf"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_L_Foot"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_R_Thigh"] = HITGROUP_RIGHTLEG,
	["ValveBiped.Bip01_R_Calf"] = HITGROUP_RIGHTLEG,
	["ValveBiped.Bip01_R_Foot"] = HITGROUP_RIGHTLEG
}

local stomachFallbackBones = {
	"ValveBiped.Bip01_Spine1",
	"ValveBiped.Bip01_Spine",
	"ValveBiped.Bip01_Pelvis",
}

local stomachFallbackPhys = {
	0,
	1,
}

local function getDamageHitgroup(ent, bone, dmgPos)
	local bonename = ent:GetBoneName(ent:TranslatePhysBoneToBone(bone or 0))
	local hitgroup = bonetohitgroup[bonename] or 0
	if not ent:IsRagdoll() then return hitgroup, bonename end
	if hitgroup ~= 0 then return hitgroup, bonename end

	for i, physNum in ipairs(stomachFallbackPhys) do
		local realPhysNum = hg.realPhysNum and hg.realPhysNum(ent, physNum) or physNum
		local phys = ent:GetPhysicsObjectNum(realPhysNum)
		if IsValid(phys) and dmgPos:DistToSqr(phys:GetPos()) < 1225 then return HITGROUP_STOMACH, "ValveBiped.Bip01_Pelvis" end
	end

	for i, name in ipairs(stomachFallbackBones) do
		local fallbackBone = ent:LookupBone(name)
		local pos = fallbackBone and ent:GetBonePosition(fallbackBone)
		if pos and dmgPos:DistToSqr(pos) < 625 then return HITGROUP_STOMACH, name end
	end

	return hitgroup, bonename
end

local gibbedHeadForceBones = {
	"ValveBiped.Bip01_Neck1",
	"ValveBiped.Bip01_Spine4",
	"ValveBiped.Bip01_Spine2"
}

local function getGibbedHeadForcePhys(ent, bone)
	if not ent.headexploded or bone ~= ent:LookupBone("ValveBiped.Bip01_Head1") then return bone end
	for i, name in ipairs(gibbedHeadForceBones) do
		local newBone = ent:LookupBone(name)
		if newBone then return ent:TranslateBoneToPhysBone(newBone) end
	end
	return bone
end

local hitgrouptolimb = {
	[HITGROUP_LEFTLEG] = "lleg",
	[HITGROUP_RIGHTLEG] = "rleg",
	[HITGROUP_LEFTARM] = "larm",
	[HITGROUP_RIGHTARM] = "rarm",
}

hg.bonetohitgroup = bonetohitgroup

hg.amputeetable = {
	--["ValveBiped.Bip01_L_UpperArm"] = "larm",
	["ValveBiped.Bip01_L_Forearm"] = "larm",
	["ValveBiped.Bip01_L_Hand"] = "larm",
	--["ValveBiped.Bip01_R_UpperArm"] = "rarm",
	["ValveBiped.Bip01_R_Forearm"] = "rarm",
	["ValveBiped.Bip01_R_Hand"] = "rarm",
	--["ValveBiped.Bip01_L_Thigh"] = "lleg",
	["ValveBiped.Bip01_L_Calf"] = "lleg",
	["ValveBiped.Bip01_L_Foot"] = "lleg",
	--["ValveBiped.Bip01_R_Thigh"] = "rleg",
	["ValveBiped.Bip01_R_Calf"] = "rleg",
	["ValveBiped.Bip01_R_Foot"] = "rleg"
}

local hitgrouptobone = {}
for bon,hitgroup in pairs(bonetohitgroup) do
	hitgrouptobone[hitgroup] = hitgrouptobone[hitgroup] or {}
	table.insert(hitgrouptobone[hitgroup],bon)
end

hg.DeathCam = false

function hg.organism.GasDamage(org, dmg, dmgInfo)
	hg.organism.input_list.lungsR(org, 1, dmg / 10, dmgInfo)
	hg.organism.input_list.lungsL(org, 1, dmg / 10, dmgInfo)
	hg.organism.input_list.trachea(org, 1, dmg / 10, dmgInfo)

end

function hg.organism.RadDamage(org, dmg, dmgInfo)
	hg.organism.GasDamage(org, dmg, dmgInfo)

	hg.organism.input_list.liver(org,nil,dmg / 20,dmgInfo)
	hg.organism.input_list.stomach(org,nil,dmg / 20,dmgInfo)
	hg.organism.input_list.intestines(org,nil,dmg / 20,dmgInfo)
end

local limbs = {
	["lleg"] = "ValveBiped.Bip01_L_Calf",
	["rleg"] = "ValveBiped.Bip01_R_Calf",
	["larm"] = "ValveBiped.Bip01_L_Forearm",
	["rarm"] = "ValveBiped.Bip01_R_Forearm",
}

local function getHeadImpactPos(ent, fallback)
	local headBone = ent:LookupBone("ValveBiped.Bip01_Head1")
	if headBone then
		local matrix = ent:GetBoneMatrix(headBone)
		if matrix then return matrix:GetTranslation() end
		local pos = ent:GetBonePosition(headBone)
		if pos and pos ~= ent:GetPos() then return pos end
	end

	return fallback
end

-- fractured: the zombie_head_explode files are not in the content addons
local sounds = {
	Sound("bones/bone1.mp3"), Sound("bones/bone2.mp3"), Sound("bones/bone3.mp3"), Sound("bones/bone4.mp3"),
	Sound("bones/bone5.mp3"), Sound("bones/bone6.mp3"), Sound("bones/bone7.mp3"), Sound("bones/bone8.mp3")
}

-- fractured: the client organism table can be stale on a corpse, so the stump
-- visuals read these flags instead
local function MarkAmputated(target, limb, code)
	if not IsValid(target) then return end
	target:SetNWInt("HG_Stump_" .. limb, code or 0)
	target:SetNWBool("HG_Amputated_" .. limb, true)
	if limb == "lleg" or limb == "rleg" then target:SetNWBool("HG_LegAmputated_" .. limb, true) end
end

-- fractured: meat, nuggets, blood cloud and the severed limb itself
local function StumpGore(ent, limb, pos, cut, bare)
	SpawnMeatGore(ent, pos, cut and math.random(2, 3) or math.random(6, 8))

	local out = pos - ent:WorldSpaceCenter()
	out = out:LengthSqr() > 0.01 and out:GetNormalized() or Vector(0, 0, 1)
	if hg.SpawnNuggets then hg.SpawnNuggets(ent, pos, cut and math.random(4, 6) or math.random(8, 12), out, 0.8) end

	for i = 1, 3 do
		local fx = EffectData()
		fx:SetOrigin(pos + out * (i * 3))
		fx:SetNormal((out + VectorRand(-0.3, 0.3)):GetNormalized())
		fx:SetScale(math.Rand(0.8, 1.5))
		fx:SetMagnitude(1)
		util.Effect("BloodImpact", fx, true, true)
	end

	if hg.SpawnBloodCloud then
		hg.SpawnBloodCloud(pos + VectorRand(-4, 4), Vector(out.x, out.y, math.max(out.z, 0) + 0.5):GetNormalized())
	end
	-- (cut further up, the forearm or the lower leg still falls in one piece)
	hg.LastLimbGib = not bare and hg.SpawnLimbGib and hg.SpawnLimbGib(ent, limb, pos, cut) or nil
end

-- A blade does not take a limb off by luck: it is chopped off, and every blow at the same joint counts.
-- The hand goes first, then the elbow, the knee, the shoulder and the thigh. Long blades and axes are
-- made for it, a small knife takes for ever. Swinging into the blow and drawing back for it helps
-- (melee_combat/sh_heavy_swing.lua, V.Momentum)
local CHOP = { hand = 34, foot = 58, elbow = 74, knee = 108, shoulder = 128, thigh = 176 }
local ODDS = { hand = 80, foot = 55, elbow = 48, knee = 30, shoulder = 24, thigh = 13 } -- a full charged one goes through at once
local JOINTS = {}
for _, s in ipairs({ "L", "R" }) do
	local k, B = string.lower(s), "ValveBiped.Bip01_"
	JOINTS[k .. "arm"] = { { B .. s .. "_Hand", "hand", k .. "hand" }, { B .. s .. "_Forearm", "elbow", k .. "arm" }, { B .. s .. "_UpperArm", "shoulder", k .. "shoulder" } }
	JOINTS[k .. "leg"] = { { B .. s .. "_Foot", "foot", k .. "foot" }, { B .. s .. "_Calf", "knee", k .. "leg" }, { B .. s .. "_Thigh", "thigh", k .. "thigh" } }
end
-- the joint a blow landed nearest to
function hg.NearJoint(ent, org, limb, pos)
	local best, off
	for i, j in ipairs(JOINTS[limb] or {}) do
		local b = ent:LookupBone(j[1])
		local m = b and ent:GetBoneMatrix(b)
		local at = m and m:GetTranslation()
		local gone = org[limb .. "amputated"] and (i == 1 or i == 2 and not org[limb .. "cut"] or i == 3 and org[limb .. "high"])
		if at and not gone then
			-- (the top one is meant half way down the bone)
			if i == 3 then at = at + m:GetForward() * 5 end
			local d = at:DistToSqr(pos)
			-- the hand is a big thing to hit, all of it counts
			if i == 1 then d = math.max(math.sqrt(d) - 3, 0) ^ 2 end
			if not off or d < off then best, off = j, d end
		end
	end
	return best
end
function hg.ChopLimb(ent, org, limb, dmg, wep, pos)
	if dmg < 1 or not IsValid(wep) or not (wep.Base == "weapon_melee" or wep.ismelee2 or wep.ismelee) then return end
	local j = hg.NearJoint(ent, org, limb, pos)
	if not j then return end
	local sword = wep.HeavyGeo and wep.HeavyGeo.sword
	local big = sword or hg.IsBlade and hg.IsBlade(wep) or wep.TwoHanded or (wep.weight or 0) >= 1.4
	-- (the point goes in and comes out again)
	if sword and wep.GetSwingDir and wep:GetSwingDir() == 6 then big, sword = false, false end
	local swing, into = wep.hgSwing, wep.hgMomentum or 0
	local frail = hg.FragileBodies and hg.FragileBodies()
	if swing and big and (swing.power or 0) > 0.6 then
		swing.limbRolled = swing.limbRolled or {}
		if not swing.limbRolled[ent] then
			swing.limbRolled[ent] = true
			if math.random(100) <= ODDS[j[2]] * (sword and 1 or 0.6) * (1 + 0.6 * into) * (frail and 2 or 1) then return j[3] end
		end
	end
	org.limbChop = org.limbChop or {}
	local n = (org.limbChop[j[3]] or 0) + dmg * (big and 1.25 or 0.28) * (1 + 0.5 * into)
	org.limbChop[j[3]] = n
	-- somebody who lies there does not move it out of the way
	local need = CHOP[j[2]] * (org.alive == false and 0.7 or ent:IsRagdoll() and 0.85 or 1.15) * (frail and 0.45 or 1)
	if n >= need then org.limbChop[j[3]] = nil return j[3] end
end
hook.Add("Org Clear", "hg_limb_chop", function(org) org.limbChop, org.neckChop, org.neckRoll, org.hgHandless = nil, nil, nil, nil for _, l in ipairs({ "larm", "rarm", "lleg", "rleg" }) do org[l .. "high"] = false end end)

local ents_Create = ents.Create
-- limb: an arm or a leg, or only its end (lhand, rhand, lfoot, rfoot: sh_limb_cut.lua).
-- how: "cut" (clean) or "blast" (blown apart), otherwise torn off
function hg.organism.AmputateLimb(org, limb, how)
	local cut = hg.LimbOfEnd[limb] ~= nil
	local high = hg.LimbOfHigh[limb] ~= nil
	limb = hg.LimbOfEnd[limb] or hg.LimbOfHigh[limb] or limb
	if org[limb.."amputated"] == nil then return end
	-- gone is gone, but an arm without its hand can still lose the rest, and then what is above the elbow
	local before = org[limb.."amputated"]
	local bare = before and not org[limb.."cut"] -- elbow or knee is gone already: nothing whole left to fall
	if before and (cut or not org[limb.."cut"]) and not (high and not org[limb.."high"]) then return end

	local owner = org.owner
	local ply = owner
	if IsValid(ply) and not ply:IsPlayer() then
		ply = (hg.RagdollOwner and hg.RagdollOwner(ply)) or (IsValid(ply.ply) and ply.ply) or ply:GetNWEntity("ply")
	end
	if org.torsoamputated or (IsValid(ply) and (ply.__hgTorsoPending or ply.__hgTorsoBlastQueued or ply:GetNWBool("hgTorsoSevered", false))) then return end

	local bone = cut and hg.LimbEndBone[limb] or limbs[limb]
	if !bone then return end
	if !IsValid(org.owner) then return end

	local boneIndex = org.owner:LookupBone(bone)
	if !boneIndex then return end

	local len = org.owner:BoneLength(boneIndex)
	local vec = Vector(len * (high and hg.HighKeep[limb] or 1), 0, 0)
	local ang = Angle()
	local parent = org.owner:GetBoneParent(boneIndex)
	local boneup = parent and parent >= 0 and org.owner:GetBoneName(parent) or bone
	
	local wnds = {}

	for i, tbl in pairs(org.arterialwounds) do
		local side = string.sub(limb, 1, 1)
		if tbl[7] != limb.."artery" and tbl[7] != hg.LimbEndBone[limb].."artery" and tbl[7] != side..(string.sub(limb, 2) == "arm" and "wristartery" or "fibularartery") then
			table.insert(wnds, tbl)
		end
	end
	table.insert(wnds, {cut and 6 or 10, vec, ang, boneup, CurTime(), Vector(cut and -70 or -100, 0, 0), bone.."artery"})
	
	org.arterialwounds = wnds
	org.owner:SetNetVar("arterialwounds", wnds)

	org[limb.."amputated"] = true
	org[limb.."cut"] = cut
	org[limb.."high"] = high

	local kind = how == "cut" and (math.random(4) == 1 and 2 or 1) or how == "blast" and (math.random(3) == 1 and 2 or 3) or math.random(2, 3)
	local code = kind + 10 * math.random(0, 11) + (cut and 200 or high and 400 or 0)
	MarkAmputated(org.owner, limb, code)
	MarkAmputated(hg.GetCurrentCharacter(org.owner), limb, code)
	MarkAmputated(org.owner:GetNWEntity("RagdollDeath"), limb, code)
	if hg.PlayArteryCutSound then hg.PlayArteryCutSound(org.owner, org.owner:GetBonePosition(boneIndex) or org.owner:GetPos()) end

	for i = 1, cut and 3 or 5 do
		hg.organism.AddWoundManual(org.owner, cut and 32 or 50, vec + VectorRand(-2, 2) * (cut and 0.5 or 1), ang, boneup, CurTime() + math.Rand(0, 2))
	end

	if cut then
		-- the bone above it is still whole
		org.painadd = (org.painadd or 0) + 42
		org.shock = math.min((org.shock or 0) + 12, 70)
		org.fearadd = (org.fearadd or 0) + 0.5
		if org.owner.AddNaturalAdrenaline then org.owner:AddNaturalAdrenaline(1) end
	else
		local dmgInfo = DamageInfo()
		hg.organism.input_list[limb.."up"](org, 0, 5, dmgInfo)
	end

	org.owner:EmitSound(sounds[math.random(#sounds)], 70, math.random(95, 105), 2)
	
	local ent = hg.GetCurrentCharacter(org.owner)
	local goreBone = IsValid(ent) and ent:LookupBone(bone)
	local gorePos = goreBone and ent:GetBonePosition(goreBone)
	hg.LastLimbGib = nil
	if gorePos then StumpGore(ent, limb, gorePos, cut, bare) end

	hook.Run("OnAmputateLimb", org, ent, limb, cut, high)

	if org.owner:IsNPC() then
		org.shock = 100
	end

	net.Start("organism_send")
	local tbl = {}
	tbl[limb.."amputated"] = true
	tbl[limb.."cut"] = cut
	tbl[limb.."high"] = high
	tbl.owner = org.owner
	net.WriteTable(tbl)
	net.WriteBool(true)
	net.WriteBool(false)
	net.WriteBool(false)
	net.WriteBool(true) // вот эта шняга отвечает за то чтобы оно просто мерджнуло и всё
	net.Broadcast()
end

--hg.organism.AmputateLimb(Entity(2).organism, "rarm")

function hg.organism.AddWound(ent, tr, bone, dmgInfo, dmgPos, dmgBlood, inputHole, outputHole)
	local org = ent.organism
	if org.superfighter then return end
	
	local physBone = bone != -1 and bone or math.random(0, ent:GetPhysicsObjectCount() - 1)
	local bone = ent:TranslatePhysBoneToBone(physBone)
	dmgPos = ent:GetBonePosition(bone)
	inputHole, outputHole = inputHole or {}, outputHole or {}
	
	if bone and dmgBlood > 0 then
		for i = 1, 2 do
			local bonePos, boneAng = ent:GetBonePosition(bone)
			
			if not bonePos then return end

			dmgPos = (i == 1 and inputHole[1] or outputHole[1]) or dmgPos
			
			if i == 2 and not outputHole[1] then continue end
			if i == 1 and not outputHole[1] then dmgBlood = dmgBlood * 2 end

			if dmgInfo:IsDamageType(DMG_BLAST) or (IsValid(dmgInfo:GetAttacker()) and dmgInfo:GetAttacker():IsNPC()) or (ent:IsPlayer() and ent:InVehicle()) then dmgPos = bonePos end

			local localPos, localAng = WorldToLocal(dmgPos + ((i == 1 and 1 or -1) * tr.HitNormal), (i == 1 and -1 or 1) * tr.Normal:Angle(), bonePos, boneAng)
			if #org.wounds < 30 then
				table.insert(org.wounds,{dmgBlood / 2, localPos, localAng, ent:GetBoneName(bone), CurTime(), nil, nil, CurTime()})
			else
				if org.wounds[1] then org.wounds[1][1] = org.wounds[1][1] + dmgBlood / 2 end
			end
			
			table.sort(org.wounds, function(a, b) return a[1] > b[1] end)
			
			if #org.wounds <= 30 then
				local wounds = org.wounds
				timer.Create("WoundsSend"..ent:EntIndex(),0.1,1,function()
					local ent = org.owner
					if IsValid(ent) then
						ent:SetNetVar("wounds", wounds)
						if IsValid(ent.RagdollDeath) then ent.RagdollDeath:SetNetVar("wounds", wounds) end
					end
				end)
			end
		end
	end
end

function hg.organism.AddWoundManual(ent,dmgBlood,localPos,localAng,bone,time)
	local org = ent.organism
	if org.superfighter then return end
	
	if isnumber(bone) then bone = ent:GetBoneName(bone) end

	if #org.wounds < 30 then
		table.insert(org.wounds,{dmgBlood / 2, localPos, localAng, bone, time, nil, nil, CurTime()})
	else
		if org.wounds[1] then org.wounds[1][1] = org.wounds[1][1] + dmgBlood / 2 end
	end
	
	table.sort(org.wounds, function(a, b) return a[1] > b[1] end)

	if #org.wounds <= 30 then
		local wounds = org.wounds
		timer.Create("WoundsSend"..ent:EntIndex(),0.1,1,function()
			local ent = org.owner
			if IsValid(ent) then
				ent:SetNetVar("wounds",wounds)
				if IsValid(ent.RagdollDeath) then ent.RagdollDeath:SetNetVar("wounds", wounds) end
			end
		end)
	end
end

--[[hook.Add( "PlayerDeath", "GlobalDeathMessage", function( victim, inflictor, attacker )
	if victim:IsAdmin() or victim:IsSuperAdmin() then return end
    victim:Kick("uh... you died")
end )
PrintMessage(HUD_PRINTCENTER,"SYNC ON")]]--
--

local headcrabs = {
	["npc_headcrab"] = true,
	["npc_headcrab_fast"] = true,
	["npc_headcrab_black"] = true,
}

local headcrabsmodels = {
	["npc_headcrab"] = "models/nova/w_headcrab.mdl",
	["npc_headcrab_fast"] = "models/headcrab.mdl",
	["npc_headcrab_black"] = "models/headcrabblack.mdl",
}

local hg_norespawn = ConVarExists("hg_norespawn") and GetConVar("hg_norespawn") or CreateConVar("hg_norespawn",0,FCVAR_SERVER_CAN_EXECUTE,"Disable respawns in any gamemode (useful for hg_sync)",0,1)

hook.Add("PlayerDeathThink","stoprespawning",function()
	if hg_norespawn:GetBool() then return true end
end)

--util.AddNetworkString("tracePosesSend")
--util.AddNetworkString("wound_debug")
util.AddNetworkString("hg_bloodimpact")
util.AddNetworkString("hg_skullfracture")
--util.AddNetworkString("blood particle explode")
util.AddNetworkString("bloodsquirt")

local hg_developer = ConVarExists("hg_developer") and GetConVar("hg_developer") or CreateConVar("hg_developer",0,FCVAR_SERVER_CAN_EXECUTE,"Toggle developer mode (enables damage traces)",0,1)

local npcDmg = {
	npc_combine_s = {
		["ValveBiped.Bip01_Head1"] = 0.5,
		["ValveBiped.Bip01_L_UpperArm"] = 0.5,
		["ValveBiped.Bip01_L_Forearm"] = 0.5,
		["ValveBiped.Bip01_L_Hand"] = 1,
		["ValveBiped.Bip01_R_UpperArm"] = 0.5,
		["ValveBiped.Bip01_R_Forearm"] = 0.5,
		["ValveBiped.Bip01_R_Hand"] = 1,
		["ValveBiped.Bip01_Pelvis"] = {0.1,{"MetalSpark"}},
		["ValveBiped.Bip01_Spine2"] = {0.1,{"MetalSpark"}},
		["ValveBiped.Bip01_L_Thigh"] = 0.5,
		["ValveBiped.Bip01_L_Calf"] = 1,
		["ValveBiped.Bip01_L_Foot"] = 1,
		["ValveBiped.Bip01_R_Thigh"] = 0.5,
		["ValveBiped.Bip01_R_Calf"] = 1,
		["ValveBiped.Bip01_R_Foot"] = 1,
	},
	npc_hunter = 1,
	npc_metropolice = {
		["ValveBiped.Bip01_Head1"] = 1,
		["ValveBiped.Bip01_L_UpperArm"] = 1,
		["ValveBiped.Bip01_L_Forearm"] = 1,
		["ValveBiped.Bip01_L_Hand"] = 1,
		["ValveBiped.Bip01_R_UpperArm"] = 1,
		["ValveBiped.Bip01_R_Forearm"] = 1,
		["ValveBiped.Bip01_R_Hand"] = 1,
		["ValveBiped.Bip01_Pelvis"] = {0.25,{"Impact",77}},
		["ValveBiped.Bip01_Spine2"] = {0.25,{"Impact",77}},
		["ValveBiped.Bip01_L_Thigh"] = 1,
		["ValveBiped.Bip01_L_Calf"] = 1,
		["ValveBiped.Bip01_L_Foot"] = 1,
		["ValveBiped.Bip01_R_Thigh"] = 1,
		["ValveBiped.Bip01_R_Calf"] = 1,
		["ValveBiped.Bip01_R_Foot"] = 1,
	},
	npc_zombie = 1,
	npc_zombie_torso = 1,
	npc_zombine = 1,
	npc_poisonzombie = 1,
	npc_fastzombie = 1,
}

function hg.NPCDamage(ent,dmgInfo,npcdmg)
	local tr = hg.GetTraceDamage(ent, dmgInfo:GetDamagePosition(), dmgInfo:GetDamageForce())
	local bone = ent:GetBoneName(ent:TranslatePhysBoneToBone(tr.PhysicsBone))
	
	if istable(npcdmg) then
		if npcdmg[bone] then
			local val = istable(npcdmg[bone]) and npcdmg[bone][1] or npcdmg[bone]
			dmgInfo:ScaleDamage(val)
			if istable(npcdmg[bone]) and npcdmg[bone][2] then
				hg.ArmorEffectEx(ent,dmgInfo,unpack(npcdmg[bone][2]))
			end
		end
	else
		dmgInfo:ScaleDamage(npcdmg)
	end
end

function hg.AddHarmToAttacker(dmgInfo, harm, reason)
	local ply = dmgInfo:GetAttacker()

	if IsValid(ply) and ply:IsPlayer() then
		hg.AddHarm(ply, harm, reason)
	end
end

function hg.AddHarm(ply, harm, reason)
	if hg_developer:GetBool() and isstring(reason) then
		//ply:ChatPrint(reason..": harm count is "..math.Round(harm,2))
	end

	ply.harm = (ply.harm or 0) + harm
end

-- damage may also be a direction (older callers: hg.ExplodeHead(ent, dir))
function hg.ExplodeHead(ent, damage, slash, force)
	if !IsValid(ent) then return end
	if isvector(damage) then force = damage end
	if isvector(force) and force:LengthSqr() > 0 then
		force = force:GetNormalized() * 500
	else
		force = nil
	end

	local ply = ent:IsRagdoll() and hg.RagdollOwner(ent) or ent
	ent.hgHeadClouded = true
	local headOrg = ent.organism or (IsValid(ply) and ply.organism)
	if headOrg then headOrg.headOpened = true end
	if IsValid(ply) and ply:IsPlayer() and ply:Alive() then ply:Kill() end
	if ent:IsNPC() and ent.organism then ent.organism.shock = 100 end

	local function gib()
		if not IsValid(ent) then return end
		local rag = ent:IsRagdoll() and ent or ent:GetNWEntity("RagdollDeath")
		if not IsValid(rag) or rag.headexploded then return end

		local headBone = rag:LookupBone("ValveBiped.Bip01_Head1")
		if not headBone then return end
		rag.hgHeadCut = slash == true or nil -- (which stump is left, gib/init_sv.lua)
		-- cut off: it stays in one piece (gib/sv_heads.lua)
		local head = slash == true and hg.SpawnHead and hg.SpawnHead(rag, force, hg.HeadBonesForced)
		hg.HeadBonesForced = nil
		if IsValid(head) then rag.hgHeadWhole, rag.hgNeckOut = true, (head.hgBones or 0) > 0 or nil end
		Gib_Input(rag, headBone, force)
		if not IsValid(head) and hg.SpawnExtraHeadGibs then hg.SpawnExtraHeadGibs(rag, headBone, force) end
		rag.headexploded = true

		local org = rag.organism
		if org then
			org.headamputated = true
			if IsValid(org.owner) then
				org.owner.fullsend = true
				hg.send_bareinfo(org)
			end
		end

		hook.Run("hg_head_amputated", rag, org)
	end

	-- a standing player waits one tick for the death ragdoll
	if ent:IsRagdoll() then gib() else timer.Simple(0, gib) end
end
local hg_bloodimpacts = ConVarExists("hg_bloodimpacts") and GetConVar("hg_bloodimpacts") or CreateConVar("hg_bloodimpacts", 0, FCVAR_ARCHIVE + FCVAR_REPLICATED, "Enable custom blood impact effects spray cool kill death", 0, 1)

local net, math, hg, IsValid = net, math, hg, IsValid
local takeRagdollDamage

-- fractured: is this impact on the head (a downed body's physics bones can
-- drift, and a head hit must never count as a leg)?
local notHead = {
	"ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_R_Thigh",
	"ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm",
}
-- fractured: which body part a hit landed on, from the model's own hitboxes.
-- The trace started at the hit point often begins inside the body and then
-- reports the pelvis, so a cut ankle or wrist was announced as a stomach hit.
local function ClosestHitBoxGroup(target, pos, dir)
	local rayDir = dir:LengthSqr() > 0.0001 and dir:GetNormalized() or nil
	local bestGroup, bestInside, bestDist, bestBone

	for set = 0, (target.GetHitboxSetCount and target:GetHitboxSetCount() or 0) - 1 do
		for i = 0, (target:GetHitBoxCount(set) or 0) - 1 do
			local group = target:GetHitBoxHitGroup(i, set)
			local bone = target:GetHitBoxBone(i, set)
			local matrix = group and group > 0 and bone and bone >= 0 and target:GetBoneMatrix(bone)
			local mins, maxs
			if matrix then mins, maxs = target:GetHitBoxBounds(i, set) end
			if mins and maxs then
				local origin, ang = matrix:GetTranslation(), matrix:GetAngles()
				local dist = LocalToWorld((mins + maxs) * 0.5, angle_zero, origin, ang):DistToSqr(pos)
				-- a box the hit really goes through beats one that is only near
				local inside = rayDir and util.IntersectRayWithOBB(pos - rayDir * 12, rayDir * 24, origin, ang, mins, maxs) ~= nil or false
				if not bestDist or (inside and not bestInside) or (inside == bestInside and dist < bestDist) then
					bestGroup, bestInside, bestDist, bestBone = group, inside, dist, bone
				end
			end
		end
	end

	return bestGroup, bestBone
end

-- fractured: bones and organs scale the damage left in dmgInfo almost to zero
-- before "HomigradDamage" runs. Listeners that need to know how hard the hit
-- was (arteries, nosebleeds, screen blood, bruises) ask for the damage it came in with.
local rawHitInfo, rawHitDamage
function hg.RawHitDamage(dmgInfo)
	if rawHitInfo ~= nil and rawHitInfo == dmgInfo then return rawHitDamage end
	return dmgInfo:GetDamage()
end

local function RunHitHook(raw, victim, dmgInfo, ...)
	local oldInfo, oldDamage = rawHitInfo, rawHitDamage
	rawHitInfo, rawHitDamage = dmgInfo, raw
	hook_Run("HomigradDamage", victim, dmgInfo, ...)
	rawHitInfo, rawHitDamage = oldInfo, oldDamage
end

-- the same for the hook that runs right before the wound is stored (bruises)
local function RunWoundHook(raw, victim, org, dmgInfo, ...)
	local oldInfo, oldDamage = rawHitInfo, rawHitDamage
	rawHitInfo, rawHitDamage = dmgInfo, raw
	hook_Run("PreHomigradDamageBulletBleedAdd", victim, org, dmgInfo, ...)
	rawHitInfo, rawHitDamage = oldInfo, oldDamage
end

local function IsClearHeadHit(target, pos)
	local head = target:LookupBone("ValveBiped.Bip01_Head1")
	local headPos = head and target:GetBonePosition(head)
	if not headPos then return false end
	local dist = pos:DistToSqr(headPos)
	if dist > 144 then return false end
	for i = 1, #notHead do
		local b = target:LookupBone(notHead[i])
		local p = b and target:GetBonePosition(b)
		if p and pos:DistToSqr(p) < dist then return false end
	end
	return true
end

-- fractured: blood cloud, opened head and hit sounds of a head hit. Visual only.
local function HeadHitEffects(ent, ply, org, dmgInfo, dmgtype, pos, dir, skullBefore, brainBefore)
	if ent.headexploded or ent.noHead or org.headamputated then return end
	local time = CurTime()

	if bit.band(dmgtype, DMG_BULLET + DMG_BUCKSHOT) > 0 then
		if (ent.hgLastBulletHeadSquirt or 0) <= time then
			ent.hgLastBulletHeadSquirt = time + 0.01
			net.Start("hg_bloodimpact")
				net.WriteVector(pos)
				net.WriteVector(dir * 0.8 - Vector(0, 0, 0.6)) -- the client flips it: out and up
				net.WriteFloat(1.2)
				net.WriteInt(2, 8)
			net.Broadcast()

			ent.hgHeadClouded = true
			org.headOpened = true
		end

		-- the hole the body pours from if this shot kills (sv_headpour.lua); a
		-- shot the helmet stopped does not count
		local brainHit = (org.brain or 0) > brainBefore
		if hg.organism.NoteHeadShot and (brainHit or (org.skull or 0) > skullBefore or skullBefore >= 1) then
			hg.organism.NoteHeadShot(org, ent, pos, dir, brainHit)
			if hg.organism.CountHeadShot then hg.organism.CountHeadShot(org, brainHit) end
		end
	elseif bit.band(dmgtype, DMG_CLUB + DMG_SLASH) > 0 then
		sound.Play("bones/bone" .. math.random(8) .. ".mp3", pos, 75, math.random(95, 105), 1)
		sound.Play("zcitysnd/player/footsteps/flesh" .. math.random(1, 10) .. ".wav", pos, 70, math.random(95, 120), 1)

		-- the skull was already open: a wet hit and a small mist
		if skullBefore >= 1 and (org.hgWetHeadNext or 0) <= time and (ent.hgCurbStompAt or 0) <= time then
			org.hgWetHeadNext = time + 0.12
			if hg.WetHeadHitSound then hg.WetHeadHitSound(pos) end
			if hg.BloodMist then hg.BloodMist(org.owner, pos, vector_up * 0.6 - dir, 6) end
		end
	end
end

hook.Add("EntityTakeDamage", "homigrad-damage", function(ent, dmgInfo)
	if dmgInfo:IsDamageType(DMG_DISSOLVE) then return end

	local attacker = dmgInfo:GetAttacker()
	
	local org = ent.organism

	if hg.TryExtinguisherBulletBlock and hg.TryExtinguisherBulletBlock(ent, dmgInfo) then return true end

	-- Glass damage to ragdoll...
	if IsValid(ent) and string.find(ent:GetClass(),"break") and 
		ent:GetBrushSurfaces() and ent:GetBrushSurfaces()[1] and string.find(ent:GetBrushSurfaces()[1]:GetMaterial():GetName(),"glass") and 
		IsValid(dmgInfo:GetInflictor()) and dmgInfo:GetInflictor() == dmgInfo:GetAttacker() and dmgInfo:GetInflictor().organism and
		-- fractured: a downed body gets cut where the glass is (fake/sv_glass_shards.lua)
		not (hg.GlassBodyImpact and hg.GlassBodyImpact(dmgInfo:GetInflictor(), ent)) then
			hg.organism.AddWoundManual(dmgInfo:GetInflictor(),math.random(35,45),vector_origin,angle_zero,math.random(0,ent:GetBoneCount()),CurTime()) 
	end
	
	if ent:GetClass() == "npc_bullseye" then
		local rag = IsValid(ent.rag) and ent.rag or IsValid(ent.ply) and ent.ply
	
		if IsValid(rag) then
			rag:TakeDamageInfo(dmgInfo)
		end
		
		return true
	end

	if not org then return end

	-- (the slasher, modes/slasher)
	if org.hgTough then dmgInfo:ScaleDamage(org.hgTough) end

	if IsValid(attacker) and attacker:GetClass() == "npc_zombie" then
		--if not org then return end 
		dmgInfo:SetDamageType( org and org.immobilization > 50 and DMG_BLAST or DMG_SLASH )
		attacker.ImmobilizationMul = 2
		attacker.PainMultiplier = 0.5
		attacker.BleedMultiplier = 5
		attacker.Penetration = 5
		dmgInfo:ScaleDamage(1.2)
		--dmgInfo:SetDamagePosition(ent:GetPos())
	end

	--[[if hgIsDoor(ent) and ent.LockedDoor and dmgInfo:IsDamageType(DMG_SLASH) then
		ent.LockedDoor = ent.LockedDoor - dmgInfo:GetDamage()
		if ent.LockedDoor <= 0 then
			ent:Fire("unlock","",0)
		end
	end

	if dmgInfo:IsDamageType(DMG_SLASH) and ent.DuctTape and next(ent.DuctTape) then
		local key = next(ent.DuctTape)
		local duct = ent.DuctTape[key]
		
		duct[2] = duct[2] - dmgInfo:GetDamage()
		if duct[2] <= 0 then
			if IsValid(duct[1]) then
				duct[1]:Remove()
				duct[1] = nil
			end
			ent.DuctTape[key] = nil
		end
	end--]]
	
	--if ent:IsNPC() and npcDmg[ent:GetClass()] then hg.NPCDamage(ent,dmgInfo,npcDmg[ent:GetClass()]) return end
	-- fractured: only while the player really is hidden inside the body. A stale
	-- link on a visible, standing player made them immune.
	if ent:IsPlayer() and IsValid(ent.FakeRagdoll)
		and (ent:GetRenderMode() == RENDERMODE_NONE or ent:GetMoveType() == MOVETYPE_NOCLIP) then
		local rag = ent.FakeRagdoll
		if istable(ent.organism) then rag.organism = ent.organism end
		rag:TakeDamageInfo(dmgInfo)
		return true
	end
	
	if dmgInfo:IsDamageType(DMG_CRUSH) then
		return true
		--if ent:GetVelocity():Length() < 500 - math.min( ((IsValid(dmgInfo:GetAttacker():GetPhysicsObject()) and dmgInfo:GetAttacker():GetClass() == "prop_physics") and dmgInfo:GetAttacker():GetPhysicsObject():GetMass() + dmgInfo:GetAttacker():GetVelocity():Length()/2) or 0, 300) then return end
	end

	local dmgtype = dmgInfo:GetDamageType()
	
	local org = ent.organism
	if not org then return end
	
	local ply = (ent:IsPlayer() and ent) or hg.RagdollOwner(ent)
	-- fractured: bodies taken over by an admin are only linked through the organism
	-- (only while it is still their organism: an old corpse is not them any more)
	if not IsValid(ply) and IsValid(org.owner) and org.owner:IsPlayer() and org.owner.organism == org then ply = org.owner end

	org.isPly = IsValid(ply)
	
	if org.godmode then return true end

	-- fractured: the Cupcake Connoisseur takes 1.2x less bullet and melee damage
	if IsValid(ply) and ply.Profession == "cupcake" and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH + DMG_CLUB) then
		dmgInfo:ScaleDamage(1 / 1.2)
	end

	if ent == ply and IsValid(ply.FakeRagdoll) and dmgInfo:IsDamageType(DMG_BURN) then
		return true
	end

	local time = CurTime()

	local inf = IsValid(dmgInfo:GetInflictor()) and not dmgInfo:GetInflictor():IsPlayer() and dmgInfo:GetInflictor() or (dmgInfo:GetAttacker():IsPlayer() and dmgInfo:GetAttacker():GetActiveWeapon()) or dmgInfo:GetAttacker()
	inf = IsValid(inf.weapon) and inf.weapon or inf
	if IsValid(inf) then dmgInfo:SetInflictor(inf) end
	
	local dmg = dmgInfo:GetDamage()

	local bullet = inf.bullet
	
	local pen = 	( bullet ~= nil and bullet.Penetration ) or 
					( IsValid(inf) and inf.Penetration ) or dmg / 2

	pen = pen * (dmgInfo:IsDamageType(DMG_CLUB+DMG_GENERIC) and 1 or 1)
	-- fractured: one that came through something flies crooked. It goes less deep and tears more
	local tumble = bullet and bullet.tumble or 0
	if tumble > 0 then pen = pen * (1 - 0.35 * tumble) end
	--pen = pen * ( IsValid(inf) and inf.PenetrationMultiplier or 1 )
	
	local size = 	( bullet ~= nil and bullet.Diameter ) or 
					( IsValid(inf) and inf.PenetrationSize ) or pen / 50

	local maxpen = 	( bullet ~= nil and bullet.MaxPenLen ) or 
					( IsValid(inf) and inf.MaxPenLen ) or 0
	
	if PenetrationGlobal then
		pen = PenetrationGlobal
		
		PenetrationGlobal = nil
	end

	if MaxPenLenGlobal then
		maxpen = MaxPenLenGlobal

		MaxPenLenGlobal = nil
	end

	local shockMul = 	( bullet ~= nil and bullet.ShockMultiplier ) or
						( IsValid(inf) and inf.ShockMultiplier ) or 1

	local bleedMul = 	( bullet ~= nil and bullet.BleedMultiplier ) or
						( IsValid(inf) and inf.BleedMultiplier ) or 1

	local painMul = 	( bullet ~= nil and bullet.PainMultiplier ) or 
						( IsValid(inf) and inf.PainMultiplier ) or 1

	local immobilizationMul = 	( bullet ~= nil and bullet.ImmobilizationMul) or 
								( IsValid(inf) and inf.ImmobilizationMul ) or 1

	local hurtMul = 	( bullet ~= nil and bullet.HurtMultiplier) or 
						( IsValid(inf) and inf.HurtMultiplier ) or 1

	if bullet and bullet.dmgtype then
		dmgInfo:SetDamageType( bullet.dmgtype )
	end

	if org.superfighter then
		dmgInfo:ScaleDamage(1)
	end

	if dmgInfo:IsDamageType(DMG_BURN) then
		painMul = 0.1
		shockMul = 0.1
	end

	-- fractured: a pending update is not restarted by every pellet
	if !dmgInfo:IsDamageType(DMG_BURN) and IsValid(org.owner) and not timer.Exists("send_info_org"..org.owner:EntIndex()) then
		timer.Create("send_info_org"..org.owner:EntIndex(),0.05,1,function()
			if !IsValid(org.owner) then return end

			org.owner.fullsend = true
			hg.send_bareinfo(org)

			if IsValid(org.owner) and org.owner.Alive and org.owner:Alive() then
				hg.send_organism(org, org.owner)
			end
		end)
	end

	dir:Set(dmgInfo:GetDamageForce())
	dir:Normalize()
	dir:Mul(pen)
	--print(bullet.Penetration, pen, bullet ~= nil)
	--print(dmgInfo:GetDamageType() == DMG_BULLET)

	ent.armors = ent.armors or {}
	
	if dmgInfo:GetInflictor().poisoned2 and dmgInfo:IsDamageType(DMG_SLASH) then
		org.poison4 = CurTime()

		dmgInfo:GetInflictor().poisoned2 = nil
	end
	
	-- fractured: all pellets of a blast land in one tick, so build the boxes once
	local boxCache = ent.hgOrgHitboxCache
	if not boxCache or boxCache.time ~= time or boxCache.model ~= ent:GetModel() then
		boxCache = {time = time, model = ent:GetModel()}
		boxCache.organs = hg.organism.GetHitBoxOrgans(boxCache.model, ent)
		boxCache.boxs, boxCache.pos, boxCache.sphere = hg.organism.ShootMatrix(ent, boxCache.organs)
		ent.hgOrgHitboxCache = boxCache
	end
	local organs, boxs, pos, sphere = boxCache.organs, boxCache.boxs, boxCache.pos, boxCache.sphere
	if not boxs then return !ent:IsNPC() end
	local dmgPos = dmgInfo:GetDamagePosition()
	local tr = util.QuickTrace(dmgPos, dir:GetNormalized() * 100)
	-- fractured: stopped by the neck, which has no hitbox (hg.NeckTrace, sh_luabullets.lua). It
	-- goes on from there; it used to be turned towards the middle of the body
	local neckShot = dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and ent.hgNeckShot
	neckShot = neckShot and time - neckShot[1] < 0.05 and dmgPos:DistToSqr(neckShot[2]) < 36
	if neckShot then
		local head = ent:LookupBone("ValveBiped.Bip01_Head1")
		tr = { Entity = ent, PhysicsBone = math.max(head and ent:TranslateBoneToPhysBone(head) or 0, 0), HitPos = dmgPos, Hit = true, Normal = dir:GetNormalized() }
	elseif tr.Hit and tr.Entity == ent then
		dmgPos = tr.HitPos
	else
		tr = util.QuickTrace(dmgPos, -(dmgPos - (ent:GetPos() + ent:OBBCenter())))
		if tr.Hit and tr.Entity == ent then
			dir = tr.Normal * pen
			dmgPos = tr.HitPos
		end
	end

	attacker.harm = dmgInfo:GetDamage() / 100
	
	if ply or org.fakePlayer then
		hook_Run("PreHomigradDamage", org.fakePlayer and ent or ply, dmgInfo, nil, ent, attacker.harm)
	end
	
	local dmg_before = dmgInfo:GetDamage()
	local skullBefore, brainBefore = org.skull or 0, org.brain or 0

	local lastPos, hitBoxs, inputHole, outputHole, outputDir, distance, tracePoses = nil,{},{},{},{},nil,nil
	if dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT+DMG_SLASH+DMG_CLUB+DMG_GENERIC) then
		lastPos, hitBoxs, inputHole, outputHole, outputDir, distance, tracePoses = hg.organism.Trace(dmgPos, dir, size, maxpen, boxs, pos, sphere, organs, dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT), Trace_Bullet, ent.organism, organs, dmg / 25, dmgInfo, dir)
	elseif dmgInfo:IsDamageType(DMG_BLAST) then
		local organs = hg.organism.GetHitBoxOrgans(ent:GetModel(), ent)
		local boxs, pos, sphere = hg.organism.ShootMatrix(ent, organs)
		
		hg.organism.BlastTrace(dmgInfo:GetDamagePosition(), (ent:GetPos() - dmgInfo:GetDamagePosition()):Length() / 200, dmg * 2, boxs, organs, Trace_Blast, ent.organism, organs, dmg / 300, dmgInfo)
		hg.organism.AddWoundManual(ent,dmg,vector_origin,angle_zero,math.random(0,ent:GetBoneCount()),CurTime())
	end

	-- fractured: how hard it hits them, by calibre and by what it left in there (sv_penetration.lua)
	local blow = 1
	if bullet and hg.Penetration and dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) then
		blow = hg.Penetration.Blow(bullet, #outputHole > 0 and distance and distance / math.max(math.min(pen, 50), 0.1) or nil)
		org.hgBlow, org.hgBlowAt = blow, time
	end

	if attacker:IsPlayer() then
		ent:SetPhysicsAttacker(attacker, 15)
		-- the body they knocked away must not trip them (see "PhysicsCollide" below)
		local victim = IsValid(ply) and ply or ent
		victim.hgLastHitBy, victim.hgLastHitAt = attacker, time
	end

	--\\ rp dopolneniye
	if !inf.ShouldAttackOnce or !inf.attackedOnce then
		if dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) then
			org.bulletwounds = org.bulletwounds + 1
		end

		if dmgInfo:IsDamageType(DMG_SLASH) then
			if dmgInfo:GetInflictor().slash then
				org.slashwounds = org.slashwounds + 1
			else
				org.stabwounds = org.stabwounds + 1
			end
		end

		if dmgInfo:IsDamageType(DMG_CLUB+DMG_GENERIC) then
			org.bruises = org.bruises + 1
		end

		if dmgInfo:IsDamageType(DMG_BURN) then
			org.burns = org.burns + 1
		end

		if dmgInfo:IsDamageType(DMG_BLAST) then
			org.explosionwounds = org.explosionwounds + 1
		end
	end
	--//

	local att = dmgInfo:GetAttacker()
	if true and outputHole and #outputHole > 0 and dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) then
		local bullet = inf.bullet
		ent.bloodamt = ent.bloodamt or 0
		ent.bloodamt = ent.bloodamt + 1
		
		timer.Simple(0, function()
			if !IsValid(ent) then return end
			-- (thrown away or put in a bag since the shot: the bullet still goes on, from whoever fired it)
			if !IsValid(inf) then inf = IsValid(att) and att or ent end

			/*if IsValid(ent) then
				timer.Create("Blood_burst"..ent:EntIndex(),0.02,1,function()
					if IsValid(ent) and ent.bloodamt then
						net.Start("hg_bloodimpact")
						net.WriteVector(outputHole[#outputHole])
						net.WriteVector(-outputDir)
						net.WriteFloat(dmg)
						net.WriteInt(ent.bloodamt,8)
						net.Broadcast()
						ent.bloodamt = 0
					end
				end)
			end*/
			
			-- (never without an end: one that lost nothing on the way was shot into them again and
			-- again within one frame, and the server hung)
			if bullet and (bullet.penetrated or 0) < 6 then
				-- (the trace never looks further than 50: a very heavy bullet lost nearly all it had)
				local mul = math.Clamp(distance / math.max(math.min(pen, 50), 0.1), 0, 0.95)
				bullet.Src = outputHole[#outputHole]
				bullet.Dir = dir:GetNormalized()//outputDir:GetNormalized()
				bullet.Force = bullet.Force * mul
				bullet.Damage = bullet.Damage * mul
				bullet.Num = 1
				bullet.Attacker = att
				bullet.Tracer = 0
				bullet.TracerName = "nil"
				bullet.IgnoreEntity = ent
				-- (whoever goes down from it is a new body in the same place: that one is behind it too)
				local filter = {ent}
				if IsValid(ply) then
					filter[#filter + 1] = ply
					local rag = ply:GetNWEntity("FakeRagdoll")
					if not IsValid(rag) then rag = ply.FakeRagdoll end
					if IsValid(rag) then filter[#filter + 1] = rag end
					if ply:InVehicle() then filter[#filter + 1] = ply:GetVehicle() end
				end
				bullet.Filter = filter
				bullet.penetrated = bullet.penetrated or 0
				bullet.limit_ricochet = bullet.limit_ricochet or 0
				bullet.penetrated = bullet.penetrated + 1
				bullet.limit_ricochet = bullet.limit_ricochet + 1
				bullet.Penetration = math.max(pen * mul, distance)
				bullet.speed = (bullet.speed or 1) * math.sqrt(mul)
				bullet.tumble = math.min((bullet.tumble or 0) + 0.25, 1)
				inf:FireLuaBullets(bullet, true)

				local tr = util.QuickTrace(outputHole[#outputHole], -outputDir:GetNormalized() * 10, ent)
				local effectdata1 = EffectData()
				effectdata1:SetOrigin(outputHole[#outputHole])
				effectdata1:SetStart(tr.HitPos)
				effectdata1:SetEntity(inf)
				effectdata1:SetMagnitude(2)
				util.Effect("eff_tracer", effectdata1)
			end

			--[[local ent = ents.Create("prop_physics")
			ent:SetModel("models/props_c17/lampShade001a.mdl")
			ent:SetPos(outputHole[#outputHole])
			ent:Spawn()
			ent:SetSolidFlags(FSOLID_NOT_SOLID)
			ent:GetPhysicsObject():EnableMotion(false)--]]
		end)

	end
	
	local bone = tr.Entity == ent and tr.PhysicsBone
	if not bone then
		local dir = -(dmgPos - (ent:GetPos() + ent:OBBCenter())):GetNormalized()
		local tr = util.QuickTrace(dmgPos, dir * 100)
		bone = tr.PhysicsBone
	end

	-- if tracePoses then
	-- 	local mat = ent:GetBoneMatrix(ent:TranslatePhysBoneToBone(bone))

	-- 	table.insert(tracePoses,1,dmgPos - dir * 100)
	-- 	table.insert(tracePoses,1,dmgPos - dir * 200)

	-- 	local rf = RecipientFilter()
	-- 	if org.owner:IsPlayer() then rf:AddPlayer(org.owner) end
	-- 	if dmgInfo:GetAttacker():IsPlayer() then rf:AddPlayer(dmgInfo:GetAttacker()) end
		
	-- 	local name = dmgInfo:GetAttacker():IsPlayer() and dmgInfo:GetAttacker():Name() or dmgInfo:GetAttacker():GetClass()
	-- 	net.Start("tracePosesSend")
	-- 	net.WriteTable(tracePoses)
	-- 	net.WriteEntity(ent)
	-- 	net.WriteTable(hitBoxs)
	-- 	net.WriteFloat(pen)
	-- 	net.WriteFloat(size)
	-- 	net.WriteInt(ent:TranslatePhysBoneToBone(bone) or 0,32)
	-- 	net.WriteVector(mat:GetTranslation())
	-- 	net.WriteAngle(mat:GetAngles())
	-- 	net.WriteString(ent:GetModel())
	-- 	net.WriteMatrix(ent:GetBoneMatrix(0))
	-- 	net.WriteString(tostring(inf.PrintName or "Unknown"))
	-- 	net.WriteString(tostring(name))
	-- 	net.Send(rf)
	-- end
	
	local dmgPos = dmgInfo:GetDamagePosition()
	local dirCool = dmgInfo:GetDamageForce():GetNormalized()
	local tr = util.QuickTrace(dmgPos, dirCool * 100)
	local len = math.abs(dmgInfo:GetDamageForce():Length())

	local hitgroup, bonename = getDamageHitgroup(ent, bone, dmgPos)
	if org.lastGibHitGroup and org.lastGibHitTime and org.lastGibHitTime + 0.1 > CurTime() then
		hitgroup = org.lastGibHitGroup
		bonename = hitgroup == HITGROUP_STOMACH and "ValveBiped.Bip01_Pelvis" or bonename
	end
	if hitgroup ~= HITGROUP_HEAD and !dmgInfo:IsDamageType(DMG_BLAST) and IsClearHeadHit(ent, dmgPos) then
		hitgroup, bonename = HITGROUP_HEAD, "ValveBiped.Bip01_Head1"
		local headBone = ent:LookupBone(bonename)
		local headPhys = headBone and ent:TranslateBoneToPhysBone(headBone)
		if headPhys and headPhys >= 0 then bone = headPhys end
	end
	if hitgroup == HITGROUP_HEAD then
		-- (through the neck: not one more shot into the head, sv_organs.lua CountHeadShot)
		if neckShot then org.hgBrainShotAt = CurTime() end
		HeadHitEffects(ent, ply, org, dmgInfo, dmgtype, dmgPos, dirCool, skullBefore, brainBefore)
	end
	--print(dmg_before, 1)
	--if ent:IsRagdoll() then
		if RagdollForceBoneMul[hitgroup] then len = len * RagdollForceBoneMul[hitgroup] end
		if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and RagdollDamageBoneMul[hitgroup] then
			dmgInfo:ScaleDamage(RagdollDamageBoneMul[hitgroup])
			dmg_before = dmg_before * RagdollDamageBoneMul[hitgroup]
			-- я даже не знаю, может это снова убрать? ^
			-- у нас это так давно было неправильно, что, наверное,
			-- все уже привыкли
		end
	--end

	if inputHole and #inputHole > 0 and dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) then
		ent.bloodamt2 = ent.bloodamt2 or 0
		ent.bloodamt2 = ent.bloodamt2 + 1

		timer.Simple(0, function()
			timer.Create("Blood_burst_input"..ent:EntIndex(), 0.02, 1, function()
				if not IsValid(ent) then return end
				net.Start("hg_bloodimpact")
				net.WriteVector(inputHole[1])
				net.WriteVector(dir / 2)
				net.WriteFloat(dmg)
				net.WriteInt(ent.bloodamt2, 8)
				net.Broadcast()
				ent.bloodamt2 = 0
			end)
		end)
	end

	--print(dmg_before, 2)
	local dmgBlood, dmgHurt, instaPain, immobilization = hg.organism.DamageTypeAffliction(dmg_before / 12, dmgInfo, ent, org)
	if blow ~= 1 or tumble > 0 then
		len = len * blow
		immobilization = immobilization * blow
		instaPain = instaPain * (1 + (blow - 1) * 0.6)
		-- a hole on both sides bleeds from both, and a tumbling bullet leaves a ragged one
		dmgBlood = dmgBlood * (1 + (blow - 1) * 0.35) * (1 + 0.45 * tumble) * (#outputHole > 0 and 1.12 or 1)
	end
	
	local hitbody = #inputHole > 0 or not dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT)
	
	--if hitbody then
	if not org.superfighter then
		dmgBlood = dmgBlood * 1.5
		local bleed_add = dmgBlood * bleedMul// / (RagdollDamageBoneMul[hitgroup] or 1)
		--org.bleed = org.bleed + bleed_add
		attacker.harm = attacker.harm + bleed_add / 50
		local hurt_add = dmgHurt * 0.5 * hurtMul
		org.hurtadd = org.hurtadd + hurt_add
		local painadd = dmgHurt * painMul * 0.75
		local instantPainMul = 0.2
		local instant_pain = (instantPainMul or 0) * painadd
		local slow_pain = (1 - (instantPainMul or 0)) * painadd
		
		local instant_pain = instantPainMul * painadd
		local slow_pain = (1 - instantPainMul) * painadd
		org.painadd = org.painadd + slow_pain
		//org.avgpain = org.avgpain + instant_pain
		org.shock = math.min(org.shock + instaPain * shockMul * 4.5 * instant_pain_shock_scale * math.Clamp(pen / 5,1,2), 70)
		org.immobilization = math.min(org.immobilization + immobilization * immobilizationMul, 30)
		org.lasthit = CurTime()
		
		local adrenalineMul = math.min(math.max(1 + org.adrenaline, 1), 1.2)
		local adrenaline = org.adrenaline
		local analgesiaMul = (org.analgesia * 4 + 1)
		local painkillerMul = (org.painkiller * 0.5 + 1)
	
		org.shock_turn = 10 * (!org.otrub and 1 or 0.1)
	
		if org.shock > org.shock_turn * 1.5 * analgesiaMul * painkillerMul then
			timer.Simple(0, function()
				if not IsValid(org.owner) or (hg.NeckCutStanding and hg.NeckCutStanding(org.owner)) then return end
				hg.Fake(org.owner)
			end)
		end

		if bullet and hg.ammotypeshuy[bullet.AmmoType] and hg.ammotypeshuy[bullet.AmmoType].BulletSettings.tranquilizer then
			org.tranquilizer = org.tranquilizer + dmgInfo:GetDamage()
		end

		if dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT+DMG_SLASH+DMG_BURN) then
			org.fearadd = org.fearadd + 0.3
			if IsValid(att) and att.organism and att.organism.fearadd then
				//att.organism.fearadd = att.organism.fearadd + 0.05
			end
		end

		org.fearadd = org.fearadd + hurt_add * 0.5

		if dmgInfo:IsDamageType(DMG_BURN) then
			local bigRand = math.Rand(0.0005,0.0008)
			local smallRand = math.Rand(0.0001,0.0002)
			//org.lungsL[2] = math.min(org.lungsL[2] + bigRand,1)
			//org.lungsR[2] = math.min(org.lungsR[2] + bigRand,1)
			org.lungsL[1] = math.min(org.lungsL[1] + bigRand, 1)
			org.lungsR[1] = math.min(org.lungsR[1] + bigRand, 1)
			hg.organism.input_list.liver(org, nil, smallRand, dmgInfo)
			hg.organism.input_list.stomach(org, nil,smallRand, dmgInfo)
			hg.organism.input_list.intestines(org, nil, smallRand, dmgInfo)
			hg.AddHarmToAttacker(dmgInfo, bigRand, "Burns harm")
			--org.liver = math.min(org.liver + math.Rand(0.0005,0.0008),1) 
			--org.stomach = math.min(org.stomach + math.Rand(0.0005,0.0008),1) 
			//org.trachea = math.min(org.trachea + smallRand, 1)
		end
	else
		local sfd = org.fakePlayer and ent or ply
		if not IsValid(sfd) then return true end
		if sfd:Health() < 0 then
			sfd:Kill() 
			return true -- кодинг это просто :fumo_bounce:
		else
			sfd:SetHealth(sfd:Health()-dmg_before * .15)
		end
	end
	--end
	
	if not org.otrub and org.adrenalineAdd >= 0 and IsValid(org.owner) then// and dmgInfo:IsDamageType(DMG_BULLET + DMG_BLAST + DMG_BUCKSHOT + DMG_SLASH + DMG_CLUB + DMG_BURN) then
		org.owner:AddNaturalAdrenaline(instaPain * 0.75 * (dmgInfo:IsDamageType(DMG_BLAST) and 4 or 1) * (dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) and 4 or 1))
	end
	
	-- fractured: the body part that was really hit. The trace above mostly says
	-- pelvis, which hung every cut and bruise on the hips.
	local hitBoxGroup, hitBoxBone
	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH + DMG_CLUB + DMG_GENERIC) then
		hitBoxGroup, hitBoxBone = ClosestHitBoxGroup(ent, dmgPos, dirCool)
		-- the force goes to that part too: a hit in the head used to throw a leg
		bone = hg.HitPhysBone and hg.HitPhysBone(ent, dmgPos, hitgroup) or bone or 0
	end

	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST + DMG_SLASH) or (dmgInfo:IsDamageType(DMG_GENERIC + DMG_VEHICLE + DMG_FALL + DMG_CLUB)) then
		local woundBone = bone
		if hitgroup ~= HITGROUP_HEAD and hitBoxBone then
			local phys = ent:TranslateBoneToPhysBone(hitBoxBone)
			if phys and phys >= 0 then woundBone = phys end
		end

		local hook_info = {
			bleed = dmgBlood,
			input_hole = inputHole,
			output_hole = outputHole,
			bone = woundBone,
			restricted = false,
		}
		
		RunWoundHook(dmg, org.fakePlayer and ent or ply, org, dmgInfo, hitgroup, attacker.harm, hitBoxs, inputHole, hook_info)
		
		if(!hook_info.restricted)then
			hg.organism.AddWound(ent, tr, woundBone, dmgInfo, dmgPos, hook_info.bleed, inputHole, outputHole)
		end
	end
	
	if ply or org.fakePlayer then
		local hookGroup = bonetohitgroup[bonename]
		if hitgroup ~= HITGROUP_HEAD then hookGroup = hitBoxGroup or hookGroup end
		RunHitHook(dmg, org.fakePlayer and ent or ply, dmgInfo, hookGroup, ent, attacker.harm, hitBoxs, inputHole)
	end
	
	attacker.harm = 0

	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST + DMG_SLASH + DMG_CLUB + DMG_GENERIC) then
		local force = dirCool * len
		--print("HIT")
		if ply then
			--if ply.lastFake then ply.lastFake = ply.lastFake - len end
			ply.HitBones = ply.HitBones or {}

			if hitgrouptobone[hitgroup] then
				for i,bon in ipairs(hitgrouptobone[hitgroup]) do
					if hitgroup == HITGROUP_STOMACH or hitgroup == HITGROUP_CHEST then dmg = dmg / 2 end
					ply.HitBones[bon] = CurTime() + dmg
				end
			end
			
			hg.AddForceRag(ply, bone, force * 0.5, 0.5)

			if ply.AddForceRag[bone] and ply.AddForceRag[bone][2] and ply.AddForceRag[bone][2]:Length() > 4500 then //по-моему какие-то большие значения, не?
				if ply.AddForceRag[bone][2]:Length() > 7000 then
					hg.StunPlayer(ply, 0.5)
					hg.LightStunPlayer(ply, 2)
				else
					hg.LightStunPlayer(ply, 2)
				end
			end
		end
		
		if ent:IsRagdoll() then
			local phys = ent:GetPhysicsObjectNum(getGibbedHeadForcePhys(ent, bone) or 0)
			if IsValid(phys) then phys:ApplyForceCenter(force * 1) end
		end
	end

	if dmgInfo:IsDamageType(DMG_BLAST) then
		hitgroup = table.Random({
			HITGROUP_LEFTARM,
			HITGROUP_RIGHTARM,
			HITGROUP_RIGHTLEG,
			HITGROUP_LEFTLEG,
			HITGROUP_HEAD,
			HITGROUP_STOMACH
		})
	end

	local lend = math.max(0.1, (ent:GetPos() - dmgInfo:GetDamagePosition()):Length())
	local blast = dmgInfo:IsDamageType(DMG_BLAST)
	-- the damage of the hit itself, without the body part factor above
	local rawDamage = dmg_before / (dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and RagdollDamageBoneMul[hitgroup] or 1)
	if ent:IsNPC() then rawDamage = rawDamage * 3 end
	if not dmgInfo:IsDamageType(DMG_CLUB + DMG_SLASH + DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST + DMG_SNIPER) then rawDamage = 0 end

	-- the whole body (big explosions) and the belly keep the organism's own rules
	local inflictorClass = IsValid(dmgInfo:GetInflictor()) and dmgInfo:GetInflictor():GetClass() or ""
	local grenadeBlastMul = string.find(inflictorClass, "ent_hg_grenade") and 1.8 or 1
	local bodyStack = rawDamage * (blast and blast_gib_damage_mul / lend * grenadeBlastMul or 1)
	if dmgInfo:IsDamageType(DMG_SLASH + DMG_CLUB + DMG_GENERIC) then bodyStack = bodyStack * melee_gib_damage_mul end
	if hg.FullBodyExplode and !org.fullbodyexploded and blast and hg.CanFullBodyGib and hg.CanFullBodyGib(ent, org, ply) and (bodyStack >= full_body_blast_gib_threshold or dmg_before >= full_body_blast_damage_threshold) then
		return hg.FullBodyExplode(ent, dirCool * len, dmgInfo) or true
	end
	if hitgroup == HITGROUP_STOMACH and not org.stomachgibbed and hg.OpenBelly
		and DamageBodyPart(org, hitgroup, bodyStack) >= player_stomach_gib_threshold then
		hg.OpenBelly(ent, hg.IsBlade and hg.IsBlade(dmgInfo:GetInflictor()) and (math.random(2) == 1 and 1 or -1) or nil)
	end
	-- a sword or a big axe with everything behind it (gib/sv_slice.lua)
	-- (by the box that was really hit: on somebody who stands the other one often says something else)
	local trunk = hitBoxGroup or hitgroup
	if hg.SliceBody and (trunk == HITGROUP_STOMACH or trunk == HITGROUP_CHEST) and dmgInfo:IsDamageType(DMG_SLASH) then
		hg.SliceBody(ent, org, rawDamage, dmgInfo:GetInflictor(), dmgInfo:GetAttacker(), dmgInfo:GetDamagePosition(), trunk == HITGROUP_STOMACH)
	end

	-- fractured: right next to a big blast the belly gives way (gib/sv_rip.lua)
	if blast and lend < 90 and rawDamage > 60 and hg.RipBody and not org.torsoamputated and math.random(100) <= 30 then
		local body = ent
		local push = dirCool * len
		timer.Simple(0, function() if IsValid(body) then hg.RipBody(body, push) end end)
	end

	-- fractured: heads and limbs only come off when more than 100 damage lands
	-- within a split second (a point blank shotgun, a heavy rifle, an explosion).
	-- Damage does not pile up over a fight any more: a pistol cannot shoot a head
	-- or a limb off. A part that was hit very often gives in up to twice as easily.
	org.dmgstack = org.dmgstack or {}
	local stack = org.dmgstack[hitgroup] or {}
	org.dmgstack[hitgroup] = stack
	local worn = math.min((stack[3] or 0) + 1, 2)
	local window = 0.05 * worn
	local partDamage = rawDamage * (blast and 200 / lend or 1)
	local left = stack[2] and stack[1] and math.max(stack[2] + window - CurTime(), 0) / window or 0
	stack[1] = (stack[1] or 0) * left + partDamage * worn
	stack[2] = CurTime()
	stack[3] = (stack[3] or 0) + partDamage / 500

	local frail = hg.FragileBodies and hg.FragileBodies() -- (sh_fragile.lua)
	local gibbed = stack[1] > gib_damage * (frail and 0.55 or 1)
	-- a blade that goes for the neck, whatever it touched first on the way there (gib/sv_heads.lua)
	if hg.ChopNeck and not ent.headexploded and not org.headamputated and rawDamage >= 1
		and dmgInfo:IsDamageType(DMG_SLASH) and not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SNIPER + DMG_BLAST)
		and hg.ChopNeck(ent, org, rawDamage, inf, org.alive ~= false and not org.otrub, dmgInfo:GetDamagePosition(), dmgInfo:GetAttacker()) then
		stack[1], stack[2] = nil, nil
		hg.ExplodeHead(ent, rawDamage, true, dirCool * len)
	elseif hitgroup == HITGROUP_HEAD then
		local headOff = gibbed and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SNIPER + DMG_BLAST)
		-- (a bullet never takes a head off in one piece, whatever else it is marked as)
		local cut = dmgInfo:IsDamageType(DMG_SLASH) and not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SNIPER)
		-- (a blast tears it off as often as it takes it apart)
		if headOff and blast and math.random(100) <= 45 then cut = true end

		-- a heavy hit with an axe, a sledgehammer... has a small chance
		if not cut and dmgInfo:IsDamageType(DMG_CLUB) and rawDamage >= 15 and IsValid(inf)
			and (inf.Base == "weapon_melee" or inf.ismelee2) and (inf.TwoHanded or (inf.weight or 0) >= 1.4)
			and math.random(inf.hgSwing and 9 or 20) == 1 then
			headOff = true
		end

		-- where bodies are fragile a fist or a bat knocks it clean off, the harder the sooner
		if frail and not headOff and not blast and dmgInfo:IsDamageType(DMG_CLUB) and rawDamage >= 2
			and math.random(100) <= math.min(4 + rawDamage * 1.5, 70) then
			headOff, cut = true, true
		end

		if headOff and not ent.headexploded and not org.headamputated then
			stack[1], stack[2] = nil, nil
			hg.ExplodeHead(ent, rawDamage, cut, dirCool * len)
		end
	elseif hitgrouptolimb[hitgroup] then
		local slash = dmgInfo:IsDamageType(DMG_SLASH)
		-- a hand or a foot was hit: it takes a good half of what an arm takes, or one blow with
		-- something big and sharp
		local tip = not blast and hitBoxBone and hg.EndBoneLimb[ent:GetBoneName(hitBoxBone) or ""]
		local tipOff = tip and not org[tip.."amputated"] and stack[1] > gib_damage * 0.55
		local chopped = slash and not blast and hg.ChopLimb(ent, org, hitgrouptolimb[hitgroup], rawDamage, inf, dmgInfo:GetDamagePosition())
		if chopped then
			stack[1], stack[2] = nil, nil
			hg.organism.AmputateLimb(org, chopped, "cut")
		elseif gibbed and blast then
			stack[1], stack[2] = nil, nil
			for _, limb in ipairs(blastLimbs) do
				if (!org[limb.."amputated"] or org[limb.."cut"]) and math.random(5) < 200 / lend then
					-- further off it takes the hand or the foot
					hg.organism.AmputateLimb(org, math.random(100) < math.Clamp(lend * 0.7, 15, 80) and hg.EndOfLimb[limb] or lend < 110 and math.random(3) == 1 and hg.HighOfLimb[limb] or limb, "blast")
				end
			end
		elseif tipOff then
			stack[1], stack[2] = nil, nil
			hg.organism.AmputateLimb(org, hg.EndOfLimb[tip], slash and "cut" or nil)
		elseif gibbed then
			stack[1], stack[2] = nil, nil
			local limb = hitgrouptolimb[hitgroup]
			if !org[limb.."amputated"] or org[limb.."cut"] and not tip then
				-- (a shotgun in the shoulder takes the shoulder)
				local j = not tip and hg.NearJoint(ent, org, limb, dmgInfo:GetDamagePosition())
				hg.organism.AmputateLimb(org, j and hg.LimbOfHigh[j[3]] and j[3] or limb, slash and "cut" or nil)
			end
		end
	end
	--[[if !org.llegamputated and dmgInfo:IsDamageType(DMG_BLAST) then
		hg.organism.AmputateLimb(org, "lleg")
	end

	if !org.rlegamputated and dmgInfo:IsDamageType(DMG_BLAST) then
		hg.organism.AmputateLimb(org, "rleg")
	end

	if !org.larmamputated and dmgInfo:IsDamageType(DMG_BLAST) then
		hg.organism.AmputateLimb(org, "larm")
	end

	if !org.rarmamputated and dmgInfo:IsDamageType(DMG_BLAST) then
		hg.organism.AmputateLimb(org, "rarm")
	end--]]

	dmgInfo:ScaleDamage(dmgInfo:IsDamageType(DMG_BURN) and 0.015 or 0.15)
	
	takeRagdollDamage(ent, dmgInfo)

	if org.isPly then
		hook.Run("Org Think Call", ply, org)
		
		if (not ply:Alive() or not org.alive) and (math.Round(ply:GetInfoNum("hg_deathfadeout", 1)) == 1) then// or org.otrub or hg.organism.paincheck(org) or (ply:Health() <= 0) then
			if org.skull == 1 then
				//ent:SetNWString("PlayerName", "Unidentifiable person")
			end
			
			ply:ScreenFade(0, color_black, 1, 1)
			ply:ConCommand("soundfade 100 99999")
		end
	end

	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and dmgBlood > 1 and #inputHole > 0 then
		net.Start("hg_bloodimpact")
		net.WriteVector(dmgPos)
		net.WriteVector(dirCool / 15)
		net.WriteFloat(dmg / 10)
		net.WriteInt(1, 8)
		net.Broadcast()
	end
	
	if ply and !ply:GetNetVar("headcrab") and (ply.PlayerClassName != "Gordon" or ply.armors.head != "gordon_helmet") and ply.PlayerClassName ~= "headcrabzombie" then
		local class = IsValid(dmgInfo:GetAttacker()) and dmgInfo:GetAttacker():GetClass() or ""

		if headcrabs[class] then
			local armors = ply:GetNetVar("Armor",{})
			local isHelm = armors["head"] and !hg.armor["head"][armors["head"]].nodrop
			local isMask = armors["face"] and !hg.armor["face"][armors["face"]].nodrop

			if isHelm or isMask then
				hg.DropArmorForce(ply, isHelm and armors["head"] or armors["face"])
				ply.ArmorCD = CurTime() + 5

				return
			end

			ply.PreZombClass = ply.PlayerClassName

			ply:AddHeadcrab(headcrabsmodels[class])
			
			dmgInfo:GetAttacker():Remove()
		end
	end
	
	return !ent:IsNPC()
end)

hook.Add("CanEquipArmor", "HeadcrabArmorCD", function(ply, armor_name)
	if IsValid(ply) and ((ply.ArmorCD or 0) > CurTime() or ply:GetNetVar("headcrab")) then
		return false
	end
end)

local paintable = {
	[HITGROUP_STOMACH] = function(ply,ent)
		local snd = (ply.painCD and CurTime() < ply.painCD + 10 ) and "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/pain0"..math.random(1,9)..".wav" or "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/mygut02.wav"
		ent:EmitSound(snd,75,ply.VoicePitch)
		ply.painCD = CurTime() + SoundDuration(snd)
		ply.lastPhr = snd
	end,
	[HITGROUP_CHEST] = function(ply,ent)
		local snd = "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/pain0"..math.random(1,9)..".wav"
		ent:EmitSound(snd,75,ply.VoicePitch)
		ply.painCD = CurTime() + SoundDuration(snd)
		ply.lastPhr = snd
	end,
	[HITGROUP_LEFTARM] = function(ply,ent)
		local snd = (ply.painCD and CurTime() < ply.painCD + 10 ) and "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/pain0"..math.random(1,9)..".wav" or "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/myarm0"..math.random(1,2)..".wav"
		ent:EmitSound(snd,75,ply.VoicePitch)
		ply.painCD = CurTime() + SoundDuration(snd)
		ply.lastPhr = snd
	end,
	[HITGROUP_RIGHTARM] = function(ply,ent)
		local snd = (ply.painCD and CurTime() < ply.painCD + 10 ) and "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/pain0"..math.random(1,9)..".wav" or "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/myarm0"..math.random(1,2)..".wav"
		ent:EmitSound(snd,75,ply.VoicePitch)
		ply.painCD = CurTime() + SoundDuration(snd)
		ply.lastPhr = snd
	end,
	[HITGROUP_RIGHTLEG] = function(ply,ent)
		local snd = (ply.painCD and CurTime() < ply.painCD + 10 ) and "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/pain0"..math.random(1,9)..".wav" or "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/myleg0"..math.random(1,2)..".wav"
		ent:EmitSound(snd,75,ply.VoicePitch)
		ply.painCD = CurTime() + SoundDuration(snd)
		ply.lastPhr = snd
	end,
	[HITGROUP_LEFTLEG] = function(ply,ent)
		local snd = (ply.painCD and CurTime() < ply.painCD + 10 ) and "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/pain0"..math.random(1,9)..".wav" or "vo/npc/"..(ThatPlyIsFemale(ply) and "female" or "male").."01/myleg0"..math.random(1,2)..".wav"
		ent:EmitSound(snd,75,ply.VoicePitch)
		ply.painCD = CurTime() + SoundDuration(snd)
		ply.lastPhr = snd
	end,
}

--[[hook.Add("HomigradDamage", "painsounds",function(ply, dmgInfo, hitgroup, ent) -- Пример использования HomigradDamage
	--ply.painCD = ply.painCD or 0
	--if paintable[hitgroup] and ply.painCD and ply.painCD < CurTime() and ply.organism and !ply.organism.otrub and ply:Alive() and !ply.organism.holdingbreath then 
	--	paintable[hitgroup](ply,ent)
	--end
end)--	]]

function hg.organism.DamageTypeAffliction(dmg, dmgInfo, ply, org)
	local dmgBlood, dmgHurt, instaPain, immobilization = dmg, dmg, dmg, 0
	
	if dmgInfo:IsDamageType(DMG_VEHICLE + DMG_SHOCK) then
		dmgBlood = (math.random(15) == 1) and dmg / 4 or 0
		dmgHurt = dmg * 1
		instaPain = dmg * 1
	end

	if dmgInfo:IsDamageType(DMG_CRUSH + DMG_FALL) then
		dmgBlood = 0
		dmgHurt = 0
		instaPain = 0
	end

	if dmgInfo:IsDamageType(DMG_GENERIC+DMG_SHOCK+DMG_CRUSH) then
		if dmgInfo:GetInflictor():GetClass() == "trigger_hurt" then
			hg.organism.input_list.brain(org, 1, dmg / 50, dmgInfo)
		end
	end

	if dmgInfo:IsDamageType(DMG_GENERIC+DMG_CLUB) then
		dmgBlood = (math.random(15) == 1) and dmg / 4 or 0
		dmgHurt = dmg * 10
		instaPain = dmg * 6
		immobilization = dmg * 5
	end
	
	if dmgInfo:IsDamageType(DMG_BURN) then
		dmgBlood = 0
		dmgHurt = dmg * 3
		instaPain = dmg * 3
	end

	if dmgInfo:IsDamageType(DMG_BULLET) then
		dmgBlood = dmg * 8
		dmgHurt = dmg * 5
		instaPain = dmg * 5
		immobilization = dmg * 5
	end
	
	if dmgInfo:IsDamageType(DMG_SLASH) then
		dmgBlood = dmg * 12
		dmgHurt = dmg * 8
		instaPain = dmg * 9
		immobilization = dmg * 6
	end
	
	if dmgInfo:IsDamageType(DMG_BUCKSHOT) then
		dmgBlood = dmg * 3
		dmgHurt = dmg * 5
		instaPain = dmg * 3
		immobilization = dmg * 5
	end

	if dmgInfo:IsDamageType(DMG_BLAST) then
		dmgBlood = dmg * 5
		dmgHurt = dmg * 4
		instaPain = dmg * 3
	end
	
	if dmgInfo:IsDamageType(DMG_NERVEGAS) then
		if ply.armors.face == "mask2" or ply.PlayerClassName == "Combine" then
			dmgInfo:ScaleDamage(0)
			dmgBlood = 0
			dmgHurt = 0
			instaPain = 0
		else
			hg.organism.GasDamage(org, dmg, dmgInfo)
			dmgBlood = 0
			dmgHurt = dmg * 5
			instaPain = 0
		end
	end

	if dmgInfo:IsDamageType(DMG_ACID + DMG_POISON) then
		if not (ply.armors.face == "mask2" or ply.PlayerClassName == "Combine") then
			hg.organism.GasDamage(org, dmg, dmgInfo)
		end
		dmgBlood = dmg * 2
		dmgHurt = dmg * 5
		instaPain = dmg * 5
		immobilization = dmg * 5
	end

	if dmgInfo:IsDamageType(DMG_RADIATION) then
		dmg = dmg * 2
		hg.organism.RadDamage(org, dmg, dmgInfo)
	end

	return dmgBlood * 2, dmgHurt, instaPain / 20, immobilization
end

local util_TraceLine = util.TraceLine
local endpos = Vector(0, 0, 0)
local dir, start
local filterEnt
local tr = {
	ignoreworld = true,
	mins = Vector(-3,-3,-3),
	maxs = Vector(3,3,3),
}
local util_TraceHull = util.TraceHull

local function GetTraceDamage(ent, start, dir)
	dir = -(-dir)
	dir:Normalize()
	dir:Mul(512)
	start = -(-start)
	tr.start = start
	endpos:Set(start)
	endpos:Add(dir) --вероятнее всего х3
	tr.endpos = endpos
	--tr.filter = ent --gunius
	local traceResult = util_TraceLine(tr)
	if not traceResult.Hit then
		endpos:Set(start)
		endpos:Sub(dir)
		traceResult = util_TraceHull(tr)
	end
	return traceResult
end

hg.GetTraceDamage = GetTraceDamage

--local Organism = hg.organism
local abs = math.abs
takeRagdollDamage = function(ent, dmgInfo)
	if not ent:IsRagdoll() then return end
	local ply = hg.RagdollOwner(ent)
	if not IsValid(ply) then return end
	if ply.organism and ply.organism.godmode then return end
	local traceResult = GetTraceDamage(ent, dmgInfo:GetDamagePosition(), dmgInfo:GetDamageForce())
	--я не ебу как

	if not IsValid(ply) or not ply:Alive() then return end

	if traceResult.Hit then
		local bone = traceResult.PhysicsBone
		local hitgroup
		local bonename = ent:GetBoneName(ent:TranslatePhysBoneToBone(bone))
		if bonetohitgroup[bonename] ~= nil then hitgroup = bonetohitgroup[bonename] end
		--if RagdollDamageBoneMul[hitgroup] then dmgInfo:ScaleDamage(RagdollDamageBoneMul[hitgroup]) end
		if RagdollForceBoneMul[hitgroup] then dmgInfo:SetDamageForce(dmgInfo:GetDamageForce() * RagdollForceBoneMul[hitgroup]) end
		
		local org = ply.organism
		if dmgInfo:GetInflictor():IsWeapon() and not dmgInfo:IsDamageType(DMG_CRUSH) then
			if hitgroup == HITGROUP_LEFTARM then
				if IsValid(ent.ConsLH) then
					ent.ConsLH:Remove()
					ent.ConsLH = nil
				end
			end

			if hitgroup == HITGROUP_RIGHTARM then
				if IsValid(ent.ConsRH) then
					ent.ConsRH:Remove()
					ent.ConsRH = nil
				end
			end
		end
	end
	
	//if not dmgInfo:IsDamageType(DMG_CRUSH) then
	//	ply:SetHealth(ply:Health() - dmgInfo:GetDamage())
	//	if ply:Health() <= 0 and ply:Alive() then timer.Simple(0,function() if ply:Alive() then ply:Kill() end end) end
	//end
end

hg.takeRagdollDamage = takeRagdollDamage

local bleedSurfaces = { -- https://developer.valvesoftware.com/wiki/Material_surface_properties
	["boulder"] = true,
	["gravel"] = true,
	["rock"] = true,
	["concrete"] = true,
	["chain"] = true,
	["chainlink"] = true,
	["metalgrate"] = true,
	["glass"] = true,
	["glassbottle"] = true,
	["pottery"] = true,
	["combine_Metal"] = true,
	["cavern_rock"] = true,
	["glassfloor"] = true,
	["asphalt"] = true,
	["clay"] = true,
	["brokenglass"] = true,
	["boncretegrit"] = true,
	["glass_breakable"] = true
}

local function velocityDamage(ent, data)
	-- fractured: contacts made by an animation driving the body are not hits
	if not IsValid(ent) or ent.hgPoopSeizure or IsValid(ent.AnimModule) then return end
	local getupOwner = hg.RagdollOwner(ent)
	if IsValid(getupOwner) and (IsValid(getupOwner.GetupAnim) or getupOwner.GetupRaising) then return end

	local speed = (data.OurOldVelocity - data.TheirOldVelocity):Length()
	if speed < 350 then return end
	if data.HitEntity.Throwable then return end
	
	if !data.HitEntity:IsWorld() and data.HitEntity.lasttouched and data.HitEntity.lasttouched[ent] then
		if data.HitEntity.lasttouched[ent] + 0.5 > CurTime() then
			return
		end
	end

	data.HitEntity.lasttouched = data.HitEntity.lasttouched or {}
	data.HitEntity.lasttouched[ent] = CurTime()

	--print(data.HitObject:GetEntity():IsWorld())
	local dmg = speed / 5350 * data.DeltaTime * ((IsValid(data.HitObject) && !data.HitObject:GetEntity():IsWorld()) && math.min(data.HitObject:GetMass() / 20, 1) || 1)
	dmg = dmg * math.abs(data.OurOldVelocity:GetNormalized():Dot(data.HitNormal))
	if !data.HitObject:GetEntity():IsWorld() && !data.HitObject:GetEntity():IsRagdoll() then
		//dmg = dmg * math.max(data.HitObject:GetMass()*(speed/50000),5)
	end
	
	if !ent.organism then return end
	if dmg * 20 < 0.1 then return end
	dmg = dmg * 1.5
	local rawPhysicsDamage = dmg * 20

	dmg = math.min(dmg, 5)

	local bone
	for i = 0, ent:GetPhysicsObjectCount() do
		local phys = ent:GetPhysicsObjectNum(i)
		if phys == data.PhysObject then
			bone = i
		end
	end

	local dmgInfo = DamageInfo()
	dmgInfo:SetDamage(dmg * 20)
	local surfaceType = util.GetSurfacePropName(data["TheirSurfaceProps"])
	--[[if surfaceType and surfaceType ~= nil and bleedSurfaces[surfaceType] then
		--print(surfaceType)
		--print(bleedSurfaces[surfaceType])
		dmgInfo:SetDamageType(DMG_SLASH)
	else]]
		dmgInfo:SetDamageType(DMG_CRUSH + DMG_FALL)
	--end
	local att = data.HitObject:GetEntity():GetPhysicsAttacker(15)
	att = IsValid(att) and att or ent:GetPhysicsAttacker(15)
	dmgInfo:SetAttacker(IsValid(att) and att or IsValid(dmgInfo:GetAttacker()) and dmgInfo:GetAttacker() or game.GetWorld())
	if IsValid(att) then att.harm = dmgInfo:GetDamage() / 15 end
	-- 100 is kil
	
	local ply = hg.RagdollOwner(ent)
        if IsValid(ply) and ply.hgSprintCollisionDamageUntil and ply.hgSprintCollisionDamageUntil > CurTime() then
                dmg = dmg * (ply.hgSprintCollisionDamageMul or 0.08)
        end

	local traceResult = GetTraceDamage(ent, data.HitPos, -(data.OurOldVelocity - data.TheirOldVelocity))
	
	if not bone then
		bone = traceResult and traceResult.PhysicsBone or 0
	end

	if IsValid(att) and att:IsPlayer() and att.organism and att.organism.fear and att.organism.fear < 0 then
		att.organism.fear = 0
	end


	local hitgroup
	local bonename = ent:GetBoneName(ent:TranslatePhysBoneToBone(bone or 0))
	
	if bonetohitgroup[bonename] ~= nil then hitgroup = bonetohitgroup[bonename] end
	if RagdollDamageBoneMul[hitgroup] then dmgInfo:ScaleDamage(RagdollDamageBoneMul[hitgroup]) end

	local org = ent.organism
	if org.godmode then return end
	if hg.FullBodyExplode and !org.fullbodyexploded and hg.CanFullBodyGib and hg.CanFullBodyGib(ent, org, ply) and (speed >= full_body_physics_speed_threshold or rawPhysicsDamage >= full_body_physics_damage_threshold) then
		if hg.FullBodyExplode(ent, data.OurOldVelocity - data.TheirOldVelocity, dmgInfo) then return end
	end
	org.fearadd = org.fearadd + dmg * 0.5

	if not org.superfighter then
		if hitgroup == HITGROUP_LEFTLEG and (dmg * 3 > 0.25) then hg.organism.input_list.llegup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end--org.lleg = math.min(org.lleg + dmg, 1) end
		if hitgroup == HITGROUP_RIGHTLEG and (dmg * 3 > 0.25) then hg.organism.input_list.rlegup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end
		if hitgroup == HITGROUP_LEFTARM and (dmg * 2 > 0.2) then hg.organism.input_list.larmup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end
		if hitgroup == HITGROUP_RIGHTARM and (dmg * 2 > 0.2) then hg.organism.input_list.rarmup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end
		if hitgroup == HITGROUP_CHEST and (dmg * 3 > 0.25) then hg.organism.input_list.chest(org, bone, dmg * 3, dmgInfo) end
		if hitgroup == HITGROUP_STOMACH and (dmg * 3 > 0.25) then hg.organism.input_list.pelvis(org, bone, dmg * 3, dmgInfo) end
		local physAng = data.PhysObject:GetAngles()
		
		if hitgroup == HITGROUP_STOMACH and physAng:Forward():Dot(data.HitNormal) > 0.6 then hg.organism.input_list.spine1(org, bone, dmg * (math.random(6) == 1 and 1 or 0) * 2, dmgInfo) end -- | И В ПРАВДУ ПОЧЕМУ У НАС СПИНА ЛОМАЕТСЯ ОТ ПАДЕНИЯ НА ГРУДЬ ИЛИ ЖИВОТ...
		if hitgroup == HITGROUP_CHEST and physAng:Forward():Dot(data.HitNormal) > 0.6 then hg.organism.input_list.spine2(org, bone, dmg * (math.random(6) == 1 and 1 or 0) * 2, dmgInfo) end


		--print(dmg * 3, dmg * 80)
		if surfaceType and surfaceType ~= nil and bleedSurfaces[surfaceType] and (dmg * 3 > 0.17) and math.random(2) == 2 then
			hg.organism.AddWoundManual(ent,dmg*5,vector_origin,angle_zero,bone,CurTime() + (dmg * 250))
			--PrintTable(org.wounds)
		end
		--print(dmg)
		if dmg > 0.2 then
			org.internalBleed = org.internalBleed + (dmg * 2.5) 
		end

		if IsValid(org.owner) then org.owner:AddNaturalAdrenaline( math.min( dmg * 0.5, 4) ) end

		if hitgroup == HITGROUP_HEAD then
			local hadhelmet = IsValid(org.owner) and org.owner.armors and org.owner.armors["head"] != nil
			local head_otrub_chance = math.Clamp((dmg - head_otrub_min_damage) * head_otrub_chance_mul, 0, head_otrub_max_chance)
			local headDamageMul = hadhelmet and 0.2 or 1
			local oldSkull = org.skull
			
			hg.organism.input_list.skull(org, bone, dmg * 6 * headDamageMul * ragdoll_fall_skull_damage_mul, dmgInfo)
			hg.organism.input_list.jaw(org, bone, dmg * headDamageMul * ragdoll_fall_jaw_damage_mul, dmgInfo)
			
			org.consciousness = math.Approach(org.consciousness, 0, dmg * head_consciousness_mul * headDamageMul)
			
			local neck_not_broken = org.spine3 < 0.8
			
			//if dmg > 0.5 then
				hg.organism.input_list.spine3(org, bone, dmg * (math.random(8) == 1 and 1 or 0) * 2 * (hadhelmet and 0.5 or 1), dmgInfo)
			//end
			if dmg > head_otrub_min_damage and !hadhelmet and math.Rand(0, 1) < head_otrub_chance then
				org.needotrub = true
				org.shock = org.shock + 10
				org.consciousness = math.min(org.consciousness, head_otrub_consciousness_cap)
			end

			if neck_not_broken and org.spine3 >= 0.8 then
				hg.BreakNeck(ent)
			end

			if oldSkull < 1 and org.skull == 1 then
				net.Start("hg_bloodimpact")
				net.WriteVector(getHeadImpactPos(ent, data.HitPos))
				net.WriteVector((data.OurOldVelocity - data.TheirOldVelocity):GetNormalized() / 10)
				net.WriteFloat(math.max(dmg * ragdoll_fall_skull_break_blood_mul, 1))
				net.WriteInt(1, 8)
				net.Broadcast()
			end


		end
	else
		local sfd = org.fakePlayer and ent or ply
		if not IsValid(sfd) then return end
		if sfd:Health() > 0 then
			sfd:SetHealth(sfd:Health()-dmg * 1)
		else
			timer.Simple(0, function() if IsValid(sfd) and sfd.Kill and sfd:Alive() then sfd:Kill() end end)
			return
		end
	end

	RunHitHook(dmg * 20, ent, dmgInfo, hitgroup, ent, att.harm, {}, {})
	
	-- Right after the collision, once for all the parts that hit in this tick: dying in the
	-- middle of it (the body, the dropped guns) changes what things collide with, and that
	-- crashed the game.
	if org.isPly and ply and not org.hgThinkSoon then
		org.hgThinkSoon = true
		timer.Simple(0, function()
			org.hgThinkSoon = nil
			if not IsValid(ply) or ply.organism ~= org then return end
			hook.Run("Org Think Call", ply, org)

			if (not ply:Alive() or not org.alive) and math.Round(ply:GetInfoNum("hg_deathfadeout", 1)) == 1 then
				ply:ScreenFade(0, color_black, 1, 1)
				ply:ConCommand("soundfade 100 99999")
			end
		end)
	end

	timer.Create("send_info_org"..ent:EntIndex(),0.01,1,function()
		if !IsValid(ent) then return end

		hg.send_bareinfo(org)

		if IsValid(ply) and ply.Alive and ply:Alive() then
			ply.fullsend = true
			hg.send_organism(org, ply)
		end
	end)

	att.harm = 0

	local dmghuy = dmg * 20

	if not org.superfighter then
		org.painadd = org.painadd + dmghuy
		org.shock = org.shock + dmghuy
	else
		dmghuy = dmghuy * 0.5
	end

	//if dmghuy >= 1 then
	//	ply:SetHealth(ply:Health() - dmghuy)
	//	if ply:Health() <= 0 and ply:Alive() then ply:Kill() end
	//end
end

-- fractured: neck snapping stays off, as it was before the remorse organism
local hg_neckbreak = CreateConVar("hg_neckbreak", "0", FCVAR_ARCHIVE, "Broken necks snap: instant death and a loose head (natural spine breaks, neck break ability, admin tool)", 0, 1)

function hg.BreakNeck(ent)
	if !hg_neckbreak:GetBool() then return end
	if !IsValid(ent) or !ent.organism then return end

	local ply = ent:IsRagdoll() and hg.RagdollOwner(ent) or ent
	if IsValid(ply) and ply:Alive() then ply:Kill() end

	ent.organism.spine3 = 1
	ent:EmitSound("neck_snap_01.wav", 60, 100, 1, CHAN_AUTO)
	local target = ent
	
	timer.Simple(0.1, function()
		if !IsValid(target) then return end
		local ent = target:IsRagdoll() and target or target:GetNWEntity("RagdollDeath")

		if IsValid(ent) then
			local headBone = ent:LookupBone("ValveBiped.Bip01_Head1")
			local spineBone = ent:LookupBone("ValveBiped.Bip01_Spine2")
			if !headBone or !spineBone then return end

			ent:RemoveInternalConstraint(ent:TranslateBoneToPhysBone(headBone))

			local spine = ent:TranslateBoneToPhysBone(spineBone)
			local head = ent:TranslateBoneToPhysBone(headBone)

			local pspine = ent:GetPhysicsObjectNum(spine)
			local phead = ent:GetPhysicsObjectNum(head)
			if !IsValid(pspine) or !IsValid(phead) then return end

			local lpos, lang = WorldToLocal(phead:GetPos() + phead:GetAngles():Forward() * -2 + phead:GetAngles():Up() * -1.5, angle_zero, pspine:GetPos(), pspine:GetAngles())
			
			phead:SetPos(pspine:GetPos() + pspine:GetAngles():Forward() * 12.9 + pspine:GetAngles():Right() * -1)

			local cons = constraint.AdvBallsocket(ent, ent, spine, head, lpos, nil, 0, 0, -55, -90, -50, 55, 35, 50, 0, 0, 0, 0, 0)
		end
	end)
end

hook.Add("OnAmputateLimb", "amputate_cuffs", function(org, ent, limb)
	if (limb == "larm" or limb == "rarm") and (org.handcuffed and ent:GetNetVar("handcuffed", false)) then
		if ent.handcuffs then
			if IsValid(ent.handcuffs[1]) then ent.handcuffs[1]:Remove() end
			if IsValid(ent.handcuffs[2]) then ent.handcuffs[2]:Remove() end
			ent.handcuffed = false
		end

		local ply = hg.RagdollOwner(ent)
		org.handcuffed = false
		ent:SetNetVar("handcuffed", false)
		if ply then ply:SetNetVar("handcuffed", false) end

		local cuffs = ents_Create("weapon_handcuffs")
		cuffs:SetPos(ent:GetPos())
		cuffs.IsSpawned = true
		cuffs.init = true
		cuffs:Spawn()
	end
end)

hook.Add("OnAmputateLimb", "amputate_flashlight", function(org, ent, limb)
	local inv = ent:GetNetVar("Inventory", {})
	if limb == "larm" and inv["Weapons"] and inv["Weapons"]["hg_flashlight"] and ent:GetNetVar("flashlight", false) then
		local flashlight = ents.Create("hg_flashlight")
		flashlight:SetPos(ent:EyePos())
		flashlight:SetAngles(ent:EyeAngles())
		flashlight:Spawn()
		flashlight:SetNetVar("enabled", ent:GetNetVar("flashlight",false))
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) then
			phys:ApplyForceCenter(ent:GetAimVector() * 150 * phys:GetMass())
		end
		ent:SetNetVar("flashlight",false)
		inv["Weapons"]["hg_flashlight"] = nil
		ent:SetNetVar("Inventory", inv)
	end
end)

hg.velocityDamage = velocityDamage

-- fractured: DeltaTime is the time since the body last touched the same thing, whichever part
-- of it did. In a fall the first part to meet the ground was the only one that was hurt, and
-- a drop of 25 metres cost a bruised leg. In a hard landing every part counts, once.
local LAND_FROM, LAND_FULL = 470, 800 -- units/s into the ground: none of the other parts, all of them
local LAND_DEAD = 1080
local cvFall
local function Landing(ragdoll, data)
	if not data.HitEntity:IsWorld() then return end
	local speed = math.abs((data.OurOldVelocity - data.TheirOldVelocity):Dot(data.HitNormal))
	if speed <= LAND_FROM then return end
	local ply = hg.RagdollOwner(ragdoll)
	if not IsValid(ply) or ply.FakeRagdoll ~= ragdoll or not ply:Alive() or ply.zcNoFall or ply:HasGodMode() then return end
	if IsValid(ragdoll.AnimModule) or IsValid(ply.GetupAnim) or ply.GetupRaising then return end
	local org = ragdoll.organism
	if not org or org.godmode then return end
	cvFall = cvFall or GetConVar("hg_falldamage")
	local mul = cvFall and cvFall:GetFloat() or 1
	if mul <= 0 then return end

	local now = CurTime()
	local parts = ragdoll.hgLandParts
	if not parts then parts = {} ragdoll.hgLandParts = parts end
	local id = -1
	for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
		if ragdoll:GetPhysicsObjectNum(i) == data.PhysObject then id = i break end
	end
	if (parts[id] or 0) > now then return end
	parts[id] = now + 1

	-- what it does to the whole of you, once a landing
	if speed > 620 and (ragdoll.hgLandNext or 0) < now then
		ragdoll.hgLandNext = now + 1
		local k = (speed - LAND_FROM) / (LAND_DEAD - LAND_FROM)
		-- head over heels off a ledge: nothing about that landing was ready for it
		if ragdoll.hgFalling or (ragdoll.hgFellAt or -10) > now - 0.5 then k = k * 1.9 end
		org.painadd = org.painadd + 40 * k * mul
		org.shock = org.shock + 22 * k * mul
		if k > 0.45 then org.internalBleed = org.internalBleed + (k - 0.45) * 7 * mul end
		if k > 0.8 then
			org.consciousness = math.max(org.consciousness - (k - 0.5) * mul, 0)
			org.needotrub = true
		end
		if k >= 1 and k * mul >= 1 then
			org.brain = math.min((org.brain or 0) + (k - 0.4) * mul, 1)
			if k * mul > 1.15 then timer.Simple(0, function() if IsValid(ply) and ply:Alive() and ply.organism == org then ply:Kill() end end) end
		end
	end
	return math.Clamp((speed - LAND_FROM) / (LAND_FULL - LAND_FROM), 0, 1) * mul
end

hook.Add("Ragdoll Collide", "organism", function(ragdoll, data)
	if ragdoll == data.HitEntity then return end
	if not ragdoll:IsRagdoll() then return end
	local land = Landing(ragdoll, data)
	if land and land > data.DeltaTime then data.DeltaTime = land end
	if data.DeltaTime < 0.25 then return end
	if data.HitEntity:IsPlayerHolding() then return end

	-- fractured: a pile of gibs hitting one body in a tick ran this chain for each of them.
	-- Only for loose things: the ground hits every part of a falling body in the same
	-- tick, and the first soft touch must not swallow the hard ones after it.
	if not data.HitEntity:IsWorld() then
		local now = CurTime()
		if (ragdoll.hgVelDamageNext or 0) > now then return end
		ragdoll.hgVelDamageNext = now + 0.05
	end

	velocityDamage(ragdoll, data)
	--if data.Speed < 250 then return end
	--if data.HitEntity:IsPlayer() then hg.Fake(data.HitEntity) end
end)

hook.Add("Player Spawn", "huyhuyhuy22", function(ply)
	if OverrideSpawn then return end

	--local wnds = table.Copy(ply.wounds)
	--local artwnds = table.Copy(ply.arterialwounds)
	ply.HitBones = {}
	ply.AddForceRag = {}

	ply.wounds = nil
	ply.arterialwounds = nil

	ply.wounds = {}
	ply.arterialwounds = {}
	ply.IntestinesGibbed = nil

	timer.Simple(0, function()
		if !IsValid(ply) or !ply.organism then return end
		ply.organism.gibhealth = nil
		ply.organism.stomachgibbed = false
		ply.organism.fullbodyexploded = false
		ply.fullbodyexploded = nil
	end)
end)

hook.Add("Player Getup", "huyhhgss", function(ply)
	if ply.callback_physics then ply:RemoveCallback("PhysicsCollide",ply.callback_physics) ply.callback_physics = nil end
	
	ply.callback_physics = ply:AddCallback("PhysicsCollide",function(ply,data)
		if not IsValid(data.HitEntity) or data.HitEntity:IsPlayerHolding() then return end
		if ply:GetGroundEntity() == data.HitEntity then return end
		-- fractured: a body you just hit falls against you: that never knocks you down
		local hitOwner = data.HitEntity:IsRagdoll() and hg.RagdollOwner(data.HitEntity) or nil
		hitOwner = IsValid(hitOwner) and hitOwner or data.HitEntity
		if hitOwner.hgLastHitBy == ply and (hitOwner.hgLastHitAt or 0) + 3 > CurTime() then return end
		if data.TheirOldVelocity:Length() < 50 then return end
		--if data.DeltaTime < 0.25 then return end
		local vel = data.TheirOldVelocity
		
		local needed = (data.HitEntity:IsRagdoll() and 200 or 4000)
		local force = vel:Length() * (data.HitObject:GetEntity():GetPhysicsObject():GetMass() / 24)
		if (force) > needed then 
			if ply:IsBerserk() then -- unstoppable
				return
			end
			local ent = data.HitObject:GetEntity()
			if ent:IsRagdoll() and hg.RagdollOwner(ent) then
				local attacker = hg.RagdollOwner(ent)
				hook.Run("ZC_SomeoneGetFallBy",attacker,ply)
				--attacker.Guilt = attacker.Guilt or 0
				--attacker.Guilt = attacker.Guilt < 4 and 5 or attacker.Guilt 
				--print(attacker.Guilt)
			end
			timer.Simple(0, function()
				hg.LightStunPlayer(ply,math.min(force / needed,4)) 
			end)
		end
	end)
end)

--local PLAYER = FindMetaTable("PLAYER")
--function PLAYER:ApplyPain(number)
	--self.organism.painadd = self.organism.painadd + number
--end

function hg.VehicleHitFunc(ent, tr, bullet, details)
	local maxdmg = 0
	local penetration = true
	local bulletPenetration = bullet and bullet.Penetration or 0

	for i, detail in pairs(details) do
		local lpos, lang, mins, maxs = detail.lpos, detail.lang, detail.mins, detail.maxs

		if detail.boxcalc then
			lpos, lang, mins, maxs = detail.boxcalc(ent)
		end
		
		if !lpos then continue end

		local pos, ang = LocalToWorld(lpos, lang, ent:GetPos(), ent:GetAngles())

		local hitpos, hitnormal, frac = util.IntersectRayWithOBB(tr.HitPos, tr.Normal * 1000, pos, ang, mins, maxs)
		
		debugoverlay.BoxAngles(pos, mins, maxs, ang, 1, color_white)
		debugoverlay.Line(tr.HitPos, tr.HitPos + tr.Normal * 1000, 1, color_white, true)
		
		if hitpos then
			maxdmg = math.max(maxdmg, detail.dmgmul)
			penetration = penetration and detail.penetration < bulletPenetration

			-- maybe some other effects
		end
	end
	
	return penetration, maxdmg
end

local defaultEngineMins = Vector(-25, -35, -8)
local defaultEngineMaxs = Vector(35, 35, 35)
local defaultEngineOffset = Vector(65, 0, 0)
hg.vehicledetails = {
	["prop_vehicle_prisoner_pod"] = {},
	["default"] = {
		{
			name = "engine",
			dmgmul = 1, -- how much to damage the vehicle
			penetration = 20, -- will be penetrated with calibers higher than this (damage will still apply)
			boxcalc = function(ent)
				-- we need to calculate the approximate position of the engine
				-- it is usually between 2 front wheels, so let's search for them

				local engineoffset = lpos
				if ent.IsGlideVehicle then
					if ent.wheelCount >= 2 then
						local w1 = ent.wheels[1]
						local w2 = ent.wheels[2]

						local middle = (w2:GetPos() - w1:GetPos()) * 0.5 + w1:GetPos()

						local lpos, _ = WorldToLocal(middle, angle_zero, ent:GetPos(), ent:GetAngles())
					
						engineoffset = lpos
					end
				end

				-- not a glide vehicle, skip to defaults
				return engineoffset, angZero, defaultEngineMins, defaultEngineMaxs
			end
		},
	},
	["gtav_infernus"] = {
		{
			name = "engine",
			dmgmul = 1,
			penetration = 20,
			lpos = Vector(-65, 0, 5),
			lang = Angle(0, 0, 0),
			mins = Vector(-25, -35, -12),
			maxs = Vector(35, 35, 10)
		},
	},
	["gtav_dukes"] = {
		{
			name = "engine",
			dmgmul = 1,
			penetration = 20,
			lpos = Vector(65, 0, 0),
			lang = Angle(0, 0, 0),
			mins = Vector(-25, -35, -12),
			maxs = Vector(35, 35, 10)
		},
	},
}

hook.Add("Think", "jajaja", function()
	if hg_developer:GetBool() then
		for i, ent in pairs(ents.GetAll()) do
			if !ent:IsVehicle() then continue end
			
			local details = hg.GetVehicleDetails(ent)

			if details then
				for i, detail in pairs(details) do
					local lpos, lang, mins, maxs = detail.lpos, detail.lang, detail.mins, detail.maxs
					
					if detail.boxcalc then
						lpos, lang, mins, maxs = detail.boxcalc(ent)
					end

					if !lpos then continue end

					local pos, ang = LocalToWorld(lpos, lang, ent:GetPos(), ent:GetAngles())
										
					debugoverlay.BoxAngles(pos, mins, maxs, ang, 0.1, color_white)
				end
			end
		end
	end
end)

function hg.GetVehicleDetails(ent)
	return hg.vehicledetails[ent:GetClass()] or hg.vehicledetails["default"]
end

function hg.VehiclePenetration(ent, tr, bullet)
	local details = hg.GetVehicleDetails(ent)
	
	return hg.VehicleHitFunc(ent, tr, bullet, details)
end
