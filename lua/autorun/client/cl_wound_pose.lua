--[[ Wound clutching, client side (server: sv_wound_clutch.lua)
	The server syncs a per-hand grip amount (0..1.2) as the
	HG_WoundClutchFingers netwearable on the ragdoll. Each client simulates
	the ragdoll's bones itself, so the hand pose is applied here.

	Like Artagdoll's AnimatedHands, a hand pressing a wound is not a fist:
	the fingers lie flat on the wound and press in ("flat" -> "tense" poses
	from Artagdoll), and a living hand trembles a little. Only past 0.8
	(a hard grip) do the fingers start to close into a clench. ]]

local FLAT = {
	Finger4  = Angle(-20, 27, 0), Finger41 = Angle(0, 8, 0),   Finger42 = Angle(0, 29, 0),
	Finger3  = Angle(-8, 12.5, 0), Finger31 = Angle(0, 39, 0), Finger32 = Angle(0, 25, 0),
	Finger2  = Angle(0, 22, 0),   Finger21 = Angle(0, -22, 0), Finger22 = Angle(0, 12, 0),
	Finger1  = Angle(2, 24, 0),   Finger11 = Angle(0, -16, 0), Finger12 = Angle(0, -12, 0),
	Finger0  = Angle(-8, -12, 0), Finger01 = Angle(12, 14, 0), Finger02 = Angle(-24, -8, 0),
}
local TENSE = {
	Finger4  = Angle(-20, 27, 0), Finger41 = Angle(0, 8, 0),   Finger42 = Angle(0, 29, 0),
	Finger3  = Angle(-8, 12.5, 0), Finger31 = Angle(0, 39, 0), Finger32 = Angle(0, 25, 0),
	Finger2  = Angle(-6, 14, 0),  Finger21 = Angle(0, -36, 0), Finger22 = Angle(0, -50, 0),
	Finger1  = Angle(6, -6, 0),   Finger11 = Angle(0, 2, 0),   Finger12 = Angle(0, -50, 0),
	Finger0  = Angle(-24, 10, 0), Finger01 = Angle(-10, -8, 0), Finger02 = Angle(28, 50, 0),
}
-- the old full clench, used only past 0.8
local CLENCH = {
	Finger0 = { 0.5, true }, Finger01 = { 0.6, true }, Finger02 = { 0.5, true },
	Finger1 = { 1.0 }, Finger11 = { 1.1 }, Finger12 = { 0.55 },
	Finger2 = { 1.0 }, Finger21 = { 1.1 }, Finger22 = { 0.55 },
	Finger3 = { 0.95 }, Finger31 = { 1.05 }, Finger32 = { 0.55 },
	Finger4 = { 0.9 }, Finger41 = { 1.0 }, Finger42 = { 0.5 },
}
local FINGER_CURL = Angle(0, -72, 0)
local THUMB_CURL = Angle(-38, 35, 0)
local THUMB_SCALE = 0.62
local ZERO_ANGLE = Angle(0, 0, 0)

local function LerpAng(t, a, b)
	return Angle(a.p + (b.p - a.p) * t, a.y + (b.y - a.y) * t, a.r + (b.r - a.r) * t)
end

-- finger bone ids per model and side, looked up once instead of 30 string
-- builds + bone lookups per body per frame
local boneIds = {}
local function FingerIds(rag, side)
	local mdl = rag:GetModel() or ""
	local m = boneIds[mdl]
	if not m then m = {} boneIds[mdl] = m end
	local ids = m[side]
	if not ids then
		ids = {}
		for name in pairs(FLAT) do
			ids[name] = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. name) or false
		end
		m[side] = ids
	end
	return ids
end

local function ApplyGrip(rag, side, amount, alive, now)
	amount = math.Clamp(amount, 0, 1.2)
	local press = math.Clamp(amount / 0.8, 0, 1)            -- open -> flat -> tense
	local clench = math.Clamp((amount - 0.8) / 0.4, 0, 1)   -- tense -> fist
	local ids = FingerIds(rag, side)
	for name, flat in pairs(FLAT) do
		local id = ids[name]
		if id then
			if amount <= 0.01 then
				rag:ManipulateBoneAngles(id, ZERO_ANGLE)
			else
				-- 0..0.4: the hand opens flat; 0.4..0.8: the fingers press in
				local ang = press < 0.5 and LerpAng(press * 2, ZERO_ANGLE, flat)
					or LerpAng((press - 0.5) * 2, flat, TENSE[name])
				if clench > 0 then
					local c = CLENCH[name]
					local full = (c[2] and THUMB_CURL or FINGER_CURL) * ((c[2] and THUMB_SCALE or c[1]) * 1.1)
					ang = LerpAng(clench, ang, full)
				end
				if alive then
					-- Artagdoll's living-hand tremble
					local n = math.sin(now * 1.85 + id * 0.3) * 2.3 * press
					ang = Angle(ang.p + n, ang.y + n * 0.5, ang.r)
				end
				rag:ManipulateBoneAngles(id, ang)
			end
		end
	end
end

-- fingers are too small to see past this range: a living grip there is only
-- re-posed when its synced value changes (no per-frame tremble)
local NEAR_SQR = 1200 * 1200

hook.Add("Think", "HG_WoundClutchFingers", function()
	local now = CurTime()
	local eye = EyePos()
	for _, ply in player.Iterator() do
		local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("FakeRagdoll")
		if not IsValid(rag) and not ply:Alive() then
			-- a corpse can still be holding its wound for a moment
			rag = ply:GetNWEntity("RagdollDeath")
		end
		if not IsValid(rag) then continue end

		local v = rag:GetNWVector("HG_WoundClutchFingers", vector_origin)
		local last = rag.hgWCFingers
		local alive = ply:Alive()
		if v[1] > 0.005 or v[2] > 0.005 then
			-- living hands tremble, so nearby ones are re-posed every frame;
			-- a dead or far grip only when the synced value changes
			local tremble = alive and rag:GetPos():DistToSqr(eye) < NEAR_SQR
			if tremble or last == nil or v ~= last then
				ApplyGrip(rag, "L", v[1], alive, now)
				ApplyGrip(rag, "R", v[2], alive, now)
				rag.hgWCFingers = v
			end
		elseif last ~= nil then
			-- released: open the hand once so no curl lingers
			ApplyGrip(rag, "L", 0, false, now)
			ApplyGrip(rag, "R", 0, false, now)
			rag.hgWCFingers = nil
		end
	end
end)
