-- Weapon / item pickup and drop feed (right side of the screen), Fractured style:
-- a dark stroke of paint for each, serif text that decodes from
-- gibberish and scrambles away again. Toggle: hg_pickup_feedback 0/1.

local cvShow = CreateClientConVar("hg_pickup_feedback", "1", true, false, "Show the pickup / drop popups on the right of the screen", 0, 1)

local pickupHistory = {}

local displayTime = 4.5
local GLYPHS = "!<>-_/[]{}=+*^?#$%&@ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
    local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    surface.CreateFont("FracPickup", { font = face, size = math.max(12, U(22)), weight = 400, antialias = true, extended = true })
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracPickup_Fonts", Fonts)

-- name shown for a weapon: unknown until it's been discovered (see discoveries)
local function WeaponName(wep)
    -- (where every weapon is announced by name there is nothing to discover)
    local mode = zb and zb.CROUND
    if hg.DiscoveryDisplayName and mode ~= "brawl" and mode ~= "gungame" then return hg.DiscoveryDisplayName(wep) end
    -- (a weapon the client has only just heard of has no name of its own yet)
    if not wep.GetPrintName then return hg.DiscoveryRealName and hg.DiscoveryRealName(wep:GetClass()) or wep:GetClass() end
    return language.GetPhrase(wep:GetPrintName())
end

function hg.AddPickupNotification(text, isLoss)
    if not cvShow:GetBool() then return end
    text = tostring(text or "")
    pickupHistory[#pickupHistory + 1] = {
        text = text,
        time = CurTime(),
        isLoss = isLoss or false,
        smoothW = 0,
        slide = 1,
        nextShuffle = 0,
    }
    while #pickupHistory > 6 do table.remove(pickupHistory, 1) end
end

hook.Add("HUDItemPickedUp", "HomigradPickup_Item", function(itemName)
    if not IsValid(LocalPlayer()) or not LocalPlayer():Alive() then return end
    hg.AddPickupNotification(language.GetPhrase(itemName))
    return true
end)

hook.Add("HUDAmmoPickedUp", "HomigradPickup_Ammo", function(itemName, amount)
    if not IsValid(LocalPlayer()) or not LocalPlayer():Alive() then return end
    hg.AddPickupNotification(amount .. " " .. language.GetPhrase(itemName))
    return true
end)

hook.Add("HUDWeaponPickedUp", "HomigradPickup_Weapon", function(wep)
    if not IsValid(LocalPlayer()) or not LocalPlayer():Alive() then return end
    if not IsValid(wep) then return end
    if wep:GetClass() == "weapon_hands_sh" then return true end -- (nothing at all, not the yellow box of the game itself)
    hg.AddPickupNotification(WeaponName(wep))
    return true
end)

net.Receive("HG_WeaponDrop", function()
    local wep = net.ReadEntity()
    if IsValid(wep) then
        if wep:GetClass() == "weapon_hands_sh" then return end
        hg.AddPickupNotification(WeaponName(wep), true)
    end
end)

-- the first `shown` characters are real, the rest are gibberish that reshuffles
local function Scrambled(entry, text, shown, now)
    if shown >= #text then return text end
    if entry.cache and entry.cacheShown == shown and now < entry.nextShuffle then return entry.cache end
    local out = {}
    for i = 1, #text do
        local ch = text:sub(i, i)
        if i <= shown or ch == " " then out[i] = ch
        else local g = math.random(1, #GLYPHS) out[i] = GLYPHS:sub(g, g) end
    end
    entry.cache, entry.cacheShown, entry.nextShuffle = table.concat(out), shown, now + 0.045
    return entry.cache
end

hook.Add("HUDPaint", "HomigradPickup_Paint", function()
    if #pickupHistory == 0 then return end
    if not cvShow:GetBool() then pickupHistory = {} return end
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end
    if ply.organism and ply.organism.otrub then return end

    local now = CurTime()
    local scrW, scrH = ScrW(), ScrH()
    local right = scrW - U(36)
    local y = scrH * 0.4
    local padX, h, spacing = U(16), U(38), U(6)
    local ft = FrameTime()

    for i = #pickupHistory, 1, -1 do
        local e = pickupHistory[i]
        if now - e.time > displayTime + 0.9 then table.remove(pickupHistory, i) end
    end

    for _, e in ipairs(pickupHistory) do
        local age = now - e.time
        local len = #e.text
        local shown, alpha = len, 1

        if age < 0.5 then
            shown = math.floor(len * (age / 0.5))                -- decoding in
        elseif age > displayTime then
            local out = (age - displayTime) / 0.9
            shown = math.floor(len * (1 - math.min(out * 1.6, 1))) -- scrambling away
            alpha = 1 - math.Clamp((out - 0.4) / 0.6, 0, 1)
        end
        e.slide = Lerp(ft * 12, e.slide, (age > displayTime + 0.5) and 1 or 0)

        local txt = Scrambled(e, e.text, shown, now)
        surface.SetFont("FracPickup")
        local tw = surface.GetTextSize(e.text) -- width of the real text, so the strip doesn't jitter
        local signW = U(22)
        e.smoothW = Lerp(ft * 12, e.smoothW, tw + padX * 2 + signW)
        local bw = e.smoothW
        local x = right - bw + e.slide * U(30)
        local a = alpha * 255

        -- a stroke of paint, pulled in from the right edge
        local K = hg.Kit
        K.Stroke(x - U(20), y - U(4), bw + U(56), h + U(8), K.InOut(age / 0.45), 16, 15, 14, 225 * alpha)
        local sr, sg, sb = 226, 220, 208
        if e.isLoss then sr, sg, sb = 176, 44, 36 end
        draw.SimpleText(e.isLoss and "-" or "+", "FracPickup", x + padX, y + h / 2, Color(sr, sg, sb, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local tv = e.isLoss and 164 or 238
        draw.SimpleText(txt, "FracPickup", x + padX + signW, y + h / 2, Color(tv, tv * 0.98, tv * 0.94, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        y = y + h + spacing
    end
end)
