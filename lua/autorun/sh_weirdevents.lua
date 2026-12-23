--[[ Fractured weird-events director ("random weird shit").
	Server: rolls hallucination windows (FracHallucinating + NW "ZC_Hallu") and
	one-off events - jumpscares, snatches, forced dances, ambient noises.
	Fake players are ent_zc_anim figures keyed to ONE player via the entity's
	whitelist (PreventTransmit), so only the target ever receives them.
	They run past you, stare you down and fade away, and sounds (whispers,
	footsteps, reloads, screams) are net-played locally so only the target hears.
	Client: while YOU are hallucinating, other players' faces get warped every
	frame in PreRender (after the per-frame mouth/blink system in cl_utility),
	and spawned figures get a fixed dead-eyed face.

	This file is an autorun, so it loads in every game mode - but the director
	itself is hard-gated to the "fractured" homicide submode (IsFracturedRound).
	No other mode ever gets hallucinations, forced dances, snatches, whispers
	or jumpscares from here.
]]

--\\ Config
local function CVar(name, default, help, mn, mx)
	return GetConVar(name) or CreateConVar(name, default, {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, help, mn or 0, mx or 1000)
end

local cvEnable      = CVar("hg_weird_events", 1, "Master enable for the Fractured weird-events director", 0, 1)
local cvInterval    = CVar("hg_weird_interval", 90, "Average seconds between weird events", 5, 600)
local cvHalluChance = CVar("hg_weird_hallu_chance", 20, "Percent of events that start a full hallucination window instead of a one-off", 0, 100)
local cvHalluMin    = CVar("hg_weird_hallu_min", 30, "Minimum seconds of a hallucination window", 5, 300)
local cvHalluMax    = CVar("hg_weird_hallu_max", 60, "Maximum seconds of a hallucination window", 5, 300)
local cvFigGapMin   = CVar("hg_weird_fig_gap_min", 14, "Minimum seconds between fake figures during a hallucination", 2, 120)
local cvFigGapMax   = CVar("hg_weird_fig_gap_max", 22, "Maximum seconds between fake figures during a hallucination", 2, 120)
local cvNoiseMin    = CVar("hg_weird_noise_gap_min", 8, "Minimum seconds between noise bursts during a hallucination", 2, 120)
local cvNoiseMax    = CVar("hg_weird_noise_gap_max", 14, "Maximum seconds between noise bursts during a hallucination", 2, 120)

-- These convars are FCVAR_ARCHIVE, so an archive still holding the old
-- defaults would override the rarer ones above. Only untouched values get
-- bumped here; anything set by hand is respected.
for _, cv in ipairs{{cvInterval, 45, 90}, {cvHalluChance, 30, 20}, {cvFigGapMin, 6, 14}, {cvFigGapMax, 10, 22}} do
	if cv[1]:GetFloat() == cv[2] then cv[1]:SetFloat(cv[3]) end
end

local HALLU_NW = "ZC_Hallu"

local vecZero2D = Vector(0, 0, 0)

--\\ Sounds (filtered through file.Exists so missing files never error)
local function FilterSounds(list)
	local out = {}
	for _, path in ipairs(list) do
		if file.Exists("sound/" .. path, "GAME") then out[#out + 1] = path end
	end
	return out
end

local SND_STEPS = FilterSounds{
	"player/footsteps/concrete1.wav",
	"player/footsteps/concrete2.wav",
	"player/footsteps/concrete3.wav",
	"player/footsteps/concrete4.wav",
}

local SND_RELOAD = FilterSounds{
	"weapons/pistol/pistol_reload1.wav",
	"weapons/smg1/smg1_reload.wav",
	"weapons/ar2/ar2_reload.wav",
}

local SND_WHISPER = FilterSounds{
	"ambient/levels/citadel/strange_talk1.wav",
	"ambient/levels/citadel/strange_talk2.wav",
	"ambient/levels/citadel/strange_talk3.wav",
	"ambient/levels/citadel/strange_talk4.wav",
	"ambient/levels/citadel/strange_talk5.wav",
	"ambient/levels/citadel/strange_talk6.wav",
	"ambient/levels/citadel/strange_talk7.wav",
	"ambient/levels/citadel/strange_talk8.wav",
	"ambient/levels/citadel/strange_talk9.wav",
	"ambient/levels/citadel/strange_talk10.wav",
	"ambient/levels/citadel/strange_talk11.wav",
}

local SND_SCARE = FilterSounds{
	"npc/fast_zombie/fz_frenzy1.wav",
	"npc/fast_zombie/leap1.wav",
	"npc/zombie/zombie_alert1.wav",
	"npc/stalker/stalker_scream1.wav",
	"npc/headcrab/attack1.wav",
	"npc/antlion_guard/angry1.wav",
}

local SND_WHOOSH = FilterSounds{
	"ambient/wind/wind_hit1.wav",
	"ambient/wind/wind_snipe2.wav",
}

local function PickSound(list)
	if not list or #list == 0 then return "" end
	return list[math.random(#list)]
end

if SERVER then

	util.AddNetworkString("ZC_WeirdSound")

	-- Play a world sound that ONLY this player hears (played locally on their client)
	local function PlayFor(ply, path, pos, level, pitch, vol)
		if not IsValid(ply) or not path or path == "" then return end
		net.Start("ZC_WeirdSound")
			net.WriteString(path)
			net.WriteVector(pos)
			net.WriteUInt(math.Clamp(level or 70, 40, 120), 8)
			net.WriteUInt(math.Clamp(pitch or 100, 50, 150), 8)
			net.WriteFloat(math.Clamp(vol or 1, 0.05, 1))
		net.Send(ply)
	end

	--\\ Ground spots
	-- Trace down from above; returns a floor position or nil
	local function GroundSpot(pos)
		local tr = util.TraceLine{
			start = pos + Vector(0, 0, 64),
			endpos = pos - Vector(0, 0, 512),
			mask = MASK_SOLID_BRUSHONLY,
		}
		if not tr.Hit or tr.StartSolid then return nil end
		return tr.HitPos
	end

	-- The whole director belongs to the Fractured round only (see the gate in
	-- the Think hook); every other mode runs without it.
	local testUntil = 0 -- hg_halluc turns it on anywhere for a while
	local function IsFracturedRound()
		if CurTime() < testUntil then return true end
		if not CurrentRound then return false end

		-- CurrentRound() returns the mode table and the round/submode name.
		-- Accept either spelling so this keeps working if a round is
		-- type-only (mode table nil, roundType "fractured").
		local ok, mode, roundType = pcall(CurrentRound)
		if not ok then return false end
		if roundType == "fractured" then return true end

		return istable(mode) and mode.name == "fractured"
	end

	--\\ Fake figures (ent_zc_anim - one-person whitelist inside the entity)
	local figures = {} -- [player] = figure data

	local function ClearFigure(ply)
		local f = figures[ply]
		if f and IsValid(f.ent) then f.ent:Remove() end
		for _, e in pairs(f and f.ents or {}) do if IsValid(e) then e:Remove() end end
		figures[ply] = nil
	end

	hook.Add("PlayerDisconnected", "ZC_WeirdFigureCleanup", function(ply)
		ClearFigure(ply)
	end)

	local function FigureModel(ply)
		local mdl = IsValid(ply) and ply:GetModel() or ""
		if mdl == "" then mdl = "models/player/group01/male_02.mdl" end
		return mdl
	end

	local function SeqOr(ent, ...)
		for _, name in ipairs({...}) do
			local seq = ent:LookupSequence(name)
			if seq and seq >= 0 then return seq end
		end
		return 0
	end

	-- nobody else ever receives it
	local function OnlyFor(ent, ply)
		ent:SetWhiteListToSee(true)
		ent:SetNetVar("CanSeeUserID", {[ply:UserID()] = true})
		for _, other in player.Iterator() do ent:SetPreventTransmit(other, other ~= ply) end
	end

	local function BaseFigure(ply, pos, ang, alpha)
		local ent = ents.Create("ent_zc_anim")
		if not IsValid(ent) then return nil end

		ent:SetModel(FigureModel(ply))
		ent:SetPos(pos)
		ent:SetAngles(ang)
		ent:Spawn()

		ent:SetNotSolid(true)
		ent:SetMoveType(MOVETYPE_NOCLIP)
		ent:SetBloodColor(-1)
		ent:SetRenderMode(RENDERMODE_TRANSALPHA)
		ent:SetColor(Color(255, 255, 255, alpha or 190))

		OnlyFor(ent, ply)
		return ent
	end

	--\\ visions: the figures that mean something
	-- hunter  somebody you know comes at you with a knife, straight through walls. He
	--         puts you on the ground if he gets there; shoot or strike him and your head
	--         clears. Your bullets are real, and so is whoever stands behind him
	-- guide   one of the dead shows you the way to a body or a gun that really is there
	-- echo    you see a killing again, where it happened. For a moment, who did it
	local COLOURS = {
		{ "red", 0.8, 0.1, 0.1 }, { "orange", 0.9, 0.45, 0.1 }, { "yellow", 0.9, 0.85, 0.2 }, { "green", 0.15, 0.6, 0.2 },
		{ "blue", 0.15, 0.3, 0.8 }, { "light blue", 0.4, 0.75, 0.9 }, { "purple", 0.5, 0.2, 0.7 }, { "pink", 0.95, 0.5, 0.7 },
		{ "white", 0.95, 0.95, 0.95 }, { "grey", 0.5, 0.5, 0.5 }, { "black", 0.07, 0.07, 0.07 }, { "brown", 0.4, 0.25, 0.12 },
	}
	local function ColourName(v)
		local best, bestD = "grey", 9
		for _, c in ipairs(COLOURS) do
			local d = (v.x - c[2]) ^ 2 + (v.y - c[3]) ^ 2 + (v.z - c[4]) ^ 2
			if d < bestD then best, bestD = c[1], d end
		end
		return best
	end

	local function Tell(ply, text)
		if IsValid(ply) and ply:Alive() and ply.Notify then pcall(ply.Notify, ply, text, 0, nil, 1, nil, Color(170, 130, 220, 255)) end
	end

	-- how somebody looks right now, to put on a figure later
	local function LooksOf(ply)
		local l = { mdl = ply:GetModel(), skin = ply:GetSkin(), col = ply:GetPlayerColor(), bg = {}, sub = {} }
		for i = 0, ply:GetNumBodyGroups() - 1 do l.bg[i] = ply:GetBodygroup(i) end
		for i = 0, 31 do local s = ply:GetSubMaterial(i) if s and s ~= "" then l.sub[i] = s end end
		return l
	end
	local function Dress(ent, l)
		if not l or not l.mdl or l.mdl == "" then return end
		ent:SetModel(l.mdl)
		ent:SetSkin(l.skin or 0)
		for i, v in pairs(l.bg) do ent:SetBodygroup(i, v) end
		for i, v in pairs(l.sub) do ent:SetSubMaterial(i, v) end
		ent:SetNWVector("FracPlyCol", l.col)
	end
	local function Play(ent, mx, ...)
		ent:ResetSequence(SeqOr(ent, ...))
		ent:SetCycle(0)
		ent:SetPlaybackRate(1)
		ent:SetPoseParameter("move_x", mx)
		ent:SetPoseParameter("move_y", 0)
	end
	local function InHand(ply, holder, mdl)
		local at = holder:LookupAttachment("anim_attachment_RH")
		if not at or at <= 0 then return end
		local e = ents.Create("ent_zc_anim")
		if not IsValid(e) then return end
		e:SetModel(mdl)
		e:SetPos(holder:GetPos())
		e:Spawn()
		e:SetNotSolid(true)
		e:SetMoveType(MOVETYPE_NONE)
		e:SetParent(holder, at)
		e:SetLocalPos(vector_origin)
		e:SetLocalAngles(angle_zero)
		OnlyFor(e, ply)
		return e
	end

	-- what has died this round and what did it, for the echoes
	local deaths = {}
	hook.Add("PlayerDeath", "ZC_WeirdDeaths", function(victim, inflictor, attacker)
		local by = attacker
		if IsValid(by) and by:IsRagdoll() and hg.RagdollOwner then by = hg.RagdollOwner(by) end
		if not (IsValid(by) and by:IsPlayer()) or by == victim then
			by = nil
			for p in pairs(victim.hgEmoHurtBy or {}) do if IsValid(p) and p ~= victim then by = p end end
		end
		local body = IsValid(victim.FakeRagdoll) and victim.FakeRagdoll or victim
		deaths[#deaths + 1] = {
			at = CurTime(), pos = GroundSpot(body:WorldSpaceCenter()) or victim:GetPos(), yaw = victim:EyeAngles().y,
			who = victim, looks = LooksOf(victim), by = by and LooksOf(by), killer = by,
			from = by and by:GetPos(), seen = {},
		}
		if #deaths > 24 then table.remove(deaths, 1) end
	end)
	hook.Add("PostCleanupMap", "ZC_WeirdDeaths", function() deaths = {} end)

	local VISIONS = {}
	local function EndVision(ply) ClearFigure(ply) end

	-------------------------------------------------------- hunter
	VISIONS.hunter = {}
	function VISIONS.hunter.start(ply)
		local spot
		for _ = 1, 10 do
			local a = ply:EyeAngles().y + math.Rand(-75, 75)
			local s = GroundSpot(ply:GetPos() + Angle(0, a, 0):Forward() * math.Rand(520, 950))
			if s and math.abs(s.z - ply:GetPos().z) < 220 then spot = s break end
		end
		if not spot then return end
		local others = {}
		for _, p in player.Iterator() do if p ~= ply and p:Alive() then others[#others + 1] = p end end
		local ent = BaseFigure(ply, spot, (ply:GetPos() - spot):Angle(), 255)
		if not ent then return end
		Dress(ent, LooksOf(#others > 0 and others[math.random(#others)] or ply))
		Play(ent, 1, "run_knife", "run_melee", "run_all_01")
		PlayFor(ply, PickSound(SND_WHISPER), spot, 80, 70, 1)
		return { ent = ent, ents = { InHand(ply, ent, "models/weapons/w_knife_ct.mdl") }, removeAt = CurTime() + 16, step = 0 }
	end

	local function Strikes(ply, target)
		if not ply:KeyDown(IN_ATTACK) then return end
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) then return end
		local eye, aim = ply:EyePos(), ply:GetAimVector()
		local to = target - eye
		if wep.ishgweapon or wep.ishgwep or (wep.Clip1 and wep:GetMaxClip1() > 0 and not wep.ismelee) then
			if wep:Clip1() <= 0 then return end
			local along = to:Dot(aim)
			return along > 0 and (aim * along - to):Length() < 26
				and not util.TraceLine({ start = eye, endpos = target, mask = MASK_SOLID_BRUSHONLY }).Hit
		end
		return to:Length() < 95 and to:GetNormalized():Dot(aim) > 0.6
	end

	function VISIONS.hunter.think(ply, f, now, dt)
		local ent = f.ent
		if f.gone then
			local k = (now - f.gone) / 0.7
			ent:SetColor(Color(255, 255, 255, 255 * math.max(0, 1 - k)))
			if k >= 1 then EndVision(ply) end
			return
		end
		local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		local pos, goal = ent:GetPos(), body:GetPos()
		local to = goal - pos
		to.z = 0
		local dist = to:Length()
		if dist > 1 then to:Div(dist) end
		local nextPos = pos + to * 265 * dt
		local floor = GroundSpot(nextPos)
		nextPos.z = floor and math.abs(floor.z - pos.z) < 90 and Lerp(math.min(dt * 12, 1), pos.z, floor.z) or Lerp(math.min(dt * 4, 1), pos.z, goal.z)
		ent:SetPos(nextPos)
		ent:SetAngles(to:Angle())
		if now > f.step then
			f.step = now + 0.29
			PlayFor(ply, PickSound(SND_STEPS), nextPos, 74, math.random(92, 104), 0.9)
		end

		if Strikes(ply, nextPos + Vector(0, 0, 44)) then
			-- nobody there. The head clears
			f.gone = now
			Play(ent, 0, "death_01", "idle_all_01")
			PlayFor(ply, "ambient/energy/whiteflash.wav", nextPos, 70, 130, 0.5)
			Tell(ply, "There was nobody there. There never was.")
			local org = ply.organism
			if org then
				org.fearadd = 0
				org.fear = math.min(org.fear or 0, 0)
				org.adrenalineAdd = math.min((org.adrenalineAdd or 0) + 0.4, 1.5)
			end
			ply.ZC_HalluUntil = math.min(ply.ZC_HalluUntil or 0, now + 1)
		elseif dist < 48 and math.abs(goal.z - nextPos.z) < 90 then
			f.gone = now
			Play(ent, 0, "seq_meleeattack01", "range_melee", "idle_all_01")
			PlayFor(ply, PickSound(SND_SCARE), ply:EyePos(), 95, 100, 1)
			ply:ViewPunch(Angle(-14, math.Rand(-9, 9), math.Rand(-8, 8)))
			ply:ScreenFade(SCREENFADE.IN, Color(20, 0, 0, 240), 0.9, 0.12)
			local org = ply.organism
			if org then
				org.painadd = (org.painadd or 0) + 22
				org.fearadd = (org.fearadd or 0) + 1.5
			end
			if hg.LightStunPlayer then pcall(hg.LightStunPlayer, ply, 1.6) end
			timer.Simple(2.4, function() Tell(ply, "I felt the knife go in. There's no wound.") end)
		end
	end

	-------------------------------------------------------- guide
	VISIONS.guide = {}
	local function GuideGoals(ply)
		local out, me = {}, ply:GetPos()
		for _, e in ipairs(ents.FindByClass("prop_ragdoll")) do
			if e.hgEmoCorpse and not (e.hgEmoHurtBy and e.hgEmoHurtBy[ply]) then
				local d = e:GetPos():Distance(me)
				if d > 420 and d < 3500 then out[#out + 1] = { ent = e, body = true } end
			end
		end
		for _, w in ipairs(ents.FindByClass("weapon_*")) do
			if w:IsWeapon() and not IsValid(w:GetOwner()) and (w.ishgweapon or w.ishgwep or w:GetMaxClip1() > 0) and not w:GetNoDraw() then
				local d = w:GetPos():Distance(me)
				if d > 420 and d < 3500 then out[#out + 1] = { ent = w } end
			end
		end
		return out
	end

	-- the next place he waits: in sight from where you stand, nearer to it
	local function GuideSpot(ply, f)
		local eye, goal = ply:EyePos(), f.goal.ent:GetPos()
		local best, bestScore
		for i = 0, 15 do
			local dir = Angle(0, i * 22.5 + math.Rand(-8, 8), 0):Forward()
			local tr = util.TraceHull({ start = eye, endpos = eye + dir * 460, mins = Vector(-14, -14, -10), maxs = Vector(14, 14, 10), mask = MASK_SOLID_BRUSHONLY })
			local s = tr.Fraction * 460 > 130 and GroundSpot(tr.HitPos - dir * 24)
			if s and math.abs(s.z - ply:GetPos().z) < 160 then
				local score = s:Distance(goal)
				for _, old in ipairs(f.path) do if old:DistToSqr(s) < 150 * 150 then score = score + 350 end end
				if not best or score < bestScore then best, bestScore = s, score end
			end
		end
		return best
	end

	function VISIONS.guide.start(ply)
		local goals = GuideGoals(ply)
		if #goals == 0 then return end
		local f = { goal = goals[math.random(#goals)], path = {}, removeAt = CurTime() + 75, alpha = 0, moveAt = 0 }
		local spot = GuideSpot(ply, f)
		if not spot then return end
		local ent = BaseFigure(ply, spot, (ply:GetPos() - spot):Angle(), 0)
		if not ent then return end
		local dead
		for _, d in ipairs(deaths) do if d.who ~= ply and math.random(2) == 1 then dead = d.looks end end
		dead = dead or deaths[1] and deaths[1].who ~= ply and deaths[1].looks or LooksOf(ply)
		Dress(ent, dead)
		Play(ent, 0, "idle_all_01")
		f.ent = ent
		f.path[1] = spot
		PlayFor(ply, PickSound(SND_WHISPER), spot, 78, 82, 1)
		Tell(ply, "They want me to follow.")
		return f
	end

	function VISIONS.guide.think(ply, f, now, dt)
		local ent, goal = f.ent, f.goal.ent
		if not IsValid(goal) or (goal:IsWeapon() and IsValid(goal:GetOwner())) then EndVision(ply) return end
		local me = ply:GetPos()
		if not f.done and me:Distance(goal:GetPos()) < 170 then
			f.done = now
			local text
			if f.goal.body then
				local killer = goal.hgEmoKiller
				text = IsValid(killer) and ("The one who did it wore " .. ColourName(killer:GetPlayerColor()) .. ".") or "Nobody did this. Nobody we can name."
				if hg.organism and ply.isTraitor then text = "They know it was one of us." end
			else
				text = "Take it. You will need it."
			end
			PlayFor(ply, PickSound(SND_WHISPER), goal:GetPos(), 78, 70, 1)
			Tell(ply, text)
		end
		f.alpha = math.Approach(f.alpha, (f.done or f.leave) and 0 or 165, dt * 330)
		ent:SetColor(Color(200, 215, 235, f.alpha))
		if f.done then
			if f.alpha <= 0 then EndVision(ply) ply.ZC_HalluUntil = math.min(ply.ZC_HalluUntil or 0, now + 2) end
			return
		end
		-- turns to where it is and lifts a hand that way, looks back at you now and then
		local look = (now % 5 < 3.4 and goal:GetPos() or me) - ent:GetPos()
		ent:SetAngles(Angle(0, math.ApproachAngle(ent:GetAngles().y, look:Angle().y, dt * 160), 0))
		if not f.leave and (me:Distance(ent:GetPos()) < 150 or now > f.moveAt + 14 and f.moveAt > 0) then f.leave = true f.moveAt = now end
		if f.moveAt == 0 then f.moveAt = now end
		if f.leave and f.alpha <= 0 then
			local spot = GuideSpot(ply, f)
			if not spot or #f.path > 22 then EndVision(ply) return end
			f.path[#f.path + 1] = spot
			f.leave, f.moveAt = nil, now
			ent:SetPos(spot)
			PlayFor(ply, PickSound(SND_STEPS), spot, 72, 90, 0.8)
		end
	end

	-------------------------------------------------------- echo
	VISIONS.echo = {}
	local function EchoNear(ply, range)
		local me, best, bestD = ply:GetPos(), nil, range * range
		for _, d in ipairs(deaths) do
			if d.who ~= ply and d.killer ~= ply and d.by and not d.seen[ply] and CurTime() - d.at > 12 then
				local far = d.pos:DistToSqr(me)
				if far < bestD then best, bestD = d, far end
			end
		end
		return best
	end
	function VISIONS.echo.start(ply)
		local d = EchoNear(ply, 1000)
		if not d then return end
		d.seen[ply] = true
		local from = (d.from or d.pos) - d.pos
		from.z = 0
		if from:LengthSqr() < 100 then from = Angle(0, d.yaw + 180, 0):Forward() end
		from:Normalize()
		local victim = BaseFigure(ply, d.pos, Angle(0, d.yaw, 0), 0)
		local start = GroundSpot(d.pos + from * 190) or d.pos + from * 190
		local killer = BaseFigure(ply, start, (-from):Angle(), 0)
		if not victim or not killer then
			if IsValid(victim) then victim:Remove() end
			if IsValid(killer) then killer:Remove() end
			return
		end
		Dress(victim, d.looks)
		Dress(killer, d.by)
		Play(victim, 0, "idle_all_scared", "idle_all_01")
		Play(killer, 1, "walk_knife", "walk_all")
		killer:SetMaterial("models/debug/debugwhite")
		PlayFor(ply, PickSound(SND_WHISPER), d.pos, 84, 62, 1)
		Tell(ply, "It happened right here.")
		return { ent = victim, ents = { killer }, killer = killer, removeAt = CurTime() + 9, born = CurTime(), from = from, d = d }
	end
	function VISIONS.echo.think(ply, f, now, dt)
		local t = now - f.born
		local fade = math.Clamp(t / 0.8, 0, 1) * math.Clamp((8.2 - t) / 1.2, 0, 1)
		local killer = f.killer
		if not IsValid(killer) then EndVision(ply) return end
		f.ent:SetColor(Color(205, 215, 235, 190 * fade))
		if t < 3 then
			local at = f.d.pos + f.from * Lerp(t / 3, 190, 34)
			at = GroundSpot(at) or at
			killer:SetPos(at)
		elseif not f.hit then
			f.hit = true
			Play(killer, 0, "seq_meleeattack01", "range_melee", "idle_all_01")
			timer.Simple(0.25, function()
				if IsValid(f.ent) then Play(f.ent, 0, "death_01") f.ent:SetPlaybackRate(0.8) end
				PlayFor(ply, "physics/flesh/flesh_impact_bullet3.wav", f.d.pos, 80, 80, 1)
			end)
		end
		-- a shadow all the way, until he turns to you
		if t > 4.6 and not f.shown then
			f.shown = true
			killer:SetMaterial("")
			killer:SetAngles(Angle(0, (ply:GetPos() - killer:GetPos()):Angle().y, 0))
			Play(killer, 0, "idle_all_01")
			PlayFor(ply, PickSound(SND_WHOOSH), f.d.pos, 84, 60, 1)
		end
		killer:SetColor(f.shown and Color(255, 255, 255, 235 * fade) or Color(0, 0, 0, 225 * fade))
		if t > 8.2 then EndVision(ply) end
	end

	local function StartVision(ply, kind)
		if figures[ply] or not IsValid(ply) or not ply:Alive() then return false end
		if ply.organism and ply.organism.otrub then return false end
		local f = VISIONS[kind].start(ply)
		if not f then return false end
		f.vision, f.kind, f.lastMove = VISIONS[kind], kind, CurTime()
		figures[ply] = f
		return true
	end
	-- a killing nearby first, then whichever of the other two has something to go on
	local function AnyVision(ply)
		if EchoNear(ply, 700) and StartVision(ply, "echo") then return true end
		local a, b = "hunter", "guide"
		if math.random(100) <= 55 then a, b = b, a end
		return StartVision(ply, a) or StartVision(ply, b)
	end
	--//

	local function SpawnFigure(ply, kind)
		if not IsValid(ply) or not ply:Alive() then return end
		if figures[ply] then return end -- one active figure per target
		if not IsFracturedRound() then return end -- fake players only in Fractured

		local now = CurTime()
		local eyePos = ply:EyePos()
		local fwd = ply:GetAimVector()
		fwd.z = 0
		if fwd:LengthSqr() < 1 then
			fwd = ply:GetForward()
			fwd.z = 0
		end
		fwd:Normalize()
		local right = fwd:Angle():Right()

		if kind == "runpast" then
			-- spawn off to one side ahead of the player, run across their view
			local side = (math.random(2) == 1) and 1 or -1
			local dist = math.Rand(600, 900)
			local offset = (fwd * math.Rand(0.35, 0.8) + right * side) :GetNormalized() * dist
			local spot = GroundSpot(ply:GetPos() + offset)
			if not spot then return end
			if spot:DistToSqr(ply:GetPos()) < 250 * 250 then return end

			-- travel direction: across the view toward the other side
			local goal = ply:GetPos() - right * side * math.Rand(180, 300) + fwd * math.Rand(-60, 160)
			local dir = goal - spot
			dir.z = 0
			if dir:LengthSqr() < 1 then return end
			dir:Normalize()

			local ent = BaseFigure(ply, spot, dir:Angle(), 200)
			if not ent then return end
			local seq = SeqOr(ent, "run_all_01", "run_all", "walk_all")
			if seq > 0 then
				ent:SetSequence(seq)
				ent:SetCycle(0)
				pcall(ent.ResetSequenceInfo, ent)
			end

			figures[ply] = {
				ent = ent, kind = "runpast", dir = dir, speed = math.Rand(190, 240),
				lastMove = now, removeAt = now + math.Rand(3.5, 5), fadeAt = now + math.Rand(2.8, 4.2),
				baseAlpha = 200,
			}

			-- faint footsteps on the figure as it passes
			for _, delay in ipairs({0.7, 1.9}) do
				timer.Simple(delay, function()
					if IsValid(ent) and IsValid(ply) then
						PlayFor(ply, PickSound(SND_STEPS), ent:GetPos(), 62, math.Rand(92, 106), 0.65)
					end
				end)
			end

		elseif kind == "stare" then
			-- appear in front, face them, slowly fade away
			local placed
			for _ = 1, 4 do
				local ang = math.Rand(-35, 35)
				local dir = Angle(0, ply:GetAngles().y + ang, 0):Forward()
				local dist = math.Rand(160, 330)
				local spot = GroundSpot(eyePos + dir * dist)
				if spot then
					-- needs line of sight or it pops through a wall
					local tr = util.TraceLine{start = eyePos, endpos = spot + Vector(0, 0, 50), mask = MASK_SOLID_BRUSHONLY}
					if not tr.Hit or tr.Fraction > 0.85 then placed = spot break end
				end
			end
			if not placed then return end

			local faceAng = eyePos - placed
			faceAng.z = 0
			faceAng = faceAng:Angle()
			local ent = BaseFigure(ply, placed, faceAng, 190)
			if not ent then return end
			local seq = SeqOr(ent, "idle_all_01", "lineidle01", "idle01")
			if seq > 0 then
				ent:SetSequence(seq)
				ent:SetCycle(0)
				pcall(ent.ResetSequenceInfo, ent)
			end

			figures[ply] = {
				ent = ent, kind = "stare", removeAt = now + math.Rand(3.2, 4.6),
				fadeAt = now + math.Rand(1.8, 2.8), baseAlpha = 190,
			}

			PlayFor(ply, PickSound(SND_WHISPER), placed, 72, math.Rand(85, 105), 0.9)

		elseif kind == "scare" then
			-- jumpscare: right in your face, fully opaque, then gone
			local placed
			for _ = 1, 4 do
				local ang = math.Rand(-25, 25)
				local dir = Angle(0, ply:GetAngles().y + ang, 0):Forward()
				local dist = math.Rand(90, 140)
				local spot = GroundSpot(eyePos + dir * dist)
				if spot and spot:DistToSqr(ply:GetPos()) > 60 * 60 then
					local tr = util.TraceLine{start = eyePos, endpos = spot + Vector(0, 0, 55), mask = MASK_SOLID_BRUSHONLY}
					if not tr.Hit or tr.Fraction > 0.9 then placed = spot break end
				end
			end
			if not placed then return end

			local faceAng = eyePos - placed
			faceAng.z = 0
			faceAng = faceAng:Angle()
			local ent = BaseFigure(ply, placed, faceAng, 255)
			if not ent then return end
			local seq = SeqOr(ent, "idle_all_01", "lineidle01", "idle01")
			if seq > 0 then
				ent:SetSequence(seq)
				ent:SetCycle(0)
				pcall(ent.ResetSequenceInfo, ent)
			end

			figures[ply] = {
				ent = ent, kind = "scare", removeAt = now + math.Rand(1.1, 1.8),
				fadeAt = now + math.Rand(0.8, 1.2), baseAlpha = 255,
			}
		end
	end

	--\\ Noise bursts around a player
	local function NoiseBurst(ply)
		if not IsValid(ply) or not ply:Alive() then return end

		local count = math.random(1, 3)
		for i = 1, count do
			timer.Simple((i - 1) * math.Rand(0.4, 1.1), function()
				if not IsValid(ply) or not ply:Alive() then return end

				local roll = math.random(3)
				local pos = ply:GetPos() + Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(120, 450)
				pos.z = pos.z + math.Rand(10, 50)

				if roll == 1 then
					PlayFor(ply, PickSound(SND_STEPS), pos, 64, math.Rand(88, 108), 0.8)
				elseif roll == 2 then
					PlayFor(ply, PickSound(SND_RELOAD), pos, 66, math.Rand(92, 108), 0.85)
				else
					PlayFor(ply, PickSound(SND_WHISPER), pos, 68, math.Rand(80, 100), 0.85)
				end
			end)
		end
	end

	--\\ Events
	local function StartHallu(ply, forced)
		if not IsValid(ply) or not ply:Alive() then return end
		if ply.FracHallucinating then return end

		local now = CurTime()
		local duration = forced or math.Rand(math.max(5, cvHalluMin:GetFloat()), math.max(6, cvHalluMax:GetFloat()))

		ply.FracHallucinating = true
		ply.ZC_NextVision = now + math.Rand(6, 13)
		ply:SetNWBool(HALLU_NW, true)
		ply.ZC_HalluUntil = now + duration
		ply.ZC_NextFig = now + math.Rand(1, 4)
		ply.ZC_NextNoise = now + math.Rand(3, 7)

		-- a quiet tell: whisper behind you and a small jolt
		local behind = ply:GetPos() - ply:GetForward() * 120 + Vector(0, 0, 50)
		PlayFor(ply, PickSound(SND_WHISPER), behind, 70, math.Rand(78, 95), 0.9)
		pcall(ply.ViewPunch, ply, Angle(1.5, 0, 0))
		if ply.Notify then
			pcall(ply.Notify, ply, "you feel watched", 0, nil, 1, nil, Color(170, 130, 220, 255))
		end
	end

	-- the one place a hallucination is started or drawn out (sv_fractured.lua asks here).
	-- There used to be two clocks, and each ended what the other had begun within a second
	function hg.FracStartHallu(ply, seconds)
		if not IsValid(ply) or not ply:Alive() then return end
		if ply.FracHallucinating then
			ply.ZC_HalluUntil = math.max(ply.ZC_HalluUntil or 0, CurTime() + (seconds or 40))
		else
			StartHallu(ply, seconds)
		end
	end

	local function EndHallu(ply)
		ply.FracHallucinating = false
		ply:SetNWBool(HALLU_NW, false)
		ClearFigure(ply)
	end

	local function EventJumpscare(ply)
		if not IsValid(ply) or not ply:Alive() then return end

		SpawnFigure(ply, "scare")
		if not figures[ply] then return end

		PlayFor(ply, PickSound(SND_SCARE), ply:EyePos(), 100, math.Rand(85, 115), 1)
		pcall(ply.ViewPunch, ply, Angle(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-4, 4)))
	end

	local function EventSnatch(ply)
		if not IsValid(ply) or not ply:Alive() then return end
		if IsValid(ply.FakeRagdoll) or ply:InVehicle() then return end

		local oldPos = ply:GetPos()

		for _ = 1, 4 do
			local offset = Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(400, 700)
			local spot = GroundSpot(oldPos + offset)
			if not spot then continue end

			-- destination must be clear enough to stand in
			local check = util.TraceHull{
				start = spot + Vector(0, 0, 4),
				endpos = spot + Vector(0, 0, 68),
				mins = Vector(-16, -16, 0),
				maxs = Vector(16, 16, 4),
				mask = MASK_SOLID_BRUSHONLY,
			}
			if check.StartSolid or check.Hit then continue end

			pcall(ply.ScreenFade, ply, SCREENFADE.IN, Color(0, 0, 0, 255), 0.1, 0.3)
			ply:SetPos(spot)
			ply:SetVelocity(vecZero2D)
			PlayFor(ply, PickSound(SND_WHOOSH), oldPos + Vector(0, 0, 40), 80, math.Rand(85, 110), 0.95)

			-- something followed you here
			timer.Simple(math.Rand(0.8, 1.6), function()
				if IsValid(ply) and ply:Alive() then
					local near = ply:GetPos() + Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(150, 300)
					PlayFor(ply, PickSound(SND_WHISPER), near, 66, math.Rand(78, 95), 0.8)
				end
			end)
			return
		end
	end

	local function EventDance(ply)
		if not IsValid(ply) or not ply:Alive() then return end
		if IsValid(ply.FakeRagdoll) or ply:InVehicle() then return end

		local acts = {"act dance", "act robot", "act muscle"}
		ply:ConCommand(acts[math.random(#acts)])

		-- the body finds it funny too
		if hg.FracPlayerLaugh then pcall(hg.FracPlayerLaugh, ply, true) end

		-- sometimes the body keeps going
		if math.Rand(0, 100) < 25 then
			timer.Simple(math.Rand(6, 9), function()
				if IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll) and not ply:InVehicle() then
					ply:ConCommand(acts[math.random(#acts)])
				end
			end)
		end
	end

	-- Jumpscares are rare, and only ever roll inside the Fractured round.
	local EVENTS = {
		{weight = 1, fn = EventJumpscare, fractured = true},
		{weight = 2, fn = EventSnatch},
		{weight = 2, fn = EventDance},
		{weight = 3, fn = NoiseBurst},
	}

	local function PickEvent()
		local fractured = IsFracturedRound()
		local total = 0

		for _, e in ipairs(EVENTS) do
			if not e.fractured or fractured then total = total + e.weight end
		end
		if total == 0 then return nil end

		local r = math.Rand(0, total)
		for _, e in ipairs(EVENTS) do
			if not e.fractured or fractured then
				r = r - e.weight
				if r <= 0 then return e.fn end
			end
		end

		return nil
	end

	--\\ Director
	local nextEvent = 0

	hook.Add("Think", "ZC_WeirdDirector", function()
		if not cvEnable:GetBool() then return end

		local now = CurTime()

		-- The whole director (hallucinations, dancing, snatches, whispers,
		-- jumpscares, face chaos) only exists for the Fractured homicide
		-- submode. Every other round stays completely clean.
		if not IsFracturedRound() then
			-- a round can end mid-hallucination, so don't leave the state
			-- (or a leftover figure) stuck on anyone
			for _, ply in ipairs(player.GetAll()) do
				if ply.FracHallucinating then
					EndHallu(ply)
				end
				if figures[ply] then
					ClearFigure(ply)
				end
			end

			-- keep the roll timer re-armed so the first event of a Fractured
			-- round does not fire the instant the round starts
			nextEvent = now + math.Rand(0.6, 1.4) * math.max(5, cvInterval:GetFloat())
			return
		end

		for _, ply in ipairs(player.GetAll()) do
			-- hallucination window upkeep
			if ply.FracHallucinating then
				if not ply:Alive() or now >= (ply.ZC_HalluUntil or 0) then
					EndHallu(ply)
				else
					-- the visions: they do something, and they mean something
					if now >= (ply.ZC_NextVision or 0) and not figures[ply] then
						ply.ZC_NextVision = now + (AnyVision(ply) and math.Rand(24, 36) or 4)
						ply.ZC_NextFig = math.max(ply.ZC_NextFig or 0, now + 8)
					end

					-- fake figures while hallucinating
					if now >= (ply.ZC_NextFig or 0) then
						ply.ZC_NextFig = now + math.Rand(cvFigGapMin:GetFloat(), cvFigGapMax:GetFloat())
						SpawnFigure(ply, math.Rand(0, 100) < 55 and "runpast" or "stare")
					end

					-- noises while hallucinating
					if now >= (ply.ZC_NextNoise or 0) then
						ply.ZC_NextNoise = now + math.Rand(cvNoiseMin:GetFloat(), cvNoiseMax:GetFloat())
						NoiseBurst(ply)
					end
				end
			end

			-- figure upkeep (movement, fading, removal)
			local f = figures[ply]
			if f then
				local ent = f.ent
				if not IsValid(ent) or not IsValid(ply) then
					figures[ply] = nil
				elseif not ply:Alive() then
					ClearFigure(ply)
				elseif f.vision then
					local dt = math.Clamp(now - (f.lastMove or now), 0, 0.25)
					f.lastMove = now
					local ok, err = pcall(f.vision.think, ply, f, now, dt)
					if not ok then ErrorNoHalt("[visions] " .. tostring(err) .. "\n") end
					if not ok or now >= f.removeAt then ClearFigure(ply) end
				elseif f.kind == "runpast" then
					local dt = now - (f.lastMove or now)
					f.lastMove = now
					if dt > 0 and dt < 0.5 then
						local nextPos = ent:GetPos() + f.dir * f.speed * dt
						nextPos.z = ent:GetPos().z
						ent:SetPos(nextPos)
						ent:SetAngles(f.dir:Angle())
					end
					if now >= f.removeAt then
						ClearFigure(ply)
					elseif now >= f.fadeAt then
						local frac = math.Clamp((f.removeAt - now) / math.max(0.1, f.removeAt - f.fadeAt), 0, 1)
						ent:SetColor(Color(255, 255, 255, f.baseAlpha * frac))
					end
				else
					-- stare + scare: fade near the end, then remove
					if now >= f.removeAt then
						ClearFigure(ply)
					elseif now >= f.fadeAt then
						local frac = math.Clamp((f.removeAt - now) / math.max(0.1, f.removeAt - f.fadeAt), 0, 1)
						ent:SetColor(Color(255, 255, 255, f.baseAlpha * frac))
					end
				end
			end
		end

		-- one-off event roll
		if now < nextEvent then return end
		nextEvent = now + math.Rand(0.6, 1.4) * math.max(5, cvInterval:GetFloat())

		local pool = {}
		for _, ply in ipairs(player.GetAll()) do
			if ply:Alive() and not ply:IsBot() and not ply.FracHallucinating then
				pool[#pool + 1] = ply
			end
		end
		if #pool == 0 then return end

		local target = pool[math.random(#pool)]

		if math.Rand(0, 100) < cvHalluChance:GetFloat() then
			StartHallu(target)
		else
			local fn = PickEvent()
			if fn then fn(target) end
		end
	end)

	-- hg_halluc hunter|guide|echo|stare|runpast|scare, or nothing for a whole spell of it
	concommand.Add("hg_halluc", function(ply, _, args)
		if not IsValid(ply) or not (ply:IsAdmin() or game.SinglePlayer()) then return end
		testUntil = CurTime() + 90
		local kind = args[1]
		ClearFigure(ply)
		if not kind then
			ply.FracHallucinating = false
			StartHallu(ply, 75)
			ply.ZC_NextVision = CurTime() + 2
			return
		end
		if VISIONS[kind] then
			if not StartVision(ply, kind) then ply:ChatPrint("[halluc] " .. kind .. ": nothing to show here (echo needs a killing nearby, guide a body or a gun further off)") end
		else
			SpawnFigure(ply, kind)
		end
	end)
end

if CLIENT then

	-- local-only world sound from the director
	net.Receive("ZC_WeirdSound", function()
		local path = net.ReadString()
		local pos = net.ReadVector()
		local level = net.ReadUInt(8)
		local pitch = net.ReadUInt(8)
		local vol = net.ReadFloat()
		if path == "" then return end
		sound.Play(path, pos, level, pitch, vol)
	end)

	--\\ Face chaos: other players' faces get wrong while YOU hallucinate.
	-- Re-applied every PreRender so it wins against the per-frame mouth/blink
	-- system in cl_utility (mouthmove stomps jaw/mouth/blink in Think).
	local FACE_MODES = {
		{jaw_drop = 1, wrinkler = 0.8, half_closed = 0.6, eyes_updown = 1, lower_lip = 0.5},
		{jaw_drop = 0.9, left_mouth_drop = 1, right_mouth_drop = 0.9, eyes_right = 1, eyes_updown = 0.4},
		{blink = 0.9, wrinkler = 1, half_closed = 1, jaw_drop = 0.25, eyes_updown = 1},
		{left_part = 1, right_part = 0.2, jaw_drop = 0.6, eyes_right = 1, lower_lip = 0.8},
		{jaw_drop = 1, blink = 1, eyes_updown = 0.7},
	}

	local touched = setmetatable({}, {__mode = "k"})

	local function ZeroIds(ent, ids)
		for _, id in ipairs(ids or {}) do
			if id then pcall(ent.SetFlexWeight, ent, id, 0) end
		end
	end

	local function ChaosEnt(ent)
		if not IsValid(ent) then return end
		local now = CurTime()
		local data = touched[ent]

		if data and now < data.untilTime then
			-- keep re-applying so the mouth/blink system can not take the face back
			for id, weight in pairs(data.weights or {}) do
				pcall(ent.SetFlexWeight, ent, id, weight)
			end
			return
		end

		if data then ZeroIds(ent, data.ids) end

		local mode = FACE_MODES[math.random(#FACE_MODES)]
		local ids, weights = {}, {}
		for name, weight in pairs(mode) do
			local id = ent:GetFlexIDByName(name)
			if id then
				ids[#ids + 1] = id
				weights[id] = weight
			end
		end
		touched[ent] = {ids = ids, weights = weights, untilTime = now + math.Rand(1.5, 3.5)}
	end

	hook.Add("PreRender", "ZC_FaceChaos", function()
		local lply = LocalPlayer()
		local on = IsValid(lply) and lply:Alive() and lply:GetNWBool(HALLU_NW, false)

		if not on then
			if next(touched) then
				for ent, data in pairs(touched) do
					if IsValid(ent) then ZeroIds(ent, data.ids) end
				end
				for ent in pairs(touched) do touched[ent] = nil end
			end
			return
		end

		local lpos = lply:GetPos()
		for _, ply in ipairs(player.GetAll()) do
			if ply == lply then continue end
			if ply:GetPos():DistToSqr(lpos) > 700 * 700 then continue end

			ChaosEnt(ply)

			local rag = ply:GetNWEntity("FakeRagdoll")
			if IsValid(rag) then ChaosEnt(rag) end
		end
	end)

	-- spawned figures get a fixed dead-eyed face (only the target's client has them)
	hook.Add("OnEntityCreated", "ZC_FigureFace", function(ent)
		if ent:GetClass() ~= "ent_zc_anim" then return end
		timer.Simple(0.4, function()
			if not IsValid(ent) then return end
			local jaw = ent:GetFlexIDByName("jaw_drop")
			if jaw then pcall(ent.SetFlexWeight, ent, jaw, 0.85) end
			local eyes = ent:GetFlexIDByName("eyes_updown")
			if eyes then pcall(ent.SetFlexWeight, ent, eyes, 1) end
			local blink = ent:GetFlexIDByName("blink")
			if blink then pcall(ent.SetFlexWeight, ent, blink, 0.3) end
		end)
	end)
end
