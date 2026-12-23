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
local function Tell(ply, toss, big, pos, ang, rec, late)
	net.Start("FracItemHands")
	net.WriteEntity(ply)
	net.WriteBool(toss)
	net.WriteBool(big)
	net.WriteVector(pos)
	net.WriteAngle(ang)
	net.WriteString(rec and rec.model or "")
	net.WriteFloat(rec and rec.scale or 1)
	net.WriteUInt(rec and rec.wep or 0, 13)
	net.WriteBool(late or false)
	net.WriteBool(rec and rec.low or false)
	net.SendPVS(ply:GetPos())
end

---------------------------------------------------------------------------
-- picking up
---------------------------------------------------------------------------
local function Record(ent, ply)
	return {
		by = ply, at = CurTime(), pos = ent:WorldSpaceCenter(), ang = ent:GetAngles(),
		model = ent:GetModel() or "", scale = ent:GetModelScale() or 1, big = Big(ent),
	}
end

function hg.ItemGrab(ply, rec)
	if not CanMove(ply) or rec.model == "" then return false end
	if (ply.fracGrabNext or 0) > CurTime() then return false end
	if rec.pos:DistToSqr(ply:EyePos()) > 130 * 130 then return false end
	ply.fracGrabNext = CurTime() + 0.15
	rec.low = ply:OnGround() and rec.pos.z < ply:GetPos().z + 26
	Tell(ply, false, rec.big, rec.pos, rec.ang, rec)
	return true
end

-- where a thing was when somebody reached for it; if it is gone or in their
-- inventory a moment later, that was a pickup
hook.Add("PlayerUse", "frac_item_hands", function(ply, ent)
	if not IsValid(ent) or ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsVehicle() then return end
	local old = ent.fracUse
	if old and old.by == ply and CurTime() - old.at < 0.05 then return end
	if ent:GetMoveType() ~= MOVETYPE_VPHYSICS then return end -- doors, buttons, lifts
	ent.fracUse = Record(ent, ply)
end)

hook.Add("EntityRemoved", "frac_item_hands", function(ent)
	local rec = ent.fracUse
	if not rec or CurTime() - rec.at > 0.12 or not IsValid(rec.by) then return end
	if ent:IsWeapon() and IsValid(ent:GetOwner()) then return end
	hg.ItemGrab(rec.by, rec)
end)

hook.Add("WeaponEquip", "frac_item_hands", function(wep, ply)
	if not IsValid(ply) or not ply:IsPlayer() or wep.DontEquipInstantly or IsValid(ply.fracLootEnt) then return end
	local rec = wep.fracUse
	wep.fracUse = nil
	if not rec or rec.by ~= ply or CurTime() - rec.at > 0.12 then
		-- taken by touch with E held
		if not wep.IsSpawned or not ply:KeyDown(IN_USE) then return end
		local pos = wep:WorldSpaceCenter()
		-- handed out by the game: it never lay anywhere
		if pos:DistToSqr(ply:EyePos()) > 110 * 110 or wep:GetPos():DistToSqr(ply:GetPos()) < 4 then return end
		rec = Record(wep, ply)
	end
	rec.wep = wep:EntIndex()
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
local RELEASE = 0.2 -- the hand opens (the same number is in cl_item_hands.lua)

-- overhand: out in front of you and down
function hg.TossSpeed(ply, power)
	local a = ply:EyeAngles()
	a.p = math.Clamp(a.p + 8, -40, 60)
	return ply:GetVelocity() + a:Forward() * (power or 120) * 1.7
end

function hg.TossSpin(ent, amount)
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then phys:AddAngleVelocity(VectorRand() * (amount or 90)) end
end

-- the arm goes up and throws; `ent` is what it throws
function hg.TossAnim(ply, ent, both)
	if not CanMove(ply) then return end
	local at = IsValid(ent) and ent:WorldSpaceCenter() or ply:EyePos()
	Tell(ply, true, both and true or false, at, ply:EyeAngles(), IsValid(ent) and Record(ent, ply) or nil)
end

-- the second half of a throw, for a weapon that has just left the hand
function hg.ThrowFollow(ply)
	if not CanMove(ply) then return end
	Tell(ply, true, false, ply:EyePos(), ply:EyeAngles(), nil, true)
end

-- where the hand is when it opens: in front of the face, on the right
local function FromHand(ply, ent, both)
	local aim = ply:EyeAngles()
	aim.p = math.Clamp(aim.p, -40, 45)
	local eye = ply:EyePos()
	local to = eye + aim:Forward() * 17 + aim:Right() * (both and 0 or 7) - Vector(0, 0, 3)
	local tr = util.TraceHull({ start = eye, endpos = to, mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), filter = { ply, ent }, mask = MASK_SOLID })
	return tr.HitPos
end

-- Keeps the thing out of the world until the hand lets go of it (the clients draw
-- it in the hand meanwhile), then sends it off.
function hg.TossRelease(ply, ent, both, power, spin)
	if not IsValid(ent) then return end
	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) or not CanMove(ply) then return end
	if ent.fracHeld then return end
	ent.fracHeld = true
	local solid, nodraw = ent:GetSolidFlags(), ent:GetNoDraw()
	ent:SetNoDraw(true)
	ent:AddSolidFlags(FSOLID_NOT_SOLID)
	phys:EnableMotion(false)
	timer.Simple(RELEASE, function()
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
			ent:SetPos(FromHand(ply, ent, both) - (ent:WorldSpaceCenter() - ent:GetPos()))
		end
		body:EnableMotion(true)
		body:Wake()
		if IsValid(ply) then
			body:SetVelocity(hg.TossSpeed(ply, power))
			ply:ViewPunch(Angle(1.6, -0.5, 0.4))
			ply:EmitSound("weapons/slam/throw.wav", 50, math.random(105, 118), 0.35)
		end
		hg.TossSpin(ent, spin)
	end)
end

hook.Add("PlayerCanPickupWeapon", "frac_item_hands", function(_, wep)
	if wep.fracHeld then return false end
end)

-- something you wore or had in a pocket: it goes from the hand to the ground
function hg.TossItem(ply, ent, both, power)
	if not IsValid(ent) then return end
	if not CanMove(ply) then
		ent:SetPos(FromHand(ply, ent, both))
		return
	end
	hg.TossAnim(ply, ent, both)
	hg.TossRelease(ply, ent, both, power)
end