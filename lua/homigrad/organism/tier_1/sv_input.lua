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
local function Trace_Bullet(box, hit, ricochet, org, organs, dmg, dmgInfo, dir)
	dmg = dmgInfo:GetDamage() / 25
	local organ = box[6] and organs[box[6]][box[7]]
	if not organ then return 0 end
	local name = organ[1]
	if not name then return 0 end
	if org.superfighter and not (string.find(name,"vest") or string.find(name,"helmet")) then return 0 end
	local bone = organ[2] or 0
	local func = input_list[name]
	local hook_info = {
		restricted = false,
		dmg = dmg,
	}
	
	hook_Run("PreTraceOrganBulletDamage", org, bone, dmg, dmgInfo, box, dir, hit, ricochet, organ, hook_info)
	
	dmg = hook_info.dmg
	
	if func and !hook_info.restricted then
		local oldBox = box[8]
		local oldOrgan = (oldBox and oldBox[6] and organs[oldBox[6]][oldBox[7]])
		return func(org, bone, dmg, dmgInfo, box[6], dir, hit, ricochet, organ, oldOrgan)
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
	
	if func then return func(org, 1, amount, dmgInfo, box[6], vector_origin, true, false, organ) end
end

local dir = Vector(0, 0, 0)
local CurTime = CurTime
local angZero = Angle(0, 0, 0)

local RagdollDamageBoneMul = {
	[HITGROUP_LEFTLEG] = 0.25,
	[HITGROUP_RIGHTLEG] = 0.25,
	[HITGROUP_GENERIC] = 1,
	[HITGROUP_LEFTARM] = 0.25,
	[HITGROUP_RIGHTARM] = 0.25,
	[HITGROUP_CHEST] = 1,
	[HITGROUP_STOMACH] = 1,
	[HITGROUP_HEAD] = 2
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
	["ValveBiped.Bip01_Pelvis"] = HITGROUP_CHEST,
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

-- limb amputation sounds; the old zombie_head_explode_01-06.wav files do not
-- exist anywhere (silent amputations), so use the bone-crack pack instead
local sounds = {
	Sound("bones/bone1.mp3"),
	Sound("bones/bone2.mp3"),
	Sound("bones/bone3.mp3"),
	Sound("bones/bone4.mp3"),
	Sound("bones/bone5.mp3"),
	Sound("bones/bone6.mp3"),
	Sound("bones/bone7.mp3"),
	Sound("bones/bone8.mp3")
}

local ents_Create = ents.Create
function hg.organism.AmputateLimb(org, limb)
	if org[limb.."amputated"] == nil then return end

	local bone = limbs[limb]
	if !IsValid(org.owner) then return end

	-- custom playermodels may not have the stock valve biped skeleton
	local boneIdx = org.owner:LookupBone(bone)
	if not boneIdx or boneIdx < 0 then return end

	local len = org.owner:BoneLength(boneIdx)
	local vec = Vector(len, 0, 0)
	local ang = Angle()
	local boneup = boneIdx > 0 and org.owner:GetBoneName(boneIdx - 1) or bone
	
	local wnds = {}

	for i, tbl in pairs(org.arterialwounds or {}) do
		if tbl[7] != limb.."artery" then
			table.insert(wnds, tbl)
		end
	end
	table.insert(wnds, {10, vec, ang, boneup, CurTime(), Vector(-100, 0, 0), bone.."artery"})
	
	org.arterialwounds = wnds
	org.owner:SetNetVar("arterialwounds", wnds)

	org[limb.."amputated"] = true

	-- Network the amputation for the visual gore pass. The client organism
	-- table is a copy and can be stale on a corpse; the NW flag is reliable.
	local function MarkAmputated(target)
		if not IsValid(target) then return end
		target:SetNWBool("HG_Amputated_" .. limb, true)
		if limb == "lleg" or limb == "rleg" then
			target:SetNWBool("HG_LegAmputated_" .. limb, true)
		end
	end
	MarkAmputated(org.owner)
	if hg.GetCurrentCharacter then
		MarkAmputated(hg.GetCurrentCharacter(org.owner))
	end
	if IsValid(org.owner) and org.owner.GetNWEntity then
		MarkAmputated(org.owner:GetNWEntity("RagdollDeath"))
	end

	if hg.PlayArteryCutSound then
		local bp = org.owner:GetBonePosition(boneIdx)
		hg.PlayArteryCutSound(org.owner, isvector(bp) and bp or org.owner:GetPos())
	end

	-- Five gory wounds at the stump. Batched into one insert + one sort +
	-- one net timer: five AddWoundManual calls each did their own table.sort
	-- and timer.Create, stacking avoidable work on every amputation.
	if #org.wounds < 30 then
		local woundTime = CurTime() + math.Rand(0, 2)

		for i = 1, 5 do
			if #org.wounds < 30 then
				org.wounds[#org.wounds + 1] = {25, vec + VectorRand(-2, 2), ang, boneup, woundTime, nil, nil, CurTime()}
			else
				if org.wounds[1] then org.wounds[1][1] = org.wounds[1][1] + 25 end
			end
		end

		table.sort(org.wounds, function(a, b) return a[1] > b[1] end)

		local wounds = org.wounds
		timer.Create("WoundsSend"..org.owner:EntIndex(), 0.1, 1, function()
			local ent = org.owner
			if IsValid(ent) then
				ent:SetNetVar("wounds", wounds)
				if IsValid(ent.RagdollDeath) then ent.RagdollDeath:SetNetVar("wounds", wounds) end
			end
		end)
	end

	local dmgInfo = DamageInfo()
	hg.organism.input_list[limb.."up"](org, 0, 5, dmgInfo)

	org.owner:EmitSound(sounds[math.random(#sounds)], 70, math.random(95, 105), 2)
	
	local ent = hg.GetCurrentCharacter(org.owner)
	local bonePos
	if IsValid(ent) then
		local idx = ent:LookupBone(bone)
		if idx and idx >= 0 then
			bonePos = select(1, ent:GetBonePosition(idx))
		end
	end

	if bonePos then
		-- Keep the stump meaty without turning every amputation into a prop
		-- burst: the limb gib, meat chunks and five puffs all landed in one
		-- frame, which was the most expensive gore event in the game.
		SpawnMeatGore(ent, bonePos, math.random(6, 8))

		-- out of the stump: away from the body's centre
		local center0 = (IsValid(ent) and ent:WorldSpaceCenter()) or org.owner:GetPos()
		local stumpDir = bonePos - center0
		stumpDir = stumpDir:LengthSqr() > 0.01 and stumpDir:GetNormalized() or Vector(0, 0, 1)

		-- a spray of small nuggets out of the stump
		if hg.SpawnNuggets then hg.SpawnNuggets(ent, bonePos, math.random(8, 12), stumpDir, 0.8) end

		for i = 1, 3 do
			local fx = EffectData()
			fx:SetOrigin(bonePos + stumpDir * (i * 3))
			fx:SetNormal((stumpDir + VectorRand(-0.3, 0.3)):GetNormalized())
			fx:SetScale(math.Rand(0.8, 1.5))
			fx:SetMagnitude(1)
			util.Effect("BloodImpact", fx, true, true)
		end

		-- Same big blood cloud decapitation uses, so every severed limb throws
		-- a visible mist instead of only the three small impact puffs.
		if hg.SpawnBloodCloud then
			local center = (IsValid(ent) and ent:WorldSpaceCenter()) or org.owner:GetPos()
			local cloudDir = bonePos - center
			cloudDir = Vector(cloudDir.x, cloudDir.y, math.max(cloudDir.z, 0) + 0.5)
			if cloudDir:LengthSqr() < 0.01 then
				cloudDir = Vector(0, 0, 1)
			else
				cloudDir:Normalize()
			end
			hg.SpawnBloodCloud(bonePos + VectorRand(-4, 4), cloudDir)
		end

		-- the severed limb itself flies off (Fallout gore pack)
		if hg.SpawnLimbGib then
			hg.SpawnLimbGib(ent, limb, bonePos)
		end
	end

	hook.Run("OnAmputateLimb", org, ent, limb)

	if org.owner:IsNPC() then
		org.shock = 100
	end

	net.Start("organism_send")
	local tbl = {}
	tbl[limb.."amputated"] = true
	tbl.owner = org.owner
	net.WriteTable(tbl)
	net.WriteBool(true)
	net.WriteBool(false)
	net.WriteBool(false)
	net.WriteBool(true) // ð▓ð¥Ðé ÐìÐéð░ Ðêð¢ÐÅð│ð░ ð¥Ðéð▓ðÁÐçð░ðÁÐé ðÀð░ Ðéð¥ ÐçÐéð¥ð▒Ðï ð¥ð¢ð¥ ð┐ÐÇð¥ÐüÐéð¥ ð╝ðÁÐÇð┤ðÂð¢Ðâð╗ð¥ ð© ð▓ÐüÐæ
	net.Broadcast()
end

--hg.organism.AmputateLimb(Entity(2).organism, "rarm")

function hg.organism.AddWound(ent, tr, bone, dmgInfo, dmgPos, dmgBlood, inputHole, outputHole)
	local org = ent and ent.organism
	if not org then return end
	if org.superfighter then return end
	
	local physBone = (bone and bone != -1) and bone or math.random(0, ent:GetPhysicsObjectCount() - 1)
	local bone = ent:TranslatePhysBoneToBone(physBone)
	if not bone or bone < 0 then return end
	dmgPos = ent:GetBonePosition(bone)
	
	if bone and dmgBlood > 0 then
		for i = 1, 2 do
			local bonePos, boneAng = ent:GetBonePosition(bone)
			
			if not bonePos then return end

			dmgPos = (i == 1 and inputHole[1] or outputHole[1]) or dmgPos
			
			if i == 2 and not outputHole[1] then continue end
			if i == 1 and not outputHole[1] then dmgBlood = dmgBlood * 2 end

			if dmgInfo:IsDamageType(DMG_BLAST) or dmgInfo:GetAttacker():IsNPC() or (ent:IsPlayer() and ent:InVehicle()) then dmgPos = bonePos end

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
	local org = ent and ent.organism
	if not org then return end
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
util.AddNetworkString("blood particle explode")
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

	ply.harm = ply.harm + harm
end

function hg.ExplodeHead(ent, dir)
	if !IsValid(ent) then return end

	local ply = ent:IsRagdoll() and hg.RagdollOwner(ent) or ent
	ent.hgHeadClouded = true
	local headOrg = ent.organism or (IsValid(ply) and ply.organism)
	if headOrg then headOrg.headOpened = true end
	if ply:IsPlayer() and ply:Alive() then ply:Kill() end
	if ent:IsNPC() and ent.organism then ent.organism.shock = 100 end

	if dir and dir:LengthSqr() > 0 then
		dir = dir:GetNormalized() * 500
	end

	local function HeadGibPass()
		local ent = ent:IsRagdoll() and ent or ent:GetNWEntity("RagdollDeath")
		if not IsValid(ent) then return end
		--[[if not isbool(ent) then
			hook.Run("OnHeadExplode", ply, ent)
		end]]

		local bone = ent:LookupBone("ValveBiped.Bip01_Head1")

		-- stock zcity gib pass (neck stump, head gibs, fountain, noHead)
		Gib_Input(ent, bone, dir)

		-- extra chunks / eyes / meat / blood cloud on top of it
		if hg.SpawnExtraHeadGibs then
			hg.SpawnExtraHeadGibs(ent, bone, dir)
		end

		ent.headexploded = true

		local org = ent.organism
		if org then
			org.headamputated = true

			if IsValid(org.owner) then
				org.owner.fullsend = true
			end

			if hg.send_bareinfo then
				hg.send_bareinfo(org)
			end
		end

		-- The body can answer a decapitation with a convulsion or a whole limb
		-- lock-up before it finally goes limp. Fired without an organism too,
		-- so a decapitated standing player's death ragdoll reacts as well.
		hook.Run("hg_head_amputated", ent, org)
	end

	-- hits on a ragdoll (corpse or faked player) gib right away, on the same
	-- tick as the hit and the blood cloud; a standing player waits one tick so
	-- Kill() can spawn the death ragdoll the gib pass needs
	if ent:IsRagdoll() then
		HeadGibPass()
	else
		timer.Simple(0, HeadGibPass)
	end
end

local hg_bloodimpacts = ConVarExists("hg_bloodimpacts") and GetConVar("hg_bloodimpacts") or CreateConVar("hg_bloodimpacts", 0, FCVAR_ARCHIVE + FCVAR_REPLICATED, "Enable custom blood impact effects spray cool kill death", 0, 1)

-- ragdolls have one physics object per bone, so the limb that was actually hit
-- is the physics object nearest the impact point.  The old directional trace
-- started at the impact and often hit a completely different limb (shooting a
-- downed player's head while aiming downwards reported a leg), which amputated
-- the wrong limb and spawned its gib at the wrong place.
local function GetClosestPhysBone(target, pos)
	if not IsValid(target) or not pos then return end
	local count = target:GetPhysicsObjectCount()
	if not count or count < 2 then return end

	local best, bestDist
	for i = 0, count - 1 do
		local ph = target:GetPhysicsObjectNum(i)
		if IsValid(ph) then
			local d = ph:GetPos():DistToSqr(pos)
			if not bestDist or d < bestDist then
				best, bestDist = i, d
			end
		end
	end

	return best
end
hg.GetClosestPhysBone = GetClosestPhysBone

-- The model's own hitboxes are the authoritative answer for "which part got
-- hit".  They are built from the bone matrices (so they always match the body
-- the player sees) and they carry the hitgroup the model author assigned to
-- that part, which is the same data the engine uses for normal hitgroups.
-- This matters on the fractured fake ragdoll: it is posed through physics
-- shadow control, so its per-bone physics objects can sit somewhere other than
-- the visible body, which used to resolve a headshot as a left leg hit and
-- amputate the wrong limb.
-- fractured: util.IntersectRayWithOBB takes (start, DELTA, boxOrigin, boxAng, mins, maxs).
-- The inside-test used to pass a world position as the delta and the box centre as
-- the origin (offset applied twice), so a headshot could count as 'inside' a leg box.
local function GetClosestHitBoxGroup(target, pos, dir)
	if not IsValid(target) or not pos then return end

	local sets = target.GetHitboxSetCount and target:GetHitboxSetCount() or 0
	if not sets or sets < 1 then return end

	local rayDir
	if dir and dir:LengthSqr() > 0.0001 then
		rayDir = dir:GetNormalized()
	end

	local bestGroup, bestInside, bestDist

	for set = 0, sets - 1 do
		local count = target:GetHitBoxCount(set)
		for i = 0, count - 1 do
			local group = target:GetHitBoxHitGroup(i, set)
			local bone = target:GetHitBoxBone(i, set)
			if group and group > 0 and bone and bone >= 0 then
				local matrix = target:GetBoneMatrix(bone)
				if matrix then
					local mins, maxs = target:GetHitBoxBounds(i, set)
					if mins and maxs then
						local ang = matrix:GetAngles()
						local center = LocalToWorld((mins + maxs) * 0.5, angle_zero, matrix:GetTranslation(), ang)
						local dist = center:DistToSqr(pos)

						-- a box the impact point is actually inside always wins
						-- (end point must be world-space: start behind the impact,
						-- end ahead of it through the body)
						local inside = false
						if rayDir then
							inside = util.IntersectRayWithOBB(pos - rayDir * 12, rayDir * 24, matrix:GetTranslation(), ang, mins, maxs) ~= nil -- (start, DELTA, bone origin): see note above GetClosestHitBoxGroup
						end

						if inside then
							if not bestInside or dist < bestDist then
								bestInside = true
								bestGroup, bestDist = group, dist
							end
						elseif not bestInside and (not bestDist or dist < bestDist) then
							bestGroup, bestDist = group, dist
						end
					end
				end
			end
		end
	end

	return bestGroup
end
hg.GetClosestHitBoxGroup = GetClosestHitBoxGroup

-- Reproduce the shot that caused the damage and read the hitgroup the engine
-- itself reported for that hitbox.  The impact point sits on the surface, so
-- the ray starts in front of it (towards the shooter) and passes through the
-- body.  A result is only trusted when it lands back on the same spot, which
-- filters out non-directional damage (blasts, falls, fire).
local function TraceEntryHitGroup(target, pos, dir)
	if not IsValid(target) or not pos or not dir then return end
	if dir:LengthSqr() < 0.0001 then return end

	dir = dir:GetNormalized()

	local tr = util.TraceLine({
		start = pos - dir * 32,
		endpos = pos + dir * 32,
		mask = MASK_SHOT,
	})

	if not tr.Hit or tr.Entity ~= target then return end
	if tr.HitPos:DistToSqr(pos) > 14 * 14 then return end
	if not tr.HitGroup or tr.HitGroup <= 0 then return end

	return tr.HitGroup
end
hg.TraceEntryHitGroup = TraceEntryHitGroup

-- A visible head hit must never be routed to a limb. Some custom models ship
-- mislabeled hitboxes, and a fake ragdoll's physics bones can drift, which
-- previously made a headshot resolve as a left-leg hit. If the impact point is
-- clearly closest to the head bone, force the head group.
local function IsClearHeadHit(target, pos)
	if not IsValid(target) or not pos then return false end
	local head = target.LookupBone and target:LookupBone("ValveBiped.Bip01_Head1")
	if not head or head < 0 then return false end
	local hp = target:GetBonePosition(head)
	if not hp then return false end
	local hd = pos:DistToSqr(hp)
	if hd > 12 * 12 then return false end
	for _, name in ipairs({
		"ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Spine2",
		"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_R_Thigh",
		"ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Calf",
		"ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm",
	}) do
		local b = target:LookupBone(name)
		if b and b >= 0 then
			local bp = target:GetBonePosition(b)
			if bp and pos:DistToSqr(bp) < hd then return false end
		end
	end
	return true
end
hg.IsClearHeadHit = IsClearHeadHit

local net, math, hg, IsValid = net, math, hg, IsValid

-- A carotid wound already emits its own persistent arterial stream on the
-- client. Sending the headshot squirt on top of it produced two columns for
-- an intact head. Amputated heads use the two stump fountains instead.
local function HasCarotidWound(org)
	for _, wound in ipairs((org and org.arterialwounds) or {}) do
		if wound[7] == "arteria" then return true end
	end
	return false
end

local takeRagdollDamage
hook.Add("EntityTakeDamage", "homigrad-damage", function(ent, dmgInfo)
	if dmgInfo:IsDamageType(DMG_DISSOLVE) then return end

	local attacker = dmgInfo:GetAttacker()
	
	local org = ent.organism

	-- Glass damage to ragdoll...
	if IsValid(ent) and string.find(ent:GetClass(),"break") and 
		ent:GetBrushSurfaces() and ent:GetBrushSurfaces()[1] and string.find(ent:GetBrushSurfaces()[1]:GetMaterial():GetName(),"glass") and 
		IsValid(dmgInfo:GetInflictor()) and dmgInfo:GetInflictor() == dmgInfo:GetAttacker() and dmgInfo:GetInflictor().organism then
			--hg.organism.AddWoundManual(dmgInfo:GetInflictor(),math.random(15,25),vector_origin,angle_zero,math.random(0,ent:GetBoneCount()),CurTime()) 
	end
	
	if ent:GetClass() == "npc_bullseye" then
		local rag = IsValid(ent.rag) and ent.rag or IsValid(ent.ply) and ent.ply
	
		if IsValid(rag) then
			rag:TakeDamageInfo(dmgInfo)
		end
		
		return true
	end

	if not org then return end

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
	-- Only redirect to a fake body when the player is actually faked/hidden.
	-- A stale FakeRagdoll on a visible standing bot made every headshot get
	-- forwarded to an invisible body while the visible bot took no damage.
	if ent:IsPlayer() and IsValid(ent.FakeRagdoll)
		and (ent:GetRenderMode() == RENDERMODE_NONE or ent:GetMoveType() == MOVETYPE_NOCLIP) then
		local rag = ent.FakeRagdoll
		if type(ent.organism) == "table" then rag.organism = ent.organism end
		rag:TakeDamageInfo(dmgInfo)
		return true
	end
	
	if dmgInfo:IsDamageType(DMG_CRUSH) and not dmgInfo:IsDamageType(DMG_FALL) then
		return true
		--if ent:GetVelocity():Length() < 500 - math.min( ((IsValid(dmgInfo:GetAttacker():GetPhysicsObject()) and dmgInfo:GetAttacker():GetClass() == "prop_physics") and dmgInfo:GetAttacker():GetPhysicsObject():GetMass() + dmgInfo:GetAttacker():GetVelocity():Length()/2) or 0, 300) then return end
	end

	local dmgtype = dmgInfo:GetDamageType()
	-- Accumulated head damage may only decapitate on a bullet/buckshot hit.
	-- Ordinary punches and kicks must never pop the head by stacking damage.
	local decapType = bit.band(dmgtype, DMG_BULLET + DMG_BUCKSHOT) > 0
	
	if org.godmode then return true end

	local ply = (ent:IsPlayer() and ent) or hg.RagdollOwner(ent)
	-- Some faked bodies are not linked through ply.FakeRagdoll (admin "take
	-- over body", compatibility ragdolls). The player organism still knows its
	-- real owner, so fall back to that instead of silently skipping health.
	if not IsValid(ply) and IsValid(org.owner) and org.owner:IsPlayer() then
		ply = org.owner
	end

	org.isPly = IsValid(ply)

	-- Bryant Moreland (Cupcake Connoisseur) takes 1.2x less melee and bullet damage.
	if IsValid(ply) and ply.Profession == "cupcake"
	and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH + DMG_CLUB) then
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

	if !dmgInfo:IsDamageType(DMG_BURN) and IsValid(org.owner) then
		-- Coalesce hit updates. Every shotgun pellet used to create the same
		-- 0.01s timer; pasting the whole organism table into the PVS on each
		-- hit added network/CPU load. Keep the timer name but do not reset an
		-- already-pending send, so sustained fire still updates at 20 Hz
		-- instead of starving the HUD.
		local timerName = "send_info_org" .. org.owner:EntIndex()
		if not timer.Exists(timerName) then
			timer.Create(timerName, 0.05, 1, function()
				if !IsValid(org.owner) then return end

				org.owner.fullsend = true
				hg.send_bareinfo(org)

				if IsValid(org.owner) and org.owner.Alive and org.owner:Alive() then
					hg.send_organism(org, org.owner)
				end
			end)
		end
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
	
	-- Shotgun pellets all hit the same body in the same tick. Rebuilding the
	-- full hitbox/organ matrix for every pellet was a large part of the
	-- shooting hitch; cache it for the current tick.
	local nowTick = CurTime()
	local model = ent:GetModel()
	local hitboxCache = ent.hgOrgHitboxCache
	if not hitboxCache or hitboxCache.time ~= nowTick or hitboxCache.model ~= model then
		local organs = hg.organism.GetHitBoxOrgans(model, ent)
		local boxs, pos, sphere = hg.organism.ShootMatrix(ent, organs)
		hitboxCache = {
			time = nowTick,
			model = model,
			organs = organs,
			boxs = boxs,
			pos = pos,
			sphere = sphere,
		}
		ent.hgOrgHitboxCache = hitboxCache
	end
	local organs, boxs, pos, sphere = hitboxCache.organs, hitboxCache.boxs, hitboxCache.pos, hitboxCache.sphere
	local dmgPos = dmgInfo:GetDamagePosition()
	local dmgPosRaw = dmgPos
	local tr = util.QuickTrace(dmgPos, dir:GetNormalized() * 100)
	if tr.Hit and tr.Entity == ent then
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
		hook_Run("PreHomigradDamage", org.fakePlayer and ent or ply, dmgInfo, hitgroup, ent, attacker.harm, hitBoxs, inputHole)
	end
	
	local dmg_before = dmgInfo:GetDamage()

	-- the head's state before this hit (cracked-skull hits and the head wound
	-- that pours after death need to know what this very hit changed)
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

	if attacker:IsPlayer() then
		ent:SetPhysicsAttacker(attacker, 15)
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
			
			if bullet and true then
				local mul = distance / pen
				bullet.Src = outputHole[#outputHole]
				bullet.Dir = dir:GetNormalized()//outputDir:GetNormalized()
				bullet.Force = bullet.Force * mul
				bullet.Damage = bullet.Damage * mul
				bullet.Num = 1
				bullet.Attacker = att
				bullet.Tracer = 0
				bullet.TracerName = "nil"
				bullet.IgnoreEntity = ent
				bullet.Filter = {ent, ply and ply:InVehicle() and ply:GetVehicle() or nil}
				bullet.penetrated = bullet.penetrated or 0
				bullet.limit_ricochet = bullet.limit_ricochet or 0
				bullet.penetrated = bullet.penetrated + 1
				bullet.limit_ricochet = bullet.limit_ricochet + 1
				bullet.Penetration = bullet.Penetration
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
	
	-- Prefer the physics bone actually nearest to the impact point.  The
	-- directional trace below is only a fallback for single-physics-object
	-- entities (standing players, props).
	local bone = GetClosestPhysBone(ent, dmgPosRaw)
	if bone == nil then
		bone = tr.Entity == ent and tr.PhysicsBone
	end
	if not bone then
		local dirB = -(dmgPos - (ent:GetPos() + ent:OBBCenter())):GetNormalized()
		local trB = util.QuickTrace(dmgPos, dirB * 100)
		bone = trB.PhysicsBone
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

	-- The actual hit bone is the most reliable source: the re-trace / closest
	-- hitbox probes below can clip a different body part (e.g. legs folded next
	-- to arms on a curled ragdoll), which let arm damage pile onto leg
	-- hitgroups and blow legs off. Only fall back to them when the bone name
	-- does not map (custom models).
	local bonename
	if bone then
		local boneIndex = ent:TranslatePhysBoneToBone(bone)
		if boneIndex and boneIndex >= 0 then
			bonename = ent:GetBoneName(boneIndex)
		end
	end

	-- The model's hitboxes are the authoritative source for the body part.
	-- Prefer them over the physics-bone guess and the directional entry
	-- trace: on a fake/curled ragdoll those can report a leg for a headshot,
	-- which then amputated the leg.
	local hitgroup = GetClosestHitBoxGroup(ent, dmgPosRaw, dirCool)
		or bonetohitgroup[bonename]
		or TraceEntryHitGroup(ent, dmgPosRaw, dirCool)
		or 0
	-- A head hit with a mislabeled hitbox (or a drifted fake-ragdoll physics
	-- bone) must not be treated as a leg/arm hit. That made headshots trigger
	-- the left-leg knockdown/artery reaction.
	if hitgroup ~= HITGROUP_HEAD and IsClearHeadHit(ent, dmgPosRaw) then
		hitgroup = HITGROUP_HEAD
	end
	--print(dmg_before, 1)
	--if ent:IsRagdoll() then
		if RagdollForceBoneMul[hitgroup] then len = len * RagdollForceBoneMul[hitgroup] end
		if dmgInfo:IsDamageType(DMG_BULLET) and RagdollDamageBoneMul[hitgroup] then
			dmgInfo:ScaleDamage(RagdollDamageBoneMul[hitgroup])
			dmg_before = dmg_before * RagdollDamageBoneMul[hitgroup]
			-- ÐÅ ð┤ð░ðÂðÁ ð¢ðÁ ðÀð¢ð░ÐÄ, ð╝ð¥ðÂðÁÐé ÐìÐéð¥ Ðüð¢ð¥ð▓ð░ Ðâð▒ÐÇð░ÐéÐî? ^
			-- Ðâ ð¢ð░Ðü ÐìÐéð¥ Ðéð░ð║ ð┤ð░ð▓ð¢ð¥ ð▒Ðïð╗ð¥ ð¢ðÁð┐ÐÇð░ð▓ð©ð╗Ðîð¢ð¥, ÐçÐéð¥, ð¢ð░ð▓ðÁÐÇð¢ð¥ðÁ,
			-- ð▓ÐüðÁ ÐâðÂðÁ ð┐ÐÇð©ð▓Ðïð║ð╗ð©
		end
	--end

	-- hard-hit head gibs: spawn instantly on the hit (they used to go through
	-- the delayed dmgstack timer, so bits popped out a second late)
	-- fractured: removed by request (hg_head_nuggets 1 brings them back)
	if hitgroup == HITGROUP_HEAD and hg.SpawnHeadShotBits and hg.HeadNuggetsEnabled and hg.HeadNuggetsEnabled() then
		local headRag = ent:IsRagdoll() and ent or nil
		if not IsValid(headRag) and IsValid(ply) then
			headRag = ply:GetNWEntity("RagdollDeath", ply.FakeRagdoll)
		end
		if IsValid(headRag) and not headRag.headexploded
			and (bit.band(dmgtype, DMG_BULLET + DMG_BUCKSHOT) > 0
				or (bit.band(dmgtype, DMG_CLUB + DMG_SLASH) > 0 and (dmg or 0) >= 15)) then
			hg.SpawnHeadShotBits(headRag, dirCool, dmgPos)
		end
	end

	-- Every bullet headshot throws a visible blood cloud, not just a random
	-- 25% of them. Do it on the impact tick so rapid headshots do not depend on
	-- the coalescing damage-stack timer. The tiny 0.05s guard only merges
	-- pellets from the same shotgun blast.
	if hitgroup == HITGROUP_HEAD and bit.band(dmgtype, DMG_BULLET + DMG_BUCKSHOT) > 0
		and IsValid(ent)
		and not ent.headexploded
		and not (ent.organism and ent.organism.headamputated)
		and (ent.hgLastBulletHeadSquirt or 0) <= CurTime() then
		local headBone = ent.LookupBone and ent:LookupBone("ValveBiped.Bip01_Head1")
		local headMat = headBone and headBone >= 0 and ent:GetBoneMatrix(headBone)
		if headMat then
			local squirtDir = dirCool
			if squirtDir:LengthSqr() < 0.0001 then squirtDir = ent:GetForward() end
			ent.hgLastBulletHeadSquirt = CurTime() + 0.01

			-- Head arterial streams/squirts are disabled. Keep only the impact
			-- cloud so headshots still read as a hit without the permanent
			-- arterial column (and its particle/decal cost).
			net.Start("hg_bloodimpact")
				net.WriteVector(dmgPos)
				net.WriteVector(-(-squirtDir * 0.8 + Vector(0, 0, 0.6))) -- client flips it: out and up
				net.WriteFloat(1.2)
				net.WriteInt(2, 8)
			net.Broadcast()

			-- First cloud = skull opened. Later headshots may throw meat bits;
			-- the carotid also only becomes pierceable from this point on.
			ent.hgHeadClouded = true
			local headOrg = ent.organism
			if headOrg then headOrg.headOpened = true end
			if IsValid(ply) and ply.organism and ply.organism ~= headOrg then
				ply.organism.headOpened = true
			end

			-- A standing victim's meat bits are spawned on the death ragdoll,
			-- which is a different entity/organism for the first tick.
			local cloudRag = ent:IsRagdoll() and ent or nil
			if not IsValid(cloudRag) and IsValid(ply) then
				cloudRag = ply:GetNWEntity("RagdollDeath", ply.FakeRagdoll)
			end
			if IsValid(cloudRag) then
				cloudRag.hgHeadClouded = true
				if cloudRag.organism then cloudRag.organism.headOpened = true end
			end

			-- One stream only for an intact head. The two-stream stump is
			-- created by the amputation fountains in gib/init_sv.lua; sending
			-- the exit-hole stream here too made every non-amputated head
			-- wound spray two columns at once.
			-- (The impact stream above is the single stream.)
		end
	end

	-- remember the bullet hole: if this shot turns out to be the fatal one, the
	-- body pours from it (sv_headpour.lua). Shots a helmet stopped do not count.
	if hitgroup == HITGROUP_HEAD and bit.band(dmgtype, DMG_BULLET + DMG_BUCKSHOT) > 0
		and hg.organism.NoteHeadShot
		and ((org.brain or 0) > brainBefore or (org.skull or 0) > skullBefore or skullBefore >= 1) then
		hg.organism.NoteHeadShot(org, ent, dmgPosRaw, dirCool, (org.brain or 0) > brainBefore)
	end

	-- bone-crunch + flesh impact sound on melee head hits (the skull organ
	-- sounds only fire once the skull fully breaks, so normal hits were silent)
	if hitgroup == HITGROUP_HEAD and bit.band(dmgtype, DMG_CLUB + DMG_SLASH) > 0 then
		sound.Play("bones/bone" .. math.random(8) .. ".mp3", dmgPos, 75, math.random(95, 105), 1)
		sound.Play("zcitysnd/player/footsteps/flesh" .. math.random(1, 10) .. ".wav", dmgPos, 70, math.random(95, 120), 1)

		-- heavy melee weapons take the head clean off on a heavy hit, right on
		-- impact: the check used to sit in the delayed dmgstack timer, so the
		-- head only exploded about a second after the hit
		if (dmg or 0) >= 15 and not org.headamputated then
			local wep = IsValid(att) and att:IsPlayer() and att:GetActiveWeapon() or nil

			if IsValid(wep) and (wep.Base == "weapon_melee" or wep.ismelee2)
				and (wep.TwoHanded or (wep.weight or 0) >= 1.4)
				and math.random(10) == 1 then
				hg.ExplodeHead(ent, dirCool)
			end
		end

		-- the skull is already open: every further blow is a wet one and throws
		-- a small cloud. The blow that cracks it keeps its own effect
		-- (input_list.skull); the short gate only merges double hits of one swing.
		if (org.skull or 0) >= 1 and (org.hgWetHeadNext or 0) <= time
			and not org.headamputated and not ent.headexploded and not ent.noHead
			and (ent.hgCurbStompAt or 0) <= time then -- a curb stomp has its own, bigger one
			org.hgWetHeadNext = time + 0.12
			if skullBefore >= 1 then
				if hg.WetHeadHitSound then hg.WetHeadHitSound(dmgPosRaw) end
				if hg.BloodMist then hg.BloodMist(org.owner, dmgPosRaw, vector_up * 0.6 - dirCool, 6) end
			end
		end
	end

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

	-- Arm cuts bleed, but a knife slash across the wrist should not leave the
	-- same wound severity as a deep torso cut. The old 12x slash blood made one
	-- forearm cut drain a player before they could bandage it.
	if dmgInfo:IsDamageType(DMG_SLASH)
		and (hitgroup == HITGROUP_LEFTARM or hitgroup == HITGROUP_RIGHTARM) then
		dmgBlood = dmgBlood * 0.55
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
		local painadd = dmgHurt * painMul * 2.5
		local instantPainMul = 0.2
		local instant_pain = instantPainMul * painadd
		local slow_pain = (1 - instantPainMul) * painadd
		org.painadd = org.painadd + slow_pain
		-- Part of the pain is felt on impact (sharp "ouch" + hit flash); the rest
		-- builds up over the next moments. Without this the whole pain value
		-- ramped in at 20/s and never produced an impact spike on the client.
		org.avgpain = math.min(org.avgpain + instant_pain, 150)
		org.shock = math.min(org.shock + instaPain * shockMul * 4.5 * math.Clamp(pen / 5,1,2), 70)
		org.immobilization = math.min(org.immobilization + immobilization * immobilizationMul, 30)
		org.lasthit = CurTime()
		
		local adrenalineMul = math.min(math.max(1 + org.adrenaline, 1), 1.2)
		local adrenaline = org.adrenaline
		local analgesiaMul = (org.analgesia * 4 + 1)
		local painkillerMul = (org.painkiller * 0.5 + 1)
	
		org.shock_turn = 10 * (!org.otrub and 1 or 0.1)
	
		if org.shock > org.shock_turn * 1.5 * analgesiaMul * painkillerMul then
			-- shock from the hit knocks them down: stagger first, scaled by the
			-- damage just taken (sh_knockdown_stagger.lua)
			timer.Simple(0, function()
				local knockdown = hg.KnockdownFake or hg.Fake
				knockdown(org.owner)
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
		-- Health is applied once near the end of the hook for every player.
		-- The old superfighter-only branch here used to be the only health
		-- subtraction in the whole system, so ordinary players never lost HP.
	end
	--end
	
	if not org.otrub and org.adrenalineAdd >= 0 and IsValid(org.owner) then// and dmgInfo:IsDamageType(DMG_BULLET + DMG_BLAST + DMG_BUCKSHOT + DMG_SLASH + DMG_CLUB + DMG_BURN) then
		org.owner:AddNaturalAdrenaline(instaPain * 0.75 * (dmgInfo:IsDamageType(DMG_BLAST) and 4 or 1) * (dmgInfo:IsDamageType(DMG_BULLET+DMG_BUCKSHOT) and 4 or 1))
	end
	
	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST + DMG_SLASH) or (dmgInfo:IsDamageType(DMG_GENERIC + DMG_VEHICLE + DMG_FALL + DMG_CLUB)) then
		local hook_info = {
			bleed = dmgBlood,
			input_hole = inputHole,
			output_hole = outputHole,
			bone = bone,
			restricted = false,
		}
		
		hook_Run("PreHomigradDamageBulletBleedAdd", org.fakePlayer and ent or ply, org, dmgInfo, hitgroup, attacker.harm, hitBoxs, inputHole, hook_info)
		
		if(!hook_info.restricted)then
			-- A weapon stab always leaves a bleeding wound. A hard head hit
			-- with a weapon does too, even for blunt damage types that would
			-- normally produce no bleeding at all.
			local hardHead = hitgroup == HITGROUP_HEAD
				and (tonumber(dmgInfo:GetDamage()) or 0) >= 12
				and dmgInfo:IsDamageType(DMG_SLASH + DMG_CLUB + DMG_BULLET + DMG_BUCKSHOT)
			local stabbing = dmgInfo:IsDamageType(DMG_SLASH)
			if stabbing or hardHead then
				hook_info.bleed = math.max(tonumber(hook_info.bleed) or 0, hardHead and 10 or 6)
			end
			if stabbing and (hitgroup == HITGROUP_LEFTARM or hitgroup == HITGROUP_RIGHTARM) then
				hook_info.bleed = math.min(hook_info.bleed, 14)
			end

			local woundBone = bone
			if hitgroup == HITGROUP_HEAD then
				local hb = ent:LookupBone("ValveBiped.Bip01_Head1")
				local hp = hb and ent:TranslateBoneToPhysBone(hb)
				if hp and hp >= 0 then woundBone = hp end
			end

			hg.organism.AddWound(ent, tr, woundBone or -1, dmgInfo, dmgPos, hook_info.bleed, inputHole, outputHole)

			-- Body-material blood decals are intentionally disabled here: the
			-- detail-render-target material turned player/ragdoll materials
			-- black on death. The wound above still bleeds and spawns blood
			-- particles; weapons keep their own (fixed) decal path.
		end
	end
	
	if ply or org.fakePlayer then
		hook_Run("HomigradDamage", org.fakePlayer and ent or ply, dmgInfo, hitgroup, ent, attacker.harm, hitBoxs, inputHole)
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
			
			if bone then
				hg.AddForceRag(ply, bone, force * 0.5, 0.5)

				local forceRag = ply.AddForceRag[bone]
				if forceRag and forceRag[2] and forceRag[2]:Length() > 4500 then //ð┐ð¥-ð╝ð¥ðÁð╝Ðâ ð║ð░ð║ð©ðÁ-Ðéð¥ ð▒ð¥ð╗ÐîÐêð©ðÁ ðÀð¢ð░ÐçðÁð¢ð©ÐÅ, ð¢ðÁ?
					-- a standing player staggers first (sh_knockdown_stagger.lua)
					if forceRag[2]:Length() > 7000 then
						if hg.KnockdownStun then
							hg.KnockdownStun(ply, 0.5, 2, 0.7)
						else
							hg.StunPlayer(ply, 0.5)
							hg.LightStunPlayer(ply, 2)
						end
					elseif hg.KnockdownStun then
						hg.KnockdownStun(ply, nil, 2, 0.4)
					else
						hg.LightStunPlayer(ply, 2)
					end
				end
			end
		end
		
		if ent:IsRagdoll() then
			-- `bone` can come from a fallback trace against a different entity,
			-- so it is not guaranteed to be a valid physics-object index for
			-- this ragdoll. Guard it instead of indexing a nil physics object.
			local phys = ent:GetPhysicsObjectNum(bone or 0)
			if IsValid(phys) then
				phys:ApplyForceCenter(force * 1)
			end
		end
	end

	if dmgInfo:IsDamageType(DMG_BLAST) then
		hitgroup = table.Random({
			HITGROUP_LEFTARM,
			HITGROUP_RIGHTARM,
			HITGROUP_RIGHTLEG,
			HITGROUP_LEFTLEG,
			HITGROUP_HEAD
		})
	end

	local lend = math.max(0.1, (ent:GetPos() - dmgInfo:GetDamagePosition()):Length())
	local damageStack = dmg_before / (dmgInfo:IsDamageType(DMG_BULLET) and RagdollDamageBoneMul[hitgroup] or 1)
	--print(damageStack, 3)
	damageStack = damageStack * (dmgInfo:IsDamageType(DMG_BLAST) and 200 / lend or 1) * (!dmgInfo:IsDamageType(DMG_CLUB+DMG_SLASH+DMG_BULLET+DMG_BLAST+DMG_SNIPER) and 0 or 1) * (ent:IsNPC() and 3 or 1)
	--damageStack = damageStack * (bullet and bullet.AmmoType and hg.ammotypeshuy[bullet.AmmoType] and hg.ammotypeshuy[bullet.AmmoType].BulletSettings and hg.ammotypeshuy[bullet.AmmoType].BulletSettings.Mass or 1) / 8
	
	org.dmgstack = org.dmgstack or {}
	org.dmgstack[hitgroup] = org.dmgstack[hitgroup] or {}
	local mul = (org.dmgstack[hitgroup][3] or 0) + 1
	org.dmgstack[hitgroup][1] = ((org.dmgstack[hitgroup][2] and (ent.organism.dmgstack[hitgroup][2] + 0.05 * mul) > CurTime()) and ent.organism.dmgstack[hitgroup][1] * ((ent.organism.dmgstack[hitgroup][2] + 0.05 * mul) - CurTime()) / (0.05 * mul) or 0) + damageStack * mul
	org.dmgstack[hitgroup][2] = CurTime()
	org.dmgstack[hitgroup][3] = (org.dmgstack[hitgroup][3] or 0) + damageStack / 500

	local mat
	if bone then
		local boneIndex = ent:TranslatePhysBoneToBone(bone)
		if boneIndex and boneIndex >= 0 then
			mat = ent:GetBoneMatrix(boneIndex)
		end
	end
	local hitgroup_max = 100--hitgroup == HITGROUP_HEAD and 150 or 30
	local instant = org.dmgstack[hitgroup][1] > hitgroup_max
	--print(damageStack, org.dmgstack[hitgroup][1], org.dmgstack[hitgroup][3])
	local blast = dmgInfo:IsDamageType(DMG_BLAST)
	
	timer.Create("dmgstack"..org.entindex, !instant and 1 or 0, 1, function()
		--if !IsValid(ply) then return end
		
		local rag = IsValid(ply) and (IsValid(ply:GetNWEntity("RagdollDeath", ply.FakeRagdoll)) and ply:GetNWEntity("RagdollDeath", ply.FakeRagdoll)) or ent:IsRagdoll() and ent or ent:IsNPC() and ent
		local org = rag and rag.organism or ent.organism

		timer.Simple(0.01, function()
			if !org then return end
			if !org.dmgstack then return end
			if !org.dmgstack[hitgroup] then return end
			if !org.dmgstack[hitgroup][1] then return end
			local should = org.dmgstack[hitgroup][1] > hitgroup_max

			local limbs = {
				"lleg",
				"rleg",
				"larm",
				"rarm",
			}

			if should and hitgrouptolimb[hitgroup] then
				if blast then
					for i, limb in ipairs(limbs) do
						if !org[limb.."amputated"] and math.random(5) < 200 / lend then
							hg.organism.AmputateLimb(org, limb)
						end
					end
				else
					if !org[hitgrouptolimb[hitgroup].."amputated"] then
						hg.organism.AmputateLimb(org, hitgrouptolimb[hitgroup])
					end
				end
			end

			-- (the heavy-melee head gib runs instantly on the hit now, so the
			-- old delayed decapitation check here is gone)

			-- Head blood cloud. This used to live after the standing-victim
			-- decap retry below, which returns early, so a standing player
			-- never got the cloud on a melee head hit.
			local squirtEnt = IsValid(rag) and rag or (IsValid(ent) and ent)
			local bulletHead = bit.band(dmgtype, DMG_BULLET + DMG_BUCKSHOT) > 0
			if IsValid(squirtEnt) and not bulletHead and not squirtEnt.bloodsquirted and not squirtEnt.headexploded
				and hitgroup == HITGROUP_HEAD
				and bit.band(dmgtype, DMG_BULLET + DMG_BUCKSHOT + DMG_CLUB + DMG_SLASH) > 0 then
				local meleeHead = bit.band(dmgtype, DMG_CLUB + DMG_SLASH) > 0
				if (meleeHead or math.random(4) == 1) and (org.pulse or 0) > 30 then
					local sqBoneName, sqMat = bonename, mat
					if squirtEnt.LookupBone then
						local hb = squirtEnt:LookupBone("ValveBiped.Bip01_Head1")
						if hb then
							sqBoneName = "ValveBiped.Bip01_Head1"
							sqMat = squirtEnt:GetBoneMatrix(hb)
						end
					end
					if sqBoneName and sqMat then
						squirtEnt.bloodsquirted = true

						-- Head arterial squirt disabled; the impact cloud and
						-- the opened-skull state are still set below.
						squirtEnt.hgHeadClouded = true
						local sOrg = squirtEnt.organism or org
						if sOrg then sOrg.headOpened = true end
					end
				end
			end

			if !IsValid(rag) then
				org.dmgstack[hitgroup][1] = nil
				org.dmgstack[hitgroup][2] = nil

				return
			end

			if IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll) then
				-- Standing victim: this check fires 0.01s after impact, which
				-- can be before the killing blow has processed the death. The
				-- old code discarded the stack here, so shots hard enough to
				-- amputate never decapitated. Give the death up to a second
				-- instead; the stack keeps accumulating meanwhile. A faking
				-- (downed) victim falls through: the body is already a
				-- ragdoll, and a hard head hit should take the head off
				-- (ExplodeHead kills the player).
				local function decapRetry(left)
					if not org.dmgstack or not org.dmgstack[hitgroup] or not org.dmgstack[hitgroup][1] then return end
					if not IsValid(ply) or not ply:Alive() then
						-- Re-resolve the current corpse: after the death a new
						-- organism (with its own stack and timers) owns the
						-- ragdoll, so a decap already run from that side must
						-- not be repeated here.
						local curRag = ent
						if IsValid(ply) and IsValid(ply:GetNWEntity("RagdollDeath", NULL)) then
							curRag = ply:GetNWEntity("RagdollDeath", NULL)
						end
						if org.dmgstack[hitgroup][1] > hitgroup_max and hitgroup == HITGROUP_HEAD and not org.headamputated
							and not (IsValid(curRag) and curRag.headexploded) then
							hg.ExplodeHead(ent, dirCool)
						end
						org.dmgstack[hitgroup][1] = nil
						org.dmgstack[hitgroup][2] = nil
						if IsValid(org.owner) then org.owner.fullsend = true end
						if hg.send_bareinfo then hg.send_bareinfo(org) end
					elseif left > 0 then
						timer.Simple(0.25, function() decapRetry(left - 1) end)
					else
						org.dmgstack[hitgroup][1] = nil
						org.dmgstack[hitgroup][2] = nil
						if IsValid(org.owner) then org.owner.fullsend = true end
						if hg.send_bareinfo then hg.send_bareinfo(org) end
					end
				end
				decapRetry(4) -- checks at ~0, 0.25, 0.5, 0.75, 1.0s while the death settles
				return
			end

			should = org.dmgstack[hitgroup][1] > hitgroup_max
			--print(rag, should, hitgroup == HITGROUP_HEAD, bonename, hitgroup, HITGROUP_HEAD)
			if should and hitgroup == HITGROUP_HEAD and decapType and not org.headamputated then
				hg.ExplodeHead(ent, dirCool)

				org.dmgstack[hitgroup][1] = nil
				org.dmgstack[hitgroup][2] = nil
			end
			
			-- The head blood cloud is handled above, before the standing-victim
			-- early return.

			org.dmgstack[hitgroup][1] = nil
			org.dmgstack[hitgroup][2] = nil

			if IsValid(org.owner) then
				org.owner.fullsend = true
			end
			if hg.send_bareinfo then
				hg.send_bareinfo(org)
			end
		end)
	end)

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

	-- EFFECT
	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then
		if dmgBlood > 1 and #inputHole > 0 then
			net.Start("hg_bloodimpact")
			net.WriteVector(dmgPos)
			net.WriteVector(dirCool / 15)
			net.WriteFloat(dmg / 10)
			net.WriteInt(1, 8)
			net.Broadcast()

			--[[if (hitgroup ~= HITGROUP_HEAD) then
				if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then
					local effdata = EffectData()
					effdata:SetOrigin( dmgPos )
					effdata:SetRadius(0)
					effdata:SetMagnitude(0)
					effdata:SetScale(0)
					util.Effect("BloodImpact",effdata)
				end
			end	]]
		end
	end
	
	if ply and !ply:GetNetVar("headcrab") and (ply.PlayerClassName != "Gordon" or ply.armors.head != "gordon_helmet") and ply.PlayerClassName ~= "headcrabzombie" then
		local attackerEnt = dmgInfo:GetAttacker()
		local class = IsValid(attackerEnt) and attackerEnt:GetClass() or ""

		if IsValid(attackerEnt) and attackerEnt:IsNPC() and headcrabs[class] then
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
			
			attackerEnt:Remove()
		end
	end

	-- Unified health damage for every player, fake or standing. The old
	-- system blocked engine damage with `return !ent:IsNPC()` and only
	-- subtracted HP for superfighters, so a shot into a faked body had no
	-- owner HP behind it and ordinary players looked bullet-proof. Use the
	-- same hitgroup-scaled `dmg_before` the organ system uses, apply it once,
	-- then block the engine copy.
	if IsValid(ply) and ply:IsPlayer() and ply:Alive() and not org.godmode then
		-- Scale by the hitgroup: a wrist/leg hit must not deal the same raw
		-- damage as a headshot (this is what made a wrist shot instantly kill
		-- bots while a headshot only faked them).
		local healthDamage = (dmg_before or 0) * (RagdollDamageBoneMul[hitgroup] or 1)
		if dmgInfo:IsDamageType(DMG_BURN) then
			healthDamage = healthDamage * 0.08
		end
		-- A sanity cap, not a balance value: placeholder 1000-damage triggers
		-- should still kill, but a typo cannot overflow into weirdness.
		healthDamage = math.Clamp(healthDamage, 0, 250)

		if healthDamage > 0 then
			local newHealth = ply:Health() - healthDamage
			ply:SetHealth(math.max(newHealth, 0))
			if newHealth <= 0 then
				timer.Simple(0, function()
					if IsValid(ply) and ply:Alive() then
						org.alive = false
						ply:Kill()
					end
				end)
			end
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

--[[hook.Add("HomigradDamage", "painsounds",function(ply, dmgInfo, hitgroup, ent) -- ðƒÐÇð©ð╝ðÁÐÇ ð©Ðüð┐ð¥ð╗ÐîðÀð¥ð▓ð░ð¢ð©ÐÅ HomigradDamage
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
	endpos:Add(dir) --ð▓ðÁÐÇð¥ÐÅÐéð¢ðÁðÁ ð▓ÐüðÁð│ð¥ Ðà3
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
	--ÐÅ ð¢ðÁ ðÁð▒Ðâ ð║ð░ð║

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
	if not IsValid(ent) then return end
	if ent.hgPoopSeizure then return end
	-- The getup animator drives the ragdoll through world collisions. Those
	-- contacts are animation noise, not an attack; letting them run through the
	-- crush/leg system amputated limbs during the getup.
	if IsValid(ent.AnimModule) then return end
	local getupOwner = hg.RagdollOwner and hg.RagdollOwner(ent) or nil
	if IsValid(getupOwner) then
		if IsValid(getupOwner.GetupAnim)
			or getupOwner.GetupRaising then
			return
		end
	end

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

	-- Falls: the linear formula above barely changes between a 3 m and a
	-- 30 m drop, so faked players survived anything. Hitting the world (or
	-- something heavy and static) fast scales with the square of the speed,
	-- like the energy of the impact: a short drop still only bruises, a
	-- rooftop breaks legs and ribs, a real height kills.
	local hitEnt = data.HitEntity
	local hard = hitEnt:IsWorld() or (IsValid(data.HitObject) and (not data.HitObject:IsMoveable() or data.HitObject:GetMass() > 300))
	if hard and speed > 600 then
		local over = (speed - 600) / 250
		dmg = dmg * (1 + over * over)
	end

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
		dmgInfo:SetDamageType(DMG_CRUSH)
	--end
	local att = data.HitObject:GetEntity():GetPhysicsAttacker(15)
	att = IsValid(att) and att or ent:GetPhysicsAttacker(15)
	dmgInfo:SetAttacker(IsValid(att) and att or IsValid(dmgInfo:GetAttacker()) and dmgInfo:GetAttacker() or game.GetWorld())
	att.harm = dmgInfo:GetDamage() / 15
	-- 100 is kil
	
	local ply = hg.RagdollOwner(ent)

	local traceResult = GetTraceDamage(ent, data.HitPos, -(data.OurOldVelocity - data.TheirOldVelocity))
	
	if not bone then
		bone = tr.PhysicsBone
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
	org.fearadd = org.fearadd + dmg * 0.5

	if not org.superfighter then
		if hitgroup == HITGROUP_LEFTLEG and (dmg * 3 > 0.25) then hg.organism.input_list.llegup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end--org.lleg = math.min(org.lleg + dmg, 1) end
		if hitgroup == HITGROUP_RIGHTLEG and (dmg * 3 > 0.25) then hg.organism.input_list.rlegup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end
		if hitgroup == HITGROUP_LEFTARM and (dmg * 2 > 0.2) then hg.organism.input_list.larmup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end
		if hitgroup == HITGROUP_RIGHTARM and (dmg * 2 > 0.2) then hg.organism.input_list.rarmup(org, bone, dmg * 1 * math.Rand(1, 2), dmgInfo) end
		if hitgroup == HITGROUP_CHEST and (dmg * 3 > 0.25) then hg.organism.input_list.chest(org, bone, dmg * 3, dmgInfo) end
		if hitgroup == HITGROUP_STOMACH and (dmg * 3 > 0.25) then hg.organism.input_list.pelvis(org, bone, dmg * 3, dmgInfo) end
		local physAng = data.PhysObject:GetAngles()
		
		if hitgroup == HITGROUP_STOMACH and physAng:Forward():Dot(data.HitNormal) > 0.6 then hg.organism.input_list.spine1(org, bone, dmg * (math.random(3) > 1 and 1 or 0) * 3, dmgInfo) end -- | ðÿ ðÆ ðƒðáðÉðÆðöðú ðƒð×ðºðòð£ðú ðú ðØðÉðí ðíðƒðÿðØðÉ ðøð×ð£ðÉðòðóðíð» ð×ðó ðƒðÉðöðòðØðÿð» ðØðÉ ðôðáðúðöð¼ ðÿðøðÿ ðûðÿðÆð×ðó...
		if hitgroup == HITGROUP_CHEST and physAng:Forward():Dot(data.HitNormal) > 0.6 then hg.organism.input_list.spine2(org, bone, dmg * (math.random(3) > 1 and 1 or 0) * 3, dmgInfo) end


		--print(dmg * 3, dmg * 80)
		if surfaceType and surfaceType ~= nil and bleedSurfaces[surfaceType] and (dmg * 3 > 0.17) and math.random(2) == 2 then
			hg.organism.AddWoundManual(ent,dmg*5,vector_origin,angle_zero,bone,CurTime() + (dmg * 250))
			--PrintTable(org.wounds)
		end
		--print(dmg)
		if dmg > 0.2 then
			org.internalBleed = org.internalBleed + (dmg * 2.5) 
		end

		if IsValid(org.owner) then
			org.owner:AddNaturalAdrenaline( math.min( dmg * 0.5, 4) )
		end

		if hitgroup == HITGROUP_HEAD then
			local hadhelmet = IsValid(org.owner) and org.owner.armors and org.owner.armors["head"] != nil
			
			hg.organism.input_list.skull(org, bone, dmg * 6 * (hadhelmet and 0.2 or 1), dmgInfo)
			
			org.consciousness = math.Approach(org.consciousness, 0, dmg * 20 * (hadhelmet and 0.2 or 1))
			
			//if dmg > 0.5 then
				hg.organism.input_list.spine3(org, bone, dmg * (math.random(4) == 1 and 1 or 0) * 3 * (hadhelmet and 0.5 or 1), dmgInfo)
			//end
			if dmg * 10 > 0.5 and !hadhelmet then
				org.otrub = true
				org.needotrub = true
				-- Guaranteed unconscious window: the module flags are reset
				-- at the start of every organism tick, so a one-tick true was
				-- immediately overwritten and the victim stood back up.
				org.unconUntil = math.max(org.unconUntil or 0,
					CurTime() + math.Clamp(5 + dmg, 5, 15))
				org.shock = org.shock + 10
			end

			-- neck snapping removed: head damage no longer force-breaks the neck
		end
	else
		local sfd = org.fakePlayer and ent or ply
		if not IsValid(sfd) then return end
		if sfd:Health() > 0 then
			sfd:SetHealth(sfd:Health()-dmg * 1)
		else
			sfd:Kill() 
			return
		end
	end

	hook_Run("HomigradDamage", ent, dmgInfo, hitgroup, ent, att.harm, {}, {})
	
	if org.isPly and ply then
		hook.Run("Org Think Call", ply, org)
		
		if (not ply:Alive() or not org.alive) and (math.Round(ply:GetInfoNum("hg_deathfadeout", 1)) == 1) then// or org.otrub or hg.organism.paincheck(org) or (ply:Health() <= 0) then
			if org.skull == 1 then
				//ent:SetNWString("PlayerName", "Unidentifiable person")
			end
			
			ply:ScreenFade(0, color_black, 1, 1)
			ply:ConCommand("soundfade 100 99999")
		end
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

-- DISABLED: neck snapping removed on request (it fired on arm damage too and
-- corrupted unrelated heads/necks). This is the single entry point used by
-- natural spine breaks, the homicide neck-break ability, the look-angle
-- anticheat and the admin tools, so neutralising it here removes all of them.
--
-- NOTE: in Lua a `return` must be the last statement in a block, so the old
-- body cannot stay after it. Keeping it here made this whole chunk fail to
-- compile, which left hg.organism.fake_spine*/input_list nil and broke the
-- fake system. The body is intentionally gone.
function hg.BreakNeck(ent)
	return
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

hook.Add("Ragdoll Collide", "organism", function(ragdoll, data)
	if ragdoll == data.HitEntity then return end
	if data.DeltaTime < 0.25 then return end
	if not ragdoll:IsRagdoll() then return end
	if data.HitEntity:IsPlayerHolding() then return end

	-- A decapitation throws a dozen chunks into the same body in one tick.
	-- Each collision used to run the full damage/hook chain, which spiked the
	-- server and produced the collision Lua errors. 20 Hz per body is plenty.
	local now = CurTime()
	-- (the other body parts of one landing bypass the throttle, once each:
	-- see the landing window in sv_tier_0's PhysicsCollide callback)
	if not data.hgLandingPart then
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
	ply.IntestinesGibbed = nil -- reset disembowel flag on respawn
end)

hook.Add("Player Getup", "huyhhgss", function(ply)
	if ply.callback_physics then ply:RemoveCallback("PhysicsCollide",ply.callback_physics) ply.callback_physics = nil end
	
	ply.callback_physics = ply:AddCallback("PhysicsCollide",function(ply,data)
		if data.HitEntity:IsPlayerHolding() then return end
		if ply:GetGroundEntity() == data.HitEntity then return end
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
	-- The CSS-bullet path can invoke the hit callback without the optional
	-- bullet info table; never index it blindly.
	if not bullet then bullet = { Penetration = 1 } end

	for i, detail in pairs(details) do
		local lpos, lang, mins, maxs = detail.lpos, detail.lang, detail.mins, detail.maxs

		if detail.boxcalc then
			lpos, lang, mins, maxs = detail.boxcalc(ent)
		end
		
		if !lpos then continue end

		local pos, ang = LocalToWorld(lpos, lang, ent:GetPos(), ent:GetAngles())

		-- (start, DELTA): the second argument is relative, as in stock Z-City
		local hitpos, hitnormal, frac = util.IntersectRayWithOBB(tr.HitPos, tr.Normal * 1000, pos, ang, mins, maxs)
		
		debugoverlay.BoxAngles(pos, mins, maxs, ang, 1, color_white)
		debugoverlay.Line(tr.HitPos, tr.HitPos + tr.Normal * 1000, 1, color_white, true)
		
		if hitpos then
			maxdmg = math.max(maxdmg, detail.dmgmul)
			penetration = penetration and detail.penetration < bullet.Penetration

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