-- What the way somebody walks has to know about them, for everybody who looks at them:
-- a cut artery in a leg or a lot of pain (a limp, homigrad/cl_limp_pose.lua) and how far they
-- are out of breath (bent over, homigrad/cl_walk_pose.lua).
--   hg_LimpL, hg_LimpR   0-1, how bad that leg is
--   hg_Winded            0-1
local function Set(ply, key, v)
	v = math.Round(v, 1)
	if math.abs(ply:GetNWFloat(key, 0) - v) > 0.05 then ply:SetNWFloat(key, v) end
end

timer.Create("hg_walk_state", 0.4, 0, function()
	for _, ply in player.Iterator() do
		local org = ply.organism
		if not org or not ply:Alive() then
			Set(ply, "hg_LimpL", 0) Set(ply, "hg_LimpR", 0) Set(ply, "hg_Winded", 0)
		else
			local numb = (tonumber(org.analgesia) or 0) > 0.6
			local l = (tonumber(org.llegartery) or 0) > 0 and 0.85 or 0
			local r = (tonumber(org.rlegartery) or 0) > 0 and 0.85 or 0
			-- pain without a bad leg: one of them is favoured, always the same one
			local pain = numb and 0 or tonumber(org.pain) or 0
			local much = ply.hgPainLimp and 38 or 50
			ply.hgPainLimp = pain > much or nil
			if ply.hgPainLimp then
				ply.hgPainSide = ply.hgPainSide or (math.random(2) == 1 and "l" or "r")
				local k = math.Clamp(0.35 + (pain - 38) / 100, 0.35, 0.7)
				if ply.hgPainSide == "l" then l = math.max(l, k) else r = math.max(r, k) end
			else ply.hgPainSide = nil end
			Set(ply, "hg_LimpL", l) Set(ply, "hg_LimpR", r)
			local st = org.stamina
			local full = istable(st) and (tonumber(st.max) or tonumber(st.range)) or 180
			local left = istable(st) and (tonumber(st[1]) or full) / math.max(full, 1) or 1
			Set(ply, "hg_Winded", math.Clamp((0.5 - left) / 0.32, 0, 1))
		end
	end
end)