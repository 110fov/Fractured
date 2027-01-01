if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bigconsumable"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "Radio"
SWEP.Instructions = "Plays a link for everybody around you.\nLMB to open it, RMB to turn it off."
SWEP.Author = "Deka"
SWEP.Category = "ZCity Other"
SWEP.ViewModel = ""
-- (content 2 from before the new model: the old one)
local NEW = file.Exists("models/fractured/radio.mdl", "GAME")
SWEP.WorldModel = NEW and "models/fractured/radio.mdl" or "models/props/cs_office/radio.mdl"
if CLIENT and NEW then SWEP.WepSelectIcon = Material("vgui/icons/radio.png") end
SWEP.BounceWeaponIcon = false
SWEP.IconOverride = NEW and "vgui/icons/radio.png" or "vgui/wep_jack_hmcd_walkietalkie"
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
-- Spotify. Spotify only gives out a 30 second preview without an account, so the song is looked up
-- on YouTube by its name and its length and played whole by YouTube's own player (hg_radio_full 1).
-- The preview is what is left when nobody has it there.
-- The sound goes with the one who carries the radio, in the hand or put away. Others are not told
-- about a weapon that is put away, nor about somebody out of sight: the server says where it is.

function SWEP:Initialize() self:SetHoldType(self.HoldType) end
-- who has one: it is seen on the back of everybody who does
if SERVER then
    timer.Create("frac_radio_worn", 0.5, 0, function()
        for _, ply in player.Iterator() do
            local wep = ply:Alive() and ply:GetWeapon("weapon_radio")
            local n = IsValid(wep) and wep:EntIndex() or 0
            if ply:GetNWInt("fracRadio", 0) ~= n then ply:SetNWInt("fracRadio", n) end
        end
    end)
end

function SWEP:SetupDataTables()
    self:NetworkVar("String", 1, "TextureURL")
    self:NetworkVar("Bool", 0, "Using") -- its menu is open
    self:NetworkVar("Int", 0, "Key") -- what was pressed last, and when (hg.Boombox.Keys)
    self:NetworkVar("Float", 0, "KeyAt")
    if SERVER then self:SetTextureURL("") end
end

-- client to server
local OP_PLAY, OP_STOP, OP_PAUSE, OP_LOOP, OP_VOLUME, OP_SEEK, OP_SYNC, OP_BEGAN, OP_SHUT = 0, 1, 2, 3, 4, 5, 6, 7, 8
local KEY = { [OP_PLAY] = 2, [OP_STOP] = 1, [OP_PAUSE] = 3, [OP_LOOP] = 4, [OP_VOLUME] = 5, [OP_SEEK] = 6 }
-- server to client
local TO_MENU, TO_STATE, TO_GONE, TO_NOTE = 0, 1, 2, 3
local MAX_URL = 300
local NEAR, FAR = 350, 1150 -- full volume up to here, nothing beyond there

function SWEP:PrimaryAttack()
    if CLIENT then return end
    self:SetNextPrimaryFire(CurTime() + 0.5)
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    net.Start("frac_radio")
    net.WriteUInt(TO_MENU, 2)
    net.WriteEntity(self)
    net.Send(ply)
    self:SetUsing(true)
end

function SWEP:SecondaryAttack()
    if CLIENT then return end
    self:SetNextSecondaryFire(CurTime() + 0.5)
    self:Pressed(OP_STOP)
    self:RadioStop()
end
function SWEP:Pressed(op)
    if not KEY[op] then return end
    self:SetKey(KEY[op])
    self:SetKeyAt(CurTime())
end
local base = baseclass.Get("weapon_bigconsumable")
function SWEP:Holster(w)
    if SERVER then self:SetUsing(false) end
    if base.Holster then return base.Holster(self, w) end
    return true
end
function SWEP:OnDrop(...)
    self:SetUsing(false)
    if base.OnDrop then return base.OnDrop(self, ...) end
end

if SERVER then
    util.AddNetworkString("frac_radio")
    util.AddNetworkString("frac_radio_at")
    local cvFull = CreateConVar("hg_radio_full", "1", FCVAR_ARCHIVE, "Spotify links play the whole song (from YouTube), 0 = only the preview", 0, 1)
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
        net.WriteString(st.vids or "")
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

    -- where each of them is, for those who may hear it
    timer.Create("frac_radio_at", 0.1, 0, function()
        if not next(radios) then return end
        for wep, st in pairs(radios) do
            if not IsValid(wep) then radios[wep] = nil continue end
            if st.paused then continue end
            local own = wep:GetOwner()
            local by = IsValid(own) and (hg.GetCurrentCharacter and hg.GetCurrentCharacter(own) or own) or wep
            if not IsValid(by) then by = own end
            local pos = by:WorldSpaceCenter()
            local to = {}
            for _, ply in player.Iterator() do
                if ply == own or ply:IsBot() then continue end
                local eye = ply:GetObserverTarget()
                eye = IsValid(eye) and eye or ply
                if eye:GetPos():DistToSqr(pos) < (FAR + 600) ^ 2 then to[#to + 1] = ply end
            end
            if not to[1] then continue end
            net.Start("frac_radio_at", true)
            net.WriteUInt(wep:EntIndex(), 13)
            net.WriteUInt(by:EntIndex(), 13)
            net.WriteVector(pos)
            net.Send(to)
        end
    end)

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

    local function Start(wep, url, name, vids)
        song = (song + 1) % 65536
        local old = radios[wep]
        radios[wep] = { song = song, url = url, name = string.sub(name, 1, 100), vids = vids, paused = false, loop = old and old.loop or false, start = CurTime(), pos = 0, vol = old and old.vol or 1 }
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
        if not ent then return end
        local link, len = Dig(ent, "audioPreview", "url"), Dig(ent, "duration")
        local name, by = Dig(ent, "name"), Dig(ent, "artists", 1, "name") or Dig(ent, "subtitle")
        local list = Dig(ent, "trackList")
        if istable(list) and list[1] and not link then
            -- (an album: its first song)
            local tr = list[1]
            for _, o in ipairs(list) do if Dig(o, "audioPreview", "url") then tr = o break end end
            link, len, name, by = Dig(tr, "audioPreview", "url"), Dig(tr, "duration"), Dig(tr, "title"), Dig(tr, "subtitle")
        end
        if not isstring(link) or not string.match(link, "^https://[%w%-%.]+%.scdn%.co/[%w%-%./]+$") then link = nil end
        name, by = isstring(name) and name or nil, isstring(by) and by ~= "" and by or nil
        if not name and not link then return end
        return link, (name or "Spotify") .. (by and "  /  " .. by or ""), name, by, (tonumber(len) or 0) / 1000
    end

    -- the same song on YouTube: what its search finds, the best first. Returns up to four ids
    local OTHER = { "live", "cover", "karaoke", "instrumental", "sped up", "slowed", "reverb", "nightcore", "8d", "remix", "reaction", "1 hour", "loop", "tutorial", "lesson", "bass boosted", "clean", "mashup", "parody", "acoustic", "teaser", "trailer" }
    local function Plain(s)
        s = string.lower(s)
        s = string.gsub(s, "[%(%[][^%)%]]*[%)%]]", " ")
        s = string.gsub(s, " %- .*$", "")
        s = string.gsub(s, "[%p%s]+", " ")
        return string.Trim(s)
    end
    local function Find(body, name, by, len)
        local found, rank, at = {}, 0, 1
        local song, who = Plain(name), by and string.gsub(string.lower(string.match(by, "^[^,]+") or by), "[%p%s]+", " ")
        local lname = string.lower(name)
        while rank < 20 do
            local s, e, id = string.find(body, '"videoRenderer":{"videoId":"([%w_%-]+)"', at)
            if not s then break end
            at, rank = e, rank + 1
            local part = string.sub(body, s, string.find(body, '"videoRenderer":{"videoId"', e, true) or s + 8000)
            local title = string.match(part, '"title":{"runs":%[{"text":"(.-)"}') or ""
            local own = string.match(part, '"ownerText":{"runs":%[{"text":"(.-)"') or ""
            local clock = string.match(part, '"lengthText":{.-"simpleText":"([%d:]+)"')
            if #id ~= 11 or not clock then continue end
            local secs = 0
            for n in string.gmatch(clock, "%d+") do secs = secs * 60 + tonumber(n) end
            local off = math.abs(secs - len)
            if off > 12 then continue end
            title, own = string.gsub(string.lower(title), "\\u0026", "&"), string.lower(own)
            local flat, flown = string.gsub(title, "[%p%s]+", " "), string.gsub(own, "[%p%s]+", " ")
            local score = (off <= 2 and 3 or off <= 5 and 2 or 0) - rank * 0.08
            if song ~= "" then score = score + (string.find(flat, song, 1, true) and 3 or -3) end
            if who and string.find(flown, who, 1, true) then score = score + 2 elseif who and not string.find(flat, who, 1, true) then score = score - 2 end
            if string.EndsWith(own, "- topic") or string.find(title, "official audio", 1, true) then score = score + 1 end
            for _, w in ipairs(OTHER) do
                if string.find(" " .. flat .. " ", " " .. w .. " ", 1, true) and not string.find(lname, w, 1, true) then score = score - 4 end
            end
            if score > 0 then found[#found + 1] = { id, score } end
        end
        table.sort(found, function(a, b) return a[2] > b[2] end)
        local ids = {}
        for i = 1, math.min(#found, 4) do ids[i] = found[i][1] end
        return table.concat(ids, ",")
    end
    hg.RadioFind = Find

    local function PlaySpotify(ply, wep, url)
        local kind, id = string.match(url, "/(%a+)/(%w+)")
        if not id or not (kind == "track" or kind == "episode" or kind == "album" or kind == "playlist") then
            Note(ply, "Use the link of a song")
            return
        end
        local key = kind .. "/" .. id
        if previews[key] then Start(wep, previews[key][1], previews[key][2], previews[key][3]) return end
        local ask = {}
        wep.radioAsk = ask
        Note(ply, "Looking it up")
        http.Fetch("https://open.spotify.com/embed/" .. key, function(body, size, _, code)
            if not IsValid(wep) or wep.radioAsk ~= ask then return end
            local link, line, name, by, len
            if code == 200 and #body < 3000000 then link, line, name, by, len = Preview(body) end
            local function Go(vids)
                if not IsValid(wep) or wep.radioAsk ~= ask then return end
                wep.radioAsk = nil
                if not link and vids == "" then Note(ply, "That one could not be found") return end
                -- (what was not found is looked for again the next time)
                if vids ~= "" or not cvFull:GetBool() then
                    if held >= 200 then previews, held = {}, 0 end
                    previews[key], held = { link or "", line, vids }, held + 1
                end
                Start(wep, link or "", line, vids)
            end
            if not cvFull:GetBool() or not name or len <= 0 or kind == "episode" then Go("") return end
            local q = string.gsub((by and by .. " " or "") .. name, "[^%w]", function(c) return string.format("%%%02X", string.byte(c)) end)
            http.Fetch("https://www.youtube.com/results?hl=en&gl=US&search_query=" .. q, function(found, _, _, back)
                Go(back == 200 and #found < 6000000 and Find(found, name, by, len) or "")
            end, function() Go("") end)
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
        local op = net.ReadUInt(4)
        local now = CurTime()
        if op == OP_SYNC then
            if (ply.fracRadioSync or 0) > now then return end
            ply.fracRadioSync = now + 20
            for wep in pairs(radios) do
                if IsValid(wep) then SendState(wep, ply) end
            end
            return
        end
        if op == OP_BEGAN then
            -- something came before the song (YouTube's own advertising): it begins now, for everybody
            local wep, num = net.ReadEntity(), net.ReadUInt(16)
            local st = IsValid(wep) and radios[wep]
            if not st or st.song ~= num or st.began or st.moved or wep:GetOwner() ~= ply or now - st.start > 90 then return end
            st.began = true
            if now - st.start > 3 then st.start = now SendState(wep) end
            return
        end
        if op == OP_SHUT then
            local wep = net.ReadEntity()
            if IsValid(wep) and wep:GetClass() == "weapon_radio" and wep:GetOwner() == ply then wep:SetUsing(false) end
            return
        end
        if (ply.fracRadioNext or 0) > now then return end
        ply.fracRadioNext = now + 0.1
        local wep = net.ReadEntity()
        if not IsValid(wep) or wep:GetClass() ~= "weapon_radio" or wep:GetOwner() ~= ply or not ply:Alive() then return end
        if ply.organism and ply.organism.otrub then return end
        wep:Pressed(op)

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
        if op ~= OP_VOLUME then st.moved = true end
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

    hg.RadioList = hg.RadioList or {}
    local list = hg.RadioList -- entity index -> what that radio is doing
    local ear = Vector()
    hook.Remove("RenderScene", "frac_radio_ear")
    -- (RenderScene never gets here, the camera of this gamemode ends it: cl_camera.lua)
    local function Listen()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end
        if not ply:Alive() then ear:Set(EyePos()) return end
        local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)
        ear:Set(IsValid(body) and body ~= ply and body:WorldSpaceCenter() or ply:EyePos())
    end

    local function Let(st)
        st.load = nil
        if IsValid(st.chan) then st.chan:Stop() end
        if st.web then st.web:Stop() st.web = nil end
        st.chan = nil
    end

    -- where the song stands
    local function Want(st)
        local t = st.paused and st.at or CurTime() - st.at
        if st.loop and (st.len or 0) > 0 then t = t % st.len end
        return math.max(t, 0)
    end
    hg.RadioWant = Want

    -----------------------------------------------------------------------
    -- a whole song: YouTube's own player on a page, used like a sound channel
    -----------------------------------------------------------------------
    -- YouTube only plays on a page that has an address. This one is a picture on the page of the loading screen
    local HOME = "https://dantesdante1.github.io/fractured-loading/stroke.png"
    local PAGE = [[if(!window.R){window.R=1;document.body.style.cssText="margin:0;background:#000;overflow:hidden;height:100vh";document.body.innerHTML="<div id=p></div>";
var ids="%s".split(","),n=0,Y,ok=0;
function say(){try{radio.say.apply(radio,arguments)}catch(e){}}
window.onYouTubeIframeAPIReady=function(){Y=new YT.Player("p",{width:"100%%",height:"100%%",videoId:ids[0],playerVars:{autoplay:1,controls:0,disablekb:1,fs:0,playsinline:1,rel:0,start:%d},events:{
onReady:function(){ok=1;Y.setVolume(0);Y.playVideo();say("ready",0,0,0)},
onStateChange:function(e){say("state",e.data,Y.getCurrentTime()||0,Y.getDuration()||0)},
onError:function(e){n++;if(ids[n]){Y.loadVideoById(ids[n],%d)}else say("dead",e.data||0,0,0)}}})};
setInterval(function(){if(ok)say("time",Y.getPlayerState(),Y.getCurrentTime()||0,Y.getDuration()||0)},400);
var s=document.createElement("script");s.src="https://www.youtube.com/iframe_api";s.onerror=function(){say("dead",-1,0,0)};document.body.appendChild(s);}]]
    local WEB = {}
    WEB.__index = WEB
    function WEB:IsValid() return IsValid(self.page) end
    function WEB:JS(s) if self.ready and IsValid(self.page) then self.page:RunJavascript(s) end end
    function WEB:Stop() if IsValid(self.page) then self.page:Remove() end end
    function WEB:SetPos() end
    function WEB:EnableLooping() end
    function WEB:GetLength() return self.len end
    function WEB:GetTime() return self.t + (self.state == 1 and RealTime() - self.at or 0) end
    function WEB:SetTime(t) self.t, self.at = t, RealTime() self:JS("Y.seekTo(" .. math.Round(t, 2) .. ",true)") end
    function WEB:Play() self:JS("Y.playVideo()") end
    function WEB:Pause() self:JS("Y.pauseVideo()") end
    function WEB:SetVolume(v)
        v = math.Round(math.Clamp(v * 65, 0, 100))
        if v == self.vol or (self.volAt or 0) > RealTime() and v ~= 0 then return end
        self.vol, self.volAt = v, RealTime() + 0.06
        self:JS("Y.setVolume(" .. v .. ")")
    end

    local Load
    local function LoadWeb(idx, st)
        local token = {}
        st.load = token
        local page = vgui.Create("DHTML")
        page:SetSize(320, 180)
        -- (YouTube does not begin on a page that is not drawn: one dot of it is, in the corner)
        page:SetPos(ScrW() - 1, ScrH() - 1)
        page:SetZPos(-32000)
        page:SetMouseInputEnabled(false)
        page:SetKeyboardInputEnabled(false)
        page:SetAllowLua(false)
        page.ConsoleMessage = function() end
        local c = setmetatable({ page = page, made = RealTime(), t = 0, at = RealTime(), len = 0, state = -1, vol = 0 }, WEB)
        st.web = c
        local function Dead()
            if list[idx] ~= st or st.web ~= c then return end
            c:Stop()
            st.web, st.chan, st.load = nil, nil, nil
            st.noweb = true
            if st.url == "" then st.dead, st.err = true, "It would not play" end
        end
        local function Say(what, a, t, len)
            if list[idx] ~= st or st.web ~= c then c:Stop() return end
            a, t, len = tonumber(a) or 0, tonumber(t) or 0, tonumber(len) or 0
            if what == "dead" then Dead() return end
            if what == "ready" then c.ready = true return end
            -- (state -1 with the clock running is what YouTube shows before the song)
            c.state = a
            if a ~= 1 and a ~= 2 and a ~= 0 then return end
            c.t, c.at = t, RealTime()
            if a == 1 and not st.chan and len > 0 then
                c.len, st.len, st.seek = len, len, true
                st.chan, st.load = c, nil
                st.fix = RealTime() + 5
                local wep = Entity(idx)
                if IsValid(wep) and wep:GetOwner() == LocalPlayer() and not st.began then
                    st.began = true
                    net.Start("frac_radio")
                    net.WriteUInt(OP_BEGAN, 4)
                    net.WriteEntity(wep)
                    net.WriteUInt(st.song, 16)
                    net.SendToServer()
                end
                if not st.loop and Want(st) >= len then st.over = true st.web = nil st.chan = nil c:Stop() return end
                if math.abs(Want(st) - t) > 1.5 then c:SetTime(Want(st)) end
                if st.paused then c:Pause() end
            elseif a == 0 and st.loop and not st.paused and st.chan == c then
                c:SetTime(Want(st))
                c:Play()
            end
        end
        local from = math.floor(Want(st))
        if (st.len or 0) == 0 and from < 4 then from = 0 end
        local function In()
            if not IsValid(page) or c.put then return end
            c.put = true
            page:AddFunction("radio", "say", function(...) local a = { ... } timer.Simple(0, function() Say(unpack(a)) end) end)
            page:RunJavascript(string.format(PAGE, string.gsub(st.vids, "[^%w_%-,]", ""), from, from))
        end
        page.OnDocumentReady = In
        page.OnFinishLoadingDocument = In
        page:OpenURL(HOME)
        -- nothing at all after a while: no way through to it
        timer.Simple(20, function() if st.web == c and not c.ready then Dead() end end)
    end

    local function Apply(st)
        local c = st.chan
        if not IsValid(c) then return end
        c:EnableLooping(st.loop)
        if st.seek and Want(st) < st.len then c:SetTime(Want(st)) end
        if st.paused then c:Pause() else c:Play() end
    end

    function Load(idx, st, flags)
        if (st.vids or "") ~= "" and not st.noweb then return LoadWeb(idx, st) end
        if st.url == "" then st.dead = true return end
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
            if st.pos then chan:SetPos(st.pos) end
            st.fix = RealTime() + 3
            Apply(st)
        end)
    end

    -- what the server says about where they are
    net.Receive("frac_radio_at", function()
        local st = list[net.ReadUInt(13)]
        local who, pos = net.ReadUInt(13), net.ReadVector()
        if not st then return end
        st.who, st.told, st.toldAt = who, pos, RealTime()
    end)
    local function Here(ent) return IsValid(ent) and not ent:IsDormant() end
    -- where the sound is: with the one who carries it, seen or not. nil: nobody knows, too far away
    local function Where(idx, st)
        local told = st.toldAt and RealTime() - st.toldAt < 1
        if told then
            local by = Entity(st.who)
            if Here(by) then st.smooth = nil return by:WorldSpaceCenter() end
            local s = st.smooth
            st.smooth = s and s:DistToSqr(st.told) < 90000 and LerpVector(1 - math.exp(-RealFrameTime() * 9), s, st.told) or Vector(st.told)
            return st.smooth
        end
        local ent = Entity(idx)
        if not Here(ent) or ent:GetClass() ~= "weapon_radio" then return end
        local by = ent:GetOwner()
        if not IsValid(by) then return ent:WorldSpaceCenter() end
        local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(by) or by
        if Here(body) then return body:WorldSpaceCenter() end
        if Here(by) then return by:WorldSpaceCenter() end
    end
    hg.RadioWhere = Where

    local slow = 0
    hook.Add("Think", "frac_radio", function()
        if not next(list) then return end
        local check = RealTime() > slow
        if check then slow = RealTime() + 0.25 end
        local mute, mine = cvMute:GetBool(), cvVol:GetFloat()
        Listen()
        for idx, st in pairs(list) do
            local pos = Where(idx, st)
            st.pos = pos or st.pos
            local d = pos and pos:Distance(ear) or st.paused and st.pos and st.pos:Distance(ear) or FAR + 500
            if check and not st.dead and not st.over then
                -- (a song from YouTube waits a minute for you to come back: it would begin with advertising again)
                if d <= FAR + 400 then st.away = nil elseif not st.away then st.away = RealTime() end
                if mute or st.away and (not st.web or RealTime() - st.away > 60) then
                    if st.chan or st.load then Let(st) end
                elseif d < FAR + 150 and not st.chan and not st.load and not st.paused then
                    Load(idx, st, "3d noplay noblock")
                end
            end
            -- (what YouTube shows before the song is heard from there as well)
            local c = st.chan or st.web and st.web.ready and st.web
            if IsValid(c) then
                if pos then c:SetPos(pos) end
                c:SetVolume(st.vol * mine * (1 - math.Clamp((d - NEAR) / (FAR - NEAR), 0, 1)) ^ 1.5)
                if check and c == st.chan and st.seek and not st.paused then
                    local want = Want(st)
                    if not st.loop and want >= st.len then
                        st.over = true
                        Let(st)
                    elseif RealTime() > (st.fix or 0) then
                        -- keeps everybody at the same place in the song
                        local web = st.web == c
                        st.fix = RealTime() + (web and 6 or 3)
                        local off = math.abs(c:GetTime() - want)
                        if off > (web and 1.2 or 0.5) and (not web or c.state == 1) and (not st.loop or off < st.len - 0.5) then c:SetTime(want) end
                    end
                end
            elseif st.chan then
                st.chan = nil
            end
        end
    end)

    hook.Add("InitPostEntity", "frac_radio", function()
        net.Start("frac_radio")
        net.WriteUInt(OP_SYNC, 4)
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
            local url, name, vids = net.ReadString(), net.ReadString(), net.ReadString()
            local st = list[idx]
            if not st or st.song ~= num then
                if st then Let(st) end
                st = { song = num, url = url, name = name, vids = vids }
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
            net.WriteUInt(op, 4)
            net.WriteEntity(wep)
            if fn then fn() end
            net.SendToServer()
        end
        local function State() return list[idx] end

        function P:Shut()
            if self.closing then return end
            self.closing = RealTime()
            Send(OP_SHUT)
            self:SetMouseInputEnabled(false)
            self:SetKeyboardInputEnabled(false)
            self:Screen(false)
        end
        -- the song's own picture next to the panel, so an advertisement can be skipped
        function P:Screen(on)
            local st = State()
            local c = on and st and st.web
            local page = c and c.page
            if self.shown == page then return end
            if IsValid(self.shown) then
                self.shown:SetMouseInputEnabled(false)
                self.shown:SetPos(ScrW() - 1, ScrH() - 1)
                self.shown:SetZPos(-32000)
            end
            self.shown = page
            if not IsValid(page) then return end
            page:SetPos(math.min(x0 + w + U(18), ScrW() - 324), y0)
            page:MakePopup()
            page:SetKeyboardInputEnabled(false)
            page:SetMouseInputEnabled(true)
            page:SetZPos(32000)
            page:MoveToFront()
        end
        function P:OnRemove() self:Screen(false) end
        function P:Think()
            if self.closing then
                if RealTime() - self.closing > 0.2 then self:Remove() end
                return
            end
            self:Screen(true)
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
            elseif st.load and st.web and st.web.ready and RealTime() - st.web.made > 4 then line = T("YouTube shows an advertisement first")
            elseif st.load then line = T("Loading")
            else line = st.name end
            draw.SimpleText(K.Say("radio line", K.Fit(line, "FracK_Text", w - U(270)), 0.1, 0.3), "FracK_Text", x0 + U(36), y0 + U(84), Color(186, 180, 170), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            draw.SimpleText(T("A link to a sound file or stream, or a Spotify song"), "FracK_Note", x0 + U(36), y0 + U(204), Color(140, 134, 126), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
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
-- in the hands: homigrad/cl_radio_hold.lua. On the back, in the hand of somebody who lies there, on the ground: here
local HANGA = Vector(0, -1, 0):AngleEx(Vector(-1, 0, 0))
function SWEP:DrawWorldModel2()
    self.model = IsValid(self.model) and self.model or ClientsideModel(self.WorldModel)
    local m, BB = self.model, hg.Boombox
    if not IsValid(m) or not BB then return end
    m:SetNoDraw(true)
    local own = self:GetOwner()
    local active = IsValid(own) and own.GetActiveWeapon and own:GetActiveWeapon() == self
    if active and BB.Draw(self, m) then return end
    local pos, ang, scale = self:GetPos(), self:GetAngles(), 1
    if IsValid(own) then
        local ent = hg.GetCurrentCharacter and hg.GetCurrentCharacter(own) or own
        if active and ent ~= own then
            local b = ent:LookupBone("ValveBiped.Bip01_R_Hand")
            local mat = b and ent:GetBoneMatrix(b)
            if not mat then return end
            pos, ang = LocalToWorld(Vector(3.4 + 5.22 * BB.Size, -1.5, 0), HANGA, mat:GetTranslation(), mat:GetAngles())
            scale = BB.Size
        else
            local b = BB.BackOf(ent)
            if not b then return end
            pos, ang, scale = b.p, BB.Angles(b), BB.BackSize
        end
    end
    m:SetModelScale(scale)
    m:SetPos(pos) m:SetAngles(ang) m:SetRenderOrigin(pos) m:SetRenderAngles(ang)
    m:SetupBones()
    m:DrawModel()
    BB.Lights(self, pos, ang, scale)
end

function SWEP:Think() end
function SWEP:Animation() end
function SWEP:FracHold(ply, ent) if ent == ply and hg.Boombox then hg.Boombox.Carry(ply, self) end end
function SWEP:FracBody()
    local ply = self:GetOwner()
    if hg.Boombox and IsValid(ply) then return hg.Boombox.Body(ply) end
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
