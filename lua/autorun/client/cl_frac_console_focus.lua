-- Fractured: ~ developer console Backspace fix.
--
-- While a Lua text box holds keyboard focus, the engine console still gets
-- typed letters but Backspace / arrow keys go to the Lua box, so typos in the
-- console could not be deleted. The chat box kept focus after closing (fixed
-- in zchat too); this catches every other panel: whenever the console is open,
-- an open chat closes and any Lua keyboard focus is dropped.

local wasOpen = false

hook.Add("Think", "FRAC_ConsoleFocusFix", function()
	local open = gui.IsConsoleVisible()
	if open then
		if not wasOpen and hg and IsValid(hg.chat) and hg.chat.GetActive and hg.chat:GetActive() then
			hg.chat:SetActive(false)
		end
		local f = vgui.GetKeyboardFocus()
		if IsValid(f) then f:KillFocus() end
	end
	wasOpen = open
end)
