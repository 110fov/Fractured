Go 'lua\homigrad\sh_pullout.lua' {
Sub-F '-- E on it: a small weapon is taken with the right hand while the left one holds the person
-- up by the side; a spear or a big axe is taken with both. Every E is a tug: it comes out
-- a bit, the person is jerked along with it, it hurts them and bleeds. Pulled again too
-- early the grip is not there yet and it hardly moves. Walking away lets go of it.' '-- E on it: a small weapon is taken with the right hand while the left one holds the person
-- up by the side; a spear or a big axe is taken with both. Every E is a heave: in to it, then
-- the whole weight thrown back. It comes out a bit, the person is dragged along with it, it
-- hurts them and bleeds. Pulled again too early the grip is not there yet and it hardly
-- moves. E held keeps the strain on it. Walking away lets go of it.
-- Somebody awake holds on to it with both hands and fights it: fake/sv_pullout_victim.lua
-- (the body), cl_pullout_pose.lua (the hands, both faces, the way the one pulling moves).'
Sub-F '	h:Normalize()
	return h
end

-- the place on its handle' '	h:Normalize()
	return h
end
PO.Hang = Hang

-- the place on its handle'
Sub-F '	local function Clear(ply, body)
		if IsValid(ply) then
			ply:SetNWEntity("hg_pull_on", NULL)
			ply:SetNWBool("hg_pull_low", false)
		end
		if IsValid(body) then body:SetNWInt("hg_pull_id", 0) end
	end' '	local function Clear(ply, body)
		if IsValid(ply) then
			ply:SetNWEntity("hg_pull_on", NULL)
			ply:SetNWBool("hg_pull_low", false)
			ply:SetNWFloat("hg_pull_strain", 0)
		end
		if IsValid(body) then body:SetNWInt("hg_pull_id", 0) body:SetNWBool("hg_pull_awake", false) end
	end'
Sub-F '		pulls[ply] = nil
		Clear(ply, st.body)
		local org = IsValid(st.body) and OrgOf(st.body)' '		pulls[ply] = nil
		st.over = CurTime()
		Clear(ply, st.body)
		local org = IsValid(st.body) and OrgOf(st.body)'
Sub-F '			tugs = 0, deep = PO.Deep(entry),
		}' '			tugs = 0, deep = PO.Deep(entry), strain = 0,
		}
		ply:SetNWFloat("hg_pull_heave", 0)
		ply:SetNWFloat("hg_pull_strain", 0)
		body:SetNWFloat("hg_pull_jerk", 0)
		body:SetNWBool("hg_pull_awake", Awake(body) ~= nil)'
Sub-F '		if body:IsPlayer() then
			body:SetVelocity(dir * 70 * power)
			return
		end' '		if body:IsPlayer() then
			body:SetVelocity(Vector(dir.x, dir.y, 0) * 110 * power)
			return
		end'
Sub-F '		Force(body, body:IsPlayer() and 0 or body:TranslateBoneToPhysBone(bone), st.entry.Two and (out + UP * 0.35):GetNormalized() or (out + (ply:EyePos() - pos):GetNormalized()):GetNormalized(), power)' '		-- (not one shove: the weight goes into it and comes off it again, Think below)
		st.power = power
		st.yank = { at = now, power = power, bone = body:IsPlayer() and 0 or body:TranslateBoneToPhysBone(bone), dir = st.entry.Two and (out + UP * 0.35):GetNormalized() or (out + (ply:EyePos() - pos):GetNormalized()):GetNormalized() }
		body:SetNWFloat("hg_pull_jerk", now)
		body:SetNWFloat("hg_pull_hard", power)'
Sub-F '		if free then
			st.free = now
			ply:SetNWFloat("hg_pull_free", now)
		end
	end' '		if free then
			st.free = now
			ply:SetNWFloat("hg_pull_free", now)
		end
	end

	-- E: in to it first, the pull comes a moment later
	local WIND, YANK = 0.17, 0.26
	local function Heave(ply, st)
		local now = CurTime()
		if st.free or st.heave or now - st.at < 0.45 or now - st.last < 0.18 then return end
		st.heave = now
		ply:SetNWFloat("hg_pull_heave", now)
		ply:SetNWInt("hg_pull_count", st.tugs)
	end

	-- the weight of the one pulling, spread over the time it takes
	local function Weight(ply, st, now, dt)
		local body, y = st.body, st.yank
		if y then
			local x = (now - y.at) / YANK
			if x >= 1 then st.yank = nil
			else Force(body, y.bone, y.dir, y.power * math.sin(math.sqrt(x) * math.pi) * 2 * dt / YANK) end
		end
		-- held: leaning back on it with everything, trembling, a hair at a time
		local on = st.use and st.tugs > 0 and not st.heave and now - st.last > 0.4 and not st.free
		st.strain = math.Approach(st.strain, on and 1 or 0, dt * (on and 2.4 or 5))
		local shown = math.Round(st.strain, 1)
		if shown ~= st.shown then st.shown = shown ply:SetNWFloat("hg_pull_strain", shown) end
		if st.strain > 0.2 then
			local org = ply.organism
			local arms = org and 1 - 0.35 * clamp(math.max(org.larm or 0, org.rarm or 0), 0, 1) or 1
			st.out = math.min(st.out + dt * 0.22 * st.strain * arms / st.entry.Need, 0.995)
			st.last = math.max(st.last, now - 1.3)
			if org and org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + 2.4 * dt * st.strain end
			local pos, _, out, bone = PO.Wound(body, st.entry)
			if pos then Force(body, body:IsPlayer() and 0 or body:TranslateBoneToPhysBone(bone), out, st.strain * dt * (1 + 0.8 * math.sin(now * 23))) end
			local vorg, owner = OrgOf(body), OwnerOf(body)
			if vorg and owner and owner:Alive() then vorg.painadd = (vorg.painadd or 0) + 5 * dt * st.strain end
			if now > (st.told or 0) then st.told = now + 0.15 body:SetNWFloat("hg_pull_out", math.min(st.out, 1)) end
		end
	end

	-- the hands close on them: they feel it
	local function Grab(ply, st, now)
		st.grabbed = true
		local body = st.body
		local pos, _, _, bone = PO.Wound(body, st.entry)
		if not pos then return end
		body:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 62, math.random(92, 108), 0.55)
		if not st.entry.Two then Force(body, body:IsPlayer() and 0 or body:TranslateBoneToPhysBone(bone), (ply:EyePos() - pos):GetNormalized(), 0.45) end
		ply:ViewPunch(Angle(1.4, rand(-0.6, 0.6), 0))
	end'
Sub-F '		pulls[ply] = nil
		Clear(ply, body)
		ply.hgPullNext = CurTime() + 0.4' '		pulls[ply] = nil
		st.over, st.clear = CurTime(), true
		Clear(ply, body)
		ply.hgPullNext = CurTime() + 0.4'
Sub-F '+ st.deep * math.min(st.out, 1))
		-- as high' '+ st.deep * math.min(st.out, 1) + (st.tugs > 0 and 5 * math.exp(-(CurTime() - st.last) * 5) or 0))
		-- (the left hand pushes them off while the right one pulls)
		-- as high'
Sub-F '				body:SetNWInt("hg_pull_id", st.entry.PullId)
				if IsValid(ply)' '				body:SetNWInt("hg_pull_id", st.entry.PullId)
				st.awakeAt = nil
				if IsValid(ply)'
Sub-F '				if st.tug then
					st.tug = nil
					Tug(ply, st)
				end' '				if st.tug then
					st.tug = nil
					Heave(ply, st)
				end
				if st.heave and now - st.heave >= WIND then
					st.heave = nil
					Tug(ply, st)
				end
				if not st.grabbed and now - st.at > 0.32 then Grab(ply, st, now) end
				Weight(ply, st, now, FrameTime())
				-- awake: they hold on to it and fight
				if now > (st.awakeAt or 0) then
					st.awakeAt = now + 0.2
					local awake = Awake(body) ~= nil
					if body:GetNWBool("hg_pull_awake", false) ~= awake then body:SetNWBool("hg_pull_awake", awake) end
					if awake and PO.Fight then PO.Fight(body, st) end
				end'
Sub-F '				if now - st.free > 0.3 then Take(ply, st) end' '				Weight(ply, st, now, FrameTime())
				if now - st.free > 0.3 then Take(ply, st) end'
}