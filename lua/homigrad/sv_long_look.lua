-- Somebody who keeps looking at a person of their own sex for more than two minutes has a thought
-- about it. Looking away for a moment does not count, a wall between them does.

local SECS, AWAY, FAR = 120, 4, 900
local looks = {} -- [player] = { who, since when it adds up, last seen }

local function OnTheirFeet(ply) return ply:Alive() and not (ply.organism and ply.organism.otrub) end

local function LooksAt(ply)
	local tr = hg.eyeTrace and hg.eyeTrace(ply, FAR) or ply:GetEyeTrace()
	local eye, aim = tr and tr.StartPos or ply:EyePos(), ply:GetAimVector()
	local hit = tr and tr.Entity
	if IsValid(hit) and hit:IsRagdoll() and hg.RagdollOwner then hit = hg.RagdollOwner(hit) end
	if IsValid(hit) and hit:IsPlayer() and hit ~= ply then return hit end
	-- (nobody holds the crosshair on a moving person for two minutes: near them is looking at them)
	local at, old = nil, looks[ply] and looks[ply].who
	if IsValid(old) and OnTheirFeet(old) then
		local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(old) or old
		if not IsValid(body) then return end
		at = body:WorldSpaceCenter()
		local to = at - eye
		local d = to:Length()
		if d < FAR and aim:Dot(to / math.max(d, 1)) > 0.95 then
			local t = util.TraceLine({ start = eye, endpos = at, filter = { ply, ply.FakeRagdoll, old, body }, mask = MASK_OPAQUE })
			if not t.Hit then return old end
		end
	end
end

timer.Create("hg_long_look", 1, 0, function()
	local now = CurTime()
	for _, ply in ipairs(player.GetHumans()) do
		if not OnTheirFeet(ply) then looks[ply] = nil continue end
		local who = LooksAt(ply)
		local l = looks[ply]
		if IsValid(who) and OnTheirFeet(who) and ThatPlyIsFemale(who) == ThatPlyIsFemale(ply) then
			if not l or l.who ~= who then
				l = { who = who, n = 0, seen = now }
				looks[ply] = l
			end
			l.n, l.seen = l.n + 1, now
			if l.n > SECS and not l.said then
				l.said = true
				ply:Notify("God, they're so hot.", 600, "long_look", 0)
			end
		elseif l and now - l.seen > AWAY then
			looks[ply] = nil
		end
	end
end)

hook.Add("PlayerDisconnected", "hg_long_look", function(ply) looks[ply] = nil end)