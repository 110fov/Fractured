-- What a player can tell about the door they look at (drawn by cl_frac_look_ui.lua):
-- how far it stands open, whether it is nailed or taped, and that it is locked, but
-- only once they have tried it themselves.

util.AddNetworkString("frac_door_look")

local DOORS = { prop_door_rotating = true, func_door_rotating = true }
local tried = setmetatable({}, { __mode = "k" }) -- door -> { [player] = it was locked }

hook.Add("AcceptInput", "frac_door_look", function(ent, inp, act)
	if inp ~= "Use" or not IsValid(ent) or not DOORS[ent:GetClass()] or not IsValid(act) or not act:IsPlayer() then return end
	local t = tried[ent]
	if not t then
		t = setmetatable({}, { __mode = "k" })
		tried[ent] = t
	end
	t[act] = ent:GetInternalVariable("m_bLocked") == true
end)
hook.Add("PostCleanupMap", "frac_door_look", function() table.Empty(tried) end)

-- 0 shut, 1 opening, 2 open, 3 closing, 4 stands ajar
local TOGGLE = { [0] = 2, [1] = 0, [2] = 1, [3] = 3 }
local function State(ent)
	local s = ent:GetInternalVariable("m_eDoorState")
	if isnumber(s) then return math.Clamp(s, 0, 4) end
	return TOGGLE[ent:GetInternalVariable("m_toggle_state")] or 0
end

-- { weld, how many } per bone (weapon_hammer.lua, weapon_ducttape.lua)
local function Count(list)
	local n = 0
	if istable(list) then
		for _, e in pairs(list) do n = n + (istable(e) and tonumber(e[2]) or 1) end
	end
	return math.Clamp(math.floor(n), 0, 31)
end

net.Receive("frac_door_look", function(_, ply)
	local ent = net.ReadEntity()
	local now = CurTime()
	if (ply.fracDoorNext or 0) > now then return end
	ply.fracDoorNext = now + 0.08
	if not ply:Alive() or not IsValid(ent) or not DOORS[ent:GetClass()] then return end
	if ent:NearestPoint(ply:EyePos()):DistToSqr(ply:EyePos()) > 200 * 200 then return end
	local shut = ent:GetInternalVariable("m_angRotationClosed") or ent:GetInternalVariable("m_vecAngle1")
	net.Start("frac_door_look")
		net.WriteEntity(ent)
		net.WriteUInt(State(ent), 3)
		net.WriteUInt(Count(ent.Nails), 5)
		net.WriteUInt(Count(ent.DuctTape), 5)
		net.WriteBool(tried[ent] ~= nil and tried[ent][ply] == true)
		net.WriteFloat(shut and shut.y or ent:GetAngles().y)
	net.Send(ply)
end)