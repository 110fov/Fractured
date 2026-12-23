-- Ban/kick show: sound from the head -> head gib -> actual ULX ban/kick.
if not SERVER then return end

local BAN_SOUND = "homicideisagamemode.mp3"
local SNIPER_SOUND = "mosin/mosin_dist.wav"
local FALLBACK_SOUND_LENGTH = 9.0 -- homicideisagamemode.mp3 is 9s with a long silent intro
local AUDIO_END_BUFFER = 0.25 -- wait past the sound length so clients have finished it too
local COMPLETE_DELAY = 0.3 -- gib -> ban/kick
local SAFETY_MARGIN = 3 -- safety force happens this long after the audio ends

util.PrecacheSound(BAN_SOUND)
util.PrecacheSound(SNIPER_SOUND)
resource.AddFile("sound/" .. BAN_SOUND)

util.AddNetworkString("hg_funban_sound")
util.AddNetworkString("hg_funban_sound_stop")

local activeBySteamID = {}
local activeByPlayer = {}

local function IsValidPlayer(ply)
	return IsValid(ply) and ply:IsPlayer()
end

local function IsSameTarget(data)
	if not IsValidPlayer(data.target) then return false end
	if data.bot then return data.target:UserID() == data.userid end
	return data.target:SteamID() == data.steamid
end

local function Debug(str)
	print("[hg_funban] " .. tostring(str))
end

local function GetSoundLength()
	-- The ban track has ~5s of near-silence before the audible part. A wrong
	-- fallback would stop the sound and start the head gib before it is heard.
	if BAN_SOUND == "homicideisagamemode.mp3" then return FALLBACK_SOUND_LENGTH end

	-- hg.PrecacheSound parses the mp3 itself because SoundDuration is unreliable for mp3 on servers
	if hg and isfunction(hg.PrecacheSound) then
		hg.PrecacheSound(BAN_SOUND)

		local length = hg.precachedsounds and hg.precachedsounds[BAN_SOUND]
		if length and length > 0 then return length end
	end

	local length = SoundDuration(BAN_SOUND)
	if length and length > 0 then return length end

	Debug("could not read the length of " .. BAN_SOUND .. ", using fallback")
	return FALLBACK_SOUND_LENGTH
end

local function NotifyCaller(calling, str)
	if IsValidPlayer(calling) and ULib and ULib.tsayError then
		pcall(ULib.tsayError, calling, str, true)
	end
end

local function GetBody(ply)
	if not IsValidPlayer(ply) then return end

	if IsValid(ply.FakeRagdoll) then return ply.FakeRagdoll end
	if IsValid(ply.OldRagdoll) and ply.OldRagdoll:IsRagdoll() then return ply.OldRagdoll end
	if ply:Alive() then return ply end

	local ragdoll = ply:GetNWEntity("RagdollDeath")
	if IsValid(ragdoll) then return ragdoll end

	if IsValid(ply.RagdollDeath) then return ply.RagdollDeath end

	return ply
end

local function GetHeadBone(body)
	if not IsValid(body) then return end
	return body:LookupBone("ValveBiped.Bip01_Head1")
end

local function GetHeadPos(body)
	if not IsValid(body) then return end

	local bone = GetHeadBone(body)
	if bone then
		local matrix = body:GetBoneMatrix(bone)
		if matrix then return matrix:GetTranslation() end

		local pos = body:GetBonePosition(bone)
		if pos then return pos end
	end

	return body:WorldSpaceCenter()
end

local function IsHeadRemoved(body)
	if not IsValid(body) then return true end
	if body.noHead or body.headexploded then return true end

	local gibRemove = body.gibRemove
	local bone = GetHeadBone(body)
	if bone and gibRemove then
		local phys = body:TranslateBoneToPhysBone(bone)
		if phys and gibRemove[phys] then return true end
	end

	return false
end

local function StartHeadBeep(ply, duration)
	if not IsValidPlayer(ply) then return end

	-- Play on each client so the source follows the player locally. This avoids
	-- the server failing to precache the mp3 from the content addon.
	net.Start("hg_funban_sound")
		net.WriteEntity(ply)
		net.WriteString(BAN_SOUND)
		net.WriteUInt(180, 16)
		net.WriteFloat(duration or FALLBACK_SOUND_LENGTH)
		net.WriteFloat(math.Rand(0, math.pi * 2))
	net.Broadcast()

	return ply
end

local function StopHeadBeep(data)
	if IsValid(data.beep) then
		net.Start("hg_funban_sound_stop")
			net.WriteEntity(data.beep)
			net.WriteString(BAN_SOUND)
		net.Broadcast()
	end

	data.beep = nil
end

-- Same shot the Siege mode sniper takes, used when zb.SniperShot is unavailable.
local function FallbackSniperShot(ply)
	local body = GetBody(ply)
	if not IsValid(body) then return false end

	local target = GetHeadPos(body)
	if not target then return false end

	local filter = {body}
	if IsValidPlayer(ply) and ply ~= body then filter[#filter + 1] = ply end

	local src
	for i = 1, 12 do
		local ang = math.Rand(0, math.pi * 2)
		local dist = math.Rand(1200, 2500)
		local test = target + Vector(math.cos(ang) * dist, math.sin(ang) * dist, math.Rand(300, 900))

		local tr = util.TraceLine({start = test, endpos = target, mask = MASK_SHOT, filter = filter})
		if tr.Fraction >= 0.98 then
			src = test
			break
		end
	end

	src = src or target + Angle(0, math.Rand(0, 360), 0):Forward() * 64 + Vector(0, 0, 40)

	local world = game.GetWorld()
	world:FireLuaBullets({
		Attacker = world,
		Inflictor = world,
		Src = src,
		Dir = (target - src):GetNormal(),
		Damage = 180,
		Force = 60,
		Num = 1,
		Spread = vector_origin,
		Tracer = 1,
		AmmoType = ".338 Lapua Magnum",
		Penetration = 0,
		Diameter = 8.6,
		penetrated = 0,
		limit_ricochet = 0,
		dmgtype = DMG_BULLET,
		DisableLagComp = true,
		Distance = 8000
	})

	sound.Play(SNIPER_SOUND, src, 120, math.random(95, 105))

	return true
end

local function SniperShot(ply)
	-- reuse the exact Waco Siege shot (sv_criresp.lua), forced to the head
	if zb and isfunction(zb.SniperShot) then
		if pcall(zb.SniperShot, ply, true) then return true end
	end

	local ok, fired = pcall(FallbackSniperShot, ply)
	return ok and fired
end

local function MarkHeadExploded(rag)
	if not IsValid(rag) then return end

	rag.headexploded = true
	rag:SetNWBool("HG_HeadAmputated", true)
	rag:SetNWBool("HG_NoHead", true)
	rag:SetNWBool("HG_Amputated_head", true)
	local owner = rag.ply
	if IsValid(owner) and owner:IsPlayer()
		and (owner.FakeRagdoll == rag or (not owner:Alive() and owner:GetNWEntity("RagdollDeath") == rag)) then
		owner:SetNWBool("HG_HeadAmputated", true)
		owner:SetNWBool("HG_NoHead", true)
		owner:SetNWBool("HG_Amputated_head", true)
	end

	local org = rag.organism
	if org then
		org.headamputated = true

		hook.Run("hg_head_amputated", rag, org)

		if IsValid(org.owner) then
			org.owner.fullsend = true
		end

		if hg and hg.send_bareinfo then
			pcall(hg.send_bareinfo, org)
		end
	end
end

-- quiet = remove the head without the explosion sound/model
local function GibHeadBody(ply, quiet, attempt, steamid)
	if not IsValidPlayer(ply) then return end
	if steamid and ply:SteamID() ~= steamid then return end

	local rag = GetBody(ply)
	if IsValid(rag) and rag ~= ply and not IsHeadRemoved(rag) then
		local bone = GetHeadBone(rag)
		if bone and isfunction(Gib_Input) then
			pcall(Gib_Input, rag, bone, nil, quiet)
		end

		MarkHeadExploded(rag)
		return
	end

	-- the death ragdoll is not ready yet
	if attempt < 3 then
		timer.Simple(0.1, function()
			GibHeadBody(ply, quiet, attempt + 1, steamid)
		end)
	end
end

local function GibHeadNow(ply, quiet)
	if not IsValidPlayer(ply) then return end

	local steamid = ply:SteamID()
	local body = GetBody(ply)
	if IsValid(body) and IsHeadRemoved(body) then return end

	if not quiet and hg and hg.ExplodeHead then
		local ok = pcall(hg.ExplodeHead, ply)
		if ok then return end
	end

	if ply:Alive() then
		pcall(ply.Kill, ply)
	end

	timer.Simple(0, function()
		GibHeadBody(ply, quiet, 0, steamid)
	end)
end

local function GibHeadSniper(ply)
	if not IsValidPlayer(ply) then return end

	local steamid = ply:SteamID()
	local body = GetBody(ply)
	if IsValid(body) and IsHeadRemoved(body) then return end

	if not SniperShot(ply) then
		-- sniper could not fire, fall back to the regular gib so the head still comes off
		GibHeadNow(ply, false)
		return
	end

	-- the bullet may already have decapitated them, only finish the job if the head is still on
	timer.Simple(0.1, function()
		if IsValidPlayer(ply) and ply:SteamID() == steamid then
			GibHeadNow(ply, false)
		end
	end)
end

local function IsBanned(steamid)
	if not (ULib and ULib.bans) then return false end

	local ban = ULib.bans[steamid]
	if not ban then return false end

	local unban = tonumber(ban.unban)

	return not unban or unban == 0 or unban > os.time()
end

local function ClearActive(data)
	if data.steamid and activeBySteamID[data.steamid] == data then
		activeBySteamID[data.steamid] = nil
	end

	if activeByPlayer[data.target] == data then
		activeByPlayer[data.target] = nil
	end

	StopHeadBeep(data)
end

local ForceKick

local function ForceBan(data)
	if data.forced then return end

	if data.bot or (IsValidPlayer(data.target) and data.target:IsBot()) then
		data.bot = true
		ForceKick(data)
		return
	end

	if not (ULib and ULib.addBan) then return end
	if IsBanned(data.steamid) then return end

	data.forced = true

	local ok, err = pcall(ULib.addBan, data.steamid, data.minutes or 0, data.reason, data.name, data.calling)
	if not ok then Debug("force ban failed: " .. tostring(err)) end
end

ForceKick = function(data)
	if data.forced then return end
	if not IsSameTarget(data) then return end

	local target = data.target
	if not target:IsConnected() then return end

	if data.bot or target:IsBot() then
		data.bot = true
		data.forced = true

		local ok, err = pcall(target.Kick, target, data.reason or "Kicked")
		if not ok then Debug("force bot kick failed: " .. tostring(err)) end
		return
	end

	if not (ULib and ULib.kick) then return end

	data.forced = true

	local ok, err = pcall(ULib.kick, target, data.reason, data.calling)
	if not ok then Debug("force kick failed: " .. tostring(err)) end
end

local function Complete(data)
	if data.completed then return end
	data.completed = true

	StopHeadBeep(data)

	if data.kind == "ban" then
		if data.banid or IsSameTarget(data) then
			local ok, err = pcall(data.doComplete)
			if not ok then
				Debug("original command failed: " .. tostring(err))
				ForceBan(data)
			end
		else
			-- ULX needs the target entity, but they are gone, ban the steamid instead
			ForceBan(data)
		end
	elseif IsSameTarget(data) then
		local ok, err = pcall(data.doComplete)
		if not ok then Debug("original command failed: " .. tostring(err)) end
	end

	ClearActive(data)
end

local function Safety(data)
	if not data.gibbed and IsSameTarget(data) then
		data.gibbed = true

		pcall(GibHeadNow, data.target, false)
	end

	if data.kind == "ban" then
		ForceBan(data)
	else
		ForceKick(data)
	end

	data.completed = true
	ClearActive(data)
end

local function StartSequence(data)
	activeBySteamID[data.steamid] = data
	if IsValidPlayer(data.target) then activeByPlayer[data.target] = data end

	local soundLength = GetSoundLength()

	local ok, beep = pcall(StartHeadBeep, data.target, soundLength)
	data.beep = ok and beep or nil

	timer.Simple(soundLength + AUDIO_END_BUFFER, function()
		if data.completed then return end

		if not data.gibbed then
			data.gibbed = true

			if IsSameTarget(data) then
				pcall(GibHeadNow, data.target, false)
			end
		end

		timer.Simple(COMPLETE_DELAY, function()
			if not data.completed then Complete(data) end
		end)
	end)

	timer.Simple(soundLength + AUDIO_END_BUFFER + COMPLETE_DELAY + SAFETY_MARGIN, function()
		Safety(data)
	end)
end

-- Leaving while the show is still running skips the show and bans permanently.
local function PlayerLeftDuringBan(ply)
	local data = activeByPlayer[ply] or activeBySteamID[ply:SteamID()]
	if not data or data.completed then return end

	if data.kind == "ban" then
		data.minutes = 0
		ForceBan(data)
	end

	data.completed = true
	ClearActive(data)
end

hook.Add("PlayerDisconnected", "hg_funban_left", PlayerLeftDuringBan)

-- Public entry point for other punishment pipelines (see lua/autorun/goodjob.lua).
hg = hg or {}
hg.FunBan = hg.FunBan or {}
hg.FunBan.SniperShot = SniperShot
hg.FunBan.SniperHeadshot = GibHeadSniper

function hg.FunBan.Punish(ply, reason, minutes)
	if not IsValidPlayer(ply) then return false end
	if ply:IsListenServerHost() then return false end

	local isBot = ply:IsBot()
	if not isBot and not (ULib and ULib.addBan) then return false end

	local steamid = isBot and ("BOT_" .. ply:EntIndex()) or ply:SteamID()
	if activeBySteamID[steamid] then return false end

	local data = {
		kind = isBot and "kick" or "ban",
		bot = isBot,
		userid = isBot and ply:UserID() or nil,
		target = ply,
		steamid = steamid,
		name = ply:Name(),
		minutes = minutes or 0,
		reason = reason
	}

	if isBot then
		data.doComplete = function()
			if data.forced then return end
			data.forced = true

			if IsValidPlayer(ply) and ply:IsConnected() then
				local ok, err = pcall(ply.Kick, ply, reason or "Banned")
				if not ok then Debug("bot punish kick failed: " .. tostring(err)) end
			end
		end
	else
		data.doComplete = function() ForceBan(data) end
	end

	StartSequence(data)

	return true
end

local function BeginBan(calling, target, minutes, reason, original, banid, steamid)
	if not IsValidPlayer(target) then
		return original(calling, target, minutes, reason)
	end

	if target:IsListenServerHost() then
		return original(calling, target, minutes, reason)
	end

	local isBot = target:IsBot()
	steamid = isBot and ("BOT_" .. target:EntIndex()) or (steamid or target:SteamID())
	if activeBySteamID[steamid] then
		NotifyCaller(calling, "A funban is already in progress for " .. target:Nick() .. ".")
		return
	end

	local data = {
		kind = isBot and "kick" or "ban",
		bot = isBot,
		userid = isBot and target:UserID() or nil,
		target = target,
		steamid = steamid,
		name = target:Name(),
		calling = calling,
		minutes = minutes,
		reason = reason
	}

	if isBot then
		data.doComplete = function()
			if data.forced then return end
			data.forced = true

			if IsValidPlayer(target) and target:IsConnected() then
				local ok, err = pcall(target.Kick, target, reason or "Banned")
				if not ok then Debug("bot ban kick failed: " .. tostring(err)) end
			end
		end
	else
		data.doComplete = function()
			return original(calling, banid and steamid or target, minutes, reason)
		end
	end

	StartSequence(data)
end

local function BeginKick(calling, target, reason, original)
	if not IsValidPlayer(target) then
		return original(calling, target, reason)
	end

	if target:IsListenServerHost() then
		return original(calling, target, reason)
	end

	local isBot = target:IsBot()
	local steamid = isBot and ("BOT_" .. target:EntIndex()) or target:SteamID()
	if activeBySteamID[steamid] then
		NotifyCaller(calling, "A funban is already in progress for " .. target:Nick() .. ".")
		return
	end

	local data = {
		kind = "kick",
		bot = isBot,
		userid = isBot and target:UserID() or nil,
		target = target,
		steamid = steamid,
		name = target:Name(),
		calling = calling,
		reason = reason
	}

	if isBot then
		data.doComplete = function()
			if data.forced then return end
			data.forced = true

			if IsValidPlayer(target) and target:IsConnected() then
				local ok, err = pcall(target.Kick, target, reason or "Kicked")
				if not ok then Debug("bot kick failed: " .. tostring(err)) end
			end
		end
	else
		data.doComplete = function()
			return original(calling, target, reason)
		end
	end

	StartSequence(data)
end

local installed = false

local function TryInstall()
	if installed then return true end
	if not (istable(ulx) and ULib and ULib.cmds and ULib.cmds.translatedCmds) then return false end

	local banCmd = ULib.cmds.translatedCmds["ulx ban"]
	local kickCmd = ULib.cmds.translatedCmds["ulx kick"]
	local banidCmd = ULib.cmds.translatedCmds["ulx banid"]

	if not (banCmd and kickCmd) then return false end
	if banCmd.__hg_funban and kickCmd.__hg_funban then
		installed = true
		return true
	end

	if not banCmd.__hg_funban and isfunction(banCmd.fn) then
		local originalBan = banCmd.fn

		banCmd.__hg_funban = true
		banCmd.fn = function(calling, target, minutes, reason)
			return BeginBan(calling, target, minutes, reason, originalBan)
		end
	end

	if not kickCmd.__hg_funban and isfunction(kickCmd.fn) then
		local originalKick = kickCmd.fn

		kickCmd.__hg_funban = true
		kickCmd.fn = function(calling, target, reason)
			return BeginKick(calling, target, reason, originalKick)
		end
	end

	if banidCmd and not banidCmd.__hg_funban and isfunction(banidCmd.fn) then
		local originalBanid = banidCmd.fn

		banidCmd.__hg_funban = true
		banidCmd.fn = function(calling, steamid, minutes, reason)
			local target = isstring(steamid) and player.GetBySteamID(steamid) or nil

			if not IsValidPlayer(target) then
				return originalBanid(calling, steamid, minutes, reason)
			end

			return BeginBan(calling, target, minutes, reason, originalBanid, true, steamid)
		end
	end

	installed = true

	return true
end

if not TryInstall() then
	local attempts = 0

	timer.Create("hg_funban_install", 0.5, 0, function()
		attempts = attempts + 1

		if TryInstall() then
			timer.Remove("hg_funban_install")
			Debug("hooked ulx ban/kick.")
		elseif attempts >= 120 then
			timer.Remove("hg_funban_install")
			Debug("ULX not found, funban is disabled.")
		end
	end)
end


