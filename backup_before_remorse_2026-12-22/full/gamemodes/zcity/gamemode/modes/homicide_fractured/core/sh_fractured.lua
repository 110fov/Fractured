-- sh_fractured.lua
-- Shared registration for "Homicide Fractured", a homicide variation where
-- the round has come apart at the seams: an unlimited loot pool, fear-style
-- random events, hallucinations, uneasy thoughts and a 1-in-10 chance of
-- losing your head when you go unconscious.

local MODE = MODE

MODE.base = "hmcd"

MODE.name = "fractured"
MODE.PrintName = "Homicide Fractured"

MODE.Events = MODE.Events or {}
MODE.StartedEvents = MODE.StartedEvents or {}

-- Event system (same anatomy as homicide_fear). Events are registered with
-- MODE:AddEvent and started per player through MODE:StartEvent.
function MODE:CreateTimer(name, delay, repetitions, func)
	self.saved.Timers = self.saved.Timers or {}

	if timer.Exists(name) then
		return
	end

	timer.Create(name, delay, repetitions, func)

	self.saved.Timers[name] = true
end

function MODE:AddEvent(tEvent)
	MODE.Events[tEvent.Name] = tEvent
end

function MODE:StartEvent(name, ply)
	local userID = ply:UserID()

	if MODE.StartedEvents[userID] != nil and MODE.StartedEvents[userID].IsActive and MODE.StartedEvents[userID]:IsActive(ply) then return false end

	if not MODE.Events[name] then return false end

	MODE.StartedEvents[userID] = table.Copy(MODE.Events[name])

	if not MODE.StartedEvents[userID]:StartScare(ply) then
		MODE.StartedEvents[userID] = nil
		return false
	end

	hook.Add("Think", "ScareThatGuy" .. userID, function()
		if not IsValid(ply) or not ply:Alive() then MODE:StopEvent(userID) return end
		MODE:DoEventThink(ply)
	end)

	return true
end

function MODE:DoEventThink(ply)
	local userID = ply:UserID()
	if MODE.StartedEvents[userID] and MODE.StartedEvents[userID].Think then
		MODE.StartedEvents[userID]:Think( ply )
	end
end

function MODE:StopEvent(userID)
	hook.Remove("Think", "ScareThatGuy" .. userID)
	MODE.StartedEvents[userID] = nil
end

function MODE:SubModes()
	return { "fractured" }
end
