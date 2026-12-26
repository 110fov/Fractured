Go 'lua\homigrad\cl_frac_hands.lua' {
Sub-F '	wrist = H.Reach(fr, cut, wrist, 20)
	local pole = fr[cut] + right * (s * 6) - up * 17 + fwd * 1.5' '	-- (bent over it your own eyes would look over the top of it)
	if ply == LocalPlayer() and GetViewEntity() == ply then wrist = wrist + up * 3.6 + fwd * 1.6 end
	wrist = H.Reach(fr, cut, wrist, 20)
	local pole = fr[cut] + right * (s * 6) - up * 17 + fwd * 1.5'
}