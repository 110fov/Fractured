-- Leaning left and right (+alt2 / +alt1).
--
-- Which way somebody leans is decided once, on the server, the moment the key goes down,
-- and everybody gets just that: left, right or not. The movement itself is a spring that
-- runs on every frame on every computer, so it starts at once, comes to rest without a
-- jerk and looks the same for the others as for yourself. ply.lean: + left, - right, up to
-- 1.3, as it always was; hg.LeanBones (weapons/homigrad_base/sh_anim.lua) bends the body.
-- Both keys together: the one pressed last counts. A wall beside the head stops the lean
-- where the wall is.

hg = hg or {}

local MOST = 1.3
local IsValid, CurTime, clamp, abs, min = IsValid, CurTime, math.Clamp, math.abs, math.min

-- 1 left, -1 right, 0 none
local function Wants(ply)
	if IsValid(ply.FakeRagdoll) and not IsValid(ply:GetNWEntity("FakeRagdollOld")) and not (hg.RagdollCombatInUse and hg.RagdollCombatInUse(ply)) then
		-- lying there: the move keys tip them over
		local l, r = ply:KeyDown(IN_MOVERIGHT) or ply:KeyDown(IN_ALT2), ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_ALT1)
		return l and not r and 1 or r and not l and -1 or 0
	end
	local l, r = ply:KeyDown(IN_ALT2), ply:KeyDown(IN_ALT1)
	if l and r then
		-- the newer one
		if not ply.hgLeanBoth then ply.hgLeanBoth = ply.hgLeanWas == 1 and -1 or 1 end
		return ply.hgLeanBoth
	end
	ply.hgLeanBoth = nil
	ply.hgLeanWas = l and 1 or r and -1 or 0
	return ply.hgLeanWas
end

local room = { mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4), mask = MASK_SOLID }
-- how far there is room for the head on that side, 0..1
local function Room(ply, side, now)
	if side == 0 then ply.hgLeanRoom = 1 return 1 end
	if now < (ply.hgLeanLook or 0) and ply.hgLeanSide == side then return ply.hgLeanRoom or 1 end
	ply.hgLeanLook, ply.hgLeanSide = now + 0.08, side
	if IsValid(ply.FakeRagdoll) or ply:InVehicle() then ply.hgLeanRoom = 1 return 1 end
	local from = ply:EyePos() - Vector(0, 0, 6)
	local dir = Angle(0, ply:EyeAngles().y, 0):Right() * -side
	room.start, room.endpos = from, from + dir * 20
	room.filter = ply
	local tr = util.TraceHull(room)
	-- (somebody standing there does not count as a wall)
	local free = tr.Hit and not tr.StartSolid and not (IsValid(tr.Entity) and (tr.Entity:IsPlayer() or tr.Entity:IsRagdoll())) and tr.Fraction or 1
	ply.hgLeanRoom = clamp((free - 0.1) / 0.9, 0, 1)
	return ply.hgLeanRoom
end

local function Move(ply, want, dt, now)
	local x, v = ply.lean or 0, ply.hgLeanV or 0
	if want == 0 and x == 0 and v == 0 then return end
	local goal = want * MOST * Room(ply, want, now)
	-- in at a steady pace, back a little quicker; slower with a lot to carry
	local w = (want ~= 0 and 11.5 or 14) * clamp(ply:GetNetVar("leanSpeedMul", 1), 0.4, 1.5) * clamp((ply.weightmul or 1) ^ 0.5, 0.65, 1)
	dt = min(dt, 0.25)
	while dt > 0 do
		local h = min(dt, 1 / 90)
		-- a spring that never swings past its goal
		v = v + ((goal - x) * w * w - 2 * w * v) * h
		x = x + v * h
		dt = dt - h
	end
	if want == 0 and abs(x) < 0.004 and abs(v) < 0.05 then x, v = 0, 0 end
	ply.lean, ply.hgLeanV = x, v
end

if SERVER then
	hook.Add("Player Think", "hg_lean", function(ply, now, dt)
		if not ply:Alive() or not ply.organism then return end
		local want = Wants(ply)
		if ply.hgLeanSent ~= want then
			if want ~= 0 and (ply.hgLeanSent or 0) ~= want and not IsValid(ply.FakeRagdoll) and ply.organism.stamina then
				local st = ply.organism.stamina
				st.subadd = 0.85 * math.max((st[1] or 0) / math.max(st.range or 180, 1), 0.85)
			end
			ply.hgLeanSent = want
			ply:SetNWInt("hgLean", want)
		end
		Move(ply, want, dt * game.GetTimeScale(), now)
		-- the hitboxes lean along; ten times a second is enough for that
		if ply.lean and (ply.lean ~= 0 or ply.hgLeanBent) and now >= (ply.hgLeanBones or 0) then
			ply.hgLeanBones, ply.hgLeanBent = now + 0.1, ply.lean ~= 0
			if hg.LeanBones then hg.LeanBones(ply, dt) end
		end
	end)
	hook.Add("PlayerSpawn", "hg_lean", function(ply) ply.lean, ply.hgLeanV = 0, 0 end)
	return
end

hook.Remove("HUDPaint", "leanin") -- (smoothed it a second time, from an older sh_utility.lua)
hook.Add("Think", "hg_lean", function()
	local ply = LocalPlayer()
	if IsValid(ply) and not ply:Alive() then ply.lean, ply.hgLeanV, lean_lerp = 0, 0, 0 end
end)

hook.Add("Player Think", "hg_lean", function(ply, now, dt)
	local own = ply == LocalPlayer()
	-- your own keys, not the answer of the server
	local want = own and ply.organism and Wants(ply) or own and 0 or ply:GetNWInt("hgLean", 0)
	Move(ply, want, dt * game.GetTimeScale(), now)
	if own then lean_lerp = ply.lean or 0 end
	if not ply.lean or ply.lean == 0 and not ply.hgLeanBent then return end
	ply.hgLeanBent = ply.lean ~= 0
	if hg.LeanBones then hg.LeanBones(ply, dt, want ~= 0) end
end)