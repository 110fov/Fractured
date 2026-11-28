local max, min, Clamp = math.max, math.min, math.Clamp

hg.organism.enhancedPain = {}
local enhancedPain = hg.organism.enhancedPain

local damageTypePainMultipliers = {
    [DMG_BUCKSHOT] = 0.8,
    [DMG_BLAST] = 0.9,
    [DMG_BULLET] = 0.4,
    [DMG_CLUB] = 0.5,
    [DMG_CRUSH] = 0.6,
    [DMG_SLASH] = 0.4,
    [DMG_BURN] = 0.5,
    [DMG_SHOCK] = 0.3,
    [DMG_FALL] = 0.5,
    [DMG_VEHICLE] = 0.6,
}

local bodyPartPainMultipliers = {
    spine1 = 0.9,
    spine2 = 1.0,
    spine3 = 1.1,
    skull = 0.8,
    jaw = 0.7,
    chest = 0.7,
    heart = 0.8,
    liver = 0.6,
    stomach = 0.6,
    intestines = 0.5,
    pelvis = 0.8,
    rarm = 0.5,
    larm = 0.5,
    rarmup = 0.6,
    larmup = 0.6,
    rarmlow = 0.4,
    larmlow = 0.4,
    rleg = 0.6,
    lleg = 0.6,
    rlegup = 0.7,
    llegup = 0.7,
    rleglow = 0.4,
    lleglow = 0.4,
    default = 0.5
}

local boneBreakPainValues = {
    spine1 = {min = 5, max = 8},
    spine2 = {min = 6, max = 9},
    spine3 = {min = 7, max = 10},
    skull = {min = 5, max = 8},
    pelvis = {min = 4, max = 7},
    rarm = {min = 3, max = 6},
    larm = {min = 3, max = 6},
    rarmup = {min = 3, max = 6},
    larmup = {min = 3, max = 6},
    rarmlow = {min = 2, max = 5},
    larmlow = {min = 2, max = 5},
    rleg = {min = 4, max = 7},
    lleg = {min = 4, max = 7},
    rlegup = {min = 5, max = 8},
    llegup = {min = 5, max = 8},
    rleglow = {min = 3, max = 6},
    lleglow = {min = 3, max = 6},
    jaw = {min = 2, max = 5},
    chest = {min = 2, max = 4},
    default = {min = 2, max = 4}
}

function enhancedPain.initializeTracking(org)
    if not org.enhancedPainData then
        org.enhancedPainData = {
            recentDamage = {},
            lastMajorPain = 0,
            compoundMultiplier = 1.0,
            totalRecentDamage = 0,
        }
    end
end

function enhancedPain.cleanupRecentDamage(org)
    if not org.enhancedPainData then return end
    
    local currentTime = CurTime()
    local recentDamage = org.enhancedPainData.recentDamage
    
    for i = #recentDamage, 1, -1 do
        if currentTime - recentDamage[i].time > 3.0 then
            table.remove(recentDamage, i)
        end
    end
    
    local totalDamage = 0
    for _, dmgEntry in ipairs(recentDamage) do
        totalDamage = totalDamage + dmgEntry.amount
    end
    org.enhancedPainData.totalRecentDamage = totalDamage
end

function enhancedPain.calculateCompoundMultiplier(org)
    if not org.enhancedPainData then return 1.0 end
    
    local recentDamageCount = #org.enhancedPainData.recentDamage
    local totalRecentDamage = org.enhancedPainData.totalRecentDamage
    
    local multiplier = 1.0
    
    if recentDamageCount >= 2 then
        multiplier = multiplier + (recentDamageCount - 1) * 0.1
    end
    
    if totalRecentDamage > 2.0 then
        multiplier = multiplier + (totalRecentDamage - 2.0) * 0.05
    end
    
    multiplier = min(multiplier, 1.5)
    
    return multiplier
end

function enhancedPain.calculatePain(org, dmg, dmgInfo, bodyPart, isBoneBreak)
    enhancedPain.initializeTracking(org)
    
    enhancedPain.cleanupRecentDamage(org)
    
    local damageTypeMultiplier = 1.0
    for dmgType, multiplier in pairs(damageTypePainMultipliers) do
        if dmgInfo:IsDamageType(dmgType) then
            damageTypeMultiplier = max(damageTypeMultiplier, multiplier)
        end
    end
    
    local bodyPartMultiplier = bodyPartPainMultipliers[bodyPart] or bodyPartPainMultipliers.default
    
    local basePain = dmg * 1.0
    
    local enhancedPainAmount = basePain * damageTypeMultiplier * bodyPartMultiplier
    
    local compoundMultiplier = enhancedPain.calculateCompoundMultiplier(org)
    enhancedPainAmount = enhancedPainAmount * compoundMultiplier
    
    local boneBreakPain = 0
    if isBoneBreak then
        local boneBreakData = boneBreakPainValues[bodyPart] or boneBreakPainValues.default
        boneBreakPain = math.Rand(boneBreakData.min, boneBreakData.max)
        
        if damageTypeMultiplier > 2.0 then
            boneBreakPain = boneBreakPain * 1.5
        end
    end
    
    table.insert(org.enhancedPainData.recentDamage, {
        time = CurTime(),
        amount = dmg,
        bodyPart = bodyPart,
        damageType = damageTypeMultiplier,
        isBoneBreak = isBoneBreak
    })
    
    org.enhancedPainData.totalRecentDamage = org.enhancedPainData.totalRecentDamage + dmg
    
    enhancedPainAmount = min(enhancedPainAmount, 15)
    boneBreakPain = min(boneBreakPain, 10)
    
    return enhancedPainAmount, boneBreakPain, compoundMultiplier
end

function enhancedPain.applyPain(org, dmg, dmgInfo, bodyPart, isBoneBreak)
    local enhancedPainAmount, boneBreakPain, compoundMultiplier = enhancedPain.calculatePain(org, dmg, dmgInfo, bodyPart, isBoneBreak)
    
    org.painadd = org.painadd + enhancedPainAmount
    
    if boneBreakPain > 0 then
        org.painadd = org.painadd + boneBreakPain
        
        if boneBreakPain > 40 then
            org.shock = org.shock + boneBreakPain * 0.8
        end
    end
    
    if compoundMultiplier > 1.5 then
        org.shock = org.shock + enhancedPainAmount * 0.3
    end
    
    -- Emotional response to pain (depression systems removed; anxiety/fear only)
    local totalPain = enhancedPainAmount + boneBreakPain
    local painEmotionScale = math.min(totalPain / 20, 1)

    org.anxiety = math.min(org.anxiety + painEmotionScale * 0.07, 1)

    if totalPain > 15 then
        org.fear = math.min(org.fear + painEmotionScale * 0.04, 1)
    end
    
    return totalPain
end

function enhancedPain.shouldCauseBoneBreak(org, bodyPart, currentDamage, newDamage)
    local damageThreshold = hg.organism[bodyPart] or 1.0
    return currentDamage >= damageThreshold
end

hook.Add("PlayerHurt", "EnhancedPainSystem", function(victim, attacker, healthRemaining, damageTaken)
    if not victim:IsPlayer() or not victim.organism then return end
    
    enhancedPain.cleanupRecentDamage(victim.organism)
end)
