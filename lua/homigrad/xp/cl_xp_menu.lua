-- Player stats card, in the Fractured menu style (black / white, serif).
--   hg.DrawPlayerStats(parent)  -- builds the card centred inside `parent` (the main menu uses this)
--   hg_xp / !xp / !stats        -- opens it on its own over the game

local function SX(px) return math.Round(px * ScrW() / 1920) end
local function SY(px) return math.Round(px * ScrH() / 1080) end

local function CreateFonts()
    local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local function mk(name, size, weight)
        surface.CreateFont(name, { font = face, size = math.max(10, SY(size)), weight = weight, antialias = true, extended = true })
    end
    mk("FracXP_Title", 46, 500)
    mk("FracXP_Name", 28, 500)
    mk("FracXP_Rank", 19, 400)
    mk("FracXP_Level", 76, 500)
    mk("FracXP_Small", 18, 400)
    mk("FracXP_Label", 17, 400)
    mk("FracXP_Value", 30, 500)
    mk("FracXP_Hint", 15, 400)
end
CreateFonts()
hook.Add("OnScreenSizeChanged", "FracXP_Fonts", CreateFonts)

local col_white = Color(240, 240, 240)
local col_text = Color(205, 205, 205)
local col_faint = Color(200, 200, 200, 110)
local col_label = Color(185, 185, 185, 170)

local function EaseOut(x)
    x = math.Clamp(x, 0, 1)
    return 1 - (1 - x) ^ 3
end

local function Stat(ply, fn, nw)
    if ply[fn] then return ply[fn](ply) or 0 end
    return ply:GetNWInt(nw or fn, 0)
end

local CARD_W, CARD_H = 680, 806

-- stat kinds: nil = whole number, "dec" = 2 decimals, "money" = $, "signed" = +/-,
-- "text" = shown as is
local function Collect()
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local level = Stat(ply, "GetXPLevel")
    local kills, deaths = Stat(ply, "GetXPKills"), Stat(ply, "GetXPDeaths")
    local rank = (XP and XP.GetRank) and XP.GetRank(level) or ""
    local money = ply.GetFracture and ply:GetFracture() or ply:GetNWInt("hg_xp_fracture", 0)
    local karma = tonumber(ply:GetNetVar("Karma")) or tonumber(ply.Karma) or 100
    local roundSet = ply:GetNWBool("hg_karma_round_set", false)
    local topWeapon = ply:GetNWString("hg_xp_topweapon", "")
    return {
        name = ply:Nick(),
        rank = rank,
        level = level,
        into = ply:GetNWInt("hg_xp_into", 0),
        need = ply:GetNWInt("hg_xp_need", 0),
        stats = {
            { "Total XP", Stat(ply, "GetXP") },
            { "Money", money, "money" },
            { "Kills", kills },
            { "Deaths", deaths },
            { "K/D Ratio", kills / math.max(deaths, 1), "dec" },
            { "Headshots", ply:GetNWInt("hg_xp_headshots", 0) },
            { "Current Streak", Stat(ply, "GetXPStreak") },
            { "Best Streak", Stat(ply, "GetXPBestStreak") },
            { "Karma", math.Round(karma) },
            { "Karma Last Round", roundSet and math.Round(ply:GetNWFloat("hg_karma_round", 0), 1) or "-", roundSet and "signed" or "text" },
            { "Discoveries", ply:GetNWInt("hg_xp_discoveries", 0) },
            { "Most Used Weapon", topWeapon ~= "" and topWeapon or "None yet", "text" },
        },
    }
end
-- Card ------------------------------------------------------------------------

local CARD = {}

function CARD:Init()
    self:SetSize(SX(CARD_W), SY(CARD_H))
    self.OpenTime = RealTime()
    self:SetAlpha(0)
    self:AlphaTo(255, 0.2, 0)
end

local function FormatStat(value, kind, p)
    if kind == "text" then return tostring(value) end
    if kind == "dec" then return string.format("%.2f", value * p) end
    if kind == "signed" then
        local v = value * p
        if math.abs(value) < 0.05 then return "0" end
        local s = (math.floor(math.abs(v) * 10 + 0.5) / 10)
        return (value > 0 and "+" or "-") .. s
    end
    local s = string.Comma(math.Round(value * p))
    if kind == "money" then return "$" .. s end
    return s
end

local function DrawStatCell(x, y, w, label, value, k, kind, delay)
    local p = EaseOut(k - delay)
    local shown = FormatStat(value, kind, p)
    draw.SimpleText(string.upper(label), "FracXP_Label", x, y, col_label, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    -- long text (weapon names) drops to a smaller font so it fits beside the label
    surface.SetFont("FracXP_Label")
    local lw = surface.GetTextSize(string.upper(label))
    local font = "FracXP_Value"
    surface.SetFont(font)
    if surface.GetTextSize(shown) > w - lw - SX(14) then font = "FracXP_Small" end
    local col = col_white
    if kind == "signed" and value ~= 0 then col = value > 0 and Color(235, 235, 235) or Color(150, 150, 150) end
    draw.SimpleText(shown, font, x + w, y + SY(4), Color(col.r, col.g, col.b, 255 * math.Clamp(p * 1.5, 0, 1)), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    surface.SetDrawColor(225, 225, 225, 60)
    surface.DrawRect(x, y + SY(10), math.Round(w * EaseOut((k - delay) * 1.3)), 1)
end
function CARD:Paint(w, h)
    local d = Collect()
    if not d then return end
    local age = RealTime() - self.OpenTime
    local k = age / 0.9 -- count-up / grow progress
    local cx = w / 2

    -- soft dark backing so it reads over anything
    surface.SetDrawColor(0, 0, 0, 120)
    surface.DrawRect(0, 0, w, h)
    surface.SetDrawColor(230, 230, 230, 45)
    surface.DrawOutlinedRect(0, 0, w, h, 1)

    local y = SY(58)
    draw.SimpleText("Player Stats", "FracXP_Title", cx, y, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    y = y + SY(42)
    surface.SetDrawColor(225, 225, 225, 150)
    local rw = math.Round((w - SX(120)) * EaseOut(age / 0.6))
    surface.DrawRect(cx - rw / 2, y, rw, 1)

    y = y + SY(40)
    draw.SimpleText(d.name, "FracXP_Name", cx, y, col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    y = y + SY(28)
    if d.rank ~= "" then
        draw.SimpleText(string.upper(d.rank), "FracXP_Rank", cx, y, col_faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    y = y + SY(68)
    draw.SimpleText("Level " .. d.level, "FracXP_Level", cx, y, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    -- XP bar: thin line, fills in on open
    local pad = SX(60)
    local barW = w - pad * 2
    y = y + SY(62)
    surface.SetDrawColor(255, 255, 255, 35)
    surface.DrawRect(pad, y, barW, SY(3))
    local frac = d.need > 0 and math.Clamp(d.into / d.need, 0, 1) or 1
    surface.SetDrawColor(240, 240, 240, 230)
    surface.DrawRect(pad, y, math.Round(barW * frac * EaseOut(k)), SY(3))
    local xpText = d.need > 0 and (string.Comma(d.into) .. " / " .. string.Comma(d.need) .. " XP") or "MAX LEVEL"
    draw.SimpleText(xpText, "FracXP_Small", pad + barW, y + SY(12), col_faint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    if d.need > 0 then
        draw.SimpleText("Level " .. (d.level + 1), "FracXP_Small", pad, y + SY(12), col_faint, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    -- stats grid: two columns
    local gap = SX(50)
    local colW = (barW - gap) / 2
    local top = y + SY(90)
    local rowH = SY(62)
    for i, s in ipairs(d.stats) do
        local c = (i - 1) % 2
        local r = math.floor((i - 1) / 2)
        DrawStatCell(pad + c * (colW + gap), top + r * rowH, colW, s[1], s[2], k, s[3], i * 0.04)
    end

    draw.SimpleText("Kill players to earn XP  |  type !xp anywhere to open this", "FracXP_Hint", cx, h - SY(26), col_faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("FracStatsCard", CARD, "DPanel")

-- builds the card centred inside a parent panel (used by the main menu)
function hg.DrawPlayerStats(parent)
    local card = vgui.Create("FracStatsCard", parent)
    local function centre()
        if IsValid(card) and IsValid(parent) then
            card:SetPos(math.Round((parent:GetWide() - card:GetWide()) / 2), math.Round((parent:GetTall() - card:GetTall()) / 2))
        end
    end
    centre()
    card.Think = centre
    return card
end

-- Standalone (!xp) ----------------------------------------------------------------

local overlay

local function OpenMenu()
    if IsValid(overlay) then overlay:Remove() overlay = nil return end

    overlay = vgui.Create("EditablePanel")
    overlay:SetSize(ScrW(), ScrH())
    overlay:SetAlpha(0)
    overlay:AlphaTo(255, 0.15, 0)
    overlay:MakePopup()
    function overlay:Paint(w, h)
        surface.SetDrawColor(0, 0, 0, 190)
        surface.DrawRect(0, 0, w, h)
    end
    function overlay:OnMousePressed() self:Remove() end -- click outside the card closes it
    function overlay:OnKeyCodePressed(key)
        if key == KEY_ESCAPE or key == KEY_TAB then self:Remove() end
    end
    hg.DrawPlayerStats(overlay)

    local close = vgui.Create("DButton", overlay)
    close:SetText("")
    close:SetSize(SX(170), SY(44))
    close:SetPos(math.Round((ScrW() - close:GetWide()) / 2), math.Round(ScrH() / 2 + SY(CARD_H) / 2 + SY(6)))
    function close:Paint(w, h)
        local c = self:IsHovered() and 255 or 190
        draw.SimpleText("Close", "FracXP_Name", w / 2, h / 2, Color(c, c, c), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    function close:DoClick() overlay:Remove() end
end

concommand.Add("hg_xp", function()
    OpenMenu()
end)

hook.Add("OnPlayerChat", "hg_xp_chat_open", function(ply, text)
    if ply ~= LocalPlayer() then return end

    local cmd = string.Trim(string.lower(text or ""))

    if cmd == "!xp" or cmd == "!stats" or cmd == "!level" or cmd == "!rank" then
        RunConsoleCommand("hg_xp")
        return true
    end
end)
