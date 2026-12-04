-- ============================================================================
-- F6 admin abuse panel, server side. Every request is checked again here:
-- only superadmins (or groups that inherit from superadmin) can use it.
-- ============================================================================

util.AddNetworkString("zc_abuse_action")
util.AddNetworkString("zc_abuse_modes")

local EXTRA_GROUPS = {owner = true, founder = true, developer = true, superadmin = true}

local function HasAccess(ply)
	if not IsValid(ply) then return false end
	if ply:IsSuperAdmin() then return true end

	local group = ply:GetUserGroup()
	if EXTRA_GROUPS[group] then return true end
	if CAMI and CAMI.UsergroupInherits then
		local ok, inherits = pcall(CAMI.UsergroupInherits, group, "superadmin")
		if ok and inherits then return true end
	end
	return false
end

local function Log(ply, text)
	local msg = string.format("[abuse] %s (%s) %s", ply:Nick(), ply:SteamID(), text)
	print(msg)
	for _, admin in player.Iterator() do
		if admin ~= ply and HasAccess(admin) then admin:ChatPrint(msg) end
	end
end

local function Heal(ply)
	if hg and hg.organism and ply.organism then
		pcall(hg.organism.Clear, ply.organism)
	end
	ply:SetHealth(ply:GetMaxHealth())
	ply:Extinguish()
end

local LIMB_NAMES = {larm = "left arm", rarm = "right arm", lleg = "left leg", rleg = "right leg"}

local function OrgOf(ply)
	if not hg or not hg.organism or not ply:Alive() then return end
	return ply.organism
end

local function UnFake(ply)
	if IsValid(ply.FakeRagdoll) and hg and hg.FakeUp then
		pcall(hg.FakeUp, ply, true, true)
	end
end

local function SpotInFront(ply, dist)
	local tr = util.TraceHull({
		start = ply:EyePos(),
		endpos = ply:EyePos() + ply:GetAimVector() * dist,
		mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72),
		filter = ply,
	})
	return tr.HitPos
end

-- actions on the admin themselves
local SELF = {
	god = function(ply)
		if ply:HasGodMode() then ply:GodDisable() else ply:GodEnable() end
		return ply:HasGodMode() and "enabled god mode" or "disabled god mode"
	end,
	noclip = function(ply)
		UnFake(ply)
		local on = ply:GetMoveType() ~= MOVETYPE_NOCLIP
		ply:SetMoveType(on and MOVETYPE_NOCLIP or MOVETYPE_WALK)
		return on and "enabled noclip" or "disabled noclip"
	end,
	invisible = function(ply)
		local on = not ply:GetNoDraw()
		ply:SetNoDraw(on)
		ply:DrawShadow(not on)
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) then wep:SetNoDraw(on) end
		return on and "went invisible" or "became visible"
	end,
	heal = function(ply)
		Heal(ply)
		return "healed themself"
	end,
	speed = function(ply, arg)
		local mul = math.Clamp(tonumber(arg) or 1, 0.25, 5)
		ply:SetLaggedMovementValue(mul)
		return "set their speed to x" .. math.Round(mul, 2)
	end,
	give = function(ply, arg)
		arg = string.Trim(arg or "")
		if arg == "" or not weapons.GetStored(arg) and not scripted_ents.GetStored(arg) then
			ply:ChatPrint("[abuse] unknown weapon class: " .. arg)
			return
		end
		ply:Give(arg)
		return "gave themself " .. arg
	end,
}

-- actions on a chosen player
local TARGET = {
	heal = function(ply, t) Heal(t) return "healed " .. t:Nick() end,
	slay = function(ply, t) if t:Alive() then t:Kill() end return "slayed " .. t:Nick() end,
	respawn = function(ply, t)
		t:Spawn()
		return "respawned " .. t:Nick()
	end,
	ragdoll = function(ply, t)
		if not t:Alive() or not hg or not hg.Fake then return end
		if IsValid(t.FakeRagdoll) then
			UnFake(t)
			return "got " .. t:Nick() .. " up"
		end
		pcall(hg.Fake, t, nil, nil, true)
		return "ragdolled " .. t:Nick()
	end,
	freeze = function(ply, t)
		t:Freeze(not t:IsFrozen())
		return (t:IsFrozen() and "froze " or "unfroze ") .. t:Nick()
	end,
	bring = function(ply, t)
		UnFake(t)
		t:SetPos(SpotInFront(ply, 80))
		return "brought " .. t:Nick()
	end,
	["goto"] = function(ply, t)
		UnFake(ply)
		ply:SetPos(t:GetPos() + t:GetForward() * -60)
		return "went to " .. t:Nick()
	end,
	ignite = function(ply, t) t:Ignite(6) return "set " .. t:Nick() .. " on fire" end,
	launch = function(ply, t)
		UnFake(t)
		t:SetVelocity(Vector(math.Rand(-200, 200), math.Rand(-200, 200), 1100))
		return "launched " .. t:Nick()
	end,
	strip = function(ply, t)
		t:StripWeapons()
		t:Give("weapon_hands_sh")
		return "stripped " .. t:Nick()
	end,
	-- body (homigrad organism) -----------------------------------------------
	breaklimb = function(ply, t, arg)
		local org = OrgOf(t)
		if not org or not LIMB_NAMES[arg] or org[arg .. "amputated"] then return end
		local fn = hg.organism.input_list and hg.organism.input_list[arg .. "up"]
		if not fn then return end
		pcall(fn, org, 0, 1, DamageInfo())
		return "broke " .. t:Nick() .. "'s " .. LIMB_NAMES[arg]
	end,
	dislocate = function(ply, t, arg)
		local org = OrgOf(t)
		if not org or not LIMB_NAMES[arg] or org[arg .. "amputated"] then return end
		org[arg .. "dislocation"] = true
		org.painadd = (org.painadd or 0) + 35
		org.immobilization = (org.immobilization or 0) + 10
		t:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 75, 100, 1, CHAN_AUTO)
		timer.Simple(0, function() if IsValid(t) and hg.LightStunPlayer then hg.LightStunPlayer(t, 2) end end)
		return "dislocated " .. t:Nick() .. "'s " .. LIMB_NAMES[arg]
	end,
	amputate = function(ply, t, arg)
		local org = OrgOf(t)
		if not org or not hg.organism.AmputateLimb then return end
		local list = arg == "all" and {"larm", "rarm", "lleg", "rleg"} or {arg}
		local done = {}
		for _, limb in ipairs(list) do
			if LIMB_NAMES[limb] and not org[limb .. "amputated"] then
				local ok = pcall(hg.organism.AmputateLimb, org, limb)
				if ok and org[limb .. "amputated"] then done[#done + 1] = LIMB_NAMES[limb] end
			end
		end
		if #done == 0 then return end
		return "amputated " .. t:Nick() .. "'s " .. table.concat(done, ", ")
	end,
	spine = function(ply, t)
		local org = OrgOf(t)
		local list = org and hg.organism.input_list
		if not list then return end
		for i = 1, 3 do
			if org["spine" .. i] ~= 1 and list["spine" .. i] then
				pcall(list["spine" .. i], org, 0, 1, DamageInfo())
				return "broke " .. t:Nick() .. "'s spine (" .. i .. "/3)"
			end
		end
	end,
	concuss = function(ply, t)
		local org = OrgOf(t)
		if not org then return end
		org.disorientation = math.max(tonumber(org.disorientation) or 0, 6)
		org.consciousness = math.min(tonumber(org.consciousness) or 1, 0.55)
		org.shock = (tonumber(org.shock) or 0) + 20
		org.brain = math.min((tonumber(org.brain) or 0) + 0.02, 1)

		-- the same flash / ringing / sound a real head trauma gives
		local eye = t:EyePos()
		pcall(function()
			net.Start("headtrauma_flash")
				net.WriteVector(eye + t:EyeAngles():Forward() * 16)
				net.WriteFloat(0.8)
				net.WriteInt(2400, 20)
			net.Send(t)
		end)
		if t.PlayCustomTinnitus then pcall(t.PlayCustomTinnitus, t, "headhit.mp3") end
		pcall(function()
			net.Start("hg_play_client_sound_file")
				net.WriteString("concussion" .. math.random(1, 4) .. ".mp3")
			net.Send(t)
		end)
		t:ViewPunch(Angle(-20, math.Rand(-15, 15), math.Rand(-20, 20)))
		if hg.LightStunPlayer then pcall(hg.LightStunPlayer, t, 3) end
		return "concussed " .. t:Nick()
	end,
	lobotomize = function(ply, t)
		local org = OrgOf(t)
		if not org then return end
		org.brain = math.min((tonumber(org.brain) or 0) + 0.1, 1)
		local pct = math.Round(org.brain * 100)
		ply:ChatPrint("[abuse] " .. t:Nick() .. "'s brain damage: " .. pct .. "%" .. (org.brain >= 0.3 and " (passing out)" or ""))
		return "lobotomized " .. t:Nick() .. " (" .. pct .. "%)"
	end,
	knockout = function(ply, t)
		if not hg.StunPlayer then return end
		pcall(hg.StunPlayer, t, 8)
		return "knocked out " .. t:Nick()
	end,
	fixbody = function(ply, t)
		Heal(t)
		return "fixed " .. t:Nick() .. "'s body"
	end,

	give = function(ply, t, arg)
		arg = string.Trim(arg or "")
		if arg == "" or not weapons.GetStored(arg) and not scripted_ents.GetStored(arg) then
			ply:ChatPrint("[abuse] unknown weapon class: " .. arg)
			return
		end
		t:Give(arg)
		return "gave " .. t:Nick() .. " " .. arg
	end,
}

-- The round system picks the round after next while a round starts (from its random list or the
-- forced mode), and reads zb.nextround only when a round ends. A plain NextRound() is therefore lost
-- when it is set while no round is running, and the forced-mode convar wins over it. This puts the
-- choice where each round state actually reads it.
local function SetNextMode(ply, key, now)
	if not zb or not zb.GetMode or not isstring(key) or key == "" then return end
	if not zb:GetMode(key) then
		ply:ChatPrint("[abuse] unknown mode: " .. key)
		return
	end

	-- a forced mode would replace the pick at the next round start
	local force = GetConVar("zb_forcemode")
	if force and force:GetString() ~= "random" and force:GetString() ~= key then
		force:SetString("random")
		ply:ChatPrint("[abuse] force mode turned off so your pick is used")
	end

	if NextRound then NextRound(key) else zb.nextround = key end
	-- remembered until that mode actually starts: re-applied right before the round handover reads
	-- zb.nextround, so a queue sync / vote / list reroll in between can't replace it
	zb.AbusePickedMode = key

	local state = zb.ROUND_STATE
	if state == 0 then
		-- waiting for players / between rounds: the next round to start is zb.CROUND itself
		zb.CROUND = key
		zb.CROUND_MAIN = nil
	elseif now and state == 1 then
		zb:EndRound()
	end

	if zb.SendRoundListToClient then
		for _, admin in player.Iterator() do
			if admin:IsAdmin() then pcall(zb.SendRoundListToClient, admin) end
		end
	end

	ply:ChatPrint("[abuse] next round: " .. key .. ((now and state == 1) and " (starting now)" or ""))
	return (now and "started " or "set the next round to ") .. key
end

-- round / server actions
local ROUND = {
	endround = function(ply)
		if not zb or not zb.EndRound then return end
		if zb.ROUND_STATE ~= 1 then
			ply:ChatPrint("[abuse] no round is running")
			return
		end
		zb:EndRound()
		return "ended the round"
	end,
	-- "Set next": the chosen mode is played after the current round
	nextround = function(ply, arg)
		return SetNextMode(ply, arg, false)
	end,
	-- "Play now": the chosen mode starts right away (the current round is ended)
	playnow = function(ply, arg)
		return SetNextMode(ply, arg, true)
	end,
	respawnall = function(ply)
		for _, t in player.Iterator() do
			if not t:Alive() and t:Team() ~= TEAM_SPECTATOR then t:Spawn() end
		end
		return "respawned every dead player"
	end,
	healall = function(ply)
		for _, t in player.Iterator() do
			if t:Alive() then Heal(t) end
		end
		return "healed everyone"
	end,
	cleanup = function(ply)
		game.CleanUpMap()
		return "cleaned up the map"
	end,
}

net.Receive("zc_abuse_action", function(len, ply)
	if not HasAccess(ply) then return end

	local group = net.ReadString()
	local action = net.ReadString()
	local target = net.ReadEntity()
	local arg = net.ReadString()

	local result
	if group == "self" and SELF[action] then
		result = SELF[action](ply, arg)
	elseif group == "target" and TARGET[action] then
		if not IsValid(target) or not target:IsPlayer() then return end
		result = TARGET[action](ply, target, arg)
		-- push organism changes to the clients right away (HUD, broken-limb visuals, effects)
		if result and target.organism and hg and hg.send_organism then
			target.fullsend = true
			pcall(hg.send_organism, target.organism)
		end
	elseif group == "round" and ROUND[action] then
		result = ROUND[action](ply, arg)
	end

	if result then Log(ply, result) end
end)

-- EndRoundThink runs ZB_PreRoundStart and then reads zb.nextround for the new round
hook.Add("ZB_PreRoundStart", "zc_abuse_pickedmode", function()
	local key = zb.AbusePickedMode
	if key and zb:GetMode(key) then
		zb.nextround = key
	end
end)

-- the picked mode is running: forget it so later rounds go back to the normal rotation
hook.Add("ZB_StartRound", "zc_abuse_pickedmode", function()
	if zb.AbusePickedMode and zb.CROUND == zb.AbusePickedMode then
		zb.AbusePickedMode = nil
	end
end)

-- the panel asks for the list of round types for its "next round" picker
net.Receive("zc_abuse_modes", function(len, ply)
	if not HasAccess(ply) or not zb or not zb.modes then return end

	local seen, list = {}, {}
	local function add(name)
		if isstring(name) and name ~= "" and not seen[name] then
			seen[name] = true
			list[#list + 1] = name
		end
	end

	for name, mode in pairs(zb.modes) do
		if mode.SubModes then
			local ok, subs = pcall(mode.SubModes, mode)
			if ok and istable(subs) then
				for _, sub in pairs(subs) do add(sub) end
			end
		else
			add(name)
		end
	end
	table.sort(list)

	net.Start("zc_abuse_modes")
		net.WriteString(tostring(zb.CROUND or ""))
		net.WriteString(tostring(zb.AbusePickedMode or zb.nextround or ""))
		net.WriteUInt(math.min(#list, 255), 8)
		for i = 1, math.min(#list, 255) do net.WriteString(list[i]) end
	net.Send(ply)
end)
