-- Settings > Keybinds (also its own entry in the pause menu).
--
-- Lua may not change the game's own binds, so the keys picked here are kept in
-- data/fractured_binds.json and watched by this file. A key picked here no longer does
-- what the game had it bound to.

local FILE = "fractured_binds.json"
local binds = {} -- [command] = key code
do
	local saved = util.JSONToTable(file.Read(FILE, "DATA") or "") or {}
	for cmd, key in pairs(saved) do if isstring(cmd) and isnumber(key) then binds[cmd] = key end end
	-- the kick was listed under its old command at first
	if binds.mightyfootengaged then
		binds.hg_kick = binds.hg_kick or binds.mightyfootengaged
		binds.mightyfootengaged = nil
	end
end

-- { command, name, what it does }
local LIST = {
	{ "Body", {
		{ "fake", "Fall down / get up", "Drops you to the floor as a ragdoll. Press it again to stand up." },
		{ "hg_kick", "Kick", "A kick with your foot. Hold it to charge a side kick, with A or D held a spinning hook kick. Crouched it sweeps the legs." },
		{ "hg_left", "Grab with the left hand", "Takes hold of what you look at with your left hand. Press again to let go." },
		{ "+alt2", "Lean left", "Hold it to look round a corner." },
		{ "+alt1", "Lean right", "Hold it to look round a corner." },
		{ "+altlook", "Look around", "Hold it: head and upper body turn while you keep walking the way you were." },
		{ "+hg_zoom", "Focus your eyes", "Hold it to look closer without a scope." },
		{ "+hmcd_holdbreath", "Hold your breath", "Steadies your aim and keeps you quiet. Needs almost full stamina." },
	} },
	{ "Weapons", {
		{ "hg_inspect", "Inspect weapon", "Turns the weapon in your hands. Every melee weapon has its own way." },
		{ "drop", "Drop weapon", "Drops what you are holding." },
		{ "hg_change_posture", "Change gun posture", "Hipfire, left shoulder, high ready, low ready and so on." },
		{ "hg_unload_ammo", "Unload gun", "Takes the ammunition out of the gun." },
		{ "hg_ammomenu", "Ammunition", "Shows the ammunition you carry." },
		{ "hmcd_togglelaser", "Laser on / off", "Only if there is one under the barrel." },
		{ "hg_place_bipod", "Use bipod", "Rests the gun on what is in front of you." },
	} },
	{ "People", {
		{ "hg_evaluate", "Check on somebody", "Look at a person and find out how badly they are hurt." },
		{ "surrender_toggle", "Surrender", "Hands up. Press again to take them down." },
		{ "surrender_handsbehindhead", "Hands behind your head", "While you surrender." },
		{ "kneel_toggle", "Kneel down", "Get on your knees, press again to stand up." },
		{ "hg_phrase", "Say something", "Your character says a random line." },
	} },
	{ "Menus", {
		{ "hg_loadout", "Loadout", "What you start a round with." },
		{ "hg_xp", "Skills", "Your level and the skill tree." },
		{ "hg_achievements", "Achievements", "What you have done so far." },
		{ "hg_settings", "Settings", "Opens this menu." },
	} },
}

-- cannot be moved: { keys, name, what it does }
local TEACH = {
	{ "Hands and fists", {
		{ { "LMB" }, "Raise your fists, then punch", "Hold it down to load up a heavy hook." },
		{ { "LMB", "RMB" }, "Uppercut", "With your fists raised." },
		{ { "RMB" }, "Block, or pick something up", "Block with raised fists. With lowered hands it lifts objects and drags bodies." },
		{ { "R" }, "Lower your fists, check a pulse", "The pulse works on somebody you hold with empty hands." },
		{ { "E", "LMB" }, "Push", "Hold it for a harder one, let go to push." },
		{ { "MMB" }, "Push on the floor", "As a ragdoll with your fists up. E does not push there." },
		{ { "Alt", "E" }, "Choke", "Empty hands, on somebody who is on the floor or in front of you. Click to squeeze, Space to let go." },
		{ { "RMB", "E" }, "Search somebody", "Look through the pockets of a body or a person on the floor." },
	} },
	{ "When somebody is choking you", {
		{ { "E" }, "Fight back", "Press it again and again to break free." },
		{ { "LMB" }, "Stab the arm", "Only with a small blade in your hand." },
	} },
	{ "Blades and blunt weapons", {
		{ { "LMB" }, "Attack", "Hold it down for a charged hit." },
		{ { "RMB" }, "Block", "Time it well and the other weapon bounces off." },
		{ { "R", "LMB" }, "Slash or stab", "Knives switch between the two." },
		{ { "LMB" }, "Fiber wire: catch somebody", "Swing at the neck. They are held up in the wire." },
		{ { "E" }, "Fiber wire: saw", "Again and again until the neck is open. They stay in the wire afterwards." },
		{ { "LMB" }, "Fiber wire: let go", "While somebody is in the wire. Only this drops them." },
	} },
	{ "Guns", {
		{ { "RMB" }, "Aim", "Looks down the sights." },
		{ { "Alt", "R" }, "Check the magazine", "Shows how much is left in it." },
	} },
	{ "On the floor", {
		{ { "LMB" }, "Reach with the left arm", "RMB for the right one." },
		{ { "Shift" }, "Grip with the left hand", "Alt for the right one. Pull yourself along with them." },
		{ { "Ctrl", "LMB" }, "Kick with the left leg", "Ctrl + RMB for the right one, all three for both legs." },
		{ { "Alt", "Shift" }, "Search somebody", "From the floor." },
	} },
	{ "Moving about", {
		{ { "W", "Space" }, "Climb", "In front of a ledge or a fence." },
		{ { "Alt" }, "Walk slowly", "Quiet, and you do not slip off edges." },
		{ { "Shift", "E" }, "Throw a door open", "Fast and loud." },
		{ { "Alt", "E" }, "Open a door quietly", "Alt + mouse wheel sets how far it opens." },
	} },
	{ "Hide and Seek", {
		{ { "Alt", "E" }, "Execute", "As a seeker or as the Damned traitor, behind somebody and with a weapon out. A prompt shows when it works." },
	} },
}

---------------------------------------------------------------------------
-- the keys themselves
---------------------------------------------------------------------------
local down = {} -- [command] = key held for it
local capture -- the row waiting for a key

local function Save() file.Write(FILE, util.TableToJSON(binds, true)) end
local function IsDown(key) return key >= MOUSE_FIRST and input.IsMouseDown(key) or key < MOUSE_FIRST and input.IsKeyDown(key) end

local function Release(cmd)
	down[cmd] = nil
	if cmd:sub(1, 1) == "+" and IsValid(LocalPlayer()) then LocalPlayer():ConCommand("-" .. cmd:sub(2)) end
end

hook.Add("Think", "hg_keybinds", function()
	if next(binds) == nil and next(down) == nil then return end
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local busy = capture or gui.IsGameUIVisible() or vgui.CursorVisible() or IsValid(vgui.GetKeyboardFocus()) or lp:IsTyping()
	for cmd, key in pairs(binds) do
		local on = IsDown(key)
		if on and not down[cmd] and not busy then
			down[cmd] = key
			-- (the kick can be held for a charge: homigrad/sh_kick_charge.lua)
			if not (cmd == "hg_kick" and hg.KickCharge and hg.KickCharge.Press(key)) then lp:ConCommand(cmd) end
		elseif on and busy and not down[cmd] then
			down[cmd] = -1 -- pressed in a menu: must come up first
		end
	end
	for cmd, key in pairs(down) do
		local now = binds[cmd]
		if key == -1 then
			if not now or not IsDown(now) then down[cmd] = nil end
		elseif not IsDown(key) or now ~= key or busy then
			Release(cmd)
		end
	end
end)

-- a key given away here does not also do its old job
hook.Add("PlayerBindPress", "hg_keybinds", function(_, bind, pressed, code)
	if not pressed or not code then return end
	for cmd, key in pairs(binds) do
		if key == code and not string.find(bind, cmd, 1, true) then return true end
	end
end)

local NAMES = { MOUSE1 = "LMB", MOUSE2 = "RMB", MOUSE3 = "Wheel click", MOUSE4 = "Mouse 4", MOUSE5 = "Mouse 5" }
local function KeyName(name)
	if not name then return end
	name = string.upper(name)
	return NAMES[name] or (#name > 1 and name:sub(1, 1) .. name:sub(2):lower() or name)
end

-- ours, or what the game itself has bound
local function KeyOf(cmd)
	if binds[cmd] then return KeyName(input.GetKeyName(binds[cmd])), true end
	return KeyName(input.LookupBinding(cmd, true)), false
end
hg.KeyFor = KeyOf

---------------------------------------------------------------------------
-- the page
---------------------------------------------------------------------------
local K = hg.Kit
local U = K.U
local PALE = Color(232, 229, 221)

local function Text(scroll, text, tall, font, col)
	local p = vgui.Create("DPanel", scroll)
	p:Dock(TOP)
	p:SetTall(U(tall))
	p.Paint = function(_, w, h)
		draw.SimpleText(K.Fit(text, font, w - U(40)), font, U(18), h / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	return p
end

local function Words(self, w, h, name, desc, right)
	local k = self.hov
	if k > 0.01 then K.Grad("l", 0, 0, w * 0.8, h, 255, 250, 240, 20 * k) end
	local tx, tv, dv = U(18) + U(6) * k, Lerp(k, 214, 244), Lerp(k, 158, 196)
	self.dec = self.dec or K.Dec(name, self.wait or 0)
	draw.SimpleText(K.DecText(self.dec), "FracK_Text", tx, h * 0.33, Color(tv, tv, tv * 0.98), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(K.Fit(desc, "FracK_Small", w - right - tx - U(20)), "FracK_Small", tx, h * 0.69, Color(dv, dv * 0.98, dv * 0.94), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function BindRow(scroll, e)
	local cmd = e[1]
	local row = vgui.Create("DButton", scroll)
	row:SetText("")
	row:Dock(TOP)
	row:SetTall(U(72))
	row.hov, row.lit = 0, 0
	function row:Paint(w, h)
		local mine = capture == self
		self.hov = K.To(self.hov, (self:IsHovered() or mine) and 1 or 0, 14)
		self.lit = K.To(self.lit, mine and 1 or 0, 14)
		Words(self, w, h, e[2], e[3], U(300))
		local key, own = KeyOf(cmd)
		local label = mine and "Press a key..." or key or "Not set"
		local bw, bx = U(200), w - U(224)
		local lit = math.max(self.lit, own and 0.9 or 0)
		K.Stroke(bx, h / 2 - U(21), bw, U(42), 1, 92, 87, 81, 130)
		if lit > 0.01 then K.Stroke(bx, h / 2 - U(21), bw, U(42), K.Out(lit), 221, 216, 205, 255) end
		local v = lit > 0.5 and 20 or key and 220 or 120
		draw.SimpleText(label, "FracK_Text", bx + bw / 2 - U(4), h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end
	function row:DoClick()
		if capture then return end
		capture = self
		surface.PlaySound("buttons/lightswitch2.wav")
		input.StartKeyTrapping()
	end
	function row:DoRightClick()
		if not binds[cmd] then return end
		binds[cmd] = nil
		Save()
		surface.PlaySound("buttons/lightswitch2.wav")
	end
	function row:Think()
		if capture ~= self or not input.IsKeyTrapping() then return end
		local code = input.CheckKeyTrapping()
		if not code then return end
		capture = nil
		if code == KEY_ESCAPE then
			hg.KeybindsEsc = RealTime() + 0.3 -- only the choice is cancelled, not the menu
		elseif code == KEY_BACKSPACE or code == KEY_DELETE then
			binds[cmd] = nil
		elseif code ~= MOUSE_WHEEL_UP and code ~= MOUSE_WHEEL_DOWN then
			for other, key in pairs(binds) do if key == code then binds[other] = nil end end -- one job per key
			binds[cmd] = code
			down[cmd] = -1
		end
		Save()
		surface.PlaySound("buttons/lightswitch2.wav")
	end
	function row:OnRemove() if capture == self then capture = nil end end
end

local function TeachRow(scroll, e)
	local row = vgui.Create("DPanel", scroll)
	row:Dock(TOP)
	row:SetTall(U(64))
	row.hov = 0
	function row:Paint(w, h)
		self.hov = K.To(self.hov, self:IsHovered() and 1 or 0, 14)
		Words(self, w, h, e[2], e[3], U(300))
		-- the keys, from the right edge
		surface.SetFont("FracK_KeyCap")
		local total = 0
		for i, key in ipairs(e[1]) do total = total + math.max(surface.GetTextSize(key) + U(20), U(34)) + U(4) + (i > 1 and U(22) or 0) end
		local x = w - U(30) - total
		for i, key in ipairs(e[1]) do
			if i > 1 then
				draw.SimpleText("+", "FracK_Text", x + U(9), h / 2, Color(170, 166, 158), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				x = x + U(22)
			end
			x = x + K.Key(x, h / 2 - U(13), key, 255, true)
		end
	end
end

hg.settingsUI = hg.settingsUI or {}
hg.settingsUI.Pages = hg.settingsUI.Pages or {}
hg.settingsUI.Pages["Keybinds"] = function(menu, scroll)
	local soft = Color(170, 166, 158)
	Text(scroll, "Click a row and press the key you want. Right click gives it back to the game.", 34, "FracK_Small", soft)
	for _, group in ipairs(LIST) do
		menu:AddGroup(group[1])
		for _, e in ipairs(group[2]) do BindRow(scroll, e) end
	end
	menu:AddHeader("Good to know")
	Text(scroll, "These always work like this and cannot be moved. LMB, RMB and MMB are the left, right and middle mouse button.", 34, "FracK_Small", soft)
	for _, group in ipairs(TEACH) do
		menu:AddGroup(group[1])
		for _, e in ipairs(group[2]) do TeachRow(scroll, e) end
	end
end

hook.Add("OnShowZCityPause", "A_hg_keybinds", function()
	if capture or (hg.KeybindsEsc or 0) > RealTime() then return false end
end)

concommand.Add("hg_keybinds", function()
	if hg.OpenSettingsMenu then hg.OpenSettingsMenu({ category = "Keybinds" }) end
end)