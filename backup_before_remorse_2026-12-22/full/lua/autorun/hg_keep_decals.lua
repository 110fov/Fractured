-- ============================================================================
-- Keep model decals through ZCity fake and death ragdolls
--
-- SnatchModelInstance moves the model instance (and every decal on it) from
-- one entity to another. This wires that transfer into ZCity's hg.Fake /
-- hg.FakeUp lifecycle as well as the normal death ragdoll.
-- ============================================================================

if SERVER then
    util.AddNetworkString("HG_KeepDecals")

    local function Send(src, dst)
        if not IsValid(src) or not IsValid(dst) then return end
        net.Start("HG_KeepDecals")
            net.WriteEntity(src)
            net.WriteEntity(dst)
        net.Broadcast()
    end

    -- Player -> fake ragdoll.
    hook.Add("Fake", "HG_KeepDecals", function(ply, rag)
        Send(ply, rag)
    end)

    -- Fake ragdoll -> player (hg.FakeUp fires this before removing the ragdoll).
    hook.Add("Fake Up", "HG_KeepDecals", function(ply, rag)
        Send(rag, ply)
    end)

    -- Player -> death ragdoll (also covers fake ragdolls if the engine hook
    -- fires there first; the destination flag prevents a double transfer).
    hook.Add("Ragdoll_Create", "HG_KeepDecals", function(ply, rag)
        Send(ply, rag)
    end)
end

if CLIENT then
    net.Receive("HG_KeepDecals", function()
        local src = net.ReadEntity()
        local dst = net.ReadEntity()

        if not IsValid(src) or not IsValid(dst) then return end

        local srcRag = src:IsRagdoll()
        local dstRag = dst:IsRagdoll()
        if (srcRag and src.HG_DecalTransferred)
            or (dstRag and dst.DecalTransferDone) then
            return
        end

        pcall(dst.SnatchModelInstance, dst, src)

        -- Only mark the temporary ragdoll side. Player flags must stay clear
        -- or a later fake/death transfer would be skipped.
        if srcRag then src.HG_DecalTransferred = true end
        if dstRag then dst.DecalTransferDone = true end
    end)
end
