local MODE = MODE
MODE.name = "gungame"

local currentStage = 1
local stageTotal = 1
local kills = 0
local currentWeapon = ""
local nextWeapon = ""
local isFinalStage = false
local roundSeconds = 0
local flash = 0
local graceEnd = 0
local lastMinutePlayed = false

local lastStageStation
local lastStageBannerUntil = 0
local lastStageName = ""

local endPanel

-- fullscreen blur while the win screen is up
local winBlurMat = Material("pp/blurscreen")

hook.Add("RenderScreenspaceEffects", "zb_gungame_win_blur", function()
    if not IsValid(endPanel) then return end
    local progress = math.Clamp((RealTime() - (endPanel.BlurStart or 0)) / 0.6, 0, 1)
    if progress <= 0 then return end

    local potato = hg and hg.ConVars and hg.ConVars.potatopc and hg.ConVars.potatopc:GetBool()
    if potato then
        surface.SetDrawColor(0, 0, 0, 90 * progress)
        surface.DrawRect(0, 0, ScrW(), ScrH())
        return
    end

    local amount = 5 * progress
    surface.SetMaterial(winBlurMat)
    surface.SetDrawColor(255, 255, 255, 255)
    for i = -0.2, 1, 0.2 do
        winBlurMat:SetFloat("$blur", i * amount)
        winBlurMat:Recompute()
        render.UpdateScreenEffectTexture()
        surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
    end
end)

-- MODE:RoundStart only runs while gungame is the active mode, so when the queue
-- rotates to another mode the results panel would never be cleaned up.
hook.Add("RoundInfoCalled", "zb_gungame_endpanel_cleanup", function(rnd)
    if IsValid(endPanel) and rnd ~= "gungame" then
        endPanel:Close()
    end
end)

-- kill feed (who shot who)
local feed = {}
local FEED_MAX = 6
local FEED_TIME = 6
local deathInfo = nil

local function GetSound(key, fallback)
    local snd = MODE.Sounds and MODE.Sounds[key]
    if snd == nil or snd == "" then return fallback end
    return snd
end

local function WeaponName(class)
    if not class or class == "" then return "unknown" end
    local phrase = language.GetPhrase(class)
    if phrase ~= class then return phrase end
    local stored = weapons.GetStored(class)
    return (stored and stored.PrintName) or class
end

net.Receive("gungame_start", function()
    roundSeconds = net.ReadUInt(16)
    currentStage = 1
    stageTotal = 1
    currentWeapon = ""
    nextWeapon = ""
    isFinalStage = false
    kills = 0
    flash = 1
    lastMinutePlayed = false
    lastStageBannerUntil = 0
    lastStageName = ""
    feed = {}
    deathInfo = nil
    if IsValid(endPanel) then endPanel:Remove() end
    endPanel = nil
    chat.AddText(Color(235, 235, 235), "Get kills to move up the weapon list. Get a kill with the final weapon to win.")
    surface.PlaySound("buttons/button15.wav")
end)

net.Receive("gungame_grace", function()
    graceEnd = net.ReadFloat()
end)

net.Receive("gungame_music", function()
    local file = net.ReadString()
    if file and file ~= "" then
        local path = string.StartWith(file, "sound/") and file or ("sound/" .. file)
        sound.PlayFile(path, "noplay", function(station, errCode, errStr)
            if IsValid(station) then
                station:SetVolume(1)
                station:EnableLooping(false)
                station:Play()
            else
                print("[GUNGAME] PlayFile failed:", tostring(errCode), tostring(errStr))
                surface.PlaySound(file)
            end
        end)
    end
end)

net.Receive("gungame_progress", function()
    local oldStage = currentStage
    currentStage = net.ReadUInt(12)
    stageTotal = net.ReadUInt(12)
    kills = net.ReadUInt(16)
    currentWeapon = net.ReadString()
    nextWeapon = net.ReadString()
    isFinalStage = net.ReadBool()
    flash = 1
    if currentStage > oldStage then
        surface.PlaySound("items/itempickup.wav")
    end
end)

net.Receive("gungame_final", function()
    local ply = net.ReadEntity()
    local finalW = net.ReadString()
    chat.AddText(Color(255, 255, 255), string.format("[GUN GAME] %s reached the FINAL STAGE", IsValid(ply) and ply:Nick() or ""))
    lastStageName = IsValid(ply) and ply:Nick() or ""
    lastStageBannerUntil = CurTime() + 5
    surface.PlaySound("buttons/button15.wav")
end)

-- Kill feed: who shot who
net.Receive("gungame_kill", function()
    local killer = net.ReadEntity()
    local victim = net.ReadEntity()
    local killerName = net.ReadString()
    local victimName = net.ReadString()
    local class = net.ReadString()
    local bullet = net.ReadBool()
    local headshot = net.ReadBool()

    local entry = {
        killer = killer,
        victim = victim,
        killerName = killerName,
        victimName = victimName,
        weapon = WeaponName(class),
        bullet = bullet,
        headshot = headshot,
        time = CurTime(),
    }

    feed[#feed + 1] = entry
    while #feed > FEED_MAX do table.remove(feed, 1) end

    local lp = LocalPlayer()
    if IsValid(lp) and victim == lp then
        deathInfo = {
            killerName = killerName,
            weapon = entry.weapon,
            bullet = bullet,
            headshot = headshot,
            until_ = CurTime() + 4,
        }
    end
end)

local winStation
local function PlayWinSound()
    local file = GetSound("win", "weapons/culling_alarmgun.mp3")
    if IsValid(winStation) then winStation:Stop() winStation = nil end
    local path = string.StartWith(file, "sound/") and file or ("sound/" .. file)
    sound.PlayFile(path, "noplay", function(station, errCode, errStr)
        if IsValid(station) then
            station:SetVolume(1)
            station:EnableLooping(false)
            station:Play()
            winStation = station
        else
            print("[GUNGAME] win PlayFile failed:", tostring(errCode), tostring(errStr))
            local surfFile = string.StartWith(file, "sound/") and string.sub(file, 7) or file
            surface.PlaySound(surfFile)
        end
    end)
end

local function CreateEndPanel(winner, list)
    if IsValid(endPanel) then endPanel:Remove() end

    endPanel = vgui.Create("DFrame")
    local sx, sy = ScrW() * 0.5, ScrH() * 0.6
    endPanel:SetSize(10, 0)
    endPanel:Center()
    endPanel:SetTitle("")
    endPanel:ShowCloseButton(false)
    endPanel:MakePopup()
    endPanel.BlurStart = RealTime()

    -- failsafe: never let the results panel (and its blur) stick around forever
    local thisPanel = endPanel
    timer.Simple(20, function()
        if IsValid(thisPanel) then thisPanel:Close() end
    end)

    -- red close button in the top-right corner
    local closeBtn = vgui.Create("DButton", endPanel)
    closeBtn:SetSize(22, 22)
    closeBtn:SetText("")
    closeBtn:SetCursor("hand")
    function closeBtn:Think()
        local p = self:GetParent()
        if IsValid(p) then
            self:SetPos(p:GetWide() - self:GetWide() - 6, 6)
            self:SetVisible(p.AnimState == 2)
        end
    end
    closeBtn.Paint = function(self, w, h)
        local hover = self:IsHovered()
        if hover then
            draw.RoundedBox(2, 0, 0, w, h, Color(129, 129, 129, 220))
        end
        surface.SetDrawColor(hover and Color(235, 235, 235, 255) or Color(193, 193, 193, 255))
        local pad = 5
        for i = 0, 1 do
            surface.DrawLine(pad, pad + i, w - pad, h - pad + i)
            surface.DrawLine(w - pad, pad + i, pad, h - pad + i)
        end
    end
    closeBtn.DoClick = function()
        surface.PlaySound("ui/buttonclick.wav")
        if IsValid(endPanel) then endPanel:Close() end
    end

    -- slide-out open animation (same as the MOTD panel): starts tiny, grows tall, then wide
    endPanel.AnimState = 0
    endPanel.TargetWidth = sx
    endPanel.TargetHeight = sy
    local scroll -- created below, revealed once the animation finishes
    function endPanel:Think()
        local dt = FrameTime() * 2 * 500
        if self.AnimState == 0 then
            local w, h = self:GetSize()
            h = math.Approach(h, self.TargetHeight, dt)
            self:SetSize(w, h)
            self:Center()
            if h >= self.TargetHeight then
                self.AnimState = 1
            end
        elseif self.AnimState == 1 then
            local w, h = self:GetSize()
            w = math.Approach(w, self.TargetWidth, dt)
            self:SetSize(w, h)
            self:Center()
            if w >= self.TargetWidth then
                self.AnimState = 2
                if IsValid(scroll) then scroll:SetVisible(true) end
            end
        end
    end

    -- fade out when closed (same as the MOTD panel)
    function endPanel:Close()
        if self.Closing then return end
        self.Closing = true
        self:SetMouseInputEnabled(false)
        self:SetKeyboardInputEnabled(false)
        self:AlphaTo(0, 0.5, 0, function()
            if IsValid(self) then self:Remove() end
        end)
    end

    function endPanel:Paint(w, h)
        -- same look as the Game Mode Queue panel: dark fill with an animated grid
        surface.SetDrawColor(28, 28, 28, 240)
        surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(120, 120, 130, 12)
        local sp = 64
        local ox = (CurTime() * 18) % sp
        for x = 0, math.ceil(w / sp) do
            surface.DrawRect(x * sp - ox, 0, 1, h)
        end
        local oy = (CurTime() * 18) % sp
        for y = 0, math.ceil(h / sp) do
            surface.DrawRect(0, y * sp - oy + sp, w, 1)
        end
        surface.SetDrawColor(235, 235, 235, 160)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        surface.SetDrawColor(235, 235, 235, 60)
        surface.DrawOutlinedRect(1, 1, w - 2, h - 2, 1)

        if self.AnimState == 2 then
            draw.SimpleText("GUN GAME RESULTS", "ZB_InterfaceMediumLarge", w * 0.5, ScreenScale(10), Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            local winName = IsValid(winner) and winner:Nick() or "Nobody"
            draw.SimpleText("Winner: " .. winName, "ZB_InterfaceMedium", w * 0.5, ScreenScale(22), Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    scroll = vgui.Create("DScrollPanel", endPanel)
    scroll:SetSize(sx - 20, sy - ScreenScale(40))
    scroll:SetPos(10, ScreenScale(34))
    scroll:SetVisible(false) -- revealed once the slide-out animation finishes

    for i = 1, #list do
        local rowH = ScreenScale(20)
        local pad = 4
        local avSize = rowH - pad * 2

        local line = vgui.Create("DPanel", scroll)
        line:SetTall(rowH)
        line:Dock(TOP)
        line:DockMargin(0, 5, 0, 0)
        -- typewriter effect: each row types out once the menu fully opens (staggered per row)
        local text = string.format("%d. %s — %d Kills", i, list[i].name, list[i].kills)
        local typeIndex = 0
        local typeStartTime = nil
        local typeDelay = (i - 1) * 0.15
        line.LastCharTime = 0

        function line:Think()
            if not IsValid(endPanel) or endPanel.AnimState ~= 2 then return end
            if typeStartTime == nil then typeStartTime = RealTime() + typeDelay end
            if RealTime() < typeStartTime then return end
            if typeIndex < #text and RealTime() - line.LastCharTime > 0.02 then
                typeIndex = typeIndex + 1
                line.LastCharTime = RealTime()
            end
        end

        local textX = pad + avSize + 10
        function line:Paint(w, h)
            surface.SetDrawColor(50, 50, 50, 235)
            surface.DrawRect(0, 0, w, h)
            draw.SimpleText(string.sub(text, 1, typeIndex), "ZB_InterfaceMedium", textX, h / 2, Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        -- Steam avatar on the left. AvatarImage is engine-drawn (no Lua Paint),
        -- so the iris wipe is a same-colour cover mask whose hole grows open.
        local ply = list[i].ply
        local av = vgui.Create("AvatarImage", line)
        av:SetPos(pad, pad)
        av:SetSize(avSize, avSize)
        if IsValid(ply) then
            av:SetPlayer(ply, 184)
        end

        local iris = vgui.Create("DPanel", line)
        iris:SetPos(pad, pad)
        iris:SetSize(avSize, avSize)
        iris:SetMouseInputEnabled(false)
        iris.IrisStart = nil
        iris.IrisDelay = (i - 1) * 0.15
        function iris:Paint(w, h)
            local rowColor = Color(50, 50, 50, 255)
            if not IsValid(endPanel) or endPanel.AnimState ~= 2 then
                surface.SetDrawColor(rowColor)
                surface.DrawRect(0, 0, w, h)
                return
            end
            if not self.IrisStart then self.IrisStart = RealTime() + self.IrisDelay end
            local progress = math.Clamp((RealTime() - self.IrisStart) / 0.35, 0, 1)
            if progress <= 0 then
                surface.SetDrawColor(rowColor)
                surface.DrawRect(0, 0, w, h)
                return
            end
            if progress >= 1 then return end

            local cx, cy = w * 0.5, h * 0.5
            local radius = (math.sqrt(cx * cx + cy * cy) + 1) * progress

            render.SetStencilEnable(true)
            render.ClearStencil()
            render.SetStencilWriteMask(255)
            render.SetStencilTestMask(255)
            render.SetStencilReferenceValue(1)
            render.SetStencilCompareFunction(STENCIL_ALWAYS)
            render.SetStencilPassOperation(STENCIL_REPLACE)
            render.SetStencilFailOperation(STENCIL_KEEP)
            render.SetStencilZFailOperation(STENCIL_KEEP)

            -- stamp the growing circle into the stencil buffer (no colour write)
            render.OverrideColorWriteEnable(true, false)
            draw.NoTexture()
            surface.SetDrawColor(255, 255, 255, 255)
            local poly = { { x = cx, y = cy, u = 0.5, v = 0.5 } }
            local seg = 32
            for s = 0, seg do
                local a = (s / seg) * math.pi * 2
                poly[#poly + 1] = {
                    x = cx + math.cos(a) * radius,
                    y = cy + math.sin(a) * radius,
                    u = math.cos(a) / 2 + 0.5,
                    v = math.sin(a) / 2 + 0.5,
                }
            end
            surface.DrawPoly(poly)
            render.OverrideColorWriteEnable(false)

            -- cover everything outside the circle with the row colour
            render.SetStencilCompareFunction(STENCIL_NOTEQUAL)
            render.SetStencilPassOperation(STENCIL_KEEP)
            surface.SetDrawColor(rowColor)
            surface.DrawRect(0, 0, w, h)
            render.SetStencilEnable(false)
        end

        -- click the avatar to open their Steam profile (real players only)
        if IsValid(ply) and not ply:IsBot() then
            local btn = vgui.Create("DButton", line)
            btn:SetPos(pad, pad)
            btn:SetSize(avSize, avSize)
            btn:SetText("")
            btn.Paint = function() end
            btn:SetCursor("hand")
            btn.DoClick = function()
                if IsValid(ply) then ply:ShowProfile() end
            end
        end
    end
end

net.Receive("gungame_end", function()
    local winner = net.ReadEntity()
    local count = net.ReadUInt(7)
    local list = {}
    for i = 1, count do
        list[i] = { name = net.ReadString(), kills = net.ReadUInt(16), ply = net.ReadEntity() }
    end
    if (net.BytesLeft and net.BytesLeft() or 0) > 0 then
        for i = 1, count do list[i].stage = net.ReadUInt(12) end
    end
    -- delay the win sound ~1.5s so it hits once the slide-out animation is done
    timer.Simple(1.5, PlayWinSound)
    if hg and hg.FracRoundEndBoard then hg.FracRoundEndBoard("gungame", winner, list) return end
    CreateEndPanel(winner, list)
end)

net.Receive("gungame_round_end", function()
    if IsValid(lastStageStation) then lastStageStation:Stop() lastStageStation = nil end
end)

net.Receive("gungame_laststage_start", function()
    if IsValid(lastStageStation) then lastStageStation:Stop() lastStageStation = nil end
    local file = GetSound("lastStage", "laststage.mp3")
    local path = string.StartWith(file, "sound/") and file or ("sound/" .. file)
    sound.PlayFile(path, "noplay", function(station, errCode, errStr)
        if IsValid(station) then
            station:SetVolume(1)
            station:EnableLooping(true)
            station:Play()
            lastStageStation = station
        else
            print("[GUNGAME] laststage PlayFile failed:", tostring(errCode), tostring(errStr))
        end
    end)
end)

net.Receive("gungame_laststage_stop", function()
    local st = lastStageStation
    if not IsValid(st) then return end
    local startVol = st:GetVolume()
    local steps = 10
    for i = 1, steps do
        timer.Simple(i * 0.1, function()
            if not IsValid(st) then return end
            st:SetVolume(math.max(0, startVol - (i / steps) * startVol))
            if i == steps then
                st:Stop()
                lastStageStation = nil
            end
        end)
    end
end)

local function DrawKillFeed()
    local now = CurTime()
    local lp = LocalPlayer()
    local x = ScrW() - ScreenScale(8)
    local y = ScreenScale(10)
    local step = ScreenScale(10)

    for i = #feed, 1, -1 do
        if now - feed[i].time > FEED_TIME then table.remove(feed, i) end
    end

    for i = 1, #feed do
        local e = feed[i]
        local age = now - e.time
        local alpha = 255 * math.Clamp((FEED_TIME - age) / 1, 0, 1)

        local text
        if e.killerName == "" then
            text = string.format("%s died", e.victimName)
        else
            text = string.format("%s %s %s with %s%s",
                e.killerName,
                e.bullet and "shot" or "killed",
                e.victimName,
                e.weapon,
                e.headshot and " (headshot)" or "")
        end

        local involved = IsValid(lp) and (e.killer == lp or e.victim == lp)
        local col = involved and Color(235, 235, 235, alpha) or Color(255, 255, 255, alpha)

        draw.SimpleText(text, "ZB_InterfaceMedium", x + 1, y + (i - 1) * step + 1, Color(0, 0, 0, alpha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        draw.SimpleText(text, "ZB_InterfaceMedium", x, y + (i - 1) * step, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    end
end

function MODE:HUDPaint()
    local rnd = CurrentRound and CurrentRound() or nil
    if not (rnd and rnd.name == "gungame") then return end
    if zb and zb.ROUND_STATE and zb.ROUND_STATE ~= 1 then return end
    flash = math.Approach(flash, 0, FrameTime() * 1.5)

    if roundSeconds > 0 then
        local roundStart = (zb and zb.ROUND_START) or 0
        local remain = math.max(0, roundStart + roundSeconds - CurTime())
        if remain <= 60 and not lastMinutePlayed then
            local file = GetSound("lastMinute", "lastminute.mp3")
            local path = string.StartWith(file, "sound/") and file or ("sound/" .. file)
            sound.PlayFile(path, "noplay", function(station, errCode, errStr)
                if IsValid(station) then
                    station:SetVolume(0.35)
                    station:EnableLooping(false)
                    station:Play()
                else
                    print("[GUNGAME] lastminute PlayFile failed:", tostring(errCode), tostring(errStr))
                    surface.PlaySound(file)
                end
            end)
            lastMinutePlayed = true
        end
        draw.SimpleText(string.FormattedTime(remain, "%02i:%02i"), "ZB_InterfaceMedium", ScrW() * 0.5, ScreenScale(3), Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if CurTime() < graceEnd and graceEnd > 0 then
        local left = math.ceil(math.max(0, graceEnd - CurTime()))
        draw.SimpleText("Get ready — " .. left .. "s", "ZB_InterfaceMediumLarge", ScrW() * 0.5, ScrH() * 0.45, Color(220, 220, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if currentStage and stageTotal then
        local w = ScrW()
        local h = ScreenScale(50)
        local bg = Color(0, 0, 0, 150)
        local x = w * 0.3
        local y = ScreenScale(10)
        local outline = Color(235, 235, 235, 70)

        draw.RoundedBox(0, x, y, w * 0.4, h, bg)

        surface.SetDrawColor(outline)
        surface.DrawOutlinedRect(x, y, w * 0.4, h, 1)

        draw.SimpleText(string.format("GUN GAME - LEVEL %d / %d", currentStage, stageTotal), "ZB_InterfaceMediumLarge", w * 0.5, ScreenScale(18), Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("Weapon: " .. WeaponName(currentWeapon), "ZB_InterfaceMedium", w * 0.5, ScreenScale(27), Color(230, 230, 230), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        local nextText = isFinalStage and "FINAL WEAPON - get a kill to WIN" or ("Next: " .. WeaponName(nextWeapon))
        draw.SimpleText(nextText, "ZB_InterfaceMedium", w * 0.5, ScreenScale(36), isFinalStage and Color(235, 235, 235) or Color(180, 180, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("Kills: " .. tostring(kills or 0), "ZB_InterfaceMedium", w * 0.5, ScreenScale(45), Color(230, 230, 230), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if (lastStageBannerUntil or 0) > CurTime() and lastStageName ~= "" then
        draw.SimpleText(string.format("%s reached the FINAL STAGE", lastStageName), "ZB_InterfaceMediumLarge", ScrW() * 0.5, ScreenScale(68), Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    -- "You were shot by ..." message
    if deathInfo and deathInfo.until_ > CurTime() then
        local text
        if deathInfo.killerName == "" then
            text = "You died"
        else
            text = string.format("You were %s by %s (%s)%s",
                deathInfo.bullet and "shot" or "killed",
                deathInfo.killerName,
                deathInfo.weapon,
                deathInfo.headshot and " - headshot" or "")
        end
        draw.SimpleText(text, "ZB_InterfaceMediumLarge", ScrW() * 0.5, ScrH() * 0.62, Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    DrawKillFeed()
end

function MODE:RenderScreenspaceEffects()
    if CurTime() < graceEnd and graceEnd > 0 then
        local t = math.Clamp((graceEnd - CurTime()) / 8, 0, 1)
        local params = {
            ["$pp_colour_addr"] = 0,
            ["$pp_colour_addg"] = 0,
            ["$pp_colour_addb"] = 0,
            ["$pp_colour_brightness"] = -0.05 * t,
            ["$pp_colour_contrast"] = 1 - 0.5 * t,
            ["$pp_colour_colour"] = 1 - t,
            ["$pp_colour_mulr"] = 0,
            ["$pp_colour_mulg"] = 0,
            ["$pp_colour_mulb"] = 0,
        }
        DrawColorModify(params)
    end
end

function MODE:RoundStart()
    feed = {}
    deathInfo = nil
    if IsValid(endPanel) then endPanel:Remove() end
    endPanel = nil
end

hook.Add("radialOptions", "gungame_disable_drop", function()
    local rnd = CurrentRound and CurrentRound()
    if not rnd or rnd.name ~= "gungame" then return end
    if not hg or not hg.radialOptions then return end
    local filtered = {}
    for i = 1, #hg.radialOptions do
        local opt = hg.radialOptions[i]
        if istable(opt) and opt[2] == "Drop Weapon" then
        else
            filtered[#filtered + 1] = opt
        end
    end
    hg.radialOptions = filtered
end)
print("[gungame] client v1 loaded")
