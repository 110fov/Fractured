-- Two players standing in one another (somebody got up or spawned there) let each other
-- through until they are apart: ActivateNoCollision (sh_utility.lua) sees to the end of it.
--
-- The workshop addon "AntiPlayerStuck" does this as well, but it only gives a player their
-- collision back once they move: whoever stood still, bots above all, stayed a ghost that you
-- walk through and cannot hit. Its check is taken out while this one runs.
-- hg_unstick 0: leave it all to other addons.
local cvOn = CreateConVar("hg_unstick", "1", FCVAR_ARCHIVE, "Let players who stand in one another walk apart", 0, 1)

local function Out(ply)
	return not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() or ply:GetMoveType() ~= MOVETYPE_WALK
end

timer.Create("hg_unstick", 0.5, 0, function()
	if not cvOn:GetBool() then return end
	hook.Remove("SetupMove", "APSO:Move")

	local all = player.GetAll()
	for i = 1, #all do
		local a = all[i]
		if Out(a) then continue end
		-- left behind by it before it was taken out (cloaked admins are meant to be so)
		if a:GetCollisionGroup() == COLLISION_GROUP_DEBRIS and not a.cloak then a:SetCollisionGroup(COLLISION_GROUP_PLAYER) end
		local pa = a:GetPos()
		for j = i + 1, #all do
			local b = all[j]
			if Out(b) then continue end
			local d = b:GetPos() - pa
			if math.abs(d.x) > 24 or math.abs(d.y) > 24 or math.abs(d.z) > 60 then continue end
			-- one of them is enough
			local ga, gb = a:GetCollisionGroup(), b:GetCollisionGroup()
			if ga == COLLISION_GROUP_PASSABLE_DOOR or gb == COLLISION_GROUP_PASSABLE_DOOR then continue end
			local t = util.TraceHull({ start = pa, endpos = pa, mins = a:OBBMins() + Vector(1, 1, 1), maxs = a:OBBMaxs() - Vector(1, 1, 1), filter = function(e) return e == b end, mask = MASK_PLAYERSOLID, ignoreworld = true })
			if t.Hit or t.StartSolid then ActivateNoCollision(a, 0) end
		end
	end
end)