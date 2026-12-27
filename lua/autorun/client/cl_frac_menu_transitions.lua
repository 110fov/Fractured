-- Fractured: smooth menu transitions.
--
-- Every menu that opens as a popup (MakePopup) fades in, and fades out when
-- it is removed or its window is closed, instead of snapping on and off.
-- One shared layer, so the ~85 menus in Fractured / ZCity (inventory,
-- equipment, loot, scoreboard, F6, loadouts, mode menus...) all get it.
--
-- While fading out a menu takes no mouse / keyboard input, and it is removed
-- for real when the fade ends (with a timer as a backstop). A second Remove
-- during the fade-out is ignored, the first one already removes it.
-- Panels that run their own alpha (chat) set panel.hgNoTransition = true.
--
-- Setting: Settings > UI > Menu transitions (hg_menu_transitions).
-- Test: menu_transition_test  (opens and closes a sample window)

local cv = CreateClientConVar("hg_menu_transitions", "1", true, false, "Fade menus in and out", 0, 1)

local FADE_IN = 0.16
local FADE_OUT = 0.12

-- small menus that should stay instant
local SKIP_CLASS = { DMenu = true, DMenuOption = true, DTooltip = true, DLabel = true, DTextEntry = true }

local PANEL = FindMetaTable("Panel")
if not PANEL then return end

-- keep the real functions across a lua refresh
hg = hg or {}
hg.MenuTransOrig = hg.MenuTransOrig or { MakePopup = PANEL.MakePopup, Remove = PANEL.Remove }
local origPopup, origRemove = hg.MenuTransOrig.MakePopup, hg.MenuTransOrig.Remove

local function Skip(p)
	if p.hgNoTransition then return true end
	local class = p.ClassName or (p.GetClassName and p:GetClassName())
	return class and SKIP_CLASS[class] or false
end

local function CanFadeOut(p)
	return cv:GetBool() and p.hgTransIn and not p.hgFadeDone and p:IsVisible() and p:GetAlpha() > 10
end

-- fade p out, then run done(p)
local function FadeOut(p, done)
	p.hgClosing = true
	p.hgPrevInput = { p:IsMouseInputEnabled(), p:IsKeyboardInputEnabled() }
	p:SetMouseInputEnabled(false)
	p:SetKeyboardInputEnabled(false)
	if p.KillFocus then p:KillFocus() end
	p:Stop()
	local finished = false
	local function finish()
		if finished or not IsValid(p) then return end
		finished = true
		p.hgFadeDone = true
		done(p)
	end
	p:AlphaTo(0, FADE_OUT, 0, finish)
	timer.Simple(FADE_OUT + 0.25, finish) -- hidden panels don't animate
end

function PANEL:MakePopup(...)
	local r = origPopup(self, ...)
	if cv:GetBool() and not self.hgTransIn and not Skip(self) then
		self.hgTransIn = true
		if hg.Kit and hg.Kit.Covered() then return r end -- opened behind the black sheet
		local target = self:GetAlpha()
		if target <= 10 then target = 255 end
		self:SetAlpha(0)
		self:AlphaTo(target, FADE_IN, 0)
	end
	return r
end

function PANEL:Remove(...)
	if self.hgClosing and not self.hgFadeDone then return end -- already fading out
	if CanFadeOut(self) then
		FadeOut(self, function(p) origRemove(p) end)
		return
	end
	return origRemove(self, ...)
end

-- DFrame:Close hides the window before removing it, so fade there first
local function WrapClose()
	local DF = vgui.GetControlTable and vgui.GetControlTable("DFrame")
	if not DF or DF.hgTransWrapped then return end
	DF.hgTransWrapped = true
	local origClose = DF.Close
	DF.Close = function(self, ...)
		if self.hgClosing and not self.hgFadeDone then return end
		if not CanFadeOut(self) then return origClose(self, ...) end
		local args = { ... }
		local prevAlpha = self:GetAlpha()
		FadeOut(self, function(p)
			origClose(p, unpack(args))
			-- a window that is only hidden (not deleted) must come back normal
			if IsValid(p) then
				p:SetAlpha(prevAlpha)
				p.hgClosing, p.hgFadeDone = nil, nil
				local inp = p.hgPrevInput
				if inp then
					p:SetMouseInputEnabled(inp[1])
					p:SetKeyboardInputEnabled(inp[2])
				end
			end
		end)
	end
end
WrapClose()
hook.Add("Initialize", "FracMenuTransitions", WrapClose)

-- Settings > UI
local function Register()
	if not (hg.settings and hg.settings.Add) then return false end
	hg.settings:Add({ category = "UI", convar = "hg_menu_transitions", title = "Menu transitions",
		desc = "Menus fade in and out instead of snapping open and shut.", type = "bool", order = 1 })
	return true
end
if not Register() then
	hook.Add("InitPostEntity", "FracMenuTransitions_Settings", function() Register() end)
end

concommand.Add("menu_transition_test", function()
	local f = vgui.Create("DFrame")
	f:SetSize(360, 180)
	f:Center()
	f:SetTitle("Menu transition test")
	f:MakePopup()
	local l = vgui.Create("DLabel", f)
	l:SetText("Closes by itself in 1.5 s (or press X).")
	l:SizeToContents()
	l:Center()
	timer.Simple(1.5, function() if IsValid(f) then f:Close() end end)
end)
