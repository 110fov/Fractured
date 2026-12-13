-- Full-screen Fractured menus opened from the pause menu (Appearance, Credits,
-- Discoveries...). Each one closes the pause menu, plays its own track and goes
-- back to the pause menu on Return / Esc - same rules as Settings and Loadout.
--
--   local scr = hg.FracScreen({
--       title = "CREDITS",            -- big heading, decodes from gibberish
--       subtitle = "...",             -- small line under it (optional)
--       track = "credits",            -- UI.Music track name (optional)
--       fromPause = true,             -- reopen the pause menu when leaving
--   })
--   scr.Content  -- panel to build the menu in (below the heading, above Return)

if not hg then return end

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
    local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local function mk(name, size, weight)
        surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
    end
    mk("FracScr_Title", 64, 500)
    mk("FracScr_Sub", 20, 400)
    mk("FracScr_Button", 24, 400)
    mk("FracScr_Body", 26, 400)
    mk("FracScr_Small", 18, 400)
    mk("FracScr_Big", 44, 500)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracScreens_Fonts", Fonts)

-- gibberish decode helpers (settings menu's), safe if that file isn't loaded
function hg.FracScramble(text)
    local UI = hg.settingsUI
    if UI and UI.NewScramble then return UI.NewScramble(text) end
    return { text = text }
end
function hg.FracScrambleStart(sc, delay, dur)
    local UI = hg.settingsUI
    if UI and UI.StartScramble and sc.chars ~= nil then UI.StartScramble(sc, delay, dur) end
end
function hg.FracScrambleText(sc)
    local UI = hg.settingsUI
    if UI and UI.ScrambleText and sc.chars ~= nil then return UI.ScrambleText(sc) end
    return sc.text
end

local Current

function hg.FracScreen(opts)
    opts = opts or {}
    if IsValid(Current) then Current:Return(true) end

    local w, h = ScrW(), ScrH()
    local host = vgui.Create("EditablePanel")
    host:SetPos(0, 0)
    host:SetSize(w, h)
    host.FromPause = opts.fromPause and true or false
    host.OpenTime = RealTime()

    -- drifting dust and ink from the settings menu, no scratch lines, no click cracks
    local UI = hg.settingsUI
    if UI and UI.ApplyBackground then
        UI.ApplyBackground(host)
        host.OnMousePressed = nil
    end

    local title = hg.FracScramble(opts.title or "")
    local sub = hg.FracScramble(opts.subtitle or "")
    hg.FracScrambleStart(title, 0.05, 0.6)
    hg.FracScrambleStart(sub, 0.25, 0.6)

    host.Paint = function(self, pw, ph)
        surface.SetDrawColor(4, 4, 4, 255)
        surface.DrawRect(0, 0, pw, ph)
        local bands = 60
        for b = 0, bands - 1 do
            local f = b / bands
            surface.SetDrawColor(36, 36, 36, 255 * (1 - f) ^ 2.2)
            surface.DrawRect(0, ph - (b + 1) * ph / bands * 0.6, pw, math.ceil(ph / bands * 0.6))
        end
        local now = RealTime()
        if self.Decor then
            if self.DrawSpecks then self:DrawSpecks(pw, ph, now) end
            if self.DrawInk then self:DrawInk(now, now - (self.OpenTime or now)) end
        end

        local a = math.Clamp((now - self.OpenTime) / 0.4, 0, 1)
        local mx = U(90)
        draw.SimpleText(hg.FracScrambleText(title), "FracScr_Title", mx, U(70), Color(240, 240, 240, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        if opts.subtitle then
            draw.SimpleText(hg.FracScrambleText(sub), "FracScr_Sub", mx + 2, U(146), Color(140, 140, 140, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end
        local lw = (pw - mx * 2) * (1 - (1 - math.Clamp((now - self.OpenTime - 0.1) / 0.7, 0, 1)) ^ 3)
        surface.SetDrawColor(220, 220, 220, 55)
        surface.DrawRect(mx, U(182), lw, 1)
    end

    local content = vgui.Create("EditablePanel", host)
    content:SetPos(U(90), U(210))
    content:SetSize(w - U(180), h - U(210) - U(120))
    host.Content = content

    -- Return, bottom left
    local back = hg.FracScramble("RETURN")
    hg.FracScrambleStart(back, 0.4, 0.4)
    local btn = vgui.Create("DButton", host)
    btn:SetText("")
    btn:SetSize(U(220), U(50))
    btn:SetPos(U(90), h - U(90))
    btn.hov = 0
    btn.Think = function(self)
        local hot = self:IsHovered()
        self.hov = LerpFT(0.2, self.hov, hot and 1 or 0)
        if hot and not self.wasHot then hg.FracScrambleStart(back, 0, 0.3) end
        self.wasHot = hot
    end
    btn.Paint = function(self, bw, bh)
        local v = Lerp(self.hov, 150, 245)
        local txt = "<  " .. hg.FracScrambleText(back)
        draw.SimpleText(txt, "FracScr_Button", 0, bh / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        surface.SetFont("FracScr_Button")
        local tw = surface.GetTextSize(txt)
        surface.SetDrawColor(v, v, v, 200 * self.hov)
        surface.DrawRect(0, bh / 2 + U(16), tw * self.hov, 1)
        return true
    end
    btn.DoClick = function()
        surface.PlaySound("shitty/tap_release.wav")
        host:Return()
    end

    function host:Return(silent)
        if self.Closing then return end
        self.Closing = true
        if not silent and hg.FracReturnCrack then hg.FracReturnCrack() end
        self:SetMouseInputEnabled(false)
        self:SetKeyboardInputEnabled(false)
        if self.OnReturn then pcall(self.OnReturn, self) end
        self:AlphaTo(0, 0.12, 0, function() if IsValid(self) then self:Remove() end end)
        if Current == self then Current = nil end
        if silent then return end
        if self.FromPause and vgui.GetControlTable("ZMainMenu") then
            MainMenu = vgui.Create("ZMainMenu") -- switches back to the main menu track
            MainMenu:MakePopup()
        elseif UI and UI.Music then
            (UI.Music.ResetAll or UI.Music.Stop)()
        end
    end

    host:SetAlpha(0)
    host:AlphaTo(255, 0.15, 0)
    host:MakePopup()
    Current = host
    if opts.track and UI and UI.Music then UI.Music.Play(opts.track) end
    return host
end

-- Esc while one is open goes back instead of opening the pause menu on top
hook.Add("OnShowZCityPause", "FracScreens", function()
    if IsValid(Current) then
        Current:Return()
        return false
    end
end)

---------------------------------------------------------------------------
-- Appearance (its own menu now; the editor itself is unchanged for now)
---------------------------------------------------------------------------
function hg.OpenAppearanceMenu(opts)
    opts = opts or {}
    local scr = hg.FracScreen({
        title = "APPEARANCE",
        subtitle = "HOW THE WORLD SEES YOU",
        track = "appearance",
        fromPause = opts.fromPause,
    })
    -- the editor itself lives in new_appearance/derma/cl_appearance_fractured.lua;
    -- point shop ownership is fetched first so locked items are filtered right
    local built = false
    local function Build()
        if built or not IsValid(scr) or scr.Closing or not hg.BuildFracAppearance then return end
        built = true
        hg.BuildFracAppearance(scr)
    end
    timer.Simple(1.5, Build) -- in case the point shop never answers
    if hg.Appearance and hg.Appearance.PrecacheModels then hg.Appearance.PrecacheModels() end
    if hg.PointShop and hg.PointShop.SendNET then
        hg.PointShop:SendNET("SendPointShopVars", nil, Build)
    else
        Build()
    end
    return scr
end

---------------------------------------------------------------------------
-- Credits (placeholder until the real credits are written)
---------------------------------------------------------------------------
hg.FracCredits = hg.FracCredits or {
    -- { "ROLE", "Name" },
}

function hg.OpenCreditsMenu(opts)
    opts = opts or {}
    local scr = hg.FracScreen({
        title = "CREDITS",
        subtitle = "THE PEOPLE BEHIND FRACTURED",
        track = "credits",
        fromPause = opts.fromPause,
    })
    local lines = {}
    for i, entry in ipairs(hg.FracCredits) do
        local a, b = hg.FracScramble(entry[1] or ""), hg.FracScramble(entry[2] or "")
        hg.FracScrambleStart(a, 0.3 + i * 0.08, 0.5)
        hg.FracScrambleStart(b, 0.35 + i * 0.08, 0.6)
        lines[i] = { a, b }
    end
    local soon = hg.FracScramble("COMING SOON")
    hg.FracScrambleStart(soon, 0.4, 0.8)
    scr.Content.Paint = function(self, cw, ch)
        if #lines == 0 then
            draw.SimpleText(hg.FracScrambleText(soon), "FracScr_Big", cw / 2, ch / 2, Color(200, 200, 200, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end
        local y = U(30)
        for _, l in ipairs(lines) do
            draw.SimpleText(hg.FracScrambleText(l[1]), "FracScr_Small", cw / 2, y, Color(140, 140, 140), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
            draw.SimpleText(hg.FracScrambleText(l[2]), "FracScr_Body", cw / 2, y + U(24), Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
            y = y + U(80)
        end
    end
    return scr
end

concommand.Add("hg_credits", function() hg.OpenCreditsMenu() end)
