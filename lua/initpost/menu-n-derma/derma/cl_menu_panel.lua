-- Fractured pause / main menu.
--
-- Black and white like the settings menu, but over a see-through dark tint so the
-- game stays visible. The FRACTURED logo is drawn in code (no image): heavy slanted
-- lettering split into shards that assemble on open and drift apart a little when
-- the cursor is near. Borrows the settings menu's drawing helpers (UI.Draw), text
-- decode effect and music manager (UI.Music) at runtime, so load order between the
-- two files doesn't matter.
--
-- Menu options are listed top to bottom in `Selects`:
--   Title        text on the button
--   Func         function(menu, panel) run on click
--   Panel        true = opens inside the menu (the column slides left to make room)
--   Track        music track name from UI.Music.Tracks (defaults to the lowercased title,
--                e.g. "loadout"); if no such track exists the current music keeps playing
--   GamemodeOnly only shown when running the zcity gamemode
--   FullScreen   with Panel: opens as its own screen over the whole menu instead of beside it
--   Roles        extra choices that slide out beside the button on hover

DISCORD_URL = "https://discord.gg/XT4A8RMyJN" -- the Fractured server

local Selects = {
    { Title = "Return", Func = function(menu)
        if hg.FracReturnCrack then hg.FracReturnCrack() end
        menu:Close()
        local lib = hg.settingsUI
        if lib and lib.Music and lib.Music.ResetAll then lib.Music.ResetAll() end
    end },
    { Title = "Appearance", Func = function(menu)
        -- its own menu, like Loadout
        if hg.OpenAppearanceMenu then
            menu:Close()
            hg.OpenAppearanceMenu({ fromPause = true })
            return
        end
        menu:OpenSub({ Title = "Appearance", Panel = true, Func = function(_, p) hg.CreateApperanceMenu(p) end })
    end },
    { Title = "Settings", Func = function(menu, pp)
        -- full-screen menu (cl_settings_menu.lua); "hg_settings_legacy 1" brings back the old panel
        local legacy = GetConVar("hg_settings_legacy")
        if hg.OpenSettingsMenu and not (legacy and legacy:GetBool()) then
            menu:Close()
            hg.OpenSettingsMenu({ fromPause = true })
            return
        end
        menu:OpenSub({ Title = "Settings", Panel = true, Func = function(_, p) hg.DrawSettings(p) end })
    end },
    { Title = "Achievements", Panel = true, Func = function(menu, pp) hg.DrawAchievmentsMenu(pp) end },
    { Title = "Player Stats", Panel = true, Func = function(menu, pp)
        if hg.DrawPlayerStats then hg.DrawPlayerStats(pp) else menu:Close() RunConsoleCommand("hg_xp") end
    end },
    { Title = "Discoveries", Func = function(menu)
        menu:Close()
        if hg.OpenDiscoveriesMenu then hg.OpenDiscoveriesMenu({ fromPause = true }) end
    end },
    { Title = "Skills", Func = function(menu)
        menu:Close()
        if hg.OpenSkillsMenu then hg.OpenSkillsMenu({ fromPause = true }) end
    end },
    { Title = "Loadout", Func = function(menu)
        -- its own menu, like Settings: the pause menu closes and comes back on Return
        if hg.OpenLoadoutMenu then
            menu:Close()
            hg.OpenLoadoutMenu({ fromPause = true })
            return
        end
        menu:OpenSub({ Title = "Loadout", Panel = true, Func = function(_, p) if hg.DrawLoadoutMenu then hg.DrawLoadoutMenu(p) end end })
    end },
    { Title = "Credits", Func = function(menu)
        menu:Close()
        if hg.OpenCreditsMenu then hg.OpenCreditsMenu({ fromPause = true }) end
    end },
    { Title = "Discord", Func = function(menu)
        menu:Close()
        if hg.OpenDiscordMenu then hg.OpenDiscordMenu({ fromPause = true }) else gui.OpenURL(DISCORD_URL) end
    end },
    { Title = "Main Menu", Func = function(menu)
        if menu.Leave then menu:Leave() else gui.ActivateGameUI() menu:Close() end
    end },
    { Title = "Disconnect", Func = function(menu, _, btn)
        -- the whole menu blows apart first (PANEL:Explode), then we leave
        if menu and menu.Explode then menu:Explode(btn) else RunConsoleCommand("disconnect") end
    end },
}

local splasheh = {
    'LIKE HOMICIDED',
    'PLUV PLUV PLUVISKI',
    'LULU IS NOT DEAD | !PLUV',
    'THE TRAITOR WAS KILLED',
    'NAB HOMICIDE SERVER',
    'ALSO TRY MODDED HOMICIDE 2',
    'HOP ON Z-CITY',
    'JOHN Z-CITY',
    ':pluvrare:',
    'SAW51 IS REAL',
    'MORE SMALLTOWN',
    'MORE CLUE2022',
    'BACKROOMS == CLUE',
    'HELL IS NEAR',
    'I WISH YOU GOOD HEALTH, JASON STATHAM'
}

---------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------

local function SX(px) return math.Round(px * ScrW() / 1920) end
local function SY(px) return math.Round(px * ScrH() / 1080) end

local function CreateFonts()
    local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local function mk(name, size, weight)
        surface.CreateFont(name, { font = face, size = math.max(10, SY(size)), weight = weight, antialias = true, extended = true })
    end
    mk("FracMM_Button", 40, 500)
    mk("FracMM_Role",   27, 500)
    mk("FracMM_Splash", 20, 400)
    mk("FracMM_Slogan", 17, 500)
    mk("FracMM_Credits", 16, 400)
    mk("FracMM_Logo",   80, 700)
    mk("FracMM_Arrow",  44, 400)
end
CreateFonts()
hook.Add("OnScreenSizeChanged", "FracMainMenu_Fonts", CreateFonts)

local Pluv = Material("pluv/pluvkid.jpg")

local col_splash = Color(200, 200, 200, 110)
local col_credits = Color(200, 200, 200, 70)

local function SpacedWidth(text, font, spacing)
    surface.SetFont(font)
    local w, n = 0, 0
    for _, code in utf8.codes(text) do
        w = w + surface.GetTextSize(utf8.char(code))
        n = n + 1
    end
    return w + spacing * math.max(0, n - 1)
end

local function Lib() return hg.settingsUI end -- settings menu file provides the shared helpers

local function PlayMusic(name)
    local lib = Lib()
    if lib and lib.Music then lib.Music.Play(name) end
end

local function StopMusic()
    local lib = Lib()
    if lib and lib.Music then lib.Music.Stop() end
end

local function TrackFor(opt)
    return opt.Track or string.Replace(string.lower(opt.Title), " ", "_")
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------

local PANEL = {}

function PANEL:Init()
    local w, h = ScrW(), ScrH()
    self:SetPos(0, 0)
    self:SetSize(w, h)
    self:SetAlpha(0)
    self:AlphaTo(255, 0.15, 0)

    local lib = Lib()
    local D = lib and lib.Draw

    self.OpenTime = RealTime()
    self:BuildLogo()
    -- dust exactly like the settings menu (same code), lines replaced by ones creeping in from the sides
    self:BuildBackground()

    local mapname = game.GetMap()
    local prefix = string.find(mapname, "_")
    if prefix then mapname = string.sub(mapname, prefix + 1) end
    self.Splash = "As reality shatters around us" -- Fractured's slogan
    self.SplashSc = lib and lib.NewScramble(self.Splash)
    if self.SplashSc then lib.StartScramble(self.SplashSc, 0.25, 0.8) end

    if hg.PluvTown and hg.PluvTown.Active then
        self.SelectedPluv = table.Random(hg.PluvTown.PluvMats)
    end

    -- layout
    self.side = 0                     -- 0 = centred, 1 = slid left for a sub-panel
    self.colW = SX(600)
    self.colLeftX = SX(40)
    self.colTop = math.Round(h * 0.285)
    self.logoY = math.Round(h * 0.17)  -- logo centre

    local menu = self
    local col = vgui.Create("DPanel", self)
    col:SetSize(self.colW, h - self.colTop - SY(80))
    col:SetPos(math.Round((w - self.colW) / 2), self.colTop)
    col.Paint = function() end
    self.Col = col

    -- every option shows in every gamemode (sandbox included); buttons shrink a
    -- little if there are too many to fit
    self.btnH = math.min(SY(60), math.floor(col:GetTall() / math.max(#Selects, 1)))
    self.Buttons = {}
    local i = 0
    for _, opt in ipairs(Selects) do
        i = i + 1
        self:AddButton(col, opt, i)
    end

    PlayMusic("main")
end

function PANEL:AddButton(parent, opt, index)
    local lib = Lib()
    local D = lib and lib.Draw
    local menu = self

    local btn = vgui.Create("DButton", parent)
    btn:SetText("")
    btn:Dock(TOP)
    btn:SetTall(menu.btnH or SY(60))
    btn.opt = opt
    btn.hov = 0
    btn.sc = lib and lib.NewScramble(opt.Title)
    if btn.sc then lib.StartScramble(btn.sc, 0.1 + index * 0.05, 0.45) end
    btn:SetAlpha(0)
    btn:AlphaTo(255, 0.25, 0.08 + index * 0.05)
    self.Buttons[#self.Buttons + 1] = btn

    -- only the text itself (plus a little margin) is clickable
    function btn:IsTextHovered()
        if self:IsChildHovered() then return true end
        if not self:IsHovered() then return false end
        local mx = self:CursorPos()
        return math.abs(mx - self:GetWide() / 2) <= (self.tw or 0) / 2 + SX(18)
    end

    function btn:Paint(w, h)
        local hovered = self:IsTextHovered()
        if hovered and not self.wasHovered then surface.PlaySound("ui/buttonrollover.wav") end
        self.wasHovered = hovered

        local active = menu.Current == opt
        self.hov = D and D.Approach(self.hov, (hovered or active) and 1 or 0, 10) or ((hovered or active) and 1 or 0)
        local k = D and D.EaseOut(self.hov) or self.hov

        local text = (self.sc and lib.ScrambleText(self.sc)) or opt.Title
        local spacing = SX(5) * k
        local tw = SpacedWidth(text, "FracMM_Button", spacing)
        self.tw = tw
        local c = Lerp(k, 200, 255)
        local x = w / 2 - tw / 2

        if D then
            local _, th = D.DrawSpaced(text, "FracMM_Button", x, h / 2, spacing, Color(c, c, c))
            if self.hov > 0.01 then
                -- thin rules reach out from both sides of the word, fading at their tips
                local gap, len = SX(18), SX(70) * k
                local ly = math.Round(h / 2)
                local segs = 8
                for s = 0, segs - 1 do
                    local a = 200 * k * (1 - s / segs)
                    local s0, s1 = len * s / segs, len * (s + 1) / segs
                    surface.SetDrawColor(245, 245, 245, a)
                    surface.DrawRect(math.Round(x - gap - s1), ly, math.max(1, math.Round(s1 - s0)), 1)
                    surface.DrawRect(math.Round(x + tw + gap + s0), ly, math.max(1, math.Round(s1 - s0)), 1)
                end
                -- small tick where each rule meets the word
                surface.SetDrawColor(245, 245, 245, 230 * k)
                surface.DrawRect(math.Round(x - gap), ly - SY(3), 1, SY(7))
                surface.DrawRect(math.Round(x + tw + gap), ly - SY(3), 1, SY(7))
                -- wavy underline grows out from the middle
                local half = (tw / 2 + SX(16)) * k
                D.DrawWave(math.Round(w / 2 - half), w / 2 + half, math.Round(h / 2 + th / 2 + SY(1)),
                    Color(245, 245, 245, 255 * math.min(1, self.hov * 1.5)), RealTime() * 3)
            end
        else
            draw.SimpleText(text, "FracMM_Button", w / 2, h / 2, Color(c, c, c), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    function btn:DoClick()
        if not self:IsTextHovered() then return end
        surface.PlaySound("ui/buttonclick.wav")
        if self.sc then lib.StartScramble(self.sc, 0, 0.3) end
        menu:Select(opt, self)
    end

    -- extra choices (opt.Roles) slide out to the right on hover
    if opt.Roles then
        btn.roleK = 0
        btn.roles = {}
        for r, role in ipairs(opt.Roles) do
            local rb = vgui.Create("DButton", btn)
            rb:SetText("")
            rb.hov = 0
            surface.SetFont("FracMM_Role")
            local rw, rh = surface.GetTextSize(role.Title)
            rb:SetSize(rw + SX(12), btn:GetTall())
            function rb:Paint(pw, ph)
                self.hov = D and D.Approach(self.hov, self:IsHovered() and 1 or 0, 12) or 0
                local c = 190 + 65 * self.hov
                draw.SimpleText(role.Title, "FracMM_Role", pw / 2, ph / 2, Color(c, c, c), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                surface.SetDrawColor(255, 255, 255, 200 * self.hov)
                surface.DrawRect(SX(6), math.Round(ph / 2 + rh / 2), math.Round((pw - SX(12)) * self.hov), 1)
            end
            function rb:DoClick()
                surface.PlaySound("ui/buttonclick.wav")
                menu:Close()
                hg.SelectPlayerRole(nil, role.Role)
            end
            btn.roles[r] = rb
        end

        function btn:Think()
            self.roleK = D and D.Approach(self.roleK, self:IsTextHovered() and 1 or 0, 10) or 0
            local x = self:GetWide() / 2 + (self.tw or 0) / 2 + SX(20) + SX(18) * self.roleK
            for _, rb in ipairs(self.roles) do
                rb:SetPos(math.Round(x), 0)
                rb:SetAlpha(255 * self.roleK)
                rb:SetMouseInputEnabled(self.roleK > 0.3)
                x = x + rb:GetWide() + SX(6)
            end
        end
    end

    return btn
end

-- what a click on a menu option does
function PANEL:Select(opt, btn)
    if self.Exploding or self.Leaving then return end
    if opt.Panel then
        self:OpenSub(opt)
    else
        opt.Func(self, nil, btn)
    end
end

-- opens an option inside the menu (or closes it if it's already open)
function PANEL:OpenSub(opt)
    if self.Current and self.Current.Title == opt.Title then
        self:CloseSub()
        return
    end
    self:CloseSub(true)

    local pp = vgui.Create("DPanel", self)
    if opt.FullScreen then
        -- its own screen: covers everything and hides the menu column until closed
        pp:SetPos(0, 0)
        pp:SetSize(ScrW(), ScrH())
        pp:MoveToFront()
        if IsValid(self.Col) then self.Col:SetVisible(false) end
    else
        local leftArea = ScreenScale(1) + ScreenScale(190) -- where the old menu put these panels
        pp:SetPos(leftArea, 0)
        pp:SetSize(ScrW() - ScreenScale(190), ScrH())
    end
    pp.Paint = function() end
    self.Sub = pp
    self.Current = opt

    opt.Func(self, pp)
    PlayMusic(TrackFor(opt))
end

function PANEL:CloseSub(switching)
    if IsValid(self.Sub) then
        local old = self.Sub
        old:SetMouseInputEnabled(false)
        old:AlphaTo(0, 0.2, 0, function() if IsValid(old) then old:Remove() end end)
    end
    self.Sub = nil
    self.Current = nil
    if IsValid(self.Col) then self.Col:SetVisible(true) end
    if not switching then PlayMusic("main") end
end

-- called by full-screen sub-screens (the loadout's RETURN button) once they close themselves
function PANEL:ResetCurrentPanel()
    self.Sub = nil
    self.Current = nil
    if IsValid(self.Col) then self.Col:SetVisible(true) end
    PlayMusic("main")
end

function PANEL:Think()
    -- settings menu physics: lines bend away from the cursor, dust wanders
    local BG = Lib() and Lib().BackgroundPanel
    if BG and self.Decor then BG.Think(self) end

    -- column (and logo) slide left while a sub-panel is open
    local D = Lib() and Lib().Draw
    local target = (self.Current and not self.Current.FullScreen) and 1 or 0
    self.side = D and D.Approach(self.side, target, 8) or target
    local k = D and D.EaseOut(self.side) or self.side
    local centreX = (ScrW() - self.colW) / 2
    local x = math.Round(Lerp(k, centreX, self.colLeftX))
    if IsValid(self.Col) and self.Col:GetX() ~= x then self.Col:SetX(x) end

end

---------------------------------------------------------------------------
-- Logo: materials/fractured/logo.png (in the "fractured content" addon).
-- Falls back to plain text if missing.
---------------------------------------------------------------------------

local LOGO_PATH = "fractured/logo.png"
local LOGO_W, LOGO_H = 2048, 512 -- the image's pixel size (keep it power-of-two so GMod doesn't resample it)
local LogoMat

function PANEL:BuildLogo()
    LogoMat = Material(LOGO_PATH, "smooth mips")
    if LogoMat:IsError() then
        surface.SetFont("FracMM_Logo")
        self.logoTW, self.logoTH = surface.GetTextSize("FRACTURED")
        self.logoText = true
    else
        -- the engine can report resampled sizes, so the real proportions are fixed here
        self.logoTW, self.logoTH = LOGO_W, LOGO_H
        self.logoText = false
    end
end

-- draws the logo centred on (cx, cy), `lw` wide, fading/dropping in on open
function PANEL:DrawLogo(cx, cy, lw, age)
    local D = Lib() and Lib().Draw
    local p = D and D.EaseOut(age / 0.7) or 1
    local a = 255 * p
    local drop = (1 - p) * SY(16)
    if self.logoText then
        draw.SimpleText("FRACTURED", "FracMM_Logo", cx, cy - drop, Color(236, 236, 236, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end
    local lh = lw * self.logoTH / self.logoTW
    render.PushFilterMag(TEXFILTER.ANISOTROPIC)
    render.PushFilterMin(TEXFILTER.ANISOTROPIC)
    surface.SetMaterial(LogoMat)
    local x0, y0 = math.Round(cx - lw / 2), math.Round(cy - lh / 2 - drop)

    -- every few seconds a short glitch: slices slip sideways and the colours split
    local now = RealTime()
    self.nextGlitch = self.nextGlitch or (now + math.Rand(2.5, 4))
    if now >= self.nextGlitch then
        self.glitchAt = now
        self.glitchLen = math.Rand(0.1, 0.2)
        self.nextGlitch = now + math.Rand(4, 8)
        self.glitchCuts = {}
        local v = 0
        while v < 1 do
            local sz = math.Rand(0.08, 0.3)
            self.glitchCuts[#self.glitchCuts + 1] = { v0 = v, v1 = math.min(1, v + sz), off = (math.random() < 0.55) and math.Rand(-1, 1) or 0 }
            v = v + sz
        end
    end
    local gt = self.glitchAt and (now - self.glitchAt) or 99
    if gt < (self.glitchLen or 0) then
        local g = 1 - gt / self.glitchLen
        local split = SX(7) * g
        surface.SetDrawColor(255, 40, 40, a * 0.55)
        surface.DrawTexturedRect(x0 - split, y0, math.Round(lw), math.Round(lh))
        surface.SetDrawColor(60, 140, 255, a * 0.55)
        surface.DrawTexturedRect(x0 + split, y0, math.Round(lw), math.Round(lh))
        surface.SetDrawColor(255, 255, 255, a)
        for _, c in ipairs(self.glitchCuts) do
            local ox = c.off * SX(22) * g
            surface.DrawTexturedRectUV(math.Round(x0 + ox), math.Round(y0 + lh * c.v0), math.Round(lw), math.max(1, math.Round(lh * (c.v1 - c.v0))), 0, c.v0, 1, c.v1)
        end
    else
        surface.SetDrawColor(255, 255, 255, a)
        surface.DrawTexturedRect(x0, y0, math.Round(lw), math.Round(lh))
    end
    render.PopFilterMin()
    render.PopFilterMag()
end
---------------------------------------------------------------------------
-- Background: the settings menu's dust (same code, borrowed from
-- cl_settings_menu.lua) and its scratch lines, but fewer of them and anchored
-- to the left/right edges so they creep in towards the middle. They still bend
-- away from the cursor like in the settings menu.
---------------------------------------------------------------------------

local EDGE_LINES = 40 -- main lines; some also fork into short branches

-- a random point just outside the screen: on one of the four sides or in a corner
local function EdgeAnchor(w, h)
    local r = math.random()
    local m = 0.03
    if r < 0.2 then return math.Rand(-m, 0) * w, math.Rand(0, 1) * h          -- left
    elseif r < 0.4 then return math.Rand(1, 1 + m) * w, math.Rand(0, 1) * h   -- right
    elseif r < 0.55 then return math.Rand(0, 1) * w, math.Rand(-m, 0) * h     -- top
    elseif r < 0.7 then return math.Rand(0, 1) * w, math.Rand(1, 1 + m) * h   -- bottom
    else                                                                       -- corners
        local cx = math.random() < 0.5 and 0 or 1
        local cy = math.random() < 0.5 and 0 or 1
        local a, b = math.Rand(0, 0.16), math.Rand(0, 0.16)
        return (cx == 0 and a or 1 - a) * w, (cy == 0 and b or 1 - b) * h
    end
end

local function BuildSideLines(w, h)
    local scale = w / 1920
    local piece = math.max(10, 32 * scale)
    local strokes = { verts = {}, lines = {} }

    local function Make(x, y, ang, len, segs, info)
        local corners = { { x, y } }
        for s = 1, segs do
            ang = ang + math.Rand(-0.32, 0.32)
            x = x + math.cos(ang) * len / segs
            y = y + math.sin(ang) * len / segs
            corners[#corners + 1] = { x, y }
        end
        local pts = {}
        local function P(px, py)
            local v = { rx = px, ry = py, x = px, y = py, ox = 0, oy = 0, vx = 0, vy = 0, k = math.Rand(0.7, 1.3) }
            strokes.verts[#strokes.verts + 1] = v
            pts[#pts + 1] = v
        end
        P(corners[1][1], corners[1][2])
        for c = 2, #corners do
            local ax, ay = corners[c - 1][1], corners[c - 1][2]
            local bx, by = corners[c][1], corners[c][2]
            local n = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / piece))
            for s = 1, n do P(ax + (bx - ax) * s / n, ay + (by - ay) * s / n) end
        end
        info.pts = pts
        info.ph = info.ph or math.Rand(0, math.pi * 2)
        info.sp = info.sp or math.Rand(0.15, 0.45)
        info.amp = info.amp or math.Rand(2, 6) * scale
        strokes.lines[#strokes.lines + 1] = info
        return info
    end

    local cx, cy = w / 2, h / 2
    for i = 1, EDGE_LINES do
        local x, y = EdgeAnchor(w, h)
        -- aim roughly at the middle, but stop well short of it
        local dist = math.sqrt((cx - x) ^ 2 + (cy - y) ^ 2)
        local ang = math.atan2(cy - y, cx - x) + math.Rand(-0.5, 0.5)
        local len = dist * math.Rand(0.22, 0.55)
        local main = Make(x, y, ang, len, math.random(3, 6), {
            a = math.random(30, 70),
            delay = math.Rand(0, 1.4),
            creep = math.Rand(2.4, 4.2),     -- seconds to crawl in on open
            breathe = math.Rand(0.06, 0.18), -- keeps slowly crawling in and out by this much
        })
        -- forks: short branches that split off once the main line has grown past them
        for b = 1, math.random(0, 2) do
            local at = math.Rand(0.3, 0.75)
            local p = main.pts[math.max(1, math.floor(#main.pts * at))]
            local side = math.random() < 0.5 and -1 or 1
            Make(p.rx, p.ry, ang + side * math.Rand(0.4, 0.9), len * math.Rand(0.18, 0.4), math.random(2, 3), {
                a = math.floor(main.a * 0.75),
                parent = main, at = at,
                ph = main.ph, sp = main.sp, amp = main.amp, -- sway together with the parent
            })
        end
    end
    return strokes
end
function PANEL:BuildBackground()
    local lib = Lib()
    if not (lib and lib.InitBackground and lib.BackgroundPanel) then return end
    lib.InitBackground(self) -- dust, specks, falling ink (and OpenTime)
    local BG = lib.BackgroundPanel
    self.UpdateDust, self.UpdateShocks = BG.UpdateDust, BG.UpdateShocks
    self.DrawSpecks, self.DrawInk = BG.DrawSpecks, BG.DrawInk
    self.Decor.strokes = BuildSideLines(ScrW(), ScrH())
end

function PANEL:DrawSideLines(t, age)
    local d = self.Decor
    if not (d and d.strokes) then return end
    local D = Lib().Draw
    local mx, my = self.mx or -10000, self.my or -10000
    local glowR = SX(260)
    local glowR2 = glowR * glowR

    local function Prog(ln)
        if ln.parent then
            -- branch grows once the parent has passed the fork point
            return math.Clamp((Prog(ln.parent) - ln.at) / (1 - ln.at), 0, 1)
        end
        if ln.frame ~= self.frameId then
            ln.frame = self.frameId
            ln.prog = D.EaseOut((age - ln.delay) / ln.creep) * (1 - ln.breathe * (0.5 + 0.5 * math.sin(t * ln.sp * 0.6 + ln.ph)))
        end
        return ln.prog
    end
    self.frameId = (self.frameId or 0) + 1

    for _, ln in ipairs(d.strokes.lines) do
        local prog = Prog(ln)
        if prog > 0 then
            local ox = math.sin(t * ln.sp + ln.ph) * ln.amp
            local oy = math.cos(t * ln.sp * 0.8 + ln.ph) * ln.amp * 0.6
            local base = ln.a * (0.75 + 0.25 * math.sin(t * ln.sp * 2.5 + ln.ph))
            local pts = ln.pts
            local n = #pts - 1
            local total = prog * n
            for s = 1, n do
                if total <= s - 1 then break end
                local a, b = pts[s], pts[s + 1]
                local frac = math.min(1, total - (s - 1))
                local x1, y1 = a.x + ox, a.y + oy
                local x2, y2 = x1 + (b.x - a.x) * frac, y1 + (b.y - a.y) * frac
                local along = s / n
                -- strong at the edge, thinning and fading towards the tip
                local alpha = base * (1 - along * 0.55)
                local dx, dy = x1 - mx, y1 - my
                local d2 = dx * dx + dy * dy
                if d2 < glowR2 then
                    local f = 1 - math.sqrt(d2) / glowR
                    alpha = math.min(255, alpha + f * f * 120)
                end
                if s >= total - 2 then alpha = alpha * math.Clamp(total - s + 1, 0.2, 1) end
                if self.ExplodePush then
                    -- blown outwards from the blast and fading
                    local p = self.ExplodePush
                    local ex, ey = self.ExplodeX, self.ExplodeY
                    x1, y1 = x1 + (x1 - ex) * p, y1 + (y1 - ey) * p
                    x2, y2 = x2 + (x2 - ex) * p, y2 + (y2 - ey) * p
                    alpha = alpha * math.max(0, 1 - p * 1.4)
                end
                surface.SetDrawColor(210, 210, 210, alpha)
                surface.DrawLine(x1, y1, x2, y2)
                if not ln.parent and along < 0.3 then -- thicker near the edge
                    surface.SetDrawColor(210, 210, 210, alpha * 0.6)
                    surface.DrawLine(x1 + 1, y1, x2 + 1, y2)
                    surface.DrawLine(x1, y1 + 1, x2, y2 + 1)
                end
            end
        end
    end
end
---------------------------------------------------------------------------
-- Vignette: very heavy, smooth black closing in from every side. Several soft
-- gradient layers stacked per side; they grow in on open and keep slowly
-- breathing in and out.
---------------------------------------------------------------------------

local grad_l = Material("vgui/gradient-l") -- black on the left fading right
local grad_u = Material("vgui/gradient-u") -- black on top fading down
local grad_d = Material("vgui/gradient-d") -- black on the bottom fading up

local VIGNETTE_LAYERS = {   -- { reach as a fraction of the screen, opacity }
    { 0.62, 120 },
    { 0.42, 170 },
    { 0.24, 220 },
    { 0.10, 255 },
}

local function DrawVignette(w, h, age, t)
    local D = Lib() and Lib().Draw
    local grow = D and D.EaseOut(age / 1.8) or 1
    -- each side breathes on its own slow cycle
    local bl = 1 + 0.07 * math.sin(t * 0.35)
    local br = 1 + 0.07 * math.sin(t * 0.31 + 1.7)
    local bt = 1 + 0.07 * math.sin(t * 0.28 + 3.1)
    local bb = 1 + 0.07 * math.sin(t * 0.33 + 4.6)
    for _, layer in ipairs(VIGNETTE_LAYERS) do
        local reach, a = layer[1] * grow, layer[2]
        surface.SetDrawColor(0, 0, 0, a)
        local lw, rw = math.Round(w * reach * 0.8 * bl), math.Round(w * reach * 0.8 * br)
        local th, bh = math.Round(h * reach * bt), math.Round(h * reach * bb)
        surface.SetMaterial(grad_l)
        surface.DrawTexturedRect(0, 0, lw, h)
        surface.DrawTexturedRectUV(w - rw, 0, rw, h, 1, 0, 0, 1)
        surface.SetMaterial(grad_u)
        surface.DrawTexturedRect(0, 0, w, th)
        surface.SetMaterial(grad_d)
        surface.DrawTexturedRect(0, h - bh, w, bh)
    end
end
local BlurMat = Material("pp/blurscreen")
local BLUR_AMOUNT = 16  -- background blur strength
local BLUR_PASSES = 6
local LEAVE_SPLIT = 0.72  -- Main Menu: the screen splits open along the logo's crack
local LEAVE_TOTAL = 1.32  -- and the game's own menu takes over here

function PANEL:Paint(w, h)
    local t = RealTime()
    local age = t - (self.OpenTime or t)
    local fade = math.Clamp(age / 0.4, 0, 1)
    local opened = self.Leaving and (t - self.Leaving) > LEAVE_SPLIT
    if self.Leaving then
        -- what the split reveals is the clear game view, so the blur lifts
        fade = fade * (1 - math.Clamp((t - self.Leaving - LEAVE_SPLIT) / 0.4, 0, 1))
    end

    -- blurred, darkened game view
    local blur = math.Round(BLUR_AMOUNT * fade, 2)
    if blur > 0 then
        surface.SetMaterial(BlurMat)
        surface.SetDrawColor(255, 255, 255, 255)
        for i = 1, BLUR_PASSES do
            BlurMat:SetFloat("$blur", blur * i / BLUR_PASSES)
            BlurMat:Recompute()
            render.UpdateScreenEffectTexture()
            surface.DrawTexturedRect(0, 0, w, h)
        end
    end
    surface.SetDrawColor(0, 0, 0, 150 * fade) -- darkness (0-255)
    surface.DrawRect(0, 0, w, h)

    if not opened then DrawVignette(w, h, age, t) end
    if self.Decor and not opened then
        self:DrawSpecks(w, h, t)
        self:DrawSideLines(t, age)
        self:DrawInk(t, age)
    end
    local lib = Lib()
    local D = lib and lib.Draw
    local k = D and D.EaseOut(self.side) or self.side
    local cx = (IsValid(self.Col) and self.Col:GetX() or (w - self.colW) / 2) + self.colW / 2

    -- logo: big and centred, shrinks into the left column while a sub-panel is open
    local logoW = Lerp(k, math.min(w * 0.33, SX(640)), self.colW * 0.95)
    local logoH = logoW * (self.logoTH or 1) / (self.logoTW or 1)
    local logoY = Lerp(k, self.logoY, self.colTop - logoH * 0.7)
    self.lastLogo = { cx = cx, cy = logoY, w = logoW, h = logoH }
    if self.Exploding then
        self:DrawExplosion(w, h, t)
        return
    end
    if self.Leaving then
        self:DrawLeave(w, h, t)
        return
    end
    -- the logo and slogan drift a little against the cursor
    local mx, my = gui.MousePos()
    local tpx, tpy = (mx / w - 0.5) * -SX(16), (my / h - 0.5) * -SY(10)
    self.parX = Lerp(math.min(1, FrameTime() * 4), self.parX or 0, tpx)
    self.parY = Lerp(math.min(1, FrameTime() * 4), self.parY or 0, tpy)
    cx = cx + self.parX
    logoY = logoY + self.parY
    self:DrawLogo(cx, logoY, logoW, age)
    local fullW, scale = logoW, 1
    if self.SelectedPluv then
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(self.SelectedPluv or Pluv)
        surface.DrawTexturedRect(cx - fullW * scale * 0.55 - SX(110), logoY - SY(40), SX(105), SY(80))
    end    -- splash line under the logo
    local splash = (self.SplashSc and lib.ScrambleText(self.SplashSc)) or self.Splash
    self:DrawSlogan(string.upper(splash), cx, logoY + logoH * 0.5, age, t)

    -- credits
    local lines = {
        "Authors: uzelezz, Sadsalat, Mr.Point, Zac90, Deka, Mannytko",
        hg.Version or "",
        (hg.GitHub_ReposOwner and hg.GitHub_ReposName) and ("github.com/" .. hg.GitHub_ReposOwner .. "/" .. hg.GitHub_ReposName) or "",
    }
    local y = h - SY(14)
    for li = #lines, 1, -1 do
        draw.SimpleText(lines[li], "FracMM_Credits", cx, y, col_credits, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        y = y - SY(19)
    end
end

-- the slogan under the logo: wide-spaced small capitals that come in letter
-- by letter, a slow light gliding along them, and thin rules on each side
-- that end in a small diamond
function PANEL:DrawSlogan(text, cx, cy, age, t)
    local font = "FracMM_Slogan"
    surface.SetFont(font)
    local sp = SX(7)
    local chars, total = {}, 0
    for _, code in utf8.codes(text) do
        local ch = utf8.char(code)
        local cw, chh = surface.GetTextSize(ch)
        chars[#chars + 1] = { ch, cw }
        total = total + cw + sp
        self.sloganH = chh
    end
    total = total - sp
    local n = #chars
    if n == 0 then return end
    local x = cx - total / 2
    local th = self.sloganH or SY(17)

    -- a soft light travels along the words every few seconds
    local cycle = 7
    local sweep = ((t % cycle) / cycle) * 1.6 - 0.3
    for i, c in ipairs(chars) do
        local f = (i - 0.5) / n
        local appear = math.Clamp((age - 0.35 - i * 0.025) / 0.35, 0, 1)
        local glow = math.exp(-((f - sweep) ^ 2) / 0.006)
        local v = 150 + 100 * glow
        local a = (120 + 120 * glow) * appear
        local rise = (1 - appear) * SY(6)
        surface.SetTextColor(v, v, v, a)
        surface.SetTextPos(math.Round(x), math.Round(cy - th / 2 + rise))
        surface.DrawText(c[1])
        x = x + c[2] + sp
    end

    -- rules on both sides, growing out and fading at the far ends
    local grow = math.Clamp((age - 0.6) / 0.8, 0, 1)
    grow = 1 - (1 - grow) ^ 3
    local gap, len = SX(22), SX(150) * grow
    local ly = math.Round(cy)
    local segs = 12
    for s = 0, segs - 1 do
        local a = 110 * (1 - s / segs)
        local s0, s1 = len * s / segs, len * (s + 1) / segs
        surface.SetDrawColor(220, 220, 220, a)
        surface.DrawRect(math.Round(cx - total / 2 - gap - s1), ly, math.max(1, math.Round(s1 - s0)), 1)
        surface.DrawRect(math.Round(cx + total / 2 + gap + s0), ly, math.max(1, math.Round(s1 - s0)), 1)
    end
    if grow > 0 then
        draw.NoTexture()
        local d = SY(3)
        surface.SetDrawColor(230, 230, 230, 200 * grow)
        for side = -1, 1, 2 do
            local dx = cx + side * (total / 2 + gap - SX(8))
            surface.DrawPoly({ { x = dx, y = ly - d }, { x = dx + d, y = ly }, { x = dx, y = ly + d }, { x = dx - d, y = ly } })
        end
    end
end

---------------------------------------------------------------------------
-- Disconnect: the menu charges up, cracks, and blows apart. The logo breaks
-- into tiles, every word bursts into spinning letters, glass and sparks fly,
-- the screen shakes, everything burns out to black, then we disconnect.
---------------------------------------------------------------------------

local EXPLODE_CHARGE = 0.85  -- cracks spreading before the blast
local EXPLODE_TOTAL = 3.45   -- disconnect at this point

-- soft round light (stacked discs; the gradient texture is square)
local function SoftGlow(x, y, r, a, col)
    draw.NoTexture()
    local steps = 14
    for i = steps, 1, -1 do
        local rr = r * i / steps
        local poly = {}
        for s = 0, 31 do
            local ang = s / 32 * math.pi * 2
            poly[#poly + 1] = { x = x + math.cos(ang) * rr, y = y + math.sin(ang) * rr }
        end
        surface.SetDrawColor(col and col.r or 255, col and col.g or 255, col and col.b or 255, a / steps)
        surface.DrawPoly(poly)
    end
end

-- the menu as it looked the instant before the blast, for the glass pieces
local function ShatterRT()
    return GetRenderTarget("FracMenuShatter_" .. ScrW() .. "x" .. ScrH(), ScrW(), ScrH())
end
local ShatterMat
local function ShatterMaterial()
    local rt = ShatterRT()
    if not ShatterMat then
        ShatterMat = CreateMaterial("FracMenuShatterMat", "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$vertexcolor"] = 1, ["$vertexalpha"] = 1 })
    end
    ShatterMat:SetTexture("$basetexture", rt)
    return ShatterMat
end

-- slow motion just after the blast, then back up to speed
local function TimeScale(blast)
    if blast < 0 then return 1 end
    if blast < 0.4 then return 0.14 end
    return math.min(1, 0.14 + (blast - 0.4) / 0.35)
end

function PANEL:Explode(btn)
    if self.Exploding then return end
    local now = RealTime()
    self.Exploding = now
    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(false)
    StopMusic()

    local W, H = ScrW(), ScrH()
    local ox, oy = W / 2, H * 0.85
    if IsValid(btn) then
        local bx, by = btn:LocalToScreen(0, 0)
        ox, oy = bx + btn:GetWide() / 2, by + btn:GetTall() / 2
    end
    self.ExplodeX, self.ExplodeY = ox, oy

    local pieces = {}
    local function Fling(px, py, power)
        local dx, dy = px - ox, py - oy
        local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
        local f = power * (0.55 + 0.9 * math.min(1, SY(500) / d)) * math.Rand(0.7, 1.3)
        local spread = math.Rand(-0.35, 0.35)
        local nx, ny = dx / d, dy / d
        nx, ny = nx * math.cos(spread) - ny * math.sin(spread), nx * math.sin(spread) + ny * math.cos(spread)
        return nx * f, ny * f - SY(math.Rand(150, 420))
    end

    -- the whole screen becomes glass: rings of pieces around the blast point.
    -- They show a snapshot of the menu taken at the moment of the blast.
    local rings = { 0, 40, 110, 230, 400, 640, 960, 1400, 2100, 3000 }
    local spokes = 16
    local grid = {}
    for k, r in ipairs(rings) do
        grid[k] = {}
        for j = 0, spokes - 1 do
            local ang = (j / spokes) * math.pi * 2 + (k > 1 and math.Rand(-0.12, 0.12) or 0)
            local rr = SY(r) * (k > 1 and math.Rand(0.85, 1.15) or 0)
            grid[k][j] = { ox + math.cos(ang) * rr, oy + math.sin(ang) * rr }
        end
    end
    local function Tri(p1, p2, p3, k)
        local cx, cy = (p1[1] + p2[1] + p3[1]) / 3, (p1[2] + p2[2] + p3[2]) / 3
        local dx, dy = cx - ox, cy - oy
        local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
        local sp = SY(2600) / (1 + d / SY(260)) + SY(math.Rand(120, 380))
        local spread = math.Rand(-0.3, 0.3)
        local nx, ny = dx / d, dy / d
        nx, ny = nx * math.cos(spread) - ny * math.sin(spread), nx * math.sin(spread) + ny * math.cos(spread)
        pieces[#pieces + 1] = { kind = "pane", cx = cx, cy = cy,
            pts = { { p1[1] - cx, p1[2] - cy }, { p2[1] - cx, p2[2] - cy }, { p3[1] - cx, p3[2] - cy } },
            x = cx, y = cy, vx = nx * sp, vy = ny * sp - SY(math.Rand(60, 260)),
            r = 0, vr = math.Rand(-200, 200) * (1 + 2 / k), s = 1, vs = math.Rand(-0.25, 0.05),
            delay = (k - 2) * 0.035 + math.Rand(0, 0.04), life = 9 }
    end
    for k = 1, #rings - 1 do
        for j = 0, spokes - 1 do
            local j2 = (j + 1) % spokes
            local a, b, c, d = grid[k][j], grid[k][j2], grid[k + 1][j2], grid[k + 1][j]
            if k == 1 then
                Tri(a, d, c, k + 1)
            else
                if math.random() < 0.5 then Tri(a, b, c, k + 1) Tri(a, c, d, k + 1)
                else Tri(a, b, d, k + 1) Tri(b, c, d, k + 1) end
            end
        end
    end
    -- glass shards and sparks from the blast point
    for i = 1, 70 do
        local a = math.Rand(0, math.pi * 2)
        local sp = SY(math.Rand(500, 2200))
        local sz = SY(math.Rand(10, 60))
        local pts = {}
        local n = math.random(3, 4)
        for k = 1, n do
            local aa = (k / n) * math.pi * 2 + math.Rand(-0.4, 0.4)
            pts[k] = { math.cos(aa) * sz * math.Rand(0.4, 1), math.sin(aa) * sz * math.Rand(0.4, 1) }
        end
        pieces[#pieces + 1] = { kind = "shard", pts = pts, x = ox, y = oy, vx = math.cos(a) * sp, vy = math.sin(a) * sp - SY(200),
            r = math.Rand(0, 360), vr = math.Rand(-900, 900), s = 1, vs = 0, life = math.Rand(0.9, 1.8), a = math.random(60, 160) }
    end
    for i = 1, 260 do
        local a = math.Rand(0, math.pi * 2)
        local sp = SY(math.Rand(600, 3600))
        pieces[#pieces + 1] = { kind = "spark", x = ox, y = oy, vx = math.cos(a) * sp, vy = math.sin(a) * sp, life = math.Rand(0.3, 1.3), r = 0, vr = 0, s = 1, vs = 0 }
    end
    -- embers: slow, glowing, drifting up long after the blast
    for i = 1, 220 do
        local a = math.Rand(0, math.pi * 2)
        local sp = SY(math.Rand(80, 900))
        pieces[#pieces + 1] = { kind = "ember", x = ox + math.Rand(-30, 30), y = oy + math.Rand(-30, 30), vx = math.cos(a) * sp, vy = math.sin(a) * sp - SY(150),
            life = math.Rand(1.2, 2.6), r = 0, vr = 0, s = math.Rand(1, 3.2), vs = 0, ph = math.Rand(0, 6.28), hot = math.Rand(0, 1) }
    end
    -- lightning arcs out of the blast
    self.ExplodeBolts = {}
    for i = 1, 12 do
        self.ExplodeBolts[i] = { a = (i / 12) * math.pi * 2 + math.Rand(-0.2, 0.2), len = SY(math.Rand(500, 1300)) }
    end
    self.ExplodePieces = pieces

    -- cracks that run out of the button while it charges
    local cracks = {}
    for i = 1, 14 do
        local a = (i / 14) * math.pi * 2 + math.Rand(-0.2, 0.2)
        local len = SY(math.Rand(220, 900))
        local pts = { { ox, oy } }
        local x, y = ox, oy
        for s = 1, 6 do
            a = a + math.Rand(-0.25, 0.25)
            x, y = x + math.cos(a) * len / 6, y + math.sin(a) * len / 6
            pts[#pts + 1] = { x, y }
        end
        cracks[i] = { pts = pts, delay = math.Rand(0, 0.2) }
    end
    self.ExplodeCracks = cracks

    -- sound: a rising crack, then the blast and glass
    surface.PlaySound("physics/glass/glass_sheet_step1.wav")
    surface.PlaySound("ambient/energy/whiteflash.wav")
    timer.Simple(EXPLODE_CHARGE * 0.3, function() surface.PlaySound("physics/glass/glass_impact_bullet1.wav") end)
    timer.Simple(EXPLODE_CHARGE * 0.55, function() surface.PlaySound("physics/glass/glass_impact_bullet3.wav") end)
    timer.Simple(EXPLODE_CHARGE * 0.78, function() surface.PlaySound("physics/glass/glass_impact_bullet4.wav") end)
    timer.Simple(EXPLODE_CHARGE, function()
        surface.PlaySound("ambient/energy/zap" .. math.random(1, 3) .. ".wav")
        surface.PlaySound("ambient/energy/zap" .. math.random(5, 9) .. ".wav")
    end)
    timer.Simple(EXPLODE_CHARGE, function()
        surface.PlaySound("ambient/explosions/explode_4.wav")
        surface.PlaySound("ambient/explosions/explode_8.wav")
        surface.PlaySound("physics/glass/glass_largesheet_break1.wav")
        timer.Simple(0.25, function() surface.PlaySound("physics/glass/glass_largesheet_break" .. math.random(2, 3) .. ".wav") end)
        timer.Simple(0.6, function() surface.PlaySound("physics/glass/glass_pottery_break" .. math.random(1, 4) .. ".wav") end)
        surface.PlaySound("physics/glass/glass_sheet_break" .. math.random(1, 3) .. ".wav")
        util.ScreenShake(LocalPlayer():GetPos(), 20, 40, 1.6, 500)
    end)
    -- the animation disconnects when it reaches the end (real time, so time
    -- scale or a hitch can't cut it short); this is only a fallback in case the
    -- menu stops drawing
    local menu = self
    timer.Create("FracMenuDisconnectFallback", EXPLODE_TOTAL + 2, 1, function()
        if not (IsValid(menu) and menu.DidDisconnect) then RunConsoleCommand("disconnect") end
    end)
end

function PANEL:DrawExplosion(w, h, now)
    local age = now - self.Exploding
    if age >= EXPLODE_TOTAL and not self.DidDisconnect then
        self.DidDisconnect = true
        timer.Remove("FracMenuDisconnectFallback")
        RunConsoleCommand("disconnect")
    end
    local dt = math.min(FrameTime(), 1 / 30)
    local ox, oy = self.ExplodeX, self.ExplodeY
    local blast = age - EXPLODE_CHARGE
    local old = DisableClipping(true)

    -- shake: builds during the charge, hardest at the blast, then settles
    local shake = (blast < 0) and (age / EXPLODE_CHARGE) ^ 2 * SY(9) or SY(34) * math.exp(-blast * 3.0)
    local sx, sy = math.Rand(-1, 1) * shake, math.Rand(-1, 1) * shake
    local m = Matrix()
    -- the whole view tilts and pushes in while it charges, and kicks at the blast
    local kc = math.Clamp(age / EXPLODE_CHARGE, 0, 1)
    local tilt = blast < 0 and math.sin(age * 9) * 2.2 * kc * kc or math.sin(blast * 30) * 3 * math.exp(-blast * 5)
    local zoom = blast < 0 and (1 + 0.06 * kc * kc + 0.012 * math.sin(age * 40) * kc) or (1 + 0.08 * math.exp(-blast * 6))
    m:Translate(Vector(w / 2 + sx, h / 2 + sy, 0))
    m:Rotate(Angle(0, tilt, 0))
    m:Scale(Vector(zoom, zoom, 1))
    m:Translate(Vector(-w / 2, -h / 2, 0))
    cam.PushModelMatrix(m, true)

    -- cracks
    for _, c in ipairs(self.ExplodeCracks or {}) do
        local p = math.Clamp((age - c.delay) / (EXPLODE_CHARGE - c.delay), 0, 1)
        local fadeC = blast > 0 and math.max(0, 1 - blast * 2.5) or 1
        local n = #c.pts - 1
        local total = p * n
        for s = 1, n do
            if total <= s - 1 then break end
            local a, b = c.pts[s], c.pts[s + 1]
            local f = math.min(1, total - (s - 1))
            local x2, y2 = a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f
            surface.SetDrawColor(0, 0, 0, 160 * fadeC)
            surface.DrawLine(a[1] + 1, a[2] + 1, x2 + 1, y2 + 1)
            surface.SetDrawColor(255, 255, 255, 230 * fadeC * (1 - s / (n + 2)))
            surface.DrawLine(a[1], a[2], x2, y2)
        end
    end

    if blast < 0 then
        -- the charge: the menu still sits there, trembling, the button glowing
        local k = age / EXPLODE_CHARGE
        local lg = self.lastLogo
        if lg then self:DrawLogo(lg.cx + math.Rand(-1, 1) * SY(3) * k, lg.cy, lg.w, 10) end
        for _, b in ipairs(self.Buttons or {}) do
            if IsValid(b) then
                local bx, by = b:LocalToScreen(0, 0)
                local j = SY(3) * k
                local pull = k ^ 3 * 0.35 -- sucked towards the button
                local bcx, bcy = bx + b:GetWide() / 2, by + b:GetTall() / 2
                bcx, bcy = Lerp(pull, bcx, ox), Lerp(pull, bcy, oy)
                local tx, ty = bcx + math.Rand(-j, j), bcy + math.Rand(-j, j)
                -- colour channels pull apart as it charges
                local split = SY(6) * k * k
                if split > 0.5 then
                    draw.SimpleText(b.opt.Title, "FracMM_Button", tx - split, ty, Color(255, 40, 40, 150 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    draw.SimpleText(b.opt.Title, "FracMM_Button", tx + split, ty, Color(40, 120, 255, 150 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                end
                draw.SimpleText(b.opt.Title, "FracMM_Button", tx, ty, Color(225, 225, 225), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end
        -- rings rushing inwards into the button
        for i = 0, 3 do
            local f = (k * 1.6 + i * 0.25) % 1
            local r = SY(700) * (1 - f) + SY(10)
            local a = 200 * f * k
            surface.SetDrawColor(255, 255, 255, a)
            local segs = 64
            for s = 0, segs - 1 do
                local a1, a2 = s / segs * math.pi * 2, (s + 1) / segs * math.pi * 2
                surface.DrawLine(ox + math.cos(a1) * r, oy + math.sin(a1) * r, ox + math.cos(a2) * r, oy + math.sin(a2) * r)
            end
        end
        SoftGlow(ox, oy, SY(60 + 220 * k), 170 * k)
        if IsValid(self.Col) then self.Col:SetVisible(false) end
        self.ExplodePush = nil
        cam.PopModelMatrix()
        -- keep a snapshot of the screen for the glass to break
        render.CopyRenderTargetToTexture(ShatterRT())
        self.HasSnapshot = true
        DisableClipping(old)
        return
    end

    -- behind the glass there is nothing
    surface.SetDrawColor(0, 0, 0, 255)
    surface.DrawRect(-SY(400), -SY(400), w + SY(800), h + SY(800))

    self.ExplodePush = math.min(blast * 1.2, 2)

    -- pieces
    local grav = SY(1500)
    local ts = TimeScale(blast)
    dt = dt * ts
    self.ExplodeClock = (self.ExplodeClock or 0) + (self.lastExplodeFrame ~= now and dt or 0)
    self.lastExplodeFrame = now
    local clock = self.ExplodeClock
    local mat = self.HasSnapshot and ShatterMaterial()
    for _, p in ipairs(self.ExplodePieces or {}) do
        local la = 1 - clock / p.life
        if la <= 0 then continue end
        if p.kind == "pane" then
            local moving = clock > (p.delay or 0)
            if moving and p.moved ~= now then
                p.moved = now
                p.vy = p.vy + grav * dt
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                p.r = p.r + p.vr * dt
                p.s = math.max(0.1, p.s + p.vs * dt)
            end
            if not mat then continue end
            local cr, sr = math.cos(math.rad(p.r)), math.sin(math.rad(p.r))
            local poly = {}
            for i, v in ipairs(p.pts) do
                local lx, ly = v[1] * p.s, v[2] * p.s
                local px, py = p.x + lx * cr - ly * sr, p.y + lx * sr + ly * cr
                local ux, uy = p.cx + v[1], p.cy + v[2]
                poly[i] = { x = px, y = py, u = ux / w, v = uy / h }
            end
            -- keep the winding clockwise for DrawPoly
            local cross = (poly[2].x - poly[1].x) * (poly[3].y - poly[1].y) - (poly[2].y - poly[1].y) * (poly[3].x - poly[1].x)
            if cross < 0 then poly[2], poly[3] = poly[3], poly[2] end
            local lit = moving and math.Clamp(1 - (clock - p.delay) * 0.9, 0.35, 1) or 1
            surface.SetMaterial(mat)
            surface.SetDrawColor(255 * lit, 255 * lit, 255 * lit, 255)
            surface.DrawPoly(poly)
            -- bright glass edges
            if moving then
                surface.SetDrawColor(255, 255, 255, 140 * math.max(0, 1 - (clock - p.delay) * 0.8))
                for i = 1, 3 do
                    local q, r2 = poly[i], poly[i % 3 + 1]
                    surface.DrawLine(q.x, q.y, r2.x, r2.y)
                end
            end
            continue
        end
        la = 1 - clock / p.life
        if not p.moved or p.moved < now then
            p.moved = now
            p.vy = p.vy + grav * dt * ((p.kind == "spark" and 0.3) or (p.kind == "ember" and -0.12) or 1)
            if p.kind == "ember" then
                p.vx = p.vx * (1 - dt * 1.8) + math.sin(now * 3 + p.ph) * SY(40) * dt
                p.vy = p.vy * (1 - dt * 1.2)
            end
            p.vx = p.vx * (1 - dt * 0.6)
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            p.r = p.r + p.vr * dt
            p.s = math.max(0.05, p.s + p.vs * dt)
        end
        if p.kind == "ember" then
            local flick = 0.6 + 0.4 * math.sin(now * 14 + p.ph)
            local g = Lerp(p.hot, 120, 230)
            surface.SetDrawColor(255, g, Lerp(p.hot, 40, 170), 255 * la * flick)
            surface.DrawRect(p.x - p.s / 2, p.y - p.s / 2, p.s, p.s)
            continue
        end
        if p.kind == "spark" then
            local len = 0.025
            surface.SetDrawColor(255, 240, 220, 255 * la)
            surface.DrawLine(p.x, p.y, p.x - p.vx * len, p.y - p.vy * len)
        else
            local mm = Matrix()
            mm:Translate(Vector(p.x, p.y, 0))
            mm:Rotate(Angle(0, p.r, 0))
            mm:Scale(Vector(p.s, p.s, 1))
            cam.PushModelMatrix(mm, true)
            if p.kind == "char" then
                local c = p.col
                draw.SimpleText(p.ch, p.font, 2, 2, Color(0, 0, 0, 150 * la), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText(p.ch, p.font, 0, 0, Color(c.r, c.g, c.b, (c.a or 255) * la), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            elseif p.kind == "tile" then
                if LogoMat and not LogoMat:IsError() then
                    surface.SetMaterial(LogoMat)
                    surface.SetDrawColor(255, 255, 255, 255 * math.min(1, la * 1.5))
                    surface.DrawTexturedRectUV(-p.w / 2, -p.h / 2, p.w, p.h, p.u0, p.v0, p.u1, p.v1)
                end
            elseif p.kind == "shard" then
                draw.NoTexture()
                local poly = {}
                for i, v in ipairs(p.pts) do poly[i] = { x = v[1], y = v[2] } end
                surface.SetDrawColor(220, 230, 240, p.a * 0.35 * la)
                surface.DrawPoly(poly)
                surface.SetDrawColor(255, 255, 255, p.a * la)
                for i = 1, #p.pts do
                    local a, b = p.pts[i], p.pts[i % #p.pts + 1]
                    surface.DrawLine(a[1], a[2], b[1], b[2])
                end
            end
            cam.PopModelMatrix()
        end
    end

    -- lightning: jagged arcs that flicker for a moment after the blast
    if clock < 0.09 then
        local la = 1 - clock / 0.09
        for _, bo in ipairs(self.ExplodeBolts or {}) do
            if math.random() < 0.8 then
                local x, y = ox, oy
                local a = bo.a
                local n = 9
                for s = 1, n do
                    a = a + math.Rand(-0.5, 0.5)
                    local nx, ny = x + math.cos(a) * bo.len / n, y + math.sin(a) * bo.len / n
                    surface.SetDrawColor(170, 200, 255, 160 * la)
                    surface.DrawLine(x - 1, y, nx - 1, ny)
                    surface.DrawLine(x + 1, y, nx + 1, ny)
                    surface.SetDrawColor(255, 255, 255, 255 * la)
                    surface.DrawLine(x, y, nx, ny)
                    if math.random() < 0.25 then
                        local ba = a + math.Rand(-1, 1)
                        surface.DrawLine(nx, ny, nx + math.cos(ba) * bo.len / 7, ny + math.sin(ba) * bo.len / 7)
                    end
                    x, y = nx, ny
                end
            end
        end
    end

    -- shockwave rings
    local cols = { { 255, 60, 60 }, { 255, 255, 255 }, { 70, 120, 255 } }
    for i = 0, 2 do
        local rb = clock - i * 0.05
        if rb > 0 and rb < 0.9 then
            local r = SY(80) + rb * SY(2600) * (1 - rb * 0.35)
            local ra = 255 * (1 - rb / 0.9) * (i == 0 and 1 or 0.55)
            local segs = 96
            for ci, c in ipairs(cols) do
                local rr = r + (ci - 2) * SY(5) * (1 + rb * 4)
                surface.SetDrawColor(c[1], c[2], c[3], ra * (ci == 2 and 1 or 0.6))
                for k2 = 0, segs - 1 do
                    local a1, a2 = k2 / segs * math.pi * 2, (k2 + 1) / segs * math.pi * 2
                    for th = 0, (i == 0 and ci == 2 and 2 or 0) do
                        surface.DrawLine(ox + math.cos(a1) * (rr - th), oy + math.sin(a1) * (rr - th), ox + math.cos(a2) * (rr - th), oy + math.sin(a2) * (rr - th))
                    end
                end
            end
        end
    end
    cam.PopModelMatrix()

    -- flash, then burn down to black
    local flash = math.max(0, 1 - blast / 0.35)
    if flash > 0 then
        surface.SetDrawColor(255, 255, 255, 255 * flash * flash)
        surface.DrawRect(0, 0, w, h)
    end
    -- a red after-image of the flash
    local red = math.Clamp((blast - 0.12) / 0.1, 0, 1) * math.max(0, 1 - (blast - 0.22) / 0.6)
    if red > 0 then
        surface.SetDrawColor(180, 10, 10, 90 * red)
        surface.DrawRect(0, 0, w, h)
    end
    local dark = math.Clamp((blast - 1.2) / 0.8, 0, 1)
    surface.SetDrawColor(0, 0, 0, 255 * dark)
    surface.DrawRect(0, 0, w, h)
    -- once it's burned out to black: the quiet "disconnecting", then we're gone
    if dark > 0.6 then
        local a = math.Clamp((dark - 0.6) / 0.3, 0, 1) * math.Clamp((EXPLODE_TOTAL - age) / 0.3, 0, 1)
        draw.SimpleText("disconnecting", "FracMM_Splash", w / 2, h / 2, Color(160, 160, 160, 200 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end    DisableClipping(old)
end

---------------------------------------------------------------------------
-- Main Menu: the words fall away and the screen goes black while the logo
-- flies into the middle and lands. A crack runs out from its centre across the
-- whole screen, then the screen splits in two along it: the halves (each with
-- its half of the logo) fly apart and reveal the game, where the game's own
-- menu then opens.
---------------------------------------------------------------------------

local LEAVE_LOCK = 0.42   -- the logo lands in the middle

local function EOut(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end
local function EIn(x) x = math.Clamp(x, 0, 1) return x * x * x end
local function BackOut(x)
    x = math.Clamp(x, 0, 1)
    local c1 = 1.9
    return 1 + (c1 + 1) * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

function PANEL:Leave()
    if self.Leaving or self.Exploding then return end
    self.Leaving = RealTime()
    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(false)
    if IsValid(self.Col) then self.Col:SetVisible(false) end
    -- where each word sits right now
    self.LeaveWords = {}
    for bi, b in ipairs(self.Buttons or {}) do
        if IsValid(b) then
            local bx, by = b:LocalToScreen(0, 0)
            self.LeaveWords[#self.LeaveWords + 1] = { text = b.opt.Title, x = bx + b:GetWide() / 2, y = by + b:GetTall() / 2, i = bi }
        end
    end

    local w, h = self:GetWide(), self:GetTall()
    local ratio = (self.logoTH or 1) / math.max(self.logoTW or 1, 1)
    local lg = self.lastLogo or { cx = w / 2, cy = h / 2, w = w * 0.3, h = w * 0.3 * ratio }
    self.LeaveFrom = { cx = lg.cx, cy = lg.cy, w = lg.w, h = lg.h }
    local tw = math.min(w * 0.62, SX(1150))
    local th = tw * lg.h / math.max(lg.w, 1)
    self.LeaveTo = { cx = w / 2, cy = h / 2, w = tw, h = th }

    -- the crack: wanders across the black, zig-zags hard through the logo
    local pts = {}
    local function add(x, y) pts[#pts + 1] = { x = x, y = y } end
    local lx0, lx1 = w / 2 - tw / 2, w / 2 + tw / 2
    local n = 6
    for i = 0, n - 1 do
        add(Lerp(i / n, -SY(260), lx0), h / 2 + (i == 0 and 0 or math.Rand(-SY(28), SY(28))))
    end
    self.LeaveLogoFirst = #pts + 1
    local m = 16
    for i = 0, m do
        add(Lerp(i / m, lx0, lx1), h / 2 + ((i % 2 == 0) and 1 or -1) * math.Rand(0.02, 0.13) * th)
    end
    self.LeaveLogoLast = #pts
    for i = 1, n do
        add(Lerp(i / n, lx1, w + SY(260)), h / 2 + (i == n and 0 or math.Rand(-SY(28), SY(28))))
    end
    self.LeaveCrack = pts
    self.LeaveCues = {}

    surface.PlaySound("weapons/iceaxe/iceaxe_swing1.wav")
    local menu = self
    timer.Create("FracMenuLeaveFallback", LEAVE_TOTAL + 1.5, 1, function()
        if IsValid(menu) then menu:FinishLeave() end
    end)
end

function PANEL:FinishLeave()
    if self.LeaveDone then return end
    self.LeaveDone = true
    timer.Remove("FracMenuLeaveFallback")
    local lib = Lib()
    if lib and lib.Music and lib.Music.ResetAll then lib.Music.ResetAll() else StopMusic() end
    gui.ActivateGameUI()
    self:Remove()
    if MainMenu == self then MainMenu = nil end
end

-- the crack line, growing out from the middle (c = 0..1)
local function CrackLine(pts, w, c, jx, jy, a)
    local reach = c * (w / 2 + SY(270))
    local lo, hi = w / 2 - reach, w / 2 + reach
    for i = 1, #pts - 1 do
        local x1, y1, x2, y2 = pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y
        if x2 > lo and x1 < hi then
            if x1 < lo then y1 = Lerp((lo - x1) / (x2 - x1), y1, y2) x1 = lo end
            if x2 > hi then y2 = Lerp((hi - x1) / (x2 - x1), y1, y2) x2 = hi end
            x1, y1, x2, y2 = x1 + jx, y1 + jy, x2 + jx, y2 + jy
            surface.SetDrawColor(255, 255, 255, a * 0.3)
            surface.DrawLine(x1, y1 - 1, x2, y2 - 1)
            surface.DrawLine(x1, y1 + 1, x2, y2 + 1)
            surface.SetDrawColor(255, 255, 255, a)
            surface.DrawLine(x1, y1, x2, y2)
        end
    end
end

local function Ellipse(x, y, r, flat, a)
    surface.SetDrawColor(255, 255, 255, a)
    for s = 0, 63 do
        local a1, a2 = s / 64 * math.pi * 2, (s + 1) / 64 * math.pi * 2
        surface.DrawLine(x + math.cos(a1) * r, y + math.sin(a1) * r * flat, x + math.cos(a2) * r, y + math.sin(a2) * r * flat)
    end
end

-- one half of the split screen: black down (or up) to the crack, its half of
-- the logo, and a glowing rim along the broken edge
function PANEL:DrawLeavePiece(w, h, top, dy, rot, dx, s)
    local pts = self.LeaveCrack
    local mtx = Matrix()
    mtx:Translate(Vector(w / 2 + dx, h / 2 + dy, 0))
    mtx:Rotate(Angle(0, rot, 0))
    mtx:Translate(Vector(-w / 2, -h / 2, 0))
    cam.PushModelMatrix(mtx, true)

    draw.NoTexture()
    surface.SetDrawColor(0, 0, 0, 255)
    local far = top and -h or h * 2
    for i = 1, #pts - 1 do
        local a, b = pts[i], pts[i + 1]
        if top then
            surface.DrawPoly({ { x = a.x, y = far }, { x = b.x + 1, y = far }, { x = b.x + 1, y = b.y }, { x = a.x, y = a.y } })
        else
            surface.DrawPoly({ { x = a.x, y = a.y }, { x = b.x + 1, y = b.y }, { x = b.x + 1, y = far }, { x = a.x, y = far } })
        end
    end

    if LogoMat and not LogoMat:IsError() then
        local to = self.LeaveTo
        local lx0, ly0 = to.cx - to.w / 2, to.cy - to.h / 2
        local function V(x, y, ox) return { x = x + ox, y = y, u = (x - lx0) / to.w, v = (y - ly0) / to.h } end
        local function Part(r, g, b, a, ox)
            surface.SetMaterial(LogoMat)
            surface.SetDrawColor(r, g, b, a)
            for i = self.LeaveLogoFirst, self.LeaveLogoLast - 1 do
                local p1, p2 = pts[i], pts[i + 1]
                if top then
                    surface.DrawPoly({ V(p1.x, ly0, ox), V(p2.x, ly0, ox), V(p2.x, p2.y, ox), V(p1.x, p1.y, ox) })
                else
                    surface.DrawPoly({ V(p1.x, p1.y, ox), V(p2.x, p2.y, ox), V(p2.x, ly0 + to.h, ox), V(p1.x, ly0 + to.h, ox) })
                end
            end
        end
        -- colour fringes pull off the halves as they tear apart
        local sep = SY(8) * math.Clamp(s * 8, 0, 1) * (1 - 0.6 * math.Clamp(s / 0.5, 0, 1))
        Part(255, 40, 40, 150, -sep)
        Part(50, 130, 255, 150, sep)
        Part(255, 255, 255, 255, 0)
    end

    -- the broken edge glows white for a moment
    local ga = 255 * math.max(0, 1 - s / 0.4)
    if ga > 0 then
        local o = top and -2 or 2
        for i = 1, #pts - 1 do
            local a, b = pts[i], pts[i + 1]
            surface.SetDrawColor(255, 255, 255, ga)
            surface.DrawLine(a.x, a.y, b.x, b.y)
            surface.SetDrawColor(255, 255, 255, ga * 0.4)
            surface.DrawLine(a.x, a.y + o, b.x, b.y + o)
            surface.SetDrawColor(255, 255, 255, ga * 0.15)
            surface.DrawLine(a.x, a.y + o * 2, b.x, b.y + o * 2)
        end
    end
    cam.PopModelMatrix()
end

function PANEL:DrawLeave(w, h, now)
    local age = now - self.Leaving
    if age >= LEAVE_TOTAL then self:FinishLeave() return end
    local old = DisableClipping(true)

    local cues = self.LeaveCues
    local function Cue(key, at, fn) if age >= at and not cues[key] then cues[key] = true fn() end end
    Cue("lock", LEAVE_LOCK, function()
        surface.PlaySound("physics/concrete/concrete_impact_hard" .. math.random(1, 3) .. ".wav")
        surface.PlaySound("physics/glass/glass_impact_hard" .. math.random(1, 3) .. ".wav")
    end)
    Cue("crack", LEAVE_LOCK + 0.06, function() surface.PlaySound("physics/glass/glass_impact_bullet4.wav") end)
    Cue("crack2", LEAVE_LOCK + 0.18, function() surface.PlaySound("physics/glass/glass_impact_bullet1.wav") end)
    Cue("split", LEAVE_SPLIT, function()
        surface.PlaySound("physics/glass/glass_largesheet_break" .. math.random(1, 3) .. ".wav")
        surface.PlaySound("physics/concrete/concrete_break2.wav")
        -- shards thrown out of the crack
        self.LeaveShards = {}
        local to = self.LeaveTo
        for i = 1, 70 do
            local up = math.random() < 0.5
            self.LeaveShards[i] = {
                x = to.cx + math.Rand(-to.w * 0.55, to.w * 0.55), y = to.cy + math.Rand(-to.h * 0.1, to.h * 0.1),
                vx = math.Rand(-SY(400), SY(400)), vy = (up and -1 or 1) * math.Rand(SY(250), SY(1300)),
                sz = SY(math.Rand(3, 13)), r = math.Rand(0, 6.28), vr = math.Rand(-14, 14),
            }
        end
    end)
    Cue("whoosh", LEAVE_SPLIT + 0.08, function() surface.PlaySound("weapons/iceaxe/iceaxe_swing1.wav") end)

    -- words: each letter drops away as the logo takes off
    for _, wd in ipairs(self.LeaveWords or {}) do
        surface.SetFont("FracMM_Button")
        local total = SpacedWidth(wd.text, "FracMM_Button", 0)
        local x = wd.x - total / 2
        local ci = 0
        for _, code in utf8.codes(wd.text) do
            local ch = utf8.char(code)
            local cw = surface.GetTextSize(ch)
            ci = ci + 1
            local tt = age - (wd.i * 0.02 + ci * 0.01)
            if ch ~= " " then
                if tt < 0 then
                    draw.SimpleText(ch, "FracMM_Button", x + cw / 2, wd.y, Color(210, 210, 210), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                else
                    local fall = 0.5 * SY(3200) * tt * tt
                    local a = math.max(0, 1 - tt / 0.4)
                    local rot = (((ci * 37 + wd.i * 11) % 9) - 4) * 70 * tt
                    local mm = Matrix()
                    mm:Translate(Vector(x + cw / 2, wd.y + fall, 0))
                    mm:Rotate(Angle(0, rot, 0))
                    cam.PushModelMatrix(mm, true)
                    draw.SimpleText(ch, "FracMM_Button", 0, 0, Color(210, 210, 210, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    cam.PopModelMatrix()
                end
            end
            x = x + cw
        end
    end

    local hasLogo = LogoMat and not LogoMat:IsError()
    local from, to = self.LeaveFrom, self.LeaveTo

    if age < LEAVE_SPLIT then
        -- the screen goes black behind the logo
        surface.SetDrawColor(0, 0, 0, 255 * EOut(age / 0.38))
        surface.DrawRect(0, 0, w, h)

        local land = age - LEAVE_LOCK
        local sh = land > 0 and SY(9) * math.max(0, 1 - land / 0.22) or 0
        local jx, jy = math.Rand(-sh, sh), math.Rand(-sh, sh)
        local function LogoAt(tt)
            local p = BackOut(tt / LEAVE_LOCK)
            return Lerp(p, from.cx, to.cx), Lerp(p, from.cy, to.cy), Lerp(p, from.w, to.w), Lerp(p, from.h, to.h)
        end
        if hasLogo then
            if land > 0 and land < 0.35 then
                SoftGlow(w / 2, h / 2, to.w * 0.55, 110 * (1 - land / 0.35))
            end
            surface.SetMaterial(LogoMat)
            if land < 0 then
                -- motion trail on the way in
                for g = 3, 1, -1 do
                    local cx, cy, lw, lh = LogoAt(age - g * 0.03)
                    surface.SetDrawColor(255, 255, 255, 50 / g)
                    surface.DrawTexturedRect(cx - lw / 2, cy - lh / 2, lw, lh)
                end
            end
            local cx, cy, lw, lh = LogoAt(age)
            surface.SetDrawColor(255, 255, 255, 255)
            surface.DrawTexturedRect(cx - lw / 2 + jx, cy - lh / 2 + jy, lw, lh)
        end
        if land > 0 and land < 0.4 then
            Ellipse(w / 2, h / 2, to.w * 0.45 + land * SY(1500), 0.3, 200 * (1 - land / 0.4))
        end
        -- the crack runs out from the centre, across the logo and the black
        local c = EOut((land - 0.05) / (LEAVE_SPLIT - LEAVE_LOCK - 0.08))
        if c > 0 then
            CrackLine(self.LeaveCrack, w, c, jx, jy, 255)
            -- light leaking through it just before it gives
            local leak = math.Clamp((age - (LEAVE_SPLIT - 0.12)) / 0.12, 0, 1)
            if leak > 0 then SoftGlow(w / 2, h / 2, to.w * 0.35, 90 * leak) end
        end
    else
        local s = age - LEAVE_SPLIT
        -- pop open a crack's width, hang for a beat, then fly apart
        local pop = EOut(s / 0.07) * SY(12)
        local fly = EIn(math.max(0, s - 0.08) / (LEAVE_TOTAL - LEAVE_SPLIT - 0.1))
        local off = pop + fly * h * 0.8
        local rot = fly * 5 + EOut(s / 0.07) * 0.5
        local slide = fly * SY(70)

        -- light floods through the gap
        local flash = math.max(0, 1 - s / 0.3)
        if flash > 0 then
            surface.SetDrawColor(255, 255, 255, 235 * flash * flash)
            surface.DrawRect(0, 0, w, h)
        end

        self:DrawLeavePiece(w, h, true, -off, -rot, -slide, s)
        self:DrawLeavePiece(w, h, false, off, rot, slide, s)

        -- shards
        draw.NoTexture()
        for _, sh in ipairs(self.LeaveShards or {}) do
            local a = math.max(0, 1 - s / 0.6)
            if a > 0 then
                local px = sh.x + sh.vx * s
                local py = sh.y + sh.vy * s + 0.5 * SY(1600) * s * s
                local r = sh.r + sh.vr * s
                local c, sn = math.cos(r), math.sin(r)
                local function P(lx, ly) return { x = px + lx * c - ly * sn, y = py + lx * sn + ly * c } end
                surface.SetDrawColor(255, 255, 255, 235 * a)
                surface.DrawPoly({ P(0, -sh.sz), P(sh.sz * 0.8, sh.sz * 0.6), P(-sh.sz * 0.7, sh.sz * 0.5) })
            end
        end
    end
    DisableClipping(old)
end
function PANEL:Close()
    if self.Closing or self.Exploding or self.Leaving then return end
    self.Closing = true
    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(false)
    self:AlphaTo(0, 0.12, 0, function() if IsValid(self) then self:Remove() end end)
    StopMusic() -- a menu opened right after (e.g. Settings) starts its own track
end

vgui.Register("ZMainMenu", PANEL, "EditablePanel")

hook.Add("OnPauseMenuShow", "OpenMainMenu", function()
    local run = hook.Run("OnShowZCityPause")
    if run ~= nil then
        return run
    end

    if MainMenu and IsValid(MainMenu) and (MainMenu.Exploding or MainMenu.Leaving) then return false end
    if MainMenu and IsValid(MainMenu) then
        -- a sub-menu just closed on this same Esc and reopened us: stay open
        if RealTime() - (MainMenu.OpenTime or 0) < 0.35 then return false end
        -- a panel open inside the menu (Achievements, Player Stats...): back out of it
        if IsValid(MainMenu.Sub) then
            if hg.FracReturnCrack then hg.FracReturnCrack() end
            MainMenu:CloseSub()
            return false
        end
        MainMenu:Close()
        -- Esc back into the game: the menu music starts over next time
        local lib = Lib()
        if lib and lib.Music and lib.Music.ResetAll then lib.Music.ResetAll() end
        MainMenu = nil
        return false
    end

    MainMenu = vgui.Create("ZMainMenu")
    MainMenu:MakePopup()
    return false
end)
