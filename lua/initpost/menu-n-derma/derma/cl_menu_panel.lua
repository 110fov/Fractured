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

DISCORD_URL = "https://discord.gg/475EmEdTgH"

local Selects = {
    { Title = "Return", Func = function(menu)
        if hg.FracReturnCrack then hg.FracReturnCrack() end
        menu:Close()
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
    { Title = "Discord", Func = function(menu) menu:Close() gui.OpenURL(DISCORD_URL) end },
    { Title = "Main Menu", Func = function(menu) gui.ActivateGameUI() menu:Close() end },
    { Title = "Disconnect", Func = function() RunConsoleCommand("disconnect") end },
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
        menu:Select(opt)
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
function PANEL:Select(opt)
    if opt.Panel then
        self:OpenSub(opt)
    else
        opt.Func(self)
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
    surface.SetDrawColor(255, 255, 255, a)
    surface.DrawTexturedRect(math.Round(cx - lw / 2), math.Round(cy - lh / 2 - drop), math.Round(lw), math.Round(lh))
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

function PANEL:Paint(w, h)
    local t = RealTime()
    local age = t - (self.OpenTime or t)
    local fade = math.Clamp(age / 0.4, 0, 1)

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

    DrawVignette(w, h, age, t)
    if self.Decor then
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
    self:DrawLogo(cx, logoY, logoW, age)
    local fullW, scale = logoW, 1
    if self.SelectedPluv then
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(self.SelectedPluv or Pluv)
        surface.DrawTexturedRect(cx - fullW * scale * 0.55 - SX(110), logoY - SY(40), SX(105), SY(80))
    end    -- splash line under the logo
    local splash = (self.SplashSc and lib.ScrambleText(self.SplashSc)) or self.Splash
    draw.SimpleText(splash, "FracMM_Splash", cx, logoY + logoH * 0.47, col_splash, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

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

function PANEL:Close()
    if self.Closing then return end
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

    if MainMenu and IsValid(MainMenu) then
        MainMenu:Close()
        MainMenu = nil
        return false
    end

    MainMenu = vgui.Create("ZMainMenu")
    MainMenu:MakePopup()
    return false
end)
