-- ============================================================================
-- Fractured emotion system (server). Replaces the old mcity-based module.
--
-- Every player has ten meters (0-100) that rise and fall from what happens to
-- them each second:
--   isolation  alone 2 min with nobody around -> grey screen, sobbing, paranoia
--              (traitors: 6 min, then five times slower, paranoia too)
--   sadness    blood loss, suffering, deaths, corpses (beheaded = a lot) -> blue-grey, sobbing
--   anger      being attacked / fighting
--   happiness  being around people with nothing bad happening; traitors: killing
--   joy        long happiness -> sometimes a laugh
--   anguish    heavy pain, amputations, cut arteries, broken / dislocated limbs
--   bravery    hero only: fighting anything that threatens them, just after a kill
--   bloodlust  traitors only: anger, the urge when alone with one person
--   scared     tragedies seen while already sad or isolated -> real crying
--   paranoia   isolation + fear -> a black figure behind / beside the player that
--              is gone the moment they turn to it, or (rarely) charges them
-- Thoughts go through the ZCity notify system (ply:Notify) with a global
-- per-player gap, per-emotion cooldowns and no immediate repeats. Nothing is
-- said in the first part of a round. Low karma makes negative emotions build
-- slightly faster. Active only in homicide modes (base "hmcd") while the round is on,
-- plus classes listed in E.Classes. Client side: cl_emotion.lua.
-- ============================================================================
if not SERVER then return end

hg = hg or {}
hg.organism = hg.organism or {}
hg.organism.module = hg.organism.module or {}

-- the organism loader still calls these; the new system runs on its own timer
hg.organism.module.emotion = {}
hg.organism.module.emotion[1] = function(org) end

util.AddNetworkString("hg_emo_fx")
util.AddNetworkString("hg_emo_halluc")

hg.Emotions = hg.Emotions or {}
local E = hg.Emotions

local cvForce = CreateConVar("hg_emotions_force", "0", FCVAR_ARCHIVE, "Testing: run emotions in any mode/state and skip the round-start quiet time.", 0, 1)
local cvOn = CreateConVar("hg_emotions_enabled", "1", FCVAR_ARCHIVE, "Fractured emotion system on/off.", 0, 1)

E.Meters = { "isolation", "sadness", "anger", "happiness", "joy", "anguish", "bravery", "bloodlust", "scared", "paranoia" }
-- classes that feel emotions in any mode (as well as everyone in homicide)
E.Classes = { indian = true }

E.TICK = 1               -- seconds between updates
E.ROUND_QUIET = 45       -- no emotion thoughts in the first seconds of a round
E.THOUGHT_GAP = { 30, 55 }    -- between any two emotion thoughts
E.EMO_COOLDOWN = { 90, 160 }  -- before the same emotion speaks again
E.NEAR = 700             -- "with people" distance (needs line of sight)
E.ALONE_AFTER = 120      -- seconds alone before isolation builds
E.TRAITOR_ALONE_AFTER = 360 -- the same for traitors: being alone is part of the job
E.TRAITOR_LONELY_MUL = 0.2  -- traitors: isolation, the sadness it causes and paranoia build at this rate

-- ---------------------------------------------------------------------------
-- thoughts (many from mcity's emotion module)
-- ---------------------------------------------------------------------------
local T = {
	isolation = {
		"It's too quiet..",
		"I shouldn't have wandered off on my own.",
		"I keep thinking about the others. Are they even alive?",
		"Someone is looking at me...",
		"I need to find someone..",
		"Every small sound is making me jump.",
		"I left them all behind..",
		"Being alone in here is the worst part.",
	},
	isolation_better = {
		"It's good to hear another voice.",
		"I feel a little better with someone around.",
		"Okay.. I'm not alone anymore.",
		"These people make me feel safe.. for now..",
	},
	sadness = {
		"Everything feels pointless...",
		"I miss how things used to be...",
		"I feel so empty inside...",
		"I'm so tired of feeling this way...",
		"Why does everything hurt so much?",
		"Why can I never do anything right..",
		"Nothing brings me joy...",
		"I don't know how much more of this I can take.",
	},
	sadness_blood = {
		"I've lost too much blood. I feel cold.",
		"My hands won't stop shaking..",
		"I'm getting weaker by the minute..",
	},
	witness = {
		"No... They're dead..",
		"I just watched someone die.",
		"That could have been me.",
		"I can't stop seeing it.",
	},
	corpse = {
		"There's a body here...",
		"Who did this?",
		"Holy shit..",
		"They were alive a little while ago.",
		"I don't want to end up like that.",
	},
	behead = {
		"Their head...",
		"Oh god..",
		"I'm going to be sick..",
		"I'll never forget this..",
	},
	guilt = {
		"The weight of my actions...",
		"I killed someone..",
		"I keep seeing their faces.",
	},
	anger = {
		"This is what you get.",
		"Come here. I'll kill you.",
		"You picked the wrong person.",
		"I'm not going down without a fight.",
		"I want to rip them apart.",
	},
	anger_hurt = {
		"That bastard hit me.",
		"Who the hell was that?",
		"Oh, you'll regret that.",
	},
	happiness = {
		"It's nice not being alone.",
		"Maybe things will be okay.",
		"I feel safe around these people.",
		"For a moment I almost forgot where I was.",
		"This isn't so bad.",
	},
	-- traitors, right after a kill and while the feeling lasts
	traitor_kill = {
		"That felt good.",
		"One down.",
		"They never saw it coming.",
		"I should have done that sooner.",
	},
	traitor_happy = {
		"I could get used to this.",
		"I haven't felt this good in a long time.",
		"Who's next?",
	},
	joy = {
		"I can't stop smiling.",
		"I feel great right now.",
		"Whatever happens, this moment is good.",
	},
	laugh = {
		"I needed that.",
	},
	anguish = {
		"This pain is unbearable...",
		"Make it stop. Please make it stop.",
		"I can't think. It hurts too much.",
		"I just want it all to stop...",
	},
	anguish_amputated = {
		"My limb... it's gone. It's just gone.",
		"I keep reaching with a hand that isn't there.",
	},
	anguish_artery = {
		"It won't stop pumping out. I'm bleeding out.",
		"So much blood. I need to stop it.",
	},
	anguish_bone = {
		"I heard it snap. It's broken.",
		"I can't move it. Something is really wrong with it.",
	},
	bravery = {
		"Not today.",
		"I'm the one who has to stop this.",
		"Keep it together.", 
		"People are counting on me.",
		"I won't let anyone else get hurt.",
	},
	bravery_kill = {
		"It's done. I did what I had to.",
		"Keep moving.",
		"I had no choice..",
	},
	bloodlust = {
		"The anger keeps building. I need to let it out.",
		"I can feel my pulse in my hands.",
		"Soon.",
	},
	bloodlust_urge = {
		"Just the two of us. Nobody would see.",
		"Now. Do it now, while they're alone.",
		"They have no idea. It would be so easy.",
		"Nobody's around. This is my chance.",
	},
	scared = {
		"I can't breathe..",
		"I can't do this.",
		"Something bad is going to happen...",
		"Why am I so scared?",
		"I can't stop shaking.",
		"I'm drowning in my own thoughts...",
		"WHY.. WHY?",
		"There's no escape from this...",
	},
	paranoia = {
		"Someone is following me..",
		"Did that shadow just move?",
		"I can't trust anyone here.",
		"They're watching me..",
	},
	halluc = {
		"Was someone standing there?",
		"I swear I saw someone.",
		"What the fuck was that?",
	},
	cry = {
		"I can't hold back the tears...",
		"I can't stop crying.",
	},
}
E.Thoughts = T

-- crying sounds: sobs for isolation / sadness, harder crying for fear /
-- paranoia. Not cry1.wav / cry2.wav: those are the horror ones (homicide_fear)
local SOBS = {
	male = { "armartery/male/sob_1.mp3", "armartery/male/sob_2.mp3", "armartery/male/sob_3.mp3" },
	female = { "armartery/female/sob_1.mp3", "armartery/female/sob_2.mp3", "armartery/female/sob_3.mp3" },
}
local CRIES = {
	male = SOBS.male,
	female = { "armartery/female/femalecry.mp3", "armartery/female/sob_1.mp3", "armartery/female/sob_2.mp3" },
}
-- no laugh sounds in the content packs: Half-Life 2 ones
local LAUGHS = {
	male = { "vo/npc/barney/ba_laugh01.wav", "vo/npc/barney/ba_laugh02.wav", "vo/npc/barney/ba_laugh03.wav", "vo/npc/barney/ba_laugh04.wav" },
	female = { "vo/eli_lab/al_laugh01.wav", "vo/eli_lab/al_laugh02.wav" },
}

-- ---------------------------------------------------------------------------
-- state
-- ---------------------------------------------------------------------------
local Rand, Clamp, min, max = math.Rand, math.Clamp, math.min, math.max

local function NewState()
	local now = CurTime()
	local st = { m = {}, cd = {}, last = {}, seen = setmetatable({}, { __mode = "k" }) }
	for _, k in ipairs(E.Meters) do st.m[k] = 0 end
	st.lastNear = now
	st.lastSpoke = 0
	st.lastHurt, st.lastHit, st.lastKill, st.lastTragedy, st.lastDisrupt = 0, 0, 0, 0, 0
	st.nextThought = 0
	st.lastThought = 0
	st.nextCry, st.nextLaugh, st.nextHalluc = now + 20, now + 60, now + 40
	st.fxG, st.fxB = 0, 0
	st.wasIsolated = false
	return st
end

local function State(ply)
	local st = ply.hgEmo
	if not st then st = NewState() ply.hgEmo = st end
	return st
end
E.State = State

local function SendFX(ply, g, b)
	net.Start("hg_emo_fx")
		net.WriteUInt(g, 7)
		net.WriteUInt(b, 7)
	net.Send(ply)
end

local function Reset(ply)
	if not IsValid(ply) then return end
	local had = ply.hgEmo and (ply.hgEmo.fxG > 0 or ply.hgEmo.fxB > 0)
	ply.hgEmo = NewState()
	if had then SendFX(ply, 0, 0) end
end
E.Reset = Reset

local function Female(ply)
	return ThatPlyIsFemale and ThatPlyIsFemale(ply) and "female" or "male"
end

-- low karma = slightly more vulnerable to negative emotions
-- (karma 100 -> 1x, 50 -> 1.1x, 0 and below -> 1.2x)
local function Vulnerability(ply)
	local k = tonumber(ply.Karma) or 100
	return Clamp(1 + (100 - k) / 500, 0.95, 1.2)
end
E.Vulnerability = Vulnerability

local roundOnAt
local function ModeActive()
	if not cvOn:GetBool() then return false end
	if cvForce:GetBool() then return true end
	if not zb or zb.ROUND_STATE ~= 1 then return false end
	local r = CurrentRound and CurrentRound()
	return r and (r.name == "hmcd" or r.base == "hmcd") or false
end

local function PlayerFeels(ply, modeOn)
	if not ply:Alive() or not ply.organism then return false end
	if modeOn then return true end
	if not cvOn:GetBool() then return false end
	return E.Classes[ply.PlayerClassName or ""] and zb and zb.ROUND_STATE == 1 or false
end

-- ---------------------------------------------------------------------------
-- thoughts
-- ---------------------------------------------------------------------------
local function Pick(pool, lastIdx)
	local n = #pool
	if n == 1 then return pool[1], 1 end
	local i = math.random(n)
	if i == lastIdx then i = i % n + 1 end
	return pool[i], i
end

-- force: an event thought (witnessing a death etc.) - skips the long gap but
-- never comes within 8 s of another emotion thought
local function Say(ply, st, emo, poolName, force)
	local now = CurTime()
	if not cvForce:GetBool() and roundOnAt and now < roundOnAt + E.ROUND_QUIET then return false end
	if ply.organism and ply.organism.otrub then return false end
	if force then
		if now < st.lastThought + 8 then return false end
	else
		if now < st.nextThought or (st.cd[emo] or 0) > now then return false end
	end
	local pool = T[poolName or emo]
	if not pool then return false end
	local line, idx = Pick(pool, st.last[poolName or emo])
	st.last[poolName or emo] = idx
	ply:Notify(line, 0, "hgemo_thought", 0)
	st.lastThought = now
	st.nextThought = now + Rand(E.THOUGHT_GAP[1], E.THOUGHT_GAP[2])
	st.cd[emo] = now + Rand(E.EMO_COOLDOWN[1], E.EMO_COOLDOWN[2])
	return true
end
E.Say = Say

-- ---------------------------------------------------------------------------
-- sounds
-- ---------------------------------------------------------------------------
local function Cry(ply, st, real)
	local sex = Female(ply)
	local pool = real and CRIES[sex] or SOBS[sex]
	ply:EmitSound(pool[math.random(#pool)], 75, math.random(96, 104), 1, CHAN_VOICE)
	ply:ViewPunch(Angle(Rand(1, 2.5), 0, 0))
	st.cryingUntil = CurTime() + 4
	st.nextCry = CurTime() + Rand(20, 35)
	if not st.toldCry then
		st.toldCry = Say(ply, st, "cry", "cry", true)
	end
end
E.Cry = Cry

local function Laugh(ply, st)
	local pool = LAUGHS[Female(ply)]
	ply:EmitSound(pool[math.random(#pool)], 70, math.random(97, 105), 1, CHAN_VOICE)
	st.nextLaugh = CurTime() + Rand(90, 180)
	Say(ply, st, "joy", "laugh", true)
end
E.Laugh = Laugh

E.CHARGE_CHANCE = 0.12 -- how often a figure charges the player instead of vanishing
E.DIZZY_TIME = 5       -- seconds of dizziness when it reaches them
local DIZZY_AMOUNT = 5

-- The black figure exists only on that player's screen (cl_emotion.lua picks the
-- spot and moves it). The client reports back how it ended, once per figure.
-- by: the admin who sent it, or nil
local function SendFigure(ply, charge, by)
	if ply.hgPigeons and not by then return end -- (nothing else screams while the birds have them: gib/sv_pigeons.lua)
	ply.hgEmoFigure = { charge = charge, by = by, untilT = CurTime() + 60 }
	net.Start("hg_emo_halluc")
		net.WriteBool(charge)
		net.WriteBool(by ~= nil)
	net.Send(ply)
end
E.SendFigure = SendFigure

-- dizzy for E.DIZZY_TIME seconds, then back to whatever it was
local function Dizzy(ply)
	local org = ply.organism
	if not org then return end
	local id = "HG_EmoDizzy_" .. ply:EntIndex()
	if ply.hgEmoDizzy ~= org or not timer.Exists(id) then
		ply.hgEmoDizzy = org
		org.disorientation = (tonumber(org.disorientation) or 0) + DIZZY_AMOUNT
	end
	local function Push()
		ply.fullsend = true
		if hg.send_organism then pcall(hg.send_organism, org, ply) end
	end
	timer.Create(id, E.DIZZY_TIME, 1, function()
		if not IsValid(ply) then return end
		ply.hgEmoDizzy = nil
		if ply.organism ~= org then return end
		-- it wears off by itself at 0.2 a second: take away only what is left
		org.disorientation = max((tonumber(org.disorientation) or 0) - (DIZZY_AMOUNT - E.DIZZY_TIME * 0.2), 0)
		Push()
	end)
	Push()
	ply:ViewPunch(Angle(Rand(-14, -8), Rand(-10, 10), Rand(-14, 14)))
end
E.Dizzy = Dizzy

-- how a figure ended: 0 = seen and gone, 1 = it reached the player, 2 = no room for it
net.Receive("hg_emo_halluc", function(_, ply)
	local result = net.ReadUInt(2)
	local fig = ply.hgEmoFigure
	if not fig then return end
	ply.hgEmoFigure = nil
	if CurTime() > fig.untilT then return end
	if result == 2 then
		if IsValid(fig.by) then fig.by:ChatPrint("[abuse] no room for the black figure near " .. ply:Nick()) end
		return
	end
	if not ply:Alive() then return end
	if result == 1 and fig.charge then Dizzy(ply) end
	timer.Simple(result == 1 and 2 or Rand(0.8, 1.8), function()
		if IsValid(ply) and ply:Alive() then Say(ply, State(ply), "paranoia", "halluc", true) end
	end)
end)

local function Hallucinate(ply, st, charge)
	if charge == nil then charge = math.random() < E.CHARGE_CHANCE end
	SendFigure(ply, charge)
	st.nextHalluc = CurTime() + Rand(50, 110)
end
E.Hallucinate = Hallucinate

-- ---------------------------------------------------------------------------
-- events
-- ---------------------------------------------------------------------------
local violence = {} -- recent { pos, time } of fights and deaths, for "disruption"

local function AddViolence(pos)
	violence[#violence + 1] = { pos, CurTime() }
	if #violence > 24 then table.remove(violence, 1) end
end

local function Bump(st, k, amount, vul)
	st.m[k] = Clamp(st.m[k] + amount * (vul or 1), 0, 100)
end

-- a tragedy (death / corpse / beheading) for ply
local function Tragedy(ply, st, sad, poolName)
	if not PlayerFeels(ply, ModeActive()) then return end
	if ply.isTraitor then return end -- traitors don't mourn
	local vul = Vulnerability(ply)
	local wasLow = st.m.sadness >= 35 or st.m.isolation >= 35
	Bump(st, "sadness", sad, vul)
	Bump(st, "happiness", -sad * 2)
	Bump(st, "joy", -sad * 2)
	st.lastTragedy = CurTime()
	st.lastDisrupt = CurTime()
	if wasLow then
		-- already sad / alone: this tips into fear, more crying
		Bump(st, "scared", 18 + sad * 0.6, vul)
		Bump(st, "paranoia", 8, vul)
		st.nextCry = min(st.nextCry, CurTime() + Rand(1, 4))
		if not Say(ply, st, "scared", "scared", true) then Say(ply, st, "sadness", poolName, true) end
	else
		Bump(st, "scared", sad * 0.3, vul)
		Say(ply, st, "sadness", poolName, true)
	end
end
E.Tragedy = Tragedy

local function PlayerOf(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
end

-- Who had a hand in what happened to somebody: nobody is shocked by a death they caused,
-- whether it was the last hit, the cut they bled out from or the choke that put them down.
-- Kept until the victim spawns again; it moves onto the body when they die.
local function Blame(victim, by)
	by = PlayerOf(by)
	if not by or by == victim or not IsValid(victim) then return end
	victim.hgEmoHurtBy = victim.hgEmoHurtBy or setmetatable({}, { __mode = "k" })
	victim.hgEmoHurtBy[by] = true
end
E.Blame = Blame

-- a thing that did it: who threw it, laid it, drove it or was the last to hold it
local function Causes(victim, ent)
	if not IsValid(ent) or ent:IsPlayer() then return end
	Blame(victim, ent:GetOwner())
	Blame(victim, ent:GetPhysicsAttacker(20))
	Blame(victim, ent.GetCreator and ent:GetCreator())
	Blame(victim, ent.owner or ent.Owner or ent.Attacker)
	if ent.GetDriver then Blame(victim, ent:GetDriver()) end
	local up = ent:GetParent()
	if IsValid(up) and up ~= ent then Blame(victim, up:GetOwner()) end
end

hook.Add("HomigradDamage", "HG_Emotions_Blame", function(victim, dmg)
	victim = PlayerOf(victim)
	if not victim or not dmg then return end
	Blame(victim, dmg:GetAttacker())
	Causes(victim, dmg:GetAttacker())
	Causes(victim, dmg:GetInflictor())
	if IsValid(victim:GetNWEntity("ChokedBy")) then Blame(victim, victim:GetNWEntity("ChokedBy")) end
end)

hook.Add("PostEntityTakeDamage", "HG_Emotions", function(ent, dmg, took)
	if not took then return end
	local atk = dmg:GetAttacker()
	atk = IsValid(atk) and atk:IsPlayer() and atk or nil
	local victim = PlayerOf(ent)

	-- a corpse damaged by a player: they "caused" whatever is done to it
	if not victim and atk and ent:IsRagdoll() then
		ent.hgEmoHurtBy = ent.hgEmoHurtBy or setmetatable({}, { __mode = "k" })
		ent.hgEmoHurtBy[atk] = true
		return
	end
	if not victim or not atk or atk == victim then return end
	if not victim:Alive() then return end

	local now = CurTime()
	local vs, as = State(victim), State(atk)
	local amount = dmg:GetDamage()
	vs.lastHurt, vs.lastHurtBy = now, atk
	as.lastHit, as.lastHitWho = now, victim
	vs.lastDisrupt, as.lastDisrupt = now, now
	Blame(victim, atk)
	AddViolence(victim:GetPos())

	local modeOn = ModeActive()
	if PlayerFeels(victim, modeOn) then
		local vul = Vulnerability(victim)
		Bump(vs, "anger", Clamp(8 + amount * 0.6, 8, 25))
		Bump(vs, "happiness", -20)
		Bump(vs, "joy", -30)
		if vs.m.isolation > 40 then Bump(vs, "scared", 10, vul) end
		if not vs.saidHurt or now > vs.saidHurt + 40 then
			if Say(victim, vs, "anger", "anger_hurt", true) then vs.saidHurt = now end
		end
	end
	if PlayerFeels(atk, modeOn) then
		Bump(as, "anger", 5)
		if not atk.isTraitor then Bump(as, "happiness", -10) end
	end
end)

hook.Add("PlayerDeath", "HG_Emotions", function(victim, inflictor, attacker)
	local now = CurTime()
	local pos = victim:GetPos()
	AddViolence(pos)
	local killer = PlayerOf(attacker)
	if killer == victim then killer = nil end
	Blame(victim, attacker)
	Blame(victim, inflictor)
	Blame(victim, victim:GetPhysicsAttacker(10))
	Causes(victim, attacker)
	Causes(victim, inflictor)
	local caused = victim.hgEmoHurtBy or {}
	local modeOn = ModeActive()

	if killer and killer:Alive() and PlayerFeels(killer, modeOn) then
		local ks = State(killer)
		ks.lastKill = now
		if killer.isTraitor then
			-- see HG_KillCredited below
		elseif killer.isGunner then
			Say(killer, ks, "bravery", "bravery_kill", true)
		else
			Bump(ks, "sadness", 12, Vulnerability(killer))
			Bump(ks, "happiness", -40)
			Say(killer, ks, "sadness", "guilt", true)
		end
	end

	-- the body: remember who caused it, so the killer never mourns it
	timer.Simple(0.2, function()
		if not IsValid(victim) then return end
		local rag = victim:GetNWEntity("RagdollDeath")
		if not IsValid(rag) then rag = victim.FakeRagdoll end
		if not IsValid(rag) then return end
		rag.hgEmoCorpse = true
		rag.hgEmoKiller = killer
		rag.hgEmoHurtBy = rag.hgEmoHurtBy or setmetatable({}, { __mode = "k" })
		for by in pairs(caused) do rag.hgEmoHurtBy[by] = true end
		-- (and whoever the kill was given to only after that)
		for by in pairs(victim.hgEmoHurtBy or {}) do rag.hgEmoHurtBy[by] = true end
	end)

	-- witnesses
	local eye = victim:EyePos()
	for _, w in player.Iterator() do
		if w == victim or caused[w] or not w:Alive() or not PlayerFeels(w, modeOn) then continue end
		local wp = w:EyePos()
		local d2 = wp:DistToSqr(eye)
		if d2 > 1500 * 1500 then continue end
		local dir = (eye - wp):GetNormalized()
		if d2 > 300 * 300 and w:GetAimVector():Dot(dir) < 0.3 then continue end
		local tr = util.TraceLine({ start = wp, endpos = eye, filter = { w, victim }, mask = MASK_SOLID_BRUSHONLY })
		if tr.Hit then continue end
		local ws = State(w)
		Tragedy(w, ws, d2 < 400 * 400 and 18 or 11, "witness")
		ws.seenVictims = ws.seenVictims or setmetatable({}, { __mode = "k" })
		ws.seenVictims[victim] = true
	end

	Reset(victim)
end)

-- A traitor enjoys it. Uses the kill credit from the XP system, so someone who
-- bleeds out later still counts. Killing a fellow traitor brings nothing.
hook.Add("HG_KillCredited", "HG_Emotions", function(killer, victim)
	Blame(victim, killer)
	if not killer.isTraitor or victim.isTraitor or not killer:Alive() then return end
	if not PlayerFeels(killer, ModeActive()) then return end
	local ks = State(killer)
	ks.lastKill = CurTime()
	ks.killHigh = CurTime() + 90 -- fights nearby don't spoil it for this long
	Bump(ks, "bloodlust", -40) -- the urge is fed
	Bump(ks, "happiness", 50)
	Bump(ks, "joy", 25)
	Bump(ks, "sadness", -20)
	Say(killer, ks, "happiness", "traitor_kill", true)
end)

hook.Add("PlayerSpawn", "HG_Emotions", function(ply)
	if OverrideSpawn then return end
	ply.hgEmoHurtBy = nil
	Reset(ply)
end)

hook.Add("HG_PlayerSay", "HG_Emotions", function(ply)
	if IsValid(ply) and ply.hgEmo then ply.hgEmo.lastSpoke = CurTime() end
end)

-- ---------------------------------------------------------------------------
-- the tick
-- ---------------------------------------------------------------------------
local function CountInjuries(org)
	local amputated, broken, dislocated = 0, 0, 0
	for _, limb in ipairs({ "larm", "rarm", "lleg", "rleg" }) do
		if org[limb .. "amputated"] then amputated = amputated + 1
		elseif (tonumber(org[limb]) or 0) >= 1 then broken = broken + 1 end
		if org[limb .. "dislocation"] == true then dislocated = dislocated + 1 end
	end
	local artery = istable(org.arterialwounds) and #org.arterialwounds > 0
	return amputated, broken, dislocated, artery
end

local corpses = {}

local function UpdatePlayer(ply, st, info, now)
	local m = st.m
	local org = ply.organism
	local vul = Vulnerability(ply)
	local dt = E.TICK
	local lonelyMul = ply.isTraitor and E.TRAITOR_LONELY_MUL or 1
	local near = info.near
	local alone = near == 0
	if not alone then st.lastNear = now end
	if ply.IsSpeaking and ply:IsSpeaking() then st.lastSpoke = now end
	local talked = (now - st.lastSpoke < 15) or info.nearSpoke
	local inFight = now - max(st.lastHurt, st.lastHit) < 10
	local disrupted = now - st.lastDisrupt < 45 or info.violenceNear
	local blood = tonumber(org.blood) or 5000
	local pain = tonumber(org.pain) or 0
	local amputated, broken, dislocated, artery = CountInjuries(org)

	-- isolation: builds after 2 min alone doing nothing (traitors: 6 min, and
	-- much slower), eases with company + talking
	if alone and not inFight then
		if now - st.lastNear > (ply.isTraitor and E.TRAITOR_ALONE_AFTER or E.ALONE_AFTER) then
			Bump(st, "isolation", 1.3 * lonelyMul * dt, vul)
		end
	elseif not alone then
		Bump(st, "isolation", -(talked and 3 or 0.7) * dt)
	end

	-- sadness: blood loss, suffering, lingering isolation; slow to fade
	local sadGain = 0
	if blood < 4500 then sadGain = sadGain + (4500 - blood) / 2500 * 0.6 end
	if pain > 40 then sadGain = sadGain + 0.3 end
	if m.isolation > 60 then sadGain = sadGain + 0.3 * lonelyMul end
	if sadGain > 0 then Bump(st, "sadness", sadGain * dt, vul) end
	local sadFade = 0.12
	if not alone and m.happiness > 40 then sadFade = sadFade + 0.5 end
	if st.cryingUntil and now < st.cryingUntil then sadFade = sadFade + 0.6 end
	Bump(st, "sadness", -sadFade * dt)

	-- anger: from fights (hooks); cools off out of combat
	if not inFight then Bump(st, "anger", -1.5 * dt) end

	-- happiness: company with nothing bad happening, or a traitor's fresh kill
	local killHigh = ply.isTraitor and st.killHigh and now < st.killHigh
	if killHigh then
		Bump(st, "happiness", -0.2 * dt)
	elseif not alone and not disrupted and pain < 20 and blood > 4000 and m.sadness < 50 and m.scared < 40 then
		Bump(st, "happiness", (talked and 1.5 or 0.9) * dt)
	else
		Bump(st, "happiness", -(disrupted and 3 or 0.6) * dt)
	end

	-- joy: after a long stretch of happiness
	if m.happiness >= 80 then Bump(st, "joy", 0.6 * dt) else Bump(st, "joy", -0.8 * dt) end

	-- anguish: follows how badly hurt the body is
	local severity = pain / 100 + amputated * 0.6 + (artery and 0.5 or 0) + dislocated * 0.3 + broken * 0.35
	local target = Clamp(severity * 60, 0, 100)
	m.anguish = math.Approach(m.anguish, target, (target > m.anguish and 6 or 2) * dt)

	-- bravery: hero only
	if ply.isGunner then
		if inFight then Bump(st, "bravery", 8 * dt)
		elseif now - st.lastKill < 15 then Bump(st, "bravery", 5 * dt)
		else Bump(st, "bravery", -1.5 * dt) end
	else
		m.bravery = 0
	end

	-- bloodlust: traitors only
	if ply.isTraitor then
		local lust = m.anger > 30 and 0.3 or 0
		if info.lonePrey then lust = lust + 2.5 end
		if lust > 0 then Bump(st, "bloodlust", lust * dt) else Bump(st, "bloodlust", -1 * dt) end
		if m.anger < 25 and not inFight then Bump(st, "anger", 0.2 * dt) end -- a traitor never quite cools down
	else
		m.bloodlust = 0
	end

	-- scared: from tragedies (hooks); company calms it
	Bump(st, "scared", -(alone and 0.5 or 1.2) * dt)

	-- paranoia: isolation and fear feed it
	if m.isolation > 50 or m.scared > 40 then
		Bump(st, "paranoia", (m.isolation * 0.01 + m.scared * 0.015) * lonelyMul * dt, vul)
	else
		Bump(st, "paranoia", -(alone and 0.3 or 0.8) * dt)
	end

	-- corpses in view (once each; never one you caused)
	for i = 1, #corpses do
		local rag = corpses[i]
		local beheaded = rag:GetNWBool("HG_HeadAmputated", false) or rag:GetNWBool("HG_NoHead", false)
		local seen = st.seen[rag]
		if seen == 2 or (seen == 1 and not beheaded) then continue end
		local cpos = rag:WorldSpaceCenter()
		local eye = ply:EyePos()
		if eye:DistToSqr(cpos) > 300 * 300 then continue end
		if ply:GetAimVector():Dot((cpos - eye):GetNormalized()) < 0.5 then continue end
		if util.TraceLine({ start = eye, endpos = cpos, filter = { ply, rag }, mask = MASK_SOLID_BRUSHONLY }).Hit then continue end
		st.seen[rag] = beheaded and 2 or 1
		local mine = rag.hgEmoKiller == ply or (rag.hgEmoHurtBy and rag.hgEmoHurtBy[ply])
		local victim = rag.hgEmoVictim
		if mine or ply.isTraitor then continue end
		if beheaded then
			Tragedy(ply, st, 30, "behead")
			if hg.DisgustVomit then hg.DisgustVomit(ply) end -- (sh_puke.lua)
		elseif not (st.seenVictims and IsValid(victim) and st.seenVictims[victim]) then
			Tragedy(ply, st, 7, "corpse")
		end
	end

	-- crying: sobbing from isolation / sadness, real crying from fear / paranoia
	if now >= st.nextCry and not org.otrub then
		local real = m.scared >= 65 or m.paranoia >= 70
		if real or m.isolation >= 65 or m.sadness >= 65 then Cry(ply, st, real) end
	end

	-- joy: a laugh now and then (not often; a traitor doesn't give himself away after a kill)
	if m.joy >= 60 and not killHigh and now >= st.nextLaugh and math.random() < 0.04 and not org.otrub then
		Laugh(ply, st)
	end

	-- paranoia: someone standing behind you
	if m.paranoia >= 55 and now >= st.nextHalluc and not org.otrub and math.random() < 0.06 then
		Hallucinate(ply, st)
	end

	-- deep in paranoia it can turn into a panic attack, and nothing else does that
	if m.paranoia >= 55 and not org.otrub and hg.organism.AddPanicAttack then
		hg.organism.AddPanicAttack(org, (m.paranoia - 40) / 100 * 0.6)
	end

	-- isolation lifting
	if st.wasIsolated and m.isolation < 25 and not alone then
		st.wasIsolated = false
		Say(ply, st, "isolation", "isolation_better", true)
	elseif m.isolation >= 55 then
		st.wasIsolated = true
	end

	-- one ambient thought from the strongest emotion over its threshold
	if now >= st.nextThought and math.random() < 0.4 then
		local best, bestV, pool
		local function Consider(k, v, threshold, p)
			if v >= threshold and (st.cd[k] or 0) <= now and (not bestV or v - threshold > bestV) then
				best, bestV, pool = k, v - threshold, p
			end
		end
		Consider("isolation", m.isolation, 45)
		Consider("sadness", m.sadness, 45, blood < 3800 and "sadness_blood" or "sadness")
		Consider("anger", m.anger, 50)
		Consider("happiness", m.happiness, killHigh and 45 or 70, killHigh and "traitor_happy" or "happiness")
		Consider("joy", m.joy, 50)
		Consider("anguish", m.anguish, 45, amputated > 0 and math.random() < 0.5 and "anguish_amputated"
			or artery and math.random() < 0.5 and "anguish_artery"
			or (broken + dislocated) > 0 and math.random() < 0.5 and "anguish_bone" or "anguish")
		Consider("bravery", m.bravery, 40)
		Consider("bloodlust", m.bloodlust, 35, info.lonePrey and "bloodlust_urge" or "bloodlust")
		Consider("scared", m.scared, 45)
		Consider("paranoia", m.paranoia, 45)
		if best then Say(ply, st, best, pool) end
	end

	-- screen: grey for isolation, blue-grey for sadness (sent only when it moves)
	local g = math.floor(Clamp((m.isolation - 35) / 65, 0, 1) * 75 + 0.5)
	local b = math.floor(Clamp((m.sadness - 30) / 70, 0, 1) * 80 + 0.5)
	if math.abs(g - st.fxG) >= 3 or math.abs(b - st.fxB) >= 3 or (g == 0 and st.fxG ~= 0) or (b == 0 and st.fxB ~= 0) then
		st.fxG, st.fxB = g, b
		SendFX(ply, g, b)
	end
end

local active = {}
local function Tick()
	local now = CurTime()
	local modeOn = ModeActive()
	local roundOn = cvForce:GetBool() or (zb and zb.ROUND_STATE == 1)
	if roundOn then
		roundOnAt = roundOnAt or now
	elseif roundOnAt then
		roundOnAt = nil
		for _, ply in player.Iterator() do if ply.hgEmo then Reset(ply) end end
		return
	end

	-- who feels anything this tick
	local n = 0
	for _, ply in player.Iterator() do
		if PlayerFeels(ply, modeOn) then
			n = n + 1
			active[n] = ply
		elseif ply.hgEmo and (ply.hgEmo.fxG > 0 or ply.hgEmo.fxB > 0) then
			Reset(ply)
		end
	end
	for i = n + 1, #active do active[i] = nil end
	if n == 0 then return end

	-- company: pairs in range with line of sight
	local info = {}
	local eyes, alive = {}, {}
	for i = 1, n do
		local ply = active[i]
		eyes[i] = ply:EyePos()
		info[i] = { near = 0, nearSpoke = false, within = 0, prey = nil }
	end
	-- everyone alive counts as company, not just those who feel emotions
	for _, ply in player.Iterator() do
		if ply:Alive() then alive[#alive + 1] = ply end
	end
	local NEAR2, FAR2 = E.NEAR * E.NEAR, 1200 * 1200
	for i = 1, n do
		local a, ia = active[i], info[i]
		local ea = eyes[i]
		for j = 1, #alive do
			local b = alive[j]
			if b == a then continue end
			local eb = b:EyePos()
			local d2 = ea:DistToSqr(eb)
			if d2 > FAR2 then continue end
			ia.within = ia.within + 1
			if d2 <= NEAR2 and not util.TraceLine({ start = ea, endpos = eb, filter = { a, b }, mask = MASK_SOLID_BRUSHONLY }).Hit then
				ia.near = ia.near + 1
				ia.prey = b
				if b.hgEmo and now - b.hgEmo.lastSpoke < 15 then ia.nearSpoke = true end
			end
		end
		-- traitor alone with exactly one non-traitor
		ia.lonePrey = a.isTraitor and ia.within == 1 and ia.near == 1 and IsValid(ia.prey) and not ia.prey.isTraitor or false
		-- fights / deaths nearby in the last 30 s
		for k = #violence, 1, -1 do
			local v = violence[k]
			if now - v[2] > 30 then break end
			if v[1]:DistToSqr(ea) < 800 * 800 then ia.violenceNear = true break end
		end
	end

	-- corpses (death ragdolls) once per tick
	local c = 0
	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		if rag.hgEmoCorpse then
			c = c + 1
			corpses[c] = rag
		end
	end
	for i = c + 1, #corpses do corpses[i] = nil end

	for i = 1, n do
		local ply = active[i]
		local st = State(ply)
		local ok, err = pcall(UpdatePlayer, ply, st, info[i], now)
		if not ok then ErrorNoHalt("[emotions] " .. tostring(err) .. "\n") end
	end
end

timer.Create("HG_Emotions", E.TICK, 0, Tick)

-- remember the victim on the body as well (for "already saw them die")
hook.Add("PlayerDeath", "HG_Emotions_Body", function(victim)
	timer.Simple(0.25, function()
		if not IsValid(victim) then return end
		local rag = victim:GetNWEntity("RagdollDeath")
		if not IsValid(rag) then rag = victim.FakeRagdoll end
		if IsValid(rag) then rag.hgEmoVictim = victim end
	end)
end)

-- ---------------------------------------------------------------------------
-- console commands (admin, or anyone in singleplayer)
-- ---------------------------------------------------------------------------
local function Allowed(ply)
	return not IsValid(ply) or ply:IsAdmin() or game.SinglePlayer()
end

local function Evaluate(ply, target)
	local st = State(target)
	local now = CurTime()
	local out = {}
	out[#out + 1] = string.format("[emotions] %s  mode active: %s  feels: %s  karma %s (vulnerability x%.2f)",
		target:Nick(), tostring(ModeActive()), tostring(PlayerFeels(target, ModeActive())), tostring(target.Karma or 100), Vulnerability(target))
	local parts = {}
	for _, k in ipairs(E.Meters) do parts[#parts + 1] = string.format("%s %.0f", k, st.m[k]) end
	out[#out + 1] = "  " .. table.concat(parts, " | ")
	out[#out + 1] = string.format("  alone for %.0fs, spoke %.0fs ago, hurt %.0fs ago, hit %.0fs ago, next thought in %.0fs, quiet time left %.0fs, screen grey %d blue %d",
		now - st.lastNear, now - st.lastSpoke, now - st.lastHurt, now - st.lastHit, max(st.nextThought - now, 0),
		roundOnAt and max(roundOnAt + E.ROUND_QUIET - now, 0) or -1, st.fxG, st.fxB)
	for _, line in ipairs(out) do
		if IsValid(ply) then ply:ChatPrint(line) end
		print(line)
	end
end

concommand.Add("hg_emotion", function(ply, _, args)
	if not Allowed(ply) then return end
	local target = IsValid(ply) and ply or player.GetAll()[1]
	if not IsValid(target) then return end
	local st = State(target)
	local cmd = string.lower(args[1] or "help")
	local function P(s) if IsValid(ply) then ply:ChatPrint(s) end print(s) end

	if cmd == "help" then
		P("hg_emotion evaluate | set <meter|all> <0-100> | event <death|corpse|behead|kill|hurt> | cry [real] | laugh | halluc [charge] | say <meter> | clear")
		P("meters: " .. table.concat(E.Meters, ", "))
		P("hg_emotions_force 1 = run outside homicide and skip the round-start quiet time")
	elseif cmd == "evaluate" or cmd == "eval" then
		Evaluate(ply, target)
	elseif cmd == "set" then
		local k, v = args[2], Clamp(tonumber(args[3]) or 80, 0, 100)
		if k == "all" then for _, key in ipairs(E.Meters) do st.m[key] = v end
		elseif st.m[k] then st.m[k] = v
		else P("unknown meter: " .. tostring(k)) return end
		P("set " .. k .. " = " .. v)
	elseif cmd == "event" then
		local ev = args[2] or "death"
		st.lastThought = 0
		if ev == "death" then Tragedy(target, st, 18, "witness")
		elseif ev == "corpse" then Tragedy(target, st, 7, "corpse")
		elseif ev == "behead" then Tragedy(target, st, 30, "behead")
		elseif ev == "kill" then st.lastKill = CurTime() Say(target, st, "sadness", target.isGunner and "bravery_kill" or "guilt", true)
		elseif ev == "hurt" then st.lastHurt = CurTime() Bump(st, "anger", 20) Say(target, st, "anger", "anger_hurt", true)
		else P("events: death, corpse, behead, kill, hurt") return end
		P("event " .. ev)
	elseif cmd == "cry" then
		Cry(target, st, args[2] == "real")
	elseif cmd == "laugh" then
		Laugh(target, st)
	elseif cmd == "halluc" then
		Hallucinate(target, st, args[2] == "charge")
	elseif cmd == "say" then
		local k = args[2] or "sadness"
		st.lastThought, st.nextThought, st.cd[k] = 0, 0, 0
		if not Say(target, st, k, nil, true) then P("nothing said (quiet time? set hg_emotions_force 1)") end
	elseif cmd == "clear" then
		Reset(target)
		SendFX(target, 0, 0)
		P("emotions cleared")
	else
		P("unknown: " .. cmd .. " (hg_emotion help)")
	end
end)

concommand.Add("hg_emotion_evaluate", function(ply, _, args)
	if not Allowed(ply) then return end
	local target = IsValid(ply) and ply or player.GetAll()[1]
	if args[1] then
		for _, p in player.Iterator() do
			if string.find(string.lower(p:Nick()), string.lower(args[1]), 1, true) then target = p break end
		end
	end
	if IsValid(target) then Evaluate(ply, target) end
end)
