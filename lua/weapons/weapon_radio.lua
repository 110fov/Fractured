if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bigconsumable"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "Radio"
SWEP.Instructions = "Plays a link for everybody around you.\nLMB to open it, RMB to turn it off."
SWEP.Author = "Deka"
SWEP.Category = "ZCity Other"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/props/cs_office/radio.mdl"
SWEP.IconOverride = "vgui/wep_jack_hmcd_walkietalkie"
SWEP.HoldType = "slam"
SWEP.WorkWithFake = true
SWEP.UseCustomWorldModel = true
SWEP.offsetVec = Vector(3.5, -8, 1)
SWEP.offsetAng = Angle(180, 0, 0)
SWEP.holsteredBone = "ValveBiped.Bip01_Spine2"
SWEP.holsteredPos = Vector(-6, -3, 0)
SWEP.holsteredAng = Angle(0, 90, 90)
SWEP.shouldntDrawHolstered = false

-- The radio plays what a link points to, for everybody near it, from the same moment.
--   server  checks the link, keeps what each radio is doing and tells every client
--   client  loads it when within earshot, and lets go of it again when far away
-- Links: a sound file or a stream (.mp3 .ogg .wav), or a song / episode / album from
-- Spotify. Spotify only gives out a 30 second preview without an account; that is what plays.

function SWEP:Initialize() self:SetHoldType(self.HoldType) end

function SWEP:SetupDataTables()
    self:NetworkVar("String", 1, "TextureURL")
    if SERVER then self:SetTextureURL("") end
end

-- client to server
local OP_PLAY, OP_STOP, OP_PAUSE, OP_LOOP, OP_VOLUME, OP_SEEK, OP_SYNC = 0, 1, 2, 3, 4, 5, 6
-- server to client
local TO_MENU, TO_STATE, TO_GONE, TO_NOTE = 0, 1, 2, 3
local MAX_URL = 300

function SWEP:PrimaryAttack()
    if CLIENT then return end
    self:SetNextPrimaryFire(CurTime() + 0.5)
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    net.Start("frac_radio")
    net.WriteUInt(TO_MENU, 2)
    net.WriteEntity(self)
    net.Send(ply)
end

function SWEP:SecondaryAttack()
    if CLIENT then return end
    self:SetNextSecondaryFire(CurTime() + 0.5)
    self:RadioStop()
end

if SERVER then
    util.AddNetworkString("frac_radio")
    local cvOn = CreateConVar("hg_radio_links", "1", FCVAR_ARCHIVE, "The radio plays links", 0, 1)
    -- everybody's game loads the link, so its owner sees their addresses: only known hosts
    local cvHosts = CreateConVar("hg_radio_hosts", "open.spotify.com scdn.co catbox.moe discordapp.com discordapp.net dropboxusercontent.com githubusercontent.com github.io archive.org soundhelix.com somafm.com bbcmedia.co.uk radio-browser.info", FCVAR_ARCHIVE, "Hosts the radio may play from, separated by spaces (their subdomains count too). * = any public host")

    local radios = {} -- weapon -> what it is doing
    local song = 0

    local function SendState(wep, to)
        local st = radios[wep]
        if not st then return end
        net.Start("frac_radio")
        net.WriteUInt(TO_STATE, 2)
        net.WriteUInt(wep:EntIndex(), 13)
        net.WriteUInt(st.song, 16)
        net.WriteString(st.url)
        net.WriteString(st.name)
        net.WriteBool(st.paused)
        net.WriteBool(st.loop)
        net.WriteFloat(st.paused and st.pos or st.start) -- where it stands, or when it began
        net.WriteFloat(st.vol)
        if to then net.Send(to) else net.Broadcast() end
    end

    function SWEP:RadioStop()
        self.radioAsk = nil
        if not radios[self] then return end
        radios[self] = nil
        net.Start("frac_radio")
        net.WriteUInt(TO_GONE, 2)
        net.WriteUInt(self:EntIndex(), 13)
        net.Broadcast()
    end

    local function Note(ply, text)
        if not IsValid(ply) then return end
        net.Start("frac_radio")
        net.WriteUInt(TO_NOTE, 2)
        net.WriteString(text)
        net.Send(ply)
    end

    local function Allowed(host)
        for w in string.gmatch(string.lower(cvHosts:GetString()), "[^%s,;]+") do
            if w == "*" or host == w or string.EndsWith(host, "." .. w) then return true end
        end
        return false
    end

    -- the link and its host, or nil and what is wrong with it
    local function Check(url)
        url = string.Trim(url)
        if url == "" then return nil, "Paste a link first" end
        if #url > MAX_URL then return nil, "That link is too long" end
        if string.find(url, "[^%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]") then return nil, "That is not a link" end
        local kind, id = string.match(url, "^spotify:(%a+):(%w+)$")
        if kind then url = "https://open.spotify.com/" .. kind .. "/" .. id end
        local scheme, auth = string.match(url, "^(%a+)://([^/%?#]+)")
        scheme = scheme and string.lower(scheme)
        if scheme ~= "http" and scheme ~= "https" then return nil, "Only http and https links" end
        if string.find(auth, "@", 1, true) then return nil, "That is not a link" end
        local host = string.lower(string.gsub(auth, ":%d+$", ""))
        -- a name with a dot and letters at the end: never a bare address or a home network
        if not string.match(host, "^[%w%-%.]+%.%a[%w%-]+$") or string.EndsWith(host, ".local") or string.EndsWith(host, ".lan") or string.EndsWith(host, ".internal") then
            return nil, "That is not a public address"
        end
        if string.find(host, "youtube.com", 1, true) or host == "youtu.be" then return nil, "YouTube cannot be played, use a link to a sound file" end
        if host == "spotify.link" then return nil, "Open that link first and copy the long one" end
        if not Allowed(host) then return nil, "This server does not play from " .. host end
        return url, host
    end

    local function Start(wep, url, name)
        song = (song + 1) % 65536
        local old = radios[wep]
        radios[wep] = { song = song, url = url, name = string.sub(name, 1, 100), paused = false, loop = old and old.loop or false, start = CurTime(), pos = 0, vol = old and old.vol or 1 }
        SendState(wep)
    end

    -- Spotify's public player page names a 30 second preview of nearly every song
    local previews, held = {}, 0
    local function Dig(t, ...)
        for _, k in ipairs({ ... }) do
            if not istable(t) then return end
            t = t[k]
        end
        return t
    end
    local function Preview(body)
        local json = string.match(body, '<script id="__NEXT_DATA__"[^>]*>(.-)</script>')
        local ent = Dig(json and util.JSONToTable(json), "props", "pageProps", "state", "data", "entity")
        local link = Dig(ent, "audioPreview", "url")
        local name, by = Dig(ent, "name"), Dig(ent, "artists", 1, "name") or Dig(ent, "subtitle")
        if not link then
            local list = Dig(ent, "trackList")
            for _, tr in ipairs(istable(list) and list or {}) do
                link = Dig(tr, "audioPreview", "url")
                if link then name, by = Dig(tr, "title"), Dig(tr, "subtitle") break end
            end
        end
        if not isstring(link) or not string.match(link, "^https://[%w%-%.]+%.scdn%.co/[%w%-%./]+$") then return end
        return link, (isstring(name) and name or "Spotify") .. (isstring(by) and by ~= "" and "  /  " .. by or "")
    end

    local function PlaySpotify(ply, wep, url)
        local kind, id = string.match(url, "/(%a+)/(%w+)")
        if not id or not (kind == "track" or kind == "episode" or kind == "album" or kind == "playlist") then
            Note(ply, "Use the link of a song")
            return
        end
        local key = kind .. "/" .. id
        if previews[key] then Start(wep, previews[key][1], previews[key][2]) return end
        local ask = {}
        wep.radioAsk = ask
        Note(ply, "Looking it up")
        http.Fetch("https://open.spotify.com/embed/" .. key, function(body, size, _, code)
            if not IsValid(wep) or wep.radioAsk ~= ask then return end
            wep.radioAsk = nil
            local link, name
            if code == 200 and #body < 3000000 then link, name = Preview(body) end
            if not link then Note(ply, "Spotify has no preview of that one") return end
            if held >= 200 then previews, held = {}, 0 end
            previews[key], held = { link, name }, held + 1
            Start(wep, link, name)
        end, function()
            if IsValid(wep) and wep.radioAsk == ask then
                wep.radioAsk = nil
                Note(ply, "Spotify did not answer")
            end
        end)
    end

    local function Num(lo, hi)
        local v = net.ReadFloat()
        if v ~= v then return lo end
        return math.Clamp(v, lo, hi)
    end

    net.Receive("frac_radio", function(_, ply)
        local op = net.ReadUInt(3)
        local now = CurTime()
        if op == OP_SYNC then
            if (ply.fracRadioSync or 0) > now then return end
            ply.fracRadioSync = now + 20
            for wep in pairs(radios) do
                if IsValid(wep) then SendState(wep, ply) end
            end
            return
        end
        if (ply.fracRadioNext or 0) > now then return end
        ply.fracRadioNext = now + 0.1
        local wep = net.ReadEntity()
        if not IsValid(wep) or wep:GetClass() ~= "weapon_radio" or wep:GetOwner() ~= ply or not ply:Alive() then return end
        if ply.organism and ply.organism.otrub then return end

        if op == OP_PLAY then
            local url = net.ReadString()
            if not cvOn:GetBool() then Note(ply, "Links are turned off on this server") return end
            if (ply.fracRadioPlay or 0) > now then Note(ply, "Not so fast") return end
            ply.fracRadioPlay = now + 2
            local host
            url, host = Check(url)
            if not url then Note(ply, host) return end
            ServerLog("[radio] " .. ply:Nick() .. " <" .. ply:SteamID() .. "> " .. url .. "\n")
            wep.radioAsk = nil
            if host == "open.spotify.com" then PlaySpotify(ply, wep, url) return end
            local file = string.match(string.match(url, "^[^%?#]+"), "([^/]+)$") or host
            file = string.gsub(file, "%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
            file = string.gsub(string.gsub(file, "%.%w+$", ""), "[%c_]", " ")
            Start(wep, url, file ~= "" and file or host)
            return
        elseif op == OP_STOP then
            wep:RadioStop()
            return
        end

        local st = radios[wep]
        if not st then return end
        if op == OP_PAUSE then
            local on = net.ReadBool()
            if on == st.paused then return end
            if on then st.pos = now - st.start else st.start = now - st.pos end
            st.paused = on
        elseif op == OP_LOOP then
            st.loop = net.ReadBool()
            st.pos = Num(0, 36000)
            st.start = now - st.pos
        elseif op == OP_VOLUME then
            st.vol = Num(0, 2)
        elseif op == OP_SEEK then
            st.pos = Num(0, 36000)
            st.start = now - st.pos
        else
            return
        end
        SendState(wep)
    end)
end

if CLIENT then
    local cvMute = CreateClientConVar("hg_radio_mute", "0", true, false, "Do not play what others play on the radio", 0, 1)
    local cvVol = CreateClientConVar("hg_radio_volume", "1", true, false, "How loud radios are for you", 0, 1)
    local NEAR, FAR = 350, 1150 -- full volume up to here, nothing beyond there

    hg.RadioList = hg.RadioList or {}
    local list = hg.RadioList -- entity index -> what that radio is doing
    local ear = Vector()
    hook.Add("RenderScene", "frac_radio_ear", function(origin) if next(list) then ear:Set(origin) end end)

    local function Let(st)
        st.load = nil
        if IsValid(st.chan) then st.chan:Stop() end
        st.chan = nil
    end

    -- where the song stands
    local function Want(st)
        local t = st.paused and st.at or CurTime() - st.at
        if st.loop and (st.len or 0) > 0 then t = t % st.len end
        return math.max(t, 0)
    end
    hg.RadioWant = Want

    local function Apply(st)
        local c = st.chan
        if not IsValid(c) then return end
        c:EnableLooping(st.loop)
        if st.seek and Want(st) < st.len then c:SetTime(Want(st)) end
        if st.paused then c:Pause() else c:Play() end
    end

    local function Load(idx, st, flags)
        local token = {}
        st.load = token
        sound.PlayURL(st.url, flags, function(chan, _, err)
            -- stopped, changed or walked away from in the meantime
            if list[idx] ~= st or st.load ~= token then
                if IsValid(chan) then chan:Stop() end
                return
            end
            st.load = nil
            if not IsValid(chan) then
                -- an endless stream cannot be loaded as a whole
                if string.find(flags, "noblock", 1, true) then Load(idx, st, "3d noplay") return end
                st.dead, st.err = true, "It would not play" .. (err and " (" .. tostring(err) .. ")" or "")
                return
            end
            st.chan = chan
            st.len = chan:GetLength() or 0
            st.seek = not chan:IsBlockStreamed() and st.len > 0
            if st.seek and not st.loop and Want(st) >= st.len then st.over = true Let(st) return end
            chan:SetVolume(0)
            chan:Set3DFadeDistance(NEAR, 100000) -- the fade is done below
            if IsValid(st.ent) then chan:SetPos(st.ent:GetPos()) end
            st.fix = RealTime() + 3
            Apply(st)
        end)
    end

    local slow = 0
    hook.Add("Think", "frac_radio", function()
        if not next(list) then return end
        local check = RealTime() > slow
        if check then slow = RealTime() + 0.25 end
        local mute, mine = cvMute:GetBool(), cvVol:GetFloat()
        for idx, st in pairs(list) do
            local ent = Entity(idx)
            if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then
                if check then Let(st) end
                continue
            end
            st.ent = ent
            local by = ent:GetOwner()
            if IsValid(by) then by = hg.GetCurrentCharacter and hg.GetCurrentCharacter(by) or by end
            local pos = IsValid(by) and by:WorldSpaceCenter() or ent:GetPos()
            local d = pos:Distance(ear)
            if check and not st.dead and not st.over then
                if mute or d > FAR + 400 then
                    if st.chan or st.load then Let(st) end
                elseif d < FAR + 150 and not st.chan and not st.load and not st.paused then
                    Load(idx, st, "3d noplay noblock")
                end
            end
            local c = st.chan
            if IsValid(c) then
                c:SetPos(pos)
                c:SetVolume(st.vol * mine * (1 - math.Clamp((d - NEAR) / (FAR - NEAR), 0, 1)) ^ 1.5)
                if check and st.seek and not st.paused then
                    local want = Want(st)
                    if not st.loop and want >= st.len then
                        st.over = true
                        Let(st)
                    elseif RealTime() > (st.fix or 0) then
                        -- keeps everybody at the same place in the song
                        st.fix = RealTime() + 3
                        local off = math.abs(c:GetTime() - want)
                        if off > 0.5 and (not st.loop or off < st.len - 0.5) then c:SetTime(want) end
                    end
                end
            elseif st.chan then
                st.chan = nil
            end
        end
    end)

    hook.Add("InitPostEntity", "frac_radio", function()
        net.Start("frac_radio")
        net.WriteUInt(OP_SYNC, 3)
        net.SendToServer()
        if hg.settings and hg.settings.AddOpt then
            hg.settings:AddOpt("Sound", "hg_radio_mute", "Mute radios")
        end
    end)

    local panel, OpenMenu
    net.Receive("frac_radio", function()
        local what = net.ReadUInt(2)
        if what == TO_MENU then
            OpenMenu(net.ReadEntity())
        elseif what == TO_NOTE then
            local text = net.ReadString()
            if IsValid(panel) then panel.note, panel.noteAt = text, RealTime() end
        elseif what == TO_GONE then
            local idx = net.ReadUInt(13)
            if list[idx] then Let(list[idx]) list[idx] = nil end
        else
            local idx, num = net.ReadUInt(13), net.ReadUInt(16)
            local url, name = net.ReadString(), net.ReadString()
            local st = list[idx]
            if not st or st.song ~= num then
                if st then Let(st) end
                st = { song = num, url = url, name = name }
                list[idx] = st
                if IsValid(panel) then panel.note = nil end
            end
            st.paused, st.loop, st.at, st.vol = net.ReadBool(), net.ReadBool(), net.ReadFloat(), net.ReadFloat()
            st.over = nil
            Apply(st)
        end
    end)

    -----------------------------------------------------------------------
    -- the panel of whoever holds it
    -----------------------------------------------------------------------
    local function Clock(t)
        return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60))
    end

    function OpenMenu(wep)
        local K = hg.Kit
        if not K or not IsValid(wep) then return end
        if IsValid(panel) then panel:Remove() end
        local U = K.U
        local T = function(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
        local idx = wep:EntIndex()
        local w, h = U(720), U(470)

        local P = vgui.Create("EditablePanel")
        panel = P
        P:SetSize(ScrW(), ScrH())
        P:MakePopup()
        P.born = RealTime()
        local x0, y0 = math.floor((ScrW() - w) / 2), math.floor((ScrH() - h) / 2)

        local function Send(op, fn)
            if not IsValid(wep) then return end
            net.Start("frac_radio")
            net.WriteUInt(op, 3)
            net.WriteEntity(wep)
            if fn then fn() end
            net.SendToServer()
        end
        local function State() return list[idx] end

        function P:Shut()
            if self.closing then return end
            self.closing = RealTime()
            self:SetMouseInputEnabled(false)
            self:SetKeyboardInputEnabled(false)
        end
        function P:Think()
            if self.closing then
                if RealTime() - self.closing > 0.2 then self:Remove() end
                return
            end
            local lply = LocalPlayer()
            if gui.IsGameUIVisible() or not lply:Alive() or not IsValid(wep) or lply:GetActiveWeapon() ~= wep or (lply.organism and lply.organism.otrub) then self:Shut() end
        end
        function P:OnMousePressed()
            local mx, my = self:CursorPos()
            if mx < x0 or mx > x0 + w or my < y0 or my > y0 + h then self:Shut() end
        end
        function P:Paint(sw, sh)
            local e = K.Out((RealTime() - self.born) / 0.28)
            if self.closing then e = e * (1 - K.Out((RealTime() - self.closing) / 0.2)) end
            self:SetAlpha(255 * e)
            surface.SetDrawColor(0, 0, 0, 120)
            surface.DrawRect(0, 0, sw, sh)
            K.Paper(x0, y0, w, h, 24, 22, 21, 252, 8, 2)
            local st = State()
            K.Model(wep.WorldModel, x0 + w - U(210), y0 + U(18), U(180), U(110), { light = 1, yaw = 18 + math.sin(RealTime() * 0.6) * 6 })
            draw.SimpleText(K.Say("radio", T("Radio"), 0.05, 0.4), "FracK_Head", x0 + U(34), y0 + U(22), Color(236, 230, 218), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

            -- what is on
            local line
            if self.note and RealTime() - self.noteAt < 6 then line = T(self.note)
            elseif not st then line = T("Nothing on")
            elseif st.err then line = T(st.err)
            elseif st.over then line = T("It has ended")
            elseif cvMute:GetBool() then line = T("Muted in your settings")
            elseif st.load then line = T("Loading")
            else line = st.name end
            draw.SimpleText(K.Say("radio line", K.Fit(line, "FracK_Text", w - U(270)), 0.1, 0.3), "FracK_Text", x0 + U(36), y0 + U(84), Color(186, 180, 170), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            draw.SimpleText(T("A link to a sound file or stream, or a Spotify song (30 second preview)"), "FracK_Note", x0 + U(36), y0 + U(204), Color(140, 134, 126), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        local entry = vgui.Create("DTextEntry", P)
        entry:SetPos(x0 + U(34), y0 + U(150))
        entry:SetSize(w - U(68), U(46))
        entry:SetFont("FracK_Text")
        entry:SetPaintBackground(false)
        entry:SetUpdateOnType(true)
        entry.AllowInput = function(self) return #self:GetValue() >= MAX_URL end
        entry.Paint = function(self, ew, eh)
            surface.SetDrawColor(0, 0, 0, 120)
            surface.DrawRect(0, 0, ew, eh)
            self.k = K.To(self.k or 0, self:HasFocus() and 1 or 0, 9)
            K.Line(0, eh - U(2), ew, eh - U(2), U(1.4), 150, 144, 134, 120)
            K.Line(0, eh - U(2), ew * K.Out(self.k), eh - U(2), U(2.6), 176, 34, 28, 255)
            if self:GetValue() == "" then draw.SimpleText(T("Paste a link"), "FracK_Text", U(6), eh / 2, Color(120, 115, 108), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
            self:DrawTextEntryText(Color(236, 230, 218), Color(150, 34, 28), Color(236, 230, 218))
        end
        local function Play()
            local url = string.Trim(entry:GetValue())
            Send(OP_PLAY, function() net.WriteString(string.sub(url, 1, MAX_URL + 1)) end)
        end
        entry.OnEnter = Play
        entry:RequestFocus()

        -- drag along it: get gives 0..1, set is called once, on letting go
        local function Slider(sx, sy, sw, label, get, set, live)
            local s = vgui.Create("DPanel", P)
            s:SetPos(sx, sy)
            s:SetSize(sw, U(46))
            s:SetCursor("hand")
            s.v, s.k = get() or 0, 0
            s.OnMousePressed = function(self, code)
                if code ~= MOUSE_LEFT or not get() then return end
                self.drag = true
                self:MouseCapture(true)
            end
            s.OnMouseReleased = function(self)
                if not self.drag then return end
                self.drag = false
                self:MouseCapture(false)
                set(self.v)
                self.holdT = RealTime() + 0.4
            end
            s.Think = function(self)
                if self.drag then
                    self.v = math.Clamp(self:CursorPos() / self:GetWide(), 0, 1)
                    if live then live(self.v) end
                elseif (self.holdT or 0) < RealTime() then
                    self.v = get() or 0
                end
            end
            s.Paint = function(self, pw, ph)
                self.k = K.To(self.k, (self.drag or self:IsHovered()) and 1 or 0, 12)
                local left, right = label(self.v)
                draw.SimpleText(left, "FracK_Small", 0, 0, Color(186, 180, 170), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                draw.SimpleText(right, "FracK_Small", pw, 0, Color(186, 180, 170), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
                local by = ph - U(12)
                K.Line(0, by, pw, by, U(2), 120, 114, 106, 130)
                K.Line(0, by, pw * self.v, by, U(3 + self.k), 176, 34, 28, 255)
                K.Disc(math.Clamp(pw * self.v, U(6), pw - U(6)), by, U(5 + 2 * self.k), 236, 230, 218, 255)
            end
            return s
        end
        Slider(x0 + U(36), y0 + U(246), w - U(72), function(v)
            local st = State()
            if not st or not st.seek then return T("Time"), st and IsValid(st.chan) and T("live") or "" end
            return Clock(v * st.len), Clock(st.len)
        end, function()
            local st = State()
            return st and st.seek and not st.over and math.Clamp(Want(st) / st.len, 0, 1) or nil
        end, function(v)
            local st = State()
            if st and st.seek then Send(OP_SEEK, function() net.WriteFloat(v * st.len) end) end
        end)
        Slider(x0 + U(36), y0 + U(312), w / 2 - U(56), function(v)
            return T("Volume of the radio"), math.Round(v * 200) .. "%"
        end, function()
            local st = State()
            return st and st.vol / 2 or nil
        end, function(v)
            Send(OP_VOLUME, function() net.WriteFloat(v * 2) end)
        end, function(v)
            local st = State()
            if st then st.vol = v * 2 end
        end)
        Slider(x0 + w / 2 + U(20), y0 + U(312), w / 2 - U(56), function(v)
            return T("All radios, for you"), math.Round(v * 100) .. "%"
        end, function() return cvVol:GetFloat() end, function(v) cvVol:SetFloat(v) end, function(v) cvVol:SetFloat(v) end)

        local bx = x0 + U(24)
        local function Button(o)
            o.font = "FracK_Large"
            local b = K.Button(P, o)
            b:SetPos(bx, y0 + h - U(82))
            bx = bx + b:GetWide() + U(4)
            return b
        end
        local function On() return State() ~= nil end
        Button({ text = T("Play"), click = Play, enabled = function() return string.Trim(entry:GetValue()) ~= "" end })
        Button({ text = function() local st = State() return T(st and st.paused and "Go on" or "Pause") end, enabled = On, wide = U(140), click = function()
            local st = State()
            Send(OP_PAUSE, function() net.WriteBool(not st.paused) end)
        end })
        Button({ text = T("Loop"), enabled = On, on = function() local st = State() return st and st.loop end, click = function()
            local st = State()
            local at = st.over and 0 or Want(st)
            Send(OP_LOOP, function() net.WriteBool(not st.loop) net.WriteFloat(at) end)
        end })
        Button({ text = T("Stop"), enabled = On, click = function() Send(OP_STOP) end })
        Button({ text = T("Close"), click = function() P:Shut() end })
    end
end
function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModel2()
    self.model = IsValid(self.model) and self.model or ClientsideModel(self.WorldModel)
    local WorldModel = self.model
    local owner = hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(self:GetOwner()) or self:GetOwner()
    WorldModel:SetNoDraw(true)
    WorldModel:SetModelScale(self.ModelScale or 1)
    if IsValid(owner) then
        local active = IsValid(self:GetOwner()) and self:GetOwner():GetActiveWeapon() == self
        local offsetVec = active and self.offsetVec or self.holsteredPos
        local offsetAng = active and self.offsetAng or self.holsteredAng
        local bone = active and "ValveBiped.Bip01_R_Hand" or self.holsteredBone
        local boneid = owner:LookupBone(bone)
        if not boneid then return end
        local matrix = owner:GetBoneMatrix(boneid)
        if not matrix then return end
        local newPos, newAng = LocalToWorld(offsetVec, offsetAng, matrix:GetTranslation(), matrix:GetAngles())
        WorldModel:SetPos(newPos)
        WorldModel:SetAngles(newAng)
        WorldModel:SetupBones()
    else
        WorldModel:SetPos(self:GetPos())
        WorldModel:SetAngles(self:GetAngles())
    end
    WorldModel:DrawModel()
end

function SWEP:Think() end

local lang1, lang2 = Angle(0, -10, 0), Angle(0, 10, 0)
function SWEP:Animation()
    local hold = self.GetHolding and self:GetHolding() or 0
    self:BoneSet("r_upperarm", vector_origin, Angle(-10, -6 - hold / 2, 55))
    self:BoneSet("r_forearm", vector_origin, Angle(-20, -8 - hold / 2.5, -12 - hold / 1.5))
    self:BoneSet("l_upperarm", vector_origin, lang1)
    self:BoneSet("l_forearm", vector_origin, lang2)
end

function SWEP:OnRemove()
    if SERVER then self:RadioStop() elseif IsValid(self.model) then self.model:Remove() end
end
SWEP.HoldPos = Vector(1,0,2)
SWEP.HoldAng = Angle(0,0,0)
SWEP.HoldClampMax = 50
SWEP.HoldClampMin = -50
SWEP.setlh = false
SWEP.setrh = true
