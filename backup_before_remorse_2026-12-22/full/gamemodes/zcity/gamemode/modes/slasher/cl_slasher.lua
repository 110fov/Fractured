local MODE = MODE
MODE.name = "slasher"

local roundEnding = false
local preSong
local killerSong
local killerSongActive = false

local teams = {
    [0] = { name = "SWAT", color1 = Color(68, 10, 255), color2 = Color(68, 10, 255) },
    [1] = { name = "Bystander", color1 = Color(228, 49, 49), color2 = Color(228, 49, 49) },
    [2] = { name = "Killer", color1 = Color(228, 49, 49), color2 = Color(228, 49, 49) },
}

net.Receive("slasher_start", function()
    roundEnding = false
    if IsValid(preSong) then preSong:Stop() preSong = nil end
    sound.PlayFile("sound/conclusion.mp3", "mono noblock", function(station)
        if IsValid(station) then
            station:Play()
            station:SetVolume(1)
            preSong = station
        end
    end)
end)

function MODE:RenderScreenspaceEffects()
    zb.RemoveFade()
    if zb.ROUND_START + 7.5 < CurTime() then return end
    local fade = math.Clamp(zb.ROUND_START + 7.5 - CurTime(), 0, 1)
    surface.SetDrawColor(0, 0, 0, 255 * fade)
    surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
end

-- Fractured look: Georgia serif, black and white, colour only on the role
local function SLFonts()
    local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local function mk(name, size, weight, italic)
        surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
    end
    mk("FracSL_Kicker", 20, 400)
    mk("FracSL_Mode", 34, 400, true)
    mk("FracSL_YouAre", 24, 400, true)
    mk("FracSL_Role", 72, 500)
    mk("FracSL_Body", 26, 400)
    mk("FracSL_Label", 16, 400)
    mk("FracSL_Timer", 40, 500)
end
SLFonts()
hook.Add("OnScreenSizeChanged", "FracSlasher_Fonts", SLFonts)

local ROLES = {
    [0] = { name = "SWAT", col = Color(130, 155, 230), obj = "Dawn is here. Find the survivors and put the killer down." },
    [1] = { name = "a Bystander", col = Color(235, 235, 235), obj = "Survive until dawn. Something is coming for you." },
    [2] = { name = "the Killer", col = Color(215, 45, 45), obj = "Hunt them all down before the sun comes up." },
}

local function EaseOut(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

-- text that rises into place; `at` = seconds into the round it starts
local function Calm(text, font, x, y, col, at, t, align)
    local k = EaseOut((t - at) / 0.9)
    if k <= 0 then return end
    local a = (col.a or 255) * k
    align = align or TEXT_ALIGN_CENTER
    draw.SimpleText(text, font, x + 1, y + 1 + (1 - k) * 10, Color(0, 0, 0, a * 0.6), align, TEXT_ALIGN_CENTER)
    draw.SimpleText(text, font, x, y + (1 - k) * 10, Color(col.r, col.g, col.b, a), align, TEXT_ALIGN_CENTER)
end

local function Rule(cx, y, half, a)
    surface.SetDrawColor(255, 255, 255, a)
    surface.DrawRect(cx - half, y, half * 2, 1)
end

-- bottom-left countdown: small label, big time, a line that runs out
local function Countdown(label, left, total, x, y, a, urgent)
    local u = ScrH() / 1080
    local v = 235
    local col = Color(v, v, v, a)
    if urgent then
        local p = 0.5 + 0.5 * math.sin(CurTime() * 8)
        col = Color(Lerp(p, 235, 215), Lerp(p, 235, 45), Lerp(p, 235, 45), a)
    end
    draw.SimpleText(label, "FracSL_Label", x, y, Color(150, 150, 150, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    draw.SimpleText(string.FormattedTime(math.max(left, 0), "%02i:%02i"), "FracSL_Timer", x, y + 2 * u, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    local w = 180 * u
    surface.SetDrawColor(255, 255, 255, 30 * a / 255)
    surface.DrawRect(x, y + 50 * u, w, 1)
    surface.SetDrawColor(col.r, col.g, col.b, 180 * a / 255)
    surface.DrawRect(x, y + 50 * u, w * math.Clamp(left / total, 0, 1), 1)
end

local slide = 0
local slasherSc
function MODE:HUDPaint()
    local now = CurTime()
    local t = now - zb.ROUND_START
    local KILLER_AT, DAWN_AT = 60, 300
    local team_ = lply:Team()
    local u = ScrH() / 1080

    -- countdowns, sliding in once the intro is gone
    if t < DAWN_AT then
        slide = Lerp(FrameTime() * 5, slide, t > 7.3 and 1 or 0)
        local a = 255 * slide
        local x = sw * 0.03 - (1 - slide) * 260 * u
        local y = sh * 0.86
        if t < KILLER_AT and team_ ~= 2 then
            Countdown("THE KILLER ARRIVES IN", KILLER_AT - t, KILLER_AT, x, y - 80 * u, a, KILLER_AT - t < 10)
        end
        Countdown("DAWN IN", DAWN_AT - t, DAWN_AT, x, y, a)
    end

    -- the killer waits in the dark until they're let in
    if team_ == 2 and t >= 8.5 then
        local fadeout = math.Clamp((KILLER_AT + 1.5 - t) / 1.5, 0, 1)
        if fadeout > 0 then
            local a = t < KILLER_AT and 1 or fadeout
            local wt = t - 8.5 -- time since this screen came up
            local red = ROLES[2].col
            local left = math.max(KILLER_AT - t, 0)
            local cx = sw * 0.5

            surface.SetDrawColor(0, 0, 0, 255 * a)
            surface.DrawRect(0, 0, sw, sh)

            -- a slow red heartbeat bleeding in from the edges, faster near the end
            local rate = Lerp(math.Clamp(1 - left / 50, 0, 1), 1.1, 2.6)
            local beat = math.max(math.sin(now * rate * math.pi), 0) ^ 6
            local edge = (0.35 + 0.65 * beat) * a
            for i = 1, 14 do
                local f = i / 14
                local al = 9 * (1 - f) * edge
                surface.SetDrawColor(red.r * 0.5, 0, 0, al)
                local ix, iy = sw * 0.5 * f * 0.55, sh * 0.5 * f * 0.55
                surface.DrawRect(0, 0, sw, iy)
                surface.DrawRect(0, sh - iy, sw, iy)
                surface.DrawRect(0, iy, ix, sh - iy * 2)
                surface.DrawRect(sw - ix, iy, ix, sh - iy * 2)
            end

            -- the role decodes out of noise
            if not slasherSc and hg.FracScramble then
                slasherSc = hg.FracScramble("THE KILLER")
                hg.FracScrambleStart(slasherSc, 0.2, 1.2)
            end
            local roleText = (slasherSc and hg.FracScrambleText) and hg.FracScrambleText(slasherSc) or "THE KILLER"

            Calm("you are", "FracSL_YouAre", cx, sh * 0.38 - 52 * u, Color(150, 150, 150, 255 * a), 8.6, t)
            local rk = EaseOut(wt / 0.9)
            draw.SimpleText(roleText, "FracSL_Role", cx + 2, sh * 0.38 + 2, Color(0, 0, 0, 200 * a * rk), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(roleText, "FracSL_Role", cx, sh * 0.38, Color(red.r, red.g, red.b, 255 * a * rk), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            local lk = EaseOut((wt - 0.6) / 1.2)
            if lk > 0 then Rule(cx, sh * 0.38 + 50 * u, sw * 0.09 * lk, 60 * a) end
            Calm("They don't know you're coming.", "FracSL_Mode", cx, sh * 0.38 + 90 * u, Color(200, 200, 200, 255 * a), 9.4, t)

            -- the countdown
            Calm("YOU ARE LET IN IN", "FracSL_Label", cx, sh * 0.66 - 30 * u, Color(140, 140, 140, 255 * a), 9.8, t)
            local urgent = left < 10
            local tc = Color(235, 235, 235, 255 * a)
            if urgent then
                tc = Color(Lerp(beat, 235, red.r), Lerp(beat, 235, red.g), Lerp(beat, 235, red.b), 255 * a)
            end
            Calm(string.FormattedTime(left, "%02i:%02i"), "FracSL_Timer", cx, sh * 0.66 + 4 * u, tc, 9.8, t)
            local half = sw * 0.12
            local by = sh * 0.66 + 40 * u
            local bk = EaseOut((wt - 1.4) / 1)
            if bk > 0 then
                surface.SetDrawColor(255, 255, 255, 25 * a * bk)
                surface.DrawRect(cx - half, by, half * 2, 1)
                local k = math.Clamp(1 - left / (KILLER_AT - 8.5), 0, 1)
                surface.SetDrawColor(red.r, red.g, red.b, 220 * a * bk)
                surface.DrawRect(cx - half, by, half * 2 * k, 1)
                surface.DrawRect(cx - half + half * 2 * k - 1, by - 3 * u, 2, 7 * u)
            end
        end
    elseif slasherSc then
        slasherSc = nil
    end
    -- the intro
    if t < 8.5 and team_ ~= TEAM_SPECTATOR then
        local fa = math.Clamp(8.5 - t, 0, 1)
        local role = ROLES[team_] or ROLES[1]
        local white = Color(235, 235, 235, 255 * fa)
        local grey = Color(150, 150, 150, 255 * fa)

        Calm("SLASHER", "FracSL_Kicker", sw * 0.5, sh * 0.1, grey, 0.1, t)
        Calm("the night is long", "FracSL_Mode", sw * 0.5, sh * 0.1 + 36 * u, white, 0.35, t)

        Calm("you are", "FracSL_YouAre", sw * 0.5, sh * 0.5 - 44 * u, grey, 0.8, t)
        Calm(role.name, "FracSL_Role", sw * 0.5, sh * 0.5, Color(role.col.r, role.col.g, role.col.b, 255 * fa), 1.0, t)

        local lk = EaseOut((t - 2.0) / 1.2)
        if lk > 0 then Rule(sw * 0.5, sh * 0.9 - 26 * u, sw * 0.18 * lk, 50 * fa) end
        Calm(role.obj, "FracSL_Body", sw * 0.5, sh * 0.9, Color(210, 210, 210, 255 * fa), 2.2, t)
    end
end
local CreateEndMenu
net.Receive("slasher_roundend", function()
    roundEnding = true
    CreateEndMenu(net.ReadBool())
end)

net.Receive("slasher_killer_dead", function() end)

if IsValid(hmcdEndMenu) then
    hmcdEndMenu:Remove()
    hmcdEndMenu = nil
end

CreateEndMenu = function(whowin)
    if IsValid(hmcdEndMenu) and hmcdEndMenu ~= hg.FracRoundEndPanel then
        hmcdEndMenu:Remove()
        hmcdEndMenu = nil
    end

    local col = Color(255, 255, 255, 255)
    local colGray = Color(85, 85, 85, 255)
    local colRed = Color(130, 10, 10)
    local colRedUp = Color(160, 30, 30)

    local colSpect1 = Color(75, 75, 75, 255)
    local colSpect2 = Color(255, 255, 255)

    -- FracRoundEnd: the card screen (lua/homigrad/roundend) replaces this menu
    if hg.OpenRoundEndScreen then return end
    hmcdEndMenu = vgui.Create("ZFrame")
    surface.PlaySound( (whowin == 1) and "zbattle/criresp/failedSWAT.mp3" or "ambient/alarms/warningbell1.wav")
    local sizeX, sizeY = ScrW() / 2.5, ScrH() / 1.2
    local posX, posY = ScrW() / 1.3 - sizeX / 2, ScrH() / 2 - sizeY / 2
    hmcdEndMenu:SetPos(posX, posY)
    hmcdEndMenu:SetSize(sizeX, sizeY)
    hmcdEndMenu:MakePopup()
    hmcdEndMenu:SetKeyboardInputEnabled(false)
    hmcdEndMenu:ShowCloseButton(false)
    local closebutton = vgui.Create("DButton", hmcdEndMenu)
    closebutton:SetPos(5, 5)
    closebutton:SetSize(ScrW() / 20, ScrH() / 30)
    closebutton:SetText("")
    closebutton.DoClick = function()
        if IsValid(hmcdEndMenu) then
            hmcdEndMenu:Close()
            hmcdEndMenu = nil
        end
    end

    closebutton.Paint = function(self, w, h)
        surface.SetDrawColor(122, 122, 122, 255)
        surface.DrawOutlinedRect(0, 0, w, h, 2.5)
        surface.SetFont("ZB_InterfaceMedium")
        surface.SetTextColor(col.r, col.g, col.b, col.a)
        local lenghtX, lenghtY = surface.GetTextSize("Close")
        surface.SetTextPos(lenghtX - lenghtX / 1.1, 4)
        surface.DrawText("Close")
    end

    hmcdEndMenu.PaintOver = function(self, w, h)
        surface.SetFont("ZB_InterfaceMediumLarge")
        surface.SetTextColor(col.r, col.g, col.b, col.a)
        local lenghtX, lenghtY = surface.GetTextSize("Players:")
        surface.SetTextPos(w / 2 - lenghtX / 2, 20)
        surface.DrawText("Players:")
    end

    local DScrollPanel = vgui.Create("DScrollPanel", hmcdEndMenu)
    DScrollPanel:SetPos(10, 80)
    DScrollPanel:SetSize(sizeX - 20, sizeY - 90)

    for i, ply in player.Iterator() do
        if ply:Team() == TEAM_SPECTATOR then continue end
        local but = vgui.Create("DButton", DScrollPanel)
        but:SetSize(100, 50)
        but:Dock(TOP)
        but:DockMargin(8, 6, 8, -1)
        but:SetText("")
        but.Paint = function(self, w, h)
            local col1 = (ply:Alive() and colRed) or colGray
            local col2 = (ply:Alive() and colRedUp) or colSpect1
            surface.SetDrawColor(col1.r, col1.g, col1.b, col1.a)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(col2.r, col2.g, col2.b, col2.a)
            surface.DrawRect(0, h / 2, w, h / 2)
            local colc = ply:GetPlayerColor():ToColor()
            surface.SetFont("ZB_InterfaceMediumLarge")
            local lenghtX, lenghtY = surface.GetTextSize(ply:GetPlayerName() or "He quited...")
            surface.SetTextColor(0, 0, 0, 255)
            surface.SetTextPos(w / 2 + 1, h / 2 - lenghtY / 2 + 1)
            surface.DrawText(ply:GetPlayerName() or "He quited...")
            surface.SetTextColor(colc.r, colc.g, colc.b, colc.a)
            surface.SetTextPos(w / 2, h / 2 - lenghtY / 2)
            surface.DrawText(ply:GetPlayerName() or "He quited...")
            local colz = colSpect2
            surface.SetFont("ZB_InterfaceMediumLarge")
            surface.SetTextColor(colz.r, colz.g, colz.b, colz.a)
            local lx, ly = surface.GetTextSize(ply:GetPlayerName() or "He quited...")
            surface.SetTextPos(15, h / 2 - ly / 2)
            surface.DrawText(ply:Name() .. (ply:GetNetVar("handcuffed", false) and " - neutralized" or (not ply:Alive() and " - dead") or ""))
            surface.SetFont("ZB_InterfaceMediumLarge")
            surface.SetTextColor(colz.r, colz.g, colz.b, colz.a)
            local fx, fy = surface.GetTextSize(ply:Frags() or "He quited...")
            surface.SetTextPos(w - fx - 15, h / 2 - fy / 2)
            surface.DrawText(ply:Frags() or "He quited...")
        end

        function but:DoClick()
            if ply:IsBot() then
                chat.AddText(Color(255, 0, 0), "no, you can't")
                return
            end
            gui.OpenURL("https://steamcommunity.com/profiles/" .. ply:SteamID64())
        end

        DScrollPanel:AddItem(but)
    end
    return true
end

function MODE:RoundStart()
    if IsValid(hmcdEndMenu) then
        hmcdEndMenu:Remove()
        hmcdEndMenu = nil
    end
end
