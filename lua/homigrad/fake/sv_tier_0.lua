local PLAYER = FindMetaTable("Player")
if not HookGetRagdollEntity then HookGetRagdollEntity = PLAYER.GetRagdollEntity end
function PLAYER:GetRagdollEntity()
	local ent = self:GetNWEntity("RagdollDeath")
	return IsValid(ent) and ent or HookGetRagdollEntity(self)
end

function PLAYER:CreateRagdoll()
	return false
end

local hook_Run = hook.Run
-- fractured: the invisible targets for NPCs are NPCs themselves, and every knockdown made a new one.
-- Without an NPC on the map nobody needs them: they come with the first one (hg.NPCsAbout)
hook.Add("PreCleanupMap", "bull_add", function() hg.NPCsAbout = nil end)
hook.Add("OnEntityCreated", "bull_add", function(npc)
	timer.Simple(0, function()
		if IsValid(npc) then
			local class = npc:GetClass()
			if class == "npc_bullseye" then return end
			if npc:IsNPC() or string.StartsWith(class, "npc_") or string.StartsWith(class, "terminator_") then
				if not hg.NPCsAbout then
					hg.NPCsAbout = true
					for _, ply in player.Iterator() do
						if ply:Alive() then
							local rag = ply.FakeRagdoll
							if IsValid(rag) then hg.RagdollBull(ply, rag) elseif hg.GiveBull then hg.GiveBull(ply) end
						end
					end
				end
				if not npc.AddEntityRelationship or not npc.Disposition then return end
				for i, ent in pairs(ents.FindByClass("npc_bullseye")) do
					if IsValid(ent) and IsValid(ent.ply) then npc:AddEntityRelationship(ent, npc:Disposition(ent.ply)) end
				end
			end
		end
	end)
end)
local vecZero = Vector(0,0,0)

--[[

ValveBiped.Bip01_Pelvis 12.775918006897
ValveBiped.Bip01_Spine2 24.36336517334
ValveBiped.Bip01_R_UpperArm     3.4941370487213
ValveBiped.Bip01_L_UpperArm     3.441034078598
ValveBiped.Bip01_L_Forearm      1.7655730247498
ValveBiped.Bip01_L_Hand 1.0779889822006
ValveBiped.Bip01_R_Forearm      1.7567429542542
ValveBiped.Bip01_R_Hand 1.0214320421219
ValveBiped.Bip01_R_Thigh        10.212161064148
ValveBiped.Bip01_R_Calf 4.9580898284912
ValveBiped.Bip01_Head1  5.169750213623
ValveBiped.Bip01_L_Thigh        10.213202476501
ValveBiped.Bip01_L_Calf 4.9809679985046
ValveBiped.Bip01_L_Foot 2.3848159313202
ValveBiped.Bip01_R_Foot 2.3848159313202

12.775918006897 0
24.36336517334  3
3.4941370487213 9
3.441034078598  14
1.7655730247498 15
1.0779889822006 16
1.7567429542542 10
1.0214320421219 11
10.212161064148 18
4.9580898284912 19
5.169750213623  6
10.213202476501 22
4.9809679985046 23
2.3848159313202 24
2.3848159313202 20
]]--

hg = hg or {}

hg.cachedmodels = {}

local function cacheModel(ragdoll)
	local model = ragdoll:GetModel()
		
	if not hg.cachedmodels[model] then
		local tbl = {}
		hg.cachedmodels[model] = {}
		for i = 0,ragdoll:GetPhysicsObjectCount()-1 do
			tbl[i] = ragdoll:GetBoneName(ragdoll:TranslatePhysBoneToBone(i))
		end

		for i, bone in pairs(tbl) do
			hg.cachedmodels[model][bone] = i
		end
	end
end

hg.cacheModel = cacheModel

local IdealMassPlayer = hg.IdealMassPlayer

local fixbones = {
	["ValveBiped.Bip01_Pelvis"] = true,
	["ValveBiped.Bip01_L_Thigh"] = true,
	["ValveBiped.Bip01_R_Thigh"] = true,
	["ValveBiped.Bip01_R_Calf"] = true,
	["ValveBiped.Bip01_L_Calf"] = true,
	//["ValveBiped.Bip01_L_Hand"] = true,
}

-- what NPCs shoot at while somebody is down
function hg.RagdollBull(ply, ragdoll)
	if IsValid(ragdoll.bull) then return end
	ragdoll.bull = ents.Create("npc_bullseye")
	local bull = ragdoll.bull
	bull.ply = ply
	bull.rag = ragdoll
	-- Resolve the head physics object by bone name. Hardcoded index 10 breaks
	-- on custom models with fewer/different physics objects, and returning here
	-- after the ragdoll was spawned left hg.Fake hiding the player with no body.
	local headBone = ragdoll:LookupBone("ValveBiped.Bip01_Head1")
	local headPhysNum = headBone and ragdoll:TranslateBoneToPhysBone(headBone) or -1
	local bodyphy = (headPhysNum and headPhysNum >= 0) and ragdoll:GetPhysicsObjectNum(headPhysNum) or nil
	if not IsValid(bodyphy) then bodyphy = ragdoll:GetPhysicsObject() end
	if IsValid(bodyphy) then
		bull:SetPos(bodyphy:GetPos()+bodyphy:GetAngles():Right()*7)
	else
		bull:SetPos(ragdoll:GetPos())
	end
	bull:SetAngles( ragdoll:GetAngles() )
	bull:SetMoveType(MOVETYPE_OBSERVER)
	bull:SetKeyValue( "targetname", "Bullseye" )
	bull:SetKeyValue( "health","9999" )
	bull:SetKeyValue( "spawnflags","256" )
	bull:Spawn()
	bull:Activate()
	bull:SetNotSolid(true)

	for _, class in ipairs({ "npc_*", "terminator_*" }) do
		for _, ent in ipairs(ents.FindByClass(class)) do
			if IsValid(ent) and ent.AddEntityRelationship then ent:AddEntityRelationship(bull, ent:Disposition(ply)) end
		end
	end
end

function hg.Ragdoll_Create(ply)
	local Data = duplicator.CopyEntTable( ply )
	local ragdoll = ents.Create("prop_ragdoll")
	duplicator.DoGeneric( ragdoll, Data )

	-- Timestamp for systems that need to know how long this body has been a
	-- ragdoll (mid-air dropkicks must not fire on the first collision after
	-- entering ragdoll).
	ragdoll.hgFakeStartTime = CurTime()

	ragdoll:SetPos(ply:GetPos())
	ragdoll:SetAngles(ply:GetAngles())
	--ragdoll:SetVelocity(ply:GetVelocity())
	ragdoll:SetModel(ply:GetModel())
	ragdoll.CurAppearance = ply.CurAppearance and table.Copy(ply.CurAppearance) or nil

	-- Duplicator copies the model but not the player's facemap/clothes
	-- submaterials or bodygroups. Copy them so the face survives fake/death.
	local mats = ply:GetMaterials() or {}
	for i = 0, #mats - 1 do
		local mat = ply:GetSubMaterial(i)
		if mat and mat ~= "" then
			ragdoll:SetSubMaterial(i, mat)
		end
	end

	for k, v in ipairs(ply:GetBodyGroups() or {}) do
		if v.name and v.submodels and #v.submodels > 0 then
			ragdoll:SetBodygroup(k - 1, ply:GetBodygroup(k - 1))
		end
	end

	local bodygroups = ply:GetBodyGroups()
	ragdoll:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	ragdoll:Spawn()
	ragdoll:Activate()

	-- Death bodies are created through this path without going through the
	-- fake-body "Fake" hook that normally disables stretch. Without this the
	-- joints can separate and the legs/arms visibly stretch across the floor
	-- (especially on corpses left by a heavy melee hit).
	pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)

	-- Carry existing amputation flags onto a newly spawned fake/death body;
	-- these are what the client gore pass uses to keep missing limbs hidden.
	for _, limb in ipairs({ "head", "lleg", "rleg", "larm", "rarm" }) do
		if ply:GetNWBool("HG_Amputated_" .. limb, false) then
			ragdoll:SetNWBool("HG_Amputated_" .. limb, true)
			ragdoll:SetNWInt("HG_Stump_" .. limb, ply:GetNWInt("HG_Stump_" .. limb, 0))
		end
	end
	if ply:GetNWBool("HG_HeadAmputated", false) then
		ragdoll:SetNWBool("HG_HeadAmputated", true)
		ragdoll:SetNWBool("HG_NoHead", true)
	end
	for _, limb in ipairs({ "lleg", "rleg" }) do
		if ply:GetNWBool("HG_LegAmputated_" .. limb, false) then
			ragdoll:SetNWBool("HG_LegAmputated_" .. limb, true)
		end
	end

	-- Player appearance models often have no $surfaceprop (or inherit a
	-- concrete/plastic one), so their ragdoll physics emits stock concrete
	-- scrape/impact sounds when a fake body is dragged across the floor.
	-- Silence the stock physics surface; ragdoll physics audio is blocked
	-- separately.
	for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
		local phys = ragdoll:GetPhysicsObjectNum(i)
		if IsValid(phys) then phys:SetMaterial("gmod_silent") end
	end

	ragdoll:AddEFlags(EFL_NO_DAMAGE_FORCES + EFL_DONTBLOCKLOS)
	--ragdoll:AddFlags(FL_NOTARGET)
	--ply:AddFlags(FL_NOTARGET)

	hg.queue_ragdolls[ragdoll] = {}

	if IsValid(ply.bull) then ply.bull:Remove() ply.bull = nil end
	if hg.NPCsAbout then hg.RagdollBull(ply, ragdoll) end

	ragdoll:CallOnRemove("removeBull", function()
		hg.queue_ragdolls[ragdoll] = nil

		if IsValid(ragdoll.bull) then
			ragdoll.bull:Remove()
		end
	end)
	ragdoll:AddCallback("PhysicsCollide", function(outEnt, data)
		-- The engine's DeltaTime counts the body's own limbs bumping into each
		-- other, so a tumbling body landed with a tiny delta and took no fall
		-- damage. Time it from the last contact with anything else, with the
		-- same 1 second cap the engine uses (damage scales with it).
		-- (their own limbs on each other are most of it, many times a tick, and nobody wants to know)
		if data.HitEntity == ragdoll then return end
		local now = CurTime()
		local last = ragdoll.hgLastExtCollide
		ragdoll.hgLastExtCollide = now
		data.DeltaTime = last and math.min(now - last, 1) or 1
		hook_Run("Ragdoll Collide", ragdoll, data)
	end)
	local velocity = ply:GetVelocity()
	--local phys = ragdoll:GetPhysicsObject()
	--if IsValid(phys) then --phys:SetMass(20)
	--end
	
	--[[local phys = ragdoll:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(20)
	end]]--

	local model = ragdoll:GetModel()
	
	cacheModel(ragdoll)

	local offset = ply:GetPos() - ply:GetBoneMatrix(0):GetTranslation() + vector_up * 36
	-- crouched the hips are not 36 units up: the body starts where it is, not in the air
	if ply:Crouching() and ply:OnGround() then offset.z = 1 end
	
	if ply:InVehicle() then
		local veh = ply:GetVehicle()
		veh.rags = veh.rags or {}
		table.insert(veh.rags, ragdoll)
	end

	for physNum = 0, ragdoll:GetPhysicsObjectCount() - 1 do
		local phys = ragdoll:GetPhysicsObjectNum(physNum)
		local bone = ragdoll:TranslatePhysBoneToBone(physNum)
		if bone < 0 then continue end
		local matrix = ply:GetBoneMatrix(bone)
		ply.AddForceRag = ply.AddForceRag or {}
		ply.AddForceRag[physNum] = ply.AddForceRag[physNum] or {}
		local vel = (ply.AddForceRag[physNum][2] or vecZero) * math.max(0, (ply.AddForceRag[physNum][1] or CurTime()) - CurTime()) / 0.25
		
		--print(ragdoll:GetBoneName(ragdoll:TranslatePhysBoneToBone(hg.cachedmodels[model][ragdoll:GetBoneName(bone)])),ragdoll:GetBoneName(bone),IdealMassPlayer[ragdoll:GetBoneName(bone)])
		
		phys:SetMass(IdealMassPlayer[ragdoll:GetBoneName(bone)] or 4)
		phys:SetVelocity(velocity)
		phys:ApplyForceCenter(vel)

		--phys:SetContents(bit.band(phys:GetContents(), bit.bnot(MASK_SHOT)))
		
		ply.AddForceRag[physNum][2] = vecZero
		
		/*local ent = Entity(1)
		for i=0, ent:GetNumPoseParameters() - 1 do
			local min, max = ent:GetPoseParameterRange( i )
			print( ent:GetPoseParameterName( i ) .. ' ' .. min .. " / " .. max )
		end*/

		local bonename = ragdoll:GetBoneName(bone)
		local hitgroup = hg.bonetohitgroup[bonename]--( ent:IsPlayer() and tr.HitGroup or hg.bonetohitgroup[bonename])
		
		if hg.BoneLost(ply.organism, bonename) then
			--phys:SetContents(CONTENTS_EMPTY)
			Gib_RemoveBone(ragdoll, bone, physNum, true)
			--phys:SetCollisionGroup(COLLISION_GROUP_WORLD)
		end

		if ply:InVehicle() then
			local veh = ply:GetVehicle()
			local veh2 = ply.GetSimfphys and IsValid(ply:GetSimfphys()) and ply:GetSimfphys() or ply:GetVehicle()

			//ply.nocollide1 = constraint.NoCollide(ragdoll, veh, physNum, 0)
			//ply.nocollide2 = constraint.NoCollide(ragdoll, IsValid(veh:GetParent()) and veh:GetParent() or veh, physNum, 0)

			ragdoll:SetParent(IsValid(veh:GetParent()) and veh:GetParent() or veh)

			//ragdoll:SetCollisionGroup(COLLISION_GROUP_DEBRIS)

			ply:SetEyeAngles(angle_zero)

			local OwOveh = veh:GetModel() == "models/props_junk/popcan01a.mdl"
			local add = vector_origin

			local OwOcar = false
			if veh2:GetModel() == "models/vehicles/7seatvan.mdl" then
				OwOcar = true
			end

			local matrix = ply:GetBoneMatrix(bone)

			local pos = matrix:GetTranslation() + veh:GetAngles():Up() * 5// + (OwOcar and veh:GetAngles():Right() * 3 + veh:GetAngles():Forward() * 2 or vector_origin)
			if veh:GetClass() == "prop_vehicle_airboat" and veh:GetInternalVariable("EnableGun") then
				--pos:Add(veh:GetAngles():Right() * 10 + veh:GetAngles():Forward() * -10 + veh:GetAngles():Up() * -15)
				pos:Add(veh:GetAngles():Right() * 10)
			end
			
			local ang = matrix:GetAngles()// + (OwOcar and Angle(0, -90, 0) or Angle(0, 0, 0))

			//ply:GetBoneMatrix(0):GetTranslation()
			//local pos, ang = hg.RotateAroundPoint2(pos, ang, vector_origin, vector_origin, Angle(-90,0,0))
			phys:SetPos(pos)
			phys:SetAngles(ang)

			//ragdoll:SetCollisionGroup(COLLISION_GROUP_WORLD)

			if fixbones[ragdoll:GetBoneName(bone)] then
				local weld = constraint.Weld(ragdoll, IsValid(veh:GetParent()) and veh:GetParent() or veh, physNum, 0, 10000, false, false)

				ragdoll.welds = ragdoll.welds or {}
				table.insert(ragdoll.welds, weld)
				if IsValid(weld) then
					weld:CallOnRemove("removeOwO", function()
						if ragdoll.removingwelds then return end
						//hook.Run("CanExitVehicle", ply, veh)
						if !hg.leaveveh then hg.fallfromveh = true end
						hg.leaveveh = true
						if IsValid(ply) then ply:ExitVehicle() end

						table.RemoveByValue(veh.rags, ragdoll)

						timer.Simple(0.1, function()
							if IsValid(ragdoll) then
								for physNum = 0, ragdoll:GetPhysicsObjectCount() - 1 do
									local phys = ragdoll:GetPhysicsObjectNum(physNum)
									local bone = ragdoll:TranslatePhysBoneToBone(physNum)
									phys:SetMass(IdealMassPlayer[ragdoll:GetBoneName(bone)] or 4)
								end
							end
						end)

						if ragdoll.welds then
							for i, weld in pairs(ragdoll.welds) do
								if IsValid(weld) then weld:Remove() end
							end
							
							ragdoll.welds = nil
						end

						if IsValid(ply.nocollide1) then
							ply.nocollide1:Remove()
							ply.nocollide1 = nil
						end

						if IsValid(ply.nocollide2) then
							ply.nocollide2:Remove()
							ply.nocollide2 = nil
						end
					end)
				end
			end
		end

		phys:SetPos(matrix:GetTranslation() + (ply:InVehicle() and vector_origin or offset))
		phys:SetAngles(matrix:GetAngles())
		if ragdoll:GetBoneName(bone) == "ValveBiped.Bip01_Head1" then
			local _,ang = LocalToWorld(vecZero,Angle(-80,0,90),vecZero,ply:EyeAngles())
			phys:SetAngles(ang)
		end
		--phys:EnableDrag(true)
		--phys:SetDragCoefficient( 1500 )
		--phys:SetDamping(0,2)
		--print(bone)
		--[[if !string.find(ragdoll:GetBoneName(bone),"L") then
			phys:EnableMotion(false)
		end--]]
		phys:Wake()
	end

	ragdoll:SetNWString("PlayerName", ply:GetNWString("PlayerName") or ply:Name())
	ragdoll:SetNWVector("PlayerColor", ply:GetPlayerColor())
	--print(ply:GetNetVar("Accessories","none"))
	--timer.Simple(1,function()
	--print(ragdoll:GetNetVar("Accessories","none"))
	--end)

	ply:SetNWEntity("FakeRagdoll",ragdoll)

	ragdoll:SetNWEntity("ply", ply)
	--ply:SetPos(ragdoll:GetPos())

	--[[if ply.organism.LodgedEntities then
		timer.Simple(0, function()
			for lodged, settings in pairs(ragdoll.organism.LodgedEntities) do
				constraint.RemoveConstraints(lodged, "Weld")

				timer.Simple(0, function()
					local phys_obj = ragdoll:GetPhysicsObjectNum(settings.PhysBoneID)
					local pos, ang = LocalToWorld(settings.OffsetPos, settings.OffsetAng, phys_obj:GetPos(), phys_obj:GetAngles())

					lodged:SetPos(pos)
					lodged:SetAngles(ang)
					
					constraint.Weld(lodged, ragdoll, 0, settings.PhysBoneID, 0, true, false)			
					
					lodged:SetPos(pos)
					lodged:SetAngles(ang)
				end)
			end
		end)
	end]]

	hook_Run("Ragdoll_Create", ply, ragdoll)
	
	ragdoll.ply = ply
	ApplyAppearanceRagdoll(ragdoll, ply)
	return ragdoll
end

local Ragdoll_Create = hg.Ragdoll_Create
util.AddNetworkString("Player Ragdoll")
local function NET_Fake(self, ply, send)
	ply:SetNWEntity("FakeRagdoll",self)
	net.Start("Player Ragdoll")
	net.WriteEntity(ply)
	net.WriteEntity(self)
	--net.WriteInt(self:EntIndex(),32)
	if IsValid(send) and send:IsPlayer() then
		net.Send(send)
	else
		net.Broadcast()
	end
end

local function NET_Fake2(num, ply, send)
	ply:SetNWEntity("FakeRagdoll", Entity(num))
	net.Start("Player Ragdoll")
	net.WriteEntity(ply)
	net.WriteEntity(Entity(num) or NULL)
	--net.WriteInt(num,32)
	if IsValid(send) and send:IsPlayer() then
		net.Send(send)
	else
		net.Broadcast()
	end
end

-- fade: seconds the clients take from the last pose of the body into the player (hg.UnfakeBlend, cl_fake.lua)
local function NET_Up(ply, send, fade)
	net.Start("Player Ragdoll")
	net.WriteEntity(ply)
	net.WriteEntity(NULL)
	net.WriteFloat(fade or 0)
	--net.WriteInt(0,32)
	if IsValid(send) and send:IsPlayer() then
		net.Send(send)
	else
		net.Broadcast()
	end
end

local function ClearHeadState(ply)
	ply:SetNWBool("HG_Amputated_head", false)
	ply:SetNWBool("HG_HeadAmputated", false)
	ply:SetNWBool("HG_NoHead", false)
	ply.noHead = nil
	ply.headexploded = nil
	ply.hgHeadClouded = nil
end

hook.Add("PlayerSpawn", "HG_ClearAmputationNW", function(ply)
	-- A living player always has a head (decapitation kills), so whatever
	-- kind of spawn this is, drop the head flags unless the organism itself
	-- still says the head is gone. These flags used to survive a respawn
	-- whenever OverrideSpawn was set, leaving the new body headless.
	local org = ply.organism
	if not (org and org.headamputated) then ClearHeadState(ply) end
	timer.Simple(0, function()
		if IsValid(ply) and ply:Alive() and not (ply.organism and ply.organism.headamputated) then
			ClearHeadState(ply)
		end
	end)

	-- FakeUp also calls Spawn(). Those spawns are flagged with OverrideSpawn
	-- and must keep the current life's amputations. A real respawn starts a
	-- fresh organism, so clear the visual flags as well.
	if OverrideSpawn then return end
	for _, limb in ipairs({ "head", "lleg", "rleg", "larm", "rarm" }) do
		ply:SetNWInt("HG_Stump_" .. limb, 0)
		ply:SetNWBool("HG_Amputated_" .. limb, false)
	end
	ply:SetNWBool("HG_HeadAmputated", false)
	ply:SetNWBool("HG_NoHead", false)
	for _, limb in ipairs({ "lleg", "rleg" }) do
		ply:SetNWBool("HG_LegAmputated_" .. limb, false)
	end
end)

hook.Add("PlayerSpawn", "Fake", function(ply)
	ply:RemoveFlags(FL_NOTARGET)
	ply:SetCollisionGroup(COLLISION_GROUP_PLAYER)
	if OverrideSpawn then return end
	if ply.gottarespawn then
		ply:SetNWEntity("RagdollDeath", NULL)
		ply.gottarespawn = nil
	end
	-- (only the kill that happens while joining leaves no body, not the first real death)
	timer.Simple(0.5, function() if IsValid(ply) and ply:Alive() then ply.zc_joinkill = nil end end)
	--NET_Fake2(0, ply)
	timer.Simple(.1, function()
		if IsValid(ply.organism) then
			ply.organism.holdingbreath = false
		end
		-- fractured: no held-breath squint carried over into the new life
		if IsValid(ply) then ply:SetNWBool("HG_HoldBreath", false) end
	end)
	ply:SetCanZoom(false)
end)

-- local FrameTimeS
-- local LastTick = 0


-- hook.Add("Tick", "FPS Check", function()
-- 	FrameTimeS = SysTime() - (LastTick or SysTime())
-- 	LastTick = SysTime()

-- 	local tps = 1 / FrameTimeS

-- 	if tps < 66 then
-- 		print(tps)
-- 	end
-- end)

hg.ragdollFake = hg.ragdollFake or {}
--local ragdollFake = hg.ragdollFake
hook.Add("DoPlayerDeath", "Fake", function(ply)
	-- Joining players/bots are killed on initial spawn to become spectators.
	-- Do not drop a death ragdoll for that (bots would spawn as a corpse).
	if ply.zc_joinkill then
		ply.zc_joinkill = nil
		return
	end

	local ragdoll = ply.FakeRagdoll
	-- Always leave a body, even if RemoveRag cleared a moment earlier. There
	-- is no valid case where a player should die and vanish.
	if not IsValid(ragdoll) then
		ragdoll = Ragdoll_Create(ply)
		ply.FakeRagdoll = ragdoll
		if IsValid(ragdoll) then NET_Fake(ragdoll, ply) end
	end

	if not IsValid(ragdoll) then return end
	pcall(function() ragdoll:SetSaveValue("m_ragdoll.allowStretch", false) end)
	if IsValid(ragdoll.bull) then ragdoll.bull:Remove() end
	
	ply:SetNWEntity("RagdollDeath", ragdoll)
	ragdoll:SetNetVar("wounds", ply:GetNetVar("wounds"))
	ragdoll:SetNetVar("arterialwounds", ply:GetNetVar("arterialwounds"))
	ply.RagdollDeath = ragdoll
end)

hook.Add("PostPlayerDeath", "Garbage", function(ply)
	local ragdoll = HookGetRagdollEntity(ply)
	-- Never remove the body currently acting as this player's death ragdoll.
	-- When the player was already faked, DoPlayerDeath reuses that ragdoll;
	-- removing it here made the corpse disappear.
	local deathRagdoll = ply:GetNWEntity("RagdollDeath", NULL)
	if IsValid(ragdoll) and ragdoll ~= deathRagdoll then ragdoll:Remove() end

	-- Keep the client link when the corpse is the old fake ragdoll; clearing
	-- it stopped clients rendering the just-dead body.
	if not (IsValid(deathRagdoll) and ply.FakeRagdoll == deathRagdoll) then
		ply:SetNWEntity("FakeRagdoll", NULL)
	end
	--ply:SetNWEntity("RagdollDeath", ragdoll)

	ply.FakeRagdoll = nil
	hg.ragdollFake[ply] = nil
	
	ply.fakecd = 0
	ply.viewmode = 3
end)

local function RemoveRag(self, ply)
	if self.override then return end
	if not IsValid(ply) or ply.FakeRagdoll ~= self then return end
	ply.FakeRagdoll = nil
	ply.Removed = true
	if ply:Alive() then ply:Kill() end
	-- DoPlayerDeath should have produced a corpse. Do not clear the client
	-- link to it or the just-spawned body stops rendering.
	if not IsValid(ply:GetNWEntity("RagdollDeath", NULL)) then
		NET_Fake2(-1, ply)
	end
	ply.Removed = false
end

hg.queue_ragdolls = hg.queue_ragdolls or {}
hg.humans_cached = hg.humans_cached or {}

hook.Add("SetupPlayerVisibility", "fuckragdolls", function( ply )
	local queue = hg.queue_ragdolls

	for ent, tbl in pairs(queue) do--ðÁð╝Ðâ, ð¢ð░ð▓ðÁÐÇð¢ð¥ðÁ, ð▒ð¥ð╗Ðîð¢ð¥
		if not IsValid(ent) then queue[ent] = nil continue end
		if queue[ent].count == #hg.humans_cached then queue[ent] = nil continue end
		if queue[ent][ply] then continue end

		if IsValid(ent) then
			AddOriginToPVS( ent:GetPos() )
			queue[ent][ply] = true
			queue[ent].count = (queue[ent].count or 0) + 1
		end
	end

end)

hook.Add("SetupPlayerVisibility", "ragdollview", function( ply )
	local ent = IsValid(hg.ragdollFake[ply]) and hg.ragdollFake[ply] or ply:GetNWEntity("FakeRagdoll")
	
	if IsValid(ent) and !ent:TestPVS(ply) then
		AddOriginToPVS(ent:GetPos())
	end
end)

function hg.SavePoses(ply)
	ply.poses = {}
	if IsValid(ply.FakeRagdoll) then
		for i = 0, ply.FakeRagdoll:GetPhysicsObjectCount() - 1 do
			local obj = ply.FakeRagdoll:GetPhysicsObjectNum(i)
			local p, a = obj:GetPos(), obj:GetAngles()
			ply.poses[ply.FakeRagdoll:GetBoneName(ply.FakeRagdoll:TranslatePhysBoneToBone(i))] = {p, a}
		end
	end
end

function hg.ApplyPoses(ply)
	if IsValid(ply.FakeRagdoll) and ply.poses then
		for i, t in pairs(ply.poses) do
			local bone = ply.FakeRagdoll:LookupBone(i)
			local bon = bone and ply.FakeRagdoll:TranslateBoneToPhysBone(bone) or -1
			local obj = bon >= 0 and ply.FakeRagdoll:GetPhysicsObjectNum(bon)
			if not IsValid(obj) then continue end

			obj:SetPos(t[1])
			obj:SetAngles(t[2])
			obj:EnableMotion(false)

			timer.Simple(0.1, function()
				if IsValid(obj) then
					obj:EnableMotion(true)
				end
			end)
		end
	end
end

-- broken limbs hang loose (remorse)
hg.fakeBoneFlop = hg.fakeBoneFlop or {}
local fakeBoneFlop = hg.fakeBoneFlop
local fakeBoneMatrixCache = fakeBoneFlop.matrix_cache or {}
fakeBoneFlop.matrix_cache = fakeBoneMatrixCache

local fakeBoneParents = {
	["ValveBiped.Bip01_R_UpperArm"] = "ValveBiped.Bip01_Spine2",
	["ValveBiped.Bip01_L_UpperArm"] = "ValveBiped.Bip01_Spine2",
	["ValveBiped.Bip01_R_Forearm"] = "ValveBiped.Bip01_R_UpperArm",
	["ValveBiped.Bip01_L_Forearm"] = "ValveBiped.Bip01_L_UpperArm",
	["ValveBiped.Bip01_R_Thigh"] = "ValveBiped.Bip01_Pelvis",
	["ValveBiped.Bip01_L_Thigh"] = "ValveBiped.Bip01_Pelvis",
	["ValveBiped.Bip01_R_Calf"] = "ValveBiped.Bip01_R_Thigh",
	["ValveBiped.Bip01_L_Calf"] = "ValveBiped.Bip01_L_Thigh",
}

-- used only when a model's own joint limits can't be read: { x, y, z }
local fakeBoneLimits = {
	["ValveBiped.Bip01_R_UpperArm"] = { { -39, 39 }, { -79, 95 }, { -93, 23 } },
	["ValveBiped.Bip01_L_UpperArm"] = { { -30, 30 }, { -95, 84 }, { -86, 26 } },
	["ValveBiped.Bip01_R_Forearm"] = { { 0, 0 }, { 0, 0 }, { -149, 4 } },
	["ValveBiped.Bip01_L_Forearm"] = { { 0, 0 }, { 0, 0 }, { -149, 4 } },
	["ValveBiped.Bip01_R_Thigh"] = { { -12, 12 }, { -8, 75 }, { -97, 32 } },
	["ValveBiped.Bip01_L_Thigh"] = { { -12, 12 }, { -73, 6 }, { -93, 30 } },
	["ValveBiped.Bip01_R_Calf"] = { { 0, 0 }, { 0, 0 }, { -12, 126 } },
	["ValveBiped.Bip01_L_Calf"] = { { 0, 0 }, { 0, 0 }, { -8, 126 } },
}

-- how far past its limits a broken joint goes, in degrees: twist, sideways,
-- bend. "snap" is where the bone broke, "limp" the other joint of that limb.
-- The twist stays small: a limb wrung like a towel looks like a bug.
local fakeBoneLoose = {
	snap = { 24, 38, 62 },
	limp = { 8, 12, 14 },
}

-- A limb breaks at its middle joint, the elbow or the knee. The shoulder and the
-- hip hold: an arm that swung from the shoulder looked torn off.
local fakeLimbBoneGroups = {
	larm = { "ValveBiped.Bip01_L_Forearm" },
	rarm = { "ValveBiped.Bip01_R_Forearm" },
	lleg = { "ValveBiped.Bip01_L_Calf" },
	rleg = { "ValveBiped.Bip01_R_Calf" },
}
function fakeBoneFlop.ResolveBone(limb, segment)
	return fakeLimbBoneGroups[limb] and fakeLimbBoneGroups[limb][1]
end

function fakeBoneFlop.GetLimbBones(limb)
	return fakeLimbBoneGroups[limb]
end

function fakeBoneFlop.FlagBone(org, bone, active)
	if not org or not bone then return false end

	org.fake_floppy_bones = org.fake_floppy_bones or {}

	if active then
		if org.fake_floppy_bones[bone] then return false end
		org.fake_floppy_bones[bone] = true
		return true
	end

	if not org.fake_floppy_bones[bone] then return false end
	org.fake_floppy_bones[bone] = nil

	if not next(org.fake_floppy_bones) then
		org.fake_floppy_bones = nil
	end

	return true
end

-- the ragdoll a set of organs belongs to right now, if there is one
local function LimbRagdoll(org)
	local owner = org and org.owner
	if not IsValid(owner) then return end
	if owner:IsPlayer() then return IsValid(owner.FakeRagdoll) and owner.FakeRagdoll or nil end
	return owner:IsRagdoll() and owner or nil
end

function fakeBoneFlop.SetLimbSegmentState(org, limb, segment, active)
	local changed = false
	if active then
		-- limp from the joint down, and it bends the wrong way there
		org.fake_broken_segment = org.fake_broken_segment or {}
		org.fake_broken_segment[limb] = segment == "up" and "up" or "down"
		for _, bone in ipairs(fakeBoneFlop.GetLimbBones(limb) or {}) do
			changed = fakeBoneFlop.FlagBone(org, bone, true) or changed
		end
	else
		changed = fakeBoneFlop.ClearStoredLimb(org, limb)
	end

	if changed then
		-- not from inside a physics callback, which is where most breaks happen
		timer.Simple(0, function()
			local rag = LimbRagdoll(org)
			if IsValid(rag) then fakeBoneFlop.ApplyStored(rag, org) end
		end)
	end
	return changed
end

function fakeBoneFlop.ClearStoredLimb(org, limb)
	local bones = fakeBoneFlop.GetLimbBones(limb)
	if not bones then return false end

	local changed = false
	for _, bone in ipairs(bones) do
		changed = fakeBoneFlop.FlagBone(org, bone, false) or changed
	end
	if org and org.fake_broken_segment then org.fake_broken_segment[limb] = nil end

	return changed
end

function fakeBoneFlop.CleanupRagdoll(rag)
	if not IsValid(rag) then return end

	if rag.hg_floppy_constraints then
		for _, cons in pairs(rag.hg_floppy_constraints) do
			if IsValid(cons) then
				cons:Remove()
			end
		end
	end

	rag.hg_floppy_constraints = nil
	rag.hg_floppy_bones = nil
end

-- where every bone sits in the model's rest pose. Read straight from the .mdl:
-- util.GetModelMeshes gives the same numbers, but builds a table for every
-- vertex to do it, which is a visible hitch in the middle of a fight.
local function ReadRestPose(model)
	local f = file.Open(model, "rb", "GAME")
	if not f then return end
	local out
	if f:Size() > 400 and f:Read(4) == "IDST" then
		f:Seek(156)
		local count, at = f:ReadLong(), f:ReadLong()
		if count and at and count > 0 and count <= 256 and at > 0 and at + count * 216 <= f:Size() then
			out = {}
			for bone = 0, count - 1 do
				f:Seek(at + bone * 216 + 96)
				local m = {}
				for row = 1, 3 do m[row] = { f:ReadFloat(), f:ReadFloat(), f:ReadFloat(), f:ReadFloat() } end
				m[4] = { 0, 0, 0, 1 }
				out[bone] = Matrix(m):GetInverseTR()
			end
		end
	end
	f:Close()
	return out
end

local function fakeBoneBuildMatrixCache(rag)
	local model = rag:GetModel()
	if fakeBoneMatrixCache[model] ~= nil then return fakeBoneMatrixCache[model] end

	local ok, pose = pcall(ReadRestPose, model)
	pose = ok and pose or nil
	if not pose then
		local _, binds = util.GetModelMeshes(model)
		if binds then
			pose = {}
			for bone, bind in pairs(binds) do
				if bind.matrix then pose[bone] = bind.matrix:GetInverse() end
			end
		end
	end

	fakeBoneMatrixCache[model] = pose or false
	return fakeBoneMatrixCache[model]
end

-- the joint limits the model was made with, by the number of the child part
local fakeBoneModelLimits = {}
local function ModelLimits(rag)
	local model = rag:GetModel()
	if fakeBoneModelLimits[model] then return fakeBoneModelLimits[model] end

	local out = {}
	local info = util.GetModelInfo(model)
	local text = info and isstring(info.KeyValues) and info.KeyValues or ""
	for block in string.gmatch(string.lower(text), '"?ragdollconstraint"?%s*(%b{})') do
		local kv = {}
		for key, value in string.gmatch(block, '"([%w_]+)"%s*"([^"]*)"') do kv[key] = tonumber(value) end
		if kv.child and kv.xmin and kv.xmax and kv.ymin and kv.ymax and kv.zmin and kv.zmax then
			out[kv.child] = { { kv.xmin, kv.xmax }, { kv.ymin, kv.ymax }, { kv.zmin, kv.zmax } }
		end
	end
	fakeBoneModelLimits[model] = out
	return out
end

-- Swaps the ball joint between a bone and its parent for one with our limits.
-- kind: "snap", "limp", or nil for the healthy joint.
local function SetJoint(rag, bone, kind)
	local parentBone = fakeBoneParents[bone]
	local boneIDChild = parentBone and rag:LookupBone(bone)
	local boneIDParent = parentBone and rag:LookupBone(parentBone)
	if not boneIDChild or not boneIDParent then return false end

	local physIDChild = rag:TranslateBoneToPhysBone(boneIDChild)
	local physIDParent = rag:TranslateBoneToPhysBone(boneIDParent)
	-- a part without its own physics reports the part it hangs on
	if physIDChild < 0 or physIDParent < 0 or physIDChild == physIDParent then return false end
	if rag:TranslatePhysBoneToBone(physIDChild) ~= boneIDChild or rag:TranslatePhysBoneToBone(physIDParent) ~= boneIDParent then return false end

	local phys = rag:GetPhysicsObjectNum(physIDChild)
	local physParent = rag:GetPhysicsObjectNum(physIDParent)
	if not IsValid(phys) or not IsValid(physParent) then return false end

	local pose = fakeBoneBuildMatrixCache(rag)
	local matrix, matrixParent = pose and pose[boneIDChild], pose and pose[boneIDParent]
	if not matrix or not matrixParent then return false end

	local limits = ModelLimits(rag)[physIDChild] or fakeBoneLimits[bone]
	local loose = fakeBoneLoose[kind]
	local range = {}
	for axis = 1, 3 do
		local extra = loose and loose[axis] or 0
		range[axis] = { math.max(limits[axis][1] - extra, -175), math.min(limits[axis][2] + extra, 175) }
	end

	rag.hg_floppy_constraints = rag.hg_floppy_constraints or {}
	if IsValid(rag.hg_floppy_constraints[bone]) then
		rag.hg_floppy_constraints[bone]:Remove()
	else
		rag:RemoveInternalConstraint(physIDChild)
	end

	-- the joint is made in the rest pose, then both parts go back to where they were
	local posOri, angOri = phys:GetPos(), phys:GetAngles()
	local posOriParent, angOriParent = physParent:GetPos(), physParent:GetAngles()
	local velOri, velOriParent = phys:GetVelocity(), physParent:GetVelocity()
	local avelOri, avelOriParent = phys:GetAngleVelocity(), physParent:GetAngleVelocity()

	local childPos, childAng = LocalToWorld(matrix:GetTranslation(), matrix:GetAngles(), posOriParent, angle_zero)
	local parentPos, parentAng = LocalToWorld(matrixParent:GetTranslation(), matrixParent:GetAngles(), posOriParent, angle_zero)
	phys:SetPos(childPos)
	phys:SetAngles(childAng)
	physParent:SetPos(parentPos)
	physParent:SetAngles(parentAng)

	-- limits are measured along the child bone's own axes, like the model's
	local cons = ents.Create("phys_ragdollconstraint")
	if IsValid(cons) then
		cons:SetPos(childPos)
		cons:SetAngles(childAng)
		for axis, name in ipairs({ "x", "y", "z" }) do
			cons:SetKeyValue(name .. "min", tostring(range[axis][1]))
			cons:SetKeyValue(name .. "max", tostring(range[axis][2]))
		end
		cons:SetPhysConstraintObjects(physParent, phys)
		cons:Spawn()
		cons:Activate()
		rag.hg_floppy_constraints[bone] = cons
	end

	phys:SetPos(posOri)
	phys:SetAngles(angOri)
	physParent:SetPos(posOriParent)
	physParent:SetAngles(angOriParent)
	phys:SetVelocityInstantaneous(velOri)
	physParent:SetVelocityInstantaneous(velOriParent)
	phys:SetAngleVelocityInstantaneous(avelOri)
	physParent:SetAngleVelocityInstantaneous(avelOriParent)
	phys:Wake()
	physParent:Wake()

	rag:SetSaveValue("m_ragdoll.allowStretch", false)
	return true
end

function fakeBoneFlop.ApplyBone(rag, bone, kind)
	if not IsValid(rag) or not fakeBoneParents[bone] then return end
	rag.hg_floppy_kind = rag.hg_floppy_kind or {}
	rag.hg_floppy_bones = rag.hg_floppy_bones or {}
	if rag.hg_floppy_bones[bone] and rag.hg_floppy_kind[bone] == kind then return end

	-- limp even when the joint itself can't be swapped
	rag.hg_floppy_bones[bone] = true
	rag.hg_floppy_kind[bone] = kind
	SetJoint(rag, bone, kind)

	-- it swings with some weight to it: enough drag that it trails behind the
	-- body and settles, instead of rattling
	local id = rag:LookupBone(bone)
	local phys = id and rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(id))
	if not IsValid(phys) then return end
	phys:SetDamping(0.05, 3.2)
	if kind == "snap" then
		local side = math.random(2) == 1 and 1 or -1
		phys:AddAngleVelocity(Vector(math.Rand(-40, 40), side * math.Rand(60, 130), side * math.Rand(120, 260)))
	end
	return true
end

function fakeBoneFlop.ApplyStored(rag, org)
	if not IsValid(rag) or not org or not org.fake_floppy_bones then return end

	for limb, bones in pairs(fakeLimbBoneGroups) do
		for _, bone in ipairs(bones) do
			if org.fake_floppy_bones[bone] then
				fakeBoneFlop.ApplyBone(rag, bone, "snap")
			end
		end
	end
end

-- fractured: a healed limb gets its strength and its healthy joints back on the
-- body it is on. Remorse respawned the player and made a new ragdoll here, which
-- let go of anything holding, choking or animating the old one.
function fakeBoneFlop.ScheduleRebuild(ply)
	timer.Simple(0, function()
		local rag = IsValid(ply) and (ply:IsPlayer() and ply.FakeRagdoll or ply)
		if not IsValid(rag) or not rag.hg_floppy_bones then return end

		local org = ply.organism
		local stored = org and org.fake_floppy_bones or {}
		for bone in pairs(table.Copy(rag.hg_floppy_bones)) do
			if not stored[bone] then
				rag.hg_floppy_bones[bone] = nil
				if rag.hg_floppy_kind then rag.hg_floppy_kind[bone] = nil end
				SetJoint(rag, bone)
				local id = rag:LookupBone(bone)
				local phys = id and rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(id))
				if IsValid(phys) then phys:SetDamping(0.01, 1.5) end
			end
		end
	end)
end
hook.Add("Ragdoll_Create", "hg-fakeboneflop-apply", function(ply, rag)
	if not IsValid(rag) then return end

	rag:CallOnRemove("hg-fakeboneflop-cleanup", function(ent)
		fakeBoneFlop.CleanupRagdoll(ent)
	end)

	if ply and ply.organism then
		fakeBoneFlop.ApplyStored(rag, ply.organism)
	end
end)

hook.Add("Org Clear", "hg-fakeboneflop-clear", function(org)
	org.fake_floppy_bones = nil
	org.fake_broken_segment = nil
end)

-- broken is broken however it happened; a dislocated limb is only weak
hook.Add("Org Think", "hg-fakeboneflop-sync", function(owner, org)
	if not org or not owner:IsPlayer() then return end

	local healed = false
	for limb, bones in pairs(fakeLimbBoneGroups) do
		local broken = (org[limb] or 0) >= 1 and not org[limb .. "amputated"]
		local flagged = org.fake_floppy_bones and org.fake_floppy_bones[bones[1]] or false
		if broken and not flagged then
			fakeBoneFlop.SetLimbSegmentState(org, limb, org.fake_broken_segment and org.fake_broken_segment[limb] or "down", true)
		elseif flagged and not broken then
			healed = fakeBoneFlop.ClearStoredLimb(org, limb) or healed
		end
	end

	if healed then
		fakeBoneFlop.ScheduleRebuild(owner)
	end
end)

hook.Add("OnAmputateLimb", "hg-fakeboneflop-amputation", function(org, ent, limb)
	-- the limb is gone: nothing to put back
	fakeBoneFlop.ClearStoredLimb(org, limb)
	local rag = LimbRagdoll(org)
	if IsValid(rag) and rag.hg_floppy_bones then
		for _, bone in ipairs(fakeBoneFlop.GetLimbBones(limb) or {}) do rag.hg_floppy_bones[bone] = nil end
	end
end)

concommand.Add("hg_break_limb", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local limb = string.lower(args[1] or "larm")
	if not fakeLimbBoneGroups[limb] then return end
	local target = ply
	if args[2] then
		for _, v in player.Iterator() do
			if string.find(string.lower(v:Nick()), string.lower(args[2]), 1, true) then target = v break end
		end
	end
	local org = IsValid(target) and target.organism
	if not org then return end
	if args[3] == "heal" then org[limb] = 0 return end
	org[limb] = 1
	fakeBoneFlop.SetLimbSegmentState(org, limb, args[3] == "up" and "up" or "down", true)
end)

function hg.Fake(ply, huyragdoll, no_freemove, force)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	ply.switchingseat = nil
	if not force and (ply.hg_no_fake_until or 0) > CurTime() then return end
	if ply:GetMoveType() == 0 and not ply:IsBot() then return end
	if ply.InVehicle and ply:InVehicle() and not force then return end
	if not IsValid(huyragdoll) and hg.StaysUp(ply) and ply.hgOwnFakeAt ~= CurTime() and not ply:InVehicle() then return end
	if not IsValid(huyragdoll) and (not IsValid(ply) or IsValid(ply.FakeRagdoll) or not (ply:IsPlayer() and ply:Alive())) then return end
	local ragdoll = IsValid(huyragdoll) and huyragdoll or Ragdoll_Create(ply)

	-- A fake body must damage the owner's organism, not a separate copy.
	-- Without this, a faked player/bot becomes invulnerable while down and
	-- their blood/pain never update (headshots look "unfazed").
	if IsValid(ragdoll) and type(ply.organism) == "table" then
		ragdoll.organism = ply.organism
		ply.organism.owner = ply
	end
	
	if IsValid(huyragdoll) then
		ply:SetNWEntity("FakeRagdoll", ragdoll)
		ragdoll:SetNWEntity("ply", ply)
		hook_Run("Ragdoll_Create", ply, ragdoll)
	end
	if !IsValid(ragdoll) then return end
	ragdoll:CallOnRemove("Fake", RemoveRag, ply)
	ply.fakecd = CurTime() + 1// + ply.organism.shock / 10
	NET_Fake(ragdoll, ply)
	
	ply.FakeRagdoll = ragdoll
	
	if IsValid(ply.FakeRagdollOld) then
		ply.FakeRagdollOld:Remove()
	end

	ply.FakeRagdollOld = nil
	ply.OldRagdoll = nil

	if timer.Exists("faking_up"..ply:EntIndex()) then
		timer.Remove("faking_up"..ply:EntIndex(), 0)
	end

	//if ragdoll:GetVelocity():LengthSqr() < (200 * 200) or ply:InVehicle() then hg.SetFreemove(ply,not no_freemove) end

	hg.ragdollFake[ply] = ragdoll
	ply.ActiveWeapon = ply:GetActiveWeapon()
	hook_Run("Fake", ply, ragdoll, listArmor)
	
	--timer.Simple(0,function()
		ply:DrawWorldModel(false)
		ply:DrawShadow(false)
		local pos = ply:GetPos()
		//ply:Spectate(OBS_MODE_FREEZECAM)
		//ply:UnSpectate()
		--ply:SetSolidFlags(bit.bor(ply:GetSolidFlags(), FSOLID_NOT_SOLID, FSOLID_TRIGGER, FSOLID_USE_TRIGGER_BOUNDS))
		ply:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
		ply:SetPos(pos)
		ply:SetNoDraw(false)
		ply:SetRenderMode(RENDERMODE_NONE)
		//ply:ExitVehicle()
	--end)

	timer.Simple(0, function() -- bandaid shitfix for now
		-- not when they are up again by now: they stayed a ghost
		if IsValid(ply) and ply.FakeRagdoll == ragdoll then ply:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE) end
	end)

	if ply:FlashlightIsOn() then ply:Flashlight(false) end
	ply.oldCanUseFlashlight = ply:CanUseFlashlight()
	ply:AllowFlashlight(false)
	if ply:IsOnFire() then
		timer.Simple(0.1,function()
			--ragdoll:Ignite(30 * ((ragdoll.shouldburn or 0) + 1),16)
			ply:Extinguish()
			--ragdoll.fires = ply.fires
			if ply.fires then
				for fire, pos in pairs(ply.fires) do
					fire:Remove()
					local fire = CreateVFire(ragdoll, ragdoll:GetPos(), vector_up, 50, ragdoll)
				end
			end
		end)
	end
end

local hg_ragdollcombat = ConVarExists("hg_ragdollcombat") and GetConVar("hg_ragdollcombat") or CreateConVar("hg_ragdollcombat", 0, {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, "Toggle ragdoll combat-like ragdoll mode (walking, running in ragdoll, etc.)", 0, 1)

local veczero = Vector(0,0,0)
function hg.SetFreemove(ply, set)
	if ply:InVehicle() or IsValid(ply.OldRagdoll) then return end
	if set then
		ply.hgStillTill = nil
		ply.lastFakeTime = hg_ragdollcombat:GetBool() and 9999 or 1
		ply.lastFake = CurTime() + ply.lastFakeTime
		//ply:SetNetVar("lastFake", ply.lastFake)
		ply:SetMoveType(MOVETYPE_WALK)
		local hull = Vector(5,5,5)
		ply:SetHull(-Vector(hull,hull,0),Vector(hull,hull,72))
		ply:SetHullDuck(-Vector(hull,hull,0),Vector(hull,hull,36))
		ply:SetViewOffset(Vector(0,0,64))
		ply:SetViewOffsetDucked(Vector(0,0,34))
	else
		ply.lastFake = 0
		ply.lastFakeTime = 0
		-- (called on every tick for everybody on the ground: all of it is still set)
		local now = CurTime()
		if (ply.hgStillTill or 0) > now and ply.hgStillRag == ply.FakeRagdoll and ply:GetMoveType() == MOVETYPE_NOCLIP and ply:GetViewOffset() == vector_up then return end
		ply.hgStillTill, ply.hgStillRag = now + 0.25, ply.FakeRagdoll
		//ply:SetNetVar("lastFake",0)
		//if ply:GetMoveType() != (ply:InVehicle() and MOVETYPE_NOCLIP or MOVETYPE_NONE) then
			//ply:SetMoveType(ply:InVehicle() and MOVETYPE_NOCLIP or MOVETYPE_NONE)
		//end
		ply:SetMoveType(MOVETYPE_NOCLIP)
		local hull = Vector(1, 1, 1)
		local hull2 = Vector(1, 1, 0)
		ply:SetHull(-hull2, hull)
		ply:SetHullDuck(-hull2, hull)
		ply:SetViewOffset(vector_up)
		ply:SetViewOffsetDucked(vector_up)
	end
end

local CurTime = CurTime

hook.Add("PreCleanupMap","VSEM_VSTAT",function()
	for i, ply in player.Iterator() do
		hg.FakeUp(ply)
	end
end)

hook.Add("PlayerSpawn", "!!!!!!", function() if OverrideSpawn then return false end end)
hook.Add("PlayerSpawn", "z", function() if OverrideSpawn then return false end end)
hook.Add("Player Spawn", "!!!!!!", function() if OverrideSpawn then return false end end)
hook.Add("Player Spawn", "z", function() if OverrideSpawn then return false end end)

util.AddNetworkString("Override Spawn")
function hg.OverrideSpawn(ply)
	net.Start("Override Spawn")
	net.WriteEntity(ply)
	net.Broadcast()
end

local vecZero = Vector(0, 0, 0)
local tr = {
	filter = {}
}

hook.Add("Should Fake Up","speedhuy",function(ply)
	if IsValid(ply.FakeRagdoll) then
		if ply.FakeRagdoll:GetVelocity():Length() > 200 then return false end
		if (ply.organism.stun - CurTime()) > 0 then return false end
		if (ply.organism.lightstun - CurTime()) > 0 then return false end
		if bit.band(ply.FakeRagdoll:GetFlags(),FL_DISSOLVING) == FL_DISSOLVING then return false end
	end
end)

hook.Add("Player Spawn", "fuckingremoveragdoll", function(ply)
	local ragdoll = ply:GetNWEntity("FakeRagdoll")
	
	if IsValid(ragdoll) then
		ragdoll:SetNWEntity("ply", NULL)
	end

	ply:SetNWEntity("FakeRagdoll", NULL)
	ply:SetNWEntity("RagdollDeath", NULL)
end)

hook.Add("CanControlFake","stunnednocontrol",function(ply,rag)
	if (ply.organism.stun - CurTime()) > 0 then return false end
end)

-- What a player on their feet has to be. Anything left over from the ragdoll (the
-- tiny hull, the vehicle collision group, noclip) made them a ghost.
local STAND_HULL = 10
local function MakeSolid(ply)
	if ply:GetCollisionGroup() ~= COLLISION_GROUP_PLAYER then ply:SetCollisionGroup(COLLISION_GROUP_PLAYER) end
	if ply:GetMoveType() ~= MOVETYPE_WALK then ply:SetMoveType(MOVETYPE_WALK) end
	if ply:GetSolid() ~= SOLID_BBOX then ply:SetSolid(SOLID_BBOX) end
	ply:RemoveSolidFlags(FSOLID_NOT_SOLID)
	local _, top = ply:GetHull()
	if top.x < STAND_HULL - 0.1 then
		ply:SetHull(Vector(-STAND_HULL, -STAND_HULL, 0), Vector(STAND_HULL, STAND_HULL, 72))
		ply:SetHullDuck(Vector(-STAND_HULL, -STAND_HULL, 0), Vector(STAND_HULL, STAND_HULL, 36))
		ply:SetViewOffset(Vector(0, 0, 64))
		ply:SetViewOffsetDucked(Vector(0, 0, 38))
	end
end
hg.MakeSolid = MakeSolid

-- the last step of getting up: the old body goes and the player is all there is
local function FinishFakeUp(ply, ragdoll)
	if IsValid(ragdoll) then ragdoll:Remove() end
	if not IsValid(ply) or IsValid(ply.FakeRagdoll) then return end
	ply:SetNWEntity("FakeRagdoll", NULL)
	hg.ragdollFake[ply] = nil
	if not ply:Alive() then return end
	ply:DrawShadow(true)
	ply:SetRenderMode(RENDERMODE_NORMAL)
	if not ply:InVehicle() then MakeSolid(ply) end
end

local util_TraceLine = util.TraceLine
function hg.FakeUp(ply, forced, instant, noDuck)
	local ragdoll = ply.FakeRagdoll
	
	if !IsValid(ragdoll) then return end
	-- a slit throat on the floor: nobody gets up from that, whoever asks
	if not ply:InVehicle() and hg.NeckKeepsDown and hg.NeckKeepsDown(ply) then return false end

	if ragdoll.welds then
		if ply:InVehicle() then
			local veh = ply:GetVehicle()
			hg.leaveveh = true
			ply:ExitVehicle()
		end

		//ragdoll.removingwelds = true
		//for i, weld in pairs(ragdoll.welds) do
		//	if IsValid(weld) then weld:Remove() end
		//end
		//
		//ragdoll.welds = nil
		//ragdoll.removingwelds = nil
		//ragdoll:SetParent()
		
		--table.RemoveByValue(veh.rags, ragdoll)
	end

	if ply:InVehicle() then forced = true end
	//if ply:InVehicle() and ply:GetVehicle():WaterLevel() >= 3 then return end

	if not forced and (not IsValid(ply.FakeRagdoll) or not ply:Alive() or hook_Run("Should Fake Up", ply) ~= nil) then return false end
	ply.fakecd = CurTime() + 2

	if ply:InVehicle() then
		return
	end

	local ent = (IsValid(ragdoll) and ragdoll or ply)
	local posit = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_Pelvis")):GetTranslation()
	local pos = hg.GetUpPos(ply, posit, 50, 50)
	
	if not pos and not forced then return end
	local oldpos = pos

	hook_Run("Fake Up", ply, ragdoll)

	ply.FakeRagdollOld = ragdoll
	ply.OldRagdoll = ragdoll
	ply:SetNWEntity("FakeRagdollOld", ragdoll)
	ply.FakeRagdoll = nil
	
	if not noDuck then
		ply:ConCommand("+duck")
		ply.hgUpDuckUntil = CurTime() + 0.6 -- bots have no console to press it with
		timer.Simple(0.5,function()
			if IsValid(ply) then
				ply:ConCommand("-duck")
			end
		end)
	end

	if IsValid(ragdoll) and ragdoll:IsOnFire() then
		timer.Simple(0.1,function()
			--ply.fires = ragdoll.fires
			--ply:Ignite(30 * ((ply.shouldburn or 0) + 1),16)
			if ragdoll.fires then
				for fire, pos in pairs(ragdoll.fires) do
					fire:Remove()
					local fire = CreateVFire(ply, ply:GetPos(), vector_up, 50, ply)
				end
			end
		end)--]]
	end	

	if IsValid(ragdoll) and ragdoll.welds then
		for i, weld in pairs(ragdoll.welds) do
			if IsValid(weld) then weld:Remove() end
		end

		ragdoll.welds = nil
	end

	ply.hg_fake_exiting = true
	OverrideSpawn = true
	-- A Lua error anywhere in the spawn block below must not leave the global
	-- spawn override set forever: every later PlayerSpawn hook checks it, so
	-- players would stop spawning in every mode. The token makes the watchdog
	-- harmless if a newer getup starts and replaces the override.
	local spawnOverrideToken = {}
	OverrideSpawnToken = spawnOverrideToken
	timer.Simple(2, function()
		if OverrideSpawn and OverrideSpawnToken == spawnOverrideToken then
			OverrideSpawn = nil
			OverrideSpawnToken = nil
		end
	end)

	local hp, armor = ply:Health(), ply:Armor()
	local ang, wep = ply:EyeAngles(), ply:GetActiveWeapon()
	hg.OverrideSpawn(ply)
	//local pos = ply:GetPos()
	-- same life, same look (new_appearance/sv_init.lua)
	local look = hg.Appearance and hg.Appearance.Snapshot and hg.Appearance.Snapshot(ply)
	ply:Spawn()
	if look then
		hg.Appearance.RestoreSnapshot(ply, look)
		-- once more after anything a spawn hook left for the next tick
		timer.Simple(0, function() hg.Appearance.RestoreSnapshot(ply, look) end)
	end
	//ply:SetPos(pos)
	ply:SetRenderMode(RENDERMODE_NORMAL)
	ply.LastFakeUp = CurTime()
	ply.hg_no_fake_until = CurTime() + 1
	ply:DrawWorldModel(true)
	ply:SetHealth(hp)
	ply:SetArmor(armor)
	ply:SetEyeAngles(ang)
	-- After the stand-up animation (sv_getup.lua) the body is upright and
	-- facing somewhere specific: turn the player that way so the handoff
	-- does not spin the model. A normal fake-up never sets this (stock).
	local faceYaw = ply.hgGetupFaceYaw
	ply.hgGetupFaceYaw = nil
	if faceYaw then
		ply:SetAngles(Angle(0, faceYaw, 0))
		ply:SetEyeAngles(Angle(ang.p, faceYaw, 0))
	end
	if IsValid(wep) then ply:SelectWeapon(wep:GetClass()) else ply:SelectWeapon("weapon_hands_sh") end
	
	if IsValid(ragdoll) and ragdoll.rope_attach then
		ply:PickupWeapon(ragdoll.rope_attach)
		ragdoll.rope_attach = nil
	end

	OverrideSpawn = nil
	OverrideSpawnToken = nil
	timer.Simple(1, function()
		if IsValid(ply) then ply.hg_fake_exiting = nil end
	end)

	if IsValid(ragdoll) then
		local phys = ragdoll:GetPhysicsObject()
		-- of the speed of the body only a walk is left: nobody glides off after getting up, and
		-- a bot, which never steers against it, stands still
		local carry = IsValid(phys) and phys:GetVelocity() or Vector(0, 0, 0)
		carry.z = math.min(carry.z, 0)
		if ply:IsBot() then carry:Zero() elseif carry:Length2D() > 90 then carry:Mul(90 / carry:Length2D()) end
		ply:SetLocalVelocity(carry)
		--hg.SetFreemove(ply, true)

		if pos then
			ply:SetPos(pos)
		end

		ragdoll.override = true
		
		-- standing already (get-up animation, caught their balance): a short fade
		local fade = noDuck and 0.45 or 0.8
		NET_Up(ply, nil, fade)
		ply:SetNWFloat("hgUpAt", CurTime())

		if not instant then
			-- Only the picture of the old body is needed for the fade. It stays
			-- where it was let go, and nothing hits it instead of the player.
			ragdoll:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
			ragdoll:SetNotSolid(true)
			for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
				local phys = ragdoll:GetPhysicsObjectNum(i)
				if IsValid(phys) then phys:EnableMotion(false) end
			end
			MakeSolid(ply)
			ply:SetRenderMode(RENDERMODE_NORMAL)
			--ply:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
			--ply:SetSolidFlags(bit.bor(ply:GetSolidFlags(), FSOLID_NOT_SOLID, FSOLID_TRIGGER, FSOLID_USE_TRIGGER_BOUNDS))
			ply:DrawShadow(false)

			timer.Create("faking_up"..ply:EntIndex(), fade + 0.05, 1, function()
				FinishFakeUp(ply, ragdoll)
			end)
		else
			ply:DrawShadow(true)
			ply:SetRenderMode(RENDERMODE_NORMAL)
			ply:SetCollisionGroup(ply.switchingseat and COLLISION_GROUP_IN_VEHICLE or COLLISION_GROUP_PLAYER)
			ply:SetMoveType(ply.switchingseat and MOVETYPE_NONE or MOVETYPE_WALK)
			
			--ply:SetSolidFlags(bit.band(ply:GetSolidFlags(), bit.bnot(FSOLID_NOT_SOLID), bit.bnot(FSOLID_TRIGGER), bit.bnot(FSOLID_USE_TRIGGER_BOUNDS)))
			hg.ragdollFake[ply] = nil
			NET_Up(ply)
			ply:SetNWEntity("FakeRagdoll",NULL)

			if IsValid(ragdoll) then
				ragdoll:Remove()
			end
		end
	end

	if IsValid(ragdoll) then ragdoll:SetNWEntity("ply", NULL) end
	if ply.oldCanUseFlashlight and not ply:CanUseFlashlight() then ply:AllowFlashlight(true) end
	local time = (ply.lastFake or 0) > 0 and 0.1 or 1.5
	--[[timer.Simple(time,function()
		if IsValid(ply) then
			ply:ConCommand("-duck")
		end
	end)--]]

	return true
end

hook.Add("StartCommand", "HG_BotGetupDuck", function(ply, cmd)
	local till = ply.hgUpDuckUntil
	if not till or not ply:IsBot() then return end
	if till < CurTime() then
		-- up again, unless something is right above them
		local pos, _, tall = ply:GetPos(), ply:GetHull()
		if util.TraceHull({start = pos, endpos = pos, mins = Vector(-10, -10, 1), maxs = Vector(10, 10, tall.z),
			mask = MASK_PLAYERSOLID, filter = {ply, ply.FakeRagdollOld}}).Hit then ply.hgUpDuckUntil = CurTime() + 0.5 return end
		ply.hgUpDuckUntil = nil
		ply:RemoveFlags(FL_DUCKING + FL_ANIMDUCKING)
		return
	end
	cmd:AddKey(IN_DUCK)
	-- the key alone does not bring a bot down
	if not ply:IsFlagSet(FL_DUCKING) then ply:AddFlags(FL_DUCKING + FL_ANIMDUCKING) end
end)

function hg.GetCurrentCharacter(ply)
	if not IsValid(ply) then return false end
	local rag = ply.FakeRagdoll
	if IsValid(rag) then return rag end
	rag = ply:GetNWEntity("FakeRagdoll", NULL)
	return IsValid(rag) and rag or ply
end

hook.Add("PlayerDisconnected", "Fake", function(ply) hg.ragdollFake[ply] = nil end)
hook.Add("PlayerFootstep", "CustomFootstep", function(ply) if IsValid(ply.FakeRagdoll) then return true end end)
function hg.RagdollOwner(ragdoll)
	if not IsValid(ragdoll) then return end
	local ply = ragdoll.ply
	return IsValid(ply) and ply.FakeRagdoll == ragdoll and ply
end

-- Disintegrates a prop or a body, once. Never the body of somebody who still lives: the engine deletes
-- it seconds later, and the player then died, got a new body and dropped everything in the middle of
-- that deletion, which can crash the server. They die first, and it is the corpse that goes.
local function Dissolve(ent)
	if not IsValid(ent) or ent.hgDissolving then return end
	local dissolver = ents.Create("env_entity_dissolver")
	if not IsValid(dissolver) then return end
	ent.hgDissolving = true
	local name = "dissolve" .. ent:EntIndex()
	dissolver:SetKeyValue("dissolvetype", 0)
	dissolver:SetKeyValue("magnitude", 0)
	dissolver:SetPos(ent:GetPos())
	dissolver:Spawn()
	ent:SetName(name)
	ent:Fire("Open")
	dissolver:Fire("Dissolve", name, 0)
	dissolver:Fire("Kill", "", 0.1)
	SafeRemoveEntityDelayed(dissolver, 5)
	-- (one that was cut up does not always dissolve)
	if ent:IsRagdoll() then SafeRemoveEntityDelayed(ent, 6) end
end

function hg.Disintegrate(ent)
	if not IsValid(ent) or ent.hgDissolving then return end
	local ply = hg.RagdollOwner(ent)
	if not ply or not ply:Alive() then
		-- (the picture of a body somebody just got up from goes by itself)
		if not (ent:IsRagdoll() and ent.override) then Dissolve(ent) end
		return
	end
	if (ply.hgDisintegrateAt or 0) > CurTime() then return end
	ply.hgDisintegrateAt = CurTime() + 1
	-- a tick later: this is asked from inside the player's own think
	timer.Simple(0, function()
		if not IsValid(ply) or not ply:Alive() or not IsValid(ent) or ply.FakeRagdoll ~= ent then return end
		if hg.StopRagdollStumble then hg.StopRagdollStumble(ent, "disintegrated") end
		ply:Kill()
		timer.Simple(0.1, function() Dissolve(ent) end)
	end)
end

hook.Add("PlayerDisconnected", "hg-killniers", function(ply)
	if ply:Alive() then
		ply:Kill()
		local ragdoll = ply:GetNWEntity("RagdollDeath")
		if IsValid(ragdoll) then
			local newOrg = hg.organism.Add(ragdoll)
			table.Merge(newOrg,ply.organism)
			newOrg.alive = false
			newOrg.owner = ragdoll
			ragdoll:CallOnRemove("organism", hg.organism.Remove, ragdoll)
		end
		hg.organism.Clear(ply.organism)
	end
end)

function hg.RemoveDeadBodies(veh)
	local anydeadbodies = false

	if veh.rags then
		for i, ragdoll in pairs(veh.rags) do
			if ragdoll.organism and ragdoll.organism.isPly then continue end
			ragdoll.removingwelds = true
			if ragdoll.welds then
				for i, weld in pairs(ragdoll.welds) do
					if IsValid(weld) then weld:Remove() end
				end

				ragdoll.welds = nil
			end
			ragdoll.removingwelds = nil

			anydeadbodies = true
		end
	end

	return anydeadbodies
end

hook.Add("Glide_CanSwitchSeat", "letsslowdownalittle", function(ply, seat)
	if ply.lastswitched and ply.lastswitched > CurTime() then return false end

	ply.lastswitched = CurTime() + 1.5
end)

hook.Add("CanPlayerEnterVehicle","fake_enterveh",function(ply, veh)
	if hg.RemoveDeadBodies(veh) then return false end
	
	local parent = veh:GetParent()
	if IsValid(parent) and parent:GetVelocity():LengthSqr() > 256 * 256 and !ply.switchingseat then return false end
	
	return true//not IsValid(ply.FakeRagdoll)// or IsValid(ply.wasveh)
end)

hook.Add("PlayerEnteredVehicle","allowweapons",function(ply,veh,role)
	ply:SetAllowWeaponsInVehicle(true)
	if hg.NoFakeInCar(veh) then return end
	ply:SetEyeAngles(angle_zero)
	//local veh2 = veh:GetParent()

	timer.Create("EnterVehicleRag"..ply:EntIndex(), (veh:GetVehicleClass() == "Pod") and 0.5 or 1, 1, function()
		ply:SetEyeAngles(angle_zero)
		hg.Fake(ply, nil, nil, true)
		
		ply:SetCollisionGroup(COLLISION_GROUP_PLAYER)
		--ply:SetSolidFlags(bit.band(ply:GetSolidFlags(), bit.bnot(FSOLID_NOT_SOLID), bit.bnot(FSOLID_TRIGGER), bit.bnot(FSOLID_USE_TRIGGER_BOUNDS)))
	end)

	if (role != 0) or (veh:GetClass() == "prop_vehicle_prisoner_pod") then
		ply:SetAllowWeaponsInVehicle(true)
	else
		ply:SetAllowWeaponsInVehicle(true)
	end
end)

hook.Add("HG_OnWakeOtrub", "enterveh", function(ply)
	//if Glide and IsValid(ply.glideveh) then
	//	Glide.ActivateInput(ply, ply.glideveh, ply.seat)
	//	
	//end
	//if IsValid(ply.wasveh) then
	//	ply:EnterVehicle(ply.wasveh)
	//	ply.wasveh = nil
	//end
end)

hook.Add("HG_OnOtrub", "leaveveh", function(ply)
	if ply:InVehicle() then
		local veh = ply:GetVehicle()
		
		//if Glide and veh.IsGlideVehicle then
		//	Glide.DeactivateInput(ply)
		//	ply.glideveh = veh
		//	ply.seat = ply:GlideGetSeatIndex()
		//end
		//ply.wasveh = veh
		//hg.leaveveh = true
		//ply:ExitVehicle()
	end
end)

hook.Add("PlayerLeaveVehicle","allowweapons",function(ply,veh)
	ply:SetAllowWeaponsInVehicle(false)

	if timer.Exists("EnterVehicleRag"..ply:EntIndex()) then
		timer.Remove("EnterVehicleRag"..ply:EntIndex())
	end

	//if !hg.fallfromveh then
	//	hg.FakeUp(ply, true)
	//end
	local ragdoll = ply.FakeRagdoll
	local fast = IsValid(ragdoll) and ragdoll:GetVelocity():Length() > 200
	
	if (!fast or ply.switchingseat) and ply:Alive() then
		hg.FakeUp(ply, true, ply.switchingseat)
	else
		if ragdoll then
			ply:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
			--ply:SetSolidFlags(bit.bor(ply:GetSolidFlags(), FSOLID_NOT_SOLID, FSOLID_TRIGGER, FSOLID_USE_TRIGGER_BOUNDS))
			ragdoll.removingwelds = true

			if ragdoll.welds then
				for i, weld in pairs(ragdoll.welds) do
					if IsValid(weld) then weld:Remove() end
				end
			end
			
			ragdoll.welds = nil
			ragdoll.removingwelds = nil
			ragdoll:SetParent()

			if fast then
				ragdoll:GetPhysicsObject():ApplyForceCenter(ragdoll:GetVelocity():GetNormalized() * 10000)
				ragdoll:GetPhysicsObject():ApplyForceCenter(vector_up * 10000)

				veh:EmitSound("zbattle/glass_shatter.ogg")
			end
		else
			ply:SetCollisionGroup(COLLISION_GROUP_PLAYER)
			--ply:SetSolidFlags(bit.band(ply:GetSolidFlags(), bit.bnot(FSOLID_NOT_SOLID), bit.bnot(FSOLID_TRIGGER), bit.bnot(FSOLID_USE_TRIGGER_BOUNDS)))
		end
	end

	hg.fallfromveh = nil
end)

/*
local PLAYER = FindMetaTable("Player")

hg.ExitVehicle = hg.ExitVehicle or PLAYER.ExitVehicle

function PLAYER:ExitVehicle()
	//if hg.leaveveh then hg.ExitVehicle(self) hg.leaveveh = nil end
	hg.ExitVehicle(self)
end
*/

hook.Add("CanExitVehicle","huyhuy",function(ply, veh)
	//return false
end)

local poses = {}

function hg.GetUpPos(target,pos,tries,starttries)
	if not IsValid(target) then return pos end

	local hull = 10
	local mins,maxs = -Vector(hull,hull,0),Vector(hull,hull,36)

	if tries <= 0 then
		table.sort(poses,function(a,b) return a[2] < b[2] end)

		local vec = (#poses > 0 and Vector(poses[1][1],poses[1][2],poses[1][3])) or target:GetPos() -- or pos - vector_up * 72

		poses = {}

		if vec then
			local t = {}
			t.start = vec
			t.endpos = vec - vector_up * 128
			t.mins = mins
			t.maxs = maxs
			t.filter = {target,target.FakeRagdoll,target.ply}
			--t.mask = MASK_PLAYERSOLID
			t.collisiongroup = COLLISION_GROUP_PLAYER
			local tr = util.TraceHull( t )

			return tr.HitPos
		end

		return vec
	end
	-- the first try is the very spot the body is at. (The count went down before
	-- this was asked, so it never was, and everybody stood up some 10 units off.)
	local offset = tries == starttries and vector_origin or VectorRand(-32,32)
	tries = tries - 1
	local newpos = pos + offset

	local t = {}
	t.start = pos
	t.endpos = newpos
	t.filter = {target,target.FakeRagdoll,target.ply}
	--t.mask = MASK_PLAYERSOLID
	t.collisiongroup = COLLISION_GROUP_PLAYER

	local tr = util.TraceLine( t )

	if not tr.Hit then
		local t = {}
		t.start = newpos
		t.endpos = newpos
		t.mins = mins
		t.maxs = maxs
		t.filter = {target,target.FakeRagdoll,target.ply}
		--t.mask = MASK_PLAYERSOLID
		t.collisiongroup = COLLISION_GROUP_PLAYER
		local tr = util.TraceHull( t )
		
		if not tr.Hit then
			table.insert(poses,{newpos,(tr.HitPos - pos):LengthSqr()})
		end
	end

	return hg.GetUpPos(target,pos,tries,starttries)
end
/*
local ent = Entity(1)
local ragdoll = ents.Create("prop_ragdoll")
ragdoll.Appearance = ent.Appearance
ragdoll:SetModel(ent:GetModel())
ragdoll:SetPos(ent:GetPos())
ragdoll:Spawn()
ragdoll:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
ent:SetRenderMode(RENDERMODE_NONE)
ent:SetNWEntity("huy",ragdoll)
ApplyAppearanceRagdoll(ent,ragdoll)
hook.Add("Think","ragdollShittt",function()
	local ragbonecount = ragdoll:GetBoneCount()
	for i = 0, ragbonecount - 1 do
		local bonename = ragdoll:GetBoneName(i)
		local boneent = ent:LookupBone(bonename)
		--[[ for _,name in ipairs(boneDamage) do
			if name==bonename and gotdamaged==true then return end
		end]]
		if boneent then
			local bonepos,boneang = ent:GetBonePosition(ent:TranslatePhysBoneToBone(i))
			if bonepos and boneang then
				local bonerag = ragdoll:LookupBone(bonename)
				if bonerag then
					if bonerag == 0 then bonepos = ent:GetPos() end
					local physobj = ragdoll:GetPhysicsObjectNum(bonerag)
					if IsValid(physobj) then
						local p = {}
						p.secondstoarrive = 0.01
						p.pos = bonepos
						p.angle = boneang
						p.maxangular = 650
						p.maxangulardamp = 500
						p.maxspeed = 45
						p.maxspeeddamp = 35
						p.teleportdistance = 0

						physobj:Wake()
						physobj:ComputeShadowControl(p)
					end
				end
			end
		end
	end
end)
*/
--[[local ents_FindInSphere = ents.FindInSphere
local sphereRadius = 25
hook.Add("Move","PushAwayRagdolls",function(ply, mv)
	do return end
	if not ply:Alive() or not hg.GetCurrentCharacter(ply):IsPlayer() then return end
    local sphereCenter = ply:GetPos()
    local entities = ents_FindInSphere(sphereCenter, sphereRadius)

    for _, ent in ipairs(entities) do
		if ent:GetCollisionGroup() == COLLISION_GROUP_WEAPON then
			for i = 0, ent:GetPhysicsObjectCount() - 1 do
				local physObj = ent:GetPhysicsObjectNum(i)
				local limbPos = physObj:GetPos()

				local pushDir = (limbPos - sphereCenter):GetNormalized()
				if limbPos:Distance(sphereCenter) < sphereRadius then
					physObj:ApplyForceCenter(pushDir * math.min(ply:GetVelocity():Length()/3,200) *  (physObj:GetMass()/5))
				end
				--ply:SetVelocity(-pushDir * 2)
			end
		end

		if not ent:IsRagdoll() then continue end
		ent.pushCooldown = ent.pushCooldown or 0
		if ent.pushCooldown < CurTime() then
			if ply:GetVelocity():Length() > 200 then
				--print(ply:EyeAngles()[1])
				if math.random(1,ply:EyeAngles()[1] < 20 and 3 or 10) == 2 then
					hg.LightStunPlayer(ply,2)
				else
					--ply:SetVelocity(-ply:GetVelocity())
					ply:SetVelocity(-ply:GetVelocity()*0.5)
				end
			end
		end
		ent.pushCooldown = CurTime() + 0.5
    end
end)]]

local mRandom = math.random

-- Resolve optional stock sounds once at load instead of checking inside a
-- collision hook. The lovely_ragdoll_sounds pack supplies flesh hard1-2.
local function CollectSounds(prefix, first, last)
	local out = {}
	for i = first, last do
		local path = prefix .. i .. ".wav"
		if file.Exists("sound/" .. path, "GAME") then out[#out + 1] = path end
	end
	return out
end

local FALL_FOLEY = CollectSounds("player/falling_foley/fall_foley", 1, 13)
local FLESH_HARD = CollectSounds("physics/flesh/flesh_impact_hard", 1, 2)

hook.Add("Ragdoll Collide", "FallSounds", function(rag, data)
	-- Obsolete duplicate of sv_ragdoll_fall_sounds.lua. This old hook played
	-- fall_foley/flesh_impact at volume 1 on EVERY player ragdoll collision,
	-- doubling the new body audio and producing the loud thud/rustle. The
	-- dedicated fall-sound module now owns all body impacts.
	return
end)

local hg_shitty_fake = CreateConVar("hg_shitty_fake", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY, "enable shitty fake", 0, 1)
SetGlobalBool("hg_shitty_fake", hg_shitty_fake:GetBool())
cvars.AddChangeCallback("hg_shitty_fake", function(convar_name, value_old, value_new)
	SetGlobalBool("hg_shitty_fake", hg_shitty_fake:GetBool())
end)

print("[fake] sv_tier_0 v2 loaded (fake/getup functions available)")