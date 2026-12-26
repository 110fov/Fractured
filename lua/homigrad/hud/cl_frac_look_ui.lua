-- Fractured: what comes up when you look at something you can act on.
--   doors      how it stands (open, shut, nailed, locked once you tried it) and which key
--              does what, with a plan that shows the leaf now and where it will go
--              (hold walk and look up / down for a crack)
--   poison     hg.PoisonLook, called from the poison weapons' DrawHUD
--   curare     hg.OpenCurareMenu: pick what to lace, hold to coat it
-- Server side of the poison messages: homigrad/sv_frac_poison.lua

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracLook_Title", 24, 500)
	mk("FracLook_Body", 20, 400)
	mk("FracLook_Tag", 17, 400)
	mk("FracLook_Key", 15, 600)
	mk("FracLook_Head", 40, 500)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracLook_Fonts", Fonts)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local function Out(x)
	x = math.Clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end

local function KeyName(bind, fallback)
	return string.upper(input.LookupBinding(bind) or fallback)
end

-- a key; returns its width
local function Key(x, y, name, alpha, lit) return hg.Kit.Key(x, y, name, alpha, lit) end
-- dot, line, and the plate it opens. Returns the plate's corner once it's open
-- enough to write on, and the alpha of the text.
local function Callout(st, ax, ay, w, h, fade, accent)
	local ui = hg.InspectUI
	if not ui then return end
	local t = RealTime() - st.at
	local off = U(58)
	local dir = ax + off + w + U(16) > ScrW() and -1 or 1
	local x = dir == 1 and ax + off or ax - off - w
	local y = math.Clamp(ay - h - U(12), U(12), ScrH() - h - U(12))
	x = math.Clamp(x, U(8), ScrW() - w - U(8))

	ui.Dot(ax, ay, 240 * fade, RealTime() * 0.8)
	ui.Line(ax, ay, dir == 1 and x or x + w, y + h / 2, Out(t / 0.25), 210 * fade, 0.3)

	local k = Out((t - 0.12) / 0.24)
	if k <= 0 then return end
	local bh = math.max(U(2), h * k)
	ui.Box(x, y + (h - bh) / 2, w, bh, 250 * fade, dir == -1)
	-- poison soaks into the foot of it
	if accent and k > 0.9 then hg.Kit.Grad("d", x, y + h * 0.35, w, h * 0.65 - U(8), accent.r, accent.g, accent.b, 34 * fade) draw.NoTexture() end
	return x, y, 255 * fade * math.Clamp((k - 0.75) / 0.25, 0, 1)
end

-- what you look at, once a frame for everything on the HUD that asks (door, name, hints)
local lookN, lookAt
function hg.HudTrace(ply)
	local n = FrameNumber()
	if lookN ~= n then lookN, lookAt = n, hg.eyeTrace(ply) end
	return lookAt
end

local function Busy(lply)
	return not IsValid(lply) or not lply:Alive() or lply:InVehicle()
		or (lply.organism and lply.organism.otrub) or lply:GetNetVar("disappearance", nil)
		or GetViewEntity() ~= lply or hg.LootLocal ~= nil
end

---------------------------------------------------------------------------
-- doors
---------------------------------------------------------------------------
local hg_hints = GetConVar("hg_hints")
local DOORS = { prop_door_rotating = true, func_door_rotating = true }
local door = { open = 0, at = 0, pos = {} }
local know = setmetatable({}, { __mode = "k" }) -- what the server told about a door
local SHUT, OPENING, OPEN, CLOSING, AJAR = 0, 1, 2, 3, 4

net.Receive("frac_door_look", function()
	local ent = net.ReadEntity()
	local info = {
		state = net.ReadUInt(3), nails = net.ReadUInt(5), tape = net.ReadUInt(5),
		locked = net.ReadBool(), yaw = net.ReadFloat(),
	}
	if IsValid(ent) then know[ent] = info end
end)

-- the door from above, drawn by hand: wall, frame, the leaf where it stands right now
-- and, faintly, where your key would put it
local function DoorPlan(x, y, s, deg, want, a, shake, barred)
	local K = hg.Kit
	local hx, hy = x + U(12), y + s - U(16) -- the hinge
	local r = s - U(30)
	K.Line(x - U(2), hy, hx, hy, U(5), 150, 144, 134, a)
	K.Line(hx + r, hy, hx + r + U(14), hy, U(5), 150, 144, 134, a)
	-- the arc it travels, red between here and there
	local lo, hi = math.min(deg, want), math.max(deg, want)
	local px, py
	for i = 0, 18 do
		local d = i * 5
		local rad = math.rad(d)
		local cx, cy = hx + math.cos(rad) * r, hy - math.sin(rad) * r
		if px then
			if not barred and d <= hi + 1 and d > lo then K.Line(px, py, cx, cy, U(2.6), 176, 34, 28, a) else K.Line(px, py, cx, cy, U(1.4), 232, 226, 214, a * 0.2) end
		end
		px, py = cx, cy
	end
	K.Line(hx, hy, hx + r, hy, U(1.4), 232, 226, 214, a * 0.2)
	if not barred and math.abs(want - deg) > 2 then
		local rad = math.rad(want)
		K.Line(hx, hy, hx + math.cos(rad) * r, hy - math.sin(rad) * r, U(2.2), 236, 230, 218, a * 0.35)
	end
	local rad = math.rad(deg + (shake or 0))
	K.Line(hx, hy, hx + math.cos(rad) * r, hy - math.sin(rad) * r, U(4.5), 236, 230, 218, a)
	K.Disc(hx, hy, U(4), 236, 230, 218, a)
	-- held shut: struck across where it meets the frame
	if barred then
		local bx, by = hx + r - U(6), hy
		K.Line(bx - U(11), by - U(11), bx + U(11), by + U(11), U(3.4), 190, 38, 32, a)
		K.Line(bx - U(11), by + U(11), bx + U(11), by - U(11), U(3.4), 190, 38, 32, a)
	end
end

-- the side of the leaf that is not the hinge, about where a handle is: the note hangs
-- there and goes along when the door swings
local function HandleOf(ent)
	local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
	local x = math.abs(maxs.x) > math.abs(mins.x) and maxs.x or mins.x
	local y = math.abs(maxs.y) > math.abs(mins.y) and maxs.y or mins.y
	if math.abs(x) > math.abs(y) then x, y = x * 0.86, (mins.y + maxs.y) / 2 else x, y = (mins.x + maxs.x) / 2, y * 0.86 end
	return ent:LocalToWorld(Vector(x, y, Lerp(0.46, mins.z, maxs.z)))
end

local function Ask(ent, wait)
	if (door.ask or 0) > RealTime() then return end
	door.ask = RealTime() + wait
	net.Start("frac_door_look")
		net.WriteEntity(ent)
	net.SendToServer()
end

local rows = { {}, {}, {} } -- kept, filled every frame: key, text, lit
local function SetRow(i, key, text, lit)
	local r = rows[i]
	r[1], r[2], r[3] = key, text, lit
end

hook.Add("HUDPaint", "FracDoorLook", function()
	hg_hints = hg_hints or GetConVar("hg_hints")
	local lply = LocalPlayer()
	local ui = hg.InspectUI
	if not ui or (hg_hints and not hg_hints:GetBool()) then return end

	local target
	if not Busy(lply) then
		local tr = hg.HudTrace(lply)
		if tr and IsValid(tr.Entity) and DOORS[tr.Entity:GetClass()] then
			target = tr.Entity
			door.dist = tr.HitPos:Distance(tr.StartPos)
			-- between the handle and where you look, so it is never out of sight
			door.at3 = LerpVector(0.35, HandleOf(target), tr.HitPos)
		end
	end
	if target and target ~= door.ent then
		door.ent, door.at, door.open, door.pos, door.ask = target, RealTime(), 0, {}, 0
		door.deg, door.want, door.h, door.near = nil, nil, nil, nil
	end
	door.open = math.Approach(door.open, target and 1 or 0, FrameTime() * (target and 9 or 5))
	local ent = door.ent
	if door.open <= 0 or not IsValid(ent) or not door.at3 then door.ent = nil return end
	if target then
		if lply:KeyPressed(IN_USE) then door.used, door.ask = RealTime(), RealTime() + 0.12 end
		Ask(ent, 0.4)
	end

	-- fades with the distance, and comes closer as you do
	local near = 1 - math.Clamp(((door.dist or 0) - 48) / 44, 0, 1)
	door.near = hg.Kit.To(door.near or near, near, 9)
	local fade = door.open * Lerp(door.near, 0.45, 1)

	local scr = door.at3:ToScreen()
	local ax, ay = ui.Spring(door.pos, "p", math.Clamp(scr.x, U(20), ScrW() - U(20)), math.Clamp(scr.y, U(20), ScrH() - U(20)), 3)
	ax, ay = math.floor(ax), math.floor(ay)

	-- how it stands
	local info = know[ent]
	local deg = info and math.min(math.abs(math.AngleDifference(ent:GetAngles().y, info.yaw)), 120) or 0
	door.deg = door.deg and hg.Kit.To(door.deg, deg, 20) or deg
	local state = info and info.state or SHUT
	local held = info and state == SHUT and (info.nails > 0 or info.tape > 0)
	local locked = info and state == SHUT and info.locked
	local barred = held or locked
	local word, note
	if held then
		word = info.nails > 0 and "Nailed shut" or "Taped shut"
		note = info.nails > 0 and (info.nails == 1 and "One nail" or info.nails .. " nails") or nil
		if note and info.tape > 0 then note = note .. ", and tape" end
	elseif locked then
		word, note = "Locked", "It would not open for you"
	elseif state == OPENING then word = "Opening"
	elseif state == CLOSING then word = "Closing"
	elseif deg > 3 then word = deg > 78 and "Open" or "Ajar"
	else word = "Closed" end
	local isOpen = not barred and (state == OPEN or state == OPENING or deg > 3)

	local slow = lply:KeyDown(IN_WALK) and not lply:KeyDown(IN_SPEED)
	local fast = lply:KeyDown(IN_SPEED)
	-- same number the server uses (sh_door_ease.lua)
	local part = 1 - math.min(math.abs(lply:EyeAngles().p) / 60, 1)
	local inHand = lply:GetNWEntity("hgDoorHand") == ent
	if inHand then door.shutting = door.shutting == nil and isOpen and state ~= OPENING or door.shutting or false else door.shutting = nil end
	local want = inHand and (door.shutting and 0 or 90 * part) or isOpen and 0 or slow and 90 * part or 90
	door.want = hg.Kit.To(door.want or door.deg, want, fast and 22 or 11)
	-- a tug at a door that does not give
	local since = RealTime() - (door.used or -10)
	local shake = barred and since < 0.6 and math.sin(since * 62) * 5 * (1 - since / 0.6) or 0

	-- what you can do about it
	local use, walk, speed = KeyName("+use", "E"), KeyName("+walk", "ALT"), KeyName("+speed", "SHIFT")
	local n
	if barred then
		n = 1
		SetRow(1, nil, "Try it again", true)
	elseif inHand then
		n = 1
		SetRow(1, nil, door.shutting and "Let go to stop" or T("Look up or down") .. "  " .. math.Round(part * 100) .. "%", true)
	elseif isOpen then
		n = 2
		SetRow(1, nil, "Close it", not slow)
		SetRow(2, walk, "Ease it shut", slow)
	else
		n = 3
		SetRow(1, nil, "Open", not slow and not fast)
		SetRow(2, walk, slow and T("Ease it open") .. "  " .. math.Round(part * 100) .. "%" or "Ease it open", slow)
		SetRow(3, speed, "Throw it open", fast)
	end

	local wantH = math.max(U(62) + (note and U(26) or 0) + n * U(31) + U(12), U(136))
	door.h = hg.Kit.To(door.h or wantH, wantH, 13)
	local w, h = U(388), math.floor(door.h)
	local x, y, a = Callout(door, ax, ay, w, h, fade)
	if not x or a <= 0 then return end

	local plan = U(112)
	DoorPlan(x + U(16), y + (h - plan) / 2 + U(2), plan, door.deg, door.want, a, shake, barred)

	render.SetScissorRect(x, y, x + w, y + h, true)
	local rx, ry = x + plan + U(40), y + U(12)
	local K = hg.Kit
	local said = K.Say("frac door", T(word), 0.06, 0.22)
	if barred then K.Stroke(rx - U(12), ry + U(1), K.TextW(T(word), "FracK_Sub") * 1.12 + U(34), U(36), K.Out((RealTime() - door.at - 0.2) / 0.35), 160, 30, 26, a * 0.9) end
	draw.SimpleText(said, "FracK_Sub", rx, ry, Color(236, 230, 218, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	ry = ry + U(42)
	if note then
		draw.SimpleText(T(note), "FracLook_Tag", rx, ry, Color(178, 172, 162, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		ry = ry + U(26)
	end
	for i = 1, n do
		local row = rows[i]
		local on = row[3]
		local ra = a * (on and 1 or 0.5)
		local kx = rx
		if row[1] then kx = kx + Key(kx, ry, row[1], ra, on) + U(4) end
		kx = kx + Key(kx, ry, use, ra, on) + U(9)
		local c = on and 240 or 170
		draw.SimpleText(T(row[2]), "FracLook_Body", kx, ry + U(13), Color(c, c * 0.985, c * 0.95, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		ry = ry + U(31)
	end
	render.SetScissorRect(0, 0, 0, 0, false)
	if slow and not barred and (not isOpen or inHand and not door.shutting) then
		draw.SimpleText(T(inHand and "Let go to stop" or "Look up or down: how far"), "FracLook_Tag", x + w, y + h + U(5), Color(190, 190, 190, a * 0.8), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	end
end)
---------------------------------------------------------------------------
-- poisoning something you're looking at
---------------------------------------------------------------------------
local SICK = Color(158, 196, 116)
local look = { open = 0, at = 0, pos = {} }

local function NameOf(ent)
	if ent:IsPlayer() or ent:IsRagdoll() then
		local n = ent.GetPlayerName and ent:GetPlayerName()
		return isstring(n) and n ~= "" and n or T("Someone")
	end
	local n = ent.PrintName
	if not isstring(n) or n == "" then return T("This") end
	return T(language.GetPhrase(n))
end

-- d: ent (nil = nothing to poison here), verb, note, uses, maxUses, idle (text
-- by the crosshair while nothing fits)
function hg.PoisonLook(wep, d)
	local lply = LocalPlayer()
	local ui = hg.InspectUI
	if not ui or Busy(lply) then return end
	local tr = hg.HudTrace(lply)
	if not tr then return end
	local scr = tr.HitPos:ToScreen()

	local ent = IsValid(d.ent) and d.ent or nil
	if ent and ent ~= look.ent then
		look.ent, look.at, look.open, look.pos = ent, RealTime(), 0, {}
	end
	look.frame = FrameNumber()
	look.open = math.Approach(look.open, ent and 1 or 0, FrameTime() * (ent and 9 or 6))

	if not ent then
		local r = U(2)
		surface.SetDrawColor(255, 255, 255, 170)
		surface.DrawRect(scr.x - r, scr.y - r, r * 2, r * 2)
		if d.idle then
			draw.SimpleText(T(d.idle), "FracLook_Tag", scr.x, scr.y + U(20), Color(200, 200, 200, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end
	end
	if not IsValid(look.ent) or look.open <= 0 then return end
	if ent then look.d = d look.name = NameOf(ent) look.tx, look.ty = scr.x, scr.y end
	d = look.d

	local ax, ay = ui.Spring(look.pos, "p", look.tx, look.ty, 3.5)
	surface.SetFont("FracK_Sub")
	local tw = surface.GetTextSize(look.name)
	surface.SetFont("FracLook_Body")
	local w = math.Clamp(math.max(tw, surface.GetTextSize(T(d.note or "")), U(210)) + U(32), U(230), U(460))
	local h = U(d.note and 152 or 124)
	local x, y, a = Callout(look, math.floor(ax), math.floor(ay), w, h, look.open, SICK)
	if not x or a <= 0 then return end

	draw.SimpleText(T(d.tag or "Poison"), "FracLook_Tag", x + U(16), y + U(14), Color(SICK.r, SICK.g, SICK.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	-- doses left, as drops
	if d.maxUses then
		for i = 1, d.maxUses do
			local full = i <= (d.uses or 0)
			hg.Kit.Disc(x + w - U(14) - (d.maxUses - i + 0.5) * U(15), y + U(26), U(5), SICK.r, SICK.g, SICK.b, a * (full and 0.95 or 0.18))
		end
	end
	render.SetScissorRect(x, y, x + w, y + h, true)
	draw.SimpleText(hg.Kit.Fit(look.name, "FracK_Sub", w - U(32)), "FracK_Sub", x + U(16), y + U(36), Color(238, 232, 220, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	if d.note then
		draw.SimpleText(T(d.note), "FracLook_Body", x + U(16), y + U(78), Color(172, 166, 156, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	render.SetScissorRect(0, 0, 0, 0, false)
	local empty = d.maxUses and (d.uses or 0) <= 0
	local ky = y + h - U(42)
	local kw = empty and -U(9) or Key(x + U(16), ky, KeyName("+attack", "MOUSE1"), a, true)
	draw.SimpleText(T(empty and "Nothing left" or d.verb or "Poison it"), "FracLook_Body", x + U(16) + kw + U(9), ky + U(13), Color(225, 225, 225, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

---------------------------------------------------------------------------
-- it worked: the name, with the poison running down over it
---------------------------------------------------------------------------
local done
net.Receive("frac_poison_done", function()
	local ent, kind = net.ReadEntity(), net.ReadString()
	done = { at = RealTime(), name = IsValid(ent) and NameOf(ent) or T("It"), kind = T(kind) }
end)

hook.Add("HUDPaint", "FracPoisonDone", function()
	if not done then return end
	local t = RealTime() - done.at
	if t > 2.6 then done = nil return end
	local a = Out(t / 0.25) * (1 - Out((t - 2.1) / 0.5))
	local K = hg.Kit
	local cx, y = ScrW() / 2, ScrH() * 0.7
	local w, h = K.TextW(done.name, "FracK_Head"), draw.GetFontHeight("FracK_Head")
	local x = cx - w / 2
	draw.SimpleText(done.kind, "FracK_Text", cx, y - U(8), Color(206, 200, 190, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	-- the coat goes on over the name, and runs
	K.Stroke(x - U(30), y - U(3), w * 1.16 + U(80), h + U(6), K.InOut((t - 0.12) / 0.6), 96, 128, 58, 255 * a)
	for i = 1, 6 do
		local len = U(40) * K.Out((t - 0.5 - i * 0.09) / 1.2) * (0.35 + (i * 0.37) % 0.65)
		local dx = x + w * ((i * 0.618) % 1)
		if len > 1 then
			K.Line(dx, y + h - U(10), dx, y + h - U(6) + len, U(2.4), 96, 128, 58, 235 * a)
			K.Disc(dx, y + h - U(6) + len, U(3), 96, 128, 58, 235 * a)
		end
	end
	K.Text(done.name, "FracK_Head", x, y, Color(238, 232, 220, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end)
---------------------------------------------------------------------------
-- curare: what to lace
---------------------------------------------------------------------------
local menu
local HOLD = 0.9

local function KindOf(wep)
	if wep.ismelee2 or wep.Base == "weapon_melee" then return "Blade" end
	if wep.Base == "weapon_hg_slam" then return "Trap" end
	if wep.Base == "weapon_bandage_sh" or wep.Base == "weapon_hg_medicine_base" or wep.Base == "weapon_tpik_base" then return "Medicine" end
	return "Thrown"
end

-- can: function(wep) -> bool
function hg.OpenCurareMenu(can)
	if IsValid(menu) then menu:Remove() end
	local lply = LocalPlayer()

	local P = vgui.Create("EditablePanel")
	menu = P
	P:SetSize(ScrW(), ScrH())
	P:MakePopup()
	P:SetKeyboardInputEnabled(false)
	P.born, P.scroll, P.hold = RealTime(), 0, 0

	local function Collect()
		local list = {}
		for _, wep in ipairs(lply:GetWeapons()) do
			if can(wep) then list[#list + 1] = { wep = wep, where = "On you" } end
		end
		for _, wep in ipairs(ents.FindInSphere(lply:GetPos(), 64)) do
			if wep:IsWeapon() and not IsValid(wep:GetOwner()) and can(wep) then
				list[#list + 1] = { wep = wep, where = "On the floor" }
			end
		end
		for _, r in ipairs(list) do
			r.name = NameOf(r.wep)
			r.kind = KindOf(r.wep)
		end
		return list
	end
	P.list = Collect()

	local ROW, VIS = 74, 6
	function P:Layout()
		local w = U(700)
		local rows = math.Clamp(#self.list, 1, VIS)
		local h = U(178) + rows * U(ROW) + U(64)
		return math.floor((self:GetWide() - w) / 2), math.floor((self:GetTall() - h) / 2), w, h, rows
	end
	function P:Shut()
		if not self.closing then self.closing = RealTime() end
		self:SetMouseInputEnabled(false)
	end
	function P:Think()
		if self.closing then
			if RealTime() - self.closing > 0.2 then self:Remove() end
			return
		end
		local act = lply:GetActiveWeapon()
		if not lply:Alive() or not IsValid(act) or act:GetClass() ~= "weapon_traitor_poison4" or gui.IsGameUIVisible() then
			self:Shut()
			return
		end
		-- coat it while the button is held
		local row = self.press
		if row and IsValid(row.wep) and input.IsMouseDown(MOUSE_LEFT) and self.over == row then
			self.hold = math.min(1, self.hold + FrameTime() / HOLD)
			if self.hold >= 1 then
				net.Start("choose_poison")
				net.WriteEntity(row.wep)
				net.SendToServer()
				self.press = nil
				self:Shut()
			end
		else
			self.press = nil
			self.hold = math.max(0, self.hold - FrameTime() * 3)
		end
	end
	function P:OnMousePressed(code)
		if code == MOUSE_RIGHT then self:Shut() return end
		if code ~= MOUSE_LEFT then return end
		if self.over then
			self.press, self.last, self.hold = self.over, self.over, 0
			surface.PlaySound("snd_jack_hmcd_needleprick.wav")
			return
		end
		local x, y, w, h = self:Layout()
		local mx, my = self:CursorPos()
		if mx < x or mx > x + w or my < y or my > y + h then self:Shut() end
	end
	function P:OnMouseWheeled(d)
		self.scroll = math.Clamp(self.scroll - d, 0, math.max(0, #self.list - VIS))
	end

	function P:Paint(sw, sh)
		local e = Out((RealTime() - self.born) / 0.25)
		if self.closing then e = e * (1 - Out((RealTime() - self.closing) / 0.2)) end
		surface.SetDrawColor(0, 0, 0, 140 * e)
		surface.DrawRect(0, 0, sw, sh)

		local x, y, w, h, rows = self:Layout()
		y = y + math.floor((1 - e) * U(24))
		local K = hg.Kit
		K.Paper(x, y, w, h, 220, 213, 197, 255 * e, 6, 2.4)
		local a = 255 * e
		local ink, soft = Color(26, 23, 21, a), Color(98, 89, 79, a)

		-- the vial: empties as you pour
		local vx, vy, vw, vh = x + w - U(92), y + U(28), U(38), U(98)
		local level = 1 - self.hold
		draw.RoundedBox(U(8), vx, vy + U(14), vw, vh - U(14), Color(40, 36, 32, 60 * e))
		draw.RoundedBox(U(3), vx + U(7), vy, vw - U(14), U(16), Color(40, 36, 32, 235 * e))
		local lh = (vh - U(24)) * level
		if lh > U(4) then
			draw.RoundedBox(U(6), vx + U(4), vy + vh - U(4) - lh, vw - U(8), lh, Color(96, 128, 58, 240 * e))
			surface.SetDrawColor(178, 206, 128, 220 * e)
			surface.DrawRect(vx + U(6), vy + vh - U(4) - lh + U(3) + math.sin(RealTime() * 5) * U(1), vw - U(12), math.max(1, U(2)))
		end
		K.Grad("l", vx + U(6), vy + U(20), U(8), vh - U(28), 255, 255, 255, 90 * e)

		draw.SimpleText(K.Say("curare", T("Curare"), 0.1, 0.5), "FracK_Title", x + U(34), y + U(22), ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(T("It has to get into the blood. Hold to coat something."), "FracK_Text", x + U(36), y + U(106), soft, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local mx, my = self:CursorPos()
		self.over = nil
		local ry = y + U(158)
		if #self.list == 0 then
			draw.SimpleText(T("Nothing within reach would carry it."), "FracK_Text", x + w / 2, ry + U(ROW) / 2, soft, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		for i = 1, rows do
			local r = self.list[i + self.scroll]
			if not r then break end
			local rx, rw, rh = x + U(24), w - U(48), U(ROW) - U(10)
			local ok = IsValid(r.wep)
			local hov = ok and not self.closing and mx >= rx and mx <= rx + rw and my >= ry and my <= ry + rh
			if hov then self.over = r end
			r.k = Lerp(1 - math.exp(-FrameTime() * 14), r.k or 0, hov and 1 or 0)
			local ra = a * (ok and 1 or 0.3) * Out((RealTime() - self.born - i * 0.03) / 0.25)
			-- picked with a stroke of ink; the coat goes over that while you hold
			K.Stroke(rx + U(112), ry, rw - U(200), rh, K.Out(r.k), 30, 27, 25, ra)
			if self.last == r and self.hold > 0 then
				K.Stroke(rx + U(112), ry, rw - U(200), rh, self.hold, 96, 128, 58, ra)
				for d = 1, 6 do
					local dx = rx + U(112) + (rw - U(260)) * self.hold * ((d * 0.618) % 1)
					local len = U(16) * self.hold * ((d * 0.37) % 1)
					K.Line(dx, ry + rh - U(6), dx, ry + rh + len, U(2.2), 96, 128, 58, ra)
				end
			end
			local mdl = ok and K.WeaponModel(r.wep:GetClass())
			if mdl then K.Model(mdl, rx + U(8), ry + U(4), U(110), rh - U(8), { light = 1.05 * ra / 255, yaw = 12 + 10 * r.k }) end
			local v = Lerp(math.max(r.k, self.last == r and self.hold or 0), 26, 236)
			local v2 = 98
			draw.SimpleText(K.Fit(r.name, "FracK_Sub", rw - U(330)), "FracK_Sub", rx + U(130) + U(6) * r.k, ry + rh / 2, Color(v, v * 0.98, v * 0.94, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(T(r.kind), "FracK_Small", rx + rw - U(22), ry + rh / 2 - U(1), Color(26, 23, 21, ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			draw.SimpleText(T(r.where), "FracK_Note", rx + rw - U(22), ry + rh / 2 + U(1), Color(v2, v2 * 0.96, v2 * 0.9, ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			ry = ry + U(ROW)
		end

		local foot = T("Right click: put it away")
		if #self.list > VIS then foot = (self.scroll + 1) .. "-" .. math.min(self.scroll + VIS, #self.list) .. " / " .. #self.list .. "    " .. foot end
		draw.SimpleText(foot, "FracK_Small", x + U(36), y + h - U(26), soft, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	end
	return P
end
