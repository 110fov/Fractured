-- ============================================================================
-- F6 admin abuse panel, server side. Every request is checked again here:
-- superadmins can do everything, admins and operators what their rank is given in
-- autorun/sh_zc_abuse_ranks.lua.
-- ============================================================================

util.AddNetworkString("zc_abuse_action")
util.AddNetworkString("zc_abuse_modes")
util.AddNetworkString("frac_announce")

-- the banner across the top of everyone's screen (cl_zc_abusepanel draws it)
local function FracAnnounce(ply, text, noChat)
	text = string.sub(string.Trim(text or ""), 1, 200)
	if text == "" then return end
	local name = IsValid(ply) and ply:Nick() or "Server"
	net.Start("frac_announce")
		net.WriteEntity(IsValid(ply) and ply or NULL)
		net.WriteString(IsValid(ply) and (ply:SteamID64() or "") or "")
		net.WriteString(name)
		net.WriteString(text)
	net.Broadcast()
	if not noChat then PrintMessage(HUD_PRINTTALK, "[Announcement] " .. name .. ": " .. text) end
end
hg = hg or {}
hg.FracAnnounce = FracAnnounce

-- ulx csay shows the same banner instead of plain centre text. ULib tells us
-- who ran the command just before ulx.csay calls ULib.csay for everyone.
local csayBy
hook.Add("ULibCommandCalled", "FracAnnounce_Csay", function(ply, cmd)
	if cmd == "ulx csay" then csayBy = { ply = ply, t = CurTime() } end
end)
local function WrapCsay()
	if not ULib or not ULib.csay or ULib.FracCsayWrapped then return end
	ULib.FracCsayWrapped = true
	local orig = ULib.csay
	ULib.csay = function(ply, msg, color, duration, fade, ...)
		if ply == nil and isstring(msg) and csayBy and CurTime() - csayBy.t < 1 then
			local by = csayBy.ply
			csayBy = nil
			FracAnnounce(by, msg, true) -- ulx already logs it in chat
			return
		end
		return orig(ply, msg, color, duration, fade, ...)
	end
end
WrapCsay()
hook.Add("Initialize", "FracAnnounce_WrapCsay", WrapCsay)
hook.Add("InitPostEntity", "FracAnnounce_WrapCsay", WrapCsay)
timer.Simple(5, WrapCsay)

if not hg.F6Level then include("autorun/sh_zc_abuse_ranks.lua") end
-- the ones who can do everything; they are told what the others do
local function HasAccess(ply) return hg.F6Level(ply) >= 3 end

local function Log(ply, text, group, action, target)
	local msg = string.format("[abuse] %s (%s) %s", ply:Nick(), ply:SteamID(), text)
	print(msg)
	for _, admin in player.Iterator() do
		if admin ~= ply and HasAccess(admin) then admin:ChatPrint(msg) end
	end

	-- the owner's admin log (lua/homigrad/adminlog/sv_adminlog.lua). With ULib
	-- installed, kicks and bans are recorded by ULib's own hooks (with the reason).
	local AL = hg and hg.AdminLog
	if AL and AL.Add and not ((action == "kick" or action == "ban") and ULib) then
		local t = (group == "target" and IsValid(target)) and target or (group == "self" and ply or nil)
		xpcall(AL.Add, ErrorNoHaltWithStack, {
			actor = ply, target = t, action = text, key = action,
			source = "F6 panel (" .. tostring(group) .. ")",
		})
	end
end

local function Heal(ply)
	if hg and hg.organism and ply.organism then
		pcall(hg.organism.Clear, ply.organism)
	end
	ply:SetHealth(ply:GetMaxHealth())
	ply:Extinguish()
end

local END_NAMES = {lhand = "left hand", rhand = "right hand", lfoot = "left foot", rfoot = "right foot", lshoulder = "left arm at the shoulder", rshoulder = "right arm at the shoulder", lthigh = "left leg at the thigh", rthigh = "right leg at the thigh"}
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

local function AimPoint(ply)
	local tr = util.TraceLine({ start = ply:EyePos(), endpos = ply:EyePos() + ply:GetAimVector() * 8000, filter = ply })
	return tr.HitPos + tr.HitNormal * 20
end

-- The game itself resets most of these (the body system, spawning, the movement
-- code), so what an admin set is remembered and put back by the timer below.
local function ToggleInvisible(t)
	local on = not t.zcInvisible
	t.zcInvisible = on or nil
	t:SetNWBool("zc_invisible", on)
	t:SetNoDraw(on)
	t:DrawShadow(not on)
	local wep = t:GetActiveWeapon()
	if IsValid(wep) then wep:SetNoDraw(on) end
	if not on and IsValid(t.FakeRagdoll) then t.FakeRagdoll:SetNoDraw(false) end
	return on
end

local function ApplyView(t, s)
	t:SetViewOffset(Vector(0, 0, 64 * s))
	t:SetViewOffsetDucked(Vector(0, 0, 38 * s))
end

local function SetScale(t, s)
	s = math.Clamp(s, 0.3, 3)
	t:SetModelScale(s, 0.25)
	if not IsValid(t.FakeRagdoll) then ApplyView(t, s) end
	t.zcScale = s
end

-- The engine's god mode alone did nothing: wounds, bleeding and pain come from
-- the body system, which has its own switch.
local function SetGod(t, on)
	t.zcGod = on or nil
	t:SetNWBool("zc_god", on)
	if on then
		if t:Alive() then Heal(t) end
		t:GodEnable()
	else
		t:GodDisable()
	end
	if t.organism then t.organism.godmode = on or nil end
	return on
end
local function IsGod(t) return t.zcGod or t:HasGodMode() end

local function SetSpeed(t, v)
	t.zcSpeed = v ~= 1 and v or nil
	t:SetLaggedMovementValue(v)
end

local function SetGrav(t, v)
	t.zcGravity = v ~= 1 and v or nil
	t:SetGravity(v)
end

-- a multiplier on the game's jump: the movement code sets the jump power itself
-- every tick, the Move hook below comes after it
local function SetJump(t, power)
	t:SetNWFloat("zc_jumpmul", power / (DEFAULT_JUMP_POWER or 200))
end

local function ResetPlayer(t)
	SetSpeed(t, 1)
	SetGrav(t, 1)
	SetJump(t, DEFAULT_JUMP_POWER or 200)
	SetScale(t, 1)
	t.zcScale = nil
	if t.zcInvisible then ToggleInvisible(t) end
	if IsGod(t) then SetGod(t, false) end
	t.zcInfAmmo, t.zcNoFall = nil, nil
	t:SetNWBool("zc_infammo", false)
	t:SetNWBool("zc_nofall", false)
	t:Freeze(false)
end

local function RefillAmmo(t)
	for _, wep in ipairs(t:GetWeapons()) do
		local ammo = wep:GetPrimaryAmmoType()
		if ammo and ammo >= 0 then
			t:GiveAmmo(math.max(wep:GetMaxClip1(), 30) * 4, ammo, true)
			if wep:GetMaxClip1() > 0 then wep:SetClip1(wep:GetMaxClip1()) end
		end
	end
end

local function Strip(t)
	t:StripWeapons()
	t:Give("weapon_hands_sh")
end

local function Boom(pos, owner)
	local ex = ents.Create("env_explosion")
	if not IsValid(ex) then return end
	ex:SetPos(pos)
	ex:SetOwner(owner)
	ex:SetKeyValue("iMagnitude", "180")
	ex:Spawn()
	ex:Fire("Explode", "", 0)
end

-- actions on the admin themselves
local SELF = {
	god = function(ply)
		return SetGod(ply, not IsGod(ply)) and "enabled god mode" or "disabled god mode"
	end,
	noclip = function(ply)
		UnFake(ply)
		local on = ply:GetMoveType() ~= MOVETYPE_NOCLIP
		ply:SetMoveType(on and MOVETYPE_NOCLIP or MOVETYPE_WALK)
		return on and "enabled noclip" or "disabled noclip"
	end,
	invisible = function(ply)
		return ToggleInvisible(ply) and "went invisible" or "became visible"
	end,
	heal = function(ply)
		Heal(ply)
		return "healed themself"
	end,
	speed = function(ply, arg)
		local mul = math.Clamp(tonumber(arg) or 1, 0.25, 5)
		SetSpeed(ply, mul)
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
	infammo = function(ply)
		ply.zcInfAmmo = not ply.zcInfAmmo
		ply:SetNWBool("zc_infammo", ply.zcInfAmmo)
		return ply.zcInfAmmo and "turned on infinite ammo" or "turned off infinite ammo"
	end,
	nofall = function(ply)
		ply.zcNoFall = not ply.zcNoFall
		ply:SetNWBool("zc_nofall", ply.zcNoFall)
		return ply.zcNoFall and "turned off their fall damage" or "turned their fall damage back on"
	end,
	gravity = function(ply, arg)
		local g = math.Clamp(tonumber(arg) or 1, 0.1, 2)
		SetGrav(ply, g)
		return "set their gravity to x" .. math.Round(g, 2)
	end,
	jump = function(ply, arg)
		local j = math.Clamp(tonumber(arg) or 200, 0, 1000)
		SetJump(ply, j)
		return "set their jump power to " .. math.Round(j)
	end,
	scale = function(ply, arg)
		SetScale(ply, tonumber(arg) or 1)
		return "set their size to x" .. math.Round(ply.zcScale, 2)
	end,
	respawn = function(ply)
		ply:Spawn()
		return "respawned themself"
	end,
	tpaim = function(ply)
		UnFake(ply)
		ply:SetPos(AimPoint(ply))
		return "teleported to where they were looking"
	end,
	ammo = function(ply)
		RefillAmmo(ply)
		return "refilled their ammo"
	end,
	strip = function(ply)
		Strip(ply)
		return "stripped themself"
	end,
	reset = function(ply)
		ResetPlayer(ply)
		return "reset their speed, gravity, jump, size and toggles"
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
		arg = hg.LimbOfEnd[arg] or arg -- a hand chosen: its arm
		local org = OrgOf(t)
		if not org or not LIMB_NAMES[arg] or org[arg .. "amputated"] then return end
		local fn = hg.organism.input_list and hg.organism.input_list[arg .. "up"]
		if not fn then return end
		pcall(fn, org, 0, 1, DamageInfo())
		return "broke " .. t:Nick() .. "'s " .. LIMB_NAMES[arg]
	end,
	dislocate = function(ply, t, arg)
		arg = hg.LimbOfEnd[arg] or arg -- a hand chosen: its arm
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
		if arg == "torso" then
			if not hg.RipBody or not hg.RipBody(t) then return end
			return "split " .. t:Nick() .. " in half"
		end
		local list = arg == "all" and {"larm", "rarm", "lleg", "rleg"} or {arg}
		local done = {}
		for _, limb in ipairs(list) do
			local whole = hg.LimbOfEnd[limb] or hg.LimbOfHigh[limb] or limb
			if (LIMB_NAMES[limb] or END_NAMES[limb]) and (not org[whole .. "amputated"] or whole == limb and org[limb .. "cut"] or hg.LimbOfHigh[limb] and not org[whole .. "high"]) then
				local ok = pcall(hg.organism.AmputateLimb, org, limb)
				if ok and org[whole .. "amputated"] then done[#done + 1] = LIMB_NAMES[limb] or END_NAMES[limb] end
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
		local org = OrgOf(t)
		if not org or not hg.StunPlayer then return end
		pcall(hg.StunPlayer, t, 8)
		org.unconUntil = math.max(org.unconUntil or 0, CurTime() + 12) -- really out, not only on the floor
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

	-- more ----------------------------------------------------------------------
	slap = function(ply, t)
		UnFake(t)
		t:SetVelocity(Vector(math.Rand(-350, 350), math.Rand(-350, 350), math.Rand(200, 350)))
		t:ViewPunch(Angle(math.Rand(-20, 20), math.Rand(-30, 30), math.Rand(-20, 20)))
		t:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 75, math.random(95, 110))
		return "slapped " .. t:Nick()
	end,
	tpaim = function(ply, t)
		UnFake(t)
		t:SetPos(AimPoint(ply))
		return "sent " .. t:Nick() .. " to where they were looking"
	end,
	swap = function(ply, t)
		if t == ply then return end
		UnFake(ply) UnFake(t)
		local a, b = ply:GetPos(), t:GetPos()
		ply:SetPos(b) t:SetPos(a)
		return "swapped places with " .. t:Nick()
	end,
	explode = function(ply, t)
		Boom(t:GetPos() + Vector(0, 0, 20), ply)
		if t:Alive() then t:Kill() end
		return "exploded " .. t:Nick()
	end,
	implode = function(ply, t)
		if not hg.Implode or not hg.Implode(t, ply) then return end
		return "imploded " .. t:Nick()
	end,
	pigeons = function(ply, t)
		if not hg.Pigeons or not hg.Pigeons(t, ply) then return end
		return "sent the pigeons after " .. t:Nick()
	end,
	rocket = function(ply, t)
		if not t:Alive() then return end
		UnFake(t)
		t:SetVelocity(Vector(0, 0, 1800))
		t:Ignite(3)
		t:EmitSound("weapons/rpg/rocketfire1.wav", 90)
		timer.Simple(1.3, function()
			if not IsValid(t) then return end
			Boom(t:GetPos(), ply)
			if t:Alive() then t:Kill() end
		end)
		return "turned " .. t:Nick() .. " into a rocket"
	end,
	blind = function(ply, t)
		t:ScreenFade(SCREENFADE.IN, color_black, 2, 6)
		return "blinded " .. t:Nick()
	end,
	ammo = function(ply, t)
		RefillAmmo(t)
		return "refilled " .. t:Nick() .. "'s ammo"
	end,
	god = function(ply, t)
		return (SetGod(t, not IsGod(t)) and "gave god mode to " or "took god mode from ") .. t:Nick()
	end,
	infammo = function(ply, t)
		t.zcInfAmmo = not t.zcInfAmmo
		t:SetNWBool("zc_infammo", t.zcInfAmmo)
		return (t.zcInfAmmo and "gave infinite ammo to " or "took infinite ammo from ") .. t:Nick()
	end,
	speed = function(ply, t, arg)
		local v = math.Clamp(tonumber(arg) or 1, 0.25, 5)
		SetSpeed(t, v)
		return "set " .. t:Nick() .. "'s speed to x" .. math.Round(v, 2)
	end,
	jump = function(ply, t, arg)
		local v = math.Clamp(tonumber(arg) or 200, 0, 1000)
		SetJump(t, v)
		return "set " .. t:Nick() .. "'s jump power to " .. math.Round(v)
	end,
	gravity = function(ply, t, arg)
		local v = math.Clamp(tonumber(arg) or 1, 0.1, 2)
		SetGrav(t, v)
		return "set " .. t:Nick() .. "'s gravity to x" .. math.Round(v, 2)
	end,
	reset = function(ply, t)
		ResetPlayer(t)
		return "reset " .. t:Nick() .. "'s speed, gravity, jump, size and toggles"
	end,
	invisible = function(ply, t)
		return (ToggleInvisible(t) and "made " .. t:Nick() .. " invisible" or "made " .. t:Nick() .. " visible")
	end,
	shrink = function(ply, t)
		SetScale(t, (t.zcScale or 1) < 1 and 1 or 0.5)
		return "set " .. t:Nick() .. "'s size to x" .. t.zcScale
	end,
	grow = function(ply, t)
		SetScale(t, (t.zcScale or 1) > 1 and 1 or 1.8)
		return "set " .. t:Nick() .. "'s size to x" .. t.zcScale
	end,
	mute = function(ply, t)
		t.zcAbuseMuted = not t.zcAbuseMuted
		t:SetNWBool("zc_muted", t.zcAbuseMuted)
		return (t.zcAbuseMuted and "muted " or "unmuted ") .. t:Nick()
	end,
	gag = function(ply, t)
		t.zcAbuseGagged = not t.zcAbuseGagged
		t:SetNWBool("zc_gagged", t.zcAbuseGagged)
		return (t.zcAbuseGagged and "gagged " or "ungagged ") .. t:Nick()
	end,
	-- arg = reason (from the kick dialog)
	kick = function(ply, t, arg)
		if t == ply then return end
		if not t:IsBot() and hg.F6Level(t) >= hg.F6Level(ply) then
			ply:ChatPrint("[abuse] " .. t:Nick() .. " has the same rank as you or a higher one - use the console / ulx for them")
			return
		end
		local reason = string.sub(string.Trim(arg or ""), 1, 120)
		if reason == "" then reason = "Kicked by an admin" end
		local name = t:Nick()
		if ULib and ULib.kick then
			ULib.kick(t, reason, ply)
		else
			t:Kick(reason)
		end
		return "kicked " .. name .. " (" .. reason .. ")"
	end,
	-- arg = "<minutes>|<reason>" from the ban dialog, 0 minutes = permanent
	ban = function(ply, t, arg)
		if t == ply or t:IsBot() then return end
		if hg.F6Level(t) >= hg.F6Level(ply) then
			ply:ChatPrint("[abuse] " .. t:Nick() .. " has the same rank as you or a higher one - use the console / ulx for them")
			return
		end
		local mins, reason = string.match(arg or "", "^(%d+)|(.*)$")
		mins = math.Clamp(math.floor(tonumber(mins) or 0), 0, 525600)
		if not HasAccess(ply) and (mins == 0 or mins > hg.F6MaxBan) then
			ply:ChatPrint("[abuse] the longest ban you can give is " .. math.floor(hg.F6MaxBan / 1440) .. " days")
			return
		end
		reason = string.sub(string.Trim(reason or ""), 1, 120)
		if reason == "" then reason = "Banned by an admin" end
		local name, sid = t:Nick(), t:SteamID()
		local length = mins == 0 and "permanently" or ("for " .. mins .. " min")

		if ULib and ULib.ban then
			-- ulx keeps its own ban list, reasons and expiry
			ULib.ban(t, mins, reason, ply)
		else
			RunConsoleCommand("banid", tostring(mins), sid)
			if mins == 0 then RunConsoleCommand("writeid") end
			t:Kick("Banned " .. length .. ": " .. reason)
		end
		return "banned " .. name .. " (" .. sid .. ") " .. length .. " (" .. reason .. ")"
	end,
	-- ZCity extras
	bloodvomit = function(ply, t)
		if not t:Alive() or not hg.BloodVomit then return end
		pcall(hg.BloodVomit, t, 0.8)
		return "made " .. t:Nick() .. " vomit blood"
	end,
	-- a black figure near them that screams and runs at them (only they see it)
	figure = function(ply, t)
		if t:IsBot() then ply:ChatPrint("[abuse] bots can't see the black figure") return end
		if not t:Alive() or not hg.Emotions or not hg.Emotions.SendFigure then return end
		hg.Emotions.SendFigure(t, true, ply)
		return "sent a black figure after " .. t:Nick()
	end,
	extinguish = function(ply, t)
		t:Extinguish()
		if IsValid(t.FakeRagdoll) then t.FakeRagdoll:Extinguish() end
		return "put out " .. t:Nick()
	end,
	unburn = function(ply, t)
		t:Extinguish()
		if IsValid(t.FakeRagdoll) then t.FakeRagdoll:Extinguish() end
		if hg.Burn and hg.Burn.Clear then pcall(hg.Burn.Clear, t) end
		return "cleared " .. t:Nick() .. "'s burns"
	end,
	fake = function(ply, t)
		if not t:Alive() or IsValid(t.FakeRagdoll) or not hg.Fake then return end
		pcall(hg.Fake, t, nil, nil, true)
		return "faked " .. t:Nick()
	end,
	breakall = function(ply, t)
		local org = OrgOf(t)
		local list = org and hg.organism.input_list
		if not list then return end
		for limb in pairs(LIMB_NAMES) do
			if not org[limb .. "amputated"] and list[limb .. "up"] then pcall(list[limb .. "up"], org, 0, 1, DamageInfo()) end
		end
		return "broke all of " .. t:Nick() .. "'s limbs"
	end,
	pain = function(ply, t)
		local org = OrgOf(t)
		if not org then return end
		org.painadd = (org.painadd or 0) + 60
		return "put " .. t:Nick() .. " in pain"
	end,
	drainblood = function(ply, t)
		local org = OrgOf(t)
		if not org or not org.blood then return end
		org.blood = math.max(org.blood - 1500, 1500)
		return "drained " .. t:Nick() .. "'s blood (" .. math.Round(org.blood) .. ")"
	end,
	-- (homigrad/sh_frac_drugs.lua) dose: what, how much
	dose = function(ply, t, arg)
		local DOSES = { blackout = { "alcohol", 5, "blackout drunk" }, heroin = { "heroin", 4, "overdose on heroin" }, fentanyl = { "fentanyl", 4, "overdose on fentanyl" },
			oxymorphone = { "oxymorphone", 3, "overdose on oxymorphone" }, thebaine = { "thebaine", 2.5, "overdose on thebaine" }, ketamine = { "ketamine", 0.6, "high on ketamine" }, khole = { "ketamine", 1.4, "fall into a k-hole" }, sober = { "sober", 1, "sober" } }
		local d = DOSES[arg]
		if not d or not t:Alive() or not hg.Drugs or not hg.Drugs.Force(t, d[1], d[2]) then return end
		return "made " .. t:Nick() .. " " .. d[3]
	end,
	drunk = function(ply, t)
		local org = OrgOf(t)
		if not org then return end
		if hg.Drugs then hg.Drugs.Force(t, "alcohol", 2) else org.disorientation = math.max(tonumber(org.disorientation) or 0, 15) end
		return "made " .. t:Nick() .. " drunk"
	end,
	shock = function(ply, t)
		local org = OrgOf(t)
		if not org then return end
		org.shock = (tonumber(org.shock) or 0) + 60
		return "put " .. t:Nick() .. " into shock"
	end,
	wakeup = function(ply, t)
		local org = OrgOf(t)
		if not org then return end
		org.disorientation = 0
		org.consciousness = 1
		org.unconUntil = 0
		org.stun, org.lightstun = 0, 0
		org.shock = 0
		org.painadd = 0
		UnFake(t)
		return "woke " .. t:Nick() .. " up"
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

function zb_SetNextModePick(ply, key, now) return SetNextMode(ply, key, now) end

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
	decals = function(ply)
		for _, t in player.Iterator() do t:ConCommand("r_cleardecals") end
		return "cleared decals"
	end,
	bringall = function(ply)
		local i = 0
		for _, t in player.Iterator() do
			if t ~= ply and t:Alive() then
				i = i + 1
				UnFake(t)
				local ang = i * 0.9
				t:SetPos(ply:GetPos() + Vector(math.cos(ang), math.sin(ang), 0) * (60 + i * 6))
			end
		end
		return "brought everyone"
	end,
	freezeall = function(ply)
		for _, t in player.Iterator() do if t ~= ply then t:Freeze(true) end end
		return "froze everyone"
	end,
	unfreezeall = function(ply)
		for _, t in player.Iterator() do t:Freeze(false) end
		return "unfroze everyone"
	end,
	stripall = function(ply)
		for _, t in player.Iterator() do if t ~= ply and t:Alive() then Strip(t) end end
		return "stripped everyone"
	end,
	killall = function(ply)
		for _, t in player.Iterator() do if t ~= ply and t:Alive() then t:Kill() end end
		return "killed everyone"
	end,
	unmuteall = function(ply)
		for _, t in player.Iterator() do
			t.zcAbuseMuted, t.zcAbuseGagged = nil, nil
			t:SetNWBool("zc_muted", false)
			t:SetNWBool("zc_gagged", false)
		end
		return "unmuted and ungagged everyone"
	end,
	restartmap = function(ply)
		timer.Simple(1, function() RunConsoleCommand("changelevel", game.GetMap()) end)
		PrintMessage(HUD_PRINTTALK, "[abuse] restarting the map...")
		return "restarted the map"
	end,
	timescale = function(ply, arg)
		local s = math.Clamp(tonumber(arg) or 1, 0.1, 2)
		game.SetTimeScale(s)
		return "set the time scale to x" .. math.Round(s, 2)
	end,
	-- new random gamemode queue (the queue editor's "Reroll")
	rerollqueue = function(ply)
		if not zb or not zb.RerollChances then return end
		zb.RerollChances()
		zb.AbusePickedMode = nil
		if zb.SyncForceModeToAdmins then pcall(zb.SyncForceModeToAdmins) end
		return "rerolled the gamemode queue"
	end,
	announce = function(ply, arg)
		arg = string.sub(string.Trim(arg or ""), 1, 200)
		if arg == "" then return end
		FracAnnounce(ply, arg) -- a banner across the top of everyone's screen
		return "announced: " .. arg
	end,
}

-- toggles that need hooks ---------------------------------------------------------
timer.Create("zc_abuse_infammo", 0.25, 0, function()
	for _, t in player.Iterator() do
		if t.zcInfAmmo and t:Alive() then
			local wep = t:GetActiveWeapon()
			if IsValid(wep) and wep:GetMaxClip1() > 0 and wep:Clip1() < wep:GetMaxClip1() then wep:SetClip1(wep:GetMaxClip1()) end
		end
	end
end)
-- puts back what the game reset (getting up, spawning, switching weapons)
timer.Create("zc_abuse_keep", 0.25, 0, function()
	for _, t in player.Iterator() do
		if not t:Alive() then continue end
		if t.zcGod then
			if t.organism then t.organism.godmode = true end
			if not t:HasGodMode() then t:GodEnable() end
		end
		if t.zcInvisible then
			local body = t.FakeRagdoll
			if IsValid(body) and not body:GetNoDraw() then body:SetNoDraw(true) end
			if not t:GetNoDraw() then t:SetNoDraw(true) t:DrawShadow(false) end
			local wep = t:GetActiveWeapon()
			if IsValid(wep) and not wep:GetNoDraw() then wep:SetNoDraw(true) end
		end
		if t.zcSpeed and t:GetLaggedMovementValue() ~= t.zcSpeed then t:SetLaggedMovementValue(t.zcSpeed) end
		if t.zcGravity and t:GetGravity() ~= t.zcGravity then t:SetGravity(t.zcGravity) end
		if t.zcScale and t.zcScale ~= 1 and not IsValid(t.FakeRagdoll) then
			if t:GetModelScale() ~= t.zcScale then t:SetModelScale(t.zcScale, 0) end
			if math.abs(t:GetViewOffset().z - 64 * t.zcScale) > 0.5 then ApplyView(t, t.zcScale) end
		end
	end
end)

-- jump power and soft landings; the same hook runs in cl_zc_abusepanel for prediction
hook.Add("Move", "zc_abuse_move", function(t, mv)
	local mul = t:GetNWFloat("zc_jumpmul", 1)
	if mul ~= 1 then t:SetJumpPower(t:GetJumpPower() * mul) end
	if t:GetNWBool("zc_nofall", false) and t:GetMoveType() == MOVETYPE_WALK then
		local v = mv:GetVelocity()
		if v.z < -260 then
			local from = mv:GetOrigin()
			local tr = util.TraceLine({ start = from, endpos = from + Vector(0, 0, v.z * FrameTime() * 3 - 8), filter = t, mask = MASK_PLAYERSOLID })
			if tr.Hit then v.z = -220 mv:SetVelocity(v) end
		end
	end
end)

hook.Add("GetFallDamage", "zc_abuse_nofall", function(t)
	if t.zcNoFall then return 0 end
end)
hook.Add("EntityTakeDamage", "zc_abuse_nofall", function(t, dmg)
	if t:IsPlayer() and t.zcNoFall and dmg:IsFallDamage() then return true end
end)
hook.Add("PlayerCanHearPlayersVoice", "zc_abuse_mute", function(listener, talker)
	if talker.zcAbuseMuted then return false, false end
end)
hook.Add("PlayerSay", "zc_abuse_gag", function(t)
	if t.zcAbuseGagged then return "" end
end)
-- the game's own chat and voice ask these; whichever of the hooks above ran first
hook.Add("HG_PlayerSay", "zc_abuse_gag", function(t, txt)
	if t.zcAbuseGagged and istable(txt) then txt[1] = "" return "" end
end)
hook.Add("HG_PlayerCanHearPlayersVoice", "zc_abuse_mute", function(listener, talker)
	if talker.zcAbuseMuted then return false end
end)

net.Receive("zc_abuse_action", function(len, ply)
	if hg.F6Level(ply) < 1 then return end

	local group = net.ReadString()
	local action = net.ReadString()
	local target = net.ReadEntity()
	local arg = net.ReadString()

	if not hg.F6Can(ply, group, action) then
		ply:ChatPrint("[abuse] your rank can't do that")
		return
	end
	if group == "target" and IsValid(target) and target:IsPlayer() and not hg.F6CanTouch(ply, target, action) then
		ply:ChatPrint("[abuse] " .. target:Nick() .. " has the same rank as you or a higher one")
		return
	end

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

	if result then Log(ply, result, group, action, target) end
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
	if not hg.F6Can(ply, "round", "nextround") or not zb or not zb.modes then return end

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
