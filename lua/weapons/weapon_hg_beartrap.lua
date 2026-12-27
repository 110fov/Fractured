
if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_slam"
SWEP.PrintName = "Beartrap"
SWEP.Category = "ZCity Other"
SWEP.Instructions = "A heavy steel bear trap designed to immobilize targets on contact. Once triggered, it clamps down with strong force, restricting movement and dealing damage over time. Hold LMB to Deploy."
SWEP.Spawnable = true
SWEP.AdminOnly = true

SWEP.WorldModel = "models/stiffy360/beartrap.mdl"
SWEP.ViewModel = ""

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID( "vgui/wep_mann_hmcd_trap" )
    SWEP.IconOverride = "vgui/wep_mann_hmcd_trap"
    SWEP.BounceWeaponIcon = false
end

SWEP.offsetVec = Vector(5.7, -4, 0)
SWEP.offsetAng = Angle(0,45,180)

function SWEP:DrawTrap(body)
    self.model = IsValid(self.model) and self.model or ClientsideModel("models/stiffy360/beartrap.mdl")
    local trap = self.model
    if not IsValid(trap) then return end

    trap:SetNoDraw(true)
    trap:SetModelScale(self.ModelScale or 1)
    if IsValid(body) then
        local boneid = body:LookupBone("ValveBiped.Bip01_R_Hand")
        local matrix = boneid and body:GetBoneMatrix(boneid)
        if not matrix then return end
        local pos, ang = LocalToWorld(self.offsetVec, self.offsetAng, matrix:GetTranslation(), matrix:GetAngles())
        trap:SetRenderOrigin(pos)
        trap:SetRenderAngles(ang)
    else
        trap:SetRenderOrigin(self:GetPos())
        trap:SetRenderAngles(self:GetAngles())
    end

    -- shut while it is carried
    local seq = trap:LookupSequence("ClosedIdle")
    if seq and seq >= 0 and trap:GetSequence() ~= seq then trap:ResetSequence(seq) end
    trap:SetupBones()
    trap:DrawModel()
end

function SWEP:DrawWorldModel()
    if IsValid(self:GetOwner()) then return end -- in the hands: DrawWorldModel2
    self:DrawTrap()
end

-- The base this is built on carries a SLAM: its skeleton moves the hands, but the
-- mine itself was drawn too, stuck to the trap. The skeleton stays, unseen.
function SWEP:DrawWorldModel2()
    local owner = self:GetOwner()
    if not IsValid(owner) then self:DrawTrap() return end
    local blend = render.GetBlend()
    render.SetBlend(0)
    local base = weapons.GetStored("weapon_tpik_base")
    if base and base.DrawWorldModel2 then base.DrawWorldModel2(self) end
    render.SetBlend(blend)
    self:DrawTrap(hg.GetCurrentCharacter(owner))
end
function SWEP:OnRemove()
    if IsValid(self.model) then self.model:Remove() end
    self.model = nil
    if IsValid(self.worldModel) then self.worldModel:Remove() end
end

function SWEP:PlaceSLAM(pos, ang, tr)
    ang:RotateAroundAxis(ang:Right(), -90)
    ang:RotateAroundAxis(ang:Up(), 0)

    local ent = ents.Create("beartrap")
    -- The beartrap entity script is not always installed; without it
    -- ents.Create returns NULL and the calls below throw.
    if not IsValid(ent) then return end

    ent:SetAngles(ang)
    ent:SetPos(pos)
    ent:Spawn()

    if IsValid(tr.Entity) then
        -- infinite weld: the trap must stay staked to the ground while someone is caught
        constraint.Weld(ent, tr.Entity, 0, tr.PhysicsBone or 0, 0, true, true)
    elseif tr.HitWorld then
        -- On world ground IsValid(tr.Entity) is false, so the trap used to be a
        -- loose prop the victim could drag away. Stake it: freeze it in place.
        local phys = ent:GetPhysicsObject()
        if IsValid(phys) then phys:EnableMotion(false) end
    end
    ent.owner = self:GetOwner()
    ent.poisoned2 = self.poisoned2

    self.Tries = (self.Tries or 1) - 1
    self:SetNextPrimaryFire(CurTime()+0.5)
    if self.Tries <= 0 then
        self:Remove()
    end
end

function SWEP:Initialize()
    self:SetHoldType("slam")
    self.WorldModel = self.WorldModel
    self.Tries = 1
end

function SWEP:OnVarChanged(name, old, new)
    if not new then return end
    self.WorldModel = "models/stiffy360/beartrap.mdl"
    self.offsetVec = Vector(1.5, -12, -1)
    self.offsetAng = Angle(180, 80, 30)
end