-- Death thoughts use the same base Z-City notification renderer as every
-- other contextual thought. This file only hands the message to that system;
-- it deliberately owns no font, position, outline or draw hook.
if SERVER then return end

net.Receive("HGDeathThought", function()
	local msg = net.ReadString()
	local clr = net.ReadColor()

	do return end -- thoughts silenced for now (to be remade)
	if not msg or msg == "" then return end
	if hg and hg.CreateDeathThought then
		hg.CreateDeathThought(msg, clr)
	end
end)
