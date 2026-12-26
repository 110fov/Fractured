# ---- doors and poison
$f='lua\homigrad\hud\cl_frac_look_ui.lua'
E $f '	mk("FracLook_Tag", 14, 400)' '	mk("FracLook_Tag", 17, 400)'
E $f '	mk("FracLook_Body", 18, 400)' '	mk("FracLook_Body", 20, 400)'
Cut $f '-- a key cap; returns its width' '-- dot, line, and the plate it opens.' @'
-- a key; returns its width
local function Key(x, y, name, alpha, lit) return hg.Kit.Key(x, y, name, alpha, lit) end

'@
Cut $f '	if accent then
		surface.SetDrawColor(accent.r' '	return x, y, 255 * fade * math.Clamp((k - 0.75)' @'
	-- poison soaks into the foot of it
	if accent and k > 0.9 then hg.Kit.Grad("d", x, y + h * 0.35, w, h * 0.65 - U(8), accent.r, accent.g, accent.b, 34 * fade) draw.NoTexture() end
'@
Cut $f '-- the door from above: wall, frame' 'hook.Add("HUDPaint", "FracDoorLook"' @'
-- the door from above, drawn by hand: wall, frame, and the leaf standing where it
-- will end up
local function DoorPlan(x, y, s, deg, ghost, a, shake)
	local K = hg.Kit
	local hx, hy = x + U(12), y + s - U(16) -- the hinge
	local r = s - U(30)
	K.Line(x - U(2), hy, hx, hy, U(5), 150, 144, 134, a)
	K.Line(hx + r, hy, hx + r + U(14), hy, U(5), 150, 144, 134, a)
	-- the arc it can travel, red as far as it will go
	local px, py
	for i = 0, 18 do
		local d = i * 5
		local rad = math.rad(d)
		local cx, cy = hx + math.cos(rad) * r, hy - math.sin(rad) * r
		if px then
			if d <= deg + 1 then K.Line(px, py, cx, cy, U(2.6), 176, 34, 28, a) else K.Line(px, py, cx, cy, U(1.4), 232, 226, 214, a * 0.2) end
		end
		px, py = cx, cy
	end
	K.Line(hx, hy, hx + r, hy, U(1.4), 232, 226, 214, a * 0.2)
	local rad = math.rad(deg + (shake or 0))
	K.Line(hx, hy, hx + math.cos(rad) * r, hy - math.sin(rad) * r, U(4.5), 236, 230, 218, a)
	K.Disc(hx, hy, U(4), 236, 230, 218, a)
	if ghost then
		draw.SimpleText(ghost, "FracK_Num", x + s / 2 + U(6), y - U(2), Color(236, 230, 218, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
end

'@
E $f 'local w, h = U(330), U(128)' 'local w, h = U(376), U(158)'
E $f 'local plan = U(104)' 'local plan = U(118)'
E $f 'DoorPlan(x + U(10), y + U(12), plan' 'DoorPlan(x + U(16), y + U(18), plan'
E $f 'local rx, ry = x + plan + U(24), y + U(12)' 'local rx, ry = x + plan + U(38), y + U(14)'
E $f 'draw.SimpleText(Upper(T("Door")), "FracLook_Tag", rx, ry, Color(140, 140, 140, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	ry = ry + U(20)' 'draw.SimpleText(T("Door"), "FracK_Sub", rx, ry, Color(236, 230, 218, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	ry = ry + U(40)'
E $f 'kx, ry + U(11), Color(c, c, c, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		ry = ry + U(28)' 'kx, ry + U(13), Color(c, c * 0.985, c * 0.95, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		ry = ry + U(31)'
E $f 'draw.SimpleText(T("look up or down: how far")' 'draw.SimpleText(T("Look up or down: how far")'
$t=L $f; $t=$t.Replace('look.name = Upper(NameOf(ent))','look.name = NameOf(ent)').Replace('name = Upper(IsValid(ent) and NameOf(ent) or T("It")), kind = Upper(T(kind))','name = IsValid(ent) and NameOf(ent) or T("It"), kind = T(kind)').Replace('r.name = Upper(NameOf(r.wep))','r.name = NameOf(r.wep)').Replace('Upper(T(d.tag or "Poison"))','T(d.tag or "Poison")')
[IO.File]::WriteAllText("$g\$f",$t)
E $f '	surface.SetFont("FracLook_Title")
	local tw = surface.GetTextSize(look.name)' '	surface.SetFont("FracK_Sub")
	local tw = surface.GetTextSize(look.name)'
E $f 'local h = U(d.note and 122 or 96)' 'local h = U(d.note and 152 or 124)'
E $f 'x + U(16), y + U(10), Color(SICK' 'x + U(16), y + U(14), Color(SICK'
E $f @'
			surface.SetDrawColor(SICK.r, SICK.g, SICK.b, a * (full and 0.95 or 0.18))
			surface.DrawRect(x + w - U(16) - (d.maxUses - i + 1) * U(10), y + U(12), U(6), U(10))
'@ @'
			hg.Kit.Disc(x + w - U(14) - (d.maxUses - i + 0.5) * U(15), y + U(26), U(5), SICK.r, SICK.g, SICK.b, a * (full and 0.95 or 0.18))
'@
E $f 'draw.SimpleText(look.name, "FracLook_Title", x + U(16), y + U(28), Color(240, 240, 240, a)' 'draw.SimpleText(hg.Kit.Fit(look.name, "FracK_Sub", w - U(32)), "FracK_Sub", x + U(16), y + U(36), Color(238, 232, 220, a)'
E $f 'x + U(16), y + U(58), Color(160, 160, 160, a)' 'x + U(16), y + U(78), Color(172, 166, 156, a)'
E $f 'local ky = y + h - U(32)' 'local ky = y + h - U(42)'
E $f 'x + U(16) + kw + U(9), ky + U(11), Color(225' 'x + U(16) + kw + U(9), ky + U(13), Color(225'
# done: the name painted over in green
Cut $f '	local cx, y = ScrW() / 2, ScrH() * 0.7' '---------------------------------------------------------------------------
-- curare: what to lace' @'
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

'@
# curare: a sheet of paper
E $f 'local ROW, VIS = 62, 6' 'local ROW, VIS = 74, 6'
E $f '		local w = U(560)
		local rows' '		local w = U(700)
		local rows'
E $f 'local h = U(118) + rows * U(ROW) + U(44)' 'local h = U(178) + rows * U(ROW) + U(64)'
Cut $f '		surface.SetDrawColor(10, 10, 11, 236 * e)' '		local mx, my = self:CursorPos()
		self.over = nil' @'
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

'@
E $f 'local ry = y + U(104)
		if #self.list' 'local ry = y + U(158)
		if #self.list'
E $f 'T("Nothing within reach would carry it."), "FracLook_Body", x + w / 2, ry + U(ROW) / 2, Color(150, 150, 150, a)' 'T("Nothing within reach would carry it."), "FracK_Text", x + w / 2, ry + U(ROW) / 2, soft'
E $f 'local rx, rw, rh = x + U(16), w - U(32), U(ROW) - U(6)' 'local rx, rw, rh = x + U(24), w - U(48), U(ROW) - U(10)'
Cut $f '			surface.SetDrawColor(255, 255, 255, (8 + 16 * r.k) * ra / 255)' '			ry = ry + U(ROW)' @'
			-- picked with a stroke of ink; the coat goes over that while you hold
			K.Stroke(rx - U(6), ry, rw + U(12), rh, K.Out(r.k), 30, 27, 25, ra)
			if self.last == r and self.hold > 0 then
				K.Stroke(rx - U(6), ry, rw + U(12), rh, self.hold, 96, 128, 58, ra)
				for d = 1, 6 do
					local dx = rx + rw * self.hold * ((d * 0.618) % 1)
					local len = U(16) * self.hold * ((d * 0.37) % 1)
					K.Line(dx, ry + rh - U(6), dx, ry + rh + len, U(2.2), 96, 128, 58, ra)
				end
			end
			local mdl = ok and K.WeaponModel(r.wep:GetClass())
			if mdl then K.Model(mdl, rx + U(8), ry + U(4), U(110), rh - U(8), { light = 1.05 * ra / 255, yaw = 12 + 10 * r.k }) end
			local v = Lerp(math.max(r.k, self.last == r and self.hold or 0), 26, 236)
			local v2 = Lerp(r.k, 98, 188)
			draw.SimpleText(K.Fit(r.name, "FracK_Sub", rw - U(280)), "FracK_Sub", rx + U(130) + U(6) * r.k, ry + rh / 2, Color(v, v * 0.98, v * 0.94, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(T(r.kind), "FracK_Small", rx + rw - U(22), ry + rh / 2 - U(1), Color(v, v * 0.98, v * 0.94, ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			draw.SimpleText(T(r.where), "FracK_Note", rx + rw - U(22), ry + rh / 2 + U(1), Color(v2, v2 * 0.96, v2 * 0.9, ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
'@
E $f 'draw.SimpleText(foot, "FracLook_Tag", x + U(22), y + h - U(18), Color(130, 130, 130, a)' 'draw.SimpleText(foot, "FracK_Small", x + U(36), y + h - U(26), soft'
M $f
sls -Path "$g\$f" -Pattern 'Upper\(|DrawOutlinedRect' | %{ "$($_.LineNumber) $($_.Line.Trim())" }