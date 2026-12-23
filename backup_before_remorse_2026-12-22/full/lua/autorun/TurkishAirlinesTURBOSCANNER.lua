-- TurkishAirlinesTURBOSCANNER
-- Signature anti-cheat aimed at Kefir (mayrr/zxcmodule/nukemodule) and
-- cheats that use the same native-module pattern.
--
-- It never loads, requires or executes a client module. It only inspects
-- names, globals, concommands, known files and a few known Lua signatures.
--
-- hg_nocheat 0 = scanner off
-- hg_nocheat 1 = scanner on

local CVAR_NAME = "hg_nocheat"
local NET_REPORT = "hg_nocheat_report"
local NET_GRAB = "hg_nocheat_grab"
local NET_SHOT = "hg_nocheat_shot"
local SCAN_INTERVAL = 5

if SERVER then
	util.AddNetworkString(NET_REPORT)
	util.AddNetworkString(NET_GRAB)
	util.AddNetworkString(NET_SHOT)

	local cv = ConVarExists(CVAR_NAME) and GetConVar(CVAR_NAME) or CreateConVar(
		CVAR_NAME, "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY),
		"TurkishAirlinesTURBOSCANNER anti-cheat: 0 off, 1 on", 0, 1)

	local HIGH_CONFIDENCE = {
		module = true,
		module_loaded = true,
		module_file = true,
		native_module = true,
		cheat_command = true,
		cheat_lua = true,
		config = true,
		crasher = true,
		cheat_assets = true,
		cheat_font = true,
		cheat_trace = true,
		backdoor_net = true,
	}

	local SERIOUS_PATTERNS = {
		"nuke", "crasher", "crash", "servercrash", "crashserver", "exploit", "panic",
	}

	local BAN_DELAY = 30
	local DB_READY = false

	local function InitDB()
		if not sql or not sql.TableExists or not sql.Query then return end

		local ok, exists = pcall(sql.TableExists, "turboscanner_logs")
		if not ok then return end

		if not exists then
			local created, err = pcall(sql.Query, [[CREATE TABLE IF NOT EXISTS turboscanner_logs (
				id INTEGER PRIMARY KEY AUTOINCREMENT,
				time INTEGER NOT NULL,
				steamid TEXT,
				name TEXT,
				kind TEXT,
				detail TEXT,
				action TEXT,
				map TEXT
			);]])
			if not created then
				print("[TurkishAirlinesTURBOSCANNER] SQL init failed: " .. tostring(err))
				return
			end
		end

		DB_READY = true
	end

	InitDB()
	hook.Add("Initialize", "turboscanner_db", InitDB)

	local function Record(ply, kind, detail, action)
		local name = IsValid(ply) and ply:Nick() or "?"
		local steamid = IsValid(ply) and ply:SteamID() or "?"

		kind = tostring(kind or "?"):sub(1, 64)
		detail = tostring(detail or ""):sub(1, 512)
		action = tostring(action or "?"):sub(1, 32)

		print(string.format("[TurkishAirlinesTURBOSCANNER] %s (%s): %s=%s [%s]",
			name, steamid, kind, detail, action))

		if not DB_READY then InitDB() end
		if not DB_READY or not sql or not sql.SQLStr then return end

		local query = string.format(
			"INSERT INTO turboscanner_logs (time, steamid, name, kind, detail, action, map) VALUES (%d, %s, %s, %s, %s, %s, %s);",
			os.time(), sql.SQLStr(steamid), sql.SQLStr(name), sql.SQLStr(kind),
			sql.SQLStr(detail), sql.SQLStr(action), sql.SQLStr(game.GetMap()))

		pcall(sql.Query, query)
	end

	local function NotifyAdmins(text)
		local line = "[TurkishAirlinesTURBOSCANNER] " .. text
		for _, admin in ipairs(player.GetAll()) do
			if IsValid(admin) and (admin:IsAdmin() or admin:IsSuperAdmin()) then
				admin:ChatPrint(line)
			end
		end
	end

	local function IsSerious(kind, detail)
		if not HIGH_CONFIDENCE[kind] then return false end

		local text = string.lower(tostring(kind) .. " " .. tostring(detail))
		for _, pattern in ipairs(SERIOUS_PATTERNS) do
			if string.find(text, pattern, 1, true) then return true end
		end

		return false
	end

	local function TimerName(ply)
		return "hg_nocheat_ban_" .. tostring((ply.SteamID64 and ply:SteamID64()) or ply:EntIndex())
	end

	local function CancelPendingBan(ply)
		if not ply.hgNocheatBanAt then return end
		ply.hgNocheatBanAt = nil
		timer.Remove(TimerName(ply))
	end

	local function Punish(ply, reason)
		if not IsValid(ply) or ply.hgNocheatBanned then return end

		ply.hgNocheatBanned = true
		CancelPendingBan(ply)

		local handled = false
		if hg and hg.GoodJob and hg.GoodJob.Punish then
			local ok, result = pcall(hg.GoodJob.Punish, ply, reason)
			handled = ok and result == true
		end

		Record(ply, "ban", reason, handled and "punished" or "banned")
		NotifyAdmins(string.format("%s (%s) %s: %s",
			ply:Nick(), ply:SteamID(), handled and "was punished" or "has been banned", reason))

		if not handled then ply:Ban(0, true) end
	end

	local function BanJob(ply)
		if not IsValid(ply) then return end

		ply.hgNocheatBanAt = nil

		if not cv:GetBool() then
			Record(ply, "ban", "cancelled: hg_nocheat off", "cancelled")
			NotifyAdmins(string.format("Ban for %s cancelled: hg_nocheat is off.", ply:Nick()))
			return
		end

		Punish(ply, table.concat(ply.hgNocheatReasons or {}, "; "):sub(1, 180))
	end

	-- Screenshot grab: the server asks, the client renders one frame and sends it
	-- back in chunks. Used on high-confidence findings and by the admin command.
	local function RequestShot(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if (ply.hgShotNext or 0) > CurTime() then return end
		ply.hgShotNext = CurTime() + 5

		ply.hgShotToken = ((ply.hgShotToken or 0) % 65000) + 1
		ply.hgShotChunks = nil

		net.Start(NET_GRAB)
			net.WriteUInt(ply.hgShotToken, 16)
		net.Send(ply)
	end

	net.Receive(NET_SHOT, function(_, ply)
		if not IsValid(ply) or not ply:IsPlayer() or not cv:GetBool() then return end

		local token = net.ReadUInt(16)
		local index = net.ReadUInt(8)
		local total = net.ReadUInt(8)
		local len = net.ReadUInt(16)
		local chunk = net.ReadData(len)

		-- A grab is a handful of 55 KB messages; anything bigger is abuse.
		if not chunk or total == 0 or total > 40 or index >= total then return end

		local buf = ply.hgShotChunks
		if not buf or buf.token ~= token then
			buf = { token = token, parts = {}, count = 0 }
			ply.hgShotChunks = buf
		end

		if buf.parts[index] then return end
		buf.parts[index] = chunk
		buf.count = buf.count + 1
		if buf.count < total then return end

		local pieces = {}
		for i = 0, total - 1 do
			if not buf.parts[i] then return end
			pieces[#pieces + 1] = buf.parts[i]
		end

		ply.hgShotChunks = nil

		local data = table.concat(pieces)
		if #data < 128 then return end

		file.CreateDir("turboscanner_shots")
		local path = string.format("turboscanner_shots/%s_%d.jpg",
			ply:SteamID64() or tostring(ply:EntIndex()), os.time())
		file.Write(path, data)

		Record(ply, "screenshot", path .. " (" .. #data .. " bytes)", "saved")
		NotifyAdmins(string.format("Screenshot of %s (%s): data/%s", ply:Nick(), ply:SteamID(), path))
	end)

	local function HandleFinding(ply, kind, detail)
		if not IsValid(ply) or ply.hgNocheatBanned then return end

		kind = tostring(kind or ""):sub(1, 32)
		detail = tostring(detail or ""):sub(1, 160)
		if kind == "" then return end

		local text = kind .. "=" .. detail
		local high = HIGH_CONFIDENCE[kind] and true or false
		local serious = high and IsSerious(kind, detail)

		Record(ply, kind, detail, serious and "instant_ban" or (high and "ban_pending" or "logged_only"))

		-- One chatprint per suspicious action, for admins only.
		NotifyAdmins(string.format("%s (%s): %s%s",
			ply:Nick(), ply:SteamID(), text, high and "" or " [logged only]"))

		if serious then
			Punish(ply, text)
			return
		end

		-- Evidence before the countdown. A 30-second window is plenty of time
		-- for the grab to come back; an instant ban is not.
		if high then RequestShot(ply) end

		if high and not ply.hgNocheatBanAt then
			ply.hgNocheatBanAt = CurTime() + BAN_DELAY
			ply.hgNocheatReasons = { text }

			NotifyAdmins(string.format("%s (%s) will be banned in %d seconds. Type hg_nocheat 0 to cancel.",
				ply:Nick(), ply:SteamID(), BAN_DELAY))

			timer.Create(TimerName(ply), BAN_DELAY, 1, function()
				BanJob(ply)
			end)
		elseif high then
			ply.hgNocheatReasons = ply.hgNocheatReasons or {}
			ply.hgNocheatReasons[#ply.hgNocheatReasons + 1] = text
		end
	end

	net.Receive(NET_REPORT, function(_, ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not cv:GetBool() or ply.hgNocheatBanned then return end
		if (ply.hgNocheatNext or 0) > CurTime() then return end
		ply.hgNocheatNext = CurTime() + 3

		local ok, findings = pcall(net.ReadTable)
		if not ok or not istable(findings) then return end

		for i = 1, math.min(#findings, 32) do
			if not IsValid(ply) or ply.hgNocheatBanned then break end

			local finding = findings[i]
			if istable(finding) then
				HandleFinding(ply, finding[1], finding[2])
			end
		end
	end)

	-- Server-side detections (e.g. the ZBaseReload crasher flood) can feed the
	-- same alert/countdown/instant-ban path.
	hook.Add("HG_NocheatInternal", "turboscanner_internal", function(ply, kind, detail)
		if not cv:GetBool() then return end
		HandleFinding(ply, kind, detail)
	end)

	hook.Add("PlayerDisconnected", "hg_nocheat_disconnect", function(ply)
		if ply.SteamID64 then timer.Remove(TimerName(ply)) end
		ply.hgShotChunks = nil
	end)

	util.AddNetworkString("turboscanner_menu")
	util.AddNetworkString("turboscanner_request")

	local function SendLogMenu(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not (ply:IsAdmin() or ply:IsSuperAdmin()) then
			ply:ChatPrint("[TurkishAirlinesTURBOSCANNER] No access.")
			return
		end

		if not DB_READY then InitDB() end

		local rows = {}
		if DB_READY and sql and sql.Query then
			rows = sql.Query("SELECT time, steamid, name, kind, detail, action, map FROM turboscanner_logs ORDER BY id DESC LIMIT 500;") or {}
		end

		net.Start("turboscanner_menu")
			net.WriteTable(rows)
		net.Send(ply)
	end

	net.Receive("turboscanner_request", function(_, ply)
		SendLogMenu(ply)
	end)

	concommand.Add("turboscanner", function(ply)
		SendLogMenu(ply)
	end)

	-- Admin grab: turboscanner_grab <name|userid>
	concommand.Add("turboscanner_grab", function(ply, _, args)
		if IsValid(ply) and not (ply:IsAdmin() or ply:IsSuperAdmin()) then return end

		if not cv:GetBool() then
			print("[TurkishAirlinesTURBOSCANNER] hg_nocheat is off")
			return
		end

		local text = string.lower(tostring(args[1] or ""))
		local target

		for _, candidate in ipairs(player.GetAll()) do
			if tostring(candidate:UserID()) == text
				or string.find(string.lower(candidate:Nick()), text, 1, true)
				or string.lower(candidate:SteamID()) == text then
				target = candidate
				break
			end
		end

		if text == "" or not target then
			print("[TurkishAirlinesTURBOSCANNER] usage: turboscanner_grab <name|userid>")
			return
		end

		RequestShot(target)
	end)

	return
end

if not CLIENT then return end

-- Capture the real functions before any cheat can detour them. The scanner
-- reports through these references, not through globals a cheat may replace.
local NET_START = net.Start
local NET_SEND = net.SendToServer
local FILE_EXISTS = file.Exists
local FILE_FIND = file.Find
local FILE_READ = file.Read
local COMMAND_GETTABLE = concommand.GetTable
local HOOK_GETTABLE = hook.GetTable

local turboscannerMenu

local function OpenTurboscannerMenu(rows)
	if IsValid(turboscannerMenu) then
		turboscannerMenu:Remove()
	end

	local frame = vgui.Create("DFrame")
	turboscannerMenu = frame

	frame:SetSize(math.min(ScrW() * 0.9, 1220), math.min(ScrH() * 0.8, 720))
	frame:Center()
	frame:SetTitle("TurkishAirlinesTURBOSCANNER - SQL log")
	frame:MakePopup()

	local list = vgui.Create("DListView", frame)
	list:Dock(FILL)
	list:DockMargin(0, 24, 0, 0)
	list:SetMultiSelect(false)

	list:AddColumn("Time"):SetWidth(150)
	list:AddColumn("Player"):SetWidth(140)
	list:AddColumn("SteamID"):SetWidth(140)
	list:AddColumn("Type"):SetWidth(130)
	list:AddColumn("Detail"):SetWidth(420)
	list:AddColumn("Action"):SetWidth(110)
	list:AddColumn("Map"):SetWidth(120)

	for _, row in ipairs(rows) do
		local timestamp = tonumber(row.time) or 0
		list:AddLine(
			os.date("%Y-%m-%d %H:%M:%S", timestamp),
			tostring(row.name or "?"),
			tostring(row.steamid or "?"),
			tostring(row.kind or "?"),
			tostring(row.detail or ""),
			tostring(row.action or "?"),
			tostring(row.map or "?")
		)
	end

	if #rows == 0 then
		list:AddLine("-", "No logs", "", "", "", "", "")
	end

	frame.OnRemove = function()
		if turboscannerMenu == frame then
			turboscannerMenu = nil
		end
	end
end

net.Receive("turboscanner_menu", function()
	local ok, rows = pcall(net.ReadTable)
	OpenTurboscannerMenu(ok and istable(rows) and rows or {})
end)

concommand.Add("turboscanner", function()
	NET_START("turboscanner_request")
	NET_SEND()
end)

-- Player picker for the screenshot grab. Cyrillic nicks are painful to type, so
-- the list is built from player.GetAll() and the command is sent by userid.
local grabMenu

local function OpenGrabMenu()
	if IsValid(grabMenu) then grabMenu:Remove() return end

	local me = LocalPlayer()
	if not (me:IsAdmin() or me:IsSuperAdmin()) then
		me:ChatPrint("[TurkishAirlinesTURBOSCANNER] No access.")
		return
	end

	grabMenu = vgui.Create("DFrame")
	grabMenu:SetSize(560, 440)
	grabMenu:Center()
	grabMenu:SetTitle("TurkishAirlinesTURBOSCANNER - screenshot grab")
	grabMenu:MakePopup()

	-- Docked children claim space in creation order; the button goes first.
	-- list is declared before the closure so DoClick captures it as an upvalue.
	local list

	local grab = vgui.Create("DButton", grabMenu)
	grab:Dock(BOTTOM)
	grab:SetHeight(30)
	grab:SetText("Grab screenshot")
	grab.DoClick = function()
		local index = list:GetSelectedLine()
		local row = index and list:GetLine(index)
		if not row or not row.userid then return end

		RunConsoleCommand("turboscanner_grab", tostring(row.userid))
		grabMenu:Close()
	end

	list = vgui.Create("DListView", grabMenu)
	list:Dock(FILL)
	list:DockMargin(0, 24, 0, 0)
	list:SetMultiSelect(false)
	list:AddColumn("Player"):SetWidth(260)
	list:AddColumn("SteamID"):SetWidth(170)
	list:AddColumn("UserID"):SetWidth(80)

	for _, target in ipairs(player.GetAll()) do
		local row = list:AddLine(target:Nick(), target:SteamID(), target:UserID())
		row.userid = target:UserID()
	end
end

concommand.Add("turboscanner_grabmenu", OpenGrabMenu)

local pending = {}
local reported = {}
local didLuaScan = false
local nextScan = 0

local function Enabled()
	local cvar = GetConVar(CVAR_NAME)
	return cvar ~= nil and cvar:GetBool()
end

local function Report(kind, detail, high)
	local detailText = tostring(detail or ""):sub(1, 160)
	local key = tostring(kind) .. "|" .. detailText
	if reported[key] then return end

	reported[key] = true
	pending[#pending + 1] = { tostring(kind), detailText }
end

-- Screenshot grab. The hook is registered when the request arrives, so it runs
-- after any cheat hook that loaded earlier — that is what lets it capture an
-- overlay drawn in PostRender. A cheat loaded later still wins, and a cheat that
-- removed render.Capture fails the grab, which is itself a logged finding.
net.Receive(NET_GRAB, function()
	if not Enabled() then return end

	local token = net.ReadUInt(16)

	hook.Add("PostRender", "hg_nocheat_grab", function()
		hook.Remove("PostRender", "hg_nocheat_grab")

		-- Watermark, so a screenshot is provably from this session and cannot be
		-- swapped for one taken earlier.
		cam.Start2D()
			local mark = LocalPlayer():SteamID64() .. " " .. os.date("%H:%M:%S")
			surface.SetFont("DermaDefaultBold")
			local mw, mh = surface.GetTextSize(mark)
			local mx, my = ScrW() - mw - 12, 12

			surface.SetDrawColor(0, 0, 0, 180)
			surface.DrawRect(mx - 4, my - 4, mw + 8, mh + 8)
			surface.SetTextColor(255, 255, 255, 255)
			surface.SetTextPos(mx, my)
			surface.DrawText(mark)
		cam.End2D()

		local data = render.Capture({
			format = "jpeg",
			quality = 40,
			x = 0,
			y = 0,
			w = ScrW(),
			h = ScrH(),
		})

		if not data or #data < 128 then
			Report("screenshot_failed", "render.Capture returned nothing", false)
			return
		end

		local size = 55000
		local total = math.ceil(#data / size)

		if total > 40 then
			Report("screenshot_failed", "too large: " .. #data .. " bytes", false)
			return
		end

		for i = 0, total - 1 do
			local chunk = string.sub(data, i * size + 1, (i + 1) * size)

			NET_START(NET_SHOT)
				net.WriteUInt(token, 16)
				net.WriteUInt(i, 8)
				net.WriteUInt(total, 8)
				net.WriteUInt(#chunk, 16)
				net.WriteData(chunk, #chunk)
			NET_SEND()
		end
	end)
end)

-- Kefir builds its UI font names as "<random prefix>kefir.<group>.<size>". The
-- prefix is randomised but the branding is literal, and GoMod cannot enumerate
-- registered fonts, so watch the creation call instead. This works whatever the
-- cheat's file is called, as long as this addon loads before the cheat.
local FONT_HINTS = {
	"kefir", "mayrr", "kratos", "brokencore", "dobroware", "zxcmodule", "nukemodule", "sxapi",
}

local function FontHint(name)
	if type(name) ~= "string" then return nil end

	local lower = string.lower(name)
	for _, hint in ipairs(FONT_HINTS) do
		if string.find(lower, hint, 1, true) then return hint end
	end
end

local ORIG_CREATE_FONT = surface.CreateFont

local function CreateFontWatched(name, ...)
	local hint = FontHint(name)
	if hint then Report("cheat_font", hint, true) end
	return ORIG_CREATE_FONT(name, ...)
end

surface.CreateFont = CreateFontWatched

-- Net message names used by old backdoors and exploit libraries, ported from the
-- DOG anticheat list. Registering a receiver under one of these is reported at
-- registration time, before anything arrives. Generic names are log-only.
local BACKDOOR_NETS = [[
__G____CAC _Battleye_Meme_ _blacksmurf _cac_ _CAC_ReadMemory _clientcvars _Defqon _GaySploit _main _Raze _Warns Abcdefgh AbSoluT adm_network AidsTacos arivia audisquad_lua awarn_remove aze46aez67z67z64dcv4bt Backdoor bdsm berettabest Bilboard.adverts:Spawn(false) blacksmurfBackdoor componenttolua cvaraccess DarkRP_AdminWeapons DarkRP_Armors DarkRP_Gamemodes DarkRP_Money_System DarkRP_ReceiveData DarkRP_UTF8 DefqonBackdoor disablebackdoor DOGE dontforget echangeinfo elfamosabackdoormdr enablevac EnigmaProject FADMIN_ANTICRASH FAdmin_Notification_Receiver fancyscoreboard_leave fellosnake fijiconn Fix_Keypads fourhead FPP_AntiStrip fuckserver GaySploitBackdoor GMBG:PickupItem GMOD_NETDBG Im_SOCool Inj3 INJ3v4 jesuslebg jeveuttonrconleul JSQuery.Data(Post(false)) killserver LickMeOut LuaCmd m9k_explosionradius m9k_explosive mathislebg mecthack memeDoor MoonMan N::B::P negativedlebest noclipcloakaesp_chat_text NoNerks NoOdium_ReadPing noprop normallldlcfgdfh nostrip nw.readstream OdiumBackDoor OldNetReadData PDA_DRM_REQUEST_CONTENT pjHabrp9EY PlayerCheck PlayerItemPickUp PRDW_GET pwn_http_answer pwn_http_send pwn_wake rcivluz rconadmin ReadPing Remove_Exploiters Sandbox_ArmDupe Sandbox_GayParty Sbox_darkrp Sbox_gm_attackofnullday_key Sbox_itemstore Sbox_Message SENDTEST SessionBackdoor SetPlayerDeathCount slua SparksLeBg stoppk The_DankWhy The_Dankwoo theberettabcd thefrenchenculer thereaper UKT_MOMOS Ulib_Message ULogs_B Ulogs_Infos ULX_ANTI_BACKDOOR Ulx_Error_88 ULX_QUERY_TEST2 ULX_QUERY2 ULXQUERY2 verifiopd waoz Weapon_88 xenoactivation xenoclientdatafunction xenoclientfunction xenoexistscl xenoreceivetargetdata1 xenoreceivetargetdata2 xenoserverdatafunction xenoserverfunction yohsambresicianatik<3 ZernaxBackdoor ZimbaBackdoor
]]

local BACKDOOR_NETS_WEAK = [[
anticrash antiexploit BOOST_FPS c changename cucked FPSBOOST gag idk ITEM kek music nocheat nolag R8 random reaper shix something stream strip0 striphelper
]]

local function NetSet(text)
	local set = {}
	for name in string.gmatch(text, "%S+") do set[name] = true end
	return set
end

local BACKDOOR = NetSet(BACKDOOR_NETS)
local BACKDOOR_WEAK = NetSet(BACKDOOR_NETS_WEAK)

local ORIG_NET_RECEIVE = net.Receive

net.Receive = function(name, ...)
	if BACKDOOR[name] then
		Report("backdoor_net", tostring(name), true)
	elseif BACKDOOR_WEAK[name] then
		Report("suspicious_net", tostring(name), false)
	end

	return ORIG_NET_RECEIVE(name, ...)
end

-- Convars a cheat client fakes to look harmless. Log-only: a listen server may
-- legitimately run with sv_cheats on.
local PROTECTED_CONVARS = {
	{ "sv_allowcslua", "0" },
	{ "sv_cheats", "0" },
	{ "host_timescale", "1" },
	{ "mat_wireframe", "0" },
}

local function ConVarScan()
	local fake = {}

	for _, entry in ipairs(PROTECTED_CONVARS) do
		local cvar = GetConVar(entry[1])
		if cvar and tostring(cvar:GetString()) ~= entry[2] then
			fake[#fake + 1] = entry[1] .. "=" .. tostring(cvar:GetString())
		end
	end

	if #fake > 0 then
		Report("cvar_fake", table.concat(fake, ","), false)
	end
end

-- Known globals from the module family. At least two matching function names
-- are required, so a random table called "mayrr" cannot trigger it.
local MODULE_SIGNATURES = {
	{ "mayrr", { "bax_fn", "service_request", "engine_isCapture", "tickbase_access", "GetClipboardText", "SendFile" } },
	{ "zxcmodule", { "bax_fn", "service_request", "engine_isCapture", "tickbase_access", "GetClipboardText", "SendFile" } },
	{ "nukemodule", { "bax_fn", "service_request", "engine_isCapture" } },
	{ "ded", { "bax_fn", "service_request", "engine_isCapture", "tickbase_access" } },
}

local MODULE_NAMES = { "mayrr", "zxcmodule", "nukemodule", "ded", "roc2", "sxapi" }

local GLOBAL_FUNCTIONS = { "DW_Init", "DW_SetCursorG" }
local GLOBAL_STRINGS = { "DW_avaiable_cursor" }

local HOOK_SIGNATURES = {
	{ "RunOnClient", "black lives matter", "Brokencore" },
	{ "HUDPaint", "K.Watermark", "KratosWare" },
	{ "HUDPaint", "K.M_R", "KratosWare" },
	{ "CreateMove", "K.E_C", "KratosWare" },

	-- Illegal hook ids taken from the old DOG anticheat. The ambiguous ones
	-- (hook name repeats the event name) are log-only to avoid false bans.
	{ "HUDPaint", "Boxchams", "DOG" },
	{ "HUDPaint", "HUDPaint", "DOG", true },
	{ "CreateMove", "CreateMove2", "DOG" },
	{ "CreateMove", "CreateMove", "DOG", true },
	{ "CreateMove", "xx", "DOG", true },
	{ "CreateMove", "PP", "DOG", true },
	{ "Think", "Think_EXPLOITOS", "DOG" },
	{ "Think", "FG", "DOG", true },
	{ "Think", "V444443444444", "DOG" },
	{ "Think", "normallldlcfgdfh", "DOG" },
	{ "CalcView", "fsdf", "DOG", true },
	{ "CalcView", "BB", "DOG", true },
	{ "ShutDown", "RemoveAntiScreenGrab", "DOG" },
	{ "ShutDown", "123233333", "DOG" },
	{ "RenderScene", "q", "DOG", true },
	{ "DrawOverlay", "ll", "DOG", true },
}

local DLLS = {
	"gmcl_mayrr_win64.dll", "gmcl_mayrr_win32.dll", "gmcl_mayrr_linux64.dll",
	"gmcl_zxcmodule_win64.dll", "gmcl_zxcmodule_win32.dll", "gmcl_zxcmodule_linux64.dll",
	"gmcl_nukemodule_win64.dll", "gmcl_nukemodule_win32.dll", "gmcl_nukemodule_linux64.dll",
	"gmcl_kefirvip_win64.dll", "gmcl_kefirvip_win32.dll", "gmcl_kefirvip_linux64.dll",
	"mayrrx64-17.2.1.dll", "mayrrx64.dll",
}

local EXACT_COMMANDS = {
	["BZKdia"] = true,
	["kefir"] = true,
	["mayrr"] = true,
	["zxcmodule"] = true,
	["nukemodule"] = true,
	["zxc"] = true,
	["nuke"] = true,
	["crasher"] = true,
	["servercrasher"] = true,
	["crashserver"] = true,
	["kratos_menu"] = true,
	["dwcfg"] = true,
	["dwdefcfg"] = true,
	["dwver"] = true,
	["dw_detour"] = true,
}

local HINT_COMMANDS = {
	"aimbot", "silentaim", "wallhack", "triggerbot", "tickbase",
	"doubletap", "fakelag", "speedhack", "autobhop", "bunnyhop",
	"kratos", "dobroware", "brokencore",
}

local CHEAT_LUA_CANDIDATES = {
	"lua/client.lua",
	"lua/autorun/client.lua",
	"lua/zbase_crasher.lua",
	"lua/autorun/zbase_crasher.lua",
	"lua/kernell.lua",
	"lua/kratoss.lua",
	"lua/dobroware.lua",
	"lua/autorun/dobroware.lua",
	"lua/brokencore.lua",
}

local function ModuleScan()
	for _, signature in ipairs(MODULE_SIGNATURES) do
		local name = signature[1]
		local module = _G[name]

		if istable(module) then
			local hits = {}
			for _, key in ipairs(signature[2]) do
				if isfunction(module[key]) then hits[#hits + 1] = key end
			end

			if #hits >= 2 then
				Report("module", name .. " (" .. table.concat(hits, ",") .. ")", true)
			end
		end
	end

	for _, name in ipairs(MODULE_NAMES) do
		if package and package.loaded and package.loaded[name] then
			Report("module_loaded", name, true)
		end
	end

	for _, name in ipairs(GLOBAL_FUNCTIONS) do
		if isfunction(_G[name]) then
			Report("module", name, true)
		end
	end

	for _, name in ipairs(GLOBAL_STRINGS) do
		if _G[name] then
			Report("module", name, true)
		end
	end

	-- Catch the same native-module pattern under a different global name.
	for name, value in pairs(_G) do
		if name ~= "_G" and istable(value) then
			if isfunction(value.bax_fn)
				or isfunction(value.tickbase_access)
				or (isfunction(value.service_request) and isfunction(value.engine_isCapture))
				or isfunction(value.aimbot)
				or isfunction(value.silentaim)
				or isfunction(value.wallhack)
				or isfunction(value.triggerbot) then
				Report("native_module", tostring(name), true)
			end
		end
	end
end

local function FileScan()
	for _, name in ipairs(DLLS) do
		if FILE_EXISTS("lua/bin/" .. name, "GAME") or FILE_EXISTS(name, "GAME") then
			Report("module_file", name, true)
		end
	end

	local binaries = FILE_FIND("lua/bin/*.dll", "GAME") or {}
	for _, name in ipairs(binaries) do
		local lower = string.lower(name)
		local serious = false

		-- A native module named nuke/crasher/exploit is treated as confirmed,
		-- so the server can use the instant-ban path.
		for _, hint in ipairs({ "nuke", "crasher", "servercrash", "crashserver", "exploit" }) do
			if string.find(lower, hint, 1, true) then
				serious = true
				break
			end
		end

		if serious then
			Report("module_file", name, true)
		elseif string.find(lower, "mayrr", 1, true)
			or string.find(lower, "kefir", 1, true)
			or string.find(lower, "zxc", 1, true)
			or string.find(lower, "nukemodule", 1, true) then
			Report("module_file", name, true)
		else
			for _, hint in ipairs({ "cheat", "hack", "aimbot", "silentaim", "tickbase" }) do
				if string.find(lower, hint, 1, true) then
					Report("suspicious_module", name, false)
					break
				end
			end
		end
	end

	local configs = FILE_FIND("mayrr_cfg/*", "DATA")
	if configs and #configs > 0 then
		Report("config", "mayrr_cfg", true)
	end

	-- Dobroware ships its own UI asset tree; it is not used by the base game.
	local cheatAssets = FILE_FIND("materials/dbg_mh/*", "GAME")
	if cheatAssets and #cheatAssets > 0 then
		Report("cheat_assets", "materials/dbg_mh", true)
	end

	-- Leftovers the old DOG anticheat checked for. Paths use the real search
	-- roots; DOG's "BASE_PATH" is not a valid GMod path.
	if FILE_EXISTS("hmcd_weaponoffsets.txt", "DATA") then
		Report("cheat_trace", "hmcd_weaponoffsets.txt", true)
	end

	if FILE_EXISTS("_HOMICIDE_FIXGLITCH.dem", "GAME") then
		Report("cheat_trace", "_HOMICIDE_FIXGLITCH.dem", true)
	end

	for _, traceDir in ipairs({ "memoriam", "naebengine" }) do
		if file.IsDir and (file.IsDir(traceDir, "GAME") or file.IsDir(traceDir, "DATA")) then
			Report("cheat_trace", traceDir, true)
		end
	end
end

local function CommandScan()
	local commands = COMMAND_GETTABLE()

	for name in pairs(commands) do
		if EXACT_COMMANDS[name] then
			Report("cheat_command", name, true)
		else
			local lower = string.lower(name)
			for _, hint in ipairs(HINT_COMMANDS) do
				if string.find(lower, hint, 1, true) then
					Report("suspicious_command", name, false)
					break
				end
			end
		end
	end
end

local function HookScan()
	local hooks = HOOK_GETTABLE()

	for _, signature in ipairs(HOOK_SIGNATURES) do
		local event = hooks[signature[1]]
		if istable(event) and event[signature[2]] then
			Report(signature[4] and "suspicious_hook" or "cheat_hook",
				signature[3] .. ":" .. signature[1] .. "/" .. signature[2])
		end
	end
end

local API_BASELINE = {
	netStart = net.Start,
	netReceive = net.Receive,
	runConsole = RunConsoleCommand,
	renderCapture = render.Capture,
	debugTraceback = debug.traceback,
	debugTrace = debug.Trace,
}

do
	local playerMeta = FindMetaTable("Player")
	API_BASELINE.playerConCommand = playerMeta and playerMeta.ConCommand
end

local function ApiScan()
	local changed = {}

	local function check(name, current, baseline)
		if current ~= baseline then
			changed[#changed + 1] = name
		end
	end

	check("net.Start", net.Start, API_BASELINE.netStart)
	check("net.Receive", net.Receive, API_BASELINE.netReceive)
	check("RunConsoleCommand", RunConsoleCommand, API_BASELINE.runConsole)
	check("render.Capture", render.Capture, API_BASELINE.renderCapture)
	check("debug.traceback", debug.traceback, API_BASELINE.debugTraceback)
	check("debug.Trace", debug.Trace, API_BASELINE.debugTrace)

	-- Someone restored or replaced the font watcher: either a cheat undoing it or
	-- an addon wrapping fonts. Low confidence, so this is log-only.
	check("surface.CreateFont", surface.CreateFont, CreateFontWatched)

	local playerMeta = FindMetaTable("Player")
	if playerMeta then
		check("Player.ConCommand", playerMeta.ConCommand, API_BASELINE.playerConCommand)
	end

	if #changed > 0 then
		Report("suspicious_api", table.concat(changed, ","), false)
	end
end
local function LuaScan()
	if didLuaScan then return end
	didLuaScan = true

	local markers = {
		{ "BZKdia", "Kefir" },
		{ "kefir.", "Kefir" },
		{ "kefir.vip", "Kefir" },
		{ "KRATOSWARE", "KratosWare" },
		{ "kratos_menu", "KratosWare" },
		{ "brokencore", "Brokencore" },
		{ "black lives matter", "Brokencore" },
		{ "roc2", "Brokencore" },
		{ "DobroWare", "Dobroware" },
		{ "dwcfg", "Dobroware" },
	}

	for _, path in ipairs(CHEAT_LUA_CANDIDATES) do
		if FILE_EXISTS(path, "GAME") then
			local text = FILE_READ(path, "GAME")
			if text then
				if text:find("mayrr", 1, true) and text:find("service_request", 1, true) then
					Report("cheat_lua", path .. ":mayrr", true)
				end

				if path:find("zbase_crasher", 1, true) and text:find("ZBaseReload", 1, true) then
					Report("cheat_lua", path .. ":ZBaseReload", true)
				end

				for _, marker in ipairs(markers) do
					if text:find(marker[1], 1, true) then
						Report("cheat_lua", path .. ":" .. marker[2], true)
					end
				end
			end
		end
	end
end

local function SendReport()
	if #pending == 0 then return end

	NET_START(NET_REPORT)
		net.WriteTable(pending)
	NET_SEND()

	pending = {}
end

local function Scan()
	ModuleScan()
	FileScan()
	CommandScan()
	HookScan()
	ApiScan()
	ConVarScan()
	LuaScan()
	SendReport()
end

hook.Add("Think", "TurkishAirlinesTURBOSCANNER", function()
	if not Enabled() then return end

	local now = CurTime()
	if now < nextScan then return end
	nextScan = now + SCAN_INTERVAL

	Scan()
end)
