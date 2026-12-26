-- Taking things off the floor while you are down (fake). The arm goes to what you look at by
-- itself: hold Shift (left hand) or Alt (right hand) near a thing and that hand reaches for it
-- and takes it; what does not fit into a pocket is held on to. With the mouse buttons the arm is
-- steered to it the same way. The arms themselves: sv_control.lua.

hg = hg or {}
hg.FakeReach = hg.FakeReach or {}
local FR = hg.FakeReach

local IsValid, CurTime = IsValid, CurTime
local RANGE = 60 -- from the chest: an arm, and a hand's breadth
local TAKE = 20  -- from the hand
local GIVE_UP = 1.1 -- seconds, then it is an ordinary grab again

-- 1 something for the pockets, 2 any other small thing
local function Kind(ent)
	if ent:IsWeapon() then return not IsValid(ent:GetOwner()) and 1 or nil end
	if ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsVehicle() or ent:IsWorld() then return end
	local class = ent:GetClass()
	if class:find("gib", 1, true) or class:find("tooth", 1, true) or class:find("door", 1, true) or class:find("projectile", 1, true) then return end
	if class:sub(1, 5) == "item_" then return 1 end
	if ent:BoundingRadius() > 26 then return end
	if class:sub(1, 12) == "prop_physics" then return 2 end
	if ent:IsScripted() and ent:GetMoveType() == MOVETYPE_VPHYSICS then return 1 end
end

local sight = { mask = MASK_SOLID_BRUSHONLY }
-- what this one is looking at, near enough to be reached. was: what it was a moment ago
function FR.Pick(ply, body, was)
	local head = body:LookupBone("ValveBiped.Bip01_Head1")
	local chest = body:LookupBone("ValveBiped.Bip01_Spine2")
	local eye = head and body:GetBonePosition(head) or body:WorldSpaceCenter()
	local from = chest and body:GetBonePosition(chest) or eye
	local look = ply:EyeAngles():Forward()
	local best, least
	for _, ent in ipairs(ents.FindInSphere(from, RANGE + 14)) do
		if ent ~= ply and ent ~= body and not IsValid(ent:GetParent()) and not ent:GetNoDraw() then
			local kind = Kind(ent)
			if kind then
				local at = ent:WorldSpaceCenter()
				local far = at:Distance(from)
				local way = at - eye
				local dot = way:GetNormalized():Dot(look)
				if far < RANGE and dot > (ent == was and 0.7 or 0.82) then
					local cost = (1 - dot) * 90 + far * 0.15 + (kind - 1) * 9 - (ent == was and 4 or 0)
					if not least or cost < least then
						sight.start, sight.endpos = eye, at + vector_up * 2
						if util.TraceLine(sight).Fraction > 0.93 then best, least = ent, cost end
					end
				end
			end
		end
	end
	return best
end

if SERVER then
	-- into the pockets with it. true: it is gone from the floor
	local function Take(ply, ent)
		if hook.Run("PlayerUse", ply, ent) ~= false then ent:Use(ply, ply, USE_ON, 1) end
		if not IsValid(ent) or ent:IsMarkedForDeletion() then return true end
		if ent:IsWeapon() and not IsValid(ent:GetOwner()) then
			ply.force_pickup = true
			if hook.Run("PlayerCanPickupWeapon", ply, ent) ~= false then ply:PickupWeapon(ent) end
			ply.force_pickup = nil
		end
		return not IsValid(ent) or ent:IsMarkedForDeletion() or IsValid(ent:GetOwner()) or IsValid(ent:GetParent())
	end

	local ground = { mask = MASK_SOLID }
	local out = {}
	local function Hand(ply, body, ent, num, upper, side)
		local hand = body:GetPhysicsObjectNum(hg.realPhysNum(body, num))
		local arm = body:GetPhysicsObjectNum(hg.realPhysNum(body, upper))
		if not IsValid(hand) or not IsValid(arm) then return end
		local pos = hand:GetPos()
		local at = ent:NearestPoint(pos)
		if at:DistToSqr(ent:WorldSpaceCenter()) > 900 then at = ent:WorldSpaceCenter() end
		local way = at - pos
		local far = way:Length()
		out[side] = (at - arm:GetPos()):Angle()
		out[side .. "Step"] = far > 0.1 and way * (math.min(far, 15) / far) or vector_origin
		return far
	end

	-- nil, or which arms go to a thing just now:
	--   L, R          the way for that arm, LStep, RStep: for its hand
	--   LHold, RHold  that hand is not to take hold of the floor on its way
	--   LWeld, RWeld  it is there and does not fit in: hold on to it
	function FR.Aim(ply, body, org, wep, gun)
		local st = body.hgReach
		local lKey, rKey = ply:KeyDown(IN_SPEED), ply:KeyDown(IN_WALK)
		local lArm, rArm = not gun and ply:KeyDown(IN_ATTACK), not gun and ply:KeyDown(IN_ATTACK2)
		if not (lKey or rKey or lArm or rArm) or lKey and rKey or not org.canmove or ply:InVehicle() or (ply.HandsStun or 0) > CurTime() then
			body.hgReach = nil
			return
		end
		local now = CurTime()
		if not st then st = { at = now, next = 0 } body.hgReach = st end
		-- the hands it is about, and that have nothing in them
		local left = (lKey or lArm) and not IsValid(body.ConsLH) and not org.larmamputated and not (IsValid(wep) and wep.reload)
		local right = (rKey or rArm) and not gun and not IsValid(body.ConsRH) and not org.rarmamputated
		if not left and not right then return end
		if st.next <= now then
			st.next = now + 0.1
			local ent = FR.Pick(ply, body, st.ent)
			-- in the air a hand is there to get hold of something
			if ent then
				local hips = body:GetPos()
				ground.start, ground.endpos, ground.filter = hips, hips - vector_up * 44, { ply, body }
				if body:GetVelocity():LengthSqr() > 260 * 260 or not util.TraceLine(ground).Hit then ent = nil end
			end
			if ent ~= st.ent then st.ent, st.at = ent, now end
		end
		local ent = st.ent
		if not IsValid(ent) or ent:IsWeapon() and IsValid(ent:GetOwner()) then st.ent = nil return end
		if now - st.at > GIVE_UP or (st.taken or 0) > now then return end
		out.L, out.R, out.LHold, out.RHold, out.LWeld, out.RWeld = nil, nil, nil, nil, nil, nil
		out.ent = ent
		local lFar = left and Hand(ply, body, ent, 5, 3, "L")
		local rFar = right and Hand(ply, body, ent, 7, 2, "R")
		out.LHold, out.RHold = left and lKey, right and rKey
		local far = lKey and lFar or rKey and rFar
		if far and far < TAKE and st.tried ~= ent then
			st.tried = ent
			if Take(ply, ent) then
				st.ent, st.tried, st.taken = nil, nil, now + 0.6
				-- (the hand is full for a moment: it does not go for the floor straight away)
				if lKey then body.cooldownLH = now + 0.7 else body.cooldownRH = now + 0.7 end
				body:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 50, 110, 0.6)
				return
			end
		end
		if far and far < 7 and IsValid(ent:GetPhysicsObject()) then
			if lKey then out.LWeld = true else out.RWeld = true end
		end
		return out
	end
	return
end

---------------------------------------------------------------------------
-- client: what it would be, and with which key
---------------------------------------------------------------------------
local seen = { open = 0, next = 0 }
local names = setmetatable({}, { __mode = "k" })
local function NameOf(ent)
	if names[ent] then return names[ent] end
	local n = ent.PrintName
	if not isstring(n) or n == "" then n = "" else
		n = language.GetPhrase(n)
		if hg.LangTranslate then n = hg.LangTranslate(n) or n end
	end
	names[ent] = n
	return n
end
local function Bound(bind, else_) return string.upper(input.LookupBinding(bind) or else_) end

hook.Add("HUDPaint", "hg_fake_reach", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local body = ply:Alive() and ply:GetNWEntity("FakeRagdoll") or NULL
	local on = IsValid(body) and not ply:InVehicle() and not (ply.organism and ply.organism.otrub) and GetViewEntity() == ply and hg.LootLocal == nil
	if not on and seen.open <= 0 then seen.ent = nil return end
	local now = RealTime()
	if on and seen.next <= now then
		seen.next = now + 0.2
		local ent = FR.Pick(ply, body, seen.ent)
		if IsValid(ent) and ent ~= seen.ent then seen.open = math.min(seen.open, 0.3) end
		seen.want = ent
		if ent then seen.ent = ent end
	end
	local ent = seen.ent
	if not IsValid(ent) or ent:IsWeapon() and IsValid(ent:GetOwner()) then seen.ent, seen.open = nil, 0 return end
	seen.open = math.Approach(seen.open, on and seen.want == ent and 1 or 0, FrameTime() * 7)
	if seen.open <= 0 then return end
	local K, ui = hg.Kit, hg.InspectUI
	local at = ent:WorldSpaceCenter():ToScreen()
	if not K or not at.visible then return end
	local U = K.U
	local a = 255 * K.InOut(seen.open)
	if ui and ui.Dot then ui.Dot(at.x, at.y, a * 0.9, now * 0.8) end
	-- (a weapon has its own plate with the name on it: hud/cl_frac_weapon_callout.lua)
	local x, y = at.x + U(26), at.y + U(10)
	local name = hg.CalloutOf == ent and FrameNumber() - (hg.CalloutAt or 0) < 3 and "" or NameOf(ent)
	if name ~= "" then
		K.Text(name, "FracLook_Body", x, y, Color(236, 230, 218, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	end
	local wep = ply:GetActiveWeapon()
	local gun = IsValid(wep) and (ishgweapon(wep) or wep.ismelee2)
	y = y + U(4)
	x = x + K.Key(x, y, Bound("+speed", "SHIFT"), a, ply:KeyDown(IN_SPEED)) + U(4)
	if not gun then K.Key(x, y, Bound("+walk", "ALT"), a, ply:KeyDown(IN_WALK)) end
end)