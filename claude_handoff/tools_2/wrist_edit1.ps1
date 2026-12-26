Go 'lua\homigrad\cl_frac_hands.lua' {
Cut-F '	-- one slow breath and a faint shiver, shared by both hands so the grip never slides' '			thumb = other == "R" and THUMB_GRIP * wGrip or nil })
	end
end' '	local sq = Squeeze(ply)
	-- a breath that comes in pieces and a shiver, shared by both hands so the grip never slides
	local shake = up * (math.sin(now * 2.3) * 0.26 + math.sin(now * 23) * (0.05 + 0.05 * sq))
		+ right * (math.sin(now * 19 + 1) * (0.05 + 0.06 * sq))
	-- it is torn up when it happens, then drawn in to the belly and held there
	local jerk = math.sin(math.Clamp(ease / 0.55, 0, 1) * math.pi)

	local wrist = fr.mid + fwd * (11.4 - 1.3 * sq + 1.5 * jerk) - up * (6.4 - 0.7 * sq - 3.2 * jerk) + right * (s * 1.1) + shake
	wrist = H.Reach(fr, cut, wrist, 20)
	local pole = fr[cut] + right * (s * 6) - up * 17 + fwd * 1.5
	-- the direction the forearm then has
	local fore = (wrist - H.Elbow(ply, fr[cut], pole, wrist)):GetNormalized()

	if canCut then
		-- the inside of it up, the hand hangs back from it and will not close
		local flop = 0.1 * math.sin(now * 2.3 + 0.8)
		local fingers = fore * 0.8 - up * (0.18 + flop) - right * (s * 0.25)
		local ang = H.Bend(fore, H.PalmAngle(fingers, up * 0.85 - fwd * 0.4 + right * (s * 0.12)), 46, 26)
		H.Pole(ply, cut, pole, wCut)
		H.Place(ply, wpn, cut, wrist, ang, wCut)
		H.Fingers(ply, cut, { -17 - 6 * sq, -36 - 8 * sq, -26, w = wCut * 0.95, amp = 0.14, rate = 6, lag = 1.1, spread = LIMP })
		ply.fracWristSide = wCut > 0.4 and cut or nil
	end

	if canOther then
		-- the other hand is clamped over the inside of the wrist: palm on the cut, fingers round
		-- the outer edge, the thumb along it
		local across = right * s - fore * (right * s):Dot(fore)
		across:Normalize()
		local press = fore:Cross(across)
		if press.z > 0 then press = -press end
		local palm = wrist - fore * 2.5 - press * (1.5 - 0.18 * sq) - across * 0.35
		-- it comes in from above, not through the other arm
		palm = palm + (up * 5.5 + fwd * 2) * (1 - wGrab) * Ease(wGrab * 3)
		local pos, ang, elbow = H.Settle(ply, fr, other, palm, H.PalmAngle(across + fore * 0.22, press), 21)
		H.Pole(ply, other, elbow - up * 5 - right * (s * 1.5), wGrab)
		H.Place(ply, wpn, other, pos, ang, wGrab)
		local k = 1 + sq * 0.14
		H.Fingers(ply, other, { Lerp(wGrip, -6, -38 * k), Lerp(wGrip, -10, -56 * k), Lerp(wGrip, -8, -34 * k),
			w = wGrab, amp = 0.03, rate = 9, lag = 1.7,
			thumb = other == "R" and THUMB_GRIP * wGrip or nil })
	end
end

-- all of him is bent over it: lean, drop, twist, roll, shift, nod, look for hg.BodyDip
-- (cl_item_hands.lua). With every wave of it he folds a little more and the head goes back
function hg.WristBody(ply)
	local ease = ply.ZC_AA_Ease or 0
	if ease <= 0 or ply.ZC_AA_FumblePosed then return end
	local s = ply:GetNWBool("ZC_AA_SideR", false) and 1 or -1
	local w = Ease(ease / 0.8)
	local now, sq = CurTime(), Squeeze(ply)
	local jerk = math.sin(math.Clamp(ease / 0.55, 0, 1) * math.pi)
	-- (on the move the legs need the back)
	local still = math.Clamp(1.25 - ply:GetVelocity():Length2D() / 240, 0.45, 1)
	local breath = math.sin(now * 2.3)
	return (9 + 5 * sq + 1.2 * breath - 7 * jerk) * w * still, (1.8 + 1.5 * sq + 1.2 * jerk) * w * still,
		s * (-7 - 2.5 * sq + 5 * jerk) * w, s * (3.5 + 1.5 * sq) * w, s * -0.5 * w * still,
		(15 - 13 * sq + 1.5 * breath - 6 * jerk) * w, s * (-4 + 9 * sq) * w, 0, 0
end

local mien = {}
function hg.WristFace(ply)
	local ease = ply.ZC_AA_Ease or 0
	if ease <= 0 then return end
	local sq = Squeeze(ply)
	mien.pain, mien.grimace, mien.squint = (0.35 + 0.4 * sq) * ease, (0.3 + 0.6 * sq) * ease, 0.6 * sq * ease
	return mien, 0.05 * ease, 0.55 * sq * ease
end'
Sub-F 'local THUMB_GRIP = Angle(-24, 22, 0)' 'local THUMB_GRIP = Angle(-24, 22, 0)
local LIMP = { 5, 1, -3, -7 }
-- it comes in waves: harder, a pause, harder again
local function Squeeze(ply) return math.max(0, math.sin(CurTime() * 1.15 + ply:EntIndex())) ^ 3 end'
}
Go 'lua\homigrad\cl_item_hands.lua' {
Sub-F '	local sick = ply.hgPuke and hg.PukePose -- (sh_puke.lua)' '	local sick = ply.hgPuke and hg.PukePose -- (sh_puke.lua)
	local wrist = not making and (ply.ZC_AA_Ease or 0) > 0.01 and hg.WristBody -- holding an opened wrist (cl_frac_hands.lua)'
Sub-F 'and not help and not sick then return end' 'and not help and not sick and not wrist then return end'
Sub-F '	if loot and IsValid(loot.ent) then
		local down' '	if wrist and not neck then
		local l, dr, tw, ro, sh, hd, hl = wrist(ply)
		if l then lean, drop, twist, roll, across, nod, look = lean + l, drop + dr, twist + tw, roll + ro, across + sh, nod + hd, look + hl end
	end
	if loot and IsValid(loot.ent) then
		local down'
}
Go 'lua\advancedblood\client\cl_sources.lua' {
Sub-F 'wd = ABL.Emission.NewWound(src, id, arterial, w)' 'wd = ABL.Emission.NewWound(src, id, arterial, ABL.PlaceWound and ABL.PlaceWound(src, w) or w)'
}
Go 'lua\homigrad\cl_max_blood.lua' {
Sub-F 'local OUT = Vector(-100, 0, 0)' '-- an opened wrist: the list only names the forearm, and it bled from the elbow
local WRISTS = { lwristartery = "L", rwristartery = "R" }
function ABL.PlaceWound(src, w)
	local side = WRISTS[w[7] or ""]
	local body = side and src.body
	if not IsValid(body) then return end
	local fb, hb = body:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm"), body:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local fm, hm = fb and ABL.BoneMatrix(body, fb), hb and ABL.BoneMatrix(body, hb)
	if not fm or not hm then return end
	local elbow, wrist = fm:GetTranslation(), hm:GetTranslation()
	-- the inside of it, a thumb above the hand
	local at = wrist + (elbow - wrist):GetNormalized() * 1.7 + hm:GetAngles():Right() * 1.1
	local out = table.Copy(w)
	out[2] = WorldToLocal(at, angle_zero, elbow, fm:GetAngles())
	return out
end

local OUT = Vector(-100, 0, 0)'
}