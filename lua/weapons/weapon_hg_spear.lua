if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Spear"
SWEP.Instructions = "A spear is an effective weapon to attack at a distance.\n\nLMB to attack.\nRMB to block.\nRMB + LMB to throw."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/distac/spear_wood.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_me_fubar.mdl"
SWEP.WorldModelExchange = "models/distac/spear_wood.mdl"
SWEP.ViewModel = ""

SWEP.NoHolster = true

SWEP.HoldType = "revolver"

SWEP.weight = 3
SWEP.HoldPos = Vector(-11,3,0)
SWEP.HoldAng = Angle(0,-6,0)

SWEP.AttackTime = 0.7
SWEP.AnimTime1 = 2
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1,2,0)

SWEP.Attack2Time = 0.7
SWEP.AnimTime2 = 2.1
SWEP.WaitTime2 = 1.4
SWEP.ViewPunch2 = Angle(0,0,-2)

SWEP.attack_ang = Angle(0,0,0)
SWEP.sprint_ang = Angle(15,0,0)

SWEP.basebone = 94

SWEP.weaponPos = Vector(0,0,-35)
SWEP.weaponAng = Angle(90,90,0)

SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 65
SWEP.DamageSecondary = 15

SWEP.BreakBoneMul = 5

SWEP.PenetrationPrimary = 20
SWEP.PenetrationSecondary = 5

SWEP.MaxPenLen = 20

SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 3

SWEP.StaminaPrimary = 30
SWEP.StaminaSecondary = 60

SWEP.AttackLen1 = 90
SWEP.AttackLen2 = 45

SWEP.AnimList = {
    ["idle"] = "Idle",
    ["deploy"] = "Draw",
    ["attack"] = "Shove",
    ["attack2"] = "Shove",
}

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_spear.png")
	SWEP.IconOverride = "vgui/icons/ico_spear.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.setlh = true
SWEP.setrh = true
SWEP.TwoHanded = true

SWEP.AttackHit = "Concrete.ImpactHard"
SWEP.Attack2Hit = "Concrete.ImpactHard"
SWEP.AttackHitFlesh = "snd_jack_hmcd_axehit.wav"
SWEP.Attack2HitFlesh = "snd_jack_hmcd_axehit.wav"
SWEP.DeploySnd = "physics/wood/wood_plank_impact_soft2.wav"

SWEP.AttackPos = Vector(0,0,0)

SWEP.AttackTimeLength = 0.2
SWEP.Attack2TimeLength = 0.2

SWEP.AttackRads = 2
SWEP.AttackRads2 = 0

SWEP.SwingAng = -90
SWEP.SwingAng2 = 0

SWEP.MinSensivity = 0.95

if SERVER then
    function SWEP:CustomAttack2()
        local ent = ents.Create("ent_throwable")
        ent.WorldModel = self.WorldModelExchange or self.WorldModel

        local ply = self:GetOwner()

        ent:SetPos(select(1, hg.eye(ply,60,hg.GetCurrentCharacter(ply))) - ply:GetAimVector() * 2)
        ent:SetAngles(ply:EyeAngles())
        ent:SetOwner(self:GetOwner())
        ent:Spawn()

        ent.localshit = Vector(50,0,0)
        ent.wep = self:GetClass()
        ent.owner = ply
        ent.damage = 45
        ent.uglublenie = 30
        ent.returndamage = 30
        ent.returnblood = 100
        ent.PenetrationSize = 15
        ent.penetration = 10

        -- Close-range throw: the physics spear can spawn inside the target's
        -- collision hull and stop above the visible body. Trace the aim and
        -- resolve the hit directly so the spear lodges in the body instead.
        local start = select(1, hg.eye(ply, 60, hg.GetCurrentCharacter(ply)))
        local aim = ply:GetAimVector()
        local close = util.TraceLine({
            start = start,
            endpos = start + aim * 90,
            filter = { ply, hg.GetCurrentCharacter(ply) },
            mask = MASK_SHOT,
        })
        local closeEnt = close.Hit and IsValid(close.Entity) and close.Entity or nil
        if IsValid(closeEnt) then
            local rag
            if closeEnt:IsRagdoll() then
                rag = closeEnt
            elseif closeEnt:IsPlayer() and IsValid(closeEnt.FakeRagdoll) then
                rag = closeEnt.FakeRagdoll
            elseif closeEnt:GetClass() == "npc_bullseye" and IsValid(closeEnt.rag) then
                rag = closeEnt.rag
            end
            if IsValid(rag) and rag.organism then
                ent:SetPos(close.HitPos - aim * 6)
                ent:PhysicsCollide({
                    HitEntity = rag,
                    HitPos = close.HitPos,
                    Speed = ent.MaxSpeed,
                    OurOldVelocity = aim * ent.MaxSpeed,
                    HitNormal = close.Normal,
                }, ent:GetPhysicsObject())
                -- Never leave a second physics spear hovering above the body.
                timer.Simple(0, function()
                    if IsValid(ent) then ent:Remove() end
                end)
                return true
            end
        end

        local phys = ent:GetPhysicsObject()

        if IsValid(phys) then
            phys:SetVelocity(ply:GetAimVector() * ent.MaxSpeed)
            phys:AddAngleVelocity(Vector(0,0,0))
        end

        //ply:EmitSound("weapons/slam/throw.wav",50,math.random(95,105))
        ply:SelectWeapon("weapon_hands_sh")
        ply:ViewPunch(Angle(0, 0, -8))
        
        self:Remove()

        return true
    end
end

function SWEP:CanSecondaryAttack()
    local owner = self:GetOwner()
    if CLIENT and owner ~= LocalPlayer() then return false end
    local org = owner.organism
    if org and org.stamina and org.stamina[1] < self.StaminaSecondary then return false end
    return true
end

function SWEP:CanPrimaryAttack()
    return true
end

local function tape()
    RunConsoleCommand("hg_tape_knife_spear")
end

-- A knife and a spear share a slot, nobody carries both: one of them may lie within reach.
-- Returns true, and the one that lies there (if any)
local REACH = 95
local function Parts(ply)
    if not ply:HasWeapon("weapon_ducttape") then return end
    local spear, knife = ply:HasWeapon("weapon_hg_spear"), ply:HasWeapon("weapon_pocketknife")
    if spear and knife then return true end
    if not spear and not knife then return end
    local want = spear and "weapon_pocketknife" or "weapon_hg_spear"
    local best, near
    for _, ent in ipairs(ents.FindInSphere(ply:GetPos() + Vector(0, 0, 20), REACH)) do
        if ent:GetClass() ~= want or IsValid(ent:GetOwner()) or IsValid(ent:GetParent()) or ent:GetNoDraw() then continue end
        if util.TraceLine({ start = ply:EyePos(), endpos = ent:WorldSpaceCenter(), filter = { ply, ent }, mask = MASK_SOLID_BRUSHONLY }).Hit then continue end
        local d = ent:GetPos():DistToSqr(ply:GetPos())
        if not near or d < near then best, near = ent, d end
    end
    if best then return true, best end
end

if SERVER then
    concommand.Add("hg_tape_knife_spear",function(ply)
        if not IsValid(ply) or not ply:Alive() then return end
        local organism = ply.organism
        if not organism or organism.otrub then return end
        local ok, loose = Parts(ply)
        if not ok then return end

        local take = { "weapon_ducttape" }
        for _, class in ipairs({ "weapon_hg_spear", "weapon_pocketknife" }) do
            if ply:HasWeapon(class) then take[#take + 1] = class end
        end
        local class, pos, ang
        if IsValid(loose) then class, pos, ang = loose:GetClass(), loose:GetPos(), loose:GetAngles() end

        local made = hg.Craft.Make(ply, "spear", {
            take = take,
            give = function(p) hg.Craft.Give(p, "weapon_hg_spear_knife") end,
            -- (called off: it goes back to where it lay)
            off = class and function()
                local ent = ents.Create(class)
                if not IsValid(ent) then return end
                ent:SetPos(pos + Vector(0, 0, 3))
                ent:SetAngles(ang)
                ent.IsSpawned = true
                ent:Spawn()
            end or nil,
        })
        if made and IsValid(loose) then loose:Remove() end
    end)
end

hook.Add("radialOptions","spear",function()
    local ply = LocalPlayer()
    local organism = ply.organism or {}

    if not organism.otrub and Parts(ply) then
        local tbl = {tape, "Tape a knife to a spear"}
        hg.radialOptions[#hg.radialOptions + 1] = tbl
    end
end)
