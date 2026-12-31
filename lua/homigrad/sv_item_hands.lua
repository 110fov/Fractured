-- Picking things up and putting them down, the server half: notices what was
-- taken from where, lets things go from the hands instead of the eyes, and tells
-- everyone nearby so the arms can do it (cl_item_hands.lua).

hg = hg or {}
util.AddNetworkString("FracItemHands")

-- a picked up weapon is raised once the hand has brought it in; from the floor, with
-- the knees bent, that takes longer (the same times are in cl_item_hands.lua)
local PICK_TIME, PICK_LOW = 0.55, 0.82

local function CanMove(ply)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply:InVehicle() then return false end
	if IsValid(ply.FakeRagdoll) or ply:GetNetVar("handcuffed", false) then return false end
	local org = ply.organism
	return not (org and org.otrub)
end

-- length that decides between one hand and two
local function Big(ent)
	local size = (ent:OBBMaxs() - ent:OBBMins()) * (ent:GetModelScale() or 1)
	return math.max(size.x, size.y, size.z) > 24
end

-- rec: what is in the hand (nil: nothing to draw). late: the arm is already on its way down
-- toss: which throw it is. rate: how fast (a tired arm is slower). held: the weapon is still
-- in the hand, there is nothing to draw but itself
local function Tell(ply, toss, big, pos, ang, rec, late, rate, held)
	net.Start("FracItemHands")
	net.WriteEntity(ply)
	net.WriteUInt(toss or 0, 4)
	net.WriteBool(big)
	net.WriteVector(pos)
	net.WriteAngle(ang)
	net.WriteString(rec and rec.model or "")
	net.WriteBool(rec and rec.org and true or false)
	if rec and rec.org then net.WriteVector(rec.org) end
	net.WriteFloat(rec and rec.scale or 1)
	net.WriteUInt(rec and rec.wep or 0, 13)
	net.WriteBool(late or false)
	net.WriteBool(rec and rec.low or false)
	net.WriteUInt(math.Clamp(math.Round((rate or 1) * 100), 20, 127), 7)
	net.WriteBool(held or false)
	net.SendPVS(ply:GetPos())
end

---------------------------------------------------------------------------
-- picking up
---------------------------------------------------------------------------
-- Many melee weapons are one model and show another (the Buck 120 is a combat knife
-- underneath): what you see on the floor is what the hand takes. org: where it is drawn
local function Look(rec, wep, pos, ang)
	local model = wep.WorldModelExchange
	if not isstring(model) or model == "" or not util.IsValidModel(model) then return end
	rec.model, rec.scale = model, wep.modelscale or 1
	if wep.DontChangeDropped and isvector(wep.weaponPos) and isangle(wep.weaponAng) then
		pos, ang = LocalToWorld(wep.weaponPos, wep.weaponAng, pos, ang)
	end
	rec.org, rec.ang = pos, ang
end

local function Record(ent, ply)
	local rec = {
		by = ply, at = CurTime(), ent = ent, pos = ent:WorldSpaceCenter(), ang = ent:GetAngles(),
		model = ent:GetModel() or "", scale = ent:GetModelScale() or 1, big = Big(ent),
	}
	if ent:IsWeapon() then Look(rec, ent, ent:GetPos(), rec.ang) end
	return rec
end

function hg.ItemGrab(ply, rec)
	if not CanMove(ply) or rec.model == "" then return false end
	if (ply.fracGrabNext or 0) > CurTime() then return false end
	if rec.pos:DistToSqr(ply:EyePos()) > 130 * 130 then return false end
	ply.fracGrabNext = CurTime() + 0.15
	rec.low = ply:OnGround() and rec.pos.z < ply:GetPos().z + 26
	Tell(ply, nil, rec.big, rec.pos, rec.ang, rec)
	return true
end

-- where a thing was when somebody reached for it; if it is gone or in their
-- inventory a moment later, that was a pickup
function hg.NoteItemUse(ply, ent)
	if not IsValid(ent) or ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsVehicle() then return end
	local old = ent.fracUse
	if old and old.by == ply and CurTime() - old.at < 0.05 then return end
	if ent:GetMoveType() ~= MOVETYPE_VPHYSICS then return end -- doors, buttons, lifts
	ent.fracUse = Record(ent, ply)
	ply.fracUseRec = ent.fracUse
end
hook.Add("PlayerUse", "frac_item_hands", function(ply, ent) hg.NoteItemUse(ply, ent) end)

hook.Add("EntityRemoved", "frac_item_hands", function(ent)
	local rec = ent.fracUse
	if not rec or rec.done or CurTime() - rec.at > 0.12 or not IsValid(rec.by) then return end
	if ent:IsWeapon() and IsValid(ent:GetOwner()) then return end
	hg.ItemGrab(rec.by, rec)
end)

hook.Add("WeaponEquip", "frac_item_hands", function(wep, ply)
	if not IsValid(ply) or not ply:IsPlayer() or wep.DontEquipInstantly or IsValid(ply.fracLootEnt) then return end
	local rec = wep.fracUse
	wep.fracUse = nil
	-- a thing that turned into this weapon as it was taken (a thrown pipe lying about): one
	-- and the same, or it would be in the right hand already while the left one brings it
	local used = ply.fracUseRec
	if not rec and used and used.ent ~= wep and not used.done and CurTime() - used.at < 0.12 then
		rec = used
		if not IsValid(used.ent) or not used.ent:IsMarkedForDeletion() then
			rec.model, rec.scale = wep:GetModel() or "", wep:GetModelScale() or 1
			Look(rec, wep, rec.pos, rec.ang)
			rec.org = nil
		end
	end
	if not rec or rec.by ~= ply or CurTime() - rec.at > 0.12 then
		-- taken by touch with E held
		if not wep.IsSpawned or not ply:KeyDown(IN_USE) then return end
		local pos = wep:WorldSpaceCenter()
		-- handed out by the game: it never lay anywhere
		if pos:DistToSqr(ply:EyePos()) > 110 * 110 or wep:GetPos():DistToSqr(ply:GetPos()) < 4 then return end
		rec = Record(wep, ply)
	end
	rec.wep, rec.done = wep:EntIndex(), true
	if hg.ItemGrab(ply, rec) then
		local time = rec.low and PICK_LOW or PICK_TIME
		ply.fracGrabWep, ply.fracGrabReady = wep, CurTime() + time
		wep.fracComing = CurTime() + time + 1 -- not a holstered weapon yet (sv_util.lua)
	end
end)

-- how long to wait before this weapon is raised (sh_utility.lua)
function hg.ItemGrabDelay(ply, wep)
	if ply.fracGrabWep ~= wep then return 0 end
	ply.fracGrabWep = nil
	return math.max((ply.fracGrabReady or 0) - CurTime(), 0)
end

---------------------------------------------------------------------------
-- letting go
---------------------------------------------------------------------------
-- (the throws themselves: sh_item_hands.lua)
function hg.TossSpeed(ply, power, kind)
	return hg.ItemMoves.Speed(ply, power, kind)
end

function hg.TossSpin(ent, amount)
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then phys:AddAngleVelocity(VectorRand() * (amount or 90)) end
end

-- something long thrown with both hands leaves them lying across, and stays that way: it turns only
-- round itself, so it comes down flat and not on its end
function hg.TossFlat(ply, ent)
	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) then return end
	local size = ent:OBBMaxs() - ent:OBBMins()
	local axis = size.x >= size.y and size.x >= size.z and Vector(1, 0, 0) or size.y >= size.z and Vector(0, 1, 0) or Vector(0, 0, 1)
	local middle = ent:WorldSpaceCenter()
	local ang = ent:GetAngles()
	local is = LocalToWorld(axis, angle_zero, vector_origin, ang)
	local to = Angle(0, ply:EyeAngles().y, 0):Right()
	if is:Dot(to) < 0 then to = to * -1 end
	local round = is:Cross(to)
	if round:LengthSqr() > 0.0001 then
		round:Normalize()
		ang:RotateAroundAxis(round, math.deg(math.acos(math.Clamp(is:Dot(to), -1, 1))))
		ent:SetAngles(ang)
		ent:SetPos(ent:GetPos() + middle - ent:WorldSpaceCenter())
		phys:SetAngles(ang)
		phys:SetPos(ent:GetPos())
	end
	phys:SetAngleVelocity(axis * math.Rand(60, 120) * (math.random(2) == 1 and 1 or -1))
end

-- the arm goes up and throws; `ent` is what it throws
function hg.TossAnim(ply, ent, both)
	if not CanMove(ply) then return end
	local rec = IsValid(ent) and Record(ent, ply) or nil
	both = both or IsValid(ent) and (ent.TwoHanded or ent.ismelee2 and ent.setlh and rec.big)
	local kind = hg.ItemMoves.PickToss(ply, both)
	if rec then rec.wep, rec.org, ent.fracToss = ent:EntIndex(), nil, kind end
	Tell(ply, kind, both and true or false, rec and rec.pos or ply:EyePos(), rec and rec.ang or ply:EyeAngles(), rec)
end

-- A weapon thrown at somebody (weapon_melee.lua): the arm swings it, it leaves the hand
-- after hg.TOSS_WINDUP seconds
hg.TOSS_WINDUP = hg.ItemMoves.WINDUP
function hg.WeaponToss(ply, wep, rate)
	if not CanMove(ply) then return end
	local kind = hg.ItemMoves.PickThrow(ply, wep)
	wep.fracToss = kind
	ply.fracTossUntil = CurTime() + 1.5
	Tell(ply, kind, false, ply:EyePos(), ply:EyeAngles(), { wep = wep:EntIndex() }, false, rate, true)
	ply:ViewPunch(Angle(-1.2, kind == 7 and -1.6 or -0.8, 0))
end

-- What was thrown starts at the eyes, most weapons do that themselves: it leaves the hand
-- instead, and goes to where they look all the same.
function hg.ThrownFromHand(ply, wep, ent, kind)
	if not IsValid(ent) or not IsValid(ply) or IsValid(ply.FakeRagdoll) then return end
	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) then return end
	local vel = phys:GetVelocity()
	local speed = vel:Length()
	if speed < 100 then return end -- it hit somebody right in front of them
	local eye, aim = ply:EyePos(), ply:GetAimVector()
	local tr = util.TraceLine({ start = eye, endpos = eye + aim * 4000, filter = { ply, ent, wep }, mask = MASK_SHOT })
	if tr.HitPos:DistToSqr(eye) < 95 * 95 then return end
	local hand = hg.TossFrom(ply, ent, kind)
	local dir = (tr.HitPos - hand):GetNormalized()
	ent:SetPos(hand)
	phys:SetPos(hand)
	phys:SetVelocity(dir * speed)
	if ent.PointFirst and ent.UpdatePointFirst then ent:UpdatePointFirst(dir) end
	if kind and hg.ItemMoves.TOSS[kind] and hg.ItemMoves.TOSS[kind].both then hg.TossFlat(ply, ent) end
end

-- the second half of a throw, for a weapon that has just left the hand
function hg.ThrowFollow(ply)
	if not CanMove(ply) then return end
	-- it is swinging already
	if (ply.fracTossUntil or 0) > CurTime() then return end
	Tell(ply, 1, false, ply:EyePos(), ply:EyeAngles(), nil, true)
end

-- where the hand is when it opens: on its path (sh_item_hands.lua), out from the shoulders
local function FromHand(ply, ent, kind)
	local T = hg.ItemMoves.TOSS[kind or 1] or hg.ItemMoves.TOSS[1]
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local x, y, z = hg.ItemMoves.At(T.hand, T.release)
	local eye = ply:EyePos()
	-- (thrown hard, the whole body has gone down and forward with it)
	local fwd, low = -2, 9
	if T.hips then fwd, low = 2, 17 end
	local to = eye + yaw:Forward() * (x + fwd) + yaw:Right() * y + Vector(0, 0, z - low)
	local tr = util.TraceHull({ start = eye, endpos = to, mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), filter = { ply, ent }, mask = MASK_SOLID })
	return tr.HitPos
end
hg.TossFrom = FromHand

-- Keeps the thing out of the world until the hand lets go of it (the clients draw
-- it in the hand meanwhile), then sends it off.
function hg.TossRelease(ply, ent, both, power, spin)
	if not IsValid(ent) then return end
	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) or not CanMove(ply) then return end
	if ent.fracHeld then return end
	ent.fracHeld = true
	local kind = ent.fracToss or 1
	local T = hg.ItemMoves.TOSS[kind]
	ent.fracToss = nil
	local solid, nodraw = ent:GetSolidFlags(), ent:GetNoDraw()
	ent:SetNoDraw(true)
	ent:AddSolidFlags(FSOLID_NOT_SOLID)
	phys:EnableMotion(false)
	timer.Simple(T.release, function()
		if not IsValid(ent) then return end
		ent.fracHeld = nil
		ent:SetNoDraw(nodraw)
		-- somebody has it already
		if ent:IsWeapon() and IsValid(ent:GetOwner()) or IsValid(ent:GetParent()) then return end
		ent:RemoveSolidFlags(FSOLID_NOT_SOLID)
		ent:AddSolidFlags(solid)
		local body = ent:GetPhysicsObject()
		if not IsValid(body) then return end
		if IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll) then
			-- by its middle, not by the origin of its model
			ent:SetPos(FromHand(ply, ent, kind) - (ent:WorldSpaceCenter() - ent:GetPos()))
		end
		body:EnableMotion(true)
		body:Wake()
		if IsValid(ply) then
			body:SetVelocity(hg.TossSpeed(ply, power, kind))
			ply:ViewPunch(Angle(1.6, kind == 2 and 1.2 or -0.5, 0.4))
			ply:EmitSound("weapons/slam/throw.wav", 50, math.random(105, 118), 0.35)
		end
		if T.both and IsValid(ply) then hg.TossFlat(ply, ent) else hg.TossSpin(ent, spin) end
		hook.Run("HG_ItemReleased", ent, ply)
	end)
end

hook.Add("PlayerCanPickupWeapon", "frac_item_hands", function(_, wep)
	if wep.fracHeld then return false end
end)

-- something you wore or had in a pocket: it goes from the hand to the ground
function hg.TossItem(ply, ent, both, power)
	if not IsValid(ent) then return end
	if not CanMove(ply) then
		ent:SetPos(FromHand(ply, ent, 1))
		return
	end
	hg.TossAnim(ply, ent, both)
	hg.TossRelease(ply, ent, both, power)
end