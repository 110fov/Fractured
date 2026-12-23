-- The dislocation minigame of meleecity: the ghost of the bone where it belongs,
-- and the bone itself knocked away from it. Take it by the hand and lead it back
-- slowly. Rush it and it shakes, then slips out of your fingers and hurts.
--
-- Opened from the radial menu (cl_main.lua). The server (sv_organism.lua) keeps
-- the session, adds the pain and does the fixing.
-- Right click or Esc stops. Test: dislocation_minigame_test [1|2|3] (leg, arm,
-- jaw; only opens it, nothing is fixed).

local matGhost = Material("vgui/dislocationBoneGhost.png", "noclamp smooth")
local matMove = Material("vgui/dislocationBoneMove.png", "noclamp smooth")

local FAST = 150       -- pixels a second on a 1080 screen: faster than this shakes it
local SHAKE_MAX = 20
local SLIP_AT = 10     -- shaking this hard it can slip out of your hand
local SLIP_RATE = 3    -- times a second, on average, while it does

local function Dislocated(org, limbType)
	if not org then return false end
	if limbType == 1 then return org.llegdislocation or org.rlegdislocation end
	if limbType == 2 then return org.larmdislocation or org.rarmdislocation end
	return org.jawdislocation
end

local PANEL = {}

function PANEL:Init()
	self:SetSize(ScrW(), ScrH())
	self:MakePopup()
	self:SetAlpha(0)
	self:AlphaTo(255, 0.2)
	self:SetCursor("hand")

	local s = ScrH() / 1080
	self.unit = s
	self.limbType = 1
	self.failures = 0
	self.opened = RealTime()

	self.ghostX, self.ghostY = ScrW() * 0.5, ScrH() * 0.5
	self.boneWidth, self.boneHeight = 400 * s, 160 * s

	-- knocked out of place, and never so close that it is done at once
	local side = math.random(2) == 1 and 1 or -1
	self.boneX = self.ghostX + side * math.random(110, 210) * s
	self.boneY = self.ghostY + math.random(-100, 100) * s

	self.dragX, self.dragY = 0, 0
	self.shake, self.flash = 0, 0
	self.lastX, self.lastY = gui.MouseX(), gui.MouseY()
end

function PANEL:Patient()
	return IsValid(self.target) and self.target or LocalPlayer()
end

function PANEL:SendPatient()
	net.WriteEntity(IsValid(self.target) and self.target or NULL)
end

function PANEL:Slip()
	self.dragging = false
	self.failures = self.failures + 1
	self.flash = 1
	self.shake = 0
	self.boneX = self.boneX + math.random(-50, 50) * self.unit
	self.boneY = self.boneY + math.random(-50, 50) * self.unit
	surface.PlaySound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav")
	if self.test then return end
	net.Start("hg_dislocation_minigame_pain")
		self:SendPatient()
	net.SendToServer()
end

function PANEL:Win()
	self.won = RealTime()
	self.dragging = false
	surface.PlaySound("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav")
	if self.test then return end
	-- the server wants to have seen at least a second of it
	local target, limb, failures = self.target, self.limbType, math.min(self.failures, 32000)
	timer.Simple(math.max(0, 1.1 - (RealTime() - self.opened)), function()
		net.Start("hg_dislocation_minigame_success")
			net.WriteEntity(IsValid(target) and target or NULL)
			net.WriteInt(limb, 4)
			net.WriteInt(failures, 16)
		net.SendToServer()
	end)
end

function PANEL:OnMousePressed(code)
	if self.won then return end
	if code == MOUSE_RIGHT then self:Remove() return end
	if code ~= MOUSE_LEFT then return end
	local mx, my = gui.MouseX(), gui.MouseY()
	if math.abs(mx - self.boneX) <= self.boneWidth / 2 and math.abs(my - self.boneY) <= self.boneHeight / 2 then
		self.dragging = true
		self.dragX, self.dragY = self.boneX - mx, self.boneY - my
	end
end

function PANEL:OnMouseReleased(code)
	if code == MOUSE_LEFT then self.dragging = false end
end

function PANEL:OnKeyCodePressed(key)
	if key == KEY_ESCAPE then self:Remove() end
end

function PANEL:Think()
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply:Alive() or (lply.organism and lply.organism.otrub) then self:Remove() return end
	if self.won then
		if RealTime() - self.won > 0.45 then self:Remove() end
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
	local speed = math.sqrt((mx - self.lastX) ^ 2 + (my - self.lastY) ^ 2) / dt / self.unit
	self.lastX, self.lastY = mx, my
	self.speed = Lerp(math.min(dt * 14, 1), self.speed or 0, speed)
	self.flash = math.max(self.flash - dt * 3, 0)

	if not input.IsMouseDown(MOUSE_LEFT) then self.dragging = false end
	if not self.dragging then self.shake = 0 return end

	-- it follows the hand heavily
	local k = 1 - math.exp(-dt * 10)
	self.boneX = Lerp(k, self.boneX, mx + self.dragX)
	self.boneY = Lerp(k, self.boneY, my + self.dragY)

	if self.speed > FAST then
		self.shake = math.min(self.shake + dt * 50, SHAKE_MAX)
		if self.shake > SLIP_AT and math.random() < SLIP_RATE * dt then self:Slip() return end
	else
		self.shake = math.max(self.shake - dt * 20, 0)
	end

	if math.Distance(self.boneX, self.boneY, self.ghostX, self.ghostY) < 30 * self.unit and self.shake < 5 then self:Win() end
end

function PANEL:Paint(w, h)
	surface.SetDrawColor(0, 0, 0, 200)
	surface.DrawRect(0, 0, w, h)
	if self.flash > 0 then
		surface.SetDrawColor(140, 15, 15, 80 * self.flash)
		surface.DrawRect(0, 0, w, h)
	end

	surface.SetDrawColor(255, 255, 255, 180)
	surface.SetMaterial(matGhost)
	surface.DrawTexturedRectRotated(self.ghostX, self.ghostY, self.boneWidth, self.boneHeight, 0)

	local x, y = self.boneX, self.boneY
	if self.won then
		local k = 1 - math.exp(-(RealTime() - self.won) * 22)
		x, y = Lerp(k, x, self.ghostX), Lerp(k, y, self.ghostY)
	elseif self.shake > 0 then
		local s = self.shake * self.unit
		x, y = x + math.Rand(-s, s), y + math.Rand(-s, s)
	end
	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetMaterial(matMove)
	surface.DrawTexturedRectRotated(x, y, self.boneWidth, self.boneHeight, 0)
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