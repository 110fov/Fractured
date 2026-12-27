-- Looking around (+altlook) while the feet and the weapon go on as they were.
--
-- The mouse turns the view as fast as it always does and gets heavier towards the end of
-- what a neck and a back can do. It is not only the head: the chest comes round first at
-- small angles hardly at all, then more and more, the neck and the head do the rest, so
-- they can look over their shoulder while walking straight on. Let go, and the view comes
-- back by itself. LookX / LookY (degrees, right / down) are read by the cameras.

hg = hg or {}

local B = "ValveBiped.Bip01_"
local abs, clamp, exp, min, max, sqrt = math.abs, math.Clamp, math.exp, math.min, math.max, math.sqrt
local UP, STILL = Vector(0, 0, 1), Vector(0, 0, 0)

LookX, LookY = LookX or 0, LookY or 0
local wantX, wantY = 0, 0
local backX, backY = 0, 0 -- how fast it comes back

-- the last third of the way is stiff
local function Stiff(want, by, most)
	if want * by <= 0 then return want + by end
	local u = abs(want) / most
	return clamp(want + by * (1 - clamp((u - 0.6) / 0.4, 0, 1) ^ 1.6 * 0.88), -most, most)
end

hook.Add("HG.InputMouseApply", "FreezeTurning", function(tbl)
	if not hg.AltLooking or not hg.AltLooking() or not LocalPlayer():Alive() then return end
	-- the same as the mouse does to the view when nothing is held (sensitivity included)
	wantX = Stiff(wantX, tbl.x * 0.022, hg.MaxLookX or 105)
	wantY = Stiff(wantY, tbl.y * 0.022, hg.MaxLookY or 55)
	tbl.x, tbl.y = 0, 0
end)

-- once a frame. The mouse is asked for twice in some frames and once in others, so moving
-- the view up there would give big and small steps in turn
hook.Add("Think", "FracAltLook", function()
	local dt = min(RealFrameTime(), 0.1)
	if hg.AltLooking and hg.AltLooking() then
		local k = 1 - exp(-dt * 26)
		LookX, LookY = LookX + (wantX - LookX) * k, LookY + (wantY - LookY) * k
		backX, backY = 0, 0
	elseif LookX ~= 0 or LookY ~= 0 then
		-- a spring that starts softly and does not swing over
		local w = 13
		while dt > 0 do
			local h = min(dt, 1 / 120)
			backX, backY = backX + (-LookX * w * w - 2 * w * backX) * h, backY + (-LookY * w * w - 2 * w * backY) * h
			LookX, LookY = LookX + backX * h, LookY + backY * h
			dt = dt - h
		end
		if abs(LookX) + abs(LookY) < 0.02 and abs(backX) + abs(backY) < 0.3 then LookX, LookY, backX, backY = 0, 0, 0, 0 end
		wantX, wantY = LookX, LookY
	end
end)

---------------------------------------------------------------------------
-- the others see it
---------------------------------------------------------------------------
local sentX, sentY, nextSend = 0, 0, 0
hook.Add("Think", "hg_look_send", function()
	local now = RealTime()
	if now < nextSend then return end
	local off = abs(LookX - sentX) + abs(LookY - sentY)
	local rest = LookX == 0 and LookY == 0
	-- when it moves, when it is back, and now and then while it is held
	if off < 0.5 and not (rest and (sentX ~= 0 or sentY ~= 0)) and (rest or now - nextSend < 0.4) then return end
	nextSend = now + 0.06
	sentX, sentY = LookX, LookY
	net.Start("LookAway", not rest)
		net.WriteFloat(LookX)
		net.WriteFloat(LookY)
	net.SendToServer()
end)

net.Receive("LookAway", function()
	local ply = net.ReadEntity()
	local x, y = net.ReadFloat(), net.ReadFloat()
	if not IsValid(ply) then return end
	ply.LookX1 = clamp(x, -(hg.MaxLookX or 105), hg.MaxLookX or 105)
	ply.LookY1 = clamp(y, -(hg.MaxLookY or 55), hg.MaxLookY or 55)
	ply.LastLookSend = CurTime()
end)

---------------------------------------------------------------------------
-- the body
---------------------------------------------------------------------------
-- how much of it the back does: all the more the further they look. With a long gun in
-- the hands the shoulders have to stay with it
local function Chest(ply, wep, x)
	if ply:InVehicle() then return 0.24 end
	local most = 0.56
	if IsValid(wep) then
		if ishgweapon and ishgweapon(wep) then
			most = wep.IsPistolHoldType and wep:IsPistolHoldType() and 0.3 or 0.2
			if IsAimingNoScope and IsAimingNoScope(ply) then most = 0.08 end
		elseif wep.ismelee or wep.ismelee2 then most = 0.36 end
	end
	return most * (0.45 + 0.55 * clamp(abs(x) / 60, 0, 1))
end

local function Smoothed(ply)
	if ply == LocalPlayer() then return LookX, LookY end
	local now, x, y = RealTime(), ply.LookX1 or 0, ply.LookY1 or 0
	if (ply.LastLookSend or 0) + 1.6 < CurTime() then x, y = 0, 0 end
	if ply.hgLookAt ~= now then
		local k = 1 - exp(-min(now - (ply.hgLookAt or now), 0.2) * 13)
		ply.hgLookAt = now
		ply.LookX, ply.LookY = (ply.LookX or 0) + (x - (ply.LookX or 0)) * k, (ply.LookY or 0) + (y - (ply.LookY or 0)) * k
	end
	return ply.LookX or 0, ply.LookY or 0
end

-- called from hg.MoveBody (cl_move_pose.lua), after every new set of bones
function hg.LookBody(ent, ply, wep)
	if ent ~= ply then return end
	local x, y = Smoothed(ply)
	if abs(x) < 0.15 and abs(y) < 0.15 then return end
	local T = hg.PoseTools
	if not T then return end
	local flat = Angle(0, ply:InVehicle() and ply:GetAimVector():Angle().y or ply:EyeAngles().y, 0)
	local part = Chest(ply, wep, x)
	local chest = -x * part
	local rest = -x - chest
	local neck = clamp(rest * 0.42, -30, 30)
	local head = clamp(rest - neck, -52, 52)
	-- (turning about the right hand side: below zero is forward and down)
	local function Turn(name, yaw, pitch, at)
		local pivot = T.PosOf(ent, B .. name)
		if pivot then T.TurnBone(ent, B .. name, pivot, Angle(0, flat.y + at, 0):Right(), pitch, yaw, STILL) end
	end
	Turn("Spine1", chest * 0.45, -y * 0.1, chest * 0.45)
	Turn("Spine2", chest * 0.55, -y * 0.14, chest)
	Turn("Neck1", neck, -y * 0.28, chest + neck)
	Turn("Head1", head, -y * 0.42, chest + neck + head)
end