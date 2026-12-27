-- Admin-only test commands to simulate being choked without a second player.
-- Engages the REAL choke state (rag.Strangler / rag.StrangleLocked on your fake
-- ragdoll, same flags weapon_hands_sh:StartChoke and the fiberwire set), so the
-- whole choke-escape system runs exactly as in a real choke:
--   - "STRUGGLE! PRESS E" HUD prompt and victim soundtrack on your client
--   - E to struggle-kick toward a placeholder prop (hg_chokeescape_debounce)
--   - chance per kick to break free (hg_chokeescape_chance), which also cleans
--     this simulation up through the normal BreakChoke path
--
-- Console:
--   hg_choke_sim        ragdoll yourself and get choked until you escape / stop
--   hg_choke_sim 15     same, but auto-releases after 15 seconds
--   hg_choke_sim_stop   release immediately and remove the placeholder
-- From the server console target a player: hg_choke_sim <name> [seconds]

local function Allowed(ply)
	-- server console (ply is NULL) is always allowed
	return not IsValid(ply) or ply:IsAdmin()
end

local STRANGLER_MODEL = "models/props_junk/Popcan01a.mdl"

local function StopSim(ply, chatMsg)
	local prop = ply.ChokeSimStrangler
	ply.ChokeSimStrangler = nil

	if timer.Exists("ChokeSim_" .. ply:EntIndex()) then
		timer.Remove("ChokeSim_" .. ply:EntIndex())
	end

	local rag = ply.FakeRagdoll
	if IsValid(rag) and (rag.StrangleLocked ~= nil or rag.Strangler ~= nil) then
		-- same cleanup path a real choke uses
		if hg and hg.BreakChoke then
			hg.BreakChoke(rag)
		else
			rag.Strangler = nil
			rag.StrangleLocked = nil
		end
		-- StartChoke stashed the old group; restore it like StopChoke does
		if rag._oldCollisionGroup then
			rag:SetCollisionGroup(rag._oldCollisionGroup)
			rag._oldCollisionGroup = nil
		end
	end

	if IsValid(prop) then
		prop:Remove()
	end

	if chatMsg and IsValid(ply) then
		ply:ChatPrint("[choke sim] released")
	end
end

-- escaping / dying / unfaking ends the simulation automatically, since the
-- escape path clears StrangleLocked without ever touching this file
hook.Add("Think", "ChokeSimCleanup", function()
	for _, ply in ipairs(player.GetAll()) do
		if ply.ChokeSimStrangler then
			local rag = ply.FakeRagdoll
			if not IsValid(rag) or rag.StrangleLocked ~= true then
				StopSim(ply)
			end
		end
	end
end)

local function ResolveVictim(ply, args)
	if IsValid(ply) then return ply end

	-- from the server console, match a player by (partial) name
	local name = args and args[1]
	if not name then return nil end
	for _, p in ipairs(player.GetAll()) do
		if p:Name():lower():find(name:lower(), 1, true) then return p end
	end
	return nil
end

concommand.Add("hg_choke_sim", function(ply, _, args)
	if not Allowed(ply) then return end

	if not (hg and hg.Fake) then
		print("hg_choke_sim: hg.Fake is unavailable (gamemode not loaded?)")
		return
	end

	local victim = ResolveVictim(ply, args)
	if not IsValid(victim) then
		print("hg_choke_sim: server console usage: hg_choke_sim <playername> [seconds]")
		return
	end

	if IsValid(victim.ChokeSimStrangler) then
		victim:ChatPrint("[choke sim] already running, use hg_choke_sim_stop first")
		return
	end

	if not victim:Alive() then
		victim:ChatPrint("[choke sim] you must be alive to start")
		return
	end

	-- ragdoll first, exactly like a real takedown would
	if not IsValid(victim.FakeRagdoll) then
		hg.Fake(victim)
	end

	local rag = victim.FakeRagdoll
	if not IsValid(rag) then
		victim:ChatPrint("[choke sim] failed to ragdoll")
		return
	end

	-- placeholder "strangler" floating in front of where you were looking,
	-- so the struggle kicks have a target like a real strangler would
	local forward = victim:GetAimVector()
	local origin = rag:GetPos() + vector_up * 25 + forward * 35

	local prop = ents.Create("prop_physics")
	if not IsValid(prop) then return end
	prop:SetModel(STRANGLER_MODEL)
	prop:SetPos(origin)
	prop:Spawn()
	prop:SetModelScale(2, 0) -- head-ish size so it reads as a person-shaped blob
	local phys = prop:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end

	prop:CallOnRemove("ChokeSimCleanup", function()
		if IsValid(victim) and victim.ChokeSimStrangler == prop then
			StopSim(victim)
		end
	end)

	-- the real choke state, same flags StartChoke sets
	if not rag._oldCollisionGroup then
		rag._oldCollisionGroup = rag:GetCollisionGroup()
	end
	rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	rag.Strangler = prop
	rag.StrangleLocked = true

	victim.ChokeSimStrangler = prop

	local seconds = tonumber(IsValid(ply) and args[1] or args[2])
	if seconds and seconds > 0 then
		timer.Create("ChokeSim_" .. victim:EntIndex(), seconds, 1, function()
			if IsValid(victim) and victim.ChokeSimStrangler == prop then
				StopSim(victim, true)
			end
		end)
	end

	local cvar = GetConVar("hg_chokeescape_chance")
	local pct = cvar and math.Round(cvar:GetFloat() * 100) or 3
	victim:ChatPrint(("[choke sim] choked! Press E repeatedly to struggle (%d%% escape chance per kick). hg_choke_sim_stop to release."):format(pct))
end, nil, "Simulate being choked (admin test). Optional arg: seconds before auto-release.")

concommand.Add("hg_choke_sim_stop", function(ply, _, args)
	if not Allowed(ply) then return end

	local victim = ResolveVictim(ply, args)
	if IsValid(victim) then
		if not victim.ChokeSimStrangler then
			if IsValid(ply) then ply:ChatPrint("[choke sim] not currently simulating") end
			return
		end
		StopSim(victim, true)
		return
	end

	-- console fallback with no name: stop every running simulation
	for _, p in ipairs(player.GetAll()) do
		if p.ChokeSimStrangler then StopSim(p, true) end
	end
end, nil, "Stop an hg_choke_sim simulation (admin test).")
