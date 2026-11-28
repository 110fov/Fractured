--\\ Glass shards stuck in the body.
-- The server sends hg_glass_shards_stuck when shards get stuck in your body or
-- get pulled out of it. Shards are lodged entities (rendered like lodged
-- arrows), they hurt while stuck and the Q menu lets you pull them out of
-- yourself or out of whoever you are looking at.
-- red like the pain thoughts (g/b = 0 keeps it red at any pain level)
local SHARD_COLOR = Color(255, 0, 0)

-- personal self-thoughts shown when shards get stuck in your body
local STUCK_THOUGHTS = {
	"There's glass in me..",
	"I can feel it stuck in me..",
	"Glass.. it's digging into me..",
	"There's a shard in me..",
	"I can feel it cutting me inside..",
}

local STUCK_THOUGHTS_MANY = {
	"There's glass all over me..",
	"I'm covered in glass..",
	"There's glass everywhere..",
	"It's everywhere, I can feel it..",
}

net.Receive("hg_glass_shards_stuck", function()
	local mode = net.ReadUInt(2)
	local count = net.ReadUInt(4)

	local lp = LocalPlayer()
	if not IsValid(lp) or count <= 0 then return end

	-- no message when someone pulls a shard out of you

	if mode != 1 then
		-- personal thoughts instead of a system message, as if the player
		-- is thinking it to themselves
		local msg
		if count > 1 then
			msg = STUCK_THOUGHTS_MANY[math.random(#STUCK_THOUGHTS_MANY)]
		else
			msg = STUCK_THOUGHTS[math.random(#STUCK_THOUGHTS)]
		end

		lp:Notify(msg, 5, SHARD_COLOR)
	end
end)

--\\ Radial menu: pull glass shards out.
local function HasGlassShards(org)
	local lodged = org and org.LodgedEntities
	if not lodged then return false end

	for i = 1, #lodged do
		local settings = lodged[i]
		if istable(settings) then
			if settings.GlassShard then return true end
			if settings.takeent == "weapon_hg_glassshard" or settings.takeent == "weapon_hg_glassshard_taped" then return true end
			if isstring(settings.model) and string.find(settings.model, "glass", 1, true) != nil then return true end
		end
	end

	return false
end

hook.Add("radialOptions", "HG_GlassShards", function()
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() or not lp.organism then return end

	-- your own shards
	if HasGlassShards(lp.organism) then
		hg.radialOptions[#hg.radialOptions + 1] = {
			function()
				RunConsoleCommand("hg_removeglassshard", 1, 0)
			end,
			"Remove glass shard"
		}
	end

	-- pull a shard out of whoever you are looking at (interacting with them)
	local ent = hg.eyeTrace(lp).Entity

	if IsValid(ent) and ent != lp and ent.organism and HasGlassShards(ent.organism) then
		local name = ent:GetPlayerName()
		if name == "" and ent:IsPlayer() then name = ent:Nick() end

		hg.radialOptions[#hg.radialOptions + 1] = {
			function()
				RunConsoleCommand("hg_removeglassshard", 1, 1)
			end,
			"Remove " .. name .. "'s glass shard"
		}
	end
end)
