-- turboscanner_selftest
-- Test harness for TurkishAirlinesTURBOSCANNER.
--
-- It contains no cheat code. It plants counterfeit signatures (a table, a
-- concommand name, a hook ID, a font name) and fires synthetic findings, so
-- each detection path can be checked end to end. Nothing here aims, draws ESP,
-- reads game state or sends anything except the scanner's own report message.
--
-- hg_nocheat 1                              scanner must be on to act
-- hg_nocheat_test 1                         allows the commands below
-- turboscanner_test <kind> <detail> go      server half: one synthetic finding
-- turboscanner_mock <case>|all              client half: plant a signature
-- turboscanner_mock stop|start              remove / re-arm the planted signatures
-- turboscanner_panel                        click-through front end
--
-- The client scanner dedupes findings per session, so reconnect before
-- re-running the same case.

local CVAR_TEST = "hg_nocheat_test"

if SERVER then
	if not ConVarExists(CVAR_TEST) then
		CreateConVar(CVAR_TEST, "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
			"Allow turboscanner self-test commands: 0 off, 1 on", 0, 1)
	end

	util.AddNetworkString("turboscanner_selftest_result")
	util.AddNetworkString("turboscanner_selftest_check")

	local function IsAdmin(ply)
		return IsValid(ply) and ply:IsPlayer() and (ply:IsAdmin() or ply:IsSuperAdmin())
	end

	local function LastRow(ply)
		if not sql or not sql.Query or not sql.SQLStr then return nil end

		local row = sql.Query("SELECT kind, detail, action FROM turboscanner_logs WHERE steamid = "
			.. sql.SQLStr(ply:SteamID()) .. " ORDER BY id DESC LIMIT 1;")

		return istable(row) and row[1] or nil
	end

	-- token lets the panel match a reply to the row that asked for it.
	local function SendResult(ply, token, expected, row)
		net.Start("turboscanner_selftest_result")
			net.WriteString(tostring(token or ""))
			net.WriteString(row and tostring(row.kind or "") or "")
			net.WriteString(row and tostring(row.action or "") or "")
			net.WriteString(row and tostring(row.detail or "") or "")
		net.Send(ply)

		if not row then
			print("[turboscanner_selftest] no row recorded")
			return
		end

		print(string.format("[turboscanner_selftest] %s kind=%s detail=%s action=%s",
			tostring(row.kind) == tostring(expected) and "PASS" or "FAIL",
			tostring(row.kind), tostring(row.detail), tostring(row.action)))
	end

	concommand.Add("turboscanner_test", function(ply, _, args)
		if not IsAdmin(ply) then return end

		local cv = GetConVar(CVAR_TEST)
		if not cv or not cv:GetBool() then
			print("[turboscanner_selftest] set hg_nocheat_test 1 first")
			return
		end

		local kind = tostring(args[1] or "")
		if kind == "" or args[3] ~= "go" then
			print("[turboscanner_selftest] usage: turboscanner_test <kind> <detail> go")
			print("  logged only : suspicious_command / suspicious_api")
			print("  countdown   : module / cheat_command / cheat_lua   (30s, cancel with hg_nocheat 0)")
			print("  instant ban : crasher")
			return
		end

		if not GetConVar("hg_nocheat") or not GetConVar("hg_nocheat"):GetBool() then
			print("[turboscanner_selftest] hg_nocheat is off, nothing will be recorded")
			return
		end

		local detail = tostring(args[2] or "")
		hook.Run("HG_NocheatInternal", ply, kind, detail)
		SendResult(ply, args[4] or "0", kind, LastRow(ply))
	end)

	-- A planted client signature is reported by the scanner on its next tick, so
	-- the panel asks again a few seconds later and reads the row back.
	net.Receive("turboscanner_selftest_check", function(_, ply)
		if not IsAdmin(ply) then return end
		local token = net.ReadString()
		local expected = net.ReadString()
		SendResult(ply, token, expected, LastRow(ply))
	end)

	return
end

local cases = {}
local function noop() end

local stopped = false
local REAL_NET_START = net.Start

-- Undo everything the mock planted. This matters because the planted names are
-- real globals/commands/hooks: left in place they would keep looking like cheat
-- traces and could confuse the gamemode.
local function Stop()
	stopped = true

	_G.mayrr = nil
	_G.DW_Init = nil
	_G.DW_SetCursorG = nil
	_G.DW_avaiable_cursor = nil
	_G.hg_test_native = nil

	concommand.Remove("kratos_menu")
	concommand.Remove("selftest_aimbot")

	hook.Remove("HUDPaint", "K.Watermark")

	-- A registered font cannot be removed in GMod. It is inert.
	net.Start = REAL_NET_START

	print("[turboscanner_selftest] stopped: planted globals, commands and hooks removed")
	print("[turboscanner_selftest] a started ban countdown is cancelled with hg_nocheat 0")
end

-- ModuleScan: two matching function names on a table named like the cheat.
function cases.module()
	_G.mayrr = { bax_fn = noop, service_request = noop, engine_isCapture = noop }
end

-- ModuleScan: a known global function from Dobroware.
function cases.globalfn()
	_G.DW_Init = noop
end

-- ModuleScan: the same native pattern under an unknown name.
function cases.native()
	_G.hg_test_native = { bax_fn = noop, tickbase_access = noop }
end

-- CommandScan: exact cheat command (high confidence).
function cases.command()
	concommand.Add("kratos_menu", noop)
end

-- CommandScan: hint command (low confidence).
function cases.hintcmd()
	concommand.Add("selftest_aimbot", noop)
end

-- HookScan: KratosWare hook ID.
function cases.hook()
	hook.Add("HUDPaint", "K.Watermark", noop)
end

-- FontScan: a font name shaped like Kefir's "<random>kefir.font.16".
function cases.font()
	surface.CreateFont("selftest_kefir.font.16", {
		font = "Tahoma",
		size = 16,
		weight = 400,
	})
end

-- ApiScan: wrap net.Start for one scan interval, then restore it.
function cases.api()
	local real = net.Start
	net.Start = function(...) return real(...) end
	timer.Simple(7, function()
		net.Start = real
	end)
end

concommand.Add("turboscanner_mock", function(_, _, args)
	local wanted = args[1] or "all"

	if wanted == "stop" then
		Stop()
		return
	end

	if wanted == "start" then
		stopped = false
		print("[turboscanner_selftest] started")
		return
	end

	if stopped then
		print("[turboscanner_selftest] stopped; run turboscanner_mock start first")
		return
	end

	local cv = GetConVar(CVAR_TEST)
	if not cv or not cv:GetBool() then
		print("[turboscanner_selftest] set hg_nocheat_test 1 first")
		return
	end

	local planted = {}

	for name, fn in pairs(cases) do
		if wanted == "all" or wanted == name then
			fn()
			planted[#planted + 1] = name
		end
	end

	if #planted == 0 then
		print("[turboscanner_selftest] unknown case " .. wanted)
		return
	end

	print("[turboscanner_selftest] planted: " .. table.concat(planted, ", "))
	print("[turboscanner_selftest] wait ~6s, then check admin chat and turboscanner")
end)
