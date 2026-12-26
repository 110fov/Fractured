-- Fractured: extra visible bandage locations.
--
-- The bandage bodygroup model (models/distac/newbandage*.mdl) only has torso,
-- arm and leg groups, so a bandaged head, neck or foot drew nothing. These
-- wraps are drawn in code instead: textured bands built around the body from
-- the bandage model's own texture, sized from each model's head hitbox and
-- eye attachment so they fit different player models.
--
--   head  : forehead band, or (per character) a full wrap that also loops
--           over the crown and under the jaw
--   neck  : band around the neck
--   feet  : band around the ankle
--
-- Driven by the existing networked bandaged_limbs list (no new networking).
-- Called from hg.RenderBandages (weapon_bandage_sh.lua) for players, fake
-- ragdolls and corpses alike.
-- Settings: hg_bandage_wraps 0/1 (client).
-- Test: bandage_wrap_test head|neck|lfoot|rfoot|clear (client, draws on you /
-- your ragdoll locally only, to check fit; third person to see it).

local hg_bandage_wraps = CreateClientConVar("hg_bandage_wraps", "1", true, false, "Draw bandage wraps on heads, necks and feet", 0, 1)

local BW = {
	SEG = 18,
	THICK = 0.35, -- how far the cloth sits off the skin
	TINT = Vector(0.93, 0.9, 0.85),
	testLimbs = nil,
}

BW.mat = CreateMaterial("frac_bandage_wrap", "UnlitGeneric", {
	["$basetexture"] = "distac/41/bandage",
	["$vertexcolor"] = 1,
	["$nocull"] = 1,
})

local HEAD, NECK = "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1"
local FEET = {
	["ValveBiped.Bip01_L_Foot"] = { "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Toe0" },
	["ValveBiped.Bip01_R_Foot"] = { "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Toe0" },
}

local function boneMatrix(ent, name)
	local b = ent:LookupBone(name)
	if not b then return end
	local scale = ent:GetManipulateBoneScale(b)
	if scale and scale.x < 0.5 then return end -- hidden / gibbed / amputated
	return ent:GetBoneMatrix(b), b
end

-- One band: an ellipse around `axis` through `center`, radii ra along `a`
-- and rb along `b`, `width` wide. lift(theta) shifts it along the axis
-- (used to tilt the head band so it sits lower at the back).
function BW.Ring(center, axis, a, b, ra, rb, width, lift)
	local n = BW.SEG
	local half = width * 0.5
	local pts = {}
	for i = 0, n do
		local t = i / n * math.pi * 2
		local c, s = math.cos(t), math.sin(t)
		local nrm = a * (c * rb) + b * (s * ra) -- ellipse normal direction
		nrm:Normalize()
		local p = center + a * ((ra + BW.THICK) * c) + b * ((rb + BW.THICK) * s)
		if lift then p = p + axis * lift(t) end
		local l = render.ComputeLighting(p, nrm)
		local r = math.min(255, (l.x * BW.TINT.x * 0.85 + 0.15) * 255)
		local g = math.min(255, (l.y * BW.TINT.y * 0.85 + 0.15) * 255)
		local bl = math.min(255, (l.z * BW.TINT.z * 0.85 + 0.15) * 255)
		pts[i] = { p + axis * half, p - axis * half, nrm, i / n * 3, r, g, bl }
	end
	mesh.Begin(MATERIAL_QUADS, n)
	for i = 0, n - 1 do
		local p1, p2 = pts[i], pts[i + 1]
		for _, v in ipairs({ { p1[1], p1, 0 }, { p2[1], p2, 0 }, { p2[2], p2, 1 }, { p1[2], p1, 1 } }) do
			local pt = v[2]
			mesh.Position(v[1])
			mesh.Normal(pt[3])
			mesh.TexCoord(0, pt[4], v[3])
			mesh.Color(pt[5], pt[6], pt[7], 255)
			mesh.AdvanceVertex()
		end
	end
	mesh.End()
end

-- head frame: centre, up, forward, right and half sizes, from the head
-- hitbox (bone space) and the eyes attachment
function BW.HeadFrame(ent)
	local hm, hb = boneMatrix(ent, HEAD)
	if not hm then return end
	local hpos, hang = hm:GetTranslation(), hm:GetAngles()
	local nm = boneMatrix(ent, NECK)
	local npos = nm and nm:GetTranslation()

	local mins, maxs
	local set = ent:GetHitboxSet() or 0
	for i = 0, (ent:GetHitBoxCount(set) or 0) - 1 do
		if ent:GetHitBoxBone(i, set) == hb then
			mins, maxs = ent:GetHitBoxBounds(i, set)
			break
		end
	end
	if not mins then mins, maxs = Vector(-1, -4.5, -4), Vector(8, 4.5, 4) end

	local center = LocalToWorld((mins + maxs) * 0.5, angle_zero, hpos, hang)
	local axes = { hang:Forward(), hang:Right(), hang:Up() }
	local halfL = (maxs - mins) * 0.5
	local half = { halfL.x, halfL.y, halfL.z }

	-- up: the bone axis most in line with neck -> head
	local ref = npos and (hpos - npos) or Vector(0, 0, 1)
	if ref:LengthSqr() < 0.01 then ref = Vector(0, 0, 1) end
	ref:Normalize()
	local up, best = axes[1], -1
	for i = 1, 3 do
		local d = math.abs(axes[i]:Dot(ref))
		if d > best then best, up = d, axes[i] * (axes[i]:Dot(ref) < 0 and -1 or 1) end
	end

	-- forward: towards the eyes
	local fwd
	local att = ent:LookupAttachment("eyes")
	local ad = att and att > 0 and ent:GetAttachment(att)
	if ad then fwd = ad.Pos - center end
	if not fwd or fwd:LengthSqr() < 0.01 then fwd = ent:GetForward() end
	fwd = fwd - up * fwd:Dot(up)
	if fwd:LengthSqr() < 0.01 then return end
	fwd:Normalize()
	local right = fwd:Cross(up)

	local function ext(dir)
		local e = 0
		for i = 1, 3 do e = e + math.abs(axes[i]:Dot(dir)) * half[i] end
		return e
	end
	return {
		center = center, up = up, fwd = fwd, right = right,
		rf = math.Clamp(ext(fwd), 3, 6.5), rs = math.Clamp(ext(right), 2.8, 6),
		ru = math.Clamp(ext(up), 3, 7), hpos = hpos, npos = npos,
	}
end

-- full wrap or band, fixed per character so it doesn't flicker
local function headStyle(ent)
	local owner = hg.RagdollOwner and hg.RagdollOwner(ent) or ent
	local id = IsValid(owner) and owner:EntIndex() or ent:EntIndex()
	return (id * 7 + #(ent:GetModel() or "")) % 3 == 0 and "full" or "band"
end

-- skip the head/neck wraps on your own body when the camera is inside it
local function viewInside(ent, pos)
	local lp = LocalPlayer()
	if ent ~= lp and (not hg.RagdollOwner or hg.RagdollOwner(ent) ~= lp) then return false end
	return EyePos():DistToSqr(pos) < 14 * 14
end

function BW.DrawHead(ent, limbs)
	local f = BW.HeadFrame(ent)
	if not f then return end
	if limbs[HEAD] and not viewInside(ent, f.center) then
		-- forehead band: just above the brow, sitting a little lower at the back
		local c = f.center + f.up * (f.ru * 0.28)
		local rf, rs = f.rf * 0.98, f.rs * 0.98
		BW.Ring(c, f.up, f.fwd, f.right, rf, rs, 2.4, function(t) return 0.9 * math.cos(t) - 0.9 end) -- 0 at the brow, -1.8 at the back
		if headStyle(ent) == "full" then
			-- second turn over the crown and under the jaw
			local c2 = f.center - f.up * (f.ru * 0.1) - f.fwd * (f.rf * 0.05)
			BW.Ring(c2, f.fwd, f.up, f.right, f.ru * 1.02, f.rs * 1.0, 2.2)
		end
	end
	if limbs[NECK] and f.npos and not viewInside(ent, f.npos) then
		local axis = f.hpos - f.npos
		if axis:LengthSqr() > 0.25 then
			axis:Normalize()
			local fwd = f.fwd - axis * f.fwd:Dot(axis)
			if fwd:LengthSqr() > 0.01 then
				fwd:Normalize()
				local c = LerpVector(0.5, f.npos, f.hpos)
				BW.Ring(c, axis, fwd, fwd:Cross(axis), f.rf * 0.58, f.rs * 0.62, 2.6)
			end
		end
	end
end

function BW.DrawFoot(ent, footName, def)
	local fm = boneMatrix(ent, footName)
	local cm = boneMatrix(ent, def[1])
	if not (fm and cm) then return end
	local fpos, cpos = fm:GetTranslation(), cm:GetTranslation()
	local axis = cpos - fpos -- up the leg
	if axis:LengthSqr() < 1 then return end
	axis:Normalize()
	local tm = boneMatrix(ent, def[2])
	local fwd = tm and (tm:GetTranslation() - fpos) or fm:GetAngles():Forward()
	fwd = fwd - axis * fwd:Dot(axis)
	if fwd:LengthSqr() < 0.01 then return end
	fwd:Normalize()
	BW.Ring(fpos + axis * 1.4, axis, fwd, fwd:Cross(axis), 2.5, 2.2, 3.2)
end

function hg.DrawBandageWraps(ent, limbs)
	if not hg_bandage_wraps:GetBool() then return end
	limbs = BW.testLimbs and (ent == LocalPlayer() or (hg.RagdollOwner and hg.RagdollOwner(ent) == LocalPlayer())) and BW.testLimbs or limbs
	if not limbs then return end
	if not (limbs[HEAD] or limbs[NECK] or limbs["ValveBiped.Bip01_L_Foot"] or limbs["ValveBiped.Bip01_R_Foot"]) then return end
	render.SetMaterial(BW.mat)
	if limbs[HEAD] or limbs[NECK] then BW.DrawHead(ent, limbs) end
	for name, def in pairs(FEET) do
		if limbs[name] then BW.DrawFoot(ent, name, def) end
	end
end

concommand.Add("bandage_wrap_test", function(_, _, args)
	local map = {
		head = HEAD, neck = NECK,
		lfoot = "ValveBiped.Bip01_L_Foot", rfoot = "ValveBiped.Bip01_R_Foot",
	}
	local a = string.lower(args[1] or "head")
	if a == "clear" then BW.testLimbs = nil print("[BandageWraps] test cleared") return end
	if not map[a] then print("usage: bandage_wrap_test head|neck|lfoot|rfoot|clear") return end
	BW.testLimbs = BW.testLimbs or {}
	BW.testLimbs[map[a]] = true
	print("[BandageWraps] showing " .. a .. " wrap on you (local only; view in third person)")
end)
