
local MODE = MODE

MODE.base = "hmcd"

MODE.PrintName = "Homicide2"
MODE.name = "fear"
MODE.Events = MODE.Events or {}
MODE.StartedEvents = MODE.StartedEvents or {}

function MODE:CreateTimer(name, delay, repetitions, func)
	self.saved.Timers = self.saved.Timers or {}

	if timer.Exists(name) then
		--print("Fear: Attempted to create an already existing timer: " .. name)
		return
	end

	timer.Create(name, delay, repetitions, func)

	self.saved.Timers[name] = true
end

function MODE:AddEvent(tEvent)
	MODE.Events[tEvent.Name] = tEvent
end

function MODE:StartEvent(name, ply)
	if not IsValid(ply) then return false end

	local userID = ply:UserID()
	local event = MODE.Events[name]
	if not event then return false end

	if MODE.StartedEvents[userID] != nil and MODE.StartedEvents[userID].IsActive and MODE.StartedEvents[userID]:IsActive(ply) then return false end
	
	MODE.StartedEvents[userID] = table.Copy(event)

	if not MODE.StartedEvents[userID]:StartScare(ply) then
		MODE.StartedEvents[userID] = nil
		return false
	end

	hook.Add("Think","ScareThatGuy"..userID,function()
		if not IsValid(ply) or not ply:Alive() then MODE:StopEvent(userID) return end
		MODE:DoEventThink(ply)
	end)

	-- The fractured event timer uses this return value to know the sighting
	-- really started (and only then burns the player's cooldown). Returning
	-- nothing made every successful event look like a failure.
	return true
end

function MODE:DoEventThink(ply)
	local userID = ply:UserID()
	if MODE.StartedEvents[userID] and MODE.StartedEvents[userID].Think then
		MODE.StartedEvents[userID]:Think( ply )
	end
end

function MODE:StopEvent(userID)
	hook.Remove("Think","ScareThatGuy"..userID)
	MODE.StartedEvents[userID] = nil
end

function MODE:ShouldCollide(ent1, ent2)
	ent1 = ent1.ply or ent1
	if !IsValid(ent1) or !ent1:IsPlayer() then return end
	ent2 = ent2.ply or ent2
	if !IsValid(ent2) or !ent2:IsPlayer() then return end

	if ent1:GetNetVar("disappearance", nil) or ent2:GetNetVar("disappearance", nil) then
		return false
	end
end

-- function MODE:EntityEmitSound(tbl)
-- 	if CLIENT then
--     	if !lply:Alive() then return end
-- 	end

--     local ent = tbl.Entity
--     ent = ent.ply or ply

--     if !IsValid(ent) or !ent:IsPlayer() then return end
--     local bool = lply:GetNWBool("afterlife") or ent:GetNWBool("afterlife")
--     if !bool then return end

--     tbl.DSP = 59
--     tbl.SoundLevel = tbl.SoundLevel - 30
--     tbl.Volume = 0.1

--     return true
-- end