-- Implosion: something takes hold of the body, lifts it a little, folds it up
-- joint by joint with the bones going one after another, and then there is no
-- body any more. Used by the F6 menu, the "smite" vote and !FPSboost (sv_fpsboost.lua).
--
-- hg.Implode(ply, by)       by: who gets the kill (optional)
-- implode_test [name]       admins

hg = hg or {}

local FOLD_TIME = 1.35
local WUP = Vector(0, 0, 1)

local function BodyPos(ent)
	local bone = ent:LookupBone("ValveBiped.Bip01_Spine2") or 0
	return ent:GetBonePosition(bone) or ent:WorldSpaceCenter()
end

-- the walls, the floor and the ceiling around it
local function Paint(pos, filter)
	for i = 1, 26 do
		local dir = VectorRand()
		dir.z = dir.z * 0.7 - 0.12
		dir:Normalize()
		local tr = util.TraceLine({ start = pos, endpos = pos + dir * math.Rand(90, 260), filter = filter, mask = MASK_SOLID_BRUSHONLY })
		if tr.Hit and not tr.HitSky then
			util.Decal("Blood", tr.HitPos + tr.HitNormal * 2, tr.HitPos - tr.HitNormal * 2, filter)
		end
	end
end

local function Burst(ply, by)
	local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	local pos = BodyPos(ent)
	local alive = ply:Alive()

	if alive then
		ply.hgImploding = nil
		if IsValid(by) and by ~= ply then
			local org = ply.organism
			if org then org.lastAttacker = by end
		end
		ply:Kill()
	end

	-- the corpse stays for the death camera, but nobody sees it: what is left of
	-- it is on the walls, and the things it carried lie with the biggest piece
	timer.Simple(0, function()
		local corpse = IsValid(ply) and (IsValid(ply:GetNWEntity("RagdollDeath", NULL)) and ply:GetNWEntity("RagdollDeath") or ply.FakeRagdoll) or nil
		local main = hg.SpawnFullBodyGibs(pos, WUP * 220)
		if SpawnMeatGore then SpawnMeatGore(NULL, pos, 14, WUP * 900, 0.8) end
		if hg.SpawnNuggets then hg.SpawnNuggets(nil, pos, 22, WUP, 1.6) end
		if IsValid(corpse) then
			if IsValid(main) and hg.MoveBodyItems then hg.MoveBodyItems(main, corpse) end
			corpse.mapGibbed = true
			corpse:SetNoDraw(true)
			corpse:DrawShadow(false)
			corpse:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
			for i = 0, corpse:GetPhysicsObjectCount() - 1 do
				local phys = corpse:GetPhysicsObjectNum(i)
				if IsValid(phys) then phys:EnableMotion(false) end
			end
			SafeRemoveEntityDelayed(corpse, 14)
		end
	end)

	if hg.BloodMist then
		hg.BloodMist(NULL, pos, WUP, 31, false, 4)
		for i = 1, 4 do
			local side = VectorRand()
			side.z = math.abs(side.z) * 0.5
			hg.BloodMist(NULL, pos + side * 14, side, 24, false, 4)
		end
	end
	for i = 1, 14 do
		local fx = EffectData()
		fx:SetOrigin(pos + VectorRand() * 12)
		fx:SetNormal(VectorRand():GetNormalized())
		fx:SetScale(math.Rand(1.2, 2.4))
		fx:SetMagnitude(2)
		util.Effect("BloodImpact", fx, true, true)
	end
	Paint(pos, ent)

	sound.Play("physics/flesh/flesh_bloody_break.wav", pos, 105, 62, 1)
	sound.Play("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav", pos, 100, 70, 1)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", pos, 95, 70, 1)
	util.ScreenShake(pos, 14, 60, 0.7, 700)

	-- a push, for whatever stood next to it
	for _, other in ipairs(ents.FindInSphere(pos, 170)) do
		if other ~= ply and other ~= ent then
			local phys = other:GetPhysicsObject()
			local away = other:WorldSpaceCenter() - pos
			local much = 1 - math.min(away:Length() / 170, 1)
			away:Normalize()
			if other:IsPlayer() then
				if other:Alive() and not IsValid(other.FakeRagdoll) then
					other:SetVelocity(away * 220 * much)
					other:ViewPunch(Angle(-6 * much, math.Rand(-5, 5) * much, 0))
				end
			elseif IsValid(phys) and phys:IsMotionEnabled() then
				phys:ApplyForceCenter(away * 260 * much * math.min(phys:GetMass(), 80))
			end
		end
	end
end

function hg.Implode(ply, by)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply.hgImploding then return false end
	ply.hgImploding = true
	if ply:InVehicle() then ply:ExitVehicle() end
	if hg.CancelGetup then hg.CancelGetup(ply) end
	hg.ForceDown(ply, FOLD_TIME + 3, "implode")

	local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	ent:EmitSound("ambient/levels/labs/teleport_winddown1.wav", 80, 160, 0.55)
	timer.Simple(0, function()
		local rag = IsValid(ply) and ply.FakeRagdoll
		if not IsValid(rag) then return end
		if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "imploding") end
		if hg.Motor then hg.Motor.Start(rag, "implode", { time = FOLD_TIME + 0.4, prio = 20 }) end
	end)

	-- the cracks come faster and faster
	local at, gap = 0.18, 0.24
	while at < FOLD_TIME do
		timer.Simple(at, function()
			if not IsValid(ply) or not ply:Alive() then return end
			local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
			body:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 85, math.random(75, 105), 1, CHAN_AUTO)
			local pos = BodyPos(body) + VectorRand() * 10
			local fx = EffectData()
			fx:SetOrigin(pos)
			fx:SetNormal(VectorRand():GetNormalized())
			fx:SetScale(0.6)
			util.Effect("BloodImpact", fx, true, true)
		end)
		at = at + gap
		gap = math.max(gap * 0.8, 0.06)
	end

	timer.Simple(FOLD_TIME, function()
		if not IsValid(ply) then return end
		if ply:Alive() then Burst(ply, by) end
		ply.hgImploding = nil
	end)
	return true
end
hook.Add("PlayerSpawn", "hg_implode", function(ply) if not OverrideSpawn then ply.hgImploding = nil end end)

concommand.Add("implode_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[1] and args[1] ~= "" then
		target = nil
		for _, v in player.Iterator() do
			if string.find(string.lower(v:Nick()), string.lower(args[1]), 1, true) then target = v break end
		end
	end
	if not hg.Implode(target, ply) and IsValid(ply) then ply:ChatPrint("[implode] no living player found") end
end)