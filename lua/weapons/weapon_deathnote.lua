if SERVER then AddCSLuaFile() end

DEFINE_BASECLASS("weapon_tpik1_base")

SWEP.Base = "weapon_tpik1_base"
SWEP.PrintName = "Death Note"
SWEP.Category = "ZCity Anims items"
SWEP.Instructions = "Death Note"
SWEP.Spawnable = false -- hidden from the spawn menu: no spawn menu icon
SWEP.AdminOnly = false

SWEP.Slot = 1
SWEP.SlotPos = 1

SWEP.ViewModel = ""
SWEP.WorldModel = "models/death_note/deathnote_open1.mdl"
SWEP.HoldType = "normal"

SWEP.setrhik = true
SWEP.setlhik = true

SWEP.WorkWithFake = false

SWEP.LHPos = Vector(0,-6.6,0)
SWEP.LHAng = Angle(0,0,180)

SWEP.RHPosOffset = Vector(0,0,-7.6)
SWEP.RHAngOffset = Angle(0,15,-90)

SWEP.LHPosOffset = Vector(0,0,-0.4)
SWEP.LHAngOffset = Angle(5,0,15)

SWEP.handPos = Vector(0,0,0)
SWEP.handAng = Angle(0,0,0)

SWEP.UsePistolHold = false

SWEP.WeaponPos = Vector(5,-4,-1)
SWEP.WeaponAng = Angle(90,0,4)

SWEP.offsetVec = SWEP.WeaponPos
SWEP.offsetAng = SWEP.WeaponAng

SWEP.TextPos = Vector(0.5, 3.2, 4) -- Adjust these in-game with developer 1
SWEP.TextAng = Angle(270, 0, 90)
SWEP.TextScale = 0.05

SWEP.HeadPosOffset = Vector(15,1.7,-5)
SWEP.HeadAngOffset = Angle(-90,0,-90)

SWEP.BaseBone = "ValveBiped.Bip01_Head1"

SWEP.HoldLH = "normal"
SWEP.HoldRH = "normal"

SWEP.HoldClampMax = 35
SWEP.HoldClampMin = 35

SWEP.ModelScale = 0.6

if CLIENT then
    SWEP.WepSelectIcon = Material("vgui/hud/tfa_iw7_tactical_knife") -- Placeholder or generic
    SWEP.BounceWeaponIcon = false
end

-- Network string for killing
if SERVER then
    util.AddNetworkString("DeathNote_Kill")
    util.AddNetworkString("DeathNote_OpenMenu")
end

-- Custom DrawWorldModel to handle positioning like weapon_bandage_sh.lua
-- Removed because weapon_tpik1_base handles it

function SWEP:DrawWorldModel()
    BaseClass.DrawWorldModel(self)
    
    if not IsValid(self.model) then return end
    
    local pos, ang = self.model:GetPos(), self.model:GetAngles()
    local textPos = pos + ang:Forward() * self.TextPos.x + ang:Right() * self.TextPos.y + ang:Up() * self.TextPos.z
    local textAng = ang * 1
    textAng:RotateAroundAxis(textAng:Forward(), self.TextAng.r)
    textAng:RotateAroundAxis(textAng:Right(), self.TextAng.p)
    textAng:RotateAroundAxis(textAng:Up(), self.TextAng.y)
    
    cam.Start3D2D(textPos, textAng, self.TextScale)
        if GetConVar("developer"):GetInt() == 1 then
            surface.SetDrawColor(255, 0, 0, 100)
            surface.DrawRect(0, 0, 100, 100)
            draw.SimpleText("Debug Box", "Default", 5, 5, Color(255, 255, 255, 255))
        end
        
        local name1 = self:GetNWString("WrittenName1", "")
        if name1 ~= "" then
            draw.SimpleText(name1, "DermaLarge", 5, 5, Color(0, 0, 0, 255))
        end
        
        local name2 = self:GetNWString("WrittenName2", "")
        if name2 ~= "" then
            draw.SimpleText(name2, "DermaLarge", 5, 35, Color(0, 0, 0, 255))
        end
    cam.End3D2D()
end


function SWEP:Initialize()
    if SERVER then
        self:SetNWInt("UsedCount", 0)
    end
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.5)
    if CLIENT then
        if self:GetOwner() ~= LocalPlayer() then return end
        
        -- Check usage limit
        if self:GetNWInt("UsedCount", 0) >= 2 then
            chat.AddText(Color(255, 50, 50), "The Death Note has run out of pages...")
            return
        end
        
        -- Find nearby players
        local nearbyPlayers = {}
        for _, ply in ipairs(player.GetAll()) do
            if ply ~= LocalPlayer() and ply:Alive() and ply:GetPos():DistToSqr(LocalPlayer():GetPos()) < 300*300 then
                -- Check if already written
                local alreadyWritten = false
                if self:GetNWString("WrittenName1") == ply:Nick() then alreadyWritten = true end
                if self:GetNWString("WrittenName2") == ply:Nick() then alreadyWritten = true end
                
                if not alreadyWritten then
                    table.insert(nearbyPlayers, ply)
                end
            end
        end

        if #nearbyPlayers == 0 then
            chat.AddText(Color(255, 50, 50), "No one nearby to write...")
            return
        end

        -- Create UI
        if IsValid(self.MenuFrame) then self.MenuFrame:Remove() end

        local frame = vgui.Create("DFrame")
        frame:SetSize(300, 400)
        frame:Center()
        frame:SetTitle("Death Note")
        frame:MakePopup()
        self.MenuFrame = frame

        local scroll = vgui.Create("DScrollPanel", frame)
        scroll:Dock(FILL)

        for _, ply in ipairs(nearbyPlayers) do
            local btn = scroll:Add("DButton")
            btn:SetText(ply:Nick())
            btn:Dock(TOP)
            btn:DockMargin(0, 0, 0, 5)
            btn:SetTall(30)
            btn.DoClick = function()
                net.Start("DeathNote_Kill")
                net.WriteEntity(ply)
                net.SendToServer()
                frame:Close()
                chat.AddText(Color(255, 50, 50), "Name written: " .. ply:Nick())
            end
        end
    end
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 0.5)
    if CLIENT then
        if IsValid(self.MenuFrame) then
            self.MenuFrame:Close()
        end
    end
end

if SERVER then
    net.Receive("DeathNote_Kill", function(len, ply)
        local target = net.ReadEntity()
        if not IsValid(target) or not target:IsPlayer() or not target:Alive() then return end
        
        -- Verify distance again on server
        if target:GetPos():DistToSqr(ply:GetPos()) > 500*500 then return end

        local weapon = ply:GetActiveWeapon()
        if not IsValid(weapon) or weapon:GetClass() ~= "weapon_deathnote" then return end

        if weapon:GetNWInt("UsedCount", 0) >= 2 then return end
        
        -- Check if already written server-side
        if weapon:GetNWString("WrittenName1") == target:Nick() or weapon:GetNWString("WrittenName2") == target:Nick() then return end

        local count = weapon:GetNWInt("UsedCount", 0) + 1
        weapon:SetNWInt("UsedCount", count)
        
        weapon:SetNWString("WrittenName" .. count, target:Nick())

        ply:EmitSound("ambient/machines/keyboard7_clicks.wav") -- Scribble sound effect placeholder

        timer.Create("DeathNote_Kill_" .. target:EntIndex() .. "_" .. CurTime(), 40, 1, function()
            if not IsValid(target) or not target:Alive() then return end
            
            -- Check for loaded gun for suicide
            local loadedGun = nil
            for _, wep in ipairs(target:GetWeapons()) do
                local class = wep:GetClass()
                -- Check if weapon has ammo in clip and is not a tool/physgun
                if wep:Clip1() > 0 and not string.find(class, "tool") and not string.find(class, "phys") and class ~= "weapon_physcannon" then
                    loadedGun = wep
                    break
                end
            end

            if loadedGun then
                local activeWep = target:GetActiveWeapon()
                local delay = 0.1
                
                if not IsValid(activeWep) or activeWep:GetClass() ~= loadedGun:GetClass() then
                    target:SelectWeapon(loadedGun:GetClass())
                else
                    delay = 0 -- Instant if already equipped
                end
                
                timer.Simple(delay, function()
                    if not IsValid(target) or not target:Alive() then return end
                    target:ConCommand("suicide")
                    
                    timer.Simple(1, function()
                        if not IsValid(target) or not target:Alive() then return end
                        target:ConCommand("+attack")
                        timer.Simple(0.1, function()
                            if IsValid(target) then target:ConCommand("-attack") end
                        end)
                    end)
                end)

                -- Failsafe kill 5 seconds after death event (Heart Stop)
                timer.Simple(5, function()
                    if IsValid(target) and target:Alive() then
                        target:EmitSound("physics/flesh/flesh_impact_bullet1.wav", 100, 100)
                        
                        local org = target.organism
                        if org then
                            org.heart = 1
                            org.painadd = (org.painadd or 0) + 1000
                            org.shock = (org.shock or 0) + 1000
                        end
                        
                        local dmg = DamageInfo()
                        dmg:SetDamage(1000)
                        dmg:SetDamageType(DMG_SHOCK)
                        dmg:SetAttacker(ply)
                        dmg:SetInflictor(weapon)
                        target:TakeDamageInfo(dmg)
                    end
                end)
                return
            end

            local deathType = math.random(1, 4)
            local org = target.organism

            if deathType == 1 then
                -- Head Explosion
                target:EmitSound("physics/flesh/flesh_bloody_break.wav", 100, 100)
                
                local effectdata = EffectData()
                effectdata:SetOrigin(target:GetBonePosition(target:LookupBone("ValveBiped.Bip01_Head1") or 0))
                effectdata:SetScale(10)
                util.Effect("BloodImpact", effectdata)
                
                if org then
                    org.brain = 1
                    org.skull = 1
                    org.painadd = (org.painadd or 0) + 1000
                end
                
                local dmg = DamageInfo()
                dmg:SetDamage(1000)
                dmg:SetDamageType(DMG_BLAST)
                dmg:SetAttacker(ply)
                dmg:SetInflictor(weapon)
                dmg:SetDamageForce(Vector(0, 0, 1000))
                target:TakeDamageInfo(dmg)

            elseif deathType == 2 then
                -- Disembowelment
                target:EmitSound("physics/flesh/flesh_squishy_impact_hard1.wav", 100, 80)
                
                if org then
                    org.intestines = 1
                    org.stomach = 1
                    org.internalBleed = (org.internalBleed or 0) + 5
                    org.painadd = (org.painadd or 0) + 1000

                    -- attach the gore now: the lethal slash below only routes
                    -- to the intestines box when the trace geometry happens
                    -- to pass through it, and this death type must always
                    -- disembowel.
                    if not target.IntestinesGibbed and hg and hg.AttachStomachGore then
                        local attachTarget = (IsValid(target.FakeRagdoll) and target.FakeRagdoll) or target
                        hg.AttachStomachGore(attachTarget)
                        target.IntestinesGibbed = true
                    end
                end

                local dmg = DamageInfo()
                dmg:SetDamage(1000)
                dmg:SetDamageType(DMG_SLASH)
                dmg:SetAttacker(ply)
                dmg:SetInflictor(weapon)
                target:TakeDamageInfo(dmg)

            elseif deathType == 3 then
                -- Engulfed in Flames
                target:Ignite(30)
                
                if org then
                    org.burns = (org.burns or 0) + 100
                    org.painadd = (org.painadd or 0) + 1000
                end
                
                local dmg = DamageInfo()
                dmg:SetDamage(100) -- Fire will do more
                dmg:SetDamageType(DMG_BURN)
                dmg:SetAttacker(ply)
                dmg:SetInflictor(weapon)
                target:TakeDamageInfo(dmg)

            elseif deathType == 4 then
                -- Heart Stop
                target:EmitSound("physics/flesh/flesh_impact_bullet1.wav", 100, 100)
                
                if org then
                    org.heart = 1
                    org.painadd = (org.painadd or 0) + 1000
                    org.shock = (org.shock or 0) + 1000
                end
                
                local dmg = DamageInfo()
                dmg:SetDamage(1000)
                dmg:SetDamageType(DMG_SHOCK)
                dmg:SetAttacker(ply)
                dmg:SetInflictor(weapon)
                target:TakeDamageInfo(dmg)
            end
            
            -- Failsafe kill 5 seconds after death event
            timer.Simple(5, function()
                if IsValid(target) and target:Alive() then
                    target:EmitSound("physics/flesh/flesh_impact_bullet1.wav", 100, 100)
                    
                    if org then
                        org.heart = 1
                        org.painadd = (org.painadd or 0) + 1000
                        org.shock = (org.shock or 0) + 1000
                    end
                    
                    local dmg = DamageInfo()
                    dmg:SetDamage(1000)
                    dmg:SetDamageType(DMG_SHOCK)
                    dmg:SetAttacker(ply)
                    dmg:SetInflictor(weapon)
                    target:TakeDamageInfo(dmg)
                end
            end)
        end)
    end)
end
