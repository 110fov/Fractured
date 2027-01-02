if SERVER then AddCSLuaFile() end
SWEP.PrintName = "Combat Knife"
SWEP.Instructions = "A military grade combat knife designed to neutralize the enemy during combat operations and special operations."
SWEP.Category = "Weapons - Melee"
SWEP.Instructions = "This is your trusty carbon-steel fixed-blade knife.\n\nLMB to attack.\nR + LMB to change attack mode.\nRMB to block."
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.Slot = 1

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = true
SWEP.Secondary.Ammo = "none"
SWEP.WorldModel = "models/weapons/combatknife/tactical_knife_iw7_wm.mdl"
SWEP.WorldModelReal = "models/weapons/combatknife/tactical_knife_iw7_vm.mdl"
SWEP.WorldModelExchange = false
SWEP.ViewModel = ""
SWEP.HoldType = "knife"
SWEP.weight = 0.4
-- Every melee weapon now plays the same stop-on-hit swing animation the police
-- tonfa has: the swing snaps to the impact pose, holds for a moment, then
-- bounces back. The tonfa used to be one of the few weapons doing it because it
-- set this flag and a weight above 0.4; make it the default for the whole base.
SWEP.AnimAlwaysBack = true

function SWEP:CanPrimaryAttack()
	return true
end

function SWEP:IsSprinting()
    local owner = self:GetOwner()
    if not IsValid(owner) then return false end
    if not owner.IsSprinting then return false end
    if owner:IsSprinting() and hg.GetCurrentCharacter(owner):IsPlayer() then return true end
end

function SWEP:CanSecondaryAttack()
    if self:GetClass() == "weapon_melee" then return false end
	return true
end

SWEP.supportTPIK = true
SWEP.ismelee = true
SWEP.ismelee2 = true

SWEP.AttackTime = 0.2
SWEP.AnimTime1 = 0.7
SWEP.WaitTime1 = 0.5
SWEP.AttackLen1 = 55

SWEP.Attack2Time = 0.1
SWEP.AnimTime2 = 0.6
SWEP.WaitTime2 = 0.4
SWEP.AttackLen2 = 45

-- Thrown weapons that should use the hatchet's shared throw animation rather
-- than their own AnimList["attack2"] sequence. The hatchet maps attack2 to
-- "Attack_Quick"; forcing that same sequence and the same slam gesture on
-- these gives every throw the same readable wind-up instead of a knife slash
-- or pipe shove. Models without "Attack_Quick" still get the shared gesture.
local HATCHET_THROW_ANIM = {
    weapon_hatchet = true,
    weapon_hatchethmcd = true,
    weapon_tomahawk = true,
    weapon_hg_spear = true,
    weapon_hg_spear_pro = true,
    weapon_hg_spear_knife = true,
    weapon_hg_throwingknife = true,
    weapon_hg_kukri = true,
    weapon_hg_bottle = true,
    weapon_hg_shuriken = true,
    weapon_hg_glassshard = true,
    weapon_hg_glassshard_taped = true,
    weapon_brick = true,
    weapon_hg_mug = true,
}

-- Thrown weapons that exist in ZCity main animate exactly as they do there:
-- their own AnimList["attack2"] sequence (spears "Shove", hatchet
-- "Attack_Quick", ...) and the slam gesture for other viewers only. Forcing
-- "Attack_Quick" on a model that lacks it skipped the sequence entirely
-- (arms frozen in idle), and the extra grenade gesture fought the TPIK arms;
-- that is what broke the spear and axe throws.
local MAIN_NATIVE_THROW = {
    weapon_hatchet = true,
    weapon_tomahawk = true,
    weapon_hg_spear = true,
    weapon_hg_spear_pro = true,
    weapon_hg_spear_knife = true,
    weapon_hg_bottle = true,
    weapon_hg_glassshard = true,
    weapon_hg_glassshard_taped = true,
    weapon_brick = true,
    weapon_hg_mug = true,
}

SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 15
SWEP.DamageSecondary = 8

SWEP.PenetrationPrimary = 8
SWEP.PenetrationSecondary = 4

SWEP.MaxPenLen = 6

SWEP.PenetrationSizePrimary = 0.75
SWEP.PenetrationSizeSecondary = 2.5

SWEP.StaminaPrimary = 10
SWEP.StaminaSecondary = 8.5

SWEP.ViewPunch1 = Angle(2,0,0)
SWEP.ViewPunch2 = Angle(0,1,0)

SWEP.AttackSize = 5

SWEP.weaponPos = Vector(2,0.1,-0.8)
SWEP.weaponAng = Angle(180,90,90)

SWEP.AnimList = {
    ["idle"] = "vm_knifeonly_idle",
    ["deploy"] = "vm_knifeonly_raise",
    ["attack"] = "vm_knifeonly_stab",
    ["attack2"] = "vm_knifeonly_swipe",
}

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/hud/tfa_iw7_tactical_knife")
	SWEP.IconOverride = "vgui/hud/tfa_iw7_tactical_knife.png"
	SWEP.BounceWeaponIcon = false

	function SWEP:PreDrawViewModel()
		return true
	end

	function SWEP:ViewModelDrawn()
		return false
	end
end

SWEP.AttackSwing = "weapons/knife/knife_slash1.wav" --!! ðÀð░ð╝ðÁð¢ð©ÐéÐî ðÀð▓Ðâð║ð©
SWEP.AttackHit = "snd_jack_hmcd_knifehit.wav"
SWEP.Attack2Hit = "snd_jack_hmcd_knifehit.wav"
SWEP.AttackHitFlesh = "snd_jack_hmcd_knifestab.wav"
SWEP.Attack2HitFlesh = "snd_jack_hmcd_slash.wav"
SWEP.DeploySnd = "snd_jack_hmcd_knifedraw.wav"

SWEP.setlh = false
SWEP.setrh = true
SWEP.TwoHanded = false

SWEP.attack_ang = Angle(-55,-3,0)
SWEP.sprint_ang = Angle(30,0,0)

SWEP.HoldPos = Vector(-10,3,-2)
SWEP.HoldAng = Angle(-10,5,0)

SWEP.basebone = 1

SWEP.AttackPos = Vector(0,0,-10)
SWEP.AttackingPos = Vector(16,0,0)

SWEP.WorkWithFake = true

function SWEP:SetHold(value)
	self.holdtype = value
	-- SetWeaponHoldType rebuilds both activity tables. Reapply if another
	-- animation changed either the engine hold or the translations.
	if self.hgAppliedHold == value and self:GetHoldType() == value
		and self.hgHoldActivities == self.ActivityTranslate then return end
	self:SetWeaponHoldType(value)
	self:SetHoldType(value)
	self.hgAppliedHold = value
	self.hgHoldActivities = self.ActivityTranslate
end

function SWEP:KeyDown(key)
	return hg.KeyDown(self:GetOwner(),key)
end

function SWEP:InUse()
	local ply = self:GetOwner()

    if !IsValid(ply) then return false end
    
    local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	local org = ply.organism
    
	-- in a broken arm it only hangs (homigrad/cl_limp_pose.lua)
	if ent == ply and ply:IsPlayer() and hg.ArmLimp(ply, "R") then return false end

	-- held up through a stumble (homigrad/sh_stumble_arm.lua)
	if ent != ply and hg.StumbleArm and hg.StumbleArm.On(ply) then return true end

	local power = ply:GetNWFloat("power", 1)

	if power < 0.4 and ent != ply then
		return false
	end

	-- on the floor: LMB swings without having to hold E (Ctrl + LMB / RMB are kicks)
	if ent ~= ply and (self:GetInAttack() or (self:KeyDown(IN_ATTACK) and not self:KeyDown(IN_DUCK))) then return true end

	return ( ((not ply.InVehicle || !ply:InVehicle()) and !hg.RagdollCombatInUse(ply)) && self:KeyDown(IN_USE)) || ((ply.InVehicle && ply:InVehicle() or hg.RagdollCombatInUse(ply) or ent == ply) && not self:KeyDown(IN_USE)) || (IsValid(ply.OldRagdoll))
end

SWEP.modelscale = 1
SWEP.modelscale2 = 1
-- Some melee weapons point their WorldModel at a w_ model that was never
-- packed, while their WorldModelReal (the v_/c_ model) exists. A missing
-- model renders as a solid white prop, which is what made dropped, fake and
-- holstered weapons turn white. Always fall back to a model that is actually
-- mounted. Shared so server-side fake/dropped props use it too.
-- (asked on every draw of every melee weapon: looking on the disk each time cost up to a
-- millisecond, with a model that is missing the most. What is there stays there, what is not
-- is looked for again now and then.)
local there, askAgain = {}, {}
local function There(path)
	if not path then return false end
	if there[path] then return true end
	if (askAgain[path] or 0) > RealTime() then return false end
	if file.Exists(path, "GAME") then there[path] = true return true end
	askAgain[path] = RealTime() + 20
	return false
end
function SWEP:ResolveWorldModel(preferReal)
	local primary = preferReal and self.WorldModelReal or self.WorldModel
	if There(primary) then return primary end
	if There(self.WorldModelReal) then return self.WorldModelReal end
	if There(self.WorldModelExchange) then return self.WorldModelExchange end
	if There(self.WorldModel) then return self.WorldModel end
	return "models/weapons/w_physics.mdl"
end

-- The model that should be left in a body. WorldModelExchange is the actual
-- visual weapon for weapons that override their held appearance (for example
-- the Buck 120, whose WorldModel is the generic combat knife). Prefer it before
-- falling back to the normal dropped-world-model resolution.
function SWEP:ResolveLodgedModel()
	local exchange = self.WorldModelExchange
	if isstring(exchange) and exchange ~= "" and file.Exists(exchange, "GAME") then
		return exchange
	end
	return self:ResolveWorldModel(false)
end

-- TFA melee viewmodels ship their own hands/arms and expect the game to hide
-- them with $no_draw in materials/models/hands/*.vmt. GMod ignores that flag
-- for these models and draws the untextured parts as solid white geometry
-- over the player's real arms. Hide the known hand sub-materials explicitly
-- with GMod's stock invisible material.
local HIDDEN_SUBMATS = {
	["studio"] = true,
	["sleeves"] = true,
	["hands_color"] = true,
	["arms"] = true,
	["hands"] = true,
	-- flashlight attachments on the dropped w_ models: the content pack has
	-- only the v_ textures for these, so the w_ variants render white
	["w_item_maglite_d"] = true,
	["w_item_maglite_on_d"] = true,
}

function SWEP:HideEmbeddedHands(model)
	if not IsValid(model) then return end
	local mats = model:GetMaterials()
	if not mats then return end
	model:SetSubMaterial() -- (what was hidden on the model it was before)

	for i = 1, #mats do
		local name = string.lower(mats[i] or "")
		local file = string.match(name, "([^/\\]+)$") or name
		if HIDDEN_SUBMATS[file] then
			model:SetSubMaterial(i - 1, "NULL")
		end
	end
end

if CLIENT then
    function PrintBones( entity )
        for i = 0, entity:GetBoneCount() - 1 do
            print( i, entity:GetBoneName( i ) )
        end
    end

    function PrintAnims( entity )
        PrintTable(entity:GetSequenceList())
    end

	function SWEP:GetWM()
        if IsValid(self.worldModel) then
            return self.worldModel
        else
            self.worldModel = ClientsideModel(self:ResolveWorldModel(false))
            self.worldModel:SetNoDraw(true)
            self:HideEmbeddedHands(self.worldModel)
            self.worldModel:SetupBones()
            local model = self.worldModel
            -- the same moment of the same animation as before it was gone
            if self.hgLastSeq then model:SetSequence(self.hgLastSeq) end
            self:CallOnRemove("remove_worldmodel1",function()
                if IsValid(model) then
                    model:Remove()
                    model = nil
                end
            end)
        end
		return self.worldModel
	end

	local npcang = Angle(0, 0, 180)
    function SWEP:DrawWorldModel()
		local ent = self:GetOwner()
        if not IsValid(ent) then
            -- one that lies still is not put together again (homigrad/cl_perf.lua)
            local loose, S = hg.Loose, self:GetTable()
            if loose and loose.Draw(self, S) then return end
            self:DrawWorldModel2()
            if loose and S.shouldTransmit and not S.NotSeen and IsValid(S.worldModel) and not S.hgChain and not S.DrawExchange and not S.DrawPostWorldModel and self:WaterLevel() == 0 then
                loose.Keep(self, S, S.WorldModelExchange and S.worldModel2 or S.worldModel)
            end
            return
        end
        
        if ent:IsNPC() then
			local RHand = ent:LookupBone("ValveBiped.Bip01_R_Hand")
			if not RHand then return end
			local matrixR = ent:GetBoneMatrix(RHand) or ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_R_Forearm"))
			if not matrixR then 
				//matrixR = Matrix()
				//local att = ent:GetAttachment(ent:LookupAttachment("anim_attachment_RH"))
				//matrixR:SetTranslation(att.Pos)
				//matrixR:SetAngles(att.Ang)
				return
			end

			matrixR:Rotate(npcang)

			if not IsValid(self.NPCworldModel) then
				self.NPCworldModel = ClientsideModel(self.WorldModelExchange and file.Exists(self.WorldModelExchange, "GAME") and self.WorldModelExchange or self:ResolveWorldModel(true))
				self:HideEmbeddedHands(self.NPCworldModel)
				self:CallOnRemove("remove_npcworldmodel1",function()
					if IsValid(self.NPCworldModel) then
						self.NPCworldModel:Remove()
						self.NPCworldModel = nil
					end
				end)
			end

			local WorldModel = self.NPCworldModel
			WorldModel:SetNoDraw(true)
			WorldModel:SetModelScale(self.modelscale2)
			WorldModel:SetRenderOrigin(matrixR:GetTranslation())
			WorldModel:SetRenderAngles(matrixR:GetAngles())
            WorldModel:SetPos(matrixR:GetTranslation())
            WorldModel:SetAngles(matrixR:GetAngles())
			WorldModel:SetupBones()
			WorldModel:DrawModel()
        end
    end

    SWEP.Current = 1

	function SWEP:DrawWorldModel2(cameraOnly, drawnBody)
		local owner = self:GetOwner()
	local S = self:GetTable()
        
        if not IsValid(S.worldModel) then
            S.worldModel = self:GetWM()
        end
        
        S.worldModel:SetNoDraw(true)
        
        if IsValid(owner) and (not owner.shouldTransmit or owner.NotSeen) then return end
        if not IsValid(owner) and (not S.shouldTransmit or S.NotSeen) then return end

		local WorldModel = S.worldModel
        
        S.worldModel:SetModelScale(S.modelscale2)
        local ent = IsValid(drawnBody) and drawnBody or IsValid(owner) and hg.GetCurrentCharacter(owner) or nil
        if not IsValid(ent) and IsValid(owner) then ent = owner end

        local inuse = self:InUse()

        -- being thrown: it hangs on the hand that swings it (homigrad/cl_item_hands.lua)
        local tossing = (S.hgTossHand or 0) > CurTime()
        local still = hg.MeleeSwap and IsValid(owner) and hg.MeleeSwap.Still(self)
        -- The combo measures the grip at idle cycle zero. Keep the carrier at
        -- that same pose so its exchange model cannot drift off the solved hand.
        still = still or hg.HammerKnife and IsValid(owner) and owner:GetActiveWeapon() == self and hg.HammerKnife.Posing(owner)
        -- a big one that is being swung (melee_combat/cl_heavy_swing.lua)
        local heavy = S.hvSt and hg.HeavySwing and hg.HeavySwing.On(self, owner)
        still = still or heavy
        -- everything with a grip hangs on the drawn hand, wherever the arm ended up. (Not while it is
        -- being drawn, the hand is still on its way to it then.)
        local snap = inuse and not S.hgDraw and S.setrh and IsValid(owner) and owner:IsPlayer()

        if IsValid(owner) then
            -- Switch to the held/real model before applying the sequence and
            -- cycle. Doing it afterwards reset the sequence on the first pull
            -- frame and briefly showed the model's default pose.
            local heldModel = self:ResolveWorldModel(true)
            if WorldModel:GetModel() ~= heldModel then
                WorldModel:SetModel(heldModel)
                self:HideEmbeddedHands(WorldModel)
            end

            -- winding up a charged attack: its own sequence and cycle
            local chargeCycle = hg.MeleeCharge and hg.MeleeCharge.AnimCycle(self, WorldModel)
            if chargeCycle then
                S.lasthuyhuy = SysTime()
                WorldModel:SetCycle(chargeCycle)
            elseif not S.cycling then
                local dtime = SysTime() - (S.lasthuyhuy or SysTime())
                S.lasthuyhuy = SysTime()
                
                if S.stopanim and S.stopanim > 0 then
                    S.animtime = S.animtime + dtime * game.GetTimeScale()
                    S.stopanim = S.stopanim - dtime * game.GetTimeScale()
                else
                    S.stopanim = nil
                end

                local timing = (1 - math.Clamp((S.animtime - CurTime()) / S.animspeed, 0, 1))
                timing = S.reverseanim and (1 - timing) or timing
				timing = S.CustomTiming and self:CustomTiming() or timing
                if hg.MeleeHit then timing = hg.MeleeHit.BackCycle(self) or hg.MeleeHit.Warp(self, timing) end
                
                WorldModel:SetCycle(timing)
                --PrintTable( WorldModel:GetSequenceList() )
                
                if S.callback and timing == ((not S.reverseanim) and 1 or 0) then
                    self.callback(self)
                    S.callback = nil
                end
            else
                local timing = ((CurTime() - (S.animtime - S.animspeed))%S.animspeed) / S.animspeed
                WorldModel:SetCycle(timing)
            end
            -- a knife moves by itself (cl_melee_swap.lua)
            if still then
                local seq = WorldModel:LookupSequence(S.AnimList and S.AnimList["idle"] or "idle") or -1
                if seq >= 0 then
                    if WorldModel:GetSequence() ~= seq then WorldModel:SetSequence(seq) end
                    WorldModel:SetCycle(heavy and S.cycling and ((CurTime() - (S.animtime - S.animspeed)) % S.animspeed) / S.animspeed or 0)
                end
            end

            local pos, ang = self:ModelAnim(WorldModel)
            if not pos or not ang then return end
            pos, ang = self:HitStopPose(pos, ang)
            if pos and ang and hg.HeavySwing and hg.HeavySwing.ClipPose then pos, ang = hg.HeavySwing.ClipPose(self, owner, pos, ang) end
            if hg.MeleeSwap then
                hg.MeleeSwap.Check(self, owner)
                if pos and ang then pos, ang = hg.MeleeSwap.Pose(self, owner, pos, ang) end
            end
            if pos and ang and S.hgBlockAt and hg.MeleeCombat and hg.MeleeCombat.BlockPose then
                pos, ang = hg.MeleeCombat.BlockPose(self, pos, ang)
            end

			WorldModel:SetRenderOrigin(pos)
			WorldModel:SetRenderAngles(ang)
            WorldModel:SetPos(pos)
            WorldModel:SetAngles(ang)
		else
            local dropModel = self:ResolveWorldModel(false)
            if WorldModel:GetModel() ~= dropModel then
                WorldModel:SetModel(dropModel)
                self:HideEmbeddedHands(WorldModel)
            end
			
            WorldModel:SetRenderOrigin(self:GetPos())
			WorldModel:SetRenderAngles(self:GetAngles())
            WorldModel:SetPos(self:GetPos())
            WorldModel:SetAngles(self:GetAngles())
		end

        S.hgLastSeq = WorldModel:GetSequence()
        if IsValid(owner) then WorldModel:InvalidateBoneCache() end
        WorldModel:SetupBones()

        -- where the hands hold it. The hands are placed from this (SetHandPos): while
        -- it hangs on the hand itself they would be chasing each other
        -- A fallback prop may lack the animated hand. It still follows the wrist.
        local hasGrip = WorldModel:LookupBone("ValveBiped.Bip01_R_Hand")
        if inuse and IsValid(owner) and (snap or S.hgLook or S.hgWantMeasure or tossing or still) then
            local hold = {}
            for i = 0, WorldModel:GetBoneCount() - 1 do hold[i] = WorldModel:GetBoneMatrix(i) end
            S.hgHold, S.hgHoldAt, S.hgHoldTurn = hold, WorldModel:GetPos(), WorldModel:GetAngles()
        else
            S.hgHold = nil
        end
        
        -- The camera samples the animation before the final player pose exists.
        -- Only the body render pass has the actual hand to attach the model to.
        if cameraOnly then return end

        -- (looked over, it hangs on the hand too: cl_melee_inspect.lua)
        if IsValid(owner) and (!inuse or snap or S.hgLook or S.hgWantMeasure or tossing or still) then
            local bon = ent:LookupBone("ValveBiped.Bip01_R_Hand")
            if not bon then return end
            local mat = ent:GetBoneMatrix(bon)
            if not mat then return end

            -- looked at for the first time: measured in the hand it is really drawn in
            if S.hgWantMeasure then S.hgDrawnHand = Matrix(mat) end
            if S.hgLook and hg.MeleeInspect then mat = hg.MeleeInspect.Drawn(self, mat) end

            -- Keep the authored offset between the model origin and the
            -- animated grip. Moving the origin directly to the wrist makes
            -- the weapon float whenever the engine rebuilds its bones.
            local pos, ang = mat:GetTranslation(), mat:GetAngles()
            local gripMatrix = hasGrip and WorldModel:GetBoneMatrix(hasGrip)
            if gripMatrix then
                local offset, turn = WorldToLocal(WorldModel:GetPos(), WorldModel:GetAngles(),
                    gripMatrix:GetTranslation(), gripMatrix:GetAngles())
                pos, ang = LocalToWorld(offset, turn, pos, ang)
            end
            WorldModel:SetRenderOrigin(pos)
            WorldModel:SetRenderAngles(ang)
            WorldModel:SetPos(pos)
            WorldModel:SetAngles(ang)
            WorldModel:InvalidateBoneCache()
            WorldModel:SetupBones()
            if heavy and gripMatrix then hg.HeavySwing.Model(self, WorldModel, mat) end
        end

        if S.hgDrawHide then return end -- the hand is still on its way to it

        if not S.WorldModelExchange and not S.hgChain then
            if not ((S.hgSwapAt or S.hgStance) and hg.MeleeSwap and hg.MeleeSwap.TurnedDraw(self, WorldModel)) then
                WorldModel:DrawModel()
                if hg.DrawWeaponBlood then hg.DrawWeaponBlood(self, WorldModel) end
            end
        end

        if IsValid(S.worldModel) and S.WorldModelExchange then
            if not IsValid(S.worldModel2) then
                S.worldModel2 = ClientsideModel(S.WorldModelExchange)
                S.worldModel2:SetNoDraw(true)
                self:HideEmbeddedHands(S.worldModel2)
                S.worldModel2:SetupBones()
                local model = S.worldModel2

                self:CallOnRemove("remove_worldmodel2",function()
                    if IsValid(model) then
                        model:Remove()
                        model = nil
                    end
                end)
            end

            S.worldModel2:SetNoDraw(true)

            local pos,ang = S.worldModel:GetPos(),S.worldModel:GetAngles()
            local realModel = S.WorldModelReal and string.lower(S.worldModel:GetModel()) == string.lower(S.WorldModelReal)
            
            if (IsValid(self:GetOwner()) or S.DontChangeDropped) then
                local index = S.basebone or 1
                local mat = realModel and index >= 0 and index < WorldModel:GetBoneCount() and WorldModel:GetBoneMatrix(index)
                pos,ang = LocalToWorld(S.weaponPos,S.weaponAng,mat and mat:GetTranslation() or S.worldModel:GetPos(),mat and mat:GetAngles() or S.worldModel:GetAngles())
                if hg.MeleeSwap and mat and IsValid(owner) then
                    if S.ModePoses then pos, ang = hg.MeleeSwap.HammerPose(self, mat)
                    elseif S.hgSwapAt or S.hgStance then pos, ang = hg.MeleeSwap.TurnModel(self, S.worldModel, pos, ang) end
                end
            end

            S.worldModel2:SetModelScale(S.modelscale)
            S.worldModel2:SetRenderOrigin(pos)
            S.worldModel2:SetRenderAngles(ang)
            S.worldModel2:SetPos(pos)
            S.worldModel2:SetAngles(ang)
            S.worldModel2:SetupBones()
            -- (half way onto the back or off it: sh_meleeholster.lua draws it)
            if S.hgDraw and hg.MeleeDraw and IsValid(ent) then
                local hb = IsValid(ent) and ent:LookupBone("ValveBiped.Bip01_R_Hand") -- (nobody: it lies on the ground)
                local hm = hb and ent:GetBoneMatrix(hb)
                if hg.MeleeDraw.Slide(self, pos, ang, hm and hm:GetTranslation()) then return end
            end
            if not S.DrawExchange or self:DrawExchange(S.worldModel2, pos, ang) then S.worldModel2:DrawModel() end
            if hg.DrawWeaponBlood then hg.DrawWeaponBlood(self, S.worldModel2) end
        end
		
		if S.hgWantMeasure and S.hgDrawnHand and hg.MeleeInspect then hg.MeleeInspect.Measure(self) end

		if(S.DrawPostWorldModel)then
			self:DrawPostWorldModel(ent)
		end

        if self:WaterLevel() > 0 then
            ClearDecalToEnt(IsValid(S.worldModel2) and S.worldModel2 or S.worldModel, self:EntIndex())
        end
	end
end

local addAng = Angle()
local addPos = Vector()

local vechuy = Vector()

local addPosLerp = Vector()
local addAngLerp = Angle()

function SWEP:CustomBlockAnim(addPosLerp, addAngLerp)
    return false
end

SWEP.SuicidePos = Vector(5, -24, 5)
SWEP.SuicideAng = Angle(0, 90, 20)
SWEP.SuicideCutVec = Vector(2, -5, 6)
SWEP.SuicideCutAng = Angle(10, 0, 0)
SWEP.SuicideTime = 0.5

SWEP.CanSuicide = false -- for weapon_melee its configured in Initialize

-- the point on the body that it is held from (hg.eye)
local function NeckOf(ent)
    local id = ent:LookupBone("ValveBiped.Bip01_Neck1")
    local m = id and ent:GetBoneMatrix(id)
    return m and m:GetTranslation()
end

function SWEP:ModelAnim(model, pos, ang)
    local owner = self:GetOwner()
    local S = self:GetTable()

    if !IsValid(owner) or !owner:IsPlayer() then return end

    local ent = hg.GetCurrentCharacter(owner)
    local tr = hg.eyeTrace(owner, 40, ent)
    local eyeAng = owner:EyeAngles()
    -- stumbling: it goes where the body throws it (homigrad/sh_stumble_arm.lua)
    local SA = ent ~= owner and hg.StumbleArm
    local stumble = SA and SA.Strength(owner) > 0
    if stumble then eyeAng = SA.Turn(owner, eyeAng, 1.5) end

    local vel = ent:GetVelocity()
    local vellen = vel:Length()

    local vellenlerp = S.velocityAdd and S.velocityAdd:Length() or vellen

    if !tr then return end

    local dtime = SysTime() - (S.timetick2 or SysTime() + 0.015)

    S.walkLerped = LerpFT(0.1, S.walkLerped or 0, (owner:InVehicle()) and 0 or vellenlerp * 200)
	S.walkTime = S.walkTime or 0
    
	local walk = math.Clamp(S.walkLerped / 200, 0, 1)
	
	S.walkTime = S.walkTime + walk * dtime * 7 * game.GetTimeScale() * (owner:OnGround() and 1 or 0)
    
    S.velocityAdd = S.velocityAdd or Vector()
    S.velocityAddVel = S.velocityAddVel or Vector()

    //vel.z = vel.z + ((owner:IsFlagSet(FL_ANIMDUCKING) and !owner:IsFlagSet(FL_DUCKING)) and (100) or (!owner:IsFlagSet(FL_ANIMDUCKING) and owner:IsFlagSet(FL_DUCKING)) and (-100) or 0)
    S.velocityAddVel = LerpFT(0.9, S.velocityAddVel * 0.99, -vel * 0.01)
    S.velocityAddVel[3] = S.velocityAddVel[3]

    S.velocityAdd = LerpFT(0.03, S.velocityAdd, S.velocityAddVel)

	local huy = S.walkTime
	
	local x, y = math.cos(huy) * math.sin(huy) * walk + math.cos(CurTime() * 5) * walk * math.sin(CurTime() * 2) * 0.12, math.sin(huy) * walk * 1 + math.sin(CurTime() * 5) * walk * math.cos(CurTime() * 4) * 0.12
    
    addPos:Zero()
    addAng:Zero()
    addPosLerp:Zero()
    addAngLerp:Zero()

    addPosLerp.z = addPosLerp.z + ((hg.KeyDown(owner, IN_DUCK)) and -2 or 0)

    if !self:CustomBlockAnim(addPosLerp, addAngLerp) then
        addPosLerp.z = addPosLerp.z + (self:GetBlocking() and -2 or 0)
        addPosLerp.x = addPosLerp.x + (self:GetBlocking() and -4 or 0)
        addPosLerp.y = addPosLerp.y + (self:GetBlocking() and 8 or 0)
        addAngLerp.r = addAngLerp.r + (self:GetBlocking() and -30 or 0)
    end

    if owner:GetNWFloat("InLegKick",0) > CurTime() + 0.1 then
       addAngLerp.p = addAngLerp.p - math.min(math.abs(math.max(eyeAng.p,0)),25)
    end

    addPosLerp.x = addPosLerp.x - 20 * math.max(0.5 - tr.Fraction, 0)

    if self.CanSuicide and owner.suiciding then
        addPosLerp:Set(self.SuicidePos)
        addAngLerp:Set(self.SuicideAng)
    end

    -- a blade at the throat turns the hand right round; without this the forearm stays behind and the
    -- wrist is wrung to a thread
    if (self.CanSuicide and owner.suiciding or self.cutthroat and self.cutthroat + 1 > CurTime()) and hg.FracHands and hg.FracHands.Untwist then
        hg.FracHands.Untwist(owner, "R")
    end

    self.lerpedAddPos = LerpFT(0.06, self.lerpedAddPos or Vector(), addPosLerp)
    self.lerpedAddAng = LerpFT(0.06, self.lerpedAddAng or Angle(), addAngLerp)

    if self:IsLocal() then
        addPos.z = x * vellenlerp * 0.3 - vellenlerp * 1
        addPos.y = y * vellenlerp * 0.3
    
        addAng.z = -x * 2// * vellenlerp * 0.3
        addAng.y = -y * 2// * vellenlerp * 0.3

        addPos.y = addPos.y - angle_difference.y * 2
        addAng.y = addAng.y + angle_difference.y * 4

        addPos.z = addPos.z + angle_difference.p * 2
        addAng.p = addAng.p + angle_difference.p * 4

        addAng.p = addAng.p + math.cos(CurTime() * 2) * 1

        //addPos.z = addPos.z + eyeAng[1] * 0.05
        addPos.x = addPos.x + eyeAng[1] * 0.05

        local veldot = self.velocityAdd:Dot(eyeAng:Right())
        
        addAng.r = addAng.r - veldot * 5 + math.cos(CurTime() * 5) * walk * 0.5 - angle_difference.y * 2

        //addAng.p = addAng.p + math.cos(CurTime() * 2) * 1
    end

    self.lastAddPos = addPos

    //local inattack1 = self:GetAttackType() == 1 and math.max(self:GetLastAttack() - CurTime(),0) / self.AttackTime > 0 or false
    //local inattack2 = self:GetAttackType() == 2 and math.max(self:GetLastAttack() - CurTime(),0) / self.AttackTime > 0 or false

    //self.attackanim = LerpFT(0.1, self.attackanim, (inattack1 and 0.8 or 0) - (inattack2 and 0.3 or 0))
    //self.sprintanim = LerpFT(0.05, self.sprintanim, self:IsSprinting() and 1 or 0)

    local hpos = self.HoldPos
    local hang = self.HoldAng
    -- carried, not brandished (homigrad/cl_melee_carry.lua)
    if CLIENT and hg.MeleeCarry and not stumble then hg.MeleeCarry(self, owner, addPos, addAng) end
    
    -- the cut: the edge is set on the far side of the neck, then the whole arm rips it across and
    -- is flung out by it. After that the arm falls away (cutthroat).
    if self.SuicideStart and self.SuicideStart + self:CutTime() > CurTime() then
        local t = CurTime() - self.SuicideStart
        local rip = self:CutTime() * 0.36
        local k
        if t < rip then
            k = -0.95 * math.ease.OutCubic(t / rip)
            -- everything in the arm goes tight
            addPos:Add(VectorRand(-0.1, 0.1) * (t / rip))
        else
            k = Lerp(math.ease.OutCubic(math.min((t - rip) / 0.13, 1)), -0.95, 2.7)
            if self:IsLocal() and self.hgRipped ~= self.SuicideStart then
                self.hgRipped = self.SuicideStart
                local side = self.SuicideCutVec.y < 0 and 1 or -1
                ViewPunch(Angle(-9, 13 * side, 9 * side))
                ViewPunch2(Angle(-4, 6 * side, 5 * side))
                util.ScreenShake(self:GetPos(), 9, 30, 0.45, 60)
            end
        end
        addPos:Add(self.SuicideCutVec * k)
        addAng:Add(self.SuicideCutAng * k)
        addAng.r = addAng.r + math.max(k, 0) * 9
    end

    -- the hand isn't steady; now and then it comes away and is brought back
    -- (when: ZC_NeckHesitate in autorun/sh_neck_slash.lua)
    if self.CanSuicide and owner.suiciding and not self.SuicideStart then
        -- One value (0 at the throat, 1 taken away) that glides after where the hand wants
        -- to be, with its own speed, so a new hesitation picks up from wherever the hand
        -- is and nothing ever starts over. The tremble is several slow waves that never
        -- line up, so it has no loop to see.
        local now = CurTime()
        self.throatAt = self.throatAt or now
        local h = self.throatHand
        if not h or now - h.at > 0.5 or now < h.at then
            h = { at = now, x = 0, v = 0, seed = math.Rand(0, 100) }
            self.throatHand = h
        end
        local dt = math.min(now - h.at, 0.1)
        h.at = now
        local t = now - owner:GetNWFloat("ZC_HesitateAt", -10)
        -- away for a moment, half way back, a second thought, and home
        local want = 0
        if t >= 0 and t < 2.7 then
            want = t < 1.15 and 1 or t < 1.7 and 0.5 or t < 2.15 and 0.72 or 0.2
        end
        local rate = want > h.x and 4.2 or 2.6
        for _ = 1, 2 do
            h.v = h.v + ((want - h.x) * rate * rate - h.v * 2 * rate) * dt * 0.5
            h.x = h.x + h.v * dt * 0.5
        end
        local away = math.Clamp(h.x, 0, 1.05)

        local held = math.Clamp((now - self.throatAt) / 6, 0.2, 1)
        local s = h.seed
        -- breathing carries the whole arm
        local breath = math.sin(now * 1.9 + s) + 0.35 * math.sin(now * 3.1 + s * 2)
        local slow = Vector(math.sin(now * 0.83 + s) * 0.22, math.sin(now * 1.07 + s * 1.3) * 0.26, breath * 0.24)
        -- the shaking comes in waves
        local wave = held * (0.3 + 0.7 * away) * (0.55 + 0.45 * math.sin(now * 0.71 + s) * math.sin(now * 0.43 + s * 1.7))
        local function n(a, b, c) return (math.sin(now * a + s) + math.sin(now * b + s * 1.9) + math.sin(now * c + s * 0.7)) / 3 end
        addPos:Add(slow * held + Vector(n(11.3, 14.9, 8.1), n(12.7, 9.4, 16.3), n(10.1, 15.7, 7.3)) * (0.3 * wave))
        addAng:Add(Angle(n(10.7, 13.3, 7.9) * 1.7 + breath * 0.5, n(12.1, 8.7, 15.1) * 1.4, n(9.3, 14.1, 6.7) * 2.1) * wave)
        addPos:Sub(self.lerpedAddPos * (0.34 * away))
        addAng:Sub(self.lerpedAddAng * (0.2 * away))
        addPos.z = addPos.z - 0.9 * away
    else
        self.throatAt, self.throatHand = nil, nil
    end

    if self.cutthroat then
        local animpos = math.Clamp((self.cutthroat - CurTime() + 1) / 1, 0, 1)
        animpos = math.ease.InOutCubic(animpos) * 2.7
        addPos:Add(self.SuicideCutVec * animpos)
        addAng:Add(self.SuicideCutAng * animpos)
        addAng.r = addAng.r + animpos * 9
        -- the arm has no strength left in it
        addPos.z = addPos.z - 5 * math.sin(math.Clamp((CurTime() - self.cutthroat) / 1, 0, 1) * math.pi)
    end

    local pos, ang = LocalToWorld(hpos + addPos + self.lerpedAddPos, hang + addAng + self.lerpedAddAng, tr.StartPos + self.velocityAdd * 0.5, eyeAng)
    if stumble then pos = pos + SA.Shift(owner, eyeAng) end
    -- what it was placed from (SetHandPos: the hands go to it a frame later)
    self.hgFromPos, self.hgFromAng = NeckOf(ent), owner:EyeAngles()

	self.timetick2 = SysTime()

    if hg.MeleeCharge then
        pos, ang = hg.MeleeCharge.Pose(self, pos, ang)
    end

    if self.ModelAnimAdd then
        pos, ang = self:ModelAnimAdd(model,pos,ang)
    end
    -- coming out of the pocket or off the back, or going back there (homigrad/cl_melee_draw.lua)
    if self.hgDraw and hg.MeleeDraw then pos, ang = hg.MeleeDraw.Pose(self, owner, model, pos, ang) end

    return pos, ang
end

SWEP.KickAng = Angle(0,0,0)

SWEP.FakeViewBobBone = "ValveBiped.Bip01_R_Hand"
SWEP.FakeVPShouldUseHand = false
SWEP.FakeViewBobBaseBone = "ValveBiped.Bip01_R_Forearm"

--hook.Add("PostDrawPlayerRagdoll","ragdollhuymelee",function(ent,ply)
function hg.RenderMelees(ent, ply, wep)
    if wep.DrawWorldModel2 then
        wep:DrawWorldModel2()
    else
        wep:DrawWorldModel()
    end
end
--end)

local host_timescale = game.GetTimeScale

function SWEP:Camera(eyePos, eyeAng, view, vellen)
    //self:SetHandPos()
    if self.DrawWorldModel2 then self:DrawWorldModel2(true) end

    local WorldModel = self.worldModel

    if not IsValid(WorldModel) then return end

    local camBone = (WorldModel:LookupBone(self.FakeViewBobBone) or (self.FakeVPShouldUseHand and WorldModel:LookupBone("ValveBiped.Bip01_R_Hand") or WorldModel:LookupBone("Weapon"))) or WorldModel:LookupBone("ValveBiped.Bip01_R_Hand")
    
    if camBone then
        local matrix = self.hgHold and self.hgHold[camBone] or WorldModel:GetBoneMatrix(camBone)

        if matrix then
            local gAngles = matrix:GetAngles()
            local _,gAngles = WorldToLocal(vector_origin, gAngles, eyePos, eyeAng)
            self.OldAngPunch = self.OldAngPunch or gAngles
            local punch = ( self.OldAngPunch - gAngles ) / (self.ViewPunchDiv or 120)
            
            self.punch = punch

            //ViewPunch2( -punch )
            ViewPunch( punch )
            
            self.OldAngPunch = gAngles
        end
    end

    local owner = self:GetOwner()
    if not owner.InVehicle then return end

    view.origin = eyePos - (angle_difference_localvec * 150) - (position_difference * 0.5)
    view.angles = eyeAng
    
    local lpos = self.lastAddPos or vector_origin
    //view.angles[1] = view.angles[1] + lpos.z * 1
    //view.angles[2] = view.angles[2] + lpos.y * 1
    
    return view
end

local ang180, ang1 = Angle(0,180,0), Angle(-135,-90,0)

function SWEP:SetHandPos(noset)
	local ply = self:GetOwner()
	local owner = self:GetOwner()

    self.rhandik = false
	self.lhandik = false
    
    if not IsValid(ply) or not IsValid(self.worldModel) then return end
    if not ply.shouldTransmit or ply.NotSeen then return end

    local ent = hg.GetCurrentCharacter(ply)

	local bones = hg.TPIKBonesLH

    local ply_spine_index = ent:LookupBone("ValveBiped.Bip01_Spine4")
    if !ply_spine_index then return end
    local ply_spine_matrix = ent:GetBoneMatrix(ply_spine_index)
    if !ply_spine_matrix then return end
    local wmpos = ply_spine_matrix:GetTranslation()

	local wm = self:GetWM()
	if !IsValid(wm) then return end
	local hold = self.hgHold
	-- The weapon was put there a frame ago. Whoever holds it has walked and turned since then, so
	-- it is carried along first: without this the hands trail behind it with every step.
	local along
	local neck = self.hgFromPos and NeckOf(ent)
	if neck then
		local was, is = Matrix(), Matrix()
		was:SetTranslation(self.hgFromPos) was:SetAngles(self.hgFromAng)
		is:SetTranslation(neck) is:SetAngles(ply:EyeAngles())
		along = is * was:GetInverseTR()
	end
	-- ent:SetupBones()

	self.rhandik = self.setrh and IsValid(owner)//self.setrh
	self.lhandik = self.setlh and IsValid(owner) and ((ply:GetTable().ChatGestureWeight or 0) < 0.1) and hg.CanUseLeftHand(ply) and !(owner.suiciding and self.SuicideNoLH) and not self.hgDraw
	-- stumbling: one hand is enough for most of them, the other one is for the balance
	if self.lhandik and !self.TwoHanded and hg.StumbleArm and hg.StumbleArm.On(ply) then self.lhandik = false end
	-- a knife is held in one hand (cl_melee_swap.lua): the other is where the model would drag it
	if self.lhandik and self.hgStance and self.hgStance.held > 0.5 then self.lhandik = false end
	-- (there is another weapon in the left one: homigrad/sh_dual_wield.lua)
	local dual = hg.Dual and hg.Dual.Left(ply) ~= nil
	if dual then self.lhandik = false end
	-- (a head in the left one: gib/cl_heads.lua)
	if self.lhandik and IsValid(ply:GetNWEntity("hgHead")) then self.lhandik = false end

    local rhmat, lhmat = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_R_Hand")), ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_L_Hand"))

	ply.rhold = rhmat
	ply.lhold = lhmat

	if self.lhandik and self:InUse() then
		for _, bone in ipairs(bones) do
			local wm_boneindex = wm:LookupBone(bone)
			if !wm_boneindex then continue end
			local wm_bonematrix = hold and hold[wm_boneindex] or wm:GetBoneMatrix(wm_boneindex)
			if !wm_bonematrix then continue end
			if along then wm_bonematrix = along * wm_bonematrix end
			
			local ply_boneindex = ent:LookupBone(bone)
			if !ply_boneindex then continue end
			local ply_bonematrix = ent:GetBoneMatrix(ply_boneindex)
			if !ply_bonematrix then continue end

			local bonepos = wm_bonematrix:GetTranslation()
			local boneang = wm_bonematrix:GetAngles()

			bonepos.x = math.Clamp(bonepos.x, wmpos.x - 38, wmpos.x + 38)
			bonepos.y = math.Clamp(bonepos.y, wmpos.y - 38, wmpos.y + 38)
			bonepos.z = math.Clamp(bonepos.z, wmpos.z - 38, wmpos.z + 38)

			ply_bonematrix:SetTranslation(bonepos)
			ply_bonematrix:SetAngles(boneang)
			
            --if bone == "ValveBiped.Bip01_L_Hand" then lhmat = ply_bonematrix end
			ent:SetBoneMatrix(ply_boneindex, ply_bonematrix)
			--ent:SetBonePosition(ply_boneindex, bonepos, boneang)
		end
    elseif not dual then
        if ply == ent then
            local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
            if !ply_spine_index then return end
            local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
            local wmpos = ply_spine_matrix:GetTranslation() - ply:EyeAngles():Right() * 5

            local tr = {}
            tr.start = wmpos
            tr.endpos = wmpos + ply:GetAimVector() * 30
            tr.filter = ply

            local trace = util.TraceLine(tr)

            if trace.Hit then
                hg.DragLeftHand(ply, self, trace.HitPos - ply:GetAimVector() * 5, ply:GetAimVector(), (trace.Entity:IsWorld() and Lerp(1, trace.HitNormal:Angle(), ply:EyeAngles() + ang180) or ply:EyeAngles() + ang180) + ang1 - ply:EyeAngles())
            end
        end
    end

	local bones = hg.TPIKBonesRH

	if self.rhandik and self:InUse() then
		for _, bone in ipairs(bones) do
			local wm_boneindex = wm:LookupBone(bone)
			-- Some viewmodel models have no named grip-hand bone. Fall back to
			-- the weapon root so the right hand still follows the pull motion
			-- instead of staying in the default idle pose.
			if !wm_boneindex and bone == "ValveBiped.Bip01_R_Hand" then
				wm_boneindex = self.basebone or 1
			end
			if !wm_boneindex then continue end
			local wm_bonematrix = hold and hold[wm_boneindex] or wm:GetBoneMatrix(wm_boneindex)
			if !wm_bonematrix then continue end
			if along then wm_bonematrix = along * wm_bonematrix end
			
			local ply_boneindex = ent:LookupBone(bone)
			if !ply_boneindex then continue end
			local ply_bonematrix = ent:GetBoneMatrix(ply_boneindex)
			if !ply_bonematrix then continue end

			local bonepos = wm_bonematrix:GetTranslation()
			local boneang = wm_bonematrix:GetAngles()

			bonepos.x = math.Clamp(bonepos.x, wmpos.x - 38, wmpos.x + 38)
			bonepos.y = math.Clamp(bonepos.y, wmpos.y - 38, wmpos.y + 38)
			bonepos.z = math.Clamp(bonepos.z, wmpos.z - 38, wmpos.z + 38)

			ply_bonematrix:SetTranslation(bonepos)
			ply_bonematrix:SetAngles(boneang)

            --if bone == "ValveBiped.Bip01_R_Hand" then rhmat = ply_bonematrix end
            ent:SetBoneMatrix(ply_boneindex, ply_bonematrix)
			--ent:SetBonePosition(ply_boneindex, bonepos, boneang)
		end
	end

    --return rhmat,lhmat
end

function SWEP:SetupDataTables()
	self:NetworkVar("Bool", 0, "Blocking")
	self:NetworkVar("Float", 1, "LastBlocked")
	self:NetworkVar("Float", 2, "StartedBlocking")
    self:NetworkVar("Float", 3, "AttackWait")
    self:NetworkVar("Float", 4, "LastAttack")
    self:NetworkVar("Int", 5, "AttackType")
	self:NetworkVar("Bool", 6, "InAttack")
    self:NetworkVar("Float", 7, "AttackLength")
    self:NetworkVar("Float", 8, "AttackTime")
	-- charged attacks, for everybody but the owner (melee_combat/sh_melee_charge.lua)
	self:NetworkVar("Int", 9, "ChargeKind")
	self:NetworkVar("Float", 10, "ChargeStart")
	-- which way it is swung (melee_combat/sh_heavy_swing.lua)
	self:NetworkVar("Int", 11, "SwingDir")
end

function SWEP:OwnerChanged()
    if CLIENT then
        self.hgHold, self.hgFromPos, self.hgFromAng = nil, nil, nil
        self.hgDraw, self.hgDrawHide = nil, nil
    end
    if hg.MeleeCharge then hg.MeleeCharge.Clear(self) end
    if IsValid(self:GetOwner()) and self:GetOwner():IsPlayer() then
        self:PlayAnim("deploy",0.5,false,nil,false)
        self:SetHold(self.HoldType)
        timer.Simple(0,function() self.picked = true end)
    else
        self:SetInAttack(false)
        timer.Simple(0,function() self.picked = nil end)
    end
end

function SWEP:OnRemove()
    if IsValid(self.worldModel) then
        self.worldModel:Remove()
    end
end
SWEP.Initialzed = false
function SWEP:Deploy()
    if SERVER and self.Initialzed and not self:GetOwner().noSound then self:GetOwner():EmitSound(self.DeploySnd,65) end
    self.Initialzed = true
    if hg.MeleeCharge then hg.MeleeCharge.Clear(self) end
    self:PlayAnim("deploy", 1, false, nil, false)
    self:SetHold(self.HoldType)
	
	return true
end

function SWEP:Holster(wep)
    self.hgSensitivity = nil
    if hg.MeleeCharge then hg.MeleeCharge.Clear(self) end
    self:SetInAttack(false)
    return true
end

function SWEP:IsEntSoft(ent)
	return ent:IsNPC() or ent:IsPlayer() or hg.RagdollOwner(ent) or ent:IsRagdoll()
end

function SWEP:ThinkAdd()
end

function SWEP:Think()
    -- the left one of two blades cuts with what it can do itself (homigrad/sh_dual_wield.lua)
    local back = hg.Dual and hg.Dual.Borrow(self)
    if back then
        local ok, err = pcall(self.CustomThink, self)
        back()
        if not ok then ErrorNoHaltWithStack(err) end
        return
    end
    self:CustomThink()
end

if CLIENT then
    function SWEP:AdjustMouseSensitivity()
        local owner = self:GetOwner()
        local ent = hg.GetCurrentCharacter(owner)

        local time = math.max(self:GetLastAttack() - CurTime(),0)

        local inattack1 = time / self.AttackTimeLength
        local inattack2 = time / self.Attack2TimeLength
        local mul = self:GetAttackType() == 1 and inattack1 or inattack2

        mul = math.max( (math.max(math.min(mul,self.MinSensivity or 0.35),0)) - (self.MinSensivity/10) ,0 )
        mul = 1-(mul)
		if self:GetBlocking() then
			mul = math.Clamp(mul * 0.35, 0.2, 1)
		end

        local sensitivity = math.min(self.hgSensitivity or 1, mul)
        self.hgSensitivity = LerpFT(0.02, sensitivity, mul)
        
        return IsValid(ent) and ent:IsPlayer() and self.hgSensitivity
    end

end

function SWEP:MultiplyDMG(owner, ent, vellen, mul)
    mul = mul * 1 / math.Clamp((180 - owner.organism.stamina[1]) / 90,1,1.3)
    mul = mul * math.Clamp(vellen / 250, 0.9, 1.25)
    mul = mul * (ent ~= owner and 0.75 or 1)
    mul = mul * (owner.MeleeDamageMul or 1)

    if owner.organism.superfighter then
        mul = mul * 5
    end

    if owner:IsBerserk() then
        mul = mul * (1 + owner.organism.berserk)
    end

    return mul
end

function SWEP:Attack(owner, ent, vellen, attacktype, inattackLength)
    //if SERVER then owner:SetNetVar("slowDown", owner:GetNetVar("slowDown", 0) + (attacktype and self.DamageSecondary or self.DamagePrimary)) end
    
    local swing = self.hgSwing -- charged swing multipliers

    if not self.FirstAttackTick then 
        if CLIENT then
            if owner == lply and self.viewpunch then
                ViewPunch(swing and self.ViewPunch1 * swing.punch or self.ViewPunch1)
                self.viewpunch = nil
            end
        else
            self.Penetration = attacktype and self.PenetrationSecondary or self.PenetrationPrimary
            if swing then self.Penetration = (self.Penetration or 1) * swing.pen end
            self.PenetrationSize = attacktype and self.PenetrationSizeSecondary or self.PenetrationSizePrimary
            
            owner:EmitSound(self.AttackSwing or "weapons/knife/knife_slash1.wav",50,math.random(95,105))
            
            if owner.organism then
                owner.organism.stamina.subadd = owner.organism.stamina.subadd + (attacktype and self.StaminaSecondary or self.StaminaPrimary) * (swing and swing.stam or 1) * 0.5 * math.Clamp(vellen / 200, 1, 1.25)
            end

            if !attacktype then
                if self.CustomAttack and self:CustomAttack() then
                    self:SetInAttack(false)

                    return
                end
            else
                local kind = self.fracToss
                hg.lastThrowable = nil
                if self.CustomAttack2 and self:CustomAttack2() then
                    -- it leaves the hand, not the eyes (homigrad/sv_item_hands.lua)
                    if SERVER and kind and hg.ThrownFromHand then hg.ThrownFromHand(owner, self, hg.lastThrowable, kind) end
                    self:SetInAttack(false)

                    return
                end
            end
        end
    end
    
    self.HitEnts = self.HitEnts or {owner, ent}
    
    -- (it only reaches as far as it really does, running or not)
    local vellen = math.min(owner:GetVelocity():Length() * 0.03, 9)
    local aim = owner:GetAimVector()
    -- stumbling: the blow lands where the weapon really is, not where they look
    if ent ~= owner and hg.StumbleArm and hg.StumbleArm.On(owner) then aim = hg.StumbleArm.Turn(owner, aim:Angle(), 1.5):Forward() end
    local eyetr = hg.eyeTrace(owner, (self:GetAttackLength() + vellen), ent, aim)
    //debugoverlay.Line(eyetr.StartPos, eyetr.StartPos + eyetr.Normal * (self:GetAttackLength() + vellen), 3, color_white)
    //local ent = ents.Create("prop_physics")
    //ent:SetModel("models/props_interiors/pot01a.mdl")
    //ent:SetPos(eyetr.HitPos)
    //ent:Spawn()
    //ent:SetMoveType(MOVETYPE_NONE)
    //ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    --if self:IsEntSoft(eyetr.Entity) then return eyetr end
    
    local trace

    local amt = 6
    -- as wide as the weapon travels in one tick: nothing slips through between two of them
    local wide = (attacktype and self.AttackRads2 or self.AttackRads) or 65
    local gap = math.Clamp(wide * engine.TickInterval() / math.max((attacktype and self.Attack2TimeLength or self.AttackTimeLength) or 0.1, 0.03) / amt, 1, 3)

    for i = 0, amt do
        local normal = eyetr.Normal:Angle()

        normal:RotateAroundAxis(normal:Forward(), (attacktype and self.SwingAng2 or self.SwingAng) or -90)
        normal:RotateAroundAxis(normal:Up(), ((0.5 - inattackLength) * ((attacktype and self.AttackRads2 or self.AttackRads) or 65)))
        normal:RotateAroundAxis(normal:Up(), (i - amt * 0.5) * gap)
        
        --debugoverlay.Line(eyetr.StartPos, eyetr.StartPos + normal:Forward() * (self:GetAttackLength() + vellen), 3, color_white)

        local tr = {}

        tr.start = eyetr.StartPos
        tr.endpos = eyetr.StartPos + normal:Forward() * (attacktype and 1 or math.max(0.5, 1 - math.abs((0.5 - inattackLength) * 2))) * (self:GetAttackLength() + vellen)
        tr.filter = self.MultiDmg1 and {owner, ent} or self.HitEnts

        local size = 0.15

        tr.mins = -Vector(size, size, size)
        tr.maxs = Vector(size, size, size)

        trace = util.TraceLine(tr)

        //if SERVER then
        //    local vec = trace.Normal * math.min(self.DamagePrimary * 0.5, 20)
        //    vec[3] = 0
    //
        //    owner:SetVelocity(vec)
        //end

        if self:IsEntSoft(trace.Entity) then
			break
		end
    end

    -- a push with a blunt weapon is as wide as the weapon held across, not one line
    if attacktype and self.AttackRads2 == 0 and self.DamageType == DMG_CLUB and self.AnimList and self.AnimList["attack2"] == "Shove"
        and hg.ShoveTarget and ent == owner and not self:IsEntSoft(trace.Entity) then
        local reach = self:GetAttackLength() + vellen
        local who, pos = hg.ShoveTarget(owner, reach, 9, self.HitEnts)
        if who then
            local way = (pos - eyetr.StartPos):GetNormalized()
            local tr = util.TraceLine({ start = eyetr.StartPos, endpos = pos + way * 20, filter = self.HitEnts })
            if tr.Entity == who then trace = tr end
        end
    end

    return trace
end

local bluntDecals, bluntDecalsRand = {}, 1
for i = 1, 4 do
	local mat = "decals/zcity/blunt_impact" .. i
	table.insert(bluntDecals, mat)
	game.AddDecal("Impact.BluntAdd" .. i, mat)

	list.Add("PaintMaterials", "Impact.BluntAdd" .. i)
	bluntDecalsRand = i
end

function SWEP:PlayEffects(trace, attacktype)
    local owner = self:GetOwner()
    
    if self:IsEntSoft(trace.Entity) then
        local hitSnd = attacktype and self.Attack2HitFlesh or self.AttackHitFlesh
        if hitSnd then
            -- Emit from the victim so the sound is not lost when the impact
            -- point is inside the body or occluded by the hitbox. The shared
            -- helper also debounces the same hit against sv_meleefeedback.
            if hg.PlayFleshHitSound then
                hg.PlayFleshHitSound(trace.Entity, hitSnd, trace.HitPos, nil, self)
            elseif IsValid(trace.Entity) then
                hg.HitSound(hitSnd, trace.HitPos, 70, math.random(95, 105), 1)
            else
                sound.Play(hitSnd, trace.HitPos, 70, math.random(95, 105), 1)
            end
        end
    elseif not self.AttackHitPlayed then
        self.AttackHitPlayed = true

        owner:EmitSound(self.AttackHit, 50)

		if self.weight >= 1.4 and trace.MatType ~= MAT_GLASS and not attacktype then
			if self.DamageType ~= DMG_SLASH then
				util.Decal("Impact.BluntAdd" .. math.random(bluntDecalsRand), trace.HitPos + trace.HitNormal, trace.HitPos - trace.HitNormal, owner)
			else
				util.Decal("ManhackCut", trace.HitPos + trace.HitNormal, trace.HitPos - trace.HitNormal, owner)
			end
			owner:ScreenShake(trace.HitPos, 35, 10, 0.5, 150, false)
		end
    end
end

-- a charged thrust also bleeds more
-- swinging into it: up to half as much again, and it goes through bone sooner (organism/tier_1/sv_input.lua)
function SWEP:SwungInto(owner, attacktype)
    if not SERVER or not owner:IsPlayer() or not hg.HeavySwing then return 1 end
    local k = hg.HeavySwing.Momentum(self, owner, attacktype)
    self.hgMomentum = math.max(k, 0)
    return k >= 0 and 0.95 + 0.5 * k or 0.95 + 0.2 * k
end

function SWEP:DealMeleeDamage(ent, dmginfo)
    local bleed = self.hgSwing and self.hgSwing.bleed
    if not bleed then
        ent:TakeDamageInfo(dmginfo)
        return
    end

    local old = self.BleedMultiplier
    self.BleedMultiplier = (old or 1) * bleed
    ent:TakeDamageInfo(dmginfo)
    self.BleedMultiplier = old
end

-- A blow lands in flesh (client): the weapon bites for a moment and shudders,
-- then the swing carries on at its own speed. Heavier and charged ones bite
-- longer. Once per swing.
function SWEP:HitStop()
    local pow = math.Clamp(0.35 + (self.weight or 1) * 0.35, 0.4, 1.3)
    if self.hgSwing then pow = pow + 0.35 * (self.hgSwing.power or 1) end
    self.stopanim = 0.045 + 0.06 * pow
    self.hgStopAt, self.hgStopPow = CurTime(), pow
    util.ScreenShake(self:GetPos(), 1 + 3 * pow, 25, 0.12 + 0.12 * pow, 60)
end

-- the shudder of the weapon in the hands after it struck something
function SWEP:HitStopPose(pos, ang)
    local at = self.hgStopAt
    if !at then return pos, ang end
    local t = CurTime() - at
    if t > 0.45 or t < -0.5 then self.hgStopAt = nil return pos, ang end
    -- the blow is predicted: it can lie a moment ahead of the picture
    if t < 0 then return pos, ang end

    local k = self.hgStopPow * math.exp(-t * 11)
    pos = pos - ang:Forward() * (0.55 * k * math.exp(-t * 6)) + ang:Up() * (math.sin(t * 95) * 0.14 * k)
    ang:RotateAroundAxis(ang:Right(), math.sin(t * 80) * 2.2 * k)
    ang:RotateAroundAxis(ang:Up(), math.sin(t * 62 + 0.6) * 1.3 * k)
    return pos, ang
end

function SWEP:BreakGlass(ent)
	if not IsValid(ent) then return end
    if string.find(ent:GetClass(),"break") and ent:GetBrushSurfaces()[1] and string.find(ent:GetBrushSurfaces()[1]:GetMaterial():GetName(),"glass") then
        //ent:EmitSound("physics/glass/glass_sheet_impact_hard"..math.random(3)..".wav")
        
        if math.random(1, 4) == 4 and ent:Health() < 250 then
            //ent:Fire("Break")
        end
        
        return true
    else
        return false
    end
end

function SWEP:BehindAttack(ent)
    local owner = self:GetOwner()

    return self:IsEntSoft(ent) and ent:IsPlayer() and IsValid(owner) and (owner:GetAimVector():Dot(ent:GetAimVector()) > math.cos(math.rad(45)))
end

function SWEP:PunchPlayer(ent, attacktype, trnormal, dmg)
    if ent:IsPlayer() or ent:IsRagdoll() then 
        local ply = hg.RagdollOwner(ent) or ent

        if ply:IsPlayer() then
            local normal = Angle(0,0,0)
            normal:RotateAroundAxis(normal:Forward(),-((attacktype and self.SwingAng2 or self.SwingAng) or -90))
            normal:RotateAroundAxis(normal:Up(),-((attacktype and self.AttackRads2 or self.AttackRads) or 65))

            local dot = ply:GetAimVector():Dot(trnormal)
            
            local angrand = AngleRand(-5, 5)

            ply:ViewPunch((normal * -dot) * dmg / 30)
			if ply:OnGround() or ply.organism.superfighter then
           		ply:SetVelocity((trnormal:Angle() + normal):Forward() * -5 * dmg + trnormal * dmg * 10)
			end
        end
    end
end

SWEP.MinSensivity = 0.35

function SWEP:AlreadyHit(ent, trace, dmg)
    local ply = hg.RagdollOwner(ent)

    if IsValid(ply) and self.HitEnts[#self.HitEnts] == ply then
        return true
    else
        return false
    end
end

function SWEP:BlockingLogic(ent, mul, attacktype, trace)
    local ent = hg.RagdollOwner(ent) or ent
	local owner = self:GetOwner()

    -- blades that cut through several ticks of one swing: the guard counts for all of them
    local done = self.hgBlockDone
    if done and done.swing == self.HitEnts and done.ent == ent then return done.mul end

	if ent:IsPlayer() and ((istable(self.HitEnts) and !table.HasValue(self.HitEnts, ent)) or owner:IsNPC()) then
        local wep = ent:GetActiveWeapon()

        local pos, aimvec = hg.eye(ent)
        local pos2, aimvec2 = hg.eye(owner)

		if owner:IsNPC() then
			pos, aimvec, aimvec2 = owner:EyePos(), owner:GetAimVector(), owner:GetAimVector()
		end

        if not aimvec or not aimvec2 then return 1 end
        if not IsValid(wep) then return 1 end

        local hitPos = (trace and trace.HitPos) or ent:EyePos()
        local dist, posHit, distLine = util.DistanceToLine(pos + aimvec * 100, pos, hitPos)

        //print(dist, distLine)

        local MC = hg.MeleeCombat
        if not (SERVER and MC and MC.ResolveBlock) then return 1 end

        -- both swinging into each other: the weapons clash and nobody gets hurt
        if MC.TryClash(owner, self, ent, wep, hitPos) then
            return 0
        end

        -- the hit has to come in where the guard is (in front of the blocker's view)
        if wep.GetBlocking and wep:GetBlocking() and wep.GetStartedBlocking and dist < 10 then
            -- timed block: parry (perfect, no damage), strong or weak. Effects, sounds,
            -- stamina and the attacker's stagger are handled in melee_combat/sv_melee_combat.lua
            local blockMul = MC.ResolveBlock(owner, self, ent, wep, hitPos, {mul = mul, attacktype = attacktype})
            self.hgBlockDone = self.HitEnts and {swing = self.HitEnts, ent = ent, mul = blockMul} or nil
            return blockMul
        end
    end

    return 1
end

local matBlood = Material("zbattle/blood")
SWEP.blockSound = nil
SWEP.ShouldAttackOnce = true

function SWEP:IsClient()
	return CLIENT and self:GetOwner() == LocalPlayer()
end

function SWEP:AddDecal()
    -- Weapon-material blood decals were the source of melee weapons turning
    -- into black silhouettes after a hit. Keep the weapon's original texture;
    -- blood still gets on the world/floor through the blood-particle decals.
    return
end

local hg_nomeleestop

if CLIENT then
    hg_nomeleestop = ConVarExists("hg_nomeleestop") and GetConVar("hg_nomeleestop") or CreateConVar("hg_nomeleestop", 0, FCVAR_ARCHIVE, "Toggle melee stop-on-hit animation feature", 0, 1)
end

function SWEP:CustomThink()
    local owner = self:GetOwner()
    local actwep = owner.GetActiveWeapon and owner:GetActiveWeapon()

	if SERVER and not owner:IsNPC() and owner.organism and (not owner.organism.canmove or ((owner.organism.stun - CurTime()) > 0) or (owner.organism.larm == 1 and owner.organism.rarm == 1)) and IsValid(actwep) and self == actwep then
		self:RemoveFake()
		
		hg.drop(owner)

		return
	end

    if self.CanSuicide and hg.KeyDown(owner, IN_ATTACK) and owner.suiciding and !self.SuicideStart then
        self.SuicideStart = CurTime()

        if SERVER then
            if self.SuicideFunc then
                self:SuicideFunc()
            else
                -- when the blade goes across, not when the button goes down
                self.hgCutAt = CurTime() + self:CutTime() * 0.4
            end
        end
    end

    if SERVER and self.hgCutAt and self.hgCutAt <= CurTime() then
        local late = CurTime() - self.hgCutAt > 0.3 -- put away half way through
        self.hgCutAt = nil
        if not late and self.SuicideStart and owner:Alive() then self:OwnThroatCut(owner) end
    end

    if self.SuicideStart and self.SuicideStart + self:CutTime() < CurTime() then
        owner.suiciding = false
        self.cutthroat = CurTime()
        self.SuicideStart = nil
    end

    self:SetHold(owner.suiciding and self.SuicideHoldType or self.HoldType)

    if hg.MeleeCharge then hg.MeleeCharge.Think(self, owner) end

    if SERVER and owner.organism and owner.organism.rarmamputated then
        self:RemoveFake()
		
		hg.drop(owner)

        return
    end

    if owner.organism and owner.organism.larmamputated and self.TwoHanded then return end

    self:ThinkAdd()
    
    if CLIENT and owner ~= lply then return end

    //if SERVER then
        local oldblocking = self:GetBlocking()
        local blockPressTime = owner:IsPlayer() and hg.MeleeCombat and hg.MeleeCombat.TrackBlockPress and hg.MeleeCombat.TrackBlockPress(self, hg.KeyDown(owner, IN_ATTACK2))
        local blocking =((CurTime() - self:GetStartedBlocking()) > 1 or oldblocking) and owner.organism and owner.organism.stamina[1] > 90 and !self:GetInAttack() and (self:GetAttackTime() - CurTime() - 0) < 0 and ((self:GetLastBlocked() + 3) < CurTime()) and self:CanBlock() and not (hg.Dual and owner:IsPlayer() and hg.Dual.Left(owner)) and hg.KeyDown(owner, IN_ATTACK2) and not (IsValid(owner.FakeRagdoll) and hg.KeyDown(owner, IN_DUCK))
        --if self:CutDuct() then return end
        self:SetBlocking(blocking)
        
        if self:GetBlocking() and !oldblocking then
            -- only a guard raised right after pressing block is timed (parry / strong block);
            -- one that comes back up on its own while block is held counts as a held (weak) guard
            if hg.MeleeCombat and hg.MeleeCombat.MarkGuardRaised then
                hg.MeleeCombat.MarkGuardRaised(self, blockPressTime)
            else
                self:SetStartedBlocking(CurTime())
            end
        end
    //end

	if self:GetBlocking() then
		if not self.blockSound then
			sound.Play("pwb2/weapons/matebahomeprotection/mateba_cloth.wav", self:GetPos(), 65)
			self.blockSound = true
		end
	else
		if self.blockSound then
			sound.Play("pwb2/weapons/mac11/draw.wav", self:GetPos(), 55)
		end
		self.blockSound = nil
	end

    if self:GetInAttack() then
        local inattack1 = math.max(self:GetLastAttack() - CurTime(), 0) / self.AttackTime
        local inattack2 = math.max(self:GetLastAttack() - CurTime(), 0) / self.Attack2Time

        local inattackL1 = math.max(self:GetAttackTime() - CurTime(), 0) / self.AttackTimeLength
        local inattackL2 = math.max(self:GetAttackTime() - CurTime(), 0) / self.Attack2TimeLength
        
        local ent = hg.GetCurrentCharacter(owner)
        local vellen = ent:GetVelocity():Length()

        local mul = self:MultiplyDMG(owner, ent, vellen, 1)
        
        if self:GetAttackType() == 1 and inattack1 == 0 then
            owner:LagCompensation(true)
            
            local trace = self:Attack(owner, ent, vellen, false, inattackL1)

            owner:LagCompensation(false)

            if SERVER and (owner:OnGround() or owner.organism.superfighter) then -- ÐÇð░ð¢ð▒ÐâÐüÐé ð┤ð╗ÐÅ ÐüÐâð┐ðÁÐÇð▒ð¥ð╣Ðåð¥ð▓
                local vec = owner:GetAimVector() * math.min(self.DamagePrimary * 0.5, 20)
                vec[3] = 0

                owner:SetVelocity(vec)
            end

            if !trace then return end

            local ent = trace.Entity

            local shouldhit = (IsValid(ent) or ent:IsWorld())

            local dmg = math.random(self.DamagePrimary - 3, self.DamagePrimary + 3) * self:SwungInto(owner, false)
            if self.hgSwing then dmg = dmg * self.hgSwing.dmg end

            local soft = self:IsEntSoft(ent)
            if !shouldhit then
                goto meleeskip1
            end

            --self:SetInAttack(false)
            if SERVER and soft and self.HitEnts[#self.HitEnts] ~= ent then
                self:AddDecal()
            end

			-- The weight check used to be here, but the base default is exactly 0.4
			-- and the test was > 0.4, so the default knife never got a stop animation.
			-- what the weapon does on screen: melee_combat/sh_melee_hit.lua
			if CLIENT and IsFirstTimePredicted() then hg.MeleeHit.Struck(self, soft, 1) end

            if CLIENT then goto meleeskip1 end

            ent:PrecacheGibs()

            mul = mul * (self:BehindAttack(ent) and 2 or 1)
            mul = mul * self:BlockingLogic(ent, mul, false, trace)

            -- parried or clashed: the hit never landed (no flesh sound, blood or damage)
            if mul <= 0 then
                goto meleeskip1
            end

            dmg = dmg * mul

            if self:AlreadyHit(ent, trace) then
                goto meleeskip1
            end
            
            if self.HitEnts[#self.HitEnts] ~= ent then
                self:PlayEffects(trace, false)
            end
            
            if self.MultiDmg1 or (self.HitEnts[#self.HitEnts] ~= ent) then
                //if self:BreakGlass(ent) then
                    //goto meleeskip1
                //end

                if self.MultiDmg1 or not self:IsEntSoft(ent) then
                    dmg = dmg / (self.AttackRads * self.AttackTimeLength)
                else
                    dmg = dmg / 1.5
                end

                hg.AddForceRag(ent, hg.HitPhysBone(ent, trace.HitPos, trace.HitGroup) or trace.PhysicsBone or 0, trace.Normal * math.min(dmg, 25) * 400, 0.5)
                                
                local dmginfo = DamageInfo()

                dmginfo:SetAttacker(owner)
                dmginfo:SetInflictor(self)
                dmginfo:SetDamage(dmg)
                dmginfo:SetDamageForce(trace.Normal * dmg)
                dmginfo:SetDamageType(ent:GetClass() == "func_breakable_surf" and DMG_SLASH or self.DamageType)
                dmginfo:SetDamagePosition(trace.HitPos)
                
                self.slash = self.MultiDmg1 or (self.HeavyGeo and self.HeavyGeo.sword and self:GetSwingDir() ~= 6) or nil
                self:DealMeleeDamage(ent, dmginfo)
                self.attackedOnce = true
                self.slash = nil

                if SERVER and hg.TryStickMelee and not (hg.Dual and hg.Dual.IsBlades(self) and self.hgSwingLeft) then
                    local stickOK, stickErr = pcall(hg.TryStickMelee, owner, ent, self, trace, false, dmg)
                    if not stickOK then ErrorNoHalt("[stuck melee] " .. tostring(stickErr) .. "\n") end
                end

                self:PunchPlayer(ent, false, trace.Normal, dmg)

                -- melee impact feedback: blood, crunch sounds, stagger, knockdown
                if hg.MeleeImpactFeedback then
                    hg.MeleeImpactFeedback(owner, ent, trace.HitPos, trace.Normal, dmg, self.DamageType, self.weight, trace)
                end

                local phys = ent:GetPhysicsObjectNum(hg.HitPhysBone(ent, trace.HitPos, trace.HitGroup) or trace.PhysicsBone or 0)

                if IsValid(phys) then
                    phys:ApplyForceOffset(trace.Normal * math.min(dmg, 25) * 400, trace.HitPos)
                end

                self:PrimaryAttackAdd(ent, trace)
            end

            ::meleeskip1::
            
            if not ent:IsWorld() and self:IsEntSoft(ent) then
                self.HitEnts[#self.HitEnts + 1] = ent
            end

            self.FirstAttackTick = true

            if inattackL1 == 0 then
                self:SetInAttack(false)
                self.HitEnts = nil
                self.FirstAttackTick = false
                self.AttackHitPlayed = false
            end
        elseif self:GetAttackType() == 2 and inattack2 == 0 then
            owner:LagCompensation(true)
            
            local trace = self:Attack(owner, ent, vellen, true, inattackL2)

            owner:LagCompensation(false)

            if !trace then return end

            local ent = trace.Entity

            local shouldhit = (IsValid(ent) or ent:IsWorld())

            local dmg = math.random(self.DamageSecondary - 3, self.DamageSecondary + 3) * self:SwungInto(owner, true)
            if self.hgSwing then dmg = dmg * self.hgSwing.dmg end

            if !shouldhit then
                goto meleeskip2
            end

            if SERVER and self:IsEntSoft(ent) and self.DamageType == DMG_SLASH and self.HitEnts[#self.HitEnts] ~= ent then
                self:AddDecal()
            end

            if CLIENT then
                if IsFirstTimePredicted() then hg.MeleeHit.Struck(self, self:IsEntSoft(ent), 2) end
                goto meleeskip2
            end

            ent:PrecacheGibs()

            if SERVER then -- ÐÇð░ð¢ð▒ÐâÐüÐé ð┤ð╗ÐÅ ÐüÐâð┐ðÁÐÇð▒ð¥ð╣Ðåð¥ð▓ and (ent:OnGround() or ent.organism and ent.organism.superfighter)
                local vec = trace.Normal * math.min(self.DamageSecondary  * 0.5, 20)
                vec[3] = 0
                
                ent:SetVelocity(vec)
            end

            mul = mul * (self:BehindAttack(ent) and 2 or 1)
            mul = mul * self:BlockingLogic(ent, mul, true, trace)

            -- parried or clashed: the hit never landed (no flesh sound, blood or damage)
            if mul <= 0 then
                goto meleeskip2
            end

            dmg = dmg * mul

            if self:AlreadyHit(ent, trace) then
                goto meleeskip2
            end

            if self.HitEnts[#self.HitEnts] ~= ent then
                self:PlayEffects(trace, true)
            end

            if self.MultiDmg2 or (self.HitEnts[#self.HitEnts] ~= ent) then
                //if self:BreakGlass(ent) then
                    //goto meleeskip2
                //end

                if self.MultiDmg2 or not self:IsEntSoft(ent) then
                    dmg = dmg / math.max(1,self.AttackRads2 * self.Attack2TimeLength)
                end

                hg.AddForceRag(ent, hg.HitPhysBone(ent, trace.HitPos, trace.HitGroup) or trace.PhysicsBone or 0, trace.Normal * math.min(dmg, 25) * 400, 0.5)

                local dmginfo = DamageInfo()

                dmginfo:SetAttacker(owner)
                dmginfo:SetInflictor(self)
                dmginfo:SetDamage(dmg)
                dmginfo:SetDamageForce(trace.Normal * dmg)
                dmginfo:SetDamageType(ent:GetClass() == "func_breakable_surf" and DMG_SLASH or self.DamageType)
                dmginfo:SetDamagePosition(trace.HitPos)

                self.slash = self.MultiDmg2
                --print(dmg)
                self:DealMeleeDamage(ent, dmginfo)
                self.attackedOnce = true
                self.slash = nil

                if SERVER and hg.TryStickMelee and not (hg.Dual and hg.Dual.IsBlades(self) and self.hgSwingLeft) then
                    local stickOK, stickErr = pcall(hg.TryStickMelee, owner, ent, self, trace, true, dmg)
                    if not stickOK then ErrorNoHalt("[stuck melee] " .. tostring(stickErr) .. "\n") end
                end

                local phys = ent:GetPhysicsObjectNum(hg.HitPhysBone(ent, trace.HitPos, trace.HitGroup) or trace.PhysicsBone or 0)

                self:PunchPlayer(ent, true, trace.Normal, dmg)

                -- a push with the weapon takes somebody who stumbles off their feet
                if SERVER and hg.ShoveStumbler and self.DamageType == DMG_CLUB and self.AnimList and self.AnimList["attack2"] == "Shove" and ent:IsRagdoll() then
                    local victim = hg.RagdollOwner(ent)
                    if IsValid(victim) then hg.ShoveStumbler(victim, trace.Normal, 50, owner) end
                end

                -- melee impact feedback: blood, crunch sounds, stagger, knockdown
                if hg.MeleeImpactFeedback then
                    hg.MeleeImpactFeedback(owner, ent, trace.HitPos, trace.Normal, dmg, self.DamageType, self.weight, trace)
                end

                if IsValid(phys) then
                    phys:ApplyForceOffset(trace.Normal * math.min(dmg, 25) * 400, trace.HitPos)
                end

                self:SecondaryAttackAdd(ent, trace)
            end

            ::meleeskip2::

            if not ent:IsWorld() and self:IsEntSoft(ent) then
                self.HitEnts[#self.HitEnts + 1] = ent
            end

            self.FirstAttackTick = true

            if inattackL2 == 0 then
                self:SetInAttack(false)
                self.HitEnts = nil
                self.FirstAttackTick = false
                self.AttackHitPlayed = false
            end
        end
    else
        self.attackedOnce = nil
    end

end

function SWEP:PrimaryAttackAdd(ent)
end

function SWEP:SecondaryAttackAdd(ent)
end

SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.1

SWEP.AttackRads = 45
SWEP.AttackRads2 = 65

SWEP.SwingAng = -90
SWEP.SwingAng2 = 0

-- how long the cut takes, from setting the edge to letting go
function SWEP:CutTime()
    return math.max(self.SuicideTime or 0.5, 0.62)
end

function SWEP:OwnThroatCut(owner)
    if not owner.organism or not IsValid(hg.GetCurrentCharacter(owner)) then return end
    local dmgInfo = DamageInfo()
    dmgInfo:SetDamageType(DMG_SLASH)

    local org = owner.organism
    local ent = hg.GetCurrentCharacter(owner)
    
    local ang = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_Neck1")):GetAngles()
    local _, ang = LocalToWorld(vector_origin, Angle(0, -60, 0), vector_origin, ang)
    
    hg.organism.input_list["arteria"](org, 0, 5, dmgInfo, nil, -ang:Forward())
    
    for i = 1, 5 do
        hg.organism.AddWoundManual(owner, 50, VectorRand(-2, 2), ang, "ValveBiped.Bip01_Neck1", CurTime() + math.Rand(0, 2))
    end

    -- the generic line about a bleeding neck does not belong here (sh_neck_slash.lua)
    owner.msgs = owner.msgs or {}
    owner.msgs["arteria"] = true

    owner:AddNaturalAdrenaline(math.max(2 - org.adrenaline, 0))
    org.fear = math.max(org.fear, 1)

    --timer.Simple(0, function()
    --    hg.organism.Vomit(owner, "player/flesh/flesh_bullet_impact_03.wav")
    --end)
    hook.Run("HomigradDamage", owner, dmgInfo, HITGROUP_HEAD, hg.GetCurrentCharacter(org.owner), 15)
    owner:EmitSound(self.SuicideSound or self.Attack2HitFlesh, 50)
    
    --timer.Simple(0.05, function()
    --    owner:ViewPunch(self.SuicidePunchAng or Angle(5, 10, 0))
    --end)
end

function SWEP:PrimaryAttack()
    if not game.SinglePlayer() and not IsFirstTimePredicted() then return end
    local ply = self:GetOwner()
    if hg.HammerKnife and hg.HammerKnife.Input(self) then return end

    -- LMB+RMB throw: route through the exact secondary-attack path the
    -- hatchet uses, so the attack2 wind-up animation and gesture play before
    -- the weapon leaves the hand.
    -- a blade in each hand: every arm has its own button (homigrad/sh_dual_wield.lua)
    if hg.Dual then hg.Dual.Swing(self) end
    if IsValid(ply) and self.IsThrowableWeapon and self:IsThrowableWeapon() and not self.hgDualBlade
        and not (hg.Dual and hg.Dual.IsBlades(self))
        and hg.KeyDown(ply, IN_ATTACK2) then
        -- Do not restart the wind-up while a forced throw is already queued.
        if self.hgThrowForceUntil and self.hgThrowForceUntil > CurTime() then return end
        self:SecondaryAttack(true, true)
        return
    end

    -- winding up a charged attack: the swing comes when LMB is let go
    local charge = hg.MeleeCharge
    if charge and charge.Busy(self) then return end

    -- While faked and holding Ctrl the weapon must stay in hand, but cannot swing.
    if IsValid(ply.FakeRagdoll) and hg.KeyDown(ply, IN_DUCK) and not (hg.StumbleArm and hg.StumbleArm.On(ply)) then return end

    if self.cutthroat and self.cutthroat + 1 > CurTime() then return end
    if self.CanSuicide and ply.suiciding then return end

    if ply.organism and ply.organism.larmamputated and self.TwoHanded then return end
    if hg.HeadStops and hg.HeadStops(ply, self) then return end
    if (!hg.KeyDown(self:GetOwner(), IN_ATTACK2) or hg.Dual and hg.Dual.IsBlades(self)) and not self:CanPrimaryAttack() then return end
    
    if self:GetLastBlocked() + 1 > CurTime() then
        //return
    end

    if self:GetBlocking() then
        -- (a sword thrusts out of its guard: melee_combat/sh_heavy_swing.lua)
        if self.HeavyGeo and self.HeavyGeo.sword then
            if (self:GetLastAttack() + self:GetAttackWait()) > CurTime() then return end
            self:SetBlocking(false)
        else
            self:SecondaryAttack(true)

            return
        end
    end
    
    local ply = self:GetOwner()
    local ent = hg.GetCurrentCharacter(ply)

    if !self:InUse() then return end
    if (self:GetLastAttack() + self:GetAttackWait()) > CurTime() then return end
    if self.lastattack and (self.lastattack + self.attackwait) > CurTime() then return end

    if charge and charge.Begin(self, ply, 1) then return end

    local mul = 1 / math.Clamp((180 - self:GetOwner().organism.stamina[1]) / 90, 1, 2)
    local swing = charge and charge.Swing(self, 1) -- timing of a charged swing, nil for a normal one
    if hg.HeavySwing then
        hg.HeavySwing.Knife(self, false, swing ~= nil)
        hg.HeavySwing.Clip(self, swing ~= nil)
    end
    local attackTime = swing and swing.time or self.AttackTime

    self.HitEnts = nil
    self.FirstAttackTick = false
    self.AttackHitPlayed = false
    self.HitWorld = false
    self:PlayAnim("attack", (swing and swing.anim or self.AnimTime1) / mul,false,nil,false,false, swing and swing.seq, swing and swing.from)
    self:SetAttackType(1)
    self:SetLastAttack(CurTime() + attackTime / mul)
    self:SetAttackTime(self:GetLastAttack() + (self.AttackTimeLength / mul))
    self:SetAttackLength(self.AttackLen1)
    self:SetAttackWait((swing and swing.wait or self.WaitTime1) / mul)
    self:SetInAttack(true)
    self.lastattack = CurTime() + (swing and swing.time or self.Attack2Time) / mul
    self.attackwait = (swing and swing.wait or self.WaitTime2) / mul
    if CLIENT and not self:IsLocal() and ply.AnimRestartGesture then
        self:GetOwner():AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM, true)
    end

    self.viewpunch = true
end

function SWEP:CutDuct()
    if self.DamageType ~= DMG_SLASH or CLIENT then return end
    
    local ent = hg.eyeTrace(self:GetOwner()).Entity
    
    if IsValid(ent) then
        if hgIsDoor(ent) and ent.LockedDoor then
            ent.LockedDoor = ent.LockedDoor - FrameTime() * 10
            
            if (ent.SoundTime or 0) < CurTime() then
                ent.SoundTime = CurTime() + 5

                self:GetOwner():EmitSound("tapetear.mp3",65)
                self:PlayAnim("duct_cut",5)
            end

            if ent.LockedDoor <= 0 then
                if !ent.LockedDoorNail and !ent.LockedDoorMap then ent:Fire("unlock", "", 0) end
                ent.LockedDoor = nil
            end
            
            return true
        end

        if ent.DuctTape and next(ent.DuctTape) then
            if (ent.SoundTime or 0) < CurTime() then
                ent.SoundTime = CurTime() + 5

                self:GetOwner():EmitSound("tapetear.mp3",65)
                self:PlayAnim("duct_cut",5)
            end
            
            local key = next(ent.DuctTape)
            local duct = ent.DuctTape[key]
            
            duct[2] = duct[2] - FrameTime()
            
            if duct[2] <= 0 then
                if IsValid(duct[1]) then
                    duct[1]:Remove()
                    duct[1] = nil
                end
                
                ent.DuctTape[key] = nil
            end

            return true
        end
    end
end

function SWEP:CanBlock()
    return true
end

-- Compatibility wrapper used by the knife variants when slash mode is
-- triggered from CanPrimaryAttack. SecondaryAttack(true) is the normal
-- override path; calling SecondaryAttack() without it is blocked by the
-- block/secondary checks.
function SWEP:DoSecondaryAttack()
    return self:SecondaryAttack(true)
end

function SWEP:SecondaryAttack(override, forceThrow)
    local ply = self:GetOwner()
    if ply.organism and ply.organism.larmamputated and self.TwoHanded then return end

    -- While faked and holding Ctrl the weapon must stay in hand, but cannot block.
    if IsValid(ply.FakeRagdoll) and hg.KeyDown(ply, IN_DUCK) and not (hg.StumbleArm and hg.StumbleArm.On(ply)) then return end

    if not forceThrow and self:CutDuct() then
        return
    end

    if not override and hg.Dual and hg.Dual.Swing(self, true) then return end

    if self:CanBlock() and not override then
        return 
    end

    if not forceThrow and self:GetLastBlocked() + 1 > CurTime() then
        return
    end

    if not forceThrow and not self:CanSecondaryAttack() then
        
        return
    end
    
    if not game.SinglePlayer() and not IsFirstTimePredicted() then return end

    local ent = hg.GetCurrentCharacter(ply)

    if !self:InUse() then return end
    if (hg.KeyDown(ply, IN_USE) and not IsValid(ply.FakeRagdoll)) then return end
    if not forceThrow then
        if (self:GetLastAttack() + self:GetAttackWait()) > CurTime() then return end
        if self.lastattack and (self.lastattack + self.attackwait) > CurTime() then return end
    end

    -- slash mode of the knives (LMB, see CanPrimaryAttack) charges like a stab
    local charge = hg.MeleeCharge
    if charge and self.allowsec and not forceThrow and charge.Begin(self, ply, 2) then return end
    if charge and self.hgCharge then
        -- a throw or shove out of a wind-up takes over
        charge.Clear(self)
        self.hgChargeLock = hg.KeyDown(ply, IN_ATTACK) or nil
    end
    local swing = charge and charge.Swing(self, 2)
    if self.allowsec and not forceThrow and hg.HeavySwing then hg.HeavySwing.Knife(self, true, swing ~= nil) end

    local mul = 1 / math.Clamp((180 - ply.organism.stamina[1]) / 90, 1, 2)
    local windup = swing and swing.time or tonumber(self.Attack2Time) or 0.3
    local attackWindow = tonumber(self.Attack2TimeLength) or 0.1
    -- (ArmThrow: the things that lie about, weapon_hg_prop.lua)
    local hatchetThrowAnim = forceThrow or self.ArmThrow or HATCHET_THROW_ANIM[self:GetClass()] == true
    -- Always-throw weapons (hatchet/tomahawk/spears/bottles/...) throw on
    -- attack2; the melee-throwable knives/pipes need LMB held with it.
    -- forceThrow is the traitor knife slash mode, never a throw.
    local throwing = not forceThrow and (
        hatchetThrowAnim
        or (self:IsThrowableWeapon()
            and (IsValid(ply) and ply.KeyDown and ply:KeyDown(IN_ATTACK) or false))
    ) and true or false
    if forceThrow then
        -- The hatchet's 0.4s wind-up is why its throw animation is readable.
        -- Forced throws get a comparable minimum instead of blinking out.
        windup = math.max(windup, 0.42)
        self.hgThrowForceUntil = CurTime() + windup + attackWindow + 0.5
    end
    -- standing, the arm itself throws it, each time a little different (homigrad/sv_item_hands.lua)
    local mayArm = forceThrow or self.ArmThrow or HATCHET_THROW_ANIM[self:GetClass()] == true
    local armThrow = mayArm and hg.TossFrom and not IsValid(ply.FakeRagdoll) and not ply:InVehicle()
    if CLIENT and mayArm and hg.ItemMoves and not IsValid(ply.FakeRagdoll) and not ply:InVehicle() then armThrow = true end
    if armThrow then
        windup = self.HoldToThrow and hg.ItemMoves.WINDUP_BOTH or hg.ItemMoves.WINDUP
        if not forceThrow then self.fracThrownAt = CurTime() end
        if SERVER then hg.WeaponToss(ply, self, mul) end
    end
    local mainThrow = not forceThrow and (self.ArmThrow or MAIN_NATIVE_THROW[self:GetClass()] == true)
    self.hgThrowWindup = (throwing and not mainThrow) and true or nil

    self.HitEnts = nil
    self.FirstAttackTick = false
    self.AttackHitPlayed = false
    self.HitWorld = false
    local throwForceSeq = (hatchetThrowAnim and not mainThrow) and "Attack_Quick" or nil
    local clip = swing and swing.anim or self.AnimTime2 or 0.6
    -- the arm is on its way forward, not yet all the way there, when the weapon leaves
    -- the hand: that is 25% into the clip
    if forceThrow and throwForceSeq then clip = windup / 0.25 end
    if not armThrow then
        self:PlayAnim("attack2", clip / mul, false, nil, false, false, throwForceSeq, swing and swing.from)
    end
    self.hgThrowWindup = nil
    self:SetAttackType(2)
    self:SetLastAttack(CurTime() + windup / mul)
    self:SetAttackTime(self:GetLastAttack() + (attackWindow / mul) )
    self:SetAttackLength(self.AttackLen2 or 30)
    self:SetAttackWait((swing and swing.wait or self.WaitTime2 or 0.5) / mul)
    self:SetInAttack(true)
    self.lastattack = CurTime() + windup / mul
    self.attackwait = (swing and swing.wait or self.WaitTime2 or 0.5) / mul

    if CLIENT and ply.AnimRestartGesture and not armThrow then
        if mainThrow then
            if not self:IsLocal() then
                ply:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM, true)
            end
        elseif throwing then
            ply:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_GRENADE, true)
        elseif hatchetThrowAnim or not self:IsLocal() then
            ply:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM, true)
        end
    end

    self.viewpunch = true
end

function SWEP:InitAdd()
end

if CLIENT then
	SWEP.HowToUseInstructions = "<font=ZCity_Tiny>"..string.upper( (input.LookupBinding("+use") or "BIND YOUR +USE KEY PLEASE. WRITE \"bind e +use\" IN CONSOLE FOR THE LOVE OF GOD") ).." to pickup</font>"
end

local util = util
function SWEP:Initialize()
    -- If the authored w_ model was never packed, point WorldModel at a model
    -- that exists. Dropped weapon entities render WorldModel directly, so a
    -- missing path here is what made them appear solid white.
    if self.WorldModel and not file.Exists(self.WorldModel, "GAME") then
        self.WorldModel = self:ResolveWorldModel(true)
    end

    self.attackanim = 0
    self.sprintanim = 0
    self.animtime = 0
    self.animspeed = 1
    self.reverseanim = false
    self:PlayAnim("idle",10,true)

	if CLIENT then
		self.HudHintMarkup = markup.Parse("<font=ZCity_Tiny>".. self.PrintName .."</font>\n<font=ZCity_SuperTiny><colour=125,125,125>".. self.HowToUseInstructions .."</colour></font>",450)
	end

    if self:GetClass() == "weapon_melee" then
        self.ImmobilizationMul = 2
        self.StaminaMul = 0.5
        self.BreakBoneMul = 0.5
        self.ShockMultiplier = 0.5
        self.PainMultiplier = 2

        self.CanSuicide = true

        function self:Reload()
            if SERVER then
                if self:GetOwner():KeyPressed(IN_ATTACK) then
                    self:SetNetVar("mode", not self:GetNetVar("mode"))
                    self:GetOwner():ChatPrint("Changed mode to "..(self:GetNetVar("mode") and "slash." or "stab."))
                    --self.Swing = self:GetNetVar("mode")
                    --self.UpSwing = not self:GetNetVar("mode")
                end
            end
        end

        function self:CustomBlockAnim(addPosLerp, addAngLerp)
            addPosLerp.z = addPosLerp.z + (self:GetBlocking() and 5 or 0)
            addPosLerp.x = addPosLerp.x + (self:GetBlocking() and 2 or 0)
            addPosLerp.y = addPosLerp.y + (self:GetBlocking() and -18 or 0)
            addAngLerp.r = addAngLerp.r + (self:GetBlocking() and 20 or 0)
            addAngLerp.y = addAngLerp.y + (self:GetBlocking() and 60 or 0)
            
            return true
        end

        function self:CanPrimaryAttack()
            if hg.KeyDown(self:GetOwner(), IN_RELOAD) then return end
            if not self:GetNetVar("mode") then
                return true
            else
                self.allowsec = true
                self:SecondaryAttack(true)
                self.allowsec = nil
                return false
            end
        end
        
        function self:CanSecondaryAttack()
            return self.allowsec and true or false
        end
    end

    self:SetAttackLength(60)
    self:SetAttackWait(0)
    if self.modelscale then
        self:SetModelScale(self.modelscale)
        self:Activate()
    end
    self:SetHold(self.HoldType)
    
    util.PrecacheSound(self.AttackSwing)
    util.PrecacheSound(self.AttackHit)
    util.PrecacheSound(self.Attack2Hit)
    util.PrecacheSound(self.AttackHitFlesh)
    util.PrecacheSound(self.Attack2HitFlesh)
    util.PrecacheSound(self.DeploySnd)

    self:InitAdd()
end

function SWEP:IsLocal()
	if SERVER then return end
	return not ((self:GetOwner() ~= lply) or (lply ~= GetViewEntity()))
end

SWEP.tries = 10

if SERVER then
    util.AddNetworkString("melee_attack")
    util.AddNetworkString("hg_melee_throw_anim")
elseif CLIENT then
    net.Receive("hg_melee_throw_anim",function()
        local ply = net.ReadEntity()
        if IsValid(ply) and ply.AnimRestartGesture then
            -- Overhand throw gesture: reads as a throw for every thrown weapon
            -- instead of the two-handed slam.
            ply:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_GRENADE, true)
        end
    end)

    net.Receive("melee_attack",function()
        local tbl = net.ReadTable()
        local ent = net.ReadEntity()
        local sendtoclient = net.ReadBool()

        if ent.IsLocal and !ent:IsLocal() then
            if IsValid(ent) and ent.PlayAnim then
                ent:PlayAnim(tbl.anim,tbl.time,tbl.cycling,tbl.callback,tbl.reverse,nil,tbl.forceSeq,tbl.from)
                
                if (tbl.anim == "attack" or tbl.anim == "attack2") and ent:GetOwner().AnimRestartGesture and IsValid(ent:GetOwner()) and not ent:GetOwner():IsWorld() then
                    local throwAct = tbl.throw
                        and ACT_HL2MP_GESTURE_RANGE_ATTACK_GRENADE
                        or ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM
                    ent:GetOwner():AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, throwAct, true)
                end
            end
        end
    end)
end

-- fromCycle: start that far into the sequence (time stays the length of the whole sequence)
function SWEP:PlayAnim(anim, time, cycling, callback, reverse, sendtoclient, forceSeq, fromCycle)
    if SERVER then
        sendtoclient = sendtoclient or false
        net.Start("melee_attack")
            local netTbl = {
                anim = anim,
                time = time,
                cycling = cycling,
                callback = callback,
                reverse = reverse,
                forceSeq = forceSeq,
                from = fromCycle,
                throw = self.hgThrowWindup and true or nil,
            }
            net.WriteTable(netTbl) 
            net.WriteEntity(self)
            net.WriteBool(sendtoclient)
        net.SendPVS(self:GetPos())
    return end
    if not IsValid(self:GetWM()) or not IsValid(self:GetOwner()) or self:GetOwner():GetActiveWeapon() ~= self then
		self.tries = self.tries - 1
		if self.tries > 0 then
			timer.Simple(0.01,function()
                if not IsValid(self) then return end
				self:PlayAnim(anim,time,cycling,callback,reverse,sendtoclient,forceSeq,fromCycle)
			end)
		end
		return
	end
    self.tries = 10
    -- a lagging client runs the same attack again and again until the server has seen it
    if GetPredictionPlayer and IsValid(GetPredictionPlayer()) and not IsFirstTimePredicted() then return end
    if hg.MeleeHit then hg.MeleeHit.Started(self, anim, time, not forceSeq and not fromCycle and not cycling and not reverse) end
    if hg.MeleeCharge then hg.MeleeCharge.AnimStarted(self, forceSeq, anim) end

    local heldModel = self:ResolveWorldModel(true)
    if self:GetWM():GetModel() ~= heldModel then self:GetWM():SetModel(heldModel) end
    
    local seqName = forceSeq or self.AnimList[anim] or anim
    local seq = self:GetWM():LookupSequence(seqName)
    -- a throw borrowed from another weapon that this model does not have: its own swing
    if forceSeq and (not seq or seq < 0) then seq = self:GetWM():LookupSequence(self.AnimList[anim] or anim) end
    if seq and seq >= 0 then
        self:GetWM():SetSequence(seq)
    end
    self.animtime = CurTime() + time * (1 - (fromCycle or 0))
    self.animspeed = time
    self.cycling = cycling
    self.reverseanim = reverse
    if callback then
        self.callback = callback
    end
end

hg = hg or {}

function hg.SendHatchetThrowGesture(ply)
    if not SERVER then return end
    if not IsValid(ply) or not ply:IsPlayer() then return end
    net.Start("hg_melee_throw_anim")
    net.WriteEntity(ply)
    net.Broadcast()
end

function SWEP:SendHatchetThrowGesture(ply)
    return hg.SendHatchetThrowGesture(ply)
end

function SWEP:SetFakeGun(ent)
	self:SetNWEntity("fakeGun", ent)
	self.fakeGun = ent
end

function SWEP:RemoveFake()
	if not IsValid(self.fakeGun) then return end
	self.fakeGun:Remove()
	self:SetFakeGun()
end

local function GetPhysBoneNum(ent,string)
	if not IsValid(ent) then return 7 end
	return ent:TranslateBoneToPhysBone(ent:LookupBone(string))
end

function SWEP:CreateFake(ragdoll)
	if IsValid(self:GetNWEntity("fakeGun")) then return end
	if not IsValid(ragdoll) then return end
	local ent = ents.Create("prop_physics")
    ent.notprop = true
	local physbonerh = GetPhysBoneNum(ragdoll,"ValveBiped.Bip01_R_Hand")
	local rh = ragdoll:GetPhysicsObjectNum(physbonerh)

	ent:SetPos(rh:GetPos())
	ent:SetModel(self:ResolveWorldModel(true))
	ent:Spawn()
	ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	ent:SetMoveType(MOVETYPE_NONE)
	ent:GetPhysicsObject():SetMass(0)
    ent:SetNoDraw(true)
    ent.dontPickup = true
	ent.fakeOwner = self
	ragdoll:DeleteOnRemove(ent)
	ragdoll.fakeGun = ent
	if IsValid(ragdoll.ConsRH) then ragdoll.ConsRH:Remove() end
	self:SetFakeGun(ent)
	ent:CallOnRemove("homigrad-swep", self.RemoveFake, self)

	ent:SetNoDraw(true)
end

function SWEP:NPCThink()
    local npc = self:GetOwner()
    if not IsValid(npc) or not npc:IsNPC() then return end

    self:SetWeaponHoldType("melee")
    
    if npc:GetClass() == "npc_metropolice" then
        self:SetWeaponHoldType("smg")
    end
    
    --npc:Fire( "GagEnable" )
    
    if npc:GetClass() == "npc_citizen" then
        --npc:Fire( "DisableWeaponPickup" )
    end
    
    local enemy = npc:GetEnemy()
    if not IsValid(enemy) then return end

    local dist = enemy:GetPos():Distance(npc:GetPos())

    if enemy and dist > 85 then
        --npc:SetSchedule(SCHED_CHASE_ENEMY)
    end

    if dist < 85 and (self.LastNPCAttack or 0) < CurTime() then
		local timerId = (self:EntIndex() .. "_NPCAttack")
		if timer.Exists(timerId) then return end

        local dmg = math.random(self.DamagePrimary - 3, self.DamagePrimary + 3)
        
        local tr = {}
        tr.start = npc:EyePos()
        tr.endpos = enemy.EyePos and enemy:EyePos() or enemy:GetPos()
        tr.filter = npc

        local trace = util.TraceLine(tr)
		--  trace.Entity == ((enemy:IsPlayer() and IsValid(enemy.FakeRagdoll) and (enemy.organism and not enemy.organism.otrib)) and enemy.FakeRagdoll or enemy)
        local trEnt = IsValid(trace.Entity) and trace.Entity
		if IsValid(trEnt) then
			self.LastNPCAttack = CurTime() + (self.AnimTime1 or 1)
			npc:EmitSound(self.AttackSwing, 70)

            npc:SetSchedule(SCHED_MELEE_ATTACK1)
			timer.Create(timerId, (self.AttackTime + 0.1) or 0.4, 1, function()
				if IsValid(self) and IsValid(npc) and npc:Alive() and IsValid(trEnt) then
					local mul = 1
					mul = mul * (self:BehindAttack(trEnt) and 2 or 1)
					mul = mul * self:BlockingLogic(trEnt, mul, false, trace)
					trEnt:PrecacheGibs()

					dmg = dmg * mul

                    if trEnt:IsPlayer() then
						hg.AddForceRag(trEnt, hg.HitPhysBone(trEnt, trace.HitPos, trace.HitGroup) or trace.PhysicsBone or 0, trace.Normal * math.min(dmg, 25) * 400, 0.5)

						self:PunchPlayer(trEnt, false, trace.Normal, dmg)
		
						local phys = trEnt:GetPhysicsObjectNum(hg.HitPhysBone(trEnt, trace.HitPos, trace.HitGroup) or trace.PhysicsBone or 0)
		
						if IsValid(phys) then
							phys:ApplyForceOffset(trace.Normal * math.min(dmg, 25) * 400, trace.HitPos)
						end
					end

					local dmginfo = DamageInfo()
					dmginfo:SetAttacker(npc)
					dmginfo:SetInflictor(self)
					dmginfo:SetDamage(dmg)
					dmginfo:SetDamageForce(trace.Normal * dmg * 1)
					dmginfo:SetDamageType(self.DamageType)
					dmginfo:SetDamagePosition(trace.HitPos)
					trEnt:TakeDamageInfo(dmginfo)
					npc:EmitSound(self.AttackHitFlesh, 60)

				end
				if timer.Exists(timerId) then timer.Remove(timerId) end
			end)
        end
    end
end

function SWEP:GetNPCRestTimes()
	return self.AnimTime1, self.AnimTime1
end

function SWEP:GetCapabilities()
    if (self.NPCThinktime or 0) < CurTime() then self.NPCThinktime = CurTime() + 0.01 self:NPCThink() end
    return bit.bor( CAP_WEAPON_MELEE_ATTACK1, CAP_MOVE_GROUND )
end

function SWEP:SetupWeaponHoldTypeForAI( t )
	self.ActivityTranslateAI = {}
	if ( t == "melee" ) then
		self.ActivityTranslateAI [ ACT_IDLE ] 						= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_ANGRY ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_RELAXED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_STIMULATED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AGITATED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_RELAXED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_STIMULATED ] 		= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_AGITATED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_RANGE_ATTACK1 ] 				= ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_RANGE_ATTACK1_LOW ]          = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_MELEE_ATTACK1 ]              = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_MELEE_ATTACK2 ]              = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_SPECIAL_ATTACK1 ] 			= ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		
		self.ActivityTranslateAI [ ACT_RANGE_AIM_LOW ]              = ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_COVER_LOW ] 					= ACT_HL2MP_IDLE_KNIFE
		
		self.ActivityTranslateAI [ ACT_WALK ] 						= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM ]				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_RELAXED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_STIMULATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_AGITATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_RELAXED ] 				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_STIMULATED ] 			= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_AGITATED ] 				= ACT_HL2MP_WALK_KNIFE
		
		self.ActivityTranslateAI[ ACT_RUN_RELAXED ]			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_STIMULATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_AGITATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH ] 				= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH_AIM ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN ] 						= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_RELAXED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_STIMULATED ] 		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_AGITATED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM ] 					= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_MP_RUN ] 					= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_SMALL_FLINCH ] 				= ACT_RANGE_ATTACK_PISTOL
		self.ActivityTranslateAI [ ACT_BIG_FLINCH ] 				= ACT_RANGE_ATTACK_PISTOL
		
		return
	end
	
	if ( t == "smg" ) then
	
		self.ActivityTranslateAI [ ACT_IDLE ] 						= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_ANGRY ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_RELAXED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_STIMULATED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AGITATED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_RELAXED ]			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_STIMULATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_AGITATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH ] 				= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH_AIM ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN ] 						= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_RELAXED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_STIMULATED ] 		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_AGITATED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM ] 					= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_MP_RUN ] 					= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_WALK ] 						= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM ]				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_RELAXED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_STIMULATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_AGITATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_RELAXED ] 				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_STIMULATED ] 			= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_AGITATED ] 				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_MELEE_ATTACK1 ] 				= ACT_MELEE_ATTACK_SWING
		self.ActivityTranslateAI [ ACT_RANGE_ATTACK1 ] 				= ACT_MELEE_ATTACK_SWING
		self.ActivityTranslateAI [ ACT_SPECIAL_ATTACK1 ] 			= ACT_RANGE_ATTACK_THROW
		self.ActivityTranslateAI [ ACT_SMALL_FLINCH ] 				= ACT_RANGE_ATTACK_PISTOL
		self.ActivityTranslateAI [ ACT_BIG_FLINCH ] 				= ACT_RANGE_ATTACK_PISTOL
		
		return
	end
	
	if ( t == "shotgun" ) then
		
		self.ActivityTranslateAI [ ACT_IDLE ] 						= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_ANGRY ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_RELAXED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_STIMULATED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AGITATED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_RELAXED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_STIMULATED ] 		= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_AGITATED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_RANGE_ATTACK1 ] 				= ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_RANGE_ATTACK1_LOW ]          = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_MELEE_ATTACK1 ]              = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_MELEE_ATTACK2 ]              = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_SPECIAL_ATTACK1 ] 			= ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		
		self.ActivityTranslateAI [ ACT_RANGE_AIM_LOW ]              = ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_COVER_LOW ] 					= ACT_HL2MP_IDLE_KNIFE
		
		self.ActivityTranslateAI [ ACT_WALK ] 						= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM ]				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_RELAXED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_STIMULATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_AGITATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_RELAXED ] 				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_STIMULATED ] 			= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_AGITATED ] 				= ACT_HL2MP_WALK_KNIFE
		
		self.ActivityTranslateAI[ ACT_RUN_RELAXED ]			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_STIMULATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_AGITATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH ] 				= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH_AIM ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN ] 						= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_RELAXED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_STIMULATED ] 		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_AGITATED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM ] 					= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_MP_RUN ] 					= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_SMALL_FLINCH ] 				= ACT_RANGE_ATTACK_PISTOL
		self.ActivityTranslateAI [ ACT_BIG_FLINCH ] 				= ACT_RANGE_ATTACK_PISTOL
		
		return
	end
	
	if ( t == "pistol") then 
		self.ActivityTranslateAI [ ACT_IDLE ] 						= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_ANGRY ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_RELAXED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_STIMULATED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AGITATED ] 				= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_RELAXED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_STIMULATED ] 		= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_IDLE_AIM_AGITATED ] 			= ACT_HL2MP_IDLE_KNIFE
		self.ActivityTranslateAI [ ACT_RANGE_ATTACK1 ] 				= ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_RANGE_ATTACK1_LOW ]          = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_MELEE_ATTACK1 ]              = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_MELEE_ATTACK2 ]              = ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		self.ActivityTranslateAI [ ACT_SPECIAL_ATTACK1 ] 			= ACT_HL2MP_GESTURE_RANGE_ATTACK_KNIFE
		
		self.ActivityTranslateAI [ ACT_RANGE_AIM_LOW ]              = ACT_IDLE_SHOTGUN
		self.ActivityTranslateAI [ ACT_COVER_LOW ] 					= ACT_IDLE_SHOTGUN
		
		self.ActivityTranslateAI [ ACT_WALK ] 						= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM ]				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_RELAXED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_STIMULATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI[ ACT_WALK_AIM_AGITATED ]		= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_RELAXED ] 				= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_STIMULATED ] 			= ACT_HL2MP_WALK_KNIFE
		self.ActivityTranslateAI [ ACT_WALK_AGITATED ] 				= ACT_HL2MP_WALK_KNIFE
		
		self.ActivityTranslateAI[ ACT_RUN_RELAXED ]			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_STIMULATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI[ ACT_RUN_AGITATED ]		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH ] 				= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_CROUCH_AIM ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN ] 						= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_RELAXED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_STIMULATED ] 		= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM_AGITATED ] 			= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_RUN_AIM ] 					= ACT_HL2MP_RUN_KNIFE
		self.ActivityTranslateAI [ ACT_MP_RUN ] 					= ACT_HL2MP_RUN_KNIFE
		
		return
	end
end

function SWEP:CanBePickedUpByNPCs()
	return true
end

local THROWABLE_MELEE = {
	weapon_buck200knife = true,
	weapon_bayonet = true,
	weapon_scalpel = true,
	weapon_pocketknife = true,
	weapon_hg_boxcutter = true,
	weapon_hg_pushdagger = true,
	weapon_hg_swissknife = true,
	weapon_hg_hookedwrench = true,
	weapon_hg_rollingpin = true,
	weapon_kitchenknife = true,
	weapon_melee = true,
	weapon_sogknife = true,
	weapon_screwdriver = true, weapon_hg_scissors = true,
	weapon_leadpipe = true,
	weapon_hammer = true,
}

local BLUNT_THROWABLE = {
	weapon_hg_rollingpin = true,
	weapon_hg_hookedwrench = true,
	weapon_leadpipe = true,
	weapon_hammer = true,
}

-- how something blunt leaves the hand: handle upright, the striking face to the front.
-- It then turns end over end in the direction it flies.
local THROW_POSE = {
	weapon_hammer = function(aim, right, up) return right:AngleEx(-aim) end, -- handle along Y, face along -Z
	weapon_leadpipe = function(aim, right, up) return aim:AngleEx(up) end, -- long along Z
}
THROW_POSE.weapon_hg_rollingpin = THROW_POSE.weapon_leadpipe
THROW_POSE.weapon_hg_hookedwrench = THROW_POSE.weapon_leadpipe
local TUMBLE = 760 -- degrees a second

function SWEP:IsThrowableWeapon()
    if hg.Dual and hg.Dual.IsBlades(self) then return false end -- (both buttons are taken)
	return THROWABLE_MELEE[self.hgTwinOf or self:GetClass()] == true
end

function SWEP:ThrowWeapon(ply)
	if not SERVER then return false end
	if not self:IsThrowableWeapon() then return false end

	ply = IsValid(ply) and ply or self:GetOwner()
	if not IsValid(ply) or not ply:Alive() then return false end
	local forceThrow = self.hgThrowForceUntil and CurTime() <= self.hgThrowForceUntil
	if not forceThrow and (not hg.KeyDown(ply, IN_ATTACK) or not hg.KeyDown(ply, IN_ATTACK2)) then return false end
	if forceThrow then self.hgThrowForceUntil = nil end

	local blunt = BLUNT_THROWABLE[self:GetClass()] == true
	local ent = ents.Create("ent_throwable")
	if not IsValid(ent) then return false end
	ent:SetNWFloat("hgBlood", self:GetNWFloat("hgBlood", 0))

	-- Thrown projectiles need a model with a .phy, otherwise PhysicsInit
	-- leaves them floating in midair (the kitchen knife's WorldModelExchange
	-- is an attachment model with no physics mesh). Prefer the exchange model
	-- for looks, but only when it can actually simulate.
	local function ThrowModelHasPhysics(candidate)
		if not isstring(candidate) or candidate == "" or not file.Exists(candidate, "GAME") then return false end
		return file.Exists((string.gsub(candidate, "%.mdl$", ".phy")), "GAME")
	end

	local model
	for _, candidate in ipairs({ self.WorldModelExchange, self.WorldModel, self.WorldModelReal }) do
		if ThrowModelHasPhysics(candidate) then
			model = candidate
			break
		end
	end
	if not model then
		for _, candidate in ipairs({ self.WorldModelExchange, self.WorldModel, self.WorldModelReal }) do
			if isstring(candidate) and candidate ~= "" and file.Exists(candidate, "GAME") then
				model = candidate
				break
			end
		end
	end
	if not model then
		model = self:ResolveWorldModel(true)
	end

	ent.WorldModel = model
	ent.WorldModelFallback = ThrowModelHasPhysics(self.WorldModel) and self.WorldModel
		or (ThrowModelHasPhysics(self.WorldModelReal) and self.WorldModelReal or nil)
	ent.PointFirst = not blunt
	local eyeAt = select(1, hg.eye(ply, 60, hg.GetCurrentCharacter(ply)))
	local aim = ply:GetAimVector()
	-- out of the hand that threw it, and to where you look
	local dir = aim
	if self.fracToss and hg.TossFrom and not IsValid(ply.FakeRagdoll) then
		local hand = hg.TossFrom(ply, self, self.fracToss)
		local to = util.TraceLine({ start = eyeAt, endpos = eyeAt + aim * 3000, filter = { ply, self }, mask = MASK_SHOT }).HitPos
		ent:SetPos(hand)
		if to:DistToSqr(eyeAt) > 120 * 120 then dir = (to - hand):GetNormalized() end
	else
		ent:SetPos(eyeAt - aim * 2)
	end

	local throwAng = ply:EyeAngles()
	local angOffset = self.ThrowAngOffset
	if isangle(angOffset) then
		throwAng.p = throwAng.p + angOffset.p
		throwAng.y = throwAng.y + angOffset.y
		throwAng.r = throwAng.r + angOffset.r
	end
	ent:SetAngles(throwAng)

	ent:SetOwner(ply)
	ent:Spawn()
	ply.hgThrownEnt, ply.hgThrewAt = ent, CurTime() -- brawl / gun game: no new weapon for a thrown one

	ent.localshit = Vector(0, 0, 0)
	ent.wep = self.hgTwinOf or self:GetClass()
	ent.owner = ply
	ent.damage = (tonumber(self.DamagePrimary) or 20) * (blunt and 1 or 0.9)
	ent.MaxSpeed = blunt and 950 or 1250
	ent.DamageType = blunt and DMG_CLUB or DMG_SLASH
	ent.AttackHit = blunt and "Concrete.ImpactHard" or (self.AttackHit or "Flesh.ImpactHard")
	ent.AttackHitFlesh = self.AttackHitFlesh or "Flesh.ImpactHard"
	ent.penetration = blunt and 1 or (self.PenetrationPrimary or 3)
	ent.shouldntlodge = blunt
	ent.BluntThrow = blunt

	-- Resolve a point-blank throw directly. A physics object spawned inside the
	-- target's hull otherwise stops above the body and appears to float.
	local start = eyeAt - aim * 2
	local close = util.TraceLine({
		start = start,
		endpos = start + aim * 90,
		filter = {ply, hg.GetCurrentCharacter(ply)},
		mask = MASK_SHOT,
	})
	local closeEnt = close.Hit and IsValid(close.Entity) and close.Entity or nil
	if IsValid(closeEnt) then
		local rag
		if closeEnt:IsRagdoll() then
			rag = closeEnt
		elseif closeEnt:IsPlayer() and IsValid(closeEnt.FakeRagdoll) then
			rag = closeEnt.FakeRagdoll
		end
		if IsValid(rag) and rag.organism then
			ent:SetPos(close.HitPos - aim * 6)
			if not blunt and ent.UpdatePointFirst then ent:UpdatePointFirst(aim) end
			ent:PhysicsCollide({
				HitEntity = rag,
				HitPos = close.HitPos,
				Speed = ent.MaxSpeed,
				OurOldVelocity = aim * ent.MaxSpeed,
				HitNormal = close.Normal,
			}, ent:GetPhysicsObject())

			timer.Simple(0, function()
				-- Blunt throws (lead pipe/hammer) must stay in the world after a
				-- point-blank hit; PhysicsCollide bounced them away. Removing
				-- them here made thrown pipes vanish on close hits.
				if IsValid(ent) and not blunt then ent:Remove() end
			end)

			ply:ViewPunch(Angle(0, 0, blunt and -5 or -8))
			ply:EmitSound("weapons/slam/throw.wav", 55, math.random(95, 105))
			ply:SelectWeapon("weapon_hands_sh")
			self:Remove()
			return true
		end
	end

	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity(dir * ent.MaxSpeed)
		if blunt then
			local eye = ply:EyeAngles()
			local pose = THROW_POSE[ent.wep]
			if pose then
				local a = pose(eye:Forward(), eye:Right(), eye:Up())
				ent:SetAngles(a)
				phys:SetAngles(a)
				phys:SetVelocity(dir * ent.MaxSpeed + Vector(0, 0, 45))
			end
			phys:SetAngleVelocity(phys:WorldToLocalVector(eye:Right()) * -TUMBLE)
			-- nothing slows the turning down in the air
			phys:SetDamping(0, 0)
		else
			phys:SetAngleVelocity(Vector(0, 0, 0))
			if ent.UpdatePointFirst then ent:UpdatePointFirst() end
		end
	end

	ply:ViewPunch(Angle(blunt and 3 or 0, 0, blunt and -5 or -8))
	ply:EmitSound("weapons/slam/throw.wav", 55, math.random(95, 105))
	ply:SelectWeapon("weapon_hands_sh")
	-- the arm goes on where the weapon left it (sv_item_hands.lua)
	if hg.ThrowFollow and not IsValid(ply.FakeRagdoll) then hg.ThrowFollow(ply) end

	self:Remove()
	return true
end

function SWEP:CustomAttack2()
	if not self:IsThrowableWeapon() then return end
	return self:ThrowWeapon()
end
