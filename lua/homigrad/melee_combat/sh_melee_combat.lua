--[[ Melee combat: timed blocks, parries, clashes and kick catching (shared part)

	Block timing (time since the guard went up when the hit lands):
	  * parry  - within ParryWindow, only with a melee weapon: no damage, the attacker is staggered,
	             sparks (metal) or wood chips (wood) fly out
	  * strong - within StrongWindow: stops StrongStop of the damage
	  * weak   - held longer than that (or the guard came back up on its own): stops WeakStop,
	             and the guard breaks for a moment
	A guard only counts as freshly timed when the block button was just pressed.

	Clash: two melee swings that meet while both players face each other cancel out, nobody is hurt.

	Kick catch: press the top side mouse button (MOUSE_5) just before a kick lands while facing the
	kicker. The catcher holds the leg for HoldTime, then throws the kicker down (press MOUSE_5 again to
	throw early).

	Server: sv_melee_combat.lua, client effects and hand pose: cl_melee_combat.lua
]]

hg = hg or {}
hg.MeleeCombat = hg.MeleeCombat or {}
local MC = hg.MeleeCombat

-- timing / strength
MC.ParryWindow = 0.2     -- seconds after raising the guard that count as a perfect parry (melee only)
MC.StrongWindow = 0.65   -- seconds after raising the guard that still count as a strong block
MC.StrongStop = 0.8      -- share of damage a strong block stops
MC.WeakStop = 0.4        -- share of damage a weak block stops
MC.FreshPressTime = 0.25 -- the guard must come up this soon after pressing block to count as timed
MC.ParryStagger = 0.7    -- how long a parried attacker can't swing
MC.ClashLead = 0.25      -- the other swing must be this close to landing to clash
MC.ClashStagger = 0.4

-- kick catch
MC.CatchButton = MOUSE_5 -- the upper side mouse button
MC.CatchWindow = 0.5     -- how long after pressing the button a kick can be caught
MC.CatchCooldown = 2
MC.CatchStamina = 8
MC.HoldTime = 1.1        -- how long the leg is held before the kicker is thrown
MC.HoldMaxDist = 95
MC.LegThighAng = Angle(0, -80, 0) -- ValveBiped thigh: negative yaw swings the leg forward
MC.LegCalfAng = Angle(0, 10, 0)

-- ids sent over the network
MC.TIER = {weak = 1, strong = 2, parry = 3, clash = 4}
MC.TIER_NAME = {"weak", "strong", "parry", "clash"}
MC.MAT = {metal = 1, wood = 2, stone = 3, glass = 4, flesh = 5}
MC.MAT_NAME = {"metal", "wood", "stone", "glass", "flesh"}

-- gesture event data (PLAYERANIMEVENT_ATTACK_GRENADE, like the kick addon, but its own range)
MC.ANIM_CATCH_READY = 9701
MC.ANIM_CATCH_HOLD = 9702
MC.ANIM_CATCH_THROW = 9703

-- What each melee weapon is made of (the part that meets the other weapon when blocking).
-- Anything not listed is metal. A weapon can also set SWEP.MeleeMaterial itself.
MC.ClassMaterials = {
	weapon_hands_sh = "flesh",
	weapon_hg_coolhands = "flesh",

	weapon_bat = "wood",
	weapon_chair_leg = "wood",
	weapon_table_leg = "wood",
	weapon_hg_cuestick = "wood",
	weapon_hg_spear = "wood",
	weapon_hg_spear_knife = "wood",
	weapon_hg_spear_pro = "wood",
	weapon_hg_pitchfork = "wood",
	weapon_hg_shovel = "wood",
	weapon_hg_skateboard = "wood",

	weapon_brick = "stone",
	weapon_hg_cinderblock = "stone",

	weapon_hg_bottle = "glass",
	weapon_hg_bottlebroken = "glass",
	weapon_hg_glassshard = "glass",
	weapon_hg_glassshard_taped = "glass",
	weapon_hg_banka = "glass",
	weapon_hg_mug = "glass",
}

function MC.GetMaterial(wep)
	if not IsValid(wep) then return "flesh" end
	if wep.MeleeMaterial then return wep.MeleeMaterial end
	return MC.ClassMaterials[wep:GetClass()] or "metal"
end

function MC.IsFists(wep)
	return IsValid(wep) and MC.GetMaterial(wep) == "flesh"
end

-- only real melee weapons can parry; fists still get strong/weak blocks
function MC.CanParry(wep)
	return IsValid(wep) and wep.ismelee and wep.GetStartedBlocking ~= nil and not MC.IsFists(wep)
end

function MC.GetBlockTier(wep)
	local started = wep.GetStartedBlocking and wep:GetStartedBlocking() or 0
	local t = CurTime() - started

	if MC.CanParry(wep) and t <= MC.ParryWindow then return "parry", t end
	if t <= MC.StrongWindow then return "strong", t end

	return "weak", t
end

-- Call when a weapon's guard goes up. Only a guard raised right after pressing block counts as
-- timed; a guard that comes back up on its own while block is still held counts as a held (weak) one.
function MC.MarkGuardRaised(wep, pressTime)
	if not wep.SetStartedBlocking then return end
	local fresh = (CurTime() - (pressTime or 0)) <= MC.FreshPressTime
	wep:SetStartedBlocking(fresh and CurTime() or (CurTime() - MC.StrongWindow - 5))
end

-- track when the block button was last pressed (call every think, server and predicting client)
function MC.TrackBlockPress(wep, down)
	if down and not wep.hg_blockWasDown then
		wep.hg_blockPressTime = CurTime()
	end
	wep.hg_blockWasDown = down
	return wep.hg_blockPressTime
end

-- the two players are facing each other
function MC.FacingEachOther(a, b, minDot)
	local dir = b:GetPos() - a:GetPos()
	dir.z = 0
	dir:Normalize()

	local aimA, aimB = a:GetAimVector(), b:GetAimVector()
	aimA.z, aimB.z = 0, 0
	aimA:Normalize()
	aimB:Normalize()

	minDot = minDot or 0.3
	return aimA:Dot(dir) > minDot and aimB:Dot(-dir) > minDot
end

-- ── kick catch: state shared by both sides ─────────────────────────────────────

function MC.GetHeldLeg(ply)
	local kicker = ply:GetNW2Entity("hg_catchLeg")
	if IsValid(kicker) and ply:GetNW2Float("hg_catchEnd", 0) > CurTime() then return kicker end
end

function MC.GetCaughtBy(ply)
	local catcher = ply:GetNW2Entity("hg_legCaughtBy")
	if IsValid(catcher) and ply:GetNW2Float("hg_catchEnd", 0) > CurTime() then return catcher end
end

-- the kicker can't walk or jump while their leg is held; the catcher is slowed
hook.Add("SetupMove", "hg_kickcatch_move", function(ply, mv)
	if MC.GetCaughtBy(ply) then
		mv:SetForwardSpeed(0)
		mv:SetSideSpeed(0)
		mv:SetUpSpeed(0)
		mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(bit.bor(IN_JUMP, IN_SPEED))))
		mv:SetMaxClientSpeed(1)
		mv:SetMaxSpeed(1)
	elseif MC.GetHeldLeg(ply) then
		local speed = ply:GetWalkSpeed() * 0.4
		mv:SetMaxClientSpeed(speed)
		mv:SetMaxSpeed(speed)
		mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(bit.bor(IN_JUMP, IN_SPEED))))
	end
end)

-- third-person gestures for the catch
hook.Add("DoAnimationEvent", "hg_kickcatch_anim", function(ply, event, data)
	if event ~= PLAYERANIMEVENT_ATTACK_GRENADE then return end

	local act
	if data == MC.ANIM_CATCH_READY then
		act = ACT_GMOD_GESTURE_ITEM_GIVE
	elseif data == MC.ANIM_CATCH_HOLD then
		act = ACT_GMOD_GESTURE_ITEM_PLACE
	elseif data == MC.ANIM_CATCH_THROW then
		act = ACT_GMOD_GESTURE_MELEE_SHOVE_2HAND
	else
		return
	end

	ply:AnimRestartGesture(GESTURE_SLOT_CUSTOM, act, true)
	return ACT_INVALID
end)
