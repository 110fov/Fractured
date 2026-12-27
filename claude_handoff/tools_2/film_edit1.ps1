Go 'lua\advancedblood\client\cl_filmdraw.lua' {
Sub-F '	if h == keep then
		for i = 0, n - 1 do keep[i] = nil end
	end
	D.stats.kept = (D.stats.kept or 0) + 1
	ABL.Prof.Add("sub.body.film.bones", SysTime() - t0)
end' '	D.stats.kept = (D.stats.kept or 0) + 1
	ABL.Prof.Add("sub.body.film.bones", SysTime() - t0)
	return h, n
end'
Sub-F '	if hand and D.cvBones:GetBool() then KeepBones(ent) end
	local n = ch.slotCount' '	local bones, boneN
	if hand and D.cvBones:GetBool() then bones, boneN = KeepBones(ent) end
	local n = ch.slotCount'
Sub-F '		if any then
			ent:DrawModel()
			D.stats.passes = D.stats.passes + 1' '		if any then
			-- (the engine sets them up anew between two drawings: the second layer of the liquid
			-- then hung in the air beside an arm that was held up)
			if bones and p > 1 then
				ent:SetupBones()
				for i = 0, boneN - 1 do
					local m = bones[i]
					if m then ent:SetBoneMatrix(i, m) end
				end
			end
			ent:DrawModel()
			D.stats.passes = D.stats.passes + 1'
Sub-F '	for i = 0, n - 1 do
		local name = saved[i]
		ent:SetSubMaterial(i, (name and name ~= "") and name or nil)
	end
	render.SetColorModulation(cr, cg, cb)' '	for i = 0, n - 1 do
		local name = saved[i]
		ent:SetSubMaterial(i, (name and name ~= "") and name or nil)
	end
	if bones == keep then
		for i = 0, boneN - 1 do keep[i] = nil end
	end
	render.SetColorModulation(cr, cg, cb)'
}