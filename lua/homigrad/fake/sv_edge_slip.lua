-- One foot over an edge. Whoever stands or walks with half of themselves over nothing
-- does not hang there: the foot finds no floor and they stumble off that way.
--   hg_edge_slip 0/1
-- (needs stumbling_enabled 1; without it they are left alone)

hg = hg or {}
local cvOn = CreateConVar("hg_edge_slip", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "People with one foot over an edge lose their footing", 0, 1)
local cvStumble

local HALF = 5.5     -- from the middle to a foot
local DEEP = 40      -- a step down of less than this is no edge
local WAIT = 0.32    -- this long over it
local tr, res = { mask = MASK_PLAYERSOLID, mins = Vector(-1.5, -1.5, 0), maxs = Vector(1.5, 1.5, 2) }, {}
tr.output = res

local function Air(ply, at)
	tr.start = at + Vector(0, 0, 6)
	tr.endpos = at - Vector(0, 0, DEEP)
	tr.filter = ply
	util.TraceHull(tr)
	return not res.Hit
end

-- which way there is nothing under them, nil = both feet stand. The feet are to the left
-- and right of the middle, and a stride apart in the direction they walk.
local function Over(ply)
	local at = ply:GetPos()
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local r, f = yaw:Right(), yaw:Forward()
	local L, R = Air(ply, at - r * HALF), Air(ply, at + r * HALF)
	if L ~= R then return L and -r or r end
	-- facing the drop, or with the back to it: the middle already hangs over
	if Air(ply, at) then
		for _, d in ipairs({ f, -f, r, -r }) do
			if Air(ply, at + d * HALF) and not Air(ply, at - d * (HALF + 5)) then return d end
		end
	end
end

local function Can(ply, now)
	if not ply:Alive() or IsValid(ply.FakeRagdoll) or not ply:OnGround() or ply:InVehicle() or ply:GetMoveType() ~= MOVETYPE_WALK then return end
	if ply:Crouching() or ply:WaterLevel() > 0 or ply:IsFrozen() or IsValid(ply:GetGroundEntity()) and ply:GetGroundEntity():IsPlayer() then return end
	if (ply.MH_HoldUntil or 0) > now or (ply.hg_no_fake_until or 0) > now or ply:GetNWFloat("InGetup", 0) > now then return end
	local org = ply.organism
	return org and not org.otrub and org.canmove ~= false
end

-- a few times a second is plenty: twelve small traces at most for each
timer.Create("hg_edge_slip", 0.08, 0, function()
	cvStumble = cvStumble or GetConVar("stumbling_enabled")
	if not cvOn:GetBool() or not cvStumble or not cvStumble:GetBool() or not hg.RagdollStumble then return end
	local now = CurTime()
	for _, ply in player.Iterator() do
		local dir = Can(ply, now) and Over(ply)
		if not dir then ply.hgEdgeAt = nil continue end
		-- sneaking along a ledge (walk key) is careful enough
		if ply:KeyDown(IN_WALK) and ply:GetVelocity():Length2D() < 90 then ply.hgEdgeAt = nil continue end
		ply.hgEdgeAt = ply.hgEdgeAt or now
		if now - ply.hgEdgeAt < WAIT then continue end
		ply.hgEdgeAt = nil
		if hook.Run("HG_EdgeSlip", ply, dir) == false then continue end
		local vel = ply:GetVelocity()
		hg.Fake(ply)
		local rag = ply.FakeRagdoll
		if not IsValid(rag) then continue end
		-- (before the stumble that every fall starts by itself a tick later)
		hg.RagdollStumble(ply, rag, dir + vel * 0.004, 70 + math.min(vel:Length2D() * 0.3, 40), true)
	end
end)