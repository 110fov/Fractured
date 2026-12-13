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
    { Title = "Discord", Func = function(menu) menu:Close() gui.OpenURL(DISCORD_URL) end },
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
    self.lastLogo = { cx = cx, cy = logoY, w = logoW, h = logoH }
    if self.Exploding then
        self:DrawExplosion(w, h, t)
        return
    end
    if self.Leaving then
        self:DrawLeave(w, h, t)
        return
    end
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

---------------------------------------------------------------------------
-- Disconnect: the menu charges up, cracks, and blows apart. The logo breaks
-- into tiles, every word bursts into spinning letters, glass and sparks fly,
-- the screen shakes, everything burns out to black, then we disconnect.
---------------------------------------------------------------------------

local EXPLODE_CHARGE = 0.45  -- cracks spreading before the blast
local EXPLODE_TOTAL = 3.2    -- disconnect at this point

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
    for i = 1, 120 do
        local a = math.Rand(0, math.pi * 2)
        local sp = SY(math.Rand(600, 3000))
        pieces[#pieces + 1] = { kind = "spark", x = ox, y = oy, vx = math.cos(a) * sp, vy = math.sin(a) * sp, life = math.Rand(0.3, 1.1), r = 0, vr = 0, s = 1, vs = 0 }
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
    timer.Simple(EXPLODE_CHARGE * 0.5, function() surface.PlaySound("physics/glass/glass_impact_bullet4.wav") end)
    timer.Simple(EXPLODE_CHARGE, function()
        surface.PlaySound("ambient/explosions/explode_4.wav")
        surface.PlaySound("ambient/explosions/explode_8.wav")
        surface.PlaySound("physics/glass/glass_largesheet_break1.wav")
        timer.Simple(0.25, function() surface.PlaySound("physics/glass/glass_largesheet_break" .. math.random(2, 3) .. ".wav") end)
        timer.Simple(0.6, function() surface.PlaySound("physics/glass/glass_pottery_break" .. math.random(1, 4) .. ".wav") end)
        surface.PlaySound("physics/glass/glass_sheet_break" .. math.random(1, 3) .. ".wav")
        util.ScreenShake(LocalPlayer():GetPos(), 12, 30, 1.2, 500)
    end)
    timer.Simple(EXPLODE_TOTAL, function() RunConsoleCommand("disconnect") end)
end

function PANEL:DrawExplosion(w, h, now)
    local age = now - self.Exploding
    local dt = math.min(FrameTime(), 1 / 30)
    local ox, oy = self.ExplodeX, self.ExplodeY
    local blast = age - EXPLODE_CHARGE
    local old = DisableClipping(true)

    -- shake: builds during the charge, hardest at the blast, then settles
    local shake = (blast < 0) and (age / EXPLODE_CHARGE) * SY(5) or SY(26) * math.exp(-blast * 3.2)
    local sx, sy = math.Rand(-1, 1) * shake, math.Rand(-1, 1) * shake
    local m = Matrix()
    m:Translate(Vector(sx, sy, 0))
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
                draw.SimpleText(b.opt.Title, "FracMM_Button", bx + b:GetWide() / 2 + math.Rand(-j, j), by + b:GetTall() / 2 + math.Rand(-j, j), Color(220, 220, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end
        local glow = SY(60 + 260 * k)
        surface.SetMaterial(Material("gui/center_gradient"))
        surface.SetDrawColor(255, 255, 255, 120 * k)
        surface.DrawTexturedRect(ox - glow, oy - glow, glow * 2, glow * 2)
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
    surface.DrawRect(-SY(40), -SY(40), w + SY(80), h + SY(80))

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
            p.vy = p.vy + grav * dt * (p.kind == "spark" and 0.3 or 1)
            p.vx = p.vx * (1 - dt * 0.6)
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            p.r = p.r + p.vr * dt
            p.s = math.max(0.05, p.s + p.vs * dt)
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
    local dark = math.Clamp((blast - 1.5) / (EXPLODE_TOTAL - EXPLODE_CHARGE - 1.8), 0, 1)
    surface.SetDrawColor(0, 0, 0, 255 * dark)
    surface.DrawRect(0, 0, w, h)
    if dark > 0.6 then
        local a = math.Clamp((dark - 0.6) / 0.3, 0, 1) * math.Clamp((EXPLODE_TOTAL - age) / 0.3, 0, 1)
        draw.SimpleText("disconnecting", "FracMM_Splash", w / 2, h / 2, Color(160, 160, 160, 200 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    DisableClipping(old)
end

---------------------------------------------------------------------------
-- Main Menu: a quieter exit. The logo cracks and its halves part, the words
-- drop away letter by letter, black shutters close with a crack of light,
-- then the game's own menu opens.
---------------------------------------------------------------------------

local LEAVE_TOTAL = 1.05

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
    surface.PlaySound("physics/glass/glass_sheet_step" .. math.random(1, 4) .. ".wav")
    timer.Simple(0.62, function() surface.PlaySound("physics/glass/glass_impact_hard" .. math.random(1, 3) .. ".wav") end)
    local menu = self
    timer.Simple(LEAVE_TOTAL, function()
        local lib = Lib()
        if lib and lib.Music and lib.Music.ResetAll then lib.Music.ResetAll() else StopMusic() end
        gui.ActivateGameUI()
        if IsValid(menu) then menu:Remove() end
        if MainMenu == menu then MainMenu = nil end
    end)
end

function PANEL:DrawLeave(w, h, now)
    local age = now - self.Leaving
    local D = Lib() and Lib().Draw
    local function E(x) x = math.Clamp(x, 0, 1) return D and D.EaseOut(x) or x end
    local old = DisableClipping(true)

    -- logo: a crack runs across, then the halves pull apart
    local lg = self.lastLogo
    if lg and LogoMat and not LogoMat:IsError() then
        local crack = E(age / 0.18)
        local part = E((age - 0.15) / 0.55)
        local fade = 1 - math.Clamp((age - 0.25) / 0.45, 0, 1)
        local x0, y0 = lg.cx - lg.w / 2, lg.cy - lg.h / 2
        surface.SetMaterial(LogoMat)
        surface.SetDrawColor(255, 255, 255, 255 * fade)
        surface.DrawTexturedRectUV(x0 - part * SY(14), y0 - part * SY(60), lg.w, lg.h * 0.5, 0, 0, 1, 0.5)
        surface.DrawTexturedRectUV(x0 + part * SY(14), y0 + lg.h * 0.5 + part * SY(60), lg.w, lg.h * 0.5, 0, 0.5, 1, 1)
        local cy = lg.cy
        surface.SetDrawColor(255, 255, 255, 230 * (1 - part))
        local x1 = x0 - SY(30)
        local x2 = x1 + (lg.w + SY(60)) * crack
        surface.DrawRect(x1, cy - 1, x2 - x1, 2)
    end

    -- words: each letter scrambles a moment then drops
    for _, wd in ipairs(self.LeaveWords or {}) do
        surface.SetFont("FracMM_Button")
        local total = SpacedWidth(wd.text, "FracMM_Button", 0)
        local x = wd.x - total / 2
        local ci = 0
        for _, code in utf8.codes(wd.text) do
            local ch = utf8.char(code)
            local cw = surface.GetTextSize(ch)
            ci = ci + 1
            local tt = age - (wd.i * 0.022 + ci * 0.012)
            if ch ~= " " then
                if tt < 0 then
                    draw.SimpleText(ch, "FracMM_Button", x + cw / 2, wd.y, Color(210, 210, 210), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                else
                    local fall = 0.5 * SY(3200) * tt * tt
                    local a = math.max(0, 1 - tt / 0.45)
                    local rot = (((ci * 37 + wd.i * 11) % 9) - 4) * 70 * tt
                    local m = Matrix()
                    m:Translate(Vector(x + cw / 2, wd.y + fall, 0))
                    m:Rotate(Angle(0, rot, 0))
                    cam.PushModelMatrix(m, true)
                    draw.SimpleText(ch, "FracMM_Button", 0, 0, Color(210, 210, 210, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    cam.PopModelMatrix()
                end
            end
            x = x + cw
        end
    end

    -- shutters close from top and bottom, a line of light where they meet
    local close = E((age - 0.3) / 0.32)
    local half = h / 2 * close
    surface.SetDrawColor(0, 0, 0, 255)
    surface.DrawRect(0, 0, w, half)
    surface.DrawRect(0, h - half, w, half)
    if close > 0 then
        surface.SetMaterial(grad_d)
        surface.SetDrawColor(0, 0, 0, 200 * close)
        surface.DrawTexturedRect(0, half, w, SY(120))
        surface.SetMaterial(grad_u)
        surface.DrawTexturedRect(0, h - half - SY(120), w, SY(120))
    end
    local seam = math.Clamp((age - 0.58) / 0.08, 0, 1) * (1 - math.Clamp((age - 0.7) / 0.3, 0, 1))
    if seam > 0 then
        local lw = w * (0.2 + 0.8 * math.Clamp((age - 0.58) / 0.12, 0, 1))
        surface.SetMaterial(Material("gui/center_gradient"))
        surface.SetDrawColor(255, 255, 255, 255 * seam)
        surface.DrawTexturedRect(w / 2 - lw / 2, h / 2 - SY(40), lw, SY(80))
        surface.SetDrawColor(255, 255, 255, 255 * seam)
        surface.DrawRect(w / 2 - lw / 2, h / 2 - 1, lw, 2)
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
