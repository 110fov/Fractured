--

util.AddNetworkString("DynamicAnims_SendGesture")

local PLAYER = FindMetaTable("Player")
local playing = {} -- who is in one of these animations right now
function PLAYER:PlayCustomAnims(anim, autoStop, speed, needForceLook, autostopAdjust, tSvCallbacks)
	self:SetNWString("hg_CustomAnim", anim)
	self:SetNWFloat("hg_CustomAnimDelay", speed or select(2, self:LookupSequence(anim)))
	self:SetNWFloat("hg_CustomAnimStartTime", CurTime())
	self:SetNWBool("hg_NeedAutoStop", autoStop)
	self:SetNWFloat("hg_AutoStopAdjust", autostopAdjust or 0)
	self:SetCycle(0)
	self:DoAnimationEvent(0)

	self.CustomAnimCallbacks = tSvCallbacks or nil
	self.hgCustomAnimAt = -1
	playing[self] = anim ~= "" and true or nil

    if needForceLook then
        local ang = self:EyeAngles()
        ang[1] = 0
        self:SetVelocity(ang:Forward() * 15)
    end

	return select(2, self:LookupSequence(anim))
end

hook.Add("PlayerDeath", "StopWhenDieCustomAnim", function(ply)
	ply:PlayCustomAnims("")
end)

hook.Add("CalcMainActivity", "CustomAnim_Activity", function(ply, vel)
	local str = ply:GetNWString("hg_CustomAnim", "")
	if str == "" then return end
	local num = ply:GetNWFloat("hg_CustomAnimDelay")
	local st = ply:GetNWFloat("hg_CustomAnimStartTime")

	ply:SetCycle((CurTime() - st) / num)
	return -1, ply:LookupSequence(str)
end)

-- What happens in the middle of an animation (the hit of a kick) and the end of it. Not in
-- CalcMainActivity: any other animation that answers first (running) took the hit away, and it
-- only came when a tick fell into the right hundredth, which a busy server often skips.
-- Here everything the time has gone past happens, once each and in order.
local function Step(ply)
	local num = ply:GetNWFloat("hg_CustomAnimDelay")
	local st = ply:GetNWFloat("hg_CustomAnimStartTime")
	local now = CurTime()
	local calls = ply.CustomAnimCallbacks
	if calls and num > 0 then
		local from, to = ply.hgCustomAnimAt or -1, (now - st) / num
		ply.hgCustomAnimAt = to
		for at, fn in SortedPairs(calls) do
			if at > from and at <= to then
				fn(ply)
				-- (it was stopped, or something else began)
				if ply.CustomAnimCallbacks ~= calls then return end
			end
		end
	end
	if ply:GetNWBool("hg_NeedAutoStop", false) and st + (num - ply:GetNWFloat("hg_AutoStopAdjust", 0)) < now then ply:PlayCustomAnims("") end
end

hook.Add("Tick", "CustomAnim_Callbacks", function()
	for ply in pairs(playing) do
		if not IsValid(ply) then
			playing[ply] = nil
		else
			local ok, err = pcall(Step, ply)
			if not ok then ErrorNoHalt("[custom anim] ", err, "\n") end
		end
	end
end)

-- PlayAnimAsGesture
-- https://gmodwiki.com/Player:AddVCDSequenceToGestureSlot
-- https://gmodwiki.com/Entity:SetLayerBlendIn
function PLAYER:PlayCustomAnimAsGesture(anim, weight, anim_time, start_time, autokill)
	local AnimID, AnimDuration = self:LookupSequence(anim)
	anim_time = anim_time or AnimDuration

	if !AnimID then ErrorNoHalt("[Dynamic Anim] No sequence!\n") return end

	self:AnimResetGestureSlot(GESTURE_SLOT_CUSTOM)
	self:AddVCDSequenceToGestureSlot(GESTURE_SLOT_CUSTOM, AnimID, start_time or 0, autokill)
	self:AnimSetGestureWeight(GESTURE_SLOT_CUSTOM, weight or 1)

	net.Start("DynamicAnims_SendGesture")
		net.WriteEntity(self)
		net.WriteInt(AnimID, 16)
		net.WriteFloat(weight or 1)
		net.WriteFloat(CurTime())
		net.WriteFloat(start_time or 0)
		net.WriteFloat(anim_time)
		net.WriteFloat(AnimDuration)
		net.WriteBool(autokill or false)
	net.SendPVS(self:GetPos())
end