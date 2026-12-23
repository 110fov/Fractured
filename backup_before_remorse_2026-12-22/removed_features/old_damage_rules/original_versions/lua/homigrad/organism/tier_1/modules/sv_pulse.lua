local min, max, Round, halfValue2 = math.min, math.max, math.Round, util.halfValue2
--local Organism = hg.organism
hg.organism.module.pulse = {}
local module = hg.organism.module.pulse
module[1] = function(org)
	org.heart = 0
	org.heartstop = false
	org.pulse = 70
	org.heartbeat = 70
	org.bpressure = 1--100%
	org.pulseStart = 0
	org.tempchanging = 0
	org.heatbuff = 30
	org.needed_temp = 36.7
end

function hg.organism.should_gain_fear(org)
	return ((org.pain > 30) or (org.blood < 3000) or (org.bleed > 1))// + (org.just_damaged_bone and ((org.just_damaged_bone + 10 - CurTime()) >= 10) and 10 or 0)
end

-- New emotion trigger functions
function hg.organism.should_gain_happiness(org)
	-- Check for food-based happiness
	local food_happiness = false
	if org.satiety and org.last_satiety then
		-- If satiety increased recently (within last 5 seconds), gain happiness
		local satiety_increase = org.satiety - org.last_satiety
		if satiety_increase > 0 and (org.last_food_time or 0) > CurTime() - 5 then
			food_happiness = true
		end
	end
	
	-- Original happiness conditions or food-based happiness
	return food_happiness or (org.pain < 10 and org.blood > 4500 and org.o2[1] > 0.8 and not org.otrub and org.fear < 0.2)
end

-- Depression features removed: sorrow never builds up.
function hg.organism.should_gain_sorrow(org) return false end

function hg.organism.should_gain_anger(org)
	-- Enhanced anger triggers with cascading effects
	local basic_anger = org.pain > 50 and org.fear > 0.3 and org.adrenaline > 0.5
	local hunger_anger = org.hungry and org.hungry > 90 and org.satiety < 10
	
	-- Prolonged pain causes anger (pain > 30 for more than 20 seconds)
	local prolonged_pain_anger = false
	if org.pain > 30 then
		-- Initialize high_pain_start_time if it's nil or 0
		if not org.high_pain_start_time or org.high_pain_start_time == 0 then
			org.high_pain_start_time = CurTime()
		elseif CurTime() - org.high_pain_start_time > 20 then
			prolonged_pain_anger = true
		end
	else
		org.high_pain_start_time = 0
	end
	
	-- High adrenaline + any stress causes anger
	local adrenaline_anger = org.adrenaline > 0.8 and (org.fear > 0.2 or org.pain > 25)
	
	-- Temperature extremes cause irritability/anger
	local temp_anger = org.temperature and (org.temperature < 32 or org.temperature > 40)
	
	-- Multiple wounds cause frustration/anger
	local wound_anger = false
	if org.bulletwounds and org.stabwounds and org.slashwounds then
		local total_wounds = org.bulletwounds + org.stabwounds + org.slashwounds + (org.bruises or 0)
		wound_anger = total_wounds > 6
	end
	
	-- Prolonged hunger causes anger (hungry > 70 for more than 60 seconds)
	local prolonged_hunger_anger = false
	if org.hungry and org.hungry > 70 then
		-- Initialize hunger_start_time if it's nil or 0
		if not org.hunger_start_time or org.hunger_start_time == 0 then
			org.hunger_start_time = CurTime()
		elseif CurTime() - org.hunger_start_time > 60 then
			prolonged_hunger_anger = true
		end
	else
		org.hunger_start_time = 0
	end
	
	return basic_anger or hunger_anger or prolonged_pain_anger or adrenaline_anger or temp_anger or wound_anger or prolonged_hunger_anger
end

-- Depression features removed: despair never builds up.
function hg.organism.should_gain_despair(org) return false end

function hg.organism.should_gain_hope(org)
	-- Enhanced hope triggers: good health, recent healing, or being well-fed
	local healing_hope = org.previous_pain and org.previous_pain > org.pain + 20 -- significant pain reduction
	local well_fed_hope = org.satiety and org.satiety > 80 and org.hungry < 20
	return (org.pain < 5 and org.blood > 4200 and org.fear < -0.2 and not org.otrub and org.o2[1] > 0.85 and org.pulse < 80) or healing_hope or well_fed_hope
end

function hg.organism.should_gain_rage(org)
	-- Enhanced rage triggers with anger escalation
	local basic_rage = org.pain > 60 and org.adrenaline > 1.0 and org.anger > 0.5
	local injured_rage = org.pain > 40 and org.anger > 0.3 and org.adrenaline > 0.8
	
	-- Anger escalates to rage over time (angry > 0.6 for more than 15 seconds)
	local anger_to_rage = false
	if org.anger > 0.6 then
		-- Initialize anger_start_time if it's nil or 0
		if not org.anger_start_time or org.anger_start_time == 0 then
			org.anger_start_time = CurTime()
		elseif CurTime() - org.anger_start_time > 15 then
			anger_to_rage = true
		end
	else
		org.anger_start_time = 0
	end
	
	-- Extreme adrenaline + multiple stressors cause rage
	local extreme_stress_rage = org.adrenaline > 1.2 and org.pain > 35 and org.fear > 0.4
	
	-- Multiple severe wounds + anger cause rage
	local severe_wound_rage = false
	if org.bulletwounds and org.stabwounds and org.anger > 0.4 then
		local severe_wounds = org.bulletwounds + org.stabwounds
		severe_wound_rage = severe_wounds > 2
	end
	
	-- Prolonged pain + anger + adrenaline = rage
	local prolonged_pain_rage = org.pain > 45 and org.anger > 0.5 and org.adrenaline > 0.9 and 
		org.high_pain_start_time > 0 and (CurTime() - org.high_pain_start_time > 30)
	
	-- Being near death while angry causes desperate rage
	local desperate_rage = org.blood < 2000 and org.anger > 0.4 and org.adrenaline > 0.7
	
	return basic_rage or injured_rage or anger_to_rage or extreme_stress_rage or severe_wound_rage or prolonged_pain_rage or desperate_rage
end

function hg.organism.should_gain_calm(org)
	-- Enhanced calm triggers: good health, well-fed, or safe environment
	local well_fed_calm = org.satiety and org.satiety > 60 and org.hungry < 30
	local safe_calm = org.fear < -0.1 and org.pain < 10 and org.pulse < 75
	return (org.pain < 5 and org.fear < -0.3 and org.o2[1] > 0.9 and not org.otrub) or well_fed_calm or safe_calm
end

function hg.organism.should_gain_anxiety(org)
	-- Enhanced anxiety triggers with fear escalation and blood loss panic
	local basic_anxiety = org.fear > 0.2 and org.pulse > 90 and org.adrenaline > 0.3
	local hunger_anxiety = org.hungry and org.hungry > 70
	local oxygen_anxiety = org.o2[1] < 0.6
	
	-- Fear escalates to anxiety over time (fear > 0.4 for more than 10 seconds)
	local fear_to_anxiety = false
	if org.fear > 0.4 then
		-- Initialize fear_start_time if it's nil or 0
		if not org.fear_start_time or org.fear_start_time == 0 then
			org.fear_start_time = CurTime()
		elseif CurTime() - org.fear_start_time > 10 then
			fear_to_anxiety = true
		end
	else
		org.fear_start_time = 0
	end
	
	-- Blood loss causes panic/anxiety
	local blood_loss_anxiety = org.blood < 3500 and org.bleed > 0.3
	local severe_blood_loss_anxiety = org.blood < 2800
	
	-- High pulse + any stress = anxiety
	local high_pulse_anxiety = org.pulse > 100 and (org.pain > 20 or org.fear > 0.1)
	
	-- Multiple wounds cause anxiety about survival
	local wound_anxiety = false
	if org.bulletwounds and org.stabwounds and org.slashwounds then
		local total_wounds = org.bulletwounds + org.stabwounds + org.slashwounds
		wound_anxiety = total_wounds > 2
	end
	
	-- Temperature extremes cause anxiety
	local temp_anxiety = org.temperature and (org.temperature < 30 or org.temperature > 42)
	
	-- Low stamina + danger = anxiety
	local exhaustion_anxiety = org.stamina and org.stamina[1] < 30 and org.fear > 0.2
	
	-- Adrenaline crash anxiety (high adrenaline dropping)
	local adrenaline_anxiety = org.adrenaline > 0.6 and org.pulse > 85
	
	-- Being near death causes anxiety
	local death_anxiety = org.blood < 2200 or org.brain > 0.4
	
	return basic_anxiety or hunger_anxiety or oxygen_anxiety or fear_to_anxiety or 
		blood_loss_anxiety or severe_blood_loss_anxiety or high_pulse_anxiety or 
		wound_anxiety or temp_anxiety or exhaustion_anxiety or adrenaline_anxiety or death_anxiety
end

function hg.organism.should_gain_relief(org)
	-- Enhanced relief triggers: pain reduction, fear reduction, or eating when hungry
	local fear_relief = org.previous_fear and org.previous_fear > org.fear + 0.3
	local hunger_relief = org.hungry and org.last_food_time and org.last_food_time > CurTime() - 3 and org.hungry > 50
	return (org.pain < 15 and org.fear < 0.1 and org.blood > 3000 and org.previous_pain and org.previous_pain > 40) or fear_relief or hunger_relief
end

function hg.organism.should_gain_guilt(org)
	-- Enhanced guilt triggers: brain damage affecting judgment, or causing harm while afraid
	return (org.brain > 0.2 and org.fear > 0.4)
end

module[2] = function(owner, org, timeValue)
	-- Cardiac Arrest Logic
	if (org.adrenaline or 0) > 0.8 and (org.caffeine or 0) > 0.4 then
		org.cardiac_risk = (org.cardiac_risk or 0) + timeValue * 3
		
		if org.cardiac_risk > 50 then
			-- Warning signs
			if not org.nextHeartWarn or org.nextHeartWarn < CurTime() then
				org.nextHeartWarn = CurTime() + math.random(10, 20)
				if org.isPly and not org.otrub and hg.cardiac_arrest then
					org.owner:Notify(table.Random(hg.cardiac_arrest), 4, "heart", 6)
				end
			end
			
			-- Minor heart damage / pain
			org.painadd = org.painadd + 0.5
		end
		
		if org.cardiac_risk > 100 then
			-- Cardiac Arrest
			org.heart = math.min(org.heart + timeValue * 0.05, 1) -- Rapidly damage heart function
			if org.heart >= 0.9 then
				org.heartstop = true
			end
		end
	end

	local heart = 1 - org.heart
	-- The carotid organ forces brain damage to 0.62. Do not let that acute
	-- spike collapse the pulse during the neck-cut sequence: the heart should
	-- keep pumping the bleed-out, and the cut has its own knockout timing.
	local brainDamage = org.brain or 0
	if org.hgNeckSlashActive and org.headArteryPopped then
		brainDamage = math.min(brainDamage, 0.3)
	end
	local brain = math.Clamp(1 - brainDamage * 1.5,0,1)
	local o2 = org.o2
	local o2 = halfValue2(o2[1], o2.range, o2.k)

	if org.isPly and not org.otrub and (heart == 0) then org.owner:Notify("My torso hurts.",true,"heart",6) end
	//if org.isPly and not org.otrub and org.heartstop then org.owner:Notify("",true,"heartstop",6) end

	local stamina = org.stamina
	
	local pulse = 70 + 70 * ((stamina.max or 180) - stamina[1]) / (stamina.max or 180) * (org.lungsfunction and 1 or 0)
	-- Emotion effects on fear-based pulse
	local fearPulseEffect = org.fear * 30
	if org.anxiety and org.anxiety > 0.4 then
		fearPulseEffect = fearPulseEffect * (1 + org.anxiety * 0.1) -- Anxiety amplifies fear-based pulse
	end
	
	pulse = pulse + math.min(org.adrenaline, 1.2) * 40 + (!org.otrub and math.max(fearPulseEffect, 0) or 0)
	pulse = org.alive and pulse or 0
	
	org.pulse = math.Approach(org.pulse, pulse, 0.05)
	
	--local k = heart * o2 * (1 / math.Clamp((org.blood - 2000) / 3000,0.2,1)) * brain * (org.heartstop and 0.1 or 1) --* halfValue2(stamina[2], stamina.fatigueRange, stamina.fatigueK)
	local k = heart * o2 * (math.Clamp((org.blood - 1000) / 4000,0,1)) * brain * (org.heartstop and 0.1 or 1)
	pulse = pulse * k
	
	org.pulse = math.Approach(org.pulse, pulse, heart == 0 and 1 or 0.3)

	-- Track satiety changes for food-based happiness
	if org.satiety and org.last_satiety then
		if org.satiety > org.last_satiety then
			org.last_food_time = CurTime()
		end
		org.last_satiety = org.satiety
	elseif org.satiety then
		org.last_satiety = org.satiety
	end

	org.fearadd = math.Clamp(org.fearadd, 0, 1)

	org.fear = math.Approach(org.fear, (org.otrub and 0 or (org.fearadd > 0 and 1 or -1)), org.otrub and timeValue * 0.5 or (org.fearadd > 0 and (org.fear < 0 and timeValue * 5 * org.fearadd or timeValue / 5 * org.fearadd) or (org.fear <= 0 and timeValue / 240 or timeValue / 30)))
	-- less time to start fearing, more time to become calm again
	-- if no fear, in 3 minutes become slightly talkative, so would say random phrases to calm themselves in a current situation
	local gainfear = hg.organism.should_gain_fear(org)
	org.fearadd = math.Approach(org.fearadd, 0, gainfear and timeValue or timeValue / 4.9) -- 15 seconds to stop fearing something and start to calm down
	org.fearadd = math.Approach(org.fearadd, 1, gainfear and timeValue / 5 or 0)
	
	-- Store previous pain for relief calculation
	org.previous_pain = org.previous_pain or org.pain
	if math.abs(org.pain - org.previous_pain) > 5 then
		org.previous_pain = org.pain
	end
	
	-- Store previous fear for relief calculation
	org.previous_fear = org.previous_fear or org.fear
	if math.abs(org.fear - org.previous_fear) > 0.2 then
		org.previous_fear = org.fear
	end
	
	-- Track pain duration for despair
	if org.pain > 40 then
		if not org.last_pain_time or org.last_pain_time == 0 then
			org.last_pain_time = CurTime()
		end
	else
		org.last_pain_time = 0
	end

	-- Bruises fade over time. Without this, a handful of blunt hits early in a
	-- round permanently flagged the player as severely injured and kept the
	-- sorrow trigger active for the rest of the round.
	if org.bruises and org.bruises > 0 then
		org.bruises = math.max(org.bruises - timeValue / 45, 0)
	end
	
	-- New emotion processing system
	-- Happiness processing
	org.happinessadd = math.Clamp(org.happinessadd, 0, 1)
	local gainhappiness = hg.organism.should_gain_happiness(org)
	-- Only change happiness when triggers are active, otherwise approach 0
	if gainhappiness then
		org.happinessadd = math.Approach(org.happinessadd, 1, timeValue / 10)
		org.happiness = math.Approach(org.happiness, 1, timeValue / 8)
	else
		org.happinessadd = math.Approach(org.happinessadd, 0, timeValue / 6)
		org.happiness = math.Approach(org.happiness, 0, timeValue / 30)
	end
	
	-- Depression features removed: keep sorrow pinned at zero.
	org.sorrowadd = 0
	org.sorrow = 0
	
	-- Anger processing
	org.angeradd = math.Clamp(org.angeradd, 0, 1)
	local gainanger = hg.organism.should_gain_anger(org)
	if gainanger then
		org.angeradd = math.Approach(org.angeradd, 1, timeValue / 6)
		org.anger = math.Approach(org.anger, 1, timeValue / 4)
	else
		org.angeradd = math.Approach(org.angeradd, 0, timeValue / 3)
		org.anger = math.Approach(org.anger, 0, timeValue / 20)
	end
	
	-- Depression features removed: keep despair pinned at zero.
	org.despairadd = 0
	org.despair = 0
	
	-- Hope processing
	org.hopeadd = math.Clamp(org.hopeadd, 0, 1)
	local gainhope = hg.organism.should_gain_hope(org)
	if gainhope then
		org.hopeadd = math.Approach(org.hopeadd, 1, timeValue / 35)
		org.hope = math.Approach(org.hope, 1, timeValue / 25)
	else
		org.hopeadd = math.Approach(org.hopeadd, 0, timeValue / 20)
		org.hope = math.Approach(org.hope, 0, timeValue / 60)
	end
	
	-- Rage processing
	org.rageadd = math.Clamp(org.rageadd, 0, 1)
	local gainrage = hg.organism.should_gain_rage(org)
	if gainrage then
		org.rageadd = math.Approach(org.rageadd, 1, timeValue / 4)
		org.rage = math.Approach(org.rage, 1, timeValue / 3)
	else
		org.rageadd = math.Approach(org.rageadd, 0, timeValue / 2)
		org.rage = math.Approach(org.rage, 0, timeValue / 15)
	end
	
	-- Calm processing
	org.calmadd = math.Clamp(org.calmadd, 0, 1)
	local gaincalm = hg.organism.should_gain_calm(org)
	if gaincalm then
		org.calmadd = math.Approach(org.calmadd, 1, timeValue / 25)
		org.calm = math.Approach(org.calm, 1, timeValue / 15)
	else
		org.calmadd = math.Approach(org.calmadd, 0, timeValue / 20)
		org.calm = math.Approach(org.calm, 0, timeValue / 60)
	end
	
	-- Anxiety processing
	org.anxietyadd = math.Clamp(org.anxietyadd, 0, 1)
	local gainanxiety = hg.organism.should_gain_anxiety(org)
	if gainanxiety then
		org.anxietyadd = math.Approach(org.anxietyadd, 1, timeValue / 20)
		org.anxiety = math.Approach(org.anxiety, 1, timeValue / 20)
	else
		org.anxietyadd = math.Approach(org.anxietyadd, 0, timeValue / 5)
		org.anxiety = math.Approach(org.anxiety, 0, timeValue / 25)
	end
	
	-- Relief processing
	org.reliefadd = math.Clamp(org.reliefadd, 0, 1)
	local gainrelief = hg.organism.should_gain_relief(org)
	if gainrelief then
		org.reliefadd = math.Approach(org.reliefadd, 1, timeValue / 10)
		org.relief = math.Approach(org.relief, 1, timeValue / 8)
	else
		org.reliefadd = math.Approach(org.reliefadd, 0, timeValue / 6)
		org.relief = math.Approach(org.relief, 0, timeValue / 20)
	end
	
	-- Guilt processing
	org.guiltadd = math.Clamp(org.guiltadd, 0, 1)
	local gainquilt = hg.organism.should_gain_guilt(org)
	if gainquilt then
		org.guiltadd = math.Approach(org.guiltadd, 1, timeValue / 12)
		org.guilt = math.Approach(org.guilt, 1, timeValue / 10)
	else
		org.guiltadd = math.Approach(org.guiltadd, 0, timeValue / 15)
		org.guilt = math.Approach(org.guilt, 0, timeValue / 50)
	end
	
	local adrenK = max(1 + org.adrenaline, 1)
	local adren = org.adrenaline

	if org.pulse < 10 or (org.brain >= 0.6 and not org.hgNeckSlashActive) then org.heartstop = true end
	if org.temperature < 28 then org.heartstop = true end
	
	if not org.heartstop then
		org.last_heartbeat = CurTime()
	end

	if org.heartstop and adren > 0 and (org.adrenaline_try or 0) < CurTime() then
		local chance = math.Clamp(adren * 25,0,25)
		local rand = math.random(100)

		org.adrenaline_try = CurTime() + 0.5

		if chance > rand then org.heartstop = false end
	end

	if org.heartstop then
		org.heartstoptime = org.heartstoptime or CurTime()
		if org.shock < 40 then org.shock = org.shock + 1 end
	else
		org.heartstoptime = nil
	end

	if org.alive and org.heartstoptime and org.heartstoptime + 30 < CurTime() and (org.lastsoundtime or 0) < CurTime() and org.o2.regen > 0 then
		org.owner:EmitSound("zcitysnd/real_sonar/"..(ThatPlyIsFemale(org.owner) and "female" or "male").."_wheeze"..math.random(5)..".mp3",50)
		--org.owner:EmitSound("breathing/agonalbreathing_"..math.random(13)..".wav", 50)
		
		org.lastsoundtime = CurTime() + math.random(25,35)
	end
end

--if org.heartstop then org.needotrub = true end --не совсем...
util.AddNetworkString("pulse")
function hg.organism.Pulse(owner, org, timeValue)
	local stamina = org.stamina
	if org.o2[1] > 1 and org.alive and org.heart < 1 and org.brain < 0.6 then
		--org.brain = max(org.brain - timeValue / 30, 0) --regen
	end--brain damage is usually permanent

	if owner:IsPlayer() and owner:Alive() then
		net.Start("pulse")
		net.Send(owner)
	end
end
