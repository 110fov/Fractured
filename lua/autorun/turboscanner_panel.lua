-- turboscanner_panel
-- Click-through front end for turboscanner_selftest: it runs the same commands
-- the file documents and shows PASS/FAIL inline. No detection logic lives here.

if not CLIENT then return end

local frame
local waiting = {}
local counter = 0

local SERVER_CASES = {
	{ label = "server: low confidence", kind = "suspicious_command", detail = "fake_esp", action = "logged_only" },
	{ label = "server: high confidence", kind = "module", detail = "mayrr", action = "ban_pending" },
	{ label = "server: instant ban", kind = "crasher", detail = "zbase_flood", action = "instant_ban" },
}

local CLIENT_CASES = {
	{ label = "client: mayrr module", case = "module", kind = "module" },
	{ label = "client: DW_Init global", case = "globalfn", kind = "module" },
	{ label = "client: native pattern", case = "native", kind = "native_module" },
	{ label = "client: kratos_menu cmd", case = "command", kind = "cheat_command" },
	{ label = "client: hint command", case = "hintcmd", kind = "suspicious_command" },
	{ label = "client: Kratos hook", case = "hook", kind = "cheat_hook" },
	{ label = "client: kefir font", case = "font", kind = "cheat_font" },
	{ label = "client: net.Start tamper", case = "api", kind = "suspicious_api" },
}

local function NextToken()
	counter = counter + 1
	return tostring(SysTime()) .. ":" .. counter
end

local function Run(row)
	local test = row.test
	local token = NextToken()

	waiting[token] = {
		row = row,
		kind = test.kind,
		action = test.action,
	}

	if test.case then
		RunConsoleCommand("turboscanner_mock", test.case)
	else
		RunConsoleCommand("turboscanner_test", test.kind, test.detail, "go", token)
	end

	row:SetColumnText(3, "waiting...")

	-- The client scanner reports on its next tick; ask again after that. The
	-- server cases reply on their own, so this fires only once per token.
	timer.Simple(test.case and 8 or 1, function()
		if not waiting[token] then return end
		net.Start("turboscanner_selftest_check")
			net.WriteString(token)
			net.WriteString(test.kind)
		net.SendToServer()
	end)
end

net.Receive("turboscanner_selftest_result", function()
	local token = net.ReadString()
	local kind = net.ReadString()
	local action = net.ReadString()
	net.ReadString() -- detail, unused here

	local entry = waiting[token]
	if not entry then return end
	waiting[token] = nil

	local row = entry.row
	if not IsValid(row) then return end

	local ok = kind == entry.kind and (not entry.action or action == entry.action)
	row:SetColumnText(2, kind == "" and "no row" or kind)
	row:SetColumnText(3, (ok and "PASS " or "FAIL ") .. (action == "" and "" or action))
end)

local function Open()
	if IsValid(frame) then frame:Remove() return end

	local ply = LocalPlayer()
	if not (ply:IsAdmin() or ply:IsSuperAdmin()) then
		chat.AddText(Color(255, 80, 80), "[turboscanner] admins only")
		return
	end

	frame = vgui.Create("DFrame")
	frame:SetSize(780, 520)
	frame:Center()
	frame:SetTitle("TurkishAirlinesTURBOSCANNER - self test")
	frame:MakePopup()

	local list = vgui.Create("DListView", frame)
	list:Dock(FILL)
	list:DockMargin(0, 24, 0, 56)
	list:AddColumn("Test"):SetWidth(260)
	list:AddColumn("Recorded"):SetWidth(220)
	list:AddColumn("Result"):SetWidth(240)

	local entries = {}
	for _, test in ipairs(SERVER_CASES) do entries[#entries + 1] = test end
	for _, test in ipairs(CLIENT_CASES) do entries[#entries + 1] = test end

	for _, test in ipairs(entries) do
		local row = list:AddLine(test.label, test.action or test.kind, "not run")
		row.test = test
	end

	list.OnRowDoubleClick = function(_, row)
		if row.test then Run(row) end
	end

	local bar = vgui.Create("DPanel", frame)
	bar:Dock(BOTTOM)
	bar:SetHeight(56)

	local run = vgui.Create("DButton", bar)
	run:Dock(LEFT)
	run:DockMargin(0, 0, 4, 0)
	run:SetWidth(150)
	run:SetText("Run selected")
	run.DoClick = function()
		local index = list:GetSelectedLine()
		local row = index and list:GetLine(index)
		if row and row.test then Run(row) end
	end

	local stop = vgui.Create("DButton", bar)
	stop:Dock(LEFT)
	stop:DockMargin(0, 0, 4, 0)
	stop:SetWidth(150)
	stop:SetText("Stop / clean up")
	stop.DoClick = function()
		RunConsoleCommand("turboscanner_mock", "stop")
		waiting = {}

		for _, row in ipairs(list:GetRows()) do
			row:SetColumnText(2, "")
			row:SetColumnText(3, "stopped")
		end
	end

	local hint = vgui.Create("DLabel", bar)
	hint:Dock(FILL)
	hint:DockMargin(8, 6, 0, 0)
	hint:SetText("hg_nocheat 1 and hg_nocheat_test 1 required. Double-click a row. "
		.. "Reconnect to re-run a client case (findings dedupe per session).")
	hint:SetWrap(true)
	hint:SetTextColor(Color(180, 180, 180))
end

concommand.Add("turboscanner_panel", Open)
