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

-- being sick shows the same way, in yellow (the same pictures: claude_handoff/tools_2/mk_puke.ps1)
local shotYellow, addYellow = {}, {}
for i = 1, 24 do shotYellow[i] = Material("fractured/puke/shot" .. i .. ".png", "smooth") end
for i = 1, 11 do addYellow[i] = Material("fractured/puke/add" .. i .. ".png", "smooth") end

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

-- area: nil or 0 anywhere, 1 round the mouth (bottom), 2 round the nose (middle)
local function InArea(area, sw, sh)
    local spread = (math.random() + math.random() + math.random()) / 1.5 - 1 -- mostly near the middle
    if area == 1 then return sw * (0.5 + spread * 0.3), sh * (1.0 - 0.24 * math.random() ^ 1.4) end
    return sw * (0.5 + spread * 0.13), sh * math.Rand(0.52, 0.76)
end

function hg.ScreenBlood(severity, area, yellow)
    if area == 0 then area = nil end
    local first = #splats + 1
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
    local shots = yellow and 0 or 2 + math.floor(severity * 3) -- (sick: only the small ones)
    for i = 1, shots do
        local size = sw * math.Rand(0.07, 0.14) * (i == 1 and 1.15 or 1)

        local x, y
        if area then
            x, y = InArea(area, sw, sh)
            if area == 2 then size = size * 0.75 end
        elseif math.random() < 0.70 then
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
            Pick(yellow and shotYellow or shotMats),
            x, y, size, size,
            math.random(0, 360),
            140 + severity * 80,
            math.Rand(5, 8) + severity * 3
        )
    end

    -- A few smaller soft droplets for depth.
    local drops = (2 + math.floor(severity * 4)) * (yellow and 2 or 1)
    for i = 1, drops do
        local size = base * math.Rand(0.022, 0.060)
        local x = math.Rand(0.02 * sw, 0.98 * sw)
        local y = math.Rand(0.02 * sh, 0.98 * sh)
        if area then x, y = InArea(area, sw, sh) end
        MakeSplat(
            Pick(yellow and addYellow or addMats),
            x, y, size, size * 0.56,
            math.random(0, 360),
            80 + severity * 60,
            math.Rand(4, 7) + severity * 2
        )
    end
    if yellow then
        -- (it is wiped off with the hand, so it waits a little longer for that)
        for i = math.min(first, #splats), #splats do
            splats[i].puke = true
            splats[i].duration = splats[i].duration * 2
        end
    end
end

-- Sick over your own chin: it lands on the screen just as blood does, only yellow
-- (homigrad/sh_puke.lua). kind: 0 food, 1 with blood in it, 2 bile
local pukeBlur = 0
function hg.ScreenPuke(kind, severity)
    if not cvEnabled:GetBool() then return end
    severity = math.Clamp(severity or 0.7, 0.1, 1)
    hg.ScreenBlood(severity, 1, true)
    hg.ScreenBlood(severity * 0.8, 1, true)
    if kind == 1 then hg.ScreenBlood(severity * 0.6, 1) end
    if severity > 0.5 then hg.ScreenBlood(severity * 0.5, nil, true) end
end

if not hg._HGBloodScreenReceiver then
    hg._HGBloodScreenReceiver = true
    net.Receive("HG_BloodScreen", function()
        local severity = net.ReadUInt(8) / 255
        hg.ScreenBlood(severity, net.ReadUInt(2))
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

-- ============================================================================
-- Wiping it off. Two things do it: the nose wipe (sh_nosebleed.lua) and, with a lot
-- of blood on the screen, a wipe across the whole face. The hand has a place on the
-- screen; blood it passes over is dragged along, blurs and thins out.
-- ============================================================================
local NOSE_LEN, FACE_LEN = 2.4, 1.9

local function Ease(x)
    x = math.Clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end

-- how far each stroke across the face has come, 0..1 (first over the brow, then back
-- over the mouth) and how firmly the hand presses
local function FaceStroke(f)
    return Ease((f - 0.16) / 0.24), Ease((f - 0.44) / 0.22), Ease((f - 0.12) / 0.06) * (1 - Ease((f - 0.66) / 0.06))
end

-- been sick: it is the mouth and the chin that want wiping, not the brow
local function Sick(ply, at)
    return ply.hgSickFace and at > ply.hgSickFace and at - ply.hgSickFace < 40
end

-- place of the hand on the screen (0..1), its reach, and how hard it wipes
local function WipeHand(ply, now)
    local f = (now - ply:GetNWFloat("hg_facewipe_at", 0)) / FACE_LEN
    if f >= 0 and f < 1 then
        local a, b, press = FaceStroke(f)
        if press <= 0 then return end
        if Sick(ply, ply:GetNWFloat("hg_facewipe_at", 0)) then
            return Lerp(b, Lerp(a, 0.95, 0.05), 0.95), Lerp(b, Lerp(a, 0.8, 0.86), 0.94), 0.25, 0.42, press
        end
        return Lerp(b, Lerp(a, 0.95, 0.05), 0.92), Lerp(b, Lerp(a, 0.26, 0.4), 0.76), 0.2, 0.36, press
    end
    f = (now - ply:GetNWFloat("hg_nosewipe_at", 0)) / NOSE_LEN
    if f > 0.17 and f < 0.32 then
        -- the fist across under the nose, as in hg.NoseHands
        local pass = math.Clamp((f - 0.19) / 0.11, 0, 1)
        return Lerp(pass * pass * (2.2 - 1.2 * pass), 0.72, 0.1), 0.68, 0.15, 0.24, 1
    end
end

local lastX, lastY, rubbed
local function WipeSplats(now, dt)
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local hx, hy, rx, ry, press = WipeHand(lp, now)
    if not hx then lastX, rubbed = nil, nil return end
    if not rubbed then
        rubbed = true
        lp:EmitSound("fzk/cloth_movement_sneak_0" .. math.random(8) .. ".wav", 55, math.random(92, 104), 0.35)
    end
    local sw, sh = ScrW(), ScrH()
    hx, hy, rx, ry = hx * sw, hy * sh, rx * sw, ry * sh
    local mx, my = lastX and hx - lastX or 0, lastX and hy - lastY or 0
    lastX, lastY = hx, hy
    local speed = math.sqrt(mx * mx + my * my) / math.max(dt, 0.001) / sw
    if speed < 0.05 then return end
    for i = 1, #splats do
        local s = splats[i]
        local ox, oy = (s.x - hx) / rx, (s.y - hy) / ry
        local near = 1 - math.sqrt(ox * ox + oy * oy)
        if near > 0 then
            near = math.min(near * 1.8, 1) * press
            -- the first touch smears more than it takes away
            s.smear = math.min((s.smear or 0) + near * dt * 7, 1)
            s.left = (s.left or 1) * math.exp(-dt * near * (3 + 9 * s.smear))
            s.x, s.y = s.x + mx * near * 0.3, s.y + my * near * 0.3
            s.sx = Lerp(near * 0.3, s.sx or mx, mx)
            s.sy = Lerp(near * 0.3, s.sy or my, my)
            if s.puke then pukeBlur = math.min(pukeBlur + near * dt * 5, 1) end
        end
    end
end

-- it is on your eyes: nothing of it with them shut (out cold), and it does not come along
-- to somebody else's view once you are dead
local eyes = 1
local function EyesOpen()
    local lp = LocalPlayer()
    if not IsValid(lp) then return 0 end
    local org = lp.organism
    local shut = false
    if lp:Alive() then
        shut = org and org.otrub or false
    else
        local round = CurrentRound and CurrentRound()
        if round and round.NoDeathScreen or IsValid(lp:GetNWEntity("spect")) then shut = true end
    end
    eyes = math.Approach(eyes, shut and 0 or 1, FrameTime() * (shut and 3 or 1.5))
    if eyes <= 0 and not lp:Alive() then
        for i = #splats, 1, -1 do splats[i] = nil end
        pukeBlur = 0
    end
    return eyes
end

-- how much of the screen is under blood right now (about 0.02 for one spot)
local function BloodAmount(now)
    local sum, n = 0, 0
    for i = 1, #splats do
        local s = splats[i]
        local t = math.Clamp((now - s.start) / s.duration, 0, 1)
        local a = s.alpha * (1 - math.Clamp((t - 0.12) / 0.88, 0, 1)) ^ 1.5 * (s.left or 1)
        if a > 30 then sum, n = sum + s.w * s.h * a / 255, n + 1 end
    end
    return sum / (ScrW() * ScrH()), n
end

local WIPE_FROM = 0.13
local heavySince
timer.Create("HG_FaceWipeAsk", 0.3, 0, function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() or not splats[1] then heavySince = nil return end
    local now = CurTime()
    local much, n = BloodAmount(now)
    local sick
    for i = 1, #splats do if splats[i].puke and (splats[i].left or 1) > 0.25 then sick = true break end end
    -- (still coming up)
    if sick and lp.hgPuke then heavySince = nil return end
    if (much < WIPE_FROM or n < 6) and not sick then heavySince = nil return end
    heavySince = heavySince or now
    -- it takes a moment to raise a hand
    if now - heavySince < 0.9 or now - lp:GetNWFloat("hg_facewipe_at", 0) < 7 then return end
    heavySince = now
    net.Start("HG_FaceWipe")
    net.SendToServer()
end)

-- The arm, for everybody who can see it. On the shared hands (homigrad/cl_frac_hands.lua),
-- called with the nose wipe from hg.MainTPIKFunction.
function hg.FaceWipeHands(ply, ent, wpn)
    local at = ply:GetNWFloat("hg_facewipe_at", 0)
    if at <= 0 then return end
    local f = (CurTime() - at) / FACE_LEN
    if f < 0 or f >= 1 or ent ~= ply or not ply:Alive() or not IsValid(wpn) then return end
    if ply:GetNWBool("ZC_NeckStagger", false) or IsValid(ply:GetNWEntity("FracLootEnt")) then return end
    local H = hg.FracHands
    if not H or not hg.CanUseLeftHand(ply) then return end
    local fr = H.Frame(ply)
    local eatt = ply:LookupAttachment("eyes")
    local eyes = eatt and eatt > 0 and ply:GetAttachment(eatt)
    if not fr or not eyes then return end
    local E = H.Ease
    local up = fr.up
    local yaw = Angle(0, eyes.Ang.y, 0)
    local fwd, right = yaw:Forward(), yaw:Right()

    local a, b, press = FaceStroke(f)
    -- over the brow from right to left, back lower down over the nose and mouth
    local side = Lerp(b, Lerp(a, 5.2, -4.2), 3.4)
    local high = Lerp(b, Lerp(a, -0.6, -1.8), -4.8)
    if Sick(ply, at) then high = Lerp(b, Lerp(a, -3.4, -4.2), -5.6) end
    -- the flat of the hand is on it all the time: the palm looks straight back into the
    -- eyes, fingers up, and it leans over the way it is going
    local look = eyes.Ang:Forward()
    local out = eyes.Pos + up * high + right * side + look * (4.4 + 1.6 * (1 - press))
    local lean = Lerp(b, Lerp(a, -0.1, 0.45), 0.75)
    -- then it is shaken off, down and away
    local off = E((f - 0.7) / 0.18)
    local away = fr.mid - fr.right * 11 + fr.fwd * (10 - 3 * E((f - 0.84) / 0.12)) - up * 13
    local palm = LerpVector(off, out, away)
    local fingers = LerpVector(off, right * lean + up * (1 - 0.35 * b), fr.fwd * 0.9 - up * 0.35)
    local normal = LerpVector(off, -look, fr.right * 0.8 - up * 0.5)
    local ang = H.PalmAngle(fingers, normal)
    local w = E(f / 0.14) * (1 - E((f - 0.86) / 0.14))

    ply.lerp_lh = 1
    -- (elbow under the hand, so that the wrist can stand like that)
    H.ElbowOut(ply, fr, "L", Lerp(off, 5, 12), Lerp(off, 14, 10), Lerp(off, 9, 0))
    H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 21), ang, w)
    H.Fingers(ply, "L", { Lerp(off, -4, -22), Lerp(off, -7, -26), Lerp(off, -4, -14), w = w, amp = 0.05, rate = 9, spread = { 5, 1, -3, -7 } })
end

-- the shoulders and the head go with the hand (hg.BodyDip in cl_item_hands.lua)
function hg.FaceWipeBody(ply)
    local at = ply:GetNWFloat("hg_facewipe_at", 0)
    if at <= 0 then return end
    local f = (CurTime() - at) / FACE_LEN
    if f < 0 or f >= 1 or not ply:Alive() then return end
    local a, b, press = FaceStroke(f)
    local k = Ease(f / 0.16) * (1 - Ease((f - 0.8) / 0.2))
    return (3 + 5 * press) * k, (Lerp(b, Lerp(a, -7, 7), -5)) * k, 0.8 * k
end

timer.Simple(0, function()
    if hg.FaceWipeWrapped or not hg.NoseHands then return end
    hg.FaceWipeWrapped = true
    local nose = hg.NoseHands
    function hg.NoseHands(ply, ent, wpn)
        nose(ply, ent, wpn)
        hg.FaceWipeHands(ply, ent, wpn)
    end
end)

-- the nose starts to run, the mouth starts to bleed: it shows where it comes from
local noseEnd, mouth = 0, 0
timer.Create("HG_ScreenBloodFace", 0.15, 0, function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local n, m = lp:GetNWFloat("hg_nosebleed_end", 0), lp:GetNWInt("hg_mouthblood", 0)
    if lp:Alive() then
        if n > noseEnd + 0.5 then hg.ScreenBlood(0.12 + 0.14 * lp:GetNWInt("hg_nosebleed_sev", 1), 2) end
        if m > mouth then hg.ScreenBlood(math.Clamp(0.3 + 0.08 * (m - mouth), 0.3, 0.9), 1) end
    end
    noseEnd, mouth = n, m
end)

local function DrawSplat(s, x, y, grow, alpha)
    surface.SetDrawColor(255, 245, 240, alpha)
    surface.DrawTexturedRectRotated(x, y, s.w * grow, s.h * grow, s.rot)
end

local blurMat = Material("pp/blurscreen")
hook.Add("HUDPaint", "HG_ScreenBlood", function()
    if not splats[1] and pukeBlur <= 0.01 then return end
    local open = EyesOpen()
    if open <= 0 then return end
    -- rubbed over the eyes with it: a little out of focus for a moment
    if pukeBlur > 0.01 then
        pukeBlur = math.max(pukeBlur - FrameTime() * 0.32, 0)
        local k = pukeBlur * pukeBlur * (3 - 2 * pukeBlur)
        surface.SetMaterial(blurMat)
        surface.SetDrawColor(255, 255, 255, 230 * math.min(k * 1.6, 1))
        for i = 1, 2 do
            blurMat:SetFloat("$blur", i * 1.7 * k)
            blurMat:Recompute()
            render.UpdateScreenEffectTexture()
            surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
        end
    end
    if not splats[1] then return end
    local now = CurTime()
    WipeSplats(now, math.min(FrameTime(), 0.05))
    for i = #splats, 1, -1 do
        local s = splats[i]
        local t = (now - s.start) / s.duration
        if t >= 1 then
            table.remove(splats, i)
        else
            -- Hold briefly, then fade out.
            local fade = math.Clamp((t - 0.12) / 0.88, 0, 1)
            local alpha = s.alpha * (1 - fade) ^ 1.5 * (s.left or 1) * open
            local smear = s.smear
            if alpha > 0.5 then
                surface.SetMaterial(s.mat)
                if smear and smear > 0.02 then
                    -- rubbed out of shape: faint copies trailing along the way the hand went
                    local len = math.sqrt(s.sx * s.sx + s.sy * s.sy)
                    local d = len > 0.01 and s.w * 0.75 * smear / len or 0
                    DrawSplat(s, s.x, s.y, 1 + 0.12 * smear, alpha * (1 - 0.62 * smear))
                    for k = -2, 3 do
                        if k ~= 0 then DrawSplat(s, s.x - s.sx * d * k * 0.38, s.y - s.sy * d * k * 0.38, 1 + 0.1 * math.abs(k) * smear, alpha * smear * 0.24) end
                    end
                else
                    DrawSplat(s, s.x, s.y, 1, alpha)
                end
            elseif smear and open >= 1 then
                s.duration = 0.01 -- wiped off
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

-- screendamage_test [0..1] [mouth|nose]
concommand.Add("screendamage_test", function(_, _, args)
    hg.ScreenBlood(tonumber(args and args[1]) or 0.7, args[2] == "mouth" and 1 or args[2] == "nose" and 2 or nil)
end)
