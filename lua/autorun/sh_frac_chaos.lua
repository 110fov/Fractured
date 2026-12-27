-- Chaos in "Homicide Fractured": things that happen to everybody at once.
--
-- Every minute or so the round rolls. Each event has its own chance, the events are
-- asked in a random order and the first one whose number comes up runs, so some rolls
-- bring nothing. Each chance is a convar (hg_chaos_dark 14 and so on; 0 = never).
-- The rolls come closer together as the round falls apart (hg.FracDecay), and the worse
-- an event is, the later it can come at all (from: 0 the start .. 1 the end).
--
-- hg_chaos <event>   starts one now (admin). hg_chaos alone lists them.

local TAG = "frac_chaos"

-- id, the words on the screen, how long it lasts, chance in percent
local EVENTS = {
	{ id = "dark",   say = "The lights went out",            secs = 32, chance = 14, from = 0.1 },
	{ id = "still",  say = "Do not move",                    secs = 9,  chance = 11, from = 0.35 },
	{ id = "swap",   say = "You were standing somewhere else", secs = 4, chance = 9, from = 0.15 },
	{ id = "float",  say = "The ground is letting go",       secs = 24, chance = 11 },
	{ id = "dead",   say = "The dead are not finished",      secs = 8,  chance = 24, was = 14, from = 0.4 },
	{ id = "doors",  say = "Every door just locked",         secs = 22, chance = 14, from = 0.1 },
	{ id = "rain",   say = "Something is falling",           secs = 12, chance = 12 },
	{ id = "hearts", say = "You can hear every heart",       secs = 18, chance = 12, from = 0.25 },
	{ id = "slow",   say = "Time is thick",                  secs = 7,  chance = 8 },
	{ id = "gift",   say = "Somebody has been given a gun",  secs = 6,  chance = 10 },
	{ id = "pull",   say = "Metal wants somebody",           secs = 7,  chance = 11, from = 0.2 },
	{ id = "pigeons", say = "They are hungry",               secs = 26, chance = 24, was = 11, from = 0.05 },
}
local BY = {}
for i, e in ipairs(EVENTS) do e.n = i BY[e.id] = e end

if SERVER then
	util.AddNetworkString(TAG)

	local cvOn = CreateConVar("hg_chaos_enabled", "1", FCVAR_ARCHIVE, "Chaos events in Homicide Fractured", 0, 1)
	local cvGap = CreateConVar("hg_chaos_gap", "70", FCVAR_ARCHIVE, "Average seconds between two chaos rolls", 15, 600)
	for _, e in ipairs(EVENTS) do
		e.cv = CreateConVar("hg_chaos_" .. e.id, tostring(e.chance), FCVAR_ARCHIVE, "Chance in percent that a roll brings: " .. e.say, 0, 100)
		-- (saved by the server with what it was before)
		if e.was and e.cv:GetFloat() == e.was then e.cv:SetFloat(e.chance) end
	end

	local active -- { e, ends, state }
	local testing = 0

	local function InRound()
		if CurTime() < testing then return true end
		if not CurrentRound or not zb or zb.ROUND_STATE ~= 1 then return false end
		local ok, mode, kind = pcall(CurrentRound)
		return ok and (kind == "fractured" or istable(mode) and mode.name == "fractured") or false
	end

	local function Living(standing)
		local out = {}
		for _, p in player.Iterator() do
			if p:Alive() and not (p.organism and p.organism.otrub) and not (standing and (IsValid(p.FakeRagdoll) or p:InVehicle())) then out[#out + 1] = p end
		end
		return out
	end
	local function Shuffle(t)
		for i = #t, 2, -1 do local j = math.random(i) t[i], t[j] = t[j], t[i] end
		return t
	end
	local function Tell(ply, text)
		if IsValid(ply) and ply.Notify then pcall(ply.Notify, ply, text, 0, nil, 1, nil, Color(225, 215, 200, 255)) end
	end

	-- extra = { Vector, ... } for the events the client needs to know more about
	local function Send(e, ends, points)
		net.Start(TAG)
			net.WriteUInt(e.n, 5)
			net.WriteFloat(ends)
			net.WriteUInt(points and #points or 0, 7)
			for _, p in ipairs(points or {}) do net.WriteEntity(p[1]) net.WriteVector(p[2]) net.WriteUInt(p[3], 8) end
		net.Broadcast()
	end

	local RUN = {}

	RUN.dark = { start = function()
		for _, p in ipairs(Living()) do p:EmitSound("ambient/energy/powerdown2.wav", 60, 90, 0.7) end
	end }

	-- three seconds to understand it, then whoever moves goes down
	RUN.still = {
		start = function(s) s.from = CurTime() + 3 s.at = {} s.hit = {} end,
		think = function(s, now)
			if now < s.from then return end
			for _, p in ipairs(Living(true)) do
				local pos = p:GetPos()
				local old = s.at[p]
				if not old then
					s.at[p] = pos
				elseif not s.hit[p] and old:DistToSqr(pos) > 14 * 14 then
					s.hit[p] = true
					p:EmitSound("ambient/creatures/town_child_scream1.wav", 75, 60, 0.8)
					if p.organism then p.organism.painadd = (p.organism.painadd or 0) + 18 end
					if hg.LightStunPlayer then pcall(hg.LightStunPlayer, p, 2) end
					Tell(p, "It saw me move.")
				end
			end
		end,
	}

	-- everybody ends up where somebody else stood
	RUN.swap = { start = function()
		local list = Shuffle(Living(true))
		if #list < 2 then return false end
		local spots = {}
		for i, p in ipairs(list) do spots[i] = { p:GetPos(), p:EyeAngles() } end
		for i, p in ipairs(list) do
			local to = spots[i % #list + 1]
			p:ScreenFade(SCREENFADE.IN, Color(235, 230, 220, 255), 0.7, 0.1)
			p:SetPos(to[1])
			p:SetEyeAngles(Angle(to[2].p, to[2].y, 0))
			p:SetVelocity(-p:GetVelocity())
			p:EmitSound("ambient/energy/whiteflash.wav", 70, 90, 0.6)
		end
	end }

	RUN.float = {
		start = function(s)
			s.sv = GetConVar("sv_gravity"):GetFloat()
			s.ph = physenv.GetGravity()
			RunConsoleCommand("sv_gravity", tostring(math.Round(s.sv * 0.28)))
			physenv.SetGravity(s.ph * 0.12)
			for _, e in ipairs(ents.FindByClass("prop_*")) do
				local ph = e:GetPhysicsObject()
				if IsValid(ph) and ph:IsMotionEnabled() then ph:Wake() ph:AddVelocity(Vector(0, 0, 45)) end
			end
		end,
		stop = function(s)
			RunConsoleCommand("sv_gravity", tostring(s.sv))
			physenv.SetGravity(s.ph)
			-- what hangs in the air has gone to sleep up there
			for _, e in ipairs(ents.FindByClass("prop_*")) do
				local ph = e:GetPhysicsObject()
				if IsValid(ph) and ph:IsMotionEnabled() then ph:Wake() end
			end
		end,
	}

	-- every dead player gets up again where they fell, drunk
	local function Room(pos, ply)
		local tr = util.TraceHull({ start = pos + Vector(0, 0, 40), endpos = pos - Vector(0, 0, 40), mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 4), mask = MASK_PLAYERSOLID_BRUSHONLY })
		if tr.StartSolid or not tr.Hit then return end
		local at = tr.HitPos + Vector(0, 0, 2)
		local up = util.TraceHull({ start = at, endpos = at, mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72), mask = MASK_PLAYERSOLID, filter = function(e) return not e:IsRagdoll() and e ~= ply end })
		if not up.StartSolid and not up.Hit then return at end
	end
	local function Rise(ply)
		if not IsValid(ply) or ply:Alive() or not InRound() then return end
		local rag = IsValid(ply.RagdollDeath) and ply.RagdollDeath or ply:GetNWEntity("RagdollDeath", NULL)
		local at = IsValid(rag) and not rag:IsPlayerHolding() and Room(rag:WorldSpaceCenter(), ply) or nil
		ply.isPolice = false
		if ApplyAppearance then pcall(ApplyAppearance, ply, nil, nil, nil, true) end
		ply.gottarespawn = true
		ply:Spawn()
		if not ply:Alive() then return end
		if at then
			ply:SetPos(at)
			rag:Remove() -- that was them
		elseif ply.GetRandomSpawn then
			ply:GetRandomSpawn()
		end
		local hands = ply:Give("weapon_hands_sh")
		if IsValid(hands) then ply:SetActiveWeapon(hands) end
		ply:SetNetVar("flashlight", false)
		ply:ScreenFade(SCREENFADE.IN, Color(18, 4, 3, 255), 1.6, 0.4)
		ply:EmitSound("npc/zombie/zombie_voice_idle" .. math.random(1, 14) .. ".wav", 74, math.random(82, 96), 0.7)
		if hg.MakeDrunk then hg.MakeDrunk(ply, 110) end
		timer.Simple(2.2, function() Tell(ply, "I was dead. Why do I taste vodka?") end)
	end
	RUN.dead = { start = function()
		local list = {}
		for _, p in player.Iterator() do
			if not p:Alive() and p:Team() ~= TEAM_SPECTATOR then list[#list + 1] = p end
		end
		if #list == 0 then return false end
		-- one after the other
		for i, p in ipairs(Shuffle(list)) do timer.Simple(0.6 + i * 0.3, function() Rise(p) end) end
	end }
	local DOORS = { prop_door_rotating = true, func_door = true, func_door_rotating = true }
	RUN.doors = {
		start = function(s)
			s.doors = {}
			for _, d in ipairs(ents.GetAll()) do
				if DOORS[d:GetClass()] and not d:GetInternalVariable("m_bLocked") then
					s.doors[#s.doors + 1] = d
					d:Fire("Close")
					d:Fire("Lock", "", 0.6)
				end
			end
			if #s.doors < 2 then return false end
			for _, p in ipairs(Living()) do p:EmitSound("doors/heavy_metal_stop1.wav", 75, 80, 0.8) end
		end,
		stop = function(s)
			for _, d in ipairs(s.doors) do if IsValid(d) then d:Fire("Unlock") d:Fire("Open", "", 0.1) end end
		end,
	}

	local JUNK = {
		"models/props_junk/watermelon01.mdl", "models/props_junk/MetalBucket01a.mdl", "models/props_junk/garbage_glassbottle001a.mdl",
		"models/props_c17/FurnitureChair001a.mdl", "models/props_junk/TrafficCone001a.mdl", "models/props_c17/SuitCase001a.mdl",
		"models/props_junk/PopCan01a.mdl", "models/props_junk/cinderblock01a.mdl", "models/props_interiors/pot01a.mdl",
		"models/props_c17/doll01.mdl", "models/props_junk/shoe001a.mdl", "models/props_junk/Wheebarrow01a.mdl",
	}
	RUN.rain = {
		start = function(s) s.next, s.n = 0, 0 end,
		think = function(s, now)
			if now < s.next or s.n >= 30 then return end
			s.next, s.n = now + 0.32, s.n + 1
			local people = Living()
			if #people == 0 then return end
			local p = people[math.random(#people)]
			local from = p:WorldSpaceCenter() + Vector(math.Rand(-260, 260), math.Rand(-260, 260), 20)
			local tr = util.TraceLine({ start = from, endpos = from + Vector(0, 0, 1400), mask = MASK_SOLID_BRUSHONLY })
			if tr.StartSolid or tr.Fraction * 1400 < 70 then return end
			local e = ents.Create("prop_physics")
			if not IsValid(e) then return end
			e:SetModel(JUNK[math.random(#JUNK)])
			e:SetPos(tr.HitPos - Vector(0, 0, 34))
			e:SetAngles(AngleRand())
			e:Spawn()
			local ph = e:GetPhysicsObject()
			if IsValid(ph) then
				ph:SetVelocity(Vector(math.Rand(-60, 60), math.Rand(-60, 60), -420))
				ph:AddAngleVelocity(VectorRand() * 300)
			end
			SafeRemoveEntityDelayed(e, 50)
		end,
	}

	-- where everybody is, a beat at a time. The one you are looking for hears yours
	RUN.hearts = {
		start = function(s) s.next = 0 end,
		think = function(s, now)
			if now < s.next then return end
			s.next = now + 0.8
			local pts = {}
			for _, p in ipairs(Living()) do
				if #pts < 100 then
					local body = IsValid(p.FakeRagdoll) and p.FakeRagdoll or p
					pts[#pts + 1] = { p, body:WorldSpaceCenter() + Vector(0, 0, 8), math.Clamp(p.organism and p.organism.pulse or 70, 20, 220) }
				end
			end
			Send(BY.hearts, s.ends, pts)
		end,
	}

	RUN.slow = {
		scaled = true,
		start = function() if game.GetTimeScale() ~= 1 then return false end game.SetTimeScale(0.4) end,
		stop = function() game.SetTimeScale(1) end,
	}

	-- one shot for somebody who never asked for it
	RUN.gift = { start = function()
		local list = {}
		for _, p in ipairs(Living(true)) do if not p.isTraitor and not p.isGunner then list[#list + 1] = p end end
		if #list == 0 then list = Living(true) end
		local p = list[math.random(math.max(#list, 1))]
		if not p then return false end
		local w = ents.Create("weapon_revolver357")
		if not IsValid(w) then return false end
		w:SetPos(p:GetPos() + p:GetForward() * 26 + Vector(0, 0, 30))
		w:Spawn()
		w:SetClip1(1)
		p:EmitSound("physics/metal/weapon_impact_hard2.wav", 60, 100, 0.8)
		timer.Simple(1.2, function() Tell(p, "It was left for me. There's one round in it.") end)
	end }

	-- loose metal and dropped weapons fly at one person
	RUN.pull = {
		start = function(s)
			local list = Shuffle(Living())
			for _, p in ipairs(list) do
				s.things = {}
				for _, e in ipairs(ents.FindInSphere(p:WorldSpaceCenter(), 750)) do
					local ph = e:GetPhysicsObject()
					if IsValid(ph) and ph:IsMotionEnabled() and not e:IsPlayer() and not IsValid(e:GetOwner()) and not IsValid(e:GetParent())
						and (e:IsWeapon() or e:GetClass() == "prop_physics") and ph:GetMass() < 120 and #s.things < 24 then
						s.things[#s.things + 1] = e
					end
				end
				if #s.things >= 3 then s.who = p break end
			end
			if not s.who then return false end
			Tell(s.who, "Everything is turning towards me.")
			s.who:EmitSound("ambient/energy/force_field_loop1.wav", 70, 120, 0.4)
		end,
		think = function(s)
			if not IsValid(s.who) or not s.who:Alive() then return end
			local c = s.who:WorldSpaceCenter()
			for _, e in ipairs(s.things) do
				local ph = IsValid(e) and not IsValid(e:GetOwner()) and e:GetPhysicsObject()
				if IsValid(ph) then
					local to = c - e:WorldSpaceCenter()
					local d = to:Length()
					if d > 40 then
						to:Normalize()
						ph:Wake()
						ph:SetVelocity(LerpVector(0.2, ph:GetVelocity(), to * 460 + Vector(0, 0, 40)))
					end
				end
			end
		end,
		stop = function(s) if IsValid(s.who) then s.who:StopSound("ambient/energy/force_field_loop1.wav") end end,
	}

	-- a flock comes for one of them (homigrad/gib/sv_pigeons.lua)
	RUN.pigeons = { start = function()
		for _, p in ipairs(Shuffle(Living())) do
			if hg.Pigeons and hg.Pigeons(p) then return end
		end
		return false
	end }

	local function Stop()
		local a = active
		active = nil
		if not a then return end
		local run = RUN[a.e.id]
		if run.stop then
			local ok, err = pcall(run.stop, a.state)
			if not ok then ErrorNoHalt("[chaos] " .. tostring(err) .. "\n") end
		end
	end

	local function Start(id)
		local e, run = BY[id], RUN[id]
		if not e or active then return false end
		local state = {}
		-- slow time slows the clock it is counted on
		local ends = CurTime() + e.secs * (run.scaled and 0.4 or 1)
		state.ends = ends
		local ok, res = pcall(run.start, state)
		if not ok then ErrorNoHalt("[chaos] " .. tostring(res) .. "\n") return false end
		if res == false then return false end
		active = { e = e, ends = ends, state = state }
		if id ~= "hearts" then Send(e, ends) end
		return true
	end

	local nextRoll, last = 0, nil
	timer.Create("FracChaos", 0.1, 0, function()
		local now = CurTime()
		if active then
			if now >= active.ends or not InRound() then Stop() return end
			local run = RUN[active.e.id]
			if run.think then
				local ok, err = pcall(run.think, active.state, now)
				if not ok then ErrorNoHalt("[chaos] " .. tostring(err) .. "\n") Stop() end
			end
			return
		end
		if now < testing then return end
		if not cvOn:GetBool() or not InRound() then
			nextRoll = now + cvGap:GetFloat() * math.Rand(0.8, 1.2)
			return
		end
		if now < nextRoll then return end
		local decay = hg.FracDecay and hg.FracDecay() or 1
		nextRoll = now + cvGap:GetFloat() * math.Rand(0.75, 1.3) * Lerp(decay, 0.9, 0.5)
		local order = {}
		for i, e in ipairs(EVENTS) do order[i] = e end
		for _, e in ipairs(Shuffle(order)) do
			-- never the same one twice running
			if e.id ~= last and decay >= (e.from or 0) and math.Rand(0, 100) < e.cv:GetFloat() and Start(e.id) then
				last = e.id
				nextRoll = nextRoll + e.secs
				break
			end
		end
	end)
	-- gravity and time must never outlive the round
	hook.Add("PreCleanupMap", "FracChaos", Stop)
	hook.Add("ShutDown", "FracChaos", Stop)

	concommand.Add("hg_chaos", function(ply, _, args)
		if IsValid(ply) and not (ply:IsAdmin() or game.SinglePlayer()) then return end
		local function Out(s) if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, s .. "\n") else print(s) end end
		local e = BY[args[1] or ""]
		if not e then
			for _, v in ipairs(EVENTS) do Out(v.id .. "   " .. v.cv:GetInt() .. "%   " .. v.say) end
			return
		end
		Stop()
		testing = CurTime() + e.secs + 1
		if not Start(e.id) then testing = 0 Out("[chaos] " .. e.id .. ": nothing here to do it with") end
	end)
	return
end

---------------------------------------------------------------------------
-- client: the words, and what each one looks like
---------------------------------------------------------------------------
local now = nil -- { e, at, ends }
local hearts = {}

net.Receive(TAG, function()
	local e = EVENTS[net.ReadUInt(5)]
	local ends, n = net.ReadFloat(), net.ReadUInt(7)
	if not e then return end
	if n > 0 then
		hearts = {}
		for i = 1, n do hearts[i] = { net.ReadEntity(), net.ReadVector(), net.ReadUInt(8), RealTime() } end
	end
	-- the hearts are sent again and again: announced once
	if now and now.e == e and math.abs(now.ends - ends) < 0.05 then return end
	now = { e = e, at = RealTime(), ends = ends }
	surface.PlaySound("ambient/atmosphere/hole_hit" .. math.random(1, 5) .. ".wav")
	if ViewPunch then ViewPunch(Angle(1.5, 0, math.Rand(-1.5, 1.5))) end
end)

local function On(id)
	if not now then return end
	if CurTime() >= now.ends then now = nil return end
	return now.e.id == id and now or nil
end

-- how dark it is: fades in like a failing lamp, back the same way
local function Dark()
	local a = On("dark")
	if not a then return 0 end
	local t, left = RealTime() - a.at, a.ends - CurTime()
	local k = math.min(t / 1.6, left / 1.2, 1)
	if t < 1.6 and math.sin(t * 43) * math.sin(t * 17) > 0.25 then k = k * 0.35 end
	return math.Clamp(k, 0, 1)
end

local function Fog(scale)
	local k = Dark()
	if k <= 0.01 then return end
	render.FogMode(MATERIAL_FOG_LINEAR)
	render.FogStart(30 * scale)
	render.FogEnd(Lerp(k, 2200, 420) * scale)
	render.FogMaxDensity(0.985 * k)
	render.FogColor(2, 2, 4)
	return true
end
hook.Add("SetupWorldFog", "FracChaos", function() return Fog(1) end)
hook.Add("SetupSkyboxFog", "FracChaos", function(s) return Fog(s) end)

local grade = {
	["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
}
hook.Add("RenderScreenspaceEffects", "FracChaos", function()
	if not now then return end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then return end
	local dark = Dark()
	if dark > 0 then
		grade["$pp_colour_brightness"], grade["$pp_colour_contrast"], grade["$pp_colour_colour"], grade["$pp_colour_addb"] = -0.05 * dark, 1 - 0.62 * dark, 1 - 0.7 * dark, 0.008 * dark
		DrawColorModify(grade)
	end
	local a = On("still") or On("slow") or On("hearts") or On("dead")
	if a then
		local k = math.Clamp(math.min((RealTime() - a.at) / 0.6, (a.ends - CurTime()) / 0.5), 0, 1)
		grade["$pp_colour_brightness"], grade["$pp_colour_addb"] = -0.03 * k, 0
		grade["$pp_colour_contrast"], grade["$pp_colour_colour"] = 1 + 0.12 * k, 1 - (a.e.id == "hearts" and 0.85 or 0.5) * k
		DrawColorModify(grade)
		if a.e.id == "slow" then DrawMotionBlur(0.12, 0.72 * k, 0.01) end
	end
end)

hook.Add("HUDPaint", "FracChaos", function()
	local K = hg and hg.Kit
	if not now or not K then return end
	local w, h, U = ScrW(), ScrH(), K.U
	local t = RealTime() - now.at
	local left = now.ends - CurTime()
	local lp = LocalPlayer()
	local alive = IsValid(lp) and lp:Alive()

	if On("hearts") and alive then
		for _, p in ipairs(hearts) do
			if p[1] ~= lp then
				local s = p[2]:ToScreen()
				local far = p[2]:Distance(EyePos())
				local beat = math.exp(-((RealTime() * p[3] / 60 + p[3] * 0.013) % 1) * 5)
				local r = math.Clamp(U(26000) / math.max(far, 60), U(13), U(170))
				if s.visible then
					K.Glow(s.x, s.y, r * (0.8 + beat * 0.5), r * (0.8 + beat * 0.5), 176, 18, 16, (70 + 170 * beat) * math.min(t, left, 1))
					K.Disc(s.x, s.y, math.max(U(2), r * 0.09 * (1 + beat * 0.6)), 235, 70, 56, (120 + 135 * beat) * math.min(t, left, 1))
				end
			end
		end
	end

	-- the words: a dark stroke under them so they read over anything
	local long = now.e.id == "still"
	local out = long and math.Clamp(left / 0.5, 0, 1) or 1 - K.InOut((t - 3.6) / 0.8)
	if out > 0 then
		local text = K.Say("frac_chaos", now.e.say, 0.1, 0.6)
		local tw, th = K.TextW(now.e.say, "FracK_Title"), draw.GetFontHeight("FracK_Title")
		local y = h * 0.24
		local shake = long and left < 6 and U(2) or 0
		local x = w / 2 + math.Rand(-shake, shake)
		K.Stroke(x - tw * 0.62 - U(40), y - th * 0.62, tw * 1.32 + U(110), th * 1.24, K.InOut(t / 0.45), 10, 9, 10, 225 * out)
		draw.SimpleText(text, "FracK_Title", x, y, Color(236, 230, 220, 255 * out * math.Clamp((t - 0.1) / 0.2, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		if long then
			-- red once it is looking, and it runs out as the look passes on
			local on = left < 6
			K.Stroke(x - tw / 2, y + th * 0.62, tw * math.Clamp(on and left / 6 or 1, 0, 1), U(18), 1, on and 170 or 130, on and 26 or 124, on and 20 or 114, 255 * out)
			if on and hg.PainVignette then hg.PainVignette(170 * out, 70, 4, 4, 0.24) end
		end
		K.Glitch(x - tw * 0.6, y - th / 2, tw * 1.2, th, math.max(0, 1 - t / 0.5) * 0.7)
	end
end)