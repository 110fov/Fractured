MODE.name = "brawl"

local currentStage = 1
local stageTotal = 1
local kills = 0
local currentWeapon = ""
local isFinalStage = false
local roundSeconds = 0
local flash = 0
local vignette = false
local graceEnd = 0
local lastMinutePlayed = false

local endPanel
local lastStageStation

local function IsBrawlRound()
    local rnd = CurrentRound and CurrentRound() or nil
    return rnd and rnd.name == "brawl" or false
end

-- The song of the round: quiet, under everything. Whatever else this mode plays (the
-- start, the last stage, the last minute, the win) comes instead of it.
local SONG = "fractured/music/brawl.mp3"
local startStation, minuteStation
local function Loud(s) return IsValid(s) and s:GetState() == GMOD_CHANNEL_PLAYING end
local function SongOn() return IsBrawlRound() and zb.ROUND_STATE == 1 and not (Loud(startStation) or Loud(minuteStation) or Loud(lastStageStation)) end
timer.Create("brawl_song", 0.25, 0, function()
    local M = hg.RoundMusic
    if not M then return end
    if M.Playing(SONG) then return end -- (it stops by itself: "on")
    if SongOn() then M.Play(SONG, { vol = 0.2, fade = 3, on = SongOn }) end
end)
local function CreateEndPanel(winner, list)
    if IsValid(endPanel) then endPanel:Remove() end
    endPanel = vgui.Create("DFrame")
    local sx, sy = ScrW() * 0.5, ScrH() * 0.6
    endPanel:SetSize(sx, sy)
    endPanel:Center()
    endPanel:SetTitle("")
    endPanel:ShowCloseButton(true)
    endPanel:MakePopup()
    function endPanel:Paint(w, h)
        surface.SetDrawColor(30, 30, 30, 220)
        surface.DrawRect(0, 0, w, h)
        draw.SimpleText("BRAWL RESULTS", "ZB_InterfaceMediumLarge", w * 0.5, ScreenScale(10), Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        local winName = IsValid(winner) and winner:Nick() or "Nobody"
        draw.SimpleText("Winner: " .. winName, "ZB_InterfaceMedium", w * 0.5, ScreenScale(22), Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    local scroll = vgui.Create("DScrollPanel", endPanel)
    scroll:SetSize(sx - 20, sy - ScreenScale(40))
    scroll:SetPos(10, ScreenScale(34))
    for i = 1, #list do
        local line = vgui.Create("DPanel", scroll)
        line:SetTall(ScreenScale(20))
        line:Dock(TOP)
        line:DockMargin(0, 5, 0, 0)
        local text = string.format("%d. %s — %d Kills", i, list[i].name, list[i].kills)
        function line:Paint(w, h)
            surface.SetDrawColor(50, 50, 50, 200)
            surface.DrawRect(0, 0, w, h)
            draw.SimpleText(text, "ZB_InterfaceMedium", 10, h / 2, Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end
end

net.Receive("brawl_start", function()
    if not IsBrawlRound() then return end
    roundSeconds = net.ReadUInt(16)
    kills = 0
    flash = 1
    vignette = false
    lastMinutePlayed = false
    if hg.RoundKills then hg.RoundKills.Clear() end
    chat.AddText(Color(235, 235, 235), "Every kill gets you the next weapon. A kill with the musket wins.")
    surface.PlaySound("buttons/button15.wav")
end)

net.Receive("brawl_grace", function()
    if not IsBrawlRound() then return end
    graceEnd = net.ReadFloat()
end)

net.Receive("brawl_music", function()
    if not IsBrawlRound() then return end
    local file = net.ReadString()
    if file and file ~= "" then
        local path = string.StartWith(file, "sound/") and file or ("sound/" .. file)
        sound.PlayFile(path, "noplay", function(station)
            if IsValid(station) then
                station:SetVolume(1)
                station:EnableLooping(false)
                station:Play()
                startStation = station
            else
                surface.PlaySound(file)
            end
        end)
    end
end)

net.Receive("brawl_progress", function()
    if not IsBrawlRound() then return end
    currentStage = net.ReadUInt(12)
    stageTotal = net.ReadUInt(12)
    kills = net.ReadUInt(16)
    currentWeapon = net.ReadString()
    isFinalStage = net.ReadBool()
    flash = 1
    surface.PlaySound("items/itempickup.wav")
end)

net.Receive("brawl_final", function()
    if not IsBrawlRound() then return end
    local ply = net.ReadEntity()
    local finalW = net.ReadString()
    vignette = false
    if IsValid(ply) and hg.RoundKills then hg.RoundKills.Final(ply:Nick(), finalW) end
    surface.PlaySound("buttons/button15.wav")
end)

net.Receive("brawl_end", function()
    -- no IsBrawlRound() check: by the time the results arrive (2s after the
    -- round ends) the next round may already be chosen, which dropped them
    local winner = net.ReadEntity()
    local count = net.ReadUInt(7)
    local list = {}
    for i = 1, count do
        list[i] = { name = net.ReadString(), kills = net.ReadUInt(16) }
    end
    if (net.BytesLeft and net.BytesLeft() or 0) > 0 then
        for i = 1, count do
            list[i].ply = net.ReadEntity()
            list[i].stage = net.ReadUInt(12)
        end
    end
    surface.PlaySound("buttons/button15.wav")
    if hg and hg.FracRoundEndBoard then hg.FracRoundEndBoard("brawl", winner, list) return end
    CreateEndPanel(winner, list)
end)

net.Receive("brawl_round_end", function()
    if IsValid(lastStageStation) then lastStageStation:Stop() lastStageStation = nil end
    sound.PlayFile("sound/brawlwin.mp3", "noplay", function(station)
        if IsValid(station) then
            station:SetVolume(1)
            station:EnableLooping(false)
            station:Play()
        else
            surface.PlaySound("brawlwin.mp3")
        end
    end)
end)

net.Receive("brawl_laststage_start", function()
    if not IsBrawlRound() then return end
    if IsValid(lastStageStation) then lastStageStation:Stop() lastStageStation = nil end
    sound.PlayFile("sound/laststage.mp3", "noplay", function(station)
        if IsValid(station) then
            station:SetVolume(1)
            station:EnableLooping(true)
            station:Play()
            lastStageStation = station
        end
    end)
end)

net.Receive("brawl_laststage_stop", function()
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

function MODE:HUDPaint()
    local rnd = CurrentRound and CurrentRound() or nil
    if not (rnd and rnd.name == "brawl") then return end
    if zb and zb.ROUND_STATE and zb.ROUND_STATE ~= 1 then return end
    flash = math.Approach(flash, 0, FrameTime() * 1.5)
    local hudY = ScrH() * 0.012 -- under the clock (hud/cl_frac_round_ui.lua)
    if roundSeconds > 0 then
        local roundStart = (zb and zb.ROUND_START) or 0
        local remain = math.max(0, roundStart + roundSeconds - CurTime())
        if remain <= 60 and not lastMinutePlayed then
            sound.PlayFile("sound/lastminute.mp3", "noplay", function(station)
                if IsValid(station) then
                    station:SetVolume(0.35)
                    station:EnableLooping(false)
                    station:Play()
                    minuteStation = station
                else
                    surface.PlaySound("lastminute.mp3")
                end
            end)
            lastMinutePlayed = true
        end
        -- (not over the round intro)
        if CurTime() > roundStart + 10 then
            hudY = hg.RoundTimer("Brawl", "Brawl", roundStart + roundSeconds, roundSeconds)
        end
    end
    -- (not over the round intro)
    if CurTime() < graceEnd and graceEnd > 0 and CurTime() > ((zb and zb.ROUND_START) or 0) + 10 then
        hg.ReadyCount("Prepare to brawl", graceEnd)
    end
    if currentStage and stageTotal and currentWeapon ~= nil and CurTime() > ((zb and zb.ROUND_START) or 0) + 10 then
        hudY = hg.StagePlate("brawl", { title = "Stage", stage = currentStage, total = stageTotal, y = hudY,
            weapon = hg.RoundKills and hg.RoundKills.WeaponName(currentWeapon) or currentWeapon, class = currentWeapon, kills = kills,
            next = currentStage >= stageTotal and "One kill with it wins" or currentStage == stageTotal - 1 and "The musket is next" or "A kill gets you another one" })
        if hg.RoundKills then hg.RoundKills.Draw(stageTotal, hudY) end
    end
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
    if IsValid(endPanel) then endPanel:Remove() end
    vignette = false
end

hook.Add("radialOptions", "brawl_disable_drop", function()
    local rnd = CurrentRound and CurrentRound()
    if not rnd or rnd.name ~= "brawl" then return end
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
hook.Add("Think", "brawl_client_mode_cleanup", function()
    if IsBrawlRound() then return end

    -- The results panel and stale HUD state must never survive into another
    -- mode. RoundInfoCalled normally handles the panel, but this also covers
    -- forced mode changes and missed network transitions.
    if IsValid(endPanel) then endPanel:Close() end
    if IsValid(lastStageStation) then
        lastStageStation:Stop()
        lastStageStation = nil
    end

    currentStage = 1
    stageTotal = 1
    kills = 0
    currentWeapon = ""
    isFinalStage = false
    roundSeconds = 0
    flash = 0
    vignette = false
    graceEnd = 0
    lastMinutePlayed = false
end)

print("[brawl] client HUD gated to live rounds v2 loaded")
