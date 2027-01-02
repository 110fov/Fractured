-- Fractured pause / main menu.
--
-- The game behind it goes dark and out of focus, you stand on the right in one
-- hard light, and the choices are a plain list on the left. Pointing at one
-- paints a brush stroke behind it. Looks and motion come from hg.Kit
-- (autorun/aa_frac_uikit.lua), music from the settings menu (UI.Music).
--
-- Menu options are listed top to bottom in `Selects`:
--   Title        text on the button
--   Func         function(menu, panel, button) run on click
--   Panel        true = opens beside the list
--   Track        music track name from UI.Music.Tracks (defaults to the lowercased title,
--                e.g. "loadout"); if no such track exists the current music keeps playing
--   FullScreen   with Panel: opens as its own screen over the whole menu instead of beside it
--   Small        one of the quiet ones at the bottom
--   Roles        extra choices that slide out beside the button on hover

DISCORD_URL = "https://discord.gg/XT4A8RMyJN" -- the Fractured server

-- closes this menu behind the black sheet and opens another one there
local function Go(menu, open)
    if menu.Closing then return end
    hg.Kit.GoTo(menu, open)
end

local Selects = {
    { Title = "Return", Func = function(menu)
        if not menu.Closing then hg.Kit.GoBack(menu, false) end
    end },
    { Title = "Appearance", Func = function(menu)
        if hg.OpenAppearanceMenu then return Go(menu, function() hg.OpenAppearanceMenu({ fromPause = true }) end) end
        menu:OpenSub({ Title = "Appearance", Panel = true, Func = function(_, p) hg.CreateApperanceMenu(p) end })
    end },
    { Title = "Loadout", Func = function(menu)
        if hg.OpenLoadoutMenu then return Go(menu, function() hg.OpenLoadoutMenu({ fromPause = true }) end) end
        menu:OpenSub({ Title = "Loadout", Panel = true, Func = function(_, p) if hg.DrawLoadoutMenu then hg.DrawLoadoutMenu(p) end end })
    end },
    { Title = "Skills", Func = function(menu)
        if hg.OpenSkillsMenu then Go(menu, function() hg.OpenSkillsMenu({ fromPause = true }) end) end
    end },
    { Title = "Achievements", Panel = true, Func = function(menu, pp) hg.DrawAchievmentsMenu(pp) end },
    { Title = "Player Stats", Panel = true, Func = function(menu, pp)
        if hg.DrawPlayerStats then hg.DrawPlayerStats(pp) else menu:Close() RunConsoleCommand("hg_xp") end
    end },
    { Title = "Discoveries", Func = function(menu)
        if hg.OpenDiscoveriesMenu then Go(menu, function() hg.OpenDiscoveriesMenu({ fromPause = true }) end) end
    end },
    { Title = "Keybinds", Func = function(menu)
        if hg.OpenSettingsMenu then Go(menu, function() hg.OpenSettingsMenu({ fromPause = true, category = "Keybinds" }) end) end
    end },
    { Title = "Settings", Func = function(menu)
        -- full-screen menu (cl_settings_menu.lua); "hg_settings_legacy 1" brings back the old panel
        local legacy = GetConVar("hg_settings_legacy")
        if hg.OpenSettingsMenu and not (legacy and legacy:GetBool()) then
            return Go(menu, function() hg.OpenSettingsMenu({ fromPause = true }) end)
        end
        menu:OpenSub({ Title = "Settings", Panel = true, Func = function(_, p) hg.DrawSettings(p) end })
    end },
    { Title = "Credits", Func = function(menu)
        if hg.OpenCreditsMenu then Go(menu, function() hg.OpenCreditsMenu({ fromPause = true }) end) end
    end },
    { Title = "Discord", Small = true, Func = function(menu)
        if hg.OpenDiscordMenu then return Go(menu, function() hg.OpenDiscordMenu({ fromPause = true }) end) end
        menu:Close()
        gui.OpenURL(DISCORD_URL)
    end },
    { Title = "Main Menu", Small = true, Func = function(menu) menu:Leave() end },
    { Title = "Disconnect", Small = true, Func = function(menu) menu:Quit() end },
}

---------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------

local function U(n) return math.floor(n * ScrH() / 1080) end
local function Lib() return hg.settingsUI end -- settings menu file provides the music

local Pluv = Material("pluv/pluvkid.jpg")
local SLOGAN = "As reality shatters around us"

local LOGO_PATH = "fractured/logo.png" -- in the "fractured content" addon
local LogoMat = Material(LOGO_PATH, "smooth mips")

-- the logo, `lw` wide, top left corner at x, y; plain text if the file is missing
local function DrawLogo(x, y, lw, a)
    if LogoMat:IsError() then
        draw.SimpleText("FRACTURED", "FracK_Title", x, y, Color(236, 236, 236, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        return
    end
    -- the engine can report resampled sizes, so the real 4:1 is fixed here
    render.PushFilterMag(TEXFILTER.ANISOTROPIC)
    render.PushFilterMin(TEXFILTER.ANISOTROPIC)
    surface.SetMaterial(LogoMat)
    surface.SetDrawColor(255, 255, 255, a)
    surface.DrawTexturedRect(math.Round(x), math.Round(y), math.Round(lw), math.Round(lw / 4))
    render.PopFilterMin()
    render.PopFilterMag()
end

-- leaving: the logo sits across the seam of the two black halves and is torn in
-- two with them
local function LogoOnSeam(note)
    return function(w, h, go, k)
        local lw = U(900)
        local a = 255 * math.Clamp((k - 0.55) / 0.45, 0, 1)
        if go > 0 and a <= 0 then return end
        render.SetScissorRect(0, 0, w, h / 2 - go, true)
        DrawLogo(w / 2 - lw / 2, h / 2 - lw / 8 - go, lw, a)
        render.SetScissorRect(0, h / 2 + go, w, h, true)
        DrawLogo(w / 2 - lw / 2, h / 2 - lw / 8 + go, lw, a)
        if note then
            draw.SimpleText(note, "FracK_Text", w / 2, h / 2 + lw / 8 + U(20) + go, Color(170, 166, 160, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        end
        render.SetScissorRect(0, 0, 0, 0, false)
    end
end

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
    local K = hg.Kit
    self:SetPos(0, 0)
    self:SetSize(w, h)
    self.madeW, self.madeH = w, h
    self.OpenTime = RealTime()
    self.fade0 = K.Covered() -- came from another menu: already dark, nothing to fade in
    if not self.fade0 then
        self:SetAlpha(0)
        self:AlphaTo(255, 0.15, 0)
    end
    if hg.PluvTown and hg.PluvTown.Active then self.SelectedPluv = table.Random(hg.PluvTown.PluvMats) end

    self.side = 0 -- 0 = just the menu, 1 = a panel is open beside the list
    self.mx = math.floor(w * 0.075)

    local small = 0
    for _, opt in ipairs(Selects) do if opt.Small then small = small + 1 end end
    local top, bottom = U(318), h - U(56)
    local bigH = math.min(U(58), math.floor((bottom - top - U(26) - small * U(38)) / math.max(#Selects - small, 1)))

    local col = vgui.Create("EditablePanel", self)
    col:SetPos(self.mx - U(18), top)
    col:SetSize(math.max(U(420), math.floor(w * 0.2)), bottom - top)
    self.Col = col

    self.Buttons = {}
    local y = 0
    for i, opt in ipairs(Selects) do
        if opt.Small and not (Selects[i - 1] or opt).Small then y = y + U(26) end
        y = y + self:AddButton(col, opt, i, y, opt.Small and U(38) or bigH)
    end
    PlayMusic("main")
end

function PANEL:AddButton(parent, opt, index, y, tall)
    local menu, K = self, hg.Kit
    local btn = K.Button(parent, {
        text = opt.Title,
        font = opt.Small and "FracK_Num" or "FracK_Head",
        tall = tall,
        delay = 0.08 + index * 0.035,
        on = function() return menu.Current ~= nil and menu.Current.Title == opt.Title end,
        click = function(b) menu:Select(opt, b) end,
    })
    btn.opt = opt
    -- the list slides in one after the other
    local from = -U(60)
    btn:SetPos(menu.fade0 and 0 or from, y)
    if not menu.fade0 then
        btn:SetAlpha(0)
        btn:AlphaTo(255, 0.22, 0.03 + index * 0.025)
        btn:MoveTo(0, y, 0.32, 0.03 + index * 0.025, 0.3)
    end
    self.Buttons[#self.Buttons + 1] = btn

    -- extra choices (opt.Roles) slide out to the right on hover
    if opt.Roles then
        btn.roleK, btn.roles = 0, {}
        local x0 = btn:GetWide()
        for r, role in ipairs(opt.Roles) do
            local rb = K.Button(btn, { text = role.Title, font = "FracK_Num", tall = tall, click = function()
                menu:Close()
                hg.SelectPlayerRole(nil, role.Role)
            end })
            btn.roles[r] = rb
            btn:SetWide(btn:GetWide() + rb:GetWide())
        end
        function btn:Think()
            local hot = self:IsHovered() or self:IsChildHovered()
            self.roleK = K.To(self.roleK, hot and 1 or 0, 10)
            local x = x0 - U(18) * (1 - self.roleK)
            for _, rb in ipairs(self.roles) do
                rb:SetPos(math.Round(x), 0)
                rb:SetAlpha(255 * self.roleK)
                rb:SetMouseInputEnabled(self.roleK > 0.3)
                x = x + rb:GetWide()
            end
        end
    end
    return tall
end

-- what a click on a menu option does
function PANEL:Select(opt, btn)
    if self.Closing then return end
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

    local pp = vgui.Create("EditablePanel", self)
    if opt.FullScreen then
        -- its own screen: covers everything and hides the menu column until closed
        pp:SetPos(0, 0)
        pp:SetSize(ScrW(), ScrH())
        pp:MoveToFront()
        if IsValid(self.Col) then self.Col:SetVisible(false) end
    else
        local leftArea = ScreenScale(191)
        pp:SetPos(leftArea, 0)
        pp:SetSize(ScrW() - leftArea, ScrH())
        -- comes in from the right as the figure steps back into the dark
        pp:SetX(leftArea + U(60))
        pp:MoveTo(leftArea, 0, 0.3, 0, 0.3)
    end
    self.Sub = pp
    self.Current = opt

    opt.Func(self, pp)
    PlayMusic(TrackFor(opt))
end

function PANEL:CloseSub(switching)
    if IsValid(self.Sub) then
        local old = self.Sub
        old:SetMouseInputEnabled(false)
        old:Stop()
        old:AlphaTo(0, 0.14, 0, function() if IsValid(old) then old:Remove() end end)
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

local BlurMat = Material("pp/blurscreen")
local BLUR_AMOUNT = 14
local BLUR_PASSES = { [0] = 1, [1] = 3, [2] = 5 }
local RenderQuality = CreateClientConVar("hg_menu_render_quality", "1", true, false,
    "Pause menu render quality: 0 = low, 1 = balanced, 2 = original", 0, 2)
local WARM = Color(225, 214, 196)
local CREDIT = "Built on Z-City by uzelezz, Sadsalat, Mr.Point, Zac90, Deka and Mannytko"
local INFO_FONTS = { "FracK_Note", "FracK_Note", "FracK_Text" }
local INFO_HEIGHTS = { 22, 28, 22 }

-- Keep the draw order unchanged; update all animation values once per frame.
function PANEL:UpdatePaintState(w, h)
    local K = hg.Kit
    local age = RealTime() - (self.OpenTime or 0)
    local fade = self.fade0 and 1 or math.Clamp(age / 0.4, 0, 1)
    self.side = K.To(self.side, (self.Current and not self.Current.FullScreen) and 1 or 0, 8)
    local side = K.InOut(self.side)

    local mx, my = gui.MousePos()
    self.turn = K.To(self.turn or 0, math.Clamp(mx / w - 0.5, -0.5, 0.5), 4)
    self.lift = K.To(self.lift or 0, math.Clamp(my / h - 0.5, -0.5, 0.5), 4)

    return age, fade, side
end

function PANEL:PaintBackground(w, h, fade, side, quality)
    local K = hg.Kit
    -- Every pass samples the preceding one. Keep that intact, but do fewer
    -- full-screen copies on balanced/low. A fully transparent blur is pointless.
    if fade > 0 then
        local passes = BLUR_PASSES[quality]
        surface.SetMaterial(BlurMat)
        surface.SetDrawColor(255, 255, 255, 255)
        for i = 1, passes do
            BlurMat:SetFloat("$blur", BLUR_AMOUNT * fade * i / passes)
            BlurMat:Recompute()
            render.UpdateScreenEffectTexture()
            surface.DrawTexturedRect(0, 0, w, h)
        end
    end

    surface.SetDrawColor(0, 0, 0, (150 + 65 * side) * fade)
    surface.DrawRect(0, 0, w, h)
    K.Grad("l", 0, 0, w * 0.62, h, 0, 0, 0, 235 * fade)
    K.Grad("d", 0, h * 0.45, w, h * 0.55, 0, 0, 0, 235 * fade)
    K.Grad("u", 0, 0, w, h * 0.3, 0, 0, 0, 150 * fade)
end

function PANEL:PaintPortrait(w, h, age, fade, side, quality)
    local K = hg.Kit
    local lit = 1 - side
    if lit > 0.01 then
        K.Glow(w * 0.73, h * 0.45, w * 0.3, h * 0.7, 120, 114, 106, 60 * lit)
        local you = self.You or { span = 68, z = 41, tint = WARM, look = true }
        self.You = you
        you.light, you.yaw, you.nod = lit, 27 - self.turn * 18, self.lift * 10
        local t = age - (self.fade0 and 0.22 or 0.1)
        local x = w * 0.48 + U(40) * side
        if quality == 0 then
            -- Low: one model draw, no expensive entrance/periodic glitch.
            if t > 0 then K.Person(x, 0, w * 0.5, h, you) end
        else
            -- Balanced uses the optional composited glitch in the shared kit.
            -- Other PersonIn callers retain the original rendering path.
            you.fastGlitch = quality == 1
            K.PersonIn(t, x, 0, w * 0.5, h, you)
        end
        K.Grad("d", 0, h * 0.62, w, h * 0.38, 0, 0, 0, 255 * lit)
    end
    K.Motes(w * 0.4, 0, w * 0.6, h, 26, 34 * fade * lit)
end

function PANEL:PaintBrand(age, side)
    local K = hg.Kit
    local lw = Lerp(side, U(620), U(400))
    local a = 255 * (self.fade0 and 1 or K.Out(age / 0.5))
    local x, y = self.mx - lw * 0.043 - self.turn * U(8), U(92) - self.lift * U(6)
    DrawLogo(x, y, lw, a)
    draw.SimpleText(K.Say("menu slogan", SLOGAN, 0.25, 0.7), side > 0.5 and "FracK_Text" or "FracK_Large",
        self.mx, y + lw / 4 + U(14), Color(176, 171, 163, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    if self.SelectedPluv then
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(self.SelectedPluv or Pluv)
        surface.DrawTexturedRect(x + lw + U(20), y + U(20), U(105), U(80))
    end
end

-- Cache text measurement and the fitted host name; update server info four
-- times per second (also immediately after a size change).
function PANEL:GetPaintInfo(w, h, room)
    local now = RealTime()
    local info = self.PaintInfo
    if info and info.w == w and info.h == h and info.room == room and now < info.nextUpdate then
        return info
    end

    if not info or info.w ~= w or info.h ~= h or info.room ~= room then
        info = { w = w, h = h, room = room, lines = {}, widths = {} }
        self.PaintInfo = info
    end
    local count = player.GetCount()
    local version = hg.Version or ""
    local mapLine = game.GetMap() .. ", " .. count .. (count == 1 and " player" or " players")
    local function UpdateLine(i, text)
        if info.lines[i] == text then return end
        info.lines[i] = text
        surface.SetFont(INFO_FONTS[i])
        info.widths[i] = surface.GetTextSize(text)
    end
    UpdateLine(1, version)
    UpdateLine(2, CREDIT)
    UpdateLine(3, mapLine)
    local host = GetHostName()
    if host ~= info.host or not info.fittedHost then
        info.host = host
        info.fittedHost = hg.Kit.Fit(host, "FracK_Large", math.min(w * 0.4, room))
    end
    info.nextUpdate = now + 0.25
    return info
end

function PANEL:PaintServerInfo(w, h, fade, side)
    local ia = 1 - side
    if ia <= 0.01 then return end
    local rx, ry = w - U(56), h - U(48)
    local room = rx - self.mx - U(230)
    local info = self:GetPaintInfo(w, h, room)
    for i, text in ipairs(info.lines) do
        if text ~= "" and info.widths[i] < room then
            draw.SimpleText(text, INFO_FONTS[i], rx, ry,
                Color(170, 165, 157, (i == 3 and 220 or 110) * ia * fade),
                TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
            ry = ry - U(INFO_HEIGHTS[i])
        end
    end
    draw.SimpleText(hg.Kit.Say("menu host", info.fittedHost, 0.5), "FracK_Large",
        rx, ry - U(6), Color(230, 226, 217, 240 * ia * fade), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
end

function PANEL:Paint(w, h)
    if w < 1 or h < 1 then return end
    local quality = math.Clamp(RenderQuality:GetInt(), 0, 2)
    local age, fade, side = self:UpdatePaintState(w, h)
    self:PaintBackground(w, h, fade, side, quality)
    self:PaintPortrait(w, h, age, fade, side, quality)
    self:PaintBrand(age, side)
    self:PaintServerInfo(w, h, fade, side)
    hg.Kit.Grain(0, 0, w, h, 4 * fade)
end

---------------------------------------------------------------------------
-- Disconnect: two black halves shut over the game, then we're gone
---------------------------------------------------------------------------
function PANEL:Quit()
    if self.Closing then return end
    self.Closing = true
    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(false)
    StopMusic()
    surface.PlaySound("physics/concrete/concrete_impact_soft1.wav")
    hg.Kit.Swap(function()
        -- a moment to read it (and to let the music go)
        timer.Create("FracMenuDisconnect", 0.7, 1, function() RunConsoleCommand("disconnect") end)
    end, { slam = true, hold = 6, draw = LogoOnSeam("Disconnecting") })
end

---------------------------------------------------------------------------
-- Main Menu: the halves shut with the logo across them, the game's own menu
-- opens behind, and they are torn apart again to show it
---------------------------------------------------------------------------
function PANEL:Leave()
    if self.Closing then return end
    self.Closing = true
    self:SetKeyboardInputEnabled(false)
    self:SetMouseInputEnabled(false)
    surface.PlaySound("physics/concrete/concrete_impact_soft1.wav")
    hg.Kit.Swap(function()
        local lib = Lib()
        if lib and lib.Music and lib.Music.ResetAll then lib.Music.ResetAll() else StopMusic() end
        gui.ActivateGameUI()
        if IsValid(self) then
            self.hgFadeDone = true
            self:Remove()
        end
        if MainMenu == self then MainMenu = nil end
    end, { slam = true, hold = 0.5, draw = LogoOnSeam() })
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

-- the window of the game got another size while the menu was open: it is laid out anew
hook.Add("OnScreenSizeChanged", "FracMenuSize", function()
    timer.Create("FracMenuSize", 0.15, 1, function()
        local old = MainMenu
        if not IsValid(old) or old.Closing or old.madeW == ScrW() and old.madeH == ScrH() then return end -- (its own size is stretched by the game)
        MainMenu = vgui.Create("ZMainMenu")
        MainMenu:MakePopup()
        old.hgFadeDone = true
        old:Remove()
    end)
end)

hook.Add("OnPauseMenuShow", "OpenMainMenu", function()
    local run = hook.Run("OnShowZCityPause")
    if run ~= nil then
        return run
    end

    if hg.Kit.Swapping() then return false end -- on the way to another menu
    if MainMenu and IsValid(MainMenu) then
        -- a sub-menu just closed on this same Esc and reopened us: stay open
        if RealTime() - (MainMenu.OpenTime or 0) < 0.35 then return false end
        -- a panel open inside the menu (Achievements, Player Stats...): back out of it
        if IsValid(MainMenu.Sub) then
            MainMenu:CloseSub()
            return false
        end
        -- Esc back into the game: the menu music starts over next time
        if not MainMenu.Closing then hg.Kit.GoBack(MainMenu, false) end
        MainMenu = nil
        return false
    end

    MainMenu = vgui.Create("ZMainMenu")
    MainMenu:MakePopup()
    return false
end)
