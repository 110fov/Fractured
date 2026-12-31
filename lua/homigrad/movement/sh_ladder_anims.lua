-- Fractured: ladder climbing animation.
--
-- Uses the ladder_up clip that is already in the mounted xdre slot 042 model
-- (vuth_extendedanimations DynaBase register), so no extra content is needed.
--
-- No per-frame networking: the cycle comes from the player's height
-- (height / stride), which server and every client already agree on, so the
-- hands step with the rungs, climbing down plays the climb in reverse, and
-- standing still holds the current grip. The only networked value is the
-- facing yaw, sent once when it changes (from the server's m_vecLadderNormal).
--
-- What everybody sees of it, with the whole body: cl_ladder_pose.lua.
--
-- Test: hg_ladder_anims 0/1 (server), hg_ladder_anim_stride <units> (server),
--       hg_ladder_debug (client) prints what it sees for you.

local hg_ladder_anims = CreateConVar("hg_ladder_anims", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Play a climbing animation on ladders", 0, 1)
local hg_ladder_anim_stride = CreateConVar("hg_ladder_anim_stride", "40", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Height (units) climbed per full climb-animation cycle", 8, 200)

local min = math.min
local CLIMB_SEQ = "ladder_up"
local YAW_KEY = "hg_LadderYaw"

local function climbSequence(ply)
	local model = ply:GetModel()
	if ply._hgLadderModel ~= model then
		ply._hgLadderModel = model
		local seq = ply:LookupSequence(CLIMB_SEQ)
		ply._hgLadderSeq = (seq and seq >= 0) and seq or false
	end
	return ply._hgLadderSeq
end

-- DynaBase can rebuild the include list after a live reload
hook.Add("PostMountAnimation", "hg_LadderAnimClearCache", function()
	for _, ply in player.Iterator() do ply._hgLadderModel = nil end
end)

local function isClimbing(ply)
	if not hg_ladder_anims:GetBool() then return false end
	if ply:GetMoveType() ~= MOVETYPE_LADDER or not ply:Alive() then return false end
	if ply:InVehicle() or IsValid(ply.FakeRagdoll) then return false end
	if ply:GetNWString("hg_CustomAnim", "") ~= "" or ply:GetNW2Var("forcedSequence") then return false end
	return true
end
hg.LadderClimbing = isClimbing

hook.Add("CalcMainActivity", "hg_LadderClimb", function(ply)
	if not isClimbing(ply) then return end
	-- (the clip comes with an animation pack. Without it they stand, and the climbing is all
	-- in cl_ladder_pose.lua)
	if not climbSequence(ply) then return ACT_MP_STAND_IDLE, -1 end
	local stride = hg_ladder_anim_stride:GetFloat()
	-- (the whole body is put on top of it: cl_ladder_pose.lua)
	ply:SetCycle(CLIENT and hg.LadderPosed and hg.LadderPosed(ply) and 0.25 or (ply:GetPos().z / stride) % 1)
	return ACT_INVALID, ply._hgLadderSeq
end)

-- a little slower than it was; with the sprint key as fast as before
local hg_ladder_calm = CreateConVar("hg_ladder_calm", "0.72", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "How fast ladders are climbed without the sprint key, as a part of hg_movement_ladderclimbspeed", 0.2, 1)
hook.Add("SetupMove", "hg_LadderPace", function(ply, mv)
	if ply:GetMoveType() ~= MOVETYPE_LADDER then return end
	local full = GetConVar("hg_movement_ladderclimbspeed")
	local want = math.floor((full and full:GetInt() or 100) * (mv:KeyDown(IN_SPEED) and 1 or hg_ladder_calm:GetFloat()))
	if ply._hgLadderPace == want then return end
	ply._hgLadderPace = want
	ply:SetLadderClimbSpeed(want)
end)

hook.Add("UpdateAnimation", "hg_LadderClimb", function(ply)
	if not isClimbing(ply) then return end
	-- the cycle is set from height above; stop the engine advancing it.
	-- Returning true skips GM:UpdateAnimation, so run its ear/mouth parts.
	ply:SetPlaybackRate(0)
	if CLIENT then
		local yaw = ply:GetNW2Float(YAW_KEY, 1000)
		if yaw < 999 then ply:SetRenderAngles(Angle(0, yaw, 0)) end
		GAMEMODE:GrabEarAnimation(ply)
		GAMEMODE:MouthMoveAnimation(ply)
	end
	return true
end)

if SERVER then
	-- the ones of Half-Life 2 (func_useableladder) are only a line in the air and say nothing
	-- about which way they face: towards the nearest wall there is
	local look = { mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4), mask = MASK_PLAYERSOLID }
	local function Useable(ply)
		if ply._hgLadderSeen then return ply._hgLadderSeen end
		ply._hgLadderSeen = vector_origin
		local at = ply:GetPos()
		for _, ent in ipairs(ents.FindByClass("func_useableladder")) do
			local p0, p1 = ent:GetInternalVariable("point0"), ent:GetInternalVariable("point1")
			if isvector(p0) and isvector(p1) then
				local far = min((util.DistanceToLine(p0, p1, at)), (util.DistanceToLine(ent:GetPos() + p0, ent:GetPos() + p1, at)))
				if far < 40 then
					local best = 1
					look.start, look.filter = at + Vector(0, 0, 40), ply
					for i = 0, 15 do
						local dir = Angle(0, i * 22.5, 0):Forward()
						look.endpos = look.start + dir * 48
						local tr = util.TraceHull(look)
						if tr.Hit and not tr.StartSolid and tr.Fraction < best - 0.01 and tr.HitNormal:Length2DSqr() > 0.25 then
							best, ply._hgLadderSeen = tr.Fraction, tr.HitNormal
						end
					end
					break
				end
			end
		end
		return ply._hgLadderSeen
	end

	-- face the ladder: yaw into the ladder surface, networked only on change
	hook.Add("FinishMove", "hg_LadderYaw", function(ply)
		if ply:GetMoveType() ~= MOVETYPE_LADDER then
			ply._hgLadderSeen = nil
			if ply._hgLadderYaw then
				ply._hgLadderYaw = nil
				ply:SetNW2Float(YAW_KEY, 1000)
			end
			return
		end
		local n = Useable(ply)
		if n:IsZero() then n = ply:GetInternalVariable("m_vecLadderNormal") end
		if not n or n:Length2DSqr() < 0.25 then return end -- no usable normal: keep eye yaw
		local yaw = math.NormalizeAngle((-n):Angle().y)
		if ply._hgLadderYaw and math.abs(math.AngleDifference(yaw, ply._hgLadderYaw)) < 2 then return end
		ply._hgLadderYaw = yaw
		ply:SetNW2Float(YAW_KEY, yaw)
	end)
end

if CLIENT then
	concommand.Add("hg_ladder_debug", function()
		local ply = LocalPlayer()
		if not IsValid(ply) then return end
		print(string.format("[Ladder] enabled=%s movetype=%d seq=%s climbing=%s yaw=%.1f cycle=%.2f current=%s",
			tostring(hg_ladder_anims:GetBool()), ply:GetMoveType(), tostring(climbSequence(ply)),
			tostring(isClimbing(ply)), ply:GetNW2Float(YAW_KEY, 1000), ply:GetCycle(),
			tostring(ply:GetSequenceName(ply:GetSequence()))))
	end)
end
