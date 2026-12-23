-- Fractured: dislocation minigame (in the spirit of Casualties: Unknown).
--
-- A drawing of the joint: the fixed bone with its socket, and the dislocated
-- bone knocked out of place. Grab the loose bone's head and push it back into
-- the socket. It drags heavily behind the mouse and straightens as it gets
-- close. Pulling it AWAY from the socket hurts (server adds pain, the patient
-- grunts, the screen jolts). Seat it and it pops back in: the joint is fixed.
--
-- Opened from the radial menu (cl_main.lua calls hg.StartDislocationMinigame).
-- Server side (session check, pain, fix): sv_organism.lua.
-- Close with Esc or right click. Test: dislocation_minigame_test [1|2|3]
-- (just opens the drawing; the server only fixes a real dislocation).

local LIMB = {
	[1] = { name = "leg", upper = "pelvis", lower = "femur", len = 0.42, thick = 0.05 },
	[2] = { name = "arm", upper = "shoulder", lower = "humerus", len = 0.36, thick = 0.04 },
	[3] = { name = "jaw", upper = "skull", lower = "jaw", len = 0.24, thick = 0.05 },
}

local frame

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local s = ScrH() / 1080
	surface.CreateFont("FracDislo_Title", { font = face, size = math.max(16, math.floor(30 * s)), weight = 600, antialias = true, extended = true })
	surface.CreateFont("FracDislo_Hint", { font = face, size = math.max(12, math.floor(17 * s)), weight = 400, antialias = true, extended = true })
end

local function Circle(x, y, r, seg)
	local poly = {}
	seg = seg or 24
	for i = 0, seg - 1 do
		local a = i / seg * math.pi * 2
		poly[#poly + 1] = { x = x + math.cos(a) * r, y = y + math.sin(a) * r }
	end
	surface.DrawPoly(poly)
end

-- a bone: a thick shaft with a rounded knob at each end
local function Bone(x1, y1, x2, y2, thick, col)
	draw.NoTexture()
	surface.SetDrawColor(col)
	local dx, dy = x2 - x1, y2 - y1
	local len = math.max(math.sqrt(dx * dx + dy * dy), 1)
	local nx, ny = -dy / len * thick * 0.5, dx / len * thick * 0.5
	surface.DrawPoly({
		{ x = x1 + nx, y = y1 + ny }, { x = x2 + nx, y = y2 + ny },
		{ x = x2 - nx, y = y2 - ny }, { x = x1 - nx, y = y1 - ny },
	})
	Circle(x1, y1, thick * 0.85)
	Circle(x2, y2, thick * 0.75)
end

local function DislocatedSide(org, limbType)
	if not org then return nil end
	if limbType == 1 then return org.llegdislocation and "left" or (org.rlegdislocation and "right") end
	if limbType == 2 then return org.larmdislocation and "left" or (org.rarmdislocation and "right") end
	if limbType == 3 then return org.jawdislocation and "" end
end

function hg.StartDislocationMinigame(limbType, target, test)
	if IsValid(frame) then frame:Remove() end
	local lply = LocalPlayer()
	local def = LIMB[limbType]
	if not def or not IsValid(lply) then return end
	local patient = (IsValid(target) and target ~= lply) and target or lply
	local side = DislocatedSide(patient.organism, limbType)
	if not side and not test then return end
	Fonts()

	if not test then
		net.Start("hg_dislocation_minigame_start")
			net.WriteEntity(patient ~= lply and patient or NULL)
			net.WriteUInt(limbType, 2)
		net.SendToServer()
	end

	local sw, sh = ScrW(), ScrH()
	local u = math.min(sw, sh)
	local f = vgui.Create("EditablePanel")
	frame = f
	f:SetSize(sw, sh)
	f:MakePopup()
	f:SetCursor("hand")

	-- layout: socket on the left-centre, the loose bone starts knocked out of it
	local sock = { x = sw * 0.42, y = sh * 0.5 }
	local boneLen, thick = u * def.len, u * def.thick
	local upperEnd = { x = sock.x - u * 0.28, y = sock.y - u * 0.08 }
	local restAng = math.rad(8)                    -- seated angle of the lower bone
	local outAng = restAng + math.rad(math.random(28, 45) * (math.random(2) == 1 and 1 or -1))
	local outDir = math.rad(math.random(-60, 60))
	local startDist = u * 0.17
	local head = { x = sock.x + math.cos(outDir) * startDist, y = sock.y + math.sin(outDir) * startDist }
	local best = startDist
	local grabbed, failures, flash, shake = false, 0, 0, 0
	local done, doneAt = false, 0
	local nextPainSend = 0
	local snapR = thick * 0.45
	local opened = RealTime()

	local function Close() if IsValid(f) then f:Remove() end end

	local function Hurt()
		failures = failures + 1
		flash, shake = 1, 1
		if not test and RealTime() > nextPainSend then
			nextPainSend = RealTime() + 0.25
			net.Start("hg_dislocation_minigame_pain")
				net.WriteEntity(patient ~= lply and patient or NULL)
			net.SendToServer()
		end
		surface.PlaySound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav")
	end

	local function Finish()
		done, doneAt = true, RealTime()
		head.x, head.y = sock.x, sock.y
		surface.PlaySound("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav")
		if not test then
			-- the server wants at least a second of play
			local wait = math.max(0, 1.05 - (RealTime() - opened))
			timer.Simple(wait, function()
				net.Start("hg_dislocation_minigame_success")
					net.WriteEntity(patient ~= lply and patient or NULL)
					net.WriteInt(limbType, 4)
					net.WriteInt(math.min(failures, 32000), 16)
				net.SendToServer()
			end)
		end
	end

	function f:OnMousePressed(code)
		if done then return end
		if code == MOUSE_RIGHT then Close() return end
		if code ~= MOUSE_LEFT then return end
		local mx, my = self:CursorPos()
		if (mx - head.x) ^ 2 + (my - head.y) ^ 2 <= (thick * 1.6) ^ 2 then grabbed = true end
	end
	function f:OnMouseReleased(code) if code == MOUSE_LEFT then grabbed = false end end
	function f:OnKeyCodePressed(key) if key == KEY_ESCAPE then Close() end end

	function f:Think()
		local now = RealTime()
		if done then
			if now - doneAt > 0.9 then Close() end
			return
		end
		-- give up if the patient is gone / fixed / out of reach
		if not test then
			local ok = IsValid(patient) and patient:Alive() and lply:Alive() and DislocatedSide(patient.organism, limbType)
			if ok and patient ~= lply then ok = lply:GetPos():DistToSqr(patient:GetPos()) < 200 * 200 end
			if not ok then Close() return end
		end

		local dt = FrameTime()
		flash = math.max(flash - dt * 3, 0)
		shake = math.max(shake - dt * 4, 0)

		if grabbed then
			local mx, my = self:CursorPos()
			-- heavy: the bone lags behind the hand and trembles
			local k = math.min(dt * 4, 1)
			head.x = Lerp(k, head.x, mx) + math.Rand(-1, 1) * thick * 0.04
			head.y = Lerp(k, head.y, my) + math.Rand(-1, 1) * thick * 0.04
		end

		local d = math.sqrt((head.x - sock.x) ^ 2 + (head.y - sock.y) ^ 2)
		if d < best then
			best = d
		elseif d > best + thick * 0.35 then
			-- pulled away from the socket: that hurts
			Hurt()
			best = d
		end
		if d <= snapR then Finish() end
	end

	function f:Paint(w, h)
		local now = RealTime()
		local ox, oy = math.Rand(-1, 1) * shake * u * 0.01, math.Rand(-1, 1) * shake * u * 0.01

		surface.SetDrawColor(6, 6, 7, 225)
		surface.DrawRect(0, 0, w, h)
		if flash > 0 then
			surface.SetDrawColor(150, 20, 20, 90 * flash)
			surface.DrawRect(0, 0, w, h)
		end

		-- panel
		local px, py, pw, ph = sw * 0.2, sh * 0.18, sw * 0.6, sh * 0.64
		surface.SetDrawColor(8, 8, 9, 215) surface.DrawRect(px, py, pw, ph)
		surface.SetDrawColor(255, 255, 255, 28) surface.DrawOutlinedRect(px, py, pw, ph, 1)
		surface.SetDrawColor(235, 235, 235, 200) surface.DrawRect(px, py, 3, ph)

		local title = "Relocate the " .. ((side and side ~= "") and (side .. " ") or "") .. def.name
		if patient ~= lply and IsValid(patient) then title = title .. "  -  " .. patient:Nick() end
		draw.SimpleText(title, "FracDislo_Title", px + u * 0.03, py + u * 0.03, Color(235, 235, 235), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(done and "It pops back in." or "Grab the " .. def.lower .. " and push it into the socket. Pulling it away hurts.",
			"FracDislo_Hint", px + u * 0.03, py + u * 0.075, Color(160, 160, 160), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText("Esc / right click: stop", "FracDislo_Hint", px + pw - u * 0.03, py + ph - u * 0.03, Color(110, 110, 110), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)

		-- socket: a dark cup with a faint target ring
		local sx, sy = sock.x + ox, sock.y + oy
		draw.NoTexture()
		Bone(upperEnd.x + ox, upperEnd.y + oy, sx - thick * 0.6, sy, thick * 1.25, Color(205, 198, 182))
		surface.SetDrawColor(40, 30, 30, 255)
		Circle(sx, sy, thick * 0.78)
		local pulse = 0.5 + 0.5 * math.sin(now * 4)
		surface.SetDrawColor(235, 235, 235, done and 0 or (30 + 40 * pulse))
		surface.DrawOutlinedRect(sx - snapR, sy - snapR, snapR * 2, snapR * 2, 1)

		-- the loose bone: straightens as it nears the socket
		local d = math.sqrt((head.x - sock.x) ^ 2 + (head.y - sock.y) ^ 2)
		local t = math.Clamp(d / startDist, 0, 1)
		local ang = Lerp(t, restAng, outAng)
		local hx, hy = head.x + ox, head.y + oy
		local ex, ey = hx + math.cos(ang) * boneLen, hy + math.sin(ang) * boneLen
		local close = 1 - t
		Bone(hx, hy, ex, ey, thick, Color(222 - 30 * flash, 214 - 60 * flash, 196 - 60 * flash))
		if not done then
			surface.SetDrawColor(235, 235, 235, grabbed and 120 or (50 + 50 * pulse))
			surface.DrawOutlinedRect(hx - thick, hy - thick, thick * 2, thick * 2, 1)
		end

		-- how close it is
		local bx, by, bw = px + u * 0.03, py + ph - u * 0.07, pw * 0.35
		surface.SetDrawColor(255, 255, 255, 20) surface.DrawRect(bx, by, bw, 3)
		surface.SetDrawColor(235, 235, 235, 180) surface.DrawRect(bx, by, bw * (done and 1 or close), 3)
	end
end

concommand.Add("dislocation_minigame_test", function(_, _, args)
	hg.StartDislocationMinigame(math.Clamp(tonumber(args[1]) or 2, 1, 3), nil, true)
end)
