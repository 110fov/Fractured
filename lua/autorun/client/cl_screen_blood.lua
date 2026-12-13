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
local MAX_SPLATS = 28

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
    while #splats > MAX_SPLATS do
        table.remove(splats, 1)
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

concommand.Add("screendamage_test", function(_, _, args)
    hg.ScreenBlood(tonumber(args and args[1]) or 0.7)
end)
