local max, min, Clamp, Approach = math.max, math.min, math.Clamp, math.Approach
--local Organism = hg.organism
hg.organism.module.pain = {}
local module = hg.organism.module.pain
module[1] = function(org)
	-- Some partial organisms are built without the spine fields; make sure
	-- every module that compares them has numbers to compare.
	org.spine1 = org.spine1 or 0
	org.spine2 = org.spine2 or 0
	org.spine3 = org.spine3 or 0

	org.shock = 0
	org.pain = 0
	org.avgpain = 0
	org.painadd = 0
	org.hurt = 0
	org.hurtadd = 0
	org.painkiller = 0
	org.analgesia = 0
	org.analgesiaAdd = 0
	org.naloxone = 0
	org.naloxoneadd = 0
	org.immobilization = 0
	org.paincritical = 95
	org.painlessen = 0
	org.tranquilizer = 0
	org.shock_turn = 0

	org.stun = 0
	org.lightstun = 0
	
	-- Enhanced wound reaction system
	org.woundReactionTime = 0  -- Timer for wound holding reactions
	org.lastWoundReaction = 0  -- Last time wound reaction was triggered
	
	-- Agony scream system variables
	org.next_agony_reroll = nil  -- Next time to reroll agony scream chance
	org.last_agony_scream = 0  -- Last time agony scream was played
end

function hg.organism.paincheck(org)
	local analgesiaMul = (org.analgesia * 4 + 1)
	local adrenalineMul = min(max(1 + org.adrenaline, 1), 1.2)

	return (org.shock > org.shock_turn * 4 * analgesiaMul)
end

module[2] = function(owner, org, timeValue)
	local adrenalineMul = min(max(1 + org.adrenaline, 1), 1.2)
	local adrenaline = org.adrenaline
	local analgesiaMul = (org.analgesia * 4 + 1)
	local painkillerMul = (org.painkiller * 0.5 + 1)

	org.shock_turn = 15 * (!org.otrub and 1 or 0.1)

	if org.shock > org.shock_turn * 2.0 * analgesiaMul * painkillerMul then
		org.hgHurtDown = true -- (sv_organism.lua: a knockdown, not a lock)
	end

	org.pain_turn = org.otrub and adrenalineMul * 80 or adrenalineMul * 90

	local owner = org.owner
	
	if !org.lasthit or org.lasthit + 1.5 < CurTime() then org.shock = max(org.shock - timeValue * 4 * (org.otrub and 1 or 0.5), 0) end
	org.immobilization = max(org.immobilization - timeValue * 2 * adrenalineMul, 0)

	-- Organisms that are not fully initialised (corpses, fakes, NPC-less
	-- owners) can miss spine fields, and the fake thresholds are defined by
	-- sv_input which may not have loaded on every code path. Never compare nil.
	local fakeSpine2 = hg.organism.fake_spine2 or 1
	local fakeSpine3 = hg.organism.fake_spine3 or 0.5
	local shouldPainAdd = not (org.otrub
		or (tonumber(org.spine2) or 0) >= fakeSpine2
		or (tonumber(org.spine3) or 0) >= fakeSpine3)
	
	local add = math.min(timeValue * 20, org.painadd)
	local sub = (add <= 0.2) and (timeValue * 2 * (org.otrub and 2 or 1) + timeValue * (org.painkiller * 2) + timeValue * (org.analgesia * 4)) or (0)

	if adrenaline > 0.5 then
		-- Adrenaline dulls pain, it must not erase it. The old numbers
		-- (x0.05 / 1.5 / 16) cut pain build-up by ~100x, and one hit already
		-- spikes adrenaline to max for minutes, so the player stopped feeling
		-- pain for the rest of the fight. Now the masking is bounded and only
		-- applies to the build-up; recovery actually gets faster.
		add = add * math.max(1 - adrenaline * 0.1, 0.5)
		sub = sub * (1 + adrenaline * 0.35)
	end

    if org.pain > 60 and not org.otrub then
        add = add / 3
        -- Let severe pain ease off over time. The old "/15" held pain above 80
        -- for many minutes, which also kept the agony stun permanently active.
        sub = (org.pain > 80) and (sub / 2) or (sub / 3)

        -- Agony: the world swims. This is below the level that causes the
        -- violent concussion view punch, so it reads as suffering, not a headshot.
        org.disorientation = math.max(org.disorientation, (org.pain - 55) / 45)
        -- Fear is handled by the pulse module; only nudge it here so high pain
        -- does not instantly max out the whole emotional system.
        org.fearadd = math.min((org.fearadd or 0) + timeValue * 0.15, 1)

        -- Extreme pain staggers you every few seconds; it must not lock you in
        -- the ragdoll for minutes (pain above 80 used to be unreachable, so the
        -- old always-refreshed stun was never actually seen in game).
        if org.pain > 85 and org.alive and (org.painstun_cd or 0) < CurTime() then
            org.painstun_cd = CurTime() + 6
            -- a standing player staggers before going down (sh_knockdown_stagger.lua)
            if hg.KnockdownStun then
                hg.KnockdownStun(owner, 0.6, nil, 0)
            else
                hg.StunPlayer(owner, 0.6)
            end
            org.shock = org.shock + timeValue * 5
        end
    end

	if org.tranquilizer > 0 then
		org.tranquilizer = math.Approach(org.tranquilizer, 0, timeValue / 60)
		org.consciousness = math.Approach(org.consciousness, 0, timeValue / 30)
	else
		org.consciousness = math.Approach(org.consciousness, 1, timeValue / 30)
	end

	if org.consciousness < 0.5 then
		org.needotrub = true
	end

	org.avgpain = min(org.avgpain + add, 150)
	if !org.lasthit or org.lasthit + 1 < CurTime() then org.avgpain = max(org.avgpain - sub, 0) end
	org.painlessen = sub

	-- Emotion effects on pain perception
	local emotionPainMul = 1
	if org.rage and org.rage > 0.5 then
		emotionPainMul = emotionPainMul - (org.rage * 0.05) -- Rage reduces pain perception
	end
	if org.calm and org.calm > 0.4 then
		emotionPainMul = emotionPainMul - (org.calm * 0.03) -- Calm reduces pain perception
	end
	if org.anxiety and org.anxiety > 0.4 then
		emotionPainMul = emotionPainMul + (org.anxiety * 0.05) -- Anxiety increases pain perception
	end
	
	org.pain = org.avgpain * math.max(1 - adrenaline / 4, 0.75) * math.max(1 - org.analgesia, 0) * math.max(emotionPainMul, 0.5)

	org.painadd = max(org.painadd - add, 0)

	-- `hurt` is the health-regen brake. It was reset on spawn but never
	-- accumulated, so the 30s trickle regen always ran even right after a
	-- firefight. Chase the accumulated hurt for a short time, then let both
	-- values fade so a player who survives actually recovers.
	org.hurtadd = math.Approach(math.Clamp(org.hurtadd or 0, 0, 100), 0, timeValue * 1.5)
	org.hurt = math.Approach(org.hurt or 0, org.hurtadd, timeValue * 2.5)

	-- Agony scream system - 1 in 3 chance every 5 seconds while in agony
	-- Don't scream if unconscious (otrub) or lungs function is false
	if org.pain > 60 and not org.otrub and org.lungsfunction ~= false then
		local agonyTime = CurTime()
		
		-- Initialize or check if we need to reroll (every 5 seconds)
		if not org.next_agony_reroll or agonyTime >= org.next_agony_reroll then
			-- 1 in 3 chance to scream
			if math.random(3) == 1 and (not org.last_agony_scream or org.last_agony_scream + 3 < agonyTime) then
				local gender = ThatPlyIsFemale(owner) and "female" or "male"
				local maxSounds = gender == "male" and 5 or 6
				local soundName = gender .. "agony" .. math.random(maxSounds) .. ".wav"
				
				-- Play sound at medium range (similar to burning sounds)
				owner:EmitSound(soundName, 75, 100, 0.8, CHAN_VOICE)
				org.last_agony_scream = agonyTime
			end
			
			-- Set next reroll time (5 seconds from now)
			org.next_agony_reroll = agonyTime + 5
		end
	else
		-- Reset when not in agony, unconscious, or lungs not functioning
		org.next_agony_reroll = nil
	end

//org.painkiller = Approach(org.painkiller, 0, timeValue / 240 * (org.naloxone * 25 + 1))

	if hg.organism.paincheck(org) then
		org.needotrub = true
	end
	
	org.analgesia =  Approach(org.analgesia, 0, timeValue / 240 * (org.naloxone * 25 + 1))
	
	if org.analgesiaAdd > 0 then
		org.analgesia =  Approach(org.analgesia, 4, timeValue / 15)
		org.analgesiaAdd = Approach(org.analgesiaAdd, 0, timeValue / 15)
	end

	org.naloxone = Approach(org.naloxone, org.naloxoneadd > 0 and 4 or 0, org.naloxoneadd > 0 and timeValue / 30 or timeValue / 60)
	org.naloxoneadd = Approach(org.naloxoneadd, 0, timeValue / 15)
	
	--if owner.suiciding and org.adrenaline < 1.5 then
	--	org.adrenalineAdd = Approach(org.adrenalineAdd, 4, timeValue / 5)
	--end

	-- Emotion effects on base adrenaline
	local emotionAdrenalineAdd = 0
	if org.rage and org.rage > 0.7 then
		emotionAdrenalineAdd = emotionAdrenalineAdd + 0.1 -- Rage adds base adrenaline
	end
	if org.anger and org.anger > 0.6 then
		emotionAdrenalineAdd = emotionAdrenalineAdd + 0.05 -- Anger adds base adrenaline
	end

	if org.adrenalineAdd > 0 then
		org.adrenaline = Approach(org.adrenaline, 4, timeValue / 5)
	end

	org.adrenalineAdd = Approach(org.adrenalineAdd, 0, org.adrenalineAdd < 0 and timeValue / 30 or timeValue / 5)

	-- Emotion effects on adrenaline decay
	local adrenalineDecayRate = timeValue / 30
	if org.calm and org.calm > 0.4 then
		adrenalineDecayRate = adrenalineDecayRate * (1 + org.calm * 0.15) -- Calm increases adrenaline decay (calms down faster)
	end

	org.adrenaline = Approach(org.adrenaline, emotionAdrenalineAdd, adrenalineDecayRate)

	if org.lleg < 1 then
		org.lleg = max(org.lleg - timeValue / 240, 0)
	end

	if org.rleg < 1 then
		org.rleg = max(org.rleg - timeValue / 240, 0)
	end

	if org.rarm < 1 then
		org.rarm = max(org.rarm - timeValue / 240, 0)
	end

	if org.larm < 1 then
		org.larm = max(org.larm - timeValue / 240, 0)
	end

	if org.pain > org.paincritical then
		org.hgHurtDown = true
	end

	-- Initialize wound reaction variables if they don't exist (backwards compatibility)
	if not org.woundReactionTime then org.woundReactionTime = 0 end
	if not org.lastWoundReaction then org.lastWoundReaction = 0 end
	
	-- Enhanced wound reaction system - decay wound reaction timer
	if org.woundReactionTime > 0 then
		org.woundReactionTime = max(org.woundReactionTime - timeValue, 0)
	end
	
	-- Trigger wound reactions more frequently when in pain and have wounds
	if org.wounds and #org.wounds > 0 and org.pain > 15 and (org.lastWoundReaction + 3) < CurTime() then
		-- Trigger wound reaction based on pain level and wound severity
		local woundSeverity = 0
		for _, wound in pairs(org.wounds) do
			woundSeverity = woundSeverity + wound[1]
		end
		
		if woundSeverity > 10 or org.pain > 30 then
			org.woundReactionTime = CurTime() + math.Rand(4, 6) -- 4-6 second duration
			org.lastWoundReaction = CurTime()
		end
	end

	-- Adrenaline-based disorientation reduction - higher adrenaline = faster recovery
	local adrenalineMultiplier = 1 + (org.adrenaline or 0) * 0.5 -- 50% faster per adrenaline level
	org.disorientation = min(max(org.disorientation - (timeValue / 5) * adrenalineMultiplier, 0), 10)
end
