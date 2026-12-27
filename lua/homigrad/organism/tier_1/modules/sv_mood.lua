-- Body moods: happiness, anger, hope, rage, calm, anxiety, relief, guilt (0-1).
-- They follow pain, blood, oxygen, food, wounds and fear, and feed back into
-- pain, adrenaline and the heart. Sorrow and despair stay at zero (depression
-- was taken out of fractured). The screen tint, thoughts and the 0-100 meters
-- are a separate system, sv_emotion.lua.
--
-- Rewritten for the remorse organism: oxygen is 0-30 there, org.pulse is the
-- blood pressure and org.heartbeat the heart rate.
--
-- hg_moods 0/1
-- hg_mood [player]               prints the values
-- hg_mood <mood> <0-1> [player]  sets one
if not SERVER then return end

hg = hg or {}
hg.organism = hg.organism or {}

local CurTime, Clamp, Approach, max = CurTime, math.Clamp, math.Approach, math.max

local cvOn = CreateConVar("hg_moods", "1", FCVAR_ARCHIVE, "Body moods (anger, anxiety, calm...) from pain, blood loss, food and fear: 1 on, 0 off", 0, 1)

-- seconds to rise from 0 to 1, seconds to fade back
local MOODS = {
	{ "happiness", 8, 30 },
	{ "anger", 4, 20 },
	{ "hope", 25, 60 },
	{ "rage", 3, 15 },
	{ "calm", 15, 60 },
	{ "anxiety", 20, 25 },
	{ "relief", 8, 20 },
	{ "guilt", 10, 50 },
}
local isMood = {}
for i = 1, #MOODS do isMood[MOODS[i][1]] = true end

local function Reset(org)
	for i = 1, #MOODS do org[MOODS[i][1]] = 0 end
	org.sorrow, org.despair = 0, 0
	org.previous_pain, org.previous_fear = 0, 0
	org.last_satiety, org.last_food_time = 0, 0
	org.moodPainFor, org.moodHungerFor, org.moodAngerFor, org.moodFearFor = 0, 0, 0, 0
end

hook.Add("Org Clear", "hg_mood", function(org)
	if org then Reset(org) end
end)

-- how long a condition has lasted, in seconds
local function Lasting(org, key, on, dt)
	org[key] = on and (org[key] or 0) + dt or 0
	return org[key]
end

local want = {}

local function Judge(org, dt)
	local now = CurTime()
	local pain, fear, blood = org.pain or 0, org.fear or 0, org.blood or 5000
	local bleed, adrenaline = org.bleed or 0, org.adrenaline or 0
	local heart, temp = org.heartbeat or 70, org.temperature or 36.7
	local satiety, hungry = org.satiety or 0, org.hungry or 0
	local o2 = org.o2 and (org.o2[1] or 30) / max(org.o2.range or 30, 1) or 1
	local stamina = org.stamina and org.stamina[1] or 180
	local anger = org.anger or 0

	if satiety > (org.last_satiety or 0) then org.last_food_time = now end
	org.last_satiety = satiety
	local ateFor = now - (org.last_food_time or 0)
	local ate = (org.last_food_time or 0) > 0

	-- remembered pain and fear: jump up at once, sink slowly, so easing off is felt
	org.previous_pain = max(pain, (org.previous_pain or 0) - dt * 2)
	org.previous_fear = max(fear, (org.previous_fear or 0) - dt * 0.02)

	local painFor = Lasting(org, "moodPainFor", pain > 30, dt)
	local hungerFor = Lasting(org, "moodHungerFor", hungry > 70, dt)
	local angerFor = Lasting(org, "moodAngerFor", anger > 0.6, dt)
	local fearFor = Lasting(org, "moodFearFor", fear > 0.4, dt)

	-- wounds only weigh on someone while they still hurt or bleed
	local severe = (org.bulletwounds or 0) + (org.stabwounds or 0)
	local wounds = severe + (org.slashwounds or 0)
	local hurting = pain > 15 or bleed > 0.1

	want.happiness = (ate and ateFor < 5) or (pain < 10 and blood > 4500 and o2 > 0.8 and fear < 0.2)

	want.anger = (pain > 50 and fear > 0.3 and adrenaline > 0.5)
		or painFor > 20 or hungerFor > 60
		or (adrenaline > 0.8 and (fear > 0.2 or pain > 25))
		or temp < 32 or temp > 40
		or (hurting and wounds + (org.bruises or 0) > 6)

	want.hope = (pain < 5 and blood > 4200 and fear < -0.2 and o2 > 0.85 and heart < 85)
		or org.previous_pain > pain + 20
		or (satiety > 80 and hungry < 20)

	want.rage = (pain > 40 and anger > 0.3 and adrenaline > 0.8)
		or angerFor > 15
		or (adrenaline > 1.2 and pain > 35 and fear > 0.4)
		or (hurting and severe > 2 and anger > 0.4)
		or (blood < 2000 and anger > 0.4 and adrenaline > 0.7)

	want.anxiety = (fear > 0.2 and heart > 95 and adrenaline > 0.3)
		or hungry > 70 or o2 < 0.6 or fearFor > 10
		or (blood < 3500 and bleed > 0.3) or blood < 2800
		or (heart > 110 and (pain > 20 or fear > 0.1))
		or (hurting and wounds > 2)
		or temp < 30 or temp > 42
		or (stamina < 30 and fear > 0.2)
		or (adrenaline > 0.6 and heart > 90)
		or pain > 60 or (org.brain or 0) > 0.4

	want.calm = not want.anxiety and not want.anger
		and ((satiety > 60 and hungry < 30) or (pain < 10 and fear < -0.1 and o2 > 0.85 and heart < 85))

	want.relief = (pain < 15 and fear < 0.1 and blood > 3000 and org.previous_pain > 40)
		or org.previous_fear > max(fear, 0) + 0.3
		or (ate and ateFor < 3 and hungry > 50)

	want.guilt = (org.brain or 0) > 0.2 and fear > 0.4
end

hook.Add("Org Think", "hg_mood", function(owner, org, dt)
	if not org or not IsValid(owner) or not owner:IsPlayer() or not owner:Alive() then return end

	-- scrapes and bruises stop counting after a while
	if (org.bruises or 0) > 0 then org.bruises = max(org.bruises - dt / 45, 0) end

	org.sorrow, org.despair = 0, 0

	local feels = cvOn:GetBool() and not org.otrub
		and not (hg.organism.IsMentalDisabled and hg.organism.IsMentalDisabled())
	if feels then Judge(org, dt) end

	for i = 1, #MOODS do
		local m = MOODS[i]
		local key = m[1]
		if feels and want[key] then
			org[key] = Approach(org[key] or 0, 1, dt / m[2])
		else
			org[key] = Approach(org[key] or 0, 0, dt / m[3])
		end
	end
end)

-- used by sv_pain.lua: rage and calm dull pain a little, anxiety sharpens it
function hg.organism.MoodPainMul(org)
	local rage, calm, anxiety = org.rage or 0, org.calm or 0, org.anxiety or 0
	local mul = 1
	if rage > 0.5 then mul = mul - rage * 0.05 end
	if calm > 0.4 then mul = mul - calm * 0.03 end
	if anxiety > 0.4 then mul = mul + anxiety * 0.05 end
	return mul
end

-- resting adrenaline, and how fast it drains towards it
function hg.organism.MoodAdrenaline(org)
	local rest = ((org.rage or 0) > 0.7 and 0.1 or 0) + ((org.anger or 0) > 0.6 and 0.05 or 0)
	local calm = org.calm or 0
	return rest, calm > 0.4 and 1 + calm * 0.15 or 1
end

-- used by sv_pulse.lua: anxiety makes fear race the heart a little more
function hg.organism.MoodFearMul(org)
	local anxiety = org.anxiety or 0
	return anxiety > 0.4 and 1 + anxiety * 0.1 or 1
end

concommand.Add("hg_mood", function(ply, _, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	local function Say(msg)
		if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, "[mood] " .. msg) else print("[mood] " .. msg) end
	end

	local set = isMood[args[1] or ""] and args[1] or nil
	local name = set and args[3] or not set and args[1] or nil
	local target = ply
	if name and name ~= "" then
		target = nil
		for _, v in ipairs(player.GetAll()) do
			if string.find(string.lower(v:Nick()), string.lower(name), 1, true) then target = v break end
		end
	end
	local org = IsValid(target) and target.organism
	if not org then Say("no player found") return end

	if set then org[set] = Clamp(tonumber(args[2]) or 0, 0, 1) end
	local out = {}
	for i = 1, #MOODS do out[i] = string.format("%s %.2f", MOODS[i][1], org[MOODS[i][1]] or 0) end
	Say(target:Nick() .. ": " .. table.concat(out, ", ") .. string.format(" (fear %.2f, pain %.0f)", org.fear or 0, org.pain or 0))
end)
