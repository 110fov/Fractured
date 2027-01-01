-- Two at once: two pistols, two small blades, a hammer and knife, or a briefcase and pistol.
-- With one in the hand, taking another one (off the ground or out of the pocket) asks first: E holds
-- both, R only changes. Pistols: the left button fires the left one, the right button the right one. No
-- sights, more recoil and no hand free to reload. Blades: every arm swings with its own button, and held
-- down that arm winds up (melee_combat/sh_melee_charge.lua). When the right one is gone (dropped,
-- knocked away) the left one is passed over into the right hand.
--
-- The left one is a weapon the player carries like any other; ply:GetNWEntity("hgDual") says which.
--   hg.Dual.Left(ply)   the left one while it is really held there, or nil. On the floor as well
hg = hg or {}
hg.Dual = hg.Dual or {}
local D = hg.Dual
local B = "ValveBiped.Bip01_"
local PASS = 0.75 -- seconds from the left hand into the right one
D.Recoil = 1.45

local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Soft(x) x = math.Clamp(x, 0, 1) return x * x * x * (x * (x * 6 - 15) + 10) end

function D.Fits(wep)
	return IsValid(wep) and wep.ishgweapon and wep.IsPistolHoldType and wep:IsPistolHoldType() and not wep.NoDual
		and (wep.weaponInvCategory == 2 or wep.weaponInvCategory == 4) and wep.shouldntDrawHolstered ~= false
end

-- small blades. Both do what the right one does (its think, its swing), each with its own damage
local BLADES = {}
for _, c in ipairs({ "weapon_melee", "weapon_buck200knife", "weapon_kabar", "weapon_kitchenknife", "weapon_sogknife", "weapon_pocketknife", "weapon_bayonet", "weapon_tridagger",
	"weapon_scalpel", "weapon_screwdriver", "weapon_hg_scissors", "weapon_hg_boxcutter", "weapon_hg_razor", "weapon_hg_swissknife", "weapon_hg_taiga", "weapon_hg_glassshard", "weapon_hg_glassshard_taped",
	"weapon_hg_kukri", "weapon_hg_cleaver", "weapon_hg_pushdagger", "weapon_hatchet", "weapon_tomahawk", "weapon_hatchethmcd" }) do BLADES[c] = true BLADES[c .. "_twin"] = true end
-- These knives have a point and a lodged model. The hammer stays in the right hand.
local KNIVES = {}
for _, c in ipairs({ "weapon_melee", "weapon_buck200knife", "weapon_kabar", "weapon_kitchenknife", "weapon_sogknife", "weapon_pocketknife", "weapon_bayonet", "weapon_tridagger" }) do KNIVES[c] = true end
local GUN, BLADE, CASE, HAMMER = 1, 2, 3, 4
function D.IsHammer(wep)
	return IsValid(wep) and (wep.hgTwinOf or wep:GetClass()) == "weapon_hammer"
end
function D.Kind(wep)
	if not IsValid(wep) then return end
	if wep:GetClass() == "weapon_hg_briefcase" then return not (wep.GetGone and wep:GetGone()) and CASE or nil end
	if D.IsHammer(wep) then return HAMMER end
	if D.Fits(wep) then return GUN end
	return BLADES[wep:GetClass()] and wep.ismelee2 and BLADE or nil
end
-- can a and b be held together? (a briefcase only goes with a pistol)
local function Pair(a, b)
	local k, l = D.Kind(a), D.Kind(b)
	if not k or not l or a == b then return false end
	if k == CASE or l == CASE then return k == GUN or l == GUN end
	if k == HAMMER or l == HAMMER then
		local knife = k == HAMMER and b or a
		return KNIVES[knife.hgTwinOf or knife:GetClass()] == true and knife.ismelee2 == true
	end
	return k == l
end

function D.CanHold(ply)
	if not ply:Alive() or ply:InVehicle() or ply:GetNetVar("handcuffed", false) or IsValid(ply:GetNWEntity("hgHead")) then return false end
	local org = ply.organism
	if org and (org.otrub or org.larmamputated or org.rarmamputated) then return false end
	return not (hg.ArmLimp and (hg.ArmLimp(ply, "L") or hg.ArmLimp(ply, "R")))
end

function D.Left(ply)
	if not ply.GetNWEntity then return end
	local gun = ply:GetNWEntity("hgDual")
	if not IsValid(gun) or ply:InVehicle() then return end
	local act = ply:GetActiveWeapon()
	if gun:GetOwner() ~= ply or D.Kind(act) == CASE or not Pair(act, gun) then return end
	return gun
end

-- which hand the gun is in when there is one in each: "L", "R", or nil. (A pistol beside a briefcase
-- is a pistol like any other, only held in one hand: D.Case)
function D.Side(gun)
	local ply = gun:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local left = D.Left(ply)
	if not left or D.Kind(left) == CASE then return end
	return left == gun and "L" or ply:GetActiveWeapon() == gun and "R" or nil
end
function D.Case(gun)
	local ply = gun:GetOwner()
	local left = IsValid(ply) and ply:IsPlayer() and D.Left(ply)
	return left and left ~= gun and D.Kind(left) == CASE or false
end

-- the buttons as this gun sees them: its own trigger is IN_ATTACK, nobody aims
function D.Key(gun, side, key)
	if key == IN_ATTACK2 or key == IN_RELOAD then return false end
	if key == IN_ATTACK then return hg.KeyDown(gun:GetOwner(), side == "L" and IN_ATTACK or IN_ATTACK2) end
	return hg.KeyDown(gun:GetOwner(), key)
end

---------------------------------------------------------------------------
-- blades (weapon_melee.lua, melee_combat/sh_melee_charge.lua)
---------------------------------------------------------------------------
-- the button of the arm that is about to swing
function D.BladeKey(wep)
	return wep.hgDualBlade and IN_ATTACK2 or IN_ATTACK
end
function D.IsBlades(wep)
	local ply = wep:GetOwner()
	if not wep.ismelee2 or not IsValid(ply) or not ply:IsPlayer() then return false end
	return D.Left(ply) ~= nil
end

-- which arm swings. True: the click has been dealt with
function D.Swing(wep, right)
	if not D.IsBlades(wep) then return false end
	local ply = wep:GetOwner()
	if right then
		wep.hgDualBlade = true
		local ok, err = pcall(wep.PrimaryAttack, wep)
		wep.hgDualBlade = nil
		if not ok then ErrorNoHaltWithStack(err) end
		return true
	end
	local mine = not wep.hgDualBlade
	if wep:GetInAttack() or hg.MeleeCharge and hg.MeleeCharge.Busy(wep) then return false end
	local ready = wep:GetLastAttack() + wep:GetAttackWait()
	if ready > CurTime() then
		-- the other arm does not have to wait until this one is all the way back
		if wep.hgSwingLeft == mine or CurTime() < wep:GetLastAttack() + wep:GetAttackWait() * 0.45 then return false end
		wep:SetAttackWait(0)
		wep.attackwait = 0
		wep.lastattack = nil
	end
	wep.hgSwingLeft = mine
	if SERVER and ply:GetNWBool("hgDualSwL") ~= mine then ply:SetNWBool("hgDualSwL", mine) end
	return false
end

-- the blade that does the cutting just now
function D.Swung(wep)
	if not wep.ismelee2 or not wep.hgSwingLeft then return wep end
	local ply = wep:GetOwner()
	return IsValid(ply) and ply:IsPlayer() and D.Left(ply) or wep
end

-- While the left arm swings, the right weapon's code cuts with what the left one can do, and the other
-- way round through the air. Returns what puts it back
local OWN = { "DamagePrimary", "DamageSecondary", "PenetrationPrimary", "PenetrationSecondary", "PenetrationSizePrimary", "PenetrationSizeSecondary", "BleedMultiplier", "PainMultiplier",
	"BreakBoneMul", "ShockMultiplier", "ImmobilizationMul", "StaminaMul", "DamageType", "MaxPenLen", "StaminaPrimary", "StaminaSecondary", "AttackHit", "Attack2Hit", "AttackHitFlesh", "Attack2HitFlesh",
	"poisoned", "poisoned2" }
function D.Borrow(wep)
	local left = D.Swung(wep)
	if left == wep then return end
	local was = {}
	for _, k in ipairs(OWN) do was[k] = wep[k] wep[k] = left[k] end
	local a, b = wep.SwingAng, wep.SwingAng2
	if isnumber(a) then wep.SwingAng = math.NormalizeAngle(180 - a) end
	if isnumber(b) then wep.SwingAng2 = math.NormalizeAngle(180 - b) end
	return function()
		if not IsValid(wep) then return end
		if IsValid(left) then left.poisoned, left.poisoned2 = wep.poisoned, wep.poisoned2 end
		for _, k in ipairs(OWN) do wep[k] = was[k] end
		wep.SwingAng, wep.SwingAng2 = a, b
	end
end

---------------------------------------------------------------------------
-- pistols
---------------------------------------------------------------------------
-- both triggers. From the right gun's Think, on the server and for the player themself
function D.Tick(right)
	local ply = right:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local left = D.Left(ply)
	if not left or not left.ishgweapon or ply:GetActiveWeapon() ~= right or CLIENT and not IsFirstTimePredicted() then return end
	-- (on the floor E is what holds them up)
	local use = ply:KeyDown(IN_USE) and not IsValid(ply.FakeRagdoll)
	for i = 1, 2 do
		local gun = i == 1 and left or right
		local down = ply:KeyDown(i == 1 and IN_ATTACK or IN_ATTACK2) and not use
		if down and (gun.Primary.Automatic or not gun.hgDualHeld) then
			gun.hgDualFire = true
			local ok, err = pcall(gun.PrimaryAttack, gun)
			gun.hgDualFire = nil
			if not ok then ErrorNoHaltWithStack(err) end
		end
		gun.hgDualHeld = down
	end
end

-- 0 to 1 while the left one is being taken out, nil once it is there
function D.Up(ply, left)
	local len = D.Kind(left) == GUN and math.max(left:DeployLen(), 0.05) or 0.62
	local p = (CurTime() - ply:GetNWFloat("hgDualAt", 0)) / len
	return p < 1 and math.max(p, 0) or nil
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
	elseif D.Case(gun) then
		gun.setlhik = false
		return pos, ang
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
	if not left then return end
	if left.ishgweapon and left.Step then left:Step() end
	-- nobody puts one of two to their own head
	if SERVER and ply.suiciding then ply.suiciding = false end
end)

---------------------------------------------------------------------------
-- the same one twice: the engine only lets a player have one of a kind, so each has a twin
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
		if not D.Side(gun) and not D.Case(gun) then return false end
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
		if (ply.hgDualSure or 0) > CurTime() then return false end
		local act = ply:GetActiveWeapon()
		if act == gun or not Pair(act, gun) or D.Left(ply) or not D.CanHold(ply) or act.reload then return false end
		local o = ply.hgDualOffer
		if o and o.gun == gun and ply:GetNWFloat("hgDualAsk", 0) > CurTime() then return true end
		ply.hgDualOffer = { gun = gun, act = act, switch = switch }
		ply.hgDualFree = not ply:KeyDown(IN_USE)
		ply:SetNWString("hgDualName", gun:GetPrintName() or "")
		ply:SetNWInt("hgDualKind", D.Kind(gun))
		ply:SetNWFloat("hgDualLong", switch and 3 or 5)
		ply:SetNWFloat("hgDualAsk", CurTime() + (switch and 3 or 5))
		return true
	end

	-- another one out of the pocket while one is in the hand
	function D.OnSwitch(ply, old, new)
		-- (picked up just now it is not to jump into the right hand)
		if (ply.hgDualKeep or 0) > CurTime() and new == ply:GetNWEntity("hgDual") then return true end
		if old == new or not IsValid(old) or not IsValid(new) or not Pair(old, new) or new:GetOwner() ~= ply or ply:GetNWEntity("hgDual") == new then return end
		if (ply.hgDualDrop or 0) > CurTime() then return end
		if D.Offer(ply, new, true) then return true end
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
			twin:SetNWFloat("hgBlood", gun:GetNWFloat("hgBlood", 0))
			twin.poisoned2 = gun.poisoned2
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
		if not IsValid(gun) or gun == act or gun:GetOwner() ~= ply or not Pair(act, gun) or D.Kind(act) == CASE then return end
		if D.IsHammer(gun) then return end
		if ply:GetNetVar("flashlight", false) then
			ply:SetNetVar("flashlight", false)
			if IsValid(ply.flashlight) then ply.flashlight:Remove() end
		end
		ply.suiciding = false
		ply:SetNWFloat("willsuicide", 0)
		if hg.MeleeCharge and act.ismelee2 then hg.MeleeCharge.Clear(act) end
		act.hgSwingLeft = nil
		if hg.GunClub then hg.GunClub.Set(ply, act, false) hg.GunClub.Set(ply, gun, false) end
		ply:SetNWEntity("hgDual", gun)
		ply:SetNWFloat("hgDualAt", CurTime())
		ply.hgDualRight = act
		if gun.ishgweapon and gun.StartDeploy then gun:StartDeploy(CurTime()) end
		gun.hgDualHeld, act.hgDualHeld = true, true
		local kind = D.Kind(gun)
		if kind == GUN then ply:EmitSound("homigrad/weapons/draw_pistol.mp3", 60, math.random(96, 106))
		elseif isstring(gun.DeploySnd) and gun.DeploySnd ~= "" then ply:EmitSound(gun.DeploySnd, 55, math.random(98, 108)) end
	end

	function D.Stop(ply)
		local gun = ply:GetNWEntity("hgDual")
		ply:SetNWEntity("hgDual", NULL)
		local right = ply.hgDualRight
		if IsValid(right) then
			right.hgSwingLeft = nil
			if right.ismelee2 and hg.MeleeCharge then hg.MeleeCharge.Clear(right) end
		end
		ply.hgDualRight, ply.hgDualAway = nil, nil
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
						-- the briefcase is always on the left; the hammer is always on the right
						local right, left = o.act, gun
						if D.Kind(right) == CASE or D.IsHammer(left) then right, left = left, right end
						if ply:GetActiveWeapon() ~= right then
							ply.hgDualSure = CurTime() + 0.4
							if IsValid(ply.FakeRagdoll) then ply:SetActiveWeapon(right) else ply:SelectWeapon(right:GetClass()) end
							if right == o.act then Ready(right) end
						end
						ply.hgDualKeep = CurTime() + 0.8
						D.Start(ply, left)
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

	hook.Add("PlayerSwitchWeapon", "hg_dual", function(ply, old, new) return D.OnSwitch(ply, old, new) end)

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
				e:SetNWFloat("hgBlood", gun:GetNWFloat("hgBlood", 0))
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
				if act == right then ply.hgDualAway = nil end
				if not IsValid(gun) or gun:GetOwner() ~= ply or not ply:Alive() then D.Stop(ply)
				elseif act == gun and (ply.hgDualKeep or 0) > now and IsValid(right) and right:GetOwner() == ply then
					-- put into the right hand all the same: back
					ply:SetActiveWeapon(right)
					Ready(right)
				elseif act ~= right then
					local lost = not IsValid(right) or right:IsMarkedForDeletion() or right:GetOwner() ~= ply
					-- falling down and getting up the hands are empty for a moment
					ply.hgDualAway = ply.hgDualAway or now
					if not lost and not IsValid(act) and now - ply.hgDualAway < 1.5 then continue end
					D.Stop(ply)
					if lost then
						-- over into the right hand with it
						ply.hgDualDrop = now + 0.4
						ply:SelectWeapon(gun:GetClass())
						-- (after a throw the arm has to come back first)
						if not IsValid(ply.FakeRagdoll) and D.Kind(gun) ~= CASE then ply:SetNWFloat("hgDualPass", gun.ismelee2 and now + 0.22 or now) end
						Ready(gun)
						timer.Simple(0, function() if IsValid(gun) then Ready(gun) end end)
						if gun.hgTwinOf then timer.Simple(0.06, function() Alone(ply, gun) end) end
						ply:EmitSound("physics/metal/weapon_footstep" .. math.random(2) .. ".wav", 58, math.random(105, 118), 0.6)
					end
				elseif not D.CanHold(ply) then
					-- that arm cannot hold anything any more
					D.Stop(ply)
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
	if old ~= new and Pair(old, new) and not old.reload and not D.Left(ply) and D.CanHold(ply) and ply:GetNWEntity("hgDual") ~= new then return true end
end)

local GRIP = { -38, -52, -34, w = 1 }
local FINGERS = {}
for i = 0, 4 do for _, j in ipairs({ "", "1", "2" }) do FINGERS[#FINGERS + 1] = "Finger" .. i .. j end end

local function BoneOf(ent, name)
	local b = ent:LookupBone(B .. name)
	return b and ent:GetBoneMatrix(b), b
end
local function Mat(pos, ang)
	local m = Matrix()
	m:SetTranslation(pos)
	m:SetAngles(ang)
	return m
end

-- from one way of lying to another by the one shortest turn. (LerpAngle goes by pitch, yaw and roll one by one: with
-- a hand that lies on its side that threw it round every time they looked about)
local function Slerp(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	local _, rel = WorldToLocal(vector_origin, b, vector_origin, a)
	local f, l, u = rel:Forward(), -rel:Right(), rel:Up()
	local deg = math.deg(math.acos(math.Clamp((f.x + l.y + u.z - 1) / 2, -1, 1)))
	if deg < 0.05 then return b end
	local axis = Vector(l.z - u.y, u.x - f.z, f.y - l.x)
	if axis:LengthSqr() < 0.0001 then
		-- all the way round: any way will do
		axis = f.x > 0 and Vector(1, 0, 0) or u.z > 0 and Vector(0, 0, 1) or Vector(0, 1, 0)
	end
	axis:Normalize()
	axis:Rotate(a)
	local out = Angle(a.p, a.y, a.r)
	out:RotateAroundAxis(axis, deg * k)
	return out
end

local function PutArm(ent, side, pos, ang, bend, w)
	if w <= 0 then return end
	if w < 1 then
		local m = BoneOf(ent, side .. "_Hand")
		if not m then return end
		pos, ang = LerpVector(w, m:GetTranslation(), pos), Slerp(w, m:GetAngles(), ang)
	end
	hg.LimpKit.PutArm(ent, side, pos, ang, bend, 1)
end

-- what the other hand would be on the far side of a plane through `at` (n: square to it)
local function Across(pos, ang, at, n)
	local function Flip(v) return v - n * (2 * n:Dot(v)) end
	local x, y = Flip(ang:Forward()), Flip(ang:Right())
	return pos - n * (2 * n:Dot(pos - at)), x:AngleEx(y:Cross(x))
end

-- the left fingers lie round the grip like the right ones do
local function Mirror(ent)
	local rm, lm = BoneOf(ent, "R_Hand"), BoneOf(ent, "L_Hand")
	if not rm or not lm then return end
	local o, n = rm:GetTranslation(), rm:GetAngles():Up()
	local _, hand = Across(o, rm:GetAngles(), o, n)
	for _, name in ipairs(FINGERS) do
		local m, own, to = BoneOf(ent, "R_" .. name), BoneOf(ent, "L_" .. name)
		if m and own then
			to = ent:LookupBone(B .. "L_" .. name)
			local p, a = Across(m:GetTranslation(), m:GetAngles(), o, n)
			p, a = WorldToLocal(p, a, o, hand)
			p, a = LocalToWorld(p, a, lm:GetTranslation(), lm:GetAngles())
			own:SetTranslation(p)
			own:SetAngles(a)
			ent:SetBoneMatrix(to, own)
		end
	end
end

local function Yaw(ply)
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	return yaw, yaw:Forward(), yaw:Right()
end
-- where the left hand was when it set out, seen from the player
local function Was(ply, ent)
	local at = ply:GetNWFloat("hgDualAt", 0)
	local s = ply.hgDualWas
	if not s or s.at ~= at then
		s = { at = at }
		ply.hgDualWas = s
		local n = ply.hgHandsWere
		if n and n.lp and CurTime() - n.at < 0.5 then s.p, s.a = Vector(n.lp), Angle(n.la)
		else
			local m = BoneOf(ent, "L_Hand")
			if m then s.p, s.a = WorldToLocal(m:GetTranslation(), m:GetAngles(), ply:GetPos(), (Yaw(ply))) end
		end
	end
	if not s.p then return end
	return LocalToWorld(s.p, s.a, ply:GetPos(), (Yaw(ply)))
end

---------------------------------------------------------------------------
-- pistols
---------------------------------------------------------------------------
local REACH = 0.3 -- of the time it takes: until the fingers are round the grip (cl_gun_draw.lua has the same)

-- where the left hand has to be on it, from where a right one would be
local function Grip(left)
	local at, turn
	local m = left:ShouldUseFakeModel() and BoneOf(left.worldModel, "R_Hand")
	if m then at, turn = m:GetTranslation(), m:GetAngles()
	elseif left.handPos then at, turn = LocalToWorld(left.RHPosOffset, left.RHAngOffset, left.handPos - left.handAng:Up(), left.handAng) end
	if not at or not left.handAng then return end
	local _, muzzle = left:GetTrace(nil, nil, nil, true)
	return Across(at, turn, muzzle or left.handPos, left.handAng:Right())
end

local function Carry(left, model, pos, ang)
	left.desiredPos, left.desiredAng = pos, ang
	model:SetRenderOrigin(pos)
	model:SetRenderAngles(ang)
	model:SetPos(pos)
	model:SetAngles(ang)
	model:SetupBones()
end

-- (sh_worldmodel.lua, right after it was put where a gun in the left hand is held.) Out of the waistband on the left,
-- up beside the ribs with the muzzle down, tipped level and pushed out. True: still in the clothes
function D.PlaceLeft(left, ply)
	local model = left.worldModel
	if not IsValid(model) or not left.handPos then return end
	left.hgDualFrame = FrameNumber()
	model:SetupBones()
	local rag = ply.FakeRagdoll
	local p = D.Up(ply, left)
	if IsValid(rag) then
		-- on the floor it is wherever that hand is, until it is held up
		local w = math.Clamp(left.lerped_positioning or 0, 0, 1)
		local hand = BoneOf(rag, "L_Hand")
		local at, turn = Grip(left)
		if hand and at and w < 1 then
			local lp, la = WorldToLocal(model:GetPos(), model:GetAngles(), at, turn)
			lp, la = LocalToWorld(lp, la, hand:GetTranslation(), hand:GetAngles())
			local hp, ha = WorldToLocal(left.handPos, left.handAng, model:GetPos(), model:GetAngles())
			lp, la = LerpVector(w, lp, model:GetPos()), Slerp(w, la, model:GetAngles())
			left.handPos, left.handAng = LocalToWorld(hp, ha, lp, la)
			Carry(left, model, lp, la)
		end
		return p and p < REACH
	end
	if not p then return end
	local hips = BoneOf(ply, "Pelvis")
	if not hips then return p < REACH end
	local _, f, r = Yaw(ply)
	local u = vector_up
	local kept = hips:GetTranslation() - r * 5 + f * 4.2 + u * 6.5
	local q = (p - REACH) / (1 - REACH)
	local pull, push = Soft(q / 0.56), Soft((q - 0.34) / 0.66)
	local at = LerpVector(push, kept + u * (13 * pull) - r * (3.2 * pull) + f * (1.5 * pull), left.handPos)
	local tip = 1 - Soft((q - 0.3) / 0.46)
	local rel, relAng = WorldToLocal(model:GetPos(), model:GetAngles(), left.handPos, left.handAng)
	local ang = Angle(left.handAng.p, left.handAng.y, left.handAng.r)
	ang:RotateAroundAxis(r, (-82 + math.NormalizeAngle(ply:EyeAngles().p)) * tip)
	ang:RotateAroundAxis(f, -10 * tip)
	left.handPos, left.handAng = at, ang
	Carry(left, model, LocalToWorld(rel, relAng, at, ang))
	return p < REACH - 0.05
end

local function GunArm(ent, ply, left, f, r, u)
	if not IsValid(left.worldModel) then return end
	-- (it was drawn already in this frame, and the hand goes to that)
	if left.hgDualFrame ~= FrameNumber() then left:WorldModel_Transform() D.PlaceLeft(left, ply) end
	local at, turn = Grip(left)
	if not at then return end
	local p = ent == ply and D.Up(ply, left)
	local bend = r * -0.75 - u * 0.8
	if not p then
		PutArm(ent, "L", at, turn, bend, 1)
		Mirror(ent)
		return
	end
	local H = hg.FracHands
	local _, fwd, right = Yaw(ply)
	-- the elbow: up and back behind the shoulder, and down again as it goes out
	local k = Soft(p / (REACH * 0.9)) * (1 - Soft((p - 0.56) / 0.4))
	bend = LerpVector(k, bend, right * -0.75 - fwd * 0.95 - vector_up * (0.1 + 0.5 * Soft((p - 0.36) / 0.26)))
	if p < REACH then
		local was, wasAng = Was(ply, ent)
		if was then
			local go = Soft(p / REACH)
			at = LerpVector(go, was, at) + (vector_up * 5 - right * 3.5 - fwd * 1.5) * math.sin(go * math.pi)
			turn = Slerp(Soft((p / REACH - 0.1) / 0.8), wasAng, turn)
		end
	end
	PutArm(ent, "L", at, turn, bend, 1)
	local shut = Soft((p / REACH - 0.68) / 0.36)
	local w = 1 - Soft((p / REACH - 1) / 0.4)
	Mirror(ent)
	if w > 0 then H.Curl(ent, "L", { Lerp(shut, 2, -30), Lerp(shut, -7, -40), Lerp(shut, -5, -26), w = w, thumb = Angle(0, -8 * (1 - shut), 0) }) end
end

-- lean, twist and knees behind it, for hg.BodyDip (cl_item_hands.lua)
function D.Moving(ply)
	local left = D.Left(ply)
	return left and not IsValid(ply.FakeRagdoll) and D.Up(ply, left) ~= nil
end
function D.Body(_, ply)
	local left = D.Left(ply)
	local p = left and D.Up(ply, left)
	if not p then return 0, 0, 0 end
	local back = Soft(p / 0.34) * (1 - Soft((p - 0.5) / 0.36))
	local out = Soft((p - 0.55) / 0.25) * (1 - Soft((p - 0.76) / 0.24))
	return 4 * back + 3 * out, 13 * back - 5 * out, 0.9 * back + 0.5 * out
end

-- is it the left one of two blades that swings? The body turns the other way round behind it then
function D.LeftArm(wep, ply)
	if not IsValid(wep) or not wep.ismelee2 or not D.Left(ply) then return false end
	if ply ~= LocalPlayer() then return ply:GetNWBool("hgDualSwL") end
	return wep.hgSwingLeft or false
end

-- passed over: the right hand comes across to where the left one has it
local function PassArms(ent, ply, f, r, u)
	local t = (CurTime() - ply:GetNWFloat("hgDualPass", 0)) / PASS
	if t < 0 or t >= 1 or ent ~= ply then return end
	local H = hg.FracHands
	local m, hip = BoneOf(ent, "R_Hand"), BoneOf(ent, "R_UpperArm")
	if not m or not hip then return end
	local act = ply:GetActiveWeapon()
	local wm = IsValid(act) and act.ismelee2 and act.worldModel
	local wb = IsValid(wm) and wm:LookupBone(B .. "R_Hand")
	m = wb and (act.hgHold and act.hgHold[wb] or wm:GetBoneMatrix(wb)) or m
	local gun, turn = m:GetTranslation(), m:GetAngles()
	local free = hip:GetTranslation() + f * 9 - u * 13
	PutArm(ent, "R", LerpVector(Ease(t / 0.45), free, gun), turn, r * 0.8 - u * 0.7, 1 - Ease((t - 0.45) / 0.15))
	-- the left one brings it and lets go
	local palm = H.PalmAngle((f + u * 0.3):GetNormalized(), r)
	PutArm(ent, "L", gun - r * 2.5 - u * 1.5 - f * 2, palm, r * -0.8 - u * 0.7, 1 - Ease((t - 0.55) / 0.4))
	H.Curl(ent, "L", t < 0.6 and GRIP or { -6, -10, -6, w = 1 })
end

---------------------------------------------------------------------------
-- blades
---------------------------------------------------------------------------
-- how a blade lies in a right hand that just holds it: { hand to model, model file, drawn how big, the blade points down }
local HOLD = {}
local function Hold(wep)
	if not IsValid(wep) then return end
	local c = wep.hgTwinOf or wep:GetClass()
	local mode = wep.ModePoses and wep:GetNetVar("AttackMode", 1)
	local cache = mode and c .. ":" .. mode or c
	if HOLD[cache] ~= nil then return HOLD[cache] or nil end
	HOLD[cache] = false
	local m = ClientsideModel(wep.WorldModelReal or wep.WorldModel)
	if not IsValid(m) then return end
	m:SetNoDraw(true)
	m:SetPos(vector_origin)
	m:SetAngles(angle_zero)
	m:SetModelScale(wep.modelscale2 or 1)
	wep:HideEmbeddedHands(m)
	local seq = m:LookupSequence(wep.AnimList and isstring(wep.AnimList.idle) and wep.AnimList.idle or "idle") or 0
	m:ResetSequence(math.max(seq, 0))
	m:SetCycle(0)
	m:SetupBones()
	local hand = BoneOf(m, "R_Hand")
	local base = m:GetBoneMatrix(wep.basebone or 1)
	local own = wep.WorldModelExchange or nil
	local seen = m
	if hand and (base or not own) then
		local at = Mat(vector_origin, angle_zero)
		if own then
			local pose = mode and wep.ModePoses[mode]
			at = Mat(LocalToWorld(pose and pose[1] or wep.weaponPos, pose and pose[2] or wep.weaponAng, base:GetTranslation(), base:GetAngles()))
			seen = ClientsideModel(own)
			if IsValid(seen) then
				seen:SetNoDraw(true)
				seen:SetModelScale(wep.modelscale or 1)
				seen:SetPos(at:GetTranslation())
				seen:SetAngles(at:GetAngles())
				wep:HideEmbeddedHands(seen)
				seen:SetupBones()
			else seen = m end
		end
		local flat = Mat(hand:GetTranslation(), hand:GetAngles())
		local h = { rel = flat:GetInverseTR() * at, model = own or wep.WorldModelReal or wep.WorldModel, seq = not own and math.max(seq, 0) or nil,
			scale = own and (wep.modelscale or 1) or wep.modelscale2 or 1 }
		local MI = hg.MeleeInspect
		if MI and MI.Measure then
			h.measure = MI.Measure({ GetClass = function() return cache end, hgDrawnHand = Matrix(flat), worldModel = m, worldModel2 = seen ~= m and seen or nil, cycling = true, BladeAxis = wep.BladeAxis })
		end
		h.down = h.measure and h.measure.axis.z > 0.3 or false
		HOLD[cache] = h
	end
	if seen ~= m and IsValid(seen) then seen:Remove() end
	m:Remove()
	return HOLD[cache] or nil
end

-- the same for the left one just now: it lies in the hand as the right one does, turned over for a stab or a slash
-- with it. (they are not all made the same way up)
local function Lies(ply, act, left)
	local h, his = Hold(left), Hold(act)
	if not h then return end
	local MS, s = hg.MeleeSwap, act.hgStance
	if not MS or not MS.TurnModel or not h.measure then return h, h.rel end
	local other = his and his.down ~= h.down or false
	local function Way(t) if other then return 1 - t end return t end
	local roll = s and MS.Roll and MS.Roll(left.hgTwinOf or left:GetClass())
	if roll == nil then roll = h.down end
	local fake = {
		GetOwner = function() return ply end, hgMeasure = h.measure, hgSwapAt = act.hgSwapAt, hgSwapMode = act.hgSwapMode, hgLook = act.hgLook,
		hgStance = { t0 = Way(s and s.t0 or 0), t1 = Way(s and s.t1 or 0), slash = s and s.slash or 0, cur = s and s.cur or { slant = 0 }, held = s and s.held or 1, roll = s and roll or false, lean = s and MS.Lean and MS.Lean(left.hgTwinOf or left:GetClass()) or nil },
	}
	local hand = Matrix()
	return h, Mat(MS.TurnModel(fake, nil, h.rel:GetTranslation(), h.rel:GetAngles(), hand))
end

-- left and right swapped, in the space of the eyes
local SIDE = Vector(0, 1, 0)
local function Flip(p, a) return Across(p, a, vector_origin, SIDE) end

local IN = 0.36 -- of the time it takes: until the left hand has it
local function BladeArms(ent, ply, act, left, r, u)
	local neck = BoneOf(ent, "Neck1")
	if not neck then return end
	neck = neck:GetTranslation()
	local look = ply:EyeAngles()
	local now = CurTime()
	local st = act.hgDualSt
	if not st or st.left ~= left then st = { left = left, L = {}, R = {} } act.hgDualSt = st end
	-- how the weapon's own animation has the hand, seen from the eyes of that moment
	local wm = act.worldModel
	local wb = IsValid(wm) and wm:LookupBone(B .. "R_Hand")
	local hold = wb and not act.hgDraw and act.hgHold and act.hgHold[wb]
	if st.frame ~= FrameNumber() then
		st.frame = FrameNumber()
		local dt = math.Clamp(now - (st.now or now), 0, 0.1)
		st.now = now
		local p, a
		if hold and act.hgFromPos then
			p, a = WorldToLocal(hold:GetTranslation(), hold:GetAngles(), act.hgFromPos, act.hgFromAng)
		elseif not st.p then
			local m = BoneOf(ent, "R_Hand")
			if not m then return end
			p, a = WorldToLocal(m:GetTranslation(), m:GetAngles(), neck, look)
		else p, a = st.p, st.a end
		local CH = hg.MeleeCharge
		local kind = CH and CH.Read and CH.Read(act) or 0
		local busy = act:GetInAttack() or act:GetLastAttack() + math.min(act:GetAttackWait(), 0.55) > now or kind ~= 0 or act.hgCharge ~= nil
		local mine = act.hgSwingLeft
		if ply ~= LocalPlayer() then mine = ply:GetNWBool("hgDualSwL") end
		local who = busy and (mine and "L" or "R") or nil
		if not st.p then st.p, st.a = p, a
		elseif not busy then
			local k = 1 - math.exp(-dt * 14)
			st.p, st.a = LerpVector(k, st.p, p), Slerp(k, st.a, a)
		end
		for _, side in ipairs({ "L", "R" }) do
			local arm = st[side]
			local on = who == side
			if arm.on ~= on then
				arm.on, arm.t = on, 0
				arm.fp, arm.fa = arm.p or st.p, arm.a or st.a
			end
			arm.t = math.min(arm.t + dt / (on and 0.09 or 0.34), 1)
			local k = Ease(arm.t)
			arm.p, arm.a = LerpVector(k, arm.fp, on and p or st.p), Slerp(k, arm.fa, on and a or st.a)
		end
	end
	if not st.L.p then return end
	-- on the floor only while they are held up
	if ent ~= ply and not act:InUse() then return end
	local lp, la = Flip(st.L.p, st.L.a)
	lp, la = LocalToWorld(lp, la, neck, look)
	local bend = r * -0.75 - u * 0.8
	local up = ent == ply and D.Up(ply, left)
	if up then
		-- to the trouser pocket on the left, and up out of it
		local hips = BoneOf(ent, "Pelvis")
		local was, wasAng = Was(ply, ent)
		if hips and was then
			local _, fwd, right = Yaw(ply)
			local H = hg.FracHands
			local stow = hips:GetTranslation() - right * 8 + fwd * 2.4 + vector_up * 1.5
			local turn = H.PalmAngle(vector_up * -0.92 + fwd * 0.36, right)
			if up < IN then
				local go = Soft(up / IN)
				lp = LerpVector(go, was, stow) + (vector_up * 3.5 - right * 3.5) * math.sin(go * math.pi)
				la = Slerp(Soft(up / IN / 0.85), wasAng, turn)
			else
				local q = (up - IN) / (1 - IN)
				local pull, push = Soft(q / 0.5), Soft((q - 0.2) / 0.8)
				lp = LerpVector(push, stow + vector_up * (8 * pull) - right * (3 * pull) - fwd * (2.5 * pull), lp) - right * (3 * math.sin(push * math.pi))
				la = Slerp(Soft((q - 0.12) / 0.76), turn, la)
			end
			local k = Soft(up / IN) * (1 - Soft((up - 0.5) / 0.45))
			bend = LerpVector(k, bend, right * -0.9 - fwd * 0.9)
		end
	end
	PutArm(ent, "L", lp, la, bend, 1)
	Mirror(ent)
	if up and up < IN + 0.1 then
		local shut = Soft((up - IN + 0.1) / 0.12)
		hg.FracHands.Curl(ent, "L", { Lerp(shut, -4, -46), Lerp(shut, -10, -60), Lerp(shut, -8, -40), w = 1 - Soft((up - IN) / 0.1) })
	end
	-- the right one goes its own way
	if hold then
		local rp, ra = LocalToWorld(st.R.p, st.R.a, neck, look)
		PutArm(ent, "R", rp, ra, r * 0.75 - u * 0.8, 1)
	end
end

---------------------------------------------------------------------------
-- the briefcase: hanging down beside the leg
---------------------------------------------------------------------------
local function CaseArm(ent, ply, case)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr then return end
	local v = ply:GetVelocity():Length2D()
	local s = ply.hgCaseSt
	if not s then s = { x = 0, w = 0, at = CurTime() } ply.hgCaseSt = s end
	local dt = math.Clamp(CurTime() - s.at, 0, 0.1)
	s.at = CurTime()
	s.w = Lerp(1 - math.exp(-dt * 6), s.w, ply:OnGround() and math.Clamp(v / 200, 0, 1) or 0)
	s.x = s.x + dt * (3 + v * 0.03)
	local swing = math.sin(s.x) * s.w
	local th = math.rad(-86 + 9 * swing)
	local fingers = fr.fwd * math.cos(th) + fr.up * math.sin(th)
	local ang = H.PalmAngle(fingers, fr.right)
	local at = H.Reach(fr, "L", fr.L + fr.fwd * (4.6 + 3.4 * swing) - fr.right * 5.6 - fr.up * 21, 24.4)
	local p = D.Up(ply, case)
	if p then
		local was, wasAng = Was(ply, ent)
		if was then
			local k = Soft(p)
			at, ang = LerpVector(k, was, at) - fr.right * (4 * math.sin(k * math.pi)), Slerp(k, wasAng, ang)
		end
	end
	PutArm(ent, "L", at, ang, fr.right * -0.55 - fr.fwd * 0.75 - fr.up * 0.3, 1)
	H.Curl(ent, "L", { -66, -78, -50, w = 1 })
end

function D.Arms(ent, ply)
	if not ply:IsPlayer() or ent ~= ply and ent ~= ply.FakeRagdoll or not hg.LimpKit or not hg.FracHands then return end
	local left = D.Left(ply)
	if hg.HammerKnife and hg.HammerKnife.Posing(ply)
		and hg.HammerKnife.Arms(ent, ply, left and Hold(left), Hold(ply:GetActiveWeapon())) then return end
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	if not left then
		local act = ply:GetActiveWeapon()
		if IsValid(act) and act.hgDualSt then act.hgDualSt = nil end
		return PassArms(ent, ply, f, r, u)
	end
	if left.ishgweapon then return GunArm(ent, ply, left, f, r, u) end
	if D.Kind(left) == CASE then return CaseArm(ent, ply, left) end
	return BladeArms(ent, ply, ply:GetActiveWeapon(), left, r, u)
end

-- what is in the left hand and is not a gun: once the body is posed. A blade is drawn as the mirror image of the one in
-- the other hand (inside out, so its faces have to be turned round as well)
local ACROSS, INSIDE = Matrix(), Matrix()
ACROSS:SetScale(Vector(1, 1, -1))
INSIDE:SetScale(Vector(1, -1, 1))
function D.DrawLeft(ply, ent)
	local left = IsValid(ply) and ply:IsPlayer() and D.Left(ply)
	if not left or left.ishgweapon then return end
	ent = IsValid(ent) and ent or ply
	if ent ~= ply and ent ~= ply.FakeRagdoll then return end
	local hand = BoneOf(ent, "L_Hand")
	if not hand then return end
	local case = D.Kind(left) == CASE
	local p = D.Up(ply, left)
	if p and p < (case and 0.2 or IN - 0.02) then return end
	local h, lies
	if case then h = { model = left.WorldModelExchange or "models/fractured/briefcase.mdl", scale = 1 }
	else
		h, lies = Lies(ply, ply:GetActiveWeapon(), left)
		if h and hg.HammerKnife and hg.HammerKnife.Posing(ply) then lies = h.rel end
	end
	if not h then return end
	local m = left.hgLeftModel
	if not IsValid(m) then
		m = ClientsideModel(h.model)
		if not IsValid(m) then return end
		m:SetNoDraw(true)
		if not case then left:HideEmbeddedHands(m) end
		if h.seq then m:ResetSequence(h.seq) m:SetCycle(0) end
		left.hgLeftModel = m
		left:CallOnRemove("hg_left_model", function() if IsValid(m) then m:Remove() end end)
	end
	local L = Mat(hand:GetTranslation(), hand:GetAngles())
	local T
	if case then T = L * Mat(Vector(3.5, -1.3, 0), Angle(-90, 0, 0))
	else
		T = L * ACROSS * lies * INSIDE
		local s = h.scale
		local k = Matrix()
		k:SetScale(Vector(s, -s, s))
		m:EnableMatrix("RenderMultiply", k)
	end
	local pos, ang = T:GetTranslation(), T:GetAngles()
	m:SetRenderOrigin(pos)
	m:SetRenderAngles(ang)
	m:SetPos(pos)
	m:SetAngles(ang)
	m:InvalidateBoneCache()
	m:SetupBones()
	left.hgLeftAt = T
	if not case then render.CullMode(MATERIAL_CULLMODE_CW) end
	m:DrawModel()
	if not case and hg.DrawWeaponBlood then hg.DrawWeaponBlood(left, m) end
	if not case then render.CullMode(MATERIAL_CULLMODE_CCW) end
end

-- "E both, R change": two paper keys low in the middle
local shown, two = 0, "change"
local CHANGE = { "change gun", "change blade", "only that one", "change hammer" }
hook.Add("HUDPaint", "hg_dual", function()
	local me = LocalPlayer()
	local K = hg.Kit
	if not IsValid(me) or not K then return end
	local ends = me:GetNWFloat("hgDualAsk", 0)
	local on = ends > CurTime() and me:Alive() and hg.Tip("dual")
	shown = math.Approach(shown, on and 1 or 0, FrameTime() * 6)
	if shown <= 0 then return end
	local a = 255 * K.InOut(shown)
	local cx, y = ScrW() / 2, ScrH() * 0.74 + K.U(26) * (1 - K.Out(shown))
	local use = string.upper(input.LookupBinding("+use") or "e")
	local rel = string.upper(input.LookupBinding("+reload") or "r")
	local name = language.GetPhrase(me:GetNWString("hgDualName", ""))
	surface.SetFont("FracK_Text")
	if on then two = CHANGE[me:GetNWInt("hgDualKind", 1)] or "change" end
	local one = "hold both"
	local w1, w2 = surface.GetTextSize(one), surface.GetTextSize(two)
	local half = math.max(w1, w2) + K.U(74)
	K.Grad("l", cx, y - K.U(44), half + K.U(40), K.U(92), 0, 0, 0, a * 0.55)
	K.Grad("r", cx - half - K.U(40), y - K.U(44), half + K.U(40), K.U(92), 0, 0, 0, a * 0.55)
	K.Text(name, "FracK_Text", cx, y - K.U(24), Color(236, 228, 214, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	-- (how long it still asks)
	local left = math.Clamp((ends - CurTime()) / math.max(me:GetNWFloat("hgDualLong", 5), 1), 0, 1)
	surface.SetDrawColor(178, 40, 34, a)
	surface.DrawRect(cx - half * left * 0.5, y - K.U(8), half * left, math.max(K.U(2), 1))
	K.Key(cx - half + K.U(10), y + K.U(6), use, a, true)
	K.Text(one, "FracK_Text", cx - half + K.U(56), y + K.U(20), Color(236, 228, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	K.Key(cx + K.U(24), y + K.U(6), rel, a, true)
	K.Text(two, "FracK_Text", cx + K.U(70), y + K.U(20), Color(236, 228, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end)
