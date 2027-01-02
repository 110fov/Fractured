--[[ Inventory
    Everything what can be looted (players, their death ragdolls, npc ragdolls, loot boxes)
    got ent.inventory and the same table in netvar "Inventory":

    ent.inventory = {
        Weapons = {
            ["weapon_ak74"] = Weapon,           -- players/death ragdolls: weapon entity (on ragdoll it's hidden and parented to it)
            ["weapon_glock17"] = {17, {...}},   -- npc ragdolls/loot boxes: SWEP:GetInfo() or true, weapon is created when taken
            ["hg_sling"] = true,                -- virtual items, see VirtualItems
        },
        Ammo = {
            [ammoID] = count,                   -- players: ply:GetAmmo()
        },
        --Armor = {},                           -- not used anywhere right now, armor lives in ent.armors (netvar "Armor") and netvar "zc_equipment"
        Attachments = {
            [1] = "supressor2",
        },
    }

    --\\ How to change inventory
        Change the table and call SetNetVar. It's not sending whole table anymore,
        only what changed (see Delta netvars in libraries/core/sh_networking.lua):

        local inv = ply:GetNetVar("Inventory", {})
        inv.Weapons = inv.Weapons or {}
        inv.Weapons["hg_sling"] = true
        ply:SetNetVar("Inventory", inv)

        On client ply:GetNetVar("Inventory") is patched in place by deltas, read it but don't change it!
    --//

    --\\ Hooks
        ItemsTransfered(ply, ragdoll)                       -- player died, items moved to his death ragdoll
        ItemsRemoved(ply)                                   -- player died without ragdoll
        ItemTransfer(ply, ent, placement, armor)            -- armor taken from ent
        ZB_CanLootInventory(ply, ent) -> ply, ent, canloot  -- return canloot = false to block looting
        ZB_InventoryChecked(ply, ent)                       -- before opening, loot boxes generate loot here
        ZB_InventoryOpened(ply, ent)
    --//

    --\\ Net
        should_open_inv     server -> client    Entity
        ply_take_item       client -> server    String tab, String key, Entity
    --//

    --\\ Prop inventory example
        local ent = ents.Create("prop_physics")
        ent:SetModel("models/props_interiors/Furniture_Desk01a.mdl")
        ent:SetPos(Entity(1):GetEyeTrace().HitPos)
        ent:Spawn()
        ent.inventory = {Weapons = {["weapon_ar15"] = {30, hg.ClearAttachments("weapon_ar15")}}}
        hg.SetAttachment(ent.inventory.Weapons["weapon_ar15"][2], "supressor2", "weapon_ar15")
        ent:SetNetVar("Inventory", ent.inventory)
    --//
--]]


local BlackList = {
    ["weapon_hands_sh"] = true,
    ["weapon_zombclaws"] = true
}

-- not SWEPs, just true in Weapons. They stay in inventory when weapons are renewed
local VirtualItems = {
    ["hg_sling"] = true,
    ["hg_brassknuckles"] = true,
    ["hg_flashlight"] = true,
    ["hg_meleeholster"] = true,
    ["hg_melee_belt"] = true,
}

-- no flashlight any more (new round, looted, put away): it is not switched on either
local function FlashlightGone(ent)
    if !IsValid(ent) or !ent:IsPlayer() or !ent:GetNetVar("flashlight", false) then return end
    local Weapons = ent.inventory and ent.inventory.Weapons
    if Weapons and Weapons["hg_flashlight"] then return end
    ent:SetNetVar("flashlight", false)
end

--\\ Create / Renew
    -- rebuilds Weapons and Ammo from what player really has, isDead - hide weapons on death ragdoll
    function hg.RenewInv(ply, isDead)
        ply.inventory = ply.inventory or {}

        local inv = ply.inventory
        local OldWeapons = inv.Weapons or {}
        local rag = ply:GetNWEntity("RagdollDeath")

        inv.Weapons = {}
        for _, wep in ipairs(ply:GetWeapons()) do
            local class = wep:GetClass()
            if BlackList[class] then continue end

            if isDead then
                ply:DropWeapon(wep)

                wep:SetNoDraw(true)
                wep:DrawShadow(false)
                wep:AddSolidFlags(FSOLID_NOT_SOLID)

                if IsValid(rag) then
                    wep:SetPos(rag:GetPos() + vector_up * -10000)
                    wep:SetParent(rag, 0)
                else
                    wep:SetPos(ply:GetPos())
                    wep:SetParent(ply, 0)
                end
            end

            inv.Weapons[class] = wep
        end

        for class in pairs(VirtualItems) do
            inv.Weapons[class] = OldWeapons[class]
        end

        inv.Ammo = ply:GetAmmo()
        --inv.Armor = inv.Armor or {} -- not used anywhere right now, armor is in netvars "Armor" and "zc_equipment"
        inv.Attachments = inv.Attachments or {}

        ply:SetNetVar("Inventory", inv)
        FlashlightGone(ply)
    end

    function hg.CreateInv(ply)
        ply.inventory = {}
        hg.RenewInv(ply)
    end
--//

--\\ Player hooks
    hook.Add("Player Spawn", "homigrad-inventory", function(ply)
        hg.CreateInv(ply)
        ply.armors = {}
        ply.armors_health = {}
        ply:SyncArmor()
    end)

    hook.Add("PlayerLoadout", "giveHands", function(ply)
        ply:Give("weapon_hands_sh")
        return true
    end)

    hook.Add("WeaponEquip", "homigrad-inventory", function(wep, ply)
        if BlackList[wep:GetClass()] then return end

        local inv = ply.inventory or {}
        inv.Weapons = inv.Weapons or {}
        inv.Weapons[wep:GetClass()] = wep

        wep:SetNoDraw(false)

        if wep.sling then
            wep.sling = nil

            if !inv.Weapons["hg_sling"] then
                inv.Weapons["hg_sling"] = true
                ply:ChatPrint("You took the sling the weapon was attached to.")
            else
                local sling = ents.Create("hg_sling")
                sling:SetPos(ply:EyePos())
                sling:SetVelocity(ply:GetAimVector() * 5)
                sling:Spawn()
                ply:ChatPrint("You deattached the sling the weapon was connected to.")
            end
        end

        ply:SetNetVar("Inventory", inv)
    end)

    util.AddNetworkString("HG_WeaponDrop")

    hook.Add("PlayerDroppedWeapon", "homigrad-inventory", function(ply, wep)
        if ply:IsNPC() then return end

        local inv = ply.inventory
        if !inv or !inv.Weapons or !inv.Weapons[wep:GetClass()] then return end

        inv.Weapons[wep:GetClass()] = nil
        ply:SetNetVar("Inventory", inv)

        net.Start("HG_WeaponDrop")
        net.WriteEntity(wep)
        net.Send(ply)
    end)

    hook.Add("PlayerAmmoChanged", "homigrad-inventory", function(ply, ammoID, oldCount, newCount)
        if !ply.inventory then return end

        ply.inventory.Ammo = ply:GetAmmo()
        ply:SetNetVar("Inventory", ply.inventory)

        -- hl2 grenade ammo turns into grenade weapon
        if game.GetAmmoName(ammoID) != "Grenade" then return end

        local wep = ply:Give("weapon_hg_hl2nade_tpik")
        if !IsValid(wep) then return end

        wep.DontEquipInstantly = true
        wep.count = newCount - oldCount
        ply:SetAmmo(0, ammoID)

        timer.Simple(0.1, function()
            if !IsValid(wep) then return end
            wep.DontEquipInstantly = nil
        end)
    end)
--//

--\\ Drop active weapon, on death it stays in ragdoll hand
    local vecZero = Vector(0, 0, 0)
    local vecHandOffset = Vector(3.5, 0, 0)

    hook.Add("PlayerDropWeapon", "homigrad-inventory", function(ply)
        local wep = ply:GetActiveWeapon()
        if !IsValid(wep) or wep.NoDrop then return end

        -- from the hand it was in, not from the eyes
        local at, turned = ply:EyePos(), nil
        local hand = ply:LookupBone("ValveBiped.Bip01_R_Hand")
        local hm = hand and ply:GetBoneMatrix(hand)
        if hm and hm:GetTranslation():DistToSqr(at) < 70 * 70 then
            at, turned = LocalToWorld(wep.WorldPos and wep.WorldPos + vecHandOffset or vector_origin, wep.WorldAng or angle_zero, hm:GetTranslation(), hm:GetAngles())
            turned:RotateAroundAxis(turned:Forward(), 180)
            if util.TraceLine({ start = ply:EyePos(), endpos = at, filter = { ply, wep, ply.FakeRagdoll }, mask = MASK_SOLID_BRUSHONLY }).Hit then at = ply:EyePos() end
        end

        if wep.RemoveFake then wep:RemoveFake() end
        wep:SetCollisionGroup(COLLISION_GROUP_WORLD)
        ply:DropWeapon(wep, at, vecZero)
        if !IsValid(wep) then return end
        wep:SetPos(at)
        if turned then wep:SetAngles(turned) end
        local wphys = wep:GetPhysicsObject()
        if IsValid(wphys) then wphys:SetVelocity(ply:GetVelocity()) end
        ply:SetActiveWeapon(NULL)

        timer.Simple(0.1, function()
            if !IsValid(wep) or !IsValid(ply) then return end

            local ent = IsValid(ply:GetNWEntity("RagdollDeath")) and ply:GetNWEntity("RagdollDeath") or ply.FakeRagdoll
            if !IsValid(ent) then return end

            local bon = ent:LookupBone("ValveBiped.Bip01_R_Hand")
            local handpos, handang = ent:GetPos(), ent:GetAngles()
            if bon then
                local phys = ent:GetPhysicsObjectNum(ent:TranslateBoneToPhysBone(bon))
                if IsValid(phys) then
                    handpos = phys:GetPos()
                    handang = phys:GetAngles()
                end
            end

            local pos, ang = LocalToWorld(wep.WorldPos and wep.WorldPos + vecHandOffset or vector_origin, wep.WorldAng or angle_zero, handpos, handang)
            ang:RotateAroundAxis(ang:Forward(), 180)
            wep:SetPos(pos)
            wep:SetAngles(ang)
            wep:SetVelocity(vector_origin)
            wep:SetCollisionGroup(COLLISION_GROUP_WEAPON)

            local physbone = ent:TranslateBoneToPhysBone(bon)
            local physbonetorso = ent:TranslateBoneToPhysBone(ent:LookupBone("ValveBiped.Bip01_Spine2"))

            -- Dead: the gun falls out of the hand instead of being welded to the
            -- corpse (it used to end up stuck to the body, often down by the legs).
            -- Knocked out: it stays in the hand like before.
            local dead = !ply:Alive() or ent == ply:GetNWEntity("RagdollDeath")
            local cons = !dead and constraint.Weld(wep, ent, 0, physbone, 600, true, false) or nil
            if dead then
                wep:SetPos(handpos)
                local wphys = wep:GetPhysicsObject()
                if IsValid(wphys) then
                    wphys:Wake()
                    wphys:SetVelocity(VectorRand() * 40 + vector_up * 30)
                end
                timer.Simple(0, function()
                    if IsValid(wep) and IsValid(ent) then constraint.NoCollide(wep, ent, 0, 0) end
                end)
            end

            if !dead and math.random(1, 10) <= 2 then
                timer.Simple(4, function()
                    timer.Simple(0, function()
                        constraint.NoCollide(wep, ent, 0, 0)
                    end)

                    if IsValid(cons) then cons:Remove() end
                end)
            end

            --\\ Sling, rifle hangs on the body
                local owner = ply:Alive() and (ply.organism and !ply.organism.otrub) and ply or ent
                local inv = owner:GetNetVar("Inventory", {})
                if !inv.Weapons or !inv.Weapons["hg_sling"] then return end
                if !ishgweapon(wep) or wep:IsPistolHoldType() then return end

                constraint.Rope(wep, ent, 0, physbonetorso, vector_origin, vector_origin, 10, 5, 0, 0, "null", true, color_white)
                wep.sling = true
                ent.rope_attach = wep

                inv.Weapons["hg_sling"] = nil
                owner:SetNetVar("Inventory", inv)
            --//
        end)
    end)
--//

--\\ Death, items go to death ragdoll
    function hg.TransferItems(ply, ragdoll)
        if !IsValid(ragdoll) then
            hook.Run("ItemsRemoved", ply)
            return
        end

        ragdoll.inventory = ply:GetNetVar("Inventory", {})
        ragdoll:SetNetVar("Inventory", ragdoll.inventory)

        ply.inventory = {}
        ply:SetNetVar("Inventory", ply.inventory)

        hook.Run("ItemsTransfered", ply, ragdoll)

        ragdoll:SetNetVar("Armor", ply.armors)
        ragdoll.armors = ragdoll:GetNetVar("Armor", {})
        ragdoll:SetNetVar("HideArmorRender", ply:GetNetVar("HideArmorRender", false))

        ply:SetNetVar("Armor", {})
        ply.armors = ply:GetNetVar("Armor", {})
    end

    hook.Add("DoPlayerDeath", "homigrad-inventory", function(ply)
        hook.Run("PlayerDropWeapon", ply)
    end)

    hook.Add("PostPlayerDeath", "homigrad-inventory", function(ply)
        hg.RenewInv(ply, true)
        hg.TransferItems(ply, ply:GetNWEntity("RagdollDeath"))

        -- without ragdoll items are just gone
        ply.inventory = {}
        ply:SetNetVar("Inventory", ply.inventory)
        ply:SetNetVar("Armor", {})
        ply:RemoveAllAmmo()
    end)
--//

--\\ Take item
    -- (ply, ent, key), key is always a string from client
    local TakeItem = {}

    TakeItem["Weapons"] = function(ply, ent, class)
        local Weapons = ent.inventory and ent.inventory.Weapons
        local item = Weapons and Weapons[class]
        if !item then return end

        local activeWep = ent:IsPlayer() and ent:GetActiveWeapon()
        if IsValid(activeWep) and activeWep:GetClass() == class then return end

        local isEnt = isentity(item) and IsValid(item) and item:IsWeapon()
        local weapon = isEnt and item or ents.Create(class)
        if !IsValid(weapon) then return end

        weapon.DontEquipInstantly = !weapon.NoHolster and weapon.weaponInvCategory != 1

        if isEnt then
            weapon:SetParent(NULL)
            weapon:SetPos(hg.eyeTrace(ply, 60).HitPos)
            weapon:SetAngles(ent:GetAngles())
            weapon:SetNoDraw(false)
            weapon:DrawShadow(true)
            weapon:RemoveSolidFlags(FSOLID_NOT_SOLID)
        else
            weapon.IsSpawned = true
            weapon.init = true
            weapon:Spawn()
            weapon:SetPos(ent:GetPos())
            weapon:SetAngles(ent:GetAngles())

            if weapon.SetInfo then weapon:SetInfo(item) end
        end

        Weapons[class] = nil

        if ent:IsPlayer() then
            if isEnt then
                ent:DropWeapon(weapon)
                weapon:SetPos(hg.eyeTrace(ply, 60).HitPos)
            else
                ent:StripWeapon(class)
            end
        end

        ply:DropObject()

        -- virtual items (hg_sling etc.) are entities, they give themselves on use
        if !weapon:IsWeapon() then weapon:Use(ply) return end

        weapon.IsSpawned = false
        weapon.init = false

        if !hook.Run("PlayerCanPickupWeapon", ply, weapon) then
            weapon.IsSpawned = true
            weapon.init = true
            weapon:SetPos(ply:EyePos())
            return
        end

        ply:PickupWeapon(weapon)

        if weapon.DontEquipInstantly then return end

        timer.Simple(0, function()
            if !IsValid(ply) or !IsValid(weapon) then return end
            ply:SelectWeapon(weapon:GetClass())
        end)
    end

    TakeItem["Ammo"] = function(ply, ent, ammoID)
        ammoID = tonumber(ammoID)

        local Ammo = ent.inventory and ent.inventory.Ammo
        local count = ammoID and Ammo and Ammo[ammoID]
        if !count then return end

        local name = game.GetAmmoName(ammoID)
        ply:GiveAmmo(count, name, true)

        if ent:IsPlayer() then
            ent:SetAmmo(0, name)
        else
            Ammo[ammoID] = nil
        end
    end

    TakeItem["Armor"] = function(ply, ent, placement)
        local armor = ent.armors and ent.armors[placement]
        local armorData = armor and hg.armor[placement] and hg.armor[placement][armor]
        if !armorData or armorData.nodrop then return end
        if ply.armors and ply.armors[placement] then return end
        if !hg.AddArmor(ply, armor) then return end

        ent.armors[placement] = nil

        if placement == "face" and ent:GetNetVar("zableval_masku", false) and armor != "nightvision1" then
            ply:SetNetVar("zableval_masku", true)
            ent:SetNetVar("zableval_masku", false)
        end

        hook.Run("ItemTransfer", ply, ent, placement, armor)
    end

    TakeItem["Attachments"] = function(ply, ent, index)
        index = tonumber(index)

        local Attachments = ent.inventory and ent.inventory.Attachments
        local att = index and Attachments and Attachments[index]
        if !att then return end

        ply.inventory.Attachments = ply.inventory.Attachments or {}
        -- first free slot: the list has holes (entries are set to nil), and
        -- #t + 1 can land on an index that is still in use
        local free = 1
        while ply.inventory.Attachments[free] ~= nil do free = free + 1 end
        ply.inventory.Attachments[free] = att
        Attachments[index] = nil
    end

    TakeItem["Equipment"] = function(ply, ent, index)
        local equipIndex = ent:GetEquipments()[tonumber(index) or 0]
        local Equip = equipIndex and Entity(equipIndex)
        if !IsValid(Equip) then return end

        Equip:Unwear(ent)
        Equip:Use(ply)
    end

    util.AddNetworkString("ply_take_item")
    -- fractured: handcuffed people can be searched (standing or down,
    -- conscious or not), like an unconscious body
    local function IsCuffed(ent)
        return IsValid(ent) and ent:IsPlayer() and ent:Alive()
            and (ent:GetNetVar("handcuffed", false) or (ent.organism and ent.organism.handcuffed)) and true or false
    end
    hg.IsCuffedLootable = IsCuffed

    --\\ fractured loot screen: the body / box reacts and the looter's arms move
        -- the thing that physically moves: a player's fake ragdoll, the
        -- ragdoll itself, a standing (cuffed) player or a prop / box
        local function LootBody(ent)
            if ent:IsPlayer() and IsValid(ent.FakeRagdoll) then return ent.FakeRagdoll end
            return ent
        end

        -- a small jolt, like something being pulled out of / pushed into a pocket
        function hg.LootShake(ent, ply, strength)
            local body = IsValid(ent) and LootBody(ent)
            if !IsValid(body) then return end
            strength = strength or 1

            if body:IsPlayer() then
                body:ViewPunch(Angle(math.Rand(-2, 2), math.Rand(-3, 3), math.Rand(-2, 2)) * strength)
                local dir = IsValid(ply) and (ply:GetPos() - body:GetPos()):GetNormalized() or VectorRand()
                dir.z = 0
                body:SetVelocity(dir * 35 * strength + VectorRand() * 10)
                return
            end

            -- held by the clothes: tugged at instead (sh_loot_pull.lua)
            if hg.LootPullTug and hg.LootPullTug(body, strength) then return end

            local toward = IsValid(ply) and (ply:WorldSpaceCenter() - body:WorldSpaceCenter()):GetNormalized() or vector_origin
            if body:IsRagdoll() then
                for _, name in ipairs({ "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Pelvis" }) do
                    local bone = body:LookupBone(name)
                    local phys = bone and body:GetPhysicsObjectNum(body:TranslateBoneToPhysBone(bone))
                    if IsValid(phys) then
                        local push = (VectorRand() * 0.7 + toward * 0.5 + vector_up * 0.3) * phys:GetMass() * 90 * strength
                        phys:ApplyForceCenter(push)
                        phys:Wake()
                    end
                end
            else
                local phys = body:GetPhysicsObject()
                if IsValid(phys) and phys:IsMoveable() then
                    phys:ApplyForceCenter((VectorRand() * 0.6 + vector_up * 0.5) * math.min(phys:GetMass(), 80) * 30 * strength)
                    phys:Wake()
                end
            end
        end

        -- everyone sees the looter's hand go in and come out (cl_frac_loot_menu.lua)
        local function LootPulse(ply, dir, model)
            ply:SetNWString("FracLootItem", model or "")
            ply:SetNWFloat("FracLootPulse", CurTime())
            ply:SetNWInt("FracLootPulseDir", dir)
        end

        -- while the loot screen is open your hands really hold what you're
        -- searching: the normal hands grab (weapon_hands_sh SetCarrying), kept
        -- up without RMB by hands.fracLootHold. Bodies are held by the torso.
        local TORSO = { "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Pelvis" }

        local function LootRelease(ply)
            if hg.LootPullStop then hg.LootPullStop(ply) end
            local hands = ply.fracLootHands
            ply.fracLootHands = nil
            if !IsValid(hands) then return end
            local held = hands.fracLootHold
            hands.fracLootHold = nil
            if held ~= nil and hands.CarryEnt == held and hands.SetCarrying then hands:SetCarrying() end
        end

        local function LootGrab(ply, ent)
            local hands = ply:GetActiveWeapon()
            if !IsValid(hands) or hands:GetClass() ~= "weapon_hands_sh" or !hands.SetCarrying then return end
            if ply:GetNetVar("handcuffed", false) or IsValid(ply.FakeRagdoll) then return end
            local body = LootBody(ent)
            if !IsValid(body) or body:IsPlayer() then return end -- a standing (cuffed) player can't be carried
            if IsValid(hands.CarryEnt) and hands.CarryEnt ~= body then return end -- already holding something else
            -- somebody on the floor is pulled up by the chest (sh_loot_pull.lua)
            if body:IsRagdoll() and hg.LootPullStart and hg.LootPullStart(ply, body) then
                if hands.GetFists and hands:GetFists() then hands:SetFists(false) end
                ply.fracLootTry = nil
                return
            end
            if hands.CanPickup and !hands:CanPickup(body) then return end

            local eye = select(1, hg.eye(ply))
            local bone, pos = 0, nil
            if body:IsRagdoll() then
                for _, name in ipairs(TORSO) do
                    local b = body:LookupBone(name)
                    local pb = b and body:TranslateBoneToPhysBone(b)
                    local phys = pb and pb >= 0 and body:GetPhysicsObjectNum(pb)
                    if IsValid(phys) then bone, pos = pb, phys:GetPos() break end
                end
            else
                -- a prop: wherever you're reaching for it
                local phys = body:GetPhysicsObject()
                if !IsValid(phys) or !phys:IsMoveable() then return end
                local tr = util.TraceLine({ start = eye, endpos = body:WorldSpaceCenter(), filter = { ply, hg.GetCurrentCharacter(ply) } })
                pos = (tr.Entity == body) and tr.HitPos or body:WorldSpaceCenter()
            end
            if !pos then return end

            if hands.GetFists and hands:GetFists() then hands:SetFists(false) end
            -- SetCarrying holds it at 70% of the distance given. Pulled in to
            -- about three quarters of the way, so the arms stay bent
            local dist = math.Clamp((eye - pos):Length() * 0.76, 32, 48) / 0.7
            hands:SetCarrying(body, bone, pos, dist)
            if hands.CarryEnt ~= body then return end
            hands.fracLootHold = body
            ply.fracLootHands = hands
        end

        -- both hands are needed: whatever you were holding is put away for the
        -- search and comes back out afterwards
        local function PutAway(ply)
            if IsValid(ply.FakeRagdoll) or !ply:HasWeapon("weapon_hands_sh") then return end
            local wep = ply:GetActiveWeapon()
            if IsValid(wep) and wep:GetClass() ~= "weapon_hands_sh" then
                if !IsValid(ply.fracLootWep) then ply.fracLootWep = wep end
                ply:SelectWeapon("weapon_hands_sh")
            end
        end

        local function TakeBack(ply)
            local wep = ply.fracLootWep
            ply.fracLootWep = nil
            if !IsValid(wep) or wep:GetOwner() ~= ply or !ply:Alive() or IsValid(ply.FakeRagdoll) then return end
            if ply.organism and ply.organism.otrub then return end
            local cur = ply:GetActiveWeapon()
            -- took something else out in the meantime: leave that
            if IsValid(cur) and cur:GetClass() ~= "weapon_hands_sh" then return end
            ply:SelectWeapon(wep:GetClass())
        end

        local function SetLooting(ply, ent)
            LootRelease(ply)
            local on = IsValid(ent)
            ply.fracLootEnt = on and ent or nil
            ply:SetNWEntity("FracLootEnt", on and ent or NULL)
            ply:SetNWBool("FracLootDig", false)
            if on then
                PutAway(ply)
                -- taken hold of once the hands are free and you are down there (Player Think below)
                ply.fracLootTry = CurTime() + 2.5
                ply.fracLootCheck = CurTime() + 0.35
            else
                ply.fracLootTry = nil
                TakeBack(ply)
            end
        end
        hg.SetLooting = SetLooting
    --//

    -- what the thing being moved looks like, for the hand that carries it
    local function LootModel(from, tab, key)
        local inv = from.inventory
        if tab == "Weapons" then
            local item = inv and inv.Weapons and inv.Weapons[key]
            if isentity(item) and IsValid(item) then return item:GetModel() end
            local stored = weapons.Get(key) or scripted_ents.Get(key)
            return stored and (stored.WorldModelExchange or stored.WorldModel or stored.Model)
        elseif tab == "Ammo" then
            return "models/items/boxsrounds.mdl"
        end
        local name
        if tab == "Armor" then
            name = from.armors and from.armors[key]
            name = name and "ent_armor_" .. name
        elseif tab == "Attachments" then
            name = inv and inv.Attachments and inv.Attachments[tonumber(key) or -1]
            name = isstring(name) and "ent_att_" .. name
        end
        local stored = name and scripted_ents.Get(name)
        return stored and (stored.Model or stored.WorldModel)
    end
    local function LootModelSafe(...)
        local mdl = LootModel(...)
        return isstring(mdl) and mdl or ""
    end

    --\\ a bomb hidden in here (weapon_traitor_ied.lua): whoever comes across it sets it off
        local IED = "weapon_traitor_ied"
        local IED_FUSE = 1.9 -- seconds of beeping; the ring adds 0.6
        util.AddNetworkString("frac_loot_bomb")
        local function IsTrap(ent, tab, key)
            return tab == "Weapons" and key == IED and ent.fracIED ~= nil
        end
        local function SpringTrap(ply, ent)
            local trap = ent.fracIED
            if !trap or trap.sprung then return end
            if ply == trap.owner then
                ply:Notify("That's where I put it. Better leave it alone.", 4)
                return
            end
            trap.sprung = true
            ply:ViewPunch(Angle(-4, math.Rand(-3, 3), 0))

            -- not at once: long enough to see what it is and know. The beeps close up,
            -- the phone rings (IEDExplode) and it goes, whether anybody stays or not
            net.Start("frac_loot_bomb")
                net.WriteEntity(ent)
                net.WriteFloat(CurTime() + IED_FUSE + 0.6)
            net.SendPVS(ent:GetPos())

            ent:EmitSound("buttons/button17.wav", 70, 90, 1)
            local ends = CurTime() + IED_FUSE
            local function Beep()
                if !IsValid(ent) then return end
                local left = ends - CurTime()
                if left <= 0 then
                    if hg.IEDExplode then hg.IEDExplode(trap.wep, ent, trap.owner) end
                    return
                end
                local k = 1 - left / IED_FUSE
                ent:EmitSound("buttons/blip1.wav", 72, 120 + 60 * k, 0.9)
                timer.Simple(math.max(math.min(0.42 - 0.34 * k, left), 0.03), Beep)
            end
            Beep()
        end

        function hg.HideIED(wep, ent, owner)
            local inv = ent:GetNetVar("Inventory")
            if !inv or ent:IsPlayer() then return false end
            ent.inventory = ent.inventory or inv
            ent.inventory.Weapons = ent.inventory.Weapons or {}
            ent.fracIED = { wep = wep, owner = owner }
            ent.inventory.Weapons[IED] = ent.inventory.Weapons[IED] or true
            ent:SetNetVar("Inventory", ent.inventory)
            return true
        end
    --//

    local function CanReach(ply, ent)
        if !IsValid(ent) then return false end
        if !ply:Alive() or (ply.organism and ply.organism.otrub) then return false end
        if ent == ply then return false end
        if ent:IsPlayer() and !IsValid(ent.FakeRagdoll) and !IsCuffed(ent) then return false end
        if ent:GetPos():Distance(ply:GetPos()) > 125 then return false end
        return true
    end

    net.Receive("ply_take_item", function(len, ply)
        if (ply.cooldown_takeitem or 0) > CurTime() then return end
        ply.cooldown_takeitem = CurTime() + 0.2

        local tab = net.ReadString()
        local key = net.ReadString()
        local ent = net.ReadEntity()

        local Take = TakeItem[tab]
        if !Take or !CanReach(ply, ent) then return end
        if IsTrap(ent, tab, key) then SpringTrap(ply, ent) return end

        local model = LootModelSafe(ent, tab, key)
        Take(ply, ent, key)

        ply:SetNetVar("Inventory", ply.inventory)
        ent:SetNetVar("Inventory", ent.inventory)
        FlashlightGone(ent)
        ply:SyncArmor()
        ent:SyncArmor()

        hg.LootShake(ent, ply, 1)
        if hg.LootSpot then ply:SetNWInt("FracLootSpot", hg.LootSpot(tab, key)) end
        LootPulse(ply, 1, model)
    end)

    -- something was dug out of a pocket. Only matters when it is the bomb
    util.AddNetworkString("frac_loot_found")
    net.Receive("frac_loot_found", function(len, ply)
        if (ply.fracFoundCd or 0) > CurTime() then return end
        ply.fracFoundCd = CurTime() + 0.1
        local ent = net.ReadEntity()
        if !CanReach(ply, ent) or ply.fracLootEnt ~= ent then return end
        if ent.fracIED then SpringTrap(ply, ent) end
    end)
--//

--\\ Put item (fractured loot screen): from your inventory into the body / box
    -- (ply, ent, key) -> true when something moved
    local PutItem = {}

    PutItem["Weapons"] = function(ply, ent, class)
        if BlackList[class] then return end
        ply.inventory = ply.inventory or {}
        ply.inventory.Weapons = ply.inventory.Weapons or {}
        ent.inventory = ent.inventory or {}
        ent.inventory.Weapons = ent.inventory.Weapons or {}
        local Weapons = ent.inventory.Weapons

        -- inventories are keyed by class: one of each
        if Weapons[class] then return end

        -- virtual items (sling, flashlight...) are just a flag
        if VirtualItems[class] then
            if !ply.inventory.Weapons[class] then return end
            if ent:IsPlayer() then return end -- players rebuild these from what they wear
            ply.inventory.Weapons[class] = nil
            Weapons[class] = true
            return true
        end

        local wep = ply:GetWeapon(class)
        if !IsValid(wep) or wep.NoDrop or wep.bigNoDrop then return end

        if ply:GetActiveWeapon() == wep then
            ply:SelectWeapon("weapon_hands_sh")
        end

        if ent:IsPlayer() then
            -- into a (fake / cuffed) player's pockets: they really have it
            if ent:HasWeapon(class) then return end
            ply:DropWeapon(wep)
            if !IsValid(wep) then return end
            wep.DontEquipInstantly = true
            ent:PickupWeapon(wep)
            if wep:GetOwner() ~= ent then
                -- they can't carry it (class rules etc.): it goes back to you
                ply:PickupWeapon(wep)
                hg.RenewInv(ply)
                return
            end
            hg.RenewInv(ent)
        else
            -- a body or box keeps the weapon's state; it is made again when taken
            Weapons[class] = wep.GetInfo and wep:GetInfo() or true
            ply:StripWeapon(class)
        end

        hg.RenewInv(ply)
        return true
    end

    PutItem["Ammo"] = function(ply, ent, ammoID)
        ammoID = tonumber(ammoID)
        if !ammoID then return end
        local count = ply:GetAmmoCount(ammoID)
        if count <= 0 then return end

        if ent:IsPlayer() then
            ent:GiveAmmo(count, game.GetAmmoName(ammoID), true)
        else
            ent.inventory = ent.inventory or {}
            ent.inventory.Ammo = ent.inventory.Ammo or {}
            ent.inventory.Ammo[ammoID] = (ent.inventory.Ammo[ammoID] or 0) + count
        end
        ply:SetAmmo(0, ammoID)
        return true
    end

    PutItem["Attachments"] = function(ply, ent, index)
        index = tonumber(index)
        local mine = ply.inventory and ply.inventory.Attachments
        local att = index and mine and mine[index]
        if !att then return end

        ent.inventory = ent.inventory or {}
        ent.inventory.Attachments = ent.inventory.Attachments or {}
        local free = 1
        while ent.inventory.Attachments[free] ~= nil do free = free + 1 end
        ent.inventory.Attachments[free] = att
        mine[index] = nil
        return true
    end

    util.AddNetworkString("frac_loot_put")
    util.AddNetworkString("frac_loot_close")
    util.AddNetworkString("frac_loot_dig")

    net.Receive("frac_loot_put", function(len, ply)
        if (ply.cooldown_takeitem or 0) > CurTime() then return end
        ply.cooldown_takeitem = CurTime() + 0.2

        local tab = net.ReadString()
        local key = net.ReadString()
        local ent = net.ReadEntity()

        local Put = PutItem[tab]
        if !Put or !CanReach(ply, ent) then return end
        if ply.fracLootEnt ~= ent then return end -- only into what you have open
        if !ent.inventory and !ent:GetNetVar("Inventory") then return end
        ent.inventory = ent.inventory or ent:GetNetVar("Inventory")

        local model = LootModelSafe(ply, tab, key)
        if tab == "Ammo" and ply:GetAmmoCount(tonumber(key) or -1) <= 0 then model = "" end
        if !Put(ply, ent, key) then return end

        ply:SetNetVar("Inventory", ply.inventory)
        ent:SetNetVar("Inventory", ent.inventory)
        FlashlightGone(ply)

        hg.LootShake(ent, ply, 0.8)
        if hg.LootSpot then ply:SetNWInt("FracLootSpot", hg.LootSpot(tab, key)) end
        LootPulse(ply, -1, model)
    end)

    -- searching right now (others see the hands dig only then)
    net.Receive("frac_loot_dig", function(len, ply)
        if (ply.fracLootDigCd or 0) > CurTime() and ply:GetNWBool("FracLootDig", false) == false then return end
        ply.fracLootDigCd = CurTime() + 0.1
        ply:SetNWBool("FracLootDig", net.ReadBool() and ply.fracLootEnt ~= nil)
        ply:SetNWInt("FracLootSpot", net.ReadUInt(4))
    end)

    net.Receive("frac_loot_close", function(len, ply)
        SetLooting(ply, nil)
    end)

    -- let go when you walk off, die or pass out
    hook.Add("Player Think", "frac-loot-letgo", function(ply)
        local ent = ply.fracLootEnt
        if ent == nil then return end
        if (ply.fracLootCheck or 0) > CurTime() then return end
        ply.fracLootCheck = CurTime() + 0.25
        if !IsValid(ent) or !CanReach(ply, ent) then SetLooting(ply, nil) return end
        if ply.fracLootTry then
            if ply.fracLootHands or ply.fracLootTry < CurTime() then ply.fracLootTry = nil return end
            PutAway(ply) -- a weapon that was still busy refuses the first time
            LootGrab(ply, ent)
        end
    end)
    hook.Add("PostPlayerDeath", "frac-loot-letgo", function(ply)
        if ply.fracLootEnt ~= nil then SetLooting(ply, nil) end
    end)
--//

--\\ Open inventory
    util.AddNetworkString("should_open_inv")

    local playerMeta = FindMetaTable("Player")

    function playerMeta:OpenInventory(ent)
        hook.Run("ZB_InventoryOpened", self, ent)
        if !IsValid(ent) then return end
        if ent:IsPlayer() and !IsValid(ent.FakeRagdoll) and !IsCuffed(ent) then return end

        if ent:IsPlayer() then hg.RenewInv(ent) end
        hg.RenewInv(self)
        self.cooldown_takeitem = CurTime() + 0.3

        -- the looter takes hold of the body / box (arms: cl_frac_loot_menu.lua)
        if hg.SetLooting then hg.SetLooting(self, ent) end
        if hg.LootShake and (ent:IsPlayer() or ent:IsRagdoll()) then hg.LootShake(ent, self, 0.6) end

        net.Start("should_open_inv")
            net.WriteEntity(ent)
        net.Send(self)
    end

    function playerMeta:GetLookTrace()
        if !IsValid(self) or !self:Alive() then return end

        local ent = IsValid(self.FakeRagdoll) and self.FakeRagdoll or self
        local att = ent:GetAttachment(ent:LookupAttachment("eyes"))
        if !att then return false end

        return util.TraceLine({
            start = att.Pos,
            endpos = att.Pos + self:EyeAngles():Forward() * 80,
            filter = ent
        })
    end

    -- standing: RMB + E, in fake: ALT + SHIFT
    hook.Add("Player Think", "loot-fellows", function(ply)
        if !ply:Alive() then return end

        local use
        if IsValid(ply.FakeRagdoll) then
            use = ply:KeyDown(IN_WALK) and ply:KeyDown(IN_SPEED) and !ply:KeyDown(IN_ATTACK) and !ply:KeyDown(IN_ATTACK2)
        else
            -- Alt+E is the hands-weapon choke. Do not also open the search
            -- menu when the same E press is carrying Alt.
            use = ply:KeyDown(IN_ATTACK2) and ply:KeyDown(IN_USE) and not ply:KeyDown(IN_WALK)
        end

        if !use then ply.keypressed = false return end
        if ply.keypressed then return end

        local trace = hg.eyeTrace(ply, 60)
        if !trace then return end

        local ent = trace.Entity
        ent = IsValid(hg.RagdollOwner(ent)) and hg.RagdollOwner(ent) or ent

        -- Only unconscious people can be searched. Conscious players get a
        -- private denial message for the person trying to search them.
        if IsValid(ent) and ent:IsPlayer() and ent:Alive() and ent.organism and not ent.organism.otrub and not IsCuffed(ent) then
            ply:ChatPrint("Can't search while they're conscious.")
            ply.keypressed = true
            return
        end

        local _, _, canloot = hook.Run("ZB_CanLootInventory", ply, ent)
        if canloot == false then
            ply.keypressed = true
            return
        end

        hook.Run("ZB_InventoryChecked", ply, ent)

        if !IsValid(ent) or !ent:GetNetVar("Inventory") then return end

        ply:OpenInventory(ent)
        ply.keypressed = true
    end)
--//

--[[ scug :p ZTEAM FOREVER! support us pls
░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░
░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░░▒▒░░░░░░░░▒▒▒▒▒▒▒▒░░░░░
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░░░░░░░░░░░░░░░░░░▒░░░░░░
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░░░░░░░░░░░░▒░░░░░░░░░░▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░░░░░░░░░▓▓████▓▓▒░▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░▒▓██░░░░░░░░░░▒██▓▒░▓▓███▓▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░▒▓▒▓█▓░░░░░░░░░░██▓▓▓████████▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░▓████▓░░░░░░░░░░▒█████████████▓▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░▓████▓░░░░░░░░░░░▒█████████████▓▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒░░▓███▓▒░░▒▓▓█▓░░░░░░▒████████████▓▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒░░▒▒░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▓███████▓▓▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒░░░░░░░▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒
--]]
