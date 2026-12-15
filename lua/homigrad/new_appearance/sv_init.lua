-- 
util.AddNetworkString("Get_Appearance")
util.AddNetworkString("OnlyGet_Appearance")
hg.Appearance = hg.Appearance or {}
local APmodule = hg.Appearance

hg.PointShop = hg.PointShop or {}
local PSmodule = hg.PointShop

local function CheckAttachments(ply,tbl)
    if !IsValid(ply) or !ply:IsPlayer() then return end
    --print(ply:PS_HasItem(uid))
    if hg.Appearance.GetAccessToAll(ply) then return tbl end
    for i = 1, #tbl.AAttachments do
        local uid = tbl.AAttachments[i]
        if PSmodule.Items[uid] and (!ply:PS_HasItem(uid) and ply:IsPlayer()) then
            tbl.AAttachments[i] = ""
            ply:ChatPrint(uid .. " - not bought, removed")
        end

        if hg.Accessories[uid] and hg.Accessories[uid].disallowinappearance then
            tbl.AAttachments[i] = ""
            if ply.ChatPrint then ply:ChatPrint(uid .. " - is disallowed in default appearance, removed") end
        end
    end

    local tMdl = APmodule.PlayerModels[1][tbl.AModel] or APmodule.PlayerModels[2][tbl.AModel] or tbl.AModel
    tbl.ABodygroups = tbl.ABodygroups or {}
    for k,v in pairs(tbl.ABodygroups) do
        if not hg.Appearance.Bodygroups[k] then continue end
        if not hg.Appearance.Bodygroups[k][tMdl.sex and 2 or 1] then continue end
        local bodygroup = hg.Appearance.Bodygroups[k][tMdl.sex and 2 or 1][v]

        if not bodygroup then continue end

        local uid = bodygroup["ID"]
        --print(bodygroup[2],uid,PSmodule.Items[uid],ply:PS_HasItem(uid))
        if bodygroup[2] and uid and PSmodule.Items[uid] and (!ply:PS_HasItem(uid) and ply:IsPlayer()) then
            tbl.ABodygroups[k] = nil
            ply:ChatPrint(v .. " - not bought, removed")
        end
    end

    return tbl
end

local function ForceApplyAppearance(ply, tbl, noModelChange)
    local tMdl = APmodule.PlayerModels[1][tbl.AModel] or APmodule.PlayerModels[2][tbl.AModel] or tbl.AModel
    local mdl = istable(tMdl) and tMdl.mdl or tMdl
    if not noModelChange and mdl and mdl ~= ply:GetModel() then
        ply:SetModel(mdl)
    end

    local clr = tbl.AColor
    if ply.SetPlayerColor then
        ply:SetPlayerColor(Vector(clr.r / 255,clr.g / 255,clr.b / 255))
    end
    ply:SetNWVector( "PlayerColor", Vector(clr.r / 255,clr.g / 255,clr.b / 255) )

    ply:SetSubMaterial()

    local mats = ply:GetMaterials()
    --PrintTable(mats)
    if istable(tMdl) then
        for k, v in pairs(tMdl.submatSlots) do
            --print(k)
            local slot = 1
            for i = 1, #mats do
                --print(mats[i], v,mats[i] == v, i)
                if mats[i] == v then slot = i-1 break end
            end
            ply:SetSubMaterial(slot, hg.Appearance.Clothes[tMdl.sex and 2 or 1][tbl.AClothes[k]] or hg.Appearance.Clothes[tMdl.sex and 2 or 1]["normal"] )
            ply:SetNWString("Colthes" .. k,tbl.AClothes[k] or "normal")
            --print("true")
        end
    end
    for i = 1, #mats do
        if hg.Appearance.FacemapsSlots[mats[i]] and hg.Appearance.FacemapsSlots[mats[i]][tbl.AFacemap] then
            ply:SetSubMaterial(i - 1, hg.Appearance.FacemapsSlots[mats[i]][tbl.AFacemap])
        end
    end

    ply:SetNWString("PlayerName", tbl.AName)
    ply:SetBodyGroups( "00000000000000000000" )
    --print(mdl)
    --if mdl == "models/zcity/m/male_09.mdl" and ply:SteamID() == "STEAM_0:1:163575696" then
    --    timer.Simple(0,function()
    --    ply:SetBodygroup( 1,7 )
    --    end)
    --end

    local bodygroups = ply:GetBodyGroups()
    tbl.ABodygroups = tbl.ABodygroups or {}
    for k, v in ipairs(bodygroups) do
        if !v.name then continue end
        if hg.Appearance.Bodygroups[v.name] then ply:SetBodygroup(k-1, 0) end -- reset first, so "None" really takes them off
        if !tbl.ABodygroups[v.name] then continue end
        if !hg.Appearance.Bodygroups[v.name] then continue end
        --PrintTable(hg.Appearance.Bodygroups[v.name][tMdl.sex and 2 or 1])
        for i = 0, #v.submodels do
            local b = v.submodels[i]
            if !hg.Appearance.Bodygroups[v.name][tMdl.sex and 2 or 1][tbl.ABodygroups[v.name]] then continue end
            if hg.Appearance.Bodygroups[v.name][tMdl.sex and 2 or 1][tbl.ABodygroups[v.name]][1] != b then continue end
            ply:SetBodygroup(k-1,i)
        end
    end

    ply:SetNetVar("Accessories", tbl.AAttachments)

    ply.CurAppearance = {}
    table.CopyFromTo(tbl, ply.CurAppearance)
end


local function WearAppearance(ply,tbl)
    local checked = CheckAttachments(ply,tbl)
    ForceApplyAppearance(ply,checked)
end

APmodule.ForceApplyAppearance = ForceApplyAppearance

local tWaitResponse = {}

function ApplyAppearance(Client,tAppearance,bRandom,bResponeIsValid,bUseCahsed)
    if not IsValid(Client) then return end
    -- Bart and Homer have fixed class models; don't let appearances override them
    if Client.PlayerClassName == "homer" or Client.PlayerClassName == "bart" then return end
    if bRandom or (Client.IsBot and Client:IsBot() and (not Client.CurAppearance or table.IsEmpty(Client.CurAppearance))) or (Client.IsRagdoll and Client:IsRagdoll()) then
        tAppearance = APmodule.GetRandomAppearance()
        WearAppearance(Client,tAppearance)
        return
    end
    if bUseCahsed then
        tAppearance = APmodule.GetRandomAppearance()
        tAppearance = Client.CachedAppearance or tAppearance
        --Client:ChatPrint(tAppearance.AModel)
        if !APmodule.AppearanceValidater(tAppearance) then tAppearance = APmodule.GetRandomAppearance() end
        net.Start("OnlyGet_Appearance")
        net.Send(Client)
        WearAppearance(Client,tAppearance)
        -- remember what this spawn put on, so the client's fresh answer can
        -- replace it if the cache was stale (see OnlyGet_Appearance below)
        Client.hgCacheWorn = Client.CurAppearance
        Client.hgCacheWornAt = CurTime()
        return
    end

    if !bResponeIsValid then
        tWaitResponse[Client] = CurTime() + 3
        net.Start("Get_Appearance")
        net.Send(Client)
    return end
    local deadline = tWaitResponse[Client]
    tWaitResponse[Client] = nil
    -- The response is only useful while the request is still pending. The
    -- old check was inverted: it treated a prompt (valid) response as a
    -- timeout and replaced the player's chosen appearance with a random one.
    if deadline and deadline < CurTime() then
        ApplyAppearance(Client,nil,true)
    return end

    if !tAppearance then ApplyAppearance(Client,nil,true) return end
    if !APmodule.AppearanceValidater(tAppearance) then ApplyAppearance(Client,nil,true) return end

    WearAppearance(Client,tAppearance)
end

net.Receive("Get_Appearance",function(len,client)
    local tAppearance = net.ReadTable()
    local bRandom = net.ReadBool()
    if !APmodule.AppearanceValidater(tAppearance) then bRandom = true end

    ApplyAppearance(client,tAppearance, table.IsEmpty(tAppearance) and true or bRandom,true)
end)

net.Receive("OnlyGet_Appearance",function(len,client)
    local tAppearance = net.ReadTable()
    local bRandom = !tAppearance or table.IsEmpty(tAppearance)
    local bValid = not bRandom and APmodule.AppearanceValidater(tAppearance)
    --client:ChatPrint(bRandom)
    -- Cache only. Modes may deliberately force a random/disguise appearance
    -- for a classless player (homicide disguised, slasher killer), so applying
    -- the client's normal appearance here would overwrite that disguise.
    local old = client.CachedAppearance
    client.CachedAppearance = bValid and tAppearance or APmodule.GetRandomAppearance()

    -- The spawn wears the cached copy first and asks the client at the same
    -- time. If that copy was stale (an old or random one) the player wore the
    -- wrong look for the whole round. Put the fresh one on, but only if the
    -- body still wears exactly what that spawn applied: a disguise, a class
    -- outfit or a mode's own look replaces CurAppearance and is left alone.
    if bValid and IsValid(client) and client:Alive()
        and client.hgCacheWorn ~= nil and client.CurAppearance == client.hgCacheWorn
        and CurTime() - (client.hgCacheWornAt or -100) < 5
        and not (old and util.TableToJSON(old) == util.TableToJSON(tAppearance))
        -- classes (police, SWAT...) set their own model/outfit after the
        -- appearance pass without replacing CurAppearance: never undo those
        and (not client.PlayerClassName or client.PlayerClassName == "" or client.PlayerClassName == "none")
        and (function()
            local w = client.hgCacheWorn
            local t = w and (APmodule.PlayerModels[1][w.AModel] or APmodule.PlayerModels[2][w.AModel])
            local mdl = istable(t) and t.mdl or t
            return isstring(mdl) and mdl == client:GetModel()
        end)() then
        client.hgCacheWorn = nil
        local copy = table.Copy(tAppearance)
        WearAppearance(client, copy)
    end
end)

-- Ask joining players for their saved appearance while they are still loading
-- in spectator. This means their first real spawn can use the selected
-- appearance instead of a random one. Retry once if the client was not ready
-- for the first request. This only fills CachedAppearance; it never applies
-- an appearance, so forced/disguised appearances are unaffected.
local function RequestCachedAppearance(ply)
    if not IsValid(ply) or (ply.IsBot and ply:IsBot()) then return end
    net.Start("OnlyGet_Appearance")
    net.Send(ply)
end
hook.Add("PlayerInitialSpawn", "Appearance_Precache", function(ply)
    timer.Simple(2, function()
        if IsValid(ply) and not ply.CachedAppearance then RequestCachedAppearance(ply) end
    end)
    timer.Simple(6, function()
        if IsValid(ply) and not ply.CachedAppearance then RequestCachedAppearance(ply) end
    end)
end)

APmodule.ApplyAppearance = ApplyAppearance

-- Ragdoll apply
function ApplyAppearanceRagdoll(ent, ply)
    local Appearance = ply.CurAppearance
    if !Appearance then return end
    ent:SetNWString("PlayerName", ply:GetNWString("PlayerName", Appearance.AName))
    ent:SetNetVar("Accessories", ply:GetNetVar("Accessories",""))

    local tMdl = APmodule.PlayerModels[1][ent:GetModel()] or APmodule.PlayerModels[2][ent:GetModel()] or ent:GetModel()
    if istable(tMdl) then
        for k,v in pairs(tMdl.submatSlots) do
            ent:SetNWString("Colthes" .. k,ply:GetNWString("Colthes" .. k,"normal"))
        end
    end
end

-- Apply appearance on every gamemode (let zcity decide). For modes in the
-- shared default-appearance list, apply even during OverrideSpawn so a default
-- zcity appearance is always present; fake-exit sets hg_fake_exiting to skip.
-- hg.ShouldApplyDefaultAppearance (lua/homigrad/sh_default_appearance.lua) is
-- the single source of truth so this list cannot drift out of sync again.
local function IsDefaultAppearanceMode()
    return hg.ShouldApplyDefaultAppearance and hg.ShouldApplyDefaultAppearance() or false
end
hook.Add("PlayerSpawn","SetAppearance",function(ply)
    local round = CurrentRound and CurrentRound()
    local modeOverride = round and round.OverrideSpawn
    local override = OverrideSpawn or modeOverride
    if override and not (IsDefaultAppearanceMode() and not ply.hg_fake_exiting) then return end
    timer.Simple(0,function()
        if not IsValid(ply) then return end
        -- A mode may assign a class immediately after calling ply:Spawn().
        -- Class On() already applies its own appearance/model; letting this
        -- default pass run afterwards would replace e.g. SWAT/Combine/Gordon
        -- models with a random civilian model.
        local className = ply.PlayerClassName
        if className and className ~= "" and className ~= "none" then return end
        ApplyAppearance(ply,nil,nil,nil,true)
        --ply.OldAppearance = false
    end)
end)