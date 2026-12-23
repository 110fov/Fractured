-- ============================================================================
-- F6 admin panel sub-windows, in the panel's own Skeet style
-- (SkeetForm / SkeetGroupBox / SkeetButton / SkeetEntry from cl_zc_abusepanel):
--   * Kick...  - reason, then kick (server checks access again)
--   * Ban...   - reason + length (1 h .. permanent), confirm click, then ban
--                (ulx ban list when ULib is installed, banid otherwise)
--   * Player stats... - every player's XP / level / Fracture$ / karma / kills /
--                deaths / best streak, online and offline, searchable and
--                editable. Uses the existing XP admin net messages (sv_xp.lua);
--                rows arrive through the HG_XPAdminRows hook.
--   * Mode queue... - the ZCity gamemode queue: reorder, remove, add modes,
--                save. Uses ZCity's own queue net messages; the list itself is
--                kept up to date by cl_modeselect_menu.lua in zb.RoundList.
-- ============================================================================

ZC_AbuseSub = ZC_AbuseSub or {}
local Sub = ZC_AbuseSub

local ACCENT = Color(154, 197, 39)
local TEXT = Color(203, 203, 203)
local DIM = Color(150, 150, 150)

local function Send(group, action, target, arg)
	if ZC_AbuseSend then ZC_AbuseSend(group, action, target, arg) end
end

-- open sub-windows, so new ones stack instead of covering each other
local openWins = {}

-- Place a sub-window beside the main F6 panel (right side first, then left),
-- never on top of it; several open ones step down the side.
local function PlaceBeside(f)
	local w, h = f:GetSize()
	local main = ZC_AbuseMainPanel and ZC_AbuseMainPanel()
	if not IsValid(main) then f:Center() return end

	local n = 0
	for i = #openWins, 1, -1 do
		if IsValid(openWins[i]) and openWins[i] ~= f then n = n + 1 else table.remove(openWins, i) end
	end
	openWins[#openWins + 1] = f

	local mx, my = main:GetPos()
	local mw = main:GetWide()
	local x
	if mx + mw + 8 + w <= ScrW() then
		x = mx + mw + 8
	elseif mx - 8 - w >= 0 then
		x = mx - 8 - w
	else
		x = ScrW() - w - 8 -- no room on either side: hug the right edge
	end
	local y = math.Clamp(my + n * 28, 0, math.max(ScrH() - h, 0))
	f:SetPos(x, y)
end

local function Window(title, w, h)
	local f = vgui.Create("SkeetForm")
	f.Title = title
	f:SetSize(w, math.min(h, ScrH() - 40))
	PlaceBeside(f)
	f:FracPopup() -- keyboard stays with the game unless a text box is focused
	f.OnKeyCodePressed = function(s, key) if key == KEY_ESCAPE then s:Remove() end end
	return f
end

local function Btn(parent, label, onPress)
	local b = parent:Add("SkeetButton")
	b.Label = label
	b.OnPress = onPress
	return b
end

local function Label(parent, text, col)
	local l = parent:Add("DLabel")
	l:Dock(TOP)
	l:SetFont("skeet_text")
	l:SetTall(18)
	l:SetText(text)
	l:SetTextColor(col or TEXT)
	return l
end

local function Scroll(parent)
	local s = parent:Add("DScrollPanel")
	s:Dock(FILL)
	s:DockMargin(0, 4, 0, 0)
	local bar = s:GetVBar()
	bar:SetWide(6)
	bar:SetHideButtons(true)
	bar.Paint = function(_, w, h) surface.SetDrawColor(25, 25, 25) surface.DrawRect(0, 0, w, h) end
	bar.btnGrip.Paint = function(_, w, h)
		surface.SetDrawColor(60, 60, 60) surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(0, 0, 0) surface.DrawOutlinedRect(0, 0, w, h, 1)
	end
	return s
end

local function Row(parent, h)
	local r = parent:Add("DPanel")
	r:Dock(TOP)
	r:DockMargin(0, 4, 0, 0)
	r:SetTall(h or 22)
	r.Paint = nil
	return r
end

-- ----------------------------------------------------------------------------
-- kick
-- ----------------------------------------------------------------------------
function Sub.Kick(target)
	if not IsValid(target) then return end
	local f = Window("kick", 340, 150)
	local box = f:Add("SkeetGroupBox")
	box.Title = "Kick " .. target:Nick()
	box:Dock(FILL)

	local reason = box:Add("SkeetEntry")
	reason:Dock(TOP)
	reason:DockMargin(0, 6, 0, 0)
	reason.Hint = "reason (shown to them)"
	reason:RequestFocus()

	local row = Row(box, 22)
	local cancel = Btn(row, "Cancel", function() f:Remove() end)
	cancel:Dock(RIGHT) cancel:SetWide(80)
	local go = Btn(row, "Kick", function()
		if IsValid(target) then Send("target", "kick", target, reason:GetText()) end
		f:Remove()
	end)
	go:Dock(RIGHT) go:SetWide(80) go:DockMargin(0, 0, 4, 0)
	go.Highlight = true
	reason.OnEnter = function() go:DoClick() end
end

-- ----------------------------------------------------------------------------
-- ban
-- ----------------------------------------------------------------------------
local LENGTHS = {
	{"1 hour", 60}, {"1 day", 1440}, {"1 week", 10080}, {"30 days", 43200}, {"Permanent", 0},
}

function Sub.Ban(target)
	if not IsValid(target) then return end
	local name, sid = target:Nick(), target:SteamID()
	local f = Window("ban", 380, 230)
	local box = f:Add("SkeetGroupBox")
	box.Title = "Ban " .. name
	box:Dock(FILL)
	Label(box, sid, DIM):DockMargin(0, 4, 0, 0)

	local reason = box:Add("SkeetEntry")
	reason:Dock(TOP)
	reason:DockMargin(0, 4, 0, 0)
	reason.Hint = "reason (shown to them)"
	reason:RequestFocus()

	local pick = 1440
	local lenRow = Row(box, 22)
	local lenButtons = {}
	for i, def in ipairs(LENGTHS) do
		local b = Btn(lenRow, def[1], function() pick = def[2] end)
		b.Think = function(s) s.Highlight = pick == def[2] end
		lenButtons[i] = b
	end
	lenRow.PerformLayout = function(_, w)
		local bw = (w - 4 * (#lenButtons - 1)) / #lenButtons
		for i, b in ipairs(lenButtons) do
			b:SetPos(math.floor((i - 1) * (bw + 4)), 0)
			b:SetSize(math.floor(bw), 22)
		end
	end

	local warn = Label(box, "", DIM)
	warn:DockMargin(0, 6, 0, 0)

	local row = Row(box, 22)
	local cancel = Btn(row, "Cancel", function() f:Remove() end)
	cancel:Dock(RIGHT) cancel:SetWide(80)
	local armedAt = 0
	local go = Btn(row, "Ban", function(s)
		-- two clicks: the first arms it, the second (within 3 s) bans
		if RealTime() - armedAt > 3 then
			armedAt = RealTime()
			s.Label = "Confirm ban"
			warn:SetText("click again to ban " .. name .. (pick == 0 and " permanently" or ""))
			warn:SetTextColor(Color(220, 120, 90))
			return
		end
		if IsValid(target) then Send("target", "ban", target, pick .. "|" .. reason:GetText()) end
		f:Remove()
	end)
	go:Dock(RIGHT) go:SetWide(100) go:DockMargin(0, 0, 4, 0)
	go.Highlight = true
	go.Think = function(s)
		if armedAt > 0 and RealTime() - armedAt > 3 then
			armedAt = 0
			s.Label = "Ban"
			warn:SetText("")
		end
	end
end

-- ----------------------------------------------------------------------------
-- player stats (view / edit, online + offline)
-- ----------------------------------------------------------------------------
local statsWin

local FIELDS = {
	{"Karma", "karma"}, {"Level", "level"}, {"Total XP", "xp"}, {"Fracture$", "fracture"},
	{"Kills", "kills"}, {"Deaths", "deaths"}, {"Best streak", "beststreak"},
}

local function LevelOf(xp)
	if XP and XP.LevelForXP then return (XP.LevelForXP(tonumber(xp) or 0)) end
	return "?"
end

local achWin
local OpenAchievements

function Sub.Stats()
	if IsValid(statsWin) then statsWin:Remove() end
	local f = Window("stats", 760, 540)
	statsWin = f

	local left = f:Add("SkeetGroupBox")
	left.Title = "Players"
	left:Dock(LEFT)
	left:SetWide(330)
	left:DockMargin(0, 0, 8, 0)

	local search = left:Add("SkeetEntry")
	search:Dock(TOP)
	search:DockMargin(0, 6, 0, 0)
	search.Hint = "search name or SteamID64"

	local refresh = Btn(left, "Refresh", function()
		net.Start("HG_XPAdminRequest")
		net.SendToServer()
	end)
	refresh:Dock(BOTTOM)
	refresh:DockMargin(0, 4, 0, 0)

	local list = Scroll(left)

	local right = f:Add("SkeetGroupBox")
	right.Title = "Record"
	right:Dock(FILL)

	local rows, selected, entries = {}, nil, {}
	local info = Label(right, "pick a player on the left", DIM)
	info:DockMargin(0, 6, 0, 0)
	local info2 = Label(right, "", DIM)
	Label(right, "Level sets total XP to that level's threshold.", DIM):DockMargin(0, 2, 0, 4)

	for _, def in ipairs(FIELDS) do
		local r = Row(right, 22)
		local l = r:Add("DLabel")
		l:Dock(LEFT) l:SetWide(90) l:SetFont("skeet_text") l:SetText(def[1]) l:SetTextColor(TEXT)
		local e = r:Add("SkeetEntry")
		e:Dock(FILL)
		e:SetNumeric(false)
		entries[def[2]] = e
	end

	local status = Label(right, "", DIM)
	status:DockMargin(0, 6, 0, 0)

	local save = Btn(right, "Save record", function()
		if not selected then return end
		local data = { name = selected.name }
		for key, e in pairs(entries) do
			local t = string.Trim(e:GetText())
			-- a blank field is left out, so it never overwrites the value with 0
			if t ~= "" then data[key] = t end
		end
		net.Start("HG_XPAdminSave")
			net.WriteString(selected.steamid)
			net.WriteTable(data)
		net.SendToServer()
		status:SetText("saving...")
		status:SetTextColor(DIM)
	end)
	save:Dock(TOP)
	save:DockMargin(0, 8, 0, 0)
	save.Highlight = true
	save.Think = function(s) s.ButtonEnabled = selected ~= nil end

	local achBtn = Btn(right, "Achievements...", function()
		if not selected then return end
		OpenAchievements(selected)
	end)
	achBtn:Dock(TOP)
	achBtn:DockMargin(0, 6, 0, 0)
	achBtn.Think = function(s) s.ButtonEnabled = selected ~= nil end

	local function Show(row)
		selected = row
		info:SetText(row and row.name or "pick a player on the left")
		info:SetTextColor(row and ACCENT or DIM)
		info2:SetText(row and (row.steamid .. (row.active and "  |  online" or "  |  offline")) or "")
		for _, def in ipairs(FIELDS) do
			local v = row and (def[2] == "level" and LevelOf(row.xp) or row[def[2]])
			if def[2] == "karma" and v ~= nil then v = math.Round(tonumber(v) or 0) end
			entries[def[2]]:SetText(v ~= nil and tostring(v) or "")
		end
		status:SetText("")
	end

	local function Rebuild()
		list:Clear()
		local needle = string.lower(search:GetText())
		for _, row in ipairs(rows) do
			local name, sid = tostring(row.name or "?"), tostring(row.steamid or "")
			if needle == "" or string.find(string.lower(name), needle, 1, true) or string.find(sid, needle, 1, true) then
				local b = list:Add("SkeetButton")
				b:Dock(TOP)
				b:DockMargin(0, 0, 4, 3)
				b.Label = name .. "   lv " .. tostring(LevelOf(row.xp)) .. (row.active and "" or "   (offline)")
				b.Think = function(s) s.Highlight = selected and selected.steamid == row.steamid end
				b.OnPress = function() Show(row) end
			end
		end
	end
	search.OnValueChange = Rebuild
	search:SetUpdateOnType(true)

	f.SetRows = function(_, newRows)
		rows = newRows or {}
		Rebuild()
		if selected then
			for _, row in ipairs(rows) do
				if row.steamid == selected.steamid then Show(row) return end
			end
			Show(nil)
		end
	end
	f.SetKarma = function(_, byID)
		for _, row in ipairs(rows) do
			local v = byID[tostring(row.steamid)]
			if v ~= nil then
				row.karma = v
				if selected == row and entries.karma:GetText() == "" then
					entries.karma:SetText(tostring(math.Round(tonumber(v) or 0)))
				end
			end
		end
	end
	f.Saved = function(_, ok, msg)
		status:SetText(msg or "")
		status:SetTextColor(ok and ACCENT or Color(220, 100, 90))
		if ok then refresh:DoClick() end
	end

	if XP and XP.AdminRows then f:SetRows(XP.AdminRows) end
	net.Start("HG_XPAdminRequest")
	net.SendToServer()
end

hook.Add("HG_XPAdminRows", "ZC_AbuseStats", function(rows)
	if IsValid(statsWin) then statsWin:SetRows(rows) end
end)
hook.Add("HG_XPAdminKarma", "ZC_AbuseStats", function(byID)
	if IsValid(statsWin) then statsWin:SetKarma(byID) end
end)
hook.Add("HG_XPAdminSaved", "ZC_AbuseStats", function(ok, msg)
	if IsValid(statsWin) then statsWin:Saved(ok, msg) end
end)

-- ----------------------------------------------------------------------------
-- player stats -> achievements (toggle completed / removed per achievement)
-- ----------------------------------------------------------------------------
OpenAchievements = function(row)
	if not row then return end
	if IsValid(achWin) then achWin:Remove() end

	local f = Window("achievements", 480, 500)
	achWin = f
	f.steamid = tostring(row.steamid or "")

	local box = f:Add("SkeetGroupBox")
	box.Title = "Achievements - " .. tostring(row.name or row.steamid)
	box:Dock(FILL)

	local sub = Label(box, f.steamid .. (row.active and "  |  online" or "  |  offline"), DIM)
	sub:DockMargin(0, 4, 0, 2)

	local status = Label(box, "loading...", DIM)
	local list

	local defsByKey, values, desired = {}, {}, {}
	local buttons = {}
	local save

	local function origDone(def)
		local v = values[def.key]
		return v ~= nil and v >= (tonumber(def.needed_value) or 1)
	end

	local function labelFor(def)
		local done = desired[def.key]
		if done == nil then done = origDone(def) end
		local text = (done and "[x] " or "[ ] ") .. tostring(def.name or def.key)
		local desc = tostring(def.description or "")
		if desc ~= "" then text = text .. "  -  " .. desc end
		if #text > 112 then text = text:sub(1, 109) .. "..." end
		return text
	end

	local function refreshButtons()
		for key, b in pairs(buttons) do
			local def = defsByKey[key]
			if def and IsValid(b) then b.Label = labelFor(def) end
		end
	end

	f.SetData = function(_, payload)
		defsByKey, values, desired = {}, {}, {}
		for _, def in ipairs(payload.defs or {}) do
			if isstring(def.key) and def.key ~= "" then defsByKey[def.key] = def end
		end
		for key, val in pairs(payload.values or {}) do
			local n = tonumber(val)
			if n then values[tostring(key)] = n end
		end

		list:Clear()
		buttons = {}

		local keys = {}
		for key in pairs(defsByKey) do keys[#keys + 1] = key end
		table.sort(keys, function(a, b)
			local da, db = defsByKey[a], defsByKey[b]
			local ga = (da.group or "GENERAL") == "GENERAL" and 0 or 1
			local gb = (db.group or "GENERAL") == "GENERAL" and 0 or 1
			if ga ~= gb then return ga < gb end
			return string.lower(tostring(da.name or a)) < string.lower(tostring(db.name or b))
		end)

		for _, key in ipairs(keys) do
			local k = key
			local def = defsByKey[k]
			local b = list:Add("SkeetButton")
			b:Dock(TOP)
			b:DockMargin(0, 0, 4, 3)
			b.Label = labelFor(def)
			b.OnPress = function(s)
				local done = desired[k]
				if done == nil then done = origDone(def) end
				desired[k] = not done
				s.Label = labelFor(def)
				status:SetText("")
			end
			buttons[k] = b
		end

		status:SetText(#keys .. " achievements")
		status:SetTextColor(DIM)
		if IsValid(save) then save.ButtonEnabled = #keys > 0 end
	end

	save = Btn(box, "Save achievements", function()
		local changes, count = {}, 0
		for key, want in pairs(desired) do
			local def = defsByKey[key]
			if def and want ~= origDone(def) then
				changes[key] = want
				count = count + 1
			end
		end
		if count == 0 then
			status:SetText("no changes")
			status:SetTextColor(DIM)
			return
		end

		net.Start("HG_AchAdminSave")
			net.WriteString(f.steamid)
			net.WriteTable(changes)
		net.SendToServer()
		f.pendingChanges = changes
		status:SetText("saving...")
		status:SetTextColor(DIM)
	end)
	save:Dock(TOP)
	save:DockMargin(0, 6, 0, 0)
	save.Highlight = true
	save.ButtonEnabled = false
	list = Scroll(box)

	f.OnResult = function(_, ok, msg)
		status:SetText(msg or (ok and "saved" or "failed"))
		status:SetTextColor(ok and ACCENT or Color(220, 100, 90))
		if ok then
			for key, want in pairs(f.pendingChanges or {}) do
				local def = defsByKey[key]
				if def then
					if want then values[key] = tonumber(def.needed_value) or 1
					else values[key] = nil end
				end
			end
			desired = {}
			f.pendingChanges = nil
			refreshButtons()
		end
	end

	net.Start("HG_AchAdminRequest")
		net.WriteString(f.steamid)
	net.SendToServer()
end

net.Receive("HG_AchAdminData", function()
	local sid = net.ReadString()
	local payload = util.JSONToTable(net.ReadString() or "")
	if not istable(payload) then payload = {} end
	if IsValid(achWin) and achWin.steamid == sid and achWin.SetData then
		achWin:SetData(payload)
	end
end)

net.Receive("HG_AchAdminResult", function()
	local ok = net.ReadBool()
	local msg = net.ReadString()
	if IsValid(achWin) and achWin.OnResult then
		achWin:OnResult(ok, msg)
	end
end)

-- ----------------------------------------------------------------------------
-- Fractured test / debug console commands. Server commands are not visible
-- to the client, so the list is kept here (every test/debug concommand in
-- the Fractured lua at the time of writing). Left click runs it (no
-- arguments), right click copies it so you can add arguments in the console.
-- ----------------------------------------------------------------------------
<<<<<<< Updated upstream
local COMMANDS = {
	"armartery_test", "bandage_wrap_test", "bhop_test", "bloodvomit_test", "brawl_debug_gear", "brawl_debug_respawn",
	"burnfake_test", "burnmark_test", "conv_menu_test", "crash_debug", "crash_debug_stop", "curbstomp_test",
	"defense_test_boss_banner", "disarm_test", "dislocation_minigame_test", "dropkick_selftest", "electrocute_test",
	"face_pain_test", "face_wince_test", "fall_scream_test", "faultywiring_test", "implode_test", "female_burn_test", "fibular_test",
	"frac_intro_test", "headgib_sound_test", "headimpact_test", "hg_artery_decals_debug",
	"hg_burn_heal", "hg_burn_heat", "hg_burn_set", "choke_test", "hg_cleanup_corpses",
	"hg_cleanup_status", "hg_deadrealm_debug", "hg_dynamic_fabric_debug", "hg_evaluate_test", "hg_fixdislocation",
	"hg_getup_test", "hg_ladder_debug", "hg_lang_test", "hg_organism_clear", 
	"hg_roundend_skip_status", "hg_stuckmelee_info", "hg_stuckmelee_pull", "hg_stuckmelee_test",
	"hg_test_hints", 
	"hg_xp_give", "hg_xp_reset", "hg_xp_setxp", "hg_xp_stats", "hitman_targets_test",
	"hns_status", "jaw_chat_test", "jaw_test", "loadout_random_test", "male_burn_test", "mcity_motd_test",
	"melee_clash_test", "menu_transition_test", "mouth_test", "neck_overlay_debug", "neckslash_status",
	"neckslash_test", "nosebleed_test", "overdose_test", "poop_equip_test", "prosthetic_test", "screendamage_test",
	"seenoevil_test", "selftest_aimbot", "strange_debug_drag", "strange_debug_drag_here", "strange_debug_drag_kill",
	"strange_debug_drag_stop", "strange_debug_drag_to", "strange_debug_pin", "strange_debug_pin_kill", "teeth_test",
	"testpart", "turboscanner_test", "wos_dynabase_debug_reloadfixedmodels", "zc_vault_test", "zcblood_debug",
=======
local COMMAND_GROUPS = {
	{"Wounds and blood", {"abl_wound_test", "armartery_test", "bandage_wrap_test", "bloodvomit_test", "choke_test", "hg_bloodmist_test", "hg_artery_decals_debug", "neck_overlay_debug", "neckslash_status", "neckslash_test", "nosebleed_test", "overdose_test", "screendamage_test", "zcblood_debug", "glassshards_test"}},
	{"Head and face", {"face_pain_test", "face_wince_test", "headgib_sound_test", "headimpact_test", "headpour_test", "jaw_chat_test", "jaw_test", "jawbreak_test", "mouth_test", "teeth_test"}},
	{"Limbs and bones", {"dislocation_minigame_test", "fibular_test", "hg_fixdislocation", "prosthetic_test"}},
	{"Fire, cold and shock", {"burnfake_test", "burnmark_test", "electrocute_test", "faultywiring_test", "female_burn_test", "male_burn_test", "hg_burn_heal", "hg_burn_heat", "hg_burn_set", "temperature_fx_test"}},
	{"Falling and getting up", {"dropkick_selftest", "fall_scream_test", "hg_fall_test", "hg_getup_test", "hg_motor_test", "hg_posture_test", "hg_seizure_test", "hg_stumble_test", "hg_trip_test", "implode_test"}},
	{"Fighting and weapons", {"curbstomp_test", "disarm_test", "hg_stuckmelee_info", "hg_stuckmelee_pull", "hg_stuckmelee_test", "melee_clash_test", "selftest_aimbot"}},
	{"Rounds and modes", {"brawl_debug_gear", "brawl_debug_respawn", "defense_test_boss_banner", "frac_intro_test", "hg_deadrealm_debug", "hg_evaluate_test", "hg_roundend_skip_status", "hitman_targets_test", "hns_banner_test", "hns_cine_test", "hns_music_test", "hns_popup_test", "hns_pursuit_test", "hns_status", "seenoevil_test"}},
	{"Strange mode", {"strange_debug_drag", "strange_debug_drag_here", "strange_debug_drag_kill", "strange_debug_drag_stop", "strange_debug_drag_to", "strange_debug_pin", "strange_debug_pin_kill"}},
	{"XP and menus", {"conv_menu_test", "hg_lang_test", "hg_test_hints", "hg_xp_give", "hg_xp_reset", "hg_xp_setxp", "hg_xp_stats", "loadout_random_test", "mcity_motd_test", "menu_transition_test", "poop_equip_test", "unlock_test"}},
	{"World and clean-up", {"abl_debug_help", "crash_debug", "crash_debug_stop", "hg_cleanup_corpses", "hg_cleanup_status", "hg_corpse_acc_debug", "hg_dynamic_fabric_debug", "hg_ladder_debug", "hg_organism_clear", "testpart", "turboscanner_test", "wos_dynabase_debug_reloadfixedmodels", "zc_vault_test"}},
>>>>>>> Stashed changes
}
Sub.CommandGroups = COMMAND_GROUPS -- the main panel lists them too

local COMMANDS = {}
for _, group in ipairs(COMMAND_GROUPS) do
	for _, cmd in ipairs(group[2]) do COMMANDS[#COMMANDS + 1] = cmd end
end
table.sort(COMMANDS)
local cmdWin
function Sub.Commands()
	if IsValid(cmdWin) then cmdWin:Remove() end
	local f = Window("commands", 340, 560)
	cmdWin = f

	local box = f:Add("SkeetGroupBox")
	box.Title = "Fractured test commands (" .. #COMMANDS .. ")"
	box:Dock(FILL)

	Label(box, "LMB: run   RMB: copy (add arguments in console)", DIM):DockMargin(0, 6, 0, 0)

	local search = box:Add("SkeetEntry")
	search:Dock(TOP)
	search:DockMargin(0, 4, 0, 0)
	search.Hint = "search"

	local status = Label(box, "", DIM)
	local list = Scroll(box)

	local function Rebuild()
		list:Clear()
		local needle = string.lower(string.Trim(search:GetText()))
		for _, cmd in ipairs(COMMANDS) do
			if needle == "" or string.find(cmd, needle, 1, true) then
				local b = list:Add("SkeetButton")
				b:Dock(TOP)
				b:DockMargin(0, 0, 4, 3)
				b.Label = cmd
				b.OnPress = function()
					RunConsoleCommand(cmd)
					status:SetText("ran: " .. cmd)
					status:SetTextColor(ACCENT)
				end
				b.DoRightClick = function()
					SetClipboardText(cmd)
					status:SetText("copied: " .. cmd)
					status:SetTextColor(DIM)
				end
			end
		end
	end
	search.OnValueChange = Rebuild
	search:SetUpdateOnType(true)
	Rebuild()
end

-- ----------------------------------------------------------------------------
-- gamemode queue
-- ----------------------------------------------------------------------------
local queueWin

local function ModeName(key)
	for _, m in ipairs(zb and zb.availableModes or {}) do
		if m.key == key then return m.name end
	end
	return key
end

local function Signature(list)
	return table.concat(list or {}, ",")
end

function Sub.Queue()
	if IsValid(queueWin) then queueWin:Remove() end
	local f = Window("queue", 640, 560)
	queueWin = f

	local work, dirty, lastSig = {}, false, nil

	local left = f:Add("SkeetGroupBox")
	left.Title = "Queue (top plays next)"
	left:Dock(LEFT)
	left:SetWide(330)
	left:DockMargin(0, 0, 8, 0)

	local status = Label(left, "", DIM)
	status:DockMargin(0, 6, 0, 0)

	local bottom = Row(left, 22)
	bottom:Dock(BOTTOM)
	local qlist = Scroll(left)

	local right = f:Add("SkeetGroupBox")
	right.Title = "Add a mode"
	right:Dock(FILL)
	local mlist = Scroll(right)

	local Rebuild
	local function Changed()
		dirty = true
		Rebuild()
	end

	Rebuild = function()
		qlist:Clear()
		for i, key in ipairs(work) do
			local r = qlist:Add("DPanel")
			r:Dock(TOP)
			r:DockMargin(0, 0, 4, 3)
			r:SetTall(22)
			r.Paint = nil
			local del = Btn(r, "x", function() table.remove(work, i) Changed() end)
			del:Dock(RIGHT) del:SetWide(24)
			local down = Btn(r, "v", function()
				if i < #work then work[i], work[i + 1] = work[i + 1], work[i] Changed() end
			end)
			down:Dock(RIGHT) down:SetWide(24) down:DockMargin(0, 0, 2, 0)
			local up = Btn(r, "^", function()
				if i > 1 then work[i], work[i - 1] = work[i - 1], work[i] Changed() end
			end)
			up:Dock(RIGHT) up:SetWide(24) up:DockMargin(0, 0, 2, 0)
			local name = Btn(r, i .. ". " .. ModeName(key) .. (i == 1 and "   (next)" or ""), nil)
			name:Dock(FILL) name:DockMargin(0, 0, 4, 0)
			name.Highlight = i == 1
		end

		local force = zb and zb.forcemode
		status:SetText((dirty and "unsaved changes   " or "") .. ((force and force ~= "" and force ~= "random") and ("force mode: " .. force) or ""))
		status:SetTextColor(dirty and Color(220, 170, 90) or DIM)
	end

	local function RebuildModes()
		mlist:Clear()
		local modes = table.Copy(zb and zb.availableModes or {})
		table.sort(modes, function(a, b) return tostring(a.name):lower() < tostring(b.name):lower() end)
		for _, m in ipairs(modes) do
			local b = mlist:Add("SkeetButton")
			b:Dock(TOP)
			b:DockMargin(0, 0, 4, 3)
			b.Label = m.name .. (m.canlaunch == 0 and "   (can't launch here)" or "")
			b.ButtonEnabled = m.canlaunch ~= 0
			b.OnPress = function()
				if table.HasValue(work, m.key) then return end -- the queue holds each mode once
				work[#work + 1] = m.key
				Changed()
			end
		end
	end

	local function Pull()
		work = table.Copy(zb and zb.RoundList or {})
		dirty = false
		lastSig = Signature(zb and zb.RoundList)
		Rebuild()
	end

	local saveB = Btn(bottom, "Save", function()
		net.Start("ZB_UpdateRoundList")
			net.WriteTable(table.Copy(work))
			net.WriteBool(false)
		net.SendToServer()
		dirty = false
		timer.Simple(0.3, function()
			net.Start("ZB_RequestRoundList")
			net.SendToServer()
		end)
		Rebuild()
	end)
	local revertB = Btn(bottom, "Revert", Pull)
	local rerollB = Btn(bottom, "Reroll", function()
		Send("round", "rerollqueue")
		dirty = false
	end)
	local clearB = Btn(bottom, "Clear", function() work = {} Changed() end)
	saveB.Highlight = true
	local bb = {saveB, revertB, rerollB, clearB}
	bottom.PerformLayout = function(_, w)
		local bw = (w - 4 * (#bb - 1)) / #bb
		for i, b in ipairs(bb) do
			b:SetPos(math.floor((i - 1) * (bw + 4)), 0)
			b:SetSize(math.floor(bw), 22)
		end
	end

	-- cl_modeselect_menu.lua keeps zb.RoundList / zb.availableModes current;
	-- pick up server changes when there's nothing unsaved here
	local modesSig
	f.Think = function()
		local sig = Signature(zb and zb.RoundList)
		if sig ~= lastSig and not dirty then Pull() end
		local ms = #(zb and zb.availableModes or {})
		if ms ~= modesSig then modesSig = ms RebuildModes() end
	end

	Pull()
	net.Start("ZB_RequestRoundList")
	net.SendToServer()
end
