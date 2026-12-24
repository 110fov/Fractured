-- The dislocation minigame, the way Casualties: Unknown does it: the bone is out of
-- its place and has to be hit back into it. Hold the left button and sweep across it.
-- It goes where the blow goes and as far as the blow was fast; a slow one does nothing
-- but hurt your pride. Every hit that moves it hurts, so the fewer the better.
--
-- Opened from the radial menu (cl_main.lua). The server (sv_organism.lua) keeps
-- the session, adds the pain and does the fixing.
-- Right click or Esc stops. Test: dislocation_minigame_test [1|2|3] (leg, arm,
-- jaw; only opens it, nothing is fixed).

local matGhost = Material("vgui/dislocationBoneGhost.png", "noclamp smooth")
local matMove = Material("vgui/dislocationBoneMove.png", "noclamp smooth")

-- pixels on a 1080 screen, and seconds
local SLOW = 900        -- a sweep slower than this does not move it
local HARD = 4200       -- and faster than this is no better
local PUSH_MIN, PUSH_MAX = 420, 1500 -- how fast the bone leaves a blow
local DRAG = 7.5        -- how quickly it stops again (it goes about push / DRAG far)
local REST = 0.22       -- between two blows
local HOME = 34         -- this near it goes in by itself
local FAR = 330         -- flesh holds it: it goes no further away than this
local function Dislocated(org, limbType)
	if not org then return false end
	if limbType == 1 then return org.llegdislocation or org.rlegdislocation end
	if limbType == 2 then return org.larmdislocation or org.rarmdislocation end
	return org.jawdislocation
end

local PANEL = {}

local function Fonts()
	surface.CreateFont("FracDislo_Label", { font = "Roboto", size = math.max(ScreenScale(7), 13), weight = 500, extended = true })
	surface.CreateFont("FracDislo_Mid", { font = "Roboto", size = math.max(ScreenScale(10), 18), weight = 400, extended = true })
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracDislo_Fonts", Fonts)

local TITLE = { "SET THE LEG", "SET THE ARM", "SET THE JAW" }

function PANEL:Init()
	self:SetSize(ScrW(), ScrH())
	self:MakePopup()
	self:SetAlpha(0)
	self:AlphaTo(255, 0.2)
	self:SetCursor("blank")

	local s = ScrH() / 1080
	self.unit = s
	self.limbType = 1
	self.hits, self.failures = 0, 0
	self.opened = RealTime()

	self.ghostX, self.ghostY = ScrW() * 0.5, ScrH() * 0.5
	self.boneWidth, self.boneHeight = 400 * s, 160 * s

	-- out of its place, up or down and to one side: two good blows away
	local a = math.rad(math.random(2) == 1 and math.random(25, 65) or math.random(115, 155)) * (math.random(2) == 1 and 1 or -1)
	local d = math.random(190, 260) * s
	self.boneX, self.boneY = self.ghostX + math.cos(a) * d, self.ghostY + math.sin(a) * d
	self.velX, self.velY = 0, 0
	self.tilt, self.tiltV = math.random(14, 26) * (math.random(2) == 1 and 1 or -1), 0
	self.shake, self.flash, self.nextHit = 0, 0, 0
	self.trail = {}
	self.lastX, self.lastY = gui.MouseX(), gui.MouseY()
end

function PANEL:Patient()
	return IsValid(self.target) and self.target or LocalPlayer()
end

function PANEL:SendPatient()
	net.WriteEntity(IsValid(self.target) and self.target or NULL)
end

function PANEL:Dist()
	return math.Distance(self.boneX, self.boneY, self.ghostX, self.ghostY) / self.unit
end

-- dx, dy: which way the hand went; speed: 1080 pixels a second
function PANEL:Hit(x, y, dx, dy, speed)
	local now = RealTime()
	if speed < SLOW then
		self.weakAt = now
		self.nextHit = now + 0.35
		surface.PlaySound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav")
		return
	end
	local k = math.Clamp((speed - SLOW) / (HARD - SLOW), 0, 1)
	-- the hand hardly ever goes exactly there: a blow about the right way is straightened a little
	local tx, ty = self.ghostX - self.boneX, self.ghostY - self.boneY
	local far = math.max(math.sqrt(tx * tx + ty * ty), 1)
	tx, ty = tx / far, ty / far
	local right = dx * tx + dy * ty
	if right > 0.55 then
		dx, dy = Lerp(0.55, dx, tx), Lerp(0.55, dy, ty)
		local l = math.sqrt(dx * dx + dy * dy)
		dx, dy = dx / l, dy / l
	end
	local push = Lerp(k, PUSH_MIN, PUSH_MAX) * self.unit
	self.velX, self.velY = dx * push, dy * push
	-- hit away from the middle it turns too
	self.tiltV = self.tiltV + ((x - self.boneX) * dy - (y - self.boneY) * dx) / self.unit * (0.8 + k) * 1.2
	self.hits = self.hits + 1
	self.nextHit = now + REST
	self.shake, self.flash, self.hitAt, self.hitX, self.hitY = 6 + 10 * k, 0.5 + 0.5 * k, now, x, y
	-- (three are fair; more, or the wrong way, is making it worse)
	if right < 0 or self.hits > 3 then self.failures = self.failures + 1 end
	surface.PlaySound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav")
	if self.test then return end
	net.Start("hg_dislocation_minigame_pain")
		self:SendPatient()
	net.SendToServer()
end

function PANEL:Win()
	self.won = RealTime()
	self.wonX, self.wonY, self.wonTilt = self.boneX, self.boneY, self.tilt
	self.flash, self.shake = 0, 0
	surface.PlaySound("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav")
	if self.test then return end
	-- the server wants to have seen at least a second of it
	local target, limb, failures = self.target, self.limbType, math.min(self.failures, 50)
	timer.Simple(math.max(0, 1.1 - (RealTime() - self.opened)), function()
		net.Start("hg_dislocation_minigame_success")
			net.WriteEntity(IsValid(target) and target or NULL)
			net.WriteInt(limb, 4)
			net.WriteInt(failures, 16)
		net.SendToServer()
	end)
end

function PANEL:OnMousePressed(code)
	if code == MOUSE_RIGHT and not self.won then self:Remove() end
end

function PANEL:OnKeyCodePressed(key)
	if key == KEY_ESCAPE then self:Remove() end
end

-- is this point on the bone?
function PANEL:On(x, y)
	local a = math.rad(self.tilt)
	local dx, dy = x - self.boneX, y - self.boneY
	local along, across = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
	return math.abs(along) < self.boneWidth * 0.48 and math.abs(across) < self.boneHeight * 0.34
end

function PANEL:Think()
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply:Alive() or (lply.organism and lply.organism.otrub) then self:Remove() return end
	local now = RealTime()
	if self.won then
		if now - self.won > 0.55 then self:Remove() end
		return
	end
	if not self.test then
		local patient = self:Patient()
		if not patient:Alive() or not Dislocated(patient.organism, self.limbType)
			or (patient ~= lply and lply:GetPos():DistToSqr(patient:GetPos()) > 200 * 200) then
			self:Remove()
			return
		end
	end

	local dt = math.Clamp(RealFrameTime(), 0.001, 0.1)
	local mx, my = gui.MouseX(), gui.MouseY()
	local ox, oy = self.lastX, self.lastY
	self.lastX, self.lastY = mx, my
	local mdx, mdy = mx - ox, my - oy
	local moved = math.sqrt(mdx * mdx + mdy * mdy)
	-- (over a few frames: one mouse report more or less must not decide it)
	self.speed = Lerp(1 - math.exp(-dt * 32), self.speed or 0, moved / dt / self.unit)
	self.flash = math.max(self.flash - dt * 3, 0)
	self.shake = math.max(self.shake - dt * 40, 0)

	-- the bone on its way
	local left = math.exp(-dt * DRAG)
	self.boneX = self.boneX + self.velX * (1 - left) / DRAG
	self.boneY = self.boneY + self.velY * (1 - left) / DRAG
	self.velX, self.velY = self.velX * left, self.velY * left
	self.tilt = self.tilt + self.tiltV * dt
	self.tiltV = self.tiltV * math.exp(-dt * 8)
	-- it lies straighter the nearer it is
	local d = self:Dist()
	self.tilt = math.Clamp(Lerp(1 - math.exp(-dt * 2.5 * (1 - math.min(d / FAR, 1))), self.tilt, 0), -38, 38)
	if d > FAR then
		local k = FAR / d
		self.boneX, self.boneY = self.ghostX + (self.boneX - self.ghostX) * k, self.ghostY + (self.boneY - self.ghostY) * k
		self.velX, self.velY = self.velX * 0.2, self.velY * 0.2
	end
	if d < HOME then self:Win() return end

	-- the hand
	local down = input.IsMouseDown(MOUSE_LEFT)
	self.swing = Lerp(1 - math.exp(-dt * 18), self.swing or 0, down and 1 or 0)
	table.insert(self.trail, 1, { mx, my, now, down })
	while #self.trail > 0 and (now - self.trail[#self.trail][3] > 0.14 or #self.trail > 40) do table.remove(self.trail) end
	if not down then self.inside = self:On(mx, my) return end

	-- a sweep that starts on top of the bone is no blow: it has to come from outside
	local steps = math.Clamp(math.ceil(moved / (12 * self.unit)), 1, 60)
	for i = 1, steps do
		local x, y = ox + mdx * i / steps, oy + mdy * i / steps
		local on = self:On(x, y)
		if on and not self.inside and moved > 0 and now >= self.nextHit then
			self.inside = true
			self:Hit(x, y, mdx / moved, mdy / moved, self.speed)
			return
		end
		self.inside = on
	end
end

local function Text(s, font, x, y, r, g, b, a)
	draw.SimpleText(s, font, x + 1, y + 1, Color(0, 0, 0, a * 0.8), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	draw.SimpleText(s, font, x, y, Color(r, g, b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
end

function PANEL:Paint(w, h)
	local now, u = RealTime(), self.unit
	surface.SetDrawColor(8, 7, 7, 238)
	surface.DrawRect(0, 0, w, h)
	if self.flash > 0 then
		surface.SetDrawColor(140, 15, 15, 80 * self.flash)
		surface.DrawRect(0, 0, w, h)
	end

	surface.SetDrawColor(255, 255, 255, 150 + 30 * math.sin(now * 3))
	surface.SetMaterial(matGhost)
	surface.DrawTexturedRectRotated(self.ghostX, self.ghostY, self.boneWidth, self.boneHeight, 0)

	local x, y, tilt, bright = self.boneX, self.boneY, self.tilt, 205
	if self.won then
		local k = 1 - math.exp(-(now - self.won) * 26)
		x, y, tilt = Lerp(k, self.wonX, self.ghostX), Lerp(k, self.wonY, self.ghostY), Lerp(k, self.wonTilt, 0)
		bright = 255
	elseif self.shake > 0 then
		local s = self.shake * u
		x, y = x + math.Rand(-s, s), y + math.Rand(-s, s)
	end
	-- (the picture is black: a pale edge round it makes it a bone on the dark)
	surface.SetMaterial(matGhost)
	surface.SetDrawColor(bright, bright, bright, 255)
	surface.DrawTexturedRectRotated(x, y, self.boneWidth, self.boneHeight, tilt)
	surface.SetMaterial(matMove)
	surface.SetDrawColor(255, 255, 255, 255)
	surface.DrawTexturedRectRotated(x, y, self.boneWidth, self.boneHeight, tilt)

	-- where it was hit
	local since = self.hitAt and now - self.hitAt or 9
	if since < 0.25 then
		local k = since / 0.25
		surface.SetDrawColor(235, 225, 210, 230 * (1 - k))
		for i = 0, 6 do
			local a = i * 0.9 + (self.hits or 0)
			local r1, r2 = (14 + 40 * k) * u, (30 + 74 * k) * u
			surface.DrawLine(self.hitX + math.cos(a) * r1, self.hitY + math.sin(a) * r1, self.hitX + math.cos(a) * r2, self.hitY + math.sin(a) * r2)
		end
	end

	-- the sweep of the hand: thin and grey while it is too slow to do anything
	if not self.won then
		local fast = (self.speed or 0) >= SLOW
		local t = self.trail
		for i = 1, #t - 1 do
			if t[i][4] then
				local k = 1 - (now - t[i][3]) / 0.14
				surface.SetDrawColor(fast and 236 or 130, fast and 226 or 130, fast and 206 or 130, 220 * k)
				for o = -2, 2 do
					surface.DrawLine(t[i][1] + o * k, t[i][2] + o * k, t[i + 1][1] + o * k, t[i + 1][2] + o * k)
				end
			end
		end
		local mx, my, r = gui.MouseX(), gui.MouseY(), Lerp(self.swing or 0, 15, 9) * u
		surface.DrawCircle(mx, my, r, 236, 236, 236, 230)
		surface.DrawCircle(mx, my, r - 1, 236, 236, 236, 230)
	end

	local top = h * 0.11
	Text(TITLE[self.limbType] or TITLE[1], "FracDislo_Label", w / 2, top, 150, 150, 150, 255)
	Text("Hit the bone back into its place", "FracDislo_Mid", w / 2, top + 22 * u + 6, 235, 235, 235, 255)
	local weak = self.weakAt and math.Clamp(1.2 - (now - self.weakAt), 0, 1) or 0
	local low = h * 0.86
	if weak > 0 and not self.won then
		Text("Too slow. Swing at it", "FracDislo_Mid", w / 2, low, 214, 92, 78, 255 * weak)
	elseif self.hits == 0 and not self.won then
		Text("Hold the left button and sweep across it, fast", "FracDislo_Label", w / 2, low, 170, 170, 170, 255)
	end
end

vgui.Register("HG_DislocationMinigame", PANEL, "EditablePanel")

function hg.StartDislocationMinigame(limbType, target, test)
	if IsValid(HG_DISLOCATION_PANEL) then HG_DISLOCATION_PANEL:Remove() end
	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	if not IsValid(target) or target == lply or not target:IsPlayer() then target = nil end
	if not test then
		if not Dislocated((target or lply).organism, limbType) then return end
		net.Start("hg_dislocation_minigame_start")
			net.WriteEntity(target or NULL)
			net.WriteUInt(limbType, 2)
		net.SendToServer()
	end

	local panel = vgui.Create("HG_DislocationMinigame")
	HG_DISLOCATION_PANEL = panel
	panel.limbType, panel.target, panel.test = limbType, target, test
end

concommand.Add("dislocation_minigame_test", function(_, _, args)
	hg.StartDislocationMinigame(math.Clamp(tonumber(args[1]) or 2, 1, 3), nil, true)
end)