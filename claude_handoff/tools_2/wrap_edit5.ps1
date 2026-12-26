Go 'lua\homigrad\cl_bandage_wraps.lua' {
Sub-F 'local function Solid(m, name, turns, ph, soaked)' 'local function Solid(m, name, turns, ph, sp)'
Sub-F '	ph = floor(ph) % 8
	local key = name .. turns .. "/" .. ph' '	ph, sp = floor(ph) % 8, floor(sp) % 8
	local key = name .. turns .. "/" .. ph .. "/" .. sp'
Sub-F 'local mat = W.Blood[1 + ph % 2]
			local spot = (ph / 8 + 0.06) % 1' 'local mat = W.Blood[1 + sp % 2]
			local spot = sp / 8'
Sub-F 'function W.Part(ent, name, turns, phase, soak, base, tape)' 'function W.Part(ent, name, turns, phase, soak, base, tape, spot)'
Sub-F 'local mat = W.Blood[1 + floor(phase * 8 + 0.5) % 2]
		local spot, total = (phase + 0.06) % 1, math.ceil(turns)' 'spot = spot or phase
		local mat = W.Blood[1 + floor(spot * 8 + 0.5) % 2]
		local total = math.ceil(turns)'
Sub-F 'who.hgWrapPhase[zone] or id * 3 + #zone' 'who.hgWrapPhase[zone] or id * 3 + #zone
			local sp = who.hgWrapSpot and who.hgWrapSpot[zone] or ph + 1'
Sub-F 'local s = Solid(model, zone, turns, ph)' 'local s = Solid(model, zone, turns, ph, sp)'
}
Go 'lua\homigrad\sh_dress.lua' {
Sub-F '					who.hgWrapPhase[s.zone] = s.phase * 8' '					who.hgWrapPhase[s.zone] = s.phase * 8
					-- where it bleeds: on the side that faces him, and whoever stands before him
					local at = s.c.at
					local out = (s.target == ply and Mouth(s.c) - at or s.c.fr.mid - at):GetNormalized() * 8
					if s.target == ply then out = out + s.c.fr.fwd * (s.info.arm and 2 or 9) else out = out + s.c.fr.up * 5 end
					s.spot = math.floor(W.PhaseOf(m, rings, at + out) * 8 + 0.5) % 8 / 8
					who.hgWrapSpot = who.hgWrapSpot or {}
					who.hgWrapSpot[s.zone] = s.spot * 8'
Sub-F 's.f > 0.68 and (s.f > 0.96 and 1 or 0.5) or 0)' 's.f > 0.68 and (s.f > 0.96 and 1 or 0.5) or 0, s.spot)'
Sub-F '			local rip, pat = K(s.f, 0.26, 0.42), K(s.f, 0.4, 0.66) * (1 - K(s.f, 1.16, FIN))
			if holds then
				local rest = fr.mid + fr.fwd * 10 + fr.right * (sgn * 8.5) - fr.up * 12' '			local rip, pat = K(s.f, 0.26, 0.42), K(s.f, 0.4, 0.66) * (1 - K(s.f, 1.16, FIN))
			local rest = fr.mid + fr.fwd * 10 + fr.right * (sgn * 8.5) - fr.up * 12
			if one then rip, pat = K(s.f, 0.2, 0.36), K(s.f, 0.44, 0.68) * (1 - K(s.f, 1.16, FIN)) end
			if holds and not (one and s.f > 0.42) then'
Sub-F '			else
				local tap = 1.6 *' '			else
				if one then
					-- (the roll is put away first, the same hand comes back with the tape)
					palm, n, f, holder = rest + fr.right * (sgn * rr * 0.85), -fr.right * sgn, fr.fwd, nil
					s.put = true
				end
				local tap = 1.6 *'
Sub-F '	if s.shears then D.DrawShears(s) end
	if not m then return true end' '	if s.shears then D.DrawShears(s) end
	if not m or s.put then return true end'
}