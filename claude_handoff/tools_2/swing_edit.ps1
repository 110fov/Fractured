Go 'lua\advancedblood\client\cl_emission.lua' {
Sub-F '	local wvx, wvy, wvz = wd.vx, wd.vy, wd.vz
	local ox, oy, oz = x + nx * 0.35, y + ny * 0.35, z + nz * 0.35
' '	local wvx, wvy, wvz = wd.vx, wd.vy, wd.vz
	local ox, oy, oz = x + nx * 0.35, y + ny * 0.35, z + nz * 0.35

	-- (fractured, blood detail at maximum: a limb that is swung throws its blood off. By how fast
	-- the place moves against the rest of the body: a punch, a sprint, a fall, a jerk of pain)
	if C.Wound.swing and src.body then
		local bv = src.body:GetVelocity()
		local rx, ry, rz = wvx - bv.x, wvy - bv.y, wvz - bv.z
		local rel = sqrt(rx * rx + ry * ry + rz * rz)
		if rel > 55 then
			local k = min((rel - 55) / 260, 1)
			wd.swingAcc = min((wd.swingAcc or 0) + (0.12 + min(flow, 5) * 0.5) * k * 2.4 * dt * C.Wound.swing, 0.5)
			local dv = wd.swingV or 0.02
			if wd.swingAcc > dv and now >= (wd.swingT or 0) then
				wd.swingAcc, wd.swingT = wd.swingAcc - dv, now + 0.02
				wd.swingV = rng:Range(0.012, 0.045)
				-- they fly on the way the limb was going, a little apart
				local s = rng:Range(0.8, 1.15)
				local j = rel * 0.09
				local d = Drops.Spawn(ox, oy, oz, bv.x + rx * s + nx * 9 + rng:Range(-j, j), bv.y + ry * s + ny * 9 + rng:Range(-j, j), bv.z + rz * s + nz * 9 + rng:Range(-j, j), dv, src, 0, 0)
				Drops.Link(d, wd, "swing")
			end
		else
			wd.swingAcc = (wd.swingAcc or 0) * (1 - min(dt * 2, 1))
		end
	end
'
}
Go 'lua\homigrad\cl_max_blood.lua' {
Sub-F '	Body = { maxPerSource = 24 },' '	Body = { maxPerSource = 24, flingAccel = 2900 },'
Sub-F 'Wound = { maxRecords = 160,' 'Wound = { swing = 1, maxRecords = 160,'
}