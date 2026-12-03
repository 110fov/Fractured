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

	hg.AddHarmToAttacker(dmgInfo, (org.heart - oldDmg) * 10, "Heart damage harm")
	
	org.shock = org.shock + dmg * 20
	org.internalBleed = org.internalBleed + (org.heart - oldDmg) * 10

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

input_list.brain = function(org, bone, dmg, dmgInfo)
	if dmgInfo:IsDamageType(DMG_BLAST) then dmg = dmg / 50 end
	local oldDmg = org.brain
	local result = damageOrgan(org, dmg * 1, dmgInfo, "brain")

	hg.AddHarmToAttacker(dmgInfo, (org.brain - oldDmg) * 15, "Brain damage harm")

	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then
		org.headOpened = true

		local dmgPos = dmgInfo:GetDamagePosition()
		local dirCool = dmgInfo:GetDamageForce():GetNormalized()

		local effdata = EffectData()
		effdata:SetOrigin(dmgPos)
		effdata:SetRadius(dmg / 10)
		effdata:SetMagnitude(dmg / 10)
		effdata:SetScale(1)
		util.Effect("BloodImpact",effdata)

		local ent = hg.GetCurrentCharacter(org.owner)
		
		if !ent.organism.SpawnedBrainChunks and math.random(5) == 1 then
			SpawnMeatGore(ent, dmgPos + dirCool * 5, 3, dirCool * 1000, 0.4)
			ent.organism.SpawnedBrainChunks = true
		end
	end

	if org.brain >= 0.01 and (org.brain - oldDmg) > 0.01 and math.random(3) == 1 then
		--hg.applyFencingToPlayer(org.owner, org)
		org.shock = 70

		timer.Simple(0.1, function()
			local rag = hg.GetCurrentCharacter(org.owner)

			if IsValid(rag) and rag:IsRagdoll() then
				hg.applyFencingToPlayer(org.owner, org) -- looks more appealing anyways
				--local stype = "rigor"--hg.getRandomSpasm()
				--hg.applySpasm(rag, stype)
				--if rag.organism then rag.organism.spasm, rag.organism.spasmType = true, stype end
			end
		end)
	end

	org.consciousness = math.Approach(org.consciousness, 0, dmg * 3)
	
	org.disorientation = org.disorientation + dmg * 1
	org.shock = org.shock + dmg * 3
	org.painadd = org.painadd + dmg * 10
	return result
end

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
	["rlegartery"] = 9,
	["llegartery"] = 9,
	["lfibularartery"] = 2,
	["rfibularartery"] = 2,
	["spineartery"] = 10,
}

local arteryMessages ={
	"I can feel blood rushing from my neck...",
	"My neck.. it's... pumping out blood.",
	"I'm bleeding out of my neck!"
}

local function hitArtery(artery, org, dmg, dmgInfo, boneindex, dir, hit, force)
	if isCrush(dmgInfo) and not force then return 1 end
	if dmgInfo:IsDamageType(DMG_BLAST) then return 1 end

	-- A kick is DMG_CLUB with the kicked ragdoll as inflictor. Its trace can
	-- still reach the neck, and kicks must never cut an artery.
	local inflictor = dmgInfo:GetInflictor()
	if IsValid(inflictor) and inflictor:IsRagdoll()
		and dmgInfo:IsDamageType(DMG_CLUB) then
		return 1
	end

	-- The carotid is a bullet-only injury. Knives, bats, pipes, fists and
	-- kicks may bruise the neck, but they must never open the head artery.
	if artery == "arteria" and not force then
		if not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then return 1 end

		if IsValid(inflictor) and (inflictor:IsPlayer() or inflictor:IsRagdoll() or inflictor:IsWeapon()) then
			return 1
		end

		local attacker = dmgInfo:GetAttacker()
		if IsValid(attacker) and attacker:IsPlayer() then
			local wep = attacker:GetActiveWeapon()
			if IsValid(wep) and (wep.Base == "weapon_melee" or wep.ismelee2
				or wep:GetClass() == "weapon_hands_sh" or wep:GetClass() == "weapon_fiberwire") then
				return 1
			end
		end
	end

	-- The carotid needs a penetrating cut. Blunt weapons (bats, pipes, fists,
	-- kicks) can bruise the neck, but must not tear the artery open.
	if artery == "arteria" and not force and dmgInfo:IsDamageType(DMG_CLUB + DMG_CRUSH) then
		return 1
	end

	-- Limb arteries from melee are handled by the dedicated rolls
	-- (sh_arm_artery / sh_leg_artery). Only bullets/buckshot may open limb
	-- arteries through the trace.
	if not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT)
		and (artery == "larmartery" or artery == "rarmartery"
			or artery == "lwristartery" or artery == "rwristartery"
			or artery == "llegartery" or artery == "rlegartery"
			or artery == "lfibularartery" or artery == "rfibularartery") then
		return 0
	end

	if dmgInfo:IsDamageType(DMG_SLASH) and (math.random(5) != 1) and dmg < 2 then return end

	-- The carotid is protected until the head has actually been opened by the
	-- first headshot cloud (or a fully broken skull).
	if artery == "arteria" and not force then
		local opened = org.headOpened or (org.skull or 0) >= 1
		local ownerOrg = IsValid(org.owner) and org.owner.organism
		if not opened and ownerOrg then
			opened = ownerOrg.headOpened or (ownerOrg.skull or 0) >= 1
		end
		if not opened then return 0 end
	end

	org.painadd = org.painadd + dmg * 1
	if org[artery] == 1 then return 0 end

	local ampKey
	if artery == "lwristartery" then ampKey = "larmamputated"
	elseif artery == "rwristartery" then ampKey = "rarmamputated"
	elseif artery == "lfibularartery" then ampKey = "llegamputated"
	elseif artery == "rfibularartery" then ampKey = "rlegamputated"
	else ampKey = string.Replace(artery, "artery", "").."amputated" end
	if org[ampKey] then return end

	if artery ~= "arteria" then
		hg.AddHarmToAttacker(dmgInfo, 4, "Random artery punctured harm")//((1 - org[artery]) - math.max((1 - org[artery]) - dmg,0)) / 4
	else
		if org.isPly and not org.otrub then
			org.owner:Notify(table.Random(arteryMessages), true, "arteria", 0)
		end
		
		hg.AddHarmToAttacker(dmgInfo, 15, "Carotid artery punctured harm")
	end

	org[artery] = math.min(org[artery] + 1, 1)

	local owner = org.owner
	if artery == "arteria" and IsValid(owner) and owner:IsPlayer() and owner:Alive() then
		org.headArteryPopped = true
		org.brain = math.max(tonumber(org.brain) or 0, 0.62)
		org.disorientation = math.max(tonumber(org.disorientation) or 0, 5.5)
		org.consciousness = math.min(tonumber(org.consciousness) or 1, 0.55)
		owner.HG_HeadArteryPopped = true
		owner:SetNWBool("HG_HeadArteryPopped", true)

		local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(owner) or owner
		if IsValid(body) then
			body:EmitSound("agonal/agonal.mp3", 60, math.random(94, 102), 0.8, CHAN_VOICE)
		end

		local timerID = "HG_HeadArteryAgonal" .. owner:EntIndex()
		if not timer.Exists(timerID) then
			timer.Create(timerID, math.Rand(6, 9), 0, function()
				if not IsValid(owner) or not owner:Alive() then
					timer.Remove(timerID)
					return
				end
				local org2 = owner.organism
				if not org2 or not org2.headArteryPopped then
					timer.Remove(timerID)
					return
				end
				local body2 = hg.GetCurrentCharacter and hg.GetCurrentCharacter(owner) or owner
				if IsValid(body2) then
					body2:EmitSound("agonal/agonal.mp3", 60, math.random(92, 100), 0.75, CHAN_VOICE)
				end
			end)
		end
	end

	if hg.PlayArteryCutSound and IsValid(owner) then
		local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(owner) or owner
		local sndPos = isvector(hit) and hit or (IsValid(body) and body:GetPos() or owner:GetPos())
		hg.PlayArteryCutSound(owner, sndPos)
	end
	local bonea = owner:LookupBone(boneindex)
	local localPos, localAng, dir2 = getlocalshit(owner, bonea, dmgInfo, dir, hit)
	table.insert(org.arterialwounds, {arterySize[artery], localPos, localAng, boneindex, CurTime(), dir2 * 100, artery, CurTime()})
	owner:SetNetVar("arterialwounds", org.arterialwounds)
	--if IsValid(owner:GetNWEntity("RagdollDeath")) then owner:GetNWEntity("RagdollDeath"):SetNetVar("wounds",org.arterialwounds) end
	return 0
end

input_list.arteria = function(org, bone, dmg, dmgInfo, boneindex, dir, hit)
	-- Belt-and-braces on top of hitArtery's type gate: the organ ray is also
	-- fed melee, so reject anything whose inflictor is a player, ragdoll or
	-- weapon. Bullets arrive with a bullet entity as inflictor.
	if dmgInfo and dmgInfo.GetInflictor then
		local inflictor = dmgInfo:GetInflictor()
		if IsValid(inflictor) and (inflictor:IsPlayer() or inflictor:IsRagdoll() or inflictor:IsWeapon()) then
			return 1
		end
	end

	if (tonumber(dmg) or 0) < 1.4 then return 1 end

	return hitArtery("arteria", org, dmg, dmgInfo, "ValveBiped.Bip01_Neck1", dir, hit)
end

-- Trusted melee cut. The fiberwire neck slash is a deliberate, aimed cut, so it
-- bypasses the bullet-only and "head already opened" carotid gates.
function hg.organism.ForceCarotid(org, dmg, dmgInfo, dir, hit)
	if not org then return end
	return hitArtery("arteria", org, tonumber(dmg) or 14, dmgInfo, "ValveBiped.Bip01_Neck1", dir, hit, true)
end

input_list.rarmartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("rarmartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.larmartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("larmartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.rwristartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("rwristartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.lwristartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("lwristartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.rlegartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("rlegartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.llegartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("llegartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.lfibularartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("lfibularartery", org, dmg, dmgInfo, "ValveBiped.Bip01_L_Calf", dir, hit) end
input_list.rfibularartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return hitArtery("rfibularartery", org, dmg, dmgInfo, "ValveBiped.Bip01_R_Calf", dir, hit) end
input_list.spineartery = function(org, bone, dmg, dmgInfo, boneindex, dir, hit) return 0 end--hitArtery("spineartery", org, dmg, dmgInfo, boneindex, dir, hit) end
input_list.lungsL = function(org, bone, dmg, dmgInfo)
	local prot = math.max(0.3 - org.lungsL[1],0)
	local oldval = org.lungsL[1]

	hg.AddHarmToAttacker(dmgInfo, (dmg * 0.25), "Lung left damage harm")

	org.lungsL[1] = math.min(org.lungsL[1] + dmg / 4, 1)
	if (dmgInfo:IsDamageType(DMG_BULLET+DMG_SLASH+DMG_BUCKSHOT)) or (math.random(3) == 1) then org.lungsL[2] = math.min(org.lungsL[2] + dmg * 1, 1) end

	org.internalBleed = org.internalBleed + (org.lungsL[1] - oldval) * 2
	
	dmgInfo:ScaleDamage(0.8)

	return 0//isCrush(dmgInfo) and 1 or prot
end

input_list.lungsR = function(org, bone, dmg, dmgInfo)
	local oldval = org.lungsR[1]

	hg.AddHarmToAttacker(dmgInfo, (dmg * 0.25), "Lung right damage harm")

	org.lungsR[1] = math.min(org.lungsR[1] + dmg / 4, 1)
	if (dmgInfo:IsDamageType(DMG_BULLET+DMG_SLASH+DMG_BUCKSHOT)) or (math.random(3) == 1) then org.lungsR[2] = math.min(org.lungsR[2] + dmg * 1, 1) end

	org.internalBleed = org.internalBleed + (org.lungsR[1] - oldval) * 2

	dmgInfo:ScaleDamage(0.8)

	return 0//isCrush(dmgInfo) and 1 or prot
end

input_list.trachea = function(org, bone, dmg, dmgInfo)
	do return 0 end
	local oldDmg = org.trachea

	if dmgInfo:IsDamageType(DMG_BLAST) then dmg = dmg / 5 end

	local result = damageOrgan(org, dmg * 2, dmgInfo, "trachea")

	hg.AddHarmToAttacker(dmgInfo, (org.trachea - oldDmg) * 8, "Trachea damage harm")

	//org.internalBleed = org.internalBleed + dmg * 2

	return result
end

-- Head-artery survivors need the agonal loop and heavy brain state cleared
-- with the normal organism lifecycle, not just when the wound is first made.
hook.Add("PlayerSpawn", "HG_HeadArteryReset", function(ply)
	if not IsValid(ply) then return end
	ply.HG_HeadArteryPopped = nil
	if ply.SetNWBool then ply:SetNWBool("HG_HeadArteryPopped", false) end
	if ply.organism then ply.organism.headArteryPopped = nil end
	timer.Remove("HG_HeadArteryAgonal" .. ply:EntIndex())
end)

hook.Add("PlayerDeath", "HG_HeadArteryReset", function(ply)
	if not IsValid(ply) then return end
	ply.HG_HeadArteryPopped = nil
	if ply.SetNWBool then ply:SetNWBool("HG_HeadArteryPopped", false) end
	timer.Remove("HG_HeadArteryAgonal" .. ply:EntIndex())
end)