-- Who sees impact frames (cl_impact_frames.lua): only the one whose head it was.
--   blows to the head               sv_meleefeedback.lua
--   the head on the floor, a wall   fake/sv_head_impact_flash.lua
--   running into a wall, bullets    here
-- Only when the head is hit extremely hard: a stumble, a fall over your own feet or a punch
-- shows none. Beatdown keeps its own, for every blow (hg.InBeatdown).
util.AddNetworkString("hg_impactframes")

local CurTime, IsValid, clamp = CurTime, IsValid, math.Clamp
local cvSpeed = CreateConVar("hg_impactframes_speed", "480", FCVAR_ARCHIVE, "How fast a head has to hit something for impact frames (falling over is about 260, a fall from two floors 480)", 100, 2000)
local BLOW = 22 -- damage of one blow to the head: sledgehammers, maces, a ram, a crowbar, charged swings

function hg.InBeatdown()
	local r = CurrentRound and CurrentRound()
	return r and (r.name == "beatdown" or r.name == "overdrive") or false
end

-- the head against something at this speed: how strong the frames are, nothing below the limit
function hg.HardHeadHit(speed)
	local need = cvSpeed:GetFloat()
	if speed < need then return end
	return clamp(0.6 + 0.4 * (speed - need) / need, 0.6, 1)
end

function hg.HardHeadBlow(dmg, blunt, weight, fists)
	if fists or dmg < BLOW or not (blunt or weight >= 1) then return end
	return clamp(0.6 + 0.4 * (dmg - BLOW) / 26, 0.6, 1)
end

function hg.ImpactFrames(ply, k, dir)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	local org = ply.organism
	if org and org.otrub then return end
	k = clamp(k, 0, 1)
	local now = CurTime()
	-- one blow is reported from more than one place
	if now < (ply.hgFramesNext or 0) and k <= (ply.hgFramesK or 0) + 0.15 then return end
	ply.hgFramesNext, ply.hgFramesK = now + 0.22, k
	net.Start("hg_impactframes")
	net.WriteFloat(k)
	net.WriteNormal(isvector(dir) and dir:GetNormalized() or vector_origin)
	net.Send(ply)
end

hook.Add("HomigradDamage", "hg_impactframes", function(victim, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_HEAD or not dmgInfo or not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST) then return end
	local ply = victim
	if IsValid(ply) and not ply:IsPlayer() then ply = hg.RagdollOwner and hg.RagdollOwner(ply) end
	-- an explosion far off barely ruffles the hair
	if dmgInfo:IsDamageType(DMG_BLAST) and dmgInfo:GetDamage() < 40 and not hg.InBeatdown() then return end
	hg.ImpactFrames(ply, 1, dmgInfo:GetDamageForce())
end)

-- full speed into a wall, face first
local tr = { mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4), mask = MASK_PLAYERSOLID }
hook.Add("FinishMove", "hg_wall_bump", function(ply, mv)
	local v = mv:GetVelocity()
	local was = ply.hgBumpVel
	ply.hgBumpVel = v
	if not was or (ply.hgBumpNext or 0) > CurTime() or ply:GetMoveType() ~= MOVETYPE_WALK or not ply:Alive() or ply:InVehicle() or IsValid(ply.FakeRagdoll) then return end
	local lost = Vector(was.x - v.x, was.y - v.y, 0)
	local l = lost:Length()
	if l < 215 then return end
	lost:Mul(1 / l)
	-- did the head get there too, or only the knees
	tr.start = ply:EyePos()
	tr.endpos = tr.start + lost * 30
	tr.filter = ply
	local hit = util.TraceHull(tr)
	if not hit.Hit or hit.StartSolid or hit.HitNormal:Dot(lost) > -0.6 then return end
	ply.hgBumpNext = CurTime() + 1.5
	local k = clamp((l - 170) / 330, 0.15, 0.9)
	local hard = hg.InBeatdown() and k or hg.HardHeadHit(l)
	if hard then hg.ImpactFrames(ply, hard, lost) end
	ply:ViewPunch(Angle(-9 * k, 0, math.Rand(-6, 6) * k))
	ply:EmitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", 68, math.random(92, 104), 0.5 + 0.5 * k)
	local org = ply.organism
	if org then
		org.painadd = (org.painadd or 0) + 6 * k
		org.disorientation = math.max(org.disorientation or 0, 1.4 * k)
	end
end)