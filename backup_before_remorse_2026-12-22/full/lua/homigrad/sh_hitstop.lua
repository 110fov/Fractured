hg = hg or {}

local HITSTOP_NET = "hg_hitstop"

-- Damage types that feel like a physical impact. Bleeding, fire, falls and
-- explosions do not freeze anything.
local HITSTOP_DAMAGE = bit.bor(DMG_BULLET, DMG_BUCKSHOT, DMG_SNIPER, DMG_SLASH, DMG_CLUB)
local HITSTOP_MELEE = bit.bor(DMG_SLASH, DMG_CLUB)

if SERVER then
    util.AddNetworkString(HITSTOP_NET)

    function hg.Hitstop(attacker, target, duration, position)
        if not IsValid(attacker) or not IsValid(target) then return end
        if duration <= 0 then return end
        if attacker == target then return end

        -- Melee/fake hits have no active weapon; NULL just means there is no
        -- weapon model to freeze.
        local weapon = (attacker:IsPlayer() or attacker:IsNPC()) and attacker:GetActiveWeapon() or nil
        if IsValid(weapon) and weapon.NoHitstop then return end

        net.Start(HITSTOP_NET)
            net.WriteEntity(attacker)
            net.WriteEntity(target)
            net.WriteEntity(IsValid(weapon) and weapon or NULL)
            net.WriteFloat(duration)
        net.SendPVS(position or target:GetPos())
    end

    -- Trigger automatically on real bullet / melee hits, so every weapon and
    -- the fake fists/kicks get the freeze without editing them one by one.
    hook.Add("PostEntityTakeDamage", "HG.HitstopImpact", function(ent, dmg, took)
        if not took or not IsValid(ent) then return end
        if not (ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll()) then return end

        local attacker = dmg:GetAttacker()
        if not IsValid(attacker) or attacker == ent then return end
        if not (attacker:IsPlayer() or attacker:IsNPC()) then return end

        -- Weapons that opt out keep their normal animation; the mace uses
        -- this so its hit-stop viewmodel freeze is disabled.
        local active = attacker.GetActiveWeapon and attacker:GetActiveWeapon() or nil
        local inflictor = dmg.GetInflictor and dmg:GetInflictor() or nil
        if (IsValid(active) and active.NoHitstop) or (IsValid(inflictor) and inflictor.NoHitstop) then return end

        local damage = dmg:GetDamage()
        if damage < 0.5 or not dmg:IsDamageType(HITSTOP_DAMAGE) then return end

        -- A shotgun lands all of its pellets in the same tick: one freeze per
        -- hit, not one per pellet.
        local now = CurTime()
        if (attacker.hgHitstopNext or 0) > now then return end
        attacker.hgHitstopNext = now + 0.07

        local duration
        if dmg:IsDamageType(HITSTOP_MELEE) then
            duration = math.Clamp(0.05 + damage * 0.002, 0.06, 0.14)
        else
            duration = math.Clamp(0.015 + damage * 0.0006, 0.025, 0.045)
        end

        -- Finishing blow: hold the freeze a little longer.
        if (ent:IsPlayer() or ent:IsNPC()) and ent:Health() <= 0 then
            duration = duration + 0.04
        end

        hg.Hitstop(attacker, ent, duration, ent:WorldSpaceCenter())
    end)
else
    hg.HitstopEntities = hg.HitstopEntities or {}
    hg.HitstopWeapons = hg.HitstopWeapons or {}

    function hg.HitstopVisualTime(wep)
        if not IsValid(wep) or (wep.hgHitstopUntil or 0) <= RealTime() then
            return CurTime()
        end

        local now = RealTime()
        wep.hgHitstopOffset = (wep.hgHitstopOffset or 0) + now - (wep.hgHitstopLastTime or now)
        wep.hgHitstopLastTime = now

        return CurTime() - wep.hgHitstopOffset
    end

    net.Receive(HITSTOP_NET, function()
        local attacker = net.ReadEntity()
        local target = net.ReadEntity()
        local weapon = net.ReadEntity()
        local untilTime = RealTime() + net.ReadFloat()

        local function freeze(ent)
            if not IsValid(ent) or ent:IsWorld() then return end

            ent.hgHitstopUntil = math.max(ent.hgHitstopUntil or 0, untilTime)
            ent.hgHitstopPlaybackRate = ent.hgHitstopPlaybackRate or ent:GetPlaybackRate()
            ent:SetPlaybackRate(0)
            hg.HitstopEntities[ent] = true
        end

        freeze(attacker)

        -- In fake mode the visible body is the ragdoll, not the hidden player.
        if IsValid(attacker) then
            freeze(attacker:GetNWEntity("FakeRagdoll"))
        end

        freeze(target)

        if IsValid(target) and target:IsPlayer() then
            freeze(target:GetNWEntity("FakeRagdoll"))
        end

        local wep = IsValid(weapon) and weapon or (IsValid(attacker) and attacker:GetActiveWeapon()) or nil
        if IsValid(wep) then
            wep.hgHitstopUntil = math.max(wep.hgHitstopUntil or 0, untilTime)
            wep.hgHitstopOffset = 0
            wep.hgHitstopLastTime = RealTime()
            hg.HitstopWeapons[wep] = true

            -- The gun on screen is a separate world model, not the weapon entity.
            freeze(wep.worldModel)
            if wep.GetWM then freeze(wep:GetWM()) end
        end
    end)

    hook.Add("Think", "HG.HitstopRestorePlayback", function()
        local now = RealTime()

        for ent in pairs(hg.HitstopEntities) do
            if not IsValid(ent) then
                hg.HitstopEntities[ent] = nil
            elseif (ent.hgHitstopUntil or 0) <= now then
                ent:SetPlaybackRate(ent.hgHitstopPlaybackRate or 1)
                ent.hgHitstopPlaybackRate = nil
                ent.hgHitstopUntil = nil
                hg.HitstopEntities[ent] = nil
            end
        end

        for wep in pairs(hg.HitstopWeapons) do
            if not IsValid(wep) then
                hg.HitstopWeapons[wep] = nil
            elseif (wep.hgHitstopUntil or 0) <= now then
                wep.hgHitstopUntil = nil
                wep.hgHitstopOffset = nil
                wep.hgHitstopLastTime = nil
                hg.HitstopWeapons[wep] = nil
            end
        end
    end)
end
