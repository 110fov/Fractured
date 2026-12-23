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
	if dmgInfo:IsDamageType(DMG_BURN) or dmgInfo:IsDamageType(DMG_SLOWBURN) then return 0 end
	local oldDmg = org.intestines

	local result = damageOrgan(org, dmg, dmgInfo, "intestines")

	hg.AddHarmToAttacker(dmgInfo, (org.intestines - oldDmg) * 2, "Intestines damage harm")

	org.internalBleed = org.internalBleed + (org.intestines - oldDmg) * 2
	-- quick spike check ÔåÆ disembowel (1:1 Fractured)
	do
		local victim = org.owner
		if IsValid(victim) and not victim.IntestinesGibbed then
			victim._hgIntDmg = victim._hgIntDmg or {}
			local now = CurTime()
			for i = #victim._hgIntDmg, 1, -1 do
				if (now - victim._hgIntDmg[i][1]) > 2 then table.remove(victim._hgIntDmg, i) end
			end
			local raw = dmgInfo:GetDamage() or 0
			local adj = raw
			if dmgInfo:IsDamageType(DMG_BLAST) then adj = adj * 1.6 end
			if dmgInfo:IsDamageType(DMG_FALL) or dmgInfo:IsDamageType(DMG_CRUSH) then adj = adj * 0.3 end
			if adj > 0 then table.insert(victim._hgIntDmg, {now, adj}) end
			local sum = 0
			for i = 1, #victim._hgIntDmg do sum = sum + (victim._hgIntDmg[i][2] or 0) end
			local bigHit = raw >= 140 or (dmgInfo:IsDamageType(DMG_BLAST) and raw >= 100)
			local chance = math.min(0.9, sum / 220)
			if dmgInfo:IsDamageType(DMG_BLAST) then chance = math.min(0.95, chance + 0.08) end
			-- once the intestines organ is already fully destroyed (the first
			-- meaningful hit saturates it, damageOrgan clamps to 1) the next
			-- hit disembowels for sure; otherwise keep the 1:1 Fractured
			-- probabilistic quick-spike.
			if bigHit or oldDmg >= 1 or (sum >= 80 and math.Rand(0,1) < chance) then
				local attachTarget = (IsValid(victim.FakeRagdoll) and victim.FakeRagdoll) or victim
				if hg and hg.AttachStomachGore and IsValid(attachTarget) then hg.AttachStomachGore(attachTarget) end
				if victim.organism then
					local boneId = victim:LookupBone("ValveBiped.Bip01_Spine1") or victim:LookupBone("ValveBiped.Bip01_Spine") or victim:LookupBone("ValveBiped.Bip01_Pelvis") or 0
					hg.organism.AddWoundManual(victim, 90, vector_origin, angle_zero, boneId, now)
					victim.organism.painadd = (victim.organism.painadd or 0) + 30
					victim.organism.shock = math.min((victim.organism.shock or 0) + 20, 70)
				end
				victim.IntestinesGibbed = true
				victim._hgIntDmg = {}
			end
		end
	end

	-- Stamina loss for blunt damage to intestines
	if isCrush(dmgInfo) or dmgInfo:IsDamageType(DMG_CLUB) then
		local staminaLoss = dmg * 1.5
		org.stamina[1] = math.max(org.stamina[1] - staminaLoss, 0)
	end

	return result
end

input_list.brain = function(org, bone, dmg, dmgInfo, boneindex, dir, hit)
	-- fractured: a cut/stab on the throat is not a brain hit (sh_neck_slash)
	if hg.IsNeckSlashHit and hg.IsNeckSlashHit(org, dmgInfo, hit) then return 0 end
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
		
		if IsValid(ent) and ent.organism and (org.headOpened or (org.skull or 0) >= 1)
			and !ent.organism.SpawnedBrainChunks and math.random(5) == 1 then
			SpawnMeatGore(ent, dmgPos + dirCool * 5, 3, dirCool * 1000, 0.4)
			ent.organism.SpawnedBrainChunks = true
		end
	end

	-- Fractured: head-impact blood/gore cue
	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH + DMG_CLUB) then
		-- The old custom "headshot" particle came from an external PCF and was
		-- crashing engine.dll (0xc0000409) on some headshots. The BloodImpact
		-- effect above already gives the impact spray, so keep the sound and
		-- skip the unsafe particle entirely.
		org.owner:EmitSound("zcitysnd/player/footsteps/flesh"..math.random(1, 9)..".wav", 75, math.random(95, 120), 1, CHAN_AUTO)
	end

	if (org.brain - oldDmg) > 0.2 then
		org.owner:EmitSound("zcitysnd/player/footsteps/flesh"..math.random(1, 9)..".wav", 75, math.random(95, 120), 1, CHAN_AUTO)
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

	-- Fractured enhanced pain integration
	if hg.organism.enhancedPain and hg.organism.enhancedPain.applyPain then
		hg.organism.enhancedPain.applyPain(org, dmg * 10, dmgInfo, "skull", false)
	else
		org.painadd = org.painadd + dmg * 10
	end

	-- Fractured: directional head-trauma flash + concussion audio
	if org.isPly then
		local targetPlayer = org.owner
		if IsValid(org.owner.FakeRagdoll) then
			local ragdoll = org.owner.FakeRagdoll
			if IsValid(ragdoll.ply) then
				targetPlayer = ragdoll.ply
			end
		end

		if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
			local brainDelta = math.max(org.brain - oldDmg, 0)
			if dmg >= 0.35 and brainDelta > 0.15 then
				local flashTime = math.Clamp(0.25 + brainDelta * 0.8, 0.25, 1.0)
				local eyePos = targetPlayer:EyePos()
				local ang = targetPlayer:EyeAngles()
				local incomingPos = dmgInfo:GetDamagePosition()
				local incDir = (incomingPos - eyePos):GetNormalized()
				local dotRight = ang:Right():Dot(incDir)
				local offset = ang:Right() * (dotRight * 160)
				local worldPos = eyePos + offset + ang:Forward() * 16
				local flashSize = math.Clamp(1400 + brainDelta * 1600, 1200, 3000)

				targetPlayer.HeadDisorientFlashCooldown = targetPlayer.HeadDisorientFlashCooldown or 0
				if targetPlayer.HeadDisorientFlashCooldown < CurTime() then
					net.Start("headtrauma_flash")
						net.WriteVector(worldPos)
						net.WriteFloat(flashTime)
						net.WriteInt(flashSize, 20)
					net.Send(targetPlayer)
					targetPlayer:PlayCustomTinnitus("headhit.mp3")
					targetPlayer.HeadDisorientFlashCooldown = CurTime() + 0.8
				end

				if brainDelta > 0.5 then
					local idx = math.random(1, 4)
					net.Start("hg_play_client_sound_file")
						net.WriteString("concussion" .. idx .. ".mp3")
					net.Send(targetPlayer)
				end
			end
		end
	end

	-- Fractured: higher chance to injure an eye on headshots/slashes
	if (dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT) or dmgInfo:IsDamageType(DMG_SLASH)) and math.random(100) <= 5 then
		local which = (math.random(2) == 1) and "eyeL" or "eyeR"
		local eyeFunc = hg.organism.input_list[which]
		if eyeFunc then eyeFunc(org, 1, dmg, dmgInfo) end
	end

	return result
end

-- Fractured eyes: soft-tissue damage with strong pain and disorientation
input_list.eyeL = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.eyeL or 0
	local result = damageOrgan(org, dmg * 1.5, dmgInfo, "eyeL")

	hg.AddHarmToAttacker(dmgInfo, math.max(org.eyeL - oldDmg, 0) * 6, "Left eye damage harm")

	if hg.organism.enhancedPain and hg.organism.enhancedPain.applyPain then
		hg.organism.enhancedPain.applyPain(org, dmg * 35, dmgInfo, "eyeL", false)
	else
		org.painadd = org.painadd + dmg * 35
	end

	org.shock = org.shock + dmg * 10
	org.disorientation = org.disorientation + dmg * 2
	org.bleed = org.bleed + dmg * 0.8
	org.pulse = math.min(org.pulse + dmg * 8, 180)

	if oldDmg < 1 and org.eyeL >= 1 then
		if IsValid(org.owner) and org.owner:IsPlayer() then
			net.Start("hg_play_client_sound")
				net.WriteString("cuteye.ogg")
			net.Send(org.owner)
		end
	end

	return result
end

input_list.eyeR = function(org, bone, dmg, dmgInfo)
	local oldDmg = org.eyeR or 0
	local result = damageOrgan(org, dmg * 1.5, dmgInfo, "eyeR")

	hg.AddHarmToAttacker(dmgInfo, math.max(org.eyeR - oldDmg, 0) * 6, "Right eye damage harm")

	if hg.organism.enhancedPain and hg.organism.enhancedPain.applyPain then
		hg.organism.enhancedPain.applyPain(org, dmg * 35, dmgInfo, "eyeR", false)
	else
		org.painadd = org.painadd + dmg * 35
	end

	org.shock = org.shock + dmg * 10
	org.disorientation = org.disorientation + dmg * 2
	org.bleed = org.bleed + dmg * 0.8
	org.pulse = math.min(org.pulse + dmg * 8, 180)

	if oldDmg < 1 and org.eyeR >= 1 then
		if IsValid(org.owner) and org.owner:IsPlayer() then
			net.Start("hg_play_client_sound")
				net.WriteString("cuteye.ogg")
			net.Send(org.owner)
		end
	end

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
	-- (sh_arm_artery / sh_leg_artery). The organ ray sweeps through the body
	-- and was opening the upper-arm artery and even the opposite arm's wrist
	-- when a single wrist was stabbed. Blunt hits (kicks are DMG_CLUB) must not
	-- cut arteries either, so only bullets/buckshot may open limb arteries
	-- through the trace. The carotid is bullet-only as well (checked above).
	if not force and not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT)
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
		-- a bullet that really went through the neck (between collar and jaw)
		-- opens it regardless: that is exactly where the carotid runs
		if not opened and hg.IsNeckHit and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then
			local body = IsValid(org.owner) and (hg.GetCurrentCharacter and hg.GetCurrentCharacter(org.owner) or org.owner)
			if IsValid(body) then
				opened = (isvector(hit) and hg.IsNeckHit(body, hit))
					or hg.IsNeckHit(body, dmgInfo:GetDamagePosition()) or false
			end
		end
		if not opened then return 0 end
	end

	org.painadd = org.painadd + dmg * 1
	if org[artery] == 1 then return 0 end
	-- wrist arteries belong to the arm, so an amputated arm cannot open one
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
		-- A surviving carotid hit is catastrophic but not an instant death.
		-- fractured: it no longer fakes brain damage (0.62) or caps
		-- consciousness (0.55). Both tripped ZCity's knockout on the next tick,
		-- so the victim dropped unconscious at once instead of suffering. The
		-- blood loss does the knocking out now, on the neck-cut timing
		-- (sh_neck_slash PASS_OUT_BLOOD). Only a light daze from the shock.
		org.headArteryPopped = true
		org.disorientation = math.max(tonumber(org.disorientation) or 0, 1.5)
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
				-- no gasping once they're out (or the heart has stopped)
				if org2.otrub or org2.heartstop or not org2.alive then return end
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
	if not dir2 then return 0 end -- no such bone on this model
	-- the ankle artery is small and low pressure: a short spurt, not a jet
	local spray = (artery == "lfibularartery" or artery == "rfibularartery") and 32 or 100
	table.insert(org.arterialwounds, {arterySize[artery], localPos, localAng, boneindex, CurTime(), dir2 * spray, artery, CurTime()})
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
-- The ankle (fibular/peroneal) artery is opened only by the single 1-in-14
-- roll on ankle hits in sh_leg_artery.lua (hg.organism.ForceFibular below).
-- A trace through its little box must not open it a second way.
input_list.lfibularartery = function() return 1 end
input_list.rfibularartery = function() return 1 end

-- side: "lleg" / "rleg". Trusted: the caller already rolled the chance.
function hg.organism.ForceFibular(org, side, attacker, pos, dir)
	if not org or not IsValid(org.owner) then return false end
	local artery = side == "lleg" and "lfibularartery" or "rfibularartery"
	if (org[artery] or 0) >= 1 then return false end
	local boneName = side == "lleg" and "ValveBiped.Bip01_L_Calf" or "ValveBiped.Bip01_R_Calf"
	local owner = org.owner
	local dmg = DamageInfo()
	dmg:SetDamage(5)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetDamageForce(vector_origin)
	dmg:SetAttacker(IsValid(attacker) and attacker or owner)
	dmg:SetInflictor(owner)
	if isvector(pos) then dmg:SetDamagePosition(pos) end
	if not isvector(dir) or dir:IsZero() then dir = Vector(0, 0, -1) end
	hitArtery(artery, org, 5, dmg, boneName, dir, isvector(pos) and pos or false, true)
	return (org[artery] or 0) >= 1
end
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