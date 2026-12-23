local MODE = MODE
MODE.name = "midnight_horrors"

local function screen_scale_2(num)
    return ScreenScale(num) / (ScrW() / ScrH())
end

local startTime = 0
local prepLen = 20
local killerNames = {}
local spawnPos = nil
local roundEndTime = 0
local StartTime = 0
local fade = 0
local hudFade = 0
local NextNearShake = 0
local orange = Color(255,115,0)
local grad = hg.GradMat("vgui/gradient-d")
local mhVariantName = nil
local TazeStart = 0
local TazeEnd = 0
local TazeAmp = 0.8

surface.CreateFont("MH_UI_Big", {
    font = "Bahnschrift",
    size = screen_scale_2(20),
    weight = 600,
    antialias = true
})

surface.CreateFont("MH_UI_Med", {
    font = "Bahnschrift",
    size = screen_scale_2(12),
    weight = 500,
    antialias = true
})

surface.CreateFont("ZB_HomicideMediumLarge", {
    font = "Bahnschrift",
    size = ScreenScale(25),
    weight = 400,
    antialias = true
})

surface.CreateFont("ZB_HomicideMedium", {
    font = "Bahnschrift",
    size = ScreenScale(15),
    weight = 400,
    antialias = true
})
net.Receive("mh_start", function()
    startTime = net.ReadFloat()
    prepLen = net.ReadFloat()
    spawnPos = net.ReadVector()
    roundEndTime = net.ReadFloat()
    killerNames = {}
    StartTime = CurTime()
    MODE.DynamicFadeScreenEndTime = CurTime() + (MODE.DefaultRoundStartTime or 6)
    surface.PlaySound("infiltration_round.wav")
end)

net.Receive("mh_killer_ann", function()
    local name = net.ReadString()
    local cls = net.ReadString()
    if name and name ~= "" then
        table.insert(killerNames, name)
        chat.AddText(Color(255,255,255), "A killer has arrived: ", Color(190,0,0), name)
        surface.PlaySound("ambient/alarms/warningbell1.wav")
    end
end)

net.Receive("mh_round_end", function()
    local killerDown = net.ReadBool()
    local survivors = net.ReadUInt(16)
    local kname = net.ReadString()
    local msg = killerDown and "survivors win!" or (survivors <= 0 and "KILLER won" or "round over")
    chat.AddText(Color(255,255,255), msg)
end)

local variantPretty = {
    ["standard"] = "Standard",
    ["double_trouble"] = "Double Trouble",
    ["bloodbath"] = "Bloodbath",
    ["blackout"] = "Blackout"
}
net.Receive("mh_variant", function()
    local v = net.ReadString()
    mhVariantName = variantPretty[v] or v
end)

local blackout = false
net.Receive("mh_blackout", function()
    blackout = net.ReadBool()
end)

net.Receive("mh_taze_warn", function()
    local dur = net.ReadFloat()
    local amp = net.ReadFloat()
    TazeStart = CurTime()
    TazeEnd = CurTime() + (dur or 0.6)
    TazeAmp = math.Clamp(amp or 0.8, 0, 1)
    surface.PlaySound("ambient/energy/zap1.wav")
    local lp = LocalPlayer()
    if IsValid(lp) then
        lp:ViewPunch(Angle(math.Rand(-0.2, 0.2) * TazeAmp, math.Rand(-0.35, 0.35) * TazeAmp, 0))
    end
end)

function MODE:RenderScreenspaceEffects()
    local fade_end_time = MODE.DynamicFadeScreenEndTime or 0
    local time_diff = fade_end_time - CurTime()
    if time_diff > 0 then
        zb.RemoveFade()
        local f = math.min(time_diff / (MODE.FadeScreenTime or 1.5), 1)
        surface.SetDrawColor(0, 0, 0, 255 * f)
        surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
    end
    local t = TazeEnd - CurTime()
    if t > 0 then
        local d = math.max(TazeEnd - TazeStart, 0.01)
        local k = math.Clamp(t / d, 0, 1)
        local pulse = 0.5 + 0.5 * math.abs(math.sin(RealTime() * 18))
        local alpha = math.floor(140 * k * TazeAmp * pulse)
        surface.SetDrawColor(60, 140, 255, alpha)
        surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
    end
end

hook.Add("SetupWorldFog", "mh_blackout_worldfog", function()
    if not blackout then return end
    render.FogMode(MATERIAL_FOG_LINEAR)
    render.FogColor(20, 20, 22)
    render.FogStart(0)
    render.FogEnd(450)
    return true
end)

hook.Add("SetupSkyboxFog", "mh_blackout_skyfog", function(scale)
    if not blackout then return end
    render.FogMode(MATERIAL_FOG_LINEAR)
    render.FogColor(20, 20, 22)
    render.FogStart(0 * scale)
    render.FogEnd(450 * scale)
    return true
end)

function MODE:HUDPaint()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    if lp:Team() == TEAM_SPECTATOR then return end
    local sw, sh = ScrW(), ScrH()
    local now = CurTime()
    local introDone = (StartTime > 0 and (StartTime + 6) <= now)
    hudFade = Lerp(FrameTime()*2, hudFade, introDone and 1 or 0)
    do
        local nearest = math.huge
        if MODE.Killers then
            for _, info in ipairs(MODE.Killers) do
                local cls = info.class
                if cls and cls ~= "" then
                    for _, ent in ipairs(ents.FindByClass(cls)) do
                        if IsValid(ent) then
                            local d2 = lp:GetPos():DistToSqr(ent:GetPos())
                            if d2 < nearest then nearest = d2 end
                        end
                    end
                end
            end
        end
        if nearest ~= math.huge then
            local dist = math.sqrt(nearest)
            local radius = 520
            if dist < radius and now >= NextNearShake then
                local t = 1 - (dist / radius)
                local amp = math.max(0, math.min(1, t))
                NextNearShake = now + 0.03
                lp:ViewPunch(Angle(math.Rand(-0.35, 0.35) * amp, math.Rand(-0.6, 0.6) * amp, 0))
            end
        end
    end
    if roundEndTime > 0 and hudFade > 0 then
        local left = math.max(0, math.ceil(roundEndTime - now))
        local bw, bh = 260, 70
        local x, y = sw * 0.5 - bw/2, sh * 0.08 - bh/2
        surface.SetDrawColor(0,0,0, math.floor(200 * hudFade))
        surface.DrawRect(x, y, bw, bh)
        surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(220 * hudFade))
        surface.DrawOutlinedRect(x, y, bw, bh, 2)
        surface.SetMaterial(grad)
        surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(38 * hudFade))
        surface.DrawTexturedRect(x, y + bh - 22, bw, 22)
        draw.SimpleText("TIME LEFT", "MH_UI_Med", x + bw/2, y + 18, Color(orange.r, orange.g, orange.b, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(left.."s", "MH_UI_Big", x + bw/2, y + bh - 24, Color(255,255,255, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        if mhVariantName and mhVariantName ~= "" then
            local bw2, bh2 = 340, 70
            local spacing = 12
            local x2 = math.min(x + bw + spacing, sw - 40 - bw2)
            local y2 = y + (bh - bh2) * 0.5
            surface.SetDrawColor(0,0,0, math.floor(200 * hudFade))
            surface.DrawRect(x2, y2, bw2, bh2)
            surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(220 * hudFade))
            surface.DrawOutlinedRect(x2, y2, bw2, bh2, 2)
            surface.SetMaterial(grad)
            surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(38 * hudFade))
            surface.DrawTexturedRect(x2, y2 + bh2 - 22, bw2, 22)
            draw.SimpleText("MODE", "MH_UI_Med", x2 + bw2/2, y2 + 18, Color(orange.r, orange.g, orange.b, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(mhVariantName, "MH_UI_Big", x2 + bw2/2, y2 + bh2 - 24, Color(255,255,255, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
    if StartTime > 0 and (StartTime + 12) > now then
        fade = Lerp(FrameTime()*1, fade, math.Clamp(StartTime + 5 - now, -2, 2))
        local colorRole = Color(0,120,190, 255 * fade)
        zb.RemoveFade()
        draw.SimpleText("Midnight Horrors", "ZB_HomicideMediumLarge", sw * 0.5, sh * 0.1, Color(0,162,255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("You are a Survivor", "ZB_HomicideMediumLarge", sw * 0.5, sh * 0.5, colorRole, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        local ColorObj = Color(0,120,190, 255 * fade)
        draw.SimpleText("Survive. A killer will arrive soon.", "ZB_HomicideMedium", sw * 0.5, sh * 0.9, ColorObj, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    if startTime > 0 and now < startTime and hudFade > 0 then
        local remain = math.max(0, startTime - now)
        local secs = math.ceil(remain)
        if spawnPos then
            local s = spawnPos:ToScreen()
            local bw, bh = 240, 80
            local sx, sy = sw * 0.5, sh * 0.15
            if s and s.visible then
                sx = math.Clamp(s.x, 40, sw - 40)
                sy = math.Clamp(s.y, 40, sh - 40)
            end
            local x, y = sx - bw/2, sy - bh/2
            surface.SetDrawColor(0,0,0, math.floor(200 * hudFade))
            surface.DrawRect(x, y, bw, bh)
            surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(220 * hudFade))
            surface.DrawOutlinedRect(x, y, bw, bh, 2)
            surface.SetMaterial(grad)
            surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(38 * hudFade))
            surface.DrawTexturedRect(x, y + bh - 22, bw, 22)
            draw.SimpleText("KILLER ARRIVING", "MH_UI_Med", sx, y + 18, Color(orange.r, orange.g, orange.b, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(secs.."s", "MH_UI_Big", sx, y + bh - 24, Color(255,255,255, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    else
        if (#killerNames > 0) and hudFade > 0 then
            local bw, bh = 300, 70
            local x, y = sw * 0.5 - bw/2, sh * 0.16 - bh/2
            surface.SetDrawColor(0,0,0, math.floor(200 * hudFade))
            surface.DrawRect(x, y, bw, bh)
            surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(220 * hudFade))
            surface.DrawOutlinedRect(x, y, bw, bh, 2)
            surface.SetMaterial(grad)
            surface.SetDrawColor(orange.r, orange.g, orange.b, math.floor(38 * hudFade))
            surface.DrawTexturedRect(x, y + bh - 22, bw, 22)
            draw.SimpleText((#killerNames > 1) and "KILLERS" or "KILLER", "MH_UI_Med", x + bw/2, y + 18, Color(orange.r, orange.g, orange.b, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            local joined = table.concat(killerNames, ", ")
            draw.SimpleText(joined, "MH_UI_Big", x + bw/2, y + bh - 24, Color(255,255,255, math.floor(255 * hudFade)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end

local mhEndMenu
local function CreateEndMenuMH(killerDown, survivors, kname)
    if IsValid(mhEndMenu) then mhEndMenu:Remove() mhEndMenu = nil end
    mhEndMenu = vgui.Create("ZFrame")
    local sizeX,sizeY = ScrW() / 2.8 ,ScrH() / 1.8
    local posX,posY = ScrW() / 2 - sizeX / 2,ScrH() / 2 - sizeY / 2
    mhEndMenu:SetPos(posX,posY)
    mhEndMenu:SetSize(sizeX,sizeY)
    mhEndMenu:MakePopup()
    mhEndMenu:SetKeyboardInputEnabled(false)
    mhEndMenu:ShowCloseButton(false)
    local closebutton = vgui.Create("DButton",mhEndMenu)
    closebutton:SetPos(5,5)
    closebutton:SetSize(ScrW() / 20,ScrH() / 30)
    closebutton:SetText("")
    function closebutton:DoClick()
        if IsValid(mhEndMenu) then mhEndMenu:Close() mhEndMenu = nil end
    end
    function closebutton:Paint(w,h)
        surface.SetDrawColor(122,122,122,255)
        surface.DrawOutlinedRect(0,0,w,h,2)
        surface.SetFont("MH_UI_Med")
        surface.SetTextColor(255,255,255,255)
        local lx, ly = surface.GetTextSize("Close")
        surface.SetTextPos(lx - lx/1.1, 4)
        surface.DrawText("Close")
    end
    function mhEndMenu:PaintOver(w,h)
        surface.SetFont("MH_UI_Big")
        surface.SetTextColor(255,255,255,255)
        local title = killerDown and "survivors win!" or (survivors <= 0 and "KILLER won" or "round over")
        local lx = select(1, surface.GetTextSize(title))
        surface.SetTextPos(w / 2 - lx/2, 20)
        surface.DrawText(title)
        local info = "Killer: " .. (kname ~= "" and kname or "Unknown")
        surface.SetFont("MH_UI_Med")
        local lxi = select(1, surface.GetTextSize(info))
        surface.SetTextPos(w / 2 - lxi/2, 70)
        surface.DrawText(info)
        local surv = "Survivors alive: " .. tostring(survivors)
        local lxs = select(1, surface.GetTextSize(surv))
        surface.SetTextPos(w / 2 - lxs/2, 110)
        surface.DrawText(surv)
    end
end

net.Receive("mh_round_end", function()
    local killerDown = net.ReadBool()
    local survivors = net.ReadUInt(16)
    local kname = net.ReadString()
    CreateEndMenuMH(killerDown, survivors, kname)
end)
