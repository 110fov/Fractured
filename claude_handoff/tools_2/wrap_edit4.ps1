Go 'lua\homigrad\sh_dress.lua' {
Sub-F '	view.angles.p = clamp(view.angles.p * (1 - 0.7 * s.w) + By(LOOK, s.zone) * s.w, -89, 89)' '	local p, y = view.angles.p * 0.3 + By(LOOK, s.zone), 0
	-- to where the hands are, a little above the middle of it
	local at = s.c and s.c.at
	if at and view.origin and s.info.arm then
		local to = (at - view.origin):Angle()
		p = clamp(math.NormalizeAngle(to.p) - 9, 12, 52)
		y = clamp(math.NormalizeAngle(to.y - view.angles.y), -32, 32) * 0.7
	end
	s.lookP = Lerp(1 - math.exp(-FrameTime() * 7), s.lookP or view.angles.p, p)
	s.lookY = Lerp(1 - math.exp(-FrameTime() * 7), s.lookY or 0, y)
	view.angles.p = clamp(Lerp(s.w, view.angles.p, s.lookP), -89, 89)
	view.angles.y = view.angles.y + s.lookY * s.w'
Sub-F '				local bite = mouth + fr.fwd * (rr + 0.7) + fr.right * (sgn * 0.8)' '				local bite = mouth + fr.fwd * (rr + 0.7) + fr.right * (sgn * 0.8)
				-- (through your own eyes it would fill the whole view up there)
				if ply == LocalPlayer() and EyePos():DistToSqr(mouth) < 12 * 12 then bite = bite + fr.fwd * 4 - fr.up * 4.5 + fr.right * (sgn * 1.5) end'
}