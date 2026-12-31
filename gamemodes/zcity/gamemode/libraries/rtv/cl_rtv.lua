-- Rock the Vote: the map vote, in the Fractured style. Every map is a strip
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
    mk("FracRTV_Title", 42, 700)
    mk("FracRTV_Big", 66, 700)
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
-- The faces of who picked a map
---------------------------------------------------------------------------

local function MakeAvatar(parent, ply, size)
    local b = vgui.Create("DButton", parent)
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
    b.DoClick = function(s)
        if IsValid(s.ply) then
            PlaySnd("vote")
            s.ply:ShowProfile()
        end
    end
    b.OnCursorEntered = function() PlaySnd("hover") end
    return b
end

---------------------------------------------------------------------------
-- The maps: slanted strips side by side over the whole screen. The one under
-- the cursor opens up, the others close in; with the cursor elsewhere they
-- take turns. When the vote is in, the map that won opens over everything.
---------------------------------------------------------------------------

local HOLD, FADE = 4.5, 1.2 -- how long a picture stays, and the fade into the next
local FACES = 14            -- most faces shown on one strip

local function MakeStrip(map, order)
    MapSlides(map) -- start the download now
    return {
        map = map, name = DisplayName(map), kind = Kind(map), icon = MapIcon(map), order = order,
        w = 1, open = 0, pct = 0, lit = 0, faces = {}, born = RealTime() + 0.1 + order * 0.045,
    }
end

-- the side of a strip leans: how far it is off at a height
local function Lean(y, h, slant) return slant * (0.5 - y / h) end

local quad = { {}, {}, {}, {} }
local function Quad(l, r, h, slant, inset)
    local k = slant / 2
    local a, b, c, d = quad[1], quad[2], quad[3], quad[4]
    a.x, a.y = l + k + inset, 0
    b.x, b.y = r + k - inset, 0
    c.x, c.y = r - k - inset, h
    d.x, d.y = l - k + inset, h
    return quad
end

local function DrawStripPic(mat, l, r, h, slant, zoom, lit, alpha)
    local mw, mh = mat:Width(), mat:Height()
    if mw <= 0 or mh <= 0 then mw, mh = 1, 1 end
    -- the picture covers the box the leaning strip fits in
    local x0, bw = l - slant / 2, r - l + slant
    local boxR, imgR = bw / h, mw / mh
    local uw, vh = 1, 1
    if imgR > boxR then uw = boxR / imgR else vh = imgR / boxR end
    uw, vh = uw / zoom, vh / zoom
    local u0, v0 = (1 - uw) / 2, (1 - vh) / 2
    local q = Quad(l, r, h, slant, 1)
    for i = 1, 4 do
        q[i].u = u0 + (q[i].x - x0) / bw * uw
        q[i].v = v0 + q[i].y / h * vh
    end
    surface.SetMaterial(mat)
    surface.SetDrawColor(lit, lit, lit, alpha or 255)
    surface.DrawPoly(q)
    draw.NoTexture()
end

-- text running up along a strip
local vmat, vpos = Matrix(), Vector()
local function DrawUp(pnl, text, font, x, y, col, tilt)
    local sx, sy = pnl:LocalToScreen(x, y)
    vpos:SetUnpacked(sx, sy, 0)
    vmat:Identity()
    vmat:Translate(vpos)
    vmat:Rotate(Angle(0, -90 + (tilt or 0), 0))
    vmat:Translate(-vpos)
    cam.PushModelMatrix(vmat, true)
    draw.SimpleText(text, font, x, y, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    cam.PopModelMatrix()
end

local tint = Color(255, 255, 255)
local function White(v, a)
    tint.r, tint.g, tint.b, tint.a = v, v, v, a
    return tint
end

local function MakeStrips(parent)
    local g = vgui.Create("DButton", parent)
    g:SetText("")
    g:SetCursor("hand")
    g.strips = {}
    for i, m in ipairs(maps) do g.strips[i] = MakeStrip(m, i) end

    function g:Under()
        local x, y = self:CursorPos()
        local w, h = self:GetSize()
        if x < 0 or y < 0 or x > w or y > h then return end
        -- (a face, or the close button, is not the strip behind it)
        local over = vgui.GetHoveredPanel()
        if over ~= self and not (IsValid(over) and over:GetParent() == self) then return end
        x = x - Lean(y, h, self.slant or 0)
        for i, s in ipairs(self.strips) do
            if x >= (s.l or 0) and x < (s.r or 0) then return i end
        end
    end

    function g:Faces(s, P, base)
        local AV, gap = U(30), U(5)
        local list = VotersOf(s.map)
        for ply, b in pairs(s.faces) do
            local still = IsValid(b) and IsValid(ply) and table.HasValue(list, ply)
            if not still then
                if IsValid(b) then b:Remove() end
                s.faces[ply] = nil
            end
        end
        local h = self:GetTall()
        local room = s.r - s.l - P * 2
        local perRow = math.max(1, math.floor((room + gap) / (AV + gap)))
        local rows = s.open > 0.5 and 2 or 4
        local shown = math.min(#list, FACES, perRow * rows)
        for i, ply in ipairs(list) do
            local b = s.faces[ply]
            if i <= shown and room > AV and winmap == "" then
                if not IsValid(b) then b = MakeAvatar(self, ply, AV) s.faces[ply] = b end
                local row, col = math.floor((i - 1) / perRow), (i - 1) % perRow
                local y = base - AV - row * (AV + gap)
                b:SetVisible(true)
                b:SetPos(s.l + P + col * (AV + gap) + Lean(y + AV / 2, h, self.slant), y)
                b:SetAlpha(255 * EOut((RealTime() - b.born) / 0.25))
            elseif IsValid(b) then
                b:SetVisible(false)
            end
        end
        s.more = #list - shown
        s.faceTop = shown > 0 and base - math.ceil(shown / perRow) * (AV + gap) or base
    end

    function g:Think()
        local w, h = self:GetSize()
        local now, dt = RealTime(), math.min(FrameTime(), 0.05)
        self.slant = U(110)
        local under = winmap == "" and self:Under() or nil
        if under ~= self.under then
            self.under = under
            if under then PlaySnd("hover") end
        end
        -- nobody pointing: your own pick stays open, or they take turns
        local focus = under
        if not focus then
            local mine = MyVote()
            for i, s in ipairs(self.strips) do if s.map == mine then focus = i end end
            focus = focus or math.floor((now - (parent.opened or 0)) / 3.2) % #self.strips + 1
        end
        local total, sum = TotalVotes(), 0
        for i, s in ipairs(self.strips) do
            local win = IsWinner(s.map)
            local on = winmap ~= "" and win or winmap == "" and i == focus
            s.open = s.open + ((on and 1 or 0) - s.open) * (1 - math.exp(-dt * 9))
            s.gone = winmap ~= "" and not win and EOut((now - winAt - 0.25) / 0.9) or 0
            local target = total > 0 and math.max(0, votes[s.map] or 0) / total or 0
            s.pct = s.pct + (target - s.pct) * (1 - math.exp(-dt * 7))
            s.w = (1 + s.open * math.Clamp(#self.strips * 0.42, 1.6, 4.2)) * (1 - s.gone) * EOut((now - s.born) / 0.6 + 0.02)
            sum = sum + s.w
        end
        -- laid out so that the words at the foot of the first and the last are on the
        -- screen; their pictures run on past the edges, or the lean would leave a gap
        local x, span = self.slant * 0.38, w + U(4)
        local x0, x1 = x + 3, x + span - 3
        for _, s in ipairs(self.strips) do
            s.l = x
            x = x + s.w / math.max(sum, 0.01) * span
            s.r = x
            s.pl = s.l <= x0 and s.l - self.slant or s.l
            s.pr = s.r >= x1 and s.r + self.slant or s.r
            self:Faces(s, U(16), h - U(150))
        end
    end

    function g:Paint(w, h)
        local now, slant = RealTime(), self.slant or 0
        surface.SetDrawColor(6, 6, 6, 255)
        surface.DrawRect(0, 0, w, h)

        for _, s in ipairs(self.strips) do
            if not s.r or s.r - s.l < 3 then continue end
            local win, open = IsWinner(s.map), s.open
            local lit = 70 + 170 * open
            local slides = MapSlides(s.map)
            if slides and #slides > 0 then
                -- each picture holds, then fades into the next while slowly pushing in.
                -- they are offset so the strips don't all change at once
                local period = HOLD + FADE
                local tt = now + s.order * 1.3
                local idx = math.floor(tt / period)
                local into = tt - idx * period
                DrawStripPic(slides[idx % #slides + 1], s.pl, s.pr, h, slant, 1.02 + 0.06 * (into / period), lit)
                s.pic, s.pics = idx % #slides + 1, #slides
                if #slides > 1 and into > HOLD then
                    local k = (into - HOLD) / FADE
                    k = k * k * (3 - 2 * k)
                    DrawStripPic(slides[(idx + 1) % #slides + 1], s.pl, s.pr, h, slant, 1.02, lit, 255 * k)
                    if k > 0.5 then s.pic = (idx + 1) % #slides + 1 end
                end
            elseif s.icon then
                DrawStripPic(s.icon, s.pl, s.pr, h, slant, 1.02, lit)
            else
                surface.SetDrawColor(17 + 10 * open, 17 + 10 * open, 17 + 10 * open, 255)
                draw.NoTexture()
                surface.DrawPoly(Quad(s.pl, s.pr, h, slant, 1))
                local big = s.map == "random" and "?" or string.sub(s.name, 1, 1)
                draw.SimpleText(big, "FracRTV_Q", (s.l + s.r) / 2, h * 0.42, White(255, 24 + 30 * open + 8 * math.sin(now * 1.6)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            if s.flash and now - s.flash < 0.5 then
                surface.SetDrawColor(255, 255, 255, 110 * (1 - (now - s.flash) / 0.5) ^ 2)
                draw.NoTexture()
                surface.DrawPoly(Quad(s.pl, s.pr, h, slant, 1))
            end
        end

        -- dark at the top and the bottom so the words read
        surface.SetMaterial(GradU)
        surface.SetDrawColor(0, 0, 0, 235)
        surface.DrawTexturedRect(0, 0, w, h * 0.3)
        surface.SetMaterial(GradD)
        surface.SetDrawColor(0, 0, 0, 255)
        surface.DrawTexturedRect(0, h * 0.45, w, h * 0.55 + 1)
        draw.NoTexture()

        for _, s in ipairs(self.strips) do self:Words(s, h, slant, now) end
    end

    function g:Words(s, h, slant, now)
        local wide = (s.r or 0) - (s.l or 0)
        if wide < U(20) then return end
        local P = U(16)
        local open = math.Clamp((s.open - 0.35) / 0.5, 0, 1)
        local shut = (1 - math.Clamp(s.open / 0.35, 0, 1)) * (1 - (s.gone or 0))
        local mine, win = MyVote() == s.map, IsWinner(s.map)
        local count = math.max(0, votes[s.map] or 0)
        local pct = math.Round(s.pct * 100) .. "%"
        local prog = (now - s.born) / 0.6

        -- how much of the vote it has: a line along its foot, on the lean
        local by = h - U(104)
        local bx = s.l + Lean(by, h, slant)
        surface.SetDrawColor(255, 255, 255, 40)
        surface.DrawRect(bx + 2, by, wide - 4, U(3))
        surface.SetDrawColor(255, 255, 255, count > 0 and count == Leading() and 255 or 180)
        surface.DrawRect(bx + 2, by, math.Round((wide - 4) * s.pct), U(3))

        local y = by - U(12)
        local x = s.l + P + Lean(y, h, slant)
        if shut > 0.01 then
            -- closed: the name runs up along it
            draw.SimpleText(pct, "FracRTV_Map", x, y, White(255, (count > 0 and 255 or 90) * shut), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
            local ty = math.min(s.faceTop or y, y - U(36)) - U(10)
            local cx = (s.l + s.r) / 2 + Lean(ty, h, slant)
            local tilt = math.deg(math.atan2(slant, h))
            if wide > U(34) then
                DrawUp(self, Fit(Scramble(s.name, prog), "FracRTV_Map", h * 0.5), "FracRTV_Map", cx, ty, White(255, 235 * shut), tilt)
            end
            if mine and wide > U(50) then
                draw.SimpleText("YOURS", "FracRTV_Tag", x, by + U(8), White(255, 255 * shut), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            end
        end
        if open > 0.01 then
            local a = 255 * open
            local room = wide - P * 2
            local slide = U(24) * (1 - open)
            local ny = math.min(s.faceTop or y, by - U(46)) - U(14)
            local nx = s.l + P + slide + Lean(ny, h, slant)
            -- the pictures it has, and which one you are looking at
            if (s.pics or 0) > 1 and winmap == "" then
                local pw = math.min(U(26), room / s.pics - U(4))
                for i = 1, s.pics do
                    surface.SetDrawColor(255, 255, 255, (i == s.pic and 230 or 60) * open)
                    surface.DrawRect(nx + (i - 1) * (pw + U(4)), ny, pw, U(2))
                end
                ny = ny - U(12)
            end
            local font = "FracRTV_Big"
            surface.SetFont(font)
            if surface.GetTextSize(s.name) > room - U(20) then font = "FracRTV_Title" end
            local name = Fit(s.name, font, room - U(20))
            draw.SimpleText(name, font, nx + 2, ny + 2, Color(0, 0, 0, 200 * open), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
            local _, th = draw.SimpleText(name, font, nx, ny, White(255, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
            draw.SimpleText(win and "NEXT MAP" or s.kind, "FracRTV_Sub", nx + U(2) + Lean(0, h, slant) - Lean(th or 0, h, slant), ny - (th or U(60)) + U(4), White(190, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)

            draw.SimpleText(pct, "FracRTV_Pct", x + room, y + U(4), White(255, (count > 0 and 1 or 0.4) * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
            local who
            for ply, b in pairs(s.faces) do if IsValid(b) and b:IsHovered() and IsValid(ply) then who = ply end end
            local line = who and Fit(string.upper(who:Nick()), "FracRTV_Cap", room * 0.5) .. "   STEAM PROFILE"
                or mine and "YOUR VOTE" or winmap == "" and "CLICK TO VOTE" or ""
            draw.SimpleText(line, "FracRTV_Cap", s.l + P + Lean(by + U(8), h, slant), by + U(10), White(who and 255 or 200, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            local cnt = count .. (count == 1 and " VOTE" or " VOTES") .. ((s.more or 0) > 0 and ("   +" .. s.more .. " MORE") or "")
            draw.SimpleText(cnt, "FracRTV_Cap", s.l + wide - P + Lean(by + U(8), h, slant), by + U(10), White(170, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        end
    end

    g.DoClick = function(self)
        local s = self.strips[self:Under() or 0]
        if not s or winmap ~= "" or VoteCD > CurTime() or MyVote() == s.map then return end
        VoteCD = CurTime() + 0.6
        s.flash = RealTime()
        PlaySnd("vote")
        net.Start("ZB_RockTheVote_vote")
            net.WriteString(s.map)
        net.SendToServer()
    end

    return g
end

---------------------------------------------------------------------------
-- Who is talking: a row along the foot, in the middle. A face, a name, and
-- the voice running out of it. (The usual list is on the HUD, under this menu.)
---------------------------------------------------------------------------

local TALK_BARS = 14

local function TalkVolume(ply)
    if not ply:IsSpeaking() then return 0 end
    local vol = ply:VoiceVolume()
    -- (your own microphone reads nothing without voice_loopback)
    if ply == LocalPlayer() and vol <= 0 then
        return 0.1 + 0.14 * math.abs(math.sin(RealTime() * 9) * math.sin(RealTime() * 3.7))
    end
    return vol
end

local function MakeTalk(parent)
    local p = vgui.Create("Panel", parent)
    p:SetMouseInputEnabled(false)
    p.list, p.by = {}, {}

    function p:Think()
        local now, dt = RealTime(), math.min(RealFrameTime(), 0.05)
        for _, ply in player.Iterator() do
            if ply:IsSpeaking() and not ply:IsMuted() then
                local e = self.by[ply]
                if not e then
                    e = { ply = ply, k = 0, at = 0, slow = 0, bars = {} }
                    for i = 1, TALK_BARS do e.bars[i] = 0 end
                    local av = vgui.Create("AvatarImage", self)
                    av:SetPlayer(ply, 64)
                    av:SetMouseInputEnabled(false)
                    av:SetAlpha(0)
                    e.av = av
                    self.by[ply] = e
                    self.list[#self.list + 1] = e
                end
                e.last = now
            end
        end
        for i = #self.list, 1, -1 do
            local e = self.list[i]
            local here = IsValid(e.ply)
            -- a breath between words doesn't take them off the row
            local on = here and now - e.last < 0.7
            e.k = math.Clamp(e.k + (on and dt * 7 or -dt * 5), 0, 1)
            if not here or (not on and e.k <= 0) then
                if IsValid(e.av) then e.av:Remove() end
                self.by[e.ply] = nil
                table.remove(self.list, i)
            elseif now > e.at then
                e.at = now + 0.032
                table.remove(e.bars)
                table.insert(e.bars, 1, math.Clamp(TalkVolume(e.ply) * 2.4, 0, 1))
            end
            e.slow = e.slow + (e.bars[1] - e.slow) * (1 - math.exp(-dt * 9))
        end
    end

    function p:Paint(w, h)
        local rowH, gap, chip = U(38), U(12), U(226)
        local y = h - rowH
        local n = #self.list
        local a = n > 0 and 230 or 110
        draw.SimpleText(n > 0 and "TALKING" or "NOBODY IS TALKING", "FracRTV_Tag", w / 2, n > 0 and y - U(5) or h - U(6), White(255, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        if n == 0 then return end

        -- as many as fit; the rest are counted
        local fit = math.max(1, math.floor((w - U(60) + gap) / (chip + gap)))
        local shown = math.min(n, fit)
        chip = math.min(chip, w)
        local x = (w - shown * chip - (shown - 1) * gap) / 2
        for i, e in ipairs(self.list) do
            if not IsValid(e.av) then continue end
            e.av:SetVisible(i <= shown)
            if i > shown or not IsValid(e.ply) then continue end
            local to = x + (i - 1) * (chip + gap)
            e.x = e.x and e.x + (to - e.x) * (1 - math.exp(-RealFrameTime() * 14)) or to
            local k = EOut(e.k)
            local cx, cy = math.Round(e.x), y + math.Round((1 - k) * U(12))
            surface.SetDrawColor(0, 0, 0, 170 * k)
            surface.DrawRect(cx, cy, chip, rowH)
            -- the frame of the face lights up with the voice
            local lit = 90 + 165 * math.min(e.slow * 2, 1)
            surface.SetDrawColor(255, 255, 255, lit * k)
            surface.DrawOutlinedRect(cx, cy, rowH, rowH, 2)
            e.av:SetPos(cx + 2, cy + 2)
            e.av:SetSize(rowH - 4, rowH - 4)
            e.av:SetAlpha(255 * k)

            local step = U(4)
            local barsW = TALK_BARS * step
            local tx = cx + rowH + U(10)
            draw.SimpleText(Fit(e.ply:Nick(), "FracRTV_Sub", chip - rowH - barsW - U(28)), "FracRTV_Sub", tx, cy + rowH / 2, White(200 + 55 * math.min(e.slow * 2, 1), 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            local bx = cx + chip - U(8) - barsW
            for b = 1, TALK_BARS do
                local v = e.bars[b]
                local bh = math.ceil(U(2) + rowH * 0.66 * v)
                surface.SetDrawColor(255, 255, 255, 255 * k * (1 - (b - 1) / TALK_BARS) * (0.35 + 0.65 * math.min(v * 3, 1)))
                surface.DrawRect(bx + (b - 1) * step, math.floor(cy + (rowH - bh) / 2), math.max(1, U(2)), bh)
            end
        end
        if n > shown then
            draw.SimpleText("+" .. (n - shown), "FracRTV_Sub", w, y + rowH / 2, White(200, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
    end

    return p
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

    local strips = MakeStrips(fr)
    strips:SetSize(ScrW(), ScrH())
    fr.strips = strips

    -- the words over it: they never catch the mouse
    local top = vgui.Create("Panel", fr)
    top:SetSize(ScrW(), ScrH())
    top:SetMouseInputEnabled(false)
    local M = U(48)
    top.Paint = function(_, w, h)
        local s, now = fr, RealTime()
        local age = now - s.opened

        local lh = U(46)
        local lw = lh * 4
        if LogoMat and not LogoMat:IsError() then
            surface.SetMaterial(LogoMat)
            surface.SetDrawColor(255, 255, 255, 255)
            surface.DrawTexturedRect(M, M, lw, lh)
            draw.NoTexture()
        else
            draw.SimpleText("FRACTURED", "FracRTV_Logo", M, M + lh / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local title = winmap ~= "" and "THE VOTE IS IN" or "ROCK THE VOTE"
        if title ~= s.title then s.title = title s.titleAt = now end
        draw.SimpleText(Scramble(title, (now - (s.titleAt or s.opened)) / 0.6), "FracRTV_Title", w / 2, M - U(4), color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        local sub = winmap ~= "" and "THE SERVER IS CHANGING MAP" or "PICK WHERE THE NEXT ROUND IS PLAYED"
        draw.SimpleText(Scramble(sub, (age - 0.2) / 0.7), "FracRTV_Sub", w / 2, M + U(46), White(170, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

        if winmap == "" then
            local r = math.ceil(math.max(0, endTime - CurTime()))
            local a = r <= 5 and 150 + 105 * math.abs(math.sin(now * 4)) or 255
            draw.SimpleText(string.format("%d:%02d", math.floor(r / 60), r % 60), "FracRTV_Timer", w - M, M - U(8), White(255, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
            -- the time that's left, closing in on the middle along the very top
            local frac = math.Clamp((endTime - CurTime()) / math.max(1, endTime - startTime), 0, 1)
            surface.SetDrawColor(255, 255, 255, 230)
            surface.DrawRect(w / 2 * (1 - frac), 0, w * frac, U(3))
        end

        local voted = 0
        for _, e in ipairs(voters) do if IsValid(e.ply) then voted = voted + 1 end end
        local players = math.max(player.GetCount(), 1)
        draw.SimpleText(voted .. " OF " .. players .. (players == 1 and " PLAYER HAS VOTED" or " PLAYERS HAVE VOTED"), "FracRTV_Sub", M, h - M + U(8), White(200, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end

    -- who is talking, between the count of votes and the close button
    surface.SetFont("FracRTV_Sub")
    local side = M + surface.GetTextSize("000 OF 000 PLAYERS HAVE VOTED") + U(24)
    local talk = MakeTalk(fr)
    talk:SetSize(ScrW() - side * 2, U(60))
    talk:SetPos(side, ScrH() - U(12) - U(60))
    fr.talk = talk

    -- close; !rtv brings it back while the vote is running
    local close = vgui.Create("DButton", fr)
    close:SetText("")
    surface.SetFont("FracRTV_Sub")
    local cw = surface.GetTextSize("CLOSE")
    surface.SetFont("FracRTV_Tag")
    local cw2 = surface.GetTextSize("!RTV TO REOPEN")
    close:SetSize(math.max(cw, cw2) + U(4), U(40))
    close:SetPos(ScrW() - M - close:GetWide(), ScrH() - M + U(8) - U(40))
    close.hov = 0
    close.Paint = function(s, w, h)
        s.hov = Lerp(math.min(FrameTime() * 12, 1), s.hov, s:IsHovered() and 1 or 0)
        local c = 160 + 95 * s.hov
        draw.SimpleText("CLOSE", "FracRTV_Sub", w, U(4), White(c, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        surface.SetFont("FracRTV_Sub")
        local tw, th = surface.GetTextSize("CLOSE")
        surface.SetDrawColor(255, 255, 255, 255 * s.hov)
        surface.DrawRect(w - tw * s.hov, U(4) + th, tw * s.hov, 1)
        draw.SimpleText("!RTV TO REOPEN", "FracRTV_Tag", w, h, White(140, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    end
    close.OnCursorEntered = function() PlaySnd("hover") end
    close.DoClick = function()
        PlaySnd("vote")
        if IsValid(Menu) then Menu:Remove() end
    end
end

---------------------------------------------------------------------------
-- Networking
---------------------------------------------------------------------------

-- the song of the vote: from its start until a map has won, then it fades
local song, songOut
local cvSong = CreateClientConVar("hg_rtv_music", "0.7", true, false, "How loud the map vote's song is", 0, 1)
if hg.settings and hg.settings.Add then hg.settings:Add({ category = "Sound", convar = "hg_rtv_music", title = "Map vote music", desc = "How loud the song during the map vote is.", type = "float", min = 0, max = 1, decimals = 2 }) end
-- WLS.mp3 with its first 16 seconds cut off, so it starts (and loops) where the song gets going
local SONG = "sound/fractured/rtv_wls.mp3"
local SONG_LOUD = 0.36 -- the file is mastered loud: this keeps it well under a voice
local SONG_DUCK = 0.45 -- and it drops to this much of that while somebody else talks
local function OthersTalk()
    local me = LocalPlayer()
    for _, p in player.Iterator() do
        if p ~= me and p:IsSpeaking() and not p:IsMuted() then return true end
    end
    return false
end
local function Song()
    songOut = nil
    if IsValid(song) then song:Stop() end
    song = nil
    if cvSong:GetFloat() <= 0 then return end
    -- (whoever hasn't got the new content yet hears the old song)
    local path = file.Exists(SONG, "GAME") and SONG or "sound/fractured/rtv.mp3"
    local duck, quietAt = 1, 0
    sound.PlayFile(path, "noplay noblock", function(ch)
        if not IsValid(ch) then return end
        if IsValid(song) then song:Stop() end
        song = ch
        ch:SetVolume(0)
        ch:EnableLooping(true)
        ch:Play()
        local at = RealTime()
        hook.Add("Think", "hg_rtv_song", function()
            if not IsValid(ch) or song ~= ch then hook.Remove("Think", "hg_rtv_song") return end
            -- a vote that nobody ended
            if not songOut and endTime and CurTime() > endTime + 3 then songOut = RealTime() end
            local v = math.Clamp((RealTime() - at) / 1.2, 0, 1)
            if songOut then v = v * (1 - math.Clamp((RealTime() - songOut) / 4, 0, 1)) end
            -- down fast when a voice starts, back up slowly once it has been quiet a moment
            if OthersTalk() then quietAt = RealTime() + 0.6 end
            local low = RealTime() < quietAt
            duck = duck + ((low and SONG_DUCK or 1) - duck) * (1 - math.exp(-RealFrameTime() * (low and 10 or 2)))
            ch:SetVolume(v * cvSong:GetFloat() * SONG_LOUD * duck)
            if songOut and v <= 0 then ch:Stop() song = nil hook.Remove("Think", "hg_rtv_song") end
        end)
    end)
end

net.Receive("ZB_RockTheVote_start", function()
    maps = net.ReadTable() or {}
    endTime = net.ReadFloat()
    startTime = CurTime()
    votes, voters, winmap = {}, {}, ""
    Song()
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
    songOut = RealTime()
    PlaySnd("win")
    if not IsValid(Menu) then zb.RTVMenu() end
end)
