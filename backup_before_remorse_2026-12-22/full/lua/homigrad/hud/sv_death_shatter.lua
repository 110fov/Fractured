-- The cracked glass death screen (cl_death_shatter.lua) tells the server when
-- its white flash is over. The client has already left the body and is
-- spectating by then; here we respawn the player straight away, but only
-- where the gamemode would let them respawn anyway (the lobby / free play,
-- zb.ROUND_STATE 0). Mid-round modes keep their own respawn rules and timers.

util.AddNetworkString("FracDeath_Done")

local MIN_DEAD = 2 -- the flash ends ~2.75s after death; refuse anything sooner

hook.Add("PlayerDeath", "FracDeathShatter", function(ply)
	ply.fracDeathAt = CurTime()
end)

net.Receive("FracDeath_Done", function(_, ply)
	if not IsValid(ply) or ply:Alive() then return end
	local died = ply.fracDeathAt
	if not died or CurTime() - died < MIN_DEAD then return end
	if ply.fracDeathHandled == died then return end -- one respawn per death
	ply.fracDeathHandled = died

	if not (zb and zb.ROUND_STATE == 0) then return end
	if ply:Team() == TEAM_SPECTATOR then return end
	if ply.CanSpawn and not ply:CanSpawn() then return end
	local noRespawn = GetConVar("hg_norespawn")
	if noRespawn and noRespawn:GetBool() then return end

	ply:Spawn()
end)
