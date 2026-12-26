-- Ragdoll physics audio is disabled. The body-scrape system and its custom
-- drag loops were removed, so no ragdoll floor scrape or impact audio should
-- play. This client-side guard catches engine physics sounds as well as the
-- server-side blocker in sv_ragdoll_fall_sounds.lua.

if not CLIENT then return end

local function IsRagdollEntity(ent)
    if not IsValid(ent) then return false end
    return ent:IsRagdoll() or ent:GetClass() == "prop_ragdoll"
end

local function NearRagdoll(pos)
    if not isvector(pos) then return false end

    for _, rag in ipairs(ents.FindInSphere(pos, 90)) do
        if IsRagdollEntity(rag) then return true end
    end

    return false
end

hook.Add("EntityEmitSound", "HG_BlockRagdollPhysicsAudio", function(data)
    if hg.hitSoundOpen then return end -- a punch or a kick (hg.HitSound)
    local ent = data.Entity
    local snd = string.lower(tostring(data.SoundName or "")):gsub("\\", "/")

    -- Engine physics audio can arrive with the world as the emitter when a
    -- body wedges on the floor. Treat those as ragdoll audio too.
    local nearWorldPhysics = not IsRagdollEntity(ent)
        and snd:find("physics/", 1, true)
        and (not IsValid(ent) or ent:IsWorld())
        and NearRagdoll(data.Pos)

    if not IsRagdollEntity(ent) and not nearWorldPhysics then return end
    if snd:find("fractured/scrapeloop", 1, true) then return end -- our own loop (sv_scrape.lua)

    if snd:find("physics/", 1, true) then return false end
    if snd:find("scrape", 1, true) then return false end
    if snd:find("impact", 1, true) then return false end
    if snd:find("body_medium", 1, true)
        or snd:find("flesh_impact", 1, true)
        or snd:find("concrete_impact", 1, true)
        or snd:find("plastic_impact", 1, true)
        or snd:find("boulder_impact", 1, true) then
        return false
    end
end)
