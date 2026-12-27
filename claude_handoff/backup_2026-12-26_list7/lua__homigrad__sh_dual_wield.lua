-- Two pistols at once. With one in the hand, taking another one (off the ground or out of the pocket)
-- asks first: E holds both, R only changes the gun. The left button fires the left one, the right
-- button the right one. No sights, more recoil and no hand free to reload. When the right one is gone
-- (dropped, knocked away) the left one is passed over into the right hand.
--
-- The left gun is a weapon the player carries like any other; ply:GetNWEntity("hgDual") says which.
--   hg.Dual.Left(ply)   the left gun while it is really held there, or nil
hg = hg or {}
hg.Dual = hg.Dual or {}
local D = hg.Dual
local B = "ValveBiped.Bip01_"
local PASS = 0.75 -- seconds from the left hand into the right one
D.Recoil = 1.45

local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

function D.Fits(wep)
	return IsValid(wep) and wep.ishgweapon and wep.IsPistolHoldType and wep:IsPistolHoldType() and not wep.NoDual
		and (wep.weaponInvCategory == 2 or wep.weaponInvCategory == 4) and wep.shouldntDrawHolstered ~= false
end

function D.CanHold(ply)
	if not ply:Alive() or ply:InVehicle() or ply:GetNetVar("handcuffed", false) or IsValid(ply:GetNWEntity("hgHead")) then return false end
	local org = ply.organism
	if org and (org.otrub or org.larmamputated or org.rarmamputated) then return false end
	return not (hg.ArmLimp and (hg.ArmLimp(ply, "L") or hg.ArmLimp(ply, "R"))) and hg.CanUseLeftHand(ply)
end

function D.Left(ply)
	if not ply.GetNWEntity then return end
	local gun = ply:GetNWEntity("hgDual")
	if not IsValid(gun) or IsValid(ply.FakeRagdoll) or ply:InVehicle() then return end
	local act = ply:GetActiveWeapon()
	if act == gun or gun:GetOwner() ~= ply or not IsValid(act) or not act.ishgweapon then return end
	return gun
end

-- which hand the gun is in: "L", "R", or nil when only one is held
function D.Side(gun)
	local ply = gun:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local left = D.Left(ply)
	if not left then return end
	return left == gun and "L" or ply:GetActiveWeapon() == gun and "R" or nil
end

-- the buttons as this gun sees them: its own trigger is IN_ATTACK, nobody aims
function D.Key(gun, side, key)
	if key == IN_ATTACK2 or key == IN_RELOAD then return false end
	if key == IN_ATTACK then return hg.KeyDown(gun:GetOwner(), side == "L" and IN_ATTACK or IN_ATTACK2) end
	return hg.KeyDown(gun:GetOwner(), key)
end

-- both triggers. From the right gun's Think, on the server and for the player themself
function D.Tick(right)
	local ply = right:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local left = D.Left(ply)
	if not left or ply:GetActiveWeapon() ~= right or CLIENT and not IsFirstTimePredicted() then return end
	for i = 1, 2 do
		local gun = i == 1 and left or right
		local down = ply:KeyDown(i == 1 and IN_ATTACK or IN_ATTACK2) and not ply:KeyDown(IN_USE)
		if down and (gun.Primary.Automatic or not gun.hgDualHeld) then
			gun.hgDualFire = true
			local ok, err = pcall(gun.PrimaryAttack, gun)
			gun.hgDualFire = nil
			if not ok then ErrorNoHaltWithStack(err) end
		end
		gun.hgDualHeld = down
	end
end

-- where the hands have them (homigrad_base/sh_worldmodel.lua). pos, ang: where one gun alone would be
function D.Place(gun, ply, pos, ang)
	local side = D.Side(gun)
	local now = CurTime()
	local passed = ply:GetNWFloat("hgDualPass", 0)
	local k, s = 0, 0
	if side then
		k, s = 1, side == "L" and -1 or 1
		local from = ply:GetNWFloat("hgDualAt", 0)
		if side == "R" then k = Ease((now - from) / 0.5) end
	elseif now - passed < PASS and gun == ply:GetActiveWeapon() then
		k, s = 1 - Ease((now - passed) / PASS), -1
	end
	if k <= 0 then return pos, ang end
	local eye = hg.eye and hg.eye(ply) or ply:EyePos()
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	local side_ = (pos - eye):Dot(r)
	pos = pos + r * ((s * 6.2 - side_) * k) - u * (1.2 * k) - f * (1.5 * k)
	if not side then
		-- passed over in front of the chest: down, close to the body and up again
		local arc = math.sin(k * math.pi)
		pos = pos - u * (5 * arc) - f * (5 * arc)
	end
	ang = Angle(ang.p, ang.y, ang.r)
	-- a little inwards, and each leans out to its own side
	ang:RotateAroundAxis(u, s * 0.55 * k)
	ang:RotateAroundAxis(f, s * 9 * k)
	return pos, ang
end

---------------------------------------------------------------------------
-- the same gun twice: the engine only lets a player have one of a kind, so each pistol has a twin
---------------------------------------------------------------------------
hook.Add("Initialize", "hg_dual_twins", function()
	for _, w in ipairs(weapons.GetList()) do
		local class = w.ClassName
		if class and not class:EndsWith("_twin") then
			local full = weapons.Get(class)
			if full and full.ishgweapon and (full.weaponInvCategory == 2 or full.weaponInvCategory == 4)
				and (full.IsPistol or full.HoldType == "revolver" or full.HoldType == "pistol") then
				weapons.Register({ Base = class, PrintName = full.PrintName, Category = full.Category, Spawnable = false, AdminOnly = true, hgTwinOf = class }, class .. "_twin")
			end
		end
	end
end)

---------------------------------------------------------------------------
-- E or R while it is asked. Neither does anything else then
---------------------------------------------------------------------------
hook.Add("StartCommand", "hg_dual", function(ply, cmd)
	local ends = ply:GetNWFloat("hgDualAsk", 0)
	if ends > CurTime() then
		local e, r = cmd:KeyDown(IN_USE), cmd:KeyDown(IN_RELOAD)
		cmd:RemoveKey(IN_USE)
		cmd:RemoveKey(IN_RELOAD)
		if SERVER then
			-- (the E that picked it up has to be let go of first)
			if not e then ply.hgDualFree = true end
			if r then D.Answer(ply, false) elseif e and ply.hgDualFree then D.Answer(ply, true) end
		end
		ply.hgDualMute = true
	elseif ply.hgDualMute then
		if not cmd:KeyDown(IN_USE) and not cmd:KeyDown(IN_RELOAD) then ply.hgDualMute = nil return end
		cmd:RemoveKey(IN_USE)
		cmd:RemoveKey(IN_RELOAD)
	end
end)

if SERVER then
	local SAY = { "I can't. I don't have any free hands.", "Both of my hands are full. I can't reload like this.", "I can't reload, I don't have a free hand." }
	function D.NoReload(gun)
		local ply = gun:GetOwner()
		if not D.Side(gun) then return false end
		if (ply.hgDualTold or 0) < CurTime() then
			ply.hgDualTold = CurTime() + 2.5
			ply:Notify(SAY[math.random(#SAY)], 1, "dual_reload", 0)
		end
		return true
	end

	local function Close(ply)
		ply.hgDualOffer, ply.hgDualFree = nil, nil
		ply:SetNWFloat("hgDualAsk", 0)
	end

	-- asked at all? True: nothing is picked up or changed for now
	function D.Offer(ply, gun)
		if (ply.hgDualSure or 0) > CurTime() or IsValid(ply.FakeRagdoll) then return false end
		local act = ply:GetActiveWeapon()
		if act == gun or not D.Fits(act) or not D.Fits(gun) or D.Left(ply) or not D.CanHold(ply) or act.reload then return false end
		local o = ply.hgDualOffer
		if o and o.gun == gun and ply:GetNWFloat("hgDualAsk", 0) > CurTime() then return true end
		ply.hgDualOffer = { gun = gun, act = act }
		ply.hgDualFree = not ply:KeyDown(IN_USE)
		ply:SetNWString("hgDualName", gun:GetPrintName() or "")
		ply:SetNWFloat("hgDualAsk", CurTime() + 5)
		return true
	end

	local function Take(ply, gun)
		if gun:GetOwner() == ply then return gun end
		local class = gun:GetClass()
		if ply:HasWeapon(class) then
			local base = gun.hgTwinOf or class
			local other = ply:HasWeapon(base) and base .. "_twin" or base
			if ply:HasWeapon(other) or not weapons.GetStored(other) then return end
			local twin = ents.Create(other)
			if not IsValid(twin) then return end
			twin:SetPos(ply:GetPos() + Vector(0, 0, 30))
			twin:Spawn()
			twin:SetInfo(gun:GetInfo())
			gun:Remove()
			gun = twin
		end
		gun.IsSpawned = nil
		ply.force_pickup = true
		ply.hgDualSure = CurTime() + 0.3
		ply:PickupWeapon(gun)
		ply.force_pickup = nil
		return IsValid(gun) and gun:GetOwner() == ply and gun or nil
	end

	function D.Start(ply, gun)
		local act = ply:GetActiveWeapon()
		if not IsValid(gun) or gun == act or gun:GetOwner() ~= ply or not D.Fits(act) then return end
		ply:SetNWEntity("hgDual", gun)
		ply:SetNWFloat("hgDualAt", CurTime())
		ply.hgDualRight = act
		gun:StartDeploy(CurTime())
		gun.hgDualHeld, act.hgDualHeld = true, true
		ply:EmitSound("homigrad/weapons/draw_pistol.mp3", 60, math.random(96, 106))
	end

	function D.Stop(ply)
		local gun = ply:GetNWEntity("hgDual")
		ply:SetNWEntity("hgDual", NULL)
		ply.hgDualRight = nil
		if IsValid(gun) then gun:SetDeploy(0) gun.deploy = nil end
	end

	function D.Answer(ply, both)
		local o = ply.hgDualOffer
		Close(ply)
		if not o or not IsValid(o.gun) or ply:GetActiveWeapon() ~= o.act then return end
		local gun = o.gun
		local mine = gun:GetOwner() == ply
		if not mine and (IsValid(gun:GetOwner()) or gun:GetPos():DistToSqr(ply:EyePos()) > 130 * 130) then return end
		timer.Simple(0, function()
			if not IsValid(ply) or not IsValid(gun) or not ply:Alive() then return end
			ply.hgDualSure = CurTime() + 0.4
			if both then
				if D.CanHold(ply) then
					gun = Take(ply, gun)
					if gun then D.Start(ply, gun) end
				end
			else
				if not mine and ply:HasWeapon(gun:GetClass()) then
					local old = ply:GetWeapon(gun:GetClass())
					ply:DropWeapon(old)
				end
				gun = Take(ply, gun)
				if gun then ply:SelectWeapon(gun:GetClass()) end
			end
		end)
	end

	-- another pistol out of the pocket while one is in the hand
	hook.Add("PlayerSwitchWeapon", "hg_dual", function(ply, old, new)
		if old == new or not D.Fits(old) or not D.Fits(new) or new:GetOwner() ~= ply or ply:GetNWEntity("hgDual") == new then return end
		if (ply.hgDualDrop or 0) > CurTime() then return end
		if D.Offer(ply, new) then return true end
	end)

	hook.Add("PlayerDroppedWeapon", "hg_dual", function(ply, gun)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if ply:GetNWEntity("hgDual") == gun then D.Stop(ply) end
		-- lying on the ground it is an ordinary one again
		if gun.hgTwinOf then
			timer.Simple(0, function()
				if not IsValid(gun) or IsValid(gun:GetOwner()) then return end
				local e = ents.Create(gun.hgTwinOf)
				if not IsValid(e) then return end
				e:SetPos(gun:GetPos())
				e:SetAngles(gun:GetAngles())
				e.IsSpawned, e.init = true, true
				e:Spawn()
				e.IsSpawned, e.init = true, true
				e:SetInfo(gun:GetInfo())
				local a, b = gun:GetPhysicsObject(), e:GetPhysicsObject()
				if IsValid(a) and IsValid(b) then b:SetVelocity(a:GetVelocity()) b:AddAngleVelocity(a:GetAngleVelocity()) end
				gun:Remove()
			end)
		end
	end)

	hook.Add("Think", "hg_dual", function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local ask = ply:GetNWFloat("hgDualAsk", 0)
			if ask > 0 then
				local o = ply.hgDualOffer
				if ask < now or not o or not IsValid(o.gun) or ply:GetActiveWeapon() ~= o.act or not D.CanHold(ply)
					or o.gun:GetOwner() ~= ply and o.gun:GetPos():DistToSqr(ply:EyePos()) > 130 * 130 then Close(ply) end
			end
			local gun = ply:GetNWEntity("hgDual")
			if IsValid(gun) or ply.hgDualRight then
				local act, right = ply:GetActiveWeapon(), ply.hgDualRight
				if not IsValid(gun) or gun:GetOwner() ~= ply or not ply:Alive() then D.Stop(ply)
				elseif act ~= right then
					local lost = not IsValid(right) or right:GetOwner() ~= ply
					D.Stop(ply)
					if lost then
						-- over into the right hand with it
						ply.hgDualDrop = now + 0.4
						ply:SelectWeapon(gun:GetClass())
						ply:SetNWFloat("hgDualPass", now)
						gun:SetDeploy(0)
						gun.deploy = nil
						timer.Simple(0, function() if IsValid(gun) then gun:SetDeploy(0) gun.deploy = nil end end)
						ply:EmitSound("physics/metal/weapon_footstep" .. math.random(2) .. ".wav", 58, math.random(105, 118), 0.6)
					end
				elseif not IsValid(ply.FakeRagdoll) and not D.CanHold(ply) then
					-- that arm cannot hold anything any more
					ply:SetNWEntity("hgDual", NULL)
					ply.hgDualRight = nil
					if ply:Alive() and not ply:InVehicle() then ply:DropWeapon(gun) end
				end
			end
		end
	end)
	return
end

---------------------------------------------------------------------------
-- client: the left arm holds it the way the right one holds the other, mirrored
---------------------------------------------------------------------------
hook.Add("Player Think", "hg_dual", function(ply)
	local left = D.Left(ply)
	if left and left.Step then left:Step() end
end)

local GRIP = { -38, -52, -34, w = 1 }
function D.Arms(ent, ply)
	if ent ~= ply then return end
	local L, H = hg.LimpKit, hg.FracHands
	if not L or not H then return end
	local left = D.Left(ply)
	local now = CurTime()
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	if left and IsValid(left.worldModel) then
		if left.hgDualFrame ~= FrameNumber() then
			left.hgDualFrame = FrameNumber()
			left:WorldModel_Transform()
			if left.deploy then
				local p = math.Clamp(1 - (left.deploy - now) / math.max(left:DeployLen(), 0.05), 0, 1)
				left.hgDualUp = p
			else left.hgDualUp = 1 end
			left.worldModel:SetupBones()
		end
		local at, turn
		local b = left:ShouldUseFakeModel() and left.worldModel:LookupBone(B .. "R_Hand")
		local m = b and left.worldModel:GetBoneMatrix(b)
		if m then at, turn = m:GetTranslation(), m:GetAngles()
		elseif left.handPos then at, turn = LocalToWorld(left.RHPosOffset, left.RHAngOffset, left.handPos - left.handAng:Up(), left.handAng) end
		if at then
			-- mirrored in the plane the barrel lies in
			local n = r * math.cos(math.rad(9)) - u * math.sin(math.rad(9))
			local _, muzzle = left:GetTrace(nil, nil, nil, true)
			local function Flip(v) return v - n * (2 * n:Dot(v)) end
			local x, y = Flip(turn:Forward()), Flip(turn:Right())
			if muzzle then at = at - n * (2 * n:Dot(at - muzzle)) end
			local ang = x:AngleEx(y:Cross(x) * -1)
			local w = Ease(left.hgDualUp or 1)
			L.PutArm(ent, "L", at, ang, r * -0.75 - u * 0.8, w)
			H.Curl(ent, "L", GRIP)
		end
		return
	end
	-- passed over: the right hand comes across to where the left one has it
	local t = (now - ply:GetNWFloat("hgDualPass", 0)) / PASS
	if t >= 0 and t < 1 then
		local rb = ent:LookupBone(B .. "R_Hand")
		local m = rb and ent:GetBoneMatrix(rb)
		local hip = ent:LookupBone(B .. "R_UpperArm")
		hip = hip and ent:GetBoneMatrix(hip)
		if m and hip then
			local gun, turn = m:GetTranslation(), m:GetAngles()
			local free = hip:GetTranslation() + f * 9 - u * 13
			local k = Ease(t / 0.45)
			L.PutArm(ent, "R", LerpVector(k, free, gun), turn, r * 0.8 - u * 0.7, 1 - Ease((t - 0.45) / 0.15))
			-- the left one brings it and lets go
			local palm = H.PalmAngle((f + u * 0.3):GetNormalized(), r)
			L.PutArm(ent, "L", gun - r * 2.5 - u * 1.5 - f * 2, palm, r * -0.8 - u * 0.7, 1 - Ease((t - 0.55) / 0.4))
			H.Curl(ent, "L", t < 0.6 and GRIP or { -6, -10, -6, w = 1 })
		end
	end
end

-- "E both, R change": two paper keys low in the middle
local shown = 0
hook.Add("HUDPaint", "hg_dual", function()
	local me = LocalPlayer()
	local K = hg.Kit
	if not IsValid(me) or not K then return end
	local ends = me:GetNWFloat("hgDualAsk", 0)
	local on = ends > CurTime() and me:Alive()
	shown = math.Approach(shown, on and 1 or 0, FrameTime() * 6)
	if shown <= 0 then return end
	local a = 255 * K.InOut(shown)
	local cx, y = ScrW() / 2, ScrH() * 0.74 + K.U(26) * (1 - K.Out(shown))
	local use = string.upper(input.LookupBinding("+use") or "e")
	local rel = string.upper(input.LookupBinding("+reload") or "r")
	local name = language.GetPhrase(me:GetNWString("hgDualName", ""))
	surface.SetFont("FracK_Row")
	local one, two = "hold both", "change gun"
	local w1, w2 = surface.GetTextSize(one), surface.GetTextSize(two)
	local half = math.max(w1, w2) + K.U(74)
	K.Grad("r", cx, y - K.U(44), half + K.U(40), K.U(92), 0, 0, 0, a * 0.55)
	K.Grad("l", cx - half - K.U(40), y - K.U(44), half + K.U(40), K.U(92), 0, 0, 0, a * 0.55)
	K.Text(name, "FracK_Row", cx, y - K.U(24), Color(236, 228, 214, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, true)
	-- (how long it still asks)
	local left = math.Clamp((ends - CurTime()) / 5, 0, 1)
	surface.SetDrawColor(178, 40, 34, a)
	surface.DrawRect(cx - half * left * 0.5, y - K.U(8), half * left, math.max(K.U(2), 1))
	K.Key(cx - half + K.U(10), y + K.U(6), use, a, true)
	K.Text(one, "FracK_Row", cx - half + K.U(48), y + K.U(20), Color(236, 228, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, true)
	K.Key(cx + K.U(24), y + K.U(6), rel, a, true)
	K.Text(two, "FracK_Row", cx + K.U(62), y + K.U(20), Color(236, 228, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, true)
end)