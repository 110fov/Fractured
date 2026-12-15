if SERVER then AddCSLuaFile() end
if SERVER then game.AddParticles("particles/cig_smoke.pcf") PrecacheParticleSystem("cig_smoke") end
if CLIENT then game.AddParticles("particles/cig_smoke.pcf") end
SWEP.Base = "weapon_tpik_base"
SWEP.PrintName = "Cigarette"
SWEP.Instructions = "Smoke"
SWEP.Category = "ZCity Anims items"
SWEP.Spawnable = false -- hidden from the spawn menu: no spawn menu icon
SWEP.AdminOnly = false
SWEP.Primary.Wait = 1
SWEP.Primary.Next = 0
SWEP.HoldType = "normal"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/stalker/cigarette/w_cigarettestandalone.mdl"
SWEP.WorldModelReal = "models/weapons/stalker/cigarette/v_cigarettestandalone.mdl"
SWEP.WorldModelExchange = false
SWEP.weaponPos = Vector(-10,0,0)
SWEP.weaponAng = Angle(180,90,90)
SWEP.modelscale = 1
SWEP.modelscale2 = 1
SWEP.basebone = 1
SWEP.ViewBobCamBone = "ValveBiped.Bip01_R_Hand"
SWEP.ViewBobCamBase = "ValveBiped.Bip01_R_Hand"
if CLIENT then
    SWEP.BounceWeaponIcon = false
end
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.Slot = 3
SWEP.SlotPos = 1
SWEP.WorkWithFake = true
SWEP.Primary.Ammo = ""
SWEP.Secondary.Ammo = ""
SWEP.Primary.ClipSize = -1
SWEP.Secondary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Secondary.DefaultClip = -1
SWEP.FallSnd = "snd_jack_hmcd_foodbounce.wav"
SWEP.DeploySnd = "snd_jack_hmcd_foodbounce.wav"
function SWEP:SetupDataTables()
    self:NetworkVar("Float",0,"Holding")
end
function SWEP:InitAdd()
    self:SetHold(self.HoldType)
    local model = self.WorldModel
    self:SetModel(model)
    self.WorldModel = model
    self.WorldModelExchange = model
    if SERVER then
        self:PhysicsInit(SOLID_VPHYSICS)
        if IsValid(self:GetPhysicsObject()) then
            self:GetPhysicsObject():Wake()
        end
    end
end
SWEP.HoldClampMax = 50
SWEP.HoldClampMin = -50
SWEP.setlh = true
SWEP.setrh = false
SWEP.HoldPos = Vector(4,8,0)
SWEP.HoldPosTarget = Vector(4,8,0)
SWEP.HoldAng = Angle(0,0,0)
function SWEP:ThinkAdd()
    local cur = self.HoldPos or vector_origin
    local tar = self.HoldPosTarget or vector_origin
    local t = math.Clamp(FrameTime() * 8,0,1)
    self.HoldPos = LerpVector(t,cur,tar)
end
if CLIENT then
function SWEP:StartSmoke()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    owner:StopParticles()
    local attach = owner:LookupAttachment("mouth") or owner:LookupAttachment("eyes") or 0
    ParticleEffectAttach("cig_smoke", PATTACH_POINT_FOLLOW, owner, attach)
end
function SWEP:StopSmoke()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    owner:StopParticles()
end
end
SWEP.AnimList = {
    ["deploy"] = {"draw",8,false},
    ["attack"] = {"eat",12,false},
    ["idle"] = {"idle",36,true}
}
SWEP.HoldAng = Angle(0,0,0)
local function NicotineCravingMessage(level)
    local b1 = {
        "I need another hit of the cigs. I can't control it",
        "I could use a smoke right now",
        "I can't focus without a drag"
    }
    local b2 = {
        "I need it. I need a cigarette",
        "My hands are shaking, I need a smoke",
        "The craving is getting worse"
    }
    local b3 = {
        "I can't stop. I need a cigarette now",
        "I need nicotine. Right now",
        "I can't control it anymore"
    }
    local pool = b1
    if level >= 0.6 then pool = b2 end
    if level >= 0.8 then pool = b3 end
    return pool[math.random(1,#pool)]
end
function SWEP:Initialize()
    self:SetHold(self.HoldType)
end
function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 12)
    if SERVER then
        local ply = self:GetOwner()
        if IsValid(ply) then ply:EmitSound("weapons/stalker/cigstandalone/ciga0"..math.random(1,6)..".ogg",80) end
        self:PlayAnim("attack",12,false)
        if IsValid(ply) then
            self.attacking = true
            local org = ply.organism
            if org then
                org.happiness = math.min((org.happiness or 0) + 0.15, 1)
                org.relief = math.min((org.relief or 0) + 0.1, 1)
                org.anxiety = math.max((org.anxiety or 0) - 0.05, 0)
            end
            local lvl = ply:GetNetVar("nicotine_addiction",0)
            ply:SetNetVar("nicotine_addiction", math.min(lvl + 0.05, 1))
            ply:SetNetVar("last_nicotine_hit", CurTime())
            if hg and hg.achievements and hg.achievements.SetPlayerAchievement then
                hg.achievements.SetPlayerAchievement(ply, "smoke_cigarette", 1)
            end
            timer.Simple(1, function()
                if not IsValid(ply) then return end
                local last = ply:GetNetVar("last_nicotine_hit", 0)
                local level = ply:GetNetVar("nicotine_addiction", 0)
                if CurTime() - last >= 1 then
                    local msg = NicotineCravingMessage(level)
                    net.Start("emotion_thought")
                    net.WriteString(msg)
                    net.WriteFloat(math.min(level * 2, 3))
                    net.WriteUInt(8, 8)
                    net.Send(ply)
                end
            end)
            timer.Remove("cig_attack_end"..self:EntIndex())
            timer.Create("cig_attack_end"..self:EntIndex(), 12, 1, function()
                if not IsValid(self) then return end
                self.attacking = false
                self.setrh = false
                self.HoldPosTarget = Vector(4,8,0)
                self:PlayAnim("idle",36,true)
            end)
        end
    end
    self.setrh = true
    self.HoldPosTarget = Vector(-1,0,0.5)
    if CLIENT then
        local dur = (self.AnimList and self.AnimList["attack"] and self.AnimList["attack"][2]) or 12
        timer.Simple(4, function()
            if IsValid(self) then self:StartSmoke() end
        end)
        timer.Simple(dur, function()
            if IsValid(self) then self:StopSmoke() end
        end)
        timer.Simple(dur, function()
            if IsValid(self) then self.setrh = false self.HoldPosTarget = Vector(4,8,0) end
        end)
    end
    local vm = self:GetOwner():GetViewModel()
    if IsValid(vm) then
        self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
    end
end
function SWEP:Deploy()
    self.HoldPos = Vector(4,8,0)
    self.HoldPosTarget = Vector(4,8,0)
    self:PlayAnim("deploy",8,false)
    self.setrh = false
    if SERVER then
        self.attacking = false
        timer.Remove("cig_attack_end"..self:EntIndex())
    end
    timer.Simple(8,function()
        if IsValid(self) then self:PlayAnim("idle",36,true) end
    end)
    local vm = self:GetOwner():GetViewModel()
    if IsValid(vm) then
        self:SendWeaponAnim(ACT_VM_DRAW)
    end
end
function SWEP:Holster(wep)
    if CLIENT then self:StopSmoke() end
    self.setrh = false
    if SERVER then
        self.attacking = false
        timer.Remove("cig_attack_end"..self:EntIndex())
    end
    return true
end
function SWEP:DropUsed()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local prop = ents.Create("prop_physics")
    local pos = owner:GetShootPos()
    pos = pos + owner:GetForward() * -15
    pos = pos + owner:GetRight() * 20
    pos = pos + owner:GetUp() * -15
    prop:SetModel("models/weapons/stalker/cigarette/w_cigarettestandalone.mdl")
    prop:SetOwner(owner)
    prop:SetPos(pos)
    prop:Spawn()
    prop:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    timer.Simple(60,function() if IsValid(prop) then prop:Remove() end end)
end
function SWEP:OnRemove()
    if CLIENT then self:StopSmoke() end
    if SERVER then
        self.attacking = false
        timer.Remove("cig_attack_end"..self:EntIndex())
    end
end
