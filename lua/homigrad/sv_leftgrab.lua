-- hg_left: left-hand grab bind
--
-- Bind it with: bind <key> hg_left
--
-- An exact 1:1 copy of how holding with the left hand works in vanilla
-- zcity (lua/weapons/weapon_hands_sh.lua): grab exactly like
-- SWEP:SecondaryAttack does (same trace through the hands weapon's
-- ReachDistance, same CanPickup rules, same CarryPos/CarryDist via
-- SetCarrying), then switch the hold to the left hand exactly like
-- SWEP:Reload does through hg.SetCarryEnt2 - same L_Hand/R_Hand/Head1
-- bone exclusions and the same heldents guard. Only as a bind, so armed
-- players can use it too. Press it again to release - the exact release
-- the "held-entities" Think hook performs (it also releases on death,
-- fake, standing on the prop and R, so no extra cleanup hooks needed).

local COOLDOWN = 0.25

local function GetHandsWeapon(ply)
	local hands = ply:GetWeapon("weapon_hands_sh")
	if not IsValid(hands) then
		hands = ply:GetWeapon("weapon_hg_coolhands")
	end
	return IsValid(hands) and hands or nil
end

-- Exact copy of SWEP:Reload's switch to the left hand.
local function SwitchToLeftHand(ply, hands)
	hands:SetFists(false)
	hands:SetBlocking(false)
	hands:SetIsShoving(false)
	hands:SetBlockCounter(0)

	local ent = hands:GetCarrying()

	if not IsValid(ent) then return end

	local bon = hands.CarryEnt:TranslatePhysBoneToBone(hands.CarryBone)
	local bone = hands.CarryEnt:GetBoneName(bon)
	local phys = hands.CarryEnt:GetPhysicsObjectNum(hands.CarryBone)

	if bone ~= "ValveBiped.Bip01_L_Hand" and bone ~= "ValveBiped.Bip01_R_Hand" and bone ~= "ValveBiped.Bip01_Head1" then
		if not heldents or not heldents[ent:EntIndex()] then
			hg.SetCarryEnt2(ply, ent, bon, phys:GetMass(), hands.CarryPos, ply:GetAimVector() * (hands.CarryDist or 50) + ply:GetShootPos())
		end
	end
end

concommand.Add("hg_left", function(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	if ply:InVehicle() then return end
	if ply:GetNetVar("handcuffed", false) then return end
	if (ply.hg_left_cd or 0) > CurTime() then return end
	ply.hg_left_cd = CurTime() + COOLDOWN

	-- Already holding with the left hand? Release it - the exact release
	-- the "held-entities" Think hook in weapon_hands_sh.lua performs.
	local left = ply:GetNetVar("carryent2")
	if IsValid(left) then
		hg.SetCarryEnt2(ply)
		if heldents then heldents[left:EntIndex()] = nil end
		return
	end

	local hands = GetHandsWeapon(ply)
	if not hands then return end

	-- == SWEP:SecondaryAttack (the grab) ==
	hands:SetCarrying()

	local tr = util.QuickTrace(select(1, hg.eye(ply)), ply:GetAimVector() * hands.ReachDistance, {ply})

	if IsValid(tr.Entity) and hands:CanPickup(tr.Entity) and not tr.Entity:IsPlayer() then
		local Dist = (select(1, hg.eye(ply)) - tr.HitPos):Length()
		sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", ply:GetShootPos(), 65, math.random(90, 110))
		hands:SetCarrying(tr.Entity, tr.PhysicsBone, tr.HitPos, Dist)
		tr.Entity.Touched = true
		hands:ApplyForce()
	elseif IsValid(tr.Entity) and tr.Entity:IsPlayer() then
		local Dist = (select(1, hg.eye(ply)) - tr.HitPos):Length()
		if Dist < hands.ReachDistance then
			sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", ply:GetShootPos(), 65, math.random(90, 110))
			ply:SetVelocity(ply:GetAimVector() * 20)
			tr.Entity:SetVelocity(-ply:GetAimVector() * 50)

			-- Check if target can be grabbed (superfighter OR Fury-13 OR target has low stamina/blood)
			local canGrab = ply.organism.superfighter
			local isFury13 = ply:GetNetVar("Fury13_Active", false)

			-- Fury-13 allows grabbing anyone regardless of stamina
			if isFury13 then
				canGrab = true
			elseif not canGrab and tr.Entity.organism then
				local targetStamina = tr.Entity.organism.stamina and tr.Entity.organism.stamina[1] or 0
				local targetBlood = tr.Entity.organism.blood or 5000
				canGrab = (targetStamina < 75) or (targetBlood < 3200)
			end

			if canGrab then
				hg.LightStunPlayer(tr.Entity, 3)
				timer.Simple(0, function()
					if not IsValid(ply) or not IsValid(tr.Entity) or not IsValid(hands) then return end
					local rag = hg.GetCurrentCharacter(tr.Entity)
					if IsValid(rag) and rag ~= tr.Entity then
						local gBone, gPos = tr.PhysicsBone, tr.HitPos
						if hg.ResolveGrabBone then gBone, gPos = hg.ResolveGrabBone(ply, rag, tr.HitPos) end
						hands:SetCarrying(rag, gBone, gPos, Dist)
						SwitchToLeftHand(ply, hands)
					end
				end)
			end
			return
		end
	end

	-- == SWEP:Reload (the switch to the left hand) ==
	SwitchToLeftHand(ply, hands)
end)
