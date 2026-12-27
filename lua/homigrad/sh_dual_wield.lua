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

-- small blades go in pairs too. Both do what the right one does (its think, its swing): with the
-- left button the left arm swings, with the right button the right one, both at once throw
local BLADES = {}
for _, c in ipairs({ "weapon_buck200knife", "weapon_kabar", "weapon_kitchenknife", "weapon_sogknife", "weapon_pocketknife", "weapon_bayonet", "weapon_tridagger",
	"weapon_scalpel", "weapon_screwdriver", "weapon_hg_scissors", "weapon_hg_boxcutter", "weapon_hg_razor", "weapon_hg_swissknife", "weapon_hg_taiga",
	"weapon_hg_kukri", "weapon_hg_cleaver", "weapon_hg_pushdagger", "weapon_hatchet", "weapon_tomahawk", "weapon_hatchethmcd" }) do BLADES[c] = true BLADES[c .. "_twin"] = true end
function D.Kind(wep)
	if D.Fits(wep) then return 1 end
	return IsValid(wep) and BLADES[wep:GetClass()] and wep.ismelee2 and wep.WorldModelExchange and 2 or nil
end
local function Pair(a, b) local k = D.Kind(a) return k ~= nil and k == D.Kind(b) end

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
	if act == gun or gun:GetOwner() ~= ply or not IsValid(act) or act.ishgweapon ~= gun.ishgweapon or not (act.ishgweapon or BLADES[act:GetClass()]) then return end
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

-- (weapon_melee.lua) which arm swings. True: the click has been dealt with
function D.Swing(wep, right)
	local ply = wep:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() or not D.Left(ply) then return false end
	local l, r = hg.KeyDown(ply, IN_ATTACK), hg.KeyDown(ply, IN_ATTACK2)
	if right then
		if l then
			if not (wep.hgThrowForceUntil and wep.hgThrowForceUntil > CurTime()) and wep:IsThrowableWeapon() then wep:SecondaryAttack(true, true) end
			return true
		end
		wep.hgDualBlade = true
		local ok, err = pcall(wep.PrimaryAttack, wep)
		wep.hgDualBlade = nil
		if not ok then ErrorNoHaltWithStack(err) end
		return true
	end
	if wep:GetInAttack() or wep:GetLastAttack() + wep:GetAttackWait() > CurTime() then return false end
	local mine = not wep.hgDualBlade
	wep.hgSwingLeft = mine
	if SERVER and ply:GetNWBool("hgDualSwL") ~= mine then ply:SetNWBool("hgDualSwL", mine) end
	return false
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
	gun.setlhik = false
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
	if side == "L" and gun.deploy then
		-- up from the hip
		local d = 1 - Ease(1 - (gun.deploy - now) / math.max(gun:DeployLen(), 0.05))
		pos = pos - u * (20 * d) - f * (9 * d) - r * (3 * d)
	end
	ang = Angle(ang.p, ang.y, ang.r)
	-- a little inwards, and each leans out to its own side
	ang:RotateAroundAxis(u, s * 0.55 * k)
	ang:RotateAroundAxis(f, s * 9 * k)
	return pos, ang
end

hook.Add("PlayerPostThink", "hg_dual", function(ply)
	if CLIENT and ply ~= LocalPlayer() then return end
	local act = ply:GetActiveWeapon()
	if IsValid(ply:GetNWEntity("hgDual")) and IsValid(act) and act.ishgweapon then D.Tick(act) end
end)
hook.Add("Player Think", "hg_dual", function(ply)
	local left = D.Left(ply)
	if left and left.Step then left:Step() end
end)

---------------------------------------------------------------------------
-- the same gun twice: the engine only lets a player have one of a kind, so each pistol has a twin
---------------------------------------------------------------------------
hook.Add("Initialize", "hg_dual_twins", function()
	for _, w in ipairs(weapons.GetList()) do
		local class = w.ClassName
		if class and not class:EndsWith("_twin") then
			local full = weapons.Get(class)
			if full and weapons.IsBasedOn(class, "homigrad_base") and (full.weaponInvCategory == 2 or full.weaponInvCategory == 4)
				and (full.IsPistol or full.HoldType == "revolver" or full.HoldType == "pistol") or BLADES[class] then
				-- (a copy of it and not one based on it: a weapon that calls self.BaseClass would call itself for ever)
				local twin = table.Copy(weapons.GetStored(class))
				twin.PrintName, twin.Category, twin.Spawnable, twin.AdminOnly, twin.hgTwinOf = full.PrintName, full.Category, false, true, class
				weapons.Register(twin, class .. "_twin")
			end
		end
	end
end)

---------------------------------------------------------------------------
-- E or R while it is asked. Neither does anything else then
---------------------------------------------------------------------------
-- (what is taken off the command here never gets to the server, so the client says it by itself)
if SERVER then
	util.AddNetworkString("hg_dual_key")
	net.Receive("hg_dual_key", function(_, ply)
		local yes = net.ReadBool()
		if ply:GetNWFloat("hgDualAsk", 0) > CurTime() then D.Answer(ply, yes) end
	end)
end
local free, said = false, 0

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
		else
			if not e then free = true end
			if said ~= ends and (r or e and free) then
				said = ends
				net.Start("hg_dual_key")
				net.WriteBool(not r)
				net.SendToServer()
			end
		end
		ply.hgDualMute = true
	elseif ply.hgDualMute then
		free = false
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

	local function Ready(gun) if gun.SetDeploy then gun:SetDeploy(0) gun.deploy = nil end end
	local function Close(ply)
		ply.hgDualOffer, ply.hgDualFree = nil, nil
		ply:SetNWFloat("hgDualAsk", 0)
	end

	-- asked at all? True: nothing is picked up or changed for now
	function D.Offer(ply, gun, switch)
		if (ply.hgDualSure or 0) > CurTime() or IsValid(ply.FakeRagdoll) then return false end
		local act = ply:GetActiveWeapon()
		if act == gun or not Pair(act, gun) or D.Left(ply) or not D.CanHold(ply) or act.reload then return false end
		local o = ply.hgDualOffer
		if o and o.gun == gun and ply:GetNWFloat("hgDualAsk", 0) > CurTime() then return true end
		ply.hgDualOffer = { gun = gun, act = act, switch = switch }
		ply.hgDualFree = not ply:KeyDown(IN_USE)
		ply:SetNWString("hgDualName", gun:GetPrintName() or "")
		ply:SetNWFloat("hgDualAsk", CurTime() + (switch and 2.5 or 5))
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
			if twin.SetInfo and gun.GetInfo then twin:SetInfo(gun:GetInfo()) end
			gun:Remove()
			gun = twin
		end
		gun.IsSpawned = nil
		ply.force_pickup = true
		ply.hgDualTake = true -- (one more than usual fits: it stays in the hand)
		ply.hgDualSure = CurTime() + 0.3
		ply:PickupWeapon(gun)
		ply.force_pickup = nil
		ply.hgDualTake = nil
		return IsValid(gun) and gun:GetOwner() == ply and gun or nil
	end

	function D.Start(ply, gun)
		local act = ply:GetActiveWeapon()
		if not IsValid(gun) or gun == act or gun:GetOwner() ~= ply or not Pair(act, gun) then return end
		ply:SetNWEntity("hgDual", gun)
		ply:SetNWFloat("hgDualAt", CurTime())
		ply.hgDualRight = act
		if gun.StartDeploy then gun:StartDeploy(CurTime()) end
		gun.hgDualHeld, act.hgDualHeld = true, true
		ply:EmitSound("homigrad/weapons/draw_pistol.mp3", 60, math.random(96, 106))
	end

	function D.Stop(ply)
		local gun = ply:GetNWEntity("hgDual")
		ply:SetNWEntity("hgDual", NULL)
		ply.hgDualRight = nil
		if IsValid(gun) then Ready(gun) end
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
					if not gun then return end
					-- (the engine puts a new gun straight into the hand)
					timer.Simple(0, function()
						if not IsValid(ply) or not IsValid(gun) or not IsValid(o.act) or not ply:Alive() or o.act:GetOwner() ~= ply then return end
						if ply:GetActiveWeapon() ~= o.act then
							ply.hgDualSure = CurTime() + 0.4
							ply:SelectWeapon(o.act:GetClass())
							Ready(o.act)
						end
						ply.hgDualKeep = CurTime() + 0.8
						D.Start(ply, gun)
						ply.hgDualKeep = CurTime() + 0.8
					end)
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
		-- (picked up just now it is not to jump into the right hand)
		if (ply.hgDualKeep or 0) > CurTime() and new == ply:GetNWEntity("hgDual") then return true end
		-- (picked up just now it is not to jump into the right hand)
		if (ply.hgDualKeep or 0) > CurTime() and new == ply:GetNWEntity("hgDual") then return true end
		if old == new or not IsValid(old) or not IsValid(new) or not Pair(old, new) or new:GetOwner() ~= ply or ply:GetNWEntity("hgDual") == new then return end
		if (ply.hgDualDrop or 0) > CurTime() then return end
		if D.Offer(ply, new, true) then return true end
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
				if e.SetInfo and gun.GetInfo then e:SetInfo(gun:GetInfo()) end
				local a, b = gun:GetPhysicsObject(), e:GetPhysicsObject()
				if IsValid(a) and IsValid(b) then b:SetVelocity(a:GetVelocity()) b:AddAngleVelocity(a:GetAngleVelocity()) end
				gun:Remove()
			end)
		end
	end)

	-- a twin that is alone now turns into the real one
	local function Alone(ply, gun)
		if not IsValid(ply) or not IsValid(gun) or gun:GetOwner() ~= ply or ply:HasWeapon(gun.hgTwinOf) then return end
		local e = ents.Create(gun.hgTwinOf)
		if not IsValid(e) then return end
		local held = ply:GetActiveWeapon() == gun
		e:SetPos(ply:GetPos() + Vector(0, 0, 30))
		e:Spawn()
		if e.SetInfo and gun.GetInfo then e:SetInfo(gun:GetInfo()) end
		e:SetNWFloat("hgBlood", gun:GetNWFloat("hgBlood", 0))
		ply.force_pickup, ply.hgDualTake, ply.hgDualSure = true, true, CurTime() + 0.4
		ply:PickupWeapon(e)
		ply.force_pickup, ply.hgDualTake = nil, nil
		if e:GetOwner() ~= ply then e:Remove() return end
		if held then
			ply:SelectWeapon(e:GetClass())
			Ready(e)
			timer.Simple(0, function() if IsValid(e) then Ready(e) end end)
		end
		gun:Remove()
	end

	hook.Add("Think", "hg_dual", function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local ask = ply:GetNWFloat("hgDualAsk", 0)
			if ask > 0 then
				local o = ply.hgDualOffer
				-- picked out of the pocket and nothing said: just that one then
				if ask < now and o and o.switch then D.Answer(ply, false)
				elseif ask < now or not o or not IsValid(o.gun) or ply:GetActiveWeapon() ~= o.act or not D.CanHold(ply)
					or o.gun:GetOwner() ~= ply and o.gun:GetPos():DistToSqr(ply:EyePos()) > 130 * 130 then Close(ply) end
			end
			local gun = ply:GetNWEntity("hgDual")
			if IsValid(gun) or ply.hgDualRight then
				local act, right = ply:GetActiveWeapon(), ply.hgDualRight
				if not IsValid(gun) or gun:GetOwner() ~= ply or not ply:Alive() then D.Stop(ply)
				elseif act == gun and (ply.hgDualKeep or 0) > now and IsValid(right) and right:GetOwner() == ply then
					-- put into the right hand all the same: back
					ply:SetActiveWeapon(right)
					Ready(right)
				elseif act ~= right then
					local lost = not IsValid(right) or right:IsMarkedForDeletion() or right:GetOwner() ~= ply
					D.Stop(ply)
					if lost then
						-- over into the right hand with it 
						ply.hgDualDrop = now + 0.4
						ply:SelectWeapon(gun:GetClass())
						-- (after a throw the arm has to come back first)
						ply:SetNWFloat("hgDualPass", gun.ismelee2 and now + 0.22 or now)
						Ready(gun)
						timer.Simple(0, function() if IsValid(gun) then Ready(gun) end end)
						if gun.hgTwinOf then timer.Simple(0.06, function() Alone(ply, gun) end) end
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
hook.Add("PlayerSwitchWeapon", "hg_dual", function(ply, old, new)
	-- (the server asks; without this it flickers)
	if old ~= new and Pair(old, new) and not old.reload and not D.Left(ply) and D.CanHold(ply) then return true end
end)

local GRIP = { -38, -52, -34, w = 1 }
local FINGERS = {}
for i = 0, 4 do for _, j in ipairs({ "", "1", "2" }) do FINGERS[#FINGERS + 1] = "Finger" .. i .. j end end
-- the left fingers lie round the grip like the right ones do
local function Mirror(ent, n)
	local rb, lb = ent:LookupBone(B .. "R_Hand"), ent:LookupBone(B .. "L_Hand")
	local rm, lm = rb and ent:GetBoneMatrix(rb), lb and ent:GetBoneMatrix(lb)
	if not rm or not lm then return end
	local function Frame(m)
		local a, d = m:GetAngles(), m:GetTranslation() - rm:GetTranslation()
		local x, y = a:Forward(), a:Right()
		x, y, d = x - n * (2 * n:Dot(x)), y - n * (2 * n:Dot(y)), d - n * (2 * n:Dot(d))
		return d, x:AngleEx(y:Cross(x))
	end
	local _, hand = Frame(rm)
	for _, name in ipairs(FINGERS) do
		local from, to = ent:LookupBone(B .. "R_" .. name), ent:LookupBone(B .. "L_" .. name)
		local m = from and to and ent:GetBoneMatrix(from)
		local own = m and ent:GetBoneMatrix(to)
		if own then
			local p, a = Frame(m)
			p, a = WorldToLocal(p, a, vector_origin, hand)
			p, a = LocalToWorld(p, a, lm:GetTranslation(), lm:GetAngles())
			own:SetTranslation(p)
			own:SetAngles(a)
			ent:SetBoneMatrix(to, own)
		end
	end
end
function D.Arms(ent, ply)
	if ent ~= ply then return end
	local L, H = hg.LimpKit, hg.FracHands
	if not L or not H then return end
	local left = D.Left(ply)
	local now = CurTime()
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	if left and not left.ishgweapon then return D.BladeArms(ent, ply, ply:GetActiveWeapon(), left, r, u) end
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
			local _, muzzle, along = left:GetTrace(nil, nil, nil, true)
			local n = r
			if along then
				n = along:Right()
				if math.abs(n:Dot(u)) > math.abs(along:Up():Dot(u)) then n = along:Up() end
			end
			local function Flip(v) return v - n * (2 * n:Dot(v)) end
			local x, y = Flip(turn:Forward()), Flip(turn:Right())
			if muzzle then at = at - n * (2 * n:Dot(at - muzzle)) end
			local ang = x:AngleEx(y:Cross(x))
			local w = Ease(left.hgDualUp or 1)
			L.PutArm(ent, "L", at, ang, r * -0.75 - u * 0.8, w)
			Mirror(ent, r)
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
			local act = ply:GetActiveWeapon()
			local wm = IsValid(act) and act.ismelee2 and act.worldModel
			local wb = IsValid(wm) and wm:LookupBone(B .. "R_Hand")
			m = wb and (act.hgHold and act.hgHold[wb] or wm:GetBoneMatrix(wb)) or m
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

-- where a blade sits in a right hand that just holds it: hand to model, measured once
local HOLD = {}
local function Hold(wep)
	local c = wep:GetClass()
	if HOLD[c] then return HOLD[c][1], HOLD[c][2], HOLD[c][3] end
	local m = ClientsideModel(wep.WorldModelReal or wep.WorldModel)
	if not IsValid(m) then return end
	m:SetNoDraw(true)
	m:SetPos(vector_origin)
	m:SetAngles(angle_zero)
	local seq = m:LookupSequence(wep.AnimList and wep.AnimList.idle or "idle") or 0
	m:ResetSequence(math.max(seq, 0))
	m:SetCycle(0)
	m:SetupBones()
	local hb = m:LookupBone(B .. "R_Hand")
	local a, b = hb and m:GetBoneMatrix(hb), m:GetBoneMatrix(wep.basebone or 1)
	if a and b then
		local p, q = LocalToWorld(wep.weaponPos, wep.weaponAng, b:GetTranslation(), b:GetAngles())
		p, q = WorldToLocal(p, q, a:GetTranslation(), a:GetAngles())
		-- the side it is thin on: turned over that it looks like its mirror image. And the side it is long on
		-- (from what is really there: the box around some of them is nonsense)
		local lo, hi = Vector(999, 999, 999), Vector(-999, -999, -999)
		for _, mesh in ipairs(util.GetModelMeshes(wep.WorldModelExchange) or {}) do
			for _, v in ipairs(mesh.verticies) do for i = 1, 3 do lo[i], hi[i] = math.min(lo[i], v.pos[i]), math.max(hi[i], v.pos[i]) end end
		end
		if lo.x > hi.x then lo, hi = Vector(-1, -0.4, -5), Vector(1, 0.4, 5) end
		local size = hi - lo
		local thin = size.x < size.y and size.x < size.z and 1 or size.y < size.z and 2 or 3
		local long = size.x > size.y and size.x > size.z and 1 or size.y > size.z and 2 or 3
		local a1, b1 = (lo + hi) / 2, (lo + hi) / 2
		a1[long], b1[long] = lo[long] * (wep.modelscale or 1), hi[long] * (wep.modelscale or 1)
		HOLD[c] = { p, q, thin, a1, b1 }
	end
	m:Remove()
	if HOLD[c] then return HOLD[c][1], HOLD[c][2], HOLD[c][3] end
end

-- where the blade points, in the hand. pose: hand to model
local PALM = Vector(3.2, 0.9, 0)
local function Points(wep, p, a)
	local h = HOLD[wep:GetClass()]
	local e1, e2 = LocalToWorld(h[4], angle_zero, p, a), LocalToWorld(h[5], angle_zero, p, a)
	if e1:DistToSqr(PALM) > e2:DistToSqr(PALM) then e1, e2 = e2, e1 end
	return (e2 - e1):GetNormalized()
end

local function Flip(p, a, thin)
	-- left and right swapped, in the space of the eyes
	local x, y, z = a:Forward(), a:Right(), a:Up()
	x.y, y.y, z.y = -x.y, -y.y, -z.y
	if thin == 1 then x = -x elseif thin == 3 then z = -z end
	return Vector(p.x, -p.y, p.z), x:AngleEx(z)
end

function D.BladeArms(ent, ply, act, left, r, u)
	local L = hg.LimpKit
	local rb, lb = ent:LookupBone(B .. "R_Hand"), ent:LookupBone(B .. "L_Hand")
	local rm = rb and ent:GetBoneMatrix(rb)
	if not rm or not lb or act.hgDraw then left.hgBladeAt = nil return end
	local eye, look = ply:EyePos(), ply:EyeAngles()
	-- (from the model that swings, not from the hand: this may be done twice in one frame)
	local wb = IsValid(act.worldModel) and act.worldModel:LookupBone(B .. "R_Hand")
	rm = wb and (act.hgHold and act.hgHold[wb] or act.worldModel:GetBoneMatrix(wb)) or rm
	local p, a = WorldToLocal(rm:GetTranslation(), rm:GetAngles(), eye, look)
	local busy = act:GetInAttack() or act:GetLastAttack() + act:GetAttackWait() > CurTime() or act.hgCharge ~= nil
	local mine = act.hgSwingLeft
	if ply ~= LocalPlayer() then mine = ply:GetNWBool("hgDualSwL") end
	local st = act.hgStillHand
	if not st or not busy then
		if not st then st = { Vector(p), Angle(a) } act.hgStillHand = st
		else st[1], st[2] = LerpVector(math.min(FrameTime() * 12, 1), st[1], p), LerpAngle(math.min(FrameTime() * 12, 1), st[2], a) end
	end
	act.hgLeftW = math.Approach(act.hgLeftW or 0, busy and mine and 1 or 0, FrameTime() * (busy and mine and 32 or 9))
	local k = Ease(act.hgLeftW)
	local up = Ease((CurTime() - ply:GetNWFloat("hgDualAt", 0)) / 0.5)
	-- the left one
	local lp, la = LerpVector(k, st[1], p), LerpAngle(k, st[2], a)
	local hp, ha = Flip(lp, la, 3)
	hp, ha = LocalToWorld(hp, ha, eye, look)
	L.PutArm(ent, "L", hp - u * (14 * (1 - up)), ha, r * -0.75 - u * 0.8, up)
	Mirror(ent, r)
	local lm = ent:GetBoneMatrix(lb)
	local kp, ka, thin = Hold(left)
	if lm and kp then
		local op, oa = Hold(act)
		if op and act.hgInHand then
			local ip, ia = act.hgInHand:GetTranslation(), act.hgInHand:GetAngles()
			if left:GetClass():gsub("_twin$", "") == act:GetClass():gsub("_twin$", "") then kp, ka = ip, ia
			else
				local mine, his = Points(left, kp, ka), Points(act, ip, ia)
				if mine:Dot(his) < 0 then
					-- the other way round in the fist
					local axis = mine:Cross(his)
					axis = axis:LengthSqr() > 0.02 and axis:GetNormalized() or Vector(0, 1, 0)
					ka = Angle(ka)
					ka:RotateAroundAxis(axis, 180)
					local off = Angle(0, 0, 0)
					off:RotateAroundAxis(axis, 180)
					local d = kp - PALM
					d:Rotate(off)
					kp = PALM + d
				end
			end
		end
		local bp, ba = LocalToWorld(kp, ka, lp, la)
		bp, ba = Flip(bp, ba, thin)
		local wp, wa = LocalToWorld(bp, ba, eye, look)
		wp, wa = WorldToLocal(wp, wa, hp, ha)
		left.hgBladeAt = { LocalToWorld(wp, wa, lm:GetTranslation(), lm:GetAngles()) }
	end
	-- the right one stays where it is meanwhile
	act.hgDualHold = nil
	if k > 0 then
		local tp, ta = LocalToWorld(st[1], st[2], eye, look)
		L.PutArm(ent, "R", tp, ta, r * 0.75 - u * 0.8, k)
		act.hgDualHold = ent:GetBoneMatrix(rb)
	end
end

-- (weapon_melee.lua) the right one goes along with a hand that is kept out of the swing
function D.BladePlace(wep, pos, ang)
	local ply = wep:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() or not D.Left(ply) then return pos, ang end
	local m = Matrix()
	m:SetTranslation(pos)
	m:SetAngles(ang)
	local b = wep.worldModel:LookupBone(B .. "R_Hand")
	b = b and wep.worldModel:GetBoneMatrix(b)
	if not b then return pos, ang end
	-- (how it lies in the hand: turned over for a stab, the left one does the same)
	local rel = b:GetInverse() * m
	wep.hgInHand = rel
	if not wep.hgDualHold then return pos, ang end
	m = wep.hgDualHold * rel
	return m:GetTranslation(), m:GetAngles()
end
function D.DrawLeft(ply)
	local left = IsValid(ply) and ply:IsPlayer() and D.Left(ply)
	if not left or left.ishgweapon or not left.hgBladeAt then return end
	local m = left.hgLeftModel
	if not IsValid(m) then
		m = ClientsideModel(left.WorldModelExchange)
		if not IsValid(m) then return end
		m:SetNoDraw(true)
		left.hgLeftModel = m
		left:CallOnRemove("hg_left_model", function() if IsValid(m) then m:Remove() end end)
	end
	local at = left.hgBladeAt
	m:SetModelScale(left.modelscale or 1)
	m:SetRenderOrigin(at[1])
	m:SetRenderAngles(at[2])
	m:SetPos(at[1])
	m:SetAngles(at[2])
	m:SetupBones()
	m:DrawModel()
	if hg.DrawWeaponBlood then hg.DrawWeaponBlood(left, m) end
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
	surface.SetFont("FracK_Text")
	local one, two = "hold both", me:GetActiveWeapon().ishgweapon and "change gun" or "change blade"
	local w1, w2 = surface.GetTextSize(one), surface.GetTextSize(two)
	local half = math.max(w1, w2) + K.U(74)
	K.Grad("l", cx, y - K.U(44), half + K.U(40), K.U(92), 0, 0, 0, a * 0.55)
	K.Grad("r", cx - half - K.U(40), y - K.U(44), half + K.U(40), K.U(92), 0, 0, 0, a * 0.55)
	K.Text(name, "FracK_Text", cx, y - K.U(24), Color(236, 228, 214, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	-- (how long it still asks)
	local left = math.Clamp((ends - CurTime()) / 5, 0, 1)
	surface.SetDrawColor(178, 40, 34, a)
	surface.DrawRect(cx - half * left * 0.5, y - K.U(8), half * left, math.max(K.U(2), 1))
	K.Key(cx - half + K.U(10), y + K.U(6), use, a, true)
	K.Text(one, "FracK_Text", cx - half + K.U(56), y + K.U(20), Color(236, 228, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	K.Key(cx + K.U(24), y + K.U(6), rel, a, true)
	K.Text(two, "FracK_Text", cx + K.U(70), y + K.U(20), Color(236, 228, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end)