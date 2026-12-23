-- Enhanced Corpse and Weapon Cleanup System for Sandbox with Admin Convars
ZBox = ZBox or {}
ZBox.Plugins = ZBox.Plugins or {}
ZBox.Plugins["Cleaner"] = ZBox.Plugins["Cleaner"] or {}
local PLUGIN = ZBox.Plugins["Cleaner"]

PLUGIN.Name = "Cleaner"

PLUGIN.Hooks = {}
local Hook = PLUGIN.Hooks

-- Admin convars for cleanup system
CreateConVar("hg_corpse_cleanup_enabled", "1", FCVAR_ARCHIVE, "Enable corpse cleanup system (0=disabled, 1=enabled)")
CreateConVar("hg_corpse_cleanup_frequency", "300", FCVAR_ARCHIVE, "Corpse cleanup frequency in seconds (default: 5 minutes)")
CreateConVar("hg_corpse_lifetime", "300", FCVAR_ARCHIVE, "Corpse lifetime before cleanup in seconds (default: 5 minutes)")
CreateConVar("hg_weapon_cleanup_enabled", "1", FCVAR_ARCHIVE, "Enable weapon cleanup system (0=disabled, 1=enabled)")
CreateConVar("hg_weapon_cleanup_frequency", "600", FCVAR_ARCHIVE, "Weapon cleanup frequency in seconds (default: 10 minutes)")
CreateConVar("hg_weapon_lifetime", "600", FCVAR_ARCHIVE, "Weapon lifetime before cleanup in seconds (default: 10 minutes)")

local ragdollSpawnTimes = {}
local weaponSpawnTimes = {}
local cleanupEnabled = false

-- Helper function to check if cleanup should run
local function ShouldCleanup()
    -- Only run in sandbox or derived gamemodes
    local gamemode = engine.ActiveGamemode()
    return gamemode == "sandbox" or gamemode == "zyb_sandbox" or string.find(gamemode, "sandbox") ~= nil
end

-- Enhanced entity marking for corpses
function Hook.OnEntityCreated(ent)
    if not ShouldCleanup() then return end
    
    if ent:GetClass() == "prop_ragdoll" then
        -- Mark as potential corpse for later verification
        ent:SetNWBool("IsPotentialCorpse", true)
        ragdollSpawnTimes[ent] = CurTime()
    elseif ent:IsWeapon() and not ent:IsPlayer() then
        weaponSpawnTimes[ent] = CurTime()
    end
end

function Hook.EntityRemoved(ent)
    if ragdollSpawnTimes[ent] then
        ragdollSpawnTimes[ent] = nil
    end
    if weaponSpawnTimes[ent] then
        weaponSpawnTimes[ent] = nil
    end
end

-- Check if ragdoll is actually a corpse (not an alive player ragdoll)
local function IsCorpse(ragdoll)
    if not IsValid(ragdoll) then return false end
    
    -- Check if it's marked as a corpse
    if ragdoll:GetNWBool("IsCorpse", false) then return true end
    
    -- Check if it has a player reference
    local ply = ragdoll:GetNWEntity("RagdollPlayer", NULL)
    if IsValid(ply) then return true end
    
    -- Check if it's been around too long (likely a corpse)
    local spawnTime = ragdollSpawnTimes[ragdoll]
    if spawnTime and (CurTime() - spawnTime) > 30 then
        return true
    end
    
    -- Additional checks for organism system compatibility
    local org = ragdoll.organism
    if org and org.isPly and not org.alive then
        return true
    end
    
    return false
end

-- Enhanced cleanup function with fade effect
local function CleanupEntities()
    if not cleanupEnabled or not ShouldCleanup() then return end
    
    local corpseEnabled = GetConVar("hg_corpse_cleanup_enabled"):GetBool()
    local weaponEnabled = GetConVar("hg_weapon_cleanup_enabled"):GetBool()
    local corpseLifetime = GetConVar("hg_corpse_lifetime"):GetInt()
    local weaponLifetime = GetConVar("hg_weapon_lifetime"):GetInt()
    
    -- Corpses cleanup
    if corpseEnabled then
        for ragdoll, spawnTime in pairs(ragdollSpawnTimes) do
            if not IsValid(ragdoll) then
                ragdollSpawnTimes[ragdoll] = nil
            elseif IsCorpse(ragdoll) and (CurTime() - spawnTime >= corpseLifetime) then
                -- Check if players are nearby
                local hasNearbyPlayers = false
                for _, ent in ipairs(ents.FindInSphere(ragdoll:GetPos(), 1000)) do
                    if ent:IsPlayer() and ent:Alive() then
                        hasNearbyPlayers = true
                        break
                    end
                end
                
                if not hasNearbyPlayers then
                    -- Fade out and remove
                    local id = "HG_CorpseFade_" .. ragdoll:EntIndex()
                    if not timer.Exists(id) then
                        local steps = 20
                        local dur = 2.0
                        local alpha = 255
                        ragdoll:SetRenderMode(RENDERMODE_TRANSALPHA)
                        
                        timer.Create(id, dur / steps, steps, function()
                            if not IsValid(ragdoll) then timer.Remove(id) return end
                            alpha = math.max(0, alpha - math.floor(255 / steps))
                            local c = ragdoll:GetColor()
                            ragdoll:SetColor(Color(c.r, c.g, c.b, alpha))
                            if alpha <= 0 then
                                if IsValid(ragdoll) then ragdoll:Remove() end
                                timer.Remove(id)
                                ragdollSpawnTimes[ragdoll] = nil
                            end
                        end)
                    end
                end
            end
        end
    end
    
    -- Weapons cleanup
    if weaponEnabled then
        for weapon, spawnTime in pairs(weaponSpawnTimes) do
            if not IsValid(weapon) then
                weaponSpawnTimes[weapon] = nil
            elseif CurTime() - spawnTime >= weaponLifetime then
                -- Check if weapon is owned or nearby players
                if IsValid(weapon:GetOwner()) and (weapon:GetOwner():IsPlayer() or weapon:GetOwner():IsNPC()) then
                    weaponSpawnTimes[weapon] = CurTime()
                    continue
                end
                
                local hasNearbyPlayers = false
                for _, ent in ipairs(ents.FindInSphere(weapon:GetPos(), 1000)) do
                    if ent:IsPlayer() and ent:Alive() then
                        hasNearbyPlayers = true
                        break
                    end
                end
                
                if not hasNearbyPlayers then
                    weapon:Remove()
                    weaponSpawnTimes[weapon] = nil
                end
            end
        end
    end
end

-- Admin command to manually trigger cleanup
concommand.Add("hg_cleanup_corpses", function(ply)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("You need to be an admin to use this command.")
        return
    end
    
    local count = 0
    for ragdoll, spawnTime in pairs(ragdollSpawnTimes) do
        if IsValid(ragdoll) and IsCorpse(ragdoll) then
            ragdoll:Remove()
            ragdollSpawnTimes[ragdoll] = nil
            count = count + 1
        end
    end
    
    local msg = "Cleaned up " .. count .. " corpses."
    if IsValid(ply) then
        ply:ChatPrint(msg)
    else
        print(msg)
    end
end)

-- Admin command to check cleanup status
concommand.Add("hg_cleanup_status", function(ply)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("You need to be an admin to use this command.")
        return
    end
    
    local corpseCount = 0
    local weaponCount = 0
    
    for ragdoll in pairs(ragdollSpawnTimes) do
        if IsValid(ragdoll) then corpseCount = corpseCount + 1 end
    end
    
    for weapon in pairs(weaponSpawnTimes) do
        if IsValid(weapon) then weaponCount = weaponCount + 1 end
    end
    
    local msg = string.format("Cleanup Status - Corpses: %d, Weapons: %d, Enabled: %s, GM: %s",
        corpseCount, weaponCount, tostring(cleanupEnabled), engine.ActiveGamemode())
    
    if IsValid(ply) then
        ply:ChatPrint(msg)
    else
        print(msg)
    end
end)

-- Timer management
local function UpdateCleanupTimer()
    if not ShouldCleanup() then
        timer.Remove("HG_CleanupTimer")
        cleanupEnabled = false
        return
    end
    
    local frequency = GetConVar("hg_corpse_cleanup_frequency"):GetInt()
    
    if timer.Exists("HG_CleanupTimer") then
        timer.Remove("HG_CleanupTimer")
    end
    
    cleanupEnabled = true
    timer.Create("HG_CleanupTimer", frequency, 0, function()
        CleanupEntities()
    end)
end

function Hook.ZBox_Start()
    UpdateCleanupTimer()
end

function Hook.ZBox_Disable()
    timer.Remove("HG_CleanupTimer")
    cleanupEnabled = false
end

-- ConVar change callbacks
cvars.AddChangeCallback("hg_corpse_cleanup_enabled", function() UpdateCleanupTimer() end)
cvars.AddChangeCallback("hg_corpse_cleanup_frequency", function() UpdateCleanupTimer() end)

-- Initialize on load
if ShouldCleanup() then
    UpdateCleanupTimer()
end

