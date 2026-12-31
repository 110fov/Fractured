-- Blood trail that follows every flying gib (head pieces, limbs, meat balls).
-- The server sends the gib's entity index (hg.MakeGibBloodTrail); here each
-- tracked gib sheds the game's normal blood drops while it moves, so the
-- drops fall, splat and leave decals like any other blood.

local tracked = {}          -- [entIndex] = {until = time, last = pos}
local MAX_TRACKED = 40
local TRAIL_TIME = 3.5      -- seconds a piece keeps bleeding after spawning
local STEP = 0.05           -- emit interval

net.Receive("hg_gibtrail", function()
	local idx = net.ReadUInt(13)
	if table.Count(tracked) >= MAX_TRACKED then return end
	tracked[idx] = {untilT = CurTime() + TRAIL_TIME, born = CurTime()}
end)

local nextStep = 0
hook.Add("Think", "HG_GibBloodTrail", function()
	local now = CurTime()
	if now < nextStep then return end
	nextStep = now + STEP
	if not hg.addBloodPart then return end

	for idx, t in pairs(tracked) do
		local ent = Entity(idx)
		if now > t.untilT then
			tracked[idx] = nil
		elseif IsValid(ent) and not ent:IsDormant() then
			local pos = ent:WorldSpaceCenter()
			-- a head, an arm: there is a lot more in it, and it comes out of the cut
			local class = ent:GetClass()
			if class == "ent_hg_head" or class == "ent_hg_limb" then
				if not t.big then t.big = true t.untilT = t.born + 16 end
				pos = class == "ent_hg_head" and (ent.hgHeadS and ent.hgHeadS.cutAt or pos - ent:GetUp() * 4) or ent:GetPos()
				local v = t.last and (pos - t.last) / STEP
				local left = 1 - (now - t.born) / 16
				if v and v:LengthSqr() > 400 and v:LengthSqr() < 4000000 then
					hg.addBloodPart(pos + VectorRand(-1, 1), v * 0.3 + VectorRand(-12, 12), nil, 2.4, 2.4, false, false)
					if v:LengthSqr() > 22500 and left > 0.3 then hg.addBloodPart((pos + t.last) * 0.5, v * 0.2 + VectorRand(-14, 14), nil, 2, 2, false, false) end
				elseif math.random() < 0.35 * left then
					hg.addBloodPart(pos, VectorRand(-6, 6), nil, 1.7, 1.7, false, false)
				end
				t.last = pos
				continue
			end
			if t.last then
				local moved = pos - t.last
				local speed = moved:Length() / STEP
				if speed > 25 then
					-- moving: a drop or two along the flight path
					local vel = moved / STEP * 0.25
					hg.addBloodPart(pos + VectorRand(-1, 1), vel + VectorRand(-15, 15), nil, 2, 2, false, false)
					if speed > 200 then
						hg.addBloodPart((pos + t.last) * 0.5, vel + VectorRand(-15, 15), nil, 2, 2, false, false)
					end
				elseif math.random(4) == 1 then
					-- resting: a slow dribble
					hg.addBloodPart(pos, VectorRand(-5, 5), nil, 1.5, 1.5, false, false)
				end
			end
			t.last = pos
		end
	end
end)
