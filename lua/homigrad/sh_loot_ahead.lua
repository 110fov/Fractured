-- The first box, prop or gun of a kind to turn up in a round was read from the disk at that moment
-- (up to 400 ms for one). The server knows what can turn up: it writes the models down, and
-- homigrad/cl_preload.lua loads them on the loading screen.
local FILE = "fractured_loot_ahead.json"

if CLIENT then
	-- on somebody else's server: the list for the next time you join
	hook.Add("InitPostEntity", "hg_loot_ahead", function()
		timer.Simple(20, function()
			net.Start("hg_loot_ahead")
			net.SendToServer()
		end)
	end)
	net.Receive("hg_loot_ahead", function()
		local n = net.ReadUInt(16)
		local s = util.Decompress(net.ReadData(n), 200000)
		if s and istable(util.JSONToTable(s)) and s ~= file.Read(FILE, "DATA") then file.Write(FILE, s) end
	end)
	return
end

util.AddNetworkString("hg_loot_ahead")
local packed

local function ModelOf(class)
	local w = weapons.GetStored(class)
	if w then return w.WorldModel end
	local e = scripted_ents.GetStored(class)
	return e and e.t and (e.t.WorldModel or e.t.Model)
end

local function List()
	local seen, out = {}, {}
	local function Take(mdl)
		if not isstring(mdl) or seen[mdl] or mdl:sub(-4) ~= ".mdl" then return end
		seen[mdl] = true
		if file.Exists(mdl, "GAME") then out[#out + 1] = mdl end
	end
	for _, pool in ipairs({ hg.loot_boxes or {}, hg.props or {} }) do for mdl in pairs(pool) do Take(mdl) end end
	local function Walk(tab, deep)
		if not istable(tab) or deep > 5 then return end
		for _, v in pairs(tab) do if isstring(v) then Take(ModelOf(v)) else Walk(v, deep + 1) end end
	end
	for _, mode in pairs(zb and zb.modes or {}) do
		if istable(mode) then
			Walk(mode.LootTable, 1)
			for _, t in pairs(istable(mode.Types) and mode.Types or {}) do if istable(t) then Walk(t.LootTable, 1) end end
		end
	end
	-- (Fractured has no table: anything out of a bag)
	if hg.FracturedItem then
		for _ = 1, 1500 do
			local ok, class = pcall(hg.FracturedItem)
			if not ok then break end
			if isstring(class) then Take(ModelOf(class)) end
		end
	end
	table.sort(out)
	return out
end

hook.Add("InitPostEntity", "hg_loot_ahead", function()
	local s = util.TableToJSON(List())
	if s ~= file.Read(FILE, "DATA") then file.Write(FILE, s) end
	packed = util.Compress(s)
end)

net.Receive("hg_loot_ahead", function(_, ply)
	if ply.hgLootAhead or not packed or #packed > 60000 then return end
	ply.hgLootAhead = true
	if ply:IsListenServerHost() then return end -- (reads the same file)
	net.Start("hg_loot_ahead")
	net.WriteUInt(#packed, 16)
	net.WriteData(packed, #packed)
	net.Send(ply)
end)