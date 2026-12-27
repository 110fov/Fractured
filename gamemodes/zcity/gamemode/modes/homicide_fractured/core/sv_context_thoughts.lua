-- Contextual inner monologue for every Z-City gamemode.
-- The old HGFrac_Thoughts timer only had broad ambient/kill/pain pools. This
-- file reacts to the actual things happening to the player while keeping the
-- same notification look used by hg.FracThought.

if not SERVER then return end

util.AddNetworkString("HGDeathThought")

local THOUGHTS = {
	kill = {
		"It's done. Don't think about it.",
		"I can still feel it in my hands.",
		"They stopped moving. Good.",
		"One less thing to worry about.",
		"Why does it feel so quiet now?",
	},
	killed = {
		"So this is it.",
		"I can't feel anything.",
		"Not yet... not yet...",
		"It's getting dark.",
		"Someone... please...",
		"I don't want to die.",
	},
	bleedHeavy = {
		"I'm bleeding out. I can feel it.",
		"Too much blood. Way too much.",
		"I need to stop this. Now.",
		"My hands are slick with it.",
		"The floor is turning red.",
	},
	bleedLight = {
		"Just a cut. It can wait.",
		"I'm bleeding. I'll wrap it when I can.",
		"It stings. Not deep. Not yet.",
		"I need to keep pressure on this.",
		"I can't leave a trail like this.",
	},
	sadness = {
		"They're gone. I watched them go.",
		"I couldn't do anything.",
		"That could have been me.",
		"I'm so tired of this.",
		"The quiet after is worse.",
	},
	faint = {
		"I think I'm going to faint.",
		"My vision is going dark at the edges.",
		"I can't keep my eyes open.",
		"Not now. Don't pass out now.",
		"I feel so cold.",
	},
	dizzy = {
		"The room won't stop moving.",
		"I need to sit down.",
		"My head is swimming.",
		"Everything is tilting.",
		"I can't focus.",
	},
	bystander = {
		"This isn't my fight.",
		"Don't look. Don't get involved.",
		"Just keep walking.",
		"Someone else can deal with this.",
		"I don't want to be next.",
	},
	gunman = {
		"I have the gun. I have to be the one.",
		"Steady hands. Don't miss.",
		"If I don't act, who will?",
		"They're counting on me.",
		"I can do this.",
	},
	hero = {
		"I'm not letting anyone else die.",
		"I have to stop this.",
		"I can still save someone.",
		"This is what I'm here for.",
		"Not today.",
	},
	traitor = {
		"They don't know. Good.",
		"Smile. Blend in. Wait.",
		"It's almost too easy.",
		"No one can know.",
		"I'll play their game.",
	},
	angry = {
		"I'm going to make them pay.",
		"That bastard.",
		"I'm done being careful.",
		"They picked the wrong person.",
		"I can't let this go.",
	},
	artery = {
		"That's an artery. I know that's an artery.",
		"The blood is coming too fast.",
		"I need a tourniquet.",
		"It won't stop.",
		"I can feel my pulse in the wound.",
	},
	breakLimb = {
		"My arm is broken.",
		"I heard it snap.",
		"I can't move it.",
		"Something is wrong with my leg.",
		"The bone is wrong.",
	},
	dislocate = {
		"My shoulder popped out.",
		"That joint is wrong.",
		"I can't lift my arm.",
		"It's out of place.",
		"Every move makes it worse.",
	},
	shot = {
		"I've been shot.",
		"It went through me.",
		"I can feel the hole.",
		"Son of a bitch—I'm hit.",
		"I need cover.",
	},
	alone = {
		"Where is everyone?",
		"I'm alone.",
		"Hello...?",
		"It's too quiet.",
		"No one is coming.",
	},
	isolation = {
		"I've been by myself for too long.",
		"The silence is starting to get to me.",
		"There has to be someone out there.",
		"I don't want to be alone anymore.",
		"I keep hearing things that aren't there.",
	},
	happy = {
		"I'm okay. I'm actually okay.",
		"For once, things feel normal.",
		"I can breathe.",
		"Maybe I'll make it through this.",
		"I feel lighter today.",
	},
	aroundPeople = {
		"It's good to have people around.",
		"I'm not alone right now.",
		"Safety in numbers.",
		"Things feel less hopeless with company.",
		"I could get used to this.",
	},
	paralyzed = {
		"I can't move.",
		"My legs won't answer.",
		"I can't feel anything below my neck.",
		"I'm trapped in my own body.",
		"Please. Someone.",
	},
	deadBody = {
		"They're dead.",
		"I should check them. I don't want to.",
		"Who did this?",
		"The body is still warm.",
		"I'm not alone after all.",
	},
	amputated = {
		"My arm... it's gone.",
		"My leg is gone.",
		"I can't believe it's gone.",
		"The blood is everywhere.",
		"I'm still here. Somehow.",
	},
	beheaded = {
		"Their head is gone.",
		"I can see the stump.",
		"That's not a body anymore.",
		"Someone did that.",
		"I can't look away.",
	},
	unconscious = {
		"They're out cold.",
		"Still breathing. Barely.",
		"I could help them. I could leave.",
		"They don't even know I'm here.",
		"Not dead. Not yet.",
	},
	wake = {
		"I'm awake. I think.",
		"How long was I out?",
		"Everything hurts.",
		"I need to get up.",
		"I don't remember hitting the floor.",
	},
	tourniquet = {
		"That should hold.",
		"Pressure. Keep pressure.",
		"The bleeding is slowing.",
		"I can breathe again.",
		"Don't loosen it.",
	},
	painkillers = {
		"That's better.",
		"The edge is gone.",
		"I can think again.",
		"Just enough to keep moving.",
		"It still hurts underneath.",
	},
	bandage = {
		"That's wrapped.",
		"It'll hold for now.",
		"Better than bleeding on everything.",
		"I need to keep it clean.",
		"Not pretty. But it'll do.",
	},
}

-- Indian War class flavour. Same contextual hooks as every other Z-City mode,
-- just delivered in the Indian player's own accent/dialect. Broad stereotype
-- comedy (chai, roti, call centre, mother, Bollywood, "do the needful"), no
-- slurs. Any key not listed here falls back to the normal thought pool.
local INDIAN_THOUGHTS = {
	kill = {
		"He should not have messed with tech support.",
		"That is what happens when you do not listen to your mother, habibi.",
		"Now his head is doing the wobble. Vedy bad.",
		"Okay, job done. Kindly do not tell my mother.",
	},
	killed = {
		"My mother was right. I should have become a doctor...",
		"I am coming mada. Tell papa I did the needful...",
		"This is not fair, sarr..",
		"Bloody bastard!",
	},
	bleedHeavy = {
		"So much blood! Like tomato curry everywhere!",
		"Kindly stop the bleeding. I am requesting you kindly.",
		"My blood is going, going, gone.",
		"This is vedy bad. Vedy vedy bad.",
	},
	bleedLight = {
		"Just a small cut, yaar. Nothing that a bit of turmeric cannot fix.",
		"I am bleeding saar. Please do needful and give bandage.",
		"Okay okay, it is only a little bit. I will walk it off.",
	},
	sadness = {
		"He was a good boy. He always shared his curry.",
		"Life is very unfair. Like my cousin's arranged marriage.",
		"I did not even ask him what his good name was.",
	},
	faint = {
		"My head is spinning like a tuk tuk..",
		"I am going to faint. Kindly catch me, please.",
		"Everything is going dark.",
	},
	dizzy = {
		"The whole world is doing the head wobble now.",
		"I need to sit down, yaar. This is too much exercise.",
		"My head is swimming like the Ganges.",
	},
	bystander = {
		"This is not my problem . I am just here for the visa.",
		"Kindly do not involve me. I am on my lunch break.",
		"I am telling you, this is very bad for my blood pressure.",
	},
	gunman = {
		"I have the gun. Now I am the CEO of this street.",
		"Steady hands. Like holding a full cup of goat cum.",
		"They are counting on me. Or maybe they are not.",
	},
	hero = {
		"Do not worry, I will save you. I have seen this in Bollywood.",
		"I am not letting anyone else die, yaar. My mother raised a hero.",
		"We will do the needful together.",
	},
	traitor = {
		"They think I am their friend. Very funny.",
		"Smile. Blend in. Wait for the right time.",
		"No one can know. Just keep nodding my head.",
	},
	angry = {
		"I am very angry now. You will not like me when I am angry.",
		"That bastard! I will call his mother and complain.",
		"I am done being nice sarr.",
	},
	artery = {
		"That is the curry hole!",
		"The blood is coming too fast. This is not a normal Tuesday.",
		"I need a tourniquet, bhai. Kindly tie it properly.",
	},
	breakLimb = {
		"My arm is broken. Kindly do not make me lift anything.",
		"I heard it snap. Like a poppadom.",
		"Something is wrong with my leg.",
	},
	dislocate = {
		"My shoulder is doing a different dance now.",
		"That joint is out of its place. Like my cousin at our wedding.",
		"Every move makes it worse. Very bad.",
	},
	shot = {
		"Who is shooting me?! I have a family saar!",
		"It went through me! Kindly stop shooting, please.",
		"I have been shot. This is not in my visa description.",
	},
	alone = {
		"Hello? Anyone? ...No? Okay, I will talk to myself in Indian.",
		"Where is everyone? Did they go for tea without me?",
		"It is too quiet. I do not like it.",
	},
	isolation = {
		"I have been alone so long, I am starting to hear my mother's voice.",
		"Maybe I should call someone. But my phone is in my ass hole.",
		"If I die alone, the delivery boy will find me first.",
	},
	happy = {
		"Today is a good day. Mother is cooking curry later.",
		"Things are going well. Touch wood. Very good.",
		"I am feeling nice, no? Like a fresh cup of poop.",
	},
	aroundPeople = {
		"So many people. Like a train.",
		"It is good to have company. Less scary.",
		"We are all doing the needful together. Very nice.",
	},
	paralyzed = {
		"I cannot move. This is worse than the customer service queue.",
		"My legs are not answering. Kindly transfer my call to the doctor.",
		"I am trapped. Kindly do something.",
	},
	deadBody = {
		"Oh poop, he is dead. Should I call his mother or the police first?",
		"The body is still warm. Very bad timing.",
		"Who did this? I was about to ask him for tuk tuk.",
	},
	amputated = {
		"My arm is gone! Now how I will eat my roti?!",
		"My leg is gone. I cannot even do the needful now.",
		"The blood is everywhere. My mother is going to be so angry.",
	},
	beheaded = {
		"His head is gone. Very bad. Very very bad.",
		"I can see the stump. Where is the rest of him?",
		"That is not a body anymore. That is a bad day.",
	},
	unconscious = {
		"He is sleeping. Should I wake him or steal his shoes?",
		"Still breathing. Barely. Hey siri kindly call an ambulance.",
		"He does not even know I am here. Very peaceful.",
	},
	wake = {
		"Aiyyo, I am awake. My head is doing the wobble.",
		"How long was I out? I missed lunch?",
		"Everything hurts. But I am alive, so it is okay.",
	},
	tourniquet = {
		"Okay, the pipe is tied. Very good. Do the needful, blood.",
		"Pressure. Keep pressure. Like making paneer.",
		"The bleeding is slowing. I am a natural doctor, yaar.",
	},
	painkillers = {
		"Ahh, that is the good stuff, yaar. Like my uncle's medicine.",
		"The edge is gone. I can do the needful now.",
		"Just enough to keep moving. Very nice. Very nice.",
	},
	bandage = {
		"Bandage is on. Looking very nice. Very stylish.",
		"It will hold for now, yaar. Better than bleeding on my good shirt.",
		"Not pretty, but it will do the needful.",
	},
}

local LIMBS = { "larm", "rarm", "lleg", "rleg" }
local CTX_COLOR = Color(235, 235, 235, 255)
local NEGATIVE_COLOR = Color(255, 120, 120, 255)
local DEATH_COLOR = Color(255, 95, 95, 255)

-- Contextual thoughts are only red while the player is actually in pain.
-- Negative subject matter alone (sadness, anger, a dead body) is not pain.
local function ThoughtColor(ply, key, override)
	if override then return override end
	local org = IsValid(ply) and ply.organism
	local pain = tonumber(org and org.pain) or 0
	if pain >= 35 then return NEGATIVE_COLOR end
	return CTX_COLOR
end

local function IsIndianPlayer(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	if ply.PlayerClassName == "indian" then return true end
	local round = CurrentRound and CurrentRound()
	return round and round.name == "indian_war" or false
end

local function ContextRoundActive()
	if not zb or zb.ROUND_STATE ~= 1 then return false end
	if not CurrentRound then return false end
	local mode = CurrentRound()
	if not mode then return false end
	return true
end

local function State(ply)
	local s = ply.FracContextThoughts
	if not s then
		s = {}
		ply.FracContextThoughts = s
	end
	s.last = s.last or {}
	s.next = s.next or {}
	s.prev = s.prev or {}
	return s
end

local function Pick(pool, last)
	if not pool or #pool == 0 then return end
	local text
	for _ = 1, 8 do
		text = pool[math.random(#pool)]
		if text ~= last then return text end
	end
	return text
end

local function Send(ply, key, text, s, opts)
	opts = opts or {}

	if not IsValid(ply) or not ply:IsPlayer() or not text then return false end

	-- A death thought has to bypass the normal "only alive/conscious players
	-- receive thoughts" gate. The client puts this straight into the current
	-- notification slot so the death-screen cleanup cannot swallow it.
	local clr = ThoughtColor(ply, key, opts.color)
	if opts.dead then
		net.Start("HGDeathThought")
		net.WriteString(text)
		net.WriteColor(clr or DEATH_COLOR)
		net.Send(ply)
		return true
	end

	if not ply:Alive() then return false end
	do return false end -- thoughts silenced for now (to be remade)
	local org = ply.organism
	if org and org.otrub then return false end

	local now = CurTime()
	if (s.next[key] or 0) > now then return false end
	if not opts.event and (s.next._all or 0) > now then return false end

	s.next[key] = now + (opts.cooldown or 30)
	if not opts.event then s.next._all = now + (opts.gap or 5) end
	s.last[key] = text

	local clr = ThoughtColor(ply, key, opts.color)
	-- Always route contextual thoughts through Z-City's own thought system.
	-- The old hg_newthoughts GetInfoNum gate could read 0 even though the
	-- client convar was enabled, so these lines fell back to the plain
	-- notification queue and never appeared as thoughts.
	if isfunction(ply.Thought) then
		local ok, result = pcall(ply.Thought, ply, text, 0, "fracctx_" .. key, 0, clr)
		if ok then return result ~= false end
	end
	if isfunction(ply.Notify) then
		pcall(ply.Notify, ply, text, 0, "fracctx_" .. key, 0, nil, clr)
	else
		ply:PrintMessage(HUD_PRINTCENTER, text)
	end
	return true
end

local function IndianPoolFor(key)
	local pool = INDIAN_THOUGHTS[key]
	if pool then return pool end

	-- The contextual timer uses event keys (break_larm, bleed_heavy, ...)
	-- while the pools themselves are named by category.
	if key == "bleed_heavy" then return INDIAN_THOUGHTS.bleedHeavy end
	if key == "bleed_light" then return INDIAN_THOUGHTS.bleedLight end
	if key == "around_people" then return INDIAN_THOUGHTS.aroundPeople end
	if key == "see_beheaded" then return INDIAN_THOUGHTS.beheaded end
	if key == "see_unconscious" then return INDIAN_THOUGHTS.unconscious end
	if key == "see_dead" then return INDIAN_THOUGHTS.deadBody end
	if key:find("^break_") then return INDIAN_THOUGHTS.breakLimb end
	if key:find("^dislocate_") then return INDIAN_THOUGHTS.dislocate end
	if key:find("^amp_") then return INDIAN_THOUGHTS.amputated end
	if key == "role_traitor" then return INDIAN_THOUGHTS.traitor end
	if key == "role_gunman" then return INDIAN_THOUGHTS.gunman end
	if key == "role_hero" then return INDIAN_THOUGHTS.hero end
	if key == "role_bystander" then return INDIAN_THOUGHTS.bystander end
end

local function Emit(ply, key, pool, opts)
	opts = opts or {}
	if not IsValid(ply) or not ply:IsPlayer() then return false end

	local s
	if not opts.dead then s = State(ply) end

	local usePool = pool
	if IsIndianPlayer(ply) then
		local indianPool = IndianPoolFor(key)
		if indianPool then usePool = indianPool end
	end

	local text = Pick(usePool, s and s.last[key] or nil)
	if not text then return false end
	return Send(ply, key, text, s, opts)
end

local function OwnerOf(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if not ent:IsRagdoll() then return end
	local owner = ent.GetNWEntity and ent:GetNWEntity("ply") or nil
	if not IsValid(owner) and hg and hg.RagdollOwner then
		owner = hg.RagdollOwner(ent)
	end
	if IsValid(owner) and owner:IsPlayer() then return owner end
end

local function CanSee(ply, ent)
	if not IsValid(ent) then return false end
	local start = ply:EyePos()
	local target = ent:WorldSpaceCenter()
	local tr = util.TraceLine({
		start = start,
		endpos = target,
		mask = MASK_SOLID_BRUSHONLY,
		filter = { ply, ent },
	})
	return not tr.Hit
end

local function KilledByViewer(viewer, victim)
	return IsValid(viewer) and IsValid(victim)
		and (victim.FracKilledBy == viewer)
end

local function ScanBodies(ply)
	local beheaded, unconscious, dead
	for _, ent in ipairs(ents.FindInSphere(ply:GetPos(), 420)) do
		if ent ~= ply and IsValid(ent) then
			if ent:IsPlayer() and ent:Alive() then
				-- A play-dead/downed player is not a body discovery. Only a
				-- genuinely unconscious player (otrub) gets the unconscious
				-- thought, and their fake body is handled below.
				if not IsValid(ent.FakeRagdoll) and ent.organism and ent.organism.otrub
					and CanSee(ply, ent) then
					unconscious = true
				end
			elseif ent:IsPlayer() and not ent:Alive() then
				if not KilledByViewer(ply, ent) and CanSee(ply, ent) then
					if ent.noHead or ent.headexploded then
						beheaded = true
					else
						dead = true
					end
				end
			elseif ent:GetClass() == "prop_ragdoll" then
				local owner = OwnerOf(ent)
				if IsValid(owner) and owner ~= ply then
					local fake = owner.FakeRagdoll == ent
						or (owner.GetNWEntity and owner:GetNWEntity("FakeRagdoll") == ent)

					if owner:Alive() then
						-- A living player's fake body is either play-dead or
						-- genuinely unconscious. Never call it a corpse. If it
						-- is a stale death ragdoll from a respawned owner, the
						-- owner no longer owns it as a fake body.
						if fake then
							if owner.organism and owner.organism.otrub and CanSee(ply, ent) then
								unconscious = true
							end
						elseif not KilledByViewer(ply, owner) and CanSee(ply, ent) then
							if ent.noHead or ent.headexploded then
								beheaded = true
							else
								dead = true
							end
						end
					elseif not KilledByViewer(ply, owner) and CanSee(ply, ent) then
						if ent.noHead or ent.headexploded then
							beheaded = true
						else
							dead = true
						end
					end
				elseif not IsValid(owner) and CanSee(ply, ent) then
					-- Ownerless player/prop corpse (for example an NPC body).
					if ent.noHead or ent.headexploded then
						beheaded = true
					else
						dead = true
					end
				end
			end
		end
	end

	if beheaded then return "beheaded" end
	if unconscious then return "unconscious" end
	if dead then return "dead" end
end

local function IsAlone(ply)
	local pos = ply:GetPos()
	for _, other in ipairs(player.GetAll()) do
		if other ~= ply and IsValid(other) and other:Alive()
			and other:GetPos():DistToSqr(pos) < 1500 * 1500 then
			return false
		end
	end
	return true
end

local function LimbState(org)
	local state = {}
	for _, key in ipairs(LIMBS) do
		state[key] = (tonumber(org[key]) or 0) >= 1
		state[key .. "dislocated"] = not not org[key .. "dislocation"]
		state[key .. "amputated"] = not not org[key .. "amputated"]
	end

	local spine3 = tonumber(org.spine3) or 0
	local spine2 = tonumber(org.spine2) or 0
	local fakeSpine3 = hg and hg.organism and hg.organism.fake_spine3 or 0.5
	local fakeSpine2 = hg and hg.organism and hg.organism.fake_spine2 or 1
	state.paralyzed = not not org.paralyzed
		or spine3 >= fakeSpine3
		or spine2 >= fakeSpine2
	return state
end

local function CountTable(tbl)
	if type(tbl) ~= "table" then return 0 end
	local count = 0
	for _ in pairs(tbl) do count = count + 1 end
	return count
end

local function RolePool(ply)
	if ply.isTraitor then return THOUGHTS.traitor, "role_traitor" end
	if ply.isGunner then
		if math.random(2) == 1 then return THOUGHTS.gunman, "role_gunman" end
		return THOUGHTS.hero, "role_hero"
	end
	return THOUGHTS.bystander, "role_bystander"
end

hook.Add("Player Spawn", "HGFracContextReset", function(ply)
	ply.FracContextThoughts = nil
	ply.FracCtxLastShot = nil
	ply.FracKilledBy = nil
end)

hook.Add("PlayerDeath", "HGFracContextDeath", function(victim, inflictor, attacker)
	if not ContextRoundActive() or not IsValid(victim) or not victim:IsPlayer() then return end

	local killer = IsValid(attacker) and attacker:IsPlayer() and attacker or OwnerOf(attacker)
	if not IsValid(killer) then killer = OwnerOf(inflictor) end
	if IsValid(killer) and killer:IsPlayer() and killer ~= victim then
		victim.FracKilledBy = killer
		local rag = victim.GetNWEntity and victim:GetNWEntity("RagdollDeath")
		if IsValid(rag) then rag.FracKilledBy = killer end
		timer.Simple(0, function()
			if not IsValid(victim) then return end
			local deathRag = victim.GetNWEntity and victim:GetNWEntity("RagdollDeath")
			if IsValid(deathRag) then deathRag.FracKilledBy = killer end
		end)
	end

	if IsValid(killer) and killer:IsPlayer() and killer ~= victim
		and killer:Alive() then
		if victim.isTraitor and not killer.isTraitor then
			Emit(killer, "hero", THOUGHTS.hero, { event = true, cooldown = 60 })
		else
			Emit(killer, "kill", THOUGHTS.kill, { event = true, cooldown = 4 })
		end
	end

	-- The client clears its normal queue on death, so this message is handled
	-- separately and placed directly into the visible thought slot.
	local deathText = Pick(IsIndianPlayer(victim) and INDIAN_THOUGHTS.killed or THOUGHTS.killed)
	if deathText then
		timer.Simple(0.3, function()
			if IsValid(victim) then
				Send(victim, "killed", deathText, nil, { dead = true })
			end
		end)
	end

	local deathPos = victim:GetPos()
	for _, other in ipairs(player.GetAll()) do
		if other ~= victim and other ~= killer and IsValid(other)
			and other:Alive() and other:GetPos():DistToSqr(deathPos) < 600 * 600 then
			timer.Simple(0.45, function()
				if IsValid(other) and other:Alive() then
					Emit(other, "sadness", THOUGHTS.sadness, { event = true, cooldown = 45 })
				end
			end)
		end
	end
end)

hook.Add("PostEntityTakeDamage", "HGFracContextShot", function(ent, dmg, took)
	-- PostEntityTakeDamage's third argument is a boolean ("did damage get
	-- applied"), not the damage amount. Comparing it to a number threw
	-- "attempt to compare boolean with number" on every non-zero hit.
	if not ContextRoundActive() or not dmg or not took then return end
	local ply = OwnerOf(ent)
	if not IsValid(ply) or not ply:Alive() then return end

	local shot = dmg:IsDamageType(DMG_BULLET) or dmg:IsDamageType(DMG_BUCKSHOT)
	if not shot then return end

	local now = CurTime()
	local lastShot = tonumber(ply.FracCtxLastShot) or 0
	-- A shotgun fires several pellets through this hook in the same frame.
	-- Do not treat those as a second, separate shooting.
	local repeated = lastShot > 0 and lastShot + 12 > now and lastShot < now - 0.2
	ply.FracCtxLastShot = now

	if repeated then
		Emit(ply, "angry", THOUGHTS.angry, { event = true, cooldown = 30 })
	else
		Emit(ply, "shot", THOUGHTS.shot, { event = true, cooldown = 10 })
	end
end)

hook.Add("HG_OnWakeOtrub", "HGFracContextWake", function(ply)
	if not ContextRoundActive() then return end
	timer.Simple(0.5, function()
		if IsValid(ply) and ply:Alive() and ContextRoundActive() then
			Emit(ply, "wake", THOUGHTS.wake, { event = true, cooldown = 15 })
		end
	end)
end)

timer.Create("HGFrac_ContextThoughts", 1, 0, function()
	if not ContextRoundActive() then return end

	local now = CurTime()
	local roundBegin = (zb and zb.ROUND_BEGIN) or 0

	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and ply:Alive() then
			local org = ply.organism
			if type(org) == "table" then
				local s = State(ply)

				-- Artery cuts are strongest first: a wrist or leg cut should not
				-- be reduced to a generic "I'm bleeding" line if the player has
				-- just opened an artery.
				local arterial = #(org.arterialwounds or {})
				if s.prev.arterial == nil then
					s.prev.arterial = arterial
				elseif arterial > s.prev.arterial then
					if Emit(ply, "artery", THOUGHTS.artery, { cooldown = 45 }) then
						s.prev.arterial = arterial
					end
				else
					s.prev.arterial = arterial
				end

				-- Bones, dislocations, amputations and paralysis.
				local limbs = LimbState(org)
				if not s.prev.limbs then
					s.prev.limbs = limbs
				else
					local previous = s.prev.limbs
					for _, key in ipairs(LIMBS) do
						if limbs[key] and not previous[key] then
							if Emit(ply, "break_" .. key, THOUGHTS.breakLimb, { cooldown = 30 }) then
								previous[key] = true
							end
						elseif not limbs[key] then
							previous[key] = false
						end

						if limbs[key .. "dislocated"] and not previous[key .. "dislocated"] then
							if Emit(ply, "dislocate_" .. key, THOUGHTS.dislocate, { cooldown = 30 }) then
								previous[key .. "dislocated"] = true
							end
						elseif not limbs[key .. "dislocated"] then
							previous[key .. "dislocated"] = false
						end

						if limbs[key .. "amputated"] and not previous[key .. "amputated"] then
							if Emit(ply, "amp_" .. key, THOUGHTS.amputated, { cooldown = 60 }) then
								previous[key .. "amputated"] = true
							end
						elseif not limbs[key .. "amputated"] then
							previous[key .. "amputated"] = false
						end
					end

					if limbs.paralyzed and not previous.paralyzed then
						if Emit(ply, "paralyzed", THOUGHTS.paralyzed, { cooldown = 60 }) then
							previous.paralyzed = true
						end
					elseif not limbs.paralyzed then
						previous.paralyzed = false
					end
				end

				-- Treatment actions are detected from their actual result
				-- tables instead of hooking every weapon implementation.
				local fake = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or nil
				local tourniquets = math.max(
					CountTable(ply.tourniquets),
					fake and CountTable(fake.tourniquets) or 0
				)
				if s.prev.tourniquets == nil then
					s.prev.tourniquets = tourniquets
				elseif tourniquets > s.prev.tourniquets then
					if Emit(ply, "tourniquet", THOUGHTS.tourniquet, { event = true, cooldown = 15 }) then
						s.prev.tourniquets = tourniquets
					end
				else
					s.prev.tourniquets = tourniquets
				end

				local bandages = math.max(
					CountTable(ply.bandaged_limbs),
					fake and CountTable(fake.bandaged_limbs) or 0
				)
				if s.prev.bandages == nil then
					s.prev.bandages = bandages
				elseif bandages > s.prev.bandages then
					if Emit(ply, "bandage", THOUGHTS.bandage, { event = true, cooldown = 20 }) then
						s.prev.bandages = bandages
					end
				else
					s.prev.bandages = bandages
				end

				local painkiller = tonumber(org.painkiller) or 0
				if s.prev.painkiller == nil then
					s.prev.painkiller = painkiller
				elseif painkiller > s.prev.painkiller + 0.15 then
					if Emit(ply, "painkillers", THOUGHTS.painkillers, { event = true, cooldown = 20 }) then
						s.prev.painkiller = painkiller
					end
				else
					s.prev.painkiller = painkiller
				end

				-- Bleeding and the subjective effects of blood loss.
				local arterialSeverity = 0
				for _, wound in ipairs(org.arterialwounds or {}) do
					arterialSeverity = arterialSeverity + (tonumber(wound[1]) or 0)
				end
				local bleed = tonumber(org.bleed) or 0
				local heavy = bleed >= 0.8 or arterialSeverity >= 2.5
				local light = not heavy and (bleed > 0.05 or #(org.wounds or {}) > 0 or arterial > 0)

				if heavy then
					Emit(ply, "bleed_heavy", THOUGHTS.bleedHeavy, { cooldown = 25 })
				elseif light then
					Emit(ply, "bleed_light", THOUGHTS.bleedLight, { cooldown = 35 })
				end

				local blood = tonumber(org.blood) or 5000
				if blood < 3000 then
					Emit(ply, "faint", THOUGHTS.faint, { cooldown = 40 })
				end

				if (tonumber(org.disorientation) or 0) >= 0.45
					or (tonumber(org.pain) or 0) >= 55
					or blood < 3400 then
					Emit(ply, "dizzy", THOUGHTS.dizzy, { cooldown = 35 })
				end

				if (tonumber(org.pain) or 0) >= 45 then
					Emit(ply, "angry", THOUGHTS.angry, { cooldown = 60 })
				end

				-- Happiness and company. These are deliberately gentler and
				-- rarer than the fear/pain thoughts.
				local happiness = tonumber(org.happiness) or 0
				local nearbyPeople = 0
				local plyPos = ply:GetPos()
				for _, other in ipairs(player.GetAll()) do
					if other ~= ply and IsValid(other) and other:Alive()
						and other:GetPos():DistToSqr(plyPos) < 900 * 900 then
						nearbyPeople = nearbyPeople + 1
					end
				end

				if happiness >= 0.55 and (tonumber(org.pain) or 0) < 30 then
					Emit(ply, "happy", THOUGHTS.happy, { cooldown = 90 })
				end

				if nearbyPeople >= 3 and (tonumber(org.pain) or 0) < 25
					and (tonumber(org.fear) or 0) < 0.5 then
					Emit(ply, "around_people", THOUGHTS.aroundPeople, { cooldown = 120 })
				end

				if (tonumber(org.sorrow) or 0) >= 0.35 and (tonumber(org.pain) or 0) < 60 then
					Emit(ply, "sadness", THOUGHTS.sadness, { cooldown = 60 })
				end

				-- Looking at bodies is throttled separately so a room full of
				-- corpses does not make the scanning code run every tick.
				if (s.nextBodies or 0) <= now then
					s.nextBodies = now + 2
					local seen = ScanBodies(ply)
					if seen == "beheaded" then
						Emit(ply, "see_beheaded", THOUGHTS.beheaded, { cooldown = 45 })
					elseif seen == "unconscious" then
						Emit(ply, "see_unconscious", THOUGHTS.unconscious, { cooldown = 45 })
					elseif seen == "dead" then
						Emit(ply, "see_dead", THOUGHTS.deadBody, { cooldown = 45 })
					end
				end

				-- Loneliness only speaks after the player has actually been
				-- alone for a while, not the instant the last person turns a corner.
				if nearbyPeople == 0 then
					s.aloneSince = s.aloneSince or now
					if now - s.aloneSince > 12 then
						Emit(ply, "alone", THOUGHTS.alone, { cooldown = 60 })
					end
					if now - s.aloneSince > (ply.isTraitor and 360 or 120) then
						Emit(ply, "isolation", THOUGHTS.isolation, { cooldown = 90 })
					end
				else
					s.aloneSince = nil
				end

				-- One role thought per round, after the first-minute intro has
				-- settled. This is deliberately low priority.
				if roundBegin > 0 and now - roundBegin >= 60 and s.roleRound ~= roundBegin then
					s.next.role = nil
					local rolePool, roleKey = RolePool(ply)
					if Emit(ply, roleKey, rolePool, { cooldown = 0, gap = 8 }) then
						s.roleRound = roundBegin
					end
				end
			end
		end
	end
end)
