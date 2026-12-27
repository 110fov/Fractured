-- Lazarus sign + Lazarus phenomenon.
-- The sign is a brief decorticate arm raise/drop in a brain-dead body.
-- The phenomenon is a rare spontaneous heartbeat return in a still-living but
-- unconscious patient whose heart has stopped. It never revives the dead.

local cvSign = CreateConVar(
	"hg_lazarus_sign", "1", FCVAR_ARCHIVE,
	"Allow the Lazarus sign reflex on brain-dead bodies: 0 off, 1 on", 0, 1)

local cvPhenomenon = CreateConVar(
	"hg_lazarus_phenomenon", "1", FCVAR_ARCHIVE,
	"Allow the 2% Lazarus heartbeat restoration on cardiac arrest: 0 off, 1 on", 0, 1)

local BRAIN_DEAD = 0.9
local PHENOMENON_CHANCE = 0.02
local MAX_BRAIN = 0.4
local MAX_SKULL = 0.5

local function IsAdmin(ply)
	return not IsValid(ply) or ply:IsAdmin() or ply:IsSuperAdmin()
end

local function RagOf(owner)
	if not IsValid(owner) then return end
	if owner:IsRagdoll() then return owner end
	if IsValid(owner.FakeRagdoll) then return owner.FakeRagdoll end
	if owner.GetNWEntity then
		local death = owner:GetNWEntity("RagdollDeath")
		if IsValid(death) then return death end
	end
end

local function IsBrainDead(org)
	return org ~= nil
		and (org.brain or 0) >= BRAIN_DEAD
		and not org.headamputated
		and (org.otrub or org.alive == false)
end

-- Still alive, unconscious, heart stopped, and the brain is not destroyed.
local function CanRestoreHeartbeat(org)
	if not org or org.alive == false or org.headamputated then return false end
	if not org.otrub then return false end
	if not org.heartstop and (org.heartbeat or 0) > 0 then return false end
	if (org.brain or 0) >= MAX_BRAIN then return false end
	if (org.skull or 0) >= MAX_SKULL then return false end

	local owner = org.owner
	if IsValid(owner) and owner:IsPlayer() and not owner:Alive() then return false end

	return true
end

local function RestoreHeartbeat(org)
	if not CanRestoreHeartbeat(org) then return false end

	org.heartstop = false
	org.heartstoptime = nil
	org.heartbeat = math.max(org.heartbeat or 0, 48)
	org.pulse = math.max(org.pulse or 0, 60)
	org.hgLazarusHeartstopSeen = nil
	org.hgLazarusRestoreAt = nil

	return true
end

-- Reflex loop: brain-dead bodies can twitch multiple times.
hook.Add("Think", "hg_lazarus_sign", function()
	if not cvSign:GetBool() then return end

	local now = CurTime()
	for owner, org in pairs(hg.organism.list or {}) do
		if IsBrainDead(org) then
			org.hgLazarusNext = org.hgLazarusNext or (now + math.Rand(5, 12))

			if now >= org.hgLazarusNext then
				org.hgLazarusNext = now + math.Rand(8, 18)
				if math.random() < 0.4 then
					local rag = RagOf(owner)
					if IsValid(rag) and hg.PlayLazarusSign then
						hg.PlayLazarusSign(rag)
					end
				end
			end
		else
			org.hgLazarusNext = nil
		end
	end
end)

-- One 2% roll per cardiac arrest. If it succeeds, the heartbeat can return a
-- few seconds later, but only while the patient is still alive.
hook.Add("Think", "hg_lazarus_phenomenon", function()
	if not cvPhenomenon:GetBool() then return end

	local now = CurTime()
	for _, org in pairs(hg.organism.list or {}) do
		if CanRestoreHeartbeat(org) then
			if not org.hgLazarusHeartstopSeen then
				org.hgLazarusHeartstopSeen = true
				if math.random() < PHENOMENON_CHANCE then
					org.hgLazarusRestoreAt = now + math.Rand(4, 9)
				end
			end

			if org.hgLazarusRestoreAt and now >= org.hgLazarusRestoreAt then
				RestoreHeartbeat(org)
			end
		else
			org.hgLazarusHeartstopSeen = nil
			org.hgLazarusRestoreAt = nil
		end
	end
end)

local function FindTarget(ply, args)
	local name = args and args[2]
	if name and name ~= "" then
		name = string.lower(name)
		for _, candidate in ipairs(player.GetAll()) do
			if string.find(string.lower(candidate:Nick()), name, 1, true) then
				return candidate
			end
		end
	end

	if IsValid(ply) and ply:IsPlayer() then return ply end
	return player.GetAll()[1]
end

concommand.Add("hg_lazarus_sign", function(ply, _, args)
	if not IsAdmin(ply) then return end

	local target = FindTarget(ply, args)
	local rag = RagOf(target)
	if not IsValid(rag) then return end

	if hg.PlayLazarusSign then hg.PlayLazarusSign(rag) end
end)

concommand.Add("hg_lazarus_phenomenon", function(ply, _, args)
	if not IsAdmin(ply) then return end

	local target = FindTarget(ply, args)
	local org = IsValid(target) and target.organism
	if not org then return end

	if not RestoreHeartbeat(org) then
		if IsValid(ply) then ply:ChatPrint("[lazarus] target is not an unconscious, still-alive patient with a stopped heart and intact brain.") end
	end
end)
