-- ============================================================================
-- Glass shards stuck in the body (client): thoughts and the Q menu.
-- The shards themselves are lodged entities and are drawn with the arrows
-- (entities/projectile_nonexplosive_base.lua). Server: sv_glass_shards.lua.
-- ============================================================================
if not CLIENT then return end

-- red like the pain thoughts (g/b = 0 keeps it red at any pain level)
local SHARD_COLOR = Color(255, 0, 0)

local THOUGHTS = {
	"There's glass in me..",
	"I can feel it stuck in me..",
	"Glass.. it's digging into me..",
	"There's a shard in me..",
	"I can feel it cutting me inside..",
}

local THOUGHTS_MANY = {
	"There's glass all over me..",
	"I'm covered in glass..",
	"There's glass everywhere..",
	"It's everywhere, I can feel it..",
}

net.Receive("hg_glass_shards_stuck", function()
	local mode = net.ReadUInt(2)
	local count = net.ReadUInt(4)

	-- mode 1: one was pulled out, the pain says enough
	local lp = LocalPlayer()
	if mode == 1 or count <= 0 or not IsValid(lp) or not lp.Notify then return end

	local list = count > 2 and THOUGHTS_MANY or THOUGHTS
	lp:Notify(list[math.random(#list)], 5, SHARD_COLOR)
end)

local function CountShards(org)
	local lodged = org and org.LodgedEntities
	if not istable(lodged) then return 0 end
	local count = 0
	for _, entry in pairs(lodged) do
		if istable(entry) and (entry.GlassShard
			or entry.takeent == "weapon_hg_glassshard" or entry.takeent == "weapon_hg_glassshard_taped"
			or (isstring(entry.model) and string.find(entry.model, "glass", 1, true) ~= nil)) then
			count = count + 1
		end
	end
	return count
end

local function AddOption(text, other, careful)
	hg.radialOptions[#hg.radialOptions + 1] = {
		function() RunConsoleCommand("hg_removeglassshard", "1", other, careful) end,
		text,
	}
end

hook.Add("radialOptions", "HG_GlassShards", function()
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then return end
	local org = lp.organism
	if not org or org.otrub or org.canmove == false or lp:GetNetVar("handcuffed", false) then return end

	if CountShards(org) > 0 then
		AddOption("Remove glass shard", "0", "0")
		AddOption("Carefully remove glass shard", "0", "1")
	end

	-- somebody you are looking at
	local tr = hg.eyeTrace(lp, 100)
	local ent = tr and tr.Entity
	if not IsValid(ent) or ent == lp or ent == lp.FakeRagdoll or CountShards(ent.organism) <= 0 then return end

	local name = ent.GetPlayerName and ent:GetPlayerName() or ""
	if (not name or name == "") and ent:IsPlayer() then name = ent:Nick() end
	if not name or name == "" then name = "Someone" end

	AddOption("Remove " .. name .. "'s glass shard", "1", "0")
	AddOption("Carefully remove " .. name .. "'s glass shard", "1", "1")
end)
