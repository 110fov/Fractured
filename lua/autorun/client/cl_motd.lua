-- Fractured MOTD: shown on join (after the appearance file exists), !motd reopens it.
-- Dark full-screen overlay, the FRACTURED logo, the slogan, then the text in the
-- menu serif. Lines ending in ":" are section headings. CONTINUE unlocks after a
-- short countdown.

if SERVER then return end

local MOTD = {
    Slogan = "As reality shatters around us",
    CloseDelay = 10,
    Text = [[
Welcome to Fractured!

INFORMATION:
This server is a recreation of meleecityv1
We are expanding on what meleecity was and will be
All credits for meleecity v1 go to Kazoo and Crow

NEW BINDS:
Kick = bind "key" "mightyfootengaged"  (the kick bind is different to regular zcity)
Alt+E on a ragdolled player to choke them

Join the discord!
https://discord.gg/XT4A8RMyJN

RULES:
1  Free speech
UNLESS you are making sexual remarks about / towards children,
if you make references to real life events. For example, naming yourself after a shooter,
pedophile, perpetrator of any other tragedy / act of terrorism other than this,
you can say whatever you want.
Ban length will depend on the severity of what has been said

2  Sprays
Just be careful what you spray
I feel like i dont need to explain this as it should be commons sense
ban length will depend on severity of the image

3  Targetting
Just dont target people in general
if you are clipped targetting the same person 4 times and its evident that you
are targetting you will be banned for just a day

4  Cheating
you will get banned. simple

5  Rdm
do whatever you want, karma deals with this
]],
}

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
    local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local function mk(name, size, weight)
        surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
    end
    mk("FracMOTD_Slogan", 22, 400)
    mk("FracMOTD_Head", 24, 500)
    mk("FracMOTD_Body", 21, 400)
    mk("FracMOTD_Button", 26, 400)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracMOTD_Fonts", Fonts)

local LOGO = Material("fractured/logo.png", "smooth mips")
local blur = Material("pp/blurscreen")

local GLYPHS = "!<>-_/[]{}=+*^?#$%&@ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
local function Scramble(text, prog)
    if prog >= 1 then return text end
    local shown = math.floor(#text * math.max(prog, 0))
    local out = {}
    for i = 1, #text do
        local c = text:sub(i, i)
        if i <= shown or c == " " then out[i] = c else local g = math.random(#GLYPHS) out[i] = GLYPHS:sub(g, g) end
    end
    return table.concat(out)
end

-- split the text into lines and mark headings / numbered rules
local function ParseLines()
    local lines = {}
    for line in string.gmatch(MOTD.Text .. "\n", "(.-)\n") do
        local trimmed = string.Trim(line)
        local kind = "body"
        if trimmed == "" then kind = "gap"
        elseif string.EndsWith(trimmed, ":") then kind = "head"
        elseif string.match(trimmed, "^%d+%s") then kind = "rule" end
        lines[#lines + 1] = { text = trimmed, kind = kind }
    end
    return lines
end

local PANEL = {}

function PANEL:Init()
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:MakePopup()
    self.Open = RealTime()
    self.Lines = ParseLines()
    self.Scroll, self.ScrollTarget = 0, 0
    self:SetAlpha(0)
    self:AlphaTo(255, 0.3, 0)

    local motd = self
    local btn = vgui.Create("DButton", self)
    btn:SetText("")
    btn:SetSize(U(320), U(56))
    btn:SetPos(ScrW() / 2 - U(160), ScrH() - U(110))
    btn.hov = 0
    btn.Think = function(s) s.hov = LerpFT(0.2, s.hov, (s:IsHovered() and motd:CanClose()) and 1 or 0) end
    btn.Paint = function(s, w, h)
        local left = math.ceil(MOTD.CloseDelay - (RealTime() - motd.Open))
        local txt = left > 0 and ("CONTINUE IN " .. left) or "CONTINUE"
        local v = left > 0 and 110 or Lerp(s.hov, 190, 250)
        draw.SimpleText(txt, "FracMOTD_Button", w / 2, h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        local lw = U(80) + U(120) * s.hov
        surface.SetDrawColor(v, v, v, 150)
        surface.DrawRect(w / 2 - lw / 2, h / 2 + U(20), lw, 1)
        return true
    end
    btn.DoClick = function() if motd:CanClose() then motd:Close() end end
end

function PANEL:CanClose() return RealTime() - self.Open >= MOTD.CloseDelay end

function PANEL:Close()
    if self.Closing then return end
    self.Closing = true
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:AlphaTo(0, 0.4, 0, function() if IsValid(self) then self:Remove() end end)
end

function PANEL:OnMouseWheeled(delta)
    self.ScrollTarget = math.Clamp(self.ScrollTarget - delta * U(60), 0, self.MaxScroll or 0)
    return true
end

function PANEL:OnKeyCodePressed(key)
    if (key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_SPACE) and self:CanClose() then self:Close() end
end

function PANEL:Paint(w, h)
    -- blurred, darkened game behind
    surface.SetMaterial(blur)
    surface.SetDrawColor(255, 255, 255)
    for i = 1, 3 do
        blur:SetFloat("$blur", i * 2)
        blur:Recompute()
        render.UpdateScreenEffectTexture()
        surface.DrawTexturedRect(0, 0, w, h)
    end
    draw.NoTexture()
    surface.SetDrawColor(0, 0, 0, 225)
    surface.DrawRect(0, 0, w, h)

    local age = RealTime() - self.Open
    local cx = w / 2

    -- logo + slogan
    if not LOGO:IsError() then
        local lw = math.min(U(720), w * 0.5)
        local lh = lw / 4
        local a = math.Clamp(age / 0.6, 0, 1)
        surface.SetMaterial(LOGO)
        surface.SetDrawColor(255, 255, 255, 255 * a)
        surface.DrawTexturedRect(cx - lw / 2, U(40) + (1 - a) * U(20), lw, lh)
        draw.NoTexture()
    end
    draw.SimpleText(Scramble(MOTD.Slogan, (age - 0.3) / 0.8), "FracMOTD_Slogan", cx, U(232), Color(170, 170, 170, 255 * math.Clamp(age / 0.5, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local lineW = U(820) * (1 - (1 - math.Clamp((age - 0.4) / 0.8, 0, 1)) ^ 3)
    surface.SetDrawColor(220, 220, 220, 60)
    surface.DrawRect(cx - lineW / 2, U(262), lineW, 1)

    -- text column
    local top, bottom = U(290), h - U(130)
    local colW = math.min(U(900), w * 0.7)
    local x = cx - colW / 2
    self.Scroll = Lerp(FrameTime() * 12, self.Scroll, self.ScrollTarget)

    local sx, sy = self:LocalToScreen(0, top)
    render.SetScissorRect(sx, sy, sx + w, sy + (bottom - top), true)
    local y = top + U(10) - self.Scroll
    for i, l in ipairs(self.Lines) do
        local la = math.Clamp((age - 0.5 - i * 0.025) / 0.4, 0, 1)
        if l.kind == "gap" then
            y = y + U(14)
        elseif l.kind == "head" then
            y = y + U(6)
            draw.SimpleText(l.text, "FracMOTD_Head", x, y, Color(240, 240, 240, 255 * la), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            surface.SetDrawColor(220, 220, 220, 50 * la)
            surface.DrawRect(x, y + U(32), colW, 1)
            y = y + U(42)
        elseif l.kind == "rule" then
            draw.SimpleText(l.text, "FracMOTD_Head", x, y, Color(225, 225, 225, 255 * la), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            y = y + U(32)
        else
            draw.SimpleText(l.text, "FracMOTD_Body", x + (i > 1 and U(2) or 0), y, Color(175, 175, 175, 255 * la), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            y = y + U(28)
        end
    end
    render.SetScissorRect(0, 0, 0, 0, false)
    local total = (y + self.Scroll) - top
    self.MaxScroll = math.max(0, total - (bottom - top) + U(20))

    -- soft fades at the top and bottom of the scrolling text
    for k = 0, 9 do
        local a = 225 * (1 - k / 10)
        surface.SetDrawColor(0, 0, 0, a * 0.6)
        surface.DrawRect(0, top + k * U(3), w, U(3))
        surface.DrawRect(0, bottom - (k + 1) * U(3), w, U(3))
    end

    if self.MaxScroll > 0 and self.ScrollTarget < self.MaxScroll - 2 then
        draw.SimpleText("SCROLL", "FracMOTD_Body", cx, bottom + U(6), Color(140, 140, 140, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    end
end

vgui.Register("MCityMOTD", PANEL, "EditablePanel")

local function OpenMOTD()
    if IsValid(MCityMOTDFrame) then MCityMOTDFrame:Remove() end
    MCityMOTDFrame = vgui.Create("MCityMOTD")
end

-- Open MOTD when player joins (once the appearance file exists)
hook.Add("InitPostEntity", "OpenMCityMOTD", function()
    if not file.Exists("mcity/appearance.json", "DATA") then
        timer.Create("MCityMOTD_WaitForAppearance", 1, 0, function()
            if file.Exists("mcity/appearance.json", "DATA") then
                timer.Remove("MCityMOTD_WaitForAppearance")
                OpenMOTD()
            end
        end)
    else
        OpenMOTD()
    end
end)

concommand.Add("mcity_motd_test", OpenMOTD)

local function OpenMOTDCommand(ply, text)
    if ply ~= LocalPlayer() then return end
    if string.lower(string.Trim(text)) == "!motd" then
        OpenMOTD()
        return true
    end
end

hook.Add("OnPlayerChat", "MCityMOTDChatCommand", function(ply, text)
    return OpenMOTDCommand(ply, text)
end)

hook.Add("HG_OnPlayerCommand", "MCityMOTDHGCommand", function(ply, textTable)
    if not textTable or not textTable[1] then return end
    return OpenMOTDCommand(ply, textTable[1])
end)
