local MODE = MODE
MODE.name = "gungame"
MODE.PrintName = "Gun Game"
MODE.Description = "Free-for-all gun progression. Get kills to move up the weapon list and win with a kill on the final weapon."
MODE.Chance = 0.04
MODE.randomSpawns = true

-- ============================================================
-- WEAPON LIST (CHANGE ME)
-- With ShuffleWeapons on, every entry except the LAST is played in random order.
-- The last entry is always the FINAL weapon.
-- Classes that aren't installed on the server are skipped (and logged).
-- ============================================================
MODE.WeaponList = {
    "weapon_glock17",
    "weapon_ac556",
    "weapon_m4a1",
    "weapon_ak74",
    "weapon_remington870",
    "weapon_rpk",
    "weapon_saiga12",
    "weapon_ks23",
    "weapon_sok94",
    "weapon_ruger",
    "weapon_xm1014",
    "weapon_uzi",
    "weapon_mini14",
    "weapon_mac11",
    "weapon_ak74u",
    "weapon_deagle",
    "weapon_flintlock", -- FINAL
}

-- ============================================================
-- RULES
-- ============================================================
MODE.ShuffleWeapons = true        -- each player gets their own random order (final weapon always stays last)
MODE.KillsPerStage = 1            -- kills needed on a level to move up
MODE.ReserveMags = 4              -- spare magazines given with each weapon
MODE.ClaimWindow = 20             -- seconds a hit still counts for a kill (bleed-outs etc.)
MODE.SuicidePenalty = true        -- lose a level when you die with no killer (suicide / fall / world)
MODE.DemoteFinalOnDeath = true    -- dying on the final level drops you one level
MODE.RequireFinalWeaponKill = true -- the winning kill must be made with the final weapon
MODE.WinAchievement = nil         -- e.g. "gungamer"; nil = no achievement

-- ============================================================
-- SOUNDS (files relative to garrysmod/sound/)
-- ============================================================
MODE.Sounds = {
    start = "brawlstart.mp3",
    lastStage = "laststage.mp3",
    win = "brawlwin.mp3",
    lastMinute = "lastminute.mp3",
}

function MODE:GetWeaponList()
    local list = {}
    for _, cls in ipairs(self.WeaponList or {}) do
        if weapons.GetStored(cls) ~= nil then
            list[#list + 1] = cls
        elseif SERVER then
            print("[GUNGAME] Weapon class not found, skipping: " .. tostring(cls))
        end
    end
    if #list == 0 then
        list = { "weapon_flintlock" }
    end
    return list
end

function MODE:GetFinalWeapon()
    local list = self:GetWeaponList()
    return list[#list]
end
print("[gungame] shared v1 loaded")
