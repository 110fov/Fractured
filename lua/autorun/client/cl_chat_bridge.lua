-- /me, /it, /try and the others, sent by autorun/server/hg_chat_bridge.lua
net.Receive("hg_rp_line", function()
	local clr = net.ReadColor(false)
	chat.AddText(clr, net.ReadString())
end)