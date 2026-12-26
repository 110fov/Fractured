-- Fractured: blood decals where a limb artery is cut.
--
-- Reads the already-networked "arterialwounds" list (no new networking) and,
-- once per wound per body, paints a soaked band of blood around the limb at
-- the artery: brachial (upper arm), wrist, femoral (thigh) and fibular (ankle).
-- The neck (carotid) too, unless it was slit: sh_neck_slash.lua paints that cut.
-- Models have no hitbox on the neck, so a trace never lands there and neck
-- decals are put on the model directly (hg.NeckDecal below).
--
-- Same safe path as the neck cut: z_blood has a VertexLitGeneric
-- $modelmaterial, and the decal guard blocks blood DecalEx on bodies, so the
-- saved engine function (util.HG_RawDecalEx) is used. The player, their fake
-- ragdoll and their corpse each get their own copy (model decals stay on the
-- body they were painted on).
--
-- Settings: hg_artery_decals 0/1 (client). Test with the existing artery test
-- commands, then hg_artery_decals_debug to see what was painted.

local hg_artery_decals = CreateClientConVar("hg_artery_decals", "1", true, false, "Paint blood on the body where an artery is cut", 0, 1)

local AD = {
	done = setmetatable({}, { __mode = "k" }), -- body -> { [woundKey] = true }
	alive = setmetatable({}, { __mode = "k" }), -- ply -> was alive last check
	mats = {},
	COLOR = Color(145, 18, 18, 255),
}

-- artery -> bone segment (from, to), where along it (0..1) when the wound has
-- no usable offset, and whether blood runs toward the far end
local SEG = {
	arteria        = { "ValveBiped.Bip01_Neck1",      "ValveBiped.Bip01_Head1",     0.5, neck = true },
	larmartery     = { "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Forearm", 0.55 },
	rarmartery     = { "ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm", 0.55 },
	lwristartery   = { "ValveBiped.Bip01_L_Forearm",  "ValveBiped.Bip01_L_Hand",    0.82, wrist = true },
	rwristartery   = { "ValveBiped.Bip01_R_Forearm",  "ValveBiped.Bip01_R_Hand",    0.82, wrist = true },
	llegartery     = { "ValveBiped.Bip01_L_Thigh",    "ValveBiped.Bip01_L_Calf",    0.35 },
	rlegartery     = { "ValveBiped.Bip01_R_Thigh",    "ValveBiped.Bip01_R_Calf",    0.35 },
	lfibularartery = { "ValveBiped.Bip01_L_Calf",     "ValveBiped.Bip01_L_Foot",    0.85, small = true },
	rfibularartery = { "ValveBiped.Bip01_R_Calf",     "ValveBiped.Bip01_R_Foot",    0.85, small = true },
}

function AD.Mat()
	local path = "decals/z_blood" .. math.random(1, 10)
	local m = AD.mats[path]
	if m == nil then
		m = Material(path)
		if not m or m:IsError() then m = false end
		AD.mats[path] = m
	end
	return m or nil
end

local function bonePos(body, name)
	local b = body:LookupBone(name)
	if not b then return end
	local m = body:GetBoneMatrix(b)
	return m and m:GetTranslation()
end

-- one decal at `at`, facing out along `d`, traced onto this body only
function AD.Stamp(body, at, d, size)
	local decalEx = util.HG_RawDecalEx or util.DecalEx
	local mat = AD.Mat()
	if not (decalEx and mat) then return false end
	local tr = util.TraceLine({
		start = at + d * 9,
		endpos = at - d * 6,
		mask = MASK_SHOT,
		ignoreworld = true,
		filter = function(e) return e == body end,
	})
	if tr.Hit and tr.Entity == body then
		decalEx(mat, body, tr.HitPos + tr.HitNormal, tr.HitNormal, AD.COLOR, size, size * 0.7)
	else
		-- hitboxes not built on this client yet: stamp the model directly
		decalEx(mat, body, at + d * 0.5, d, AD.COLOR, size, size * 0.7)
	end
	return true
end

-- the neck of a body at a world position: a point on its skin and the way out,
-- or nil when that position is not on the neck
function AD.Neck(body, pos, reach)
	local a, b = bonePos(body, "ValveBiped.Bip01_Neck1"), bonePos(body, "ValveBiped.Bip01_Head1")
	if not (a and b) or a:DistToSqr(b) < 0.25 then return end
	local axis = (b - a):GetNormalized()
	local len = a:Distance(b)
	local t = (pos - a):Dot(axis)
	if t < -1.5 or t > len + 1 then return end
	local mid = a + axis * math.Clamp(t, 0, len)
	local out = pos - mid
	out = out - axis * out:Dot(axis)
	local dist = out:Length()
	if dist < 0.05 or dist > (reach or 4.5) then return end
	out = out / dist
	return mid + out * 3, out, axis
end

-- blood or a wound on the neck. For anything that hits near it; false = not the neck
function hg.NeckDecal(body, pos, mat, col, size)
	if not IsValid(body) or not isvector(pos) then return false end
	local at, out = AD.Neck(body, pos)
	local decalEx = util.HG_RawDecalEx or util.DecalEx
	mat = mat or AD.Mat()
	if not (at and decalEx and mat) then return false end
	decalEx(mat, body, at + out, out, col or AD.COLOR, size or 0.4, (size or 0.4) * 0.8)
	return true
end

-- world position of the wound on this body, if its stored offset is usable
local function woundWorldPos(body, w)
	local bone, lp, la = w[4], w[2], w[3]
	if isstring(bone) then bone = body:LookupBone(bone) end
	if not isnumber(bone) or bone < 0 or bone >= body:GetBoneCount() then return end
	if not isvector(lp) or lp:LengthSqr() < 0.01 then return end
	local m = body:GetBoneMatrix(bone)
	if not m then return end
	return (LocalToWorld(lp, isangle(la) and la or angle_zero, m:GetTranslation(), m:GetAngles()))
end

function AD.Paint(body, w)
	local seg = SEG[w[7]]
	if not seg then return true end -- carotid / unknown: not ours, mark done
	local a, b = bonePos(body, seg[1]), bonePos(body, seg[2])
	if not (a and b) or a:DistToSqr(b) < 1 then return false end -- not set up yet: retry
	local axis = (b - a):GetNormalized()
	local len = a:Distance(b)

	-- where along the limb: the stored hit point projected onto the bone, or
	-- the artery's usual spot (wrist entries are stored at the elbow, so the
	-- wrist always uses its own spot)
	local t = seg[3]
	local hit = not seg.wrist and woundWorldPos(body, w)
	if hit then t = math.Clamp((hit - a):Dot(axis) / len, 0.1, 0.95) end
	local center = a + axis * (len * t)

	-- outward: from the hit point if we have one, else away from the torso
	local out
	if hit and (hit - center):LengthSqr() > 0.25 then
		out = hit - center
	else
		local torso = bonePos(body, "ValveBiped.Bip01_Spine2") or body:WorldSpaceCenter()
		out = center - torso
	end
	out = out - axis * out:Dot(axis)
	if out:LengthSqr() < 0.01 then out = axis:Cross(Vector(0, 0, 1)) end
	if out:LengthSqr() < 0.01 then out = Vector(1, 0, 0) end
	out:Normalize()
	local side = axis:Cross(out)

	if seg.neck then
		-- the hole, blood around it, and a run down to the collar
		local skin = center + out * 3
		hg.NeckDecal(body, skin, nil, nil, 0.45)
		for _, ang in ipairs({ 40, -40 }) do
			local r = math.rad(ang + math.Rand(-10, 10))
			hg.NeckDecal(body, center + (out * math.cos(r) + side * math.sin(r)) * 3, nil, nil, math.Rand(0.28, 0.38))
		end
		AD.Stamp(body, a - axis * 1.5 + out * 1.5, out, math.Rand(0.45, 0.6))
		return true
	end

	local s = seg.small and 0.55 or 0.8
	AD.Stamp(body, center, out, s * math.Rand(0.95, 1.15))
	-- soaked band around the limb
	for _, ang in ipairs({ 75, -75 }) do
		local r = math.rad(ang + math.Rand(-15, 15))
		local d = out * math.cos(r) + side * math.sin(r)
		AD.Stamp(body, center + axis * math.Rand(-1, 1), d, s * math.Rand(0.7, 0.9))
	end
	-- run toward the hand / foot
	if not seg.small then
		AD.Stamp(body, center + axis * math.min(len * 0.25, 5), out, s * math.Rand(0.6, 0.75))
	end
	return true
end

function AD.Bodies(ply)
	local list = {}
	local fake = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("FakeRagdoll")
	if IsValid(fake) then list[#list + 1] = fake
	elseif ply:Alive() then list[#list + 1] = ply end
	local corpse = ply:GetNWEntity("RagdollDeath")
	if IsValid(corpse) and corpse ~= fake then list[#list + 1] = corpse end
	return list
end

local function woundsFor(body, ply)
	if body ~= ply and body.GetNetVar then
		local own = body:GetNetVar("arterialwounds")
		if istable(own) and #own > 0 then return own end
	end
	local w = ply.GetNetVar and ply:GetNetVar("arterialwounds")
	return istable(w) and w or nil
end

timer.Create("FRAC_ArteryDecals", 0.3, 0, function()
	if not hg_artery_decals:GetBool() then return end
	-- (blood detail at maximum: the blood itself runs over the body there, these lay on top of it)
	if hg.MaxBlood and hg.MaxBlood() then return end
	for _, ply in player.Iterator() do
		-- respawned: the new life starts clean
		local alive = ply:Alive()
		if alive and AD.alive[ply] == false and AD.done[ply] then
			AD.done[ply] = nil
			ply:RemoveAllDecals()
		end
		AD.alive[ply] = alive

		for _, body in ipairs(AD.Bodies(ply)) do
			local wounds = not body:IsDormant() and woundsFor(body, ply)
			-- (healed: the next cut there is painted again)
			local had = AD.done[body]
			if had and not body:IsDormant() then
				for key in pairs(had) do
					local still = false
					for i = 1, wounds and #wounds or 0 do if istable(wounds[i]) and tostring(wounds[i][7]) == key then still = true break end end
					if not still then had[key] = nil end
				end
			end
			if wounds then
				for i = 1, #wounds do
					local w = wounds[i]
					if istable(w) and SEG[w[7]] and not (w[7] == "arteria" and ply:GetNWFloat("ZC_NeckSlitAt", 0) > 0) then
						-- (w[5] is the time it last bled, not when it was cut: with it in the key the
						-- mark was painted anew several times a second, through the arm onto the hip)
						local key = tostring(w[7])
						local done = AD.done[body]
						if not (done and done[key]) then
							local ok, painted = pcall(AD.Paint, body, w)
							if ok and painted then
								done = done or {}
								done[key] = true
								AD.done[body] = done
							end
						end
					end
				end
			end
		end
	end
end)

concommand.Add("hg_artery_decals_debug", function()
	for _, ply in player.Iterator() do
		local w = ply.GetNetVar and ply:GetNetVar("arterialwounds")
		local names = {}
		if istable(w) then for i = 1, #w do names[#names + 1] = tostring(istable(w[i]) and w[i][7]) end end
		local painted = {}
		for _, body in ipairs(AD.Bodies(ply)) do
			local n = 0
			for _ in pairs(AD.done[body] or {}) do n = n + 1 end
			painted[#painted + 1] = body:GetClass() .. "=" .. n
		end
		print(string.format("[ArteryDecals] %s wounds: %s | painted: %s", ply:Nick(),
			#names > 0 and table.concat(names, ",") or "none", table.concat(painted, " ")))
	end
end)
