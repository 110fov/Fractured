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
-- Credits: the people behind Fractured, by SteamID. Their Steam name and
-- picture come from Steam; clicking a card opens their profile, hovering it
-- shows what they made ("made" below - fill it in per person).
---------------------------------------------------------------------------
-- tier = row of the pyramid (1 at the top); roles show as stacked tags
hg.FracCredits = {
    { id = "STEAM_0:0:664588334", tier = 1, roles = { "CO-OWNER"},  made = "Grandpapi has made many things. The most notable are dropkicks, siege improvements, posturings, economy, xp system, escape choke, ban funny, inspect+ and more of course" }, -- hemorrhaged
    { id = "STEAM_0:0:581354086", tier = 1, roles = { "OWNER" },                  made = "Ouuu shii its me. I'm writing all of these :o. I have made a shit ton of things. I made the UI, gib improvements, fractured, disguised, fragile, meleecity (homicide mode), nosebleeds, new arteries, the arm holding shit with cut wrist, indian war, screen blood, skill tree, discoveries, more throwing weapons, the minigame heal things, other shit obviously but i cba writing allat. " }, -- Dante
    { id = "STEAM_0:1:27238774",  tier = 1, roles = { "FUNDING", "DEVELOPER" },   made = "Maks is my sugardaddy bro fr, this sexy guy has supplied most of my api keys. He has made pain visuals, neighbourhoodwar, meleebelt, gun tpiks, melee overhaul, strange rework, audio muffling behing walls. I love u maks." }, -- maks
    { id = "STEAM_0:0:146114588", tier = 2, roles = { "DEVELOPER" },              made = "Doctos has made gun game, silverballer, the cards that i used for round end screen, smoke changes and ported many other weapons but if u see this bro u lowkey gotta write here cuz i dont remember the names of the weapons." }, -- Doctos
    { id = "STEAM_0:0:580791802", tier = 2, roles = { "DEVELOPER" },              made = "Fizzy made the burning visuals and settings menu then he sold his pc for a wrestling career or something i dont even know bro. He will be back soon." }, -- FIZZYSPITE
}
local LEAD_ROLES = { OWNER = true, ["CO-OWNER"] = true } -- white tags

-- the people who made MeleeCity
hg.FracCreditsMelee = {
    { id = "STEAM_0:0:722358330", tier = 1, roles = { "MELEECITY" }, made = "Kazoo made anything here from meleecity / remorse." }, -- kazoo
    { id = "STEAM_0:0:777844892", tier = 2, roles = { "MELEECITY" }, made = "Crow is just a bebeh / i have no idea what he has made." }, -- CROW
}

-- people whose work helped build Fractured
hg.FracThanks = {
    { id = "STEAM_0:0:635171750", tier = 1, roles = { "THANKS" }, made = "Made the Fractured logo." },
    { id = "STEAM_0:0:939421975", tier = 1, roles = { "THANKS"}, made = "Helped make stumbling by giving us his code."},
    { id = "STEAM_0:0:601135498", tier = 2, roles = { "THANKS" }, made = "Features taken from Judge and his blood effects." },
    { id = "STEAM_0:1:522363077", tier = 2, roles = { "THANKS", "FUNDING" }, made = "Overdosing visual effects and funding me and grandpapa by pumping his api keys in us through major parts of development." },
}

local CreditNames = {} -- steamid64 -> name, cached once Steam answers

local function WrapText(text, font, maxW)
    surface.SetFont(font)
    local lines, line = {}, ""
    for word in string.gmatch(text, "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if surface.GetTextSize(try) > maxW and line ~= "" then
            lines[#lines + 1] = line
            line = word
        else
            line = try
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end

local function CreditCard(parent, entry, index, cw, ch)
    local id64 = util.SteamIDTo64(entry.id)
    local roles = entry.roles or { entry.role or "DEVELOPER" }
    local owner = entry.tier == 1
    local card = vgui.Create("DButton", parent)
    card:SetText("")
    card:SetSize(cw, ch)
    card.hov, card.born = 0, RealTime() + 0.25 + index * 0.08
    card.creditEntry = entry

    local av = vgui.Create("AvatarImage", card)
    local as = cw - U(24)
    av:SetSize(as, as)
    av:SetPos(U(12), U(12))
    av:SetSteamID(id64, 184)
    av:SetPaintedManually(true)
    av:SetMouseInputEnabled(false)

    if not CreditNames[id64] and steamworks and steamworks.RequestPlayerInfo then
        steamworks.RequestPlayerInfo(id64, function(name)
            if name and name ~= "" and name ~= "[unknown]" then CreditNames[id64] = name end
        end)
    end
    local nameSc, lastName

    card.Think = function(self)
        local hot = self:IsHovered()
        self.hov = LerpFT(0.18, self.hov, hot and 1 or 0)
        if hot and not self.wasHot then surface.PlaySound("shitty/tap_depress.wav") end
        self.wasHot = hot
    end
    card.Paint = function(self, w, h)
        local now = RealTime()
        local a = math.Clamp((now - self.born) / 0.4, 0, 1)
        local k = self.hov
        local rise = (1 - a) * U(24) + k * U(-6)
        local old = DisableClipping(true)

        -- paper card with a shadow that grows on hover
        for i = 3, 1, -1 do
            surface.SetDrawColor(0, 0, 0, (30 + 25 * k) * a)
            surface.DrawRect(U(4) * i * (0.6 + k), rise + U(5) * i * (0.6 + k), w, h)
        end
        surface.SetDrawColor(236, 232, 222, 255 * a)
        surface.DrawRect(0, rise, w, h)
        surface.SetDrawColor(0, 0, 0, 40 * a)
        surface.DrawOutlinedRect(0, rise, w, h, 1)

        -- picture
        local ax, ay = U(12), U(12) + rise
        av:SetPos(ax, ay)
        av:SetAlpha(255 * a)
        av:PaintManual()
        for i = 0, 4 do
            surface.SetDrawColor(0, 0, 0, 60 * (1 - i / 5) * a)
            surface.DrawOutlinedRect(ax + i, ay + i, as - i * 2, as - i * 2, 1)
        end


        -- Steam name (decodes in once Steam sends it) and their id
        local name = CreditNames[id64] or "..."
        if name ~= lastName then
            lastName = name
            nameSc = hg.FracScramble(name)
            hg.FracScrambleStart(nameSc, 0, 0.5)
        end
        local ny = ay + as + U(10)
        local nameText = hg.FracScrambleText(nameSc)
        local nf = owner and "FracScr_Body" or "FracScr_Sub"
        surface.SetFont(nf)
        if surface.GetTextSize(nameText) > w - U(12) then nf = "FracScr_Small" end
        draw.SimpleText(nameText, nf, w / 2, ny, Color(20, 20, 20, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        surface.SetFont(nf)
        local _, nh = surface.GetTextSize("A")
        -- what they are, in small capitals: lead roles in red ink, the rest
        -- softer; on one line if it fits, otherwise one role per line
        surface.SetFont("FracScr_Small")
        local _, rh = surface.GetTextSize("A")
        local sep = "  /  "
        local total = 0
        for i, role in ipairs(roles) do total = total + surface.GetTextSize(role) + (i > 1 and surface.GetTextSize(sep) or 0) end
        local ry = ny + nh + U(2)
        local function RoleCol(role) return LEAD_ROLES[role] and Color(120, 24, 24, 255 * a) or Color(95, 88, 80, 255 * a) end
        if total <= w - U(12) then
            local rx = w / 2 - total / 2
            for i, role in ipairs(roles) do
                if i > 1 then
                    draw.SimpleText(sep, "FracScr_Small", rx, ry, Color(160, 150, 140, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                    rx = rx + surface.GetTextSize(sep)
                end
                draw.SimpleText(role, "FracScr_Small", rx, ry, RoleCol(role), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                rx = rx + surface.GetTextSize(role)
            end
        else
            for i, role in ipairs(roles) do
                draw.SimpleText(role, "FracScr_Small", w / 2, ry + (i - 1) * rh, RoleCol(role), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
            end
        end
        surface.SetFont("FracScr_Small")
        local idText = entry.id
        if surface.GetTextSize(idText) > w - U(10) then idText = string.gsub(idText, "^STEAM_", "") end
        draw.SimpleText(idText, "FracScr_Small", w / 2, h + rise - U(12), Color(110, 105, 95, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        DisableClipping(old)
        return true
    end
    card.DoClick = function()
        surface.PlaySound("shitty/tap_release.wav")
        gui.OpenURL("https://steamcommunity.com/profiles/" .. id64)
    end
    return card
end

function hg.OpenCreditsMenu(opts)
    opts = opts or {}
    local scr = hg.FracScreen({
        title = "CREDITS",
        subtitle = "THE PEOPLE BEHIND FRACTURED   /   HOVER A CARD TO SEE HOW THEY HELPED",
        track = "credits",
        fromPause = opts.fromPause,
    })
    local content = scr.Content
    local cw, ch = content:GetWide(), content:GetTall()
    local c1W = math.floor(cw * 0.44)
    local c2W = math.floor((cw - c1W) / 2)
    local X1, X2, X3 = c1W / 2, c1W + c2W / 2, c1W + c2W * 1.5 -- column centres
    local headH = U(110)
    local n = 0

    -- a pyramid inside one column: a row per tier, a little smaller each row down
    local function Pyramid(list, x0, y0, w, h, maxBase, scale)
        local tiers, maxTier = {}, 1
        for _, e in ipairs(list) do
            local tr = e.tier or 3
            tiers[tr] = tiers[tr] or {}
            table.insert(tiers[tr], e)
            maxTier = math.max(maxTier, tr)
        end
        scale = scale or { 1, 0.88, 0.8, 0.74, 0.7 }
        local textH, gapY, gapX = U(100), U(16), U(26)
        local sumScale = 0
        for r = 1, maxTier do if tiers[r] then sumScale = sumScale + (scale[r] or 0.7) end end
        local rows = table.Count(tiers)
        local base = (h - rows * textH - (rows - 1) * gapY) / sumScale
        for r, l in pairs(tiers) do
            local sc = scale[r] or 0.7
            base = math.min(base, (w - U(20) - (#l - 1) * gapX) / (#l * sc))
        end
        base = math.min(base, maxBase)
        -- centre the whole pyramid in the height given
        local used = -gapY
        for r = 1, maxTier do if tiers[r] then used = used + math.floor(base * (scale[r] or 0.7)) + textH + gapY end end
        local y = y0 + math.max(0, (h - used) / 2)
        for r = 1, maxTier do
            local l = tiers[r]
            if l then
                local cwid = math.floor(base * (scale[r] or 0.7))
                local hh = cwid + textH
                local total = #l * cwid + (#l - 1) * gapX
                local x = x0 + w / 2 - total / 2
                for _, e in ipairs(l) do
                    n = n + 1
                    local c = CreditCard(content, e, n, cwid, hh)
                    c:SetPos(math.floor(x), math.floor(y))
                    x = x + cwid + gapX
                end
                y = y + hh + gapY
            end
        end
    end

    local bodyH = ch - headH - U(10)
    -- the owner on top, then two even rows of two, lined up as a grid
    -- Dante between the co-owner and maks, the developers in a row under them
    Pyramid(hg.FracCredits, 0, headH, c1W, bodyH, U(220), { 1, 0.86 })
    Pyramid(hg.FracThanks, c1W, headH, c2W, bodyH, U(200), { 1, 0.86 })
    Pyramid(hg.FracCreditsMelee, c1W + c2W, headH, c2W, bodyH, U(210), { 1, 1 })

    -- a heading over each column: the two logos, and the thanks
    local fracLogo = Material("fractured/logo.png", "smooth mips")
    local meleeLogo = Material("fractured/meleecity_logo.png", "smooth mips")
    local opened = RealTime()
    local function Logo(mat, cx, cy, maxW, maxH, a, u0, v0, u1, v1)
        if not mat or mat:IsError() then return false end
        u0, v0, u1, v1 = u0 or 0, v0 or 0, u1 or 1, v1 or 1
        local mw, mh = mat:Width() * (u1 - u0), mat:Height() * (v1 - v0)
        if mw <= 0 or mh <= 0 then return false end
        local s = math.min(maxW / mw, maxH / mh)
        surface.SetMaterial(mat)
        surface.SetDrawColor(255, 255, 255, 255 * a)
        surface.DrawTexturedRectUV(math.floor(cx - mw * s / 2), math.floor(cy - mh * s / 2), math.floor(mw * s), math.floor(mh * s), u0, v0, u1, v1)
        draw.NoTexture()
        return true
    end

    -- the little box that slides out of a hovered card: what they did
    local function InfoBox(card, a)
        local e = card.creditEntry
        local k = math.Clamp(card.hov or 0, 0, 1)
        if k < 0.01 or not e then return end
        local cxp, cyp = card:GetPos()
        local w, h = card:GetSize()
        local rise = k * U(-6)
        local made = (e.made and e.made ~= "") and e.made or "Details coming soon."
        local bw = U(250)
        local inner = bw - U(28)
        local lines = WrapText(made, "FracScr_Small", inner)
        surface.SetFont("FracScr_Small")
        local _, lh = surface.GetTextSize("A")
        local bh = U(14) + lh + U(10) + #lines * (lh + U(2)) + U(14)
        -- to the right of the card, or the left if it would run off
        local right = cxp + w + U(14) + bw < content:GetWide()
        local slide = (1 - k) * U(14)
        local bx = right and (cxp + w + U(14) - slide) or (cxp - U(14) - bw + slide)
        local by = math.floor(cyp + rise + U(12))
        local al = k * a
        for i = 3, 1, -1 do
            surface.SetDrawColor(0, 0, 0, 45 * al)
            surface.DrawRect(bx + i * 2, by + i * 3, bw, bh)
        end
        surface.SetDrawColor(10, 10, 11, 240 * al)
        surface.DrawRect(bx, by, bw, bh)
        surface.SetDrawColor(255, 255, 255, 30 * al)
        surface.DrawOutlinedRect(bx, by, bw, bh, 1)
        surface.SetDrawColor(240, 240, 240, 200 * al)
        surface.DrawRect(bx, by, bw, 1)
        -- a small notch pointing at the card
        draw.NoTexture()
        surface.SetDrawColor(10, 10, 11, 240 * al)
        local ny = by + U(22)
        if right then
            surface.DrawPoly({ { x = bx - U(8), y = ny }, { x = bx, y = ny - U(8) }, { x = bx, y = ny + U(8) } })
        else
            surface.DrawPoly({ { x = bx + bw + U(8), y = ny }, { x = bx + bw, y = ny + U(8) }, { x = bx + bw, y = ny - U(8) } })
        end
        local tx, ty = bx + U(14), by + U(14)
        draw.SimpleText("HOW THEY HELPED", "FracScr_Small", tx, ty, Color(140, 140, 140, 255 * al), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        ty = ty + lh + U(4)
        surface.SetDrawColor(255, 255, 255, 50 * al)
        surface.DrawRect(tx, ty, inner * k, 1)
        ty = ty + U(6)
        for _, l in ipairs(lines) do
            draw.SimpleText(l, "FracScr_Small", tx, ty, Color(235, 235, 235, 255 * al), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            ty = ty + lh + U(2)
        end
    end
    local over = vgui.Create("DPanel", content)
    over:SetPos(0, 0)
    over:SetSize(cw, ch)
    over:SetMouseInputEnabled(false)
    over:SetZPos(1000)
    over.Paint = function(self, w, h)
        local a = math.Clamp((RealTime() - opened) / 0.5, 0, 1)
        for _, c in ipairs(content:GetChildren()) do
            if c.creditEntry then InfoBox(c, a) end
        end
    end
    content.Paint = function(self, w, h)
        local a = math.Clamp((RealTime() - opened) / 0.5, 0, 1)
        local cy = headH * 0.42
        if not Logo(fracLogo, X1, cy, c1W * 0.5, headH * 0.62, a) then
            draw.SimpleText("FRACTURED", "FracScr_Big", X1, cy, Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        if not Logo(meleeLogo, X3, cy, c2W * 0.72, headH * 0.78, a, 0.05, 0.3, 0.96, 0.72) then
            draw.SimpleText("MELEECITY", "FracScr_Big", X3, cy, Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        draw.SimpleText("SPECIAL THANKS", "FracScr_Big", X2, cy, Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        local sub = Color(130, 130, 130, 255 * a)
        draw.SimpleText("THE DEVELOPERS OF FRACTURED", "FracScr_Small", X1, headH - U(14), sub, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        draw.SimpleText("THE DEVELOPERS OF MELEECITY", "FracScr_Small", X3, headH - U(14), sub, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        draw.SimpleText("WHOSE WORK HELPED BUILD FRACTURED", "FracScr_Small", X2, headH - U(14), sub, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        -- thin dividers between the columns, fading at both ends
        for _, x in ipairs({ c1W, c1W + c2W }) do
            for i = 0, 19 do
                local f = math.sin((i + 0.5) / 20 * math.pi)
                surface.SetDrawColor(255, 255, 255, 30 * f * a)
                surface.DrawRect(math.floor(x), U(10) + (h - U(20)) * i / 20, 1, math.ceil((h - U(20)) / 20))
            end
        end
    end
    return scr
end
concommand.Add("hg_credits", function() hg.OpenCreditsMenu() end)

---------------------------------------------------------------------------
-- Discord: the invite card for the Fractured server. Member and online
-- counts come from Discord's public invite lookup when it answers.
---------------------------------------------------------------------------
local DiscordLogo, DiscordEmblem
local DiscordInfo -- { members, online, name } once fetched

local function DiscordFonts()
    local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local function mk(name, size, weight)
        surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
    end
    mk("FracDC_Name", 58, 600)
    mk("FracDC_Link", 22, 400)
    mk("FracDC_Stat", 19, 400)
    mk("FracDC_Btn", 26, 500)
    mk("FracDC_Tag", 17, 400)
end
DiscordFonts()
hook.Add("OnScreenSizeChanged", "FracDiscord_Fonts", DiscordFonts)

local function DiscordCode()
    return string.match(DISCORD_URL or "", "discord%.gg/([%w%-]+)") or "XT4A8RMyJN"
end

local function FetchDiscordInfo()
    if DiscordInfo and DiscordInfo.at and RealTime() - DiscordInfo.at < 60 then return end
    http.Fetch("https://discord.com/api/v10/invites/" .. DiscordCode() .. "?with_counts=true", function(body)
        local data = util.JSONToTable(body or "")
        if not data or not data.approximate_member_count then return end
        DiscordInfo = {
            members = data.approximate_member_count,
            online = data.approximate_presence_count,
            name = data.guild and data.guild.name,
            at = RealTime(),
        }
    end)
end

local function Ring(x, y, r, a0, a1, segs, a)
    local step = (a1 - a0) / segs
    for s = 0, segs - 1 do
        local t1, t2 = a0 + s * step, a0 + (s + 1) * step
        surface.DrawLine(x + math.cos(t1) * r, y + math.sin(t1) * r, x + math.cos(t2) * r, y + math.sin(t2) * r)
    end
end

local function Spaced(text, font, x, y, gap, col, align)
    surface.SetFont(font)
    local total = 0
    for _, code in utf8.codes(text) do total = total + surface.GetTextSize(utf8.char(code)) + gap end
    total = total - gap
    local cx = align == TEXT_ALIGN_CENTER and x - total / 2 or x
    for _, code in utf8.codes(text) do
        local ch = utf8.char(code)
        draw.SimpleText(ch, font, cx, y, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        cx = cx + surface.GetTextSize(ch) + gap
    end
    return total
end

-- one big button: a white fill sweeps in on hover, a shockwave on click
local function DiscordButton(parent, label, primary, onClick)
    local sc = hg.FracScramble(label)
    hg.FracScrambleStart(sc, primary and 0.55 or 0.65, 0.5)
    local b = vgui.Create("DButton", parent)
    b:SetText("")
    b.hov, b.label, b.sc = 0, label, sc
    b.Think = function(self)
        local hot = self:IsHovered()
        self.hov = LerpFT(0.18, self.hov, hot and 1 or 0)
        if hot and not self.wasHot then
            hg.FracScrambleStart(self.sc, 0, 0.25)
            surface.PlaySound("shitty/tap_depress.wav")
        end
        self.wasHot = hot
    end
    b.Paint = function(self, bw, bh)
        local now = RealTime()
        local oldClip = DisableClipping(true) -- corner ticks and the shockwave sit outside
        local k = self.hov
        local base = primary and 0.22 or 0
        local fill = math.max(base, k)
        surface.SetDrawColor(235, 235, 235, 255 * fill)
        surface.DrawRect(0, 0, bw * (primary and 1 or k), bh)
        surface.SetDrawColor(235, 235, 235, 200)
        surface.DrawOutlinedRect(0, 0, bw, bh, 1)
        -- corner ticks that slide outward on hover
        local o, l = U(4) + U(5) * k, U(12)
        surface.SetDrawColor(255, 255, 255, 230)
        surface.DrawRect(-o, -o, l, 2) surface.DrawRect(-o, -o, 2, l)
        surface.DrawRect(bw + o - l, -o, l, 2) surface.DrawRect(bw + o - 2, -o, 2, l)
        surface.DrawRect(-o, bh + o - 2, l, 2) surface.DrawRect(-o, bh + o - l, 2, l)
        surface.DrawRect(bw + o - l, bh + o - 2, l, 2) surface.DrawRect(bw + o - 2, bh + o - l, 2, l)
        local v = Lerp(math.max(k, primary and 0.22 or 0) ^ 0.7, 235, 12)
        if not primary then v = Lerp(k, 210, 12) end
        local txt = self.flashText and now < self.flashUntil and self.flashText or hg.FracScrambleText(self.sc)
        Spaced(string.upper(txt), "FracDC_Btn", bw / 2, bh / 2, U(5), Color(v, v, v), TEXT_ALIGN_CENTER)
        -- click shockwave
        if self.clickAt then
            local t = now - self.clickAt
            if t < 0.5 then
                surface.SetDrawColor(255, 255, 255, 220 * (1 - t / 0.5))
                local g = t * U(140)
                surface.DrawOutlinedRect(-g, -g, bw + g * 2, bh + g * 2, 2)
            end
        end
        DisableClipping(oldClip)
        return true
    end
    b.DoClick = function(self)
        self.clickAt = RealTime()
        onClick(self)
    end
    return b
end

function hg.OpenDiscordMenu(opts)
    opts = opts or {}
    local scr = hg.FracScreen({
        title = "DISCORD",
        subtitle = "AS REALITY SHATTERS AROUND US",
        track = "discord",
        fromPause = opts.fromPause,
    })
    FetchDiscordInfo()
    if not DiscordLogo then
        DiscordLogo = Material("fractured/logo.png", "smooth mips")
        DiscordEmblem = Material("fractured/radial_center.png", "smooth mips") -- the radial menu's cracked F
    end
    local content = scr.Content
    local cw, ch = content:GetWide(), content:GetTall()
    local open = RealTime()
    local link = "discord.gg/" .. DiscordCode()
    local linkSc = hg.FracScramble(string.upper(link))
    hg.FracScrambleStart(linkSc, 0.4, 0.7)
    local tags = hg.FracScramble("UPDATES  /  EVENTS  /  BUG REPORTS  /  SUGGEST FEATURES")
    hg.FracScrambleStart(tags, 0.8, 0.9)

    -- the card in the middle
    local cardW, cardH = math.min(cw, U(900)), U(330)
    local cx, cy = cw / 2, ch * 0.42
    local joinBtn
    local pulse = 0

    -- audio visualiser: log-spaced bands from the Discord track's FFT
    local BANDS = 48
    local fft, bands, peaks = {}, {}, {}
    for i = 1, BANDS do bands[i], peaks[i] = 0, 0 end
    local bass, bassKick, lastBass = 0, 0, 0
    -- beat shake: a damped spring that gets kicked on each beat, harder when the music is loud
    local shk = { x = 0, y = 0, vx = 0, vy = 0, r = 0, vr = 0, z = 0, vz = 0 }
    local bassAvg, loud, lastBeat = 0, 0, 0
    local function Kick(strength)
        local a = math.Rand(0, math.pi * 2)
        local imp = U(260) * strength
        shk.vx = shk.vx + math.cos(a) * imp
        shk.vy = shk.vy + math.sin(a) * imp * 0.8 + U(90) * strength -- a little downward thump
        shk.vr = shk.vr + math.Rand(-1, 1) * 40 * strength
        shk.vz = shk.vz + 1.4 * strength
    end
    local function Analyse()
        local UI = hg.settingsUI
        local c = UI and UI.Music and UI.Music.chans and UI.Music.chans.discord
        local chan = c and c.chan
        local live = IsValid(chan) and chan:GetState() == GMOD_CHANNEL_PLAYING
        local n = live and chan:FFT(fft, FFT_2048) or 0
        local dt = FrameTime()
        for i = 1, BANDS do
            local v = 0
            if n > 0 then
                local lo = math.floor(2 * (300 ^ ((i - 1) / BANDS)))
                local hi = math.max(lo + 1, math.floor(2 * (300 ^ (i / BANDS))))
                for b = lo, math.min(hi, n) do v = math.max(v, fft[b] or 0) end
                v = math.Clamp(math.sqrt(v) * (1.1 + i / BANDS * 1.6), 0, 1)
            end
            -- quick to rise, slow to fall; peaks hang then drop
            if v > bands[i] then bands[i] = Lerp(math.min(1, dt * 30), bands[i], v)
            else bands[i] = math.max(v, bands[i] - dt * 1.6) end
            if bands[i] > peaks[i] then peaks[i] = bands[i] else peaks[i] = math.max(0, peaks[i] - dt * 0.5) end
        end
        local b = (bands[1] + bands[2] + bands[3] + bands[4]) / 4
        local sum = 0
        for i = 1, BANDS do sum = sum + bands[i] end
        loud = Lerp(math.min(1, dt * 3), loud, sum / BANDS)
        bassAvg = Lerp(math.min(1, dt * 2.5), bassAvg, b)
        -- a beat: the bass jumps well above its recent level
        local now = RealTime()
        if live and b > 0.22 and b > bassAvg * 1.3 and (b - lastBass) > 0.05 and now - lastBeat > 0.16 then
            lastBeat = now
            bassKick = 1
            -- quiet parts barely move, loud parts hit hard
            local strength = math.Clamp((loud - 0.12) / 0.35, 0, 1) ^ 1.5 * math.Clamp(b * 1.3, 0.4, 1.2)
            if strength > 0.03 then Kick(strength) end
        end
        lastBass = b
        bass = Lerp(math.min(1, dt * 12), bass, b)
        bassKick = math.max(0, bassKick - dt * 4)
        return live
    end

    content.Paint = function(self, pw, ph)
        local now = RealTime()
        local age = now - open
        local intro = 1 - (1 - math.Clamp(age / 0.6, 0, 1)) ^ 3
        local hot = IsValid(joinBtn) and joinBtn.hov or 0
        pulse = Lerp(FrameTime() * 6, pulse, hot)
        local old = DisableClipping(true)
        local live = Analyse()
        local thump = bass * 0.7 + bassKick * 0.6

        -- background twists and punches in with the beat
        local pvx, pvy = self:LocalToScreen(cx, cy)
        local bgm = Matrix()
        bgm:Translate(Vector(pvx, pvy, 0))
        bgm:Rotate(Angle(0, shk.r, 0))
        bgm:Scale(Vector(1 + shk.z * 0.05, 1 + shk.z * 0.05, 1))
        bgm:Translate(Vector(-pvx, -pvy, 0))
        cam.PushModelMatrix(bgm, true)
        -- slow rings turning behind the card, faster when Join is hovered
        local spin = now * (0.15 + 0.5 * pulse)
        for i = 1, 5 do
            local r = U(160) + i * U(70) + math.sin(now * 0.8 + i) * U(6) + thump * U(18) * (6 - i) / 5
            local gaps = 3 + i
            surface.SetDrawColor(255, 255, 255, (10 + 14 * pulse + 30 * thump) * intro * (1.2 - i * 0.18))
            for g = 0, gaps - 1 do
                local a0 = (g / gaps) * math.pi * 2 + spin * (i % 2 == 0 and 1 or -1) / i
                Ring(cx, cy, r * intro, a0, a0 + (math.pi * 2 / gaps) * 0.7, 18, 1)
            end
        end
        -- light rays fanning out
        for i = 0, 17 do
            local a = i / 18 * math.pi * 2 + now * 0.05
            local len = U(520) + U(140) * math.sin(now * 1.3 + i * 1.7) + U(160) * bassKick
            surface.SetDrawColor(255, 255, 255, (5 + 8 * pulse + 22 * bassKick) * intro)
            surface.DrawLine(cx + math.cos(a) * U(200), cy + math.sin(a) * U(200), cx + math.cos(a) * len, cy + math.sin(a) * len)
        end

        cam.PopModelMatrix()

        -- bottom spectrum: bass in the middle, highs out to the sides. Thin bars
        -- smoothed between bands, a glowing line along their tops, a soft
        -- reflection, and everything fading out towards the edges.
        do
            local baseY = ph - U(6)
            local half = math.min(pw / 2, U(860))
            local BARS = 64
            local slot = half / BARS
            local bw = math.max(2, math.floor(slot * 0.5))
            local maxH = U(130)
            local function Sample(f)
                if not live then return 0.035 + 0.02 * math.sin(now * 2 + f * 9) end
                local p = 1 + f * (BANDS - 1)
                local i = math.floor(p)
                local fr = p - i
                local a, b = bands[math.Clamp(i, 1, BANDS)], bands[math.Clamp(i + 1, 1, BANDS)]
                return Lerp(fr * fr * (3 - 2 * fr), a, b)
            end
            local function PeakAt(f)
                local i = math.Clamp(math.Round(1 + f * (BANDS - 1)), 1, BANDS)
                return peaks[i]
            end
            local tops = {}
            for i = 1, BARS do
                local f = (i - 1) / (BARS - 1)
                local v = Sample(f)
                local edge = 1 - f ^ 2.2 * 0.85
                local hgt = math.max(2, v * maxH * intro * (0.55 + 0.45 * edge))
                local a = (60 + 160 * v) * edge * intro
                local off = (i - 1) * slot + (slot - bw) / 2
                for side = -1, 1, 2 do
                    local bx = side < 0 and (cx - off - bw) or (cx + off)
                    -- body: dim at the base, brighter toward the top
                    surface.SetDrawColor(235, 235, 235, a * 0.45)
                    surface.DrawRect(bx, baseY - hgt, bw, hgt)
                    surface.SetDrawColor(245, 245, 245, a)
                    surface.DrawRect(bx, baseY - hgt, bw, math.min(hgt, U(3)))
                    -- reflection, fading in three steps
                    local rh = hgt * 0.45
                    for s = 0, 2 do
                        surface.SetDrawColor(235, 235, 235, a * 0.12 * (1 - s / 3))
                        surface.DrawRect(bx, baseY + 3 + rh * s / 3, bw, rh / 3)
                    end
                    -- peak cap hanging above
                    local pk = live and PeakAt(f) * maxH * intro * (0.55 + 0.45 * edge) or 0
                    if pk > hgt + 3 then
                        surface.SetDrawColor(255, 255, 255, 170 * edge * intro)
                        surface.DrawRect(bx, baseY - pk - 2, bw, 1)
                    end
                    tops[#tops + 1] = { x = bx + bw / 2, y = baseY - hgt, a = edge, side = side }
                end
            end
            -- glowing envelope along the bar tops, left edge -> right edge
            local line = {}
            for _, tp in ipairs(tops) do if tp.side < 0 then table.insert(line, 1, tp) end end
            for _, tp in ipairs(tops) do if tp.side > 0 then line[#line + 1] = tp end end
            for i = 1, #line - 1 do
                local p1, p2 = line[i], line[i + 1]
                local ea = math.min(p1.a, p2.a) * intro
                surface.SetDrawColor(255, 255, 255, 40 * ea)
                surface.DrawLine(p1.x, p1.y - U(4), p2.x, p2.y - U(4))
                surface.SetDrawColor(255, 255, 255, 200 * ea)
                surface.DrawLine(p1.x, p1.y - U(2), p2.x, p2.y - U(2))
            end
            -- baseline fading out at both ends
            local segs = 40
            for s = 0, segs - 1 do
                local f = math.abs((s + 0.5) / segs * 2 - 1)
                surface.SetDrawColor(235, 235, 235, 90 * (1 - f ^ 1.6) * intro)
                surface.DrawRect(cx - half + s * half * 2 / segs, baseY + 1, half * 2 / segs + 1, 1)
            end
        end
        -- card body, nudged by the kick
        local kx, ky = math.Rand(-1, 1) * U(3) * bassKick, math.Rand(-1, 1) * U(3) * bassKick
        local x0, y0 = cx - cardW / 2 + kx, cy - cardH / 2 + (1 - intro) * U(30) + ky
        surface.SetDrawColor(0, 0, 0, 235 * intro)
        surface.DrawRect(x0, y0, cardW, cardH)
        for b = 0, 11 do
            surface.SetDrawColor(255, 255, 255, 3 * (12 - b) / 12 * intro)
            surface.DrawRect(x0, y0 + b * cardH / 24, cardW, cardH / 24)
        end
        -- border draws itself around the card
        local per = math.Clamp((age - 0.1) / 0.7, 0, 1)
        surface.SetDrawColor(235, 235, 235, 180 * intro)
        local top = cardW * math.min(1, per * 2)
        surface.DrawRect(x0, y0, top, 1)
        surface.DrawRect(x0 + cardW - top, y0 + cardH - 1, top, 1)
        local side = cardH * math.Clamp(per * 2 - 1, 0, 1)
        surface.DrawRect(x0 + cardW - 1, y0, 1, side)
        surface.DrawRect(x0, y0 + cardH - side, 1, side)
        -- emblem: the logo in a cracked, turning ring
        local ex, ey, er = x0 + U(170), y0 + cardH / 2, U(118)
        surface.SetDrawColor(235, 235, 235, 200 * intro)
        for i = 0, 5 do
            local a0 = i / 6 * math.pi * 2 + now * 0.4
            Ring(ex, ey, er, a0, a0 + 0.85, 14, 1)
        end
        surface.SetDrawColor(235, 235, 235, 70 * intro)
        Ring(ex, ey, er - U(10), 0, math.pi * 2, 64, 1)
        local beat = live and bassKick or math.max(0, math.sin(now * 2.4)) ^ 8
        surface.SetDrawColor(255, 255, 255, (40 * beat + 60 * pulse) * intro)
        Ring(ex, ey, er + U(8) + beat * U(14), 0, math.pi * 2, 64, 1)
        if DiscordEmblem and not DiscordEmblem:IsError() then
            local es = er * 1.55 * (1 + 0.08 * thump)
            surface.SetMaterial(DiscordEmblem)
            surface.SetDrawColor(255, 255, 255, 255 * intro)
            surface.DrawTexturedRect(ex - es / 2, ey - es / 2, es, es)
        else
            draw.SimpleText("F", "FracDC_Name", ex, ey, Color(240, 240, 240, 255 * intro), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        -- name, link and live counts
        local tx = x0 + U(330)
        if DiscordLogo and not DiscordLogo:IsError() then
            local lw = math.min(U(440), cardW - U(370))
            local lh = lw / 4 -- the logo image is 2048x512
            surface.SetMaterial(DiscordLogo)
            surface.SetDrawColor(255, 255, 255, 255 * intro)
            surface.DrawTexturedRect(tx - U(6), y0 + U(92) - lh / 2, lw, lh)
        else
            local name = string.upper((DiscordInfo and DiscordInfo.name) or "Fractured")
            Spaced(name, "FracDC_Name", tx, y0 + U(92), U(6), Color(245, 245, 245, 255 * intro))
        end
        Spaced(hg.FracScrambleText(linkSc), "FracDC_Link", tx + 2, y0 + U(146), U(3), Color(150, 150, 150, 255 * intro))
        surface.SetDrawColor(235, 235, 235, 50 * intro)
        surface.DrawRect(tx, y0 + U(178), (cardW - U(370)) * per, 1)
        local sy = y0 + U(214)
        if DiscordInfo then
            local dot = 0.6 + 0.4 * math.sin(now * 3)
            surface.SetDrawColor(255, 255, 255, 255 * dot * intro)
            surface.DrawRect(tx, sy - U(4), U(8), U(8))
            local w1 = Spaced(string.Comma(DiscordInfo.online or 0) .. " ONLINE", "FracDC_Stat", tx + U(18), sy, U(3), Color(230, 230, 230, 255 * intro))
            surface.SetDrawColor(140, 140, 140, 255 * intro)
            surface.DrawOutlinedRect(tx + U(48) + w1, sy - U(4), U(8), U(8), 1)
            Spaced(string.Comma(DiscordInfo.members or 0) .. " MEMBERS", "FracDC_Stat", tx + U(66) + w1, sy, U(3), Color(150, 150, 150, 255 * intro))
        else
            local dots = string.rep(".", math.floor(now * 3) % 4)
            Spaced("REACHING THE SERVER" .. dots, "FracDC_Stat", tx, sy, U(3), Color(120, 120, 120, 255 * intro))
        end
        Spaced(hg.FracScrambleText(tags), "FracDC_Tag", tx, y0 + U(262), U(2), Color(110, 110, 110, 255 * intro))

        DisableClipping(old)
    end

    -- the spring: the whole card, buttons and spectrum get thrown and settle back
    local baseX, baseY = content:GetPos()
    content.Think = function(self)
        local dt = math.min(RealFrameTime(), 1 / 30)
        local k, c = 520, 15
        shk.vx = shk.vx + (-k * shk.x - c * shk.vx) * dt
        shk.vy = shk.vy + (-k * shk.y - c * shk.vy) * dt
        shk.vr = shk.vr + (-k * shk.r - c * shk.vr) * dt
        shk.vz = shk.vz + (-k * shk.z - c * shk.vz) * dt
        shk.x, shk.y = shk.x + shk.vx * dt, shk.y + shk.vy * dt
        shk.r, shk.z = shk.r + shk.vr * dt, shk.z + shk.vz * dt
        self:SetPos(baseX + math.Round(shk.x), baseY + math.Round(shk.y))
    end

    -- buttons under the card
    local bw, bh, gap = U(330), U(64), U(30)
    local by = cy + cardH / 2 + U(46)
    joinBtn = DiscordButton(content, "Join the server", true, function(self)
        surface.PlaySound("physics/glass/glass_impact_hard" .. math.random(1, 3) .. ".wav")
        surface.PlaySound("shitty/tap_release.wav")
        timer.Simple(0.2, function() gui.OpenURL(DISCORD_URL) end)
    end)
    joinBtn:SetSize(bw, bh)
    joinBtn:SetPos(cx - bw - gap / 2, by)
    local copyBtn = DiscordButton(content, "Copy invite", false, function(self)
        SetClipboardText(DISCORD_URL)
        surface.PlaySound("shitty/tap_release.wav")
        self.flashText, self.flashUntil = "Copied", RealTime() + 1.4
    end)
    copyBtn:SetSize(bw, bh)
    copyBtn:SetPos(cx + gap / 2, by)
    return scr
end

concommand.Add("hg_discord", function() hg.OpenDiscordMenu() end)