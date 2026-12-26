Go 'lua\homigrad\cl_artery_decals.lua' {
Sub-F '	if not hg_artery_decals:GetBool() then return end
	for _, ply in player.Iterator() do' '	if not hg_artery_decals:GetBool() then return end
	-- (blood detail at maximum: the blood itself runs over the body there, these lay on top of it)
	if hg.MaxBlood and hg.MaxBlood() then return end
	for _, ply in player.Iterator() do'
Sub-F '			if wounds then
				for i = 1, #wounds do' '			-- (healed: the next cut there is painted again)
			local had = AD.done[body]
			if had and not body:IsDormant() then
				for key in pairs(had) do
					local still = false
					for i = 1, wounds and #wounds or 0 do if istable(wounds[i]) and tostring(wounds[i][7]) == key then still = true break end end
					if not still then had[key] = nil end
				end
			end
			if wounds then
				for i = 1, #wounds do'
Sub-F '						local key = tostring(w[7]) .. "@" .. tostring(w[5])' '						-- (w[5] is the time it last bled, not when it was cut: with it in the key the
						-- mark was painted anew several times a second, through the arm onto the hip)
						local key = tostring(w[7])'
}
Go 'lua\weapons\homigrad_base\sh_bullet.lua' {
Sub-F '		if not IsValid(ent) or ent:IsDormant() then return end
		-- the decal guard' '		if not IsValid(ent) or ent:IsDormant() then return end
		-- (blood detail at maximum draws the hole itself, where the arm is seen to be)
		if hg.MaxBlood and hg.MaxBlood() then return end
		-- the decal guard'
}
Go 'lua\autorun\sh_neck_slash.lua' {
Sub-F '            if hits > 0 then
                ND.Stamp(body, pos - axis * 4.5' '            -- (not with blood detail at maximum: there it runs down by itself)
            if hits > 0 and not (hg.MaxBlood and hg.MaxBlood()) then
                ND.Stamp(body, pos - axis * 4.5'
}