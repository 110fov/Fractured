-- Taking a handgun out of the waistband with one hand. The free hand takes the shirt and holds it up
-- on the chest; the elbow of the other one goes up and back behind the shoulder and the gun is pulled
-- straight up out of the trousers, muzzle down, along the ribs. There it is tipped level and pushed
-- out, and only then the free hand lets go of the shirt and comes to it.
-- Long guns come over the shoulder (BackDraw in cl_item_hands.lua), melee weapons have cl_melee_draw.lua.
-- How long it takes is the weapon's business: SWEP:DeployLen (homigrad_base/sh_holster_deploy.lua).
-- Everything below hangs on one clock (p: 0 to 1, the free hand goes on a little longer) and on S(),
-- which starts and stops without a jerk. The parts overlap, so nothing ever stands still in between.
hg = hg or {}
hg.GunDraw = hg.GunDraw or {}
local GD = hg.GunDraw
local H

local REACH = 0.3 -- until the fingers are round the grip
local FREE, JOINED = 0.7, 1.22 -- the free hand: lets go of the shirt, is on the gun

local function S(x) x = math.Clamp(x, 0, 1) return x * x * x * (x * (x * 6 - 15) + 10) end

-- from one way of lying to another by the shortest turn (LerpAngle takes detours)
local function Turned(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	local f = LerpVector(k, a:Forward(), b:Forward())
	local u = LerpVector(k, a:Up(), b:Up())
	if f:LengthSqr() < 0.01 or u:LengthSqr() < 0.01 then return LerpAngle(k, a, b) end
	f:Normalize()
	return f:AngleEx(u)
end

-- It takes a moment until the server's word that it is being drawn is here. Until then it is not in the
-- hand yet, or it would be seen ready to fire for a blink. (every frame from cl_move_pose.lua)
function GD.Track(ply, wep)
	local now = CurTime()
	local t = ply.hgGunNow
	if not t then t = {} ply.hgGunNow = t end
	if t.wep ~= wep then
		-- (not when they only walk into sight)
		t.new = t.seen and now - t.seen < 0.3 and now or nil
		t.wep = wep
	end
	t.seen = now
	if IsValid(wep) and wep.deploy then t.new = nil end
end
function GD.Waits(wep, owner)
	local t = owner.hgGunNow
	if wep.deploy or not t then return false end
	if t.wep ~= wep then return owner:GetActiveWeapon() == wep and t.seen and CurTime() - t.seen < 0.1 and CurTime() - owner:GetNWFloat("hgDualPass", 0) > 1 end
	return t.new and CurTime() - t.new < 0.25 and CurTime() - owner:GetNWFloat("hgDualPass", 0) > 1 and not (hg.Dual and hg.Dual.Left(owner)) or false
end

-- how far it is; nil: not drawn like this
function GD.State(wep, owner)
	local d = wep.deploy
	if not d and not GD.Waits(wep, owner) or not wep.shouldntDrawHolstered or not owner:IsPlayer() or IsValid(owner.FakeRagdoll) or owner:InVehicle()
		or not owner:Alive() or owner.suiciding or wep:FromHands() or not hg.CanUseRightHand(owner) then return end
	if not d then return 0 end
	local p = 1 - (d - CurTime()) / math.max(wep:DeployLen(), 0.05)
	if p < 0 or p >= 1 then return end
	return p
end

-- where the hand has it: called once the gun is where it will be held (sh_worldmodel.lua).
-- true: it is still in the clothes, nothing to be seen
function GD.Place(wep, owner, model)
	local p = GD.State(wep, owner)
	if not p then return end
	local bone = owner:LookupBone("ValveBiped.Bip01_Pelvis")
	local m = bone and owner:GetBoneMatrix(bone)
	if not m or not wep.handPos then return end
	local hips = m:GetTranslation()
	local yaw = Angle(0, owner:EyeAngles().y, 0)
	local f, r, u = yaw:Forward(), yaw:Right(), vector_up

	-- in front of the right hip, up beside the ribs, and out
	local kept = hips + r * 5 + f * 4.2 + u * 6.5
	local q = (p - REACH) / (1 - REACH)
	local pull, push = S(q / 0.56), S((q - 0.34) / 0.66)
	local at = LerpVector(push, kept + u * (13 * pull) + r * (3.2 * pull) + f * (1.5 * pull), wep.handPos)
	local tip = 1 - S((q - 0.3) / 0.46)

	local rel, relAng = WorldToLocal(model:GetPos(), model:GetAngles(), wep.handPos, wep.handAng)
	local ang = Angle(wep.handAng.p, wep.handAng.y, wep.handAng.r)
	-- (looking down or up: that has no part in it while it is at the belt)
	ang:RotateAroundAxis(r, (-82 + math.NormalizeAngle(owner:EyeAngles().p)) * tip)
	ang:RotateAroundAxis(f, 10 * tip)
	local pos, mang = LocalToWorld(rel, relAng, at, ang)
	wep.handPos, wep.handAng = at, ang
	wep.desiredPos, wep.desiredAng = pos, mang
	model:SetRenderOrigin(pos)
	model:SetRenderAngles(mang)
	model:SetPos(pos)
	model:SetAngles(mang)
	return p < REACH - 0.05
end

-- where both hands were before it began, seen from the player: they set out from there
function GD.Note(ply, wep)
	if ply.hgOneHand or IsValid(wep) and wep.DeployLen and (wep.deploy or GD.State(wep, ply)) then return end
	local r, l = ply:LookupBone("ValveBiped.Bip01_R_Hand"), ply:LookupBone("ValveBiped.Bip01_L_Hand")
	r, l = r and ply:GetBoneMatrix(r), l and ply:GetBoneMatrix(l)
	if not r or not l then return end
	local n = ply.hgHandsWere
	if not n then n = {} ply.hgHandsWere = n end
	local pos, yaw = ply:GetPos(), Angle(0, ply:EyeAngles().y, 0)
	n.at = CurTime()
	n.rp, n.ra = WorldToLocal(r:GetTranslation(), r:GetAngles(), pos, yaw)
	n.lp, n.la = WorldToLocal(l:GetTranslation(), l:GetAngles(), pos, yaw)
end
local function From(ply, key, pos, ang)
	local n, o = ply.hgHandsWere, ply.hgOneHand
	if not n or (o and o.till - o.len or CurTime()) - n.at > 0.5 then return pos, ang end
	return LocalToWorld(n[key .. "p"], n[key .. "a"], ply:GetPos(), Angle(0, ply:EyeAngles().y, 0))
end

-- the free hand, from the side of the leg to the shirt, up with it, and onto the gun
local function Free(ply, wpn, fr, p)
	if hg.ArmLimp(ply, "L") or IsValid(ply.flashlight) or ply:GetNetVar("handcuffed", false) then return end
	local org = ply.organism
	if org and org.larmamputated then return end
	local hips, m = H.BoneMat(ply, "ValveBiped.Bip01_Pelvis"), H.BoneMat(ply, "ValveBiped.Bip01_L_Hand")
	if not hips or not m then return end
	local fwd, right, up = fr.fwd, fr.right, fr.up
	local come, lift, go = S(p / 0.2), S((p - 0.1) / 0.24), S((p - FREE) / (JOINED - FREE))

	-- a fist with the hem in it, on the breastbone
	local la = H.PalmAngle(right * 0.85 + up * Lerp(lift, -0.4, 0.3) + fwd * 0.25, -fwd)
	local at = H.WristFor(hips:GetTranslation() + fwd * (8 + math.sin(lift * math.pi) * 1.5) - right * 1.5 + up * Lerp(lift, 3.5, 17), la)
	local side = fr.L - up * 20 + fwd * 4 - right * 2
	local was, wasAng = From(ply, "l", side, H.PalmAngle(-up + fwd * 0.4, right))
	at = LerpVector(come, was, at) + fwd * (2 * math.sin(come * math.pi))
	la = Turned(come, wasAng, la)
	-- (in front of the chest, not through it)
	at = LerpVector(go, H.Reach(fr, "L", at, 22), m:GetTranslation()) + (fwd * 2.5 - up * 1.5) * math.sin(go * math.pi)
	la = Turned(go, la, m:GetAngles())

	-- (nobody else gets the left arm while a weapon is being drawn: cl_tpik.lua)
	ply.hgHemAt = FrameNumber()
	ply.lerp_lh = 1
	H.ElbowOut(ply, fr, "L", 11, 11, 1, come * (1 - go))
	H.Place(ply, wpn, "L", at, la, 1)
	-- shut round the hem, open on the way over, and round the other hand
	local grip = S((p - 0.09) / 0.09) * (1 - S((p - FREE + 0.03) / 0.12))
	H.Fingers(ply, "L", { -12 - 34 * grip, -16 - 42 * grip, -11 - 25 * grip, w = 1 - S((go - 0.45) / 0.5) })
end

function GD.Hands(ply, wpn)
	local p = GD.State(wpn, ply)
	H = H or hg.FracHands
	if not p then
		-- it is out: the free hand is still on its way
		local o = ply.hgOneHand
		if not o then return end
		p = 1 + (CurTime() - o.till) / o.len
		if o.wep ~= wpn or p >= JOINED or p < 0.9 or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() then ply.hgOneHand = nil return end
		local fr = H and H.Frame(ply)
		if fr then Free(ply, wpn, fr, p) end
		return true
	end
	local fr = H and H.Frame(ply)
	local m = fr and H.BoneMat(ply, "ValveBiped.Bip01_R_Hand")
	if not m then return true end
	local fwd, right, up = fr.fwd, fr.right, fr.up
	ply.hgOneHand = wpn.deploy and { wep = wpn, till = wpn.deploy, len = math.max(wpn:DeployLen(), 0.05) } or nil

	-- the elbow: up and back, and down again behind the gun as it goes out
	local k = S(p / (REACH * 0.9)) * (1 - S((p - 0.56) / 0.4))
	if k > 0 then H.ElbowOut(ply, fr, "R", 9, 1.5 + 9 * S((p - 0.36) / 0.26), -11, k) end
	-- the hand comes down on the grip from above
	if p < REACH then
		local go = S(p / REACH)
		local was, wasAng = From(ply, "r", fr.R - up * 20 + fwd * 3 + right * 3, H.PalmAngle(-up + fwd * 0.35, -right))
		local at = LerpVector(go, was, m:GetTranslation()) + (up * 6 + right * 3 - fwd * 1.5) * math.sin(go * math.pi)
		ply.lerp_rh = 1
		H.Place(ply, wpn, "R", at, Turned(S((p / REACH - 0.1) / 0.8), wasAng, m:GetAngles()), 1)
	end
	local shut = S((p / REACH - 0.68) / 0.36)
	local w = S(p / REACH / 0.3) * (1 - S((p / REACH - 1) / 0.4))
	if w > 0 then
		H.Fingers(ply, "R", { Lerp(shut, 2, -30), Lerp(shut, -7, -40), Lerp(shut, -5, -26), w = w, thumb = Angle(0, -8 * (1 - shut), 0) })
	end

	Free(ply, wpn, fr, p)
	return true
end

-- lean, twist, drop for hg.BodyDip: the right shoulder goes back with the elbow, then after the gun
function GD.Body(wep)
	local owner = wep:GetOwner()
	if not IsValid(owner) then return end
	local p = GD.State(wep, owner)
	if not p then return end
	local back = S(p / 0.34) * (1 - S((p - 0.5) / 0.36))
	local out = S((p - 0.55) / 0.25) * (1 - S((p - 0.76) / 0.24))
	return 4 * back + 3 * out, -13 * back + 5 * out, 0.9 * back + 0.5 * out
end
