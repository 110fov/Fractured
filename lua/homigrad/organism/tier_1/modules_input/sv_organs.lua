--local Organism = hg.organism
local function isCrush(dmgInfo)
	return not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH + DMG_BLAST)
end

local function damageOrgan(org, dmg, dmgInfo, key)
	local prot = math.max(0.3 - org[key],0)
	local oldval = org[key]
	org[key] = math.Round(math.min(org[key] + dmg * (isCrush(dmgInfo) and 1 or 3), 1), 3)
	
	//local damage = org[key] - oldval
	//dmgInfo:SetDamage(dmgInfo:GetDamage() + (damage * 5))

	dmgInfo:ScaleDamage(0.8)

	return 0//isCrush(dmgInfo) and 0 or prot
end

local input_list = hg.organism.input_list
input_list.heart = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.heart

	local result = damageOrgan(org, dmg * 0.3, dmgInfo, "heart")
	local delta = org.heart - oldDmg

	hg.AddHarmToAttacker(dmgInfo, delta * 10, "Heart damage harm")
	
	org.shock = org.shock + dmg * 20
	org.painadd = org.painadd + dmg * 18
	org.internalBleed = org.internalBleed + delta * 10
	org.heartStrain = math.Clamp((org.heartStrain or 0) + delta * 1.4, 0, 1)
	if hg.organism.AddCardiacStress then hg.organism.AddCardiacStress(org, delta * (dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and 2.4 or 1.2)) end
	if delta > 0.08 and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH) and math.Rand(0, 1) < math.Clamp(delta * 1.8, 0, 0.75) and hg.organism.StartFibrillation then hg.organism.StartFibrillation(org) end

	return result
end

input_list.liver = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.liver
	local prot = math.max(0.3 - org.liver,0)
	
	hg.AddHarmToAttacker(dmgInfo, (org.liver - oldDmg) * 3, "Liver damage harm")
	
	org.shock = org.shock + dmg * 20
	org.painadd = org.painadd + dmg * 35
	
	org.liver = math.min(org.liver + dmg, 1)
	local harmed = (org.liver - oldDmg)
	if org.analgesia < 0.4 and harmed >= 0.2 then
		timer.Simple(0, function()
			if harmed > 0 then -- wtf? whatever
				hg.StunPlayer(org.owner,2)
			else
				hg.LightStunPlayer(org.owner,2)
			end
		end)
	end

	org.internalBleed = org.internalBleed + harmed * 4
	if hg.LiverTorn then hg.LiverTorn(org, harmed, dmgInfo) end -- it comes up (sh_puke.lua)
	
	dmgInfo:ScaleDamage(0.8)

	return 0
end

input_list.stomach = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.stomach

	local result = damageOrgan(org, dmg, dmgInfo, "stomach")

	hg.AddHarmToAttacker(dmgInfo, (org.stomach - oldDmg) * 2, "Stomach damage harm")
	
	org.internalBleed = org.internalBleed + (org.stomach - oldDmg) * 2
	return result
end

input_list.intestines = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.intestines

	local result = damageOrgan(org, dmg, dmgInfo, "intestines")

	hg.AddHarmToAttacker(dmgInfo, (org.intestines - oldDmg) * 2, "Intestines damage harm")

	org.internalBleed = org.internalBleed + (org.intestines - oldDmg) * 2
	return result
end

local brainLobeProfiles = {
	brainFrontal = {brain = 0.8, consciousness = 1.2, disorientation = 1.5, shock = 2, pain = 7, hemorrhage = 0.6},
	brainParietal = {brain = 0.7, consciousness = 1.4, disorientation = 2.2, shock = 2.5, pain = 8, hemorrhage = 0.7},
	brainTemporal = {brain = 0.9, consciousness = 1.1, disorientation = 1.3, shock = 2.5, pain = 8, hemorrhage = 0.9},
	brainOccipital = {brain = 0.75, consciousness = 1.3, disorientation = 1.1, shock = 2, pain = 7, hemorrhage = 0.75}
}

local function getBrainLobeDamage(org)
	return math.min(org.brainFrontal or 0, 0.2) + math.min(org.brainParietal or 0, 0.2) + math.min(org.brainTemporal or 0, 0.2) + math.min(org.brainOccipital or 0, 0.2)
end

local function addBrainHemorrhage(org, amount, rate)
	org.brainHemorrhage = math.min((org.brainHemorrhage or 0) + amount, 1)
	org.brainBleedRate = math.min((org.brainBleedRate or 0) + (rate or amount * 0.0015), 0.008)
end

hg.organism.AddBrainHemorrhage = addBrainHemorrhage

-- A bullet that went into the head (helmets that stopped it do not count, sv_input.lua).
-- Every lobe only counts up to a fifth, so a head that was shot through already took
-- nothing more: four shots into the forehead and they lived. Now the first one may be
-- survived, the second hardly ever, the third never
function hg.organism.CountHeadShot(org, throughBrain)
	if org.hgBrainShotAt == CurTime() then return end -- pellets of one shell
	org.hgBrainShotAt = CurTime()
	org.hgBrainShots = (org.hgBrainShots or 0) + 1
	local n = org.hgBrainShots
	local add = n == 1 and (throughBrain and math.Rand(0.14, 0.34) or math.Rand(0.03, 0.1)) or n == 2 and math.Rand(0.3, 0.55) or 1
	org.brain = math.min((org.brain or 0) + add, 1)
	org.consciousness = math.Approach(org.consciousness or 1, 0, n == 1 and 0.4 or 1)
end

local function damageBrainLobe(org, bone, dmg, dmgInfo, key, hit)
	-- fractured: a cut/stab on the throat is not a brain hit (sh_neck_slash)
	if hg.IsNeckSlashHit and hg.IsNeckSlashHit(org, dmgInfo, hit) then return 0 end
	local profile = brainLobeProfiles[key]
	if not profile then return 0 end
	if dmgInfo:IsDamageType(DMG_BLAST) then dmg = dmg / 50 end

	local oldBrainLobeDamage = getBrainLobeDamage(org)
	local oldDmg = org[key] or 0
	local result = damageOrgan(org, dmg, dmgInfo, key)
	local delta = (org[key] or 0) - oldDmg

	org.brain = math.min((org.brain or 0) + (getBrainLobeDamage(org) - oldBrainLobeDamage) * 1.5, 1)
	org.consciousness = math.Approach(org.consciousness, 0, delta * profile.consciousness)
	org.disorientation = org.disorientation + delta * profile.disorientation
	org.shock = org.shock + dmg * profile.shock
	org.painadd = org.painadd + dmg * profile.pain

	hg.AddHarmToAttacker(dmgInfo, delta * 15, key .. " damage harm")

	local penetrating = dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT)
	local impact = dmgInfo:IsDamageType(DMG_CLUB + DMG_BLAST + DMG_CRUSH)
	local hemorrhageChance = penetrating and math.Clamp(0.3 + delta * 1.6, 0, 0.95) or impact and math.Clamp(0.04 + delta * profile.hemorrhage, 0, 0.65) or 0.02
	if delta > 0 and math.Rand(0, 1) <= hemorrhageChance then
		addBrainHemorrhage(org, delta * profile.hemorrhage, delta * (penetrating and 0.003 or 0.0012))
	end

	if key == "brainTemporal" and delta > 0.02 and math.random(2) == 1 and IsValid(org.owner) and org.owner.AddTinnitus then
		org.owner:AddTinnitus(math.Clamp(delta * 35, 1.5, 12), true)
	end

	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then
		local dmgPos = dmgInfo:GetDamagePosition()
		local dirCool = dmgInfo:GetDamageForce():GetNormalized()
		local effdata = EffectData()
		effdata:SetOrigin(dmgPos)
		effdata:SetRadius(dmg / 10)
		effdata:SetMagnitude(dmg / 10)
		effdata:SetScale(1)
		util.Effect("BloodImpact", effdata)

		local ent = hg.GetCurrentCharacter(org.owner)
		if IsValid(ent) and ent.organism and not ent.organism.SpawnedBrainChunks and math.random(5) == 1 then
			SpawnMeatGore(ent, dmgPos + dirCool * 5, 3, dirCool * 1000, 0.4)
			ent.organism.SpawnedBrainChunks = true
		end
	end

	if org.brain >= 0.01 and delta > 0.01 and math.random(3) == 1 then
		org.shock = 70
		org.hgFencingAt = CurTime() -- fencing response if this knocks them out (sv_posture_force.lua)
	end

	return result
end

input_list.brainFrontal = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return damageBrainLobe(org, bone, dmg, dmgInfo, "brainFrontal", hit) end
input_list.brainParietal = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return damageBrainLobe(org, bone, dmg, dmgInfo, "brainParietal", hit) end
input_list.brainTemporal = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return damageBrainLobe(org, bone, dmg, dmgInfo, "brainTemporal", hit) end
input_list.brainOccipital = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return damageBrainLobe(org, bone, dmg, dmgInfo, "brainOccipital", hit) end
input_list.brain = input_list.brainFrontal

local brainLobes = {
	brainFrontal = true,
	brainParietal = true,
	brainTemporal = true,
	brainOccipital = true,
	brain = true
}

hook.Add("PreTraceOrganBulletDamage", "hg_skull_melee_penetration", function(org, bone, dmg, dmgInfo, box, dir, hit, ricochet, organ, hook_info)
	if not organ or not hook_info then return end
	if not brainLobes[organ[1]] then return end
	if not dmgInfo:IsDamageType(DMG_SLASH + DMG_CLUB) then return end

	local skull = org.skull or 0
	if skull >= 1 then return end

	local chance = math.Clamp(0.04 + skull * 0.18 + dmg * 0.025, 0, 0.28)
	if math.Rand(0, 1) > chance then hook_info.restricted = true end
end)

hook.Add("HomigradDamage", "BrainHemorrhageTrauma", function(ply, dmgInfo, hitgroup)
	local org = ply.organism
	if not org or hitgroup ~= HITGROUP_HEAD or not org.skull then return end
	if org.skull < 0.7 then return end

	local chance = dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and 0.2 or dmgInfo:IsDamageType(DMG_CLUB + DMG_BLAST + DMG_CRUSH) and 0.08 or 0
	chance = chance + math.max(org.skull - 0.7, 0) * 0.35
	if math.Rand(0, 1) <= chance then
		addBrainHemorrhage(org, math.Rand(0.015, 0.05), math.Rand(0.0002, 0.001))
	end
end)

local angZero = Angle(0, 0, 0)
local vecZero = Vector(0, 0, 0)
local function getlocalshit(ent, bone, dmgInfo, dir, hit)
	if IsValid(ent) and bone then
		local ent = IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent
		local bonePos, boneAng = ent:GetBonePosition(bone)
		local dmgPos = not isbool(hit) and hit or bonePos
		
		local localPos, localAng = WorldToLocal(dmgPos, angZero, bonePos, boneAng)
		local _, dir2 = WorldToLocal(vecZero, dir:Angle(), vecZero, boneAng)
		dir2 = dir2:Forward()
		return localPos, localAng, dir2
	end
end

local arterySize = {
	["arteria"] = 14,
	["rarmartery"] = 6,
	["larmartery"] = 6,
	["rwristartery"] = 6,
	["lwristartery"] = 6,
	["lfibularartery"] = 2,
	["rfibularartery"] = 2,
	["rlegartery"] = 9,
	["llegartery"] = 9,
	["spineartery"] = 10,
}

local arteryMessages ={
	"I can feel blood rushing from my neck...",
	"My neck.. it's... pumping out blood.",
	"I'm bleeding out of my neck!"
}

local slashToArtery = {
	["rarmup"] = "rarmartery",
	["rarmdown"] = "rarmartery",
	["larmup"] = "larmartery",
	["larmdown"] = "larmartery",
	["rlegup"] = "rlegartery",
	["rlegdown"] = "rlegartery",
	["llegup"] = "llegartery",
	["llegdown"] = "llegartery",
}

local function getArteryChanceMul(dmgInfo)
	local inflictor = dmgInfo:GetInflictor()
	return IsValid(inflictor) and inflictor.ArteryChance or 1
end

local limbArteryAmp = {
	larmartery = "larmamputated", rarmartery = "rarmamputated",
	lwristartery = "larmamputated", rwristartery = "rarmamputated",
	llegartery = "llegamputated", rlegartery = "rlegamputated",
	lfibularartery = "llegamputated", rfibularartery = "rlegamputated",
}

-- fractured: the opened carotid (neck cut, fiberwire, neck shot): flags for the
-- hud / neck system and the gasping loop
local function popHeadArtery(org, owner)
	if not owner:IsPlayer() or not owner:Alive() then return end
	org.headArteryPopped = true
	org.disorientation = math.max(org.disorientation or 0, 1.5)
	owner.HG_HeadArteryPopped = true
	owner:SetNWBool("HG_HeadArteryPopped", true)

	local body = hg.GetCurrentCharacter(owner)
	if IsValid(body) then body:EmitSound("agonal/agonal.mp3", 60, math.random(94, 102), 0.8, CHAN_VOICE) end

	local id = "HG_HeadArteryAgonal" .. owner:EntIndex()
	if timer.Exists(id) then return end
	timer.Create(id, math.Rand(6, 9), 0, function()
		local org2 = IsValid(owner) and owner:Alive() and owner.organism
		if not org2 or not org2.headArteryPopped then timer.Remove(id) return end
		if org2.otrub or org2.heartstop or not org2.alive then return end
		local body2 = hg.GetCurrentCharacter(owner)
		if IsValid(body2) then body2:EmitSound("agonal/agonal.mp3", 60, math.random(92, 100), 0.75, CHAN_VOICE) end
	end)
end

local function clearHeadArtery(ply)
	if not IsValid(ply) then return end
	ply.HG_HeadArteryPopped = nil
	ply:SetNWBool("HG_HeadArteryPopped", false)
	timer.Remove("HG_HeadArteryAgonal" .. ply:EntIndex())
end
hook.Add("PlayerSpawn", "HG_HeadArteryReset", clearHeadArtery)
hook.Add("PlayerDeath", "HG_HeadArteryReset", clearHeadArtery)

local function hitArtery(artery, org, dmg, dmgInfo, boneindex, dir, hit, force)
	if not force then
		if isCrush(dmgInfo) then return 1 end
		-- fractured: blades have their own rolls and animations (sh_neck_slash,
		-- sh_arm_artery, sh_leg_artery). The organ trace opening the same artery a
		-- second time skipped those, so through the trace only bullets do it.
		if not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and (artery == "arteria" or limbArteryAmp[artery]) then
			return artery == "arteria" and 1 or 0
		end
		-- a bullet through a player's neck: sh_neck_slash.lua rolls for it
		if artery == "arteria" and IsValid(org.owner) and org.owner:IsPlayer() then
			org.owner.hgCarotidShotAt = CurTime()
			return 0
		end
	end
	if dmgInfo:IsDamageType(DMG_BLAST) then return 1 end
	if not force and dmgInfo:IsDamageType(DMG_SLASH) and dmg < 2 then
		local arteryChanceMul = getArteryChanceMul(dmgInfo)
		local arteryChance = arteryChanceMul >= 2 and 1 or math.Clamp(0.2 * arteryChanceMul, 0, 1)

		if math.Rand(0, 1) > arteryChance then return end
	end
	org.painadd = org.painadd + dmg * 1
	if org[artery] == 1 then return 0 end
	if limbArteryAmp[artery] and org[limbArteryAmp[artery]] then return end

	if artery ~= "arteria" then
		hg.AddHarmToAttacker(dmgInfo, 4, "Random artery punctured harm")//((1 - org[artery]) - math.max((1 - org[artery]) - dmg,0)) / 4
	else
		if org.isPly and not org.otrub then
			org.owner:Notify(table.Random(arteryMessages), true, "arteria", 0)
		end
		
		hg.AddHarmToAttacker(dmgInfo, 15, "Carotid artery punctured harm")
	end

	local owner = org.owner
	local bonea = isstring(boneindex) and owner:LookupBone(boneindex)
	local localPos, localAng, dir2 = getlocalshit(owner, bonea, dmgInfo, dir, hit)
	if not dir2 then return 0 end -- this model has no such bone

	org[artery] = 1

	if artery == "arteria" then popHeadArtery(org, owner) end
	if hg.PlayArteryCutSound then
		local body = hg.GetCurrentCharacter(owner)
		hg.PlayArteryCutSound(owner, isvector(hit) and hit or (IsValid(body) and body or owner):GetPos())
	end

	-- the ankle artery is small and low pressure: a short spurt, not a jet
	local spray = (artery == "lfibularartery" or artery == "rfibularartery") and 32 or 100
	table.insert(org.arterialwounds, {arterySize[artery], localPos, localAng, boneindex, CurTime(), dir2 * spray, artery, CurTime()})
	owner:SetNetVar("arterialwounds", org.arterialwounds)
	--if IsValid(owner:GetNWEntity("RagdollDeath")) then owner:GetNWEntity("RagdollDeath"):SetNetVar("wounds",org.arterialwounds) end
	return 0
end

hook.Add("PreTraceOrganBulletDamage", "hg_melee_artery_chance", function(org, bone, dmg, dmgInfo, box, dir, hit, ricochet, organ)
	if not dmgInfo:IsDamageType(DMG_SLASH) then return end

	local artery = organ and slashToArtery[organ[1]]
	if not artery then return end
	if getArteryChanceMul(dmgInfo) <= 1 then return end

	local arteryChance = math.Clamp(getArteryChanceMul(dmgInfo) - 1, 0, 1)
	if math.Rand(0, 1) > arteryChance then return end

	hitArtery(artery, org, dmg, dmgInfo, box[6], dir, hit)
end)

input_list.arteria = function(org, bone, dmg, dmgInfo, boneindex, dir, hit)
	return hitArtery("arteria", org, dmg, dmgInfo, "ValveBiped.Bip01_Neck1", dir, hit)
end

-- Trusted cut: the neck slash / fiberwire already decided that it opens.
function hg.organism.ForceCarotid(org, dmg, dmgInfo, dir, hit)
	if not org or not IsValid(org.owner) then return end
	return hitArtery("arteria", org, tonumber(dmg) or 14, dmgInfo, "ValveBiped.Bip01_Neck1", dir, hit, true)
end

-- side: "lleg" / "rleg". Trusted: sh_leg_artery.lua already rolled the chance.
function hg.organism.ForceFibular(org, side, attacker, pos, dir)
	if not org or not IsValid(org.owner) then return false end
	local artery = side == "lleg" and "lfibularartery" or "rfibularartery"
	if (org[artery] or 0) >= 1 then return false end
	local owner = org.owner
	local dmg = DamageInfo()
	dmg:SetDamage(5)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetDamageForce(vector_origin)
	dmg:SetAttacker(IsValid(attacker) and attacker or owner)
	dmg:SetInflictor(owner)
	if isvector(pos) then dmg:SetDamagePosition(pos) end
	if not isvector(dir) or dir:IsZero() then dir = Vector(0, 0, -1) end
	hitArtery(artery, org, 5, dmg, side == "lleg" and "ValveBiped.Bip01_L_Calf" or "ValveBiped.Bip01_R_Calf", dir, isvector(pos) and pos or false, true)
	return (org[artery] or 0) >= 1
end

input_list.rwristartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("rwristartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.lwristartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("lwristartery", org, dmg, dmgInfo, boneindex, dir, hit) end
-- the ankle artery is opened only by ForceFibular
input_list.lfibularartery = function() return 1 end
input_list.rfibularartery = function() return 1 end

input_list.rarmartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("rarmartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.larmartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("larmartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.rlegartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("rlegartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.llegartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("llegartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.spineartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("spineartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.eyeL = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.eyeL or 0
	dmg = dmg * 0.4
	org.eyeL = math.min((org.eyeL or 0) + dmg, 1)

	hg.AddHarmToAttacker(dmgInfo, dmg * 5, "Left eye damage harm")
	org.painadd = org.painadd + dmg * 20
	org.shock = org.shock + dmg * 10
	
	dmgInfo:ScaleDamage(0.8)
	return 0
end

input_list.eyeR = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.eyeR or 0
	dmg = dmg * 0.4
	org.eyeR = math.min((org.eyeR or 0) + dmg, 1)

	hg.AddHarmToAttacker(dmgInfo, dmg * 5, "Right eye damage harm")
	org.painadd = org.painadd + dmg * 20
	org.shock = org.shock + dmg * 10
	
	dmgInfo:ScaleDamage(0.8)
	return 0
end

-- a lung that is torn open by something with force behind it: you feel it (homigrad/sh_chest_shot.lua)
local function ChestShot(org, side, was, dmg, dmgInfo)
	local bullet = dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT)
	if was >= 0.5 or org[side][2] < 0.5 or dmg < 0.4 or not (bullet or dmgInfo:IsDamageType(DMG_SLASH)) or not hg.ChestShot then return end
	local by = dmgInfo:GetAttacker()
	local from = IsValid(by) and by:GetPos() or dmgInfo:GetDamagePosition()
	local owner = org.owner
	-- (when all of this damage is dealt with: they may be dead or down by then)
	timer.Simple(0.05, function() if IsValid(owner) then hg.ChestShot(owner, side == "lungsL" and "L" or "R", from, bullet) end end)
end

input_list.lungsL = function(org, bone, dmg, dmgInfo)
	local open = org.lungsL[2]
	local prot = math.max(0.3 - org.lungsL[1],0)
	local oldval = org.lungsL[1]

	hg.AddHarmToAttacker(dmgInfo, (dmg * 0.25), "Lung left damage harm")

	org.lungsL[1] = math.min(org.lungsL[1] + dmg / 4, 1)
	if (dmgInfo:IsDamageType(DMG_BULLET+DMG_SLASH+DMG_BUCKSHOT)) or (math.random(3) == 1) then org.lungsL[2] = math.min(org.lungsL[2] + dmg * 1, 1) end

	org.internalBleed = org.internalBleed + (org.lungsL[1] - oldval) * 2
	ChestShot(org, "lungsL", open, dmg, dmgInfo)
	
	dmgInfo:ScaleDamage(0.8)

	return 0//isCrush(dmgInfo) and 1 or prot
end

input_list.lungsR = function(org, bone, dmg, dmgInfo)
	local open = org.lungsR[2]
	local oldval = org.lungsR[1]

	hg.AddHarmToAttacker(dmgInfo, (dmg * 0.25), "Lung right damage harm")

	org.lungsR[1] = math.min(org.lungsR[1] + dmg / 4, 1)
	if (dmgInfo:IsDamageType(DMG_BULLET+DMG_SLASH+DMG_BUCKSHOT)) or (math.random(3) == 1) then org.lungsR[2] = math.min(org.lungsR[2] + dmg * 1, 1) end

	org.internalBleed = org.internalBleed + (org.lungsR[1] - oldval) * 2
	ChestShot(org, "lungsR", open, dmg, dmgInfo)

	dmgInfo:ScaleDamage(0.8)

	return 0//isCrush(dmgInfo) and 1 or prot
end

input_list.trachea = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.trachea

	if dmgInfo:IsDamageType(DMG_BLAST) then dmg = dmg / 5 end

	local result = damageOrgan(org, dmg * 2, dmgInfo, "trachea")

	hg.AddHarmToAttacker(dmgInfo, (org.trachea - oldDmg) * 8, "Trachea damage harm")

	//org.internalBleed = org.internalBleed + dmg * 2

	return result
end
