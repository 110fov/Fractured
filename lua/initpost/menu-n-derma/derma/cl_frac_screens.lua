-- Full-screen Fractured menus opened from the pause menu (Appearance, Credits,
-- Discoveries...). Each one closes the pause menu, plays its own track and goes
-- back to the pause menu on Return / Esc - same rules as Settings and Loadout.
--
--   local scr = hg.FracScreen({
--       title = "Credits",            -- big heading
--       subtitle = "...",             -- small line under it (optional)
--       lamp = { 0.5, 0.1 },          -- where the light stands, as a part of the screen (optional)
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
    hg.Kit.CoverWorld(host)

    local UI = hg.settingsUI
    local K = hg.Kit
    local title = K.Dec(opts.title or "", 0.05, 0.5)
    local sub = K.Dec(opts.subtitle or "", 0.2, 0.6)
    host.Paint = function(self, pw, ph)
        local lamp = opts.lamp or { 0.5, 0.08 }
        K.Ground(pw, ph, lamp[1], lamp[2])
        K.Text(K.DecText(title), "FracK_Title", U(88), U(62), Color(232, 229, 221), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 0.6)
        if opts.subtitle then
            draw.SimpleText(K.DecText(sub), "FracK_Text", U(90), U(146), Color(160, 156, 149), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end
    end
    local content = vgui.Create("EditablePanel", host)
    content:SetPos(U(90), U(210))
    content:SetSize(w - U(180), h - U(210) - U(120))
    host.Content = content

    -- Return, bottom left
    local btn = K.Button(host, { text = "Return", font = "FracK_Sub", click = function() host:Return() end })
    btn:SetPos(U(90) - U(18), h - U(92))

    function host:Return(silent)
        if self.Closing then return end
        self.Closing = true
        if self.OnReturn then pcall(self.OnReturn, self) end
        if silent then
            -- another one is about to open in its place
            if Current == self then Current = nil end
            self.hgFadeDone = true
            self:Remove()
            return
        end
        K.GoBack(self, self.FromPause)
    end
    host:MakePopup() -- fades in by itself (cl_frac_menu_transitions)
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
        title = "Appearance",
        subtitle = "How the world sees you",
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
-- tier = row of the pyramid (1 at the top); roles are written under the name
hg.FracCredits = {
    { id = "STEAM_0:0:664588334", tier = 1, roles = { "CO-OWNER"},  made = "Grandpapi has made many things. The most notable are dropkicks, siege improvements, posturings, economy, xp system, escape choke, ban funny, inspect+ and more of course" }, -- hemorrhaged
    { id = "STEAM_0:0:581354086", tier = 1, roles = { "OWNER" },                  made = "Ouuu shii its me. I'm writing all of these :o. I have made a shit ton of things. I made the UI, gib improvements, fractured, disguised, fragile, meleecity (homicide mode), nosebleeds, new arteries, the arm holding shit with cut wrist, indian war, screen blood, skill tree, discoveries, more throwing weapons, the minigame heal things, other shit obviously but i cba writing allat. " }, -- Dante
    { id = "STEAM_0:1:27238774",  tier = 1, roles = { "FUNDING", "DEVELOPER" },   made = "Maks is my sugardaddy bro fr, this sexy guy has supplied most of my api keys. He has made pain visuals, neighbourhoodwar, meleebelt, gun tpiks, melee overhaul, strange rework, audio muffling behing walls. I love u maks." }, -- maks
    { id = "STEAM_0:0:146114588", tier = 2, roles = { "DEVELOPER" },              made = "Doctos has made gun game, silverballer, the cards that i used for round end screen, smoke changes and ported many other weapons but if u see this bro u lowkey gotta write here cuz i dont remember the names of the weapons." }, -- Doctos
    { id = "STEAM_0:0:580791802", tier = 2, roles = { "DEVELOPER" },              made = "Fizzy made the burning visuals and settings menu then he sold his pc for a wrestling career or something i dont even know bro. He will be back soon." }, -- FIZZYSPITE
}

-- the people who made MeleeCity
hg.FracCreditsMelee = {
    { id = "STEAM_0:0:722358330", tier = 1, roles = { "MELEECITY" }, made = "Kazoo made anything here from meleecity / remorse." }, -- kazoo
    { id = "STEAM_0:0:777844892", tier = 2, roles = { "MELEECITY" }, made = "Crow is just a bebeh / i have no idea what he has made." }, -- CROW
}

-- people whose work helped build Fractured
hg.FracThanks = {
    { id = "STEAM_0:0:635171750", tier = 1, roles = { "THANKS" }, made = "Made the Fractured logo." },
    { id = "STEAM_0:0:601135498", tier = 2, roles = { "THANKS" }, made = "Features taken from Judge and his blood effects." },
    { id = "STEAM_0:1:522363077", tier = 2, roles = { "THANKS", "FUNDING" }, made = "Overdosing visual effects and funding me and grandpapa by pumping his api keys in us through major parts of development." },
}

local CreditNames = {} -- steamid64 -> name, cached once Steam answers

-- "CO-OWNER", "DEVELOPER" -> "Co-owner, developer"
local function RoleLine(entry)
    local s = string.lower(table.concat(entry.roles or { entry.role or "developer" }, ", "))
    return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

local CARD_TEXT = 84 -- room under the picture for the name and what they are

local function CreditCard(parent, entry, index, cw, ch)
    local K = hg.Kit
    local id64 = util.SteamIDTo64(entry.id)
    local card = vgui.Create("DButton", parent)
    card:SetText("")
    card:SetSize(cw, ch)
    card.hov, card.born = 0, RealTime() + 0.15 + index * 0.06
    card.creditEntry = entry
    -- no two lie quite the same way
    local lean = (index * 37 % 11 - 5) * 0.42
    if math.abs(lean) < 0.4 then lean = 0.9 end
    local role = RoleLine(entry)

    local pad = U(14)
    local av = vgui.Create("AvatarImage", card)
    local as = cw - pad * 2
    av:SetSize(as, as)
    av:SetPos(pad, pad + U(4))
    av:SetSteamID(id64, 184)
    av:SetPaintedManually(true)
    av:SetMouseInputEnabled(false)

    if not CreditNames[id64] and steamworks and steamworks.RequestPlayerInfo then
        steamworks.RequestPlayerInfo(id64, function(name)
            if name and name ~= "" and name ~= "[unknown]" then CreditNames[id64] = name end
        end)
    end

    card.Paint = function(self, w, h)
        local t = RealTime() - self.born
        if t <= 0 then return true end
        local hot = self:IsHovered()
        if hot and not self.wasHot then surface.PlaySound("shitty/tap_depress.wav") end
        self.wasHot = hot
        self.hov = K.To(self.hov, hot and 1 or 0, 11)
        local k = self.hov
        local a = math.Clamp(t / 0.12, 0, 1)
        local land = 1 - K.Back(t / 0.38) -- thrown down on the table
        local old = DisableClipping(true)
        K.Tilt(self, w / 2, h / 2, lean * (1 - k) - land * 7, 1 + land * 0.16 + k * 0.045)
        K.Paper(0, 0, w, h, 221, 216, 203, 255 * a, index * 3, 1.2 + k * 1.6)
        av:SetAlpha(255 * a)
        av:PaintManual()
        K.Inset(pad, pad + U(4), as, as, U(10), 90 * a)
        -- the name arrives when Steam sends it
        local name = K.Fit(CreditNames[id64] or "...", "FracK_Sub", w - U(16))
        local mid = pad + U(4) + as
        draw.SimpleText(K.Say("credit" .. entry.id, name, 0.1, 0.45), "FracK_Sub", w / 2, mid + U(28), Color(26, 23, 21, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(role, K.TextW(role, "FracCr_Italic") > w - U(14) and "FracCr_Tiny" or "FracCr_Italic", w / 2, mid + U(56), Color(150, 30, 26, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        K.TiltEnd()
        DisableClipping(old)
        return true
    end
    card.DoClick = function()
        surface.PlaySound("shitty/tap_release.wav")
        gui.OpenURL("https://steamcommunity.com/profiles/" .. id64)
    end
    return card
end

hg.Kit.Fonts("FracCredits", function(mk)
    mk("FracCr_Italic", 21, 400, nil, true)
    mk("FracCr_Tiny", 17, 400, nil, true)
    mk("FracCr_Body", 21, 400)
end)

function hg.OpenCreditsMenu(opts)
    opts = opts or {}
    local K = hg.Kit
    local scr = hg.FracScreen({
        title = "Credits",
        subtitle = "The people behind Fractured. Hold the mouse over a card to read what they did, click it for their profile",
        track = "credits",
        lamp = { 0.3, 0.3 },
        fromPause = opts.fromPause,
    })
    local content = scr.Content
    local cw, ch = content:GetWide(), content:GetTall()
    local c1W = math.floor(cw * 0.44)
    local c2W = math.floor((cw - c1W) / 2)
    local X1, X2, X3 = c1W / 2, c1W + c2W / 2, c1W + c2W * 1.5 -- column centres
    local headH = U(126)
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
        local textH, gapY, gapX = U(CARD_TEXT), U(26), U(26)
        local sumScale = 0
        for r = 1, maxTier do if tiers[r] then sumScale = sumScale + (scale[r] or 0.7) end end
        local rows = table.Count(tiers)
        local base = (h - rows * textH - (rows - 1) * gapY) / sumScale
        for r, l in pairs(tiers) do
            local sc = scale[r] or 0.7
            base = math.min(base, (w - U(20) - (#l - 1) * gapX) / (#l * sc))
        end
        base = math.min(base, maxBase)
        local y = y0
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

    local bodyH = ch - headH
    Pyramid(hg.FracCredits, 0, headH, c1W, bodyH, U(220), { 1, 0.86 })
    Pyramid(hg.FracThanks, c1W, headH, c2W, bodyH, U(200), { 1, 1 })
    Pyramid(hg.FracCreditsMelee, c1W + c2W, headH, c2W, bodyH, U(200), { 1, 1 })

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

    -- the note that slides out from under a card: what they did
    local over
    local function Note(card, k)
        local e = card.creditEntry
        local bw, pad, lh = U(330), U(26), U(27)
        if not card.noteLines then
            card.noteLines = K.Wrap((e.made and e.made ~= "") and string.Trim(e.made) or "Details coming soon.", "FracCr_Body", bw - pad * 2)
        end
        local lines = card.noteLines
        local cx, cy = card:GetPos()
        local w = card:GetWide()
        local bh = pad * 2 + U(40) + #lines * lh + U(30)
        -- to the right of the card, or the left if it would run off
        local right = cx + w + U(18) + bw < cw
        local slide = (1 - K.Out(k)) * U(70)
        local bx = right and cx + w + U(18) - slide or cx - U(18) - bw + slide
        local by = math.Clamp(cy + U(10), 0, math.max(0, ch - bh))
        local al = 255 * math.Clamp(k * 1.6, 0, 1)
        K.Tilt(over, bx + bw / 2, by + bh / 2, (right and 1 or -1) * (1.3 + (1 - k) * 4))
        K.Paper(bx, by, bw, bh, 206, 199, 182, al, #lines, 2)
        draw.SimpleText("What they did", "FracK_Sub", bx + pad, by + pad - U(4), Color(150, 30, 26, al), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        for i, l in ipairs(lines) do
            local la = al * K.Out(k * 2.2 - i * 0.06)
            draw.SimpleText(l, "FracCr_Body", bx + pad, by + pad + U(40) + (i - 1) * lh, Color(26, 23, 21, la), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end
        draw.SimpleText(e.id, "FracCr_Tiny", bx + bw - pad, by + bh - pad + U(2), Color(92, 84, 76, al), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
        K.TiltEnd()
    end
    local cards = {}
    for _, c in ipairs(content:GetChildren()) do
        if c.creditEntry then cards[#cards + 1] = c end
    end
    over = vgui.Create("DPanel", content)
    over:SetPos(0, 0)
    over:SetSize(cw, ch)
    over:SetMouseInputEnabled(false)
    over:SetZPos(1000)
    over.Paint = function(self, w, h)
        local old = DisableClipping(true)
        for _, c in ipairs(cards) do
            if IsValid(c) and c.hov > 0.01 then Note(c, math.Clamp(c.hov, 0, 1)) end
        end
        DisableClipping(old)
    end
    content.Paint = function(self, w, h)
        local t = RealTime() - opened
        local a = K.Out(t / 0.5)
        local cy = U(38)
        if not Logo(fracLogo, X1, cy, c1W * 0.5, U(72), a) then
            K.Text(K.Say("cr h1", "Fractured", 0.1), "FracK_Head", X1, cy, Color(232, 229, 221, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        if not Logo(meleeLogo, X3, cy, c2W * 0.72, U(84), a, 0.05, 0.3, 0.96, 0.72) then
            K.Text(K.Say("cr h3", "Meleecity", 0.3), "FracK_Head", X3, cy, Color(232, 229, 221, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        K.Text(K.Say("cr h2", "Special thanks", 0.2), "FracK_Head", X2, cy, Color(232, 229, 221, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        local sub = Color(150, 146, 139, 255 * a)
        draw.SimpleText(K.Say("cr s1", "Who makes it", 0.25), "FracK_Text", X1, U(88), sub, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(K.Say("cr s2", "Their work helped build it", 0.35), "FracK_Text", X2, U(88), sub, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(K.Say("cr s3", "Who made Meleecity", 0.45), "FracK_Text", X3, U(88), sub, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
    mk("FracDC_Tag", 19, 400)
    surface.CreateFont("FracDC_Btn", { font = hg.Kit.HEAD, size = math.max(12, U(38)), weight = 400, antialias = true, extended = true })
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

-- an arc in the current draw colour
local function Ring(x, y, r, a0, a1, segs)
    local c = surface.GetDrawColor()
    local step = (a1 - a0) / segs
    for s = 0, segs - 1 do
        local t1, t2 = a0 + s * step, a0 + (s + 1) * step
        hg.Kit.Line(x + math.cos(t1) * r, y + math.sin(t1) * r, x + math.cos(t2) * r, y + math.sin(t2) * r, 1.6, c.r, c.g, c.b, c.a)
    end
end

-- one of the two big words under the card
local function DiscordButton(parent, label, primary, onClick)
    local b = vgui.Create("DButton", parent)
    b:SetText("")
    b.hov = 0
    b.Think = function(self)
        local hot = self:IsHovered()
        self.hov = LerpFT(0.18, self.hov, hot and 1 or 0)
        if hot and not self.wasHot then surface.PlaySound("ui/buttonrollover.wav") end
        self.wasHot = hot
    end
    b.Paint = function(self, bw, bh)
        local txt = self.flashText and RealTime() < self.flashUntil and self.flashText or label
        hg.Kit.Painted(txt, "FracDC_Btn", bw / 2, bh / 2, 1, self.hov, 1, primary and 236 or 185)
        return true
    end
    b.DoClick = onClick
    return b
end

function hg.OpenDiscordMenu(opts)
    opts = opts or {}
    local scr = hg.FracScreen({
        title = "Discord",
        subtitle = "News, events, bug reports and ideas",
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
            hg.Kit.Line(cx + math.cos(a) * U(200), cy + math.sin(a) * U(200), cx + math.cos(a) * len, cy + math.sin(a) * len, 1.6, 255, 255, 255, (5 + 8 * pulse + 22 * bassKick) * intro)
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
        hg.Kit.Paper(x0, y0, cardW, cardH, 14, 14, 14, 250 * intro, 21)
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
            local name = (DiscordInfo and DiscordInfo.name) or "Fractured"
            draw.SimpleText(name, "FracDC_Name", tx, y0 + U(92), Color(245, 245, 245, 255 * intro), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        draw.SimpleText(link, "FracDC_Link", tx + 2, y0 + U(150), Color(176, 172, 165, 255 * intro), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local sy = y0 + U(206)
        if DiscordInfo then
            hg.Kit.Disc(tx + U(6), sy, U(5), 96, 190, 112, (165 + 90 * math.sin(now * 3)) * intro)
            draw.SimpleText(string.Comma(DiscordInfo.online or 0) .. " online now, " .. string.Comma(DiscordInfo.members or 0) .. " members", "FracDC_Stat", tx + U(20), sy, Color(226, 222, 214, 255 * intro), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        else
            draw.SimpleText("Asking the server who is there", "FracDC_Stat", tx, sy, Color(130, 127, 122, 255 * intro), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        draw.SimpleText("Come and tell us what broke, or what you want next.", "FracDC_Tag", tx, y0 + U(244), Color(140, 137, 131, 255 * intro), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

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