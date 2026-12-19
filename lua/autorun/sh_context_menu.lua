-- ============================================================================
-- Context-menu action: Slit neck
--
-- Adds "Slit neck" to ZCity's right-click player context menu for admins.
-- Works on a player or their ragdoll.
-- ============================================================================

if SERVER then
    AddCSLuaFile()
    util.AddNetworkString("ZC_SlitNeckRequest")
end

local function HasAccess(ply)
    if not IsValid(ply) then return false end
    if game.SinglePlayer() then return true end

    -- Listen-server host counts as owner even when the server is not
    -- singleplayer and the host has no admin flag.
    if ply.IsListenServerHost then
        local ok, host = pcall(ply.IsListenServerHost, ply)
        if ok and host then return true end
    end
    if IsListenServerHost then
        local ok, host = pcall(IsListenServerHost)
        if ok and host == ply then return true end
    end

    if (ply.IsSuperAdmin and ply:IsSuperAdmin())
        or (ply.IsAdmin and ply:IsAdmin()) then
        return true
    end
    if ply.ZCTools_GetAccess then
        local ok, allowed = pcall(ply.ZCTools_GetAccess, ply)
        if ok and allowed then return true end
    end
    return false
end

local function TargetPlayer(ent)
    if not IsValid(ent) then return end
    if ent:IsPlayer() then return ent end
    if ent:IsRagdoll() and hg and hg.RagdollOwner then
        local owner = hg.RagdollOwner(ent)
        if IsValid(owner) and owner:IsPlayer() then return owner end
    end
end

if SERVER then
    local function ClearStaleNeckState(target)
        if not IsValid(target) or not target.ZC_Neck then return end
        local rag = target.ZC_Neck.stumbleRag
        if IsValid(rag) and hg.StopRagdollStumble then hg.StopRagdollStumble(rag) end
        target.ZC_Neck = nil
        timer.Remove("ZC_Neck_" .. target:EntIndex())
        target:SetNWBool("ZC_NeckDown", false)
        target:SetNWBool("ZC_NeckActive", false)
        target:SetNWBool("ZC_NeckBoth", false)
        target:SetNWBool("ZC_NeckStagger", false)
    end

    net.Receive("ZC_SlitNeckRequest", function(_, ply)
        local ent = net.ReadEntity()

        if not HasAccess(ply) then
            print("[neckslash] slit denied for " .. (IsValid(ply) and ply:Nick() or "invalid player"))
            return
        end

        local target = TargetPlayer(ent)
        if not IsValid(target) or not target:Alive() then
            if IsValid(ply) then ply:ChatPrint("[neckslash] invalid target") end
            return
        end

        local org = target.organism
        if not org then
            if IsValid(ply) then ply:ChatPrint("[neckslash] target has no organism") end
            return
        end
        org.arterialwounds = org.arterialwounds or {}

        if not isfunction(ZC_NeckSlash) then
            if IsValid(ply) then ply:ChatPrint("[neckslash] server module is not loaded") end
            return
        end

        -- A context click is an explicit "do it now", so clear any stuck state
        -- from an earlier partial attempt before starting a fresh cut.
        ClearStaleNeckState(target)

        -- Make the context action use the same suicide-cut variant as
        -- neckslash_suicide: weapon_melee is a normal-severity sharp hit, so
        -- the suicide roll cannot miss, and the victim gets the self-cut
        -- thought/voice state instead of the generic hit state.
        local oldSuicide = target.suiciding
        local oldHit = target.ZC_LastHit
        target.suiciding = true
        target.ZC_LastHit = {
            class = "weapon_melee",
            bullet = false,
            suicide = true,
            melee = true,
            time = CurTime(),
            amount = 50,
        }

        local callOK, ok = pcall(ZC_NeckSlash, target, nil, false, 0.9)
        if not callOK then
            target.suiciding = oldSuicide
            target.ZC_LastHit = oldHit
            ClearStaleNeckState(target)
        elseif not ok then
            target.suiciding = oldSuicide
            target.ZC_LastHit = oldHit
        else
            -- If the target is a bot or ZCity declined the first fake-ragdoll
            -- creation, make sure the collapse actually starts.
            timer.Simple(0.25, function()
                if not IsValid(target) or not target:Alive() then return end
                local st = target.ZC_Neck
                if not st or IsValid(target.FakeRagdoll) then return end
                if hg and hg.Fake then
                    pcall(hg.Fake, target, nil, false, true)
                end
                target:SetNWBool("ZC_NeckDown", true)
            end)
        end
    end)
end

if CLIENT then
    local registered = false

    local function RegisterMenu()
        if registered then return end
        if not properties or not properties.Add then return end
        registered = true

        properties.Add("zc_slit_neck", {
            MenuLabel = "Slit neck",
            Order = 8,
            MenuIcon = "icon16/cross.png",

            Filter = function(self, ent, ply)
                if not HasAccess(ply) then return false end
                local target = TargetPlayer(ent)
                return IsValid(target) and target:Alive()
            end,

            Action = function(self, ent)
                net.Start("ZC_SlitNeckRequest")
                net.WriteEntity(ent)
                net.SendToServer()
            end,
        })

        print("[neckslash] Slit neck context menu registered")
    end

    -- properties is created by the base gamemode after lua/autorun runs. Try
    -- again once the gamemode/map is ready instead of silently bailing.
    hook.Add("InitPostEntity", "ZC_SlitNeckMenu", RegisterMenu)
    hook.Add("OnGamemodeLoaded", "ZC_SlitNeckMenu", RegisterMenu)
    timer.Simple(1, RegisterMenu)
    timer.Simple(5, RegisterMenu)

    concommand.Add("neckslash_menu", function()
        local ply = LocalPlayer()
        print("[neckslash] properties:", tostring(properties ~= nil and properties.Add ~= nil))
        print("[neckslash] menu registered:", registered)
        print("[neckslash] access:", tostring(HasAccess(ply)))
    end)

    -- Fallback for when the context menu itself is unavailable: look at a
    -- player/ragdoll and run this from the console.
    concommand.Add("neckslash_target", function()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end
        local tr = ply:GetEyeTrace()
        local ent = tr and tr.Entity
        if not IsValid(ent) then
            print("[neckslash] look at a player or their ragdoll first")
            return
        end
        net.Start("ZC_SlitNeckRequest")
        net.WriteEntity(ent)
        net.SendToServer()
    end)
end
