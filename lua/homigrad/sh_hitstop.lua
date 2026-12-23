hg = hg or {}

-- A sound for a blow someone actually landed. Bodies are kept quiet
-- (fake/sv_ragdoll_fall_sounds.lua), and that also swallowed every punch and
-- kick thrown within reach of one: these get through.
function hg.HitSound(snd, pos, level, pitch, volume)
	hg.hitSoundOpen = true
	sound.Play(snd, pos, level or 75, pitch or 100, volume or 1)
	hg.hitSoundOpen = nil
end

local HITSTOP_NET = "hg_hitstop"

-- Damage types that feel like a physical impact. Bleeding, fire, falls and
-- explosions do not freeze anything.
local HITSTOP_DAMAGE = bit.bor(DMG_BULLET, DMG_BUCKSHOT, DMG_SNIPER, DMG_SLASH, DMG_CLUB)
local HITSTOP_MELEE = bit.bor(DMG_SLASH, DMG_CLUB)

if SERVER then
    util.AddNetworkString(HITSTOP_NET)

    function hg.Hitstop(attacker, target, duration, position)
        -- the world is a fine thing to break your knuckles on
        if not IsValid(attacker) or not (IsValid(target) or target == game.GetWorld()) then return end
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

        -- bare fists do little damage but have to feel like they land
        if IsValid(inflictor) and inflictor.HitstopMul then duration = math.min(duration * inflictor.HitstopMul, 0.17) end

        -- Finishing blow: hold the freeze a little longer.
        if (ent:IsPlayer() or ent:IsNPC()) and ent:Health() <= 0 then
            duration = duration + 0.04
        end

        hg.Hitstop(attacker, ent, duration, ent:WorldSpaceCenter())
    end)
else
    hg.HitstopEntities = hg.HitstopEntities or {}
    hg.HitstopWeapons = hg.HitstopWeapons or {}

    -- The clock a weapon's animation runs on. An impact nearly stops it, then it
    -- runs a bit faster until it has caught up: a bite and a follow-through, not
    -- a freeze that snaps forward.
    local CREEP, CATCH_UP = 0.08, 1.3

    function hg.HitstopVisualTime(wep)
        if not IsValid(wep) then return CurTime() end
        local off = wep.hgHitstopOffset
        if not off then return CurTime() end

        local frame = FrameNumber()
        if wep.hgHitstopFrame ~= frame then
            wep.hgHitstopFrame = frame
            local now = RealTime()
            local dt = math.Clamp(now - (wep.hgHitstopLastTime or now), 0, 0.1)
            wep.hgHitstopLastTime = now

            if (wep.hgHitstopUntil or 0) > now then
                off = off + dt * (1 - CREEP)
            else
                off = off - dt * CATCH_UP
            end
            if off <= 0 then
                wep.hgHitstopOffset = nil
                return CurTime()
            end
            wep.hgHitstopOffset = off
        end

        return CurTime() - off
    end

    -- walking and swinging bodies: the game sets their playback rate every
    -- frame, so the hold has to happen here or it does nothing
    local RECOVER = 0.16
    hook.Add("UpdateAnimation", "HG.Hitstop", function(ply)
        local till = ply.hgHitstopUntil
        if till and till > RealTime() then
            ply:SetPlaybackRate(0.05)
            return true
        end
    end)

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

        -- a kick is posed by hand on its own clock (cl_kick_pose.lua)
        if IsValid(attacker) and attacker:IsPlayer() and attacker:GetNWFloat("InLegKick", 0) > CurTime() then
            attacker.hgHitstopOffset = attacker.hgHitstopOffset or 0
            attacker.hgHitstopLastTime = RealTime()
        end

        freeze(target)

        if IsValid(target) and target:IsPlayer() then
            freeze(target:GetNWEntity("FakeRagdoll"))
        end

        local wep = IsValid(weapon) and weapon or (IsValid(attacker) and attacker:GetActiveWeapon()) or nil
        if IsValid(wep) then
            wep.hgHitstopUntil = math.max(wep.hgHitstopUntil or 0, untilTime)
            wep.hgHitstopOffset = wep.hgHitstopOffset or 0
            wep.hgHitstopLastTime = RealTime()
            hg.HitstopWeapons[wep] = true

            -- bare fists jolt back off what they hit (cl_fist_pose.lua)
            if wep.PowerWind then
                wep.hgFistStop = CurTime()
                wep.hgFistStopPow = math.Clamp((untilTime - RealTime()) / 0.09, 0.6, 1.5)
            end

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
            else
                -- picks up speed again instead of jumping back to it
                local since = now - (ent.hgHitstopUntil or 0)
                if since >= RECOVER then
                    ent:SetPlaybackRate(ent.hgHitstopPlaybackRate or 1)
                    ent.hgHitstopPlaybackRate = nil
                    ent.hgHitstopUntil = nil
                    hg.HitstopEntities[ent] = nil
                elseif since >= 0 and not ent:IsPlayer() then
                    ent:SetPlaybackRate((ent.hgHitstopPlaybackRate or 1) * (0.3 + 0.7 * since / RECOVER))
                end
            end
        end

        for wep in pairs(hg.HitstopWeapons) do
            if not IsValid(wep) then
                hg.HitstopWeapons[wep] = nil
            elseif (wep.hgHitstopUntil or 0) <= now then
                -- the offset itself runs out in HitstopVisualTime; nobody
                -- drawing the weapon for a while: forget it
                if not wep.hgHitstopOffset or now - (wep.hgHitstopLastTime or 0) > 0.5 then
                    wep.hgHitstopUntil = nil
                    wep.hgHitstopOffset = nil
                    wep.hgHitstopLastTime = nil
                    hg.HitstopWeapons[wep] = nil
                end
            end
        end
    end)
end