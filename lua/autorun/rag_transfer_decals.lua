if SERVER then
    util.AddNetworkString("ServerRagdollTransferDecals")

    hook.Add("CreateEntityRagdoll", "ServerRagdollTransferDecals", function(ent, rag)
        net.Start("ServerRagdollTransferDecals")
        net.WriteEntity(rag)
        net.WriteEntity(ent)
        net.Broadcast()
    end)
end

if CLIENT then

    local IsValid = IsValid
    local CurTime = CurTime
    local string_lower = string.lower
    local table_remove = table.remove
    local pcall = pcall

    local SEARCH_RADIUS = 300
    local SEARCH_RADIUS_SQR = SEARCH_RADIUS * SEARCH_RADIUS
    local pending = {}

    local CORPSE_CLASSES = {
        ["prop_ragdoll"] = true,
        ["prop_dynamic"] = true,
        ["prop_physics"] = true,
        ["prop_vj_animatable"] = true
    }

    local function IsTrackedNPC(ent)
        if not IsValid(ent) then return false end
        return ent:GetShouldServerRagdoll()
            or ent:GetNWBool("IsZBaseNPC", false)
            or ent.IsVJBaseSNPC == true
            or ent.IsDrGNextbot == true
            or ent:IsNPC()
            or ent:IsNextBot()
    end

    local function IsCorpseEntity(ent)
        if not IsValid(ent) then return false end

        local class = string_lower(ent:GetClass() or "")
        if CORPSE_CLASSES[class] then return true end
        if ent.IsVJBaseCorpse or ent.IsDrGCorpse or class:find("corpse", 1, true) or class:find("ragdoll", 1, true) then 
            return true 
        end

        return false
    end

    local function TrySnatch(fromEnt, pos, mdl, rag)
        if not IsValid(fromEnt) or not IsValid(rag) then return false end
        if rag.DecalTransferDone then return false end
        if not IsCorpseEntity(rag) then return false end

        local ragModel = string_lower(rag:GetModel() or "")
        if ragModel ~= mdl then return false end
        if rag:GetPos():DistToSqr(pos) > SEARCH_RADIUS_SQR then return false end

        pcall(function()
            rag:SnatchModelInstance(fromEnt)
            rag.DecalTransferDone = true
        end)
        return true
    end

    -- Point A to Point B: Capturing dying NPC into temporary holding container
    hook.Add("EntityRemoved", "ServerRagdollTransferDecals", function(ent)
        if not IsTrackedNPC(ent) then return end

        local rawMdl = ent:GetModel()
        if not rawMdl or rawMdl == "" or rawMdl == "models/error.mdl" then return end
        
        local mdl = string_lower(rawMdl)
        local pos = ent:GetPos()

        -- Check if a physical corpse already exists nearby
        local searchBox = Vector(SEARCH_RADIUS, SEARCH_RADIUS, SEARCH_RADIUS)
        for _, rag in ipairs(ents.FindInBox(pos - searchBox, pos + searchBox)) do
            if TrySnatch(ent, pos, mdl, rag) then return end
        end

        -- Spawn temporary holding container (Point B)
        local rescue = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
        if not IsValid(rescue) then return end
        rescue:SetNoDraw(true)
        
        pcall(function()
            rescue:SnatchModelInstance(ent)
        end)

        pending[#pending + 1] = { copy = rescue, pos = pos, model = mdl, time = CurTime() }
    end)

    -- Point C: Transferring from holding container to the final corpse (with 1-tick engine grace period)
    hook.Add("OnEntityCreated", "ServerRagdollTransferDecals", function(ent)
        timer.Simple(0, function()
            if not IsValid(ent) or ent.DecalTransferDone then return end
            if not IsCorpseEntity(ent) then return end

            local rawMdl = ent:GetModel()
            if not rawMdl or rawMdl == "" or rawMdl == "models/error.mdl" then return end
            local ragModel = string_lower(rawMdl)

            for i = #pending, 1, -1 do
                local p = pending[i]
                if not IsValid(p.copy) then
                    table_remove(pending, i)
                elseif p.model == ragModel then
                    pcall(function()
                        ent:SnatchModelInstance(p.copy)
                        ent.DecalTransferDone = true
                        if IsValid(p.copy) then p.copy:Remove() end
                    end)
                    table_remove(pending, i)
                    break
                end
            end
        end)
    end)

    -- Background cleanup sweep
    timer.Create("ServerRagdollTransferDecals_Sweep", 0.5, 0, function()
        local now = CurTime()

        for i = #pending, 1, -1 do
            local p = pending[i]

            if not IsValid(p.copy) then
                table_remove(pending, i)
            elseif now - p.time > 10 then
                p.copy:Remove()
                table_remove(pending, i)
            end
        end
    end)

    net.Receive("ServerRagdollTransferDecals", function()
        local rag = net.ReadEntity()
        local ent = net.ReadEntity()

        if IsValid(ent) and IsValid(rag) and not rag.DecalTransferDone then
            pcall(function()
                rag:SnatchModelInstance(ent)
                rag.DecalTransferDone = true
            end)
        end
    end)

end