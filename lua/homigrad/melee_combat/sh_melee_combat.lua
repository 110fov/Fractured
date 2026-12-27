--[[ Melee combat: timed blocks, parries, clashes and kick catching (shared part)

	Block timing (time since the guard went up when the hit lands):
	  * parry  - within ParryWindow, only with a melee weapon: no damage, sparks fly (and wood chips),
	             the attacker stumbles back and can't swing for a moment
	  * strong - within StrongWindow: stops StrongStop of the damage
	  * weak   - held for WeakTime or longer (or the guard came back up on its own): stops WeakStop,
	             the guard breaks for a moment and the blocker may stumble back a step (never falls)
	  In between the arms get tired: the share that is stopped slides from one to the other.
	A guard only counts as freshly timed when the block button was just pressed.

	Weapon size (MC.ClassSizes, or SWEP.MeleeSize) decides what a guard can hold at all:
	  * up to 1 size bigger  - blocks work as above (the bigger weapon pushes a bit more through)
	  * 2 sizes bigger       - "broken": no parry, a small part is stopped, the guard is knocked down
	  * 3+ sizes bigger      - "smash": next to nothing is stopped, the blocker is thrown off balance
	Switch it off with hg_melee_blocksize 0. melee_block_info shows what the held weapon can block.

	Clash: two melee swings that meet while both players face each other cancel out, nobody is hurt.
	Only for weapons at most 1 size apart.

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
MC.StrongWindow = 2      -- seconds after raising the guard that still count as a strong block
MC.WeakTime = 5          -- a guard held this long is as weak as it gets
MC.StrongStop = 0.85     -- share of damage a strong block stops
MC.WeakStop = 0.4        -- share of damage a weak block stops
MC.WeakStumble = 0.45    -- chance to stumble back after the weakest block
MC.FreshPressTime = 0.25 -- the guard must come up this soon after pressing block to count as timed
MC.ParryStagger = 0.7    -- how long a parried attacker can't swing
MC.ClashLead = 0.25      -- the other swing must be this close to landing to clash
MC.ClashStagger = 0.4
MC.SmashStagger = 0.8    -- how long a blocker whose guard was smashed can't swing

-- share of damage stopped when the attacker's weapon is too big for the guard
MC.BrokenStop = {parry = 0.5, strong = 0.35, weak = 0.15}
MC.SmashStop = {parry = 0.15, strong = 0.1, weak = 0}

MC.cvBlockSize = CreateConVar("hg_melee_blocksize", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY), "Small melee weapons can't block or parry much bigger ones", 0, 1)

-- kick catch
MC.CatchButton = MOUSE_5 -- the upper side mouse button
MC.CatchWindow = 0.5     -- how long after pressing the button a kick can be caught
MC.CatchCooldown = 2
MC.CatchStamina = 8
MC.HoldTime = 1.1        -- how long the leg is held before the kicker is thrown
MC.FistCatch = 0.6       -- fists up this shortly before a kick lands: the leg is caught
MC.FistCatchLate = 0.22  -- how often it still works out with the guard up for longer
MC.FistHold = 0.55       -- and it is pulled away from under them after that
MC.HoldMaxDist = 95
MC.LegThighAng = Angle(0, -80, 0) -- ValveBiped thigh: negative yaw swings the leg forward
MC.LegCalfAng = Angle(0, 10, 0)

-- ids sent over the network
MC.TIER = {weak = 1, strong = 2, parry = 3, clash = 4, broken = 5, smash = 6}
MC.TIER_NAME = {"weak", "strong", "parry", "clash", "broken", "smash"}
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
	weapon_hg_mug = "glass",
}

-- weapons that block with a wooden shaft but hit with a metal head
MC.ClassStrikeMaterials = {
	weapon_hg_shovel = "metal",
	weapon_hg_pitchfork = "metal",
	weapon_hg_spear_knife = "metal",
}

-- striking: the material of the part that hits, instead of the part that blocks
function MC.GetMaterial(wep, striking)
	if not IsValid(wep) then return "flesh" end
	if wep.MeleeMaterial then return wep.MeleeMaterial end
	local class = wep:GetClass()
	return striking and MC.ClassStrikeMaterials[class] or MC.ClassMaterials[class] or "metal"
end

-- How big and heavy each weapon is: 1 tiny, 2 small, 3 one-handed, 4 two-handed, 5 huge.
-- Damage can't be used for this (a scalpel does more than a shovel). Anything not listed is 4 when
-- it is two-handed, else 2. A weapon can also set SWEP.MeleeSize itself.
MC.SIZE_NAME = {"tiny", "small", "medium", "large", "huge"}
MC.ClassSizes = {
	weapon_hands_sh = 1, weapon_hg_coolhands = 1,

	weapon_pocketknife = 1, weapon_scalpel = 1, weapon_screwdriver = 1, weapon_hg_razor = 1,
	weapon_hg_glassshard = 1, weapon_hg_glassshard_taped = 1, weapon_hg_bottle = 1,
	weapon_hg_bottlebroken = 1, weapon_hg_mug = 1, weapon_fiberwire = 1, weapon_hg_chain = 1,
	weapon_hg_faultywiring = 1, weapon_hg_scissors = 1, weapon_hg_pushdagger = 1,

	weapon_melee = 2, weapon_bayonet = 2, weapon_buck200knife = 2, weapon_kabar = 2,
	weapon_kitchenknife = 2, weapon_sogknife = 2, weapon_tridagger = 2, weapon_hg_cleaver = 2,
	weapon_hg_kukri = 2, weapon_hammer = 2, weapon_brick = 2, weapon_chair_leg = 2,
	weapon_hg_metalpot = 2,

	weapon_hatchet = 3, weapon_hatchethmcd = 3, weapon_tomahawk = 3, weapon_table_leg = 3,
	weapon_batmetal = 4, weapon_bat = 4, weapon_golfclub = 3, weapon_gymnasticstick = 3,
	weapon_hg_tonfa = 3, weapon_hg_stunstick = 3, weapon_leadpipe = 3, weapon_pan = 3,
	weapon_hg_wrench = 3, weapon_hg_crowbar = 3, weapon_hg_crowbar_gordon = 3, weapon_hg_crovel = 3,
	weapon_hg_machete = 3, weapon_hg_taiga = 3, weapon_hg_katana = 3, weapon_hg_cuestick = 3,
	weapon_hg_skateboard = 3, weapon_drill = 3, weapon_ballistic_shield = 3,

	weapon_hg_shovel = 4, weapon_hg_axe = 4, weapon_hg_fireaxe = 4, weapon_hg_pickaxe = 4,
	weapon_hg_pitchfork = 4, weapon_hg_spear = 4, weapon_hg_spear_knife = 4, weapon_hg_spear_pro = 4,
	weapon_hg_mace = 4, weapon_hg_fubar = 4, weapon_hg_zweihander = 4, weapon_hg_extinguisher = 4,
	weapon_hg_cinderblock = 4,

	weapon_hg_sledgehammer = 5, weapon_ram = 5, weapon_hg_dragonslayer = 5,
}

-- weapons that guard better than they hit
MC.ClassGuardSizes = {
	weapon_ballistic_shield = 5,
}

-- how hard a hit of each size pushes on a guard (stamina cost)
MC.SizeForce = {8, 15, 24, 38, 60}

function MC.GetSize(wep, guarding)
	if not IsValid(wep) then return 2 end
	local class = wep:GetClass()
	return guarding and MC.ClassGuardSizes[class] or wep.MeleeSize or MC.ClassSizes[class] or (wep.TwoHanded and 4 or 2)
end

-- Is the attacker's weapon too big for this guard? nil (no), "broken" or "smash"; and the size difference.
function MC.GuardFails(attackerWep, guardWep)
	local diff = MC.GetSize(attackerWep) - MC.GetSize(guardWep, true)
	if not MC.cvBlockSize:GetBool() or diff < 2 then return nil, diff end
	return diff >= 3 and "smash" or "broken", diff
end

-- ── impact sounds (server plays them; the client only for melee_clash_test) ──

local HARD = {
	metal = {"physics/metal/metal_solid_impact_hard1.wav", "physics/metal/metal_solid_impact_hard4.wav", "physics/metal/metal_solid_impact_hard5.wav"},
	wood = {"physics/wood/wood_plank_impact_hard1.wav", "physics/wood/wood_plank_impact_hard2.wav", "physics/wood/wood_plank_impact_hard3.wav", "physics/wood/wood_plank_impact_hard4.wav", "physics/wood/wood_plank_impact_hard5.wav"},
	stone = {"physics/concrete/concrete_impact_hard1.wav", "physics/concrete/concrete_impact_hard2.wav", "physics/concrete/concrete_impact_hard3.wav"},
	glass = {"physics/glass/glass_impact_hard1.wav", "physics/glass/glass_impact_hard2.wav", "physics/glass/glass_impact_hard3.wav"},
	flesh = {"physics/body/body_medium_impact_hard1.wav", "physics/body/body_medium_impact_hard3.wav", "physics/body/body_medium_impact_hard5.wav"},
}
-- the sharp part on top of the thud
local SHARP = {
	metal = {"physics/metal/metal_solid_impact_bullet1.wav", "physics/metal/metal_solid_impact_bullet2.wav", "physics/metal/metal_solid_impact_bullet3.wav", "physics/metal/metal_solid_impact_bullet4.wav"},
	wood = {"physics/wood/wood_solid_impact_hard1.wav", "physics/wood/wood_solid_impact_hard2.wav", "physics/wood/wood_solid_impact_hard3.wav"},
}
-- the guard giving way
local GIVE = {
	metal = {"physics/metal/metal_box_break1.wav", "physics/metal/metal_box_break2.wav"},
	wood = {"physics/wood/wood_plank_break1.wav", "physics/wood/wood_plank_break2.wav", "physics/wood/wood_plank_break3.wav", "physics/wood/wood_plank_break4.wav"},
}

local function playOne(list, pos, level, pitch, vol)
	if list then sound.Play(list[math.random(#list)], pos, level, math.Clamp(math.floor(pitch + math.random(-5, 5)), 60, 160), vol or 1) end
end

-- size: the bigger of the two weapons (heavier weapons sound deeper)
function MC.ImpactSound(tier, pos, blockerMat, attackerMat, size)
	local pitch = 116 - (size or 2) * 5
	local clean = tier == "parry" or tier == "clash"
	local gives = tier == "broken" or tier == "smash"
	local level = (clean or gives) and 78 or 70

	playOne(HARD[blockerMat] or HARD.flesh, pos, level, pitch)
	if attackerMat ~= blockerMat then playOne(HARD[attackerMat] or HARD.flesh, pos, level - 5, pitch, 0.8) end

	if blockerMat == "metal" and attackerMat == "metal" then
		playOne(SHARP.metal, pos, level, pitch + 6)
		if clean then sound.Play("weapons/blades/clash.mp3", pos, 75, math.random(96, 108), 0.8) end
	elseif blockerMat == "wood" or attackerMat == "wood" then
		playOne(SHARP.wood, pos, level, pitch)
	end

	if gives then playOne(GIVE[blockerMat], pos, level - 3, pitch - 8, 0.8) end
	if tier == "parry" then sound.Play("parry.mp3", pos, 70, 130, 1) end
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
	return MC.GuardStrength(t) >= 0.5 and "strong" or "weak", t
end

-- 1 for a guard that has just gone up, 0 for one that has been held for ages
function MC.GuardStrength(t)
	local x = math.Clamp((t - MC.StrongWindow) / (MC.WeakTime - MC.StrongWindow), 0, 1)
	return 1 - x * x * (3 - 2 * x)
end

-- Call when a weapon's guard goes up. Only a guard raised right after pressing block counts as
-- timed; a guard that comes back up on its own while block is still held counts as a held (weak) one.
function MC.MarkGuardRaised(wep, pressTime)
	if not wep.SetStartedBlocking then return end
	local fresh = (CurTime() - (pressTime or 0)) <= MC.FreshPressTime
	wep:SetStartedBlocking(fresh and CurTime() or (CurTime() - MC.WeakTime - 1))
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
