-- Stairs, slopes and uneven ground under a drawn player: the feet stand on the steps that are really
-- there and are lifted over the edges, and the rest of the body works for it. The hips sink when a leg
-- takes the weight and come up as it pushes, the chest gives way a moment after them; they bend at the
-- hips and sit back, the back gets rounder towards the shoulders and the head stays level; the weight goes
-- over the foot that stands, the other hip comes up with its leg, the shoulders turn with the arms.
--
-- This is the "Stairs & Slope IK" addon from the workshop (3863576915) made part of Fractured: it is not
-- hung on BuildBonePositions but called as hg.StairsBody from hg.WholeBody (cl_move_pose.lua), after the
-- walk and before everything that is bent on top of it and before the hands go on what they hold.
-- hg_stairs_pose 0/1

hg = hg or {}
local IK = {}
hg.StairsIK = IK
IK.Config = { lift = 1, lean = 1, bounce = 1, hunch = 1, look = 1, arms = 1, maxdrop = 36, distance = 2000 }
local cvOn = CreateClientConVar("hg_stairs_pose", "1", true, false, "Feet on the real steps, and the whole body working on stairs and slopes", 0, 1)

-- both hands on something: the arms stay where it needs them
function IK.Armed(ply)
	if ply.fracItem or ply.hgPut then return true end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) then return false end
	if wep:GetClass() ~= "weapon_hands_sh" then return true end
	return wep.GetFists and wep:GetFists() or wep.GetCarrying and IsValid(wep:GetCarrying()) or false
end

-- what has the legs to itself
function IK.Free(ply)
	return not IsValid(ply:GetNWEntity("FakeRagdoll")) and not ply.hgLadder and not ply.hgVaultPose and not ply.hgKneel
		and ply:GetNWString("hg_CustomAnim", "") == "" and ply:GetNWFloat("InLegKick", 0) <= CurTime()
		and not (ply.IsPlayingTaunt and ply:IsPlayingTaunt())
end

-- the addon itself, if somebody still has it: one of them is enough
hook.Add("StairsIK_ShouldApply", "hg_stairs_pose", function() return false end)
do -- cl_math
--[[
	Small vector / quaternion helpers that work on plain numbers.

	The solver runs for every visible player every frame, so it avoids creating Vector and
	Angle objects. A rotation is always four numbers: x, y, z, w.
]]

local M = {}
IK.Math = M

local sqrt, sin, cos, exp = math.sqrt, math.sin, math.cos, math.exp

function M.Smoothstep( lo, hi, x )
	x = ( x - lo ) / ( hi - lo )
	if ( x <= 0 ) then return 0 end
	if ( x >= 1 ) then return 1 end
	return x * x * ( 3 - 2 * x )
end

-- How far to move towards a target this frame so the result doesn't depend on framerate.
function M.Damp( dt, tau )
	return 1 - exp( -dt / tau )
end

-- Moves a value towards a target like a spring without overshoot. Unlike Damp the speed is
-- smooth as well, so nothing starts moving with a jerk. Returns the new value and speed.
function M.Spring( value, speed, target, dt, time )
	local omega = 2 / time
	local x = omega * dt
	local fade = 1 / ( 1 + x + 0.48 * x * x + 0.235 * x * x * x )
	local change = value - target
	local temp = ( speed + omega * change ) * dt
	return target + ( change + temp ) * fade, ( speed - omega * temp ) * fade
end

function M.Normalize( x, y, z )
	local len = sqrt( x * x + y * y + z * z )
	if ( len < 1e-6 ) then return 0, 0, 0, 0 end
	return x / len, y / len, z / len, len
end

function M.Cross( ax, ay, az, bx, by, bz )
	return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
end

-- Applies b first, then a.
function M.QuatMul( ax, ay, az, aw, bx, by, bz, bw )
	return aw * bx + ax * bw + ay * bz - az * by,
		aw * by - ax * bz + ay * bw + az * bx,
		aw * bz + ax * by - ay * bx + az * bw,
		aw * bw - ax * bx - ay * by - az * bz
end

function M.QuatRotate( qx, qy, qz, qw, x, y, z )
	local tx, ty, tz = 2 * ( qy * z - qz * y ), 2 * ( qz * x - qx * z ), 2 * ( qx * y - qy * x )
	return x + qw * tx + qy * tz - qz * ty,
		y + qw * ty + qz * tx - qx * tz,
		z + qw * tz + qx * ty - qy * tx
end

function M.QuatAxis( ax, ay, az, radians )
	local s = sin( radians * 0.5 )
	return ax * s, ay * s, az * s, cos( radians * 0.5 )
end

-- Rotation from a vector that points along the axis and is as long as the angle. Small rotations
-- in different directions can be combined by adding up their vectors.
function M.QuatVector( x, y, z )
	local angle = sqrt( x * x + y * y + z * z )
	if ( angle < 1e-6 ) then return 0, 0, 0, 1 end
	local s = sin( angle * 0.5 ) / angle
	return x * s, y * s, z * s, cos( angle * 0.5 )
end

-- Shortest rotation that turns unit vector a into unit vector b.
function M.QuatBetween( ax, ay, az, bx, by, bz )
	local w = 1 + ax * bx + ay * by + az * bz
	if ( w < 1e-4 ) then
		-- Opposite directions: any perpendicular axis will do.
		if ( ax * ax < 0.8 ) then
			local x, y, z = M.Normalize( 0, -az, ay )
			return x, y, z, 0
		end
		local x, y, z = M.Normalize( az, 0, -ax )
		return x, y, z, 0
	end
	local x, y, z = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
	local inv = 1 / sqrt( x * x + y * y + z * z + w * w )
	return x * inv, y * inv, z * inv, w * inv
end

function M.QuatLerp( ax, ay, az, aw, bx, by, bz, bw, t )
	if ( ax * bx + ay * by + az * bz + aw * bw < 0 ) then bx, by, bz, bw = -bx, -by, -bz, -bw end
	local x, y, z, w = ax + ( bx - ax ) * t, ay + ( by - ay ) * t, az + ( bz - az ) * t, aw + ( bw - aw ) * t
	local inv = 1 / sqrt( x * x + y * y + z * z + w * w )
	return x * inv, y * inv, z * inv, w * inv
end

--[[
	Rotation that turns direction u into U while also turning the axis n into N.
	Used for limbs: u is the bone direction, n the axis the joint hinges around. N must be
	perpendicular to U. This keeps the twist of the limb intact.
]]
function M.QuatAlign( ux, uy, uz, nx, ny, nz, Ux, Uy, Uz, Nx, Ny, Nz )
	local ax, ay, az, aw = M.QuatBetween( ux, uy, uz, Ux, Uy, Uz )

	local d = nx * ux + ny * uy + nz * uz
	nx, ny, nz = M.Normalize( nx - ux * d, ny - uy * d, nz - uz * d )
	nx, ny, nz = M.QuatRotate( ax, ay, az, aw, nx, ny, nz )

	local bx, by, bz, bw = M.QuatBetween( nx, ny, nz, Nx, Ny, Nz )
	return M.QuatMul( bx, by, bz, bw, ax, ay, az, aw )
end

-- Fills a VMatrix that rotates by q around the point p and then moves p to P.
function M.SetPivotTransform( matrix, qx, qy, qz, qw, px, py, pz, Px, Py, Pz )
	local xx, yy, zz = qx * qx, qy * qy, qz * qz
	local xy, xz, yz = qx * qy, qx * qz, qy * qz
	local wx, wy, wz = qw * qx, qw * qy, qw * qz

	local a, b, c = 1 - 2 * ( yy + zz ), 2 * ( xy - wz ), 2 * ( xz + wy )
	local d, e, f = 2 * ( xy + wz ), 1 - 2 * ( xx + zz ), 2 * ( yz - wx )
	local g, h, i = 2 * ( xz - wy ), 2 * ( yz + wx ), 1 - 2 * ( xx + yy )

	matrix:SetUnpacked(
		a, b, c, Px - ( a * px + b * py + c * pz ),
		d, e, f, Py - ( d * px + e * py + f * pz ),
		g, h, i, Pz - ( g * px + h * py + i * pz ),
		0, 0, 0, 1
	)
end

end

do -- cl_rig
--[[
	Works out what every bone of a model does.

	Bones are sorted into groups that move as one rigid piece, for example "left calf and
	everything attached to it". The solver then only has to produce one transform per group.
	This is done once per model.
]]

local PREFIX = "ValveBiped.Bip01_"
local BONE_ALWAYS_PROCEDURAL = 4

local GROUP = {
	PELVIS = 1, SPINE = 2, SPINE1 = 3, SPINE2 = 4, SPINE4 = 5, NECK = 6, HEAD = 7,
	CLAVICLE_L = 8, CLAVICLE_R = 9, ARM_L = 10, ARM_R = 11,
	THIGH_L = 12, CALF_L = 13, FOOT_L = 14,
	THIGH_R = 15, CALF_R = 16, FOOT_R = 17,
	-- Bones sitting right on a joint that turn half as far as the joint does (see below).
	HIP_L = 18, KNEE_L = 19, ANKLE_L = 20,
	HIP_R = 21, KNEE_R = 22, ANKLE_R = 23
}
IK.Group = GROUP
IK.GroupCount = 23

local boneNames = {
	[ GROUP.PELVIS ] = "Pelvis",
	[ GROUP.SPINE ] = "Spine", [ GROUP.SPINE1 ] = "Spine1", [ GROUP.SPINE2 ] = "Spine2", [ GROUP.SPINE4 ] = "Spine4",
	[ GROUP.NECK ] = "Neck1", [ GROUP.HEAD ] = "Head1",
	[ GROUP.CLAVICLE_L ] = "L_Clavicle", [ GROUP.CLAVICLE_R ] = "R_Clavicle",
	[ GROUP.ARM_L ] = "L_UpperArm", [ GROUP.ARM_R ] = "R_UpperArm",
	[ GROUP.THIGH_L ] = "L_Thigh", [ GROUP.CALF_L ] = "L_Calf", [ GROUP.FOOT_L ] = "L_Foot",
	[ GROUP.THIGH_R ] = "R_Thigh", [ GROUP.CALF_R ] = "R_Calf", [ GROUP.FOOT_R ] = "R_Foot"
}

local required = {
	GROUP.PELVIS,
	GROUP.THIGH_L, GROUP.CALF_L, GROUP.FOOT_L,
	GROUP.THIGH_R, GROUP.CALF_R, GROUP.FOOT_R
}

-- { the two groups that meet at a joint, group for helper bones }
local joints = {
	{ GROUP.PELVIS, GROUP.THIGH_L, GROUP.HIP_L },
	{ GROUP.THIGH_L, GROUP.CALF_L, GROUP.KNEE_L },
	{ GROUP.CALF_L, GROUP.FOOT_L, GROUP.ANKLE_L },
	{ GROUP.PELVIS, GROUP.THIGH_R, GROUP.HIP_R },
	{ GROUP.THIGH_R, GROUP.CALF_R, GROUP.KNEE_R },
	{ GROUP.CALF_R, GROUP.FOOT_R, GROUP.ANKLE_R }
}

-- Bones the solver keeps an eye on. They come first in the list of bones, in this order.
local marks = { GROUP.PELVIS, GROUP.THIGH_L, GROUP.CALF_L, GROUP.FOOT_L, GROUP.CALF_R, GROUP.FOOT_R }
IK.MarkCount = #marks

local function lookup( ent, name )
	local bone = ent:LookupBone( PREFIX .. name )
	if ( bone and bone >= 0 ) then return bone end
end

local function build( ent, model, boneCount )
	local rig = { model = model, boneCount = boneCount, bone = {}, bones = {}, groups = {}, helpers = {} }

	local owner = {} -- bone index -> group, for the bones that lead a group
	for group, name in pairs( boneNames ) do
		local bone = lookup( ent, name )
		if ( bone ) then
			rig.bone[ group ] = bone
			owner[ bone ] = group
		end
	end

	for _, group in ipairs( required ) do
		if ( not rig.bone[ group ] ) then return false end
	end

	-- Where the bones are in the model file, relative to their parent. The current pose is no
	-- good for this, because it can be incomplete.
	local rest = {}
	local info = util.GetModelInfo( model )
	for _, bone in ipairs( info and info.Bones or {} ) do
		rest[ bone.Name ] = bone.Position
	end

	-- Position of the ankles relative to the calves: a guess until they have been seen.
	rig.ankle = {}
	for side, group in ipairs( { GROUP.FOOT_L, GROUP.FOOT_R } ) do
		local position = rest[ ent:GetBoneName( rig.bone[ group ] ) ]
		if ( position ) then rig.ankle[ side ] = { position.x, position.y, position.z } end
	end

	--[[
		Playermodels often have helper bones on the knees and hips ($proceduralbones) that
		turn half as far as the joint, to keep the mesh from collapsing. The engine places
		them before we get to bend the leg, so they need to be given the half turn as well.
		Anything parented to them, like the roots of a skirt, has to follow.
	]]
	for _, joint in ipairs( joints ) do
		local upper, lower, helperGroup = rig.bone[ joint[ 1 ] ], rig.bone[ joint[ 2 ] ], joint[ 3 ]
		local jointPos = rest[ ent:GetBoneName( lower ) ]

		if ( jointPos ) then
			local reach = math.max( jointPos:Length() * 0.15, 1 )

			for i = 0, boneCount - 1 do
				local parent = ent:GetBoneParent( i )
				if ( not owner[ i ] and ( parent == upper or parent == lower ) and ent:BoneHasFlag( i, BONE_ALWAYS_PROCEDURAL ) ) then
					local position = rest[ ent:GetBoneName( i ) ]
					if ( position and position:Distance( parent == upper and jointPos or vector_origin ) < reach ) then
						owner[ i ] = helperGroup
						rig.helpers[ helperGroup ] = true
					end
				end
			end
		end
	end

	-- Bones above the pelvis (some rigs have an extra root) must stay where they are.
	local above = {}
	local bone = ent:GetBoneParent( rig.bone[ GROUP.PELVIS ] )
	while ( bone and bone >= 0 and not above[ bone ] ) do
		above[ bone ] = true
		bone = ent:GetBoneParent( bone )
	end

	local listed = {}
	for i, group in ipairs( marks ) do
		rig.bones[ i ], rig.groups[ i ] = rig.bone[ group ], group
		listed[ rig.bone[ group ] ] = true
	end

	for i = 0, boneCount - 1 do
		-- Writing to an invalid bone is an error that Lua can't catch.
		if ( not listed[ i ] and not above[ i ] and ent:GetBoneName( i ) ~= "__INVALIDBONE__" ) then
			local current, steps = i, 0
			while ( current and current >= 0 and not owner[ current ] and steps < 256 ) do
				current = ent:GetBoneParent( current )
				steps = steps + 1
			end

			local index = #rig.bones + 1
			rig.bones[ index ] = i
			rig.groups[ index ] = current and owner[ current ] or GROUP.PELVIS
		end
	end

	-- Which group each part of the upper body hangs from. Not every rig has every spine bone.
	rig.parent = {}
	for group = GROUP.SPINE, GROUP.ARM_R do
		local start = rig.bone[ group ]
		if ( start ) then
			local current, steps = ent:GetBoneParent( start ), 0
			while ( current and current >= 0 and not owner[ current ] and steps < 256 ) do
				current = ent:GetBoneParent( current )
				steps = steps + 1
			end
			rig.parent[ group ] = current and owner[ current ] or GROUP.PELVIS
		end
	end

	return rig
end

local rigs = {}

-- Returns the rig of an entity, or false if its skeleton isn't supported.
function IK.GetRig( ent, boneCount )
	local model = ent:GetModel()
	if ( not model ) then return false end

	local rig = rigs[ model ]
	if ( rig == nil or ( rig and rig.boneCount ~= boneCount ) ) then
		rig = build( ent, model, boneCount )
		rigs[ model ] = rig
	end
	return rig
end

end

do -- cl_terrain
--[[
	Works out what kind of ground a player is on.

	Two lines of probes run along the direction of movement, one under each foot. From those we get:
	  - the slope of the ground as a smooth ramp, which the body follows
	  - whether that ramp is made of steps or is a real slope
	  - the height of the step edges a swinging foot has to clear
]]

local M = IK.Math

local floor, ceil, abs, max, min, sqrt = math.floor, math.ceil, math.abs, math.max, math.min, math.sqrt

-- Distances for a normal sized playermodel, they get scaled with leg length.
local SPACING = 8		-- distance between two probes
local REACH = 36		-- how far the probes go ahead and behind
local LANE_OFFSET = 5	-- distance of each line from the middle of the body
local RING = 32			-- size of the probe cache, has to be more than 2 * REACH / SPACING

-- These depend on the player's box, which is the same for every model.
local CLIMB = 2			-- added to the step size of the player
local DROP = 8			-- same, a bigger drop than this between two probes is a ledge
local FLOAT = 40		-- how far the box can be above the ground below its middle

--[[
	MASK_SOLID leaves out player clips on purpose. Mappers often put an invisible ramp over
	stairs so players glide up smoothly. The feet should land on the steps you can see.
]]
local traceStart, traceEnd, traceResult = Vector(), Vector(), {}
local traceData = {
	start = traceStart,
	endpos = traceEnd,
	filter = { "player" },
	mask = MASK_SOLID,
	collisiongroup = COLLISION_GROUP_PLAYER_MOVEMENT,
	output = traceResult
}

-- Characters and corpses are no stairs.
local function isCreature( ent )
	return ent:IsNPC() or ent:IsNextBot() or ent:IsRagdoll() or ent:GetClass() == "prop_ragdoll"
end

--[[
	Looks for ground straight down. Returns its height, the surface normal and the entity if
	it isn't the world. Returns nil if there is nothing, plus true if the probe began inside
	something solid.
]]
local function probe( x, y, top, bottom )
	traceStart:SetUnpacked( x, y, top )
	traceEnd:SetUnpacked( x, y, bottom )
	util.TraceLine( traceData )

	if ( traceResult.StartSolid ) then return nil, true end
	if ( not traceResult.Hit ) then return nil, false end

	local ent
	if ( traceResult.HitNonWorld ) then
		ent = traceResult.Entity
		if ( isCreature( ent ) ) then return nil, false end
	end

	local nx, ny, nz = traceResult.HitNormal:Unpack()
	return top + ( bottom - top ) * traceResult.Fraction, nx, ny, nz, ent
end
IK.Probe = probe

-- Distance to whatever is in the way, or nil. climb is the slope of the ground in that direction.
function IK.ProbeForward( x, y, z, dirX, dirY, climb, length )
	traceStart:SetUnpacked( x, y, z )
	traceEnd:SetUnpacked( x + dirX * length, y + dirY * length, z + climb * length )
	util.TraceLine( traceData )

	if ( traceResult.StartSolid or not traceResult.Hit ) then return end
	if ( traceResult.HitNonWorld and isCreature( traceResult.Entity ) ) then return end
	return length * traceResult.Fraction
end

function IK.NewTerrain()
	local function lane()
		return { key = {}, z = {}, slope = {}, ok = {}, ent = {}, base = 0, grade = 0, weight = 0 }
	end

	return {
		left = lane(), right = lane(),
		axisX = 1, axisY = 0,				-- direction the lines run in
		anchorX = 0, anchorY = 0,			-- the probes are fixed in the world relative to this
		anchorAxisX = 0, anchorAxisY = 0,
		anchorPos = 0, pos = 0, cursor = 0,

		z = 0,								-- height of the ramp below the middle of the body
		gradX = 0, gradY = 0,				-- its slope, as rise per unit in world x and y
		grade = 0,							-- steepness in any direction
		climb = 0,							-- slope in the direction of movement: + is up, - is down
		stairs = 0,							-- 0 = smooth slope, 1 = steps
		rise = 0,							-- average height of the steps
		active = 0,							-- 0 on level ground, 1 on anything the legs have to adapt to
		type = "flat", direction = "level"
	}
end

-- Reads or refreshes the probes of one line and fits a straight ramp through them.
local function sampleLane( st, terrain, lane, side, forget )
	local unit = st.unit
	local spacing, reach = SPACING * unit, REACH * unit
	local climb, drop = st.stepSize + CLIMB, st.stepSize + DROP
	local axisX, axisY = terrain.anchorAxisX, terrain.anchorAxisY
	local pos = terrain.pos

	local offset = LANE_OFFSET * unit * side
	local baseX, baseY = terrain.anchorX - axisY * offset, terrain.anchorY + axisX * offset
	local keys, heights, slopes, oks, entities = lane.key, lane.z, lane.slope, lane.ok, lane.ent

	local first, last = ceil( ( pos - reach ) / spacing ), floor( ( pos + reach ) / spacing )
	local middle = floor( pos / spacing + 0.5 )
	local refresh = first + terrain.cursor % ( last - first + 1 )

	-- Start under the body and work outwards. Each probe begins just above the previous one,
	-- so the line climbs steps the way a player would and stops at walls and ledges.
	for direction = 1, -1, -2 do
		local from, misses = st.z, 0
		local k = middle

		if ( direction == -1 ) then
			local i = middle % RING
			if ( oks[ i ] ) then from = heights[ i ] end
			k = middle - 1
		end

		while ( k >= first and k <= last ) do
			local i = k % RING

			if ( misses >= 2 ) then
				keys[ i ], oks[ i ] = nil, false -- can't be reached from here, look again next time
			elseif ( forget or keys[ i ] ~= k or k == refresh ) then
				local along = k * spacing - terrain.anchorPos
				local z, nx, ny, nz, ent = probe( baseX + axisX * along, baseY + axisY * along, from + climb, from - drop )
				keys[ i ], entities[ i ] = k, ent

				if ( z ) then
					heights[ i ] = z
					slopes[ i ] = nz > 0.2 and -( nx * axisX + ny * axisY ) / nz or 0
					oks[ i ] = nz > 0.5
				else
					oks[ i ] = false
					if ( nx ) then misses = 2 end -- hit a wall
				end
			end

			if ( oks[ i ] ) then
				from, misses = heights[ i ], 0
			else
				misses = misses + 1
			end

			k = k + direction
		end
	end

	-- Weighted line fit. Weights fade to zero at the ends so probes come and go without a jump.
	local sw, sx, sz, sxx, sxz = 0, 0, 0, 0, 0
	local steps, ramps, riseTop, riseBottom, total = 0, 0, 0, 0, 0
	local lastWeight, lastIndex

	for k = first, last do
		local i = k % RING
		if ( oks[ i ] ) then
			local x = k * spacing - pos
			local w = 1 - ( x / reach ) ^ 2
			w = w > 0 and w * w or 0

			local z = heights[ i ] - st.z
			sw, sx, sz = sw + w, sx + w * x, sz + w * z
			sxx, sxz = sxx + w * x * x, sxz + w * x * z

			-- Height difference that the surface angle doesn't explain has to be a step.
			if ( lastIndex ) then
				local pair = ( w + lastWeight ) * 0.5
				local expected = ( slopes[ i ] + slopes[ lastIndex ] ) * 0.5 * spacing
				local step = abs( heights[ i ] - heights[ lastIndex ] - expected )
				total = total + pair
				ramps = ramps + pair * abs( expected )
				if ( step > 1.2 * unit ) then
					steps = steps + pair * step
					riseTop, riseBottom = riseTop + pair * step * step, riseBottom + pair * step
				end
			end
			lastWeight, lastIndex = w, i
		else
			lastIndex = nil
		end
	end

	local spread = sw * sxx - sx * sx
	lane.weight = sw
	if ( sw < 0.05 ) then
		lane.base, lane.grade = st.z, 0
	elseif ( spread < 40 * unit * unit * sw * sw ) then
		lane.base, lane.grade = st.z + sz / sw, 0
	else
		local grade = max( -1.3, min( 1.3, ( sw * sxz - sx * sz ) / spread ) )
		lane.base, lane.grade = st.z + ( sz - grade * sx ) / sw, grade
	end

	return steps, ramps, riseTop, riseBottom, total * spacing, oks[ middle % RING ] and entities[ middle % RING ]
end

-- Height of the line that rests on the edges of the steps around x, for one line of probes.
local function edgeHeight( terrain, lane, unit, x, heading )
	local spacing, reach, pos, grade = SPACING * unit, REACH * unit, terrain.pos, lane.grade
	local best

	for k = ceil( ( pos - reach ) / spacing ), floor( ( pos + reach ) / spacing ) do
		local i = k % RING
		if ( lane.ok[ i ] and lane.key[ i ] == k ) then
			local ahead = ( k * spacing - pos ) - x
			local z = lane.z[ i ] - grade * ahead

			-- Only what's near the foot counts. Fades instead of cutting off, to stay smooth.
			ahead = ahead * heading
			if ( ahead < -5 * unit ) then
				z = z + ( ahead + 5 * unit ) * 2
			elseif ( ahead > 14 * unit ) then
				z = z - ( ahead - 14 * unit ) * 2
			end

			if ( not best or z > best ) then best = z end
		end
	end

	-- The probes rarely land exactly on an edge, so the real line is a little higher.
	return best and best + abs( grade ) * spacing * 0.5 * terrain.stairs
end

--[[
	Two heights for a foot at world position x, y:
	  1. the smooth ramp below it
	  2. the line over the edges of the steps around it. A foot that stays above this line
	     can't catch on a step.
	moveX, moveY is the way the foot is moving.
]]
function IK.FootHeights( st, x, y, moveX, moveY )
	local terrain, unit = st.terrain, st.unit
	local axisX, axisY = terrain.anchorAxisX, terrain.anchorAxisY
	local offX, offY = x - st.x, y - st.y
	local along, across = offX * axisX + offY * axisY, offY * axisX - offX * axisY

	-- Blend between the two lines depending on how far to the side the foot is.
	local left, right = terrain.left, terrain.right
	local t = max( 0, min( 1, across / ( 2 * LANE_OFFSET * unit ) + 0.5 ) )
	if ( left.weight < 0.3 ) then t = 0 elseif ( right.weight < 0.3 ) then t = 1 end

	local ramp = ( left.base + left.grade * along ) * t + ( right.base + right.grade * along ) * ( 1 - t )

	local heading = moveX * axisX + moveY * axisY < 0 and -1 or 1
	local edgeL = t > 0 and edgeHeight( terrain, left, unit, along, heading ) or ramp
	local edgeR = t < 1 and edgeHeight( terrain, right, unit, along, heading ) or ramp

	return ramp, edgeL * t + edgeR * ( 1 - t )
end

-- Every probe that found ground, for the debug overlay.
function IK.ProbePoints( st )
	local terrain, unit, points = st.terrain, st.unit, {}
	local axisX, axisY = terrain.anchorAxisX, terrain.anchorAxisY

	for side = -1, 1, 2 do
		local lane, offset = side == 1 and terrain.left or terrain.right, LANE_OFFSET * unit * side
		for i, k in pairs( lane.key ) do
			local along = k * SPACING * unit - terrain.anchorPos
			if ( lane.ok[ i ] and abs( k * SPACING * unit - terrain.pos ) <= REACH * unit ) then
				points[ #points + 1 ] = { terrain.anchorX - axisY * offset + axisX * along, terrain.anchorY + axisX * offset + axisY * along, lane.z[ i ] }
			end
		end
	end
	return points
end

local function classify( terrain, moving )
	-- Different limits for entering and leaving, so it can't flicker between two types.
	local limit = terrain.type == "flat" and 0.09 or 0.05
	if ( terrain.grade < limit ) then
		terrain.type = "flat"
	elseif ( terrain.type == "stairs" ) then
		if ( terrain.stairs < 0.4 ) then terrain.type = "slope" end
	elseif ( terrain.type == "slope" ) then
		if ( terrain.stairs > 0.6 ) then terrain.type = "stairs" end
	else
		terrain.type = terrain.stairs > 0.5 and "stairs" or "slope"
	end

	if ( terrain.type == "flat" ) then
		terrain.direction = "level"
	elseif ( not moving ) then
		terrain.direction = "standing"
	elseif ( abs( terrain.climb ) < terrain.grade * 0.35 ) then
		terrain.direction = "across"
	else
		terrain.direction = terrain.climb > 0 and "up" or "down"
	end
end

--[[
	Updates the terrain under a player. dirX, dirY is the direction of movement, or the way the
	player faces when standing still.
]]
function IK.UpdateTerrain( st, dirX, dirY, dt )
	local terrain, unit = st.terrain, st.unit
	local fresh = st.fresh

	-- Turn the lines towards the movement. They have no front or back, so never turn more than 90 degrees.
	if ( dirX * terrain.axisX + dirY * terrain.axisY < 0 ) then dirX, dirY = -dirX, -dirY end
	local aligned = dirX * terrain.axisX + dirY * terrain.axisY
	if ( fresh ) then
		terrain.axisX, terrain.axisY = dirX, dirY
	elseif ( st.moving > 0.5 or aligned < 0.985 ) then
		local k = M.Damp( dt, 0.08 )
		local x, y = M.Normalize( terrain.axisX + ( dirX - terrain.axisX ) * k, terrain.axisY + ( dirY - terrain.axisY ) * k, 0 )
		terrain.axisX, terrain.axisY = x, y
	end

	-- Probes stay fixed in the world while moving straight, so most of them can be reused.
	local offX, offY = st.x - terrain.anchorX, st.y - terrain.anchorY
	local along = offX * terrain.anchorAxisX + offY * terrain.anchorAxisY
	local across = offY * terrain.anchorAxisX - offX * terrain.anchorAxisY
	local turned = terrain.axisX * terrain.anchorAxisX + terrain.axisY * terrain.anchorAxisY < 0.9986
	local forget = fresh or st.groundMoves

	if ( fresh or turned or abs( across ) > 2 * unit or abs( along ) > 2000 ) then
		terrain.anchorPos = terrain.anchorPos + along
		terrain.anchorX, terrain.anchorY = st.x, st.y
		terrain.anchorAxisX, terrain.anchorAxisY = terrain.axisX, terrain.axisY
		along = 0
		forget = true
	end

	terrain.pos = terrain.anchorPos + along
	terrain.cursor = terrain.cursor + 1

	local left, right = terrain.left, terrain.right
	local s1, r1, t1, b1, n1, ground1 = sampleLane( st, terrain, left, 1, forget )
	local s2, r2, t2, b2, n2, ground2 = sampleLane( st, terrain, right, -1, forget )
	st.newGroundEntity = ground1 or ground2 or nil

	-- Combine both lines into one ramp.
	local base, grade, tilt
	if ( left.weight > 0.3 and right.weight > 0.3 ) then
		base, grade = ( left.base + right.base ) * 0.5, ( left.grade + right.grade ) * 0.5
		tilt = max( -1, min( 1, ( left.base - right.base ) / ( 2 * LANE_OFFSET * unit ) ) )
	elseif ( left.weight > right.weight ) then
		base, grade, tilt = left.base, left.grade, 0
	else
		base, grade, tilt = right.base, right.grade, 0
	end

	-- The player's box rests on the highest thing below it, so the ground can't be above that.
	terrain.z = max( st.z - FLOAT, min( st.z + 2, base ) )

	local axisX, axisY = terrain.anchorAxisX, terrain.anchorAxisY
	local gradX, gradY = grade * axisX - tilt * axisY, grade * axisY + tilt * axisX

	local stepSum, rampSum, distance = s1 + s2, r1 + r2, n1 + n2
	local steep = distance > 0 and ( stepSum + rampSum ) / distance or 0
	local stairs = stepSum + rampSum > 0 and stepSum / ( stepSum + rampSum ) or 0
	local rise = b1 + b2 > 0 and ( t1 + t2 ) / ( b1 + b2 ) or 0

	local kGrad, kType = 1, 1
	if ( not fresh ) then kGrad, kType = M.Damp( dt, 0.07 ), M.Damp( dt, 0.1 ) end

	terrain.gradX = terrain.gradX + ( gradX - terrain.gradX ) * kGrad
	terrain.gradY = terrain.gradY + ( gradY - terrain.gradY ) * kGrad
	terrain.grade = sqrt( terrain.gradX ^ 2 + terrain.gradY ^ 2 )
	terrain.climb = terrain.gradX * st.dirX + terrain.gradY * st.dirY
	terrain.active = terrain.active + ( M.Smoothstep( 0.03, 0.15, steep ) - terrain.active ) * kType
	if ( steep > 0.03 ) then
		terrain.stairs = terrain.stairs + ( stairs - terrain.stairs ) * kType
		terrain.rise = terrain.rise + ( rise - terrain.rise ) * kType
	end

	classify( terrain, st.moving > 0.3 )
end

end

do -- cl_legs
--[[
	Feet and legs.

	Every frame, for each foot:
	  1. Decide whether the animation has it planted or swinging.
	  2. Planted feet go on the actual step below them. Swinging feet are lifted over the edges
	     of the steps in their way.
	  3. Bend the leg so the ankle ends up there, starting from the animated pose so the
	     character of the animation is kept.
]]

local M = IK.Math
local GROUP = IK.Group

local abs, max, min, sqrt, exp, acos = math.abs, math.max, math.min, math.sqrt, math.exp, math.acos

local REFERENCE_LEG = 34.4 -- leg length of the HL2 playermodels, everything is relative to this
IK.ReferenceLeg = REFERENCE_LEG

function IK.NewFoot( side )
	return {
		side = side,
		time = 0,								-- last update
		missing = false, wasMissing = false,	-- the engine didn't pose the foot, its place is a guess
		-- Pose of the animation, in world space: hip, knee, ankle and ball of the foot.
		hx = 0, hy = 0, hz = 0, kx = 0, ky = 0, kz = 0, ax = 0, ay = 0, az = 0, bx = 0, by = 0, bz = 0,
		hipHeight = 0,							-- height of the hip over the player's position
		hingeX = 0, hingeY = 0, hingeZ = 0,		-- knee axis, relative to the thigh bone
		lastX = 0, lastY = 0, vx = 0, vy = 0,	-- how the ball of the foot moves through the world
		swing = 0,								-- 0 = planted, 1 = swinging
		z = 0, vz = 0,							-- height of the ground the foot is on
		nx = 0, ny = 0, nz = 1,					-- direction the sole should face away from
		pushX = 0, pushY = 0, clear = {},		-- nudge to keep the foot out of the steps around it
		plant = { on = false, x = 0, y = 0, z = 0, nx = 0, ny = 0, nz = 1 },	-- where it stands
		pitch = 0,
		restAnkle = 4, restBall = 0.5,			-- height of ankle and ball when planted
		shiftX = 0, shiftY = 0, base = 0,		-- what to do with the ankle, see AimFoot
		tx = 0, ty = 0, tz = 0					-- where the ankle should go
	}
end

local function groundBelow( st, foot, slot, x, y, expected )
	-- A planted foot doesn't move, so there's no need to keep looking.
	local cache = foot[ slot ]
	if ( not cache ) then
		cache = {}
		foot[ slot ] = cache
	end

	local unit = st.unit
	if ( not foot.fresh and not st.groundMoves and cache.time and st.time - cache.time < 0.2
		and abs( x - cache.x ) + abs( y - cache.y ) < 0.25 * unit ) then
		return cache.z, cache.nx, cache.ny, cache.nz
	end

	local z, nx, ny, nz = IK.Probe( x, y, expected + max( st.stepSize, 20 * unit ), expected - 24 * max( unit, 1 ) )
	if ( not z or nz < 0.5 ) then
		z, nx, ny, nz = nil, 0, 0, 1
	end

	cache.time, cache.x, cache.y = st.time, x, y
	cache.z, cache.nx, cache.ny, cache.nz = z, nx, ny, nz
	return z, nx, ny, nz
end

-- Finds the ground a foot would rest on right now, and the direction that ground faces.
local function restingGround( st, foot, ramp )
	local grade = st.terrain
	local ax, ay, bx, by = foot.ax, foot.ay, foot.bx, foot.by
	local toBall = ( bx - ax ) * grade.gradX + ( by - ay ) * grade.gradY

	local zA, nxA, nyA, nzA = groundBelow( st, foot, "ankleGround", ax, ay, ramp )
	local zB, nxB, nyB, nzB = groundBelow( st, foot, "ballGround", bx, by, ramp + toBall )

	-- Extend the surface below the ball of the foot back to the ankle, to compare the two.
	if ( zB ) then zB = zB + ( nxB * ( bx - ax ) + nyB * ( by - ay ) ) / nzB end

	if ( zA and zB ) then
		if ( abs( zA - zB ) < 1.5 * st.unit ) then
			return max( zA, zB ), nxA + nxB, nyA + nyB, nzA + nzB
		elseif ( zA > zB ) then
			return zA, nxA, nyA, nzA
		end
		return zB, nxB, nyB, nzB
	elseif ( zA ) then
		return zA, nxA, nyA, nzA
	elseif ( zB ) then
		return zB, nxB, nyB, nzB
	end

	-- Nothing there, like when half of the foot is over a ledge. Pretend the ground goes on.
	return ramp, 0, 0, 1
end

-- A foot that stands on a step stays on it, even when it rolls over the edge to push off.
local function holdStep( st, foot, ground, nx, ny, nz )
	local plant, unit = foot.plant, st.unit

	if ( foot.swing < ( plant.on and 0.5 or 0.25 ) and not foot.fresh ) then
		local dx, dy = foot.ax - plant.x, foot.ay - plant.y
		if ( plant.on and dx * dx + dy * dy < ( 8 * unit ) ^ 2 ) then
			plant.x, plant.y, plant.z = plant.x + st.carryX, plant.y + st.carryY, plant.z + st.carryZ
			local held = plant.z - ( plant.nx * dx + plant.ny * dy ) / plant.nz
			if ( ground < held - 1 * unit ) then return held, plant.nx, plant.ny, plant.nz end
			if ( ground < held + 1 * unit ) then return ground, nx, ny, nz end
		end
		plant.on, plant.x, plant.y, plant.z = true, foot.ax, foot.ay, ground
		plant.nx, plant.ny, plant.nz = nx, ny, nz
	else
		plant.on = false
	end
	return ground, nx, ny, nz
end

-- How far a foot sticks into a step in this direction.
local function overlap( x, y, z, dirX, dirY, slopeX, slopeY, length )
	local free = IK.ProbeForward( x, y, z, dirX, dirY, dirX * slopeX + dirY * slopeY, length )
	return free and length - free or 0
end

-- How far a planted foot has to be nudged so it doesn't stick into the steps around it.
local function clearSteps( st, foot, ground, nx, ny, nz )
	local unit = st.unit
	local dirX, dirY, _, length = M.Normalize( foot.bx - foot.ax, foot.by - foot.ay, 0 )
	if ( length < 1 * unit ) then return 0, 0 end

	local cache = foot.clear
	if ( not foot.fresh and not st.groundMoves and cache.time and st.time - cache.time < 0.2 and cache.ground == ground
		and abs( foot.ax - cache.x ) + abs( foot.ay - cache.y ) < 0.25 * unit ) then
		return cache.pushX, cache.pushY
	end

	-- The probes follow the ground, or every slope would look like a step.
	local slopeX, slopeY = -nx / nz, -ny / nz
	local z = ground + 2.5 * unit

	-- Toes and heel.
	local push = -overlap( foot.ax, foot.ay, z, dirX, dirY, slopeX, slopeY, length + 3.2 * unit )
	if ( push == 0 ) then push = overlap( foot.ax, foot.ay, z, -dirX, -dirY, slopeX, slopeY, 3.2 * unit ) end
	push = max( -5 * unit, min( 5 * unit, push ) )

	-- Sides, for standing across a step.
	local midX, midY = ( foot.ax + foot.bx ) * 0.5, ( foot.ay + foot.by ) * 0.5
	local midZ = z + ( midX - foot.ax ) * slopeX + ( midY - foot.ay ) * slopeY
	local side = overlap( midX, midY, midZ, dirY, -dirX, slopeX, slopeY, 2.8 * unit )
	if ( side == 0 ) then side = -overlap( midX, midY, midZ, -dirY, dirX, slopeX, slopeY, 2.8 * unit ) end

	cache.time, cache.x, cache.y, cache.ground = st.time, foot.ax, foot.ay, ground
	cache.pushX, cache.pushY = dirX * push - dirY * side, dirY * push + dirX * side
	return cache.pushX, cache.pushY
end

function IK.UpdateFoot( st, foot )
	local terrain, unit = st.terrain, st.unit
	local ankleHeight, ballHeight = foot.az - st.z, foot.bz - st.z

	local dt = st.time - foot.time
	local fresh = st.fresh or dt < 0 or dt > 0.3
	dt = max( 0, min( dt, 0.1 ) )
	foot.time, foot.fresh = st.time, fresh

	-- A planted foot stands still in the world while the body moves over it. A swinging foot
	-- moves faster than the body. This holds for any animation.
	if ( fresh ) then
		foot.vx, foot.vy = 0, 0
		foot.lastX, foot.lastY = foot.bx, foot.by
	elseif ( dt > 0 ) then
		-- Going from the real foot to a guess or back makes a small jump that isn't movement.
		if ( foot.missing == foot.wasMissing ) then
			local k = M.Damp( dt, 0.012 )
			foot.vx = foot.vx + ( ( foot.bx - foot.lastX - st.carryX ) / dt - foot.vx ) * k
			foot.vy = foot.vy + ( ( foot.by - foot.lastY - st.carryY ) / dt - foot.vy ) * k
		end
		foot.lastX, foot.lastY = foot.bx, foot.by
	end
	foot.wasMissing = foot.missing

	-- A foot in front of the body is about to land, so it starts to come down a bit earlier.
	local ahead = ( ( foot.bx - st.x ) * st.dirX + ( foot.by - st.y ) * st.dirY ) / unit
	local footSpeed = sqrt( foot.vx ^ 2 + foot.vy ^ 2 )
	local swing = M.Smoothstep( 0.25, 0.8 + 0.5 * M.Smoothstep( -4, 6, ahead ), footSpeed / max( st.speed, 60 * unit ) )
	foot.swing = swing

	-- Learn how high the ankle is when the foot is flat on the ground. Heels make this higher.
	if ( swing < 0.2 and not foot.missing ) then
		local k = M.Damp( dt, 0.4 )
		foot.restAnkle = max( 1 * unit, min( foot.restAnkle + ( ankleHeight - foot.restAnkle ) * k, ankleHeight ) )
		foot.restBall = max( 0, min( foot.restBall + ( ballHeight - foot.restBall ) * k, ballHeight ) )
	end

	local ramp, edge = IK.FootHeights( st, foot.ax, foot.ay, foot.vx, foot.vy )
	local ground, nx, ny, nz = holdStep( st, foot, restingGround( st, foot, ramp ) )

	-- While swinging, follow the ramp and stay clear of the edges. If the animation already
	-- lifts the foot high enough there's nothing to add.
	local height = ground
	if ( swing > 0 ) then
		local lifted = max( 0, min( ankleHeight - foot.restAnkle, ballHeight - foot.restBall ) )
		local climbing = M.Smoothstep( 0.05, 0.3, terrain.climb )
		local clearance = terrain.stairs * ( 1 * unit + terrain.rise * ( 0.1 + 0.1 * climbing ) * IK.Config.lift )
		local over = max( ramp, edge + clearance * terrain.active - lifted )
		height = ground + ( over - ground ) * swing
	end

	-- Follow that height smoothly. The expected change is added up front, so it doesn't lag behind.
	if ( fresh ) then
		foot.z, foot.vz = height, 0
	else
		local expected = st.carryZ + ( foot.vx * terrain.gradX + foot.vy * terrain.gradY ) * swing * dt
		local hurry = max( 0.45, min( 1, 200 * unit / max( st.speed, 1 ) ) )
		foot.z, foot.vz = M.Spring( foot.z + expected, foot.vz, height, dt, ( height > foot.z and 0.04 or 0.055 ) * hurry )
	end

	-- Turn the sole to the ground. In the air it only turns part of the way.
	nx, ny, nz = M.Normalize( nx, ny, nz )
	local tilt = 1 - 0.4 * swing
	local ux, uy, uz = M.Normalize( nx * tilt, ny * tilt, 1 + ( nz - 1 ) * tilt )
	local kn = fresh and 1 or M.Damp( dt, 0.045 )
	foot.nx, foot.ny, foot.nz = M.Normalize( foot.nx + ( ux - foot.nx ) * kn, foot.ny + ( uy - foot.ny ) * kn, foot.nz + ( uz - foot.nz ) * kn )

	-- Toes up while climbing over a step, toes down when reaching for the next one below.
	local toeX, toeY = M.Normalize( foot.bx - foot.ax, foot.by - foot.ay, 0 )
	local facing = toeX * st.dirX + toeY * st.dirY
	local pitch = 0
	if ( facing > 0.3 ) then
		pitch = swing * terrain.stairs * terrain.active * facing * max( -0.17, min( 0.2, terrain.climb * ( terrain.climb > 0 and 0.35 or 0.3 ) ) )
	end
	foot.pitch = fresh and pitch or foot.pitch + ( pitch - foot.pitch ) * M.Damp( dt, 0.05 )

	local pushX, pushY = 0, 0
	if ( terrain.active > 0.2 and terrain.stairs > 0.1 and swing < 0.95 ) then
		pushX, pushY = clearSteps( st, foot, ground, nx, ny, nz )
		pushX, pushY = pushX * ( 1 - swing ), pushY * ( 1 - swing )
	end
	local kp = fresh and 1 or M.Damp( dt, 0.035 )
	foot.pushX, foot.pushY = foot.pushX + ( pushX - foot.pushX ) * kp, foot.pushY + ( pushY - foot.pushY ) * kp

	-- The ankle sits above the sole, so when the sole tilts the ankle moves sideways a little.
	local rest = min( foot.restAnkle, max( ankleHeight, 0 ) )
	foot.shiftX, foot.shiftY = foot.pushX + foot.nx * rest, foot.pushY + foot.ny * rest
	foot.base = foot.z + foot.nz * rest - rest
	IK.AimFoot( foot, st.z )
end

-- Finds the target of the ankle for the pose we have right now. z is the height of the player's position.
function IK.AimFoot( foot, z )
	foot.tx, foot.ty, foot.tz = foot.ax + foot.shiftX, foot.ay + foot.shiftY, foot.base + foot.az - z
end

-- How far the body has to come down for a foot to reach its target when the body is at bodyZ
-- and the hips are moved sideways by shiftX, shiftY.
function IK.MissingReach( foot, bodyZ, shiftX, shiftY )
	local dx, dy, dz = foot.tx - foot.hx - shiftX, foot.ty - foot.hy - shiftY, foot.hipHeight + bodyZ - foot.tz
	local reach = max( 0.985 * foot.length, min( foot.distance, 0.998 * foot.length ) )
	local flat = min( dx * dx + dy * dy, ( reach * 0.85 ) ^ 2 )
	return dz - sqrt( reach * reach - flat )
end

--[[
	Bends one leg. The hip has already been moved with the body by qp (rotation) around the
	pelvis; hipX, hipY, hipZ is where it ended up. Writes the transforms for the bone groups of the leg.
]]
function IK.SolveLeg( st, foot, groups, weight, hipX, hipY, hipZ, qpx, qpy, qpz, qpw )
	local SetPivot = M.SetPivotTransform
	local transforms = st.transforms

	local hx, hy, hz, kx, ky, kz, ax, ay, az = foot.hx, foot.hy, foot.hz, foot.kx, foot.ky, foot.kz, foot.ax, foot.ay, foot.az
	local ux, uy, uz, thigh = M.Normalize( kx - hx, ky - hy, kz - hz )
	local wx, wy, wz, calf = M.Normalize( ax - kx, ay - ky, az - kz )

	-- Where the ankle should go.
	local tx, ty, tz = ax + ( foot.tx - ax ) * weight, ay + ( foot.ty - ay ) * weight, az + ( foot.tz - az ) * weight
	local dx, dy, dz, distance = M.Normalize( tx - hipX, ty - hipY, tz - hipZ )

	-- Ease into full stretch instead of hitting it, which would make the knee snap.
	local length = thigh + calf
	local soft = max( 0.95 * length, min( foot.distance, 0.998 * length ) )
	if ( distance > soft ) then
		local range = max( 0.99 * length - soft, 0.001 * length )
		distance = soft + range * ( 1 - exp( -( distance - soft ) / range ) )
	end
	distance = max( distance, abs( thigh - calf ) + 0.12 * length )
	local ankleX, ankleY, ankleZ = hipX + dx * distance, hipY + dy * distance, hipZ + dz * distance

	-- The axis the knee hinges around. When the animated leg is almost straight it can't be
	-- measured, so fall back to the last good one, which is kept relative to the thigh.
	local nx, ny, nz = foot.nX, foot.nY, foot.nZ

	-- Turn the axis together with the leg.
	local ox, oy, oz = M.Normalize( ax - hx, ay - hy, az - hz )
	local d = nx * ox + ny * oy + nz * oz
	local px, py, pz = M.Normalize( nx - ox * d, ny - oy * d, nz - oz * d )
	local sx, sy, sz, sw = M.QuatBetween( ox, oy, oz, dx, dy, dz )
	px, py, pz = M.QuatRotate( sx, sy, sz, sw, px, py, pz )

	-- Law of cosines gives the angle at the hip, that gives the knee.
	local c = max( -1, min( 1, ( thigh * thigh + distance * distance - calf * calf ) / ( 2 * thigh * distance ) ) )
	local qx, qy, qz, qw = M.QuatAxis( px, py, pz, -acos( c ) )
	local Ux, Uy, Uz = M.QuatRotate( qx, qy, qz, qw, dx, dy, dz )
	local kneeX, kneeY, kneeZ = hipX + Ux * thigh, hipY + Uy * thigh, hipZ + Uz * thigh
	local Wx, Wy, Wz = M.Normalize( ankleX - kneeX, ankleY - kneeY, ankleZ - kneeZ )

	local q1x, q1y, q1z, q1w = M.QuatAlign( ux, uy, uz, nx, ny, nz, Ux, Uy, Uz, px, py, pz )
	local q2x, q2y, q2z, q2w = M.QuatAlign( wx, wy, wz, nx, ny, nz, Wx, Wy, Wz, px, py, pz )

	-- Foot: keep the animated orientation, tilted to the ground.
	local fx, fy, fz, fw = M.QuatBetween( 0, 0, 1, foot.nx, foot.ny, foot.nz )
	local footX, footY, footZ, footLength = M.Normalize( foot.bx - ax, foot.by - ay, foot.bz - az )
	if ( foot.pitch ~= 0 ) then
		local sideX, sideY = M.Normalize( footY, -footX, 0 )
		local rx, ry, rz, rw = M.QuatAxis( sideX, sideY, 0, foot.pitch )
		fx, fy, fz, fw = M.QuatMul( fx, fy, fz, fw, rx, ry, rz, rw )
	end

	-- If the leg can't reach all the way, lift the heel and leave the toes where they are.
	local shortX, shortY, shortZ = tx - ankleX, ty - ankleY, tz - ankleZ
	local short = sqrt( shortX * shortX + shortY * shortY + shortZ * shortZ )
	if ( short > 0.05 * st.unit and footLength > 0.1 ) then
		local toX, toY, toZ = M.QuatRotate( fx, fy, fz, fw, footX, footY, footZ )
		local aimX, aimY, aimZ = M.Normalize( toX * footLength + shortX, toY * footLength + shortY, toZ * footLength + shortZ )
		local rx, ry, rz, rw = M.QuatBetween( toX, toY, toZ, aimX, aimY, aimZ )
		rx, ry, rz, rw = M.QuatLerp( 0, 0, 0, 1, rx, ry, rz, rw, 1 - foot.swing )
		fx, fy, fz, fw = M.QuatMul( rx, ry, rz, rw, fx, fy, fz, fw )
	end
	if ( weight < 1 ) then
		fx, fy, fz, fw = M.QuatLerp( 0, 0, 0, 1, fx, fy, fz, fw, weight )
	end

	SetPivot( transforms[ groups.thigh ], q1x, q1y, q1z, q1w, hx, hy, hz, hipX, hipY, hipZ )
	SetPivot( transforms[ groups.calf ], q2x, q2y, q2z, q2w, kx, ky, kz, kneeX, kneeY, kneeZ )
	SetPivot( transforms[ groups.foot ], fx, fy, fz, fw, ax, ay, az, ankleX, ankleY, ankleZ )

	-- Helper bones on the joints turn half way between the two bones that meet there.
	local helpers = st.rig.helpers
	if ( helpers[ groups.hip ] ) then
		local x, y, z, w = M.QuatLerp( qpx, qpy, qpz, qpw, q1x, q1y, q1z, q1w, 0.5 )
		SetPivot( transforms[ groups.hip ], x, y, z, w, hx, hy, hz, hipX, hipY, hipZ )
	end
	if ( helpers[ groups.knee ] ) then
		local x, y, z, w = M.QuatLerp( q1x, q1y, q1z, q1w, q2x, q2y, q2z, q2w, 0.5 )
		SetPivot( transforms[ groups.knee ], x, y, z, w, kx, ky, kz, kneeX, kneeY, kneeZ )
	end
	if ( helpers[ groups.ankle ] ) then
		local x, y, z, w = M.QuatLerp( q2x, q2y, q2z, q2w, fx, fy, fz, fw, 0.5 )
		SetPivot( transforms[ groups.ankle ], x, y, z, w, ax, ay, az, ankleX, ankleY, ankleZ )
	end
end

-- The marks are positions in the list at the top of cl_rig.lua.
IK.LegGroups = {
	{ thigh = GROUP.THIGH_L, calf = GROUP.CALF_L, foot = GROUP.FOOT_L, hip = GROUP.HIP_L, knee = GROUP.KNEE_L, ankle = GROUP.ANKLE_L, calfMark = 3, footMark = 4 },
	{ thigh = GROUP.THIGH_R, calf = GROUP.CALF_R, foot = GROUP.FOOT_R, hip = GROUP.HIP_R, knee = GROUP.KNEE_R, ankle = GROUP.ANKLE_R, calfMark = 5, footMark = 6 }
}

end

do -- cl_body
--[[
	Pelvis, torso, head and arms.
]]

local M = IK.Math
local GROUP = IK.Group

local max, min, abs = math.max, math.min, math.abs

local isArmed = IK.Armed
--[[
	Makes the whole body work against the climb, not just the legs.

	The beat comes from the animation: its hips already go up and down a little with every step.
	That is followed and made stronger on stairs and slopes, so it's in time with the feet for any
	animation. When a foot takes the weight the hips sink and the back gives way, then both
	straighten again as the leg pushes up.
]]
function IK.UpdateBalance( ply, st, dt )
	local terrain, unit, cfg = st.terrain, st.unit, IK.Config
	local fresh = st.fresh
	local climb = terrain.climb

	-- Stairs are harder than slopes, and going up is harder than going down. No room for this when crouching.
	local effort = M.Smoothstep( 0.1, 0.55, abs( climb ) ) * ( climb > 0 and 1 or 0.7 ) * ( 0.75 + 0.25 * terrain.stairs )
	effort = effort * terrain.active * st.moving * M.Smoothstep( 0.7, 0.9, st.stance )
	if ( not st.grounded ) then effort = 0 end
	st.effort = fresh and effort or st.effort + ( effort - st.effort ) * M.Damp( dt, 0.12 )
	effort = st.effort

	if ( fresh ) then
		st.usualHeight = st.pelvisHeight
		st.beat, st.beatSpeed, st.flex, st.flexSpeed, st.support, st.supportSpeed = 0, 0, 0, 0, 0, 0
	else
		st.usualHeight = st.usualHeight + ( st.pelvisHeight - st.usualHeight ) * M.Damp( dt, 0.35 )
		local beat = max( -1, min( 1, ( st.pelvisHeight - st.usualHeight ) / ( 1.5 * unit ) ) )
		st.beat, st.beatSpeed = M.Spring( st.beat, st.beatSpeed, beat, dt, 0.03 )
		st.flex, st.flexSpeed = M.Spring( st.flex, st.flexSpeed, -st.beat, dt, 0.06 )
		st.support, st.supportSpeed = M.Spring( st.support, st.supportSpeed, st.feet[ 2 ].swing - st.feet[ 1 ].swing, dt, 0.1 )
	end

	-- More down than up, because the standing leg is almost straight already.
	st.bounce = ( st.beat - 0.4 ) * 1.5 * unit * effort * cfg.bounce

	-- Look where the stairs lead: up when climbing, down at the steps when descending. Not when
	-- walking backwards or sideways, and less when aiming or when the player already looks far up or down.
	local ahead = max( 0, st.dirX * st.faceX + st.dirY * st.faceY )
	local armed = isArmed( ply )
	local look = M.Smoothstep( 0.1, 0.5, abs( climb ) ) * ( climb > 0 and -0.3 or 0.36 ) * cfg.look
	look = look * ahead * st.moving * terrain.active * ( armed and 0.5 or 1 )
	look = look * ( 1 - M.Smoothstep( 15, 50, abs( math.NormalizeAngle( ply:EyeAngles().p ) ) ) )
	if ( not st.grounded ) then look = 0 end
	if ( fresh ) then
		st.look, st.lookSpeed = look, 0
	else
		st.look, st.lookSpeed = M.Spring( st.look, st.lookSpeed, look, dt, 0.18 )
	end

	-- Bend at the hips and round the back. The hips go back to stay balanced over the feet.
	-- Less when walking backwards, and with a weapon, because then the back is already bent.
	local forward = 0.4 + 0.6 * ahead
	local bend = effort * forward * ( armed and 0.6 or 1 )
	st.hunch = bend * ( ( climb > 0 and 0.09 or 0.06 ) * cfg.hunch + 0.05 * st.flex * cfg.bounce )
	local back = -bend * ( 1 * cfg.hunch + 0.6 * st.flex * cfg.bounce ) * unit

	-- Weight goes over the standing foot, and the hip above the other one comes up with the leg.
	local side = st.support * effort * cfg.bounce
	st.roll = -side * 0.05
	st.shiftX, st.shiftY = st.faceX * back - st.faceY * side * 0.8 * unit, st.faceY * back + st.faceX * side * 0.8 * unit
end

--[[
	Height of the body.

	The engine keeps the player's box on top of the highest step it touches, which is half a box
	ahead of the body. That leaves the model floating above the stairs and makes it jump up with
	every step. Following the ramp below the body instead gives an even climb.
]]
function IK.UpdateBodyHeight( st, dt )
	local terrain, unit = st.terrain, st.unit
	local grounded = st.grounded

	-- boxZ is the height of the player's box without the jumps.
	if ( st.fresh ) then
		st.boxZ = st.z
		st.bodyZ = grounded and terrain.z or st.z
	elseif ( grounded ) then
		local expected = st.carryZ + st.dx * terrain.gradX + st.dy * terrain.gradY
		st.boxZ = st.boxZ + expected
		st.boxZ = st.boxZ + ( st.z - st.boxZ ) * M.Damp( dt, 0.12 )
		st.bodyZ = st.bodyZ + expected
		st.bodyZ = st.bodyZ + ( terrain.z - st.bodyZ ) * M.Damp( dt, 0.07 )
	else
		-- In the air: keep the offset to the player and let it fade.
		local keep = 1 - M.Damp( dt, 0.1 )
		st.boxZ = st.z + ( st.boxZ - st.lastZ ) * keep
		st.bodyZ = st.z + ( st.bodyZ - st.lastZ ) * keep
	end

	-- The ramp runs through the middle of the steps, but a foot stands on the higher one of the
	-- two steps it touches. Without this the standing leg would always be bent.
	st.raise = 0.6 * terrain.rise * terrain.stairs * terrain.active

	-- Lower the body when a planted foot can't reach. While moving, the foot in front matters
	-- most: the one behind pushes off with its toes and leaves the ground, like people do.
	-- Going down for it as well would keep both knees bent all the time.
	local bodyZ, missing = st.bodyZ + st.raise, 0
	for i = 1, 2 do
		local foot = st.feet[ i ]
		local ahead = ( ( foot.ax - st.x ) * st.dirX + ( foot.ay - st.y ) * st.dirY ) / ( 8 * unit )
		local front = max( 0.05, min( 1, 0.7 + ahead ) )
		local importance = ( 1 - foot.swing ) * ( 1 + ( front - 1 ) * st.moving )
		missing = max( missing, IK.MissingReach( foot, bodyZ, st.shiftX, st.shiftY ) * importance )
	end

	local drop = grounded and max( 0, min( missing, 9 * unit ) ) or 0
	if ( st.fresh ) then
		st.drop = drop
	else
		st.drop = st.drop + ( drop - st.drop ) * M.Damp( dt, drop > st.drop and 0.06 or 0.15 )
	end

	st.height = max( bodyZ - st.drop + st.bounce, st.boxZ - IK.Config.maxdrop )
end

function IK.UpdateLean( ply, st, dt )
	local terrain, cfg = st.terrain, IK.Config

	-- Lean into the hill: forwards going up, a little backwards going down, and slightly
	-- towards the slope when walking across it. Uphill is always the way to lean.
	local climb = max( -1, min( 1, terrain.climb ) )
	local along = climb * ( climb > 0 and 0.1 or 0.06 )
	local sideX, sideY = -st.dirY, st.dirX
	local across = max( -1, min( 1, terrain.gradX * sideX + terrain.gradY * sideY ) ) * 0.08

	local moving = st.moving * terrain.active * cfg.lean
	local leanX, leanY = ( st.dirX * along + sideX * across ) * moving, ( st.dirY * along + sideY * across ) * moving

	local k = st.fresh and 1 or M.Damp( dt, 0.15 )
	st.leanX, st.leanY = st.leanX + ( leanX - st.leanX ) * k, st.leanY + ( leanY - st.leanY ) * k

	-- Holding something: arms must keep pointing where the player aims.
	local armed = isArmed( ply )
	st.steadyArms = st.steadyArms + ( ( armed and 1 or 0.3 ) - st.steadyArms ) * k

	-- Swing the arms further when climbing, opposite to the legs.
	local left, right = st.feet[ 1 ], st.feet[ 2 ]
	local stride = ( ( right.ax - left.ax ) * st.faceX + ( right.ay - left.ay ) * st.faceY ) / ( 26 * st.unit )
	local effort = armed and 0 or M.Smoothstep( 0.1, 0.6, terrain.climb ) * st.moving * terrain.active * cfg.arms
	st.armSwing = st.armSwing + ( max( -1, min( 1, stride ) ) * effort * 0.35 - st.armSwing ) * ( st.fresh and 1 or M.Damp( dt, 0.06 ) )
end

-- Where the bones of each group turn around: before and after the changes, plus the rotation.
local pivot, moved, rotation = {}, {}, {}
for group = 1, IK.GroupCount do
	pivot[ group ], moved[ group ], rotation[ group ] = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0, 1 }
end
IK.Pivot = pivot

-- How much of the lean each part of the body gets.
local share = {
	[ GROUP.PELVIS ] = 0.3, [ GROUP.SPINE ] = 0.5, [ GROUP.SPINE1 ] = 0.75, [ GROUP.SPINE2 ] = 1, [ GROUP.SPINE4 ] = 1,
	-- Neck and head stay level so the player keeps looking where they look.
	[ GROUP.NECK ] = 0.5, [ GROUP.HEAD ] = 0.1
}

-- Same for the hunch: little at the hips and more towards the shoulders, so the back gets round.
local hunchShare = {
	[ GROUP.PELVIS ] = 0.2, [ GROUP.SPINE ] = 0.35, [ GROUP.SPINE1 ] = 0.7, [ GROUP.SPINE2 ] = 1.1, [ GROUP.SPINE4 ] = 1.4,
	[ GROUP.NECK ] = 1, [ GROUP.HEAD ] = 0.3
}

-- Looking up and down is shared by neck and head.
local lookShare = { [ GROUP.NECK ] = 0.4, [ GROUP.HEAD ] = 1 }

-- Tilting sideways: the shoulders go against the hips.
local rollShare = {
	[ GROUP.PELVIS ] = 1, [ GROUP.SPINE ] = 0.4, [ GROUP.SPINE1 ] = -0.2, [ GROUP.SPINE2 ] = -0.6, [ GROUP.SPINE4 ] = -0.6,
	[ GROUP.NECK ] = -0.3, [ GROUP.HEAD ] = 0
}

-- Turning with the arms, also against the hips.
local twistShare = {
	[ GROUP.PELVIS ] = -0.15, [ GROUP.SPINE ] = 0, [ GROUP.SPINE1 ] = 0.15, [ GROUP.SPINE2 ] = 0.3, [ GROUP.SPINE4 ] = 0.3,
	[ GROUP.NECK ] = 0.1, [ GROUP.HEAD ] = 0
}

-- Sets the rotation of a group from how much of each movement it gets.
local function turn( st, group, weight, lean, hunch, roll, twist )
	local q = rotation[ group ]
	lean, hunch, roll, twist = lean * weight, ( hunch * st.hunch + ( lookShare[ group ] or 0 ) * st.look ) * weight, roll * st.roll * weight, twist * st.armSwing * weight
	q[ 1 ], q[ 2 ], q[ 3 ], q[ 4 ] = M.QuatVector(
		-st.leanY * lean - st.faceY * hunch + st.faceX * roll,
		st.leanX * lean + st.faceX * hunch + st.faceY * roll,
		-twist
	)
end

-- Moves a group along with the one it hangs from.
local function carry( group, parent )
	local p, from, to, q = pivot[ group ], pivot[ parent ], moved[ parent ], rotation[ parent ]
	local x, y, z = M.QuatRotate( q[ 1 ], q[ 2 ], q[ 3 ], q[ 4 ], p[ 1 ] - from[ 1 ], p[ 2 ] - from[ 2 ], p[ 3 ] - from[ 3 ] )
	local m = moved[ group ]
	m[ 1 ], m[ 2 ], m[ 3 ] = to[ 1 ] + x, to[ 2 ] + y, to[ 3 ] + z
end

local function store( st, group )
	local p, m, q = pivot[ group ], moved[ group ], rotation[ group ]
	M.SetPivotTransform( st.transforms[ group ], q[ 1 ], q[ 2 ], q[ 3 ], q[ 4 ], p[ 1 ], p[ 2 ], p[ 3 ], m[ 1 ], m[ 2 ], m[ 3 ] )
end

--[[
	Writes the transforms of the whole body and bends both legs under it, if there are any.
	Expects IK.Pivot to hold the animated positions of the bones.
]]
function IK.SolveBody( st, weight, legs )
	local rig = st.rig

	local p, m = pivot[ GROUP.PELVIS ], moved[ GROUP.PELVIS ]
	m[ 1 ], m[ 2 ], m[ 3 ] = p[ 1 ] + st.shiftX * weight, p[ 2 ] + st.shiftY * weight, p[ 3 ] + st.offset * weight
	turn( st, GROUP.PELVIS, weight, share[ GROUP.PELVIS ], hunchShare[ GROUP.PELVIS ], rollShare[ GROUP.PELVIS ], twistShare[ GROUP.PELVIS ] )
	store( st, GROUP.PELVIS )

	for group = GROUP.SPINE, GROUP.HEAD do
		if ( rig.bone[ group ] ) then
			turn( st, group, weight, share[ group ], hunchShare[ group ], rollShare[ group ], twistShare[ group ] )
			carry( group, rig.parent[ group ] )
			store( st, group )
		end
	end

	local steady = 1 - st.steadyArms
	for group = GROUP.CLAVICLE_L, GROUP.ARM_R do
		if ( rig.bone[ group ] ) then
			turn( st, group, weight, steady, steady, 0, 0.3 * steady )
			if ( group == GROUP.ARM_L or group == GROUP.ARM_R ) then
				-- Positive stride means the right foot is in front, which brings the left arm forward.
				local swing = ( group == GROUP.ARM_L and -1 or 1 ) * st.armSwing * weight
				local sx, sy, sz, sw = M.QuatAxis( -st.faceY, st.faceX, 0, swing )
				local q = rotation[ group ]
				q[ 1 ], q[ 2 ], q[ 3 ], q[ 4 ] = M.QuatMul( sx, sy, sz, sw, q[ 1 ], q[ 2 ], q[ 3 ], q[ 4 ] )
			end
			carry( group, rig.parent[ group ] )
			store( st, group )
		end
	end

	if ( not legs ) then return end

	local q = rotation[ GROUP.PELVIS ]
	for i = 1, 2 do
		local groups, foot = IK.LegGroups[ i ], st.feet[ i ]
		local hip = pivot[ groups.thigh ]
		hip[ 1 ], hip[ 2 ], hip[ 3 ] = foot.hx, foot.hy, foot.hz
		carry( groups.thigh, GROUP.PELVIS )
		local to = moved[ groups.thigh ]
		IK.SolveLeg( st, foot, groups, weight, to[ 1 ], to[ 2 ], to[ 3 ], q[ 1 ], q[ 2 ], q[ 3 ], q[ 4 ] )
	end
end

end

do -- cl_core
--[[
	Connects everything to the engine.

	The engine calls BuildBonePositions right after it has posed a model. At that point the bones
	hold the finished animation, including gestures and other addons' bone changes. We read them,
	adapt them to the ground and write them back, so weapons, hats and attachments follow along.

	This can happen several times per frame, and not always for all bones. To find out where a
	weapon goes the engine only needs the spine and an arm, and models that are drawn with less
	detail because they're further away get no feet. So the simulation runs once per frame, its
	result is applied every time, and bones that weren't posed are left alone.
]]

local M = IK.Math
local GROUP = IK.Group
local cfg = IK.Config
local pivot = IK.Pivot

local abs, max, min, sqrt = math.abs, math.max, math.min, math.sqrt

-- (looked up every time: while a hg.BonePass runs these are other functions, cl_bones.lua)
local ENT = FindMetaTable( "Entity" )
local function GetBoneMatrix( ent, bone ) return ENT.GetBoneMatrix( ent, bone ) end
local function SetBoneMatrix( ent, bone, matrix ) ENT.SetBoneMatrix( ent, bone, matrix ) end

local function newState()
	local st = {
		fresh = true,			-- nothing known about the past, start the simulation over
		appear = true,			-- just came into view, so don't fade in
		frame = -1, time = 0, weight = 0, viewDistance = 0,
		x = 0, y = 0, z = 0, lastZ = 0, dx = 0, dy = 0,
		carryX = 0, carryY = 0, carryZ = 0,		-- movement of the platform below the player
		dirX = 1, dirY = 0, faceX = 1, faceY = 0, speed = 0, moving = 0, airTime = 0,
		unit = 1,				-- size of the model, 1 for the HL2 playermodels
		stance = 1,				-- height of the hips compared to the leg length
		stepSize = 18,
		boxZ = 0, bodyZ = 0, drop = 0, height = 0, offset = 0,
		leanX = 0, leanY = 0, steadyArms = 1, armSwing = 0,
		pelvisHeight = 0, usualHeight = 0,		-- of the animation, over the player's position
		effort = 0,								-- how hard the ground is to walk on, 0 to 1
		beat = 0, beatSpeed = 0,				-- where the body is in its step: -1 is lowest, 1 is highest
		flex = 0, flexSpeed = 0,				-- the torso giving way, follows the beat a little later
		support = 0, supportSpeed = 0,			-- which foot carries the weight: 1 is left, -1 is right
		raise = 0, bounce = 0, look = 0, lookSpeed = 0, hunch = 0, roll = 0, shiftX = 0, shiftY = 0,
		feet = { IK.NewFoot( 1 ), IK.NewFoot( -1 ) },
		terrain = IK.NewTerrain(),
		transforms = {}, marks = {}
	}
	for group = 1, IK.GroupCount do st.transforms[ group ] = Matrix() end
	for i = 1, IK.MarkCount do st.marks[ i ] = { x = 0, y = 0, z = 0, changed = false } end
	return st
end

local output = Matrix()

local function readPosition( ply, bone )
	local matrix = GetBoneMatrix( ply, bone )
	if ( not matrix ) then return end
	local _, _, _, x, _, _, _, y, _, _, _, z = matrix:Unpack()
	return x, y, z
end

-- Notes where a bone is. Returns true if it's exactly where it was left last time.
local function look( st, index, x, y, z )
	local mark = st.marks[ index ]
	if ( mark.x == x and mark.y == y and mark.z == z ) then return true end
	mark.x, mark.y, mark.z, mark.changed = x, y, z, false
	return false
end

--[[
	Reads where the parts of the body are. Returns false if there's nothing new to work with.
	The engine often sets up only some of the bones, for example when another addon asks for the
	position of one. The others can't be read or written then, and GetBoneMatrix returns nothing.
	CopyBoneMatrix would be faster but doesn't tell, and a refused write is an error Lua can't catch.
]]
local function readBody( ply, st )
	local bones = st.rig.bone
	for group = GROUP.PELVIS, GROUP.ARM_R do
		local bone = bones[ group ]
		if ( bone ) then
			local x, y, z = readPosition( ply, bone )
			if ( x ) then
				local p = pivot[ group ]
				p[ 1 ], p[ 2 ], p[ 3 ] = x, y, z
			elseif ( group == GROUP.PELVIS ) then
				return false
			end
		end
	end

	local p = pivot[ GROUP.PELVIS ]
	st.pelvisStill = look( st, 1, p[ 1 ], p[ 2 ], p[ 3 ] )
	return not ( st.pelvisStill and st.marks[ 1 ].changed )
end

local function readLeg( ply, st, side, z )
	local rig, foot, groups = st.rig, st.feet[ side ], IK.LegGroups[ side ]

	local thigh = GetBoneMatrix( ply, rig.bone[ groups.thigh ] )
	if ( not thigh ) then return false end
	local r11, r12, r13, hx, r21, r22, r23, hy, r31, r32, r33, hz = thigh:Unpack()

	local calf = GetBoneMatrix( ply, rig.bone[ groups.calf ] )
	if ( not calf ) then return false end
	local c11, c12, c13, kx, c21, c22, c23, ky, c31, c32, c33, kz = calf:Unpack()

	local ankle = GetBoneMatrix( ply, rig.bone[ groups.foot ] )
	local fx, fy, fz, ax, ay, az, _ = 0, 0, 0, kx, ky, kz
	if ( ankle ) then fx, _, _, ax, fy, _, _, ay, fz, _, _, az = ankle:Unpack() end

	-- Written so it's also false for bones that were never posed and hold garbage.
	local ux, uy, uz, thighLength = M.Normalize( kx - hx, ky - hy, kz - hz )
	if ( not ( thighLength > 0.5 and thighLength < 500 ) ) then return false end
	local wx, wy, wz, calfLength = M.Normalize( ax - kx, ay - ky, az - kz )
	local plausible = calfLength > thighLength * 0.25 and calfLength < thighLength * 4

	-- The ankle is always in the same place relative to the calf, so we know where it has to be.
	local size = c11 * c11 + c21 * c21 + c31 * c31
	local offset = rig.ankle[ side ]
	if ( not offset ) then
		offset = { size > 0 and 0.93 * thighLength / sqrt( size ) or 0, 0, 0 }
		rig.ankle[ side ] = offset
	end
	local ox, oy, oz = offset[ 1 ], offset[ 2 ], offset[ 3 ]
	local ex, ey, ez = kx + c11 * ox + c12 * oy + c13 * oz, ky + c21 * ox + c22 * oy + c23 * oz, kz + c31 * ox + c32 * oy + c33 * oz

	-- A foot that stays behind while its calf moves wasn't posed.
	local calfStill, footStill = look( st, groups.calfMark, kx, ky, kz ), look( st, groups.footMark, ax, ay, az )
	local behind = footStill and ( foot.missing or not calfStill ) and abs( ax - ex ) + abs( ay - ey ) + abs( az - ez ) > 0.05
	foot.missing = not ankle or behind or not plausible

	if ( foot.missing ) then
		ax, ay, az = ex, ey, ez
		wx, wy, wz, calfLength = M.Normalize( ax - kx, ay - ky, az - kz )
		fx, fy, fz = c11 * 0.47 - c12 * 0.88, c21 * 0.47 - c22 * 0.88, c31 * 0.47 - c32 * 0.88 -- as if standing
	elseif ( size > 1e-4 ) then
		local x, y, z = ( ax - kx ) / size, ( ay - ky ) / size, ( az - kz ) / size
		offset[ 1 ], offset[ 2 ], offset[ 3 ] = x * c11 + y * c21 + z * c31, x * c12 + y * c22 + z * c32, x * c13 + y * c23 + z * c33
	end

	foot.hx, foot.hy, foot.hz, foot.kx, foot.ky, foot.kz, foot.ax, foot.ay, foot.az = hx, hy, hz, kx, ky, kz, ax, ay, az
	foot.hipHeight = hz - z
	foot.length = thighLength + calfLength
	foot.distance = sqrt( ( ax - hx ) ^ 2 + ( ay - hy ) ^ 2 + ( az - hz ) ^ 2 )

	-- The foot bone points at the ball of the foot.
	local toBall = 6.9 * foot.length / IK.ReferenceLeg
	fx, fy, fz = M.Normalize( fx, fy, fz )
	foot.bx, foot.by, foot.bz = ax + fx * toBall, ay + fy * toBall, az + fz * toBall

	--[[
		Find the axis the knee hinges around. It can be measured from the pose as long as the
		knee is bent. It never changes relative to the thigh bone, so remember it there for when
		the leg is straight.
	]]
	r11, r21, r31 = M.Normalize( r11, r21, r31 )
	r12, r22, r32 = M.Normalize( r12, r22, r32 )
	r13, r23, r33 = M.Normalize( r13, r23, r33 )

	if ( st.fresh ) then
		local lx, ly = -st.faceY, st.faceX
		foot.hingeX, foot.hingeY, foot.hingeZ = r11 * lx + r21 * ly, r12 * lx + r22 * ly, r13 * lx + r23 * ly
	end

	local cx, cy, cz = M.Cross( ux, uy, uz, wx, wy, wz )
	local nx, ny, nz, bend = M.Normalize( cx, cy, cz )
	local hingeX, hingeY, hingeZ = foot.hingeX, foot.hingeY, foot.hingeZ
	local gx, gy, gz = r11 * hingeX + r12 * hingeY + r13 * hingeZ, r21 * hingeX + r22 * hingeY + r23 * hingeZ, r31 * hingeX + r32 * hingeY + r33 * hingeZ

	local trust = M.Smoothstep( 0.06, 0.25, bend )
	if ( nx * gx + ny * gy + nz * gz < 0 ) then trust = 0 end -- bent the wrong way
	nx, ny, nz = M.Normalize( gx + ( nx - gx ) * trust, gy + ( ny - gy ) * trust, gz + ( nz - gz ) * trust )
	foot.nX, foot.nY, foot.nZ = nx, ny, nz

	if ( trust > 0.5 ) then
		local k = st.fresh and 1 or 0.2
		foot.hingeX = hingeX + ( r11 * nx + r21 * ny + r31 * nz - hingeX ) * k
		foot.hingeY = hingeY + ( r12 * nx + r22 * ny + r32 * nz - hingeY ) * k
		foot.hingeZ = hingeZ + ( r13 * nx + r23 * ny + r33 * nz - hingeZ ) * k
	end
	return true
end

-- Reads both legs. Returns false if the engine left them out.
local function readLegs( ply, st, z )
	local bones = st.rig.bone
	local lx, ly, lz = readPosition( ply, bones[ GROUP.THIGH_L ] )
	if ( not lx ) then return false end

	local still = look( st, 2, lx, ly, lz )
	st.legsMissing = still and ( st.legsMissing or not st.pelvisStill )
	if ( st.legsMissing ) then return false end

	if ( st.fresh ) then
		-- Which way the model faces is needed to know which way its knees bend.
		local rx, ry = readPosition( ply, bones[ GROUP.THIGH_R ] )
		if ( not rx ) then return false end
		st.faceX, st.faceY = M.Normalize( ly - ry, rx - lx, 0 )
	end
	return readLeg( ply, st, 1, z ) and readLeg( ply, st, 2, z )
end

-- After a teleport, or when a player hasn't been visible for a while, there's nothing to continue from.
local function lostTrack( ply, st, x, y, z )
	local dt = CurTime() - st.time
	if ( dt < -0.1 or dt > 0.3 ) then return true end

	local distance = sqrt( ( x - st.x ) ^ 2 + ( y - st.y ) ^ 2 + ( z - st.z ) ^ 2 )
	return distance > 80 and distance > 80 + ply:GetVelocity():Length() * abs( dt ) * 2
end

-- Things that make standing on the ground impossible or pointless.
local function canStand( ply )
	return ply:Alive() and ply:GetMoveType() == MOVETYPE_WALK and not ply:InVehicle() and ply:WaterLevel() < 2
end

local function updateFeet( st )
	IK.UpdateFoot( st, st.feet[ 1 ] )
	IK.UpdateFoot( st, st.feet[ 2 ] )
	st.feetFrame = st.frame
end

-- One step of the simulation. legs tells if there are legs to look at, they can also follow later.
local function advance( ply, st, pos, legs )
	local fresh = st.fresh
	local now = CurTime()
	local dt = max( 0, min( now - st.time, 0.1 ) )
	st.time = fresh and now or max( now, st.time )
	st.feetFrame = nil

	local x, y, z = pos:Unpack()
	st.dx, st.dy, st.lastZ = x - st.x, y - st.y, st.z
	st.x, st.y, st.z = x, y, z

	-- Follow lifts, trains and props the player is standing on.
	st.carryX, st.carryY, st.carryZ, st.groundMoves = 0, 0, 0, false
	local platform = st.groundEntity
	if ( platform and platform:IsValid() and not fresh ) then
		local carryX, carryY, carryZ = ( platform:LocalToWorld( st.platformLocal ) - st.platformPos ):Unpack()
		if ( abs( carryX ) + abs( carryY ) + abs( carryZ ) > 0.01 or platform:GetAngles() ~= st.platformAngles ) then
			st.carryX, st.carryY, st.carryZ, st.groundMoves = carryX, carryY, carryZ, true
		end
	end

	local left, right = st.feet[ 1 ], st.feet[ 2 ]
	if ( legs ) then
		local length = ( left.length + right.length ) * 0.5
		st.unit = length / IK.ReferenceLeg
		st.stance = ( ( left.hz + right.hz ) * 0.5 - min( left.az, right.az, left.bz, right.bz ) ) / length

		-- Facing, from the line between the hips. Smoothed because hips sway while walking.
		local faceX, faceY = M.Normalize( left.hy - right.hy, right.hx - left.hx, 0 )
		local k = fresh and 1 or M.Damp( dt, 0.1 )
		st.faceX, st.faceY = M.Normalize( st.faceX + ( faceX - st.faceX ) * k, st.faceY + ( faceY - st.faceY ) * k, 0 )
	end
	st.stepSize = max( 8, min( 40, ply.GetStepSize and ply:GetStepSize() or 18 ) ) -- (the server only knows it)

	local vx, vy, vz = ply:GetVelocity():Unpack()
	local speed = sqrt( vx * vx + vy * vy )
	st.speed = speed
	local moving = M.Smoothstep( 10, 50, speed )
	st.moving = fresh and moving or st.moving + ( moving - st.moving ) * M.Damp( dt, 0.08 )
	if ( speed > 15 ) then
		st.dirX, st.dirY = vx / speed, vy / speed
	elseif ( st.moving < 0.1 ) then
		st.dirX, st.dirY = st.faceX, st.faceY
	end

	-- Being off the ground for a moment is normal when running down stairs.
	if ( ply:OnGround() ) then
		st.airTime = 0
	else
		st.airTime = st.airTime + dt
	end
	st.grounded = st.airTime < 0.08 and ( st.airTime == 0 or vz < 100 )

	-- Fade in and out, so jumping, swimming or walking into the distance never causes a snap.
	-- Poses with the hips close to the ground, like rolling, sitting or crawling, are left alone.
	local goal = 0
	if ( st.grounded and canStand( ply ) and IK.Free( ply ) ) then
		goal = M.Smoothstep( 0.25, 0.45, st.stance ) * ( 1 - M.Smoothstep( cfg.distance * 0.85, cfg.distance, st.viewDistance ) )
	end
	st.weight = st.appear and goal or st.weight + ( goal - st.weight ) * M.Damp( dt, goal > st.weight and 0.08 or 0.1 )
	st.appear = false
	if ( st.weight < 0.005 ) then
		st.weight = 0
		st.fresh = true -- nothing to continue from later
		return
	end

	IK.UpdateTerrain( st, st.dirX, st.dirY, dt )
	if ( legs ) then updateFeet( st ) end
	st.pelvisHeight = pivot[ GROUP.PELVIS ][ 3 ] - z
	IK.UpdateBalance( ply, st, dt )
	IK.UpdateBodyHeight( st, dt )
	IK.UpdateLean( ply, st, dt )

	platform = st.newGroundEntity
	if ( platform and not platform:IsValid() ) then platform = nil end
	st.groundEntity = platform
	if ( platform ) then
		st.platformLocal, st.platformPos, st.platformAngles = platform:WorldToLocal( pos ), pos, platform:GetAngles()
	end

	st.fresh = false
end

local skip = {}

local function apply( ply, st, legs )
	local rig, transforms, marks = st.rig, st.transforms, st.marks
	local bones, groups = rig.bones, rig.groups

	for group = GROUP.THIGH_L, IK.GroupCount do skip[ group ] = not legs end
	if ( legs ) then
		for i = 1, 2 do
			local side = IK.LegGroups[ i ]
			skip[ side.foot ], skip[ side.ankle ] = st.feet[ i ].missing, st.feet[ i ].missing
		end
	end

	for i = 1, #bones do
		local group = groups[ i ]
		if ( not skip[ group ] ) then
			local bone = bones[ i ]
			local matrix = GetBoneMatrix( ply, bone )
			if ( matrix ) then
				output:Set( transforms[ group ] )
				output:Mul( matrix )
				SetBoneMatrix( ply, bone, output )

				local mark = marks[ i ]
				if ( mark ) then
					local _, _, _, x, _, _, _, y, _, _, _, z = output:Unpack()
					mark.changed = abs( x - mark.x ) + abs( y - mark.y ) + abs( z - mark.z ) > 0.01
					mark.x, mark.y, mark.z = x, y, z
				end
			end
		end
	end
end

function hg.StairsBody( ply )
	if ( not cvOn:GetBool() ) then ply.hgStairs = nil return end
	local viewDistance = ply:GetPos():Distance( EyePos() )
	local st = ply.hgStairs
	if ( not st ) then
		if ( viewDistance > cfg.distance ) then return end
		st = newState()
		ply.hgStairs = st
	end
	st.viewDistance = viewDistance
	if ( st.weight == 0 and viewDistance > cfg.distance ) then return end
	local boneCount = ply:GetBoneCount() or 0
	local rig = IK.GetRig( ply, boneCount )
	if ( not rig ) then return end
	if ( rig ~= st.rig ) then st.rig, st.fresh, st.appear = rig, true, true end

	local pos, frame = ply:GetPos(), FrameNumber()
	local x, y, z = pos:Unpack()
	local new = st.frame ~= frame or x ~= st.x or y ~= st.y or z ~= st.z
	if ( new and lostTrack( ply, st, x, y, z ) ) then st.fresh, st.appear = true, true end

	if ( not readBody( ply, st ) ) then return end
	local legs = readLegs( ply, st, z )

	if ( new ) then
		if ( st.fresh and not legs ) then return end -- needs to see everything once to get started
		st.frame = frame
		advance( ply, st, pos, legs )
	elseif ( legs and st.feetFrame ~= frame and st.weight > 0 ) then
		updateFeet( st )
	end
	if ( st.weight == 0 ) then return end

	-- Some animations carry the body away from the player's position. We don't know the ground there.
	local pelvis = pivot[ GROUP.PELVIS ]
	local away = sqrt( ( pelvis[ 1 ] - x ) ^ 2 + ( pelvis[ 2 ] - y ) ^ 2 ) / st.unit
	local weight = st.weight * ( 1 - M.Smoothstep( 24, 48, away ) )

	-- On level ground the animation is already right.
	st.offset = st.height - z
	-- your own camera sits on this body: it only comes down a little, and the back is left alone
	if ( ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() ) then
		st.offset = max( -5, min( 2, st.offset ) )
		st.leanX, st.leanY, st.hunch, st.look, st.roll, st.armSwing, st.shiftX, st.shiftY = 0, 0, 0, 0, 0, 0, 0, 0
	end
	local change = abs( st.offset ) + abs( st.leanX ) + abs( st.leanY ) + abs( st.armSwing )
		+ abs( st.hunch ) + abs( st.look ) + abs( st.roll ) + abs( st.shiftX ) + abs( st.shiftY )
	if ( legs ) then
		for i = 1, 2 do
			local foot = st.feet[ i ]
			IK.AimFoot( foot, z )
			change = change + abs( foot.tx - foot.ax ) + abs( foot.ty - foot.ay ) + abs( foot.tz - foot.az ) + abs( foot.pitch )
		end
	end
	if ( change * weight < 0.08 * st.unit ) then return end

	IK.SolveBody( st, weight, legs )
	apply( ply, st, legs )
end
-- What a player is walking on: "flat", "slope" or "stairs", then "up", "down", "across",
-- "standing" or "level", then the steepness (1 is 45 degrees).
function IK.GetTerrain( ply )
	local st = ply.hgStairs
	if ( not st ) then return "flat", "level", 0 end
	return st.terrain.type, st.terrain.direction, st.terrain.climb
end

end

