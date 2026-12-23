-- ============================================================================
-- "Hide myself" (client), see sv_undercover.lua.
--
-- Everyone else's game leaves a hidden player out of player.GetAll / Iterator /
-- GetHumans / GetCount, so the tab menu, the player count, admin panels, ULX
-- menus and ESP all stop listing them without each needing its own check.
-- ============================================================================
hg = hg or {}
local UC = hg.UndercoverClient or {}
hg.UndercoverClient = UC

local hidden = {} -- SteamID64 -> name
local others = false -- someone other than us is hidden

local function Refresh()
	local lp = LocalPlayer()
	local me = IsValid(lp) and lp:SteamID64() or nil
	hg.FracSelfHidden = me ~= nil and hidden[me] ~= nil
	others = false
	for sid in pairs(hidden) do if sid ~= me then others = true end end
end

-- ----------------------------------------------------------------------------
-- player lists
-- ----------------------------------------------------------------------------
UC.orig = UC.orig or {GetAll = player.GetAll, GetHumans = player.GetHumans, GetCount = player.GetCount, Iterator = player.Iterator}
local orig = UC.orig

local function Filter(list)
	local lp = LocalPlayer()
	local out = {}
	for _, p in ipairs(list) do
		if p == lp or not hidden[p:SteamID64() or ""] then out[#out + 1] = p end
	end
	return out
end

-- Iterator runs many times a frame: filter once per frame
local cache, cacheFrame
hook.Add("EntityRemoved", "frac_undercover", function(ent) if cache and ent:IsPlayer() then cache = nil end end)

function player.GetAll()
	if not others then return orig.GetAll() end
	return Filter(orig.GetAll())
end
function player.GetHumans()
	if not others then return orig.GetHumans() end
	return Filter(orig.GetHumans())
end
function player.GetCount()
	if not others then return orig.GetCount() end
	return #Filter(orig.GetAll())
end
if orig.Iterator then
	function player.Iterator()
		if not others then return orig.Iterator() end
		if not cache or cacheFrame ~= FrameNumber() then
			cache, cacheFrame = Filter(orig.GetAll()), FrameNumber()
		end
		return ipairs(cache)
	end
end

-- ----------------------------------------------------------------------------
-- join / leave lines
-- ----------------------------------------------------------------------------
-- the engine's own wording, in the player's language when it's available
local function Phrase(key, fallback)
	local s = language.GetPhrase(key)
	return isstring(s) and string.find(s, "%s1", 1, true) and s or fallback
end
local function Fill(s, name, why)
	s = string.gsub(s, "%%s1", function() return name end)
	return (string.gsub(s, "%%s2", function() return why end))
end
local function LeftText(name, why) return Fill(Phrase("game_player_left_game", "Player %s1 left the game (%s2)"), name, why) end
local function JoinedText(name) return Fill(Phrase("game_player_joined_game", "Player %s1 has joined the game"), name, "") end

local printing = false

-- the chat box asks this before it shows an engine line (zchat/sh_chat.lua):
-- a hidden player really leaving, joining or renaming says nothing
function hg.FracHideChat(text, kind)
	if printing or not isstring(text) or (kind ~= "joinleave" and kind ~= "namechange") then return false end
	for _, name in pairs(hidden) do
		if name ~= "" then
			if text == JoinedText(name) then return true end
			local head = LeftText(name, "\1")
			head = string.sub(head, 1, (string.find(head, "\1", 1, true) or #head + 1) - 1)
			if string.sub(text, 1, #head) == head then return true end
			if kind == "namechange" and string.find(text, name, 1, true) then return true end
		end
	end
	return false
end

-- the same path the engine's line takes: chat box and console
local function PrintLine(text)
	printing = true
	pcall(hook.Run, "ChatText", 0, "", text, "joinleave")
	if not IsValid(hg.chat) then chat.AddText(text) end
	printing = false
end

-- they reconnected under a new name: match that one
gameevent.Listen("player_connect")
hook.Add("player_connect", "frac_undercover", function(data)
	local sid = isstring(data.networkid) and util.SteamIDTo64(data.networkid)
	if sid and hidden[sid] and isstring(data.name) then hidden[sid] = data.name end
end)

net.Receive("frac_uc_sync", function()
	local event = net.ReadUInt(2)
	local name = net.ReadString()
	local t = {}
	for _ = 1, net.ReadUInt(4) do
		local sid = net.ReadString()
		t[sid] = net.ReadString()
	end
	hidden = t
	cache = nil
	Refresh()

	if event == 1 then
		PrintLine(LeftText(name, "Disconnect by user."))
	elseif event == 2 then
		PrintLine(JoinedText(name))
	end
end)

local function Ask()
	net.Start("frac_uc_set")
		net.WriteUInt(0, 2)
	net.SendToServer()
end
hook.Add("InitPostEntity", "frac_undercover", Ask)
if IsValid(LocalPlayer()) then Ask() end -- Lua refresh

-- a reminder, only on the hidden player's own screen
hook.Add("HUDPaint", "frac_undercover", function()
	if not hg.FracSelfHidden then return end
	draw.SimpleTextOutlined("HIDDEN  -  EVERYONE THINKS YOU LEFT", "FracALog_Small", ScrW() / 2, math.floor(ScrH() * 0.02),
		Color(235, 235, 235, 170), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, 1, Color(0, 0, 0, 170))
end)
