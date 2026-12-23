-- Fractured: what comes up when you look at something you can act on.
--   doors      which key opens it how, with a plan of the door that shows how far
--              it will swing (hold walk and look up / down for a crack)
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
	mk("FracLook_Body", 18, 400)
	mk("FracLook_Tag", 14, 400)
	mk("FracLook_Key", 15, 600)
	mk("FracLook_Head", 40, 500)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracLook_Fonts", Fonts)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local function Upper(s)
	return hg.InspectUI and hg.InspectUI.Upper(s) or string.upper(s)
end
local function Out(x)
	x = math.Clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end

local function KeyName(bind, fallback)
	return string.upper(input.LookupBinding(bind) or fallback)
end

-- a key cap; returns its width
local function Key(x, y, name, alpha, lit)
	surface.SetFont("FracLook_Key")
	local w = math.max(surface.GetTextSize(name) + U(12), U(24))
	local h = U(22)
	if lit then
		surface.SetDrawColor(235, 235, 235, alpha)
		surface.DrawRect(x, y, w, h)
	else
		surface.SetDrawColor(255, 255, 255, alpha * 0.1)
		surface.DrawRect(x, y, w, h)
		surface.SetDrawColor(255, 255, 255, alpha * 0.4)
		surface.DrawOutlinedRect(x, y, w, h, 1)
	end
	local c = lit and 12 or 225
	draw.SimpleText(name, "FracLook_Key", x + w / 2, y + h / 2, Color(c, c, c, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	return w
end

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
	if accent then
		surface.SetDrawColor(accent.r, accent.g, accent.b, 230 * fade)
		surface.DrawRect(dir == -1 and x + w - 2 or x, y + (h - bh) / 2 + 3, 2, math.max(0, bh - 6))
	end
	return x, y, 255 * fade * math.Clamp((k - 0.75) / 0.25, 0, 1)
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
local door = { open = 0, at = 0, swing = 0, pos = {} }

-- the door from above: wall, frame, and the leaf standing where it will end up
local function DoorPlan(x, y, s, deg, ghost, a, shake)
	local hx, hy = x + U(12), y + s - U(16) -- the hinge
	local r = s - U(30)
	surface.SetDrawColor(255, 255, 255, a * 0.55)
	surface.DrawRect(x, hy - U(2), U(12), U(4))
	surface.DrawRect(hx + r, hy - U(2), U(12), U(4))
	-- the arc it can travel, bright as far as it will go
	local px, py
	for i = 0, 18 do
		local d = i * 5
		local rad = math.rad(d)
		local cx, cy = hx + math.cos(rad) * r, hy - math.sin(rad) * r
		if px then
			surface.SetDrawColor(255, 255, 255, a * (d <= deg + 1 and 0.75 or 0.14))
			surface.DrawLine(px, py, cx, cy)
		end
		px, py = cx, cy
	end
	-- closed position, faint
	surface.SetDrawColor(255, 255, 255, a * 0.16)
	surface.DrawLine(hx, hy, hx + r, hy)
	local rad = math.rad(deg + (shake or 0))
	local ex, ey = hx + math.cos(rad) * r, hy - math.sin(rad) * r
	local nx, ny = math.sin(rad), math.cos(rad)
	surface.SetDrawColor(240, 240, 240, a)
	for i = -1, 1 do
		surface.DrawLine(hx + nx * i, hy + ny * i, ex + nx * i, ey + ny * i)
	end
	surface.DrawRect(hx - U(2), hy - U(2), U(4), U(4))
	if ghost then
		draw.SimpleText(ghost, "FracLook_Body", x + s / 2 + U(6), y + U(2), Color(235, 235, 235, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
end

hook.Add("HUDPaint", "FracDoorLook", function()
	hg_hints = hg_hints or GetConVar("hg_hints")
	local lply = LocalPlayer()
	local ui = hg.InspectUI
	if not ui or (hg_hints and not hg_hints:GetBool()) then return end

	local target
	if not Busy(lply) then
		local tr = hg.eyeTrace(lply)
		if tr and IsValid(tr.Entity) and DOORS[tr.Entity:GetClass()] then
			target = tr.Entity
			local scr = tr.HitPos:ToScreen()
			door.tx, door.ty = scr.x, scr.y
		end
	end
	if target and target ~= door.ent then
		door.ent, door.at, door.open, door.pos, door.swing = target, RealTime(), 0, {}, 0
	end
	door.open = math.Approach(door.open, target and 1 or 0, FrameTime() * (target and 9 or 5))
	if door.open <= 0 or not door.tx then door.ent = nil return end

	local ax, ay = ui.Spring(door.pos, "p", door.tx, door.ty, 3)
	ax, ay = math.floor(ax), math.floor(ay)
	local w, h = U(330), U(128)
	local x, y, a = Callout(door, ax, ay, w, h, door.open)
	if not x or a <= 0 then return end

	local slow = lply:KeyDown(IN_WALK) and not lply:KeyDown(IN_SPEED)
	local fast = lply:KeyDown(IN_SPEED)
	-- same number the server uses (FastOpenDoor / StealthOpenDoor in sv_util.lua)
	local part = 1 - math.min(math.abs(lply:EyeAngles().p) / 60, 1)
	local want = slow and 90 * part or 90
	door.swing = Lerp(1 - math.exp(-FrameTime() * (fast and 26 or slow and 9 or 6)), door.swing, want)
	local since = RealTime() - (door.fastAt or 0)
	if fast and not door.wasFast then door.fastAt, door.swing = RealTime(), 0 end
	door.wasFast = fast
	local shake = fast and since < 0.7 and math.sin(since * 60) * 5 * (1 - since / 0.7) or 0

	local plan = U(104)
	DoorPlan(x + U(10), y + U(12), plan, door.swing, slow and math.Round(part * 100) .. "%" or nil, a, shake)

	local use, walk, speed = KeyName("+use", "E"), KeyName("+walk", "ALT"), KeyName("+speed", "SHIFT")
	local rx, ry = x + plan + U(24), y + U(12)
	draw.SimpleText(Upper(T("Door")), "FracLook_Tag", rx, ry, Color(140, 140, 140, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	ry = ry + U(20)
	local rows = {
		{ nil, "Open", not slow and not fast },
		{ walk, "Ease it open", slow },
		{ speed, "Throw it open", fast },
	}
	for _, row in ipairs(rows) do
		local on = row[3]
		local ra = a * (on and 1 or 0.5)
		local kx = rx
		if row[1] then kx = kx + Key(kx, ry, row[1], ra, on) + U(4) end
		kx = kx + Key(kx, ry, use, ra, on) + U(9)
		local c = on and 240 or 170
		draw.SimpleText(T(row[2]), "FracLook_Body", kx, ry + U(11), Color(c, c, c, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		ry = ry + U(28)
	end
	if slow then
		draw.SimpleText(T("look up or down: how far"), "FracLook_Tag", x + w, y + h + U(5), Color(190, 190, 190, a * 0.8), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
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
	local tr = hg.eyeTrace(lply)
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
	if ent then look.d = d look.name = Upper(NameOf(ent)) look.tx, look.ty = scr.x, scr.y end
	d = look.d

	local ax, ay = ui.Spring(look.pos, "p", look.tx, look.ty, 3.5)
	surface.SetFont("FracLook_Title")
	local tw = surface.GetTextSize(look.name)
	surface.SetFont("FracLook_Body")
	local w = math.Clamp(math.max(tw, surface.GetTextSize(T(d.note or "")), U(210)) + U(32), U(230), U(460))
	local h = U(d.note and 122 or 96)
	local x, y, a = Callout(look, math.floor(ax), math.floor(ay), w, h, look.open, SICK)
	if not x or a <= 0 then return end

	draw.SimpleText(Upper(T(d.tag or "Poison")), "FracLook_Tag", x + U(16), y + U(10), Color(SICK.r, SICK.g, SICK.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	-- doses left, as drops
	if d.maxUses then
		for i = 1, d.maxUses do
			local full = i <= (d.uses or 0)
			surface.SetDrawColor(SICK.r, SICK.g, SICK.b, a * (full and 0.95 or 0.18))
			surface.DrawRect(x + w - U(16) - (d.maxUses - i + 1) * U(10), y + U(12), U(6), U(10))
		end
	end
	render.SetScissorRect(x, y, x + w, y + h, true)
	draw.SimpleText(look.name, "FracLook_Title", x + U(16), y + U(28), Color(240, 240, 240, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	if d.note then
		draw.SimpleText(T(d.note), "FracLook_Body", x + U(16), y + U(58), Color(160, 160, 160, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	render.SetScissorRect(0, 0, 0, 0, false)
	local empty = d.maxUses and (d.uses or 0) <= 0
	local ky = y + h - U(32)
	local kw = empty and -U(9) or Key(x + U(16), ky, KeyName("+attack", "MOUSE1"), a, true)
	draw.SimpleText(T(empty and "Nothing left" or d.verb or "Poison it"), "FracLook_Body", x + U(16) + kw + U(9), ky + U(11), Color(225, 225, 225, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

---------------------------------------------------------------------------
-- it worked: the name, with the poison running down over it
---------------------------------------------------------------------------
local done
net.Receive("frac_poison_done", function()
	local ent, kind = net.ReadEntity(), net.ReadString()
	done = { at = RealTime(), name = Upper(IsValid(ent) and NameOf(ent) or T("It")), kind = Upper(T(kind)) }
end)

hook.Add("HUDPaint", "FracPoisonDone", function()
	if not done then return end
	local t = RealTime() - done.at
	if t > 2.6 then done = nil return end
	local a = Out(t / 0.25) * (1 - Out((t - 2.1) / 0.5))
	local cx, y = ScrW() / 2, ScrH() * 0.7
	draw.SimpleText(done.kind, "FracLook_Tag", cx, y - U(6), Color(170, 170, 170, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	surface.SetFont("FracLook_Title")
	local w, h = surface.GetTextSize(done.name)
	local x = cx - w / 2
	draw.SimpleText(done.name, "FracLook_Title", x, y, Color(235, 235, 235, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	-- the coat runs down through the letters
	local run = Out((t - 0.15) / 0.9)
	render.SetScissorRect(x, y, x + w, y + h * run, true)
	draw.SimpleText(done.name, "FracLook_Title", x, y, Color(SICK.r, SICK.g, SICK.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	render.SetScissorRect(0, 0, 0, 0, false)
	for i = 1, 5 do
		local len = U(22) * math.Clamp((t - 0.5 - i * 0.11) / 0.9, 0, 1) * (0.5 + (i * 0.37) % 0.6)
		surface.SetDrawColor(SICK.r, SICK.g, SICK.b, 190 * a)
		surface.DrawRect(x + w * ((i * 0.618) % 1), y + h - U(4), math.max(1, U(2)), len)
	end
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
			r.name = Upper(NameOf(r.wep))
			r.kind = KindOf(r.wep)
		end
		return list
	end
	P.list = Collect()

	local ROW, VIS = 62, 6
	function P:Layout()
		local w = U(560)
		local rows = math.Clamp(#self.list, 1, VIS)
		local h = U(118) + rows * U(ROW) + U(44)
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
		surface.SetDrawColor(10, 10, 11, 236 * e)
		surface.DrawRect(x, y, w, h)
		surface.SetDrawColor(255, 255, 255, 30 * e)
		surface.DrawOutlinedRect(x, y, w, h, 1)
		local a = 255 * e

		-- the vial: empties as you pour
		local vx, vy, vw, vh = x + w - U(58), y + U(20), U(26), U(70)
		local level = 1 - self.hold
		surface.SetDrawColor(255, 255, 255, 120 * e)
		surface.DrawOutlinedRect(vx, vy + U(10), vw, vh - U(10), 1)
		surface.DrawRect(vx + U(6), vy, vw - U(12), U(8))
		local lh = (vh - U(16)) * level
		surface.SetDrawColor(SICK.r, SICK.g, SICK.b, 200 * e)
		surface.DrawRect(vx + U(3), vy + vh - U(3) - lh, vw - U(6), lh)
		if lh > U(3) then
			surface.SetDrawColor(225, 240, 200, 200 * e)
			surface.DrawRect(vx + U(3), vy + vh - U(3) - lh + math.sin(RealTime() * 5) * U(1), vw - U(6), math.max(1, U(1)))
		end

		draw.SimpleText(Upper(T("Curare")), "FracLook_Head", x + U(22), y + U(16), Color(240, 240, 240, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(T("It has to get into the blood. Hold to coat something."), "FracLook_Body", x + U(22), y + U(66), Color(160, 160, 160, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

		local mx, my = self:CursorPos()
		self.over = nil
		local ry = y + U(104)
		if #self.list == 0 then
			draw.SimpleText(T("Nothing within reach would carry it."), "FracLook_Body", x + w / 2, ry + U(ROW) / 2, Color(150, 150, 150, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		for i = 1, rows do
			local r = self.list[i + self.scroll]
			if not r then break end
			local rx, rw, rh = x + U(16), w - U(32), U(ROW) - U(6)
			local ok = IsValid(r.wep)
			local hov = ok and not self.closing and mx >= rx and mx <= rx + rw and my >= ry and my <= ry + rh
			if hov then self.over = r end
			r.k = Lerp(1 - math.exp(-FrameTime() * 14), r.k or 0, hov and 1 or 0)
			local ra = a * (ok and 1 or 0.3) * Out((RealTime() - self.born - i * 0.03) / 0.25)
			surface.SetDrawColor(255, 255, 255, (8 + 16 * r.k) * ra / 255)
			surface.DrawRect(rx, ry, rw, rh)
			-- the coat spreading over it
			if self.last == r and self.hold > 0 then
				local fw = rw * self.hold
				surface.SetDrawColor(SICK.r, SICK.g, SICK.b, 90 * ra / 255)
				surface.DrawRect(rx, ry, fw, rh)
				for d = 1, 6 do
					local dx = fw * ((d * 0.618) % 1)
					surface.SetDrawColor(SICK.r, SICK.g, SICK.b, 150 * ra / 255)
					surface.DrawRect(rx + dx, ry + rh, math.max(1, U(2)), U(10) * self.hold * ((d * 0.37) % 1))
				end
			end
			surface.SetDrawColor(SICK.r, SICK.g, SICK.b, 230 * r.k * ra / 255)
			surface.DrawRect(rx, ry + 3, 2, rh - 6)
			draw.SimpleText(r.name, "FracLook_Title", rx + U(16) + U(6) * r.k, ry + rh / 2, Color(235, 235, 235, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(Upper(T(r.kind)), "FracLook_Tag", rx + rw - U(14), ry + U(12), Color(170, 170, 170, ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			draw.SimpleText(T(r.where), "FracLook_Tag", rx + rw - U(14), ry + U(30), Color(120, 120, 120, ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			ry = ry + U(ROW)
		end

		local foot = T("Right click: put it away")
		if #self.list > VIS then foot = (self.scroll + 1) .. "-" .. math.min(self.scroll + VIS, #self.list) .. " / " .. #self.list .. "    " .. foot end
		draw.SimpleText(foot, "FracLook_Tag", x + U(22), y + h - U(18), Color(130, 130, 130, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	end
	return P
end
