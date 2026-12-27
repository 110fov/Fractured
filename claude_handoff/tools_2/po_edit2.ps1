Go 'lua\homigrad\sh_pullout.lua' {
Sub-F '-- a fist round a handle: axis towards its end, the thumb to one of its two ends
local function Fist(fr, side, at, axis, st)' '-- a fist round a handle: axis towards its end, the thumb to one of its two ends
-- (r: how far the palm is from the middle of it)
local function Fist(fr, side, at, axis, st, r)'
Sub-F '	return H.PalmAngle(f, n), at - n * 1.15
end' '	return H.PalmAngle(f, n), at - n * (r or 1.15)
end
-- (cl_pullout_pose.lua)
PO.FindEntry, PO.BoneOf = FindEntry, BoneOf
function PO.Fist(...) H = H or hg.FracHands return Fist(...) end'
Sub-F '				st.shutL = 0.45		end
	end' '				-- a handful of them: open as it goes there, then the fingers dig in
				st.shutL = 0.25 + 0.5 * H.Ease((st.w - 0.7) / 0.3)
			end
			if PO.Brace then PO.Brace(ply, body, fr, st, entry) end
	end'
Cut-F '-- lean and drop for hg.BodyDip (cl_item_hands.lua): weight back into every tug' '	return (9 - 21 * (st.tug or 0)) * w, (2 + 2 * (st.tug or 0)) * w
end' '-- (PO.Body, the weight behind it: cl_pullout_pose.lua)'
Sub-F '		mk("FracPull", 24, 600)
		mk("FracPullS", 15, 500)' '		mk("FracPull", 40, 500, K.HEAD)
		mk("FracPullS", 15, 500)'
Cut-F '	local x, y = ScrW() / 2, ScrH() * 0.72' '	draw.SimpleText("walk away to let go", "FracPullS", x, y + U(46), col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)' '	local x, y = ScrW() / 2, ScrH() * 0.76
	local grip = clamp((CurTime() - ply:GetNWFloat("hg_pull_at", 0)) / 0.7, 0, 1)
	local strain = ply:GetNWFloat("hg_pull_strain", 0)
	local a = shown
	-- the word is painted over again as the grip comes back: whole, it is time to pull
	local jolt = math.exp(-math.max(CurTime() - ply:GetNWFloat("hg_pull_at", 0), 0) * 9)
	local jx, jy = math.sin(CurTime() * 47) * U(2.5) * strain, U(7) * jolt + math.cos(CurTime() * 41) * U(1.5) * strain
	K.Painted("PULL", "FracPull", x + U(22) + jx, y + jy, 1, math.max(grip, strain), a)
	K.Key(x - U(104) + jx * 0.4, y - U(13), "E", 255 * a, grip >= 1 or strain > 0)
	-- the thing itself: how much of it is still in there
	local out = body and body:GetNWFloat("hg_pull_out", 0) or 0
	shownOut = Lerp(1 - math.exp(-RealFrameTime() * 12), body and shownOut or 0, out)
	local w, by = U(210), y + U(40)
	K.Stroke(x - w / 2 - U(6), by - U(7), w * 1.06 * (1 - shownOut * 0.94), U(17), 1, 126, 20, 16, 235 * a)
	local slide = w * 0.5 * shownOut
	surface.SetDrawColor(214, 210, 200, 225 * a)
	surface.DrawRect(x - w / 2 + slide, by, w - slide, U(2))
	surface.DrawRect(x + w / 2 - U(1), by - U(5), U(2), U(12))
	surface.DrawRect(x + w / 2, by - U(1), U(34), U(4))
	col.a = 120 * a
	draw.SimpleText("hold to keep pulling, walk away to let go", "FracPullS", x, by + U(22), col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)'
Sub-F 'local shown, col = 0, Color(255, 255, 255)
hook.Add("HUDPaint", "hg_pullout"' 'local shown, shownOut, col = 0, 0, Color(255, 255, 255)
hook.Add("HUDPaint", "hg_pullout"'
}
Go 'lua\homigrad\cl_item_hands.lua' {
Sub-F '	local pull = ply.hgPull and hg.Pullout -- a weapon out of somebody (sh_pullout.lua)' '	-- a weapon out of somebody, or out of oneself (sh_pullout.lua, cl_pullout_pose.lua)
	local pull = hg.Pullout and hg.Pullout.Body and (ply.hgPull or ply:GetNWInt("hg_pull_id", 0) ~= 0) and hg.Pullout'
Sub-F '		local l, dr = pull.Body(ply)
		if l then lean, drop = lean + l, drop + dr end' '		local l, dr, tw, ro, sh, hd, hl, sf, su = pull.Body(ply)
		if l then
			lean, drop, twist, roll, across, nod, look = lean + l, drop + dr, twist + tw, roll + ro, across + sh, nod + hd, look + hl
			stepF, stepU = stepF + sf, stepU + su
		end'
}
Go 'lua\homigrad\fake\sh_render.lua' {
Sub-F '		if CLIENT and hg.MoveArms and not inGetup then pcall(hg.MoveArms, ent, ply, wep) end' '		if CLIENT and hg.MoveArms and not inGetup then pcall(hg.MoveArms, ent, ply, wep) end
		-- both hands on what is being pulled out of them (cl_pullout_pose.lua)
		if CLIENT and hg.Pullout and hg.Pullout.VictimHands then pcall(hg.Pullout.VictimHands, ent, ply) end'
}
Go 'lua\autorun\client\hg_pain_face_cl.lua' {
Sub-F '	-- a fury coming on (modes/beatdown/cl_beatdown_cam.lua)' '	-- a weapon being pulled out: both of them (homigrad/cl_pullout_pose.lua)
	if not out and hg.Pullout and hg.Pullout.Face then
		local list, open, shut = hg.Pullout.Face(ply)
		if list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.12 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = math.max(blinkHold or 0, shut or 0)
		end
	end

	-- a fury coming on (modes/beatdown/cl_beatdown_cam.lua)'
}