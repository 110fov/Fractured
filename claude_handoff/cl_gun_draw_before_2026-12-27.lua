-- Taking a handgun out: small ones come out of the trouser pocket, the others out of the
-- waistband, with the free hand lifting the shirt off them first. It is drawn with one hand;
-- the other one comes to it once the gun is all the way out. Long guns come over the
-- shoulder (BackDraw in cl_item_hands.lua), melee weapons have cl_melee_draw.lua.
-- The gun hangs on the hand the whole way: up out of the clothes with the muzzle down, tipped
-- level next to the ribs, then pushed out to where it is held.
-- How long it takes is the weapon's business: SWEP:DeployLen (homigrad_base/sh_holster_deploy.lua).
hg = hg or {}
hg.GunDraw = hg.GunDraw or {}
local GD = hg.GunDraw
local H

local POCKET = {
	weapon_p22 = true, weapon_makarov = true, weapon_p99 = true, weapon_osapb = true, ["weapon_mp-80"] = true,
	weapon_pm9 = true, weapon_zoraki = true, weapon_taser = true, weapon_tokarev = true,
}
-- reach: the part of it until the fingers are round the grip
local WAY = {
	pocket = { reach = 0.36, tilt = -84, roll = -8 },
	waist = { reach = 0.32, tilt = -80, roll = 12 },
}

local function E(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- Only who learned it draws it straight and tidily. Everybody else does it like on the street: the
-- shirt is yanked right up, the gun is ripped out with the elbow in the air, swung round sideways in
-- one hand, thrown forward too far, and comes back to where it should be
local TRAINED = { police = true, swat = true, nationalguard = true, Combine = true, Metrocop = true, terrorist = true, commanderforces = true, Gordon = true, sc_infiltrator = true }
function GD.Street(owner) return not TRAINED[owner.PlayerClassName or ""] end

-- how far it is, and which way it goes; nil: not drawn like this
function GD.State(wep, owner)
	local d = wep.deploy
	if not d or not wep.shouldntDrawHolstered or not owner:IsPlayer() or IsValid(owner.FakeRagdoll) or owner:InVehicle()
		or not owner:Alive() or owner.suiciding or wep:FromHands() or not hg.CanUseRightHand(owner) then return end
	local p = 1 - (d - CurTime()) / math.max(wep:DeployLen(), 0.05)
	if p < 0 or p >= 1 then return end
	return p, WAY[POCKET[wep:GetClass()] and "pocket" or "waist"], POCKET[wep:GetClass()]
end

-- where the hand has it: called once the gun is where it will be held (sh_worldmodel.lua).
-- true: it is still in the clothes, nothing to be seen
function GD.Place(wep, owner, model)
	local p, way, pocket = GD.State(wep, owner)
	if not p then return end
	local bone = owner:LookupBone("ValveBiped.Bip01_Pelvis")
	local m = bone and owner:GetBoneMatrix(bone)
	if not m or not wep.handPos then return end
	local hips = m:GetTranslation()
	local yaw = Angle(0, owner:EyeAngles().y, 0)
	local f, r, u = yaw:Forward(), yaw:Right(), vector_up

	local kept = pocket and hips + r * 8.4 + f * 3 - u * 2 or hips + r * 4 + f * 7 + u * 5.5
	local clear = pocket and kept + r * 2.2 - f * 1.5 + u * 11 or kept + r * 3 + f * 1 + u * 9
	local q = (p - way.reach) / (1 - way.reach)
	local pull, push = E(q / 0.42), E((q - 0.3) / 0.7)
	local at = LerpVector(push, LerpVector(pull, kept, clear), wep.handPos)
	-- getting it loose: it sticks for a moment
	if pocket and q > 0 and q < 0.2 then at = at - u * (0.9 * math.sin(q / 0.2 * math.pi)) end
	local tip = 1 - E((q - 0.2) / 0.5)
	local side = 0
	if GD.Street(owner) then
		local clear = kept + r * (pocket and 4 or 7) - f * 3 + u * (pocket and 15 or 14)
		local wide = LerpVector(0.55, clear, wep.handPos) + r * 9 + f * 3 + u * 7
		local out = E((q - 0.22) / 0.62)
		local a, b = LerpVector(E(q / 0.3), kept, clear), LerpVector(out, wide, wep.handPos)
		at = LerpVector(E((q - 0.16) / 0.42), a, b)
		-- too far forward, and back; it shakes a little on the way
		local over = math.sin(math.Clamp((q - 0.58) / 0.42, 0, 1) * math.pi)
		at = at + f * (4.5 * over) - u * (1.6 * over) + u * (math.sin(q * 34) * 0.35 * (1 - out))
		tip = 1 - E((q - 0.12) / 0.42)
		tip = tip - 0.16 * over
		side = E((q - 0.1) / 0.3) * (1 - E((q - 0.62) / 0.36))
	end

	local rel, relAng = WorldToLocal(model:GetPos(), model:GetAngles(), wep.handPos, wep.handAng)
	local ang = Angle(wep.handAng.p, wep.handAng.y, wep.handAng.r)
	-- (looking down or up: that has no part in it while it is at the belt)
	ang:RotateAroundAxis(r, (way.tilt + math.NormalizeAngle(owner:EyeAngles().p)) * tip)
	ang:RotateAroundAxis(f, way.roll * tip - 82 * side)
	local pos, mang = LocalToWorld(rel, relAng, at, ang)
	wep.handPos, wep.handAng = at, ang
	wep.desiredPos, wep.desiredAng = pos, mang
	model:SetRenderOrigin(pos)
	model:SetRenderAngles(mang)
	model:SetPos(pos)
	model:SetAngles(mang)
	return p < way.reach - 0.03
end

-- the hands (hg.ItemHands): there first, then round the grip. The gun's own pose has the
-- right hand on the grip already, wherever that is
-- the free hand while it has nothing to do: beside the body, a little ahead of it
local function Hang(fr)
	return fr.L - fr.up * 19 + fr.fwd * 5.5 - fr.right * 2.5, H.PalmAngle(-fr.up + fr.fwd * 0.45, fr.right)
end
local JOIN = 0.34 -- seconds from there onto the gun

-- the gun is out: now the other hand goes to it, up in front of the belly
local function Join(ply, wpn)
	local o = ply.hgOneHand
	if not o then return end
	local t = (CurTime() - o.till) / JOIN
	if o.wep ~= wpn or t >= 1 or t < -0.3 or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() then ply.hgOneHand = nil return end
	H = H or hg.FracHands
	local fr = H and H.Frame(ply)
	if not fr or hg.ArmLimp(ply, "L") or IsValid(ply.flashlight) then return end
	t = math.max(t, 0)
	local at, la = Hang(fr)
	local go = E(t)
	at = at + (fr.fwd * 5 + fr.right * 2 + fr.up * 2) * math.sin(go * math.pi)
	ply.hgHemAt = FrameNumber()
	ply.lerp_lh = 1
	H.ElbowOut(ply, fr, "L", 8 * (1 - go), 9 * (1 - go), -3 * (1 - go))
	H.Place(ply, wpn, "L", H.Reach(fr, "L", at, 22), la, 1 - go)
	-- open on the way, shut round the other hand
	local open = math.sin(math.Clamp(t * 1.15, 0, 1) * math.pi)
	H.Fingers(ply, "L", { Lerp(open, -14, 4), Lerp(open, -20, -4), Lerp(open, -14, -2), w = 1 - E((t - 0.62) / 0.38) })
	return true
end

function GD.Hands(ply, wpn)
	local p, way, pocket = GD.State(wpn, ply)
	if not p then return Join(ply, wpn) end
	H = H or hg.FracHands
	local fr = H and H.Frame(ply)
	local m = fr and H.BoneMat(ply, "ValveBiped.Bip01_R_Hand")
	if not m then return true end
	local fwd, right, up = fr.fwd, fr.right, fr.up

	local on = p / way.reach
	if on < 1.35 then
		local go = E(on / 0.85)
		local to, toAng = m:GetTranslation(), m:GetAngles()
		-- from the side of the leg, a little out and over it, and down into it
		local from = fr.R - up * 20 + fwd * 3 + right * 3
		local fromAng = H.PalmAngle(-up + fwd * 0.35, -right)
		local at = LerpVector(go, from, to) + (up * (pocket and 5 or 3) + (pocket and right or fwd) * 2.5) * math.sin(go * math.pi)
		ply.lerp_rh = 1
		if on < 1 then
			H.Place(ply, wpn, "R", H.Reach(fr, "R", at, 22.5), LerpAngle(E((on - 0.15) / 0.7), fromAng, toAng), 1)
		end
		local shut = E((on - 0.72) / 0.3)
		H.Fingers(ply, "R", { Lerp(shut, 2, -30), Lerp(shut, -7, -40), Lerp(shut, -5, -26), w = E(on / 0.25) * (1 - E((on - 1.05) / 0.3)), thumb = Angle(0, -8 * (1 - shut), 0) })
	end
	-- the elbow goes up and back with it
	if p < 0.8 then
		local k = E(p / (way.reach * 0.8)) * (1 - E((p - 0.55) / 0.25))
		H.ElbowOut(ply, fr, "R", 9, 5, -10, k)
	end

	-- the free hand: takes the hem and lifts it
	local org = ply.organism
	if org and org.larmamputated or hg.ArmLimp(ply, "L") or IsValid(ply.flashlight) or ply:GetNetVar("handcuffed", false) then return true end
	ply.hgOneHand = { wep = wpn, till = wpn.deploy }
	local w = E(p / 0.16)
	if w > 0 then
		local hips = H.BoneMat(ply, "ValveBiped.Bip01_Pelvis")
		if not hips then return true end
		if pocket then
			-- nothing to do for it: it hangs, a little away from the body
			local at, la = Hang(fr)
			ply.hgHemAt = FrameNumber()
			ply.lerp_lh = math.min((ply.lerp_lh or 0) + FrameTime() * 7, 1)
			H.ElbowOut(ply, fr, "L", 7, 11, -3)
			H.Place(ply, wpn, "L", H.Reach(fr, "L", at, 22), la, w)
			H.Fingers(ply, "L", { -14, -20, -14, w = w })
			return true
		end
		local lift = E((p - 0.14) / 0.13)
		local at = hips:GetTranslation() + fwd * (8.5 + 0.8 * lift) - right * 0.5 + up * (4 + (GD.Street(ply) and 12 or 6) * lift)
		local la = H.PalmAngle(right * 0.8 - up * 0.35 + fwd * 0.2, -fwd)
		-- (nobody else gets the left arm while a weapon is being drawn: cl_tpik.lua)
		ply.hgHemAt = FrameNumber()
		ply.lerp_lh = math.min((ply.lerp_lh or 0) + FrameTime() * 7, 1)
		-- the shirt falls back as the gun is clear of it, and the hand stays down there
		local rest = E((p - 0.46) / 0.24)
		local down, da = Hang(fr)
		local wild = GD.Street(ply)
		-- (flung out to the side by the swing)
		if wild then down = down - right * (7 * rest) + up * (5 * rest) end
		H.ElbowOut(ply, fr, "L", 10, wild and 16 or 10, wild and 4 or -2)
		H.Place(ply, wpn, "L", H.Reach(fr, "L", LerpVector(rest, H.WristFor(at, la), down), 22), LerpAngle(rest, la, da), w)
		local grip = E((p - 0.08) / 0.08) * (1 - E((p - 0.44) / 0.1))
		H.Fingers(ply, "L", { -12 - 32 * grip, -16 - 40 * grip, -11 - 23 * grip, w = w })
	end
	return true
end

-- lean, twist, drop for hg.BodyDip: the hip goes to the hand a little, and back
function GD.Body(wep)
	local owner = wep:GetOwner()
	if not IsValid(owner) then return end
	local p, way, pocket = GD.State(wep, owner)
	if not p then return end
	local k = E(p / way.reach) * (1 - E((p - way.reach) / 0.45))
	if GD.Street(owner) then
		-- hips forward and leaned back while it is pulled, then the shoulder is thrown after it
		local s = E((p - way.reach) / 0.22) * (1 - E((p - 0.74) / 0.26))
		return -5 * k + 8 * s, (pocket and -12 or -9) * k + 17 * s, 0.8 * k + 1.6 * s
	end
	if pocket then return 4 * k, -9 * k, 0.9 * k end
	return 6 * k, 5 * k, 0.6 * k
end