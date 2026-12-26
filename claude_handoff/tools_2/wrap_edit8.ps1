Go 'lua\homigrad\cl_bandage_wraps.lua' {
Sub-F 'child = s .. "_Forearm", from = 0.44, to = 0.72, r = 2.1 })' 'child = s .. "_Forearm", from = 0.44, to = 0.72, r = 2.1, round = 0.7 })'
Sub-F 'local function Turn(skin, c, n, wide, layer, fallback, seed, band)' '-- round: a sleeve that twists round the arm needs room all the way round (0..1)
local function Turn(skin, c, n, wide, layer, fallback, seed, band, round)'
Sub-F 'i * 7 + #name, z.band)' 'i * 7 + #name, z.band, not z.band and z.round)'
Sub-F '		local row, raw = {}, {}
' '		local row, raw = {}, {}
		local top = 0
		for j = 0, SEG - 1 do top = max(top, rad[j]) end
'
Sub-F '			if mid then rr = math.Clamp(' '			if round then rr = Lerp(round, rr, top) + 0.12 end
			if mid then rr = math.Clamp('
}