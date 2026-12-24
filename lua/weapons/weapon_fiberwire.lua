if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Fiber Wire"
SWEP.Instructions = "This is a single cylindrical, flexible strand of metal connected to two ergonomic grips made of carbon fibre and metal. Use it to strange people.\n\nLMB to swing.\nWhen strangling, press E again and again to saw through the neck, LMB to stop strangling."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/hmc/weapons/w_fibrewire.mdl"
SWEP.WorldModelReal = "models/hmc/weapons/v_fibrewire.mdl"
SWEP.WorldModelExchange = false
SWEP.ViewModel = ""

SWEP.HoldType = "melee"

SWEP.ForceIdleAfterDeploy = false


SWEP.HoldPos = Vector(-6,-2,0)

SWEP.AttackTime = 0.4
SWEP.AnimTime1 = 1.3
SWEP.WaitTime1 = 1
SWEP.ViewPunch1 = Angle(0,-5,3)

SWEP.Attack2Time = 0.3
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 2
SWEP.ViewPunch2 = Angle(0,0,-4)

SWEP.attack_ang = Angle(0,0,0)
SWEP.sprint_ang = Angle(15,0,0)

SWEP.basebone = 94

SWEP.weaponPos = Vector(0,0,-8)
SWEP.weaponAng = Angle(0,-90,0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 0
SWEP.DamageSecondary = 0

SWEP.BlockHoldPos = Vector(-6,0,0)
SWEP.BlockHoldAng = Angle(0, 0, 0)

SWEP.PenetrationPrimary = 3
SWEP.PenetrationSecondary = 3

SWEP.MaxPenLen = 3

SWEP.PenetrationSizePrimary = 2
SWEP.PenetrationSizeSecondary = 2

SWEP.StaminaPrimary = 12
SWEP.StaminaSecondary = 8

SWEP.AttackLen1 = 70
SWEP.AttackLen2 = 40

SWEP.AnimList = {
    ["idle"] = "charge_idle",
    ["deploy"] = "Idle2_To_Charge",
    ["attack"] = "Swing",
    ["strangle_start"] = "strangle_start",
    ["strangle_loop"] = "strangle_loop",
    ["strangle_end"] = "strangle_end",
}

function SWEP:PlayAnim(anim, time, cycling, callback, reverse, sendtoclient)
    self.setlh = true
    if CLIENT then
        self:HideDummyBone()
        if anim == "deploy" then
            timer.Simple(0.55, function()
                if not IsValid(self) then return end
                local owner = self:GetOwner()
                local lply = LocalPlayer()
                if not IsValid(owner) or not IsValid(lply) then return end
                if owner ~= lply then return end
                if self.IsLocal and not self:IsLocal() then return end
                owner:EmitSound("homigrad/suffocation_rope_break.wav", 75, 125)
            end)
        end
    end
    return self.BaseClass.PlayAnim(self, anim, time, cycling, callback, reverse, sendtoclient)
end

local function IsFromBehind(attacker, target)
    return true
end

local function GetStrangleTrace(owner, dist)
    local filter = {owner}
    local fr = owner.FakeRagdoll
    if IsValid(fr) then filter[#filter + 1] = fr end
    return util.QuickTrace(owner:GetShootPos(), owner:GetAimVector() * (dist or 100), filter)
end

local function IsChokeZoneHit(ent, tr)
    if not IsValid(ent) then return false end

    if ent:IsNPC() then
        if tr.HitGroup == HITGROUP_HEAD or tr.HitGroup == HITGROUP_NECK or tr.HitGroup == HITGROUP_CHEST then
            return true
        end
    end

    if ent:IsPlayer() then
        if tr.HitGroup == HITGROUP_HEAD or tr.HitGroup == HITGROUP_NECK or tr.HitGroup == HITGROUP_CHEST then
            return true
        end
        local headBone = ent:LookupBone("ValveBiped.Bip01_Head1")
        if headBone and tr.HitPos then
            local pos = ent:GetBonePosition(headBone)
            if pos and pos:Distance(tr.HitPos) <= 28 then return true end
        end
        return false
    end

    if ent:IsRagdoll() then
        -- Any ragdoll should be a valid choke target (including spawned prop_ragdoll).
        if tr.Entity == ent then return true end

        -- Extra proximity fallback around neck/chest for humanoid ragdolls.
        if tr.HitPos then
            local checkBones = {10, 9, 1, 2}
            for _, bone in ipairs(checkBones) do
                local physIdx = hg.realPhysNum(ent, bone)
                if physIdx ~= nil and physIdx >= 0 then
                    local obj = ent:GetPhysicsObjectNum(physIdx)
                    if IsValid(obj) and obj:GetPos():Distance(tr.HitPos) <= 40 then
                        return true
                    end
                end
            end
        end
        return false
    end

    return false
end

local function ResolveStrangleTarget(self, ent)
    if not IsValid(ent) then return nil end

    if ent:IsPlayer() then
        if hg and hg.Fake then hg.Fake(ent) end
        return ent.FakeRagdoll or ent
    end

    return ent
end

local function FindModeNPCRagdoll(npcPos, npcModel, existing)
    local best, bestDist
    for _, ent in ipairs(ents.FindInSphere(npcPos, 220)) do
        if ent:IsRagdoll() and not existing[ent] then
            local sameModel = (ent:GetModel() == npcModel)
            local dist = ent:GetPos():DistToSqr(npcPos)
            if sameModel then dist = dist * 0.6 end
            if not best or dist < bestDist then
                best = ent
                bestDist = dist
            end
        end
    end
    return best
end


local function PrepNPCDeathRagdoll(rag)
    if not IsValid(rag) or not rag:IsRagdoll() then return end

    rag._fiberwire_spawn_colgroup = rag:GetCollisionGroup()
    rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)

    for i = 0, rag:GetPhysicsObjectCount() - 1 do
        local phys = rag:GetPhysicsObjectNum(i)
        if IsValid(phys) then
            phys:SetVelocity(vector_origin)
            phys:AddAngleVelocity(-phys:GetAngleVelocity())
        end
    end
end

local function GetFiberwireVictimPlayer(rag)
    if not IsValid(rag) or not hg or not hg.RagdollOwner then return nil end
    local victim = hg.RagdollOwner(rag)
    if not IsValid(victim) or not victim:IsPlayer() then return nil end
    return victim
end

local function WriteFiberwireKarma(self, rag, hitgroup, harm, dmginfo)
    if CLIENT then return end
    if not zb then return end
    if not harm or harm <= 0 then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local victim = GetFiberwireVictimPlayer(rag)
    if not IsValid(victim) or not victim:Alive() then return end

    dmginfo = dmginfo or DamageInfo()
    dmginfo:SetAttacker(owner)
    dmginfo:SetInflictor(self)
    dmginfo:SetDamageType(dmginfo:GetDamageType() ~= 0 and dmginfo:GetDamageType() or self.DamageType)

    if IsValid(rag) then
        dmginfo:SetDamagePosition(rag:GetPos())
    end

    local ent = hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(victim) or victim
    hook.Run("HomigradDamage", victim, dmginfo, hitgroup or HITGROUP_NECK, ent, harm)
end



local function StartStrangle(self, victim)
    if CLIENT then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    if IsValid(owner.FakeRagdoll) then return end

    if IsValid(victim) and victim:IsNPC() then
        local npc = victim

        local dmg = DamageInfo()
        dmg:SetDamage(npc:Health() + 10)
        dmg:SetDamageType(DMG_CLUB)
        dmg:SetAttacker(owner)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(npc:GetPos())
        dmg:SetDamageForce(vector_origin)
        npc:TakeDamageInfo(dmg)

        timer.Simple(0, function()
            local foundRag
            for _, ent in ipairs(ents.FindByClass("prop_ragdoll")) do
                if ent:GetModel() == npc:GetModel() and not ent._fw_strangled then
                    foundRag = ent
                    break
                end
            end
            
            if not IsValid(foundRag) then return end
            foundRag._fw_strangled = true
            
            self:SetStrangling(true)
            foundRag.Strangler, foundRag.StrangleLocked = owner, true
            self.StrangleRag = foundRag
    self:SetNW2Entity("hgSawRag", foundRag)
            self.VictimPlayer = nil 

            local physCount = foundRag:GetPhysicsObjectCount()
            for i = 0, physCount - 1 do
                local phys = foundRag:GetPhysicsObjectNum(i)
                if IsValid(phys) then
                    phys:SetMass(1)
                end
            end

            PrepNPCDeathRagdoll(foundRag)
            hg.Choke.Begin(owner, foundRag, "wire")
            owner:SetMoveType(MOVETYPE_WALK)

            self:PlayAnim("strangle_start", 1, false, nil, false, true)
            timer.Simple(1, function()
                if not IsValid(self) or not self:GetStrangling() then return end
                self:PlayAnim("strangle_loop", 100, true, nil, false, true)
            end)

            owner:EmitSound("hitman/weapon/fiberwire_start_0" .. math.random(1,3) .. ".wav", 75, 100)
            self._fw_next_breath = CurTime() + 1.5
            self._fw_lock_until = CurTime() + 0.5
        end)
        return
    end

    -- Make sure the victim is ragdolled; do not ragdoll attacker
    local rag = victim
    if IsValid(victim) and victim:IsPlayer() then
        victim.hg_no_fake_until = nil
        hg.Fake(victim)
        rag = victim.FakeRagdoll
    end

    if not IsValid(rag) or not rag:IsRagdoll() then return end

    -- prevent self-strangulation: ignore own ragdoll
    local ragOwner = (hg.RagdollOwner and hg.RagdollOwner(rag)) or nil
    if ragOwner == owner then return end

    -- Mark strangling state
    self:SetStrangling(true)
    self.StrangleRag = rag
    self:SetNW2Entity("hgSawRag", rag)
    self:SetNW2Float("hgSaw", 0)
    self._fw_use, self._fw_saw_at, self._fw_saw_want, self._fw_saw_done = true, nil, nil, nil


    -- === НОВОЕ: инициализация звуков ===
    self.nextBreathSound = CurTime() + 0.35
    self.breathStage = 0        -- 0 = вдохи, 1 = агональное дыхание
    self.inhaleCount = 0
    
    self.suffocationSound = CreateSound(owner, "homigrad/suffocation_rope.wav")
    if self.suffocationSound then
        self.suffocationSound:SetSoundLevel(60)
        self.suffocationSound:PlayEx(0.2, math.random(115, 120))
        -- Sometimes CreateSound needs to be explicitly told to loop via DSP or restarting, but CSoundPatch:Play() looping works if the sound has cue points. If not, we have to loop it manually.
        timer.Create("FW_LoopSound_" .. self:EntIndex(), SoundDuration("homigrad/suffocation_rope.wav") or 1.5, 0, function()
            if IsValid(self) and self:GetStrangling() and self.suffocationSound then
                self.suffocationSound:Stop()
                self.suffocationSound:PlayEx(0.2, math.random(115, 120))
            else
                timer.Remove("FW_LoopSound_" .. (IsValid(self) and self:EntIndex() or ""))
            end
        end)
    end




    -- Grabbing a rising body interrupts the getup.
    local getupOwner = hg.RagdollOwner(rag)
    if IsValid(getupOwner) and hg.CancelGetup then hg.CancelGetup(getupOwner) end

    rag.Strangler = owner -- link for other systems
    rag.StrangleLocked = true -- lock fake controls & get-up
    self.NoIdleLoop = true -- prevent idle from overwriting the loop
    -- disable collisions during choke to avoid knocking down strangler
    rag._oldCollisionGroup = rag._fiberwire_spawn_colgroup or rag:GetCollisionGroup()
    rag._fiberwire_spawn_colgroup = nil
    rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    hg.Choke.Begin(owner, rag, "wire")

    -- FIX: Сохраняем исходную регенерацию кислорода жертвы
    local ragPly = hg.RagdollOwner(rag)
    if IsValid(ragPly) and ragPly:IsPlayer() and ragPly.organism and ragPly.organism.o2 then
        ragPly._fiberwire_old_o2regen = ragPly.organism.o2.regen
        ragPly.organism.o2.regen = 0
        self._fw_last_victim_o2 = ragPly.organism.o2[1]
    -- === НОВОЕ: уведомление жертве ===
        ragPly:Notify("I'm being strangled..", true, "fiberwire_strangle_start", 3)
    else
        self._fw_last_victim_o2 = nil
    end



    






    self._fw_looping = false
    self._fw_loop_at = CurTime() + 0.6
    self._fw_lock_until = CurTime() + 1

    -- let go of anything held with hands
    do
        local hands = owner:GetWeapon("weapon_hands_sh")
        if IsValid(hands) and hands.SetCarrying then
            hands:SetCarrying() -- drop carryent
        end
        if hg and hg.SetCarryEnt2 then
            hg.SetCarryEnt2(owner) -- drop carryent2
        end
    end

    -- lock sprint while choking; store and clamp run speed
    self._fw_prev_run = owner:GetRunSpeed()
    owner:SetRunSpeed(owner:GetWalkSpeed())

    -- upfront stamina cost for starting choke (kept light so a choke lasts)
    if owner.organism and owner.organism.stamina and owner.organism.stamina[1] then
        owner.organism.stamina[1] = math.max(owner.organism.stamina[1] - 20, 0)
    end

    -- play start then loop (no callback passed over net)
    self:PlayAnim("strangle_start", 0.6, false, nil, false, true)
    timer.Simple(0.6, function()
        if not IsValid(self) then return end
        if not self:GetStrangling() then return end
        self:PlayAnim("strangle_loop", 4.0, true, nil, false, true)
        self._fw_looping = true
    end)


end

local function StopStrangle(self)
    if CLIENT then return end
    local owner = self:GetOwner()


     -- FIX: Восстанавливаем регенерацию кислорода у жертвы
    local rag = self.StrangleRag
    if IsValid(rag) then
        -- FIX: Восстанавливаем регенерацию кислорода
        local ragPly = hg.RagdollOwner(rag)
        if IsValid(ragPly) and ragPly:IsPlayer() and ragPly.organism and ragPly.organism.o2 then
            if ragPly._fiberwire_old_o2regen ~= nil then
                ragPly.organism.o2.regen = ragPly._fiberwire_old_o2regen
                ragPly._fiberwire_old_o2regen = nil
            end
        end

        rag.Strangler = nil
        rag.StrangleLocked = nil
        if rag._oldCollisionGroup then
            rag:SetCollisionGroup(rag._oldCollisionGroup)
            rag._oldCollisionGroup = nil
        end
    end


    if IsValid(rag) then hg.Choke.End(rag) end

    self:SetStrangling(false)
    self.StrangleRag = nil
    self.NoIdleLoop = nil -- allow idle again


    -- === НОВОЕ: сброс звуковых переменных ===
    self.nextBreathSound = nil
    self.breathStage = nil
    self.inhaleCount = nil

    if self.suffocationSound then
        self.suffocationSound:Stop()
        self.suffocationSound = nil
    end
    timer.Remove("FW_LoopSound_" .. self:EntIndex())

    self.StrangleStartTime = nil
    self.InitialHeadPos = nil
    self.InitialHeadAng = nil
    self._fw_last_victim_o2 = nil
    
    self:SetNW2Float("hgSaw", 0)
    self:SetNW2Bool("hgSlit", false)
    self._fw_saw_done, self._fw_slit = nil, nil
    if IsValid(rag) and self._fw_choke then rag:StopSound(self._fw_choke) end
    self._fw_choke = nil
    -- what the strokes hurt comes all at once afterwards: no cry of pain on every press
    local hurt = self._fw_hurt or 0
    self._fw_hurt = nil
    if hurt > 0 then
        local ply = GetFiberwireVictimPlayer(rag)
        if IsValid(ply) and ply:Alive() and ply.organism then
            ply.organism.painadd = (ply.organism.painadd or 0) + hurt
        end
    end


    if CLIENT or (IsValid(owner) and owner:IsPlayer()) then
        self:PlayAnim("strangle_end", 0.6, false, nil, false, true)
        timer.Simple(0.6, function()
            if not IsValid(self) then return end
            if self.GetStrangling and self:GetStrangling() then return end
            self:PlayAnim("deploy", 1.2, false, nil, false, true)
            timer.Simple(1.2, function()
                if not IsValid(self) then return end
                if self.GetStrangling and self:GetStrangling() then return end
                self:PlayAnim("idle", 10, true, nil, false, true)
            end)
        end)
    end
    self._fw_looping = false
    self._fw_loop_at = nil

    -- restore run speed after choke ends
    if IsValid(owner) and owner:IsPlayer() and self._fw_prev_run then
        owner:SetRunSpeed(self._fw_prev_run)
        self._fw_prev_run = nil
    end

    -- clear any residual movement slowdown
    if IsValid(owner) and owner.SetNetVar then
        owner:SetNetVar("slowDown", 0)
    end
    self._fw_lock_until = nil
    self._fw_release_attack_block_until = CurTime() + 3


end
-- ========================================================================

-- Slitting the neck: every press of E is one stroke of the wire, from one side to the
-- other. hgSaw (0..1) is how far through it is, hgSawN counts the strokes for the clients.
local STROKES = 12       -- presses until it is through
local STROKE_TIME = 0.24 -- the arms are not faster than that

if SERVER then
    for i = 1, 3 do resource.AddFile("sound/cleaver/hit" .. i .. ".mp3") end

    local function NeckOf(rag)
        local b = rag:LookupBone("ValveBiped.Bip01_Neck1") or rag:LookupBone("ValveBiped.Bip01_Head1")
        local pos = b and rag:GetBonePosition(b)
        return pos or rag:WorldSpaceCenter()
    end

    local function Slit(self, rag, victim)
        local owner = self:GetOwner()
        local pos = NeckOf(rag)
        local dmg = DamageInfo()
        dmg:SetDamage(10)
        dmg:SetDamageType(DMG_SLASH)
        dmg:SetAttacker(owner)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(pos)
        sound.Play("cleaver/hit" .. math.random(3) .. ".mp3", pos, 80, math.random(86, 92), 1)
        if hg.BloodMist then hg.BloodMist(victim or rag, pos, owner:GetAimVector(), 14, true, 1) end
        owner:ViewPunch(Angle(-3, math.Rand(-2, 2), math.Rand(-3, 3)))
        if victim and victim:Alive() then
            -- Deliberate cut: force the carotid even though melee cannot open it
            -- through the normal organ gate.
            if victim.organism and hg.organism and hg.organism.ForceCarotid then
                hg.organism.ForceCarotid(victim.organism, 16, dmg, owner:GetAimVector(), pos)
            end
            WriteFiberwireKarma(self, rag, HITGROUP_NECK, zb and zb.MaximumHarm or 16, dmg)
        end
        -- they stay in the wire: only letting go (LMB) drops them
        self._fw_slit = true
        self:SetNW2Bool("hgSlit", true)
        if victim and victim:Alive() and ZC_NeckSlash then ZC_NeckSlash(victim, "weapon_fiberwire", false, 0.55) end
    end

    local function Stroke(self, rag, victim, now)
        local owner = self:GetOwner()
        self._fw_saw_at, self._fw_saw_want = now, nil
        local n = (self:GetNW2Int("hgSawN", 0) + 1) % 1024
        self:SetNW2Int("hgSawN", n)
        -- worn out, the strokes get shorter
        local stam = owner.organism and owner.organism.stamina
        local power = 1
        if stam and stam[1] then
            power = math.Clamp(0.55 + stam[1] / 120, 0.55, 1)
            stam[1] = math.max(stam[1] - 1.5, 0)
        end
        local cut = math.min(self:GetNW2Float("hgSaw", 0) + power / STROKES, 1)
        if cut > 0.999 then cut = 1 end
        self:SetNW2Float("hgSaw", cut)

        local pos, aim = NeckOf(rag), owner:GetAimVector()
        local s = n % 2 == 0 and 1 or -1
        local side = owner:GetRight() * s
        -- the cleaver going into somebody, on every stroke
        sound.Play("cleaver/hit" .. math.random(3) .. ".mp3", pos, 70, math.random(97, 109), 0.6 + 0.3 * cut)
        do
            -- blood: a few drops with the very first stroke, more the deeper it gets
            local ed = EffectData()
            ed:SetOrigin(pos + aim * 3 + side * 2)
            ed:SetNormal((side + aim * 0.5):GetNormalized())
            ed:SetEntity(rag)
            util.Effect("BloodImpact", ed, true, true)
            if hg.BloodMist and cut > 0.45 then hg.BloodMist(victim or rag, pos, side + aim * 0.6, 2 + math.floor(6 * cut), true, 0) end
            if cut > 0.35 then util.Decal("Blood", pos, pos + side * 40 - Vector(0, 0, 70), { rag, owner }) end
        end
        owner:ViewPunch(Angle(0.35, s * -0.9, s * 0.8))

        -- the head is dragged along with the wire
        local b = rag:LookupBone("ValveBiped.Bip01_Head1")
        local pb = b and rag:TranslateBoneToPhysBone(b) or -1
        local phys = pb >= 0 and rag:GetPhysicsObjectNum(pb)
        if IsValid(phys) then
            -- only a tug: pushed harder, the neck swings out of the wire
            phys:AddVelocity(side * 24)
            phys:AddAngleVelocity(VectorRand() * 18)
        end
        local org = victim and victim:Alive() and victim.organism
        if org then
            self._fw_hurt = (self._fw_hurt or 0) + 3.5
            if not org.otrub then
                victim:ViewPunch(Angle(math.Rand(-2, 1), s * 2.4, math.Rand(-2, 2)))
                victim:Notify("It's cutting into my throat..", 6, "fiberwire_saw", 0, nil, Color(200, 40, 40))
            end
        end
        if cut >= 1 then self._fw_saw_done = now + STROKE_TIME * 0.7 end
    end

    -- true: it is over, nothing left to hold
    function SWEP:SawThink()
        local owner, rag, now = self:GetOwner(), self.StrangleRag, CurTime()
        if not IsValid(owner) or not IsValid(rag) or not rag:IsRagdoll() then return end
        local victim = GetFiberwireVictimPlayer(rag)
        if self._fw_saw_done then
            if now < self._fw_saw_done then return end
            self._fw_saw_done = nil
            Slit(self, rag, victim)
            return
        end
        if self._fw_slit then return end
        local use = owner:KeyDown(IN_USE)
        local pressed = use and not self._fw_use
        self._fw_use = use
        if IsValid(owner.FakeRagdoll) or (self._fw_lock_until or 0) > now then return end
        -- a press a little early is not lost, it follows on
        if pressed then self._fw_saw_want = now + 0.3 end
        local last = self._fw_saw_at or 0
        if self._fw_saw_want and now <= self._fw_saw_want and now - last >= STROKE_TIME then
            Stroke(self, rag, victim, now)
        elseif now - last > 1.6 and now > (self._fw_saw_fade or 0) and self:GetNW2Float("hgSaw", 0) > 0 then
            -- left alone, it slips out of the groove little by little
            self._fw_saw_fade = now + 0.5
            self:SetNW2Float("hgSaw", math.max(self:GetNW2Float("hgSaw", 0) - 0.02, 0))
        end
    end
end

if CLIENT then
    local NeckFix
    local WIRE = { "Wire005", "Wire007", "Wire008", "Wire009", "Wire", "Wire001", "Wire002", "Wire004", "Wire003" }
    local REACH = 13 -- further than this the arms would have to stretch

    -- how far the model has to move so the wire runs through the neck (nil: cannot tell)
    function NeckFix(self, s, pos, ang, cut)
        local owner, rag = self:GetOwner(), self:GetNW2Entity("hgSawRag")
        local wm = IsValid(self.worldModel) and self.worldModel or IsValid(self.model) and self.model or nil
        if not wm or not IsValid(owner) or not IsValid(rag) then return end
        local neck, head = rag:LookupBone("ValveBiped.Bip01_Neck1"), rag:LookupBone("ValveBiped.Bip01_Head1")
        local nm, hm = neck and rag:GetBoneMatrix(neck), head and rag:GetBoneMatrix(head)
        if not nm or not hm then return end
        local throat = LerpVector(0.55, nm:GetTranslation(), hm:GetTranslation())

        local fwd = owner:EyeAngles()
        fwd.p, fwd.r = 0, 0
        local right = fwd:Right()
        fwd = fwd:Forward()

        -- the part of the wire that is furthest round the front, as the model last stood
        if s.model ~= wm:GetModel() then
            s.model, s.bones, s.at0 = wm:GetModel(), {}, nil
            for _, name in ipairs(WIRE) do s.bones[#s.bones + 1] = wm:LookupBone(name) end
        end
        local mid, front, n = Vector(), nil, 0
        for _, b in ipairs(s.bones) do
            local m = wm:GetBoneMatrix(b)
            if m then
                local at = m:GetTranslation()
                mid:Add(at)
                n = n + 1
                local d = at:Dot(fwd)
                if not front or d > front then front = d end
            end
        end
        if n == 0 then return end
        mid:Div(n)
        mid = mid + fwd * (front - mid:Dot(fwd))
        local at0 = WorldToLocal(mid, angle_zero, wm:GetPos(), wm:GetAngles())
        if at0:LengthSqr() > 6400 then return end
        s.at0 = s.at0 and LerpVector(1 - math.exp(-FrameTime() * 14), s.at0, at0) or at0

        -- skin of the throat first, deeper with every stroke; each stroke bites in the middle
        local bite = 1 - math.min(math.abs(s.x), 1)
        local to = throat + fwd * (2.5 - 1.7 * cut - 0.5 * bite * s.w) + right * (s.x * 3.6)
        local fix = to - LocalToWorld(s.at0, angle_zero, pos, ang)
        local len = fix:Length()
        if len > 45 then return end
        if len > REACH then fix:Mul(REACH / len) end
        s.hold = math.Approach(s.hold or 0, 1, FrameTime() * 4)
        return fix * s.hold
    end

    -- The stroke itself: hands and wire run across from one side to the other on a
    -- spring, so quick presses flow into each other. (Called for everybody whose wire
    -- is drawn; the hands are placed from this model.)
    function SWEP:HitStopPose(pos, ang)
        pos, ang = self.BaseClass.HitStopPose(self, pos, ang)
        if not self:GetStrangling() then self.hgSawPose = nil return pos, ang end
        local now = CurTime()
        local s = self.hgSawPose
        if not s then
            s = { x = 0, v = 0, w = 0, n = self:GetNW2Int("hgSawN", 0), at = 0, t = now }
            self.hgSawPose = s
        end
        local n = self:GetNW2Int("hgSawN", 0)
        if n ~= s.n then s.n, s.at = n, now end
        local dt = math.Clamp(now - s.t, 0, 0.1)
        s.t = now
        local busy = now - s.at < 0.7
        local to = busy and (n % 2 == 0 and 1 or -1) or 0
        local stiff, damp = busy and 330 or 70, busy and 27 or 14
        s.w = Lerp(1 - math.exp(-dt * 8), s.w, busy and 1 or 0)
        while dt > 0 do
            local h = math.min(dt, 0.01)
            s.v = s.v + ((to - s.x) * stiff - s.v * damp) * h
            s.x = s.x + s.v * h
            dt = dt - h
        end
        local cut = self:GetNW2Float("hgSaw", 0)
        ang = Angle(ang)
        ang:RotateAroundAxis(ang:Up(), s.x * -6)
        ang:RotateAroundAxis(ang:Forward(), s.x * 8)
        pos = pos + Vector(0, 0, math.sin(now * 61) * 0.05 * s.w)

        -- The wire lies on the throat and runs through it from side to side: where it is
        -- on the model comes from its own bones, where it belongs from the neck.
        local fix = NeckFix(self, s, pos, ang, cut)
        if fix then
            pos = pos + fix
        else
            pos = pos + ang:Right() * (s.x * 3.1) - ang:Forward() * (1.1 * s.w + 0.7 * math.abs(s.x))
        end
        return pos, ang
    end
end

-- Public release hook for the choke minigame: StopStrangle is file-local, so
-- the minigame needs a method that can reach it from another file.
function SWEP:ForceStopStrangle()
    if SERVER and self:GetStrangling() then
        StopStrangle(self)
    end
end

function SWEP:OnRemove()
    if self:GetStrangling() then
        if SERVER then StopStrangle(self) end
    end
end

function SWEP:OnDrop()
    if self:GetStrangling() then
        if SERVER then StopStrangle(self) end
    end
end

-- Function to hide bone index 60 (dummy model bone)
function SWEP:HideDummyBone()
    if CLIENT then
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local vm = owner:GetViewModel()
        if not IsValid(vm) then return end
        -- Hide bone index 60 to hide the dummy model
        vm:ManipulateBoneScale(60, Vector(0, 0, 0))
        vm:ManipulateBonePosition(60, Vector(0, 0, 0))
    end
end

-- make sure re-equip returns to idle with LH IK off
function SWEP:Deploy()
    local ok = self.BaseClass.Deploy(self)

    timer.Simple(0.04, function()
        if not IsValid(self) then return end
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        if owner:GetActiveWeapon() ~= self then return end
        if self.GetStrangling and self:GetStrangling() then return end
        
        self:PlayAnim("deploy", 1.2, false, nil, false, true)
        timer.Simple(1.2, function()
            if IsValid(self) and not self:GetStrangling() then
                self:PlayAnim("idle", 10, true, nil, false, true)
            end
        end)
        if CLIENT then
            self:HideDummyBone()
        end
    end)

    return ok
end

function SWEP:Holster(target)
    if self:GetStrangling() then
        if SERVER then StopStrangle(self) end
    end
    if self.BaseClass and self.BaseClass.Holster then
        return self.BaseClass.Holster(self, target)
    end
    return true
end


if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_fibrewire")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_fibrewire"
	SWEP.BounceWeaponIcon = false
end

SWEP.setlh = true
SWEP.setrh = true

SWEP.holsteredBone = "ValveBiped.Bip01_Pelvis" -- Different attachment point
SWEP.holsteredPos = Vector(6, -1.5, -6) -- Adjust position
SWEP.holsteredAng = Angle(65, 0, 0) -- Adjust rotation
SWEP.Concealed = false -- wont show up on the body
SWEP.HolsterIgnored = false -- the holster system will ignore



SWEP.AttackHit = "Plastic_Box.ImpactHard"
SWEP.Attack2Hit = "Plastic_Box.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "Plastic_Box.ImpactSoft"

SWEP.AttackPos = Vector(0,0,0)
function SWEP:CanBlock()
    return false
end

function SWEP:CanSecondaryAttack()
    self.DamageType = DMG_CLUB
    self.AttackHit = "Canister.ImpactHard"
    self.Attack2Hit = "Canister.ImpactHard"
    return false
end

function SWEP:CanPrimaryAttack()
    self.DamageType = DMG_CLUB
    self.AttackHit = "Concrete.ImpactHard"
    self.Attack2Hit = "Concrete.ImpactHard"
    return true
end

SWEP.AttackTimeLength = 0.155
SWEP.Attack2TimeLength = 0.1

SWEP.AttackRads = 85
SWEP.AttackRads2 = 0

SWEP.SwingAng = -90
SWEP.SwingAng2 = 0

-- Do not mark as HG weapon to avoid cl_fake.lua expecting `wep.weight`.
-- This prevents a client error comparing number with nil.
-- SWEP.ishgweapon = true

-- Track strangling state
function SWEP:SetupDataTables()
    if self.BaseClass and self.BaseClass.SetupDataTables then
        self.BaseClass.SetupDataTables(self)
    end
    -- Use a free index beyond base weapon_melee’s netvars
    self:NetworkVar("Bool", 13, "Strangling")
end

function SWEP:AdjustMouseSensitivity()
    if self:GetStrangling() then
        return 0.1
    end
    return 1
end

function SWEP:PrimaryAttack()
    if (self._fw_release_attack_block_until or 0) > CurTime() then return end

    if self:GetStrangling() then
        if (self._fw_lock_until or 0) > CurTime() then return end
        
        if SERVER then StopStrangle(self) end
        return
    end
    
    local oldAttack = self:GetLastAttack()
    local res = self.BaseClass.PrimaryAttack(self)
    
    if self:GetLastAttack() ~= oldAttack and self:GetOwner():IsPlayer() then
        local mul = 1
        local ply = self:GetOwner()
        if ply.organism and ply.organism.stamina and ply.organism.stamina[1] then
            mul = 1 / math.Clamp((180 - ply.organism.stamina[1]) / 90, 1, 2)
        end
        
        local swingWait = (self.WaitTime1 or 0.4) / mul
        local expectedNextAttack = self:GetLastAttack()
        
        timer.Simple(swingWait, function()
            if IsValid(self) and IsValid(self:GetOwner()) and not self:GetStrangling() then
                if self:GetLastAttack() ~= expectedNextAttack then return end
                
                self:PlayAnim("deploy", 1.2, false, nil, false, true)
                
                timer.Simple(1.2, function()
                    if IsValid(self) and not self:GetStrangling() then
                        if self:GetLastAttack() ~= expectedNextAttack then return end
                        self:PlayAnim("idle", 10, true, nil, false, true)
                    end
                end)
            end
        end)
    end
    
    return res
end

-- Preempt default damage on qualifying head-from-behind hits
function SWEP:CustomAttack()
    if CLIENT then return true end
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return true end

    -- block strangling while attacker is in fake mode
    if IsValid(owner.FakeRagdoll) then return true end

    local tr = GetStrangleTrace(owner, 100)
    local hitEnt = tr.Entity
    if not IsValid(hitEnt) then return true end

    local zoneOK = IsChokeZoneHit(hitEnt, tr)
    local angleOK = true
    if zoneOK and angleOK then
        local target = ResolveStrangleTarget(self, hitEnt)
        StartStrangle(self, target)

        -- animations are handled inside StartStrangle()

        -- Cancel the default attack/damage flow
        self:SetInAttack(false)
        return true
    end

    -- not round the neck: the wire still cuts the skin a little
    local body = hg.RagdollOwner and hg.RagdollOwner(hitEnt) or hitEnt
    if tr.HitPos:DistToSqr(owner:GetShootPos()) < 75 * 75 and (hitEnt:IsPlayer() or hitEnt:IsNPC() or hitEnt:IsRagdoll()) then
        local ed = EffectData()
        ed:SetOrigin(tr.HitPos)
        ed:SetNormal(tr.HitNormal)
        ed:SetEntity(hitEnt)
        util.Effect("BloodImpact", ed, true, true)
        util.Decal("Blood", tr.HitPos, tr.HitPos + owner:GetAimVector() * 60 - Vector(0, 0, 50), { hitEnt, owner })
        sound.Play("cleaver/hit" .. math.random(3) .. ".mp3", tr.HitPos, 65, math.random(108, 118), 0.4)
        local bone = tr.PhysicsBone and hitEnt:TranslatePhysBoneToBone(tr.PhysicsBone)
        if IsValid(body) and body:IsPlayer() and body:Alive() and body.organism and bone and bone >= 0 and hg.organism.AddWoundManual then
            hg.organism.AddWoundManual(body, 3, vector_origin, angle_zero, hitEnt:GetBoneName(bone), CurTime())
        end
    end

    -- No blunt damage: always cancel base attack flow
    return true
end

-- Keep victim's head close and stable in front while strangling
function SWEP:CustomThink()

    if self.BaseClass and self.BaseClass.CustomThink then
        self.BaseClass.CustomThink(self)
    end

    if self:GetStrangling() then
        local cut = self:GetNW2Float("hgSaw", 0)
        local shakeMag = 0.015 + 0.03 * cut
        if SERVER and self:SawThink() then return end

        local shake = Vector(math.Rand(-shakeMag, shakeMag), math.Rand(-shakeMag, shakeMag), math.Rand(-shakeMag, shakeMag))
        self.HoldPos = Vector(-4.85, -2, 0) + shake
    else
        self.HoldPos = Vector(-6, -2, 0)
    end

    if CLIENT then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    -- Allow strangling to continue even if the strangler is fake (ragdolled), but we need to control from the fake ragdoll instead
    local isFake = IsValid(owner.FakeRagdoll)

    local rag = self.StrangleRag
    if not self:GetStrangling() then return end

        if IsValid(self.NPCVictim) then
        local npc = self.NPCVictim
        if not npc:Alive() then
            StopStrangle(self)
            return
        end

        local targetPos = owner:GetShootPos() + owner:GetAimVector() * 55
        npc:SetLastPosition(targetPos)
        npc:SetSchedule(SCHED_FORCED_GO_RUN)

        if npc:Health() > 0 then
            npc:SetHealth(math.max(npc:Health() - FrameTime() * 12, 0))
        end
        return
    end

    -- stop if ragdoll vanished
    if not IsValid(rag) or not rag:IsRagdoll() then
        StopStrangle(self) -- clean state
        return
    end

    -- stop if attacker died; dead victims/ragdolls are allowed targets by design
    if not owner:Alive() then
        StopStrangle(self)
        return
    end
    
    -- When the strangler is fake (ragdolled), if they get up (FakeRagdoll vanishes), we need to handle it or re-grab.
    -- Wait, if they get up, isFake becomes false, and the normal stragling logic will just resume since owner:Alive() is still true.
    -- However, if the attacker is completely dead or despawns, StopStrangle triggers.
    
    -- When the strangler is fake (ragdolled), the choke keeps running from the
    -- fake body. hg_fiberwire never required +USE for this, and requiring it
    -- silently dropped the choke after a second.
    self.FakeGraceStart = nil




        -- === НОВОЕ: звуки жертвы ===
    if IsValid(rag) then
        local ragPly = hg.RagdollOwner and hg.RagdollOwner(rag)
        if IsValid(ragPly) and ragPly:IsPlayer() then
            -- Проверяем, функционируют ли лёгкие (если нет – звуки не проигрываем)
            if not (ragPly.organism and ragPly.organism.lungsfunction == false) then
                if CurTime() >= (self.nextBreathSound or 0) then
                    local soundToPlay
                    -- Определяем пол жертвы (функция ThatPlyIsFemale должна быть доступна глобально)
                    local isFemale = false
                    if ThatPlyIsFemale then
                        isFemale = ThatPlyIsFemale(ragPly)
                    end

                    -- fighting for air the whole time; the further through the wire is,
                    -- the more it turns into drowning. Always the victim's own voice.
                    self.inhaleCount = (self.inhaleCount or 0) + 1
                    local her = isFemale and "female" or "male"
                    local sawn = self:GetNW2Float("hgSaw", 0)
                    if sawn > 0.45 and self.inhaleCount % 2 == 0 then
                        soundToPlay = "zcitysnd/real_sonar/" .. her .. "_drown" .. math.random(5) .. ".mp3"
                    elseif self.inhaleCount % 2 == 0 then
                        soundToPlay = "zcitysnd/real_sonar/" .. her .. "_wheeze" .. math.random(5) .. ".mp3"
                    else
                        soundToPlay = "breathing/inhale/" .. her .. "/inhale_0" .. math.random(isFemale and 5 or 4) .. ".wav"
                    end
                    if soundToPlay then
                        -- Проигрываем звук от регдолла жертвы с невысокой громкостью (уровень 50)
                        if self._fw_choke then rag:StopSound(self._fw_choke) end
                        self._fw_choke = soundToPlay
                        rag:EmitSound(soundToPlay, 62, math.random(97, 103), 1, CHAN_VOICE)
                    end

                    -- Устанавливаем следующий интервал (3-5 секунд)
                    self.nextBreathSound = CurTime() + math.Rand(1.2, 1.9)
                end
            end
        end
    end







    if not isFake then
        local shotang = owner:EyeAngles()
        shotang.pitch = Lerp(math.min(FrameTime() * 7, 1), shotang.pitch, 17) -- down at the neck
        owner:SetEyeAngles( shotang )
    end
    
    -- the body itself is held up by homigrad/fake/sv_chokehold.lua; here only the
    -- jolts of someone fighting the wire
    local ragPly2 = hg.RagdollOwner and hg.RagdollOwner(rag) or nil
    local ragOrg = IsValid(ragPly2) and ragPly2:Alive() and ragPly2.organism or nil
    if ragOrg and not ragOrg.otrub and not isFake and (self._fw_punchshit or 0) < CurTime() then
        owner:ViewPunch(Angle(math.Rand(0.8, 1.8), 0, 0))
        self._fw_punchshit = CurTime() + 0.3
    end



         -- FIX: Принудительно блокируем регенерацию кислорода, пока длится удушье
    local ragPly = hg.RagdollOwner(rag)
    

    --[[

    if IsValid(ragPly) and ragPly:IsPlayer() and ragPly.organism and ragPly.organism.o2 then
        ragPly.organism.o2.curregen = 0   -- <-каждый параметр будет обнулен
    end

    ]]


    -- drain oxygen and stamina while choking (server-side)
    local ragPly = hg.RagdollOwner(rag)
    if IsValid(ragPly) and ragPly:IsPlayer() and ragPly.organism then
        if not ragPly:Alive() then return end -- the body hangs in the wire until it is let go

        local org = ragPly.organism
        local dt = FrameTime()
        if org.o2 and org.o2.range and org.o2[1] then
            local lastO2 = self._fw_last_victim_o2
            local currentO2 = org.o2[1]
            if lastO2 and currentO2 < lastO2 then
                WriteFiberwireKarma(self, rag, HITGROUP_NECK, (lastO2 - currentO2) / math.max(org.o2.range, 1) * (zb and zb.MaximumHarm or 10))
            end
            self._fw_last_victim_o2 = currentO2
        end
        -- light, continuous choke effects
        --[[if org.o2 and org.o2[1] then
            org.o2[1] = math.max(org.o2[1] - 6 * dt, 0)
        end]]
        if org.stamina and org.stamina.subadd ~= nil then
            org.stamina.subadd = org.stamina.subadd + 6 * dt
        end
    end

    -- Keep strangulation animation looping reliably while active
    if (self._fw_loop_at or 0) > 0 and CurTime() >= self._fw_loop_at and not self._fw_looping then
        -- keep loop playing for local and remote viewers
        self:PlayAnim("strangle_loop", 4.0, true, nil, false, true)
        self._fw_looping = true
    end
    
    -- Always hide dummy bone during gameplay
    self:HideDummyBone()
end

-- Hook into melee hit resolution and start strangulation when appropriate
function SWEP:PrimaryAttackAdd(ent, trace)
    if CLIENT then return end
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    
    if self:GetStrangling() then return end
    -- do not allow starting strangulation while in fake mode
    if IsValid(owner.FakeRagdoll) then return end

    local tr = GetStrangleTrace(owner, 100)
    local hitEnt = tr.Entity
    if not IsValid(hitEnt) then return end

    local zoneOK = IsChokeZoneHit(hitEnt, tr)
    local angleOK2 = true
    if zoneOK and angleOK2 then
        local target = ResolveStrangleTarget(self, hitEnt)
        StartStrangle(self, target)

        -- animation handled inside StartStrangle

        self:SetInAttack(false)
    end
end

-- Slow attacker movement while they are strangling
if SERVER then
    -- died: their own wire goes slack, but somebody who dies in one keeps hanging in it
    local function StopFiberwireForPlayer(ply, died)
        if not IsValid(ply) then return end

        for _, ent in ipairs(ents.GetAll()) do
            if IsValid(ent) and ent.GetStrangling and ent:GetStrangling() then
                local owner = ent.GetOwner and ent:GetOwner() or nil
                local victim = GetFiberwireVictimPlayer(ent.StrangleRag)
                if owner == ply or victim == ply and not died then
                    StopStrangle(ent)
                end
            end
        end
    end

    hook.Add("PlayerDeath", "FiberwireStopOnDeath", function(ply)
        StopFiberwireForPlayer(ply, true)
    end)

    hook.Add("PlayerDisconnected", "FiberwireStopOnDisconnect", function(ply)
        StopFiberwireForPlayer(ply)
    end)

    hook.Add("HG_MovementCalc_2", "FiberwireSlowMove", function(mul, ply, cmd)
        local wep = IsValid(ply) and ply:GetActiveWeapon() or nil
        if not IsValid(wep) then return end
        if wep:GetClass() ~= "weapon_fiberwire" then return end
        if wep.GetStrangling and wep:GetStrangling() then
            mul[1] = mul[1] * 0.6 -- modest slowdown while choking
        end
    end)
end

-- No custom Think needed; base melee handles attack ticks

if SERVER then
    -- Prevent the currently strangled ragdoll from physically colliding with the strangler.
    hook.Add("ShouldCollide", "FiberwireNoCollideStranglerAndVictim", function(ent1, ent2)
        if not IsValid(ent1) or not IsValid(ent2) then return end

        local rag, ply
        if ent1:IsRagdoll() and ent2:IsPlayer() then
            rag, ply = ent1, ent2
        elseif ent2:IsRagdoll() and ent1:IsPlayer() then
            rag, ply = ent2, ent1
        else
            return
        end

        if rag.Strangler == ply then
            return false
        end
    end)

    -- block fake controls while strangled
    hook.Add("CanControlFake", "FiberwireStrangleLock", function(ply, rag)
        local r = ply and ply.FakeRagdoll
        if IsValid(r) and r.StrangleLocked then
            return false
        end
    end)

    -- prevent getting up while strangled
    hook.Add("Should Fake Up", "FiberwireStrangleLockUp", function(ply)
        local r = ply and ply.FakeRagdoll
        if IsValid(r) and r.StrangleLocked then
            return true
        end
    end)

    -- remove sprint input while strangling to enforce no-run
    hook.Add("StartCommand", "FiberwireNoSprint", function(ply, cmd)
        local wep = IsValid(ply) and ply:GetActiveWeapon() or nil
        if not IsValid(wep) then return end
        if wep:GetClass() ~= "weapon_fiberwire" then return end
        if wep.GetStrangling and wep:GetStrangling() then
            cmd:RemoveKey(IN_SPEED)
        end
    end)
end

if CLIENT then
    -- The prompt: a big E with the wire going through it. Every press drags the wire to the
    -- other side, tears the letter further apart and shakes the lot.
    local K = hg and hg.Kit
    if K and K.Fonts then
        K.Fonts("fwsaw", function(mk)
            mk("FracSawKey", 170, 400, K.HEAD)
            mk("FracSawLine", 34, 400, K.HEAD)
        end)
    end
    local GRAD_L, GRAD_R = Material("vgui/gradient-l"), Material("vgui/gradient-r")
    local GRAD_U, GRAD_D = Material("vgui/gradient-u"), Material("vgui/gradient-d")
    local INK, KEY, SUB = Color(8, 4, 4), Color(236, 230, 218), Color(236, 230, 218)

    local function Key(text, x, y)
        draw.SimpleText(text, "FracSawKey", x + 5, y + 6, INK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(text, "FracSawKey", x, y, KEY, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    function SWEP:DrawSawPrompt()
        if not K then return end
        local W, H = ScrW(), ScrH()
        if self:GetNW2Bool("hgSlit", false) then -- done: they hang in it until you let go
            local at = self.hgSlitAt or CurTime()
            self.hgSlitAt = at
            local a = 235 * math.Clamp((CurTime() - at - 0.6) / 0.5, 0, 1)
            local tw = K.TextW("Let go", "FracSawLine")
            K.Key(W / 2 - tw / 2 - 62 * H / 1080, H * 0.76 - 13 * H / 1080, "LMB", a, true)
            draw.SimpleText("Let go", "FracSawLine", W / 2 - tw / 2 + 8 * H / 1080, H * 0.76, Color(236, 230, 218, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return
        end
        self.hgSlitAt = nil
        local s, ft, now = H / 1080, math.min(FrameTime(), 0.05), CurTime()
        local cut, n = self:GetNW2Float("hgSaw", 0), self:GetNW2Int("hgSawN", 0)
        local h = self.hgSawUI
        if not h or now - h.t > 0.5 then
            h = { kick = 0, shown = cut, n = n, x = 0, v = 0, was = -10, t = now, open = 0 }
            self.hgSawUI = h
        end
        h.t = now
        if n ~= h.n then h.n, h.kick, h.was = n, 1, now end
        h.kick = math.max(h.kick - ft * 4.2, 0)
        h.open = math.min(h.open + ft * 5, 1)
        h.shown = Lerp(1 - math.exp(-ft * 14), h.shown, cut)
        local kick, shown = h.kick * h.kick, h.shown

        -- the wire swings over with every press; left alone it shows the movement by itself
        local busy = now - h.was < 0.7
        local to = busy and (n % 2 == 0 and 1 or -1) or math.sin(now * 3.4) * 0.5
        local left = ft
        while left > 0 do
            local step = math.min(left, 0.01)
            h.v = h.v + ((to - h.x) * (busy and 420 or 60) - h.v * (busy and 24 or 13)) * step
            h.x = h.x + h.v * step
            left = left - step
        end

        -- red closes in from the edges
        local edge = math.min(26 + 60 * shown + 110 * kick, 200) * h.open
        surface.SetDrawColor(120, 4, 4, edge)
        local ew, eh = W * (0.13 + 0.05 * kick), H * (0.16 + 0.06 * kick)
        surface.SetMaterial(GRAD_L) surface.DrawTexturedRect(0, 0, ew, H)
        surface.SetMaterial(GRAD_R) surface.DrawTexturedRect(W - ew, 0, ew, H)
        surface.SetMaterial(GRAD_U) surface.DrawTexturedRect(0, 0, W, eh)
        surface.SetMaterial(GRAD_D) surface.DrawTexturedRect(0, H - eh, W, eh)

        -- it never quite holds still, and a press throws it about
        local beat = math.max(math.sin(now * 7.5), 0) ^ 6
        local shake = (1.2 + 3 * shown + 17 * kick) * s
        local x = W / 2 + math.Rand(-shake, shake) + h.x * 9 * s
        local y = H * 0.68 + math.Rand(-shake, shake) * 0.7
        local size = (1 + 0.05 * beat + 0.3 * kick) * Lerp(h.open, 1.5, 1)

        -- slashes of blood behind it, one more every few strokes
        for i = 1, 1 + math.floor(shown * 4.01) do
            local w = (300 + 46 * i) * s * size
            local yy = y + (i % 2 == 0 and 1 or -1) * (i - 1) * 17 * s
            -- each one slashed across at its own angle
            local turn = Matrix()
            turn:Translate(Vector(x, yy, 0))
            turn:Rotate(Angle(0, (i % 2 == 0 and 1 or -1) * (4 + i * 4), 0))
            turn:Translate(Vector(-x, -yy, 0))
            cam.PushModelMatrix(turn, true)
            local tall = (92 - 11 * i) * s * size
            K.Stroke(x - w / 2, yy - tall / 2, w, tall, i == 1 and h.open or 1, 96 + 14 * i, 6, 6, 205 - 18 * i)
            cam.PopModelMatrix()
        end

        -- the letter, sawn in two along the wire
        local key = (input.LookupBinding("+use") or "e"):upper()
        local gap = (3 + 15 * shown + 9 * kick) * s
        local slip = (h.x * (5 + 12 * shown + 12 * kick)) * s
        KEY.g, KEY.b = Lerp(math.max(shown * 0.8, kick), 230, 52), Lerp(math.max(shown * 0.8, kick), 218, 44)
        local m = Matrix()
        m:Translate(Vector(x, y, 0))
        m:Scale(Vector(size, size, 1))
        m:Rotate(Angle(0, h.x * 3 + kick * math.Rand(-5, 5), 0))
        m:Translate(Vector(-x, -y, 0))
        cam.PushModelMatrix(m, true)
        render.SetScissorRect(0, 0, W, y, true)
        Key(key, x - slip, y - gap * 0.5)
        render.SetScissorRect(0, y, W, H, true)
        Key(key, x + slip, y + gap * 0.5)
        render.SetScissorRect(0, 0, 0, 0, false)
        cam.PopModelMatrix()

        -- the wire: runs far across, trembles, red as far as it is through
        local half, wx = 250 * s, x + h.x * 120 * s
        local tilt = h.x * 16 * s
        local sag = math.Rand(-1, 1) * (1 + 5 * kick) * s
        K.Line(wx - half, y - tilt + 3 * s, wx + half, y + tilt + 3 * s, 5 * s, 0, 0, 0, 190)
        K.Line(wx - half, y - tilt, x, y + sag, 3 * s, 226, 222, 214, 255)
        K.Line(x, y + sag, wx + half, y + tilt, 3 * s, 226, 222, 214, 255)
        local red = half * (0.12 + 0.88 * shown)
        local ra, rb = math.max(x - red, wx - half), math.min(x + red, wx + half)
        K.Line(ra, y + tilt * (ra - wx) / half, rb, y + tilt * (rb - wx) / half, (4 + 5 * shown + 5 * kick) * s, 205, 14, 12, 255)
        surface.SetDrawColor(24, 22, 22, 255)
        surface.DrawRect(wx - half - 12 * s, y - tilt - 24 * s, 13 * s, 48 * s)
        surface.DrawRect(wx + half - s, y + tilt - 24 * s, 13 * s, 48 * s)

        -- it runs down from the cut
        for i = 1, 9 do
            local len = math.max(shown * 1.25 - (i * 0.37 % 1) * 0.55, 0) * (60 + (i * 53 % 70)) * s
            if len > 1 then
                local dx = x + (i - 5) * 25 * s + math.sin(i * 4.7) * 9 * s
                surface.SetDrawColor(150, 8, 8, 235)
                surface.DrawRect(dx, y, math.max((2 + i % 3) * s, 1), len)
                K.Disc(dx + (1 + i % 3 * 0.5) * s, y + len, (2.4 + i % 3) * s, 150, 8, 8, 235)
            end
        end

        SUB.a = 235 * h.open
        SUB.g, SUB.b = Lerp(kick, 230, 60), Lerp(kick, 218, 50)
        INK.a = 255
        local line = shown > 0.75 and "Finish it" or "Slit the neck"
        local jx, jy = math.Rand(-1, 1) * 9 * kick * s, math.Rand(-1, 1) * 6 * kick * s
        local ty = H * 0.68 + 150 * s
        draw.SimpleText(line, "FracSawLine", W / 2 + jx + 2, ty + jy + 3, INK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(line, "FracSawLine", W / 2 + jx, ty + jy, SUB, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    function SWEP:DrawHUD()
        if GetViewEntity() ~= LocalPlayer() then return end
        if LocalPlayer():InVehicle() then return end
        
        if self:GetStrangling() then
            self:DrawSawPrompt()
        end
    end
end
