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

-- what this player is: 0 bystander, 1 has a gun, 2 traitor, 3 the slasher
local mine = 0
local INTRO_LEN = 7.9
local KILLER_AT, DAWN_AT = 90, 340
local inAt -- when he came in

-- the tab screen and the rest say "Homicide Regular" while this is true
function hg.SlasherSecret() return not inAt and mine ~= 3 end

local function Homicide() return zb.modes and zb.modes["hmcd"] end

net.Receive("slasher_start", function()
    mine, KILLER_AT, DAWN_AT = net.ReadUInt(2), net.ReadUInt(10), net.ReadUInt(10)
    roundEnding, inAt = false, nil
    INTRO_LEN = mine == 3 and 10 or 7.9
    for _, ply in player.Iterator() do ply.isTraitor, ply.isGunner = false, false end
    LocalPlayer().isTraitor, LocalPlayer().isGunner, LocalPlayer().MainTraitor = mine == 2, mine == 1, mine == 2
    if IsValid(preSong) then preSong:Stop() preSong = nil end
    if mine ~= 3 then
        if mine == 2 then chat.AddText("You are alone on your mission.") end
        local hmcd = Homicide()
        local snd = hmcd and hmcd.TypeSounds and hmcd.TypeSounds["standard"]
        if istable(snd) then snd = table.Random(snd) end
        if snd then surface.PlaySound(snd) end
        return
    end
    sound.PlayFile("sound/conclusion.mp3", "mono noblock", function(station)
        if IsValid(station) then
            station:Play()
            station:SetVolume(1)
            preSong = station
        end
    end)
end)

net.Receive("slasher_in", function()
    inAt = CurTime()
    if mine == 3 then return end
    surface.PlaySound("ambient/atmosphere/cave_hit5.wav")
    timer.Simple(0.5, function() surface.PlaySound("ambient/levels/citadel/strange_talk5.wav") end)
end)
function MODE:RenderScreenspaceEffects()
    zb.RemoveFade()
    -- the intro (HUDPaint) brings its own black; spectators get a plain fade
    if zb.ROUND_START + 7.5 < CurTime() or lply:Team() ~= TEAM_SPECTATOR then return end
    local fade = math.Clamp(zb.ROUND_START + 7.5 - CurTime(), 0, 1)
    surface.SetDrawColor(0, 0, 0, 255 * fade)
    surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
end

local ROLES = {
    [0] = { name = "SWAT", col = Color(70, 105, 190), obj = "Dawn is here. Find the survivors and put the killer down." },
    [1] = { name = "Bystander", col = Color(225, 222, 214), obj = "Survive until dawn. Something is coming for you." },
    [2] = { name = "The slasher", col = Color(190, 30, 26), obj = "Hunt them all down before the sun comes up." },
}

-- a clock in the bottom left: what it counts to, and the time
local function Countdown(label, left, x, y, a, urgent)
    local K = hg.Kit
    local beat = urgent and left > 0 and (left % 1) ^ 3 or 0
    local col = urgent and Color(225, 60 + 60 * (1 - beat), 54 + 60 * (1 - beat), a) or Color(232, 229, 221, a)
    K.Text(label, "FracK_Text", x, y, Color(176, 172, 165, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    K.Text(string.FormattedTime(math.max(left, 0), "%01i:%02i"), "FracK_Title", x, y - K.U(6), col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

local slide = 0
function MODE:HUDPaint()
    local K = hg.Kit
    local now = CurTime()
    local t = now - zb.ROUND_START
    local team_ = lply:Team()
    local w, h = ScrW(), ScrH()

    -- countdowns; nobody is told about anything before he is in
    if t < DAWN_AT and (inAt or team_ == 2) then
        slide = K.To(slide, (team_ == 2 and t > INTRO_LEN - 0.6 or inAt and now - inAt > 5) and 1 or 0, 6)
        local a = 255 * slide
        local x = K.U(56) - (1 - slide) * K.U(260)
        Countdown("Dawn in", DAWN_AT - t, x, h * 0.86, a, DAWN_AT - t < 20)
    else
        slide = 0
    end

    -- he is in: this was never the round they thought it was
    if inAt and team_ ~= 2 and team_ ~= TEAM_SPECTATOR and now - inAt < 6.5 then
        local s = now - inAt
        local a = K.Out(s / 0.5) * (1 - K.InOut((s - 5.4) / 1.1))
        local beat = math.max(math.sin(s * 1.5 * math.pi), 0) ^ 5
        for _, side in ipairs({ "l", "r" }) do
            K.Grad(side, side == "l" and 0 or w * 0.62, 0, w * 0.38, h, 26, 2, 2, (200 + 40 * beat) * a)
        end
        K.Grad("u", 0, 0, w, h * 0.3, 0, 0, 0, 215 * a)
        K.Grad("d", 0, h * 0.7, w, h * 0.3, 0, 0, 0, 215 * a)
        if s < 0.8 then K.Glitch(0, 0, w, h, (1 - s / 0.8) * 0.8) end
        local x, y = w / 2, h * 0.3
        K.Text(K.Say("slasher1", "This was never an ordinary round", 0.3, 0.7), "FracK_Text", x, y, Color(196, 190, 182, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        K.Text(K.Say("slasher2", "Slasher", 0.9, 0.8), "FracK_Huge", x, y, Color(214, 40 + 20 * beat, 34 + 16 * beat, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        K.Text(K.Say("slasher3", mine == 2 and "He just walked in, and he is not with you. Live until dawn." or "He just walked in. Live until dawn.", 1.7, 0.9), "FracK_Large", x, y + K.U(140), Color(226, 222, 214, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    end
    -- the killer waits in the dark until they're let in
    if team_ == 2 and t >= INTRO_LEN and t < KILLER_AT + K.INTRO_OPEN then
        local left = math.max(KILLER_AT - t, 0)
        local open = math.Clamp((t - KILLER_AT) / K.INTRO_OPEN, 0, 1)
        if open > 0 then
            
            K.Reveal(open)
        else
            surface.SetDrawColor(0, 0, 0, 255)
            surface.DrawRect(0, 0, w, h)
        end
        local a = (1 - math.Clamp((t - KILLER_AT) / 0.25, 0, 1)) * math.Clamp((t - INTRO_LEN) / 0.8, 0, 1)
        if a > 0 then
            -- a slow red heartbeat behind you, faster near the end
            local rate = Lerp(math.Clamp(1 - left / 50, 0, 1), 1.1, 2.6)
            local beat = math.max(math.sin(now * rate * math.pi), 0) ^ 6
            local mx = math.floor(w * 0.075)
            K.Glow(w * 0.74, h * 0.52, w * 0.4, h * 0.8, 150, 14, 10, (40 + 60 * beat) * a)
            K.Person(w * 0.5, 0, w * 0.5, h, { light = (0.22 + 0.5 * beat) * a, yaw = -16, span = 40, z = 55, tint = ROLES[2].col })
            K.Grad("l", w * 0.45, 0, w * 0.2, h, 0, 0, 0, 230)
            K.Grad("d", 0, h * 0.7, w, h * 0.3, 0, 0, 0, 255)

            draw.SimpleText("They don't know you're coming.", "FracK_Large", mx, h * 0.34, Color(190, 184, 176, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
            local urgent = left < 10
            local g = urgent and 70 * (1 - beat) + 40 or 232
            draw.SimpleText(string.FormattedTime(left, "%01i:%02i"), "FracK_Huge", mx - K.U(4), h * 0.35, Color(232, g, g * 0.96, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            draw.SimpleText("until you are let in", "FracK_Text", mx, h * 0.35 + K.U(132), Color(150, 145, 138, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            K.Grain(0, 0, w, h, 9 * a)
        end
    end

    -- the intro
    if t >= 0 and t < INTRO_LEN and team_ ~= TEAM_SPECTATOR then
        local role = ROLES[team_] or ROLES[1]
        local hmcd = Homicide()
        local objs = hmcd and hmcd.TypeObjectives and hmcd.TypeObjectives["standard"]
        if mine ~= 3 and objs then
            local o = mine == 2 and objs.traitor or mine == 1 and objs.gunner or objs.innocent
            local lines = {}
            if mine == 2 and hmcd.SubRoles and hmcd.SubRoles["traitor_custom"] then lines[1] = { text = hmcd.SubRoles["traitor_custom"].Name or "Traitor", col = Color(225, 222, 214) } end
            local job = hg.occs and hg.occs.DisplayName(lply)
            if job then lines[#lines + 1] = { text = "Occupation: " .. job, col = Color(170, 166, 160), small = true } end
            K.Intro(t, {
                len = INTRO_LEN,
                title = "Homicide",
                kind = hmcd.TypeNames and hmcd.TypeNames["standard"] or nil,
                role = string.gsub(string.gsub(o.name, "^[Aa]n? ", ""), "^[Tt]he ", ""),
                col = o.color1,
                lines = lines,
                goal = o.objective,
            })
            return
        end
        K.Intro(t, {
            len = INTRO_LEN,
            title = "Slasher",
            kind = "The night is long",
            role = role.name,
            col = role.col,
            goal = role.obj,
            keep = team_ == 2, -- straight into the wait above
        })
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
