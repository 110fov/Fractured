-- Rock the Vote: the map vote, in the Fractured style. Every map is a card
-- with its picture, its share of the votes and the faces of everyone who
-- picked it (click a face for their Steam profile).

if SERVER then return end

local maps = {}       -- map names in the order the server sent them
local endTime = 0     -- CurTime() the vote closes at
local startTime = 0   -- CurTime() it opened at, for the time line
local votes = {}      -- map -> number of votes
local voters = {}     -- list of { ply = Player, map = string }
local winmap = ""
local winAt = 0
local VoteCD = 0
local Menu

local function U(x) return math.max(1, math.Round(x * ScrH() / 1080)) end

local function Fonts()
    local function mk(name, size, weight, italic)
        surface.CreateFont(name, { font = "Georgia", size = U(size), weight = weight or 500, italic = italic or false, extended = true, antialias = true })
    end
    mk("FracRTV_Title", 46, 700)
    mk("FracRTV_Sub", 16, 500)
    mk("FracRTV_Timer", 52, 500)
    mk("FracRTV_Winner", 40, 700, true)
    mk("FracRTV_Cap", 14, 500)
    mk("FracRTV_Tag", 12, 700)
    mk("FracRTV_Map", 24, 700)
    mk("FracRTV_MapSmall", 19, 700)
    mk("FracRTV_Pct", 30, 500)
    mk("FracRTV_Q", 140, 500, true)
    mk("FracRTV_Logo", 44, 800)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracRTV_Fonts", function()
    Fonts()
    if IsValid(Menu) then Menu:Remove() zb.RTVMenu() end
end)

local LogoMat = Material("fractured/logo.png", "smooth mips")
local GradL = hg.GradMat("vgui/gradient-l")
local GradU = hg.GradMat("vgui/gradient-u")
local GradD = hg.GradMat("vgui/gradient-d")

local function EOut(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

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

-- cut a string down to a width, safely for names with non-latin letters
local function Fit(text, font, maxW)
    surface.SetFont(font)
    if surface.GetTextSize(text) <= maxW then return text end
    while surface.GetTextSize(text .. "...") > maxW do
        local off = utf8.offset(text, -1)
        if not off or off <= 1 then break end
        text = text:sub(1, off - 1)
    end
    return string.TrimRight(text) .. "..."
end

local function PlaySnd(name)
    local s = ({
        open = "garrysmod/ui_click.wav",
        hover = "garrysmod/ui_hover.wav",
        vote = "buttons/button14.wav",
        tick = "buttons/lightswitch2.wav",
        win = "buttons/button17.wav",
    })[name]
    if s then surface.PlaySound(s) end
end

---------------------------------------------------------------------------
-- Map names, kinds and pictures
---------------------------------------------------------------------------

local KINDS = {
    ttt = "TERROR TOWN", hmcd = "HOMICIDE", mu = "MURDER", zs = "ZOMBIE SURVIVAL",
    tdm = "TEAM DEATHMATCH", gm = "GARRY'S MOD", ph = "PROP HUNT", cs = "COUNTER-STRIKE", de = "COUNTER-STRIKE",
}

local function Prefix(map)
    local p = string.match(map, "^([^_]+)_")
    return p and string.lower(p) or nil
end

local function DisplayName(map)
    if map == "random" then return "RANDOM MAP" end
    local parts = string.Explode("_", map)
    if #parts > 1 then table.remove(parts, 1) end
    local name = string.Trim(table.concat(parts, " "))
    if name == "" then name = map end
    return string.upper(name)
end

local function Kind(map)
    if map == "random" then return "LEFT TO CHANCE" end
    local p = Prefix(map)
    return (p and KINDS[p]) or (p and string.upper(p)) or "MAP"
end

local icons = {}
local function MapIcon(map)
    if icons[map] ~= nil then return icons[map] or nil end
    local found = false
    if map ~= "random" then
        for _, path in ipairs({ "maps/thumb/" .. map .. ".png", "../maps/thumb/" .. map .. ".png", "maps/" .. map .. ".png" }) do
            local mat = Material(path, "smooth")
            if mat and not mat:IsError() then found = mat break end
        end
    end
    icons[map] = found
    return found or nil
end

---------------------------------------------------------------------------
-- Workshop pictures: every map that came from the workshop shows the
-- images off its workshop page, fading from one to the next. They're
-- downloaded once and kept in data/fractured_rtv, so later votes are instant.
---------------------------------------------------------------------------

local WS_DIR = "fractured_rtv"
local WS_MAX = 6          -- pictures per map
local mapToWsid           -- map name -> workshop id, built on first use
local wsSlides = {}       -- wsid -> list of materials, filled as they arrive
local wsState = {}        -- wsid -> "busy" / "done"
-- bumped when the scraper changes, so maps cached with only their main
-- picture (the old scraper missed the screenshots) are fetched again
local WS_CACHE = "v2"

local function BuildMapIndex()
    mapToWsid = {}
    for _, a in ipairs(engine.GetAddons() or {}) do
        if a.mounted and a.wsid and a.title then
            local found = file.Find("maps/*.bsp", a.title) or {}
            for _, f in ipairs(found) do
                mapToWsid[string.lower(string.StripExtension(f))] = tostring(a.wsid)
            end
        end
    end
end

local function AddSlide(wsid, path)
    local mat = Material("../data/" .. path, "smooth mips")
    if not mat or mat:IsError() or mat:Width() <= 8 then return end
    local list = wsSlides[wsid] or {}
    list[#list + 1] = mat
    wsSlides[wsid] = list
end

-- what kind of picture the bytes are (Material only takes png and jpg)
local function ImgExt(body)
    if not body or #body < 8 then return end
    if body:sub(2, 4) == "PNG" then return "png" end
    if body:byte(1) == 0xFF and body:byte(2) == 0xD8 then return "jpg" end
end

local function DownloadSlides(wsid, urls)
    local n = math.min(#urls, WS_MAX)
    if n == 0 then wsState[wsid] = "done" return end
    local saved, left = {}, n
    local function finish()
        left = left - 1
        if left > 0 then return end
        local list = {}
        for i = 1, n do if saved[i] then list[#list + 1] = saved[i] end end
        file.Write(WS_DIR .. "/" .. wsid .. "_" .. WS_CACHE .. ".json", util.TableToJSON(list))
        wsState[wsid] = "done"
    end
    for i = 1, n do
        -- ask Steam for a screen-sized copy instead of the full upload
        local url = urls[i] .. "?imw=1280&imh=720&ima=fit&impolicy=Letterbox&imcolor=%23000000&letterbox=false"
        http.Fetch(url, function(body)
            local ext = ImgExt(body)
            if ext then
                -- new names too: the engine keeps a texture by its path, so
                -- reusing an old file name would show the old picture
                local path = WS_DIR .. "/" .. wsid .. "_" .. WS_CACHE .. "_" .. i .. "." .. ext
                file.Write(path, body)
                saved[i] = path
                AddSlide(wsid, path)
            end
            finish()
        end, finish)
    end
end

-- the workshop page: the main picture first, then the screenshots
local function ScrapePage(html)
    local urls, seen = {}, {}
    local function add(u)
        u = u and string.match(u, "^(https://[%w%.%-]+/ugc/[%w]+/[%w]+/)")
        if u and not seen[u] then seen[u] = true urls[#urls + 1] = u end
    end
    for u in string.gmatch(html, 'id="previewImageMain"[^>]-src="([^"]+)"') do add(u) end
    -- the screenshots: the page lists them in script tables (their <img> tags
    -- are numbered "previewImage<id>" and only hold a placeholder gif)
    for u in string.gmatch(html, "'%d+'%s*:%s*'(https://[^']+)'") do add(u) end
    for u in string.gmatch(html, "'url'%s*:%s*'(https://[^']+)'") do add(u) end
    for u in string.gmatch(html, 'id="previewImage%d*"[^>]-src="([^"]+)"') do add(u) end
    for u in string.gmatch(html, "ShowEnlargedImagePreview%(%s*'([^']+)'") do add(u) end
    return urls
end

local function FetchWorkshop(wsid)
    if wsState[wsid] then return end
    wsState[wsid] = "busy"
    file.CreateDir(WS_DIR)

    -- already downloaded on an earlier vote
    local cached = file.Read(WS_DIR .. "/" .. wsid .. "_" .. WS_CACHE .. ".json", "DATA")
    local list = cached and util.JSONToTable(cached)
    if list and #list > 0 then
        for _, path in ipairs(list) do
            if file.Exists(path, "DATA") then AddSlide(wsid, path) end
        end
        if wsSlides[wsid] and #wsSlides[wsid] > 0 then wsState[wsid] = "done" return end
    end

    http.Fetch("https://steamcommunity.com/sharedfiles/filedetails/?id=" .. wsid, function(html)
        local urls = ScrapePage(html or "")
        if #urls > 0 then DownloadSlides(wsid, urls) return end
        -- the page gave nothing usable: fall back to the addon's one preview
        steamworks.FileInfo(wsid, function(info)
            local u = info and info.previewurl
            if u and u ~= "" then
                DownloadSlides(wsid, { string.match(u, "^([^%?]+)") or u })
            else
                wsState[wsid] = "done"
            end
        end)
    end, function() wsState[wsid] = "done" end)
end

-- the pictures for a map (may be empty for a while, they fill in as they load)
local function MapSlides(map)
    if map == "random" then return end
    if not mapToWsid then BuildMapIndex() end
    local wsid = mapToWsid[string.lower(map)]
    if not wsid then return end
    FetchWorkshop(wsid)
    return wsSlides[wsid]
end

-- draw a picture filling the box, cropped to keep its proportions; zoom > 1 pushes in
local function DrawCover(mat, x, y, w, h, zoom, r, g, b, a)
    local mw, mh = mat:Width(), mat:Height()
    if mw <= 0 or mh <= 0 then mw, mh = 1, 1 end
    local boxR, imgR = w / h, mw / mh
    local uw, vh = 1, 1
    if imgR > boxR then uw = boxR / imgR else vh = imgR / boxR end
    uw, vh = uw / zoom, vh / zoom
    local u0, v0 = (1 - uw) / 2, (1 - vh) / 2
    surface.SetMaterial(mat)
    surface.SetDrawColor(r, g, b, a or 255)
    surface.DrawTexturedRectUV(x, y, w, h, u0, v0, u0 + uw, v0 + vh)
    draw.NoTexture()
end

---------------------------------------------------------------------------
-- Vote state helpers
---------------------------------------------------------------------------

local function TotalVotes()
    local n = 0
    for _, v in pairs(votes) do if v > 0 then n = n + v end end
    return n
end

local function VotersOf(map)
    local list = {}
    for _, e in ipairs(voters) do
        if e.map == map and IsValid(e.ply) then list[#list + 1] = e.ply end
    end
    table.sort(list, function(a, b) return a:EntIndex() < b:EntIndex() end)
    return list
end

local function MyVote()
    local me = LocalPlayer()
    for _, e in ipairs(voters) do
        if e.ply == me then return e.map end
    end
end

local function IsWinner(map)
    if winmap == "" then return false end
    if map == winmap then return true end
    -- "random" was picked: the server sends the real map it rolled
    return map == "random" and not table.HasValue(maps, winmap)
end

local function Leading()
    local best = 0
    for _, m in ipairs(maps) do best = math.max(best, votes[m] or 0) end
    return best
end

---------------------------------------------------------------------------
-- A map card
---------------------------------------------------------------------------

local function MakeAvatar(card, ply, size)
    local b = vgui.Create("DButton", card)
    b:SetText("")
    b:SetSize(size, size)
    b.ply = ply
    b.born = RealTime()
    local av = vgui.Create("AvatarImage", b)
    av:SetPos(1, 1)
    av:SetSize(size - 2, size - 2)
    av:SetPlayer(ply, 64)
    av:SetMouseInputEnabled(false)
    b.Paint = function(s, w, h)
        surface.SetDrawColor(0, 0, 0, 255)
        surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(255, 255, 255, s:IsHovered() and 255 or 110)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end
    b.Think = function(s)
        s:SetAlpha(255 * EOut((RealTime() - s.born) / 0.25))
    end
    b.DoClick = function(s)
        if IsValid(s.ply) then
            PlaySnd("vote")
            s.ply:ShowProfile()
        end
    end
    b.OnCursorEntered = function() PlaySnd("hover") end
    return b
end

local function MakeCard(parent, map, order)
    local c = vgui.Create("DButton", parent)
    c:SetText("")
    c.map = map
    c.name = DisplayName(map)
    c.kind = Kind(map)
    c.icon = MapIcon(map)
    c.order = order
    MapSlides(map) -- start the download now
    c.born = RealTime() + 0.15 + order * 0.04
    c.hov = 0
    c.pct = 0
    c.dim = 0
    c.avatars = {}
    c.sig = nil
    c:SetAlpha(0)

    function c:Layout()
        local w, h = self:GetWide(), self:GetTall()
        local P, AV, gap = U(14), U(26), U(5)
        surface.SetFont("FracRTV_Pct")
        local pw = surface.GetTextSize("100%")
        surface.SetFont("FracRTV_Cap")
        local vw = surface.GetTextSize("99 VOTES")
        local avail = w - P * 2 - pw - vw - U(22)
        local fit = math.max(1, math.floor((avail + gap) / (AV + gap)))
        local list = self.list or {}
        local shown = #list > fit and fit - 1 or #list
        self.more = #list - shown
        for i, b in ipairs(self.avatars) do
            b:SetPos(P + (i - 1) * (AV + gap), h - U(3) - U(12) - AV)
        end
        self.moreX = P + shown * (AV + gap)
        self.avY, self.avSize = h - U(3) - U(12) - AV, AV
        self.shownCount = shown
    end

    function c:Think()
        local now = RealTime()
        self:SetAlpha(255 * EOut((now - self.born) / 0.35))
        local dt = math.min(FrameTime(), 0.1)
        local hovered = winmap == "" and (self:IsHovered() or self:IsChildHovered())
        self.hov = self.hov + ((hovered and 1 or 0) - self.hov) * (1 - math.exp(-dt * 12))
        local total = TotalVotes()
        local target = total > 0 and math.max(0, votes[self.map] or 0) / total or 0
        self.pct = self.pct + (target - self.pct) * (1 - math.exp(-dt * 7))
        local d = (winmap ~= "" and not IsWinner(self.map)) and EOut((now - winAt) / 0.6) or 0
        self.dim = d

        -- the faces of who picked this map
        local list = VotersOf(self.map)
        local sig = {}
        for i, p in ipairs(list) do sig[i] = p:EntIndex() end
        sig = table.concat(sig, ",")
        if sig ~= self.sig then
            self.sig = sig
            self.list = list
            local old = {}
            for _, b in ipairs(self.avatars) do if IsValid(b) then old[b.ply] = b end end
            self.avatars = {}
            self:Layout()
            for i = 1, self.shownCount do
                local p = list[i]
                self.avatars[i] = old[p] or MakeAvatar(self, p, U(26))
                old[p] = nil
            end
            for _, b in pairs(old) do if IsValid(b) then b:Remove() end end
            self:Layout()
        end
    end

    function c:PerformLayout() self.sig = nil self:Layout() end -- resized: refit the faces

    function c:Paint(w, h)
        local now = RealTime()
        local P = U(14)
        local hov = self.hov
        local mine = MyVote() == self.map
        local win = IsWinner(self.map)

        -- the picture, pushing in a little on hover
        surface.SetDrawColor(14, 14, 14, 255)
        surface.DrawRect(0, 0, w, h)
        local slides = MapSlides(self.map)
        local lit = 150 + 105 * math.max(hov, win and 1 or 0)
        if slides and #slides > 0 then
            -- each picture holds, then fades into the next while slowly pushing in.
            -- the cards are offset so they don't all change at once.
            local HOLD, FADE = 4.5, 1.2
            local period = HOLD + FADE
            local tt = now + (self.order or 0) * 1.3
            local idx = math.floor(tt / period)
            local into = tt - idx * period
            local cur = slides[idx % #slides + 1]
            local zoom = 1.02 + 0.06 * (into / period) + 0.05 * hov
            DrawCover(cur, 0, 0, w, h, zoom, lit, lit, lit)
            if #slides > 1 and into > HOLD then
                local k = (into - HOLD) / FADE
                k = k * k * (3 - 2 * k)
                local nxt = slides[(idx + 1) % #slides + 1]
                DrawCover(nxt, 0, 0, w, h, 1.02 + 0.05 * hov, lit, lit, lit, 255 * k)
            end
        elseif self.icon then
            DrawCover(self.icon, 0, 0, w, h, 1 + 0.06 * hov, lit, lit, lit)
        elseif self.map == "random" then
            -- the question mark, slowly breathing
            local a = 22 + 10 * math.sin(now * 1.6) + 20 * hov
            draw.SimpleText("?", "FracRTV_Q", w / 2, h * 0.4, Color(255, 255, 255, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            -- no picture: the name huge and faint behind
            draw.SimpleText(string.sub(self.name, 1, 1), "FracRTV_Q", w / 2, h * 0.4, Color(255, 255, 255, 14 + 10 * hov), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        -- dark at the bottom so the words read
        surface.SetMaterial(GradD)
        surface.SetDrawColor(0, 0, 0, 250)
        surface.DrawTexturedRect(0, h * 0.25, w, h * 0.75 + 1)
        surface.SetMaterial(GradU)
        surface.SetDrawColor(0, 0, 0, 140)
        surface.DrawTexturedRect(0, 0, w, h * 0.35)
        draw.NoTexture()

        -- top left: what kind of map
        surface.SetFont("FracRTV_Tag")
        local kw, kh = surface.GetTextSize(self.kind)
        surface.SetDrawColor(0, 0, 0, 200)
        surface.DrawRect(P, P, kw + U(14), kh + U(8))
        surface.SetDrawColor(255, 255, 255, 40)
        surface.DrawOutlinedRect(P, P, kw + U(14), kh + U(8), 1)
        draw.SimpleText(self.kind, "FracRTV_Tag", P + U(7), P + U(4), Color(200, 200, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        -- top right: your vote / the winner
        local badge = win and "NEXT MAP" or (mine and "YOUR VOTE" or nil)
        if badge then
            local bw = surface.GetTextSize(badge)
            local bx = w - P - bw - U(14)
            surface.SetDrawColor(win and Color(255, 255, 255) or Color(235, 235, 235))
            surface.DrawRect(bx, P, bw + U(14), kh + U(8))
            draw.SimpleText(badge, "FracRTV_Tag", bx + U(7), P + U(4), Color(0, 0, 0), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        -- bottom right: the share of the votes
        local count = math.max(0, votes[self.map] or 0)
        local pctText = math.Round(self.pct * 100) .. "%"
        local baseY = h - U(3) - U(10)
        surface.SetFont("FracRTV_Pct")
        local pw = surface.GetTextSize(pctText)
        local leading = count > 0 and count == Leading()
        draw.SimpleText(pctText, "FracRTV_Pct", w - P, baseY + U(4), Color(255, 255, 255, (count > 0 or win) and 255 or 90), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)

        -- next to it: the vote count, or whose face is under the cursor
        local who
        for _, b in ipairs(self.avatars) do
            if IsValid(b) and b:IsHovered() and IsValid(b.ply) then who = b.ply end
        end
        local capRight = w - P - pw - U(10)
        if who then
            local nick = Fit(string.upper(who:Nick()), "FracRTV_Cap", math.max(U(40), capRight - (self.moreX or P) - U(8)))
            draw.SimpleText(nick, "FracRTV_Cap", capRight, baseY - U(4), Color(255, 255, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
            draw.SimpleText("STEAM PROFILE", "FracRTV_Tag", capRight, baseY - U(4) - U(15), Color(150, 150, 150), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
        elseif count > 0 then
            draw.SimpleText(count .. (count == 1 and " VOTE" or " VOTES"), "FracRTV_Cap", capRight, baseY - U(4), Color(170, 170, 170), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
        end

        -- bottom left: the faces, or a prompt when there are none
        if (self.more or 0) > 0 then
            local s = self.avSize
            surface.SetDrawColor(0, 0, 0, 220)
            surface.DrawRect(self.moreX, self.avY, s, s)
            surface.SetDrawColor(255, 255, 255, 110)
            surface.DrawOutlinedRect(self.moreX, self.avY, s, s, 1)
            draw.SimpleText("+" .. self.more, "FracRTV_Tag", self.moreX + s / 2, self.avY + s / 2, Color(230, 230, 230), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        elseif #(self.list or {}) == 0 and winmap == "" then
            local prompt = hov > 0.5 and "CLICK TO VOTE" or "NO VOTES YET"
            draw.SimpleText(prompt, "FracRTV_Cap", P, (self.avY or h) + (self.avSize or 0) / 2, Color(255, 255, 255, 70 + 150 * hov), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        -- the name, scrambling in, shrinking to fit
        local nameY = (self.avY or h) - U(8)
        local font = "FracRTV_Map"
        surface.SetFont(font)
        if surface.GetTextSize(self.name) > w - P * 2 then font = "FracRTV_MapSmall" end
        local name = Fit(Scramble(self.name, (now - self.born) / 0.5), font, w - P * 2)
        draw.SimpleText(name, font, P + 1, nameY + 1, Color(0, 0, 0, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
        draw.SimpleText(name, font, P, nameY, Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)

        -- the bar along the bottom edge
        local bh = U(3)
        surface.SetDrawColor(255, 255, 255, 28)
        surface.DrawRect(0, h - bh, w, bh)
        surface.SetDrawColor(255, 255, 255, leading and 255 or 170)
        surface.DrawRect(0, h - bh, math.Round(w * self.pct), bh)

        -- the frame: brighter on hover, solid for your vote, pulsing for the winner
        local fa = 30 + 120 * hov
        if mine then fa = math.max(fa, 200) end
        if win then fa = 180 + 75 * math.sin(now * 5) end
        surface.SetDrawColor(255, 255, 255, fa)
        surface.DrawOutlinedRect(0, 0, w, h, (mine or win) and 2 or 1)

        -- everything that lost goes dark
        if self.dim > 0 then
            surface.SetDrawColor(0, 0, 0, 200 * self.dim)
            surface.DrawRect(0, 0, w, h)
        end
    end

    function c:PaintOver(w, h)
        -- keep the losers' faces dark too
        if self.dim > 0 then
            surface.SetDrawColor(0, 0, 0, 200 * self.dim)
            for _, b in ipairs(self.avatars) do
                if IsValid(b) then
                    local x, y = b:GetPos()
                    surface.DrawRect(x, y, b:GetWide(), b:GetTall())
                end
            end
        end
    end

    c.OnCursorEntered = function(s)
        if winmap == "" and s.hov < 0.3 then PlaySnd("hover") end
    end

    c.DoClick = function(s)
        if winmap ~= "" or VoteCD > CurTime() then return end
        if MyVote() == s.map then return end
        VoteCD = CurTime() + 0.6
        PlaySnd("vote")
        net.Start("ZB_RockTheVote_vote")
            net.WriteString(s.map)
        net.SendToServer()
    end

    return c
end

---------------------------------------------------------------------------
-- The screen
---------------------------------------------------------------------------

function zb.RTVMenu()
    if #maps == 0 then return end
    if IsValid(Menu) then Menu:Remove() end
    system.FlashWindow()
    PlaySnd("open")

    -- the vote takes over from the round-end screen
    if hg and hg.CancelRoundEndScreen then hg.CancelRoundEndScreen() end

    local fr = vgui.Create("EditablePanel")
    Menu = fr
    zb.RTVMenuPanel = fr
    fr:SetSize(ScrW(), ScrH())
    fr:MakePopup()
    fr:SetKeyboardInputEnabled(false)
    fr.opened = RealTime()
    fr.title = "ROCK THE VOTE"
    fr.lastTick = -1
    fr:SetAlpha(0)

    local M = U(64)
    local headH = U(118)
    local footH = U(70)

    fr.Think = function(s)
        s:SetAlpha(255 * EOut((RealTime() - s.opened) / 0.3))
        -- a tick for each of the last five seconds
        if winmap == "" then
            local rem = math.ceil(endTime - CurTime())
            if rem <= 5 and rem >= 1 and rem ~= s.lastTick then
                s.lastTick = rem
                PlaySnd("tick")
            end
        end
    end

    fr.Paint = function(s, w, h)
        local now = RealTime()
        local age = now - s.opened
        if hg and hg.DrawBlur then hg.DrawBlur(s, 6) end
        surface.SetDrawColor(6, 6, 6, 228)
        surface.DrawRect(0, 0, w, h)
        -- dark closing in from the sides
        local vw = math.Round(w * 0.22)
        surface.SetMaterial(GradL)
        surface.SetDrawColor(0, 0, 0, 200)
        surface.DrawTexturedRect(0, 0, vw, h)
        surface.DrawTexturedRectUV(w - vw, 0, vw, h, 1, 0, 0, 1)
        draw.NoTexture()

        -- the logo, then the title beside it
        local lh = U(58)
        local lw = lh * 4
        local lx, ly = M, M
        if LogoMat and not LogoMat:IsError() then
            surface.SetMaterial(LogoMat)
            surface.SetDrawColor(255, 255, 255, 255)
            surface.DrawTexturedRect(lx, ly, lw, lh)
            draw.NoTexture()
        else
            draw.SimpleText("FRACTURED", "FracRTV_Logo", lx, ly + lh / 2, Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            surface.SetFont("FracRTV_Logo")
            lw = surface.GetTextSize("FRACTURED")
        end
        local tx = lx + lw + U(28)
        surface.SetDrawColor(255, 255, 255, 60)
        surface.DrawRect(tx - U(14), ly + U(4), 1, lh - U(8))
        local title = winmap ~= "" and "THE VOTE IS IN" or "ROCK THE VOTE"
        if title ~= s.title then s.title = title s.titleAt = now end
        local tp = (now - (s.titleAt or s.opened)) / 0.6
        draw.SimpleText(Scramble(title, tp), "FracRTV_Title", tx, ly + lh / 2 + U(10), Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
        local sub = winmap ~= "" and "THE SERVER IS CHANGING MAP" or "PICK WHERE THE NEXT ROUND IS PLAYED"
        draw.SimpleText(Scramble(sub, (age - 0.2) / 0.7), "FracRTV_Sub", tx + U(2), ly + lh / 2 + U(14), Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        -- right: time left, or the map that won
        local rx = w - M
        if winmap == "" then
            local rem = math.max(0, endTime - CurTime())
            local r = math.ceil(rem)
            local urgent = r <= 5
            local col = urgent and Color(255, 255, 255, 170 + 85 * math.abs(math.sin(now * 4))) or Color(255, 255, 255)
            draw.SimpleText(string.format("%d:%02d", math.floor(r / 60), r % 60), "FracRTV_Timer", rx, ly + lh + U(6), col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
            draw.SimpleText("TIME LEFT", "FracRTV_Cap", rx, ly - U(2), Color(140, 140, 140), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        else
            local wa = EOut((now - winAt) / 0.5)
            local wname = Fit(Scramble(DisplayName(winmap), (now - winAt) / 0.8), "FracRTV_Winner", w * 0.38)
            draw.SimpleText(wname, "FracRTV_Winner", rx, ly + lh + U(6), Color(255, 255, 255, 255 * wa), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
            draw.SimpleText("NEXT MAP", "FracRTV_Cap", rx, ly - U(2), Color(140, 140, 140, 255 * wa), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        end

        -- the rule under the header; the bright part is the time that's left
        local ry = M + headH - U(22)
        local grow = EOut(age / 0.7)
        surface.SetDrawColor(255, 255, 255, 40)
        surface.DrawRect(M, ry, (w - M * 2) * grow, 1)
        local frac = 1
        if winmap == "" then
            frac = math.Clamp((endTime - CurTime()) / math.max(1, endTime - startTime), 0, 1)
        end
        surface.SetDrawColor(255, 255, 255, 220)
        surface.DrawRect(M, ry - 1, (w - M * 2) * grow * frac, 2)

        -- footer
        local fy = h - M - footH / 2 + U(18)
        surface.SetDrawColor(255, 255, 255, 40)
        surface.DrawRect(M, h - M - footH + U(18), (w - M * 2) * grow, 1)
        local voted = 0
        for _, e in ipairs(voters) do if IsValid(e.ply) then voted = voted + 1 end end
        local players = math.max(player.GetCount(), 1)
        draw.SimpleText(voted .. " OF " .. players .. (players == 1 and " PLAYER HAS VOTED" or " PLAYERS HAVE VOTED"), "FracRTV_Sub", M, fy, Color(200, 200, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local hint = winmap ~= "" and "SEE YOU THERE" or "CLICK A MAP TO VOTE   /   CLICK A FACE FOR THEIR STEAM PROFILE"
        draw.SimpleText(hint, "FracRTV_Cap", w / 2, fy, Color(130, 130, 130), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    -- close; !rtv brings it back while the vote is running
    local close = vgui.Create("DButton", fr)
    close:SetText("")
    surface.SetFont("FracRTV_Sub")
    local cw = surface.GetTextSize("CLOSE")
    surface.SetFont("FracRTV_Tag")
    local cw2 = surface.GetTextSize("!RTV TO REOPEN")
    close:SetSize(math.max(cw, cw2) + U(4), U(40))
    close:SetPos(ScrW() - M - close:GetWide(), ScrH() - M - footH / 2 + U(18) - U(20))
    close.hov = 0
    close.Paint = function(s, w, h)
        s.hov = Lerp(math.min(FrameTime() * 12, 1), s.hov, s:IsHovered() and 1 or 0)
        local c = 160 + 95 * s.hov
        draw.SimpleText("CLOSE", "FracRTV_Sub", w, U(4), Color(c, c, c), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        surface.SetFont("FracRTV_Sub")
        local tw, th = surface.GetTextSize("CLOSE")
        surface.SetDrawColor(255, 255, 255, 255 * s.hov)
        surface.DrawRect(w - tw * s.hov, U(4) + th, tw * s.hov, 1)
        draw.SimpleText("!RTV TO REOPEN", "FracRTV_Tag", w, h, Color(110, 110, 110), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    end
    close.OnCursorEntered = function() PlaySnd("hover") end
    close.DoClick = function()
        PlaySnd("vote")
        if IsValid(Menu) then Menu:Remove() end
    end

    -- the grid of cards, as big as the space allows
    local grid = vgui.Create("Panel", fr)
    grid:SetPos(M, M + headH)
    grid:SetSize(ScrW() - M * 2, ScrH() - M * 2 - headH - footH)
    local cards = {}
    for i, m in ipairs(maps) do cards[i] = MakeCard(grid, m, i) end
    grid.PerformLayout = function(s, W, H)
        local n = #cards
        if n == 0 then return end
        local gap = U(16)
        local best
        for cols = 2, 7 do
            local rows = math.ceil(n / cols)
            local cwid = (W - (cols - 1) * gap) / cols
            local chei = (H - (rows - 1) * gap) / rows
            local cardW = math.min(cwid, chei / 0.62)
            if not best or cardW > best.w then best = { cols = cols, rows = rows, w = cardW } end
        end
        local cw, ch = math.floor(best.w), math.floor(best.w * 0.62)
        local totalH = best.rows * ch + (best.rows - 1) * gap
        local y0 = math.floor((H - totalH) / 2)
        for i, card in ipairs(cards) do
            local row = math.floor((i - 1) / best.cols)
            local col = (i - 1) % best.cols
            local inRow = math.min(best.cols, n - row * best.cols)
            local rowW = inRow * cw + (inRow - 1) * gap
            local x0 = math.floor((W - rowW) / 2)
            card:SetPos(x0 + col * (cw + gap), y0 + row * (ch + gap))
            card:SetSize(cw, ch)
        end
    end
    grid:InvalidateLayout(true)
end

---------------------------------------------------------------------------
-- Networking
---------------------------------------------------------------------------

net.Receive("ZB_RockTheVote_start", function()
    maps = net.ReadTable() or {}
    endTime = net.ReadFloat()
    startTime = CurTime()
    votes, voters, winmap = {}, {}, ""
    zb.RTVMenu()
end)

net.Receive("RTVMenu", function()
    zb.RTVMenu()
end)

net.Receive("ZB_RockTheVote_voteCLreg", function()
    votes = net.ReadTable() or {}
    voters = {}
    if (net.BytesLeft and net.BytesLeft() or 0) > 0 then
        local n = net.ReadUInt(8)
        for i = 1, n do
            local ply = net.ReadEntity()
            local m = net.ReadString()
            if IsValid(ply) then voters[#voters + 1] = { ply = ply, map = m } end
        end
    end
end)

net.Receive("ZB_RockTheVote_end", function()
    winmap = net.ReadString()
    winAt = RealTime()
    PlaySnd("win")
    if not IsValid(Menu) then zb.RTVMenu() end
end)
