--local Organism = hg.organism
hg.organism.module.random_events = {}
local module = hg.organism.module.random_events
module[1] = function(org)
	org.illSoundAt = nil
end

local RandomEvents = {
    ["Sneeze"] = function( owner, org )
        -- (the sound, and everything the body does with it: homigrad/sh_sneeze.lua)
        if hg.Sneeze then hg.Sneeze(owner) end
    end,
    ["Hungry"] = function( owner, org )
        owner:EmitSound("zcitysnd/uni/hungry_"..math.random(1,6)..".mp3", nil, 100 + (owner.PlayerClassName == "furry" and 20 or 0))
    end,
    ["Burp"] = function( owner, org )
        owner:EmitSound("snd_jack_hmcd_burp.wav", nil, 100 + (owner.PlayerClassName == "furry" and 20 or 0))
        for i = 1, 10 do
            timer.Simple(i/20,function()
                if IsValid(owner) and owner:Alive() then owner:ViewPunch(AngleRand(-.3,.3)) end
            end)
        end
    end,
    ["Cough"] = function( owner, org )
        owner:EmitSound(ThatPlyIsFemale(owner) and "zcitysnd/female/cough_"..math.random(1,6)..".mp3" or "zcitysnd/male/cough_"..math.random(1,6)..".mp3",75,100 + (owner.PlayerClassName == "furry" and 20 or 0),1)
        timer.Simple(.3,function()
            if not IsValid(owner) or not owner:Alive() then return end
            owner:ViewPunch(Angle(3,0,0))
            timer.Simple(.3,function()
                if IsValid(owner) and owner:Alive() then owner:ViewPunch(Angle(2,0,0)) end
            end)
        end) -- жаль что сломалось, а ради этого неты делать ну, такое... | update уже неважно
    end,
} 

function module.TriggerRandomEvent(owner, eventName)
    if IsValid(owner) and RandomEvents[eventName] and owner:IsPlayer() then
        if owner:IsRagdoll() or not owner:Alive() then return end
        RandomEvents[eventName](owner, owner.organism)
    end
end

-- Nobody coughs, sneezes, burps or has a growling stomach for no reason: only somebody who is
-- ill. (The virus and the cold have their own, below.) The poison has to have got to them
-- first, or it would be given away the moment it goes in.
local TAKES = 10 -- seconds
local function Ill(org)
	local now = CurTime()
	-- cyanide gas, carbon monoxide: the lungs
	if org.poison3 and now - org.poison3 > TAKES or (org.CO or 0) > 6 then return "gas" end
	local kcn = org.Poison_KCN
	if kcn and now - (kcn.StartTime or now) > TAKES then return "poison" end
	for _, name in ipairs({ "poison1", "poison2", "poison4" }) do
		local at = org[name]
		if at and (not isnumber(at) or now - at > TAKES) then return "poison" end
	end
	if (org.opioidOverdose or 0) > 0.05 then return "overdose" end
end
module.Ill = Ill

module[2] = function(owner, org, timeValue)
	if not owner:IsPlayer() or not owner:Alive() then return end
	local ill = Ill(org)
	if not ill then org.illSoundAt = nil return end
	local now = CurTime()
	if not org.illSoundAt then org.illSoundAt = now + math.Rand(1, 6) return end
	if org.illSoundAt > now then return end
	org.illSoundAt = now + math.Rand(9, 22)

	local class = owner:GetPlayerClass()
	if org.otrub or class and class.CanEmitRNDSound ~= nil and not class.CanEmitRNDSound then return end
	-- what was swallowed or injected turns the stomach as well
	local event = "Cough"
	if ill == "poison" and math.random(4) == 1 then event = math.random(2) == 1 and "Burp" or "Hungry" end
	RandomEvents[event](owner, org)
end

hook.Add("Org Think", "VirusRandomEvents", function(owner, org, timeValue)
    if not owner:IsPlayer() or not owner:Alive() then return end
    if owner:IsPlayer() and owner.Virus and owner.Virus.Infected and (owner.Virus.Stage == 1 or owner.Virus.Stage == 2) then
        local curTime = CurTime()
        if not owner.NextVirusRandomEventTime or curTime >= owner.NextVirusRandomEventTime then
            local event = math.random(1, 2) == 1 and "Cough" or "Sneeze"
            module.TriggerRandomEvent(owner, event)
            owner.NextVirusRandomEventTime = curTime + math.random(10, 15)
        end
    end
end)

hook.Add("Org Think", "TemperatureSounds", function(owner, org, timeValue) -- добавил звуки при низкой температуре Ж))
    if not owner:IsPlayer() or not owner:Alive() or org.otrub then return end
    if owner:IsPlayer() and org.temperature > 24 and org.temperature < 35 then
        local curTime = CurTime()
        if not owner.ColdRandomEventTime or curTime >= owner.ColdRandomEventTime then
            local event = math.random(1, 2) == 1 and "Cough" or "Sneeze"
            module.TriggerRandomEvent(owner, event)
            owner.ColdRandomEventTime = curTime + math.random(math.Remap(org.temperature, 35, 24, 60, 15), math.Remap(org.temperature, 35, 24, 120, 30))
        end
    end
end)
