-- Fractured MOTD: shown on join, !motd reopens it. The logo and you on the left, a
-- sheet of paper on the right with three pages. Continue unlocks after a short wait,
-- the first time only: whoever has been through it before can leave at once.
if SERVER then return end

local CLOSE_DELAY = 10
local READ = "frac_motd_read" -- kept on the player's own computer
local DISCORD = "https://discord.gg/XT4A8RMyJN"

local WELCOME = {
	"Fractured is a fork of Z-city that focuses on its players.",
	"We want to focus on making what our community wants, join the discord to suggest features, I (Dante) will probably make them.",
}

-- what it does, the command it is bound to (nil = fixed keys), what to press
local CONTROLS = {
	{ "Throw a knife", keys = "RMB + LMB", note = "With a knife in your hand" },
	{ "Choke someone", keys = "Alt + E", note = "On a ragdolled player" },
	{ "Charged push", keys = "E + left click", note = "Hold it, let go to push" },
	{ "Push on the floor", keys = "Middle mouse", note = "As a ragdoll, with your fists up" },
	{ "Read this again", keys = "!motd", note = "In the chat" },
}

local RULES = {
	{ "Free speech", "UNLESS you are making sexual remarks about / towards children, if you make references to real life events. For example, naming yourself after a shooter, pedophile, perpetrator of any other tragedy / act of terrorism other than this, you can say whatever you want. Ban length will depend on the severity of what has been said." },
	{ "Sprays", "Just be careful what you spray. I feel like I don't need to explain this as it should be common sense. Ban length will depend on the severity of the image." },
	{ "Targetting", "Just don't target people in general. If you are clipped targetting the same person 4 times and it's evident that you are targetting, you will be banned for just a day." },
	{ "Cheating", "You will get banned. Simple." },
	{ "Rdm", "Do whatever you want, karma deals with this." },
}

local PAGES = { "Welcome", "Controls", "Rules" }
local LOGO = Material("fractured/logo.png", "smooth mips")
local INK, INKSOFT = Color(26, 23, 21), Color(98, 89, 79)

local PANEL = {}

function PANEL:Init()
	local K = hg.Kit
	local U = K.U
	K.Fonts("FracMOTD", function(mk)
		mk("FracMOTD_Num", 66, 400, K.HEAD)
		mk("FracMOTD_Rule", 36, 400, K.HEAD)
		mk("FracMOTD_Body", 23, 400)
		mk("FracMOTD_Lead", 31, 400)
	end)
	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:MakePopup()
	self.Open, self.PageAt = RealTime(), RealTime() + 0.35
	self.Wait = cookie.GetNumber(READ, 0) == 1 and 0 or CLOSE_DELAY
	self.Page, self.Scroll, self.ScrollTo, self.MaxScroll = 1, 0, 0, 0
	self:SetAlpha(0)
	self:AlphaTo(255, 0.5, 0)
	local w, h = ScrW(), ScrH()
	self.Sheet = { x = math.floor(w * 0.43), y = U(150), w = math.floor(w * 0.57 - U(90)), h = h - U(150) - U(150) }

	local motd = self
	local x = self.Sheet.x
	for i, name in ipairs(PAGES) do
		local b = vgui.Create("DButton", self)
		b:SetText("")
		b.k = 0
		b:SetSize(K.TextW(name, "FracK_Head") + U(70), U(66))
		b:SetPos(x, U(70))
		x = x + b:GetWide() + U(6)
		b.Paint = function(s, bw, bh)
			local hot = s:IsHovered()
			if hot and not s.was then surface.PlaySound("ui/buttonrollover.wav") end
			s.was = hot
			s.k = K.To(s.k, (motd.Page == i and 1) or (hot and 0.35) or 0, 11)
			K.Painted(name, "FracK_Head", U(20), bh / 2, 0, K.Out(s.k), 1, hot and 236 or 176)
			return true
		end
		b.DoClick = function()
			if motd.Page == i then return end
			surface.PlaySound("shitty/tap_release.wav")
			motd.Page, motd.PageAt, motd.Scroll, motd.ScrollTo, motd.Seen = i, RealTime(), 0, 0, true
		end
	end

	local d = K.Button(self, { text = "Join the Discord", font = "FracK_Sub", click = function() gui.OpenURL(DISCORD) end })
	d:SetPos(U(72), h - U(110))

	local cont = vgui.Create("DButton", self)
	cont:SetText("")
	cont:SetSize(U(460), U(74))
	cont:SetPos(w - U(90) - U(460), h - U(122))
	cont.k = 0
	cont.Paint = function(s, bw, bh)
		local left = math.ceil(motd.Wait - (RealTime() - motd.Open))
		s.k = K.To(s.k, left <= 0 and s:IsHovered() and 1 or 0, 14)
		local dk = math.max(0, 1 - (RealTime() - (s.deny or 0)) / 0.35)
		K.Painted(left > 0 and ("Continue in " .. left) or "Continue", "FracK_Head", bw - U(28) + math.sin(RealTime() * 70) * U(8) * dk, bh / 2, 2, K.Out(s.k), 1, left > 0 and 130 or 236)
		return true
	end
	cont.DoClick = function(s)
		if not motd:CanClose() then s.deny = RealTime() return end
		surface.PlaySound("shitty/tap_release.wav")
		motd:Close()
	end
end

function PANEL:CanClose() return RealTime() - self.Open >= self.Wait end

function PANEL:Close()
	if self.Closing then return end
	self.Closing = true
	cookie.Set(READ, "1")
	self.OutAt = RealTime()
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	self:Stop()
	self:SetAlpha(255)
	-- the words along the edges go first, each its own way
	for _, b in ipairs(self:GetChildren()) do
		b:AlphaTo(0, 0.22, 0)
		b:MoveBy(b:GetX() < ScrW() * 0.4 and -hg.Kit.U(50) or hg.Kit.U(50), 0, 0.3, 0, 2.2)
	end
end

-- leaving: the sheet is swept off to the right, you lose the signal and step out to
-- the left, and the dark lifts off the game behind
local OUT = 1.05
function PANEL:Think()
	if self.OutAt and RealTime() - self.OutAt >= OUT then self:Remove() end
end

function PANEL:OnMouseWheeled(delta)
	self.ScrollTo = math.Clamp(self.ScrollTo - delta * hg.Kit.U(80), 0, self.MaxScroll)
	return true
end

function PANEL:OnKeyCodePressed(key)
	if (key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_SPACE) and self:CanClose() then self:Close() end
end

-- each page writes itself from x, y down, w wide, and returns where it ended.
-- A(n) is how far the n-th thing has faded in
local WRITE = {}

WRITE[1] = function(K, x, y, w, A)
	local U = K.U
	draw.SimpleText(K.Say("motd_hello", "Welcome to Fractured", 0.35, 0.7), "FracK_Title", x, y, Color(INK.r, INK.g, INK.b, 255 * A(1)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	y = y + U(112)
	local n = 1
	for _, para in ipairs(WELCOME) do
		for _, line in ipairs(K.Wrap(para, "FracMOTD_Lead", w)) do
			n = n + 1
			draw.SimpleText(line, "FracMOTD_Lead", x, y, Color(INK.r, INK.g, INK.b, 255 * A(n)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(42)
		end
		y = y + U(14)
	end
	y = y + U(34)
	n = n + 2
	draw.SimpleText("New here?", "FracMOTD_Rule", x, y, Color(150, 28, 24, 255 * A(n)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	y = y + U(50)
	for _, line in ipairs(K.Wrap("Look at the controls, then the rules. Friends and news are on the Discord.", "FracMOTD_Body", w)) do
		draw.SimpleText(line, "FracMOTD_Body", x, y, Color(INKSOFT.r, INKSOFT.g, INKSOFT.b, 255 * A(n + 1)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y + U(32)
	end
	return y
end

WRITE[2] = function(K, x, y, w, A)
	local U = K.U
	for i, c in ipairs(CONTROLS) do
		local a = 255 * A(i * 2)
		local keys, note = c.keys, c.note
		if c.bind then
			local key = input.LookupBinding(c.bind)
			-- not bound yet: say how
			keys = key and string.upper(key) or "Not bound"
			if not key then note = 'Console: bind "key" "' .. c.bind .. '"' end
		end
		draw.SimpleText(c[1], "FracMOTD_Rule", x, y, Color(INK.r, INK.g, INK.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(note, "FracMOTD_Body", x, y + U(42), Color(INKSOFT.r, INKSOFT.g, INKSOFT.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		-- the keys, painted at the end of the line
		local tw = K.TextW(keys, "FracK_Sub")
		K.Stroke(x + w - tw - U(64), y + U(8), tw * 1.12 + U(64), U(48), K.InOut((A(i * 2) - 0.2) / 0.8), 28, 25, 23, a)
		draw.SimpleText(keys, "FracK_Sub", x + w - U(34), y + U(32), Color(236, 231, 220, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		y = y + U(108)
	end
	return y
end

WRITE[3] = function(K, x, y, w, A)
	local U = K.U
	local n = 0
	for i, r in ipairs(RULES) do
		n = n + 1
		draw.SimpleText(tostring(i), "FracMOTD_Num", x + U(26), y - U(10), Color(158, 28, 24, 255 * A(n)), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText(r[1], "FracMOTD_Rule", x + U(76), y, Color(INK.r, INK.g, INK.b, 255 * A(n)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y + U(44)
		for _, line in ipairs(K.Wrap(r[2], "FracMOTD_Body", w - U(80))) do
			n = n + 0.6
			draw.SimpleText(line, "FracMOTD_Body", x + U(76), y, Color(62, 55, 49, 255 * A(n)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(30)
		end
		y = y + U(26)
	end
	return y
end

function PANEL:Paint(w, h)
	local K = hg.Kit
	local U = K.U
	local now = RealTime()
	local age = now - self.Open
	local out = self.OutAt and now - self.OutAt or 0 -- seconds since Continue
	local dark = 1 - K.InOut((out - 0.45) / 0.58)
	K.Ground(w, h, 0.2, 0.42, dark)

	-- you, looking back, under the logo
	local you = self.You or { span = 46, z = 52, look = true, nod = 1 }
	self.You = you
	local pk = K.InOut((age - 0.3) / 1.1)
	if pk > 0 then
		local go = math.Clamp(out / 0.8, 0, 1)
		local here = 1 - K.InOut((go - 0.25) / 0.6)
		K.Glow(w * 0.215, h * 0.58, w * 0.2, h * 0.5, 158, 28, 24, 44 * pk * here)
		-- turns away while the picture of you breaks up
		you.yaw = 16 - math.min(age, 30) * 0.4 + 46 * K.InOut(go)
		you.light = pk * 0.9 * (1 - 0.55 * go)
		if out <= 0 then
			you.blend = nil
			K.Person(0, U(210), w * 0.43, h - U(210), you)
		elseif here > 0.01 then
			you.blend = here
			K.PersonIn(0.95 * (1 - go * 0.9), 0, U(210), w * 0.43, h - U(210), you)
		end
		K.Grad("d", 0, h * 0.72, w, h * 0.28, 0, 0, 0, 235 * dark)
	end
	local words = 1 - K.InOut((out - 0.08) / 0.42)
	if not LOGO:IsError() and words > 0 then
		local lw = math.min(U(660), w * 0.36)
		local a = K.Out(age / 0.7)
		surface.SetMaterial(LOGO)
		surface.SetDrawColor(255, 255, 255, 255 * a * words)
		surface.DrawTexturedRect(U(70), U(54) + (1 - a) * U(26) - (1 - words) * U(22), lw, lw / 4)
		K.Glitch(U(70), U(54), lw, lw / 4, out > 0 and (1 - words) * words * 3 or math.max(0, 1 - age / 0.8))
	end
	draw.SimpleText(K.Say("motd_slogan", "As reality shatters around us", 0.5, 0.9), "FracK_Large", U(90), U(228), Color(196, 190, 180, 255 * K.Out((age - 0.4) / 0.4) * words), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- the sheet, swung a little as a page is turned
	local s = self.Sheet
	local t = now - self.PageAt
	local inK = K.Out(age / 0.6)
	local turn = 1 - K.Out(t / 0.35)
	-- pulled off the table: a hair back first, then away with everything on it
	local pull = math.Clamp(out / 0.62, 0, 1)
	local off = pull > 0 and (pull ^ 2.6 * (w - s.x + U(220)) - math.sin(math.min(pull * 2.4, 1) * math.pi) * U(16)) or 0
	if off ~= 0 then
		local m = Matrix()
		m:Translate(Vector(off, pull ^ 2 * U(46), 0))
		cam.PushModelMatrix(m, true)
		K.Tilt(self, s.x + s.w / 2, s.y + s.h / 2, 5 * pull ^ 2)
	end
	K.Tilt(self, s.x + s.w / 2, s.y + s.h / 2, 0.5 + 0.9 * turn, 1 - 0.012 * turn)
	K.Paper(s.x, s.y + (1 - inK) * U(60), s.w, s.h, 223, 217, 203, 255 * inK, 4 + self.Page * 3, 2.2)
	K.TiltEnd()

	local pad = U(62)
	local top, bottom = s.y + U(40), s.y + s.h - U(40)
	self.Scroll = K.To(self.Scroll, self.ScrollTo, 12)
	local lx, ly = self:LocalToScreen(s.x, top)
	render.SetScissorRect(lx + math.floor(off), ly, lx + s.w + math.ceil(math.max(off, 0)), ly + bottom - top + (off ~= 0 and U(40) or 0), true)
	local y0 = top + U(18) - self.Scroll
	local ok, y1 = pcall(WRITE[self.Page], K, s.x + pad, y0, s.w - pad * 2, function(n) return K.Out((t - 0.08 - n * 0.05) / 0.35) end)
	render.SetScissorRect(0, 0, 0, 0, false)
	if not ok then ErrorNoHaltWithStack(y1) y1 = y0 end
	self.MaxScroll = math.max(0, y1 - y0 + U(30) - (bottom - top))
	self.ScrollTo = math.min(self.ScrollTo, self.MaxScroll)
	-- more below: the paper darkens and says so
	if self.MaxScroll - self.Scroll > U(6) then
		K.Grad("d", s.x, bottom - U(60), s.w, U(62), 198, 190, 174, 255)
		draw.SimpleText("Scroll for more", "FracK_Note", s.x + s.w / 2, bottom + U(4), INKSOFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
	if off ~= 0 then K.TiltEnd() cam.PopModelMatrix() end
	K.Grain(0, 0, w, h, 5 * dark)
end

vgui.Register("MCityMOTD", PANEL, "EditablePanel")

local function OpenMOTD()
	if IsValid(MCityMOTDFrame) then MCityMOTDFrame:Remove() end
	if not (hg and hg.Kit) then return end
	MCityMOTDFrame = vgui.Create("MCityMOTD")
end

hook.Add("InitPostEntity", "OpenMCityMOTD", function()
	timer.Create("MCityMOTD_Open", 0.5, 0, function()
		if not IsValid(LocalPlayer()) or gui.IsGameUIVisible() or not (hg and hg.Kit) then return end
		timer.Remove("MCityMOTD_Open")
		OpenMOTD()
	end)
end)
concommand.Add("mcity_motd_test", OpenMOTD)

local function OpenMOTDCommand(ply, text)
	if ply ~= LocalPlayer() then return end
	if string.lower(string.Trim(text)) == "!motd" then
		OpenMOTD()
		return true
	end
end

hook.Add("OnPlayerChat", "MCityMOTDChatCommand", function(ply, text)
	return OpenMOTDCommand(ply, text)
end)

hook.Add("HG_OnPlayerCommand", "MCityMOTDHGCommand", function(ply, textTable)
	if not textTable or not textTable[1] then return end
	return OpenMOTDCommand(ply, textTable[1])
end)