-- ============================================================================
-- Azkabath's Dynamic Fabric - Fractured port
--
-- Adds the folding-cloth detail pass from Azkabath's addon to citizen shirts
-- and ZCity player/NPC clothing. The original addon replaced the whole shirt
-- sub-material with one shared material, which loses ZCity's clothing texture,
-- player-colour tint, bump map and phong settings.
--
-- This port clones the entity's current shirt material, adds the fabric detail
-- pass to that clone, and keeps the cloned material per entity so the wrinkle
-- amount can follow that entity's spine bend independently.
-- ============================================================================

if not CLIENT then return end

-- The texture lives in Fractured under its own path so a still-subscribed copy
-- of the original workshop addon cannot fight over the same asset.
local DETAIL_TEXTURE = "models/fractured/dynamic_fabric/azkabath/folds_tex"
local LEGACY_DETAIL_TEXTURE = "models/dynamic_fabric/azkabath/citizen_sheet_folds"

local cvEnabled = CreateClientConVar("hg_dynamic_fabric", "1", true, false,
    "Enable Azkabath's dynamic fabric wrinkles on shirts", 0, 1)
local cvIntensity = CreateClientConVar("hg_dynamic_fabric_intensity", "1", true, false,
    "Dynamic fabric wrinkle intensity", 0, 1)

-- Base model material names that identify the shirt slot. ZCity's player
-- models use players_sheet or citizen_sheet1; stock citizen NPCs use
-- citizen_sheet.
local SHIRT_MATERIALS = {
    players_sheet = true,
    citizen_sheet = true,
    citizen_sheet1 = true,
    female_citizen_sheet1 = true,
    refugee_sheet = true,
    rebel_sheet = true,
    rebel_sheet_bloody = true,
}

local tracked = {}
local fabricSources = {}
local materialSerial = 0
local sessionTag = tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))

local function IsSupportedEntity(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then return true end
    if ent:IsNPC() then return true end
    if ent:IsRagdoll() then return true end
    return ent:GetClass() == "prop_ragdoll"
end

local function GetShirtSlots(ent)
    local slots = {}
    local mats = ent:GetMaterials()
    if not mats then return slots end

    for i = 1, #mats do
        local path = mats[i]
        if type(path) == "string" then
            local name = string.lower(path)
            name = string.match(name, "([^/\\]+)$") or name
            name = string.gsub(name, "%.vmt$", "")
            if SHIRT_MATERIALS[name] then
                slots[#slots + 1] = { slot = i - 1, material = path }
            end
        end
    end

    return slots
end

-- Read the networked colour directly. The fake system replaces
-- Entity:GetPlayerColor() with GetNWVector("PlayerColor", Vector(0, 0, 0)),
-- so a deliberately chosen black outfit and an unset colour are
-- indistinguishable through that helper. Zero is a valid player choice
-- (the appearance editor allows pure black), and treating it as "no colour"
-- is what forced every black/tinted shirt to white.
local MISSING_COLOR = Vector(-1, -1, -1)

local function ReadNetworkedColor(ent)
    if not IsValid(ent) or not ent.GetNWVector then return nil end

    local col = ent:GetNWVector("PlayerColor", MISSING_COLOR)
    -- Valid player colours are non-negative. The negative sentinel tells an
    -- unset variable apart from a deliberately black one.
    if isvector(col) and (col.x >= 0 or col.y >= 0 or col.z >= 0) then
        return col
    end

    return nil
end

local function GetEntityColor(ent)
    if not IsValid(ent) then return nil end

    local col = ReadNetworkedColor(ent)
    if col then return col end

    -- Ragdolls/corpses carry their own networked colour while the owner is
    -- still linked; use the owner as a fallback because the ragdoll value can
    -- be copied before the appearance pass finished.
    local owner = hg and hg.RagdollOwner and hg.RagdollOwner(ent) or nil
    if IsValid(owner) then
        col = ReadNetworkedColor(owner)
        if col then return col end
    end

    -- Only players fall back to the engine colour; for props and unowned
    -- ragdolls an unset value must stay nil so the original VMT proxy is used
    -- instead of an arbitrary tint.
    if ent:IsPlayer() and ent.GetPlayerColor then
        col = ent:GetPlayerColor()
        if isvector(col) then return col end
    end

    return nil
end

local function VectorToString(vec)
    -- Match the Clamp proxy in the ZCity clothing VMTs (0.01 .. 1.25) so a
    -- deliberately black outfit keeps the same near-black shading as the
    -- original PlayerColor proxy instead of becoming an unlit black blob.
    return string.format("%.4f %.4f %.4f",
        math.Clamp(vec.x, 0.01, 1.25),
        math.Clamp(vec.y, 0.01, 1.25),
        math.Clamp(vec.z, 0.01, 1.25))
end

local function KeyEnabled(value)
    if value == true then return true end
    local number = tonumber(value)
    return number ~= nil and number ~= 0
end

-- Parameters that must not be copied from the source material. Texture values
-- are converted to names because CreateMaterial does not accept ITexture
-- objects. $color2 is handled separately so per-player tints stay correct.
local SKIP_KEYS = {
    ["$basetexturetransform"] = true,
    ["$detailtexturetransform"] = true,
    ["$envmapmasktransform"] = true,
    ["$detail"] = true,
    ["$detailscale"] = true,
    ["$detailblendmode"] = true,
    ["$detailblendfactor"] = true,
    ["$detailframe"] = true,
    ["$color2"] = true,
    ["$phongtint"] = true,
    ["$phongbrightnessscalar"] = true,
    ["$frame"] = true,
    ["$flags"] = true,
    ["$flags2"] = true,
    ["$flags_defined"] = true,
    ["$flags_defined2"] = true,
}

local function CopyMaterialKeyValues(source)
    local data = {}
    local kvs = source:GetKeyValues() or {}

    for key, value in pairs(kvs) do
        local lowerKey = type(key) == "string" and string.lower(key) or ""
        local isTransform = lowerKey ~= "" and string.find(lowerKey, "transform", 1, true) ~= nil
        if string.sub(lowerKey, 1, 1) == "$" and not SKIP_KEYS[lowerKey] and not isTransform then
            local kind = type(value)
            if kind == "string" or kind == "number" then
                data[key] = value
            elseif kind == "ITexture" or kind == "IMaterial" or kind == "userdata" then
                local ok, name = pcall(value.GetName, value)
                if ok and type(name) == "string" and name ~= "" then
                    data[key] = name
                end
            end
        end
    end

    -- Model materials need the model lighting path. The source VMTs are model
    -- materials already, but GetKeyValues does not always expose $model.
    data["$model"] = 1

    -- Replace any existing detail pass with the fabric folds. Mode 3 matches
    -- Azkabath's original VMT.
    data["$detail"] = DETAIL_TEXTURE
    data["$detailscale"] = "1"
    data["$detailblendmode"] = "3"
    data["$detailblendfactor"] = "0"
    data["$detailframe"] = "0"

    return data
end

-- A material that was made once stays in the game until it is closed, and making one takes long
-- enough to be felt. Every body that fell over got a new one. Now a body that is gone leaves its
-- material here for the next one in the same shirt
local spare = {}
local function GiveBack(data)
    if not data or not data.material then return end
    local list = spare[data.made or data.source or ""]
    if not list then list = {} spare[data.made or data.source or ""] = list end
    list[#list + 1] = { data.material, data.materialName, data.tinted }
    data.material, data.materialName = nil, nil
end

local function BuildFabricMaterial(ent, sourcePath, forLater)
    local list = not forLater and spare[sourcePath]
    if list and list[1] then
        local last = list[#list]
        local col = last[3] and GetEntityColor(ent)
        if last[3] and not col then return nil end
        list[#list] = nil
        if col then last[1]:SetVector("$color2", Vector(math.Clamp(col.x, 0.01, 1.25), math.Clamp(col.y, 0.01, 1.25), math.Clamp(col.z, 0.01, 1.25))) end
        last[1]:SetFloat("$detailblendfactor", 0)
        return last[1], last[2], last[3]
    end

    local source = Material(sourcePath)
    if not source or source:IsError() then return nil end

    local data = CopyMaterialKeyValues(source)
    if not data["$basetexture"] then return nil end

    -- ZCity's clothing VMTs use a PlayerColor material proxy to tint clothes.
    -- GetKeyValues does not expose proxies, so copy the current player colour
    -- into the cloned material directly.
    local tinted = KeyEnabled(data["$blendtintbybasealpha"])
        or KeyEnabled(data["$blendtintcoloroverbase"])
    if tinted then
        local col = GetEntityColor(ent)
        -- Never invent a white tint. If the colour has not replicated yet,
        -- leave the original material in place so its PlayerColor proxy can
        -- tint the clothing correctly; the maintenance timer retries.
        if not col then return nil end
        data["$color2"] = VectorToString(col)
    end

    materialSerial = materialSerial + 1
    local name = "hg_dynfabric_" .. sessionTag .. "_" .. ent:EntIndex() .. "_" .. materialSerial
    local shader = source:GetShader()
    local lowerShader = string.lower(tostring(shader))
    if lowerShader == "vertexlitgeneric" then
        shader = "VertexLitGeneric"
    elseif lowerShader == "unlitgeneric" then
        shader = "UnlitGeneric"
    elseif not shader or shader == "" then
        shader = "VertexLitGeneric"
    end
    local mat = CreateMaterial(name, shader, data)
    if not mat or mat:IsError() then return nil end

    fabricSources[name] = sourcePath
    return mat, name, tinted
end

local function ClearFabricMaterial(ent, data, useRestore)
    if not IsValid(ent) or not data or not data.slot or not data.materialName then return end

    local mats = ent:GetMaterials()
    if not mats or data.slot >= #mats then return end

    local current = ent:GetSubMaterial(data.slot)
    if current == "!" .. data.materialName then
        ent:SetSubMaterial(data.slot, useRestore and (data.restore or "") or "")
    end
end

local function RestoreEntity(ent)
    local data = tracked[ent]
    if not data then return end

    ClearFabricMaterial(ent, data, true)
    GiveBack(data)
    tracked[ent] = nil
end

-- ZCity stores the chosen clothing style as a networked string per shirt
-- slot. Recover the real material from that when a slot has been replaced by
-- the old addon or by a leftover fabric material.
local function GetClothingSource(ent, chosen)
    local appearance = hg and hg.Appearance
    if not appearance or type(appearance.FuckYouModels) ~= "table" or type(appearance.Clothes) ~= "table" then
        return nil
    end

    local model = ent:GetModel()
    local models1 = type(appearance.FuckYouModels[1]) == "table" and appearance.FuckYouModels[1] or nil
    local models2 = type(appearance.FuckYouModels[2]) == "table" and appearance.FuckYouModels[2] or nil
    local tMdl = (models1 and models1[model]) or (models2 and models2[model])
    if not tMdl or type(tMdl.submatSlots) ~= "table" then return nil end

    local chosenMaterial = string.lower(string.gsub(chosen.material, "%.vmt$", ""))
    local key
    for k, v in pairs(tMdl.submatSlots) do
        if type(v) == "string" then
            local subMaterial = string.lower(string.gsub(v, "%.vmt$", ""))
            if subMaterial == chosenMaterial then
                key = k
                break
            end
        end
    end
    if not key then return nil end

    local style = ent:GetNWString("Colthes" .. key, "")
    if style == "" then return nil end

    local clothes = appearance.Clothes[tMdl.sex and 2 or 1]
    return clothes and clothes[style] or nil
end

-- Fake/death ragdolls inherit the player's sub-materials, including the
-- player's fabric material. Recover the real shirt source from the player that
-- owns the ragdoll so corpses keep their actual clothing texture.
local function GetRagdollSource(ent, chosen)
    if not ent:IsRagdoll() then return nil end

    local owner = hg and hg.RagdollOwner and hg.RagdollOwner(ent) or nil
    if IsValid(owner) then
        local sameModel = owner:GetModel() == ent:GetModel()
        local ownerData = tracked[owner]
        if sameModel and ownerData and ownerData.source then
            return ownerData.source, ownerData.restore or ownerData.source
        end

        if sameModel then
            local ownerClothes = GetClothingSource(owner, chosen)
            if ownerClothes then
                return ownerClothes, ownerClothes
            end

            local current = owner:GetSubMaterial(chosen.slot) or ""
            local lower = string.lower(current)
            if current ~= "" and lower ~= "null" and string.sub(current, 1, 1) ~= "!" then
                return current, current
            end
        end
    end

    local clothes = GetClothingSource(ent, chosen)
    if clothes then return clothes, clothes end

    return nil
end

local function RecoverShirtSource(ent, chosen)
    local ragSource, ragRestore = GetRagdollSource(ent, chosen)
    if ragSource then return ragSource, ragRestore end
    local clothes = GetClothingSource(ent, chosen)
    if clothes then return clothes, clothes end
    return chosen.material, ""
end

local function RefreshEntity(ent)
    if not IsValid(ent) then
        GiveBack(tracked[ent])
        tracked[ent] = nil
        return
    end

    if not cvEnabled:GetBool() or not IsSupportedEntity(ent) then
        RestoreEntity(ent)
        return
    end

    local model = ent:GetModel()
    local skin = ent:GetSkin()
    local data = tracked[ent]

    if data and (data.model ~= model or data.skin ~= skin) then
        -- The old shirt material belongs to the old model/skin. On a model
        -- change, clear only our override so the new model's own shirt stays;
        -- on a skin change, restore the real clothing before rebuilding.
        local modelChanged = data.model ~= model
        ClearFabricMaterial(ent, data, not modelChanged)
        GiveBack(data)
        tracked[ent] = nil
        data = nil
    end

    -- Only the base slots are stable. Equipment and overrides can change every scan.
    local slots = data and data.slots or GetShirtSlots(ent)
    if #slots == 0 then
        RestoreEntity(ent)
        return
    end

    data = data or { blend = 0 }
    data.slots = slots
    data.model = model
    data.skin = skin
    tracked[ent] = data

    local chosen
    for _, info in ipairs(slots) do
        local current = string.lower(ent:GetSubMaterial(info.slot) or "")
        if current ~= "null" then
            chosen = info
            break
        end
    end

    if not chosen then
        -- Equipment has hidden every shirt slot with NULL. Keep the tracker so
        -- the fabric returns when the equipment is removed.
        return
    end

    if data.slot ~= chosen.slot then
        ClearFabricMaterial(ent, data, true)
        GiveBack(data)
        data.slot = chosen.slot
        data.source = nil
        data.material = nil
        data.materialName = nil
        data.restore = nil
    end

    local current = ent:GetSubMaterial(chosen.slot) or ""
    local lower = string.lower(current)
    if lower == "null" then return end

    local ourMaterial = data.materialName and ("!" .. data.materialName) or nil
    local sourcePath
    local restore

    if current == "" then
        sourcePath, restore = RecoverShirtSource(ent, chosen)
    elseif ourMaterial and current == ourMaterial and data.source then
        sourcePath = data.source
        restore = data.restore or ""
    elseif string.sub(current, 1, 1) == "!" then
        if string.find(current, "!hg_dynfabric_", 1, true) == 1 then
            -- A fabric material copied from the player onto a ragdoll, or left
            -- over from an earlier entity/script load. If this session created
            -- it, reuse the original shirt source; otherwise recover it.
            local previousSource = fabricSources[string.sub(current, 2)]
            if previousSource then
                sourcePath = previousSource
                restore = previousSource
            else
                sourcePath, restore = RecoverShirtSource(ent, chosen)
            end
        else
            -- A blood decal or another addon's dynamic material is on the
            -- slot. Leave it alone; the maintenance timer retries later.
            return
        end
    elseif string.sub(lower, 1, #LEGACY_DETAIL_TEXTURE) == LEGACY_DETAIL_TEXTURE then
        -- The original Azkabath addon put its shared material here. Recover
        -- the real shirt source.
        sourcePath, restore = RecoverShirtSource(ent, chosen)
    else
        sourcePath = current
        restore = current
    end

    if not sourcePath or sourcePath == "" then return end

    if data.source ~= sourcePath or not data.material then
        local mat, name, tinted = BuildFabricMaterial(ent, sourcePath)
        if not mat and sourcePath ~= chosen.material then
            mat, name, tinted = BuildFabricMaterial(ent, chosen.material)
            if mat then
                sourcePath = chosen.material
                restore = ""
            end
        end
        if not mat then return end

        GiveBack(data)
        data.made = sourcePath
        data.source = sourcePath
        data.restore = restore
        data.material = mat
        data.materialName = name
        data.tinted = tinted
    end

    if data.material then
        local col = GetEntityColor(ent)
        if col and data.tinted then
            data.material:SetVector("$color2", col)
        end

        local wanted = "!" .. data.materialName
        if ent:GetSubMaterial(chosen.slot) ~= wanted then
            ent:SetSubMaterial(chosen.slot, wanted)
        end
    end
end

local function RefreshAll()
    -- Players first: ragdolls copy the player's fabric sub-material and need
    -- the player's real clothing source to rebuild it.
    for _, ent in player.Iterator() do
        if IsValid(ent) then
            RefreshEntity(ent)
        end
    end

    for _, ent in ents.Iterator() do
        if IsSupportedEntity(ent) and not ent:IsPlayer() then
            RefreshEntity(ent)
        end
    end
end

local spineBones = {}
local function GetSpineBend(ent)
    local model = ent:GetModel()
    if not model or model == "" then return 0 end
    local bones = spineBones[model]
    if not bones then
        local s1, s2 = ent:LookupBone("ValveBiped.Bip01_Spine1"), ent:LookupBone("ValveBiped.Bip01_Spine2")
        if not s1 or not s2 then return 0 end
        bones = { s1, s2 }
        spineBones[model] = bones
    end
    local spine1, spine2 = bones[1], bones[2]

    local m1 = ent:GetBoneMatrix(spine1)
    local m2 = ent:GetBoneMatrix(spine2)
    if not m1 or not m2 then return 0 end

    local f1 = m1:GetAngles():Forward()
    local f2 = m2:GetAngles():Forward()
    local dot = f1:Dot(f2)
    if dot ~= dot then return 0 end
    return math.Clamp((1 - dot) * 2, 0, 1)
end

-- The original workshop addon is still subscribed on some installs. Its Think
-- and OnEntityCreated hooks would keep replacing shirt materials, so remove
-- them after every autorun has had a chance to load.
local function DisableLegacyFabric()
    hook.Remove("OnEntityCreated", "ADF_Setup")
    hook.Remove("Think", "ADF_UpdateFabric")
end

DisableLegacyFabric()
timer.Simple(0, DisableLegacyFabric)
hook.Add("InitPostEntity", "HG_DynamicFabric_DisableLegacy", DisableLegacyFabric)

hook.Add("Think", "HG_DynamicFabric_Animate", function()
    if not cvEnabled:GetBool() then return end

    local intensity = cvIntensity:GetFloat()
    local lerp = math.Clamp(FrameTime() * 6, 0, 1)

    for ent, data in pairs(tracked) do
        if not IsValid(ent) then
            GiveBack(data)
            tracked[ent] = nil
        elseif data.material and not ent.NotSeen and not ent:IsDormant() then
            local target = GetSpineBend(ent)
            data.blend = Lerp(lerp, data.blend or 0, target)
            data.material:SetFloat("$detailblendfactor", data.blend * intensity)
        end
    end
end)

hook.Add("OnEntityCreated", "HG_DynamicFabric_Create", function(ent)
    if not IsSupportedEntity(ent) then return end
    timer.Simple(0, function()
        if IsValid(ent) then RefreshEntity(ent) end
    end)
end)

hook.Add("PlayerSpawn", "HG_DynamicFabric_Spawn", function(ply)
    timer.Simple(0, function()
        if IsValid(ply) then RefreshEntity(ply) end
    end)
    timer.Simple(1, function()
        if IsValid(ply) then RefreshEntity(ply) end
    end)
    timer.Simple(2.5, function()
        if IsValid(ply) then RefreshEntity(ply) end
    end)
end)

hook.Add("InitPostEntity", "HG_DynamicFabric_Init", function()
    timer.Simple(0, RefreshAll)
    timer.Simple(2, RefreshAll)
end)

-- Reapply after ZCity appearance changes and retry slots that were blocked by
-- a blood decal or equipment. Also keeps the legacy hooks removed.
timer.Create("HG_DynamicFabric_Maintenance", 1, 0, function()
    DisableLegacyFabric()
    if cvEnabled:GetBool() then
        RefreshAll()
        -- one for everybody who may fall over, made ahead of time: one a second, never in a fight
        local worn
        for _, ply in player.Iterator() do
            local data = tracked[ply]
            local src = data and data.material and data.made
            if src and not (spare[src] and spare[src][1]) then
                if not worn then
                    worn = {}
                    for ent, current in pairs(tracked) do
                        if current.material and current.made and IsValid(ent) and ent:IsRagdoll() then
                            worn[current.made] = true
                        end
                    end
                end
                if not worn[src] then
                    local mat, name, tinted = BuildFabricMaterial(ply, src, true)
                    if mat then GiveBack({ material = mat, materialName = name, tinted = tinted, made = src }) end
                    break
                end
            end
        end
    end
end)

cvars.AddChangeCallback("hg_dynamic_fabric", function(_, _, value)
    if value == "1" then
        timer.Simple(0, RefreshAll)
        return
    end

    local list = {}
    for ent in pairs(tracked) do
        list[#list + 1] = ent
    end
    for _, ent in ipairs(list) do
        RestoreEntity(ent)
    end
end, "HG_DynamicFabric_Toggle")

concommand.Add("hg_dynamic_fabric_debug", function()
    local count = 0
    for ent, data in pairs(tracked) do
        count = count + 1
        local applied = false
        if IsValid(ent) and data.slot and data.materialName then
            applied = ent:GetSubMaterial(data.slot) == "!" .. data.materialName
        end
        print(string.format(
            "[DynamicFabric] %s #%d slot=%s source=%s blend=%.2f applied=%s",
            IsValid(ent) and ent:GetClass() or "invalid",
            IsValid(ent) and ent:EntIndex() or -1,
            tostring(data.slot), tostring(data.source), data.blend or 0,
            tostring(applied)
        ))
    end
    print("[DynamicFabric] tracked=" .. count .. " enabled=" .. tostring(cvEnabled:GetBool()))
end)

concommand.Add("hg_dynamic_fabric_scan", function()
    RefreshAll()
    print("[DynamicFabric] scan complete")
end)

print("[Fractured] Azkabath dynamic fabric port loaded")
