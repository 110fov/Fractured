-- ============================================================================
-- Screen blood
--
-- Uses the Screen Blood Remaster textures from the supplied mod:
--   screendamage/shot1..24.png        direct blood spots
--   screendamage/addsplatter1..11.png small soft droplets
--
-- The full-screen splatter1..50 images are intentionally not used: several of
-- them are opaque veils/rings and produced the large dark slab on screen.
-- ============================================================================

local cvEnabled = CreateClientConVar("hg_screen_blood", "1", true, false,
    "Draw blood splatter on the screen when blood hits your face")
local cvIntensity = CreateClientConVar("hg_screen_blood_intensity", "1", true, false,
    "Screen blood intensity multiplier", 0, 3)

local splats = {}
-- fractured: was 28, and each hit adds 4-12 splats, so new blood deleted the
-- old at once. Blood now adds up; past the cap the oldest fade out (1 s).
local MAX_SPLATS = 140
local OVERFLOW_FADE = 1

-- Textures provided by the Screen Blood Remaster mod.
local SHOT_TEXTURES = {
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12,
    13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24,
}
local ADD_SPLATTERS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 }

local shotMats = {}
for _, i in ipairs(SHOT_TEXTURES) do
    shotMats[#shotMats + 1] = Material("screendamage/shot" .. i .. ".png", "smooth")
end

local addMats = {}
for _, i in ipairs(ADD_SPLATTERS) do
    addMats[#addMats + 1] = Material("screendamage/addsplatter" .. i .. ".png", "smooth")
end

local function Pick(list)
    return list[math.random(#list)]
end

local function MakeSplat(mat, x, y, w, h, rot, alpha, duration)
    splats[#splats + 1] = {
        mat = mat,
        x = x, y = y,
        w = w, h = h,
        rot = rot or 0,
        alpha = math.Clamp(alpha or 160, 0, 255),
        start = CurTime(),
        duration = duration or math.Rand(5, 8),
    }
    -- over the cap: the oldest still-solid splats fade out quickly instead of
    -- vanishing (the HUDPaint loop removes them once faded)
    local excess = #splats - MAX_SPLATS
    local now = CurTime()
    for i = 1, #splats do
        if excess <= 0 then break end
        local s = splats[i]
        if not s.overflow then
            s.overflow = true
            -- restart the fade from its current look, over OVERFLOW_FADE seconds
            local t = math.Clamp((now - s.start) / s.duration, 0, 1)
            local fade = math.Clamp((t - 0.12) / 0.88, 0, 1)
            s.alpha = s.alpha * (1 - fade) ^ 1.5
            s.start = now - OVERFLOW_FADE * 0.12
            s.duration = OVERFLOW_FADE
            excess = excess - 1
        end
    end
    -- hard safety cap (only reachable under extreme spam)
    while #splats > MAX_SPLATS * 2 do
        table.remove(splats, 1)
    end
end

-- new blood keeps what is already on the screen from fading: it is pushed
-- back to the start of its fade, so repeated splashes build up
local function RefreshSplats()
    local now = CurTime()
    for i = 1, #splats do
        local s = splats[i]
        if not s.overflow then
            local hold = s.duration * 0.12
            if now - s.start > hold then s.start = now - hold end
        end
    end
end

function hg.ScreenBlood(severity)
    if not cvEnabled:GetBool() then return end
    local lp = LocalPlayer()
    if IsValid(lp) and not lp:Alive() then return end

    severity = math.Clamp(tonumber(severity) or 0.5, 0, 1) * cvIntensity:GetFloat()
    severity = math.Clamp(severity, 0, 1.75)
    if severity <= 0.01 then return end

    local sw, sh = ScrW(), ScrH()
    local base = math.min(sw, sh)

    RefreshSplats()

    -- Direct blood spots, sized like the supplied mod's 225px shot images.
    local shots = 2 + math.floor(severity * 3)
    for i = 1, shots do
        local size = sw * math.Rand(0.07, 0.14) * (i == 1 and 1.15 or 1)

        local x, y
        if math.random() < 0.70 then
            local edge = math.random(4)
            if edge == 1 then
                x = math.Rand(-0.03 * sw, 0.18 * sw)
                y = math.Rand(0.02 * sh, 0.98 * sh)
            elseif edge == 2 then
                x = math.Rand(0.82 * sw, 1.03 * sw)
                y = math.Rand(0.02 * sh, 0.98 * sh)
            elseif edge == 3 then
                x = math.Rand(0.02 * sw, 0.98 * sw)
                y = math.Rand(-0.03 * sh, 0.18 * sh)
            else
                x = math.Rand(0.02 * sw, 0.98 * sw)
                y = math.Rand(0.82 * sh, 1.03 * sh)
            end
        else
            x = math.Rand(0.12 * sw, 0.88 * sw)
            y = math.Rand(0.12 * sh, 0.88 * sh)
        end

        MakeSplat(
            Pick(shotMats),
            x, y, size, size,
            math.random(0, 360),
            140 + severity * 80,
            math.Rand(5, 8) + severity * 3
        )
    end

    -- A few smaller soft droplets for depth.
    local drops = 2 + math.floor(severity * 4)
    for i = 1, drops do
        local size = base * math.Rand(0.022, 0.060)
        local x = math.Rand(0.02 * sw, 0.98 * sw)
        local y = math.Rand(0.02 * sh, 0.98 * sh)
        MakeSplat(
            Pick(addMats),
            x, y, size, size * 0.56,
            math.random(0, 360),
            80 + severity * 60,
            math.Rand(4, 7) + severity * 2
        )
    end
end

if not hg._HGBloodScreenReceiver then
    hg._HGBloodScreenReceiver = true
    net.Receive("HG_BloodScreen", function()
        local severity = net.ReadUInt(8) / 255
        hg.ScreenBlood(severity)
    end)
end

-- Neutralize the legacy Screen Blood Remaster client receiver. Its server
-- hooks are removed on our server, but this also covers a remote server that
-- still sends "DamageScreen". GMod replaces the handler for the same message
-- name, so the old full-screen DPanel/material path never runs.
timer.Simple(1, function()
    net.Receive("DamageScreen", function()
        net.ReadString()
    end)
end)

hook.Add("HUDPaint", "HG_ScreenBlood", function()
    local now = CurTime()
    for i = #splats, 1, -1 do
        local s = splats[i]
        local t = (now - s.start) / s.duration
        if t >= 1 then
            table.remove(splats, i)
        else
            -- Hold briefly, then fade out.
            local fade = math.Clamp((t - 0.12) / 0.88, 0, 1)
            local alpha = s.alpha * (1 - fade) ^ 1.5
            if alpha > 0.5 then
                surface.SetMaterial(s.mat)
                surface.SetDrawColor(255, 245, 240, alpha)
                surface.DrawTexturedRectRotated(s.x, s.y, s.w, s.h, s.rot)
            end
        end
    end
end)

local function ClearScreenBlood(ply)
    if IsValid(ply) and ply == LocalPlayer() then
        splats = {}
    end
end

hook.Add("PlayerSpawn", "HG_ScreenBloodClear", ClearScreenBlood)
hook.Add("PlayerDeath", "HG_ScreenBloodClear", ClearScreenBlood)
hook.Add("PostCleanupMap", "HG_ScreenBloodClear", function() splats = {} end)

-- ============================================================================
-- Blood landing on a body (called by the blood droplet physics)
--   * paints a small blood mark on that body's model (players, ragdolls)
--   * if the body is YOURS: blood near the face hits the screen at once, and
--     the more blood is on you overall, the more stays on the screen
-- ============================================================================
local bodyBlood = 0          -- how bloody the local player is (decays slowly)
local nextFaceSplat, nextSoakSplat = 0, 0
local bodyDecalBudget, bodyDecalBudgetAt = 0, 0
local bodyMats = {}
local function BodyMat()
    local path = "decals/z_blood" .. math.random(1, 10)
    local m = bodyMats[path]
    if m == nil then
        m = Material(path)
        if not m or m:IsError() then m = false end
        bodyMats[path] = m
    end
    return m or nil
end

local function LocalBody(ent)
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() then return false end
    if ent == lp then return true end
    return ent:IsRagdoll() and hg.RagdollOwner and hg.RagdollOwner(ent) == lp or false
end

function hg.BodyBloodHit(ent, pos, normal, artery)
    if not IsValid(ent) or not isvector(pos) then return end
    local now = CurTime()

    -- model decal, budgeted: a burst of droplets must not stamp 50 decals
    if bodyDecalBudgetAt < now then bodyDecalBudgetAt = now + 0.1 bodyDecalBudget = 0 end
    local decalEx = util.HG_RawDecalEx or util.DecalEx
    if bodyDecalBudget < 2 and decalEx and (ent:IsPlayer() or ent:IsRagdoll())
        and pos:DistToSqr(EyePos()) < 1500 * 1500 then
        local mat = BodyMat()
        if mat then
            bodyDecalBudget = bodyDecalBudget + 1
            local n = (isvector(normal) and normal:LengthSqr() > 0.01) and normal or Vector(0, 0, 1)
            local s = artery and math.Rand(0.22, 0.34) or math.Rand(0.15, 0.24)
            local ok, onNeck = false, false
            if hg.NeckDecal then ok, onNeck = pcall(hg.NeckDecal, ent, pos, mat, Color(140, 18, 18, 255), s) end
            if not (ok and onNeck) then
                pcall(decalEx, mat, ent, pos + n * 0.5, n, Color(140, 18, 18, 255), s, s * 0.8)
            end
        end
    end

    if not cvEnabled:GetBool() or not LocalBody(ent) then return end
    bodyBlood = math.min(bodyBlood + (artery and 1.0 or 0.5), 100)

    -- near the face: straight onto the screen
    local eye
    if ent:IsPlayer() then
        eye = ent:EyePos()
    else
        local hb = ent:LookupBone("ValveBiped.Bip01_Head1")
        eye = hb and ent:GetBonePosition(hb)
    end
    if eye and pos:DistToSqr(eye) < 14 * 14 and now >= nextFaceSplat then
        nextFaceSplat = now + 0.35
        hg.ScreenBlood(artery and 0.32 or 0.18)
        return
    end
    -- soaked: the more blood on you, the more often and the heavier it shows
    if bodyBlood >= 6 and now >= nextSoakSplat then
        nextSoakSplat = now + math.max(2.4 - bodyBlood / 40, 0.8)
        hg.ScreenBlood(math.Clamp(0.08 + bodyBlood / 140, 0.08, 0.55))
    end
end

local wasAlive = true
timer.Create("HG_BodyBloodDecay", 0.5, 0, function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local alive = lp:Alive()
    if alive ~= wasAlive then
        wasAlive = alive
        bodyBlood = 0 -- death / respawn: clean slate
        if alive then splats = {} end
    end
    if bodyBlood > 0 then bodyBlood = math.max(bodyBlood - 0.25, 0) end
end)

concommand.Add("screendamage_test", function(_, _, args)
    hg.ScreenBlood(tonumber(args and args[1]) or 0.7)
end)
