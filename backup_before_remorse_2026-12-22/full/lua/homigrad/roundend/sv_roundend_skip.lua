-- Round-end skip vote.
--
-- During the round-end screen (zb.ROUND_STATE == 3) every player can vote to
-- end it early. Once at least 60% of the humans online have voted, the round
-- end timer (zb.END_TIME, sv_roundsystem.lua) is pulled in so the normal fade
-- and next-round start run 1.6s later. Every mode ends on the same card
-- screen (lua/homigrad/roundend), so this covers all round-end screens.
--
-- Client: the button on the screen, or the console command hg_roundend_skip.
-- Admin check: hg_roundend_skip_status prints the current tally.

util.AddNetworkString("frac_re_skipvote")  -- client -> server: toggle my vote
util.AddNetworkString("frac_re_skipstate") -- server -> client: tally

local SKIP_FRACTION = 0.6
local SKIP_DELAY = 1.6 -- the round system starts its fade 1.5s before END_TIME
local MIN_SHOW = 10 -- the cards always get this long after the round, whatever the vote
local endedAt = 0

local votes = {}
local passed = false

local function InRoundEnd()
	return zb ~= nil and zb.ROUND_STATE == 3
end

local function Needed()
	return math.max(1, math.ceil(#player.GetHumans() * SKIP_FRACTION))
end

local function Count()
	local c = 0
	for ply in pairs(votes) do
		if IsValid(ply) then c = c + 1 else votes[ply] = nil end
	end
	return c
end

local function SendState(target)
	local c, need = Count(), Needed()
	local recipients = target and { target } or player.GetHumans()
	for _, ply in ipairs(recipients) do
		net.Start("frac_re_skipstate")
			net.WriteBool(InRoundEnd())
			net.WriteUInt(math.min(c, 255), 8)
			net.WriteUInt(math.min(need, 255), 8)
			net.WriteBool(passed)
			net.WriteBool(votes[ply] == true)
			net.WriteFloat(zb and zb.END_TIME or 0)
		net.Send(ply)
	end
end

local function ApplySkip()
	if not passed or not InRoundEnd() or not zb.END_TIME then return end
	local target = math.max(CurTime() + SKIP_DELAY, endedAt + MIN_SHOW)
	if zb.END_TIME > target then zb.END_TIME = target end
end

local function Check()
	if passed or not InRoundEnd() then return end
	if Count() >= Needed() then
		passed = true
		ApplySkip()
		PrintMessage(HUD_PRINTTALK, "Round end skipped by vote.")
	end
end

local function Reset()
	votes = {}
	passed = false
end

hook.Add("ZB_EndRound", "FracRoundEndSkip_Reset", function()
	Reset()
	endedAt = CurTime()
	-- after the stats (sv_roundend sends them at 0.4s), so the screen exists
	timer.Simple(0.5, function() SendState() end)
end)

-- END_TIME is only set on the think after EndRound. A vote that passes in
-- that window is applied as soon as the timer exists. Cheap: one comparison
-- per tick, and only while the round-end screen is up.
hook.Add("Think", "FracRoundEndSkip_Apply", function()
	if passed then
		if InRoundEnd() then
			ApplySkip()
		else
			Reset()
		end
	end
end)

net.Receive("frac_re_skipvote", function(_, ply)
	if not IsValid(ply) or ply:IsBot() then return end
	local now = CurTime()
	if (ply.FracSkipVoteNext or 0) > now then return end
	ply.FracSkipVoteNext = now + 0.4

	if not InRoundEnd() or passed then
		SendState(ply)
		return
	end

	if votes[ply] then votes[ply] = nil else votes[ply] = true end
	Check()
	SendState()
end)

hook.Add("PlayerDisconnected", "FracRoundEndSkip_Leave", function(ply)
	if not votes[ply] and not InRoundEnd() then return end
	votes[ply] = nil
	-- the player is still counted by player.GetHumans() during this hook
	timer.Simple(0, function()
		if not InRoundEnd() then return end
		Check()
		SendState()
	end)
end)

hook.Add("PlayerInitialSpawn", "FracRoundEndSkip_Join", function(ply)
	if not InRoundEnd() then return end
	timer.Simple(1, function()
		if InRoundEnd() then SendState() end
	end)
end)

concommand.Add("hg_roundend_skip_status", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local msg = string.format("[roundend skip] in round end: %s, votes %d / %d needed (%d humans), passed: %s, END_TIME in %.1fs",
		tostring(InRoundEnd()), Count(), Needed(), #player.GetHumans(), tostring(passed),
		(zb and zb.END_TIME or CurTime()) - CurTime())
	if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
end)
